import simd
import Foundation
extension Mesh {
    func effects(_ world:World,_ fraction:Float,_ eye:V,_ debris:MeteorDebrisCache?=nil)->F {
        var flash=F.zero
        let time=world.seconds+0.1*(fraction-1)
        hazards(world,time)
        let sandboxFlash=disasterEffects(world,time,eye,debris)
        if let bursts=world.terrainSculpt?.bursts,!bursts.isEmpty {
            sculptEffects(world,bursts,time)
        }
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

    func sculptEffects(_ world: World, _ bursts: [SculptBurst], _ time: Float) {
        for (idx, b) in bursts.enumerated() {
            let age = time - Float(b.tick) * 0.1
            guard age >= 0 && age < 0.85 else { continue }
            var rng = RNG(seed: UInt64(b.tick &* 2654435761) ^ UInt64(idx &* 97 + 13))
            let baseY = world.terrainGround(b.p)
            let origin = V(b.p.x, baseY + 0.02, b.p.y)
            let span = min(1.85, max(0.45, b.radius * 0.52))
            // Fine realistic river gravel grains & sand flicks (small, fast-settling arcs; no floating balls).
            let pebbleCount = b.mode == .smooth ? 6 : 14
            for _ in 0..<pebbleCount {
                let d = dir(rng.r(0, tau))
                let vx = rng.r(0.28, 1.25) * (0.55 + 0.25 * span)
                let vy = rng.r(0.55, 1.55) * (b.mode == .dig ? 1.05 : 0.78)
                let radial = rng.r(0.03, span * 0.48)
                let baseR = rng.r(0.005, 0.015)
                let shade = rng.r(0.72, 1.18)
                let h = age * vy - 6.8 * age * age
                guard h > -0.04 else { continue }
                let pos = origin + d * (radial + age * vx) + up * max(0.0, h)
                let r = baseR * (1 - smooth(0.32, 0.65, age))
                guard r > 0.002 else { continue }
                let tint = b.wet ? rgb(0x46423c) * shade : rgb(0x7c6e5c) * shade
                oval(pos, V(r * 1.22, r * 0.72, r * 0.95), tint, 3, 5, 0.22)
            }
            // Crisp fine water splash streaks (when wet) or tiny subtle low-hugging earth flecks (when dry).
            let splashCount = b.wet ? 16 : (b.mode == .smooth ? 4 : 8)
            for _ in 0..<splashCount {
                let d = dir(rng.r(0, tau))
                let speed = rng.r(0.35, 1.35) * (0.5 + 0.3 * span)
                let life = b.wet ? rng.r(0.28, 0.56) : rng.r(0.26, 0.48)
                let liftRate = b.wet ? rng.r(0.85, 1.85) : rng.r(0.38, 0.85)
                let radial = rng.r(0.03, span * 0.46)
                let sizeRand = b.wet ? rng.r(0.004, 0.011) : rng.r(0.006, 0.014)
                guard age < life else { continue }
                let frac = age / life
                let rise = age * liftRate - (b.wet ? 5.8 : 4.2) * age * age
                guard rise > -0.02 else { continue }
                let pos = origin + d * (radial + speed * age) + up * max(0.008, rise)
                let size = sizeRand * (1 - smooth(0.45, 1.0, frac))
                guard size > 0.0018 else { continue }
                if b.wet {
                    let velDir = normalize(d * speed + up * (liftRate - 11.6 * age))
                    let side = normalize(cross(velDir, up + east * 0.01)) * size
                    blade(pos - velDir * (size * 1.6), pos + velDir * (size * 2.2), side, rgb(0xdcf5f7), 0)
                } else {
                    oval(pos, V(size * 1.1, size * 0.75, size), rgb(0x8e7960), 3, 5, 0.14)
                }
            }
        }
    }
}
