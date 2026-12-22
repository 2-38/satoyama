import simd
import Foundation
extension Mesh {
    func effects(_ world:World,_ fraction:Float,_ eye:V,_ debris:MeteorDebrisCache?=nil)->F {
        var flash=F.zero
        let time=world.seconds+0.1*(fraction-1)
        hazards(world,time)
        let sandboxFlash=disasterEffects(world,time,eye,debris)
        if world.era==4 { traffic(time,world.impactCraters ?? []) }
        var rng=RNG(seed:421)
        for e in world.effects where e.kind==4 || e.kind==3 {
            let meteor=e.kind==4
            let age=time-Float(e.tick)*0.1-(meteor ? 1.9:0)
            let o=pos(e.p)
            if age<0 {
                let axis=V(-0.34,1,-0.24)
                let q=o+axis*(-age*12+age*age*3)
                oval(q,V(repeating:1.12),rgb(0xff6221),12,16,0.14)
                oval(q+normalize(eye-q)*0.43,V(repeating:0.89),rgb(0x713721),3,14,0.28)
                for j in 0..<95 {
                    let u=Float(j)/95
                    let d=dir(rng.r(0,tau))*rng.r(0.1,1.04)
                    let p=q+axis*u*9+d*(1-u)
                    rod(p,p+axis*rng.r(0.3,2.5),0.16*(1-u),0.02,V(1,0.54-u*0.36,0.02)*(1-u),12,4)
                }
                flash=F(q,0.85)
                continue
            }
            if meteor {
                flash=F(o,7*exp(-age*4.7))
                let size:Float=3.7*(1-smooth(36,100,age))
                if size>0.1 {
                    oval(o,V(size,0.098,size),rgb(0x382c24),3,26,0.1)
                    for j in 0..<35 {
                        let d=dir(Float(j)*2.4)
                        let p=o+d*size*rng.r(0.68,1)
                        oval(p,V(0.49,rng.r(0.12,0.54),0.42)*size*0.22,stone*0.42,3,8,0.25)
                    }
                }
            }
            if age<7 {
                let power:Float=meteor ? 1:0.62
                for _ in 0..<104 {
                    let d=dir(rng.r(0,tau))
                    let v=rng.r(2,11)*power
                    let height=age*v-4.9*age*age
                    if height>0 {
                        let p=o+d*age*rng.r(0.3,4.4)*power+up*height
                        oval(p,V(repeating:rng.r(0.05,0.24)),stone*0.65,3,6,0.3)
                    }
                }
                for _ in 0..<42 {
                    let d=dir(rng.r(0,tau)), speed=rng.r(0.65,2.7), life=rng.r(3,7)
                    let p=o+d*speed*sqrt(age+0.03)*power+up*(0.3+age*rng.r(0.33,1.25))*power
                    let size=(0.43+sqrt(age)*0.97)*power*(1-smooth(life*0.54,life,age))
                    if size>0.01 { oval(p,V(repeating:size),rgb(0x9e8467),17,9,0.17) }
                }
            }
        }
        if world.rain {
            for _ in 0..<1700 {
                let p=eye+V(rng.r(-18,18),rng.r(-12,12),rng.r(-18,18))-up*((time*10).truncatingRemainder(dividingBy:24))
                let q=V(p.x,p.y+(p.y<eye.y-12 ? 24:0),p.z)
                // Cap the angle a streak covers as it passes the lens. Leave distant rain visible.
                let d=simd_distance(q,eye)
                let strength=smooth(1.15,4.45,d)
                guard strength>0.01 else {continue}
                let streak=min(0.21,d*0.026)*strength
                let width=min(0.0065,d*0.00063)*strength
                blade(q,q+V(0.113,1,0)*streak,east*width,rgb(0xb0bfca),0)
            }
        }
        return sandboxFlash.w > flash.w ? sandboxFlash : flash
    }
}
