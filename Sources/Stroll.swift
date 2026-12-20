import Foundation
import simd

// Only a pair already at rest within sight of each other has time to
// exchange a nod. This is a visual cue, never evidence of a completed walk.
struct BridgeGreeting:Codable {
    let began,until:Int
    let helper,receiver:Float
    var interrupted:Int?

    init?(_ a:Person,_ b:Person,_ tick:Int,_ time:Int) {
        guard (40...58).contains(time-tick),
              a.intent=="待ち合わせ",b.intent=="待ち合わせ",
              a.pace==0,b.pace==0,a.crossing==nil,b.crossing==nil,
              a.atCup==nil,b.atCup==nil,
              distance_squared(a.p,a.goal)<0.20*0.20,distance_squared(b.p,b.goal)<0.20*0.20,
              Walkway.visible(a.p,b.p), distance_squared(a.p,b.p)>0.66*0.66 else {return nil}
        // Record each shortest turn once. Re-evaluating atan2 near the
        // +/-pi boundary can change the foot that initiates the turn.
        func turn(_ person:Person,_ other:Person)->Float {
            let d=other.p-person.p
            let theta=atan2(d.x,d.y)-person.heading
            return atan2(sin(theta),cos(theta))
        }
        began=tick;until=time-2
        helper=turn(a,b);receiver=turn(b,a)
    }
}

extension Meeting {
    var meetingPoint:P {plannedWalk==true ? P(site.x,2.12):site}
    static func label(_ tick:Int)->String {String(8+(tick%2400)/100)+"時"}
    var hourLabel:String {Self.label(rendezvous ?? 900)}
}

extension Agreement {
    var finalLine:String? {
        guard let consent=answer.confirmed else {return nil}
        return consent ? "うん、"+meeting.hourLabel+"だね。":"その時間は難しいな。また今度ね。"
    }
    var talkTicks:Int {finalLine==nil ? 48:72}
    func confirming(_ tick:Int)->Bool {phase==10 && finalLine != nil && tick-at>=48}
}

extension World {
    // Walking time is measured in motion steps, separately from the clock.
    func approachTime(_ p:P,_ q:P)->Int {
        Int(ceil((abs(p.x-q.x)+abs(p.y-q.y))*12))+26
    }
    // At departure the pair can be on different streets, or halfway
    // across the bridge. Include the actual return trip and visible queues.
    private func timeToBridge(_ a:Person,_ end:P)->Int {
        var start=a.p
        let scale=sqrt(resident(a)?.stature(familyTime) ?? 1)
        var bridge:Float=0,turns=0
        if let sign=a.crossing {
            bridge=max(0,4.72-sign*start.x)
            start=P(4.72*sign,0.51*sign)
            turns+=1
        }
        var walk:Float=0
        if start.x*end.x<0 {
            let entry=P(copysign(Walkway.bankX,start.x),copysign(0.51,end.x))
            walk+=abs(start.x-entry.x)+abs(start.y-entry.y)
            start=P(copysign(4.72,end.x),entry.y)
            bridge+=4.72+Walkway.bankX
            turns+=2
        }
        let crowd=people.count {p in
            p.identity != a.identity && p.trip==nil && p.intent != "夜の休息" &&
            (distance_squared(p.p,a.p)<2.2*2.2 ||
             abs(abs(p.p.x)-4.30)<1.30 && abs(p.p.y)<1.9 && (bridge>0 || p.p.x*end.x>0))
        }
        if abs(Walkway.row(a.p))>0 {turns+=2}
        if bridge>0 && crowd>3 {turns+=3}
        walk+=abs(start.x-end.x)+abs(start.y-end.y)
        let travel=Int(ceil((walk/1.08+bridge/1.36)*10/scale))
        return max(74,travel+26+10*turns+min(96,10*crowd))
    }
    func freeFrom(_ a:Person)->Int {
        switch a.intent {
        case "通勤": return 18
        case "普請","荷運び": return 17
        case "畑仕事": return 16
        default:return 15
        }
    }
    func walkTimes(_ a:Person,_ b:Person,_ site:P)->[Int] {
        let latest=min(18,Int(floor(12+daylight/2-0.35)))
        guard latest>=16 else {return []}
        let day=appointmentTime-appointmentTime%2400
        let start=max(freeFrom(a),freeFrom(b))
        let travel=max(approachTime(a.p,site),approachTime(b.p,site))
        return (16...latest).compactMap { hour in
            let target=day+(hour-8)*100
            return hour>=start && untilAppointment(target)>max(101,travel+54) ? target:nil
        }
    }

    func invitation(ahead:Int=0)->Meeting? {
        guard era>=1,food>24,water>24,hour>=9,hour<15.4,!activeHazard,!rain,council?.complete != false else {return nil}
        let today=appointmentTime/2400
        if memory?.contains(where:{$0.meeting.rendezvous.map{$0/2400==today}==true})==true {return nil}
        if let c=council,let slot=c.meeting.rendezvous,(season==nil ? c.meeting.started:slot)/2400==today {return nil}
        let local=people.filter{available($0) && max($0.thirst,$0.hunger)<0.79}
        var best:Meeting?,rank = -Float.infinity
        for a in local {
            for b in local where a.identity != b.identity && a.p.x*b.p.x>0 && distance(a.p,b.p)<3.9 {
                guard let x=resident(a),let y=resident(b) else {continue}
                let voices=talkVoices(y,x)
                let last=lifeStart==nil ? memory?.last(where:{Set([$0.meeting.helper,$0.meeting.receiver])==Set([x.id,y.id]) && ($0.phase==4 || $0.phase==14 || ($0.phase==6 && $0.meeting.rendezvous != nil))}):nil
                let relatives=x.partner==y.id || x.parents.contains(y.id) || y.parents.contains(x.id)
                let interest:Float=voices?.invitationPreference(family:relatives) ?? (last==nil ? 0:last?.meeting.helper==x.id ? 4:2)
                let score:Float=interest+(relatives ? 1:0)+y.personality.y+presence(a,b,ahead)*2.4
                if rank>=score {continue}
                let site=P(b.p.x>0 ? 4.06:-4.06,1.28)
                let slots=walkTimes(a,b,site)
                guard let appointment=slots.first else {continue}
                let old=lifeStart==nil ? (last.map{$0.meeting.recollection($0.phase,x.id)} ?? "最近の約束なし")+"。":""
                let prior=busyForDelivery(a)
                let text="""
                \(eras[era])\(lifeStart==nil ? "の晴れた日":"の道端")。\(relatives ? "家族":"近所の知人")。\(old)
                今は約\(Int(hour))時。橋のたもとで日没前に落ち合える時刻は\(slots.map(Meeting.label).joined(separator:"、"))。
                招待者 社交性\(Int(100*y.personality.y))。\(freeFrom(b))時から自由。
                返事をする人 社交性\(Int(100*x.personality.y)) 慎重さ\(Int(100*x.personality.z))。
                返事をする人の予定は\(prior ? "先約あり、\(freeFrom(a))時以降なら空く":"夕方は空いている")。
                """
                best=Meeting(started:tick,helper:x.id,receiver:y.id,site:site,text:text,rendezvous:appointment,slots:slots,firstStyle:y.voice,secondStyle:x.voice,voices:voices)
                rank=score
            }
        }
        return best
    }

    mutating func stroll(_ job:inout Agreement,_ target:Int) {
        let m=job.meeting
        let bounded=updatedStreets && m.slots != nil
        func cancel(_ reason:String,_ job:inout Agreement,_ w:inout World) {
            job.phase=6;job.at=w.tick
            job.receipt=bounded ? reason+"　予定を解除":"天候・避難・不在・期限で中止"
            if bounded {
                for k in w.people.indices where w.people[k].identity==m.helper || w.people[k].identity==m.receiver {
                    w.people[k].next=w.tick
                }
            }
        }
        guard let i=people.firstIndex(where:{$0.identity==m.helper}),let j=people.firstIndex(where:{$0.identity==m.receiver}) else {
            cancel("相手が不在",&job,&self);return
        }
        if activeHazard || people[i].flee>=tick || people[j].flee>=tick {cancel("避難を優先",&job,&self);return}
        if people[i].trip != nil || people[j].trip != nil {cancel("遠出で不在",&job,&self);return}
        if rain && tick>=target-74 {cancel("雨のため中止",&job,&self);return}
        if tick>=target+720 || (bounded && job.phase != 13 && tick>=target+45) {
            cancel("集合時刻を過ぎて合流できず",&job,&self);return
        }
        let a=people[i].p,b=people[j].p
        if job.phase==10 {
            if tick-job.at>=job.talkTicks {
                job.phase=job.answer.agree ? 11:15;job.at=tick
                people[i].next=tick;people[j].next=tick
                job.receipt=job.answer.agree ? m.hourLabel+"　橋のたもと":""
            } else {
                people[i].intent=tick-job.at<24 || job.confirming(tick) ? "聞く":"返事"
                people[j].intent=job.confirming(tick) ? "返事":tick-job.at<24 ? "頼む":"聞く"
                people[i].goal=a;people[j].goal=b
                people[i].heading=atan2(b.x-a.x,b.y-a.y);people[j].heading=people[i].heading + .pi
                people[i].next=tick+2;people[j].next=tick+2
            }
            return
        }
        let p=m.meetingPoint
        var walkIn=m.slots==nil ? 74:max(74,max(approachTime(a,p),approachTime(b,p)))
        if socialStart != nil,m.plannedWalk==true,job.phase==11 {
            walkIn=max(timeToBridge(people[i],p),timeToBridge(people[j],p))
        }
        if job.phase==11 && (tick<target-walkIn || (bounded && rain)) {return}
        if job.phase==11 {job.phase=12;job.at=tick}
        let side:Float=p.x>0 ? 1:-1
        if job.phase==12 && m.bridgeArrival==true && !rain {
            if job.greeting==nil {
                job.greeting=BridgeGreeting(people[i],people[j],tick,target)
            } else if let greet=job.greeting,tick<greet.until,greet.interrupted==nil,
                      people[i].pace>0.1 || people[j].pace>0.1 || distance_squared(a,b)>1.25*1.25 {
                job.greeting?.interrupted=tick
            }
        }
        // Someone coming the other way on the narrow bank can be
        // between the two friends. The nearer one must wait off the path.
        let front=a.y>b.y ? a:b,back=a.y>b.y ? b:a
        let passing=socialStart != nil && m.plannedWalk==true && job.phase==12 &&
            front.x*p.x>0 && abs(front.x)<=Walkway.bankMax+0.02 && back.x*p.x>0 && front.y<10.5 &&
            people.contains{other in
                let q=other.p
                return !busyWalking(other) && other.intent != "夜の休息" && q.x*p.x>0 &&
                    abs(q.x)<=Walkway.bankMax+0.02 && q.y<min(front.y,8.70) && q.y>max(1.30,back.y)
            }
        let clearStart=socialStart==nil || m.plannedWalk != true ||
            (!passing && people[i].crossing==nil && people[j].crossing==nil &&
             abs(a.x)<4.37 && abs(b.x)<4.37 && min(a.y,b.y)>1.17 &&
             distance(a,b)<1.24)
        if job.phase==12 && clearStart && tick>=target && distance(a,p)<1.95 && distance(b,p)<1.95 && distance(a,b)<2.1 && (!bounded || (distance(a,b)>=0.50 && distance(a,b)<1.68)) {
            if bounded {job.progress=WalkLog(a,b)}
            job.phase=13;job.at=tick
            job.receipt=(m.slots==nil ? "":m.hourLabel+"の約束　")+"再会　川沿いを二人で散歩"
        }
        if job.phase==13 && bounded && tick>job.at {
            job.progress?.track(a,b)
            if (job.progress?.idle ?? 0)>=30 || tick-job.at>=128 {
                cancel(distance(a,b)>1.72 ? "二人が離れたため中止":"道が混み進めず中止",&job,&self)
                return
            }
        }
        let finished=bounded ? job.progress?.completed==true:tick-job.at>=88 && distance(a,b)<2.6 && min(a.y,b.y)>4.7
        if job.phase==13 && finished {
            job.phase=14;job.at=tick
            for id in [m.helper,m.receiver] {
                if let y=lineage?.members[id].change.y {lineage?.members[id].change.y=min(0.24,y+0.024)}
            }
            let key=String(min(m.helper,m.receiver))+"-"+String(max(m.helper,m.receiver))
            var links=bonds ?? [:]
            links[key,default:0]+=1;bonds=links
            job.receipt=(m.slots==nil ? "":m.hourLabel+"の約束　")+"再会　二人の散歩 "+String(links[key]!)+" 回"

            people[i].next=tick;people[j].next=tick
            return
        }
        let forwardLimit=bounded ? min(a.y,b.y)+0.84:8.43
        let z:Float=job.phase==13 ? min(forwardLimit,min(8.43,p.y+Float(tick-job.at)*(bounded ? 0.101:0.077))):p.y
        // On a single-file path the first arrival should lead. Keep that
        // order once both are moving instead of having them swap places.
        var leader=i
        if m.plannedWalk==true {
            if let step=job.progress {
                if step.startB.y>step.startA.y {leader=j}
            } else if b.x*p.x>0 && abs(b.x)<4.65 && b.y>1.15 &&
                      (a.x*p.x<0 || abs(a.x)>=4.65 || b.y>a.y) {leader=j}
        }
        for k in [i,j] {
            people[k].next=tick+2
            people[k].goal=P(side*(Walkway.bankX+(k==leader ? 0.052:-0.05)),z+(k==leader ? 0.43:-0.43))
            if passing && people[k].p==back {people[k].goal=P(side*5.03,1.23)}
            if socialStart != nil,bounded,job.phase==12,k != leader {
                let first=people[leader].p,last=people[k].p
                // If a passer-by is still between us at the turn, let
                // the first person finish rounding it before following.
                if first.x*last.x>0,first.x*p.x>0,abs(first.x)<=4.12,first.y>0.70,first.y<=1.30,
                   abs(last.x)>4.50,last.y>0.75,last.y<1.32,people.contains(where:{other in
                       let q=other.p
                       return q.x*p.x>0 && q.y>0.76 && q.y<=1.30 && abs(q.x)>4.12 &&
                           abs(q.x)<min(abs(last.x),4.75) && other.intent != "夜の休息" && !busyWalking(other)
                   }) {people[k].goal=P(side*5.53,1.28)}
            }
            if socialStart != nil,bounded,job.phase==13 {
                let front=leader==i ? a:b,back=leader==i ? b:a
                people[k].goal=P(side*Walkway.bankX,k==leader ? min(8.83,back.y+1.36):front.y-0.55)
            }
            people[k].intent=job.phase==13 ? "二人で散歩":"待ち合わせ"
        }
    }
}

extension Meeting {
    func recollection(_ phase:Int,_ listener:Int)->String {
        if phase==6 {return "前の散歩は中止。二人は歩いていない"}
        if phase==14 {return "以前も散歩した（"+hourLabel+"の約束）"}
        return (helper==listener ? "相手が招待者に":"招待者が相手に")+item+"の差し入れをした"
    }
}

extension World {
    // Visiting someone is optional. Do not set out across the river and
    // immediately double back if there isn't time to visit and return.
    func planVisit(_ a:inout Person) {
        guard a.intent=="交流",a.species==0,let id=a.identity,
              let c=council,c.phase==11,c.meeting.plannedWalk==true,
              let time=c.meeting.rendezvous, c.meeting.helper==id || c.meeting.receiver==id,
              a.p.x*c.meeting.site.x>0,a.p.x*a.goal.x<0,
              a.flee<tick,!rain,!activeHazard,a.trip==nil,a.crossing==nil else {return}
        func fits(_ p:P)->Bool {
            approachTime(a.p,p)+approachTime(p,c.meeting.meetingPoint)<untilAppointment(time)
        }
        guard !fits(a.goal) else {return}
        var nearest:Float = .infinity
        var stop:P?
        for p in people where p.identity != nil && p.identity != id && p.trip==nil &&
            p.crossing==nil && p.flee<tick && p.p.x*a.p.x>0 && abs(p.p.x)>5.8 &&
            p.identity != c.meeting.helper && p.identity != c.meeting.receiver {
            let q=p.p-P(copysign(0.84,p.p.x),0)
            let d=distance_squared(a.p,q)
            if d<nearest && fits(q) {
                nearest=d;stop=q
            }
        }
        if let stop {a.goal=stop}
        else {
            a.intent="ひと休み"
            a.goal=P(copysign(max(6,abs(a.p.x)),a.p.x),Walkway.row(a.p)+(a.p.y<Walkway.row(a.p) ? -1.28:1.28))
        }
    }
}
