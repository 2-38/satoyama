import MetalKit

extension Game {
    func residentStudy(){
        Study.require(testing)
        let base=CACurrentMediaTime()
        archive=Archive(seed:13)
        speed=0;watchTalk=true;previous=world
        command(24)
        preferences.conversation.performClick(nil)
        Study.require(useTalk)
        let switching=CommandLine.arguments.contains("--switch-model")
        // A deliberately short final file and a complete, unverified
        // download in a private TrialWeights folder. No network required.
        let repairing=CommandLine.arguments.contains("--repair-model")
        var ready=0.0,stage=0
        func poll(){
            let t=CACurrentMediaTime()
            if t-base>480 || (ready>0 && t-ready>70) {
                print("timeout",modelStatus,world.tick);NSApp.terminate(nil);return
            }
            switch stage {
            case 0 where repairing && probeTask==nil:
                Study.require(!modelReady && modelRecovery.damaged)
                Study.require(preferences.action.title=="再取得")
                Study.require(partialBytes==residentChoice.bytes)
                captureOwnWindow("damaged",subject:preferences.window)
                stage=20
            case 20 where t-base>1.2:
                preferences.action.performClick(nil)
                Study.require(probeTask != nil && modelRecovery.repairing)
                stage=21
            case 21 where verifying:
                captureOwnWindow("repairing",subject:preferences.window)
                stage=1
            case 0 where !repairing && t-base>0.6:
                captureOwnWindow("preparing",subject:preferences.window);stage=switching ? 5:1
            case 5 where t-base>1.3:
                preferences.action.performClick(nil)
                Study.require(!useTalk && probeTask==nil && partialBytes>0)
                stage=6
            case 6 where t-base>2:
                captureOwnWindow("interrupted",subject:preferences.window);stage=7
            case 7 where t-base>3:
                preferences.action.performClick(nil);stage=8
            case 8 where verifying:
                captureOwnWindow("verifying",subject:preferences.window);stage=1
            case 9 where talkTask != nil:
                chooseModel(.qwen)
                Study.require(talkTask==nil && !modelReady)
                frozen=true;stage=10
            case 10 where modelReady:
                Study.require(world.council==nil && ResidentEngine.shared.model == .qwen)
                frozen=false;stage=11
            case 11 where talkTask != nil:
                command(8)
                Study.require(replay != nil && probeTask==nil && talkTask==nil)
                ready=t;stage=12
            case 12 where t-ready>5:
                Study.require(archive.world.council==nil && probeTask==nil && talkTask==nil)
                print("cancel/resume, switch and replay during inference: no stale decision")
                NSApp.terminate(nil);return
            case 1 where modelReady:
                ready=t
                if repairing {
                    Study.require(!modelRecovery.repairing && !modelRecovery.damaged && partialBytes==0)
                    print("verified repair",residentChoice.title,residentChoice.bytes)
                }
                print("hash ready",world.tick,t-base)
                preferences.sync();captureOwnWindow("model",subject:preferences.window)
                stage=2
            case 2 where t-ready>1:
                preferences.window.close()
                while world.tick<2530 {archive.forward()}
                previous=world;measurements=Measurements()
                print("reached",world.tick,world.era,drawableSize)
                stage=switching ? 9:3
            case 3 where world.council != nil:
                measurements?.summarize("first inference")
                measurements=nil
                print("decision",Study.value(world.council).answer)
                captureOwnWindow("consult",movie:true);ready=t;stage=4
            case 4 where t-ready>12:
                frozen=true
                for _ in 0..<1800 where archive.world.council?.complete == false {archive.forward()}
                let save=Store(url:URL(fileURLWithPath:"native.plist"))
                Study.run { try save.save(&archive) }
                let copy=Study.run { try save.load() },past=copy.past(copy.world.tick)
                let encoder=JSONEncoder();encoder.outputFormatting = .sortedKeys
                let data=Study.run { try encoder.encode(archive.world) }
                let loaded=Study.run { try encoder.encode(copy.world) }
                let replayed=Study.run { try encoder.encode(past.world) }
                Study.require(data == loaded && data == replayed)
                let result=Study.value(archive.world.council,"lost resident agreement")
                print("outcome",archive.world.tick,result.phase,result.receipt,"save/replay matched")
                let tick=archive.world.tick
                command(8);consider(t+300)
                Study.require(replay != nil && !modelReady && probeTask==nil && talkTask==nil && archive.world.tick==tick)
                NSApp.terminate(nil);return
            default:break
            }
            DispatchQueue.main.asyncAfter(deadline:.now()+0.1){poll()}
        }
        poll()
    }
}

// Run under a process-local network denial. The sibling model and save
// are sentinels. Never open or clone a live world, preferences or model.
func failureStudy(_ renderer:Renderer)throws {
    _=NSApplication.shared
    let g=Game(renderer,true)
    g.isPaused=true
    let root=g.modelFolder,fm=FileManager.default
    guard !fm.fileExists(atPath:root.path),CommandLine.arguments.contains("--fetch-resident") else {throw WeightIssue.busy}
    g.consider(CACurrentMediaTime())
    Study.require(!g.useTalk && g.probeTask==nil && !fm.fileExists(atPath:root.path))
    let model=ResidentModel.gemma,path=model.file(root),part=model.file(root,true)
    let sibling=ResidentModel.qwen.file(root)
    let store=Store(url:root.appendingPathComponent("other-world.plist"))
    var other=Archive(seed:45)
    try store.save(&other)
    try Data([42]).write(to:sibling)
    func check(_ reason:String)throws {
        g.toggleTalk()
        g.consider(CACurrentMediaTime())
        let limit=Date().addingTimeInterval(40)
        while g.probeTask != nil && Date()<limit {
            RunLoop.current.run(until:Date().addingTimeInterval(0.01))
        }
        guard g.probeTask==nil,!g.modelReady,g.modelStatus.contains(reason) else {throw WeightIssue.invalid}
        let before=g.world.tick
        for _ in 0..<100 {g.advance(0.1);g.consider(CACurrentMediaTime())}
        Study.require(g.world.tick>before && g.talkTask==nil && g.world.council==nil)
        print("continued",before,g.world.tick,reason)
        g.removeModel()
        let checkWorld=try store.load(),sentinel=try Data(contentsOf:sibling)
        Study.require(!g.useTalk && checkWorld.id==other.id && sentinel==Data([42]))
        Study.require(!fm.fileExists(atPath:path.path) && !fm.fileExists(atPath:part.path))
    }
    try check("通信")
    // Advance just the scheduler clock, so a disconnected machine cannot
    // spin or start new work while the owner has switched conversations off.
    g.toggleTalk()
    for (n,seconds) in [10.0,30,90,0].enumerated() {
        let t=CACurrentMediaTime()
        if n>0 {
            g.consider(g.nextProbe-0.001)
            Study.require(g.probeTask==nil)
        }
        g.consider(max(t,g.nextProbe))
        let timeout=Date().addingTimeInterval(40)
        while g.probeTask != nil && Date()<timeout {
            RunLoop.current.run(until:Date().addingTimeInterval(0.01))
        }
        Study.require(g.probeTask==nil && !g.modelReady && g.modelStatus.contains("通信"))
        if seconds>0 {Study.require(g.nextProbe>=t+seconds && g.nextProbe.isFinite)}
        else {Study.require(g.nextProbe == .infinity)}
    }
    g.toggleTalk()
    g.consider(CACurrentMediaTime()+500)
    Study.require(g.probeTask==nil && g.modelRecovery.attempts==0)
    g.removeModel()
    print("bounded retries, cancellation OK")
    try Data([1]).write(to:path)
    try check("サイズ")
    try Data([1]).write(to:path)
    try Data([2,3]).write(to:part)
    g.toggleTalk();g.consider(CACurrentMediaTime())
    let cap=Date().addingTimeInterval(30)
    while g.probeTask != nil && Date()<cap {
        RunLoop.current.run(until:Date().addingTimeInterval(0.01))
    }
    Study.require(g.modelRecovery.damaged && !g.modelReady)
    g.retryModel()
    while g.probeTask != nil && Date()<cap {
        RunLoop.current.run(until:Date().addingTimeInterval(0.01))
    }
    let unmodified=try Data(contentsOf:path),pending=try Data(contentsOf:part)
    Study.require(!g.modelReady && g.probeTask==nil && g.modelStatus.contains("通信"))
    Study.require(unmodified==Data([1]) && pending==Data([2,3]))
    g.removeModel()
    print("failed repair preserved previous file and resume offset")
    try Data([1]).write(to:path)
    let h=try FileHandle(forWritingTo:path);try h.truncate(atOffset:UInt64(model.bytes));try h.close()
    try check("SHA-256")
    g.studyFreeBytes=0
    try check("空き容量")
    try fm.createSymbolicLink(at:part,withDestinationURL:sibling)
    do {
        try WeightTransfer(model,root).remove()
        Study.fail("linked entry removed")
    } catch WeightIssue.changed {}
    let protected=try Data(contentsOf:sibling)
    Study.require(protected==Data([42]))
    try fm.removeItem(at:part)
    try fm.removeItem(at:sibling)
    print("off, offline, short, corrupt, capacity, sibling model and save intact")
}
