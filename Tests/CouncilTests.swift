import Foundation

func councilTests()throws {
    var a=Archive()
    while a.world.meeting(false)==nil && a.world.tick<10000 {a.forward()}
    let m=a.world.meeting(false)!
    let yes=Answer(ask:true,agree:true,request:"水を汲んでくれる？",reply:"水を持ってくるね。")
    let no=Answer(ask:true,agree:false,request:yes.request,reply:"今日は手が離せません。")
    precondition(!Answer(ask:true,agree:true,request:yes.request,reply:yes.request).valid)
    var test=a;test.world.water=0;precondition(!test.resolve(m,yes))
    test=a;test.world.tick+=200;precondition(!test.resolve(m,yes))
    test=a;test.world.people.removeAll{$0.identity==m.receiver};precondition(!test.resolve(m,yes))
    test=a;let before=test.world.water
    precondition(test.resolve(m,no) && test.world.council?.phase==0 && before==test.world.water)
    for _ in 0..<340 where !test.world.council!.complete {test.forward()}
    precondition(test.world.council!.phase==9)
    precondition(a.resolve(m,yes) && !a.resolve(m,yes))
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
            precondition(test.world.water==before+1 && test.world.council!.phase==6)
        }
        if a.world.council!.phase==4 {handed=true;break}
    }
    precondition(draw && handed && a.world.council!.amount==0)
    var playback=a.past(m.started)
    playback.seek(a.world.tick,a.commands)
    try Test.same(playback.world,a.world)
    var lunch=Archive()
    while lunch.world.meeting(true)==nil && lunch.world.tick<10000 {lunch.forward()}
    let order=lunch.world.meeting(true)!
    precondition(!lunch.resolve(order,yes))
    let serve=Answer(ask:true,agree:true,request:"食事を一人分もらえる？",reply:"食事を分けてくるよ。")
    var missing=lunch;missing.world.food=0
    precondition(!missing.resolve(order,serve))
    precondition(lunch.resolve(order,serve))
    for _ in 0..<470 where !lunch.world.council!.complete {lunch.forward()}
    precondition(lunch.world.council!.phase==4 && lunch.world.memory!.last!.meeting.meal==true)
    let save=try PropertyListEncoder().encode(lunch)
    let copy=try PropertyListDecoder().decode(Archive.self,from:save)
    var film=copy.past(order.started)
    film.seek(lunch.world.tick,lunch.commands)
    try Test.same(film.world,lunch.world)
    print("meal replay OK",lunch.world.council!.receipt)
    print("Council accepted, duplicate, cancellation, stale, absent, refusal, mid-delivery save and replay OK")
}
