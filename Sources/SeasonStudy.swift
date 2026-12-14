import MetalKit

// Deterministic local dates and virtual absences. Only the command-line
// renderer is used, without opening a game, slot, network or UI.
func seasonStudy(_ r:Renderer) throws {
    let args=CommandLine.arguments
    let seed:UInt64=args.contains("--other") ? 37:81
    let start=Date(timeIntervalSince1970:1_797_224_400).addingTimeInterval(args.contains("--night") ? 28800:0)
    let japan=TimeZone(secondsFromGMT:32400)!
    let gulf=args.contains("--bay")
    let region=gulf ? Region.japan(args.contains("--north")):nil
    var setup=Setting()
    if let region {
        setup.coastline=true;setup.terrain=args.contains("--north") ? 2:1
        setup.latitude=region.lat;setup.climate=region.climate
    }
    var a=Archive.natural(seed:seed,setting:setup,region:region,at:start,zone:japan)
    r.region(region,seed)
    let village=Camera(center:V(0,-3,0),yaw:-0.46,pitch:0.80,radius:111)
    let creek=Camera(center:V(0,0.8,-1.7),yaw:0.1,pitch:0.24,radius:11.5)
    let woods=Camera(center:V(-1.7,1,1),yaw:-0.63,pitch:0.6,radius:49)
    r.camera=gulf ? coastalView:village
    r.showScale=false
    if args.contains("--film") {
        try returnVisits(r,&a,start,creek)
        return
    }
    try capture(r,a.world,"begin.png",1920,1080)
    r.camera=creek
    try capture(r,a.world,"brook.png",1600,900)
    r.camera=woods
    try capture(r,a.world,"woods.png",1600,900)
    for d in [7,14,30,70,155,261,365,385,550] {
        a.resume(at:CivilOrigin.instant(start)+d*Season.day)
        let w=a.world
        r.camera=gulf ? coastalView:village
        try capture(r,w,"season-\(d).png",1920,1080)
        if let camp=w.season?.camp,d<=70 {
            let p=w.site(camp)
            r.camera=Camera(center:pos(p)+up,yaw:p.y>0 ? 2.58:-0.52,pitch:0.52,radius:18)
            try capture(r,w,"hill-\(d).png",1600,900)
        }
        print("elapsed days",d,"clock",w.day,w.hour,w.settlement,w.population,w.lots.indices.filter{w.lots[$0].use != .vacant})
        fflush(stdout)
    }
    a.snapshots=[]
    let enc=JSONEncoder();enc.outputFormatting = .sortedKeys
    let actual=try enc.encode(a.world),again=try enc.encode(a.past(a.world.tick).world)
    Study.require(actual==again)
    r.camera=gulf ? coastalView:village
    try capture(r,a.past(0).world,"return.png",1920,1080)
    print("season replay",actual==again)
}

// Each cut resumes the very same archive. The clock between cuts uses
// the normal return path, motion within each shot is sampled at 30 fps.
private func returnVisits(_ r:Renderer,_ a:inout Archive,_ date:Date,_ river:Camera)throws {
    let days=[0,0,7,14,30,70,155,261,365,385]
    let length=90
    let first=CivilOrigin.instant(date)
    var synth=Ambience()
    var samples=[Float]()
    var previous=a.world
    try movie(r,"visits",days.count*length) { frame in
        let index=frame/length,f=frame%length,d=days[index]
        if f==0 {
            if d>0 {a.resume(at:first+d*Season.day)}
            previous=a.world
            print("cut",frame,a.world.day,a.world.clockLabel,a.world.population,a.world.settlement,
                  a.world.lots.filter{$0.use == .home}.count,a.world.lots.filter{$0.use == .tower}.count,
                  a.world.season?.highRise ?? -1)
        }
        if f%3==0 {
            previous=a.world;a.forward()
            a.lastWall=(a.lastWall ?? first)+1
        }
        let w=a.world,u=Float(f)/Float(length-1)
        let shift=smooth(0,1,u)-0.5
        let camp=w.season?.camp.map{w.site($0)} ?? P(2,4)
        let side:Float=camp.y>0 ? 1:-1
        if index==0 {
            r.camera=Camera(center:V(0,2.2,0),yaw:-0.62+0.15*shift,pitch:0.72,radius:59-6*shift)
        } else if index==1 {
            r.camera=river;r.camera.center.z-=shift*0.92;r.camera.radius-=shift*0.68
        } else if index<5 {
            r.camera=Camera(center:pos(camp)+up*1.1,yaw:(side>0 ? 2.58:-0.52)+0.09*shift,
                            pitch:0.52,radius:18-1.3*shift)
        } else {
            let t=Float(frame-length*5)/Float(length*5-1)
            r.camera=Camera(center:V(0,3+6*t,0),yaw:-0.67+0.34*t,pitch:0.81-0.11*t,radius:80+11*t)
        }
        r.fraction=Float(f%3)/3
        let (levels,coast)=Soundscape.mix(w,r.camera.eye)
        for _ in 0..<1600 {samples.append(synth.sample(levels,coast))}
        return w.interpolated(from:previous,r.fraction)
    }
    try samples.withUnsafeBytes {try Data($0).write(to:URL(fileURLWithPath:"visits.f32le"))}
    a.snapshots=[]
    let enc=JSONEncoder();enc.outputFormatting = .sortedKeys
    let direct=try enc.encode(a.world),replay=try enc.encode(a.past(a.world.tick).world)
    Study.require(direct==replay && a.validClock)
    print("visits timeline matches",a.world.tick,a.world.season?.highRise ?? -1)
}

// Re-play an agreement created by --report daytalk --save-replay.
// Only use the isolated working directory and the recorded responses.
// Skip the wait using the exact same target as the conversation panel.
func replayReturn(_ r:Renderer) throws {
    let file=URL(fileURLWithPath:"homecoming.plist")
    var a=try Store(url:file).load()
    a.snapshots=[]
    let end=Study.value(a.world.council)
    let text=Study.value(Conversation(a.world,a.commands))
    Study.require(end.complete && !text.silent)
    let start=Study.value(text.start)
    let clock=Study.value(SeasonTimeline(a.world,a.commands))
    let stop=end.at
    let after=min(stop,start+end.talkTicks)
    let waiting=a.past(after).world
    var cuts=[start...stop]
    if let jump=a.beforeRendezvous(waiting) {
        cuts=[start...after,jump...stop]
    }
    let duration=cuts.reduce(0){$0+$1.count}
    Study.require(duration>0 && duration<=3600)
    let frames=cuts.flatMap{Array($0)}
    var p=a.past(start)
    var before=p.world
    let lens=ConversationLens(renderer:r,bounds:CGRect(x:0,y:0,width:1600,height:900),
                              testing:false,reduceMotion:false)
    r.region(a.region,a.origin)
    r.showScale=false
    for line in text.lines {print("said",line.name,line.origin,line.text)}
    print("homecoming",a.origin,text.day,text.startClock,text.endClock ?? "-",text.status,end.receipt,cuts)
    var synth=Ambience(),sound=[Float]()
    var previousPhase = -1
    try movie(r,"homecoming",frames.count*3) { i in
        let frame=frames[i/3]
        let fresh=i==0 || frame>p.world.tick+1
        if frame>p.world.tick {
            before=p.world
            p.seek(frame,a.commands)
            if fresh {before=p.world}
        }
        let u=Float(i%3+1)/3
        let w=p.world.interpolated(from:before,u)
        r.fraction=u
        if fresh {
            let focus=Study.value(lens.observeDelivery(w))
            r.camera=focus
            // Start the cut with a stable view, without touching the world.
            for _ in 0..<60 {r.camera=lens.followConversation(w,r.camera,1.0/30)}
        } else {r.camera=lens.followConversation(w,r.camera,1.0/30)}
        let phase=w.council?.phase ?? -1
        if fresh || previousPhase != phase || (i<201 && i%72==0) {
            print("frame",i,frame,clock.clock(frame),phase,"eyes",r.camera.eye)
            previousPhase=phase
        }
        let (levels,coast)=Soundscape.mix(w,r.camera.eye)
        for _ in 0..<1600 {sound.append(synth.sample(levels,coast))}
        return w
    }
    try sound.withUnsafeBytes{try Data($0).write(to:URL(fileURLWithPath:"homecoming.f32le"))}
    p.seek(a.world.tick,a.commands)
    let encoder=JSONEncoder();encoder.outputFormatting = .sortedKeys
    let reloaded=try encoder.encode(a.world),played=try encoder.encode(p.world)
    Study.require(reloaded==played)
    print("whole replay matches",a.world.tick,"frames",frames.count*3)
}
