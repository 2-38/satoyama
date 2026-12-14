import MetalKit

// A bad hash and a stalled connection call for different actions. Avoid
// restarting a multi-GB transfer on every frame (or on every launch).
struct ModelRecovery {
    private(set) var attempts=0
    private(set) var damaged=false
    var repairing=false

    mutating func delay(for error:Error)->Double? {
        guard let issue=error as? WeightIssue else {return nil}
        if issue == .corrupt {damaged=true}
        guard issue == .network || issue == .busy else {return nil}
        let seconds:[Double] = issue == .busy ? [2,5,15,30,60,90]:[10,30,90]
        guard attempts<seconds.count else {return nil}
        defer {attempts+=1}
        return seconds[attempts]
    }
}

extension Game {
    var talkTitle:String {
        if scriptedConsultation {return "条件試験"}
        if replay != nil {return "会話 記録"}
        if !useTalk {return "住民会話 切"}
        return modelReady ? "住民会話 入":"住民会話 待"
    }
    func toggleTalk(){
        guard creation==nil,replay==nil else {say("過去再生中は相談しません");return}
        stopTalk()
        useTalk.toggle();modelReady=false;nextProbe=0
        if !testing {UserDefaults.standard.set(useTalk,forKey:"satoyama-local-chat")}
        say(useTalk ? "端末内モデルを確認中　農村以降 A 会話 D 追跡":"相談を停止しました　通常の行動を継続")
        refresh()
    }
    var modelFolder:URL {
        if testing {return ResidentModel.trialFolder}
        return FileManager.default.urls(for:.cachesDirectory,in:.userDomainMask)[0].appendingPathComponent("run.kan.satoyama/Residents")
    }
    var partialBytes:Int {
        (try? residentChoice.file(modelFolder,true).resourceValues(forKeys:[.fileSizeKey]).fileSize) ?? 0
    }
    func chooseModel(_ choice:ResidentModel){
        guard replay==nil,creation==nil else {return}
        stopTalk();residentChoice=choice
        if !testing {UserDefaults.standard.set(choice.rawValue,forKey:"resident-choice")}
        lookForModel(CACurrentMediaTime())
    }
    func retryModel(){
        guard useTalk,probeTask==nil,!modelReady,creation==nil,replay==nil,!readonly else {return}
        let repair=modelRecovery.damaged || modelRecovery.repairing
        stopTalk()
        modelRecovery.repairing=repair
        lookForModel(CACurrentMediaTime())
    }
    func removeModel(){
        guard replay==nil,creation==nil,probeTask==nil else {return}
        if useTalk {toggleTalk()}
        do {
            try WeightTransfer(residentChoice,modelFolder).remove()
            modelStatus="削除済み"
        } catch {modelStatus=error.localizedDescription}
    }
    func lookForModel(_ now:Double){
        guard useTalk,!modelReady,now>=nextProbe,probeTask==nil,replay==nil,creation==nil,!readonly else {return}
        let id=talkID,choice=residentChoice,transfer=WeightTransfer(choice,modelFolder)
        let repair=modelRecovery.repairing
        if testing {transfer.studyFreeBytes=studyFreeBytes}
        let online = !testing || CommandLine.arguments.contains("--fetch-resident")
        nextProbe = .infinity
        modelStatus="準備中";modelFraction=0;verifying=false
        resuming=partialBytes>0
        transfer.progress={ [weak self] fraction,verify in
            DispatchQueue.main.async {
                guard let self,self.talkID==id,self.probeTask != nil else {return}
                self.verifying=verify;self.modelFraction=fraction
                self.modelStatus=(verify ? "SHA-256 照合中 ":self.resuming ? "続きから取得中 ":"取得中 ")+String(Int(fraction*100))+"%"
                if self.preferences.window.isVisible {self.preferences.sync()}
            }
        }
        probeTask=Task.detached(priority:.utility){ [weak self] in
            let result:Result<URL,Error>
            do {result = .success(try await transfer.prepare(network:online,repair:repair))}
            catch {result = .failure(error)}
            guard let self else {return}
            await MainActor.run {
                guard self.talkID==id,self.useTalk,self.replay==nil,self.creation==nil else {return}
                self.probeTask=nil
                switch result {
                case .success(let file):
                    ResidentEngine.shared.configure(choice,file)
                    self.modelRecovery=ModelRecovery()
                    self.modelReady=true;self.modelStatus="照合済み"
                case .failure(let error):
                    if let delay=self.modelRecovery.delay(for:error) {
                        self.nextProbe=CACurrentMediaTime()+delay
                        let why=(error as? WeightIssue) == .busy ? "別の里山が取得中です":"通信できません"
                        self.modelStatus=why+"。"+String(Int(delay))+"秒後に再試行します"
                    } else {
                        self.modelStatus=(error as? WeightIssue)?.localizedDescription ?? "モデルのファイルを確認できません"
                        self.say("住民の会話を準備できません。設定でもう一度お試しください")
                    }
                }
                if self.testing {print("resident",choice.title,self.modelStatus,self.world.tick);fflush(stdout)}
                self.preferences.sync()
                self.refresh()
            }
        }
    }
}

// Drive the same scheduling and callback path used by the view, leaving user defaults untouched.
func firstConversations(_ r:Renderer,_ mode:String)throws {
    _=NSApplication.shared
    let g=Game(r,true);g.isPaused=true;g.useTalk=true;g.speed=1
    if mode=="dawn" {g.archive=Archive(seed:13);g.previous=g.world}
    r.camera=Camera()
    var observed=false
    try movie(r,mode,1110){ i in
        RunLoop.current.run(until:Date().addingTimeInterval(0.002))
        g.advance(1.0/30)
        g.consider(CACurrentMediaTime())
        if g.world.era>=1 {g.speed=0}
        if let c=g.world.council,!observed {print("auto",g.world.tick,c.description);observed=true}
        r.fraction=Float(g.carry)
        let w=g.world.interpolated(from:g.previous,r.fraction)
        r.camera=g.followConversation(w,r.camera,1.0/30)
        if i%5==0 {g.snapshotHUD()}
        return w
    }
    g.stopTalk()
    print("startup",g.modelReady,g.world.era,g.world.tick,g.world.council?.description ?? "none")
    g.toggleTalk()
    let initial=g.archive.commands.count
    for _ in 0..<120 {g.advance(0.1);g.consider(CACurrentMediaTime())}
    Study.require(!g.useTalk && g.talkTask==nil && g.probeTask==nil && g.archive.commands.count==initial)
    g.command(8);g.toggleTalk()
    Study.require(g.replay != nil && !g.useTalk)
    print("offline toggle and replay suppression OK")
}

// Negative integration test with an empty offline cache. Never change
// the running daemon, notification permissions, user defaults or the live store.
func missingService(_ r:Renderer) {
    _=NSApplication.shared
    let g=Game(r,true)
    g.isPaused=true
    func key(_ value:String){
        g.keyDown(with:NSEvent.keyEvent(with:.keyDown,location:.zero,modifierFlags:[],timestamp:0,windowNumber:0,context:nil,characters:value,charactersIgnoringModifiers:value,isARepeat:false,keyCode:0)!)
    }
    g.command(4);key("c")
    Study.require(g.useTalk && g.tool==4)
    key("a");key("d")
    Study.require(g.tool==0 && g.showTalk && !g.watchTalk)
    g.consider(CACurrentMediaTime())
    let deadline=Date().addingTimeInterval(3)
    while g.probeTask != nil && Date()<deadline {RunLoop.current.run(until:Date().addingTimeInterval(0.01))}
    Study.require(!g.modelReady && g.probeTask==nil)
    g.speed=1
    for _ in 0..<1100 {g.advance(0.1);g.consider(CACurrentMediaTime())}
    Study.require(g.world.era>=1 && g.talkTask==nil && g.world.council==nil)
    let tick=g.world.tick
    key("t");key("c");key("a");key("d")
    Study.require(g.replay != nil && g.useTalk && g.showTalk && !g.watchTalk)
    g.consider(CACurrentMediaTime()+100)
    Study.require(g.probeTask==nil && g.talkTask==nil)
    key("t");key("c")
    Study.require(!g.useTalk && g.world.tick==tick)
    print("offline probe failed safely, C/A/D and replay OK, era",g.world.era,"tick",tick)
}

func dialogueStudy()throws {
    var adopted=0, count=0
    func query(_ m:Meeting,_ tag:String)->Answer? {
        let sem=DispatchSemaphore(value:0)
        var result:Answer?
        let task=LocalTalk.shared.request(m){answer,interval in
            result=answer
            if let a=answer {print(tag,m.started,m.receiver,m.helper,interval,a.request,a.reply,a.agree,a.fullLines ?? 0,a.firstGenerated ?? false,a.replyGenerated ?? false)}
            sem.signal()
        }
        guard sem.wait(timeout:.now()+28) == .success else {task.cancel();return nil}
        if let answer=result {if answer.silent != true {adopted+=answer.fullLines ?? 0;count+=answer.confirmed==nil ? 2:3}}
        else {print(tag,"invalid response")}
        fflush(stdout)
        return result
    }
    var reunion=false,refused=false
    for seed:UInt64 in [13,5,81] {
        var a=Archive(seed:seed)
        var invitations=0
        while a.world.tick<26500 && invitations<6 {
            a.forward()
            guard a.world.tick-(a.world.council?.at ?? -1000)>350,let m=a.world.invitation() else {continue}
            let again=m.text.contains("以前も散歩")
            invitations+=1
            guard let response=query(m,again ? "reunion":"new"),a.resolve(m,response) else {continue}
            for _ in 0..<2000 where !a.world.council!.complete {a.forward()}
            let copy=try PropertyListDecoder().decode(Archive.self,from:PropertyListEncoder().encode(a))
            let p=copy.past(a.world.tick)
            let enc=JSONEncoder();enc.outputFormatting = .sortedKeys
            let x=try enc.encode(p.world),y=try enc.encode(a.world)
            Study.require(x==y)
            if a.world.council!.phase==15 {refused=true}
            print("outcome",a.world.council!.phase,"replay",x==y)
            if again {reunion=true;break}
            if !reunion && a.world.council!.phase==14 {
                var future=a.world
                for _ in 0..<6800 {
                    future.step()
                    let arranged=future.tick>a.world.tick+3000
                    if arranged {
                        for j in future.people.indices where [m.receiver,m.helper].contains(future.people[j].identity ?? -1) {
                            future.people[j].p=P(future.people[j].identity==m.receiver ? 5:6,0)
                            future.people[j].crossing=nil
                            future.people[j].thirst=0.33;future.people[j].hunger=0.25
                        }
                    }
                    if let next=future.invitation(),next.text.contains("以前も散歩") {
                        if let response=query(next,arranged ? "placed-reunion":"reunion") {
                            var scene=Archive(seed:seed);scene.world=future
                            scene.snapshots=[Snapshot(world:future,count:0)]
                            Study.require(scene.resolve(next,response))
                            for _ in 0..<70 {scene.forward()}
                            let saved=try PropertyListDecoder().decode(Archive.self,from:PropertyListEncoder().encode(scene))
                            let recorded=saved.past(scene.world.tick)
                            let lhs=try enc.encode(recorded.world),rhs=try enc.encode(scene.world)
                            Study.require(lhs==rhs);print("reunion replay",lhs==rhs)
                        } else {continue}
                        reunion=true;break
                    }
                }
            }
            if reunion && refused {break}
        }
        if reunion && refused {break}
    }
    for type in [true,false] {
        var a=Archive()
        while a.world.tick<5500 {
            a.forward()
            if let m=a.world.meeting(type) {
                _=query(m,type ? "meal":"water");break
            }
        }
    }
    print("full dialogue lines",adopted,"complement",count-adopted,"reunion",reunion)
}

// Unattended restart trials. Each pair opens the very same archive, while
// model verification, startup and inference run against a moving clock.
func restartConversations(_ renderer:Renderer,matched:Bool=false)throws {
    _=NSApplication.shared
    let codec=JSONEncoder();codec.outputFormatting = .sortedKeys
    let g=Game(renderer,true);g.isPaused=true
    for seed:UInt64 in (CommandLine.arguments.contains("--additional") ? [31,72,71]:[13,81,37]) {
        var base=Archive(seed:seed)
        while base.world.tick<2400 && base.world.invitation()==nil && base.world.meeting()==nil {
            base.forward()
        }
        let store=Store(url:URL(fileURLWithPath:"source-\(seed).plist"))
        try store.save(&base)
        for rate in (CommandLine.arguments.contains("--projected") || CommandLine.arguments.contains("--fast-only") ? [1]:[0,1]) {
            g.stopTalk()
            g.archive=try store.load();g.previous=g.world;g.carry=0
            g.speed=rate;g.useTalk=true;g.frozen=false
            print("restart",seed,g.world.tick,g.rates[rate]);fflush(stdout)
            let start=CACurrentMediaTime(),endTick=base.world.tick+320
            var last=start
            while matched ? g.world.tick<endTick || g.talkTask != nil:last-start<13 {
                RunLoop.current.run(until:Date().addingTimeInterval(0.012))
                let now=CACurrentMediaTime()
                g.advance(now-last);last=now
                if !matched || g.world.tick<endTick {g.consider(now)}
                else if g.world.activeHazard {g.stopTalk()}
            }
            g.toggleTalk()
            g.consider(last+90)
            Study.require(!g.useTalk && g.talkTask==nil && g.probeTask==nil)
            let snapshot=try codec.encode(g.archive)
            g.command(8);g.useTalk=true
            g.advance(0.12);g.consider(last+120)
            Study.require(g.replay != nil && g.probeTask==nil && g.talkTask==nil)
            g.command(8);g.useTalk=false
            let live=try codec.encode(g.world)
            let restored=try codec.encode(g.archive.past(g.world.tick).world)
            let fresh=try codec.encode(g.archive)
            Study.require(snapshot==fresh && live==restored)
            let log=Store(url:URL(fileURLWithPath:"run-\(seed)-\(rate).plist"))
            try log.save(&g.archive)
            let disk=try codec.encode(log.load().world)
            Study.require(live==disk)
            print("verified",seed,rate,g.world.tick,g.archive.commands.filter{$0.kind==10}.map{$0.tick},g.world.council?.description ?? "-")
        }
    }
}

// Isolated forecast trial. Only project the two known walking segments until
// the next decision. No environment, policy, RNG or calendar updates.
extension World {
    func likelyToLeave(_ m:Meeting)->Bool {
        guard var x=people.first(where:{$0.identity==m.helper}),
              var y=people.first(where:{$0.identity==m.receiver}) else {return true}
        func move(_ p:inout Person,_ k:Int) {
            if p.next<=tick+k || p.pace<0.08 {return}
            let bank=p.p.x<0 ? -Walkway.bankX:Walkway.bankX
            let opposite=p.p.x*p.goal.x<0
            var end=p.goal
            if opposite || abs(end.y-p.p.y)>2.8 {
                if abs(bank-p.p.x)>0.105 {end=P(bank,0)}
                else if opposite {p.crossing=p.goal.x>0 ? 1:-1;return}
                else {end=P(bank,end.y)}
            }
            let d=end-p.p
            if length(d)>0.18 {
                p.p=Walkway.project(p.p+normalize(d)*min(1.08,p.pace)*0.1,era)
            }
        }
        for step in 0..<56 {
            move(&x,step);move(&y,step)
            if x.crossing != nil || y.crossing != nil || abs(x.p.y)>1.58 || abs(y.p.y)>1.58 ||
                abs(x.p.x)>=13 || abs(y.p.x)>=13 || distance(x.p,y.p)>=5 {return true}
        }
        return false
    }
}
