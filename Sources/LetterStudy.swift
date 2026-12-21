import MetalKit

/// Follow one real exchange, recorded in the two homes on different ticks.
/// The fixture is found from actions in the calendar. No fabricated mailbox.
func letterStudy(_ r:Renderer)throws {
    let args=CommandLine.arguments
    let out=args.firstIndex(of:"--out").flatMap{args.dropFirst($0+1).first}.map{URL(fileURLWithPath:$0)}
    if let out {try FileManager.default.createDirectory(at:out,withIntermediateDirectories:true)}
    let small=args.contains("--small"),north=args.contains("--north")
    var a=civicVillage(north)
    a.advanceCalendar(340*Season.day,reset:false)
    var steps=[(Int,LifeMemory)]()
    let order:[LifeEvent]=[.sentNews,.readNews,.sentReply,.readReply]
    for day in 341...650 {
        a.advanceCalendar(Season.day,reset:false)
        guard let members=a.world.lineage?.members else {continue}
        for m in members where m.alive {
            guard let life=m.life,let answer=life.memories.last(where:{
                $0.kind == .readReply && ($0.note?.topic == .home || args.contains("--any")) && $0.day==day
            }),let key=answer.note,let id=answer.other,let reader=members[id].life else {continue}
            let both=life.memories.map{(m.id,$0)}+reader.memories.map{(id,$0)}
            let trail=both.filter{$0.1.note==key}.sorted{$0.1.tick<$1.1.tick}
            if trail.map({$0.1.kind})==order {steps=trail;break}
        }
        if !steps.isEmpty {break}
    }
    Study.require(steps.count==4 && a.validClock,"no complete exchange")
    let w=small ? 1536:3840,h=small ? 864:2160
    let desc=MTLTextureDescriptor.texture2DDescriptor(pixelFormat:.bgra8Unorm,width:w,height:h,mipmapped:false)
    desc.storageMode = .shared;desc.usage=[.renderTarget,.shaderRead]
    let image=Study.value(r.device.makeTexture(descriptor:desc))
    let space=Study.value(CGColorSpace(name:CGColorSpace.sRGB))
    let context=CIContext(mtlDevice:r.device,options:[.cacheIntermediates:false])
    let g=Study.observationGame(r,a),encoder=JSONEncoder()
    encoder.outputFormatting = .sortedKeys
    defer {g.sceneryFeed.clearTestPreferences()}
    let saved=try encoder.encode(g.archive)
    let shared=try encoder.encode(Scenery(g.world,g.archive.region))
    g.frozen=true;g.command(343)
    let panel=g.lifePanel
    func layout() {
        g.refresh();g.layoutSubtreeIfNeeded();g.hud.layoutSubtreeIfNeeded();panel.layoutSubtreeIfNeeded()
        Study.require(g.showLife && g.window==nil && !panel.isHidden && !g.hud.isHidden)
        Study.require(g.bounds.contains(panel.frame) && !panel.frame.intersects(g.controls.frame))
        for tab in panel.tabs {
            Study.require(!tab.isHidden && tab.intrinsicContentSize.width<=tab.bounds.width+4,"tab clipped "+tab.title)
        }
    }
    func open(_ step:Int) {
        let (id,m)=steps[step]
        panel.select(id)
        panel.tabs[LifePanel.Page.letters.rawValue].performClick(nil)
        layout()
        Study.require(panel.visibleID==id && panel.page == .letters && panel.renderedText.contains(m.phoneLine))
    }
    func visit(_ step:Int) {
        let (id,m)=steps[step]
        let index=Study.value(panel.renderedMemoryTicks.firstIndex(of:m.tick))
        let button=panel.rowButtons[index]
        button.scrollToVisible(button.bounds);g.hud.layoutSubtreeIfNeeded()
        let p=NSPoint(x:button.bounds.midX,y:button.bounds.midY)
        let hit=g.hud.hitTest(g.hud.convert(p,from:button))
        Study.require(hit===button || hit?.isDescendant(of:button)==true,"letter link blocked")
        button.performClick(nil)
        Study.require(g.pollMomentReplay(wait:true))
        layout()
        Study.require(g.world.tick==m.tick && g.frozen && panel.visibleID==id)
        Study.require(g.excursion?.letterActor==id && g.excursion?.home != nil,"missing home for "+String(id))
        Study.require(panel.renderedText.contains(m.phoneLine))
        if step<2 {Study.require(!panel.renderedText.contains(steps[3].1.phoneLine))}
        Study.require(!g.canRegisterViewpoint && g.world.validResidentLives)
        print("LETTER_MOMENT",step,m.tick,g.world.day,g.world.clockLabel,id,m.text(in:g.world),m.phoneLine)
        fflush(stdout)
    }
    func closeUp(_ step:Int) {
        let id=steps[step].0
        let place=Study.value(g.excursion?.home),room=Study.value(RoomPlan(g.world,place))
        let seat=Study.value(room.mats.first(where:{g.world.people[$0.index].identity==id}))
        let lens=Study.value(room.observing(g.world,seat,close:true)).lens
        let worldPoint=room.shell.map(seat.point)+up*0.73
        let pt=r.matrix*F(worldPoint,1)
        let local=NSPoint(x:g.bounds.midX*CGFloat(1+pt.x/pt.w),y:g.bounds.midY*CGFloat(1+pt.y/pt.w))
        Study.require(g.bounds.contains(local) && !panel.frame.contains(local))
        let event=Study.value(NSEvent.mouseEvent(with:.leftMouseUp,location:g.convert(local,to:nil),
             modifierFlags:[],timestamp:1,windowNumber:0,context:nil,eventNumber:1,clickCount:1,pressure:1))
        g.mouseUp(with:event)
        Study.require(g.excursion?.lens.center==lens.center && g.excursion?.lens.radius==lens.radius,"failed to pick device")
    }
    func present(_ step:Int) {
        panel.returnButton.performClick(nil)
        layout()
        Study.require(g.replay==nil && g.excursion==nil && g.world.tick==a.world.tick)
        Study.require(panel.visibleID==steps[step].0 && panel.page == .letters)
    }
    func snap(_ name:String,_ id:Int?)throws {
        layout()
        r.fraction=1
        let cmd=g.renderTrackedScene(g.world,1,1.0/30,CACurrentMediaTime(),image)
        cmd.commit();cmd.waitUntilCompleted()
        if let error=cmd.error {throw error}
        if let id {
            Study.require(r.handsetNotes.activeIDs.contains(id),"no screen for "+String(id))
        } else {Study.require(r.handsetNotes.activeIDs.isEmpty)}
        guard let out else {return}
        let scene=Study.value(CIImage(mtlTexture:image,options:[.colorSpace:space])).oriented(.downMirrored)
        let hud=g.hud
        let bmp=Study.value(hud.bitmapImageRepForCachingDisplay(in:hud.bounds))
        hud.cacheDisplay(in:hud.bounds,to:bmp)
        let scale=CGAffineTransform(scaleX:CGFloat(w)/CGFloat(bmp.pixelsWide),y:CGFloat(h)/CGFloat(bmp.pixelsHigh))
        let overlay=CIImage(cgImage:Study.value(bmp.cgImage)).transformed(by:scale)
        try context.writePNGRepresentation(of:overlay.composited(over:scene),to:out.appendingPathComponent(name+".png"),
                                           format:.RGBA8,colorSpace:space)
    }
    for width in [900,1440] {
        g.frame=NSRect(x:0,y:0,width:width,height:width==900 ? 560:810)
        g.resize();open(0)
        try snap("page-"+String(width),nil)
    }
    for index in steps.indices {
        open(index);visit(index)
        try snap("room-"+String(index),steps[index].0)
        closeUp(index)
        try snap("hand-"+String(index),steps[index].0)
        present(index)
        Study.require(r.handsetNotes.activeIDs.isEmpty)
    }
    if let out,args.contains("--capture") {
        try watchMovie(g,to:out.appendingPathComponent("letters.mp4"),width:small ? 1920:3840,
                       height:small ? 1080:2160,frames:4*264) { i in
            let step=i/264
            switch i%264 {
            case 0:open(step)
            case 57:visit(step)
            case 124:closeUp(step)
            case 248:present(step)
            default:break
            }
            return (g.world,1)
        }
    }
    g.back()
    let after=try encoder.encode(g.archive)
    let external=try encoder.encode(Scenery(g.world,g.archive.region))
    Study.require(saved==after && shared==external && !g.showLife && g.excursion==nil && g.window==nil)
    print("LETTERS_OK",a.world.day,north,saved.count)
}
