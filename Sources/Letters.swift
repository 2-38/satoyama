import Foundation

// A letter has a particular sender, addressee and occasion. Never store
// generated dialogue or arbitrary strings. Each side remembers only the steps
// in which they took part. A pending delivery belongs to the sender alone.
struct VillageNote:Codable,Equatable {
    enum Topic:Int,Codable {
        case child, home, pet, move, goal
        var description:String {
            switch self {
            case .child:return "子どもが生まれた"
            case .home:return "家に戻れた"
            case .pet:return "家に新しい動物を迎えた"
            case .move:return "引っ越した"
            case .goal:return "目標を達成した"
            }
        }
    }
    let topic:Topic
    let goal:LifeGoal?
    let source,sourceDay:Int
    let sent,day:Int

    // Fixed, bounded lines on a handset. These are readings of one
    // recorded event, with no invented date, address or appointment.
    var message:[String] {
        switch topic {
        case .child:return ["子どもが生まれたよ。","知らせたくて。"]
        case .home:return ["家が直ったよ。","やっと戻れた。"]
        case .pet:return ["うちに新しく","動物を迎えたよ。"]
        case .move:return ["引っ越したよ。","また顔を見せてね。"]
        case .goal:
            switch goal {
            case .craft:return ["家づくり、ひとつ","目標を達成したよ。"]
            case .fields:return ["畑で手をかけてきた","甲斐があったよ。"]
            case .family:return ["家族と過ごす時間、","作れるようになった。"]
            case .friends:return ["気が合う仲間が","できたよ。"]
            case .water:return ["水場の世話、","続けてこられたよ。"]
            case .learn:return ["村のこと、前より","少し分かってきたよ。"]
            case nil:return []
            }
        }
    }
    var reply:[String] {
        switch topic {
        case .child:return ["おめでとう。","会えるのが楽しみ。"]
        case .home:return ["戻れたんだね。","ほっとしたよ。"]
        case .pet:return ["どんな子かな。","会ってみたいな。"]
        case .move:return ["荷ほどきは済んだ？","また話そう。"]
        case .goal:
            switch goal {
            case .family,.friends:return ["それはよかった。","こっちも嬉しいよ。"]
            case .learn:return ["今度、覚えたことを","聞かせてね。"]
            default:return ["こつこつ続けたね。","おめでとう。"]
            }
        }
    }

    var subject:String {
        if let goal {return "「"+goal.label+"」を達成した"}
        return topic.description
    }

    init?(_ event:LifeMemory,_ life:ResidentLife,at tick:Int,day:Int) {
        switch event.kind {
        case .childBorn:topic = .child
        case .rebuilt:
            guard let lost=life.memories.last(where:{$0.kind == .lostHome && $0.tick<event.tick}),
                  lost.lot==event.lot,
                  !life.memories.contains(where:{$0.kind == .rebuilt && $0.tick>lost.tick && $0.tick<event.tick})
            else {return nil}
            topic = .home
        case .welcomedPet,.adopted:topic = .pet
        case .moved:topic = .move
        case .achieved:topic = .goal
        default:return nil
        }
        goal=event.goal
        source=event.tick;sourceDay=event.day
        sent=tick;self.day=day
    }

    func valid(_ start:Int,_ now:Int,_ date:Int)->Bool {
        (topic == .goal)==(goal != nil) && source>=start && source<sent && sent<=now &&
        sourceDay>Horizons.Chapter.phone.rawValue && sourceDay<=day && day<=date &&
        day-sourceDay<=6 && date-day<=7
    }
}

extension LifeMemory {
    var phoneLine:String {
        guard let note else {return ""}
        let lines=kind == .readReply || kind == .sentReply ? note.reply:note.message
        return "「"+lines.joined()+"」"
    }
}

extension LifeEvent {
    var correspondence:Bool {
        self == .sentNews || self == .readNews || self == .sentReply || self == .readReply
    }
}

struct PendingNote:Codable,Equatable {
    let to:Int,note:VillageNote
    var next:LifeEvent = .readNews
    var last:Int

    func matches(_ writer:Int,_ sent:[LifeMemory],_ received:[LifeMemory])->Bool {
        let outgoing=sent.filter{$0.note==note}
        let incoming=received.filter{$0.note==note}
        guard outgoing.count==1,let post=outgoing.first,post.kind == .sentNews,
              post.tick==note.sent,post.other==to,incoming.allSatisfy({$0.other==writer}) else {return false}
        switch next {
        case .readNews:return incoming.isEmpty && last==note.sent
        case .sentReply:return incoming.count==1 && incoming[0].kind == .readNews && incoming[0].tick==last
        case .readReply:
            return incoming.count==2 && incoming[0].kind == .readNews && incoming[1].kind == .sentReply &&
                incoming[0].tick<last && incoming[1].tick==last
        default:return false
        }
    }
}

extension World {
    // Sample on a village pulse, after settling by the sleeping mat and
    // before bed. Use exactly the device, clock and age gate of the pose.
    func usesPhone(_ p:Person,_ m:Resident,_ s:Season)->Bool {
        guard let entry=p.passage,entry.inside,!entry.leaving,entry.lot==m.home,
              m.age(familyTime)>=Horizons.phoneAge,
              entry.indoorsSince.map({s.elapsed-$0>=1200}) ?? true,
              horizons.indoorActivity(p,at:s.elapsed,goal:m.life?.goal) == .smartphone,
              let (hours,minute)=night(m),minute<hours.bed,
              let local=localTenths,(hours.bed-minute)*600-local%600>20 else {return false}
        return true
    }

    // A bond or close family tie must precede the first message. A phone
    // never creates a shared day, a new acquaintance or a marriage opportunity.
    func addressNote(_ writer:Resident,_ ids:[Int],_ members:[Resident],_ busy:Set<Int>)->Int? {
        guard let life=writer.life else {return nil}
        var choice:Int?,best = -1
        for id in ids where id != writer.id && !busy.contains(id) {
            let r=members[id]
            guard r.household != writer.household,r.home != writer.home,builtDoor(r.home),
                  r.age(familyTime)>=Horizons.phoneAge,let other=r.life,other.continuity != nil else {continue}
            let trust=min(life.trust(id),other.trust(writer.id))
            guard trust>=0 else {continue}
            let family=writer.familyOf(id)
            guard family || (life.acquainted(with:id,on:day) && other.acquainted(with:writer.id,on:day)) else {continue}
            if let last=other.memories.last(where:{$0.note != nil}),day-last.day<7 {continue}
            let score=(family ? 50:0)+trust
            if score>best {best=score;choice=id}
        }
        return choice
    }

    mutating func exchangeNews() {
        guard let start=socialStart,tick>start,let s=season,s.changedPulse,horizons.smartphone,
              let members=lineage?.members else {return}
        var using=Set<Int>(),busy=Set<Int>(),ids=[Int]()
        let canRead = !activeHazard && horizons.activityWeight(at:s.elapsed)>0.96
        for p in people {
            guard let id=p.identity else {continue}
            ids.append(id)
            let m=members[id]
            if canRead && usesPhone(p,m,s) {using.insert(id)}
            if let pending=m.life?.continuity?.outgoing {
                busy.insert(id);busy.insert(pending.to)
            }
        }
        guard !using.isEmpty || !busy.isEmpty else {return}
        let today=day,now=tick
        // At most one action per person and pulse, even when both have a
        // phone out. No one has to answer before sleep. Unanswered mail
        // expires without recording a rejection or an imagined reply.
        for id in ids {
            guard var pending=members[id].life?.continuity?.outgoing else {continue}
            let to=pending.to,note=pending.note
            if day-note.day>7 || !members[to].alive {
                lineage?.members[id].life?.continuity?.outgoing=nil
                continue
            }
            let back=pending.next == .readReply
            let actor=back ? id:to,other=back ? to:id
            guard using.contains(actor),tick>pending.last else {continue}
            lineage?.members[actor].life?.remember(pending.next,now,today,other:other,note:note)
            pending.last=tick
            pending.next=pending.next == .readNews ? .sentReply:.readReply
            lineage?.members[id].life?.continuity?.outgoing=back ? nil:pending
        }
        for id in ids where using.contains(id) && !busy.contains(id) {
            let m=members[id]
            guard let life=m.life,let since=life.continuity?.tick,life.lostAddress==nil else {continue}
            if let last=life.memories.last(where:{$0.note != nil}),today-last.day<14 {continue}
            var new:VillageNote?
            for event in life.memories.reversed() {
                if today-event.day>6 || event.tick<since || event.day<=Horizons.Chapter.phone.rawValue {break}
                if event.tick<now,let note=VillageNote(event,life,at:now,day:today) {new=note;break}
            }
            guard let note=new,let to=addressNote(m,ids,members,busy) else {continue}
            busy.insert(id);busy.insert(to)
            lineage?.members[id].life?.remember(.sentNews,now,today,other:to,note:note)
            lineage?.members[id].life?.continuity?.outgoing=PendingNote(to:to,note:note,last:now)
        }
    }
}
