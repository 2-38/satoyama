import Foundation

// Run an older simulator's steps directly. Archive.forward() is reserved for
// the moment the player first resumes under the updated rules.
func testHousingMigration() throws {
    let fm=FileManager.default
    let dir=fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer {try? fm.removeItem(at:dir)}
    let store=Store(url:dir.appendingPathComponent("town.plist"))
    let date=Date(timeIntervalSince1970:1_797_224_400)
    var setting=Setting()
    setting.origin=CivilOrigin(date,TimeZone(secondsFromGMT:32400)!)
    var old=Archive(seed:81,setting:setting)
    old.lastWall=CivilOrigin.instant(date)
    old.startHouseholds()
    old.startHydrology()
    old.setInterval(Season.pulse)
    for _ in 1...600 {old.world.step()}
    old.snapshots.append(Snapshot(world:old.world,count:old.commands.count))
    try store.save(&old)
    let v9=store.earlierWorld(old)
    let v9Bytes=try Data(contentsOf:store.url)
    old.world.step()
    old.startWaterworks()
    old.startSparrowNesting()
    while old.world.tick<2399 {
        old.world.step()
        if old.world.tick%600==0 {old.snapshots.append(Snapshot(world:old.world,count:old.commands.count))}
    }
    try store.save(&old)
    let before=try Data(contentsOf:store.url)
    let untouched=try store.openWorld(seed:99,offerNature:true,at:date)
    Study.require(untouched.elapsed==0 && untouched.archive.dynamics==10)
    Study.require(!fm.fileExists(atPath:store.earlierWorld(old).path))
    try Test.same(untouched.archive.past(old.world.tick).world,old.world)
    let readOnly=try Data(contentsOf:store.url)
    Study.require(readOnly==before)

    // Edits made at the old tick remain part of v10. Preserve that exact
    // revision when we step a day boundary and write the first v12 checkpoint.
    old.inject(5,.zero)
    try store.save(&old)
    let original=try Data(contentsOf:store.url)
    let v10=store.earlierWorld(old)
    var live=try store.load()
    Study.require(live.validClock && live.dynamics==10 && live.world.season?.housingVersion==nil)
    var early=live
    early.startHousing()
    do {try store.save(&early);Study.fail("backdated the housing switch")} catch StoreError.version {}
    Study.require(!fm.fileExists(atPath:v10.path))
    let oldHead=live.world
    var expected=oldHead
    expected.step()
    expected.season?.housingVersion=1
    expected.beginResidentLives()
    expected.beginSocialLife()
    live.forward()
    live.startHousing()
    Study.require(live.validClock && live.dynamics==13 && live.world.tick==2400)
    Study.require(live.commands.dropFirst(old.commands.count).map(\.kind)==[18,19,20])
    Study.require(live.commands.last?.tick==2400 && live.snapshots.last?.world.tick==2400)
    Study.require(!live.history.contains{$0.title.contains("建て替")})
    try Test.same(live.world,expected)
    try Test.same(live.past(oldHead.tick).world,oldHead)
    try Test.same(live.past(2400).world,expected)

    // An unrelated backup blocks the write. A previous interrupted copy of
    // this very revision is reusable. Neither case may disturb v9.
    let marker=Data("another save".utf8)
    try marker.write(to:v10,options:.withoutOverwriting)
    do {try store.save(&live);Study.fail("overwrote a conflicting backup")} catch StoreError.conflict {}
    let priorBytes=try Data(contentsOf:store.url), collision=try Data(contentsOf:v10)
    Study.require(priorBytes==original && collision==marker && live.revision==old.revision)
    try original.write(to:v10,options:.atomic)
    let pending=Checkpoint(live,store)
    live.forward()
    let finished=try pending.finish(&live,true)
    Study.require(finished && live.world.tick==2401)
    let checkpoint=try store.load()
    try Test.same(checkpoint.world,expected)
    testHousingNews(checkpoint)
    try store.save(&live)
    var rollback=old
    rollback.revision=live.revision
    rollback.generation=live.generation
    do {try store.save(&rollback);Study.fail("downgraded v12")} catch StoreError.version {}
    var saved=try store.load()
    saved.snapshots=[]
    try Test.same(saved.past(oldHead.tick).world,oldHead)
    try Test.same(saved.past(2400).world,expected)
    try Test.same(saved.past(saved.world.tick).world,live.world)
    let a=try Data(contentsOf:v9), b=try Data(contentsOf:v10)
    let backups=try fm.contentsOfDirectory(atPath:v10.deletingLastPathComponent().path)
    Study.require(a==v9Bytes && b==original && backups.count==2)

    // An absence must take the same recorded path. Reading the slot and
    // catching up in memory cannot write a new version before the first save.
    let away=Store(url:dir.appendingPathComponent("away/town.plist"))
    try fm.createDirectory(at:away.url.deletingLastPathComponent(),withIntermediateDirectories:true)
    try original.write(to:away.url)
    var reopened=try away.openWorld(seed:13,offerNature:false,at:date.addingTimeInterval(3600))
    let backup=away.earlierWorld(old)
    Study.require(reopened.elapsed==Season.hour && reopened.archive.dynamics==13)
    Study.require(!fm.fileExists(atPath:backup.path))
    Study.require(reopened.archive.commands.filter{$0.kind==18}.map(\.tick)==[2400])
    try away.save(&reopened.archive)
    let preserved=try Data(contentsOf:backup)
    Study.require(preserved==original)
    var catchUp=try away.load()
    catchUp.snapshots=[]
    try Test.same(catchUp.past(catchUp.world.tick).world,reopened.archive.world)

    try rejectHousingCorruption(checkpoint,old,dir)
    print("housing migration OK — v9/v10 backups, no-tick edits, day boundary, checkpoint, absence and replay")
}

private func testHousingNews(_ town:Archive) {
    var a=town
    let j=Study.value(a.world.lots.firstIndex{$0.key==0})
    a.world.lots[j]=Lot(use:.home,renewal:HomeRenewal(target:.modern,days:8,remaining:2))
    let previous=a.world.homeStyle(at:j)
    a.advanceCalendar(Season.day)
    Study.require(a.world.lots[j].renewal?.remaining==1)
    Study.require(!a.history.contains{$0.title.contains("建て替")})
    var cancelled=a
    cancelled.inject(3,cancelled.world.site(j))
    cancelled.advanceCalendar(Season.day)
    Study.require(!cancelled.history.contains{$0.title.contains("建て替")})
    a.advanceCalendar(Season.day)
    let finished=a.world.tick
    a.advanceCalendar(Season.day)
    let events=a.history.filter{$0.title.contains("建て替")}
    Study.require(events.count==1 && events[0].category==1 && events[0].tick==finished)
    Study.require(events[0].title.contains("#\(j+1)") && events[0].title.contains(previous.label)
        && events[0].title.contains(HomeStyle.modern.label))
}

private func rejectHousingCorruption(_ good:Archive,_ v10:Archive,_ dir:URL)throws {
    let store=Store(url:dir.appendingPathComponent("valid.plist"))
    var sound=good
    try store.save(&sound)
    let bytes=try Data(contentsOf:store.url)
    let bad=Store(url:dir.appendingPathComponent("broken.plist"))
    func reject(_ archive:Archive,_ label:String)throws {
        var copy=archive
        Study.require(!copy.validClock,label)
        do {try store.save(&copy);Study.fail("saved "+label)} catch StoreError.version {}
        let intact=try Data(contentsOf:store.url)
        Study.require(intact==bytes)
        try PropertyListEncoder().encode(copy).write(to:bad.url,options:.atomic)
        do {_=try bad.load();Study.fail("loaded "+label)} catch StoreError.version {}
    }
    let i=Study.value(sound.commands.firstIndex{$0.kind==18})
    let j=Study.value(sound.commands.firstIndex{$0.kind==17})
    let first=Study.value(sound.snapshots.first), last=Study.value(sound.snapshots.last)
    let home=Study.value(sound.world.lots.firstIndex{$0.use == .home})
    let modern:[(String,(inout Archive)->Void)]=[
        ("missing switch",{$0.commands.remove(at:i)}),
        ("duplicate switch",{$0.commands.append(Event(tick:2400,kind:18,p:.zero))}),
        ("before nesting",{$0.commands.swapAt(i,j)}),
        ("future",{$0.commands[i].tick=2401}),
        ("negative",{$0.commands[i].tick = -1}),
        ("out of order",{$0.commands[i].tick=601}),
        ("unexpected duration",{$0.commands[i].span=1}),
        ("wrong dynamics",{$0.dynamics=10}),
        ("missing version",{$0.world.season?.housingVersion=nil}),
        ("unknown housing version",{$0.world.season?.housingVersion=2}),
        ("out-of-range schedule",{$0.world.season?.nextRenewal=Int.max}),
        ("invalid crowding",{$0.world.season?.crowdedDays=31}),
        ("future completion",{$0.world.lots[home].homeSince=Int.max}),
        ("negative completion",{$0.world.lots[home].homeSince = -1}),
        ("invalid renewal",{$0.world.lots[home].renewal=HomeRenewal(target:.modern,days:0,remaining:1)}),
        ("early checkpoint",{
            var w=first.world;w.season?.housingVersion=1
            $0.snapshots[0]=Snapshot(world:w,count:first.count)
        }),
        ("late checkpoint",{
            var w=last.world;w.season?.housingVersion=nil
            $0.snapshots=[Snapshot(world:w,count:last.count)]
        }),
        ("skipped switch",{$0.snapshots=[Snapshot(world:first.world,count:i+1)]}),
        ("repeated switch",{$0.snapshots=[Snapshot(world:last.world,count:i)]}),
        ("missing checkpoint prefix",{$0.snapshots=[Snapshot(world:first.world,count:0)]}),
        ("invalid checkpoint index",{$0.snapshots=[Snapshot(world:first.world,count: -1)]}),
        ("classic migration",{$0.migration=first})
    ]
    for (name,mutate) in modern {var copy=sound;mutate(&copy);try reject(copy,name)}
    let legacy:[(String,(inout Archive)->Void)]=[
        ("v10 switch",{$0.commands.append(Event(tick:2399,kind:18,p:.zero))}),
        ("v10 version",{$0.world.season?.housingVersion=1}),
        ("v10 schedule",{$0.world.season?.nextRenewal=40}),
        ("v10 crowding",{$0.world.season?.crowdedDays=0}),
        ("v10 style",{$0.world.lots[home].homeStyle = .tile}),
        ("v10 completion",{$0.world.lots[home].homeSince=0}),
        ("v10 renewal",{$0.world.lots[home].renewal=HomeRenewal(target:.modern,days:8,remaining:7)}),
        ("v10 checkpoint",{$0.snapshots=[last]})
    ]
    for (name,mutate) in legacy {var copy=v10;mutate(&copy);try reject(copy,name)}
    var classic=Archive()
    classic.startHousing()
    Study.require(classic.validClock && classic.commands.isEmpty)
    classic.commands.append(Event(tick:0,kind:18,p:.zero))
    try reject(classic,"classic switch")
    print("housing archive rejected",modern.count+legacy.count+1,"invalid states without changing disk")
}
