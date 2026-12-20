import MetalKit

// Move the eye in world space. Orbit interpolation cuts across the eaves when
// the subjects change banks. Enter via the river and the middle of the street.
extension Game {
    var conversationLens:ConversationLens {
        ConversationLens(renderer:renderer,bounds:bounds,testing:testing,reduceMotion:reduceMotion)
    }
    func followConversation(_ w:World,_ old:Camera,_ dt:Float)->Camera {
        conversationLens.followConversation(w,old,dt)
    }
}

// Shared framing for the player's view and the windowless replay studies.
struct ConversationLens {
    let renderer:Renderer,bounds:CGRect
    let testing:Bool,reduceMotion:Bool
    func observeDelivery(_ w:World)->Camera? {
        guard let c=w.council,c.answer.silent != true,let a=w.people.first(where:{$0.identity==c.meeting.helper}),let b=w.people.first(where:{$0.identity==c.meeting.receiver}) else {return nil}
        if c.meeting.rendezvous != nil {
            if c.phase==11 {return Camera(center:pos(c.meeting.site)+up,yaw:-0.23,pitch:0.58,radius:17)}
            let d=min(13,distance(a.p,b.p))
            let p=pos(a.p)*0.5+pos(b.p)*0.5
            let yaw:Float=c.phase==13 ? (p.x>0 ? -0.81:0.81):0
            if c.phase==10 || c.phase==15 {
                let side:Float=p.x>0 ? -1.58:1.58
                let facing:Float=p.z<0 ? 0:.pi
                let along=abs(a.p.x-b.p.x)>abs(a.p.y-b.p.y)
                return Camera(center:p+up,yaw:along ? facing:side,pitch:0.49,radius:2.9+d*0.72)
            }
            return Camera(center:p+up,yaw:yaw,pitch:0.24+min(0.43,d*0.043),radius:2.86+d*0.91)
        }
        let span=distance(a.p,b.p)
        let p=c.selfService ? pos(b.p):c.phase==8 ? pos(a.p):pos(a.p)*0.58+pos(b.p)*0.42
        let direction:Float=p.z<0 ? 0:Float.pi
        if c.phase==3 || c.phase==4 {
            let tangent=atan2(b.p.x-a.p.x,b.p.y-a.p.y)
            let side=tangent+Float.pi*0.5
            let yaw=side+(cos(side)*p.z>0 ? Float.pi:0)
            return Camera(center:p+up*1.04,yaw:yaw,pitch:0.315,radius:c.phase==3 ? 1.46:1.89)
        }
        let along:Float=p.x>0 ? -1.57:1.57
        let close=c.selfService || c.phase==8
        return Camera(center:p+up*0.96,yaw:close ? direction:along,pitch:close ? 0.60:0.62,radius:close ? 2.45:2.86+0.75*span)
    }
    func followConversation(_ w:World,_ old:Camera,_ dt:Float)->Camera {
        guard let job=w.council,let desired=observeDelivery(w),
              let a=w.people.first(where:{$0.identity==job.meeting.helper}),
              let b=w.people.first(where:{$0.identity==job.meeting.receiver}) else {return old}
        if job.complete && w.tick-job.at>24 {return old}
        let predict = !(testing && CommandLine.arguments.contains("--prior-lens"))
        let separate = predict && !(testing && CommandLine.arguments.contains("--flat-focus"))
        let visibility=ConversationView(w,a,b,renderer.fraction)
        let x=w.footing(a.p),y=w.footing(b.p)
        let along:Float=desired.center.x<0 ? 1.57:-1.57
        var target=desired.center
        let close=job.phase==3 || job.phase==4
        if !close && job.phase != 8 && job.phase != 11 {
            target=(x+y)*0.5+up*1.15
        }
        let talk=job.phase==10 || job.phase==0
        if talk {
            let h1=w.resident(a)?.stature(w.familyTime) ?? 1,h2=w.resident(b)?.stature(w.familyTime) ?? 1
            target=(x+y)*0.5+up*((h1+h2)*0.762)
        }
        let houses=w.lots.indices.compactMap{HomeEnvelope(w,$0)}
        func blocked(_ p:V)->Bool {
            if abs(p.x)>3.85 && abs(p.z)>1.15 && abs(p.x)<31 {
                let key=P(p.x,p.z)
                for j in w.lots.indices {
                    let q=abs(key-w.site(j))
                    if q.x>4.16 || q.y>3.87 {continue}
                    if let house=HomeEnvelope(w,j) {
                        if q.x<house.halfX+0.2 && q.y<house.halfZ+0.2 && p.y<house.top+0.2 {return true}
                        continue
                    }
                    switch w.lots[j].use {
                    case .tower: return p.y<39
                    case .flat: return p.y<16
                    case .home,.shop,.mill:
                        if p.y<2.55 && (q.y>3.36 || q.x>3.63) {continue}
                        return p.y<7
                    default: continue
                    }
                }
            }
            if p.y>1.9 && p.y<8 {
                for q in [P(-3.3,-4.5),P(3.4,9.4),P(2.7,-12),P(-2.9,14)] {
                    if distance(P(p.x,p.z),q)<2.75 {return true}
                }
            }
            return false
        }
        func clear(_ v:V,_ dest:V)->Bool {
            if houses.contains(where:{$0.firstHit(from:v,to:dest) != nil}) {return false}
            for k in 1...12 where blocked(v+(dest-v)*(Float(k)/12)) {return false}
            return true
        }
        var goal=desired.eye
        if job.phase==11 {
            goal=V(0,9.8,0)
            if separate {
                // Between the invitation and the walk, show the bridge and
                // both neighbourhoods. The camera is over the river, looking
                // along it, before the walkers start to approach each other.
                let span=distance(x,y)
                let amount=smooth(6.8,11.5,span)
                let midpoint=(x+y)*0.5+up*1.15
                target=desired.center+(midpoint-desired.center)*(0.58*amount)
                let height=max(13,4+span*0.94,3+distance(midpoint,desired.center))
                let high=V(0,target.y+height,target.z+height*0.53)
                goal+=(high-goal)*amount
            }
        } else {
            let dx=abs(x.x-y.x)
            let approach = separate && job.phase==12
            let aspect=max(0.4,Float(bounds.width/max(1,bounds.height)))
            // The meeting may start with the two walkers more than a street
            // apart. Fit both from feet to crown, with room for their stride.
            let focal=Camera().vp(aspect).columns.1.y
            func fit(_ direction:V,_ shoulders:Bool=false)->Float {
                let across=normalize(cross(up,direction))
                let vertical=cross(direction,across)
                var radius:Float=0
                for point in [shoulders ? visibility.markers[1]:x,
                              shoulders ? visibility.markers[4]:y,
                              visibility.markers[0]+up*0.18,visibility.markers[3]+up*0.18] {
                    let offset=point-target
                    let half=max(abs(dot(offset,across))/aspect,abs(dot(offset,vertical)))
                    radius=max(radius,dot(offset,direction)+(half+0.16)*focal/0.78)
                }
                return radius
            }
            let spread=talk ? max(1.29,0.69+distance(x,y)*0.82):close ? desired.radius:min(10,max(2.58,2.23+distance(x,y)*0.78))
            let side:Float=target.z>0 ? .pi:0
            var best:Float=Float.infinity
            let normal=atan2(x.x-y.x,x.z-y.z)+Float.pi/2
            let near=normal+(dot(dir(normal),old.eye-target)>0 ? 0:Float.pi)
            let walking=job.phase==13
            let shoulder=along+(target.x<0 ? 0.42:-0.42)
            var views=walking ? [shoulder,along,along-0.21,side]:talk ? [near,near+0.34,near-0.34,near+Float.pi,along,side]:[desired.yaw,along,along-0.32,along+0.32,side,side+0.53,side-0.53]
            let measured=predict && (talk || walking || job.phase==12 || close)
            if measured {
                views += [near-0.59,near+0.59,near+Float.pi-0.35,near+Float.pi+0.35,along+0.60,along-0.60,old.yaw]
            }
            if separate && talk {
                // In a narrow street the two sides of the pair can have
                // entirely different backgrounds. Include smaller adjustments
                // that keep both speakers in profile.
                views += [near-0.18,near+0.18,near-0.48,near+0.48,near-0.73,near+0.73,near-0.86,near+0.86,near-0.96,near+0.96]
            }
            let brim = talk && separate && w.era<3 && [a,b].contains { w.resident($0)?.female == false && (w.resident($0)?.age(w.familyTime) ?? 0)>20 }
            let pitchChoices:[Float] = !separate ? [0.025,0.16,0.28] :
                (brim ? [-0.045,0.06,0.14,0.225,0.345] : [0.025,0.14,0.28,0.43,0.55,0.695,0.81])
            for (index,yaw) in views.enumerated() {
                for elevation:Float in (walking ? [0.23,0.51,0.85]:talk ? pitchChoices:[desired.pitch,0.79,1.08]) {
                    let direction=dir(yaw)*cos(elevation)+up*sin(elevation)
                    var radius=approach ? max(spread,fit(direction)):spread
                    if talk && separate && brim {
                        // Keep only a chest-up two-shot for nearby listeners,
                        // allow the brim and the nearer face some headroom.
                        let forward=abs(dot(direction,x-y))
                        let closer=spread-min(0.36,forward*0.41)
                        radius=max(1.08,closer)
                    }
                    if talk && separate && aspect<1.5 {
                        radius=max(radius,fit(direction,true))
                    }
                    let v=target+direction*radius
                    var cost=Float(index)*0.19+abs(elevation-(talk ? 0.025:desired.pitch))+0.1*distance(v,old.eye)
                        + (dx>0.55 && abs(sin(yaw))>0.91 ? 1.1:0)
                    if measured {
                        let distanceCost=distance(v,old.eye)
                        let angle=abs(dot(normalize(v-target),normalize(x-y+east*0.0001)))
                        let penalty=visibility.score(v,traffic:separate,background:separate && talk)
                        cost=0.018*Float(min(9,index))+abs(elevation-(talk ? 0.09:0.37))
                        cost+=distanceCost*(reduceMotion ? 0.55:0.30)+min(1.6,penalty)*0.36+penalty*1.3
                        if approach {cost+=max(0,radius-spread)*0.26}
                        cost+=max(0,angle-(talk && separate ? 0.79:0.60))*(walking ? 3.8:6)
                        if talk && separate {
                            if brim {
                                cost+=4*max(0,elevation-0.11)
                                cost+=1.55*(1-smooth(1.35,1.70,distance(x,y)))*visibility.middle(v,target,aspect)
                            }
                            let turn=dot(dir(yaw),dir(near))
                            // Keep the established side of the conversation.
                            let swing = abs(atan2(sin(yaw-old.yaw),cos(yaw-old.yaw)))
                            if old.radius < 4.4 && turn < -0.25 {cost += 8}
                            cost += max(0,0.565-abs(turn))*14
                            cost += swing*(reduceMotion ? 1.05 : 0.69)
                            if old.radius < 4.4 && swing>1.1 {cost+=1.3}
                        }
                        if distanceCost>1.0 && !clear(old.eye,v) {cost+=4.0}
                    } else if (talk || walking) && w.people.contains(where:{ person in
                        if person.identity==a.identity || person.identity==b.identity || person.species != 0 {return false}
                        let p=w.footing(person.p)+up*1.48
                        let u=dot(p-v,target-v)/length_squared(target-v)
                        return u>0 && u<0.94 && distance(v+(target-v)*u,p)<0.43
                    }) {continue}
                    if cost>=best || blocked(v) {continue}
                    guard clear(x+up*1.44,v),clear(y+up*1.44,v),clear(target,v) else {continue}
                    best=cost;goal=v
                }
            }
            if !best.isFinite {goal=talk ? V(target.x+sin(along)*spread,target.y+0.05,0):V(target.x,3.6,0)}
        }
        let origin=old.eye
        if !clear(origin,goal) {
            goal=abs(origin.z)>1.12 ? V(0,max(4,origin.y),0):V(goal.x,goal.y,0)
        }
        let t=1-exp(-min(0.06,dt)*(predict && reduceMotion ? 2.6:4.5))
        let point=old.center+(target-old.center)*t
        var next=origin+(goal-origin)*t
        // Follow the shorter orbit rather than dollying through a face
        // when walkers make the opposite side of the pair preferable.
        if predict && (talk || job.phase==13 || job.phase==12 || close) && distance(origin,target)<9 {
            let d=goal-target
            let angle=atan2(d.x,d.z)-old.yaw
            let limit:Float=(reduceMotion ? 0.48:1.32)*min(0.06,dt)
            let yaw=old.yaw+min(limit,max(-limit,atan2(sin(angle),cos(angle))*t))
            let radius=old.radius+(length(d)-old.radius)*t
            let pitch=old.pitch+(asin(d.y/max(0.01,length(d)))-old.pitch)*t
            let orbit=Camera(center:point,yaw:yaw,pitch:pitch,radius:radius).eye
            if !blocked(orbit) {next=orbit}
        }
        if blocked(next) && !blocked(origin) {next=V(origin.x,origin.y+(9-origin.y)*t,origin.z)}
        let v=next-point
        let radius=max(0.35,length(v))
        return Camera(center:point,yaw:atan2(v.x,v.z),pitch:asin(min(0.997,max(-0.7,v.y/radius))),radius:radius)
    }
}

// Approximate the angular coverage of moving bystanders with vertical capsules.
// Read positions and goals only. No speculative world steps or random draws.
struct ConversationView {

    /// The two boxes follow each sill and cabin in Mesh.traffic. A flat
    /// road rectangle alone would miss a passing roof at shoulder height.
    struct Vehicle {
        let chassis,cabin,extent:V
        init(_ road:MotorPose) {
            let base=V(road.p.x,RoadWheel.floor,road.p.y)
            chassis=base+up*0.51
            let rig=road.model==0,bus=road.model==2
            let shift:Float=rig ? 0.976:bus ? -0.05:-0.31
            let rise:Float=rig ? 1.31:bus ? 1.32:1.17
            cabin=base+up*rise+dir(road.yaw)*shift
            extent=V(rig ? 0.722:bus ? 1.59:1.27,rise-0.81,0.694)
        }
        func blocks(_ eye:V,_ point:V) -> Bool {
            let d=point-eye
            func intersects(_ center:V,_ half:V) -> Bool {
                var lo:Float = 0, hi:Float = 1
                for axis in 0..<3 {
                    let p=center[axis]-eye[axis],r=half[axis]
                    if abs(d[axis])<0.00001 {
                        if abs(p)>r {return false}
                    } else {
                        let a=(p-r)/d[axis],b=(p+r)/d[axis]
                        lo=max(lo,min(a,b));hi=min(hi,max(a,b))
                        if lo>hi {return false}
                    }
                }
                return true
            }
            return intersects(chassis,V(1.71,0.41,0.74)) || intersects(cabin,extent)
        }
    }
    static let moments:[Float] = [0,0.40,0.85,1.4,2.1]
    var vehicles = [[Vehicle]]()
    func trafficMask(_ eye:V,_ sample:Int)->Int {
        if vehicles.isEmpty {return 0}
        var mask=0
        for car in vehicles[sample] {
            for (i,mark) in markers.enumerated() where mask & (1<<i)==0 && car.blocks(eye,mark) {
                mask |= 1<<i
            }
        }
        return mask
    }

    // A visible face may still blend into someone standing behind the
    // speaker. Project the other head perpendicular to the eye-to-face
    // ray. The farther it is behind the speaker, the less it matters.
    func backdrop(_ eye:V,_ seconds:Float) -> Float {
        var score:Float=0
        for index in [0,3] {
            let v=markers[index]-eye
            let norm=max(0.001,length_squared(v))
            var worst:Float=0
            for walker in walkers {
                let offset=walker.head-eye+walker.velocity*min(seconds,walker.limit)
                let depth=dot(offset,v)/norm
                if depth<0.97 || depth>3.8 {continue}
                let gap=length(offset-v*depth)
                let margin=walker.headRadius+0.175*depth
                let close=1-smooth(0.43*margin,1.20*margin,gap)
                worst=max(worst,close*(1-smooth(1.1,3.8,depth)))
            }
            score+=worst
        }
        return score
    }

    // A head in the middle of a two-shot can read as a third speaker
    // even when it does not cover either face. Prefer clear negative space.
    func middle(_ eye:V,_ target:V,_ aspect:Float) -> Float {
        let z=normalize(target-eye),x=normalize(cross(up,z)),y=cross(z,x)
        let radius=distance(eye,target)
        var worst:Float=0
        for walker in walkers {
            let d=walker.head-eye
            let depth=dot(d,z)
            if depth<0.08 || depth>radius*3.2 {continue}
            let size=2.14/depth
            let edge=max(abs(dot(d,x))/aspect,abs(dot(d,y)))
            let gap=(edge-walker.headRadius*0.29)*size
            let middle=1-smooth(0.19,0.89,gap)
            worst=max(worst,middle*(1-smooth(1.05,3.15,depth/radius)))
        }
        return worst
    }

    struct Walker {
        let foot:V,velocity:V,limit:Float,height:Float,radius:Float
        let head:V,headRadius:Float
    }
    var walkers=[Walker]()
    var markers=[V]()
    init(_ w:World,_ a:Person,_ b:Person,_ fraction:Float=1,cachedPaving:Paving.Plan?=nil,
         singleTraffic:Bool=false) {
        let paving=cachedPaving ?? Paving.Layout(w).map(Paving.Plan.init)
        let x=w.footing(a.p,paving),y=w.footing(b.p,paving)
        for p in [a,b] {
            let foot=w.footing(p.p,paving),h=w.resident(p)?.stature(w.familyTime) ?? 1
            markers.append(foot+up*(1.63*h))
            markers.append(foot+up*(1.28*h))
            markers.append(foot+up*(1.02*h)+dir(p.heading)*0.22)
        }
        for p in w.people where p.identity != a.identity && p.identity != b.identity && p.species==0 {
            let foot=w.footing(p.p,paving)
            if min(distance(x,foot),distance(y,foot))>9 {continue}
            let remain=distance(p.goal,p.p)
            let speed=min(1.8,p.pace)
            let h=w.resident(p)?.stature(w.familyTime) ?? 1
            let hat=w.era<3 && w.resident(p)?.female==false && (w.resident(p)?.age(w.familyTime) ?? 0)>20
            let head = foot+up*(1.62*h)
            walkers.append(Walker(foot:foot,velocity:dir(p.heading)*speed,limit:min(2.2,remain/max(0.01,speed)),
                                  height:(hat ? 1.85:1.76)*h,radius:(hat ? 0.285:0.246)*h,
                                  head:head,headRadius:(hat ? 0.285:0.154)*h))
        }
        if w.era==4 && (singleTraffic || a.identity != b.identity) {
            let midpoint=(a.p+b.p)*0.5
            let range=max(11,0.5*distance(a.p,b.p)+6)
            // Same clock and paths as the cars drawn by the renderer.
            let t=w.seconds+(fraction-1)*0.1
            vehicles=Self.moments.map { delta in
                (0..<14).compactMap { j in
                    if paving?.permitsCar(j)==false {return nil}
                    let car=MotorPose(j,t+delta)
                    return distance_squared(midpoint,car.p) < range*range ? Vehicle(car) : nil
                }
            }
        }
    }
    func coverage(_ v:V,_ seconds:Float)->Int {
        var mask=0
        for person in walkers {
            let p=person.foot+person.velocity*min(seconds,person.limit)
            let offset=P(p.x-v.x,p.z-v.z)
            for (i,marker) in markers.enumerated() where mask & (1<<i)==0 {
                let delta=P(marker.x-v.x,marker.z-v.z)
                let u=dot(offset,delta)/max(0.001,length_squared(delta))
                if u < -0.07 || u>=0.97 {continue}
                let t=max(0,u)
                let h=v.y+(marker.y-v.y)*t-p.y
                if h<0 || h>person.height+0.035 {continue}
                let r=person.radius+0.055*t
                if length_squared(offset-delta*t)<r*r {mask |= 1<<i}
            }
        }
        return mask
    }
    func score(_ eye:V,traffic:Bool=false,background:Bool=false)->Float {
        var result:Float=0
        for (sample,t) in Self.moments.enumerated() {
            let cars=traffic ? trafficMask(eye,sample) : 0
            if background && sample<4 {
                result+=0.96*backdrop(eye,t)/(1+2*t)
            }
            let bits=coverage(eye,t) | cars
            if bits==0 {continue}
            let faces=(bits & 9).nonzeroBitCount
            result+=Float(bits.nonzeroBitCount+faces*3)/(1+2*t)
        }
        return result
    }
}
