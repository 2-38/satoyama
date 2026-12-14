import Foundation
import simd

// The same pair chose the same time in multiple on-device recordings. A few
// ticks' difference in their answer used to send one walker over the bridge
// and straight back into a queue. Reapply the recorded decision without AI.
func returnTripTests() throws {
    let url=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer {try? FileManager.default.removeItem(at:url)}
    for (start,reply) in [(2545,2562),(2545,2563),(2549,2566)] {
        var a=Archive(seed:13)
        while a.world.tick<start {a.forward()}
        guard var m=a.world.invitation(ahead:18) else {Study.fail("invitation")}
        Study.require(m.receiver==4 && m.helper==2 && m.slots?.contains(3400)==true)
        while a.world.tick<reply {a.forward()}
        let response=Answer(ask:true,agree:true,request:"夕方、一緒に散歩しない？",
            reply:"うん、いいよ。じゃあ、18時に橋で会おうね。",proposed:3400,confirmed:true)
        var recorded=a
        m.rendezvous=3400
        let oldJob=Agreement(meeting:m,answer:response,phase:10,at:reply)
        let decision=Event(tick:reply,kind:10,p:m.site,agreement:oldJob)
        recorded.world.act(decision)
        recorded.commands.append(decision)
        var previous=a
        var oldPlan=oldJob.meeting
        oldPlan.plannedWalk=true
        let previousJob=Agreement(meeting:oldPlan,answer:response,phase:10,at:reply)
        let previousEvent=Event(tick:reply,kind:10,p:m.site,agreement:previousJob)
        previous.dynamics=5
        previous.commands.append(previousEvent)
        previous.world.act(previousEvent)
        Study.require(a.resolve(m,response) && a.dynamics==6)
        var yielded=false
        var arrived=0
        var closest:Float=5, speed:Float=0
        let ids=[m.receiver,m.helper]
        for tick in reply+1...3452 {
            let before=a.world
            a.forward();recorded.forward();previous.forward()
            let w=a.world
            guard let job=w.council else {Study.fail("decision")}
            if tick==3135 {
                // Needs and an evacuation still take priority over a social visit.
                guard let resident=w.people.first(where:{$0.identity==m.helper}) else {Study.fail()}
                for intent in ["水飲み","ごはん","雨宿り","避難"] {
                    var visitor=resident
                    visitor.intent=intent
                    let goal=P(-10,0)
                    visitor.goal=goal
                    w.planVisit(&visitor)
                    Study.require(visitor.goal==goal)
                }
            }
            if reply==2562 && tick==3330 {
                let pet=w.people.first(where:{$0.actorKey=="pet:5"})!
                yielded=pet.intent=="道を譲る" && pet.goal.y<pet.p.y
            }
            if reply==2562 && tick==3364 {
                guard let turn=job.greeting else {Study.fail("missing greeting")}
                Study.require(turn.began==3342 && turn.until==3398 && turn.interrupted==nil)
                Study.require(abs(turn.helper)>2.9 && abs(turn.receiver)<0.6 && job.phase==12)
                Study.require(previous.world.council?.greeting==nil)
                var pass=w
                let i=pass.people.firstIndex{$0.identity==m.helper}!
                pass.people[i].pace=1
                pass.step()
                Study.require(pass.council?.greeting?.interrupted==pass.tick)
                var wet=w
                wet.rain=true
                wet.step()
                Study.require(wet.council?.phase==6 && wet.council?.progress==nil)
            }
            if tick==3210 || tick==3330 || tick==3364 || tick==3412 {
                let store=Store(url:url.appendingPathComponent("\(start)-\(reply)-\(tick)"))
                try store.save(&a)
                a=try store.load()
                Study.require(a.dynamics==6 && a.world.council?.meeting.bridgeArrival==true)
                try Test.same(a.world,w)
            }
            if job.phase==13 && arrived==0 {arrived=tick}
            if job.phase==12 || job.phase==13 {
                for id in ids {
                    let p=w.people.first(where:{$0.identity==id})!
                    let old=before.people.first(where:{$0.identity==id})!
                    Study.require(Walkway.clear(p.p) && p.crossing==nil)
                    speed=max(speed,distance(p.p,old.p))
                    for r in w.people where r.identity != id {
                        closest=min(closest,distance(r.p,p.p))
                    }
                }
            }
        }
        Study.require(recorded.dynamics==4 && recorded.world.council?.meeting.plannedWalk==nil)
        if reply != 2562 {
            Study.require(recorded.world.council?.phase==(reply==2563 ? 6:14))
            Study.require(recorded.world.council?.at==(reply==2563 ? 3445:3446))
        }
        let store=Store(url:url.appendingPathComponent("previous-\(reply)"))
        try store.save(&previous)
        previous=try store.load()
        Study.require(previous.dynamics==5 && previous.world.council?.meeting.bridgeArrival==nil)
        Study.require(previous.world.council?.phase==(reply==2562 ? 6:14))
        if reply==2562 {
            Study.require(yielded && previous.world.council?.at==3445)
            Study.require(previous.world.council?.receipt.hasPrefix("集合時刻")==true)
        }
        let job=a.world.council!
        print("return",reply,"met",arrived,"finish",job.at,"phase",job.phase,"advance",job.progress?.together ?? 0,"gap",closest,"step",speed)
        Study.require(arrived==3400 && job.phase==14 && job.progress?.completed==true)
        Study.require(closest>0.45 && speed<0.18)
        for var copy in [a,recorded,previous] {
            copy.snapshots=[]
            try Test.same(copy.world,copy.past(copy.world.tick).world)
        }
    }
}

// Both choices of route start with the same available invitation. Try
// each legal appointment time in a separate copy; do not ask the model or
// treat adjacent hours from one village as independent observations.
private struct WalkCounts {
    var proposals=0,finished=0,missed=0,stalled=0,weather=0,emergency=0
    var positions=0,tight=0,large=0
    var worst:Float=0
    var car=0,unsafe=0

    mutating func trial(_ source:World,_ decision:Agreement) {
        var w=source
        w.council=decision
        proposals+=1
        let m=decision.meeting
        guard let target=m.rendezvous else {Study.fail()}
        while w.tick<target+190,w.council?.complete==false {
            let prev=w
            w.step()
            guard let j=w.council else {Study.fail()}
            if j.phase==12 || j.phase==13 || (j.complete && (prev.council?.phase==12 || prev.council?.phase==13)) {
                for p in w.people where p.identity==m.helper || p.identity==m.receiver {
                    guard p.trip==nil,let old=prev.people.first(where:{$0.identity==p.identity}) else {continue}
                    positions+=1
                    let step=distance(p.p,old.p)
                    worst=max(worst,step)
                    if step>0.21 {large+=1}
                    if w.people.contains(where:{$0.identity != p.identity && $0.trip==nil && distance_squared($0.p,p.p)<0.45*0.45}) {tight+=1}
                    if p.crossing==nil && !Walkway.clear(p.p) {unsafe+=1}
                    if w.city {
                        let index=2*Int(round(p.p.y/10)+3)+(p.p.x<0 ? 0:1)
                        let d=abs(p.p-Car(index,w.seconds).p)
                        if d.x<1.72 && d.y<1.14 {car+=1}
                    }
                }
            }
        }
        guard let j=w.council,j.complete else {Study.fail("unresolved")}
        if j.phase==14 {Study.require(j.progress?.completed==true);finished+=1}
        else if j.receipt.hasPrefix("雨") {weather+=1}
        else if j.receipt.hasPrefix("避難") {emergency+=1}
        else if j.receipt.hasPrefix("集合時刻") {missed+=1}
        else {stalled+=1}
    }
    func report(_ name:String) {
        print(name,"trials",proposals,"walked",finished,"missed",missed,"blocked",stalled,"rain",weather,"emergency",emergency,
              "positions",positions,"under45cm",tight,"stepsOver21cm",large,"maxStep",worst,"outside",unsafe,"car",car)
    }
}
func compareWalks(_ first:Int,_ count:Int,fromPrevious:Bool=false) {
    Study.require(first>0 && count>0 && first<=Int.max-count, "invalid seed range")
    var old=WalkCounts(),new=WalkCounts()
    for seed in first..<(first+count) {
        var w=World(seed:UInt64(seed)),last = -1
        while w.tick<7200 {
            w.step()
            let day=w.tick/2400
            guard day != last,w.tick%6==0,let m=w.invitation(ahead:18),let slots=m.slots,!slots.isEmpty else {continue}
            last=day
            for t in slots {
                var copy=m
                copy.rendezvous=t
                let yes=Answer(ask:true,agree:true,request:"夕方、散歩しようよ。",reply:Meeting.label(t)+"に橋で会おう。",proposed:t,confirmed:true)
                if fromPrevious {copy.plannedWalk=true}
                old.trial(w,Agreement(meeting:copy,answer:yes,phase:10,at:w.tick))
                copy.plannedWalk=true
                copy.bridgeArrival=true
                new.trial(w,Agreement(meeting:copy,answer:yes,phase:10,at:w.tick))
            }
        }
    }
    old.report(fromPrevious ? "build94":"legacy")
    new.report("current")
}

// Move only the acceptance time. The three recordings above cover real
// decisions; this is a sensitivity check on one village, not 46 players.
func compareArrivalTimes() {
    var source=World(seed:13)
    while source.tick<2545 {source.step()}
    var m=source.invitation(ahead:18)!
    m.rendezvous=3400
    m.plannedWalk=true
    let yes=Answer(ask:true,agree:true,request:"夕方、一緒に散歩しない？",
        reply:"うん、いいよ。じゃあ18時に橋でね。",proposed:3400,confirmed:true)
    var old=WalkCounts(),current=WalkCounts()
    for t in 2555...2600 {
        while source.tick<t {source.step()}
        guard source.permits(m) else {continue}
        old.trial(source,Agreement(meeting:m,answer:yes,phase:10,at:t))
        var next=m
        next.bridgeArrival=true
        current.trial(source,Agreement(meeting:next,answer:yes,phase:10,at:t))
    }
    old.report("build94")
    current.report("current")
    Study.require(current.proposals==46 && current.finished>=old.finished)
    Study.require(current.tight<=old.tight && current.large==0 && current.unsafe==0 && current.car==0)
}
