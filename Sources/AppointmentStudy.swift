import MetalKit

// Replay a recorded decision on the revised street network. Recreate it from
// the seed and the exact tick of the answer, never transplant later snapshots.
func replayAppointment(_ r:Renderer)throws {
    let input=try Store(url:URL(fileURLWithPath:"input.plist")).load()
    guard let event=input.commands.last(where:{$0.kind==10}),let job=event.agreement,
          let time=job.meeting.rendezvous else {return}
    var a=Archive(seed:input.origin,setting:input.world.setting,region:input.region)
    for _ in 0..<event.tick {a.forward()}
    guard a.resolve(job.meeting,job.answer) else {print("stale recording");return}
    var previous=10
    for _ in 0..<1600 where a.world.council?.complete != true {
        a.forward()
        if let state=a.world.council,state.phase != previous {
            previous=state.phase
            print("appointment",event.tick,time,a.world.tick,state.description,state.receipt)
        }
    }
    let store=Store(url:URL(fileURLWithPath:"encounter.plist"))
    try store.save(&a)
    try encounter(r,"turns")
}

// Same neighbours. Change only the helper's duty to isolate the effect of
// returning from work. The model is free to decline the remaining time.
func lateAppointment(_ r:Renderer)throws {
    _=NSApplication.shared
    let g=Game(r,true)
    g.isPaused=true
    var a=Archive(seed:13)
    while a.world.tick<2530 {a.forward()}
    guard let original=a.world.invitation(),
          let i=a.world.people.firstIndex(where:{$0.identity==original.helper}) else {return}
    a.world.people[i].intent="通勤"
    a.snapshots=[Snapshot(world:a.world,count:0)]
    guard let m=a.world.invitation(),m.helper==original.helper,m.receiver==original.receiver else {return}
    print("conditioned",m.text)
    let sem=DispatchSemaphore(value:0)
    var response:Answer?
    let task=LocalTalk.shared.request(m){answer,duration in
        response=answer;print("late answer",duration,String(describing:answer));sem.signal()
    }
    guard sem.wait(timeout:.now()+30) == .success else {task.cancel();return}
    guard let response,a.resolve(m,response) else {print("not applied");return}
    g.archive=a
    g.useTalk=true;g.toggleTalk()
    Study.require(!g.useTalk)
    var phase=10
    for _ in 0..<1600 where g.world.council?.complete != true {
        g.archive.forward()
        if let state=g.world.council,state.phase != phase {
            phase=state.phase
            print("late",g.world.tick,state.description,state.receipt)
        }
        if g.world.tick==m.started+51 {
            g.archive=try PropertyListDecoder().decode(Archive.self,from:PropertyListEncoder().encode(g.archive))
        }
    }
    Study.require(g.talkTask==nil && g.archive.commands.count==1)
    let store=Store(url:URL(fileURLWithPath:"encounter.plist"))
    try store.save(&g.archive)
    try encounter(r,"opening")
}

// Re-use the old decision without changing the residents, weather or RNG.
func streetComparison(_ r:Renderer)throws {
    var a=try Store(url:URL(fileURLWithPath:"input.plist")).load()
    guard let event=a.commands.last(where:{$0.kind==10}),let m=event.agreement?.meeting else {return}
    let old=a.past(a.world.tick)
    let enc=JSONEncoder();enc.outputFormatting = .sortedKeys
    let lhs=try enc.encode(old.world),rhs=try enc.encode(a.world)
    Study.require(lhs==rhs)
    a.world=a.past(event.tick).world
    a.snapshots.removeAll{$0.world.tick>event.tick}
    a.history.removeAll{$0.tick>event.tick}
    a.commands.removeAll{$0.tick>event.tick}
    a.upgradeStreets()
    print("old replay true",event.tick,m.hourLabel)
    var phase=10
    for _ in 0..<1500 where a.world.council?.complete != true {
        a.forward()
        if let job=a.world.council,job.phase != phase {
            print("stage",a.world.tick,job.description,job.receipt)
            if let step=job.progress {print("metres",step.together,"moving",step.moving,"gap",distance(step.lastA,step.lastB))}
            phase=job.phase
        }
    }
    let store=Store(url:URL(fileURLWithPath:"encounter.plist"))
    try store.save(&a)
    try encounter(r,"turns")
}
