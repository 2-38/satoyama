import MetalKit

// Drive the real scheduler on a clean seed. The only controls are the clock,
// talk opt-in for this test process and camera. No placement or staged response.
func encounter(_ r:Renderer,_ mode:String)throws {
    _=NSApplication.shared
    let g=Game(r,true);g.isPaused=true;g.useTalk=true
    let store=Store(url:URL(fileURLWithPath:mode=="later" ? "later.plist":"encounter.plist"))
    if mode=="encounter" || mode=="schedule" || mode=="fourth" {
        g.archive=Archive(seed:13);g.previous=g.world;g.speed=4
        g.consider(CACurrentMediaTime())
        let deadline=Date().addingTimeInterval(18)
        while g.probeTask != nil && Date()<deadline {RunLoop.current.run(until:Date().addingTimeInterval(0.005))}
        guard g.modelReady else {print("model absent");return}
        let begin=mode=="fourth" ? 7300:2530
        while g.world.tick<begin {g.advance(1.0/1200)}
        g.speed=0
        let started=Date()
        while g.world.council==nil && Date().timeIntervalSince(started)<38 {
            let t=CACurrentMediaTime()
            g.consider(t)
            RunLoop.current.run(until:Date().addingTimeInterval(1.0/60))
            g.advance(min(0.15,CACurrentMediaTime()-t))
        }
        if mode=="schedule" || mode=="fourth" {
            // Wait for a completed walk at a different hour. Advance only the
            // clock between approaches. Keep every decision in the same archive.
            for _ in 0..<(mode=="fourth" ? 1:12) {
                if let job=g.world.council {
                    for _ in 0..<1800 where g.world.council?.complete != true {g.archive.forward()}
                    print("attempt",job.meeting.started,job.meeting.slots ?? [],job.answer,g.world.council?.phase ?? -1)
                    fflush(stdout)
                    if mode=="fourth" || (job.meeting.hourLabel != "17時" && g.world.council?.phase==14) {break}
                }
                let prior=g.world.council?.meeting.started
                g.speed=4
                repeat {g.advance(1.0/1200)} while g.world.tick<52000 && (g.world.invitation()==nil || g.world.tick-(g.world.council?.at ?? -1000)<=340)
                if g.world.tick>=52000 {break}
                g.speed=0
                let from=Date()
                while g.world.council?.meeting.started==prior && Date().timeIntervalSince(from)<18 {
                    let t=CACurrentMediaTime()
                    g.consider(t)
                    RunLoop.current.run(until:Date().addingTimeInterval(1.0/60))
                    g.advance(min(0.15,CACurrentMediaTime()-t))
                }
            }
        }
        guard let job=g.world.council else {print("no council");return}
        print("normal",job.meeting.started,job.at,job.meeting.receiver,job.meeting.helper,job.answer)
        for _ in 0..<1800 where g.world.council?.complete != true {g.archive.forward()}
        if job.answer.silent==true {for _ in 0..<60 {g.archive.forward()}}
        let outcome=Study.value(g.world.council,"missing dialogue result")
        print("result",g.world.tick,outcome.phase,outcome.receipt)
        for person in g.world.people where [job.meeting.helper,job.meeting.receiver].contains(person.identity ?? -1) {
            print("resident",Study.value(person.identity),person.p)
        }
        try store.save(&g.archive);fflush(stdout)
    }
    // Playback only. An AppKit redraw must not warm or poll the live model.
    g.stillUI=true
    let saved=try store.load()
    g.archive=saved;g.modelReady=true
    guard let event=saved.commands.last(where:{$0.kind==10}),let job=event.agreement else {return}
    let end=saved.world.tick
    let tick=event.tick
    let time=job.meeting.rendezvous ?? tick
    Study.require(tick>=0 && end>=tick && end<Int.max/64 && time>=0 && time<Int.max/64,
                  "invalid dialogue timeline")
    var player=saved.past(tick-24)
    let enc=JSONEncoder();enc.outputFormatting = .sortedKeys
    let live=try enc.encode(saved.world),recorded=try enc.encode(saved.past(end).world)
    Study.require(live==recorded)
    print("replay",tick,time,end,live==recorded)
    if mode=="turns" {
        for age in [4,15,36,72] {
            var shades=Set<V>()
            for id in 0..<96 {
                let before=Outfit(id,age,false,false),after=Outfit(id,age,true,true)
                Study.require(before.coat==after.coat)
                shades.insert(before.coat)
            }
            Study.require(shades.count==12)
            print("outfit",age,shades.count)
        }
        for at in [tick,time] {
            let w=saved.past(at).world
            for id in [job.meeting.helper,job.meeting.receiver] {
                if let person=w.people.first(where:{$0.identity==id}),let resident=w.resident(person) {
                    let color=Outfit(id,resident.age(w.familyTime),w.era>=3,person.assignment != nil).coat
                    print("dye",at,w.era,id,color)
                }
            }
        }
    }
    let start=tick-24
    let short=mode != "turns" || !job.answer.agree
    let after=job.talkTicks+9
    let skip=short ? 0:max(0,min(time-83,end)-(tick+after))
    let waitFrames=(skip*3+15)/16
    let filmEnd=min(end,time+130)
    let frames=short ? 240+(job.talkTicks-48)*3:(filmEnd-start+14-skip)*3+waitFrames
    var before=player.world
    r.camera=Camera();g.speed=0
    let probe = CommandLine.arguments.contains("--lens-only")
    if probe {
        if CommandLine.arguments.contains("--portrait-shot") {g.setFrameSize(NSSize(width:900,height:1200))}
        if CommandLine.arguments.contains("--quiet-orbit") {g.reduceMotion=true}
    }
    func advanceFrame(_ i:Int) -> World {
        let frame=i-(24+after)*3
        g.speed=0
        var at=start+i/3
        if !short && frame>=0 && skip>0 {
            at=tick+after+min(skip,frame*16/3)+max(0,frame-waitFrames)/3
            if frame<waitFrames {g.speed=2}
        }
        let sub=Float((i-(frame>=waitFrames ? waitFrames:0))%3)/3
        if player.world.tick<at {before=player.world}
        player.seek(min(end,at),saved.commands)
        let w=player.world.interpolated(from:before,sub)
        if i%3==0 && !short && (w.tick==time || w.tick==time+70) {print("actual",w.tick,w.council?.description ?? "-")}
        r.fraction=sub
        g.showTalk=w.council != nil
        if g.showTalk {r.camera=g.followConversation(w,r.camera,1.0/30)}
        g.archive.world=w
        if mode=="turns",let c=w.council,[0,10,12,13].contains(c.phase),
           let a=w.people.first(where:{$0.identity==c.meeting.helper}),
           let b=w.people.first(where:{$0.identity==c.meeting.receiver}) {
            let lens=ConversationView(w,a,b,sub)
            let count=lens.coverage(r.camera.eye,0)
            print("coverage",i,w.tick,c.phase,count,(count & 9).nonzeroBitCount,count.nonzeroBitCount)
            if probe {
                let eye=r.camera.eye
                let vp=r.camera.vp(Float(g.bounds.width/g.bounds.height))*look(eye,r.camera.center)
                let p=vp*F(lens.markers[0],1),q=vp*F(lens.markers[3],1)
                let x=P(p.x,p.y)/max(0.01,p.w),y=P(q.x,q.y)/max(0.01,q.w)
                let car=lens.trafficMask(eye,0)
                let gap=lens.backdrop(eye,0)
                let edge=max(abs(x.x),abs(y.x),abs(x.y),abs(y.y))
                print("lens",i,w.tick,c.phase,count,car,gap,r.camera.yaw,r.camera.pitch,r.camera.radius,edge,abs(x.x-y.x))
            }
        }
        if probe { return w }
        if i%4==0 {g.snapshotHUD()}
        if [116,180,246].contains(i) || (!short && w.tick==time && i%3==0) {Study.run { try capture(r,w,mode+String(i)+".png") }}
        return w
    }
    if probe {
        Study.validateFrames(frames)
        for frame in 0..<frames { _=advanceFrame(frame) }
    } else { try movie(r,mode,frames,advanceFrame) }
}

func laterInvitation(_ r:Renderer)throws {
    _=NSApplication.shared
    let g=Game(r,true);g.isPaused=true;g.useTalk=true
    g.archive=try Store(url:URL(fileURLWithPath:"encounter.plist")).load()
    let previous=Study.value(g.world.council,"missing previous encounter").meeting
    let pair=Set([previous.receiver,previous.helper])
    g.consider(CACurrentMediaTime())
    let until=Date().addingTimeInterval(18)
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
            while g.world.council?.meeting.started==previous.started && Date().timeIntervalSince(clock)<6 {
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
            for _ in 0..<c.talkTicks {g.archive.forward()}
            try snapshot.save(&g.archive)
            let saved=try snapshot.load()
            let enc=JSONEncoder();enc.outputFormatting = .sortedKeys
            let recorded=try enc.encode(saved.past(saved.world.tick).world),live=try enc.encode(g.world)
            Study.require(live==recorded)
            print("later replay",live==recorded)
            try encounter(r,"later")
            return
        }
    }
    print("no second meeting in interval")
}

// A close look at the recorded wait, without moving either resident or
// requesting a new answer. The camera stays fixed relative to the bank.
func greetingStudy(_ r:Renderer) throws {
    let saved=try Store(url:URL(fileURLWithPath:"encounter.plist")).load()
    guard let job=saved.world.council,let g=job.greeting else {print("no greeting");return}
    let m=job.meeting,focus=saved.past(g.began).world
    let ids=[m.helper,m.receiver]
    let actors=ids.compactMap{id in focus.people.first{$0.identity==id}}
    guard actors.count==2 else {return}
    let center=(focus.footing(actors[0].p)+focus.footing(actors[1].p))*0.5
    let start=g.began-6,frames=(g.until-start+5)*3
    guard start>0,g.until+5<=saved.world.tick else {return}
    let side:Float=center.x>0 ? -1:1
    let angles:[(String,Float,Float,Float,Float)]=[
        ("greeting",0.90,2.48,1.08,0.27),("exchange",1.36,1.36,2.445,0.11),("steps",0.17,1.08,1.57,0.97)
    ]
    if CommandLine.arguments.contains("--angles") {
        let w=saved.past(g.began+26).world
        for (name,h,d,_,pitch) in angles {
            for k in 0...12 {
                r.camera=Camera(center:center+up*h,yaw:side*(0.52+0.175*Float(k)),pitch:pitch,radius:d)
                try capture(r,w,"\(name)-\(k).png",800,450)
            }
        }
        return
    }
    for (name,height,radius,yaw,pitch) in angles {
        r.camera=Camera(center:center+up*height,yaw:side*yaw,pitch:pitch,radius:radius)
        var player=saved.past(start),before=player.world
        var last=[Int:P](),touches=0
        var slide:Float=0,maxYaw:Float=0
        try movie(r,name,frames){frame in
            let tick=start+frame/3,sub=Float(frame%3)/3
            if player.world.tick<tick {before=player.world}
            player.seek(tick,saved.commands)
            let w=player.world.interpolated(from:before,sub)
            r.fraction=sub
            if name=="steps",tick>g.began,tick<=g.until {
                for (i,id) in ids.enumerated() {
                    guard let a=w.people.first(where:{$0.identity==id}) else {continue}
                    let turn=ConversationPose(w,a,sub)
                    maxYaw=max(maxYaw,abs(turn.yaw))
                    for j in 0..<2 {
                        let index=i*2+j
                        let p=turn.pivot
                        let f=(j==0 ? p?.left:p?.right) ?? .zero
                        if f.y>0 {last[index]=nil;continue}
                        let angle=a.heading+(p?.yaw ?? 0)+f.x
                        let ankle=a.p+P(cos(angle),-sin(angle))*(j==0 ? -0.088:0.088)
                        if let old=last[index] {slide=max(slide,distance(old,ankle));touches+=1}
                        last[index]=ankle
                    }
                }
            }
            return w
        }
        if name=="steps" {print("support frames",touches,"max ankle step m",slide,"neck rad",maxYaw)}
    }
}
