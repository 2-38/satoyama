import MetalKit

func phoneStudy(_ r:Renderer)throws {
    let args=CommandLine.arguments
    let out=args.firstIndex(of:"--out").flatMap{args.dropFirst($0+1).first}.map{URL(fileURLWithPath:$0)}
    if let out {try FileManager.default.createDirectory(at:out,withIntermediateDirectories:true)}
    let small=args.contains("--small"),north=args.contains("--north"),inland=args.contains("--inland")
    let w=small ? 1536:3840,h=small ? 864:2160
    let desc=MTLTextureDescriptor.texture2DDescriptor(pixelFormat:.bgra8Unorm,width:w,height:h,mipmapped:false)
    desc.storageMode = .shared;desc.usage=[.renderTarget,.shaderRead]
    let image=Study.value(r.device.makeTexture(descriptor:desc))
    let space=Study.value(CGColorSpace(name:CGColorSpace.sRGB))
    let context=CIContext(mtlDevice:r.device,options:[.cacheIntermediates:false])
    let encoder=JSONEncoder();encoder.outputFormatting = .sortedKeys
    var a=inland ? Archive.natural(seed:81,at:Date(timeIntervalSince1970:1_797_224_400),
                                 zone:TimeZone(secondsFromGMT:32400)!):civicVillage(north)
    a.advanceCalendar(339*Season.day)
    let g=Study.observationGame(r,a)
    g.frozen=true
    g.findPhone()
    Study.require(g.excursion==nil && VillagePhone.Page.pages(a.world).isEmpty)
    a.advanceCalendar(Season.day+(args.contains("--night") ? 8*36000:0))
    let first=a
    let line=Railway.Line(a.world.horizons)
    var passed=0,between=0,stops=0
    for i in 0..<6000 {
        let t=Double(i)*0.05
        let trip=Railway.sample(line,t)
        let board=VillagePhone.Departure(trip)
        let station=Railway.sample(line,t+Double(board.arrives)+0.001)
        let closing=Railway.sample(line,t+Double(board.leaves)-0.001)
        let later=Railway.sample(line,t+Double(board.leaves)+0.001)
        Study.require(station.stopped && closing.stopped && !later.stopped && closing.train==station.train)
        Study.require((station.direction>0)==board.east && board.leaves>=0)
        if trip.pass {passed+=1}
        if trip.stopped {stops+=1;Study.require(station.train==trip.train)}
        if !trip.active {between+=1}
    }
    print("PHONE_TIMES",passed,stops,between)
    Study.require(min(passed,stops,between)>0)
    func touch(_ display:DeskScreen,_ x:Float,_ y:Float) {
        let pt=display.center+(x/200-1)*display.x+(1-y/420)*display.y
        let p=r.matrix*F(pt,1)
        Study.require(p.w>0 && max(abs(p.x),abs(p.y))<p.w)
        let local=NSPoint(x:g.bounds.midX*CGFloat(1+p.x/p.w),y:g.bounds.midY*CGFloat(1+p.y/p.w))
        let event=Study.value(NSEvent.mouseEvent(with:.leftMouseUp,location:g.convert(local,to:nil),
             modifierFlags:[],timestamp:1,windowNumber:0,context:nil,eventNumber:1,clickCount:1,pressure:1))
        g.mouseUp(with:event)
    }
    func snap(_ name:String)throws {
        r.fraction=1
        let cmd=g.renderTrackedScene(g.world,1,1/30,CACurrentMediaTime(),image)
        cmd.commit();cmd.waitUntilCompleted()
        if let error=cmd.error {throw error}
        Study.require(g.window==nil && r.visiting==nil && r.phone==nil && r.monitorChannel==nil && !g.canRegisterViewpoint)
        if let out {
            let photo=Study.value(CIImage(mtlTexture:image,options:[.colorSpace:space])).oriented(.downMirrored)
            try context.writePNGRepresentation(of:photo,to:out.appendingPathComponent(name+".png"),
                                               format:.RGBA8,colorSpace:space)
        }
    }
    func route(_ name:String)throws {
        let saved=try encoder.encode(g.archive)
        let share=try encoder.encode(Scenery(g.world,g.archive.region))
        let outside=r.camera.viewpointPose
        let departure=g.world.horizons.airShuttle
        let panel=g.horizonPanel
        if !g.showHorizons {Study.press(g,"z")}
        let doc=Study.value(panel.scroll.documentView)
        Study.value(doc.subviews.compactMap{$0 as? NSButton}.first{$0.tag==340}).performClick(nil)
        Study.require(panel.primary.title.contains("スマホ") && panel.primary.isEnabled)
        panel.primary.performClick(nil)
        Study.require(g.excursion?.phone?.page == .rail)
        let home=Study.value(g.excursion?.home),room=Study.value(RoomPlan(g.world,home))
        let display=DeskScreen(phone:Study.value(room.computer),room.shell)
        try snap(name+"-01-rail")
        Study.require(r.monitorTexture==nil)
        let run=Study.value(Railway.run(g.world,1))
        touch(display,201,736)
        Study.require(g.excursion?.trainSeat != nil && g.excursion?.phoneOrigin?.place==home)
        Study.require(Study.value(Railway.run(g.world,1)).train==run.train)
        try snap(name+"-02-window")
        g.back()
        Study.require(g.excursion?.phone?.page == .rail)
        try snap(name+"-03-back")
        touch(display,departure ? 199:290,183)
        let posts=Lookout.stations(g.world)
        for (i,post) in posts.enumerated() {
            Study.require(g.excursion?.phone?.channel==post && g.excursion?.monitor==nil)
            try snap(name+"-04-"+String(i))
            try confirmFeed(g,image,display,post,phone:true)
            let before=r.monitorFrames
            try Study.frame(g,w,h)
            Study.require(r.monitorFrames==before)
            if i%2==0 {touch(display,328,598)}
            else {Study.press(g,"\u{f703}",code:124)}
        }
        Study.require(g.excursion?.phone?.channel==posts.first)
        Study.press(g,"\u{f702}",code:123)
        Study.require(g.excursion?.phone?.channel==posts.last)
        try snap(name+"-05-last")
        touch(display,180,350)
        Study.require(g.excursion?.destination == .town(.street,posts.count-1))
        try snap(name+"-06-out")
        Study.press(g,"\t",code:48)
        g.back()
        Study.require(g.excursion?.phone?.channel==posts.first)
        Study.press(g,"\t",code:48)
        if departure {
            Study.require(g.excursion?.phone?.page == .air)
            try snap(name+"-07-air")
            Study.press(g,"\r",code:36)
            Study.require(g.excursion?.destination == .town(.shuttle,1))
            try snap(name+"-08-cabin")
            g.back()
            Study.require(g.excursion?.phone?.page == .air)
        } else {Study.require(g.excursion?.phone?.page == .rail)}
        g.back()
        Study.require(g.excursion==nil && r.monitorTexture==nil && outside==r.camera.viewpointPose)
        let after=try encoder.encode(g.archive)
        let final=try encoder.encode(Scenery(g.world,g.archive.region))
        Study.require(saved==after && share==final)
        print("PHONE_ROUTE",g.world.day,g.replay != nil,posts.count,departure)
    }
    g.install(a);g.frozen=true
    try route("first")
    a.advanceCalendar(1485*Season.day)
    for _ in 0..<1600 {
        if let run=Railway.run(a.world,1),run.stopped && (6.1...6.3).contains(run.dwell) {break}
        a.forward()
    }
    g.install(a);g.frozen=true
    try route("service")
    g.replay=g.archive.past(first.world.tick)
    Study.require(!g.world.horizons.airShuttle && g.world.horizons.smartphone)
    try route("replay")
    g.replay=nil
    // A phone reached by clicking a physical desk returns to that room.
    let station=Study.value(HomeObservation.tabletop(g.world,.phone))
    let workroom=Study.value(RoomPlan(g.world,station.place))
    let screen=DeskScreen(phone:Study.value(workroom.computer),workroom.shell)
    var overview=station.lens
    overview.radius=0.63;overview.yaw+=0.22
    g.beginExcursion(.home(station.place),overview)
    try Study.frame(g)
    touch(screen,195,385)
    Study.require(g.excursion?.phone?.prior?.viewpointPose==overview.viewpointPose)
    g.back()
    Study.require(g.excursion?.phone==nil && g.excursion?.lens.viewpointPose==overview.viewpointPose)
    g.back()
    Study.require(g.excursion==nil && r.phone==nil)
    if let out,args.contains("--capture") {
        g.install(a);g.frozen=false;g.chooseSpeed(0)
        g.findPhone()
        let room=Study.value(RoomPlan(g.world,Study.value(g.excursion?.home)))
        let display=DeskScreen(phone:Study.value(room.computer),room.shell)
        try watchMovie(g,to:out.appendingPathComponent("phone.mp4"),width:small ? 1920:3840,
                       height:small ? 1080:2160,frames:1440) { frame in
            switch frame {
            case 106:
                touch(display,198,734)
                Study.require(g.excursion?.trainSeat != nil)
            case 380:
                g.back()
                Study.require(g.excursion?.phone?.page == .rail)
            case 461:
                touch(display,200,189)
                Study.require(g.excursion?.phone?.channel == .bridge)
            case 558:
                touch(display,220,360)
                Study.require(g.excursion?.town == .street)
            case 665:
                g.back()
            case 700,771,842:
                if g.excursion?.phone?.post != .terminal {touch(display,328,598)}
            case 935:
                touch(display,320,180)
                Study.require(g.excursion?.phone?.page == .air)
            case 1040:
                touch(display,210,747)
                Study.require(g.excursion?.destination == .town(.shuttle,1))
            case 1360:
                g.back()
                Study.require(g.excursion?.phone?.page == .air)
            default:break
            }
            g.advance(1/30)
            if frame%3==0 {g.refresh()}
            let f=Float(g.carry)
            return (g.world.interpolated(from:g.previous,f),f)
        }
    }
    print("PHONE_OK",north,inland)
}
