import MetalKit

// Follow the same inhabited village through the first scheduled flights,
// jet era and year ten. Route controls are the ones used by the menu.
func airTravelStudy(_ r:Renderer)throws {
    let args=CommandLine.arguments
    let out=args.firstIndex(of:"--out").flatMap{args.dropFirst($0+1).first}.map{URL(fileURLWithPath:$0)}
    let small=args.contains("--small"),north=args.contains("--north")
    if let out {try FileManager.default.createDirectory(at:out,withIntermediateDirectories:true)}
    let seed:UInt64=args.contains("--quay") ? 9:81
    var a=civicVillage(north,seed)
    let g=Study.observationGame(r,a)
    let opcode=TownLens.aircraft.rawValue
    g.command(opcode)
    Study.require(g.excursion==nil)
    var routes=[Archive]()
    let eras:[(Int,Airliners.Design,String)]=[(305,.propeller,"propeller"),(311,.fourJet,"four"),(355,.twinJet,"twin"),(3650,.blended,"future")]
    for (day,type,name) in eras {
        if day==3650 {
            if args.contains("--first-year") {break}
            if let i=args.firstIndex(of:"--voyage-source"),let filename=args.dropFirst(i+1).first {
                let url=URL(fileURLWithPath:filename)
                let prior=try PropertyListDecoder().decode(Archive.self,from:Data(contentsOf:url))
                Study.require(prior.origin==seed && prior.world.setting.terrain==a.world.setting.terrain)
                Study.require(prior.world.season?.elapsed==3650*Season.day-1 && prior.validClock)
                a=prior
            }
        }
        let target=day*Season.day
        a.advanceCalendar(target-Study.value(a.world.season).elapsed)
        if day==355 && args.contains("--quay") {
            for _ in 0..<543 {a.forward()}
        }
        print("flight",day,seed,a.world.tick,a.world.era,a.world.clockLabel)
        Study.require(Airliners.design(a.world)==type)
        routes.append(a)
        g.install(a)
        g.frozen=true
        let outside=r.camera.viewpointPose
        let e=JSONEncoder()
        e.outputFormatting = .sortedKeys
        let saved=try e.encode(g.archive)
        let original=Study.value(Airliners.flight(g.world))
        let visual=Study.value(Scenery(g.world,g.archive.region).scene())
        let other=Study.value(Airliners.flight(visual))
        Study.require(original.center==other.center && original.top==other.top && original.spin==other.spin)
        g.command(opcode)
        for close in [true,false] {
            try Study.frame(g)
            let lens=Study.value(g.lastView)
            let expected=Study.value(Airliners.camera(in:g.world,close:close,fraction:r.fraction))
            Study.require(g.excursion?.town == .aircraft && distance(lens.eye,expected.eye)<0.0001)
            Study.require(!r.airborne && r.camera.viewpointPose==outside && g.currentViewpointPose()==nil)
            Study.require(!g.canRegisterViewpoint && g.window==nil && lens.eye.y.isFinite)
            if let out {
                let prior=r.camera
                r.camera=lens;r.airborne=true
                defer {r.camera=prior;r.airborne=false}
                let file=name+(close ? "-close.png":"-wide.png")
                try capture(r,g.world,out.appendingPathComponent(file).path,small ? 1536:3840,small ? 864:2160)
            }
            Study.press(g,"\t",code:48)
        }
        g.back()
        let final=try e.encode(g.archive)
        Study.require(g.excursion==nil && final==saved && r.camera.viewpointPose==outside)
    }
    if let out,args.contains("--capture") {
        let n=300
        try watchMovie(g,to:out.appendingPathComponent("flights.mp4"),width:small ? 1920:3840,
                       height:small ? 1080:2160,frames:n*routes.count) { i in
            if i%n==0 {
                g.install(routes[i/n])
                g.chooseSpeed(0);g.frozen=false;g.until=0
                g.command(opcode)
            }
            if i%n==150 {Study.press(g,"\t",code:48)}
            g.advance(1/30)
            if i%3==0 {g.refresh()}
            let f=Float(g.carry)
            return (g.world.interpolated(from:g.previous,f),f)
        }
    }
    print("AIR_TRAVEL_OK",north,seed,routes.count)
}
