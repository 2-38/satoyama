import Foundation
import simd

// The same shared edge is traversed in opposite directions. Evaluate
// all three signed areas from its actual endpoints in double precision.
// Rounding the barycentric weights before the coverage test can leave a
// pinhole through a cheek, with the iris visible several mm behind it.
struct PortraitTriangle {
    private let a,b,c:SIMD2<Double>
    private let scale:Double
    @inline(__always) private static func area(_ a:SIMD2<Double>,_ b:SIMD2<Double>)->Double {
        a.x*b.y-a.y*b.x
    }
    init?(_ p:V,_ q:V,_ r:V) {
        a=SIMD2(Double(p.x),Double(p.y))
        b=SIMD2(Double(q.x),Double(q.y))
        c=SIMD2(Double(r.x),Double(r.y))
        let d=Self.area(b-a,c-a)
        guard abs(d)>1e-8 else {return nil}
        scale=1/d
    }
    @inline(__always) func at(_ x:Double,_ y:Double)->V? {
        let p=SIMD2(x,y),i=a-p,j=b-p,k=c-p
        let u=Self.area(j,k)*scale,v=Self.area(k,i)*scale,w=Self.area(i,j)*scale
        if u<0 || v<0 || w<0 {return nil}
        return V(Float(u),Float(v),Float(w))
    }
}

// The off-screen family album uses the same fitted face as the world,
// without requiring a simulation actor, renderer or Metal command queue.
enum FamilyPortrait {
    static let side=112
    // A subpixel strand should colour a line of pixels lightly. Sampling
    // the two sides as an opaque triangle gives a few isolated black dots.
    // Splat the seven projected stations in strokes shorter than a pixel,
    // resolving them against the completed face and the solid locks.
    private static func stroke(_ first:Int,_ stop:Int,_ mesh:Mesh,_ points:[V],
                               _ depth:[Float],_ pixels:inout [UInt8],_ n:Int,_ light:V) {
        guard first<stop,(stop-first)%14==0 else {return}
        let wide=Float(n)
        for root in stride(from:first,to:stop,by:14) {
            let v=mesh.v[root]
            let exposure=0.68+0.53*sat(dot(v.n.xyz,light))
            let color=simd_clamp(v.c.xyz*exposure,.zero,V(repeating:1))*255
            var a=(points[root]+points[root+1])*0.5
            for j in 1...6 {
                let k=root+2*j
                let b=(points[k]+points[k+1])*0.5
                let move=b-a
                let run=sqrt(move.x*move.x+move.y*move.y)
                let count=max(1,min(2*n,Int(ceil(run))))
                let inv=1/Float(count)
                let ds=min(1,run*inv)
                for m in 0..<count {
                    let t=(Float(m)+0.5)*inv
                    let p=a+t*move
                    if p.x<0 || p.y<0 || p.x>=wide-1 || p.y>=wide-1 {continue}
                    let x=Int(p.x),y=Int(p.y)
                    let dx=p.x-Float(x),dy=p.y-Float(y)
                    let u=(Float(j-1)+t)/6
                    let weight=(0.369-0.332*u*u)*ds
                    for i in 0..<4 {
                        let xx=i%2,yy=i/2
                        let z=(y+yy)*n+x+xx
                        if p.z<depth[z]-0.00017 {continue}
                        let coverage=weight*(xx==0 ? 1-dx:dx)*(yy==0 ? 1-dy:dy)
                        let idx=z*4
                        let old=Float(pixels[idx+3])*(1-coverage)
                        let opacity=old+255*coverage
                        if opacity<1 {continue}
                        let mix=255*coverage/opacity
                        for c in 0...2 {
                            let background=Float(pixels[idx+c])
                            let pigment=background+(color[c]-background)*mix
                            pixels[idx+c]=UInt8(clamping:Int(pigment+0.5))
                        }
                        pixels[idx+3]=UInt8(clamping:Int(opacity+0.5))
                    }
                }
                a=b
            }
        }
    }
    static func rgba(_ person:Resident,_ tick:Int)->[UInt8] {
        let m=Mesh()
        let t=person.died ?? person.departed ?? tick
        let a=Person(species:0,p:.zero,goal:.zero,identity:person.id)
        // Choose an open-eyed instant before the earliest blink.
        // A portrait has no ground plane in the village. Sampling
        // the terrain at (0, 0) lifted small children's feet past
        // their ears, leaving a trouser leg on either side of the head.
        m.human(a,person.id,true,0.18,true,person,t,levelGround:true)
        // Sample each pixel on a 2 by 2 grid. Hair tips and the rim
        // of the iris can both be narrower than one output pixel.
        let n=2*side
        var z=[Float](repeating:-10,count:n*n)
        #if DETAIL_STUDY
        var visible=[Int8](repeating:-1,count:n*n)
        #endif
        var pixels=[UInt8](repeating:0,count:4*n*n)
        let growth=person.stature(t),young=1-smooth(0,16,Float(person.age(t)))
        let frame=HeadProfile(person,t,young,growth)
        let scale=780/frame.apparent
        let origin=growth*(1.63-0.14*young)
        let light=normalize(V(-0.54,0.71,0.9))
        let points=m.v.map { q in V(q.p.x*scale+111.5,111.5-(q.p.y-origin)*scale,q.p.z) }
        let first=m.v.firstIndex{$0.n.w==38 && $0.c.w > -0.125 && $0.c.w < -0.075}
        let end=m.v.firstIndex{$0.n.w==30} ?? 0
        let start=first ?? end
        let drawLines=start<end && (end-start)%14==0
        for j in stride(from:0,to:m.i.count,by:3) {
            let i=Int(m.i[j]),k=Int(m.i[j+1]),l=Int(m.i[j+2])
            if drawLines && i>=start && i<end {continue}
            let p=points[i],q=points[k],r=points[l]
            let lo=simd_min(p,simd_min(q,r)),hi=simd_max(p,simd_max(q,r))
            if lo.y>=Float(n) || hi.y<0 || lo.x>=Float(n) || hi.x<0 || !lo.x.isFinite || !lo.y.isFinite {continue}
            guard let patch=PortraitTriangle(p,q,r) else {continue}
            for y in max(0,Int(lo.y))...min(n-1,Int(hi.y)) {
                for x in max(0,Int(lo.x))...min(n-1,Int(hi.x)) {
                    guard let bary=patch.at(Double(x),Double(y)) else {continue}
                    let a=bary.x,b=bary.y,c=bary.z
                    let index=y*n+x,depth=a*p.z+b*q.z+c*r.z
                    if z[index]>=depth {continue}
                    z[index]=depth
                    #if DETAIL_STUDY
                    visible[index] = -1
                    #endif
                    let q0=m.v[i],q1=m.v[k],q2=m.v[l]
                    let normal=q0.n.xyz*a+q1.n.xyz*b+q2.n.xyz*c
                    let lightness=0.64+0.54*max(0,dot(normal,light))
                    var value=(q0.c.xyz*a+q1.c.xyz*b+q2.c.xyz*c)*lightness
                    if q0.n.w==30 {
                        // For eyes, RGB stores a viewing axis. Use the same
                        // iris coordinates as Metal, even for deceased kin.
                        // Each eye occupies a different 16-unit tile.
                        // Remove the integer offset before interpolation.
                        let code=(q0.p.w/16).rounded()
                        let tile=P(code*16,(q0.c.w/16).rounded()*16)
                        let uv=(P(q0.p.w,q0.c.w)-tile)*a+(P(q1.p.w,q1.c.w)-tile)*b+(P(q2.p.w,q2.c.w)-tile)*c
                        let radius=length(uv)
                        #if DETAIL_STUDY
                        if radius<0.85 {visible[index]=Int8((Int(code)/4)&1)}
                        #endif
                        let sclera=smooth(0.94,1.15,radius)
                        let tone=0.61+0.56*floor(code/8)/31
                        let pigment=V(0.042,0.032,0.029)+V(0.242,0.141,0.072)*tone*smooth(0.3,0.735,radius)
                        let white=V(0.81,0.75,0.68)*(1-0.22*smooth(1.1,2.1,abs(uv.x)))
                        value=(pigment*(1-sclera)+white*sclera)*(0.72+0.18*sat(normal.z))
                        value+=V(repeating:0.45*(1-smooth(0.10,0.33,length(uv-P(-0.30,0.25)))))
                    } else if q0.n.w>30.5 && q0.n.w<31.5 {
                        let x=q0.p.w*a+q1.p.w*b+q2.p.w*c
                        let d=abs(x-(x*4).rounded()*0.25)
                        let y=q0.c.w*a+q1.c.w*b+q2.c.w*c
                        let brow=(d-0.034)*49
                        let y0=BrowLine.height(d)
                        let density=(1-smooth(0.0,0.0034,abs(y-y0)))*(1-smooth(0.66,1.1,abs(brow)))
                        value*=1-0.49*density
                    } else if q0.n.w==38 {
                        let grain=q0.p.w*a+q1.p.w*b+q2.p.w*c
                        value*=1.17+0.12*sin(grain*2.45)
                    }
                    for h in 0...2 {pixels[index*4+h]=UInt8(sat(value[h])*255)}
                    pixels[index*4+3]=255
                }
            }
        }
        if drawLines {stroke(start,end,m,points,z,&pixels,n,light)}
        #if DETAIL_STUDY
        for eye:Int8 in [0,1] {
            var dark=0
            for k in visible.indices where visible[k]==eye && pixels[k*4]<113 {dark+=1}
            Study.require(dark>=10,"iris missing from album")
        }
        #endif
        // Reduce to straight-alpha RGBA as expected by the image
        // provider. Transparent samples cannot darken a fine strand.
        return downsample(pixels,side)
    }

    // C is straight RGB. Resolve as sum(C * alpha) / sum(alpha);
    // coverage can be fractional even at the supersampled resolution.
    static func downsample(_ pixels:[UInt8],_ side:Int)->[UInt8] {
        let n=side*2
        var result=[UInt8](repeating:0,count:4*side*side)
        for y in 0..<side {
            for x in 0..<side {
                let src=8*(y*n+x),dst=4*(y*side+x)
                let next=src+n*4
                let a=Int(pixels[src+3]),b=Int(pixels[src+7])
                let c=Int(pixels[next+3]),d=Int(pixels[next+7])
                let weight=a+b+c+d
                if weight<2 {continue}
                for i in 0..<3 {
                    let top=a*Int(pixels[src+i])+b*Int(pixels[src+4+i])
                    let bottom=c*Int(pixels[next+i])+d*Int(pixels[next+4+i])
                    result[dst+i]=UInt8((top+bottom+weight/2)/weight)
                }
                result[dst+3]=UInt8((weight+2)/4)
            }
        }
        return result
    }
}

// Shared only by the CLI portrait studies and the detail tests. Work on
// the final posed triangles, before any additional GPU subdivision.
struct FaceProjection {
    let wide,high:Int
    var depth:[Float],layer:[Int]
    var rim=[P]()
    init(_ w:Int,_ h:Int) {
        wide=w;high=h
        depth=[Float](repeating:-1,count:w*h)
        layer=[Int](repeating:0,count:w*h)
    }
    mutating func draw(_ mesh:Mesh,_ vertices:[V],_ accepted:Set<Int>,lids:Bool=false,frontSkin:Bool=false) {
        if lids {rim=Array(repeating:.zero,count:wide*high)}
        func gaps(_ index:UInt32)->P {
            let v=mesh.v[Int(index)]
            return (P(length(v.n.xyz),length(v.c.xyz))-1)*32
        }
        for k in stride(from:0,to:mesh.i.count,by:3) {
            let index=Int(mesh.i[k])
            let mat=Int(mesh.v[index].n.w.rounded())
            if !accepted.contains(mat) {continue}
            let p=vertices[index],q=vertices[Int(mesh.i[k+1])],r=vertices[Int(mesh.i[k+2])]
            let minX=max(0,Int(min(p.x,q.x,r.x))),maxX=min(wide-1,Int(max(p.x,q.x,r.x)))
            let minY=max(0,Int(min(p.y,q.y,r.y))),maxY=min(high-1,Int(max(p.y,q.y,r.y)))
            if minY>maxY || minX>maxX {continue}
            guard let patch=PortraitTriangle(p,q,r) else {continue}
            for y in minY...maxY {
                for x in minX...maxX {
                    guard let w=patch.at(Double(x)+0.5,Double(y)+0.5) else {continue}
                    let j=w.y,h=w.z
                    let z=w.x*p.z+j*q.z+h*r.z,idx=y*wide+x
                    if z>depth[idx] {
                        depth[idx]=z;layer[idx]=mat
                        if frontSkin && mat==31 {
                            // Rest depth is carried by the skin material.
                            // Do not count the far cheek lining behind
                            // the teeth in a three-quarter view.
                            let v=mesh.v[index].n.w
                            let b=mesh.v[Int(mesh.i[k+1])].n.w,c=mesh.v[Int(mesh.i[k+2])].n.w
                            if v+j*(b-v)+h*(c-v)<31 {layer[idx] = -31}
                        }
                        if lids && mat==30 {
                            let a=gaps(mesh.i[k]),b=gaps(mesh.i[k+1]),c=gaps(mesh.i[k+2])
                            rim[idx]=a+j*(b-a)+h*(c-a)
                        }
                    }
                }
            }
        }
    }
    // Count teeth or tongue visible over the projected facial skin
    // when the arches are inserted. Preserve the separate labels for
    // both arches so that speech tests can measure their exposure.
    mutating func mouth(_ model:Mesh,_ top:Mesh,_ bottom:Mesh,_ view:P,check:Bool=false)->Int {
        let hi=Study.value(model.parts.first{$0.shape == .upperTeeth}).transform
        let lo=Study.value(model.parts.first{$0.shape == .lowerTeeth}).transform
        let angle=view.x
        let yaw=dir(angle)*cos(view.y)+up*sin(view.y)
        let right=normalize(cross(up,yaw)),vertical=cross(yaw,right)
        let scale=Float(6000)/length(hi.y.xyz)
        func project(_ v:V)->V {
            let delta=v-hi.anchor.xyz
            return V(dot(delta,right)*scale+Float(wide/2),dot(delta,vertical)*scale+Float(high/2),dot(delta,yaw))
        }
        draw(model,model.v.map{project($0.p.xyz)},[31,143],frontSkin:check)
        let opening=check ? layer:[]
        func row(_ arch:Mesh,_ pose:Placement) {
            let axes=simd_float3x3(columns:(pose.x.xyz,pose.y.xyz,pose.z.xyz))
            let sink=pose.y.xyz*(0.00387*(1-smooth(0.16,0.91,pose.anchor.w)))
            let points=arch.v.map{vertex in
                let p=pose.anchor.xyz+axes*vertex.p.xyz
                return project(vertex.n.w==142 ? p-sink:p)
            }
            draw(arch,points,[141,142])
        }
        row(top,hi)
        // Keep an independent label for the upper arch until
        // after the tongue and mandible have also been drawn.
        for j in layer.indices where layer[j]==141 {
            layer[j] = -141
        }
        row(bottom,lo)
        guard check else {return 0}
        var overlap=0
        for j in layer.indices where opening[j]==31 && (abs(layer[j])==141 || layer[j]==142) {overlap+=1}
        return overlap
    }
    // Measure the opening on the two actual posed meshes before optional
    // GPU smoothing. A separate sequence captures those same poses on Metal.
    static func visibleIris(_ head:Mesh,_ theta:Float,_ pitch:Float=0)->Float {
        let optical=Study.value(head.v.firstIndex{$0.n.w==30})
        let center=(head.v[optical].p.xyz+head.v[optical+Eyelid.vertices].p.xyz)*0.5
        let axis=cos(pitch)*dir(theta)+up*sin(pitch),right=cross(up,dir(theta))
        let lift=cross(axis,right)
        let wide=1740,high=pitch==0 ? 337:673
        let scale:Float=16000
        let vertices=head.v.map {x->V in
            let p=x.p.xyz-center
            return V(dot(p,right)*scale+Float(wide/2),dot(p,lift)*scale+Float(high/2),dot(p,axis))
        }
        var raster=FaceProjection(wide,high)
        raster.draw(head,vertices,[20,30,31])
        return Float(raster.layer.filter{$0==30}.count)/256
    }
}
