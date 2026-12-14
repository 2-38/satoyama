import simd
import Foundation

// Keep the visible road, its white lines and the surface used by figures
// in one place. Simulation and archive coordinates remain in metres above
// terrain. A paving layer must not move a bird perched on a branch.
enum Paving {
    struct Slab {
        let center, size:V
        var stripe=false
    }
    static let reach:Float=30
    static let rows=3
    static let slabs:[Slab]={
        var out=[Slab]()
        for s:Float in [-1,1] {
            for row in -rows...rows {
                let z=Float(row)*10
                let start:Float=row==0 ? 3.27:4
                out.append(Slab(center:V(s*(reach+start)*0.5,0.564,z),size:V(reach-start,0.066,3.16)))
                for side:Float in [-1,1] {
                    out.append(Slab(center:V(s*17,0.601,z+side*1.31),size:V(25.8,0.012,0.042),stripe:true))
                }
            }
            for j in 0...2 {
                let x:Float=j==0 ? 4:Float(j)*9+3.5
                out.append(Slab(center:V(x*s,0.549,0),size:V(j==0 ? 0.93:1.64,0.079,Float(rows)*20)))
            }
        }
        return out
    }()

    static func height(_ p:P, _ paved:Bool)->Float {
        var h=floorY(p)
        if !paved || abs(p.x)<3.26 || abs(p.x)>reach || abs(p.y)>31.59 {return h}
        for part in slabs where abs(p.x-part.center.x)<=part.size.x*0.5 &&
                                  abs(p.y-part.center.z)<=part.size.z*0.5 {
            h=max(h,part.center.y+part.size.y*0.5)
        }
        return h
    }
}

extension World {
    func footing(_ p:P)->V {V(p.x,!hasBridge && bridge(p) ? ground(p):Paving.height(p,era>=3),p.y)}
}

extension Mesh {
    func streets(_ era:Int) {
        let reach:Float=[12,21,21,30,30][era]
        let rows=[0,1,2,3,3][era]
        let asphalt=era>=3
        if !asphalt {
            var verge=RNG(seed:1774)
            for row in -rows...rows {
                for _ in 0..<680 {
                    let x=verge.r(-reach,reach)
                    let side:Float=verge.r()<0.5 ? -1:1
                    let z=Float(row)*10+side*verge.r(0.97,1.61)
                    let p=P(x,z)
                    if abs(x)<4.5 || abs(abs(x)-12.5)<1 || abs(abs(x)-21.5)<1 {continue}
                    let patch=sin(x*2.41+z)*cos(x+z*3.47)
                    if patch<verge.r(-1.3,0.38) {continue}
                    let height=verge.r(0.07,0.208)*(1+patch*0.44)
                    grasses(p,height,&verge)
                    if patch>0.29 {
                        let root=pos(p)-up*0.012
                        for _ in 0..<5 {
                            let axis=dir(verge.r(0,tau))
                            let mid=root+axis*0.066+up*height*0.54
                            let tip=mid+axis*0.08+up*verge.r(-0.041,0.072)
                            let width=cross(axis,up)*verge.r(0.012,0.027)
                            let color=rgb(0x60903e)*verge.r(0.72,1.19)
                            quad(root-width*0.1,root+width*0.1,mid+width,mid-width,color*0.72,4,normalize(up-axis))
                            blade(mid,tip,width,color,0.009)
                        }
                    }
                }
            }
            return
        }
        for part in Paving.slabs {
            if part.stripe {box(part.center,part.size,rgb(0xd5cfc3))}
            else {box(part.center,part.size,rgb(0x58595a),3)}
        }
        for s:Float in [-1,1] {
            for row in -Paving.rows...Paving.rows {
                let z=Float(row)*10
                for side:Float in [-1,1] {
                    for x:Float in [5,13,22,29] {
                        let root=V(s*x,0.58,z+Walkway.lampOffset*side)
                        rod(root,root+up*3.7,0.058,0.034,rgb(0x47494c),7)
                        let o=root+up*3.7
                        rod(o,o-south*side*0.72,0.047,0.035,rgb(0x47494c),7)
                        box(o-south*side*0.74,V(0.22,0.135,0.39),rgb(0xffd48a),6)
                    }
                }
            }
        }
    }
    func traffic(_ t:Float) {
        for j in 0..<14 {
            let road=Car(j,t)
            pose(V(road.p.x,0.599,road.p.y),road.yaw)
            let c=rgb([0x99372f,0xe2dbcb,0x375269,0x97928f,0x406155,0xbdbcc4][j%6])
            let rubber=rgb(0x211f20), glass=rgb(0x243547), silver=rgb(0xaba6a1)
            oval(up*0.003,V(0.749,0.004,1.645),rgb(0x272626),0,24)
            let belt:Float=0.88
            let profiles:[(Float,Float,Float,Float)]=[
                (0.19,0.64,1.51,-0.02),(0.27,0.714,1.656,0),(0.42,0.734,1.692,0),
                (0.586,0.736,1.664,-0.01),(0.734,0.733,1.578,-0.06),(0.793,0.717,1.51,-0.093),
                (belt,0.703,1.272,-0.307)]
            func shell(_ rows:[(Float,Float,Float,Float)],_ color:V,_ material:Float){
                for (y,width,depth,z) in rows {
                    let startIndex=start
                    for k in 0..<32 {
                        let d=dir(Float(k)*tau/32)
                        let a=V(copysign(pow(abs(d.x),0.279),d.x),0,copysign(pow(abs(d.z),0.279),d.z))
                        let n=normalize(V(d.x*d.x*d.x,0.23,d.z*d.z*d.z))
                        add(V(a.x*width,y,z+a.z*depth),n,color,material)
                        if y>rows[0].0 {
                            let i=startIndex+UInt32(k),next=startIndex+UInt32((k+1)%32)
                            face(i-32,next-32,next,i)
                        }
                    }
                }
            }
            shell(profiles,c,7)
            shell([(belt,0.704,1.272,-0.307),(1.36,0.645,0.966,-0.466),(1.437,0.61,0.902,-0.476)],glass,28)
            shell([(1.437,0.61,0.902,-0.476),(1.49,0.524,0.832,-0.49),(1.519,0.001,0.001,-0.49)],c,7)
            for s:Float in [-1,1] {
                for z:Float in [-1.36,-0.38,0.89] {
                    let top:Float=z>0 ? 0.389:z*0.93
                    rod(V(s*0.674,belt,z),V(s*0.589,1.445,top),0.043,0.038,c,7,7)
                    if z<0 {box(V(s*0.737,0.771,z+0.258),V(0.02,0.033,0.15),silver,7)}
                }
                rod(V(0.7*s,0.32,-1.23),V(0.7*s,0.32,1.24),0.041,0.041,rubber)
                oval(V(0.743*s,0.929,0.69),V(0.084,0.058,0.119),c,7)
                oval(V(s*0.479,0.63,1.535),V(0.137,0.073,0.089),rgb(0xffebc7),6)
                oval(V(s*0.508,0.71,-1.524),V(0.09,0.148,0.103),rgb(0xb62217),7)
                for z:Float in [-1.096,1.096] {
                    let p=V(0.671*s,0.278,z)
                    rod(p-east*s*0.13,p+east*s*0.089,0.277,0.277,rubber,0,24)
                    let hub=p+east*s*0.091
                    rod(hub,hub+east*s*0.005,0.172,0.172,silver,7,22)
                    for n in 0..<7 {
                        let a=Float(n)*tau/7+t*13.31
                        let axis=V(0,cos(a),sin(a))
                        rod(hub+east*s*0.009+axis*0.061,hub+east*s*0.009+axis*0.14,0.016,0.032,rubber,0,6)
                    }
                }
            }
            for s:Float in [-1,1] {
                box(V(0,0.46,1.68*s),V(0.31,0.151,0.024),rgb(0xe9c76c),7)
                for y:Float in [0.345,0.391,0.588] {box(V(0,y,1.68*s),V(0.7,0.029,0.012),rubber)}
            }
        }
        pose()
    }
}
