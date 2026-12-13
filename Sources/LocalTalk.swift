import MetalKit

final class LocalTalk:NSObject,URLSessionTaskDelegate,@unchecked Sendable {
    static let shared=LocalTalk()
    static let model="qwen3-vl:8b"
    static let rules="""
    日本語で二人の日常会話。最初の人は渇いていて、飲み水が手元にない。ask は相手に頼むなら true。相手は社交性、体調、近さ、約束と危険を考えて運ぶかを決める。agree は協力するなら true。無理なら断れる。
    request と reply は各人が口に出す短い気持ちや理由だけを15文字以内の自然な日本語で書く。依頼文や返答の結びはゲームが付けるので書かない。例は request「坂道で喉が渇いたよ」reply「ちょうど手が空いたよ」。質問、名前、役割の指定は禁止。
    """
    lazy var session:URLSession = {
        let cfg=URLSessionConfiguration.ephemeral
        cfg.connectionProxyDictionary=[:];cfg.timeoutIntervalForResource=25
        return URLSession(configuration:cfg,delegate:self,delegateQueue:nil)
    }()
    func urlSession(_ session:URLSession,task:URLSessionTask,willPerformHTTPRedirection response:HTTPURLResponse,newRequest request:URLRequest,completionHandler:@escaping (URLRequest?)->Void){ completionHandler(nil) }
    func request(_ m:Meeting,_ finish:@escaping (Answer?,Double)->Void)->URLSessionTask {
        let start=Date()
        let schema:[String:Any]=["type":"object","properties":["ask":["type":"boolean"],"agree":["type":"boolean"],"request":["type":"string"],"reply":["type":"string"]],"required":["ask","agree","request","reply"],"additionalProperties":false]
        let prompt="<|im_start|>system\n"+Self.rules+"<|im_end|>\n<|im_start|>user\n"+m.text+"<|im_end|>\n<|im_start|>assistant\n"
        let body:[String:Any]=["model":Self.model,"stream":false,"format":schema,"raw":true,"prompt":prompt,"options":["temperature":0.47,"num_predict":216,"num_ctx":2048],"keep_alive":"3m"]
        var request=URLRequest(url:URL(string:"http://127.0.0.1:11434/api/generate")!)
        request.httpMethod="POST";request.setValue("application/json",forHTTPHeaderField:"Content-Type")
        request.httpBody=try? JSONSerialization.data(withJSONObject:body)
        let task=session.dataTask(with:request){ data,response,error in
            var reply:Answer?
            defer { finish(reply,Date().timeIntervalSince(start)) }
            guard error==nil,let data,data.count<32768,(response as? HTTPURLResponse)?.statusCode==200,
                  let dict=try? JSONSerialization.jsonObject(with:data) as? [String:Any],dict["done"] as? Bool==true,
                  dict["model"] as? String==Self.model,let text=dict["response"] as? String,
                  var a=try? JSONDecoder().decode(Answer.self,from:Data(text.utf8)),a.request != a.reply else {return}
            let forbidden=["くれる","運ん","届け","汲ん","お願い","？","行く","代わりに"]
            guard !forbidden.contains(where:{a.request.contains($0) || a.reply.contains($0)}) else {return}
            if a.agree && ["無理","できない","断","難しい","忙し","ごめん"].contains(where:{a.reply.contains($0)}) {return}
            a.request=a.request.trimmingCharacters(in:CharacterSet(charactersIn:"。"))+(a.ask ? "。水を一杯もらえる？":"。今回は大丈夫。")
            a.reply=a.reply.trimmingCharacters(in:CharacterSet(charactersIn:"。"))+(a.agree ? "。水を汲んでくるよ。":a.ask ? "。今は手伝えないよ。":"。また声をかけて。")
            if a.valid {reply=a}
        }
        task.resume();return task
    }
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

        水の相談　　端末内 Qwen3-VL
        \(y.name) → \(x.name)
        「\(c.answer.request)」

        \(x.name)
        「\(c.answer.reply)」

        \(c.description)
        \(c.receipt)

        A 閉じる　　D 追跡　　C 入切
        """
    }
    func observeDelivery(_ w:World)->Camera? {
        guard let c=w.council,let a=w.people.first(where:{$0.identity==c.meeting.helper}),let b=w.people.first(where:{$0.identity==c.meeting.receiver}) else {return nil}
        let span=distance(a.p,b.p)
        let p=pos(a.p)*0.58+pos(b.p)*0.42
        let direction:Float=p.z<0 ? 0:Float.pi
        return Camera(center:p+up*0.96,yaw:direction,pitch:0.34,radius:3.35+0.75*span)
    }
}

// CLI test harness, independent of the resident's live world. Only this test waits.
func consultation(_ r:Renderer)throws {
    _=NSApplication.shared
    let g=Game(r,true);g.isPaused=true;g.showTalk=true
    var a=Archive(seed:81)
    var attempts=0
    while a.world.tick<9800 && attempts<5 {
        a.forward()
        guard let m=a.world.meeting(),let x=a.world.people.first(where:{$0.identity==m.helper}),let y=a.world.people.first(where:{$0.identity==m.receiver}),
              y.thirst>0.38,distance(x.p,m.site)>1.75,distance(y.p,m.site)>1.8,distance(x.p,y.p)>0.85,!a.world.rain else {continue}
        let sem=DispatchSemaphore(value:0)
        var result:Answer?
        print("consultation at",a.world.tick,m.text)
        let task=LocalTalk.shared.request(m){ answer,elapsed in
            print("elapsed",elapsed,"response",String(describing:answer));result=answer;sem.signal()
        }
        guard sem.wait(timeout:.now()+30) == .success else {task.cancel();return}
        attempts+=1
        guard let answer=result,a.resolve(m,answer),answer.agree else {for _ in 0..<65 {a.forward()};continue}
        let start=a.world.tick
        var previous=a.world
        try movie(r,"council",555){i in
            if i%3==0 {
                previous=a.world;a.forward()
                if previous.council?.phase != a.world.council?.phase {print("stage",a.world.tick,a.world.council!.description,a.world.council!.receipt)}
            }
            let t=Float(i%3)/3
            r.fraction=t
            let w=a.world.interpolated(from:previous,t)
            if let c=g.observeDelivery(w) {r.camera=c}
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
