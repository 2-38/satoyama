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
                let forbidden=["くれる","運ん","届け","汲ん","お願い","？","行く","代わりに","貸し","ちょうだい","持って","してよ","ほしい","欲しい"]+(m.meal==true ? ["喉","渇","水"]:["食事","ご飯","空腹"])
                guard !reason.isEmpty,reason.count<=24,!forbidden.contains(where:reason.contains) else {end(nil);return}
                done(line.choice,reason)
            }
            handle.run(task)
        }
        speak("あなたは先に話す依頼者。今は\(need)を感じ、\(item)が手元にない。相手に頼むならchoice=true。reasonに自分の今の体調や気持ちだけを短く話す。"){ ask,first in
            let line=first+(ask ? "。\(m.meal==true ? "食事を一人分":"水を一杯")もらえる？":"。今回は大丈夫。")
            if !ask {
                let result=Answer(ask:false,agree:false,request:line,reply:"また声を掛けてね。")
                end(result.valid ? result:nil);return
            }
            speak("あなたは返答する側。相手から「"+line+"」と頼まれた。今の用事と以前の助け合いを考える。手が空いていて安全なら引き受けるchoice=true。先約があり今は無理ならchoice=false。reasonには自分の都合だけを短く話す。"){ agree,second in
                if agree && ["無理","できない","断","難し","忙し","ごめん","先約","危険"].contains(where:second.contains){end(nil);return}
                let response=second+(agree ? "。\(m.meal==true ? "食事を分けて":"水を汲んで")くるよ。":"。今は手伝えないよ。")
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
        talkID=UUID();talkTask?.cancel();talkTask=nil;nextTalk=0
    }
    func consider(_ now:Double) {
        guard useTalk,creation==nil,replay==nil,!frozen,speed<=1,now>=nextTalk,talkTask==nil,!readonly else {return}
        nextTalk=now+2
        guard let m=world.meeting(),world.tick-(world.council?.at ?? -1000)>340 else {return}
        let token=UUID(),identity=archive.id
        talkID=token
        talkTask=LocalTalk.shared.request(m){[weak self] answer,elapsed in
            DispatchQueue.main.async {
                guard let self,token==self.talkID,identity==self.archive.id else {return}
                self.talkTask=nil
                guard self.useTalk,self.replay==nil,self.creation==nil,!self.frozen,!self.readonly else {return}
                self.nextTalk=CACurrentMediaTime()+(answer==nil ? 65:8)
                if let answer,self.archive.resolve(m,answer) {
                    self.say(String(format:"端末内の相談　%.2f秒",elapsed))
                    if !self.hudHidden {self.showTalk=true;self.genealogy=nil;self.guide=false;self.census=false;self.journal=false}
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
        \(c.phase==0 && w.tick-c.at<24 ? "…":"「"+c.answer.reply+"」")

        \(c.description)　携行 \(Int(c.amount))
        \(c.receipt)

        A 閉じる　　D 追跡　　C 入切
        """
    }
    func observeDelivery(_ w:World)->Camera? {
        guard let c=w.council,let a=w.people.first(where:{$0.identity==c.meeting.helper}),let b=w.people.first(where:{$0.identity==c.meeting.receiver}) else {return nil}
        let span=distance(a.p,b.p)
        let p=c.selfService ? pos(b.p):c.phase==8 ? pos(a.p):pos(a.p)*0.58+pos(b.p)*0.42
        let direction:Float=c.meeting.site.y<0 ? 0:Float.pi
        return Camera(center:p+up*0.96,yaw:direction,pitch:c.phase==3 || c.phase==8 ? 0.64:0.41,radius:c.selfService || c.phase==8 ? 3.23:2.95+0.69*span)
    }
}

// CLI test harness, independent of the resident's live world. Only this test waits.
func consultation(_ r:Renderer,_ mode:String)throws {
    _=NSApplication.shared
    let g=Game(r,true);g.isPaused=true;g.showTalk=true
    var a=Archive(seed:81)
    var attempts=0
    while a.world.tick<9800 && attempts<7 {
        a.forward()
        guard let m=a.world.meeting(mode=="natural" ? nil:mode != "council"),let x=a.world.people.first(where:{$0.identity==m.helper}),let y=a.world.people.first(where:{$0.identity==m.receiver}),
              (m.meal==true ? y.hunger:y.thirst)>0.34,distance(x.p,m.site)>1.75,distance(y.p,m.site)>1.8,distance(x.p,y.p)>0.85,!a.world.rain,(mode=="natural" || m.text.contains("先約あり") == (mode=="decline")) else {continue}
        let sem=DispatchSemaphore(value:0)
        var result:Answer?
        print("consultation at",a.world.tick,m.text)
        let task=LocalTalk.shared.request(m){ answer,elapsed in
            print("elapsed",elapsed,"response",String(describing:answer));result=answer;sem.signal()
        }
        guard sem.wait(timeout:.now()+30) == .success else {task.cancel();return}
        attempts+=1
        guard let answer=result,a.resolve(m,answer),answer.ask,(mode=="natural" || answer.agree==(mode != "decline")) else {for _ in 0..<65 {a.forward()};continue}
        let start=a.world.tick
        var previous=a.world
        try movie(r,mode,495){i in
            if i%3==0 {
                previous=a.world;a.forward()
                if previous.council?.phase != a.world.council?.phase {print("stage",a.world.tick,a.world.council!.description,a.world.council!.receipt)}
            }
            let t=Float(i%3)/3
            r.fraction=t
            let w=a.world.interpolated(from:previous,t)
            if let c=g.observeDelivery(w) {
                let f:Float=i==0 ? 1:0.18
                r.camera.center+=(c.center-r.camera.center)*f;r.camera.radius+=(c.radius-r.camera.radius)*f
                r.camera.pitch+=(c.pitch-r.camera.pitch)*f;r.camera.yaw+=(c.yaw-r.camera.yaw)*f
            }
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
