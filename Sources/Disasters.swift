import Foundation
import simd
extension Mesh {
    func lava(_ age:Float) {
        for (j,path) in Cone.paths.enumerated(){
            let front=age*11-Cone.delays[j]
            if front<=0 {continue}
            for k in 1..<path.count where Float(k)<front {
                let q=path[k],p=path[k-1]
                let width:Float=(j==0 ? 12.8:5.61)*(0.8+0.21*sin(Float(k)*0.71))
                let side=normalize(P(q.y-p.y,p.x-q.x))*width
                let heat=sat(1-(front-Float(k))/335)
                let k0=start
                for a in [p,q] {
                    for i in -4...4 {
                        let f=Float(i)*0.25,b=a+side*f
                        let v=Cone.point(b)+up*(0.36+(1-f*f)*(0.97+0.072*sin(b.y*7)*cos(b.x*9)))
                        add(v,up,V(heat,abs(f),0),25)
                    }
                }
                for i in 0..<8 {let l=k0+UInt32(i);face(l,l+1,l+10,l+9)}
            }
        }
    }
    func hazards(_ w:World,_ t:Float) {
        var rng=RNG(seed:408)
        for h in w.hazards {
            let age=max(0,t-Float(h.tick)*0.1)
            if h.kind==8 {
                let root=Cone.point(Cone.vent)+up*39
                if age<33 {
                    for j in 0..<135 {
                        let u=(age*0.12+Float(j)/135).truncatingRemainder(dividingBy:1)
                        let p=root+V(h.wind*u*u*min(174,age*21),u*390,u*34)+dir(Float(j)*2.4)*u*u*95
                        if u*8>age {continue}
                        oval(p,V(repeating:19+u*36+12*sin(u*13+Float(j))),rgb(0x514941)*(0.68+u*0.85),17,9,0.26)
                    }
                    for _ in 0..<490 {
                        let f=rng.r(0,1)
                        let p=root+V(f*h.wind*min(840,age*44),rng.r(-242,122),f*27+rng.r(-80,91))
                        if abs(p.x)<1490 { oval(p,V(repeating:0.035),stone,3,5) }
                    }
                }
                lava(age)
            }
            if h.kind==6 && age<7 {
                for j in w.lots.indices where w.lots[j].damage>0 {
                    let root=pos(lotCenter(j))
                    for _ in 0..<7 {
                        let p=root+dir(rng.r(0,tau))*rng.r(0.3,3.5)+up*age*rng.r(0.27,0.51)
                        oval(p,V(repeating:0.97*(1-smooth(3.8,7,age))),rgb(0xa99075),17,8,0.23)
                    }
                }
            }
            if h.kind==7 && age<29 {
                for index in 0...2 {
                    let f=(age-Float(index)*8.1)/8
                    if f<0 || f>1 {continue}
                    let amp=h.intensity*(1-Float(index)*0.11)
                    for j in -140...140 {
                        let x=Float(j)*0.25
                        let channel=exp(-pow(x-stream(-32),2)*0.044)
                        let advance=pow(max(0,sin(Float.pi*f)),1.24)
                        let d=(amp*11+channel*16+2*sin(x*0.31)+cos(1.3*x))*advance
                        let front = -43+d
                        for l in 0...66 {
                            let u=Float(l)/66
                            let z = -47+(front+47)*u
                            let r=front-z
                            let crest=exp(-pow(r-1.3,2)*0.39)
                            let rise=smooth(0,4,z+47)*smooth(0,2.7,r)
                            let swell=sin(x*1.7+z*2.8-t*1.78)*0.063+0.032*sin(x*4.1-z*2.23)
                            let y=rise*amp*0.77+crest*amp*0.56+swell
                            let k=start
                            add(V(x,(y+0.05)*advance-0.23*(1-advance),z),up,V(crest,advance,0),26)
                            if j > -140 && l>0 {face(k-68,k-67,k,k-1)}
                        }
                        for _ in 0..<2 {
                            let p=V(x,amp*0.89*advance,front+rng.r(-2.11,-1.25))
                            oval(p,V(0.21,0.17,0.29)*max(0.01,advance),rgb(0xc7d8ca),17,6,0.28)
                        }
                    }
                }
            }
        }
    }
}
