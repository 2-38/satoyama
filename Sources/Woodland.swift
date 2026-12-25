import Foundation
import simd

extension Mesh {
    // Irregular, seeded woodland, including the corridors that will eventually
    // hold streets. Clear only the parcel in use, retain adjacent stands.
    func woodland(_ j:Int,_ world:World,_ paths:Footpaths?,_ paving:Paving.Plan?) -> [P] {
        let center=lotCenter(j)
        var rng=world.landRandom(j+90)
        // Keep the sequence of plant positions stable when foot traffic
        // clears a particular patch. Restore only the geometry, never RNG.
        func clear(_ p:P,_ distance:Float) -> Bool {
            if paving?.removesPlant(p,distance)==true {return true}
            return paths?.removesPlant(p,distance) ?? false
        }
        func clip(_ v0:Int,_ i0:Int,_ p0:Int) {
            parts.removeSubrange(p0...)
            v.removeSubrange(v0...)
            i.removeSubrange(i0...)
        }
        let northern=world.setting.terrain==2
        func floor(_ q:P) -> V {V(q.x,world.terrainGround(q),q.y)}
        let w:Float=j<12 ? 4.01:4.5
        var roots=[P]()
        let moss=rgb(northern ? 0x587545:0x6a8335)
        let canopy=[0x95a541,0x55813b,0x708f34,0x99ad56,0x4b7835,0x9b792d]
        let pattern=Float(world.setting.seed%1007)*0.046
        let grove=sin(center.x*0.14+pattern)+cos(center.y*0.18+pattern*0.82)
        let count=Int(rng.r(0.9,3.1)+(grove+1)*0.88)
        for _ in 0..<max(0,count) {
            let p=center+P(rng.r(-w+0.9,w-0.9),rng.r(-3.1,3.1))
            guard abs(p.x)>5.2,bank(p)>3.45,!roots.contains(where:{distance($0,p)<1.93}) else {continue}
            roots.append(p)
            let v0=v.count,i0=i.count,p0=parts.count
            let roll=rng.r(),h=rng.r(3.85,9.8)
            let vPos=floor(p)
            if roll<(northern ? 0.64:0.42) {
                cedar(vPos,h,&rng,true)
            } else {
                let tone=canopy[Int(rng.r(0,Float(canopy.count)))]
                maple(vPos,h/7.4,rgb(tone),&rng)
            }
            for k in 0..<5 {
                let d=dir(Float(k)*2.4+roll)
                rod(vPos+up*0.24,vPos+d*rng.r(0.28,0.72)-up*0.04,0.10,0.028,bark,23,4)
            }
            if world.sculptBlocksVegetation(p) {clip(v0,i0,p0)}
        }
        for _ in 0..<19 {
            let p=center+P(rng.r(-w,w),rng.r(-4.95,4.95))
            guard abs(p.x)>3.9,bank(p)>2.81 else {continue}
            let v0=v.count,i0=i.count,p0=parts.count
            let unit=rng.r(0.19,0.56),q=floor(p)
            if rng.r()<0.45 {
                let col=moss*rng.r(0.76,1.14)
                foliage(q+up*unit*0.64,V(unit,unit*0.74,unit)*1.36,col,15,&rng)
            } else if rng.r()<0.54 {
                rock(q,V(unit,unit*0.6,unit*1.18),stone*rng.r(0.76,1.14),0.45,3)
            }
            if clear(p,unit*0.81) || world.sculptBlocksVegetation(p) {clip(v0,i0,p0)}
        }
        for _ in 0..<235 {
            let p=center+P(rng.r(-w,w),rng.r(-5,5))
            guard abs(p.x)>3.72,bank(p)>2.65 else {continue}
            let v0=v.count,i0=i.count,p0=parts.count
            let bankGrass=sin(p.x*0.8+p.y*1.3)+sin(p.y*2.1-pattern)
            if rng.r()<0.21-0.2*bankGrass {continue}
            let h=rng.r(0.1,0.36)*(1+0.21*bankGrass)
            let lift=world.terrainDisplacement(p)
            grasses(p,h,&rng,lift:lift)
            if instanced && bank(p)>2.7 && !clear(p,0.16) {
                var s=RNG(seed:rng.seed ^ 0xb8bb53e70b66eb37)
                groundcover(p,0.81+0.16*bankGrass,0.5+0.24*bankGrass,&s,false,lift:lift)
            }
            if bankGrass>0.53 && rng.r()<0.21 {
                let c=rgb(grove>0.36 ? 0xf0d784:0xe3d4d0)
                let root=floor(p)
                for _ in 0..<3 {
                    let tip=root+V(rng.r(-0.15,0.15),rng.r(0.24,0.48),rng.r(-0.15,0.15))
                    let stem=tip-root
                    let angle=atan2(stem.x,stem.z)
                    rod(root,tip,0.0034,0.0016,moss,4,5)
                    if instanced {blossom(tip,0.032,angle,0.65,c)}
                    else {oval(tip,V(0.035,0.021,0.035),c,4,5,0.17)}
                }
            }
            if clear(p,0.08) || world.sculptBlocksVegetation(p) {clip(v0,i0,p0)}
        }
        // Damp woodland ferns clustering naturally in riverside groves (independent RNG stream).
        // Derive a per-candidate appearance RNG before clearance checks so skipping one fern
        // (for a new path or sculpt) never shifts subsequent fern positions or looks.
        if instanced {
            var fernRng = RNG(seed: (world.setting.seed &* 0x9e3779b97f4a7c15) ^ UInt64(j &* 131 + 17))
            for k in 0..<18 {
                let p = center + P(fernRng.r(-w, w), fernRng.r(-4.8, 4.8))
                var lookRng = RNG(seed: fernRng.seed ^ UInt64(k &+ 1) &* 0x9e3779b97f4a7c15)
                let bd = bank(p)
                guard abs(p.x) > 3.65, bd > 2.25, bd < 7.8 else { continue }
                guard !clear(p, 0.38), !world.sculptBlocksVegetation(p) else { continue }
                let scale = lookRng.r(0.72, 1.32) * (1.10 - 0.08 * smooth(2.5, 7.5, bd))
                placeWoodlandFern(p, scale, &lookRng, lift: world.terrainDisplacement(p))
            }
        }
        return roots
    }

    // A temporary lean-to built from three forked poles and strips of
    // thatch, never present before the first residents arrive.
    func camp(_ p:P) {
        pose(pos(p),p.y>0 ? .pi:0)
        var rng=RNG(seed:532)
        for side:Float in [-1,1] {
            for z:Float in [-1,1] {
                rod(V(1.34*side,0,z),V(-0.17*side,1.98,z),0.077,0.036,bark,23,6)
            }
            for k in -23...23 {
                let z=Float(k)*0.056
                let top=V(0,1.82,z)
                let end=V(1.48*side,rng.r(0.01,0.1),z)
                rod(top,end,0.063,0.052,rgb(0xa57d46)*rng.r(0.69,1.23),2,5)
            }
        }
        rod(V(0,1.85,-1.52),V(0,1.85,1.49),0.081,0.075,bark,23)
        for k in 0..<9 {
            let loc=south*2.34+dir(Float(k)*tau/9)*0.42+east*1.87
            rock(loc,V(0.16,0.13,0.13),stone*rng.r(0.61,1.14),0.27,3)
        }
        for k in 0..<6 {
            let p=south*2.34+east*1.87
            rod(p+dir(Float(k)*tau/6)*0.26,p+up*0.35,0.06,0.039,bark*0.53,23,5)
        }
        pose()
    }
}
