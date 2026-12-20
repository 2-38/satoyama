import MetalKit

// The service time belongs to the recording. Never construct a train for
// the camera: advance the real clock until the desired service is present.
func trainStudy(_ r:Renderer)throws {
    let args=CommandLine.arguments
    let out=args.firstIndex(of:"--out").flatMap{args.dropFirst($0+1).first}.map{URL(fileURLWithPath:$0)}
    if let out {try FileManager.default.createDirectory(at:out,withIntermediateDirectories:true)}
    let small=args.contains("--small"),north=args.contains("--north")
    var a=civicVillage(north)
    let late=args.contains("--night") ? 8*36000:0
    let g=Study.observationGame(r,a)
    let command=TownLens.railway.rawValue
    let encoder=JSONEncoder();encoder.outputFormatting = .sortedKeys
    var clips=[(Archive,Int,Int)]()
    func at(_ step:Int,_ next:(Railway.Run)->Bool) {
        a.advanceCalendar(step*Season.day+late-Study.value(a.world.season).elapsed)
        for _ in 0..<1500 {
            if let service=Railway.run(a.world,1),next(service) {return}
            a.forward()
        }
        Study.fail("no scheduled train on day \(step+1)")
    }
    func still(_ which:Int,_ name:String)throws {
        g.showTown(.railway,which)
        try Study.frame(g,1280,720)
        let lens=Study.value(g.lastView)
        Study.require(!r.airborne && g.excursion?.town == .railway && !g.canRegisterViewpoint)
        if which==2 {
            Study.require(lens.eye.z<52.46 && lens.eye.y>Railway.elevation(P(lens.eye.x,lens.eye.z))+1.45)
        }
        guard let out else {return}
        let original=r.camera
        defer {r.camera=original;r.airborne=false}
        r.camera=lens;r.airborne=true;r.fraction=1
        try capture(r,g.world,out.appendingPathComponent(name+".png").path,small ? 1536:3840,small ? 864:2160)
    }
    g.command(command)
    Study.require(g.excursion==nil && Railway.run(g.world,1)==nil)
    for d in [258,272,298,302,313] {
        let name=String(d)
        at(d) {train in
            train.line.closed || (train.direction==1 && !train.pass && train.stopped && (3.83...4.02).contains(train.dwell))
        }
        g.install(a);g.frozen=true
        let saved=try encoder.encode(g.archive)
        let shared=Study.value(Scenery(g.world,g.archive.region).scene())
        let service=Study.value(Railway.run(g.world,1))
        let twin=Study.value(Railway.run(shared,1))
        Study.require(twin.line==service.line && twin.x==service.x && twin.door==service.door)
        Study.require((d==298) == service.line.closed && (d==302) == service.line.recovery)
        Study.require(d==298 ? !service.active && service.door==0 && Railway.travellers(service).isEmpty:service.stopped && service.door==1)
        Study.require(Mesh.railwayStaticKey(shared)==Mesh.railwayStaticKey(g.world))
        print("TRAIN",d,g.world.tick,Railway.status(g.world) ?? "missing",service.door,service.x,service.train)
        let outside=r.camera.viewpointPose
        Study.press(g,"z")
        let panel=g.horizonPanel
        let doc=Study.value(panel.scroll.documentView)
        Study.value(doc.subviews.compactMap{$0 as? NSButton}.first{$0.tag==d}).performClick(nil)
        panel.primary.performClick(nil)
        Study.require(g.excursion?.town == .railway && !g.showHorizons)
        for i in 0...3 {
            Study.require(g.excursion?.destination == .town(.railway,i))
            Study.press(g,"\t",code:48)
        }
        try still(0,name+"-arrival")
        try still(1,name+"-platform")
        if d != 302 {try still(3,name+"-area")}
        g.back()
        let after=try encoder.encode(g.archive)
        Study.require(after==saved && g.excursion==nil && outside==r.camera.viewpointPose)
        let pause=d==298 ? 150:d==302 ? 156:189
        clips.append((a,1,pause))
        if d==298 {continue}
        at(d) {train in
            let x=train.x+train.direction*train.line.focus
            return train.active && train.direction>0 && (5...6.3).contains(x) && !train.pass
        }
        g.install(a);g.frozen=true
        try still(0,name+"-driver")
        try still(2,name+"-bridge")
        // Return to a previous recorded service without recording any extra time.
        let dock=Study.value(clips.last).0
        g.back()
        g.replay=g.archive.past(dock.world.tick)
        g.command(command)
        try Study.frame(g)
        let found=Study.value(Railway.run(g.world,1))
        Study.require(found.x==service.x && found.dwell==service.dwell && found.direction==service.direction)
        g.back();g.replay=nil
        if d != 302 {
            let start=max(dock.world.tick,a.world.tick-48)
            var crossing=dock
            while crossing.world.tick<start {crossing.forward()}
            clips.append((crossing,0,258))
        }
    }
    at(313) {train in train.pass && train.direction<0 && train.active && train.x>41}
    clips.append((a,2,189))
    g.install(a);g.chooseSpeed(4);g.command(command)
    Study.require(g.excursion?.town == .railway && g.effectiveRate==1)
    g.chooseSpeed(4)
    Study.require(g.excursion==nil && g.effectiveRate>4)
    if args.contains("--capture"),let out {
        let duration=clips.reduce(0){$0+$1.2}
        var index=0,start=0
        try watchMovie(g,to:out.appendingPathComponent("trains.mp4"),width:small ? 1920:3840,
                       height:small ? 1080:2160,frames:duration) { frame in
            if frame==start+clips[index].2 {
                start=frame;index+=1
            }
            let (a,lens,_)=clips[index]
            if frame==start {
                g.install(a);g.frozen=false;g.chooseSpeed(0);g.until=0
                g.showTown(.railway,lens)
            }
            g.advance(1/30)
            if frame%3==0 {g.refresh()}
            let f=Float(g.carry)
            return (g.world.interpolated(from:g.previous,f),f)
        }
    }
    print("TRAIN_OK",north,clips.count)
}
