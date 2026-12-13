import MetalKit

// Drive the real scheduler on a clean seed. The only controls are the clock,
// talk opt-in for this test process and camera. No placement or staged response.
func encounter(_ r:Renderer,_ mode:String)throws {
    _=NSApplication.shared
    let g=Game(r,true);g.isPaused=true;g.useTalk=true
    let store=Store(url:URL(fileURLWithPath:mode=="later" ? "later.plist":"encounter.plist"))
    if mode=="encounter" {
        g.archive=Archive(seed:13);g.previous=g.world;g.speed=4
        g.consider(CACurrentMediaTime())
        let deadline=Date().addingTimeInterval(5)
        while g.probeTask != nil && Date()<deadline {RunLoop.current.run(until:Date().addingTimeInterval(0.005))}
        guard g.modelReady else {print("model absent");return}
        while g.world.tick<2530 {g.advance(1.0/1200)}
        g.speed=0
        let started=Date()
        while g.world.council==nil && Date().timeIntervalSince(started)<38 {
            let t=CACurrentMediaTime()
            g.consider(t)
            RunLoop.current.run(until:Date().addingTimeInterval(1.0/60))
            g.advance(min(0.15,CACurrentMediaTime()-t))
        }
        guard let job=g.world.council else {print("no council");return}
        print("normal",job.meeting.started,job.at,job.meeting.receiver,job.meeting.helper,job.answer)
        for _ in 0..<1800 where g.world.council?.complete != true {g.archive.forward()}
        print("result",g.world.tick,g.world.council!.phase,g.world.council!.receipt)
        for person in g.world.people where [job.meeting.helper,job.meeting.receiver].contains(person.identity ?? -1) {
            print("resident",person.identity!,person.p)
        }
        try store.save(&g.archive);fflush(stdout)
    }
    let saved=try store.load()
    g.archive=saved;g.modelReady=true
    guard let event=saved.commands.last(where:{$0.kind==10}),let job=event.agreement else {return}
    let end=saved.world.tick
    let tick=event.tick
    let time=job.meeting.rendezvous ?? tick
    var player=saved.past(tick-24)
    let enc=JSONEncoder();enc.outputFormatting = .sortedKeys
    let live=try enc.encode(saved.world),recorded=try enc.encode(saved.past(end).world)
    precondition(live==recorded)
    print("replay",tick,time,end,live==recorded)
    let start=tick-24
    let short=mode != "turns"
    let skip=max(0,(time-83)-(tick+57))
    let waitFrames=(skip*3+15)/16
    let frames=short ? 240:(end-start+14-skip)*3+waitFrames
    var before=player.world
    r.camera=Camera();g.speed=0
    try movie(r,mode,frames){i in
        let frame=i-243
        g.speed=0
        var at=start+i/3
        if !short && frame>=0 && skip>0 {
            at=tick+57+min(skip,frame*16/3)+max(0,frame-waitFrames)/3
            if frame<waitFrames {g.speed=2}
        }
        let sub=Float((i-(frame>=waitFrames ? waitFrames:0))%3)/3
        if player.world.tick<at {before=player.world}
        player.seek(min(end,at),saved.commands)
        let w=player.world.interpolated(from:before,sub)
        r.fraction=sub
        g.showTalk=w.council != nil
        if g.showTalk {r.camera=g.followConversation(w,r.camera,1.0/30)}
        g.archive.world=w
        if i%4==0 {g.snapshotHUD()}
        if [116,180].contains(i) {try! capture(r,w,mode+String(i)+".png")}
        return w
    }
}

func laterInvitation(_ r:Renderer)throws {
    _=NSApplication.shared
    let g=Game(r,true);g.isPaused=true;g.useTalk=true
    g.archive=try Store(url:URL(fileURLWithPath:"encounter.plist")).load()
    let previous=g.world.council!.meeting
    let pair=Set([previous.receiver,previous.helper])
    g.consider(CACurrentMediaTime())
    let until=Date().addingTimeInterval(4)
    while g.probeTask != nil && Date()<until {RunLoop.current.run(until:Date().addingTimeInterval(0.005))}
    guard g.modelReady else {return}
    var tries=0
    while g.world.tick<42000 {
        g.archive.forward()
        if let next=g.world.invitation(),next.text.contains("以前も散歩"),Set([next.receiver,next.helper])==pair {
            if g.world.tick-(g.world.council?.at ?? 0)<=340 {continue}
            g.previous=g.world;g.speed=0
            print("another encounter",next.started,next.text);fflush(stdout)
            let clock=Date()
            while g.world.council!.meeting.started==previous.started && Date().timeIntervalSince(clock)<6 {
                let t=CACurrentMediaTime()
                g.consider(t)
                RunLoop.current.run(until:Date().addingTimeInterval(1.0/60))
                g.advance(min(0.15,CACurrentMediaTime()-t))
            }
            tries+=1
            guard let c=g.world.council,c.meeting.started != previous.started else {
                if tries>3 {return}
                for _ in 0..<130 {g.archive.forward()}
                continue
            }
            print("reunion decision",c.meeting,c.answer)
            guard Set([c.meeting.receiver,c.meeting.helper])==pair else {return}
            let snapshot=Store(url:URL(fileURLWithPath:"later.plist"))
            for _ in 0..<48 {g.archive.forward()}
            try snapshot.save(&g.archive)
            let saved=try snapshot.load()
            let enc=JSONEncoder();enc.outputFormatting = .sortedKeys
            let recorded=try enc.encode(saved.past(saved.world.tick).world),live=try enc.encode(g.world)
            precondition(live==recorded)
            print("later replay",live==recorded)
            try encounter(r,"later")
            return
        }
    }
    print("no second meeting in interval")
}
