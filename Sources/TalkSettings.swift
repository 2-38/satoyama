import MetalKit

extension LocalTalk {
    // Probe a fixed loopback endpoint only. There is deliberately no pull path.
    func probe(_ completion:@escaping (Bool)->Void)->URLSessionTask {
        let port=Array(CommandLine.arguments.suffix(2))==["--report","offline"] ? 1:11434
        var r=URLRequest(url:URL(string:"http://127.0.0.1:\(port)/api/tags")!)
        r.timeoutInterval=2
        let task=session.dataTask(with:r){data,response,error in
            guard error==nil,(response as? HTTPURLResponse)?.statusCode==200,
                  let data,data.count<524288,let root=try? JSONSerialization.jsonObject(with:data) as? [String:Any],
                  let models=root["models"] as? [[String:Any]] else {completion(false);return}
            completion(models.contains{$0["name"] as? String==Self.model})
        }
        task.resume();return task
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
    func lookForModel(_ now:Double){
        guard useTalk,!modelReady,now>=nextProbe,probeTask==nil,replay==nil,creation==nil else {return}
        let id=talkID
        nextProbe=now+90
        probeTask=LocalTalk.shared.probe{[weak self] ok in
            DispatchQueue.main.async {
                guard let self,self.talkID==id,self.useTalk else {return}
                self.probeTask=nil;self.modelReady=ok
                self.say(ok ? "端末内の会話が有効　農村から A 会話 D 追跡":"モデルが見つからず通常行動を続けます　C で切替")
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
    precondition(!g.useTalk && g.talkTask==nil && g.probeTask==nil && g.archive.commands.count==initial)
    g.command(8);g.toggleTalk()
    precondition(g.replay != nil && !g.useTalk)
    print("offline toggle and replay suppression OK")
}

// Negative integration test against an unavailable loopback service. Never change
// the running daemon, notification permissions, user defaults or the live store.
func missingService(_ r:Renderer) {
    _=NSApplication.shared
    let g=Game(r,true)
    g.isPaused=true
    func key(_ value:String){
        g.keyDown(with:NSEvent.keyEvent(with:.keyDown,location:.zero,modifierFlags:[],timestamp:0,windowNumber:0,context:nil,characters:value,charactersIgnoringModifiers:value,isARepeat:false,keyCode:0)!)
    }
    g.command(4);key("c")
    precondition(g.useTalk && g.tool==4)
    key("a");key("d")
    precondition(g.tool==0 && g.showTalk && !g.watchTalk)
    g.consider(CACurrentMediaTime())
    let deadline=Date().addingTimeInterval(3)
    while g.probeTask != nil && Date()<deadline {RunLoop.current.run(until:Date().addingTimeInterval(0.01))}
    precondition(!g.modelReady && g.probeTask==nil)
    g.speed=1
    for _ in 0..<1100 {g.advance(0.1);g.consider(CACurrentMediaTime())}
    precondition(g.world.era>=1 && g.talkTask==nil && g.world.council==nil)
    let tick=g.world.tick
    key("t");key("c");key("a");key("d")
    precondition(g.replay != nil && g.useTalk && g.showTalk && !g.watchTalk)
    g.consider(CACurrentMediaTime()+100)
    precondition(g.probeTask==nil && g.talkTask==nil)
    key("t");key("c")
    precondition(!g.useTalk && g.world.tick==tick)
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
            precondition(x==y)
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
                            precondition(scene.resolve(next,response))
                            for _ in 0..<70 {scene.forward()}
                            let saved=try PropertyListDecoder().decode(Archive.self,from:PropertyListEncoder().encode(scene))
                            let recorded=saved.past(scene.world.tick)
                            let lhs=try enc.encode(recorded.world),rhs=try enc.encode(scene.world)
                            precondition(lhs==rhs);print("reunion replay",lhs==rhs)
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
