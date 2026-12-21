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
    // A private view of each person's memory while choosing and checking the
    // two lines. The recorded agreement needs the decisions, not these views.
    var voices:TalkVoices?=nil
    private enum CodingKeys:String,CodingKey {
        case started,helper,receiver,site,text,meal,rendezvous,slots
        case firstStyle,secondStyle,plannedWalk,bridgeArrival,kitchen
    }
    var item:String {rendezvous != nil ? "散歩":meal==true ? "食事":"水"}
    var source:String {meal==true ? "台所":"水場"}
}

struct TalkVoice {
    let purpose:LifePurpose,goal:LifeGoal,mood:LifeMood,strength:Int,trust:Int
    let exchange:LifeEvent?,daysAgo:Int?
    let undertone:LifeMood?,sharedDays:Int?

    init(_ life:ResidentLife,with other:Int,at tick:Int,day:Int) {
        purpose=life.purpose;goal=life.goal;mood=life.mood;strength=life.strength;trust=life.trust(other)
        if let quiet=life.otherFeeling,quiet.tick<=tick,quiet.day<=day,quiet.strength>=18 {
            undertone=quiet.mood
        } else {undertone=nil}
        if let history=life.bonds.first(where:{$0.other==other && $0.tick<=tick})?.shared,history.last<=day {
            sharedDays=history.count
        } else {sharedDays=nil}
        // A friend may have fallen out of the short list of bonds while an
        // important episode still survives in the resident's own memories.
        let last=life.lastExchange(with:other) ?? life.memories.last{$0.other==other && $0.kind.exchange}
        if let last,last.other==other,last.tick<=tick,last.day<=day,last.kind.exchange {
            exchange=last.kind;daysAgo=day-last.day
        } else {exchange=nil;daysAgo=nil}
    }

    var received:Bool {exchange == .receivedMeal || exchange == .receivedWater}
    var cautious:Bool {trust<0 || (exchange == .turnedDown && (daysAgo ?? 0)<4)}
    var gratitude:String {
        if daysAgo==0 {return "今日はありがとう。"}
        return (daysAgo ?? 0)>14 ? "あのときはありがとう。":"この前はありがとう。"
    }
    var feeling:LifeMood {strength<20 ? .calm:mood}

    // Awareness of a person's history is directional. Someone who gave help
    // must not thank the other person for giving it, even when roles reverse.
    var prompt:String {
        let bond=trust>=35 ? "相手をとても信頼している":trust>0 ? "相手に親しみがある":trust<0 ? "相手には少し遠慮がある":"まだ気心を探っている"
        let last:String
        switch exchange {
        case .receivedWater:last="この人から水をもらった。"
        case .receivedMeal:last="この人から食事をもらった。"
        case .gaveWater:last="自分がこの人に水を届けた。"
        case .gaveMeal:last="自分がこの人に食事を届けた。"
        case .walked:last="二人で散歩した。"
        case .declined:last="自分が断った。"
        case .turnedDown:last="自分が断られた。相手の都合に配慮する。"
        case .cancelledWalk:last="二人の散歩は中止になった。"
        case .cancelledHelp:last="受け渡しは中止になった。"
        default:last="思い出には触れない。"
        }
        var state=feeling == .calm && mood != .calm ? "落ち着いてきた":mood.label
        if let tone=undertone {state+="。同時に「\(tone.label)」という気持ちもある"}
        if (sharedDays ?? 0)>=3 {state+="。この人とは何日か一緒に過ごしたことがある"}
        return "今の自分は\(state)。将来の望みは「\(purpose.label)」。目下の目標は「\(goal.label)」。\(bond)。この人との自分の記憶：\(last)気持ちを口調ににじませる。目標や受け渡しの経緯は話さない。"
    }
}

// A handover is a shared fact. Neither the id nor a description of
// the household is included in the prompt or the saved agreement.
struct CompanionTopic:Equatable {
    let id,tick:Int
    let dog,formerKeeper:Bool
    var lead:String {
        (dog ? "あの犬の様子":"あの猫の様子")+(formerKeeper ? "、聞かせてほしいな。":"、話したいな。")
    }
}

// A reunion can refer to a finished exchange without exposing the subject,
// text or family to the dialogue model. Require the two independent
// histories, in order, before even offering the greeting.
struct LetterGreeting:Equatable {
    let sent:Int
    let writer:Bool
    var lead:String {writer ? "返事、ありがとう。":"便り、ありがとう。"}
    func matches(_ line:String)->Bool {
        guard line.hasPrefix(lead) else {return false}
        return ["夕方に散歩しない？","夕方に一緒に散歩しない？","夕方に一緒に散歩しませんか？"]
            .contains(String(line.dropFirst(lead.count)))
    }

    init?(_ first:Resident,_ second:Resident,now:Int,day:Int) {
        guard let a=first.life,let b=second.life,
              let recent=a.memories.last(where:{$0.note != nil && $0.other==second.id}),
              let note=recent.note,note.day<=day,day-note.day<=14,
              recent.kind == .readReply || recent.kind == .sentReply,
              b.memories.last(where:{$0.note != nil && $0.other==first.id})?.note==note
        else {return nil}
        let own=a.memories.filter{$0.note==note && $0.other==second.id}
        let peer=b.memories.filter{$0.note==note && $0.other==first.id}
        let sender=recent.kind == .readReply
        let from=sender ? own:peer,to=sender ? peer:own
        guard from.map(\.kind)==[.sentNews,.readReply],to.map(\.kind)==[.readNews,.sentReply],
              from[0].tick==note.sent,from[0].tick<to[0].tick,to[0].tick<to[1].tick,
              to[1].tick<from[1].tick,from[1].tick<now,from[1].day<=day else {return nil}
        sent=note.sent;writer=sender
    }
}

struct TalkVoices {
    let first,second:TalkVoice
    var companion:CompanionTopic?
    var letter:LetterGreeting?
    func speaker(_ isFirst:Bool)->TalkVoice {isFirst ? first:second}

    // The need and walking route still delimit eligible pairs. Preferences
    // only reorder those neighbours; they grant neither consent nor supplies.
    func deliveryPreference(meal:Bool,busy:Bool)->Float {
        var score=Float(first.trust)*0.018
        if first.received {score+=0.4}
        if first.cautious {score-=0.7}
        if second.goal == (meal ? .fields:.water) {score+=0.55}
        if busy {score-=3}
        return score
    }

    func invitationPreference(family:Bool)->Float {
        var score=Float(first.trust)*0.014
        if first.goal == .friends || (first.goal == .family && family) {score+=1.3}
        let intensity=min(1,Float(first.strength)/35)
        if first.mood == .lonely {score+=1.2*intensity}
        if first.mood == .joy || first.mood == .pride {score+=0.35*intensity}
        if first.mood == .worry || first.mood == .sadness {score+=(first.trust>0 ? 0.6 : -0.3)*intensity}
        if first.undertone == .lonely {score+=0.39}
        if first.undertone == .sadness && first.trust>0 {score+=0.28}
        if first.received {score+=0.8}
        if first.exchange == .cancelledWalk {score+=0.5}
        if first.exchange == .walked {score+=(first.daysAgo ?? 0)<2 ? -0.65:0.4}
        if first.cautious {score-=1.2}
        return score
    }
}

extension World {
    func busyForDelivery(_ p:Person)->Bool {["普請","畑仕事","通勤","荷運び"].contains(p.intent)}

    func talkVoices(_ first:Resident,_ second:Resident)->TalkVoices? {
        guard lifeStart != nil,first.id != second.id,let a=first.life,let b=second.life else {return nil}
        var voices=TalkVoices(first:TalkVoice(a,with:second.id,at:tick,day:day),
                              second:TalkVoice(b,with:first.id,at:tick,day:day))
        if socialStart != nil,first.alive,second.alive,!voices.first.cautious,
           voices.first.exchange==nil,voices.second.exchange==nil,
           let memory=a.memories.last(where:{$0.other==second.id && $0.companion != nil}),
           let id=memory.companion,memory.tick<tick,memory.day<day,day-memory.day<=90,
           memory.kind == .entrustedPet || memory.kind == .welcomedPet {
            let former=memory.kind == .entrustedPet
            let peer:LifeEvent=former ? .welcomedPet:.entrustedPet
            if b.memories.contains(where:{ $0.kind==peer && $0.other==first.id && $0.companion==id &&
                                          $0.tick==memory.tick && $0.day==memory.day }),
               let animal=people.first(where:{$0.pet?.id==id}),let p=animal.pet,
               let move=p.placed,move.tick==memory.tick,p.keeper==move.to,
               move.from==(former ? first.id:second.id),move.to==(former ? second.id:first.id) {
                voices.companion=CompanionTopic(id:id,tick:move.tick,dog:animal.species==1,formerKeeper:former)
            }
        }
        if socialStart != nil,day>Horizons.Chapter.phone.rawValue,first.alive,second.alive,
           voices.companion==nil,!voices.first.cautious,!voices.second.cautious,
           voices.first.exchange==nil,voices.second.exchange==nil {
            voices.letter=LetterGreeting(first,second,now:tick,day:day)
        }
        return voices
    }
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
        if lifeStart != nil && a.atCup != nil {return false}
        if a.detour != nil || a.passage != nil {return false}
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
    func kitchen(_ position:P,courier:P?=nil) -> Int? {
        guard season != nil else {
            let j=position.x>0 ? 0:1
            return lots[j].use == .home ? j:nil
        }
        let homes=lots.indices.filter { j in
            lots[j].use == .home && position.x*site(j).x>0 &&
            distance(entrance(j),position)<16 &&
            (socialStart==nil || distance(entrance(j),Walkway.project(entrance(j),era))<0.39)
        }
        func nearest(_ a:Int,_ b:Int)->Bool {
            distance(entrance(a),position)<distance(entrance(b),position)
        }
        // For a new delivery along a paved street the closest doorway may
        // be across traffic. Prefer a home on the pair's existing sidewalk.
        if lifeStart != nil,city,let courier,position.x*courier.x>0,
           abs(position.x)>5.16,abs(courier.x)>5.16 {
            let row=Walkway.row(position)
            if Walkway.row(courier)==row,abs(position.y-row)>=Walkway.side,abs(courier.y-row)>=Walkway.side,
               (position.y-row)*(courier.y-row)>0,
               let home=homes.filter({ i in
                   let door=entrance(i)
                   return Walkway.row(door)==row && (door.y-row)*(position.y-row)>0 &&
                       distance(door,Walkway.project(door,era))<0.39
               }).min(by:nearest) {return home}
        }
        return homes.min(by:nearest)
    }
    func kitchenOpen(_ m:Meeting)->Bool {
        guard m.meal==true else {return true}
        if season==nil {return lots[m.site.x>0 ? 0:1].use == .home}
        guard let i=m.kitchen,lots.indices.contains(i) else {return false}
        return lots[i].use == .home && distance(entrance(i),m.site)<0.02
    }
    // Reaching a kitchen on the next street involves a detour down the
    // riverside path in both directions. Allow at most one extra 48 s window.
    // Keep an agreement inherited from before the upgrade on its old clock.
    func deliveryLimit(_ m:Meeting)->Int {
        guard let start=lifeStart,m.started>=start,m.meal==true,
              let i=m.kitchen,lots.indices.contains(i),abs(Walkway.row(m.site))>=10 else {return 480}
        let bank=P(copysign(Walkway.bankX,m.site.x),0)
        let corner=P(bank.x,Walkway.row(entrance(i)))
        let oneWay=approachTime(bank,corner)+approachTime(corner,entrance(i))
        return 480+min(480,2*oneWay)
    }
    func meeting(_ mealOnly:Bool?=nil,ahead:Int=0)->Meeting? {
        guard era>=1,!activeHazard,council?.complete != false,hour>5,hour<20 else {return nil}
        let group=people.filter(available)
        var best:Meeting?,rank:Float = -1
        for b in group.sorted(by:{max($0.thirst,$0.hunger)>max($1.thirst,$1.hunger)}) {
            let meal=mealOnly ?? (b.hunger>b.thirst && food>=2 || water<2)
            guard (meal ? b.hunger:b.thirst)>0.26,(meal ? food:water)>=2 else {continue}
            guard let y=resident(b) else {continue}
            func cost(_ p:Person)->Float {
                let travel=distance(p.p,b.p)-presence(p,b,ahead)*3
                guard lifeStart != nil,let r=resident(p),let voices=talkVoices(y,r) else {return travel}
                return travel-voices.deliveryPreference(meal:meal,busy:busyForDelivery(p))
            }
            guard let a=group.filter({$0.identity != b.identity && $0.p.x*b.p.x>0 && distance($0.p,b.p)<3.8 && $0.thirst<0.86}).min(by:{cost($0)<cost($1)}),
                let x=resident(a) else {continue}
            let voices=talkVoices(y,x)
            func profile(_ m:Resident)->String {
                let v=m.personality
                return "\(m.age(familyTime))歳 好奇心\(Int(v.x*100)) 社交性\(Int(v.y*100)) 慎重さ\(Int(v.z*100))"
            }
            var site=P((b.p.x>0 ? 1:-1)*(meal ? 8.18:4.08),meal ? -1.24:(b.p.y<0 ? -1.28:1.28))
            let kitchenID=meal ? kitchen(b.p,courier:a.p):nil
            if meal {
                guard let parcel=kitchenID else {continue}
                if season != nil {site=entrance(parcel)}
            }
            var prior="なし"
            if lifeStart==nil,let old=council,[old.meeting.helper,old.meeting.receiver].contains(where:{$0==x.id || $0==y.id}) {
                prior=old.answer.reply+" "+old.description+" "+old.receipt
            }
            if lifeStart==nil,let old=memory?.last(where:{Set([$0.meeting.helper,$0.meeting.receiver])==Set([x.id,y.id])}) {
                prior="前回"+(old.meeting.helper==x.id ? "相手":"依頼者")+"が運び手候補、"+old.meeting.item+"、"+old.description
            }
            let busy=busyForDelivery(a)
            let relation=x.partner==y.id ? "夫婦":x.parents.contains(y.id) || y.parents.contains(x.id) ? "親子":x.household==y.household ? "同居":"近所"
            let recent=hazards.last.map{tick-$0.tick<1200} ?? false
            let context="""
            \(eras[era])。\(relation)の二人が道端で話す。\(meal ? "台所":"水場")まで\(Int(distance(a.p,site))+1)メートル。
            先に話す人は\(profile(y)) 渇き\(Int(b.thirst*100))％。相手は\(profile(x)) 渇き\(Int(a.thirst*100))％。
            依頼品は\(meal ? "食事":"水")一人分だけ。依頼者の空腹\(Int(b.hunger*100))％。相手の用事は\(a.intent)、\(busy ? "先約あり、今は忙しい":"手が空いている")。
            二人の知る備蓄は水\(Int(water))、食料\(Int(food))。最近の災害\(recent ? "あり":"なし")。\(lifeStart==nil ? "前の約束と結果は"+prior+"。":"")
            """
            var score=max(b.thirst,b.hunger)+0.44*presence(a,b,ahead)
            if let voices {
                let need=meal ? b.hunger:b.thirst
                score=need+0.44*presence(a,b,ahead)+0.055*voices.deliveryPreference(meal:meal,busy:busy)
                if need>=0.70 {score+=1}
            }
            if score<=rank {continue}
            rank=score
            best=Meeting(started:tick,helper:x.id,receiver:y.id,site:site,text:context,meal:meal,firstStyle:y.voice,secondStyle:x.voice,kitchen:season==nil ? nil:kitchenID,voices:voices)
        }
        return best
    }

    // A cloud estimate uses only today's visible sky and current evaporation.
    // Near saturation, favour an immediate need over suggesting a stroll.
    // Never forecast a future tick, reserve inventory or detain either walker.
    func nextConversation(ahead:Int)->Meeting? {
        guard let walk=invitation(ahead:ahead) else {return meeting(ahead:ahead)}
        let rainSoon=atmosphere?.nearRain(precipitation,ahead) == true
        guard lifeStart != nil || rainSoon,let care=meeting(ahead:ahead),
              let receiver=people.first(where:{$0.identity==care.receiver}) else {return walk}
        let need=care.meal==true ? receiver.hunger:receiver.thirst
        if lifeStart != nil && need>=0.70 {return care}
        guard rainSoon,need>=0.5,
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
        if m.voices != nil && busyForDelivery(a) != m.text.contains("先約あり") {return "schedule"}
        if !((m.meal==true ? b.hunger:b.thirst)>0.18) {return "need-met"}
        if !(distance(a.p,b.p)<5) {return "apart"}
        return a.p.x*m.site.x>0 && b.p.x*m.site.x>0 ? nil:"bank"
    }
    mutating func assignmentStep(){
        guard var job=council,!job.complete else {return}
        // Only the transition out of an active conversation is consequential.
        // This includes early exits for a hazard, a missed walk or a lost kitchen.
        let initialPhase=job.phase
        defer {
            if lifeStart != nil && job.complete && job.answer.ask && job.answer.silent != true {
                finishResidentAgreement(job,from:initialPhase)
            }
        }
        let m=job.meeting
        if let t=m.rendezvous {
            stroll(&job,tick+untilAppointment(t))
            if job.complete {memory=Array(((memory ?? [])+[job]).suffix(32))}
            council=job
            return
        }
        let meal=m.meal==true
        guard !activeHazard,kitchenOpen(m),tick-m.started<deliveryLimit(m),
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
            if socialStart != nil,job.phase==1 || job.phase==8 {
                // If the caller is first in line on a narrow pavement,
                // step into the apron before the courier reaches the turn.
                if !city,job.waitingPoint==nil,job.phase==1,tick-job.at>=20,
                   abs(b.y)>0.75,abs(b.x)>5.16,distance(a,b)<0.87,distance(a,m.site)>1.65 {
                    job.waitingPoint=P(b.x,0)
                }
                if city,abs(b.x)>5.16,abs(job.waitingPoint?.x ?? b.x)>5.16,a.y*b.y>0,
                   Walkway.row(m.site)==0,m.site.y*b.y>0,abs(m.site.x)>5.16 {
                    // If the caller would block the door, leave space for
                    // the courier and the rest of the line to reach it.
                    let direction:Float=abs(a.x)<abs(b.x) ? 1:-1
                    let queue=people.count{p in
                        let q=p.p
                        return !busyWalking(p) && p.intent != "夜の休息" && abs(q.y-b.y)<0.56 &&
                            (q.x-a.x)*(q.x-b.x)<0
                    }
                    let edge=abs(m.site.x)+direction*(0.76+Float(min(queue,3))*0.64)
                    if (abs(m.site.x)-abs(a.x))*direction>=0,
                       (edge-abs(job.waitingPoint?.x ?? b.x))*direction>0.08 {
                        job.waitingPoint=P(copysign(edge,b.x),copysign(1.28,b.y))
                    }
                }
                if city,job.waitingPoint==nil,abs(b.x)>5.16,abs(a.x)>abs(b.x),a.y*b.y>0,
                   abs(m.site.x)<abs(b.x) || m.site.y*b.y<0 || Walkway.row(m.site) != 0 ||
                   people.contains(where:{p in
                       p.identity != m.helper && p.identity != m.receiver && p.intent != "夜の休息" &&
                       p.p.x*b.x>0 && abs(b.y-p.p.y)<0.59 && abs(p.p.x)>abs(b.x)-0.25 &&
                       abs(p.p.x)<abs(a.x)+0.25
                   }) {
                    job.waitingPoint=meal ? P(copysign(4.50,b.x),copysign(1.24,b.y)):P(copysign(5.02,b.x),0)
                }
                if let q=job.waitingPoint {people[j].goal=q}
            }
            if socialStart != nil,city,job.phase==2,abs(job.waitingPoint?.x ?? b.x)>5.16,
               abs(b.x)>5.16,abs(a.y-b.y)<0.58,abs(a.x-b.x)>0.92,
               people.contains(where:{other in
                   let q=other.p
                   return other.intent != "夜の休息" && !busyWalking(other) && abs(q.x)>4.72 &&
                       abs(q.y-b.y)<0.56 && (q.x-a.x)*(q.x-b.x)<0
               }) {
                // A third person got in between on the way back. Both
                // keep their place in the line to the wider end; nobody
                // has to pass through the other person or use the road.
                job.waitingPoint=abs(a.x)<abs(b.x)
                    ? P(copysign(5.02,b.x),0)
                    : P(copysign(4.50,b.x),copysign(1.24,b.y))
            }
            if job.phase==2 {
                let sign:Float=b.x<0 ? -1:1
                let z:Float=era>=4 ? (m.site.y<0 ? -1.26:1.26):max(-0.82,min(0.82,b.y))
                if job.waitingPoint==nil {
                    job.waitingPoint=socialStart != nil ? Walkway.project(b,era):P(sign*min(12,max(5.4,abs(b.x))),z)
                }
                // At a busy bridge the receiver may be queueing on the
                // pavement while the carrier waits in the middle. Meet
                // at the open end of that pavement. Keep the original
                // meeting point during the receiver's final approach
                // (one body width from the line) and never extend the deadline.
                if socialStart != nil,city,tick-job.at>=80,
                   let q=job.waitingPoint,abs(q.x)<=5.16,abs(q.x)>4.85,abs(q.y)<0.1,
                   a.x*b.x>0,abs(a.x)<=5.16,abs(a.y)<1.31,abs(b.x)<7.6,
                   abs(b.y)<1.31,distance(a,b)>=0.88,
                   abs(b.x)>abs(q.x)+0.52 || distance(b,q)<0.10 {
                    job.waitingPoint=P(q.x,copysign(1.28,abs(b.y)>0.42 ? b.y:a.y))
                }
                let meet=job.waitingPoint!
                people[j].goal=meet
                var orient:Float=abs(m.site.x)<abs(meet.x) ? -1:1
                if socialStart != nil {
                    let viaBank=Walkway.row(m.site) != Walkway.row(meet) || city && m.site.y*meet.y<0
                    if viaBank {orient=abs(meet.x)>5.16 ? -1:1}
                    if abs(meet.x)<Walkway.bankMin+0.72 {orient=1}
                    if abs(meet.x)>4.85 && abs(meet.x)<=5.16 {orient = -1}
                }
                people[i].goal=meet+P(0.714*orient*sign,0)
                if Walkway.visible(a,b) {
                    people[i].heading=atan2(b.x-a.x,b.y-a.y)
                    people[j].heading=atan2(a.x-b.x,a.y-b.y)
                    if distance(a,b)<0.87 {people[i].goal=a;people[j].goal=b}
                }
            }
            for k in [i,j] {
                people[k].next=tick+2
                if job.phase==0 || job.phase==3 || k==j && (socialStart==nil || distance(people[j].goal,b)<0.08) {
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
        if let topic=m.voices?.companion,a.request.hasPrefix(topic.lead) {
            // The world may have moved on while the model was replying.
            guard let line=world.lineage,line.members.indices.contains(m.receiver),line.members.indices.contains(m.helper),
                  world.talkVoices(line.members[m.receiver],line.members[m.helper])?.companion==topic else {return false}
        }
        if let greeting=m.voices?.letter,a.request.hasPrefix(greeting.lead) {
            guard let line=world.lineage,line.members.indices.contains(m.receiver),line.members.indices.contains(m.helper),
                  world.talkVoices(line.members[m.receiver],line.members[m.helper])?.letter==greeting else {return false}
        }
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
        m.voices=nil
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
        if let voice=voices?.first {
            switch voice.exchange {
            case .receivedMeal,.receivedWater:return .received
            case .gaveMeal,.gaveWater:return .delivered
            case .walked:return .walked
            case .cancelledWalk:return .cancelled
            default:return .none
            }
        }
        if text.contains("前の散歩は中止") {return .cancelled}
        if text.contains("相手が招待者に") {return .received}
        if text.contains("招待者が相手に") {return .delivered}
        if text.contains("以前も散歩") {return .walked}
        return .none
    }
    func perspective(first:Bool)->String {
        if let voice=voices?.speaker(first) {
            let role:String
            if rendezvous != nil {role=first ? "あなたが散歩に誘う。":"あなたは散歩に誘われた。"}
            else {role=first ? "あなたが今頼む。":"あなたは頼まれた。"}
            return role+voice.prompt
        }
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
    // The local model is asked to make both decisions. These sentences repair
    // wording only, without manufacturing a request, a promise or consent.
    func personalLine(first:Bool,agree:Bool)->String? {
        guard let voice=voices?.speaker(first) else {return nil}
        let careful=voice.cautious || (first ? firstStyle:secondStyle)?.contains("慎重")==true
        let warm=voice.feeling == .joy || voice.feeling == .pride
        if first {
            if rendezvous != nil {
                if let topic=voices?.companion {return topic.lead+"夕方に散歩しない？"}
                if let greeting=voices?.letter {return greeting.lead+"夕方に一緒に散歩しない？"}
                if voice.received {return voice.gratitude+"夕方に一緒に散歩しない？"}
                if voice.exchange == .walked {return "夕方にまた二人で散歩しない？"}
                if voice.exchange == .cancelledWalk {return "今日こそ、夕方に散歩しない？"}
                if careful {return "よかったら、夕方に散歩しませんか？"}
                if voice.feeling == .lonely || voice.feeling == .sadness {return "少し話したいな。夕方に散歩しない？"}
                if voice.feeling == .worry {return "少し聞いてほしいな。夕方に散歩しない？"}
                if warm {return "ねえ、夕方に一緒に散歩しない？"}
                return voice.goal == .friends ? "夕方に話しながら散歩しない？":"夕方に川沿いを散歩しない？"
            }
            let start=voice.received ? voice.gratitude:careful ? "手が空いていたら、":""
            return start+(meal==true ? "食事を分けてもらえる？":"水を一杯もらえる？")
        }
        if !agree {
            if text.contains("先約あり") {return "ごめんね、先に済ませたい用事があるんだ。"}
            return careful ? "ごめんなさい。今は難しいです。":"ごめんね、今はちょっと難しいな。"
        }
        let start=voice.received ? voice.gratitude:careful ? "ええ、":warm ? (rendezvous==nil ? "いいよ。":"いいね。"):"うん、"
        if rendezvous != nil {return start+hourLabel+"に橋で会おう。"}
        return start+(meal==true ? "ご飯を持ってくるね。":"水を汲んでくるね。")
    }
    // History may colour the invitation. Keep delivery verbs and ambiguous
    // acknowledgements out of proposals, especially when the roles reverse.
    func coherentRecall(_ line:String,_ first:Bool)->Bool {
        func has(_ words:[String])->Bool {words.contains(where:line.contains)}
        if let voice=voices?.speaker(first) {
            if has(["目標","信頼度","記憶","気持ちを","数値","点数","社交性","受け渡し","前回","いつも","久しぶり","さっき","先日","毎回"]) {return false}
            if has(["便り","たより","手紙","返事","返信","メール","メッセージ","スマホ","読んだ","既読","連絡"]) {
                guard first,rendezvous != nil,let greeting=voices?.letter else {return false}
                return greeting.matches(line)
            }
            let pets=["犬","猫","ネコ","いぬ","ねこ","あの子","わんちゃん","ワンちゃん"]
            if has(pets) {
                guard first,rendezvous != nil,let topic=voices?.companion,line.hasPrefix(topic.lead) else {return false}
                let tail=String(line.dropFirst(topic.lead.count))
                if pets.contains(where:tail.contains) {return false}
            }
            // A delivery or a missed appointment isn't evidence of a walk.
            if voice.exchange != .walked && has(["歩いた","歩けた","散歩した","会えた","会った","楽しかった","また一緒","また歩","また散歩","また二人","今度も","前も"]) {return false}
            if has(["また"]) && !has(["また今度","またの機会"]) {
                let prior:LifeEvent
                if rendezvous != nil {prior = .walked}
                else if first {prior=meal==true ? .receivedMeal:.receivedWater}
                else {prior=meal==true ? .gaveMeal:.gaveWater}
                if voice.exchange != prior {return false}
            }
            if voice.exchange != .cancelledWalk && has(["今日こそ","今度こそ"]) {return false}
            if has(["渡した","届けた","運んだ","くれた","くれて","あげた","もらった","もらって","差し入れ","助かっ","お返し","お礼","中止","断った","断られ"]) {return false}
            let thanks=has(["ありが","感謝","有難"])
            if thanks && !voice.received {return false}
            if has(["この前","以前","あのとき","あの時","こないだ","前の"]) {
                if voice.exchange != .walked && !thanks {return false}
                if !(1...14).contains(voice.daysAgo ?? 0) && has(["この前","こないだ"]) {return false}
            }
            if thanks && voice.daysAgo != 0 && has(["今日はありがとう","今日は感謝"]) {return false}
            if rendezvous==nil {
                return !has(["散歩","お昼","昼ご","昼食","夕食","夕飯","夕ご","晩ご","晩飯","夜ご","明日","昨日"])
            }
            return !has(["水","食事","料理","飯","ごはん","食べ","弁当","おかず","届け","渡","運ん","汲","持って","手伝","飲","助か","どうぞ","これを"])
        }
        guard rendezvous != nil else {return true}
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
        let memory:Bool
        if let voice=voices?.speaker(first) {
            memory=voice.exchange == .walked || voice.received
            if first && voice.received && !s.contains("ありがとう") {return false}
            if first && has(["先約","予定がある","仕事","作業中","修理"]) {return false}
        } else {memory=text.contains("以前も散歩") || text.contains("差し入れ")}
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
        // あの時 in a remembered thank-you is not an appointment time.
        // Keep checking every other 時 and the actual digits in the line.
        let clockText=voices?.speaker(first).received==true && s.contains("ありがとう")
            ? s.replacingOccurrences(of:"あの時",with:"あのとき"):s
        let hasTime=clockText.contains("時") || has(["分後","正午","昼過ぎ"]) || s.contains(where:{$0.isASCII && $0.isNumber})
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
            let clock=clockText.replacingOccurrences(of:"十"+digits[hour%10]+"時",with:hourLabel).replacingOccurrences(of:numeral,with:shorthand)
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
