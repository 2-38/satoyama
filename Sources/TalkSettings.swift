import MetalKit

extension LocalTalk {
    // Probe a fixed loopback endpoint only. There is deliberately no pull path.
    func probe(_ completion:@escaping (Bool)->Void)->URLSessionTask {
        var r=URLRequest(url:URL(string:"http://127.0.0.1:11434/api/tags")!)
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
        if let c=g.observeDelivery(w) {
            r.camera.center+=(c.center-r.camera.center)*0.14
            r.camera.yaw+=atan2(sin(c.yaw-r.camera.yaw),cos(c.yaw-r.camera.yaw))*0.14
            r.camera.pitch+=(c.pitch-r.camera.pitch)*0.14
            r.camera.radius+=(c.radius-r.camera.radius)*0.14
        }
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
