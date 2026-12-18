import Foundation
import simd

struct Answer:Codable {
    var ask:Bool,agree:Bool,request:String,reply:String
    var fullLines:Int?=nil
    var firstGenerated:Bool?,replyGenerated:Bool?
    var proposed:Int?, confirmed:Bool?
    var engine:String?
    var silent:Bool?
    var valid:Bool {
        if silent==true {return !ask && !agree && request.isEmpty && reply.isEmpty}
        if request.contains("散歩") {
            return request.count<=48 && reply.count<=48 && !reply.isEmpty && (!agree || (ask && reply.contains("会おう")))
        }
        if ask && ((!request.contains("水") && !request.contains("食事")) || (!request.contains("くれる") && !request.contains("もらえる")) || request.contains("行ってくる")) {return false}
        if reply.contains("くれる") || reply.contains("もらえる") {return false}
        if agree && (!ask || (!reply.contains("水") && !reply.contains("食事")) || !reply.contains("くる") || reply.contains("くれる") || reply.contains("無理")) {return false}
        return [request,reply].allSatisfy { line in
            (3...48).contains(line.count) && !line.contains(where:{$0.isNewline || $0.isASCII && !$0.isNumber && !$0.isWhitespace}) &&
            line.range(of:"[ぁ-んァ-ン一-龯]",options:.regularExpression) != nil
        }
    }
}
struct Meeting:Codable {
    let started,helper,receiver:Int
    let site:P
    let text:String
    var meal:Bool?=nil
    var rendezvous:Int?=nil,slots:[Int]?=nil
    var firstStyle:String?,secondStyle:String?
    var plannedWalk:Bool?=nil
    var bridgeArrival:Bool?=nil
    var kitchen:Int?=nil
    var item:String {rendezvous != nil ? "散歩":meal==true ? "食事":"水"}
    var source:String {meal==true ? "台所":"水場"}
}
struct Agreement:Codable {
    let meeting:Meeting,answer:Answer
    var phase=0,amount:Float=0
    var waitingPoint:P?
    var progress:WalkLog?
    var greeting:BridgeGreeting?
    var at=0,receipt=""
    var complete:Bool {(4...6).contains(phase) || phase==9 || phase==14 || phase==15}
    var selfService:Bool {phase==7 || phase==9 || phase==14 || phase==15}
    var description:String {
        ["相談",meeting.source+"へ","運搬中","手渡し","受け渡し完了","見送り","中止","自分で"+meeting.source+"へ","取り分け中","自分で受取済み","お誘い","約束　別行動中","待ち合わせ","散歩中","散歩を終えました","見送り"][phase]
    }
}
extension World {
    func available(_ a:Person)->Bool {
        guard let m=resident(a),m.alive,m.age(familyTime)>=18,a.trip==nil,a.crossing==nil,a.flee<tick else {return false}
        return abs(a.p.x)>3.8 && abs(a.p.x)<13 && abs(a.p.y)<1.58
    }
    // Score only the current walking segment. Do not step the simulation or
    // change an actor's goal to keep a conversation alive.
    func presence(_ a:Person,_ b:Person,_ ahead:Int)->Float {
        if ahead<=0 {return 0}
        func estimate(_ p:Person)->(P,Float) {
            let known=max(0,min(p.next-tick,600-tick%600))
            let d=p.goal-p.p
            let seconds=Float(min(known,ahead))*0.1
            let end=p.p+d*min(1,max(0.08,p.pace)*seconds/max(0.05,length(d)))
            let edge=max(3.8-abs(end.x),max(abs(end.x)-13,abs(end.y)-1.58))
            let leaving=end.x*p.p.x<0 || edge>0.08
            let confidence=min(1,Float(known)/Float(ahead))
            return (end,leaving ? 0:confidence)
        }
        let (x,l)=estimate(a), (y,r)=estimate(b)
        return min(l,r)*(1-smooth(3.45,5,distance(x,y)))
    }
    func kitchen(_ position:P) -> Int? {
        guard season != nil else {
            let j=position.x>0 ? 0:1
            return lots[j].use == .home ? j:nil
        }
        return lots.indices.filter { j in
            lots[j].use == .home && position.x*site(j).x>0 &&
            distance(entrance(j),position)<16
        }.min {distance(entrance($0),position)<distance(entrance($1),position)}
    }
    func kitchenOpen(_ m:Meeting)->Bool {
        guard m.meal==true else {return true}
        if season==nil {return lots[m.site.x>0 ? 0:1].use == .home}
        guard let i=m.kitchen,lots.indices.contains(i) else {return false}
        return lots[i].use == .home && distance(entrance(i),m.site)<0.02
    }
    func meeting(_ mealOnly:Bool?=nil,ahead:Int=0)->Meeting? {
        guard era>=1,!activeHazard,council?.complete != false,hour>5,hour<20 else {return nil}
        let group=people.filter(available)
        var best:Meeting?,rank:Float = -1
        for b in group.sorted(by:{max($0.thirst,$0.hunger)>max($1.thirst,$1.hunger)}) {
            let meal=mealOnly ?? (b.hunger>b.thirst && food>=2 || water<2)
            guard (meal ? b.hunger:b.thirst)>0.26,(meal ? food:water)>=2 else {continue}
            guard let a=group.filter({$0.identity != b.identity && $0.p.x*b.p.x>0 && distance($0.p,b.p)<3.8 && $0.thirst<0.86}).min(by:{distance($0.p,b.p)-presence($0,b,ahead)*3 < distance($1.p,b.p)-presence($1,b,ahead)*3}),
                let x=resident(a),let y=resident(b) else {continue}
            func profile(_ m:Resident)->String {
                let v=m.personality
                return "\(m.age(familyTime))歳 好奇心\(Int(v.x*100)) 社交性\(Int(v.y*100)) 慎重さ\(Int(v.z*100))"
            }
            var site=P((b.p.x>0 ? 1:-1)*(meal ? 8.18:4.08),meal ? -1.24:(b.p.y<0 ? -1.28:1.28))
            let kitchenID=meal ? kitchen(b.p):nil
            if meal {
                guard let parcel=kitchenID else {continue}
                if season != nil {site=entrance(parcel)}
            }
            var prior="なし"
            if let old=council,[old.meeting.helper,old.meeting.receiver].contains(where:{$0==x.id || $0==y.id}) {
                prior=old.answer.reply+" "+old.description+" "+old.receipt
            }
            let pair=memory?.last(where:{Set([$0.meeting.helper,$0.meeting.receiver])==Set([x.id,y.id])})
            if let old=pair {
                prior="前回"+(old.meeting.helper==x.id ? "相手":"依頼者")+"が運び手候補、"+old.meeting.item+"、"+old.description
            }
            let busy=["普請","畑仕事","通勤","荷運び"].contains(a.intent)
            let relation=x.partner==y.id ? "夫婦":x.parents.contains(y.id) || y.parents.contains(x.id) ? "親子":x.household==y.household ? "同居":"近所"
            let recent=hazards.last.map{tick-$0.tick<1200} ?? false
            let context="""
            \(eras[era])。\(relation)の二人が道端で話す。\(meal ? "台所":"水場")まで\(Int(distance(a.p,site))+1)メートル。
            先に話す人は\(profile(y)) 渇き\(Int(b.thirst*100))％。相手は\(profile(x)) 渇き\(Int(a.thirst*100))％。
            依頼品は\(meal ? "食事":"水")一人分だけ。依頼者の空腹\(Int(b.hunger*100))％。相手の用事は\(a.intent)、\(busy ? "先約あり、今は忙しい":"手が空いている")。
            二人の知る備蓄は水\(Int(water))、食料\(Int(food))。最近の災害\(recent ? "あり":"なし")。前の約束と結果は\(prior)。
            """
            let score=max(b.thirst,b.hunger)+0.44*presence(a,b,ahead)
            if score<=rank {continue}
            rank=score
            best=Meeting(started:tick,helper:x.id,receiver:y.id,site:site,text:context,meal:meal,firstStyle:y.voice,secondStyle:x.voice,kitchen:season==nil ? nil:kitchenID)
        }
        return best
    }

    // A cloud estimate uses only today's visible sky and current evaporation.
    // Near saturation, favour an immediate need over suggesting a stroll.
    // Never forecast a future tick, reserve inventory or detain either walker.
    func nextConversation(ahead:Int)->Meeting? {
        guard let walk=invitation(ahead:ahead) else {return meeting(ahead:ahead)}
        guard let air=atmosphere,air.nearRain(precipitation,ahead),
              let care=meeting(ahead:ahead),
              let receiver=people.first(where:{$0.identity==care.receiver}),
              (care.meal==true ? receiver.hunger:receiver.thirst)>=0.5,
              let helper=people.first(where:{$0.identity==care.helper}),
              presence(helper,receiver,ahead)>0.25 else {return walk}
        return care
    }
    func permits(_ m:Meeting)->Bool { refusal(m)==nil }
    // These are stale-world checks, separate from either resident's choice.
    func refusal(_ m:Meeting)->String? {
        if era<1 {return "era"}
        if activeHazard {return "hazard"}
        if (m.meal==true ? food:water)<2 {return "stock"}
        if tick<m.started || tick-m.started>160 {return "expired"}
        if (council?.meeting.started ?? -1)>=m.started {return "duplicate"}
        if council?.complete==false {return "prior-task"}
        guard let a=people.first(where:{$0.identity==m.helper}),
              let b=people.first(where:{$0.identity==m.receiver}),a.identity != b.identity else {return "missing"}
        if !available(a) {return "helper-left"}
        if !available(b) {return "requester-left"}
        if let target=m.rendezvous {
            if rain {return "rain"}
            if untilAppointment(target)<=100 {return "late"}
            if m.slots != nil {
                if !walkTimes(a,b,m.site).contains(target) {
                    let hour=8+(target%2400)/100
                    if hour>Int(floor(12+daylight/2-0.35)) {return "sunset"}
                    return hour<max(freeFrom(a),freeFrom(b)) ? "schedule":"travel"
                }
                if !(a.p.x*b.p.x>0 && b.p.x*m.site.x>0) {return "bank"}
            }
            if !(distance(a.p,b.p)<5) {return "apart"}
            return food>18 && water>18 ? nil:"reserves"
        }
        if !kitchenOpen(m) {return "kitchen"}
        if !((m.meal==true ? b.hunger:b.thirst)>0.18) {return "need-met"}
        if !(distance(a.p,b.p)<5) {return "apart"}
        return a.p.x*m.site.x>0 && b.p.x*m.site.x>0 ? nil:"bank"
    }
    mutating func assignmentStep(){
        guard var job=council,!job.complete else {return}
        let m=job.meeting
        if let t=m.rendezvous {
            stroll(&job,tick+untilAppointment(t))
            if job.complete {memory=Array(((memory ?? [])+[job]).suffix(32))}
            council=job
            return
        }
        let meal=m.meal==true
        guard !activeHazard,kitchenOpen(m),tick-m.started<480,
              let i=people.firstIndex(where:{$0.identity==m.helper}),
              let j=people.firstIndex(where:{$0.identity==m.receiver}),
              people[i].flee<tick,people[j].flee<tick,people[i].trip==nil,people[j].trip==nil else {
            if meal {food+=job.amount} else {addWater(job.amount,kind:.settlement)};job.amount=0;job.phase=6;job.at=tick;job.receipt="避難・不在・期限で中止、未使用分返却";council=job;return
        }
        let a=people[i].p,b=people[j].p
        if job.phase==0 && tick-job.at>=48 {job.phase=job.answer.agree ? 1:7;job.at=tick}
        if job.phase==1 && distance(a,m.site)<0.39 {
            job.phase=8;job.at=tick
        }
        if (job.phase==8 && tick-job.at>=12) || (job.phase==7 && distance(b,m.site)<0.54) {
            let before=meal ? food:water
            if before<1 {
                job.phase=6;job.receipt=m.source+"の在庫なし"
            } else {
                if meal {food-=1} else {spendWater(1,kind:.domestic,floor:0)}
                job.receipt=String(format:"%@ %.1f → %.1f",m.source,before,before-1)
                if job.selfService {
                    if meal {people[j].hunger=max(0,people[j].hunger-0.75)}
                    else {people[j].thirst=max(0,people[j].thirst-0.75)}
                    job.phase=9
                } else {job.amount=1;job.phase=2}
            }
            job.at=tick
        } else if job.phase==2 && distance(a,b)<0.88 && faceToFace(i,j) {
            job.phase=3;job.at=tick
        } else if job.phase==3 && tick-job.at>=21 {
            if !faceToFace(i,j) { job.phase=2 }
            else {
                let before=meal ? people[j].hunger:people[j].thirst
                let after=max(0,before-0.75*job.amount)
                if meal {people[j].hunger=after} else {people[j].thirst=after}
                job.amount=0;job.phase=4;job.at=tick
                people[i].intent="見守る";people[j].intent=meal ? "食事を味わう":"水を飲む"
                job.receipt+="\n\(meal ? "空腹":"渇き") \(Int(before*100)) → \(Int(after*100))％"
                people[i].experience=sat(people[i].experience+0.07)
            }
        }
        if job.phase==7 {
            people[j].intent="自分で"+m.item+"を取りに";people[j].goal=m.site;people[j].next=tick+2
        } else if !job.complete {
            people[i].intent=job.phase==0 ? (tick-job.at<24 ? "聞く":"返事"):job.phase==1 ? m.source+"へ":job.phase==8 ? "取り分け":job.phase==2 ? m.item+"を運ぶ":m.item+"を渡す"
            people[j].intent=job.phase==0 ? (tick-job.at<24 ? "頼む":"聞く"):job.phase==3 ? "受け取る":m.item+"を待つ"
            if job.phase==8 {
                people[i].heading=meal ? .pi:(a.x>0 ? -1.57:1.57)
            }
            people[i].goal=job.phase==1 ? m.site:job.phase==2 ? b:a
            people[j].goal=b
            if job.phase==2 {
                let sign:Float=b.x<0 ? -1:1
                let z:Float=era>=4 ? (m.site.y<0 ? -1.26:1.26):max(-0.82,min(0.82,b.y))
                if job.waitingPoint==nil {
                    job.waitingPoint=P(sign*min(12,max(5.4,abs(b.x))),z)
                }
                let meet=job.waitingPoint!
                people[j].goal=meet
                let orient:Float=abs(m.site.x)<abs(meet.x) ? -1:1
                people[i].goal=meet+P(0.714*orient*sign,0)
                if Walkway.visible(a,b) {
                    people[i].heading=atan2(b.x-a.x,b.y-a.y)
                    people[j].heading=atan2(a.x-b.x,a.y-b.y)
                    if distance(a,b)<0.87 {people[i].goal=a;people[j].goal=b}
                }
            }
            for k in [i,j] {
                people[k].next=tick+2
                if job.phase==0 || job.phase==3 || k==j {
                    let d=k==j ? a-b:b-a
                    people[k].heading=atan2(d.x,d.y)
                }
            }
        }
        if job.complete {
            var old=memory ?? [];old.append(job);memory=Array(old.suffix(32))
        }
        council=job
    }
}
#if !SAVER

// Ephemeral scheduling state. A lost opportunity can open one earlier
// search at 4x, never an automatic resubmission of the same request.
struct TalkRecovery {
    private var missed:Meeting?
    private var until=0.0

    // Shared by live play and the isolated model study. A candidate is
    // a question, never evidence that anyone has accepted a task.
    func candidate(_ world:World,fast:Bool,at now:Double)->Meeting? {
        guard world.tick-(world.council?.at ?? -1000)>340,
              let m=world.nextConversation(ahead:fast ? 72:18),!blocks(m,at:now) else {return nil}
        if let prior=world.council,!prior.answer.agree,world.tick-prior.at<600,
           prior.meeting.receiver==m.receiver,prior.meeting.helper==m.helper,prior.meeting.item==m.item {return nil}
        return m
    }
    func blocks(_ m:Meeting,at now:Double)->Bool {
        guard let last=missed,now<until,last.item==m.item else {return false}
        return (last.receiver==m.receiver && last.helper==m.helper) ||
            (last.receiver==m.helper && last.helper==m.receiver)
    }
    mutating func delay(_ m:Meeting,_ answer:Answer?,_ refusal:String?,fast:Bool,at now:Double)->Double {
        guard let answer else {return 65}
        guard fast,answer.ask,answer.agree,now>=until,let refusal,
              ["rain","helper-left","requester-left","apart","need-met","bank"].contains(refusal)
        else {return 8}
        missed=m
        until=now+8
        return 2
    }
}

extension Archive {
    mutating func resolve(_ candidate:Meeting,_ a:Answer)->Bool {
        var m=candidate
        if let slots=m.slots {
            if let time=a.proposed {
                guard slots.contains(time),a.ask,a.confirmed==a.agree else {return false}
                m.rendezvous=time
            } else if a.agree {return false}
            if a.agree && !m.accepts(a.reply,false,true) {return false}
            if !a.agree && a.reply.contains("会おう") {return false}
        }
        guard world.permits(m),m.coherentRecall(a.request,true),m.coherentRecall(a.reply,false) else {return false}
        if a.engine != nil && a.silent != true {
            guard a.ask,m.accepts(a.request,true,false),m.fitsDeliveryTime(a.request,at:world.appointmentTime),
                  m.fitsDeliveryTime(a.reply,at:world.appointmentTime) else {return false}
            if a.confirmed==false {
                guard !a.agree,a.proposed != nil,a.reply==m.hourLabel+"に橋でどう？" else {return false}
            } else if !m.accepts(a.reply,false,a.agree) {return false}
        } else {
            guard a.valid,(!a.ask || a.request.contains(m.item)),(m.rendezvous != nil || !a.agree || a.reply.contains(m.item)) else {return false}
        }
        let accepted=a.ask && a.agree
        if accepted && m.slots != nil && world.updatedStreets {
            // Stored with the decision so past recordings keep their exact paths.
            m.plannedWalk=true
            m.bridgeArrival=true
            dynamics=max(dynamics ?? 1,6)
        }
        let job=Agreement(meeting:m,answer:a,phase:!a.ask ? (m.rendezvous != nil ? 15:5):(m.rendezvous != nil ? 10:0),at:world.tick)
        let event=Event(tick:world.tick,kind:10,p:m.site,agreement:job)
        commands.append(event);world.act(event)
        if m.rendezvous != nil {record(8,accepted ? m.hourLabel+"に橋で会う約束をしました":"今日は散歩を見送りました");return true}
        record(8,accepted ? m.item+"を届ける約束をしました":a.ask ? m.item+"は自分で取りに行きます":"今回は依頼を見送りました")
        return true
    }
}

#endif
extension Meeting {
    enum Previous {case none,received,delivered,cancelled,walked}
    var previous:Previous {
        guard rendezvous != nil else {return .none}
        if text.contains("前の散歩は中止") {return .cancelled}
        if text.contains("相手が招待者に") {return .received}
        if text.contains("招待者が相手に") {return .delivered}
        if text.contains("以前も散歩") {return .walked}
        return .none
    }
    func perspective(first:Bool)->String {
        guard rendezvous != nil else {return first ? "あなたが今頼む側。":"相手が今頼む側。"}
        let position=first ? "あなたが散歩に誘う側。":"あなたは散歩に誘われた側。"
        switch previous {
        case .none:return position
        case .walked:return position+"以前は二人で歩いた。"
        case .cancelled:return position+"前回は中止で会えなかった。今回は新しい誘い。"
        case .received,.delivered:
            let recipient=(previous == .received)==first
            return position+(recipient ? "以前あなたが相手から受け取った。":"以前あなたが相手に届けた。")+"今日は散歩だけ。品物や受け渡しの話はしない。"
        }
    }
    // History may colour the invitation. Keep delivery verbs and ambiguous
    // acknowledgements out of proposals, especially when the roles reverse.
    func coherentRecall(_ line:String,_ first:Bool)->Bool {
        guard rendezvous != nil else {return true}
        func has(_ words:[String])->Bool {words.contains(where:line.contains)}
        if has(["水","食事","届け","渡","運ん","差し入れ","汲","持って","もらった","くれた","あげた","手伝","飲","お礼","お返し","助か","どうぞ","これを"]) {return false}
        let gratitude=has(["ありがと","感謝"])
        if gratitude && !((previous == .received && first) || (previous == .delivered && !first)) {return false}
        if previous != .walked && has(["歩いた","歩けた","楽しかった","散歩した","会えた","会った","前も","前の散歩","また一緒"]) {return false}
        if previous == .cancelled && has(["また歩","また散歩","前","先日","あの時","今度も","こないだ"]) {return false}
        if (previous == .delivered || previous == .received) && has(["前","先日","あの時","こないだ"]) && !gratitude {return false}
        return true
    }
    var hasContextForWork:Bool {["先約あり","普請","畑仕事","通勤","修理"].contains(where:text.contains)}
    // People ask for food or water to meet a current need. A promise to bring
    // dinner during the morning would contradict the immediate hand-off.
    func fitsDeliveryTime(_ line:String, at tick:Int)->Bool {
        guard rendezvous == nil else {return true}
        let hour=(8+(tick%2400)/100)%24
        let lunch=["お昼","昼ご","昼食","ランチ"].contains(where:line.contains)
        let supper=["夕食","夕飯","夕ご","晩ご","晩飯","夜ご","ディナー"].contains(where:line.contains)
        if lunch && (meal != true || !(11...14).contains(hour)) {return false}
        if supper && (meal != true || !(17...20).contains(hour)) {return false}
        return !["夕方","今晩","今夜","夜に","あとで","後ほど","あとから","次の食事"].contains(where:line.contains)
    }
    func accepts(_ s:String,_ first:Bool,_ agree:Bool)->Bool {
        func has(_ list:[String])->Bool {list.contains(where:s.contains)}
        guard fitsDeliveryTime(s,at:started),coherentRecall(s,first),(4...46).contains(s.count),s.range(of:"^[ぁ-んァ-ン一-龯ー々、。！？…0-9]+$",options:.regularExpression) != nil,
              !has(["お手数","お気に召","夕方散歩","夕方一緒","夕方川","買","お主","おぬし","貴様","御座","ござる","あなた","あんた","庭","添える","添えて","伝える","伝えて","役割","台詞","短く","返答","依頼者","相手に","招待者","言い換","言葉遣い","三語","含め","終える","。？","すぐ会","なぜなら","お気楽","おまえ","おはよう","お前","貸し","借り","天気","暑","寒","遅れ","兄","姉","母","父","おじ","おば","ちゃん","人名","行こうか","遠","雨","晴","雪","夕焼","朝","昨日","明日","一昨日","昔","去年","必ず","時半","明後","嵐","酒","病","台風","自殺","http"]) else {return false}
        for fragment in [hourLabel,"会おう","夕方","ごめん","てくる"] where s.components(separatedBy:fragment).count>2 {return false}
        let memory=text.contains("以前も散歩") || text.contains("差し入れ")
        let walks=s.components(separatedBy:"散歩").count-1
        if walks>1 && !(walks==2 && memory && first && s.contains("。") && s.hasSuffix("？")) {return false}
        if !memory && has(["差し入れ","この前","前回","あの時","先日","久しぶり","お礼","お返し","いつも","こないだ","前の","また一緒","もらった","くれた"]) {return false}
        if has(["水","食事"]) && !text.contains("差し入れ") && rendezvous != nil {return false}
        if has(["先約","予定がある","忙し"]) && !text.contains("先約あり") {return false}
        let water=has(["水","汲","くんで","喉","のど","渇"])
        let food=has(["食事","ご飯","ごはん","食べ物","お昼","台所","空腹","お腹","おなか","食べ"])
        let walk=rendezvous != nil
        if walk ? (food || water):(meal==true ? water:food) {return false}
        if has(["いらない","要らない","あげる","あげよう","行こうか","頼んだ","もう渡","もう食","持ってきた","持って来た","後で","駅で","公園","学校","家で","あした","あす","今朝","翌","来週","次の日","代わりに","気が変わ","やっぱり"]) {return false}
        if has(["仕事","作業中","修理"]) && !hasContextForWork {return false}
        let refusal=has(["ごめん","また今度","難し","無理","できない","やめ","行けな","行けそうにない","行けません","断","忙し","またの機会","離せ","抜けられ","動けな","行かないよ","悪いけど","いけない","会えな","都合が悪"])
        let transport=has(["くる","来る","持っていく","持って行く","届ける","運ぶ","持ってくね","届けに行"])
        let requesting=has(["くれる","くれない","くれます","もらえる","もらえない","お願いでき","ちょうだい","頼める"])
        let hasTime=has(["時","分後","正午","昼過ぎ"]) || s.contains(where:{$0.isASCII && $0.isNumber})
        if first {
            if refusal || transport || has(["今夜","今から"]) || hasTime || s.filter({$0=="？"}).count>1 {return false}
            if walk {
                if (previous == .received || previous == .walked) && !has(["前","また","ありがとう","お礼","お返し","助か"]) {return false}
                return (s.hasSuffix("？") || has(["しようよ","歩こうよ","しませんか。"])) && has(["散歩","歩か","歩き"]) && has(["夕方","夕刻","日が暮れる前","日暮れ","今日"]) && has(["しようよ","歩こうよ","しませんか。","ない？","か？","い？","どう？","くれる？","ません？","める？","う？","行く？","する？","行ける？"])
            }
            guard requesting,(s.hasSuffix("？") || has(["かな","お願い"])),!has(["行って","持って行","渡す","渡した","くれて","もらって","分けるよ","一緒に","持ってい"]) else {return false}
            return meal==true ? has(["ご飯","食事","ごはん","食べ物","お昼","昼食","夕食","夕飯"]):s.contains("水")
        }
        if !agree {
            return refusal && !transport && !requesting && !hasTime && !s.hasSuffix("から。") && !has(["空腹","お腹","おなか","のど","喉","渇","お願い","うん、","会おう","会う","待","橋で","行こう","行く","行ける","歩ける","歩こう","いいよ","もちろん","承知","わかった","了解","約束しよう","大丈夫","都合がいい","できるよ"])
        }
        if refusal || requesting || has(["今夜"]) || s.contains("？") || has(["お願い","できません","ないよ","ないわ","いかない","行かない","だめ","先約","行けません","やめ","行きません"]) {return false}
        if let time=rendezvous {
            let hour=8+(time%2400)/100
            let digits=["〇","一","二","三","四","五","六","七","八","九"]
            let shorthand=String(hour-12)+"時"
            let numeral=digits[(hour-12)%10]+"時"
            let clock=s.replacingOccurrences(of:"十"+digits[hour%10]+"時",with:hourLabel).replacingOccurrences(of:numeral,with:shorthand)
            let label=clock.contains(hourLabel) ? hourLabel:shorthand
            if label==shorthand && !has(["夕方","午後"]) {return false}
            let rest=clock.replacingOccurrences(of:label,with:"")
            return clock.components(separatedBy:label).count==2 && s.contains("橋") && has(["会おう","待って","集合","橋で。","橋でね","落ち合"]) && !rest.contains("時") && !rest.contains(where:{$0.isASCII && $0.isNumber}) && !has(["分後","じゃなく","過ぎ","からは","まで","分に"])
        }
        return !hasTime && transport && !has(["喉","空腹","お腹","のど","助か","渇","自分の分","お願い","食べてくる","飲んでくる"]) && has(["持","取","汲","くんで","分け","運","届","台所","水場"])
    }
}

extension Resident {
    var voice:String {
        let p=personality
        if p.z>0.61 {return "慎重なので相手の都合を気づかい、丁寧な話し方。"}
        if p.y>0.56 {return "人と話すのが好き。親しげで弾むような話し方。"}
        if p.x>0.55 {return "好奇心が強い。何か見つけたい気持ちがある。"}
        return p.y<0.34 ? "口数が少なく、短く控えめな言葉遣い。":"相手を気づかう柔らかい話し方。"
    }
}

// Presentation only. Unconfirmed intentions never enter the world or its log.
struct Glance {
    let start,one,two:Int
    init(_ m:Meeting,_ tick:Int){start=tick;one=m.receiver;two=m.helper}
    func other(_ a:Person)->Int? {
        guard let id=a.identity else {return nil}
        return id==one ? two:id==two ? one:nil
    }
    func clear(_ w:World)->Bool {
        guard w.tick>=start,w.tick-start<22,!w.rain,!w.activeHazard,
            !w.effects.contains(where:{$0.kind==4 && w.tick-$0.tick<22}),
            let a=w.people.first(where:{$0.identity==one}),
            let b=w.people.first(where:{$0.identity==two}),
            w.available(a),w.available(b),distance(a.p,b.p)<3.5,
            a.p.x*b.p.x>0,a.p.y*b.p.y>0 else {return false}
        for p in [a,b] {
            guard abs(p.p.x)>5.18,abs(p.p.y)>0.74,p.goal.x*p.p.x>0,
                p.atCup==nil,max(p.hunger,p.thirst)<0.80,p.pace<1.36,
                !["通勤","荷運び","避難","雨宿り","親と一緒","道を譲る"].contains(p.intent) else {return false}
        }
        let axis=b.p-a.p
        var pets=0
        for p in w.people where other(p)==nil {
            let u=sat(dot(p.p-a.p,axis)/max(0.001,length_squared(axis)))
            let d=distance(p.p,a.p+u*axis)
            if p.species != 0 {
                if d<1 {pets+=1}
                if pets>1 {return false}
                continue
            }
            if d<0.58 || (d<0.96 && p.pace>0.28 && dot(a.p+u*axis-p.p,p.goal-p.p)>0) {return false}
        }
        return true
    }
}
