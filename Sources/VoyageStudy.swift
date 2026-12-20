import MetalKit

func voyageStudy(_ r:Renderer)throws {
    let args=CommandLine.arguments
    let north=args.contains("--north"),small=args.contains("--small")
    let dest=args.firstIndex(of:"--out").flatMap{args.dropFirst($0+1).first}.map{URL(fileURLWithPath:$0)}
    let step=TownLens.spacecraft.rawValue
    if let dest {try FileManager.default.createDirectory(at:dest,withIntermediateDirectories:true)}
    var village=civicVillage(north)
    let dayTen=3650*Season.day-1
    if let i=args.firstIndex(of:"--voyage-source"),let filename=args.dropFirst(i+1).first {
        let url=URL(fileURLWithPath:filename)
        let prior=try PropertyListDecoder().decode(Archive.self,from:Data(contentsOf:url))
        Study.require(prior.origin==81 && prior.world.setting.terrain==village.world.setting.terrain)
        Study.require(prior.world.season?.elapsed==dayTen && prior.validClock)
        village=prior
    } else {
        village.advanceCalendar(dayTen)
        if args.contains("--write-fixture"),let dest {
            try PropertyListEncoder().encode(village).write(to:dest.appendingPathComponent("before-voyage.plist"),options:.atomic)
        }
    }
    let g=Study.observationGame(r,village)
    g.command(step)
    Study.require(!g.world.horizons.spaceTravel && g.excursion==nil)
    g.until=0
    Study.press(g,"z")
    let panel=g.horizonPanel
    let doc=Study.value(panel.scroll.documentView)
    let number=Horizons.Chapter.orbit.rawValue
    let last=Study.value(doc.subviews.compactMap{$0 as? NSButton}.first{$0.tag==number})
    last.performClick(nil)
    panel.primary.performClick(nil)
    Study.require(g.targetEra == .orbit)
    g.advance(1/30)
    Study.require(g.frozen && g.world.horizons.spaceTravel && g.world.season?.elapsed==3650*Season.day)
    Study.require(g.world.tick==village.world.tick+1 && g.targetEra==nil)
    let outside=r.camera.viewpointPose
    print("TRIP_GATE",g.world.tick,g.world.day,g.world.clockLabel)
    let encoder=JSONEncoder()
    encoder.outputFormatting = .sortedKeys
    let before=try encoder.encode(g.archive)
    let scenery=try encoder.encode(Scenery(g.world,g.archive.region))
    panel.primary.performClick(nil)
    Study.require(!g.showHorizons && g.excursion?.town == .spacecraft)
    try Study.frame(g)
    Study.require(r.voyage==nil && r.camera.viewpointPose==outside && !g.canRegisterViewpoint)
    func captureShot(_ seconds:Float,_ name:String,_ subview:Int)throws {
        g.excursion?.age=seconds
        try Study.frame(g)
        let trip=Study.value(g.excursion?.trip)
        Study.require(trip.mode==subview && abs(trip.time-seconds)<0.0001)
        Study.require(r.voyage==nil && g.window==nil && r.camera.viewpointPose==outside)
        if let dest {
            let original=r.camera
            r.voyage=trip;r.camera=trip.camera
            defer {r.voyage=nil;r.camera=original}
            try capture(r,g.world,dest.appendingPathComponent(name+".png").path,
                        small ? 1440:3840,small ? 810:2160)
            Study.require(r.camera.viewpointPose==trip.camera.viewpointPose)
        }
    }
    var highest:Float=0
    for frame in 0...3600 {
        let h=SpaceVoyage.height(Float(frame)/60)
        Study.require(h>=highest-0.1 && h>=0 && h<=400001)
        highest=h
    }
    Study.require(highest==400000)
    let orbital=SpaceVoyage(g.world,village.region,1,seconds:50,aspect:1)
    let returnTrip=SpaceVoyage(g.world,village.region,1,seconds:5450,aspect:1)
    let initial=orbital.earth.columns.1.xyz
    let lat=asin(initial.y)*360/tau
    let lon=atan2(initial.z,initial.x)*360/tau
    let shift=lon-returnTrip.coordinates.y
    Study.require(abs(lat-returnTrip.coordinates.x)<0.001)
    Study.require(abs(shift-22.59)<0.03)
    Study.require(distance(orbital.sun,returnTrip.sun)<0.0001)
    print("NEXT_TRACK",returnTrip.coordinates,"west",shift)
    Study.require(abs(lat-orbital.origin.x)<0.001 && abs(lon-orbital.origin.y)<0.001)
    print("UNDERFOOT",lat,lon,"metres",highest)
    for index in 0...2 {
        if index>0 {
            let t=Study.value(g.excursion?.age)
            Study.press(g,"\t",code:48)
            Study.require(g.excursion?.age==t)
        }
        let stamps:[Float]=index==0 ? [0,4.6,6.6,8.8,12,16.5,21,23.3,27,34,46.4,54,68]:
                           index==1 ? [1,12.86,17,24,35,51,100,500,680,1010,1995,3100,3400,5450]:[1,9,27,55,183,680,1010,1995,3110,3400]
        for (n,t) in stamps.enumerated() {
            try captureShot(t,String(format:"travel-%d-%02d",index,n),index)
        }
    }
    g.moveExcursion(yaw:0.2,pitch:0.22,zoom:1.22)
    Study.require(g.excursion?.manual==true)
    g.excursion?.age=0;g.excursion?.holdingTrip=false
    Study.press(g,"p")
    try Study.frame(g)
    Study.require(g.excursion?.holdingTrip==true && g.excursion?.age==0)
    for t:Float in [5,22,50,680,1995,3100,5450,0] {
        Study.press(g,"\r",code:36)
        Study.require(g.excursion?.age==t)
    }
    Study.press(g,"\r",shift:true,code:36)
    Study.require(g.excursion?.age==0)
    g.back()
    let after=try encoder.encode(g.archive)
    let published=try encoder.encode(Scenery(g.world,g.archive.region))
    Study.require(g.excursion==nil && before==after && published==scenery && g.frozen)
    Study.require(!g.archive.past(village.world.tick).world.horizons.spaceTravel)
    if args.contains("--capture"),let dest {
        g.command(step)
        g.excursion?.holdingTrip=false
        try watchMovie(g,to:dest.appendingPathComponent("voyage.mp4"),
                       width:small ? 1600:3840,height:small ? 900:2160,frames:69*30) { j in
            if [30*27,30*33,30*41,30*56].contains(j) {Study.press(g,"\t",code:48)}
            if j%3==0 {g.refresh()}
            return (g.world,1)
        }
        g.back()
        let final=try encoder.encode(g.archive)
        Study.require(final==before)
    }
    // Exercise the full journal independently of the number of actual
    // announcements in this seed. These test records never go into a save.
    let base=g.archive
    var busy=base
    print("AFTER_TEN_YEARS",base.history.count,"actual entries")
    for i in 1...200 {busy.record(4,"観察試験 \(i)")}
    g.install(busy)
    let busyBefore=try encoder.encode(g.archive)
    Study.press(g,"z")
    for chapter:Horizons.Chapter in [.steam,.war,.desktop,.phone] {
        Study.require(g.showHorizons && !g.archive.history.contains{$0.title==chapter.announcement})
        let point=Study.value(doc.subviews.compactMap{$0 as? NSButton}.first{$0.tag==chapter.rawValue})
        point.performClick(nil)
        let tick=Study.value(g.eraTick(chapter))
        Study.require(panel.secondary.title=="その日へ" && panel.secondary.isEnabled && !panel.secondary.isHidden)
        panel.secondary.performClick(nil)
        Study.require(g.pollMomentReplay(wait:true) && g.frozen)
        Study.require(g.world.tick==tick && g.world.horizons.days==chapter.rawValue)
        Study.require(g.world.horizons.wartime == (chapter == .war))
        Study.require(g.eraTick(.orbit)==nil)
        panel.back.performClick(nil)
        Study.require(g.replay==nil && g.world.horizons.spaceTravel && g.showHorizons)
        print("ERA_AFTER_TRIM",chapter,tick)
    }
    g.back()
    let unchanged=try encoder.encode(g.archive)
    Study.require(unchanged==busyBefore)
    g.install(base)
    print("VOYAGE_OK",north,"gate, pause, sight lines, replay and return")
}
