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
                    let root=pos(w.site(j))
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

extension Mesh {
    func disasterEffects(_ world: World, _ time: Float, _ eye: V, _ debris: MeteorDebrisCache?=nil) -> F {
        var flash=F.zero
        for event in world.effects {
            guard let kind=DisasterKind(rawValue:event.kind) else { continue }
            let age=max(0,time-Float(event.tick)*0.1)
            let origin=pos(event.p)
            let distance=simd_distance(origin,eye)
            if let view=plumageView {
                let bounds:Float
                switch kind {
                case .tsunami: bounds=64
                case .meteor: bounds=age<2 ? 52:18
                case .heavyMeteor, .giantMeteor: bounds=age<2 ? 87:kind.previewRadius*1.8
                case .explosion: bounds=18
                }
                let delta=origin-view.eye
                if !view.sees(delta,dot(delta,view.direction),bounds) { continue }
            }
            let light: F
            switch kind {
            case .explosion:
                light=disasterBurst(origin,age,false,distance,event.tick)
            case .meteor:
                let impactAge=age-0.1*Float(DisasterKind.meteorImpactTick)
                if impactAge<0 {
                    light=fallingMeteor(origin,impactAge,distance)
                } else {
                    meteorScar(origin,impactAge,distance,event.tick)
                    light=disasterBurst(origin,impactAge,true,distance,event.tick)
                }
            case .heavyMeteor, .giantMeteor:
                let size: Float = kind == .heavyMeteor ? 1.8 : 2.65
                let impact = event.tick + DisasterKind.meteorImpactTick
                let impactAge = time - 0.1 * Float(impact)
                if world.tick < impact {
                    light = fallingMeteor(origin, impactAge, distance, size: size)
                } else {
                    // The transient and the crater switch on the same committed simulation tick.
                    light = disasterBurst(origin, max(0, impactAge), true, distance, event.tick,
                                          strength: 1.27 * size, terrain: world)
                }
            case .tsunami:
                sandboxWave(event.p,age,distance,world.tide)
                light = .zero
            }
            if light.w>flash.w { flash=light }
        }
        if world.impactCraters?.isEmpty == false { (debris ?? MeteorDebrisCache()).draw(self,world,time,eye) }
        return flash
    }

    private func disasterRing(_ origin: V, _ radius: Float, _ width: Float,
                              _ color: V, _ segments: Int, gaps: Bool=false, terrain: World?=nil) {
        let first=start
        for j in 0...segments {
            let d=dir(Float(j)*tau/Float(segments))
            for r in [radius-width,radius+width] {
                let p=origin+d*r
                let point=P(p.x,p.z)
                let height=terrain?.impactFloor(point) ?? max(-0.07,floorY(point))
                add(V(p.x,height+0.08,p.z),up,color,12)
            }
            if j>0 && (!gaps || j%4 != 0) {
                let k=first+UInt32(j*2)
                face(k-2,k-1,k+1,k)
            }
        }
    }

    private func fallingMeteor(_ origin: V, _ age: Float, _ distance: Float, size: Float=1) -> F {
        let axis=normalize(V(-0.52,0.76,-0.35))
        let lift = -age*(11-age*6)
        let point=origin+axis*lift*sqrt(size)+up*0.65*size
        let detail=distance<45
        let range=0.91+0.11*sin(age*51)
        oval(point,V(1.03,0.82,1.09)*range*size,rgb(0xff6c24),12,detail ? 14:10,0.20)
        // The hot envelope leaves the dark, tumbling core visible on approach.
        oval(point-axis*0.45*size,V(0.48,0.62,0.53)*size,rgb(0x382922),3,detail ? 10:6,0.24)
        var rng=RNG(seed:421)
        let count=detail ? 62:30
        for j in 0..<count {
            let u=Float(j)/Float(count)
            let d=dir(rng.r(0,tau))*rng.r(0.25,1.55)
            let growth=0.42+u*0.94
            let p=point+(axis*(0.6+u*13.2)+d*growth+up*(u*u*1.7))*size
            let tail=axis*(0.32+rng.r(0.1,1.5)*growth)*size
            let color=V(1,0.51-u*0.35,0.032)*(1-u*0.86)
            rod(p,p+tail,(0.19*(1-u)+0.017)*size,0.009*size,color,12,4)
            if j%5==0 {
                let r=(0.28+0.64*u)*rng.r(0.8,1.24)*size
                oval(p,V(r,r*0.78,r),rgb(0x76675f)*0.81,17,6,0.19)
            }
        }
        let pulse=0.55+0.26*sin(age*17)
        disasterRing(origin,(2.7-age*1.35)*size,0.055*size,rgb(0xff923b)*pulse,44,gaps:true)
        return F(point,0.4*size)
    }

    private func meteorScar(_ origin: V, _ age: Float, _ distance: Float, _ tick: Int) {
        let visibility=1-smooth(46,90,age)
        guard visibility>0.06 else { return }
        let size=3.35*sqrt(visibility)
        let count=distance<40 ? 36:20
        let first=start
        var rng=RNG(seed:UInt64(truncatingIfNeeded:tick) &+ 459)
        var rocks=[(V,V)]()
        for j in 0...count {
            let phase=Float(j%count)*tau/Float(count)
            let heading=dir(phase)
            let radius=size*(1+0.12*sin(phase*7)+0.06*cos(phase*13))
            for (radius,height,color) in [
                (Float(0),Float(0.022),rgb(0x231d19)),
                (radius*0.80,Float(0.039),rgb(0x33221a)),
                (radius*0.94,Float(0.19),rgb(0x493327)),
                (radius,Float(0.034),rgb(0x554537))
            ] {
                let p=origin+heading*radius
                add(V(p.x,floorY(P(p.x,p.z))+height,p.z),up,color,3)
            }
            if j>0 {
                let k=first+UInt32(j*4)
                for i in 0..<3 {
                    let v=k+UInt32(i)
                    face(v-4,v-3,v+1,v)
                }
            }
            if j<count && j%2==0 {
                let p=origin+heading*radius*rng.r(0.80,1.12)
                let rock=V(rng.r(0.16,0.43),rng.r(0.10,0.25),rng.r(0.13,0.38))*visibility
                rocks.append((V(p.x,floorY(P(p.x,p.z))+rock.y*0.48,p.z),rock))
            }
        }
        // Keep the indexed rings contiguous before emitting independent rocks.
        for (p,rock) in rocks { oval(p,rock,stone*0.52,3,6,0.28) }
    }

    private func disasterBurst(_ origin: V, _ age: Float, _ meteor: Bool, _ distance: Float, _ tick: Int,
                               strength: Float?=nil, terrain: World?=nil) -> F {
        guard age<10 else { return .zero }
        let scale: Float=strength ?? (meteor ? 1.55:1)
        let detail=distance<50
        var rng=RNG(seed:UInt64(truncatingIfNeeded:tick) &+ (meteor ? 458:887))
        let pressure=1-smooth(0.12,0.74,age)
        if pressure>0.01 {
            let radius=(0.37+age*11)*scale
            disasterRing(origin,radius,max(0.015,pressure*0.15),rgb(0xffba73)*pressure*0.63,detail ? 48:28,terrain:terrain)
        }
        let hot=1-smooth(0.27,1.34,age)
        if hot>0.01 {
            let rise=0.48+age*2.35
            let root=origin+up*rise*scale
            let size=(0.71+sqrt(age)*1.75)*scale
            oval(root,V(size,size*0.81,size),rgb(0xffaf4b)*(0.72*hot),12,detail ? 14:10,0.22)
            for _ in 0..<(detail ? 15:8) {
                let offset=dir(rng.r(0,tau))*rng.r(0.33,1.01)+up*rng.r(-0.29,0.69)
                let radius=rng.r(0.25,0.72)*size
                let color=V(1,rng.r(0.18,0.53),0.025)*hot*rng.r(0.46,0.82)
                oval(root+offset*size,V(radius,radius*0.9,radius),color,12,8,0.23)
            }
        }
        // Independent streams keep the same curls and trajectories as the flash expires.
        rng=RNG(seed:UInt64(truncatingIfNeeded:tick) &+ 576)
        let count=detail ? 54:26
        if age<3.7 && terrain==nil {
            for j in 0..<count {
                let heading=dir(rng.r(0,tau))
                let outward=rng.r(0.6,6.9)*scale
                let lift=rng.r(1.8,10.1)*scale
                let size=rng.r(0.037,0.20)*scale
                let burn=rng.r(0.43,1.65)
                let p=origin+heading*(outward*age)+up*(0.42+age*lift-4.5*age*age)
                if p.y<=floorY(P(p.x,p.z)) { continue }
                if age<burn && j%3 != 0 {
                    let trajectory=heading*outward+up*(lift-9*age)
                    let fade=1-smooth(burn*0.62,burn,age)
                    rod(p,p-trajectory*0.055,size*fade,0.007,rgb(0xff7b2d)*fade,12,4)
                } else {
                    oval(p,V(size,size*0.62,size*0.91),stone*0.63,3,6,0.29)
                }
            }
        }
        rng=RNG(seed:UInt64(truncatingIfNeeded:tick) &+ 612)
        for j in 0..<(detail ? 38:22) {
            let headings=dir(rng.r(0,tau))
            let spread=rng.r(0.36,2.65)
            let rise=rng.r(0.38,1.43)
            let delay=rng.r(0.04,0.8)
            let duration=rng.r(4.8,9.1)
            let u=max(0,age-delay)
            let fade=smooth(0.02,0.50,u)*(1-smooth(duration*0.59,duration,u))
            if fade<0.02 { continue }
            let drift=V(u*0.23,0,u*0.15)
            let p=origin+(headings*spread*sqrt(u)+up*(0.41+u*rise)+drift)*scale
            let size=scale*(0.31+sqrt(u)*0.74)*fade
            let color=(j%3==0 ? rgb(0xa79076):rgb(0x665850))*(0.71+0.29*fade)
            oval(p,V(size,size*0.79,size*0.91),color,17,detail ? 8:6,0.27)
        }
        return F(origin+up*0.75,scale*2.9*exp(-age*4.4))
    }

    private func sandboxWave(_ target: P, _ age: Float, _ distance: Float, _ tide: Float) {
        let end=Float(DisasterKind.tsunami.activeTicks)*0.1
        guard age<end else { return }
        let front=DisasterKind.waveFront(at:target,age:age*10)
        let width=DisasterKind.waveHalfWidth
        let travelEnd=Float(DisasterKind.waveTravelEndTick)*0.1
        let envelope=smooth(0,0.9,age)*(1-smooth(travelEnd,end,age))
        guard envelope>0.008 else { return }
        let detail=distance<60
        let columns=detail ? 56:28
        let rows: [Float] = [-10,-6.1,-3.7,-2.3,-1.45,-0.95,-0.61,-0.33,-0.17,0]
        let stride=UInt32(rows.count)
        let first=start
        var spray=[(V,V)]()
        for j in 0...columns {
            let u=Float(j)/Float(columns)*2-1
            let x=target.x+width*u
            let side=1-smooth(0.74,1,abs(u))
            let chop=sin(x*1.84-age*6.1)*0.067+sin(x*3.8+age*3.9)*0.038
            let crest=front-max(0,abs(u)-0.74)*4.7+0.211*sin(x*0.69)+0.113*sin(x*1.78+age*2)
            for (i,offset) in rows.enumerated() {
                let crown=exp(-pow((offset+0.67)*1.07,2))
                let body=smooth(-10,-2.8,offset)*(1-smooth(-0.45,0,offset))
                let z=crest+offset*(0.62+side*0.38)
                let level=tide*(1-smooth(-35,-30,z))-0.09
                let y=level+envelope*side*(0.59*body+1.30*crown+chop)*(1-smooth(-0.21,0,offset))
                let normal=normalize(V(0,1,(i>5 ? 1.20:-0.27)*crown*envelope*side))
                let foam=max(crown*0.94,0.34*body)*side
                let k=first+UInt32(j)*stride+UInt32(i)
                add(V(x,y,z),normal,V(foam,envelope*side,1),26)
                if j>0 && i>0 { face(k-stride-1,k-stride,k,k-1) }
            }
            if j%2==0 && side>0.1 {
                let lift=1.75+0.40*sin(x*2.1-age*9.3)
                let level=tide*(1-smooth(-35,-30,crest))-0.07
                let p=V(x,level+lift*envelope*side,crest-0.46+chop*4)
                let size=(0.19+0.14*sin(x*4.42+age*8.94))*envelope*side
                spray.append((p,V(size,size*0.72,size*1.67)))
            }
        }
        // The wave surface indexes successive columns. Its foam is a separate mesh.
        for (p,size) in spray { oval(p,size,rgb(0xc9ddda),17,6,0.28) }
    }
}
