import Foundation
import simd

let coastalView=Camera(center:V(0,-4,-23),yaw:-0.23,pitch:0.65,radius:156)
// Preserve the saved 16 × 8 km selection. The display mesh alone adds
// surroundings to carry the islands south to the fictional harbour.
struct BayRelief {
    let columns:Int,rows:Int
    let elevation:[Float]
    let centerZ,span:Float
    init(_ region:Region) {
        if region.name=="広島湾",abs(region.lat-34.261)+abs(region.lon-132.409)<0.00001,
           region.width==16,let file=satoyamaBundle.url(forResource:"hiroshima",withExtension:"coast",subdirectory:"Assets"),
           let data=try? Data(contentsOf:file),data.count==1152*864*4 {
            columns=648;rows=324;centerZ = -76;span=32
            // 36 × 18 km. The selected area occupies [180,468) × [0,144).
            var values=[Float]();values.reserveCapacity(648*324)
            func sample(_ x:Int,_ y:Int)->Float {
                let i=((396+y)*1152+414+x)*4
                let water=Float(data[i+2])/255
                let h=max(0,Float(Int16(bitPattern:UInt16(data[i]) | UInt16(data[i+1])<<8)))
                return water>=0.5 ? -1:max(0,h)
            }
            for y in 0..<324 {
                for x in 0..<648 {
                    if (180..<468).contains(x) && y<144 {
                        values.append(Float(region.heights[y*288+x-180]))
                    } else {
                        values.append(sample(x/2,y/2))
                    }
                }
            }
            elevation=values
        } else {
            columns=288;rows=144;centerZ = -66;span=72
            elevation=region.heights.map(Float.init)
        }
    }
}
extension Mesh {
    func coastline(_ region:BayRelief,_ seed:UInt64){
        var rng=RNG(seed:seed)
        box(V(0,-2.25,-60),V(72.72,2.76,48),rgb(0xae7849),2)
        box(V(0,-0.81,-60),V(72,0.24,48),rgb(0xc1a064),3)
        for s:Float in [-1,1] {
            box(V(s*36.15,-0.93,-60),V(0.84,0.24,48),rgb(0xae7849),2)
            box(V(s*36.39,-1.12,-60),V(0.12,0.075,48),rgb(0xd4aa68),2)
        }
        box(V(0,-0.93,-84),V(72.85,0.24,0.84),timber,2)
        let nx=region.columns,ny=region.rows
        let peak=max(230,region.elevation.max() ?? 1)
        let relief:Float=region.span==72 ? 8:4.8
        func point(_ x:Int,_ y:Int)->V {
            let i=max(0,min(x,nx-1)),j=max(0,min(y,ny-1))
            let h=region.elevation[j*nx+i]
            let edge=smooth(0,Float(nx)/24,Float(min(min(x,nx-x),min(y,ny-y))))
            let z = -84+36*Float(y)/Float(ny)
            let side = -36+72*Float(x)/Float(nx)
            let height=h<0 ? -0.45:0.23+h*relief/peak*edge
            return V(side,height,z)
        }
        let stride=UInt32(nx+1)
        for y in 0...ny {
            for x in 0...nx {
                let p=point(x,y)
                let n=normalize(cross(point(x,y+1)-point(x,y-1),point(x+1,y)-point(x-1,y)))
                let c=p.y<0.4 ? rgb(0xdac794):rgb(0x73944c)*rng.r(0.84,1.1)
                let k=start
                add(p,n,c,3)
                if y>0 && x>0 {face(k-stride-1,k-stride,k,k-1)}
            }
        }
        for j in 0..<nx {
            for y in [0,ny] {
                let a=point(j,y),b=point(j+1,y)
                quad(a,b,V(b.x,-1,b.z),V(a.x,-1,a.z),timber,19,south)
            }
        }
        for j in 0..<ny {
            for x in [0,nx] {
                let a=point(x,j),b=point(x,j+1)
                quad(a,b,V(b.x,-1,b.z),V(a.x,-1,a.z),timber,19,east)
            }
        }
        for _ in 0..<370 {
            let p=point(Int(rng.r(1,Float(nx-1))),Int(rng.r(1,Float(ny-1))))
            if p.y>0.5 { cedar(p,rng.r(0.37,1.01)*region.span/72,&rng,true) }
        }
        pier(false)
    }
    func pier(_ wide:Bool) {
        var rng=RNG(seed:124)
        for q in [V(5,0,-31.5),V(-11,0,-48)]{
            if wide && q.z < -40 {continue}
            let d:Float=q.z < -40 ? 1:-1
            for j in 0..<(d<0 ? 48:18) {
                let o=q+south*Float(j)*0.16*d
                box(o+up*0.44,V(2.86,0.16,0.153),timber*rng.r(0.87,1.2),2)
                if j%6==0 {
                    for s:Float in [-1,1] { rod(o+east*1.28*s-up*0.42,o+east*1.28*s+up*0.76,0.084,0.085,bark,2) }
                }
            }
        }
        if wide {return}
        for j in 0..<5 {
            let p=V(-14+Float(j)*1.48,0.27,-48.74)
            box(p-up*0.12,V(1.52,0.83,2.48),stone,3)
            box(p+up*0.64,V(1.22,0.96,1.56),rgb(0xe2d1b3))
            box(p+up*1.14,V(1.31,0.19,1.69),rgb(0x525659),7)
            box(p+V(0,0.68,0.79),V(0.73,0.48,0.06),rgb(0xfcc47f),5)
        }
    }
    func marine(_ w:World,_ t:Float) {
        let f=w.ferry.fraction
        let q=V(5-16*f,w.tide+0.062+sin(t*2.6)*0.052,-40-4*f)
        pose(q,w.ferry.phase<400 ? -1.815:1.326)
        let white=rgb(0xeee6cf)
        let hull=w.era<3 ? timber:rgb(0x214e6e)
        for j in 0..<22 {
            let u=Float(j)/22
            let r=0.72*pow(max(0.015,sin((0.058+u*0.942)*Float.pi)),0.52)
            box(V(0,0.159,u*3.74-1.9),V(r*2,0.45+0.22*u*u,0.175),hull,2)
        }
        if w.era<3 {
            rod(up*0.4,up*3.09,0.045,0.023,bark)
            quad(V(0,0.79,0),V(0,0.81,1.48),V(0,1.29,1.25),V(0,3,0),white,9,east)
        } else {
            box(V(0,0.85,-0.37),V(1.15,0.94,1.67),white)
            box(V(0,1.04,-0.37),V(1.18,0.38,1.7),rgb(0x35576a),11)
            box(V(0,1.4,-0.37),V(1.24,0.1,1.86),white)
            rod(V(0,1.4,0),V(0,2.26,0),0.034,0.023,bark)
        }
        for j in 0..<Int(w.ferry.cargo) {
            box(V(Float(j%3)*0.29-0.32,0.61+Float(j/3)*0.27,0.82),V(0.25,0.25,0.27),rgb(0xc68a49),2)
        }
        for j in 0..<w.ferry.passengers {
            let o=V(Float(j)*0.51-0.26,0.48,-1.29)
            rod(o,o+up*0.65,0.164,0.187,rgb(0x933d34))
            for s:Float in [-1,1] {rod(o+east*s*0.11,o+east*s*0.11+south*0.42,0.08,0.065,bark)}
            oval(o+up*0.78,V(0.095,0.126,0.115),rgb(0xe2ae7a))
        }
        pose()
        for j in 0..<6 {
            // The harbour flock is scenery. Orient each bird along its
            // own continuous oval, banking through the ends of the turn.
            let phase=t*0.27+Float(j)*1.03
            let flap=sin(t*15.4+Float(j)*3.47)
            let glide=smooth(0.1,0.88,sin(t*1.24+Float(j)*1.5))
            let p=V(17*sin(phase),4.2+sin(t*0.64+Float(j))+0.04*flap*glide,-42+3.1*cos(phase))
            pose(p,atan2(17*cos(phase),-3.1*sin(phase)))
            oval(.zero,V(0.075,0.081,0.195),white)
            oval(V(0,0.044,0.163),V(0.057,0.061,0.074),white)
            rod(V(0,0.04,0.218),V(0,0.025,0.308),0.016,0.005,rgb(0xbb873b),0,5)
            quad(V(-0.039,0.01,-0.13),V(0.039,0.01,-0.13),V(0.099,0.036,-0.287),V(-0.099,0.036,-0.287),white,0,up)
            for s:Float in [-1,1] {
                oval(V(0.053*s,0.051,0.183),V(repeating:0.008),rgb(0x241b14),0,5)
                let bank=s*0.22*sin(phase)
                let lift=0.17+flap*glide*0.51+bank
                let bend=V(s*0.32*cos(lift),0.044+0.32*sin(lift),0.059)
                let angle=lift-0.38-glide*cos(t*15.4+Float(j)*3.47)*0.35
                let tip=bend+V(s*0.306*cos(angle),0.306*sin(angle),-0.182)
                let elbow=bend-south*0.146
                let inner=V(0.042*s,0.042,0.064)
                let outer=bend+(tip-bend)*0.61
                quad(inner,inner-south*0.19,elbow,bend,rgb(0x999e9e),0,up)
                quad(bend,elbow,outer-south*0.092,outer,rgb(0x868e94),0,up)
                quad(outer,outer-south*0.092,tip-south*0.009,tip,rgb(0x34393c),0,up)
            }
        }
        pose()
    }
}
