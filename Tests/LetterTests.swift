import Foundation

func letterTests()throws {
    let bay=Region.japan(false)
    var s=Setting()
    s.terrain=1;s.coastline=true;s.latitude=bay.lat;s.climate=bay.climate
    s.altitude=Float(bay.heights.reduce(0){$0+max($1,0)})/Float(bay.heights.count)
    var a=Archive.natural(seed:81,setting:s,region:bay,
                          at:Date(timeIntervalSince1970:1_797_224_400),zone:TimeZone(secondsFromGMT:32400)!)
    let path=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at:path,withIntermediateDirectories:true)
    defer {try? FileManager.default.removeItem(at:path)}
    let store=Store(url:path.appendingPathComponent("mail.plist"))
    a.advanceCalendar(340*Season.day,reset:false)
    let early=Study.value(a.world.lineage).members
    Study.require(!early.contains{$0.life?.memories.contains{$0.note != nil}==true})
    // Pick two actors by the recorded exchange itself. It must cross
    // several separate moments of phone use in two occupied homes.
    var trail=[(Int,LifeMemory)]()
    for _ in 0..<175 {
        a.advanceCalendar(Season.day,reset:false)
        let members=Study.value(a.world.lineage).members
        for m in members {
            guard let records=m.life?.memories,
                  let e=records.last(where:{$0.kind == .readReply && $0.note?.topic == .home}),
                  let other=e.other,let peer=members[other].life else {continue}
            let both=records.map{(m.id,$0)}+peer.memories.map{(other,$0)}
            let seq=both.filter{$0.1.note==e.note}.sorted{$0.1.tick<$1.1.tick}
            if seq.count==4 {trail=seq;break}
        }
        if !trail.isEmpty {break}
    }
    Study.require(a.validClock && trail.map{$0.1.kind}==[.sentNews,.readNews,.sentReply,.readReply])
    let sender=trail[0].0,recipient=trail[1].0,note=Study.value(trail[0].1.note)
    Study.require(sender != recipient && trail.map{$0.0}==[sender,recipient,recipient,sender])
    Study.require(trail[0].1.phoneLine==trail[1].1.phoneLine && trail[2].1.phoneLine==trail[3].1.phoneLine)
    let source=a.past(note.source).world
    let home=Study.value(source.lineage?.members[sender].life?.memories.last(where:{$0.kind == .rebuilt}))
    Study.require(home.tick==note.source && home.day==note.sourceDay && note.source<note.sent)
    Study.require(source.lineage?.members[sender].life?.memories.contains{$0.kind == .lostHome && $0.lot==home.lot}==true)
    // Test a save and a replay at every step in the actual exchange.
    var previous=0
    for (j,entry) in trail.enumerated() {
        let (id,m)=entry
        let active=a.past(m.tick).world
        Study.require(active.tick>previous && active.validResidentLives && active.horizons.smartphone)
        previous=active.tick
        let person=Study.value(active.people.first{$0.identity==id})
        let line=Study.value(active.lineage)
        let author=line.members[sender],reader=line.members[recipient]
        Study.require(active.usesPhone(person,line.members[id],Study.value(active.season)))
        Study.require(author.home != reader.home && author.household != reader.household)
        let outgoing=author.life?.continuity?.outgoing
        if j<3 {
            Study.require(outgoing?.note==note && outgoing?.next==trail[j+1].1.kind)
            var bad=active
            bad.lineage?.members[sender].life?.continuity?.outgoing?.next = .met
            Study.require(!bad.validResidentLives)
            bad=active
            bad.lineage?.members[sender].life?.continuity?.outgoing?.last=active.tick+1
            Study.require(!bad.validResidentLives)
            bad=active
            bad.lineage?.members[id].life?.memories.removeAll{$0==m}
            Study.require(!bad.validResidentLives)
            if j==0 {
                let history=Study.value(reader.life).memories
                Study.require(!history.contains{$0.note==note})
                var afterLoss=active
                afterLoss.lineage?.leave(recipient,active.familyTime,true)
                afterLoss.recordFamilyChanges(from:line)
                Study.require(afterLoss.lineage?.members[sender].life?.continuity?.outgoing==nil)
            }
        } else {Study.require(outgoing==nil)}
        let before=a.past(m.tick-1).world
        Study.require(before.lineage?.members[id].life?.memories.contains(m)==false)
        let life=Study.value(line.members[id].life)
        Study.require(life.memories.contains(m))
        var copy=life
        let last=copy.lastContact,bonds=copy.bonds
        copy.remember(m.kind,m.tick,m.day,other:m.other,note:m.note)
        Study.require(copy.bonds==bonds && copy.lastContact==last)
        print("NEWS_STEP",id,m.kind,m.day,active.clockLabel,m.tick)
    }
    // Re-unite just this pair. Each direction can refer to what that
    // person actually read, even though the model receives no message text.
    let family=Study.value(a.world.lineage).members
    for (i,j) in [(sender,recipient),(recipient,sender)] {
        let speaker=family[i],peer=family[j],today=a.world.day
        let voices=Study.value(a.world.talkVoices(speaker,peer))
        let greeting=Study.value(voices.letter)
        Study.require(greeting.writer==(i==sender) && greeting.sent==note.sent)
        let other=i==sender ? "便り、ありがとう。":"返事、ありがとう。"
        var talk=Meeting(started:a.world.tick,helper:j,receiver:i,site:.zero,text:"散歩",rendezvous:800,voices:voices)
        let invite=Study.value(talk.personalLine(first:true,agree:false))
        Study.require(invite.hasPrefix(greeting.lead) && talk.accepts(invite,true,false))
        Study.require(!talk.accepts(other+"夕方に散歩しない？",true,false))
        Study.require(!talk.accepts(greeting.lead+"家は直ったね。夕方に散歩しない？",true,false))
        Study.require(!talk.coherentRecall(invite,false))
        Study.require(!talk.perspective(first:true).contains(note.message[0]))
        let data=try PropertyListEncoder().encode(talk)
        let copy=try PropertyListDecoder().decode(Meeting.self,from:data)
        Study.require(copy.voices==nil)
        talk.rendezvous=nil
        Study.require(!talk.coherentRecall(invite,true))
        talk.rendezvous=800
        Study.require(LetterGreeting(speaker,peer,now:a.world.tick,day:note.day+15)==nil)
        Study.require(LetterGreeting(speaker,peer,now:trail[3].1.tick,day:today)==nil)
        for (_,entry) in trail {
            var x=speaker,y=peer
            x.life?.memories.removeAll{$0==entry}
            y.life?.memories.removeAll{$0==entry}
            talk.voices=a.world.talkVoices(x,y)
            Study.require(talk.voices?.letter==nil && !talk.accepts(invite,true,false))
        }
        print("REUNION",i,j,invite)
    }
    var live=Archive.natural(seed:81,setting:s,region:bay,
                              at:Date(timeIntervalSince1970:1_797_224_400),zone:TimeZone(secondsFromGMT:32400)!)
    for (i,step) in trail.enumerated() {
        live.advanceCalendar((step.1.tick-live.world.tick)*Season.pulse,reset:false)
        try Test.same(live.world,a.past(step.1.tick).world)
        try store.save(&live)
        if i==0 {
            let initial=try Data(contentsOf:store.url)
            var broken=live
            broken.world.lineage?.members[sender].life?.continuity?.outgoing?.last=Int.max
            do {try store.save(&broken);Study.require(false,"corrupt letter accepted")}
            catch StoreError.version {}
            let now=try Data(contentsOf:store.url)
            Study.require(initial==now)
        }
        live=try store.load()
        Study.require(live.validClock)
    }
    live.snapshots=[]
    try Test.same(live.world,live.past(live.world.tick).world)
    print("LETTERS_OK",note.sourceDay,trail.count,"steps")
}
