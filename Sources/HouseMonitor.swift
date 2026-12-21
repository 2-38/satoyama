import MetalKit

// A temporary view of a municipal feed. These values only live in the
// foreground excursion. The device, the selected post and its picture
// have no representation in World, Archive, bookmarks or Scenery.
struct MonitorVisit {
    var channel:Lookout
    let returnLens:Camera
    var enlarged=false
}

struct DeskScreen {
    let center,x,y:V // half-axes, from the viewer's left towards the right, then up
    let normal:V
    init(_ desk:HomeDesk,_ room:RoomShell) {
        let along=dir(desk.heading),side=cross(up,along)
        let base=room.map(desk.spot)+up*HomeDesk.surface
        let offset=HomeDesk.terminalOffset
        let origin=base+side*offset.x+along*offset.y
        let terminal=dir(desk.heading+Float.pi),lateral=cross(up,terminal)
        func map(_ p:V)->V {p.x*lateral+p.y*up+p.z*terminal}
        // Share the physical hinge and display plane with IndoorDevice.
        // The closest pixel of the ordinary desktop is 1.14 mm above the lid.
        let panel=IndoorDevice.deskDisplay
        center=origin+map(panel.at(0,0,panel.t*0.5+0.00131))
        x=map(-panel.x)*(0.476*panel.w)
        y=map(panel.y)*(0.432*panel.h)
        normal=map(panel.n)
    }
    init?(handheld pose:DomesticPose,_ seat:RoomMat,_ room:RoomShell) {
        guard let device=pose.device,device.kind == .smartphone else {return nil}
        let panel=device.canvas,front=dir(seat.yaw+room.angle),side=cross(up,front)
        let step:Float=room.old || room.stairs && room.upper ? 0.010:0.001
        let origin=room.map(seat.point)+up*(step+pose.pad)
        func map(_ p:V)->V {p.x*side+p.y*up+p.z*front}
        center=origin+map(panel.at(0,0,panel.t*0.5+0.0011))*pose.size
        x=map(-panel.x)*(0.464*panel.w*pose.size)
        y=map(panel.y)*(0.473*panel.h*pose.size)
        normal=map(panel.n)
    }
    init(phone desk:HomeDesk,_ room:RoomShell) {
        let along=dir(desk.heading),side=cross(up,along)
        let offset=HomeDesk.phoneOffset
        let origin=room.map(desk.spot)+up*HomeDesk.surface+side*offset.x+along*offset.z
        let front=dir(desk.heading+Float.pi+HomeDesk.phoneAngle)
        let lateral=cross(up,front)
        func map(_ p:V)->V {p.x*lateral+p.y*up+p.z*front}
        let panel=IndoorDevice.dockedPhone
        center=origin+map(panel.at(0,0,panel.t*0.5+0.0011))
        x=map(-panel.x)*(0.464*panel.w)
        y=map(panel.y)*(0.473*panel.h)
        normal=map(panel.n)
    }
    func lens(_ desk:HomeDesk,aspect:Float)->Camera {
        let radius=max(0.316,0.391/max(0.43,aspect))
        return Camera(center:center-up*0.024,yaw:desk.heading+0.154,pitch:0.442,radius:radius)
    }
    func point(_ eye:V,_ ray:V)->P? {
        let f=dot(ray,normal)
        guard f < -0.01 else {return nil}
        let t=dot(center-eye,normal)/f
        let q=eye+t*ray-center
        let u=dot(q,x)/dot(x,x),v=dot(q,y)/dot(y,y)
        guard t>0 && abs(u)<=1 && abs(v)<=1 else {return nil}
        return P((u+1)*0.5,(1-v)*0.5)
    }
    func hit(_ eye:V,_ ray:V)->Bool {point(eye,ray) != nil}
}

#if !MOBILE
extension Game {
    // The direct route from Z and a click on a physical lid in E use
    // the same circuit, including the same check at the replay instant.
    func findMonitor() {
        guard canVisitRoom,world.horizons.streetCamera,
              let point=HomeObservation.tabletop(world,.notebook) else {
            say("この時点では街頭カメラを見られる机がありません");return
        }
        beginExcursion(.home(point.place),point.lens)
        toggleMonitor()
    }

    func toggleMonitor() {
        guard var view=excursion,let place=view.home,let plan=RoomPlan(world,place),
              let desk=plan.computer,desk.model == .notebook,
              let initial=Lookout.stations(world).first else {return}
        if var feed=view.monitor {
            feed.enlarged.toggle()
            view.monitor=feed
        } else {
            if effectiveRate>4 && replay==nil {chooseSpeed(0)}
            view.monitor=MonitorVisit(channel:initial,returnLens:view.lens)
            view.lens=DeskScreen(desk,plan.shell).lens(desk,aspect:frameAspect)
            view.manual=true
        }
        excursion=view
        heldCameraKeys.removeAll()
        until=0
        refresh()
    }

    func monitorBack() {
        guard var view=excursion,let feed=view.monitor else {return}
        if feed.enlarged {
            view.monitor?.enlarged=false
        } else {
            view.lens=feed.returnLens
            view.monitor=nil
            renderer.endMonitor()
        }
        excursion=view
        heldCameraKeys.removeAll()
        refresh()
    }
    func nextChannel(_ delta:Int) {
        guard var view=excursion,let station=view.monitor?.channel else {return}
        let posts=Lookout.stations(world)
        guard let i=posts.firstIndex(of:station) else {monitorBack();return}
        view.monitor?.channel=posts[(i+delta+posts.count)%posts.count]
        excursion=view
        refresh()
    }
    func monitorCaption(_ feed:MonitorVisit,_ w:World)->String {
        let when=replay != nil ? "過去":frozen ? "停止中":"現在"
        let index=Lookout.stations(w).firstIndex(of:feed.channel) ?? 0
        let title="街頭カメラ \(index+1)　"+feed.channel.title
        let expand=feed.enlarged ? "↵ 机へ":"↵ 拡大"
        let stamp=bounds.width>=930 ? " "+w.clockLabel:""
        return title+"　"+when+stamp+"　Tab 切替　"+expand+"　Esc 戻る"
    }
}
#endif
