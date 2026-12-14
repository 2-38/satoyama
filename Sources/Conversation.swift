import Foundation

// Reconstruct only the words shown by this time in the recording.
// A resident can decide to stay quiet. A disaster during the first
// speaker's turn can stop the exchange before the other resident replies.
struct Conversation {
    struct Line {
        let id:Int
        let name,text:String
        let generated:Bool?
        var origin:String {
            if let generated { return generated ? "model" : "game" }
            return "unknown"
        }
    }
    let subject:String
    let requester,responder:Int
    let title,status,detail:String
    let start:Int?
    let phase:Int
    let lines:[Line]
    let active:Int?
    let silent:Bool
    let tracked:Bool
    let engine:String?
    let day:Int
    let startClock:String
    let endClock:String?
    let finished:Int?
    static func clock(_ tick:Int)->String {
        String(format:"%02d:%02d",(tick/100+8)%24,tick%100*60/100)
    }

    init?(_ world:World,_ commands:[Event]) {
        guard let c=world.council,let people=world.lineage?.members else { return nil }
        let m=c.meeting
        guard people.indices.contains(m.receiver),people.indices.contains(m.helper) else {return nil}
        let asker=people[m.receiver],listener=people[m.helper]
        let event=commands.last { e in
            guard e.kind==10,e.tick<=world.tick,let prior=e.agreement else {return false}
            return prior.meeting.started==m.started && prior.meeting.receiver==m.receiver &&
                prior.meeting.helper==m.helper && prior.meeting.item==m.item
        }
        start=event?.tick
        subject=m.rendezvous != nil ? "walk":(m.meal==true ? "meal":"water")
        requester=m.receiver;responder=m.helper
        phase=c.phase
        finished=c.complete ? c.at:nil
        let timeline=SeasonTimeline(world,commands)
        let firstTick=start ?? m.started
        day=timeline?.day(firstTick) ?? ((firstTick+800)/2400+1)
        startClock=timeline?.clock(firstTick) ?? Self.clock(firstTick)
        if let at=finished {
            let endDay=timeline?.day(at) ?? ((at+800)/2400+1)
            let prefix=endDay==day ? "":String(endDay)+"日目 "
            endClock=prefix+(timeline?.clock(at) ?? Self.clock(at))
        } else {endClock=nil}
        engine=c.answer.engine
        silent=c.answer.silent==true
        title=m.rendezvous != nil ? "散歩の誘い":m.item+"のお願い"
        if silent {
            lines=[]
            status="見送り"
            detail=asker.name
            active=nil
            tracked=false
            return
        }
        let speaking=c.phase==0 || c.phase==10
        let elapsed:Int
        if speaking {
            elapsed=world.tick-c.at
        } else if c.phase==6 {
            elapsed=max(0,c.at-(start ?? c.at)-1)
        } else {
            elapsed=c.talkTicks
        }
        var visible=[Line(id:m.receiver,name:asker.name,text:c.answer.request,generated:c.answer.firstGenerated)]
        if elapsed>=24 {
            visible.append(Line(id:m.helper,name:listener.name,text:c.answer.reply,generated:c.answer.replyGenerated))
        }
        if elapsed>=48,let line=c.finalLine {
            visible.append(Line(id:m.receiver,name:asker.name,text:line,generated:false))
        }
        lines=visible
        active=speaking ? visible.count-1:nil
        tracked=(!c.complete || world.tick-c.at<=24) &&
            world.people.contains(where:{$0.identity==m.receiver}) && world.people.contains(where:{$0.identity==m.helper})
        status=speaking ? "会話中":c.description
        detail=speaking ? "":c.receipt
    }
}
