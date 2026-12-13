import MetalKit

// Move the eye in world space. Orbit interpolation cuts across the eaves when
// the subjects change banks. Enter via the river and the middle of the street.
extension Game {
    func followConversation(_ w:World,_ old:Camera,_ dt:Float)->Camera {
        guard let job=w.council,let desired=observeDelivery(w),
              let a=w.people.first(where:{$0.identity==job.meeting.helper}),
              let b=w.people.first(where:{$0.identity==job.meeting.receiver}) else {return old}
        if job.complete && w.tick-job.at>24 {return old}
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
            let views=walking ? [shoulder,along,along-0.21,side]:talk ? [near,near+0.34,near-0.34,near+Float.pi,along,side]:[desired.yaw,along,along-0.32,along+0.32,side,side+0.53,side-0.53]
            for (index,yaw) in views.enumerated() {
                for elevation:Float in (walking ? [0.23,0.51,0.85]:talk ? [0.025,0.16,0.28]:[desired.pitch,0.79,1.08]) {
                    let v=target+(dir(yaw)*cos(elevation)+up*sin(elevation))*spread
                    let cost=Float(index)*0.19+abs(elevation-(talk ? 0.025:desired.pitch))+0.1*distance(v,old.eye)
                        + (dx>0.55 && abs(sin(yaw))>0.91 ? 1.1:0)
                    if (talk || walking) && w.people.contains(where:{ person in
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
        let t=1-exp(-min(0.06,dt)*4.5)
        let point=old.center+(target-old.center)*t
        var next=origin+(goal-origin)*t
        if blocked(next) && !blocked(origin) {next=V(origin.x,origin.y+(9-origin.y)*t,origin.z)}
        let v=next-point
        let radius=max(0.35,length(v))
        return Camera(center:point,yaw:atan2(v.x,v.z),pitch:asin(min(0.997,max(-0.7,v.y/radius))),radius:radius)
    }
}
