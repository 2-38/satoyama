import Foundation

// On macOS, Foundation's temporaryDirectory may ignore an isolated TMPDIR.
private func lifeTestFolder()->URL {
    let tmp=ProcessInfo.processInfo.environment["TMPDIR"].flatMap{
        $0.hasPrefix("/") ? URL(fileURLWithPath:$0,isDirectory:true):nil
    } ?? FileManager.default.temporaryDirectory
    return tmp.appendingPathComponent("life-fixtures-"+UUID().uuidString)
}

// The player can load a v11 village, watch its past and save at the same
// tick without starting anybody's memories. Only live progression opts in.
func lifeMigrationTests() throws {
    let fm=FileManager.default
    let dir=lifeTestFolder()
    defer {try? fm.removeItem(at:dir)}
    let date=Date(timeIntervalSince1970:1_797_224_400)
    var setting=Setting()
    setting.origin=CivilOrigin(date,TimeZone(secondsFromGMT:32400)!)
    var old=Archive(seed:81,setting:setting)
    old.lastWall=CivilOrigin.instant(date)
    old.startHouseholds()
    old.startHydrology()
    old.startWaterworks()
    old.startSparrowNesting()
    old.startHousing()
    old.setInterval(Season.pulse)
    while old.world.tick<2399 {
        old.world.step()
        if old.world.tick%600==0 {old.snapshots.append(Snapshot(world:old.world,count:old.commands.count))}
    }
    let store=Store(url:dir.appendingPathComponent("legacy.plist"))
    try store.save(&old)
    let opened=try store.openWorld(seed:42,offerNature:true,at:date)
    Study.require(opened.elapsed==0 && opened.archive.dynamics==11 && opened.archive.world.lifeStart==nil)
    old=opened.archive
    old.inject(5,.zero)
    try store.save(&old)
    let original=try Data(contentsOf:store.url)
    let backup=store.earlierWorld(old)
    var early=opened.archive
    early.revision=old.revision
    early.generation=old.generation
    early.startResidentLives()
    Study.require(early.validClock)
    do {try store.save(&early);Study.fail("converted at the saved tick")} catch StoreError.version {}
    Study.require(!fm.fileExists(atPath:backup.path))
    var live=try store.load()
    var expected=old.world
    expected.step()
    expected.beginResidentLives()
    expected.beginSocialLife()
    live.forward()
    live.startResidentLives()
    Study.require(live.validClock && live.dynamics==13 && live.world.lifeStart==2400 && live.lifePriorInactive==[])
    Study.require(live.commands.dropFirst(old.commands.count).map(\.kind)==[19,20])
    Study.require(live.snapshots.last?.world.lifeStart==2400)
    try Test.same(live.world,expected)
    try Test.same(live.past(2399).world,old.world)
    try Test.same(live.past(2400).world,expected)

    // Saving in the background must not rewind the family that carried on
    // living after the checkpoint was submitted.
    let pending=Checkpoint(live,store)
    live.forward()
    let finished=try pending.finish(&live,true)
    Study.require(finished && live.world.tick==2401)
    let at=try store.load()
    try Test.same(at.world,expected)
    live.setInterval(12)
    for _ in 0..<50 {live.forward()}
    live.advanceCalendar(4*Season.day)
    try store.save(&live)
    var saved=try store.load()
    try Test.same(saved.world,live.world)
    try Test.same(saved.past(saved.world.tick).world,live.world)
    saved.snapshots=[]
    var replay=saved.past(2399)
    try Test.same(replay.world,old.world)
    replay.seek(2400,saved.commands)
    try Test.same(replay.world,expected)
    replay.seek(live.world.tick,saved.commands)
    try Test.same(replay.world,live.world)
    let preserved=try Data(contentsOf:backup)
    let copies=try fm.contentsOfDirectory(atPath:backup.deletingLastPathComponent().path)
    Study.require(preserved==original && copies.count==1)
    var rollback=old
    rollback.generation=live.generation
    rollback.revision=live.revision
    do {try store.save(&rollback);Study.fail("downgraded v13")} catch StoreError.version {}
    early.generation=live.generation
    early.revision=live.revision
    do {try store.save(&early);Study.fail("moved an existing boundary")} catch StoreError.version {}
    try checkResidentStorage(Study.value(at.world.lineage?.members.first{$0.alive}))
    try rejectLifeCorruption(old,at,store,dir)
    try checkLifeFamilyTime(old,at,Store(url:dir.appendingPathComponent("family-time.plist")))
    try checkLifeAbsence(old,original,dir.appendingPathComponent("away/legacy.plist"))

    var classic=Archive()
    classic.startResidentLives()
    classic.forward()
    Study.require(classic.validClock && classic.world.lifeStart==nil && !classic.commands.contains{$0.kind==19})
    classic.commands.append(Event(tick:1,kind:19,p:.zero))
    Study.require(!classic.validClock)
    print("resident lives v11 -> v13 OK, checkpoint, replay, exact backup, absence, classic isolation")
    if let i=CommandLine.arguments.firstIndex(of:"--life-fixtures") {
        let path=Study.value(CommandLine.arguments.dropFirst(i+1).first,"expected --life-fixtures <directory>")
        try checkLifeFixtures(URL(fileURLWithPath:path))
    }
}

// A death during the final legacy step and another one tick later can
// have the same familyTime. Model that collision without waiting decades.
// Play 106 decodes the legacy slot even for a village it will then reject
// as too new. Later events must never reach the old enum decoder.
private func checkResidentStorage(_ current:Resident)throws {
    let enc=PropertyListEncoder(),dec=PropertyListDecoder()
    func record(_ r:Resident)throws -> [String:Any] {
        let data=try enc.encode(r)
        let decoded=try dec.decode(Resident.self,from:data)
        Study.require(decoded.life==r.life)
        let plist=try PropertyListSerialization.propertyList(from:data,format:nil)
        return Study.value(plist as? [String:Any])
    }
    var empty=current
    empty.life=nil
    var legacy=current
    legacy.life?.continuity=nil
    let early=try record(empty),old=try record(legacy),new=try record(current)
    Study.require(early["life"]==nil && early["socialLife"]==nil)
    Study.require(old["life"] != nil && old["socialLife"]==nil)
    Study.require(new["life"]==nil && new["socialLife"] != nil)
    var duplicate=new,wrong=old,misplaced=new
    duplicate["life"]=old["life"]
    wrong["life"]=new["socialLife"]
    misplaced["socialLife"]=old["life"]
    for row in [duplicate,wrong,misplaced] {
        let data=try PropertyListSerialization.data(fromPropertyList:row,format:.binary,options:0)
        do {_=try dec.decode(Resident.self,from:data);Study.fail("accepted ambiguous life")}
        catch DecodingError.dataCorrupted {}
    }
}

private func checkLifeFamilyTime(_ old:Archive,_ at:Archive,_ store:Store)throws {
    let member=Study.value(at.world.lineage?.members.firstIndex{$0.alive})
    let stamp=at.world.familyTime
    func leave(_ a:inout Archive) {
        Study.require(a.world.familyTime==stamp)
        let line=a.world.lineage
        a.world.lineage?.leave(member,stamp,true)
        a.world.people.removeAll{$0.identity==member}
        a.world.population-=1
        if a.world.lifeStart != nil {a.world.recordFamilyChanges(from:line)}
    }
    var prior=old
    prior.world.step()
    leave(&prior)
    prior.startResidentLives()
    Study.require(prior.validClock && prior.lifePriorInactive==[member])
    Study.require(prior.world.lineage?.members[member].life==nil)
    prior.lifePriorInactive=[]
    Study.require(!prior.validClock)
    var later=at
    later.setInterval(1)
    later.forward()
    let day=later.world.day,tick=later.world.tick
    later.world.lineage?.members[member].life?.contribute(tick,day)
    leave(&later)
    Study.require(later.validClock && later.lifePriorInactive==[])
    let frozen=Study.value(later.world.lineage?.members[member].life)
    Study.require(frozen.finalDay==day && frozen.yearDays==1)
    var nextYear=later.world
    nextYear.season?.elapsed+=Season.year
    Study.require(nextYear.validResidentLives && nextYear.lineage?.members[member].life==frozen)
    try store.save(&later)
    let baseline=try Data(contentsOf:store.url)
    var backdated=later
    backdated.world.lineage?.members[member].died=stamp-1
    Study.require(!backdated.validClock)
    later.world.lineage?.members[member].life=nil
    Study.require(!later.validClock)
    later.lifePriorInactive=[member]
    Study.require(!later.validClock,"roster contradicted the switch checkpoint")
    later.snapshots=[]
    Study.require(!later.validClock,"the two inactive rosters disagree")
    later.socialPriorInactive=[member]
    Study.require(later.validClock)
    do {try store.save(&later);Study.fail("replaced a saved roster")} catch StoreError.version {}
    let after=try Data(contentsOf:store.url)
    Study.require(baseline==after)
}

private func rejectLifeCorruption(_ old:Archive,_ at:Archive,_ store:Store,_ dir:URL)throws {
    let baseline=try Data(contentsOf:store.url)
    let bad=Store(url:dir.appendingPathComponent("bad.plist"))
    let i=Study.value(at.commands.firstIndex{$0.kind==19})
    let first=Study.value(at.snapshots.first), last=Study.value(at.snapshots.last)
    let member=Study.value(at.world.lineage?.members.firstIndex{$0.alive})
    let life=Study.value(at.world.lineage?.members[member].life)
    let changes:[(String,(inout Archive)->Void)]=[
        ("missing marker",{$0.commands.remove(at:i)}),
        ("duplicate marker",{$0.commands.append($0.commands[i])}),
        ("before housing",{$0.commands.swapAt(0,i)}),
        ("future marker",{$0.commands[i].tick=2401}),
        ("wrong tick",{$0.commands[i].tick=2399}),
        ("payload",{$0.commands[i].span=1}),
        ("unknown version",{$0.dynamics=14}),
        ("old version",{$0.dynamics=11}),
        ("missing prior roster",{$0.lifePriorInactive=nil}),
        ("living resident marked inactive",{$0.lifePriorInactive=[member]}),
        ("missing life start",{$0.world.lifeStart=nil}),
        ("backdated start",{$0.world.lifeStart=2399}),
        ("missing resident life",{$0.world.lineage?.members[member].life=nil}),
        ("missing memories",{$0.world.lineage?.members[member].life?.memories=[]}),
        ("retroactive memory",{$0.world.lineage?.members[member].life?.memories[0].tick=2399}),
        ("future goal",{$0.world.lineage?.members[member].life?.goalSince=Int.max}),
        ("invalid mood",{$0.world.lineage?.members[member].life?.strength=101}),
        ("invented former year",{$0.world.lineage?.members[member].life?.purposeYears=2}),
        ("future purpose",{$0.world.lineage?.members[member].life?.purposeSince=Int.max}),
        ("active person with final day",{$0.world.lineage?.members[member].life?.finalDay=1}),
        ("premature checkpoint",{
            var w=first.world;w.lifeStart=w.tick
            $0.snapshots[0]=Snapshot(world:w,count:first.count)
        }),
        ("checkpoint without marker",{$0.snapshots=[Snapshot(world:last.world,count:i)]}),
        ("checkpoint without life",{
            var w=last.world;w.lineage?.members[member].life=nil
            $0.snapshots=[Snapshot(world:w,count:last.count)]
        })
    ]
    func reject(_ copy:Archive,_ label:String)throws {
        Study.require(!copy.validClock,label)
        var writing=copy
        do {try store.save(&writing);Study.fail("saved "+label)} catch StoreError.version {}
        try PropertyListEncoder().encode(copy).write(to:bad.url,options:.atomic)
        do {_=try bad.load();Study.fail("loaded "+label)} catch StoreError.version {}
    }
    for (label,mutate) in changes {var copy=at;mutate(&copy);try reject(copy,label)}
    var leak=old
    let oldMember=Study.value(old.world.lineage?.members.firstIndex{$0.alive})
    leak.world.lineage?.members[oldMember].life=life
    try reject(leak,"v11 with resident memories")
    var marker=old
    marker.commands.append(Event(tick:old.world.tick,kind:19,p:.zero))
    try reject(marker,"v11 with marker")
    let remaining=try Data(contentsOf:store.url)
    Study.require(remaining==baseline)
    print("resident lives invalid saves rejected",changes.count+2)
}

private func checkLifeAbsence(_ old:Archive,_ bytes:Data,_ url:URL)throws {
    let store=Store(url:url)
    let fm=FileManager.default
    try fm.createDirectory(at:url.deletingLastPathComponent(),withIntermediateDirectories:true)
    try bytes.write(to:url,options:.withoutOverwriting)
    let backup=store.earlierWorld(old)
    let returnTime=Study.value(old.lastWall)+Season.hour
    var opened=try store.openWorld(seed:42,offerNature:false,at:Date(timeIntervalSince1970:(Double(returnTime)+0.25)/10))
    Study.require(opened.elapsed==Season.hour && opened.archive.dynamics==13 && opened.archive.validClock)
    Study.require(opened.archive.world.lifeStart==(old.world.lifeStart ?? (old.world.tick+1)) &&
                  opened.archive.world.socialStart==old.world.tick+1 && opened.archive.lastWall==returnTime)
    let untouched=try Data(contentsOf:url)
    Study.require(untouched==bytes && !fm.fileExists(atPath:backup.path))
    try store.save(&opened.archive)
    let preserved=try Data(contentsOf:backup)
    Study.require(preserved==bytes)
    let current=try store.load()
    try Test.same(current.world,opened.archive.world)
    try Test.same(current.past(current.world.tick).world,current.world)
}

// Optional, private study fixtures are always copied. Keep only the temporary
// results when explicitly requested for a second pass by a legacy reader.
private func checkLifeFixtures(_ input:URL)throws {
    let fm=FileManager.default
    let files=try fm.contentsOfDirectory(at:input,includingPropertiesForKeys:nil)
        .filter{$0.pathExtension=="plist"}.sorted{$0.lastPathComponent<$1.lastPathComponent}
    Study.require(!files.isEmpty,"no archive fixtures")
    let output=lifeTestFolder()
    let keep=CommandLine.arguments.contains("--keep-life-fixtures")
    defer {if !keep {try? fm.removeItem(at:output)}}
    for name in ["changed","boundary","away"] {
        try fm.createDirectory(at:output.appendingPathComponent(name),withIntermediateDirectories:true)
    }
    var natural=0
    for file in files {
        let name=file.lastPathComponent
        let bytes=try Data(contentsOf:file)
        let store=Store(url:output.appendingPathComponent("changed/"+name))
        try bytes.write(to:store.url,options:.withoutOverwriting)
        let old=try store.load()
        let version=Study.value(old.dynamics)
        let tick=old.world.tick
        Study.require(old.validClock && old.world.socialStart==nil && old.commands.allSatisfy{$0.kind != 20} &&
                      (old.world.lifeStart != nil)==(version==12))
        try Test.same(old.world,old.past(tick).world)
        var live=old
        if old.world.season==nil {
            for _ in 0..<80 {live.forward()}
            try store.save(&live)
            var classic=try store.load()
            Study.require(classic.dynamics==version && classic.world.lifeStart==nil)
            classic.snapshots=[]
            try Test.same(classic.world,classic.past(classic.world.tick).world)
            print("classic unchanged rules",name,"v",version)
            continue
        }
        Study.require((7...12).contains(version),"expected older natural fixtures")
        let now=Date(timeIntervalSince1970:(Double(Study.value(old.lastWall))+0.25)/10)
        let paused=try store.openWorld(seed:42,offerNature:true,at:now)
        Study.require(paused.elapsed==0 && paused.archive.dynamics==version)
        try Test.same(paused.archive.world,old.world)
        let safe=store.earlierWorld(old)
        live.forward()
        live.startResidentLives()
        let at=live.world
        Study.require(live.validClock && live.dynamics==13 && at.socialStart==tick+1 &&
                      at.lifeStart==(old.world.lifeStart ?? (tick+1)),name)
        Study.require(live.lifePriorInactive==(old.lifePriorInactive ?? (at.lineage?.members.filter{!$0.alive}.map(\.id) ?? [])))
        Study.require(live.commands.filter{(14...20).contains($0.kind)}.map(\.kind)==[14,15,16,17,18,19,20])
        Study.require(live.commands.dropFirst(old.commands.count).allSatisfy{$0.tick==tick+1})
        let before=try Data(contentsOf:store.url)
        Study.require(before==bytes && !fm.fileExists(atPath:safe.path))
        try Test.same(live.past(tick).world,old.world)
        try Test.same(live.past(tick+1).world,at)
        try store.save(&live)
        try fm.copyItem(at:store.url,to:output.appendingPathComponent("boundary/"+name))
        live=try store.load()
        try Test.same(live.world,at)
        live.forward()
        live.advanceCalendar(8*Season.day)
        try store.save(&live)
        var head=try store.load()
        try Test.same(head.world,live.world)
        try Test.same(head.past(head.world.tick).world,live.world)
        head.snapshots=[]
        var replay=head.past(tick)
        try Test.same(replay.world,old.world)
        replay.seek(tick+1,head.commands)
        try Test.same(replay.world,at)
        replay.seek(head.world.tick,head.commands)
        try Test.same(replay.world,live.world)
        try checkLifeAbsence(old,bytes,output.appendingPathComponent("away/"+name))
        let retained=try Data(contentsOf:safe),source=try Data(contentsOf:file)
        Study.require(retained==bytes && source==bytes)
        natural+=1
        print("resident lives migration",name,"v",version,"-> 13 ticks",tick,tick+1,head.world.tick,
              "members",head.world.lineage?.members.count ?? 0,"replay, absence, backup OK")
        fflush(stdout)
    }
    print("LIFE_FIXTURES_OK natural",natural,"classic",files.count-natural)
    if keep {print("LIFE_FIXTURES_OUTPUT",output.path)}
}
