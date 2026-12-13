import Foundation
import simd
extension Mesh {
    func mountain(){
        let root=V(-29,0,-28)
        let rock=rgb(0x73604e)
        var previous=[V]()
        for k in 0...10 {
            let f=Float(k)/10
            var ring=[V]()
            for j in 0..<42 {
                let a=Float(j)*tau/42
                let r=(6.3-5.07*pow(f,0.69))*(1+0.064*sin(a*6+f*3)+0.034*sin(a*13))
                let v=root+dir(a)*r+up*(6.34*f+0.18*sin(a*4+f))
                ring.append(v)
            }
            if k>0 {
                for j in ring.indices {
                    let l=(j+1)%ring.count
                    quad(previous[j],previous[l],ring[l],ring[j],k<4 ? rgb(0x657644):rock,3)
                }
            }
            previous=ring
        }
        oval(root+up*6.1,V(1.41,0.12,1.41),rgb(0x231a19),3)
    }
    func hazards(_ w:World,_ t:Float) {
        var rng=RNG(seed:408)
        for h in w.hazards {
            let age=max(0,t-Float(h.tick)*0.1)
            if h.kind==8 {
                let root=V(-29,6.35,-28)
                if age<33 {
                    for j in 0..<48 {
                        let u=(age*0.12+Float(j)/48).truncatingRemainder(dividingBy:1)
                        let p=root+V(h.wind*u*u*min(5,age*0.5),u*14,u*2)+dir(rng.r(0,tau))*u*2
                        if u*8>age {continue}
                        oval(p,V(repeating:0.71+u*1.83),rgb(0x574840),17,9,0.26)
                    }
                    for _ in 0..<490 {
                        let f=rng.r(0,1)
                        let p=root+V(f*h.wind*min(25,age*2),rng.r(-5,11),f*7+rng.r(-3,4))
                        if abs(p.x)<35 { oval(p,V(repeating:0.035),stone,3,5) }
                    }
                }
                for j in 0..<7 {
                    var a=root
                    for k in 1...40 {
                        let f=Float(k)/40
                        if f>age*0.19 {break}
                        let d=dir(0.12+Float(j)*0.24+0.059*sin(12*f+Float(j)))
                        let r=1.22+5.3*f
                        let p=V(root.x,0,root.z)+d*r+up*(0.76+5.82*pow(1-f,1.43))
                        rod(a,p,0.246,0.209,age<35 ? rgb(0xff5317):rgb(0x292421),age<35 ? 12:3,6)
                        a=p
                    }
                }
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
                    let advance=sin(Float.pi*f)
                    for j in -32..<32 {
                        let x=Float(j), channel=exp(-x*x*0.048)
                        let amp=h.intensity*(1-Float(index)*0.11)
                        let d=(amp*11+channel*16+2*sin(x*0.31))*advance
                        let z = -41+d
                        let y=0.13+amp*0.84*advance
                        let a=V(x,y,z), b=V(x+1.09,y,z)
                        quad(V(x,0,-41),V(x+1.09,0,-41),b,a,rgb(0x4f929d),8,up)
                        quad(a,b,b-up*y,a-up*y,rgb(0x7cafba),8,south)
                        for _ in 0..<4 {
                            let p=a+V(rng.r(0,1),rng.r(0,0.25),rng.r(-0.96,0.25))
                            oval(p,V(0.47,0.31,0.49)*advance,rgb(0xe7ebdb),17,6,0.21)
                        }
                    }
                }
            }
        }
    }
}
