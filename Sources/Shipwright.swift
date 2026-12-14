import Foundation
import simd

// Local frame: z positive to the bow, design waterline at y=0.
// Carve both boats to a shared set of stations so the location and
// working height of the steps and the two seats survive the era change.
enum Lines {
    static func beam(_ u:Float)->Float {
        let bow=pow(1-u*u,0.92)
        return 0.018+(0.57+u*0.967)*bow
    }
    static func sheer(_ u:Float)->Float {
        0.444+0.102*pow(1-u,4)+0.331*pow(u,6)
    }
    static func z(_ u:Float)->Float {4.29*u-2.005}
    static func frame(_ u:Float,_ h:Float,_ s:Float)->V {
        let foot = -0.365+0.167*pow(u,4)+0.135*pow(1-u,5)
        let y=foot+(sheer(u)-foot)*h*(0.23+0.77*h)
        let cheek=0.05+0.95*sin(h*1.571)
        return V(s*beam(u)*cheek,y,z(u)+0.277*(h-1)*u*u)
    }
}

extension Mesh {
    // 3-ply cable. Parallel-transport the braid about bends. Keep a
    // single core at a distance, with the same centreline and thickness.
    func hawser(_ path:[V],_ r:Float,_ color:V,_ level:Int) {
        if level<3 {
            strand(path,r,r,color,107,[4,6,9][level])
            return
        }
        var lanes=[[V]](repeating:[],count:3)
        var across=V.zero,angle:Float=0
        let end=path.count-1
        for j in path.indices {
            let tangent=normalize(path[min(j+1,end)]-path[max(0,j-1)])
            if j==0 {across=abs(tangent.y)>0.9 ? east:up}
            let y=normalize(cross(tangent,across))
            across=cross(y,tangent)
            var divisions=1
            let arc=path[j]-path[max(0,j-1)]
            let d=length(arc)
            if j>0 {divisions=max(1,Int(ceil(d/(1.34*r))))}
            let step=d/(2.37*r*Float(divisions))
            for k in 1...divisions {
                angle+=step
                let center=path[j]+arc*(Float(k)/Float(divisions)-1)
                for n in 0...2 {
                    let a=angle+tau*Float(n)/3
                    let radial=cos(a)*across+sin(a)*y
                    lanes[n].append(center+radial*(0.508*r))
                }
            }
        }
        for j in 0...2 {strand(lanes[j],r*0.511,r*0.511,color*(1-0.05*Float(j)),107,5)}
    }
    func deckEye(_ location:V,_ axis:V,_ width:Float,_ dia:Float,_ c:V,_ mat:Float,_ steps:Int,_ sides:Int) {
        let a=normalize(cross(axis,abs(axis.y)>0.9 ? east:up))
        let b=cross(axis,a)
        let loop=(0...steps).map { j->V in
            let q=Float(j)*tau/Float(steps)
            return location+(a*cos(q)+b*sin(q))*width
        }
        strand(loop,dia,dia,c,mat,sides)
    }
    // Caulking follows the actual plank boundaries, in vessel space.
    func hull(_ level:Int,_ powered:Bool) {
        let n=[14,28,60,126][level], high=level>=2
        let rail=powered ? rgb(0xd9d5c1):rgb(0x724831)
        let iron=rgb(0x44382e)
        let skin=powered ? rgb(0x205363):rgb(0x9c6544)
        let trim=powered ? rgb(0xe8ddd0):rgb(0x643726)
        let count=[1,2,3,5][level]
        func course(_ from:Float,_ to:Float,_ band:Int,_ side:Float,_ inside:Bool) {
            let steps=inside ? 2:count
            let stride=UInt32(steps+1)
            let color:V
            if inside {color=powered ? rgb(0xdad6bc):rgb(0x916443)}
            else if band==11 || band==9 && powered {color=trim}
            else if band<6 {color=powered ? rgb(0x903828):rgb(0x4a352c)}
            else {color=skin*(1+0.09*sin(Float(band)*14.31))}
            let mat:Float=powered ? 105:104
            for j in 0...n {
                let u=Float(j)/Float(n)
                for k in 0...steps {
                    let h=Float(k)/Float(steps)
                    let v=from+(to-from)*h
                    var p=Lines.frame(u,v,side)
                    let dl=Lines.frame(min(1,u+0.001),v,side)-Lines.frame(max(0,u-0.001),v,side)
                    let dh=Lines.frame(u,v+0.001,side)-Lines.frame(u,v-0.001,side)
                    var normal=normalize(cross(dh,dl))*side
                    let groove=min(h,1-h)
                    var tint=color
                    if inside {
                        p.x-=min(0.036,abs(p.x)*0.56)*side
                        normal = -normal
                    } else if high && (!powered || band==9 || band==10 || band==11) {
                        if groove<0.02 {
                            p-=normal*0.003
                            normal=normalize(normal+normalize(dh)*(0.35*(2*h-1)))
                            tint*=0.56
                        } else if band==9 {p+=normal*0.007}
                    }
                    let mark=start
                    add(p,normal,tint,mat,v*1.17+Float(band)*0.985,p.z)
                    if k>0 && j>0 {face(mark-stride-1,mark-stride,mark,mark-1)}
                }
            }
        }
        for s:Float in [-1,1] {
            for j in 0..<12 {course(Float(j)/12,Float(j+1)/12,j,s,false)}
            course(0.70,1,12,s,true)
            let curb=(0...n).map { j->V in
                let u=Float(j)/Float(n)
                let p=Lines.frame(u,1,s)
                return p+V(-s*0.014,0.004,0)
            }
            strand(curb,0.032,0.039,rail,powered ? 105:104,[5,9,14,24][level])
            if level>0 {
                let strip=(0...n).map {j->V in
                    Lines.frame(Float(j)/Float(n),0.902,s)+east*s*0.006
                }
                let top=powered ? rgb(0x232522):rgb(0xe3bd84)
                strand(strip,0.02,0.024,top,powered ? 111:104,high ? 14:6)
            }
            if high {
                for k in 1...18 {
                    let u=Float(k)/20
                    let rib=[Float(0.721),0.841,0.924,0.987].map {
                        Lines.frame(u,$0,s)-east*s*0.051
                    }
                    strand(rib,0.029,0.026,rail,powered ? 105:104,8)
                    for j in 7..<12 {
                        let v=(Float(j)+0.46)/12
                        let p=Lines.frame(u,v,s)
                        rod(p-east*s*0.002,p+east*s*0.0035,0.007,0.006,iron,109,level==3 ? 10:5)
                    }
                }
            }
        }
        for u:Float in [0,1] {
            for j in 0..<12 {
                let a=Float(j)/12,b=Float(j+1)/12
                quad(Lines.frame(u,a,-1),Lines.frame(u,a,1),Lines.frame(u,b,1),Lines.frame(u,b,-1),
                     skin,powered ? 105:104,u>0.5 ? south:-south)
            }
            let a=Lines.frame(u,1,-1),b=Lines.frame(u,1,1)
            rod(a,b,0.031,0.031,rail,powered ? 105:104,high ? 16:6)
        }
        let stem=V(0,Lines.sheer(1)+0.092,2.3)
        rod(Lines.frame(1,0,0),stem,0.043,0.034,rail,powered ? 105:104,high ? 12:5)
        // The narrow deck follows each station. Transverse seams have
        // dark caulk below them, so water cannot show through a plank.
        let boards=[12,23,38,38][level]
        func deck(_ x:Float,_ y:Float,_ u:Float)->V {
            V(x*Lines.beam(u)*0.966,y,Lines.z(u)-0.053*u*u)
        }
        for j in 0..<boards {
            let a=Float(j)/Float(boards), b=Float(j+1)/Float(boards)
            let timber=rgb(0xb99067)*(0.963+0.084*sin(Float(j)*2.575))
            let k=start
            for (l,r,y) in [(a,b,Float(0.227)),(a+0.0003,b-0.0003,0.241)] {
                for (s,u) in [(Float(-1),l),(-1,r),(1,r),(1,l)] {
                    let p=deck(s,y,u)
                    add(p,up,y<0.234 ? iron:timber,104,p.z+Float(j)*0.61,p.x)
                }
            }
            face(k,k+1,k+2,k+3);face(k+4,k+5,k+6,k+7)
            for s:Float in [-1,1] where high && j<boards-1 {
                let p=deck(0.82*s,0.24,(a+b)*0.5)
                rod(p,p+up*0.003,0.0067,0.006,iron,109,7)
            }
        }
        box(V(0,0.347,1.24),V(0.759,0.226,0.749),skin,powered ? 105:104)
        box(V(0,0.464,1.24),V(0.783,0.022,0.764),rail,powered ? 105:104)
        // An open bench at the same metric level as the riders' thighs.
        for s:Float in [-1,1] {
            box(V(0.376*s,0.418,-1.356),V(0.052,0.368,0.321),rail,powered ? 105:104)
        }
        for j in 0..<3 {
            box(V(0,0.601,-1.515+0.137*Float(j)),V(1.178,0.043,0.134),rgb(0xa87a4f),104)
        }
        if powered {pilotHouse(level)} else {gaff(level)}
        if level>0 {
            for s:Float in [-1,1] {
                for u:Float in [0.115,0.725] {
                    let p=Lines.frame(u,1,s)
                    let base=p-east*s*0.021
                    rod(base,base+up*0.073,0.017,0.015,iron,109,high ? 14:6)
                    rod(base+up*0.074-south*0.085,base+up*0.074+south*0.085,0.014,0.013,iron,109,high ? 14:6)
                }
            }
        }
    }
    func provisions(_ level:Int) {
        let c=rgb(0xc39255), batten=rgb(0x966338)
        box(up*0.127,V(0.225,0.239,0.249),rgb(0x533822),104)
        for s:Float in [-1,1] {
            for j in 0..<4 {
                let y=Float(j)*0.06+0.038, shade=c*(0.93+0.12*sin(Float(j)*4.3))
                box(V(0.115*s,y,0),V(0.012,0.057,0.27),shade,104)
                box(V(0,y,0.131*s),V(0.224,0.057,0.012),shade,104)
            }
            for k:Float in [-1,1] {
                let p=V(0.122*s,0.129,0.102*k)
                box(p,V(0.012,0.257,0.029),batten,104)
                if level>1 {
                    for j in 0..<4 {
                        let a=V(0.128*s,0.038+Float(j)*0.060,0.102*k)
                        rod(a-east*s*0.001,a+east*s*0.0014,0.0022,0.0018,rgb(0x635341),109,7)
                    }
                }
            }
            box(V(s*0.055,0.248,0),V(0.108,0.014,0.268),c,104)
        }
        if level>1 {
            let r:Float=0.0039
            for x:Float in [-0.062,0.062] {
                let path=[V(x,0.004,-0.136),V(x,0.225,-0.139),V(x,0.257,-0.135),V(x,0.257,0.135),V(x,0.225,0.139),V(x,0.004,0.136)]
                hawser(path,r,rgb(0xc9ba90),level)
            }
        }
    }
}
