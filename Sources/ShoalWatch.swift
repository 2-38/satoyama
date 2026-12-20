import AppKit
import simd

// Keep the fish's identity through a change of optical medium. Shoal
// membership or the orientation of the body can change on every step.
struct ShoalWatch {
    let id:Int
    let side:Float
    var below:Bool

    static func fish(_ w:World)->[Critter] {
        w.ecology.animals.filter{$0.species == .fish && $0.canObserve}
    }
    static func choose(_ school:[Critter],time:Int)->Critter? {
        func score(_ a:Critter)->Float {
            let size=a.fishScale(time)
            let activity:Float=a.state=="休息" ? 0:0.48
            var points=activity+size*1.6-abs(RiverReach.offset(a.p))*0.76
            for b in school where b.id != a.id {
                let d=distance(a.p,b.p)
                points+=0.37*smooth(0.10,0.24,d)*(1-smooth(0.39,0.85,d))
            }
            if a.p.y>25 || a.p.y<4 {points-=0.64}
            return points
        }
        return school.max{score($0)<score($1)}
    }

    init(_ a:Critter,below:Bool) {
        id=a.id
        side=RiverReach.offset(a.p)>0 ? -1:1
        self.below=below
    }
    func subject(_ w:World)->Critter? {
        w.ecology.animals.first{$0.id==id && $0.species == .fish}
    }
    // Face across the channel from the open side. Keep the azimuth
    // independent of the swimming heading, so an escape does not spin the
    // view. Near a bank shift the eye along the stream instead of moving
    // the fish or clipping through grass. Distances are in metres.
    func camera(_ a:Critter,_ w:World,_ fraction:Float,_ view:Excursion)->Camera {
        let t=w.seconds+(fraction-1)*0.1
        let center=a.focus(t,in:w)
        let scale=a.fishScale(w.wildTime)
        let reach=(0.22+0.24*scale)*view.magnification
        let orbit=min(1.29,max(-1.29,1.05*side+view.angle))
        let radius=reach*(below ? 1:0.74)
        let edge=RiverReach.offset(a.p)
        let shore:Float=edge>0 ? 1:-1
        let curl=smooth(0,1.14,abs(edge))
        // Only turn an outward-facing ray. Shorten both coordinates at the
        // end pool so that hitting its edge cannot abruptly change azimuth.
        let heading=orbit-shore*max(0,shore*orbit+0.46)*curl
        let arm=min(radius,max(0.145,28.32-center.z)/cos(heading))
        let z=center.z+cos(heading)*arm
        let x=center.x+sin(heading)*arm
        let middle=stream(z)
        let y:Float
        if below {
            y=min(-0.074,max(-0.156,center.y-0.019+0.12*view.tilt))
        } else {
            y=max(0.14,0.08+reach*(0.64+view.tilt))
        }
        var eye=V(max(middle-1.17,min(middle+1.17,x)),y,z)
        if below {
            // Let a passing body cross the frame, but not the lens. The
            // closest point on a capsule along the spine moves continuously
            // past either end. Use the maximum clearance over the school,
            // independent of the order of the swimmers in the save file.
            let projected=P(eye.x,eye.z)
            for peer in w.ecology.animals where peer.species == .fish && peer.id != id &&
                distance_squared(projected,peer.p)<0.09 {
                let s=peer.fishScale(w.wildTime)
                let axis=dir(peer.heading)
                let along=P(axis.x,axis.z)
                let v=projected-peer.p
                let d=length(v-along*min(0.066*s,max(-0.070*s,dot(v,along))))
                if d>0.195 {continue}
                let level=peer.focus(t,in:w).y
                let clear=level-max(0.032,0.031*s)
                eye.y=min(eye.y,y+(clear-y)*smooth(0.195,0.030,d))
            }
        }
        return Camera.watch(from:eye,to:center)
    }
    func label(_ w:World)->String? {
        guard let fish=subject(w) else {return nil}
        let layer=below ? "水中":"水面"
        let next=below ? "水面":"水中"
        let depth=fish.validSwimDepth.map{"　深さ\(Int(($0*100).rounded())) cm"} ?? ""
        return "\(layer)　小魚 #\(id)　\(fish.state)\(depth)　↵ \(next)　Tab 次の魚　⇧R 渓流　Esc 戻る"
    }
}

extension Game {
    func watchShoal(_ step:Int=0) {
        guard var view=excursion,let mode=view.river else {return}
        let fish=ShoalWatch.fish(world)
        guard !fish.isEmpty else {say("今はこの川に小魚がいません");return}
        let first=view.shoal==nil
        var lens:ShoalWatch
        if var existing=view.shoal,let at=fish.firstIndex(where:{$0.id==existing.id}) {
            if step==0 {existing.below.toggle();lens=existing}
            else {lens=ShoalWatch(fish[(at+fish.count+step)%fish.count],below:existing.below)}
        } else {
            guard let subject=ShoalWatch.choose(fish,time:world.wildTime) else {return}
            lens=ShoalWatch(subject,below:mode == .underwater)
        }
        guard let a=lens.subject(world) else {return}
        if effectiveRate>4 {chooseSpeed(0)}
        view.shoal=lens
        if first || step != 0 {view.angle=0;view.tilt=0;view.magnification=1}
        view.lens=lens.camera(a,world,renderer.fraction,view)
        until=0;excursion=view;refresh()
    }
}
