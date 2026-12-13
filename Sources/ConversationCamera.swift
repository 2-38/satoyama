import MetalKit

// Move the eye in world space. Orbit interpolation cuts across the eaves when
// the subjects change banks. Enter via the river and the middle of the street.
extension Game {
    func followConversation(_ w:World,_ old:Camera,_ dt:Float)->Camera {
        guard let job=w.council,let desired=observeDelivery(w),
              let a=w.people.first(where:{$0.identity==job.meeting.helper}),
              let b=w.people.first(where:{$0.identity==job.meeting.receiver}) else {return old}
        if job.complete && w.tick-job.at>24 {return old}
        let predict = !(testing && CommandLine.arguments.contains("--prior-lens"))
        let visibility=ConversationView(w,a,b)
        let x=pos(a.p),y=pos(b.p)
        let along:Float=desired.center.x<0 ? 1.57:-1.57
        var target=desired.center
        let close=job.phase==3 || job.phase==4
        if !close && job.phase != 8 && job.phase != 11 {
            target=(x+y)*0.5+up*1.15
        }
        let talk=job.phase==10 || job.phase==0
        if talk {
            let h1=w.resident(a)?.stature(w.tick) ?? 1,h2=w.resident(b)?.stature(w.tick) ?? 1
            target=(x+y)*0.5+up*((h1+h2)*0.762)
        }
        func blocked(_ p:V)->Bool {
            if abs(p.x)>3.85 && abs(p.z)>1.15 && abs(p.x)<31 {
                let key=P(p.x,p.z)
                for j in w.lots.indices {
                    let q=abs(key-lotCenter(j))
                    if q.x>4.16 || q.y>3.87 {continue}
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
            for k in 1...12 where blocked(v+(dest-v)*(Float(k)/12)) {return false}
            return true
        }
        var goal=desired.eye
        if job.phase==11 {goal=V(0,9.8,0)}
        else {
            let dx=abs(x.x-y.x)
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
            for (index,yaw) in views.enumerated() {
                for elevation:Float in (walking ? [0.23,0.51,0.85]:talk ? [0.025,0.16,0.28]:[desired.pitch,0.79,1.08]) {
                    let v=target+(dir(yaw)*cos(elevation)+up*sin(elevation))*spread
                    var cost=Float(index)*0.19+abs(elevation-(talk ? 0.025:desired.pitch))+0.1*distance(v,old.eye)
                        + (dx>0.55 && abs(sin(yaw))>0.91 ? 1.1:0)
                    if measured {
                        let distanceCost=distance(v,old.eye)
                        let angle=abs(dot(normalize(v-target),normalize(x-y+east*0.0001)))
                        let penalty=visibility.score(v)
                        cost=0.018*Float(min(9,index))+abs(elevation-(talk ? 0.09:0.37))
                        cost+=distanceCost*(reduceMotion ? 0.55:0.30)+min(1.6,penalty)*0.36+penalty*1.3
                        cost+=max(0,angle-0.60)*(walking ? 3.8:6)
                        if distanceCost>1.0 && !clear(old.eye,v) {cost+=4.0}
                    } else if (talk || walking) && w.people.contains(where:{ person in
                        if person.identity==a.identity || person.identity==b.identity || person.species != 0 {return false}
                        let p=pos(person.p)+up*1.48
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
    struct Walker {
        let foot:V,velocity:V,limit:Float,height:Float,radius:Float
    }
    var walkers=[Walker]()
    var markers=[V]()
    init(_ w:World,_ a:Person,_ b:Person) {
        let x=pos(a.p),y=pos(b.p)
        for p in [a,b] {
            let foot=pos(p.p),h=w.resident(p)?.stature(w.tick) ?? 1
            markers.append(foot+up*(1.63*h))
            markers.append(foot+up*(1.28*h))
            markers.append(foot+up*(1.02*h)+dir(p.heading)*0.22)
        }
        for p in w.people where p.identity != a.identity && p.identity != b.identity && p.species==0 {
            let foot=pos(p.p)
            if min(distance(x,foot),distance(y,foot))>9 {continue}
            let remain=distance(p.goal,p.p)
            let speed=min(1.8,p.pace)
            let h=w.resident(p)?.stature(w.tick) ?? 1
            let hat=w.era<3 && w.resident(p)?.female==false
            walkers.append(Walker(foot:foot,velocity:dir(p.heading)*speed,limit:min(2.2,remain/max(0.01,speed)),height:(hat ? 1.85:1.76)*h,radius:(hat ? 0.285:0.246)*h))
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
    func score(_ eye:V)->Float {
        var result:Float=0
        for t:Float in [0,0.40,0.85,1.4,2.1] {
            let bits=coverage(eye,t)
            if bits==0 {continue}
            let faces=(bits & 9).nonzeroBitCount
            result+=Float(bits.nonzeroBitCount+faces*3)/(1+2*t)
        }
        return result
    }
}
