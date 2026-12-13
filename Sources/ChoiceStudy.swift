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
                    print("declined, held",a.world.council!.amount)
                    precondition(a.world.council!.amount==0)
                    sawDecline=true
                }
            }
            let reopened=try PropertyListDecoder().decode(Archive.self,from:PropertyListEncoder().encode(a))
            let enc=JSONEncoder();enc.outputFormatting = .sortedKeys
            let originalState=try enc.encode(a.world)
            let restored=try enc.encode(reopened.past(a.world.tick).world)
            precondition(originalState==restored)
            if let result=a.world.council {print("result",result.description,result.receipt,"replay",originalState==restored)}
            fflush(stdout)
        }
    }
    print("adopted",adopted,"supplement",total-adopted,"silent decisions",silent)
}
