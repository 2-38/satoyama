import Foundation

// Counterfactuals on copies of one ordinary encounter. Change the need and the
// helper's schedule, never the answer. Nothing is written to the user's slot.
func choiceStudy()throws {
    var source=Archive(seed:13)
    while source.world.tick<2530 {source.forward()}
    guard let original=source.world.invitation(),
          let x=source.world.people.firstIndex(where:{$0.identity==original.helper}),
          let y=source.world.people.firstIndex(where:{$0.identity==original.receiver}) else {
        print("no matching invitation");return
    }
    var adopted=0,total=0,silent=0
    for need in ["散歩","水","食事"] {
        for busy in [false,true] {
            var a=source
            a.world.people[x].intent=busy ? "普請":"休憩"
            if need != "散歩" {
                a.world.people[y].thirst=need=="水" ? 0.94:0.16
                a.world.people[y].hunger=need=="食事" ? 0.94:0.16
            }
            a.snapshots=[Snapshot(world:a.world,count:a.commands.count)]
            guard let m=need=="散歩" ? a.world.invitation():a.world.meeting(need=="食事"),
                  m.receiver==original.receiver,m.helper==original.helper else {
                print("different candidate",need,busy);continue
            }
            print("controlled",m.started,m.receiver,m.helper,need,busy)
            let sem=DispatchSemaphore(value:0)
            var answer:Answer?
            let task=LocalTalk.shared.request(m){ response,seconds in
                print("latency",seconds)
                answer=response;sem.signal()
            }
            guard sem.wait(timeout:.now()+35) == .success else {task.cancel();continue}
            guard let response=answer,a.resolve(m,response) else {print("not applied");continue}
            print("decision",response.ask,response.agree,response.request,response.firstGenerated==true,response.reply,response.replyGenerated==true)
            if response.silent==true {silent+=1}
            else {
                adopted+=response.fullLines ?? 0;total+=2
                if let line=a.world.council?.finalLine {total+=1;print("confirmation",line)}
            }
            var sawDecline=false
            for _ in 0..<1600 where a.world.council?.complete != true {
                a.forward()
                if a.world.council?.phase==7 && !sawDecline {
                    print("declined, held",Study.value(a.world.council).amount)
                    Study.require(Study.value(a.world.council).amount==0)
                    sawDecline=true
                }
            }
            let reopened=try PropertyListDecoder().decode(Archive.self,from:PropertyListEncoder().encode(a))
            let enc=JSONEncoder();enc.outputFormatting = .sortedKeys
            let originalState=try enc.encode(a.world)
            let restored=try enc.encode(reopened.past(a.world.tick).world)
            Study.require(originalState==restored)
            if let result=a.world.council {print("result",result.description,result.receipt,"replay",originalState==restored)}
            fflush(stdout)
        }
    }
    print("adopted",adopted,"supplement",total-adopted,"silent decisions",silent)
}

// Inject only yesterday's memory and the casting of today's invitation.
// No resource or inventory command and no manufactured current decision.
func recallStudy()throws {
    var base=Archive(seed:13)
    while base.world.tick<2530 {base.forward()}
    let pair=Study.value(base.world.invitation(),"missing invitation")
    for scenario in ["received","delivered","cancelled"] {
        let cancelled=scenario=="cancelled",reverse=scenario=="delivered"
        let last=Meeting(started:50,helper:reverse ? pair.receiver:pair.helper,receiver:reverse ? pair.helper:pair.receiver,site:pair.site,text:"",meal:false,rendezvous:cancelled ? 900:nil)
        let past=Agreement(meeting:last,answer:Answer(ask:true,agree:true,request:"",reply:""),phase:cancelled ? 6:4,at:1000)
        var sample=base
        sample.world.memory=[past]
        let recall=last.recollection(past.phase,pair.helper)
        let today=Meeting(started:pair.started,helper:pair.helper,receiver:pair.receiver,site:pair.site,text:pair.text.replacingOccurrences(of:"最近の約束なし",with:recall),rendezvous:pair.rendezvous,slots:pair.slots,firstStyle:pair.firstStyle,secondStyle:pair.secondStyle)
        sample.snapshots=[Snapshot(world:sample.world,count:sample.commands.count)]
        let before=sample.world
        for wrong in ["今、水を持ってくるね。夕方に散歩しない？",cancelled ? "前も楽しかったね。夕方に散歩しない？":reverse ? "この前はありがとう。夕方に散歩しない？":"水を届けたよ。夕方に散歩しない？"] {
            Study.require(!today.accepts(wrong,true,false))
            let invalid=Answer(ask:true,agree:true,request:wrong,reply:today.hourLabel+"に橋で会おう。",proposed:today.rendezvous,confirmed:true,engine:"study")
            Study.require(!sample.resolve(today,invalid))
        }
        let sem=DispatchSemaphore(value:0)
        var answer:Answer?
        let task=LocalTalk.shared.request(today){ result,_ in answer=result;sem.signal() }
        guard sem.wait(timeout:.now()+40) == .success,let response=answer else {task.cancel();Study.fail()}
        Study.require(sample.resolve(today,response))
        Study.require(sample.world.water==before.water && sample.world.food==before.food && sample.world.memory?.count==1 && sample.world.council?.amount==0)
        Study.require(Study.value(sample.world.council).phase != 14 && Study.value(sample.world.council).phase != 4)
        let enc=JSONEncoder();enc.outputFormatting = .sortedKeys
        let snap=try PropertyListEncoder().encode(sample)
        let copy=try PropertyListDecoder().decode(Archive.self,from:snap)
        let replay=try enc.encode(copy.past(sample.world.tick).world)
        let encoded=Study.run { try enc.encode(sample.world) }
        Study.require(replay == encoded)
        print(scenario,response.request,response.reply,response.fullLines ?? 0,"wrong rejected, inventory unchanged, no false success, replay matched");fflush(stdout)
    }
}
