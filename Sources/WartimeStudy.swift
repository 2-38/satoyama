import MetalKit

// Follow one real, continuously occupied address across the blackout.
// Use the same family, eye and hour. No assignment or lamp is fabricated.
func wartimeStudy(_ r:Renderer)throws {
    let args=CommandLine.arguments
    let north=args.contains("--north"),small=args.contains("--small")
    let out=args.firstIndex(of:"--out").flatMap{args.dropFirst($0+1).first}.map{URL(fileURLWithPath:$0)}
    if let out {try FileManager.default.createDirectory(at:out,withIntermediateDirectories:true)}
    let old=r.camera,oldFraction=r.fraction
    defer {r.visiting=nil;r.camera=old;r.fraction=oldFraction}
    var a=civicVillage(north)
    if let region=a.region {r.region(region,a.origin)}
    var scenes=[World](),checkpoints=[Archive]()
    // The selection is made after simulation. Different villages can
    // provide different houses. Inspect the same tick of each evening.
    let periods=[297,299,303,306]
    for d in periods {
        let instant=d*Season.day+25*Season.pulse
        a.advanceCalendar(instant-Study.value(a.world.season).elapsed,reset:false)
        Study.require(a.world.validResidentLives && a.world.day==d+1)
        scenes.append(a.world)
        if args.contains("--capture") {checkpoints.append(a)}
    }
    let present=Study.value(a.world.lineage)
    var best:(id:Int,lot:Int,mark:Int,early:LifeMemory,late:LifeMemory)?
    for m in present.members {
        guard let events=m.life?.memories,
              let early=events.first(where:{$0.kind == .coveredWindows}),
              let late=events.first(where:{$0.kind == .lampsAgain}),
              let lot=early.lot,late.lot==lot,early.tick<late.tick else {continue}
        let homes=scenes.compactMap{RoomShell($0,HouseVisit(lot:lot,floor:0))}
        guard homes.count==scenes.count,homes.allSatisfy({$0==homes[0]}) else {continue}
        let mark=scenes.reduce(0) { sum,scene in
            let p=scene.people.first{$0.identity==m.id}
            let here=p?.passage?.inside==true && p?.passage?.lot==lot
            let glow=Int(scene.roomLight?[lot] ?? 0)
            return sum+(here ? 128:0)+glow
        }+(homes[0].levels==1 ? 1024:0)
        if mark>(best?.mark ?? -1) {best=(m.id,lot,mark,early,late)}
    }
    let pick=Study.value(best)
    let lot=pick.lot
    let house=Study.value(HouseLayout(scenes[0],lot))
    let resident=scenes[0].people.firstIndex{$0.identity==pick.id}
    let visit=HouseVisit(lot:lot,floor:house.bestFloor(scenes[0],for:resident))
    let shell=Study.value(RoomShell(scenes[0],visit))
    let inside=shell.view(aspect:16/9,angle:0.255,tilt:0.557)
    var street=shell.view(aspect:16/9,angle:0.086,tilt:0.292)
    street.radius=10.4;street.center=shell.center+up*1.74
    for (j,scene) in scenes.enumerated() {
        let plan=Study.value(RoomPlan(scene,visit))
        let levels=Study.value(scene.windowLight)
        let lamp=Study.value(scene.roomLight)[lot]
        Study.require(plan.shell==shell && plan.blackout==(j==1))
        Study.require(scene.horizons.wartime==(j==1) && scene.horizons.recovery==(j==2))
        if j==1 {Study.require(levels[lot]<=9 && lamp>=levels[lot])}
        if j==2 {Study.require(levels[lot]<=123 && lamp>=levels[lot])}
        if j==0 || j==3 {Study.require(levels[lot]==lamp)}
        let s=Scenery(scene,a.region)
        Study.require(s.windowLight==levels && s.scene()?.horizons==scene.horizons)
        let packet=Study.value(s.encoded())
        let shared=try PropertyListDecoder().decode(Scenery.self,from:packet)
        Study.require(shared.windowLight==levels)
        for key in ["roomLight","coveredWindows","lampsAgain","memories","life","socialStart"] {
            Study.require(packet.range(of:Data(key.utf8))==nil,"private field in saver: \(key)")
        }
        print("LIGHT",j,"lot",lot,"who",pick.id,scene.day,scene.clockLabel,"street",levels[lot],"lamp",lamp,"asleep or home",plan.mats.count)
        guard let out else {continue}
        r.fraction=1
        for kind in ["street","inside"] {
            r.visiting=kind=="inside" ? visit:nil
            r.camera=kind=="inside" ? inside:street
            let name="\(kind)-\(j)-day-\(scene.day).png"
            try capture(r,scene,out.appendingPathComponent(name).path,small ? 1536:3840,small ? 864:2160)
        }
    }
    r.visiting=nil
    let g=Study.observationGame(r,a)
    let encoder=JSONEncoder()
    encoder.outputFormatting = .sortedKeys
    let before=try encoder.encode(g.archive)
    g.frame.size=NSSize(width:1440,height:810)
    g.resize()
    Study.press(g,"n")
    let panel=g.lifePanel
    panel.select(pick.id)
    for memory in [pick.early,pick.late] {
        panel.tabs[LifePanel.Page.memories.rawValue].performClick(nil)
        let ordered=Study.value(g.world.lineage?.members[pick.id].life).memories.reversed()
        let index=Study.value(Array(ordered).firstIndex(of:memory))
        let row=panel.rowButtons[index]
        row.scrollToVisible(row.bounds)
        g.refresh();g.hud.layoutSubtreeIfNeeded()
        Study.require(panel.renderedText.joined().contains(memory.text(in:g.world)))
        if let out,memory==pick.early {
            g.applyMaterial(solidTest:true)
            g.still(out.appendingPathComponent("memory").path)
        }
        row.performClick(nil)
        Study.require(g.pollMomentReplay(wait:true))
        let w=g.world
        let actor=Study.value(w.people.first{$0.identity==pick.id})
        Study.require(w.tick==memory.tick && w.blackout==(memory.kind == .coveredWindows))
        Study.require(actor.passage?.inside==true && actor.passage?.lot==lot)
        Study.require(panel.visibleID==pick.id && panel.page == .now)
        print("WAR_MEMORY",pick.id,memory.kind,memory.tick,w.day,w.clockLabel,lot)
        panel.returnButton.performClick(nil)
        Study.require(g.replay==nil && g.world.tick==a.world.tick)
    }
    let after=try encoder.encode(g.archive)
    Study.require(before==after)
    if args.contains("--capture"),let out {
        let film=out.appendingPathComponent("darkened-windows.mp4")
        let captions=["灯火管制の前","戦時下　窓を覆う","復旧　明かりが戻る","日常に戻る"]
        let nightFrames=270,after=nightFrames*4
        try watchMovie(g,to:film,width:small ? 1920:3840,height:small ? 1080:2160,frames:after+210) { i in
            if i<after {
                let day=i/nightFrames,k=i%nightFrames
                if k==0 {
                    g.install(checkpoints[day])
                    g.chooseSpeed(0);g.frozen=false
                    g.say("区画 \(lot+1)　"+captions[day],3.5)
                    r.camera=street
                }
                if k==105 {
                    g.enterRoom(lot,level:visit.floor)
                    Study.require(g.excursion?.home==visit)
                }
                if k<105 {
                    r.camera.yaw=street.yaw-0.084+0.105*smooth(0,105,Float(k))
                } else {
                    let phase=smooth(105,285,Float(k))
                    var cam=inside
                    cam.yaw-=0.2*phase
                    cam.radius*=1-0.319*phase
                    cam.center=cam.center+up*(0.17*phase)-shell.axis*(0.39*phase)
                    g.excursion?.lens=cam
                }
            } else if i==after {
                g.install(a)
                g.chooseSpeed(0);g.frozen=false;g.until=0
                Study.press(g,"n")
                panel.select(pick.id)
                panel.tabs[LifePanel.Page.memories.rawValue].performClick(nil)
                Study.require(panel.visibleID==pick.id)
            }
            g.advance(1/30)
            if i%3==0 {g.refresh()}
            let f=Float(g.carry)
            return (g.world.interpolated(from:g.previous,f),f)
        }
    }
    print("WARTIME_OK",north,lot,pick.id,"personal recollection, N, same address, shared light only")
}
