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
        if !useTalk {return "会話 切 C"}
        return modelReady ? "会話 入 C":"会話 待 C"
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
