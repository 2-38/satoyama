import MetalKit

final class LocalTalk:@unchecked Sendable {
    static let shared=LocalTalk()
    static let rules="""
    日本の里山で暮らす住民ひとりを演じる。choiceは判断だけ。lineは実際に話す日本語の台詞全文のみ、35文字以内。人名、説明、引用符、絵文字、朝夕の景色、天候、距離、架空の思い出や仕事は禁止。相手と自分を取り違えない。20字程度で、普段の会話として自然な助詞を使う。話し相手への呼び掛けや代名詞は省く。隣人同士で穏やかな現代の会話。親しい相手に武士や店員のような言葉は使わない。
    別の場面での口調の例。普段なら「ちょっと庭を見ていかない？」「うん、見てみたいな。」。断るなら「ごめんね、今日はやめておくよ。」。庭の話はしない。
    """
    static func prefix(_ model:ResidentModel)->String {
        model == .gemma ? "<|turn>user\n"+rules+"\n":
            "<|im_start|>system\n"+rules+"<|im_end|>\n<|im_start|>user\n"
    }
    func request(_ m:Meeting,onAsk:(()->Void)?=nil,_ finish:@escaping (Answer?,Double)->Void)->TalkHandle {
        let start=Date(),handle=TalkHandle(),model=ResidentEngine.shared.model
        guard !m.text.contains("<|"),!m.text.contains("|>"),m.text.count<1200 else {finish(nil,0);return handle}
        let walk=m.rendezvous != nil
        let item=m.item,meal=m.meal==true
        func end(_ answer:Answer?){var saved=answer;saved?.engine=model.title;finish(saved,Date().timeIntervalSince(start))}
        func infer(_ prompt:String,_ decision:Bool,_ hours:[Int]?=nil,_ done:@escaping (NSDictionary)->Void){
            let mask=hours?.reduce(0){$0 | (1<<($1-16))} ?? (decision ? 8:0)
            let suffix=model == .gemma ? "<turn|>\n<|turn>model\n":"<|im_end|>\n<|im_start|>assistant\n"
            let full=Self.prefix(model)+m.text+"\n"+prompt+suffix
            ResidentEngine.shared.run(full,mask,handle){line in
                guard let line else {end(nil);return}
                if CommandLine.arguments.contains("--report") {print("raw",line["line"] ?? line["choice"] ?? "?")}
                done(line)
            }
        }
        // A second wording attempt may change the sentence, never the decision.
        func phrase(_ prompt:String,_ first:Bool,_ agree:Bool,_ scene:Meeting=m,_ done:@escaping (String,Bool)->Void) {
            infer(prompt,false){ record in
                guard let raw=record["line"] as? String else {end(nil);return}
                if scene.accepts(raw,first,agree) {done(raw,true);return}
                let correction=first ? (walk ? "「夕方に」と「散歩しない？」を使う。":meal ? "食事という単語を必ず入れて「食事を分けてくれる？」で終える。":"「水を一杯もらえる？」で終える。"):(!agree ? "「ごめん、今はちょっと難しいな。」のように一文で断る。":walk ? scene.hourLabel+"に橋で会おう。で終える。":meal ? "「ご飯を持ってくるね。」で終える。":"「水を汲んでくるよ。」で終える。")
                infer(prompt+"短く20文字程度。"+correction,false){ revised in
                    guard let value=revised["line"] as? String else {end(nil);return}
                    done(value,scene.accepts(value,first,agree))
                }
            }
        }
        let busy=m.text.contains("先約あり")
        let opening=walk ? "あなたは招待者。選べる時刻は二人とも都合がつく。近くの川沿いの散歩に誘うか、自分の気質と二人の関係で決める。":"あなたは依頼者。今の状態で相手に"+item+"を一人分頼みたいか判断する。"
        let subject=walk ? "「夕方に」「一緒に散歩」を自然につないで誘う。気質に合わせる。「散歩しない？」などの質問にする。":meal ? "今おなかがすいている。「食事」か「ご飯」を使い、一人分を分けてほしいと頼む。献立や食べる時刻は言わない。":"喉が渇いたので水がほしい。「水を汲んで」を使い、頼む。"
        let old=m.previous == .walked
        let helped=m.previous == .received
        let past=helped ? "この前はありがとう。":m.previous == .cancelled ? "今日こそ、":""
        let proposals=["夕方に散歩がてら、少し話せる？","よかったら、夕方の散歩に付き合ってくれる？","夕方、川沿いを散歩しない？"]
        let fallback=walk ? (old ? "また夕方に二人で散歩しない？":past+proposals[(m.receiver+m.started/2400)%3]):meal ? "おなかがすいて。食事を分けてもらえる？":"のどが渇いたな。水を一杯もらえる？"
        infer(m.perspective(first:true)+opening+"誘う・頼むならchoice=true。",true){ decision in
            guard let ask=decision["choice"] as? Bool else {end(nil);return}
            if !ask {end(Answer(ask:false,agree:false,request:"",reply:"",fullLines:0,silent:true));return}
            onAsk?()
            let recall=old ? "前にも二人で歩いた。今度も一緒に歩きたい。例「この前も楽しかったね。夕方にまた散歩しない？」":helped ? "「この前はありがとう」から始める。":m.previous == .cancelled ? "「今日こそ」で誘う。":""
            let voice=m.firstStyle ?? "穏やかな口調。"
            let tone=m.secondStyle ?? "穏やかな口調。"
            phrase(m.perspective(first:true)+voice+recall+subject+"質問は一つだけ。",true,false){ raw,genuine in
                let line=genuine ? raw:fallback
                let prior=m.perspective(first:false)+"相手から「"+line+"」と声を掛けられた。あなたは返答側。"
                let choicePrompt=busy ? "あなたは先約があり手が離せない。今は頼みを断るならchoice=false。承諾ならtrue。":"相手への気持ち、記憶、予定と気質から引き受けるならchoice=true。断るならfalse。"
                func respond(_ ok:Bool,_ time:Int?=nil,_ confirmation:Bool?=nil) {
                    var scene=m
                    if let time {scene.rendezvous=time}
                    let hour=scene.hourLabel
                    let role=ok ? (walk ? "承諾した。誘いへの一言に続けて「"+hour+"に橋で会おう」と伝える。":meal ? "食事を運ぶと承諾した。相手への短い返事と「ご飯を持ってくるね。」を言う。":"水を運ぶと承諾した。相手への短い返事と「水を汲んでくるね。」を言う。"):"今回は断る。「ごめん」から始めて今は難しいと伝える。お願いや約束はしない。相手の空腹や渇きには触れない。"
                    phrase(prior+tone+role+"実際の返事の台詞だけ。",false,ok,scene){ text,accepted in
                        let original=accepted && !text.contains(line)
                        let reply=ok ? (walk ? "いいね。"+hour+"に橋で会おう。":meal ? "うん、ご飯を持ってくるよ。":"それなら水を汲んでくるね。"):(busy ? "ごめん、先に済ませたい用事があるんだ。":"ごめん、今はちょっと難しいな。")
                        let answer=Answer(ask:true,agree:ok,request:line,reply:original ? text:reply,fullLines:(genuine ? 1:0)+(original ? 1:0),firstGenerated:genuine,replyGenerated:original,proposed:time,confirmed:confirmation)
                        end(answer)
                    }
                }
                if let slots=m.slots {
                    let hours=slots.map{8+($0%2400)/100}
                    let options=slots.map(Meeting.label).joined(separator:"、")
                    infer(prior+"会うなら都合のよい時刻を"+options+"から選びchoiceに数字で答える。慎重な人なら明るい早めの時刻を優先する。どれも断るなら0。先約の後に会うこともできる。",true,hours){ record in
                        guard let hour=record["choice"] as? Int else {end(nil);return}
                        if hour==0 {respond(false);return}
                        guard let k=hours.firstIndex(of:hour) else {end(nil);return}
                        let time=slots[k]
                        let prompt=m.perspective(first:true)+"あなたは最初に誘った人。「"+line+"」と誘い、相手が"+Meeting.label(time)+"を提案した。自分の予定と気持ちから、この時刻で会うならchoice=true、見送るならfalse。"
                        infer(prompt,true){ decision in
                            guard let yes=decision["choice"] as? Bool else {end(nil);return}
                            if !yes {
                                let proposal=Meeting.label(time)+"に橋でどう？"
                                end(Answer(ask:true,agree:false,request:line,reply:proposal,fullLines:genuine ? 1:0,firstGenerated:genuine,replyGenerated:false,proposed:time,confirmed:false))
                            } else {respond(true,time,true)}
                        }
                    }
                } else {
                    infer(prior+choicePrompt,true){ result in
                        guard let choice=result["choice"] as? Bool else {end(nil);return}
                        if CommandLine.arguments.last=="choices" {print("model agreed",choice,"schedule blocked",busy && choice)}
                        respond(choice && !busy)
                    }
                }
            }
        }
        return handle
    }
}
final class TalkHandle:@unchecked Sendable {
    private let lock=NSLock()
    private var stopped=false
    var cancelled:Bool {lock.lock();defer{lock.unlock()};return stopped}
    func cancel(){lock.lock();stopped=true;lock.unlock()}
}
extension Game {
    func stopTalk(){
        glance=nil
        ResidentEngine.shared.stop();prefixReady=false;modelReady=false;nextProbe=0;modelStatus=""
        modelRecovery=ModelRecovery();talkRecovery=TalkRecovery()
        talkID=UUID();probeTask?.cancel();probeTask=nil;talkTask?.cancel();talkTask=nil;nextTalk=0
    }
    func consider(_ now:Double) {
        if world.activeHazard {
            if talkTask != nil {stopTalk()}
            return
        }
        lookForModel(now)
        guard useTalk,modelReady,creation==nil,replay==nil,!frozen,speed<=1,now>=nextTalk,talkTask==nil,!readonly else {return}
        // No meeting, deadline or world state is captured during cold startup.
        // Ask for a fresh candidate only after the common prefix is resident.
        if !prefixReady {
            let token=UUID(),handle=TalkHandle()
            talkID=token;talkTask=handle
            ResidentEngine.shared.run(LocalTalk.prefix(residentChoice),9,handle){[weak self] value in
                let ready=value?["primed"] as? Bool == true
                DispatchQueue.main.async {
                    guard let self,self.talkID==token else {return}
                    self.talkTask=nil
                    self.prefixReady=ready
                    self.nextTalk=ready ? 0:CACurrentMediaTime()+65
                    self.modelStatus=ready ? "使用可能":"会話を開始できません。約1分後に再試行します"
                    if self.preferences.window.isVisible {self.preferences.sync()}
                    if self.testing {print("prefix",ready,CACurrentMediaTime()-now,self.world.tick);fflush(stdout)}
                }
            }
            return
        }
        let fast=speed==1
        nextTalk=now+(fast ? 1:2)
        let ahead=fast ? 72:18
        guard world.tick-(world.council?.at ?? -1000)>340,
              let m=world.nextConversation(ahead:ahead),!talkRecovery.blocks(m,at:now) else {return}
        if let prior=world.council,!prior.answer.agree,world.tick-prior.at<600,
           prior.meeting.receiver==m.receiver,prior.meeting.helper==m.helper,prior.meeting.item==m.item {return}
        if testing && speed==1 && CommandLine.arguments.contains("--projected") {
            let start=CACurrentMediaTime()
            let skip=world.likelyToLeave(m)
            print("forecast",world.tick,skip,(CACurrentMediaTime()-start)*1000)
            if skip {nextTalk=now+0.55;return}
        }
        if testing {print("candidate",world.tick,world.hour,rates[speed],m.item,m.receiver,m.helper);fflush(stdout)}
        let token=UUID(),identity=archive.id
        talkID=token
        talkTask=LocalTalk.shared.request(m,onAsk:{[weak self] in
            DispatchQueue.main.async {
                guard let self,self.talkID==token,self.archive.id==identity,self.talkTask != nil,
                    self.useTalk,self.replay==nil,!self.frozen,self.speed<=1,self.creation==nil,
                    self.world.tick-m.started<58,self.world.permits(m),
                    (self.archive.commands.last?.tick ?? -1)<m.started else {return}
                let look=Glance(m,self.world.tick)
                guard look.clear(self.world) else {return}
                self.glance=look
                if self.testing {print("glance",look.start,look.one,look.two)}
            }
        }){[weak self] answer,elapsed in
            DispatchQueue.main.async {
                guard let self,token==self.talkID,identity==self.archive.id else {return}
                self.talkTask=nil;self.glance=nil
                if self.preferences.window.isVisible {self.preferences.sync()}
                guard self.useTalk,self.replay==nil,self.creation==nil,!self.frozen,self.speed<=1,!self.readonly else {return}
                if answer==nil {
                    self.prefixReady=false
                    self.modelStatus="応答がありません。約1分後に再試行します"
                    if self.preferences.window.isVisible {self.preferences.sync()}
                }
                let resolved=answer.map{self.archive.resolve(m,$0)} ?? false
                var checked=m
                if let time=answer?.proposed {checked.rendezvous=time}
                let refusal=resolved ? nil:self.world.refusal(checked)
                let finished=CACurrentMediaTime()
                let delay=self.talkRecovery.delay(m,answer,refusal,fast:fast && self.speed==1,at:finished)
                self.nextTalk=finished+delay
                if self.testing {
                    let decision=answer.map{!$0.ask ? "silent":$0.agree ? "agree":$0.confirmed==false ? "counter-declined":"declined"} ?? "no-response"
                    let outcome=resolved ? "recorded":answer==nil ? "engine-or-format":refusal ?? "invalid-output"
                    print("result",m.started,self.world.tick,self.world.hour,elapsed,decision,outcome)
                    fflush(stdout)
                }
                if resolved,let answer {
                    self.say(String(format:"端末内の相談　%.2f秒",elapsed))
                    if !self.hudHidden,self.genealogy==nil,!self.guide,!self.census,!self.journal,self.tool==0,self.renderer.underground.mode==0,self.follow==nil,self.wildlifeID==nil {self.showTalk=true}
                    if self.testing {print("local decision",elapsed,answer.request,answer.reply,answer.ask,answer.agree,"full",answer.fullLines ?? -1)}
                } else if delay>=8 {self.say(answer==nil ? "端末モデルが応答しないため通常の行動を続けます":"状況が変わったため相談を見送りました")}
            }
        }
        if preferences.window.isVisible {preferences.sync()}
    }
    func conversation(_ w:World)->String {
        guard let c=w.council,let family=w.lineage?.members,family.indices.contains(c.meeting.helper),family.indices.contains(c.meeting.receiver) else {
            return "\n住民の相談　端末内のみ\n\n"+(useTalk ? "農村以降、日中のご近所で相談\n通常速または4倍速":"通常の行動モデル")+"\n\nC 端末モデルの入切　A 閉じる"
        }
        let x=family[c.meeting.helper],y=family[c.meeting.receiver]
        if c.answer.silent==true {return "\n"+y.name+" は声を掛けずに見送りました。\n\nA 閉じる　C 入切"}
        let talking=c.phase==0 || c.phase==10
        let active=talking ? (c.confirming(w.tick) ? "● "+y.name+" が答えています":w.tick-c.at<24 ? "● "+y.name+" が話しています":"● "+x.name+" が答えています"):c.description
        return """

        \(c.meeting.item)の相談　　端末内 \(c.answer.engine ?? "Qwen3-VL")
        \(y.name) → \(x.name)
        「\(c.answer.request)」

        \(x.name)
        \((c.phase==0 || c.phase==10) && w.tick-c.at<24 ? "…":"「"+c.answer.reply+"」")

        \(c.finalLine != nil && (c.phase != 10 || c.confirming(w.tick)) ? y.name+"「"+c.finalLine!+"」":"")
        \(active)　\(c.meeting.rendezvous==nil ? "携行 "+String(Int(c.amount)):"")
        \(c.receipt)

        A 閉じる　　D 追跡　　C 入切
        """
    }
    func observeDelivery(_ w:World)->Camera? {
        guard let c=w.council,c.answer.silent != true,let a=w.people.first(where:{$0.identity==c.meeting.helper}),let b=w.people.first(where:{$0.identity==c.meeting.receiver}) else {return nil}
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
        if mode=="stroll",let t=a.world.council?.meeting.rendezvous {
            var preview=a.world
            while preview.tick<t+350 && !preview.council!.complete {preview.step()}
            if preview.council!.phase != 14 {print("cancelled or delayed walk",preview.council!.phase);continue}
        }
        let start=a.world.tick
        var previous=a.world
        let jump=max(0,(a.world.council?.meeting.rendezvous ?? start)-start-125)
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
