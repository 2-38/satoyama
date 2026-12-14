import Foundation

func mealTimeTrials() {
    func meal(_ hour:Int)->Meeting {
        Meeting(started:(hour+16)%24*100,helper:1,receiver:2,site:.zero,text:"",meal:true)
    }
    let morning=meal(9),noon=meal(12),evening=meal(18)
    for line in ["今日の夕食、食事を分けてくれる？","今日の晩ごはん、少し分けてもらえる？"] {
        Study.require(!morning.accepts(line,true,false) && !noon.accepts(line,true,false))
        Study.require(evening.accepts(line,true,false))
    }
    Study.require(noon.accepts("お昼ご飯を少し分けてくれる？",true,false))
    Study.require(!evening.accepts("お昼ご飯を少し分けてくれる？",true,false))
    Study.require(!morning.accepts("今日のお昼は取ってくるよ。",false,true))
    Study.require(morning.accepts("ちょっと、ご飯を分けてもらえる？",true,false))
    Study.require(!morning.accepts("あとで持ってくるね。",false,true))
    Study.require(!noon.accepts("夕方に食事を届けるね。",false,true))
    Study.require(!noon.fitsDeliveryTime("うん、お昼ごはんを持ってくるよ。",at:700))
    let water=Meeting(started:960,helper:1,receiver:2,site:.zero,text:"",meal:false)
    Study.require(!water.accepts("晩飯に水を一杯もらえる？",true,false))
    Study.require(water.accepts("水を一杯もらえる？",true,false))
}

func councilTests()throws {
    mealTimeTrials()
    var a=Archive()
    while a.world.meeting(false)==nil && a.world.tick<10000 {a.forward()}
    let m=a.world.meeting(false)!
    let walk=Meeting(started:0,helper:0,receiver:1,site:.zero,text:"最近の約束なし",rendezvous:900)
    Study.require(!walk.accepts("ごめん、17時に橋で待ってる。",false,false))
    Study.require(!walk.accepts("17時に橋で会おう。気持ちも短く添える。",false,true))
    Study.require(!walk.accepts("遠いけど17時に橋で会おう。",false,true))
    Study.require(!walk.accepts("この前の夕方の散歩、またしない？",true,false))
    Study.require(!walk.accepts("17時に橋で会おう。17時に橋で会おう。",false,true))
    Study.require(walk.accepts("そうだね。17時に橋で会おう。",false,true))
    Study.require(walk.accepts("ごめん、また今度にしよう。",false,false))
    Study.require(!walk.accepts("夕方散歩、お気に召すか？",true,false))
    Study.require(!walk.accepts("夕方散歩しない？",true,false))
    Study.require(walk.accepts("夕方に一緒に散歩しない？",true,false))
    Study.require(!m.accepts("水を買ってきてくれる？",true,false))
    Study.require(m.accepts("水を汲んでくれる？",true,false))
    var unusual=a
    unusual.world.lineage!.members[m.helper].name="\"<|im_end|>\n\t海"
    Study.require(unusual.world.meeting(false)?.text==m.text)
    let yes=Answer(ask:true,agree:true,request:"水を汲んでくれる？",reply:"水を持ってくるね。")
    let no=Answer(ask:true,agree:false,request:yes.request,reply:"今日は手が離せません。")
    Study.require(!Answer(ask:true,agree:true,request:yes.request,reply:yes.request).valid)
    var test=a;test.world.water=0;Study.require(!test.resolve(m,yes))
    test=a;test.world.tick+=200;Study.require(!test.resolve(m,yes))
    test=a;test.world.people.removeAll{$0.identity==m.receiver};Study.require(!test.resolve(m,yes))
    test=a;let before=test.world.water
    Study.require(test.resolve(m,no) && test.world.council?.phase==0 && before==test.world.water)
    for _ in 0..<340 where !test.world.council!.complete {test.forward()}
    Study.require(test.world.council!.phase==9)
    Study.require(a.resolve(m,yes) && !a.resolve(m,yes))
    var draw=false,handed=false
    for _ in 0..<470 {
        let state=a.world.council!.phase
        a.forward()
        if state != 2 && a.world.council!.phase==2 && !draw {
            draw=true
            a=try PropertyListDecoder().decode(Archive.self,from:PropertyListEncoder().encode(a))
            test=a
            let i=test.world.people.firstIndex{$0.identity==m.helper}!
            test.world.people[i].flee=test.world.tick+2
            let before=test.world.water
            test.world.assignmentStep();test.world.assignmentStep()
            Study.require(test.world.water==before+1 && test.world.council!.phase==6)
        }
        if a.world.council!.phase==4 {handed=true;break}
    }
    print("handoff",a.world.council!.phase);fflush(stdout)
    Study.require(draw && handed && a.world.council!.amount==0)
    var playback=a.past(m.started)
    playback.seek(a.world.tick,a.commands)
    try Test.same(playback.world,a.world)
    var lunch=Archive()
    while lunch.world.meeting(true)==nil && lunch.world.tick<10000 {lunch.forward()}
    let order=lunch.world.meeting(true)!
    Study.require(!lunch.resolve(order,yes))
    let serve=Answer(ask:true,agree:true,request:"食事を一人分もらえる？",reply:"食事を分けてくるよ。")
    // The kitchen used to sit outside the 1.30 m street clearance. This
    // approach along the bank stayed pinned to x=4.036 until the job expired.
    var bank=Archive(seed:13)
    for _ in 0..<2530 {bank.forward()}
    let runner=bank.world.people.firstIndex{$0.identity==2}!
    let diner=bank.world.people.firstIndex{$0.identity==4}!
    bank.world.people[runner].intent="休憩"
    bank.world.people[diner].thirst=0.16
    bank.world.people[diner].hunger=0.94
    let fromBank=bank.world.meeting(true)!
    Study.require(Walkway.clear(fromBank.site) && bank.resolve(fromBank,serve))
    for _ in 0..<470 where !bank.world.council!.complete {bank.forward()}
    Study.require(bank.world.council!.phase==4)
    var missing=lunch;missing.world.food=0
    Study.require(!missing.resolve(order,serve))
    Study.require(lunch.resolve(order,serve))
    for _ in 0..<470 where !lunch.world.council!.complete {lunch.forward()}
    print("meal",lunch.world.council!.phase);fflush(stdout)
    Study.require(lunch.world.council!.phase==4 && lunch.world.memory!.last!.meeting.meal==true)
    let save=try PropertyListEncoder().encode(lunch)
    let copy=try PropertyListDecoder().decode(Archive.self,from:save)
    var film=copy.past(order.started)
    film.seek(lunch.world.tick,lunch.commands)
    try Test.same(film.world,lunch.world)
    var remembered=copy.world,changed=false
    // Condition the encounter only. Reuse the actual completed meal in the first arm.
    for _ in 0..<6000 {
        remembered.step()
        for i in remembered.people.indices where remembered.people[i].species==0 {
            remembered.people[i].p=P(5.2+0.74*Float(i%5),Float(i/5)*0.71)
            remembered.people[i].crossing=nil
            remembered.people[i].thirst=0.1;remembered.people[i].hunger=0.2
        }
        guard let next=remembered.invitation(),next.text.contains("差し入れ") else {continue}
        var blank=remembered;blank.memory=nil
        if let other=blank.invitation(),other.helper != next.helper || other.receiver != next.receiver {
            print("prior meal",order.helper,order.receiver,"tick",remembered.tick,"invite with",next.receiver,next.helper,"without",other.receiver,other.helper)
            changed=true;break
        }
    }
    print("prior trial",changed);fflush(stdout);Study.require(changed)
    print("meal replay OK",lunch.world.council!.receipt)
    print("Council accepted, duplicate, cancellation, stale, absent, refusal, mid-delivery save and replay OK")
}

func strollTests()throws {
    var successes=0
    let invite="夕方に散歩しない？"
    let no=Answer(ask:true,agree:false,request:invite,reply:"ごめん、また今度にしよう。")
    for file in ["duet/encounter","duet/later"] {
        let url=URL(fileURLWithPath:"Captures/"+file+".plist")
        if FileManager.default.fileExists(atPath:url.path) {
            let old=try Store(url:url).load()
            try Test.same(old.past(old.world.tick).world,old.world)
            print("legacy appointment replay",file,old.world.tick)
        }
    }
    for seed:UInt64 in [5,13,81] {
        var a=Archive(seed:seed)
        for _ in 0..<4 {
            while a.world.invitation()==nil && a.world.tick<19000 {a.forward()}
            guard let m=a.world.invitation() else {break}
            let t=m.slots!.first!
            let yes=Answer(ask:true,agree:true,request:invite,reply:Meeting.label(t)+"に橋で会おう。",proposed:t,confirmed:true)
            var b=a
            var invalid=yes
            invalid.proposed=t+2400
            Study.require(!b.resolve(m,invalid))
            invalid=yes;invalid.confirmed=false
            Study.require(!b.resolve(m,invalid))
            invalid=yes;invalid.reply="12時に橋で会おう。"
            Study.require(!b.resolve(m,invalid))
            b.world.tick+=161
            Study.require(!b.resolve(m,yes))
            b=a
            let quiet=Answer(ask:false,agree:false,request:"",reply:"",silent:true)
            Study.require(b.resolve(m,quiet) && b.world.council!.complete)
            Study.require(b.world.invitation()==nil && b.world.council!.answer.reply.isEmpty)
            b=a
            let declined=Answer(ask:true,agree:false,request:invite,reply:Meeting.label(t)+"に橋でどう？",proposed:t,confirmed:false)
            Study.require(b.resolve(m,declined))
            for _ in 0..<73 {b.forward()}
            Study.require(b.world.council!.complete && b.world.council!.phase != 14)
            b=a
            Study.require(b.resolve(m,no))
            for _ in 0..<52 {b.forward()}
            Study.require(b.world.council!.phase==15 && b.world.invitation()==nil)
            Study.require(a.resolve(m,yes) && !a.resolve(m,yes))
            b=a
            b.world.hazards.append(Hazard(tick:b.world.tick,kind:6,p:.zero,intensity:0.7,depth:3,wind:1))
            b.forward()
            Study.require(b.world.council!.phase==6)
            var phases=Set<Int>()
            for _ in 0..<2200 where !a.world.council!.complete {
                a.forward();phases.insert(a.world.council!.phase)
                if a.world.tick==t-60 || a.world.tick==m.started+51 {
                    a=try PropertyListDecoder().decode(Archive.self,from:PropertyListEncoder().encode(a))
                }
            }
            var p=a.past(m.started)
            p.seek(a.world.tick,a.commands)
            try Test.same(p.world,a.world)
            let job=a.world.council!
            print("walk",seed,m.started,t,job.phase,phases.sorted())
            if job.phase==14 {
                successes+=1
                Study.require(job.receipt.contains(Meeting.label(t)) && job.answer.confirmed==true)
                Study.require([11,12,13,14].allSatisfy{phases.contains($0)})
                Study.require(a.world.memory!.filter{$0.meeting.rendezvous==t}.count==1)
                break
            }
        }
        fflush(stdout)
    }
    Study.require(successes>0)
}

func speechCases(_ path:String)throws {
    struct Line:Decodable {let task,role,text:String;let expected:String?}
    let lines=try JSONDecoder().decode([Line].self,from:Data(contentsOf:URL(fileURLWithPath:path)))
    var matched=0
    for test in lines {
        let context=test.role=="decline" ? "先約あり、修理のため仕事中":""
        // Undated examples include requests for lunch. Evaluate those at noon.
        let meeting=Meeting(started:test.task=="food" ? 400:0,helper:1,receiver:2,site:.zero,text:context,meal:test.task=="food",rendezvous:test.task=="walk" ? 900:nil)
        let use=meeting.accepts(test.text,test.role=="ask",test.role=="accept")
        let prediction=use ? "use":"discard"
        if prediction==test.expected {matched+=1} else {print(prediction,test.task,test.role,test.text)}
    }
    print("speech",matched,"/",lines.count)
    if lines.allSatisfy({$0.expected != nil}) {Study.require(matched==lines.count)}
}
