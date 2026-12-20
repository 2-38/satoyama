import MetalKit

func eveningStudy(_ r:Renderer)throws {
    let args=CommandLine.arguments
    let out=args.firstIndex(of:"--out").flatMap{args.dropFirst($0+1).first}.map{URL(fileURLWithPath:$0)}
    let small=args.contains("--small"),north=args.contains("--north")
    if let out {try FileManager.default.createDirectory(at:out,withIntermediateDirectories:true)}
    var a=civicVillage(north)
    let g=Study.observationGame(r,a)
    let e=JSONEncoder()
    e.outputFormatting = .sortedKeys
    let panel=g.horizonPanel
    func choose(_ c:Horizons.Chapter) {
        if !g.showHorizons {Study.press(g,"z")}
        Study.require(g.showHorizons)
        let doc=Study.value(panel.scroll.documentView)
        let button=Study.value(doc.subviews.compactMap{$0 as? NSButton}.first{$0.tag==c.rawValue})
        button.performClick(nil)
    }
    func shot(_ name:String,_ place:HouseVisit,_ lens:Camera)throws {
        guard let out else {return}
        let outside=r.camera
        defer {r.camera=outside;r.visiting=nil}
        r.fraction=1;r.visiting=place;r.camera=lens
        try capture(r,g.world,out.appendingPathComponent(name+".png").path,small ? 1536:3840,small ? 864:2160)
    }
    var moments=[(Archive,HomeObservation,HomeObservation)]()
    a.advanceCalendar(Season.day*322-1)
    Study.require(HomeObservation.tabletop(a.world,.desktop)==nil)
    let stations:[(Int,Horizons.Chapter,HomeDesk.Computer,String)]=[
        (322,.desktop,.crt,"01-crt"),(328,.notebook,.portable,"02-portable"),
        (336,.notebook,.notebook,"03-thin"),(340,.phone,.notebook,"04-dock")]
    for (day,era,design,name) in stations {
        a.advanceCalendar(day*Season.day-Study.value(a.world.season).elapsed)
        g.install(a);g.frozen=true
        let point=Study.value(HomeObservation.tabletop(g.world,era))
        let room=Study.value(RoomPlan(g.world,point.place))
        let desk=Study.value(room.computer)
        Study.require(desk.model==design && desk.phone==(day>=340))
        Study.require(!room.mats.contains(where:desk.overlaps))
        let disk=try e.encode(g.archive),shared=try e.encode(Scenery(g.world,g.archive.region))
        choose(era)
        panel.primary.performClick(nil)
        try Study.frame(g)
        Study.require(g.excursion?.home==point.place && g.lastView?.viewpointPose==point.lens.viewpointPose)
        Study.require(!g.canRegisterViewpoint && r.visiting==nil)
        try shot(name,point.place,point.lens)
        try shot(name+"-room",point.place,room.shell.view(aspect:16/9,angle:desk.spot.x>0 ? -0.41:0.41))
        g.back()
        let after=try e.encode(g.archive),scene=try e.encode(Scenery(g.world,g.archive.region))
        Study.require(after==disk && scene==shared && g.excursion==nil)
        print("TECH_DESK",day,point.place,point.label,desk.on)
        var evening=a
        for _ in 0..<36 {
            evening.advanceCalendar(Season.pulse)
            guard let on=HomeObservation.tabletop(evening.world,era),
                  let layout=RoomPlan(evening.world,on.place),layout.computer?.on==true else {continue}
            g.install(evening)
            print("TECH_LAMP",name,evening.world.clockLabel,on.place)
            try shot(name+"-lit",on.place,on.lens)
            break
        }
    }
    if args.contains("--desks") {return}
    for chapter:Horizons.Chapter in [.phone,.notebook] {
        let object=Study.value(chapter.handheld(a.world.horizons))
        g.install(a);g.frozen=true
        choose(chapter)
        Study.require(!panel.usage.isHidden && panel.usage.isEnabled)
        Study.require(!panel.usage.frame.intersects(panel.primary.frame) && !panel.usage.frame.intersects(panel.secondary.frame))
        if let out {
            let rep=Study.value(panel.bitmapImageRepForCachingDisplay(in:panel.bounds))
            panel.wantsLayer=true
            panel.appearance=NSAppearance(named:.darkAqua)
            let bg=panel.layer?.backgroundColor
            panel.layer?.backgroundColor=NSColor(white:0.15,alpha:1).cgColor
            panel.cacheDisplay(in:panel.bounds,to:rep)
            panel.layer?.backgroundColor=bg
            try Study.value(rep.representation(using:.png,properties:[:])).write(to:out.appendingPathComponent("panel-"+String(chapter.rawValue)+".png"))
        }
        panel.usage.performClick(nil)
        Study.require(g.lastUseSearch != nil && g.targetEra==chapter)
        g.command(6)
        Study.require(g.lastUseSearch==nil && g.targetEra==nil && g.frozen)
        let origin=Study.value(g.world.season).elapsed
        g.refresh()
        panel.usage.performClick(nil)
        for _ in 0...60 where g.targetEra != nil {g.advance(1/30)}
        let span=Study.value(g.world.season).elapsed-origin
        Study.require(g.frozen && g.speed==0 && g.lastUseSearch==nil && g.targetEra==nil && (0...Season.day).contains(span))
        let who=Study.value(HomeObservation.present(g.world,object))
        let place=who.place
        Study.require(g.excursion?.home==place && !g.showHorizons)
        let plan=Study.value(RoomPlan(g.world,place))
        let seat=Study.value(plan.mats.first{$0.index==who.actor})
        let detail=Study.value(plan.observing(g.world,seat,close:true))
        let name=chapter == .phone ? "05-phone":"06-notebook"
        print("TECH_USE",name,g.world.tick,g.world.clockLabel,who.label,place,"elapsed",span)
        try Study.frame(g)
        let current=Study.value(g.lastView)
        Study.require(current.viewpointPose==who.lens.viewpointPose)
        // Project the screen centre into the game view, then take exactly
        // the same mouse-up path as a user who wants to read that screen.
        let clip=r.matrix*F(detail.lens.center,1)
        Study.require(clip.w>0 && max(abs(clip.x),abs(clip.y))<clip.w,"outside the first shot")
        let local=NSPoint(x:g.bounds.midX*CGFloat(1+clip.x/clip.w),
                          y:g.bounds.midY*CGFloat(1+clip.y/clip.w))
        let event=Study.value(NSEvent.mouseEvent(with:.leftMouseUp,location:g.convert(local,to:nil),
            modifierFlags:[],timestamp:1,windowNumber:0,context:nil,eventNumber:1,clickCount:1,pressure:1))
        g.mouseUp(with:event)
        try Study.frame(g)
        Study.require(g.lastView?.viewpointPose==detail.lens.viewpointPose,"click the device")
        // Looking up a user starts in coarse time. On returning to natural
        // speed the resident must not leave just because the clock changed.
        var resumed=g.archive
        let identity=Study.value(g.world.people[seat.index].identity)
        resumed.setInterval(1)
        for tick in 0...240 {
            let frame=resumed.world
            let index=Study.value(frame.people.firstIndex{$0.identity==identity})
            let guest=frame.people[index]
            Study.require(guest.passage?.inside==true,"left a room on switching clock at step \(tick)")
            if tick%10==0 {
                let currentRoom=Study.value(RoomPlan(frame,place))
                let bed=Study.value(currentRoom.mats.first{$0.index==index})
                Study.require(currentRoom.observing(frame,bed,close:true)?.object==object,"lost active object")
            }
            resumed.forward()
        }
        print("TECH_FOLLOW",north,name,identity,"24 seconds, device click ok")
        try shot(name,place,current)
        try shot(name+"-close",place,detail.lens)
        try shot(name+"-room",place,plan.shell.view(aspect:16/9,angle:0.24))
        let saved=try e.encode(g.archive)
        let shared=try e.encode(Scenery(g.world,g.archive.region))
        moments.append((g.archive,who,detail))
        g.back()
        let inherited=g.archive.past(g.world.tick)
        let again=Study.value(HomeObservation.present(inherited.world,object))
        Study.require(again.actor==who.actor && again.lens.viewpointPose==who.lens.viewpointPose)
        g.replay=inherited
        g.seekUse(chapter)
        Study.require(g.targetEra==nil && g.lastUseSearch==nil && g.frozen)
        g.homeObject(chapter)
        try Study.frame(g)
        Study.require(g.lastView?.viewpointPose==who.lens.viewpointPose)
        g.back()
        let now=try e.encode(g.archive),scene=try e.encode(Scenery(g.world,g.archive.region))
        Study.require(now==saved && scene==shared)
    }
    if let out,args.contains("--capture") {
        let duration=378
        try watchMovie(g,to:out.appendingPathComponent("evening.mp4"),width:small ? 1920:3840,
                       height:small ? 1080:2160,frames:moments.count*duration) { i in
            let (initial,medium,close)=moments[i/duration]
            let frame=i%duration
            if frame==0 {
                g.install(initial)
                g.chooseSpeed(0);g.frozen=false;g.until=0
                g.enterRoom(medium.place.lot,level:medium.place.floor)
            }
            if frame==84 {g.lookAtHomeObject(medium)}
            if frame==205 {g.lookAtHomeObject(close)}
            g.advance(1/30)
            if i%3==0 {g.refresh()}
            let f=Float(g.carry)
            return (g.world.interpolated(from:g.previous,f),f)
        }
    }
    print("HOME_TECH_OK",north,moments.count)
}
