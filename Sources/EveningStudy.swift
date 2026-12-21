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
    var moments=[(Archive,HomeObservation)]()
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
        let portrait=Study.value(plan.observing(g.world,seat,angle:.face))
        for next in [portrait,who,detail] {
            Study.press(g,"\r",shift:true,code:36)
            try Study.frame(g)
            Study.require(g.excursion?.reading?.person==g.world.people[seat.index].identity &&
                          g.excursion?.reading?.angle==next.angle && g.excursion?.monitor==nil)
            Study.require(g.lastView?.viewpointPose==next.lens.viewpointPose,"⇧↵ room lens")
        }
        try shot(name+"-portrait",place,portrait.lens)
        try testDisplaySpill(r,g.world,place,portrait.lens,name,small)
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
        if args.contains("--light") {
            let reading=Study.value(RoomActivity(plan,g.world,seat,1))
            let d=DomesticPose(g.world,seat.index,1,reading.settled,reading.resting,
                               activity:reading.choice,intensity:reading.interest)
            let yaw=plan.shell.angle+seat.yaw
            let origin=plan.shell.map(seat.point)+up*d.pad
            let p=origin+(up*0.696+dir(yaw)*0.207)*d.size
            for side:Float in [-1,1] {
                let lens=Camera(center:p,yaw:yaw+0.677*side,pitch:0.061,radius:0.612*d.size)
                try shot(name+(side>0 ? "-right":"-left"),place,lens)
            }
        }
        try shot(name+"-room",place,plan.shell.view(aspect:16/9,angle:0.24))
        let saved=try e.encode(g.archive)
        let shared=try e.encode(Scenery(g.world,g.archive.region))
        func checkLifeSelection() throws {
            let lens=Study.value(g.excursion).lens.viewpointPose
            Study.press(g,"n")
            try Study.frame(g)
            Study.require(g.showLife && g.lifePanel.visibleID==identity && g.excursion?.home==place &&
                          g.excursion?.reading?.person==identity && !g.canRegisterViewpoint)
            let aligned=g.lastView?.viewpointPose
            try Study.frame(g)
            Study.require(g.excursion?.lens.viewpointPose==lens && g.lastView?.viewpointPose==aligned)
            Study.press(g,"n")
            try Study.frame(g)
            Study.require(!g.showLife && g.lastView?.viewpointPose==lens && g.excursion?.home==place)
            print("TECH_LIFE",name,"id",identity,"first",g.world.people.first{$0.species==0}?.identity ?? -1,
                  "past",g.replay != nil)
        }
        try checkLifeSelection()
        moments.append((g.archive,who))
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
        try checkLifeSelection()
        Study.press(g,"n")
        Study.press(g,"\t",code:48)
        Study.require(g.showLife && g.lifePanel.visibleID != nil && g.lifePanel.visibleID != identity &&
                      g.excursion==nil && g.replay != nil)
        g.back()
        let now=try e.encode(g.archive),scene=try e.encode(Scenery(g.world,g.archive.region))
        Study.require(now==saved && scene==shared)
    }
    if let out,args.contains("--capture") {
        let duration=516
        try watchMovie(g,to:out.appendingPathComponent("evening.mp4"),width:small ? 1920:3840,
                       height:small ? 1080:2160,frames:moments.count*duration) { i in
            let (initial,medium)=moments[i/duration]
            let frame=i%duration
            if frame==0 {
                g.install(initial)
                g.chooseSpeed(0);g.frozen=false;g.until=0
                g.enterRoom(medium.place.lot,level:medium.place.floor)
            }
            if frame==84 {g.lookAtHomeObject(medium)}
            if frame==205 {Study.press(g,"\r",shift:true,code:36)}
            if frame==335 {Study.press(g,"\r",shift:true,code:36)}
            if frame==205 || frame==335 {
                Study.require(g.excursion?.reading?.angle==(frame==205 ? .hands:.face))
            }
            g.advance(1/30)
            if i%3==0 {g.refresh()}
            let f=Float(g.carry)
            return (g.world.interpolated(from:g.previous,f),f)
        }
    }
    print("HOME_TECH_OK",north,moments.count)
}

// Compare the production pipeline with the physical screen still drawn,
// only switching off the incident light. Do not move the lens or advance
// the world. The portrait includes refined eye, hand and clothing meshes.
private func testDisplaySpill(_ r:Renderer,_ w:World,_ place:HouseVisit,_ camera:Camera,
                              _ name:String,_ small:Bool)throws {
    let saved=(r.camera,r.visiting,r.displaySpill,r.directJoinery,r.fraction)
    defer {(r.camera,r.visiting,r.displaySpill,r.directJoinery,r.fraction)=saved}
    r.camera=camera;r.visiting=place;r.fraction=1
    let width=small ? 1536:3840,height=width*9/16
    let spec=MTLTextureDescriptor.texture2DDescriptor(pixelFormat:.bgra8Unorm,width:width,height:height,mipmapped:false)
    spec.storageMode = .shared
    spec.usage=[.shaderRead,.renderTarget]
    let target=Study.value(r.device.makeTexture(descriptor:spec))
    func draw(_ light:Bool,_ direct:Bool)throws->[UInt8] {
        r.displaySpill=light;r.directJoinery=direct
        let command=r.draw(w,target)
        command.commit();command.waitUntilCompleted()
        if let error=command.error {throw error}
        var bytes=[UInt8](repeating:0,count:width*height*4)
        bytes.withUnsafeMutableBytes{target.getBytes($0.baseAddress!,bytesPerRow:width*4,
            from:MTLRegionMake2D(0,0,width,height),mipmapLevel:0)}
        return bytes
    }
    let dark=try draw(false,true)
    let lit=try draw(true,true)
    let serial=try draw(true,false)
    var total=0,maximum=0,changed=0,clipped=0,deviation=0,error=0
    for y in 0..<height {
        for x in 0..<width {
            let o=4*(x+y*width)
            var gain=0,post=0
            for c in 0..<3 {
                let p=Int(lit[o+c]),delta=abs(p-Int(serial[o+c]))
                deviation=max(deviation,delta);error+=delta
                gain=max(gain,p-Int(dark[o+c]));post=max(post,p)
            }
            if x*10<width*3 || x*10>width*7 || y*20<height*3 || y*10>height*5 {continue}
            total+=1
            maximum=max(maximum,gain)
            if gain>2 {changed+=1}
            if gain>2 && post>=254 {clipped+=1}
        }
    }
    let mae=Double(error)/Double(width*height*3)
    print("HOME_LIGHT",name,width,"changed",changed,"over",total,"peak",maximum,"clip",clipped,
          "serialMax",deviation,"serialMAE",mae)
    Study.require(changed>total/100 && clipped<total/500,"screen lights the face")
    Study.require(mae<0.004 && deviation<=5,"serial and parallel lighting")
}
