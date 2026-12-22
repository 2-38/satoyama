import simd
import Foundation

extension Mesh {
    func streets(_ era:Int,_ plan:Paving.Plan?=nil,craters:[ImpactCrater]=[]) {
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
        let road=plan?.parts ?? Paving.slabs
        for part in road.flatMap({$0.outside(craters)}) {
            if instanced {pave(part)}
            else if part.stripe {box(part.center,part.size,rgb(0xd5cfc3))}
            else {box(part.center,part.size,rgb(0x58595a),3)}
        }
        for s:Float in [-1,1] {
            for row in -Paving.rows...Paving.rows {
                let z=Float(row)*10
                for side:Float in [-1,1] {
                    for (k,x) in Paving.lampPositions.enumerated() {
                        if plan?.lit(Paving.lane(s,row),k)==false {continue}
                        let root=V(s*x,0.58,z+Walkway.lampOffset*side)
                        if craters.contains(where:{distance($0.center,P(root.x,root.z))<$0.radius*0.96}) {continue}
                        if instanced {
                            fit(.columnLamp,root+up*1.91,east*(-side),up,south*(-side),V(repeating:1),size:0.741,bounds:2.176)
                            continue
                        }
                        rod(root,root+up*3.7,0.058,0.034,rgb(0x47494c),7)
                        let o=root+up*3.7
                        rod(o,o-south*side*0.72,0.047,0.035,rgb(0x47494c),7)
                        box(o-south*side*0.74,V(0.22,0.135,0.39),rgb(0xffd48a),6)
                    }
                }
            }
        }
    }
}

private extension Paving.Slab {
    func outside(_ craters:[ImpactCrater])->[Self] {
        let alongX=size.x>size.z
        let along=alongX ? center.x:center.z
        let across=alongX ? center.z:center.x
        let span=alongX ? size.x:size.z
        let width=alongX ? size.z:size.x
        var spans=[(along-span*0.5,along+span*0.5)]
        var cut=false
        for crater in craters {
            let q=alongX ? crater.center.x:crater.center.y
            let r=alongX ? crater.center.y:crater.center.x
            let clearance=max(0,abs(r-across)-width*0.5)
            let radius=crater.radius*0.96
            guard clearance<radius else {continue}
            let chord=sqrt(radius*radius-clearance*clearance)
            let low=q-chord,high=q+chord
            spans=spans.flatMap { a,b -> [(Float,Float)] in
                guard a<high,b>low else {return [(a,b)]}
                cut=true
                return [(a,min(b,low)),(max(a,high),b)].filter{$0.1-$0.0>0.025}
            }
        }
        if !cut {return [self]}
        return spans.map { a,b in
            let c=(a+b)*0.5
            let location=alongX ? V(c,center.y,center.z):V(center.x,center.y,c)
            let extent=alongX ? V(b-a,size.y,size.z):V(size.x,size.y,b-a)
            return Paving.Slab(center:location,size:extent,stripe:stripe)
        }
    }
}

/// The lane is a short cul-de-sac. Keep the driver's heading and reverse
/// out. Do not rotate a three metre body through the verge at a dead end.
/// The logical vehicle and the walking permissions remain part of replay.
struct MotorPose {
    let p:P, yaw:Float, turn:Float, speed:Float, brake:Float, reverse:Float
    let model:Int
    static func axles(_ model:Int)->P {
        model==0 ? P(-0.808,1.097):P(-1.096,1.096)
    }
    // Metres to shift at the hips, signed in the road's across direction.
    // Leave the foot targets and archive coordinates intact. Approach
    // and release depend on the mirror's position, including in reverse.
    static let clearance:Float=0.066
    static func room(_ a:Person,_ t:Float,_ plan:Paving.Plan?)->Float {
        guard a.atCup==nil,a.trip==nil,a.crossing==nil,abs(a.p.x)>2.5 else {return 0}
        let row=Int(round(a.p.y/10))
        let curb=a.p.y-Float(row)*10
        guard abs(row)<=3,abs(curb)>0.07,abs(curb)<1.47 else {return 0}
        let lane=(row+3)*2+(a.p.x<0 ? 0:1)
        guard plan?.permitsCar(lane) != false else {return 0}
        let car=MotorPose(lane,t)
        let handle:Float=car.model==0 ? 1.308:car.model==2 ? 1.133:0.640
        let space=abs(car.p.x+copysign(handle,car.p.x)-a.p.x)
        let reach=1-smooth(0.76,3.16,space)
        let shore=smooth(0.07,0.89,abs(curb))*(1-smooth(1.282,1.47,abs(curb)))
        return copysign(Self.clearance*reach*shore,curb)
    }
    init(_ j:Int,_ time:Float) {
        let road=Car(j,time)
        let z=abs(road.p.x)-7.4
        let incoming=min(z,Car.leg-z)
        let L:Float=1.125
        let t=sat(incoming/L)
        // A C1 join with the old constant-speed section. Its maximum
        // displacement is 4L/27, inside the original clearance.
        let lag=L*t*(1-t)*(1-t)
        let travel=z+(z<Car.leg*0.5 ? -lag:lag)
        model=j%3
        yaw=(j%2==0 ? -1:1)*Float.pi*0.5
        let outward=road.yaw*yaw>0
        p=Car.position(j,travel)
        speed=3.7*(4*t-3*t*t)*(outward ? 1:-1)
        brake=(outward ? smooth(Car.leg-2.4,Car.leg-0.05,z):1-smooth(0.05,2.4,z))
        reverse=outward ? 0:1
        turn=travel/RoadWheel.loaded(model==0)+Float(j)*3.179
    }
}
extension Mesh {
    func traffic(_ t:Float,_ craters:[ImpactCrater]=[]) {
        for j in 0..<14 where paving?.permitsCar(j) != false {
            let road=MotorPose(j,t)
            if craters.contains(where:{distance($0.center,road.p)<$0.radius+1.0}) {continue}
            pose(V(road.p.x,RoadWheel.floor,road.p.y),road.yaw)
            let truck=road.model==0
            let wheels=MotorPose.axles(road.model)
            let color=rgb([0x923c32,0xeae1cf,0x375269,0xc2c4c1,0x487366,0xadbac2][j%6])
            let scale=RoadWheel.scale(truck)
            let height=RoadWheel.loaded(truck)
            for s:Float in [-1,1] {
                let angle=road.turn
                let normal=V(0,cos(angle),sin(angle))
                let tangent=V(0,-sin(angle),cos(angle))
                for z in [wheels.x,wheels.y] {
                    let p=V(s*(truck ? 0.644:0.646),height,z)
                    fit(truck ? .piercedWheel:.castWheel,p,east*s*scale.x,normal*scale.y,tangent*scale.z,
                        V(repeating:1),size:0.556,bounds:0.307)
                }
            }
            fit(road.model==0 ? .carrier:road.model==1 ? .hatch:.minibus,
                .zero,east,up,south,color,size:1.76,bounds:2.53,phase:Float(j),
                wind:road.brake,offset:road.reverse,info:road.speed)
            fit(road.model==0 ? .carrierGlass:road.model==1 ? .hatchGlass:.busGlass,
                .zero,east,up,south,color,size:1.76,bounds:2.53,phase:Float(j))
        }
        pose()
    }
}
