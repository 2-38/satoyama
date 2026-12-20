import MetalKit

func civicVillage(_ north:Bool=false,_ seed:UInt64=81)->Archive {
    let bay=Region.japan(north)
    var s=Setting()
    s.coastline=true;s.terrain=north ? 2:1
    s.latitude=bay.lat;s.climate=bay.climate
    s.altitude=Float(bay.heights.reduce(0){$0+max($1,0)})/Float(bay.heights.count)
    return Archive.natural(seed:seed,setting:s,region:bay,
                           at:Date(timeIntervalSince1970:1_797_224_400),zone:TimeZone(secondsFromGMT:32400)!)
}

func horizonStudy(_ r:Renderer)throws {
    let args=CommandLine.arguments
    let out=args.firstIndex(of:"--out").flatMap{args.dropFirst($0+1).first}.map{URL(fileURLWithPath:$0)}
    if let out {try FileManager.default.createDirectory(at:out,withIntermediateDirectories:true)}
    let north=args.contains("--north")
    var a=civicVillage(north)
    a.advanceCalendar(Season.day*258-7238)
    let g=Study.observationGame(r,a)
    let panel=g.horizonPanel
    let encoder=JSONEncoder()
    encoder.outputFormatting = .sortedKeys
    func show(_ name:String,_ width:CGFloat=1440,_ height:CGFloat=810)throws {
        g.frame.size=NSSize(width:width,height:height)
        g.resize();g.refresh()
        g.layoutSubtreeIfNeeded();g.hud.layoutSubtreeIfNeeded();panel.layoutSubtreeIfNeeded()
        Study.require(g.showHorizons && !panel.isHidden)
        Study.require(g.hud.bounds.contains(panel.frame) && !panel.frame.intersects(g.controls.frame))
        Study.require(panel.bounds.contains(panel.primary.frame) && panel.scroll.contentSize.height>60)
        Study.require(!panel.primary.frame.intersects(panel.scroll.frame))
        if let out {
            let rep=Study.value(panel.bitmapImageRepForCachingDisplay(in:panel.bounds))
            panel.appearance=NSAppearance(named:.darkAqua)
            panel.wantsLayer=true
            let b=panel.layer?.backgroundColor
            panel.layer?.backgroundColor=NSColor(white:0.12,alpha:1).cgColor
            panel.cacheDisplay(in:panel.bounds,to:rep)
            panel.layer?.backgroundColor=b
            let png=Study.value(rep.representation(using:.png,properties:[:]))
            try png.write(to:out.appendingPathComponent(name+".png"))
        }
    }
    func choose(_ c:Horizons.Chapter) {
        let doc=Study.value(panel.scroll.documentView)
        let button=Study.value(doc.subviews.compactMap{$0 as? NSButton}.first{$0.tag==c.rawValue})
        button.performClick(nil)
    }

    Study.press(g,"z")
    try show("01-before")
    choose(.steam)
    // An absence already in progress must finish at 1x. After the player
    // starts a journey, a newly covered window pauses at the requested day.
    let wall=Study.value(a.lastWall)
    g.returnThrough=wall+10
    g.refresh()
    Study.require(!panel.primary.isEnabled && g.hasUnappliedAbsence)
    g.driveCalendar(to:.steam)
    Study.require(g.targetEra==nil)
    g.advanceClock(0.001,now:Double(wall+10),cursor:wall)
    Study.require(!g.hasUnappliedAbsence && g.world.season?.elapsed==258*Season.day-7228)
    g.refresh()
    panel.primary.performClick(nil)
    g.advanceClock(0.1,now:Double(wall+Season.day),cursor:wall+10)
    Study.require(g.targetEra==nil && g.frozen && g.world.season?.elapsed==258*Season.day)
    Study.require(g.archive.lastWall==wall+Season.day)
    g.install(a);Study.press(g,"z");choose(.steam)
    let before=g.world.tick
    panel.primary.performClick(nil)
    Study.require(g.targetEra == .steam && !g.frozen)
    g.advance(0.083)
    Study.require(g.targetEra==nil && g.frozen && g.speed==0 && g.world.tick==before+1)
    Study.require(g.world.season?.elapsed==Season.day*258 && g.world.horizons.rail == .steam)
    try show("02-station")
    choose(.orbit);panel.primary.performClick(nil)
    try show("03-active",900,560)
    g.advance(0.125)
    Study.require(!g.frozen && g.targetEra == .orbit && g.world.horizons.days<265)
    Study.require(!panel.pace.isHidden && !panel.progress.isHidden)
    panel.pace.performClick(nil)
    Study.require(g.expressCalendar)
    let tick=g.world.tick
    g.advance(0.03)
    // Edit the same slot at the same tick while a batch is pending. Advancing
    // must continue from the edited village with the updated wall clock.
    let marker="暦の確認"
    g.archive.rename(marker)
    let revision=UUID()
    g.archive.revision=revision
    var rounds=0
    while g.world.tick==tick && rounds<2000 {
        usleep(2_000)
        let cursor=Study.value(g.archive.lastWall)
        g.advanceClock(0.03,now:Double(cursor+1),cursor:cursor)
        Study.require(g.archive.lastWall==cursor+1)
        rounds+=1
    }
    Study.require(g.world.tick>tick && g.archive.revision==revision && g.archive.commands.contains{$0.name==marker})
    try show("03-express")
    Study.require(panel.progress.doubleValue>0 && !panel.progress.frame.intersects(panel.pace.frame))
    Study.require(!panel.pace.frame.intersects(panel.primary.frame))
    panel.pace.performClick(nil)
    Study.require(!g.expressCalendar && g.targetEra == .orbit)
    let back=Study.value(g.world.season).elapsed
    g.advance(0.125)
    Study.require(g.world.season?.elapsed==back+70*Season.pulse)
    g.command(6)
    Study.require(g.frozen && g.targetEra==nil && g.effectiveRate==1)
    g.advance(0.25)
    Study.require(g.world.horizons.days<265)
    for key in ["escape","z","j"] {
        if !g.showHorizons {Study.press(g,"z")}
        choose(.orbit)
        panel.primary.performClick(nil)
        Study.require(g.targetEra == .orbit && !g.frozen)
        panel.pace.performClick(nil);g.advance(0.02)
        Study.require(g.expressCalendar)
        let prior=g.world.tick
        if key=="escape" {Study.press(g,"\u{1b}",code:53)}
        else {Study.press(g,key)}
        g.advance(0.4)
        Study.require(g.world.tick==prior && !g.showHorizons && g.frozen && g.targetEra==nil &&
                      g.lastUseSearch==nil && !g.expressCalendar && g.effectiveRate==1,"closing calendar: "+key)
        if g.journal {g.back()}
    }
    if !g.showHorizons {Study.press(g,"z")}
    choose(.orbit);panel.primary.performClick(nil);panel.pace.performClick(nil)
    g.advance(0.04)
    g.install(a)
    g.frozen=true
    g.advance(0.15)
    Study.require(!g.showHorizons && g.targetEra==nil && g.world.tick==a.world.tick && !g.expressCalendar)
    a.advanceCalendar(107*Season.day+7238)
    g.install(a)
    let stored=try encoder.encode(g.archive)
    Study.press(g,"z")
    try show("04-now")
    choose(.street);try show("05-camera",900,560)
    choose(.orbit);try show("06-future",1024,720)
    choose(.war)
    let event=Study.value(a.history.first{$0.title==Horizons.Chapter.war.announcement})
    Study.require(!panel.secondary.isHidden && panel.secondary.isEnabled)
    panel.secondary.performClick(nil)
    Study.require(g.pollMomentReplay(wait:true))
    Study.require(g.world.tick==event.tick && g.world.horizons.wartime && g.frozen)
    Study.require(g.world.windowLight?.max() ?? 255 <= 9)
    try show("07-war")
    try Study.frame(g)
    panel.back.performClick(nil)
    Study.require(g.showHorizons && g.replay==nil && g.archive.world.tick==a.world.tick)
    let after=try encoder.encode(g.archive)
    Study.require(stored==after)
    g.back()
    Study.require(!g.showHorizons)
    print("HORIZON_PANEL_OK",north,g.world.day,"timeline, target, interruption, replay, return")
}

// Use the same live clock for all three lenses. Only the section under
// --capture plays forward, on its own throwaway copy.
func lookoutStudy(_ r:Renderer)throws {
    let args=CommandLine.arguments
    let out=args.firstIndex(of:"--out").flatMap{args.dropFirst($0+1).first}.map{URL(fileURLWithPath:$0)}
    if let out {try FileManager.default.createDirectory(at:out,withIntermediateDirectories:true)}
    let small=args.contains("--small")
    let north=args.contains("--north")
    var s=civicVillage(north)
    s.advanceCalendar(365*Season.day+147)
    let g=Study.observationGame(r,s)
    let outside=r.camera.viewpointPose
    let encoder=JSONEncoder()
    encoder.outputFormatting = .sortedKeys
    let saved=try encoder.encode(g.archive)
    let scene=try encoder.encode(Scenery(g.world,g.archive.region))
    func shot(_ name:String,_ c:Camera,_ sample:World?=nil)throws {
        guard let out else {return}
        let original=r.camera
        defer {r.camera=original;r.airborne=false}
        r.airborne=g.excursion?.town == .drone || g.excursion?.town == .aircraft
        r.camera=c;r.fraction=1
        try capture(r,sample ?? g.world,out.appendingPathComponent(name+".png").path,small ? 1536:3840,small ? 864:2160)
    }
    func still(_ name:String)throws {
        try Study.frame(g)
        let lens=Study.value(g.lastView)
        Study.require(!r.airborne && r.visiting==nil && r.camera.viewpointPose==outside && g.currentViewpointPose()==nil)
        Study.require(!g.canRegisterViewpoint && g.window==nil && lens.eye.y.isFinite)
        try shot(name,lens)
    }
    Study.press(g,"r",shift:true)
    for mode in RiverView.allCases {
        Study.require(g.excursion?.river==mode)
        try still("river-\(mode.rawValue)")
        let held=mode.camera(in:g.world)
        g.moveExcursion(yaw:0.12,pitch:0.17)
        let moved=Study.value(g.excursion?.lens)
        Study.require(distance(moved.eye,held.eye)<0.0001)
        Study.press(g,"\t",code:48)
    }
    g.back()
    let stops=Lookout.stations(g.world)
    Study.require(stops.count==3)
    g.command(TownLens.street.rawValue)
    for (i,point) in stops.enumerated() {
        Study.require(g.excursion?.lens.viewpointPose==point.camera.viewpointPose)
        g.moveExcursion(yaw:1.0,pitch:0.1,zoom:0.4,pan:P(5,5))
        Study.require(g.excursion?.lens.viewpointPose==point.camera.viewpointPose)
        try still("street-\(i)")
        let offset=point == .bridge ? -south:point == .avenue ? south:east
        let c=Camera.watch(from:point.mount+point.forward*0.515+offset*0.40+up*0.052,
                           to:point.mount+point.forward*0.103)
        try shot("hardware-\(i)",c)
        Study.press(g,"\t",code:48)
    }
    Study.require(g.excursion?.lens.viewpointPose==stops[0].camera.viewpointPose)
    g.command(TownLens.drone.rawValue)
    for i in 0..<3 {try still("quadcopter-\(i)");Study.press(g,"\t",code:48)}
    if args.contains("--sweep") {
        var flight=g.archive
        for i in 0..<16 {
            for _ in 0..<60 {flight.forward()}
            Study.require(flight.world.tick==g.world.tick+(i+1)*60)
            let position=SurveyFlight(flight.world,1)
            try shot(String(format:"flight-%02d",i),position.camera,flight.world)
        }
    }
    g.back()
    g.chooseSpeed(4)
    g.command(TownLens.drone.rawValue)
    Study.require(g.excursion?.town == .drone && g.effectiveRate==1)
    g.chooseSpeed(4)
    Study.require(g.excursion==nil && g.effectiveRate>4)
    g.chooseSpeed(0)
    g.command(TownLens.street.rawValue)
    g.chooseSpeed(4)
    Study.require(g.excursion?.town == .street)
    g.chooseSpeed(0);g.back()
    let after=try encoder.encode(g.archive),published=try encoder.encode(Scenery(g.world,g.archive.region))
    Study.require(saved==after && scene==published)
    let shared=Study.value(Scenery(g.world,g.archive.region).scene())
    Study.require(shared.horizons==g.world.horizons)
    Study.require(Lookout.stations(shared)==stops)
    var w=g.world
    for start in [346*Season.day,3650*Season.day,100*Season.year] {
        var last:V?
        for j in 0...960 {
            w.tick=start+j;w.season?.elapsed=start+j
            let pose=SurveyFlight(w,1)
            Study.require(pose.position.y>45 && abs(dot(pose.nose,pose.top))<0.0001)
            Study.require(length(pose.velocity)<2.5 && distance(pose.camera.eye,pose.gimbal)<0.041)
            let mesh=SurveyFlight(w,0)
            if let p=last {
                Study.require(distance(pose.position,p)<0.25 && distance(p,mesh.position)<0.00011)
            }
            last=pose.position
        }
    }
    if let out,args.contains("--capture") {
        g.install(s);g.frozen=false;g.until=0
        let duration=21*30
        try watchMovie(g,to:out.appendingPathComponent("cameras.mp4"),width:small ? 1600:3840,height:small ? 900:2160,frames:duration) { i in
            switch i {
            case 0:g.command(TownLens.street.rawValue)
            case 84,168,369,495:Study.press(g,"\t",code:48)
            case 252:g.command(TownLens.drone.rawValue)
            default:break
            }
            g.advance(1/30)
            if i%4==0 {g.refresh()}
            let t=Float(g.carry)
            return (g.world.interpolated(from:g.previous,t),t)
        }
    }
    print("LOOKOUT_OK",north,s.world.day,s.world.hour,"camera and actor continuity")
}
