import Foundation
import simd

extension WagtailPose {
    func center(_ height:Float)->V {V(p.x,level+height,p.y)}

    // During stance the foot moves back the distance the body advances.
    // The other leg is half a cycle ahead on the return stroke.
    func foot(_ side:Float)->P {
        let fraction=avianFract(stride/tau+(side<0 ? 0.5:0))
        let running=smooth(0,0.16,pace)
        if fraction<0.5 {return P(0,0.021-0.084*fraction)*running}
        let u=(fraction-0.5)*2
        return P(0.012*sin(.pi*u),-0.021+0.042*smooth(0,1,u))*running
    }

    // A person may be visible only by their shoes. Frame the place
    // where they and the bird are standing. The wider tracking shot
    // reveals which passer-by the bird was watching before it flew.
    private func passer(_ id:Wagtail,_ w:World)->V? {
        guard let mind=w.wagtails?.lives?[id] else {return nil}
        if let who=mind.subject,w.tick-mind.at<22 {
            if let a=w.people.first(where:{$0.trip==nil && $0.passage==nil && BankVisitor($0)==who}) {
                return w.footing(a.p)+up*(a.species==0 ? 0.37:0.24)
            }
            if let a=w.ecology.animals.first(where:{BankVisitor($0)==who}),a.nestID==nil {
                return w.footing(a.p)+up*((a.flight?.height ?? 0)+(a.species == .sparrow ? 0.07:0.26))
            }
        }
        // Open up before a walker reaches the bird. Use only the
        // visible motion, never a villager's destination.
        guard spread==0,abs(p.x)>3.75 else {return nil}
        var closest:Float=3.67*3.67,subject:Person?
        for a in w.people where a.trip==nil && a.passage==nil && a.pace>0.12 {
            let d=p-a.p
            if length_squared(d)<closest,dot(d,P(sin(a.heading),cos(a.heading)))>0.16 {
                closest=length_squared(d);subject=a
            }
        }
        return subject.map{w.footing($0.p)+up*($0.species==0 ? 0.37:0.24)}
    }
    // Keep a wide camera over the water and off the row of kerbside
    // street lights. See a low flight from the bridge side of the maple.
    func watch(_ id:Wagtail,_ height:Float,_ w:World,_ previous:Camera?,
               _ elapsed:Float,_ reduced:Bool)->Camera {
        var here=center(height)
        let shore=smooth(1.5,3.81,abs(p.x))
        let profile:Float=(p.x>0 ? -1:1)*(p.y<0 ? 1.89:1.24)
        let central:Float = -0.29+(profile+0.29)*shore*(1-spread*0.85)
        var angle=central+(-2.57-spread*0.29-central)*smooth(4.8,11,abs(p.y))
        var radius:Float=0.43+spread*1.21
        var pitch:Float=0.27+spread*0.16+shore*(0.205-0.173*spread)
        let peer=id.other.present(w) ? w.wagtails?.scene[id.other].center(height):nil
        let visitor=passer(id,w)
        let noticed=w.wagtails?.lives?[id].subject != nil && visitor != nil
        let closest=[peer,visitor].compactMap{$0}.min{distance_squared(here,$0)<distance_squared(here,$1)}
        if let nearby=noticed ? visitor:closest {
            let d=nearby-here
            let gap=length(d)
            let include:Float
            if noticed {include=1-smooth(3.02,4.62,gap)}
            else if nearby==visitor {include=1-smooth(2.3,3.67,gap)}
            else {include=1-smooth(2.27,4.1,gap)}
            if include>0 {
                // If someone is crossing the bridge, look across the
                // encounter. Otherwise the approaching animal can be
                // directly between the lens and the bird.
                if nearby==visitor && abs(d.x)>1.22 {
                    let across=atan2(-d.z,d.x)+(d.x*p.y>0 ? Float.pi:0)
                    let delta=across-angle
                    angle+=atan2(sin(delta),cos(delta))*include*smooth(1.22,2.05,abs(d.x))
                }
                here+=d*(0.47*include)
                radius=max(radius,0.46+include*(gap*0.84+abs(d.y)*0.43))
                pitch+=0.12*include
            }
        }
        var camera=Camera(center:here,yaw:angle,pitch:pitch,radius:radius)
        if let previous,elapsed>0,distance(previous.center,here)<1.8 {
            let step=min(0.1,elapsed)
            let limit=step*(reduced ? 0.35:1.9)
            let delta=angle-previous.yaw
            camera.yaw=previous.yaw+min(limit,max(-limit,atan2(sin(delta),cos(delta))))
            let u=1-exp(-step*(radius>previous.radius ? 11:4.2))
            camera.pitch=previous.pitch+(pitch-previous.pitch)*u
            camera.radius=previous.radius+(radius-previous.radius)*u
            // Ease into an encounter without losing the watched bird off
            // the near edge of the frame as the lens opens up.
            let offset=previous.center+(here-previous.center)*(1-exp(-step*16))-center(height)
            let follow=min(1,camera.radius*0.325/max(0.01,length(offset)))
            camera.center=center(height)+offset*follow
        }
        if w.hasBridge && level<1.69 && abs(p.x)>2.8 && abs(p.y)<3.36 {
            camera=aboveRail(camera,center(height))
        }
        return camera
    }

    // The approach over the bridge can put a post or the stone bowl
    // between a low camera and a bird. Raise the boom until the whole ray
    // clears those two fixtures, keeping the turn and distance intact.
    private func aboveRail(_ input:Camera,_ bird:V)->Camera {
        func clear(_ eye:V)->Bool {
            let step=(eye-bird)/24
            var q=bird
            for _ in 0..<24 {
                q+=step
                if q.y>=1.69 {return true}
                let p=abs(P(q.x,q.z))
                if p.x<3.26 && abs(p.y-1.2)<0.13 {return false}
                if q.y<1.31 && distance_squared(p,Shimizu.bank)<0.14 {return false}
            }
            return true
        }
        var camera=input
        while camera.pitch<1.15 && !clear(camera.eye) {camera.pitch+=0.058}
        return camera
    }
}

extension Mesh {
    // The same points are sampled by the feeding decision and bill stroke.
    // Draw each remaining insect on the substrate, even when its bird leaves.
    func wagtailGrounds(_ w:World,_ t:Float,_ scene:WagtailScene) {
        pose()
        for (i,site) in WagtailSite.all.enumerated() {
            let root=V(site.p.x,site.wet ? 0.19:0.56,site.p.y)
            if site.wet {wagtailShelf(root)}
            guard scene.insects[i]>0 else {continue}
            if let view=plumageView,distance_squared(view.eye,root)>3.6*3.6 {continue}
            for k in 1...scene.insects[i] {
                let p=site.insect(k)
                let y=site.wet ? 0.19:w.footing(p,paving).y
                let phase=Float(19*i+3*k)
                pose(V(p.x,y,p.y),phase)
                let dark=rgb(0x332c24),chest=rgb(0x8a502a)
                let o=up*0.0023
                rod(o+south*0.002,o-south*0.0055,0.0011,0.00052,chest,0,6)
                oval(o+south*0.0022,V(0.00129,0.00112,0.00152),dark,0,6)
                let flicker=smooth(0.53,0.95,sin(t*5.8+phase))
                for side:Float in [-1,1] {
                    let wing=V(side*0.0028,0.0017+flicker*0.0011,-0.003)
                    rod(o+south*0.0014,o+wing,0.00028,0.00096,rgb(0xc3bdae),0,5)
                    for j:Float in [-1,0,1] {
                        let knee=V(side*0.0026,0.0022,j*0.0017)
                        rod(o+south*(j*0.0006),knee,0.00017,0.00012,dark,0,3)
                        rod(knee,V(side*0.0033,0.00017,j*0.0034),0.00013,0.00007,dark,0,3)
                    }
                }
                pose()
            }
        }
    }
}
