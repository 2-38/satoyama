import Foundation
import simd
struct Vertex {
    var p,n,c:F
}
// The emitting rectangle uses the same local frame as its pixels. The
// winding determines which side can light a cheek or a fingertip.
struct DisplayLight {
    let center,x,y,emission:V
    var normal:V {normalize(cross(x,y))}
    var span:Float {max(length(x),length(y))}
    func write(to rows:inout [F]) {
        let reach=0.48+5.4*span
        rows.append(F(center,reach*reach))
        rows.append(F(x,1/length_squared(x)))
        rows.append(F(y,1/length_squared(y)))
        rows.append(F(normal,span))
        rows.append(F(emission,0))
    }
}

extension Mesh {
    func panelLight(_ center:V,_ x:V,_ y:V,_ facing:V,_ light:V) {
        let h=dot(cross(x,y),facing)<0 ? -x:x
        displayLights.append(DisplayLight(center:base+rotate(center),x:rotate(h),y:rotate(y),emission:light))
    }
}

// One contact hull per close character. Foot locations are the same
// articulated positions used to draw the paws and shoes.
struct Footprint {
    let center:V, direction:V
    let size:Float
    let paws:[V]
    var owner=0
    func write(_ packed:inout [F], _ amount:Float) {
        packed.append(F(center,size))
        packed.append(F(direction.x,direction.z,Float(paws.count),amount))
        for q in paws { packed.append(F(q,0)) }
    }
}
final class PoseHistory {
    var buffers=ActorBuffers()
    var pressure=PressureWaves()
    let mammals=QuadMotionCache()
    let birds=AvianMotion()
    var strides=[Int:(time:Float,point:P,speed:Float)]()
}
class Mesh {
    var poseHistory:PoseHistory?
    var plumageView:ViewCone?
    let instanced:Bool,strands:Bool
    var parts=[Fitting]()
    var pelts=[Pelt]()
    var gauze:Mesh?
    var lapCenters=[V]()
    var patches=[Relief]()
    var bolts=[(i:Range<Int>,v:Range<Int>)]()
    var fineRoots=false
    // Only the requested person or pet records an optical centre.
    var occluders=[(index:Int,span:Range<Int>)]()
    var inspectIndex:Int?
    var measuringFace=false
    var faceCenter:V?
    var faceLean:Float=0
    var faceBrim=false
    #if DETAIL_STUDY
    var contactMarks=[V]()
    var unscaledRims:[P]?
    var priorFooting=false
    var serialFace=false
    var serialCast=false
    var lifeClock:StageClock?
    var passers=[Range<Int>]()
    #endif
    var closePortrait=false
    init(instanced:Bool=false,strands:Bool=false) {self.instanced=instanced;self.strands=strands}
    var groundGrid:SoilGrid?
    var dioramaBox:Range<Int>?
    var paving:Paving.Plan?
    var riffles=[F]()
    var accessibleEntry=false
    var doorTrace:((Float,V,Float,ArraySlice<Vertex>)->Void)?
    var footprints = [Footprint]()
    var displayLights=[DisplayLight]()
    var handTrace:((Float,V,V,V,V?,Float,V)->Void)?
    var v = [Vertex](), i = [UInt32]()
    var base = V.zero, right = east, forward = south
    func pose(_ p:V = .zero,_ a:Float = 0) { base=p; forward=dir(a); right=cross(up,forward) }
    func rotate(_ p:V)->V { right*p.x+up*p.y+forward*p.z }
    var start:UInt32 { UInt32(v.count) }
    func add(_ p:V,_ n:V,_ c:V,_ m:Float,_ wind:Float = 0,_ ao:Float = 1) {
        v.append(Vertex(p:F(base+rotate(p),wind),n:F(rotate(n),m),c:F(c,ao)))
    }
    func rescale(_ first:Int,_ factor:V) {
        let n=v.count
        v.withUnsafeMutableBufferPointer { points in
            for j in first..<n {
                let p=points[j].p
                let d=p.xyz-base
                let local=V(dot(right,d),d.y,dot(forward,d))*factor
                points[j].p=F(base+rotate(local),p.w)
            }
        }
    }
    func face(_ a:UInt32,_ b:UInt32,_ c:UInt32,_ d:UInt32) {
        i.append(a);i.append(b);i.append(c)
        i.append(a);i.append(c);i.append(d)
    }
    func quad(_ a:V,_ b:V,_ c:V,_ d:V,_ color:V,_ m:Float = 0,_ norm:V? = nil) {
        let n = norm ?? normalize(cross(b-a,d-a)), k=start
        for p in [a,b,c,d] { add(p,n,color,m) }
        face(k,k+1,k+2,k+3)
    }
    func block(_ p:V,_ x:V,_ y:V,_ z:V,_ col:V,_ m:Float = 0) {
        for (a,b,c) in [(x,y,z),(y,z,x),(z,x,y)] {
            for s:Float in [-1,1] {
                let o=p+a*s
                quad(o-b-c,o+b-c,o+b+c,o-b+c,col,m,normalize(a)*s)
            }
        }
    }
    func box(_ p:V,_ size:V,_ col:V,_ m:Float = 0) {
        block(p,east*size.x*0.5,up*size.y*0.5,south*size.z*0.5,col,m)
    }
    func rod(_ a:V,_ b:V,_ r:Float,_ t:Float,_ col:V,_ m:Float = 0,_ count:Int = 8,lateral:V?=nil) {
        let axis=normalize(b-a)
        let x=lateral ?? normalize(cross(axis,abs(axis.y)>0.95 ? east:up))
        let z=cross(axis,x)
        let k=start
        for j in 0..<count {
            let f=Float(j)*tau/Float(count), n=x*cos(f)+z*sin(f)
            add(a+n*r,n,col,m); add(b+n*t,n,col,m)
            let l=k+UInt32(j*2), h=k+UInt32((j+1)%count*2)
            face(l,h,h+1,l+1)
            if j>0 && j<count-1 { i += [k,h,l,k+1,l+1,h+1] }
        }
    }
    // Horizontal elliptical sections, in ascending order. z offsets shape the spine.
    func loft(_ sections:[(Float,Float,Float,Float)],_ col:V,_ m:Float = 0,_ count:Int = 14,_ crease:Float = 0) {
        let k=start
        for (j,s) in sections.enumerated() {
            let lo=sections[max(j-1,0)], hi=sections[min(j+1,sections.count-1)]
            for l in 0..<count {
                let a=Float(l)*tau/Float(count), d=dir(a)
                let p=V(s.1*d.x,s.0,s.3+s.2*d.z)
                let delta=V((hi.1-lo.1)*d.x,hi.0-lo.0,hi.3-lo.3+(hi.2-lo.2)*d.z)
                let n=normalize(cross(V(s.1*d.z,0,-s.2*d.x),delta))
                let pleat=crease*cos(7*a+s.0*2)
                add(p+d*pleat,n,col*(1+pleat*5),m)
                if j>0 {
                    let a=k+UInt32((j-1)*count+l), b=k+UInt32((j-1)*count+(l+1)%count)
                    face(a,b,b+UInt32(count),a+UInt32(count))
                }
            }
        }
    }
    func oval(_ p:V,_ size:V,_ col:V,_ m:Float = 0,_ count:Int = 10,_ rough:Float = 0) {
        let k=start, rings=count/2
        for j in 0...rings {
            let f=Float(j)*Float.pi/Float(rings), h = -cos(f), w=sin(f)
            for l in 0..<count {
                let d=dir(Float(l)*tau/Float(count))*w+up*h
                let q=1+rough*sin(dot(p+d,V(5,3,7)))*cos(d.x*7+d.y*2)
                add(p+d*size*q,normalize(d/size),col,m,0,0.83+0.17*h)
                if j>0 {
                    let a=k+UInt32((j-1)*count+l), b=k+UInt32((j-1)*count+(l+1)%count)
                    face(a,b,b+UInt32(count),a+UInt32(count))
                }
            }
        }
    }
}

extension Mesh {
    // Sweep elliptical rings along joint centres. Blended tangents keep bends continuous.
    func sweep(_ bones:[(V,Float,Float)],_ color:V,_ material:Float,_ count:Int=12,_ folds:Float=0,transport:V?=nil) {
        let first=start
        var reference=transport
        for j in bones.indices {
            let (center,w,h)=bones[j]
            let previous=bones[max(j-1,0)].0, next=bones[min(j+1,bones.count-1)].0
            let axis=normalize(next-previous)
            // Transport the first ring around a curling tail. Switching
            // reference axes in a bend can rotate the next row a quarter
            // turn even if the joint has moved only a millimetre.
            let u:V,v:V
            if let previous=reference,length_squared(cross(axis,previous))>1e-9 {
                u=normalize(cross(axis,previous));v=cross(u,axis)
                reference=v
            } else {
                u=normalize(cross(axis,abs(axis.x)<0.95 ? east:south));v=cross(u,axis)
            }
            let slope=(bones[max(0,j-1)].1-bones[min(j+1,bones.count-1)].1)/max(0.001,length(next-previous))
            for l in 0..<count {
                let theta=Float(l)*tau/Float(count)
                let normal=v*cos(theta)+u*sin(theta)
                let pleat=folds*cos(theta*5.0+Float(j)*0.93)
                let p=center+v*(cos(theta)*w)+u*(sin(theta)*h)+normal*pleat
                add(p,normalize(normal+axis*slope),color*(1+pleat*7),material)
                if j>0 {
                    let a=first+UInt32((j-1)*count+l), b=first+UInt32((j-1)*count+(l+1)%count)
                    face(a,b,b+UInt32(count),a+UInt32(count))
                }
            }
        }
    }
}
