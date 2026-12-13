import MetalKit

final class LocalTalk:NSObject,URLSessionTaskDelegate,@unchecked Sendable {
    static let shared=LocalTalk()
    static let model="qwen3-vl:8b"
    static let rules="""
    住人ひとりを演じる。choice は自分の意思。reason は自分の気持ちを話す一文を自然な日本語で15文字以内。台詞の結びはゲームが付ける。人名、依頼文や質問、動作、他人の台詞、理由の解説、絵文字は禁止。事実にない天候や用事を作らない。
    """
    lazy var session:URLSession = {
        let cfg=URLSessionConfiguration.ephemeral
        cfg.connectionProxyDictionary=[:];cfg.timeoutIntervalForResource=25
        return URLSession(configuration:cfg,delegate:self,delegateQueue:nil)
    }()
    func urlSession(_ session:URLSession,task:URLSessionTask,willPerformHTTPRedirection response:HTTPURLResponse,newRequest request:URLRequest,completionHandler:@escaping (URLRequest?)->Void){ completionHandler(nil) }
    func request(_ m:Meeting,_ finish:@escaping (Answer?,Double)->Void)->TalkHandle {
        let start=Date(),handle=TalkHandle()
        guard !m.text.contains("<|"),!m.text.contains("|>"),m.text.count<1200 else {finish(nil,0);return handle}
        let walk=m.rendezvous != nil
        let item=m.item,need=m.meal==true ? "空腹":"渇き"
        func end(_ answer:Answer?){finish(answer,Date().timeIntervalSince(start))}
        func speak(_ prompt:String,_ done:@escaping (Bool,String)->Void){
            let schema:[String:Any]=["type":"object","properties":["choice":["type":"boolean"],"reason":["type":"string"]],"required":["choice","reason"],"additionalProperties":false]
            let full="<|im_start|>system\n"+Self.rules+"<|im_end|>\n<|im_start|>user\n"+m.text+"\n"+prompt+"<|im_end|>\n<|im_start|>assistant\n"
            let body:[String:Any]=["model":Self.model,"stream":false,"format":schema,"raw":true,"prompt":full,"options":["temperature":0.32,"num_predict":120,"num_ctx":2048],"keep_alive":"3m"]
            var request=URLRequest(url:URL(string:"http://127.0.0.1:11434/api/generate")!)
            request.httpMethod="POST";request.setValue("application/json",forHTTPHeaderField:"Content-Type")
            request.httpBody=try? JSONSerialization.data(withJSONObject:body)
            let task=self.session.dataTask(with:request){ data,response,error in
                struct Statement:Decodable {let choice:Bool,reason:String}
                guard error==nil,let data,data.count<32768,(response as? HTTPURLResponse)?.statusCode==200,
                    let dict=try? JSONSerialization.jsonObject(with:data) as? [String:Any],dict["done"] as? Bool==true,
                    dict["model"] as? String==Self.model,let text=dict["response"] as? String,
                    let line=try? JSONDecoder().decode(Statement.self,from:Data(text.utf8)) else {end(nil);return}
                let reason=line.reason.trimmingCharacters(in:CharacterSet(charactersIn:"。「」 "))
                let forbidden=["頼む","おねがい","貸して","くれる","運ん","届け","汲ん","お願い","？","行く","代わりに","貸し","ちょうだい","持って","してよ","ほしい","欲しい"]+(walk ? []:m.meal==true ? ["喉","渇","水"]:["食事","ご飯","空腹"])
                guard !reason.isEmpty,reason.count<=24,!forbidden.contains(where:reason.contains) else {end(nil);return}
                done(line.choice,reason)
            }
            handle.run(task)
        }
        func connect(_ text:String,_ ending:String)->String {
            let separator=["から","ので","けど","し","て","だし","なら","だけど"].contains(where:text.hasSuffix) ? "、":"。"
            return text+separator+ending
        }
        if walk {
            speak("あなたは招待者。関係と自分の性格から夕方の散歩に誘うか決める。誘うならchoice=true。reasonは天気か今の気持ちだけ。場所や時刻や散歩に触れない。例「いい風だね」"){ ask,first in
                if ["社交","招待","散歩","予定","時に","誘う"].contains(where:first.contains) {end(nil);return}
                let line=connect(first,ask ? "夕方、川沿いを散歩しない？":"散歩はまた今度にするね。")
                if !ask {end(Answer(ask:false,agree:false,request:line,reply:"また今度ね。"));return}
                speak("相手が「"+line+"」と誘った。あなたは返答する人。自分の予定、性格と二人の思い出に基づき、会えるならchoice=true、先約があればfalse。reasonは自分の予定についての短い一言。「夕方」「散歩」「今日」「会おう」を繰り返さない。"){ ok,answer in
                    if ok && ["無理","忙し","先約","断る"].contains(where:answer.contains) {end(nil);return}
                    let reason=answer.components(separatedBy:"、").last ?? answer
                    let response=reason.replacingOccurrences(of:"夕方は",with:"").replacingOccurrences(of:"夕方",with:"")
                    let ending=ok ? "17時に橋のそばで会おう。":"また誘ってね。"
                    let repeatEnd=["会おう","また","散歩","17時"].contains(where:response.contains)
                    end(Answer(ask:true,agree:ok,request:line,reply:repeatEnd || response.count<2 ? ending:connect(response,ending)))
                }
            }
            return handle
        }
        speak("あなたは先に話す依頼者。今は\(need)を感じ、\(item)が手元にない。相手に頼むならchoice=true。reasonに自分の今の体調や気持ちだけを短く話す。"){ ask,first in
            let line=connect(first,ask ? "\(m.meal==true ? "食事を一人分":"水を一杯")もらえる？":"今回は大丈夫。")
            if !ask {
                let result=Answer(ask:false,agree:false,request:line,reply:"また声を掛けてね。")
                end(result.valid ? result:nil);return
            }
            speak("相手は「"+line+"」と言った。あなたは返答する側。相手から"+item+"を頼まれた。体調の話は依頼者のもの。あなた自身の用事だけ答えて。今の用事と以前の助け合いを考える。手が空いていて安全なら引き受けるchoice=true。先約があり今は無理ならchoice=false。reasonには自分の都合だけを短く話す。"){ agree,second in
                if ["お腹","喉","空腹","渇","助か","飲み","腹が","食べ"].contains(where:second.contains) || first==second {end(nil);return}
                if agree && ["無理","できない","断","難し","忙し","ごめん","先約","危険"].contains(where:second.contains){end(nil);return}
                let response=connect(second,agree ? "\(m.meal==true ? "食事を分けて":"水を汲んで")くるよ。":"今は手伝えないよ。")
                let result=Answer(ask:ask,agree:agree,request:line,reply:response)
                end(result.valid ? result:nil)
            }
        }
        return handle
    }
}
final class TalkHandle:@unchecked Sendable {
    private let lock=NSLock()
    private var stopped=false
    private var pending:URLSessionTask?
    func run(_ task:URLSessionTask) {
        lock.lock();defer {lock.unlock()}
        if stopped {task.cancel()} else {pending=task;task.resume()}
    }
    func cancel(){lock.lock();stopped=true;pending?.cancel();pending=nil;lock.unlock()}
}
extension Game {
    func stopTalk(){
        talkID=UUID();probeTask?.cancel();probeTask=nil;talkTask?.cancel();talkTask=nil;nextTalk=0
    }
    func consider(_ now:Double) {
        lookForModel(now)
        guard useTalk,modelReady,creation==nil,replay==nil,!frozen,speed<=1,now>=nextTalk,talkTask==nil,!readonly else {return}
        nextTalk=now+2
        guard let m=world.invitation() ?? world.meeting(),world.tick-(world.council?.at ?? -1000)>340 else {return}
        let token=UUID(),identity=archive.id
        talkID=token
        talkTask=LocalTalk.shared.request(m){[weak self] answer,elapsed in
            DispatchQueue.main.async {
                guard let self,token==self.talkID,identity==self.archive.id else {return}
                self.talkTask=nil
                guard self.useTalk,self.replay==nil,self.creation==nil,!self.frozen,self.speed<=1,!self.readonly else {return}
                self.nextTalk=CACurrentMediaTime()+(answer==nil ? 65:8)
                if let answer,self.archive.resolve(m,answer) {
                    self.say(String(format:"端末内の相談　%.2f秒",elapsed))
                    if !self.hudHidden,self.genealogy==nil,!self.guide,!self.census,!self.journal,self.tool==0,self.renderer.underground.mode==0,self.follow==nil,self.wildlifeID==nil {self.showTalk=true}
                    if self.testing {print("local decision",elapsed,answer.request,answer.reply,answer.ask,answer.agree)}
                } else {self.say(answer==nil ? "端末モデルが応答しないため通常の行動を続けます":"状況が変わったため相談を見送りました")}
            }
        }
    }
    func conversation(_ w:World)->String {
        guard let c=w.council,let family=w.lineage?.members,family.indices.contains(c.meeting.helper),family.indices.contains(c.meeting.receiver) else {
            return "\n住民の相談　端末内のみ\n\n"+(useTalk ? "農村以降、日中のご近所で相談\n通常速または4倍速":"通常の行動モデル")+"\n\nC 端末モデルの入切　A 閉じる"
        }
        let x=family[c.meeting.helper],y=family[c.meeting.receiver]
        return """

        \(c.meeting.item)の相談　　端末内 Qwen3-VL
        \(y.name) → \(x.name)
        「\(c.answer.request)」

        \(x.name)
        \((c.phase==0 || c.phase==10) && w.tick-c.at<24 ? "…":"「"+c.answer.reply+"」")

        \(c.description)　\(c.meeting.rendezvous==nil ? "携行 "+String(Int(c.amount)):"")
        \(c.receipt)

        A 閉じる　　D 追跡　　C 入切
        """
    }
    func observeDelivery(_ w:World)->Camera? {
        guard let c=w.council,let a=w.people.first(where:{$0.identity==c.meeting.helper}),let b=w.people.first(where:{$0.identity==c.meeting.receiver}) else {return nil}
        if c.meeting.rendezvous != nil {
            if c.phase==11 {return Camera(center:pos(c.meeting.site)+up,yaw:-0.23,pitch:0.58,radius:17)}
            let d=min(13,distance(a.p,b.p))
            let p=pos(a.p)*0.5+pos(b.p)*0.5
            let yaw:Float=c.phase==13 ? (p.x>0 ? -0.81:0.81):0
            if c.phase==10 || c.phase==15 {
                let side:Float=p.x>0 ? -1.58:1.58
                let facing:Float=p.z<0 ? 0:.pi
                let along=abs(a.p.x-b.p.x)>abs(a.p.y-b.p.y)
                return Camera(center:p+up,yaw:along ? facing:side,pitch:0.49,radius:2.9+d*0.72)
            }
            return Camera(center:p+up,yaw:yaw,pitch:0.24+min(0.43,d*0.043),radius:2.86+d*0.91)
        }
        let span=distance(a.p,b.p)
        let p=c.selfService ? pos(b.p):c.phase==8 ? pos(a.p):pos(a.p)*0.58+pos(b.p)*0.42
        let direction:Float=p.z<0 ? 0:Float.pi
        if c.phase==3 || c.phase==4 {
            let tangent=atan2(b.p.x-a.p.x,b.p.y-a.p.y)
            let side=tangent+Float.pi*0.5
            let yaw=side+(cos(side)*p.z>0 ? Float.pi:0)
            return Camera(center:p+up*1.04,yaw:yaw,pitch:0.315,radius:c.phase==3 ? 1.46:1.89)
        }
        let along:Float=p.x>0 ? -1.57:1.57
        let close=c.selfService || c.phase==8
        return Camera(center:p+up*0.96,yaw:close ? direction:along,pitch:close ? 0.60:0.62,radius:close ? 2.45:2.86+0.75*span)
    }
}

// CLI test harness, independent of the resident's live world. Only this test waits.
func consultation(_ r:Renderer,_ mode:String)throws {
    _=NSApplication.shared
    let g=Game(r,true);g.isPaused=true;g.showTalk=true;g.scriptedConsultation=true
    var a=Archive(seed:mode=="stroll" ? 13:81)
    let walk=mode=="stroll" || mode=="postpone"
    var attempts=0
    while a.world.tick<36000 && attempts<14 {
        a.forward()
        guard let m=walk ? a.world.invitation():a.world.meeting(mode=="natural" ? nil:mode != "council"),let x=a.world.people.first(where:{$0.identity==m.helper}),let y=a.world.people.first(where:{$0.identity==m.receiver}),
              (walk || ((m.meal==true ? y.hunger:y.thirst)>0.34 && distance(x.p,m.site)>1.75 && distance(y.p,m.site)>1.8 && distance(x.p,y.p)>0.85)),!a.world.rain,(mode=="natural" || m.text.contains("先約あり") == (mode=="decline" || mode=="postpone")) else {continue}
        let sem=DispatchSemaphore(value:0)
        var result:Answer?
        print("consultation at",a.world.tick,m.text)
        let task=LocalTalk.shared.request(m){ answer,elapsed in
            print("elapsed",elapsed,"response",String(describing:answer));result=answer;sem.signal()
        }
        guard sem.wait(timeout:.now()+30) == .success else {task.cancel();return}
        attempts+=1
        guard let answer=result,a.resolve(m,answer),answer.ask,(mode=="natural" || answer.agree==(mode != "decline" && mode != "postpone")) else {for _ in 0..<65 {a.forward()};continue}
        if mode=="stroll",let t=m.rendezvous {
            var preview=a.world
            while preview.tick<t+350 && !preview.council!.complete {preview.step()}
            if preview.council!.phase != 14 {print("cancelled or delayed walk",preview.council!.phase);continue}
        }
        let start=a.world.tick
        var previous=a.world
        let jump=max(0,(m.rendezvous ?? start)-start-125)
        let frames=walk && answer.agree ? 1095:mode=="meal" ? 900:560
        try movie(r,mode,frames){i in
            if walk && answer.agree && i>=150 && i<270 {
                let goal=start+50+jump*(i-149)/120
                while a.world.tick<goal {previous=a.world;a.forward()}
            }
            if i%3==0 {
                previous=a.world;a.forward()
                if previous.council?.phase != a.world.council?.phase {print("stage",a.world.tick,a.world.council!.description,a.world.council!.receipt)}
            }
            let t=Float(i%3)/3
            r.fraction=t
            let w=a.world.interpolated(from:previous,t)
            if i==0 {r.camera=Camera()}
            r.camera=g.followConversation(w,r.camera,1.0/30)
            if i%5==0 {g.archive=a;g.snapshotHUD()}
            return w
        }
        let enc=JSONEncoder();enc.outputFormatting = .sortedKeys
        let decoded=try PropertyListDecoder().decode(Archive.self,from:PropertyListEncoder().encode(a))
        var p=decoded.past(start)
        p.seek(a.world.tick,decoded.commands)
        let lhs=try enc.encode(p.world),rhs=try enc.encode(a.world)
        print("verified",lhs==rhs,"phase",a.world.council!.phase)
        precondition(lhs==rhs)
        return
    }
    print("No agreement",attempts)
}
