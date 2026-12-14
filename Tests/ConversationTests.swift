import Foundation

func conversationTests() throws {
    var a=Archive(seed:13)
    let start=2563
    Study.require(Conversation(a.world,a.commands)==nil)
    while a.world.tick<2545 {a.forward()}
    let m=a.world.invitation(ahead:18)!
    while a.world.tick<start {a.forward()}

    // The first resident can decide there is no reason to interrupt.
    var silent=a
    let nothing=Answer(ask:false,agree:false,request:"",reply:"",silent:true)
    Study.require(silent.resolve(m,nothing))
    let skipped=Conversation(silent.world,silent.commands)!
    Study.require(skipped.silent && skipped.lines.isEmpty && !skipped.tracked && skipped.active==nil)
    Study.require(Conversation(silent.past(start).world,silent.commands)!.lines.isEmpty)

    let yes=Answer(ask:true,agree:true,request:"夕方、一緒に散歩しない？",
        reply:"うん、いいよ。じゃあ、18時に橋で会おうね。",firstGenerated:true,replyGenerated:true,
        proposed:3400,confirmed:true)
    Study.require(a.resolve(m,yes))
    Study.require(Conversation.clock(start)=="09:37" && Conversation.clock(1599)=="23:59" && Conversation.clock(1600)=="00:00")

    // Disruption is processed before the next speaker can speak on a tick.
    for offset in [1,23,24,25,47,48,49,72] {
        var run=a
        while run.world.tick<start+offset-1 {run.forward()}
        let id=run.world.people.firstIndex{$0.identity==m.helper}!
        run.world.people[id].flee=run.world.tick+16
        run.forward()
        let text=Conversation(run.world,run.commands)!
        Study.require(text.phase==6 && text.lines.count==(offset<=24 ? 1:offset<=48 ? 2:3))
        Study.require(text.active==nil && text.finished==start+offset && text.detail.contains("避難"))
        for _ in 0..<120 {run.forward()}
        let later=Conversation(run.world,run.commands)!
        Study.require(later.lines.map(\.text)==text.lines.map(\.text))
    }
    while a.world.tick<3459 {a.forward()}
    let end=Conversation(a.world,a.commands)!
    Study.require(end.start==start && end.day==2 && end.finished==3444 && end.phase==14)
    Study.require(end.lines.map(\.id)==[m.receiver,m.helper,m.receiver])
    Study.require(end.lines.map(\.origin)==["model","model","game"])
    let url=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer {try? FileManager.default.removeItem(at:url)}
    let store=Store(url:url.appendingPathComponent("exchange"))
    try store.save(&a)
    let loaded=try store.load()
    try Test.same(loaded.world,loaded.past(3459).world)
    Study.require(Conversation(loaded.past(start-1).world,loaded.commands)==nil)
    for offset in [0,23,24,47,48,71,72,239,896] {
        let w=loaded.past(start+offset).world
        let transcript=Conversation(w,loaded.commands)!
        let n=min(3,offset/24+1)
        Study.require(transcript.lines.map(\.text)==end.lines.prefix(n).map(\.text))
        Study.require(transcript.active==(offset<72 ? n-1:nil))
        if offset<72 {Study.require(transcript.detail.isEmpty && transcript.finished==nil)}
    }
    var delivery=Archive()
    while delivery.world.meeting(false)==nil && delivery.world.tick<10000 {delivery.forward()}
    let offer=delivery.world.meeting(false)!
    let water=Answer(ask:true,agree:true,request:"水を汲んでくれる？",reply:"水を汲んでくるよ。")
    Study.require(delivery.resolve(offer,water))
    for elapsed in 0...48 {
        let text=Conversation(delivery.world,delivery.commands)!
        Study.require(text.subject=="water" && text.lines.count==(elapsed<24 ? 1:2))
        Study.require(text.lines.allSatisfy{$0.origin=="unknown"})
        delivery.forward()
    }
    print("conversation passed: silent, interrupted before/after turns, saved walk, past seeks and legacy water")
}
