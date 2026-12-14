import Foundation

func yearTest(_ many: Bool) throws {
    let start=Date(timeIntervalSince1970:1_797_224_400)
    let now=CivilOrigin.instant(start)
    let zone=TimeZone(secondsFromGMT:9*3600)!
    try openingTest(start)
    try clockTest(start,zone)
    try closedConversationTest(start,zone)
    var classic=Archive(seed:81)
    Study.require(classic.resume(at:now+Season.year)==0 && classic.world.people.count==9)
    Study.require(classic.world.lots[0].use == .home && classic.world.lots[1].use == .home)
    var slow=Archive.natural(seed:81,at:start,zone:zone)
    let hour=slow.world.hour
    let rabbits=slow.world.ecology.animals.filter{$0.species == .hare}
    Study.require(Set(rabbits.map{$0.p.x>0}).count==2 && Set(rabbits.map{$0.p.y>0}).count==2)
    var feeding=slow
    let guest=Study.value(rabbits.first)
    feeding.inject(1,guest.p)
    for _ in 0..<42 {feeding.forward()}
    let served=Study.value(feeding.world.ecology.animals.first(where:{$0.id==guest.id}))
    Study.require(served.fedAt==0 && abs(guest.energy+0.1-served.energy)<0.0001)
    try Test.same(feeding.past(feeding.world.tick).world,feeding.world)
    print("wild gifts at active speed",guest.id,guest.energy,served.energy)
    for _ in 0..<36_000 {slow.forward()}
    Study.require(slow.world.day==1 && abs(slow.world.hour-hour-1)<0.001 && slow.world.population==0)
    Study.require(slow.world.people.isEmpty && !slow.world.ecology.animals.isEmpty)
    Study.require(slow.world.lots.allSatisfy{$0.key==0} && slow.world.era==0)
    print("one hour of active watching",slow.world.hour,slow.world.ecology.animals.count)
    var setups=[UInt64:Int]()
    var completed=[Int]()
    let seeds:[UInt64]=many ? Array(1...24)+[81,437,65535,UInt64.max]:[81,13,37]
    let dir=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer{try? FileManager.default.removeItem(at:dir)}
    for seed in seeds {
        let begin=Date()
        var setting=Setting()
        if many {
            setting.terrain=Int(seed%3)
            setting.volcano=seed%7==0
            setting.coastline=seed%2==0
            if setting.terrain==2 {setting.latitude=41.775}
        }
        var a=Archive.natural(seed:seed,setting:setting,at:start,zone:zone)
        Study.require(a.validClock && a.world.isWilderness && !a.world.hasBridge && !a.world.hasHarbour)
        Study.require(a.world.people.isEmpty && a.world.ecology.animals.count>10 && a.world.lots.allSatisfy{$0.key==0})
        Study.require(a.resume(at:now-23)==0)
        var last=0
        for days in [1,3,15,31,72,150,270,350,364,365,380,440] {
            let time=now+Season.day*days
            let delta=a.resume(at:time)
            let w=a.world, data=Study.value(w.season)
            Study.require(delta==(days-last)*Season.day && data.elapsed==days*Season.day && w.day==days+1)
            Study.require(a.resume(at:time)==0 && a.resume(at:time-2)==0)
            Study.require(w.people.filter{$0.species==0}.count==w.population)
            Study.require(w.lots.allSatisfy{$0.work>=0 && $0.damage>=0})
            let range=WildRange(lots:w.lots,coast:w.setting.coastline,camp:data.camp)
            for a in w.ecology.animals where a.species == .hare || a.species == .fox {
                let safe=range.bankPoint(a.p,side:a.p.x)
                Study.require(abs(a.p.x-safe.x)<0.01 && abs(a.p.y-safe.y)<0.01)
            }
            let tall=w.lots.filter{[Use.flat,.tower].contains($0.use)}.count
            if days<4 {Study.require(w.people.isEmpty && w.lots.allSatisfy{$0.key==0} && w.era==0)}
            if days<365 {Study.require(tall==0 && data.highRise==nil)}
            if let camp=data.camp {setups[seed]=camp}
            if seed==81 || !many && days==365 {
                print("season",seed,days,w.settlement,w.population,w.lots.filter{$0.key != 0}.count,tall,
                      "wild",w.ecology.animals.count,w.ecology.count.births,"food",Int(w.food),"water",Int(w.water))
                fflush(stdout)
            }
            if days==31 || days==365 {
                let store=Store(url:dir.appendingPathComponent("\(seed).plist"))
                try store.save(&a)
                a=try store.load()
                try Test.same(a.world,w)
                Study.require(a.resume(at:time)==0)
            }
            last=days
        }
        let s=Study.value(a.world.season)
        if let first=s.highRise {completed.append(first)}
        print("year",seed,s.camp ?? -1,s.arrival,s.settled ?? -1,s.highRise ?? -1,
              a.world.population,a.world.housing,a.world.ecology.animals.count,Date().timeIntervalSince(begin))
        fflush(stdout)
        if !many || seed==81 {
            let compact=a.forStorage()
            Study.require(compact.snapshots.count<=18 && compact.snapshots.first?.world.tick==600)
            let back=a.world.tick/3
            let job=ReplayJump(compact,back)
            Study.require(job.result(in:UUID(),wait:true)==nil)
            let value=Study.value(job.result(in:a.id,wait:true))
            Study.require(value.world.tick==back)
            let cancelled=ReplayJump(compact,a.world.tick-1)
            cancelled.cancel()
            Study.require(cancelled.result(in:a.id,wait:true)==nil)
            a.snapshots=[]
            try Test.same(a.past(back).world,value.world)
            try Test.same(a.past(a.world.tick).world,a.world)
            let first=a.past(0).world
            Study.require(first.people.isEmpty && first.lots.allSatisfy{$0.key==0})
        }
    }
    print("first parcels",Set(setups.values).sorted(),"towers",completed.count,"range",completed.min() ?? -1,completed.max() ?? -1)
    Study.require(Set(setups.values).count>=2)
    Study.require(completed.count*10>=seeds.count*8)
    print("calendar, natural opening, development windows and replay OK")
}

func clockTest(_ origin:Date,_ zone:TimeZone)throws {
    let now=CivilOrigin.instant(origin)
    let start=Double(now)
    Study.require(LiveClock.plan(start+1.5,now,1,paused:false) == .real(1,0.5))
    Study.require(LiveClock.plan(start+215,now,604800,paused:false) == .catchUp(215))
    Study.require(LiveClock.plan(start-51,now,1,paused:false) == .real(0,0))
    Study.require(LiveClock.plan(start+215,now,604800,paused:true) == .paused)
    var a=Archive.natural(seed:13,at:origin,zone:zone)
    Study.require(a.world.clockLabel=="14:00")
    for rate in Season.rates {
        let step=Season.span(at:rate)
        let initial=Study.value(a.world.season).elapsed
        Study.require(rate*10%step==0)
        for _ in 0..<(rate*10/step) {a.advanceCalendar(step,reset:false)}
        Study.require(Study.value(a.world.season).elapsed==initial+rate*10)
    }
    let elapsed=Study.value(a.world.season).elapsed
    let store=Store(url:FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString).appendingPathComponent("a.plist"))
    defer {try? FileManager.default.removeItem(at:store.url.deletingLastPathComponent())}
    try store.save(&a)
    var b=try store.load()
    Study.require(b.world.season?.span==Season.pulse)
    let opened=origin.addingTimeInterval(59*60+33)
    Study.require(b.reopen(at:opened)==35730)
    Study.require(b.reopen(at:opened)==0 && b.world.season?.span==1)
    Study.require(b.world.season?.elapsed==elapsed+35730)
    Study.require(b.reopen(at:origin)==0)
    let tomorrow=origin.addingTimeInterval(86400)
    Study.require(b.resume(at:CivilOrigin.instant(tomorrow),limit:10807)==10807)
    Study.require(b.reopen(at:tomorrow)==Season.day-35730-10807)
    Study.require(b.world.season?.elapsed==elapsed+Season.day)
    let after=origin.addingTimeInterval(86400*90+161)
    b.reopen(at:after)
    try store.save(&b)
    b=try store.load()
    let timeline=Study.value(SeasonTimeline(b.world,b.commands))
    Study.require(timeline.clock(b.world.tick)==b.world.clockLabel)
    Study.require(timeline.day(b.world.tick)==b.world.day)
    Study.require(timeline.elapsed(at:b.world.tick)==elapsed+90*Season.day+1610)
    for frame in 0...b.world.tick {
        Study.require(timeline.frame(at:timeline.elapsed(at:frame))==frame)
    }
    for days in [0,1,3,7] {
        let t=Study.value(MovieTimeline(earliest:0,through:b.world.tick,days:days,seconds:30,calendar:timeline))
        let amount=timeline.elapsed(at:t.last)-timeline.elapsed(at:t.first)
        Study.require(days==0 || (0..<Season.pulse).contains(days*Season.day-amount))
        Study.require(t.at(0).tick==t.first && t.at(t.frames-1).tick==t.last)
        var previous:Double = -1
        for i in 0..<t.frames {
            let q=t.at(i)
            let value=Double(q.tick)+Double(q.fraction)
            Study.require(value>previous && q.tick<=t.last && q.fraction>0 && q.fraction<=1)
            previous=value
        }
        if let album=t.album {
            Study.require(days==0 && album.ticks.sorted()==album.ticks && album.ticks.last==t.last)
            for frame in album.ticks.dropFirst().dropLast() {
                let hour=Double((timeline.start+timeline.elapsed(at:frame))%Season.day)/Double(Season.hour)
                Study.require((11.999...12.301).contains(hour))
            }
        }
    }
    b.snapshots=[]
    try Test.same(b.past(b.world.tick).world,b.world)
    print("live rates",Season.rates,"closed while fast",3573,"seconds at 1×, rollback, partial catchup, timeline, movie OK")
}

func closedConversationTest(_ start:Date,_ zone:TimeZone)throws {
    var found=0, completed=0
    let now=CivilOrigin.instant(start)
    for seed:UInt64 in [13,81,37,120,84,929] {
        var a=Archive.natural(seed:seed,at:start,zone:zone)
        var chosen:Meeting?
        for day in 117...135 {
            a.resume(at:now+day*Season.day)
            for _ in 0..<200 {
                if let m=a.world.invitation(), let slots=m.slots,
                   slots.contains(where:{Meeting.label($0)=="17時"}) {chosen=m;break}
                a.forward()
            }
            if chosen != nil {break}
        }
        guard let proposal=chosen,let slot=proposal.slots?.first(where:{Meeting.label($0)=="17時"}) else {continue}
        let answer=Answer(ask:true,agree:true,request:"夕方、散歩しようよ。",reply:"17時に橋で会おう。",proposed:slot,confirmed:true)
        Study.require(a.resolve(proposal,answer))
        let remaining=a.world.untilAppointment(slot)
        Study.require(remaining>0 && remaining<4*Season.hour)
        let reopen=Study.value(a.lastWall)+remaining
        let before=a.world.clockLabel
        a.resume(at:reopen-1200)
        Study.require(a.world.clockLabel=="16:58" && a.world.council?.phase==11)
        a.resume(at:reopen-1)
        Study.require(a.world.clockLabel=="16:59" && a.world.council?.phase != 13)
        a.resume(at:reopen+600)
        guard let outcome=a.world.council else {Study.fail("lost appointment")}
        Study.require([6,14].contains(outcome.phase))
        a.snapshots=[]
        try Test.same(a.past(a.world.tick).world,a.world)
        let c=Study.value(Conversation(a.world,a.commands))
        Study.require(c.startClock==before && c.day==a.world.day)
        print("closed appointment",seed,c.startClock,Meeting.label(slot),outcome.phase,outcome.receipt,c.endClock ?? "")
        found+=1
        if outcome.phase==14 {completed+=1}
        if found>=3 && completed>=1 {break}
    }
    print("scheduled during absence",found,"met",completed)
    Study.require(found>0 && completed>0)
}

func openingTest(_ start:Date)throws {
    let fm=FileManager.default
    let root=fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer {try? fm.removeItem(at:root)}
    let store=Store(url:root.appendingPathComponent("world.plist"))
    var old=Archive(seed:81)
    for _ in 0..<33_910 {old.forward()}
    Study.require(old.world.day==15 && old.world.lots.contains{$0.use == .tower})
    try store.save(&old)
    let bytes=try Data(contentsOf:store.url)
    let fresh=try store.openWorld(seed:437,offerNature:true,at:start)
    Study.require(fresh.keptCity && fresh.archive.id != old.id && fresh.store.url != store.url)
    Study.require(fresh.archive.world.isWilderness && fresh.archive.world.people.isEmpty)
    let returnDate=start.addingTimeInterval(14*86400+125)
    var next=try fresh.store.openWorld(seed:56,offerNature:false,at:returnDate)
    Study.require(next.archive.id==fresh.archive.id && next.archive.origin==437)
    Study.require(next.archive.world.day==15 && next.archive.world.lots.allSatisfy{$0.use != .flat && $0.use != .tower})
    try next.store.save(&next.archive)
    let reopened=try next.store.openWorld(seed:81,offerNature:false,at:returnDate)
    Study.require(reopened.elapsed==0)
    try Test.same(reopened.archive.world,next.archive.world)
    let former=try store.openWorld(seed:13,offerNature:false,at:returnDate)
    Study.require(former.archive.id==old.id && former.elapsed==0)
    try Test.same(former.archive.world,old.world)
    let after=try Data(contentsOf:store.url)
    Study.require(bytes==after)
    let clean=try Store(url:root.appendingPathComponent("new.plist")).openWorld(seed:10,offerNature:true,at:start)
    Study.require(clean.archive.world.setting.origin != nil && !clean.keptCity && clean.archive.world.people.isEmpty)
    print("open 15-day classic city retained byte-for-byte, new slot + offline 14d125s + reopen, blank install OK")
}

// This path uses exactly the player's absence reconciliation, including
// checkpoint eviction and the journal. No UI or real slot is involved.
func lifetimes(_ seed:UInt64,_ years:Int)throws {
    let start=Date(timeIntervalSince1970:1_797_224_400)
    let zone=Study.value(TimeZone(secondsFromGMT:32400))
    var setting=Setting()
    setting.coastline=true;setting.terrain=seed==37 ? 2:1
    if seed==37 {setting.latitude=41.775}
    var a=Archive.natural(seed:seed,setting:setting,at:start,zone:zone)
    let dir=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer{try? FileManager.default.removeItem(at:dir)}
    let store=Store(url:dir.appendingPathComponent("years.plist"))
    let t0=CivilOrigin.instant(start)
    for year in 1...years {
        let begin=Date()
        let now=t0+year*Season.year
        Study.require(a.resume(at:now)==Season.year && a.resume(at:now)==0 && a.validClock)
        let w=a.world
        let alive=w.people.compactMap{$0.identity}
        let tree=Study.value(w.lineage)
        Study.require(w.day==year*365+1 && w.familyTime==year*yearTicks)
        Study.require(alive.count==w.population && Set(alive).count==alive.count)
        Study.require(Set(tree.members.filter{$0.alive}.map{$0.id})==Set(alive))
        Study.require(w.people.allSatisfy{$0.p.x.isFinite && $0.p.y.isFinite})
        Study.require(w.ecology.animals.allSatisfy{$0.p.x.isFinite && $0.p.y.isFinite})
        let tally=Species.allCases.map{s in w.ecology.animals.filter{$0.species==s}.count}
        let clock=Date().timeIntervalSince(begin)
        print("annual",seed,year,"people",w.population,"born",tree.members.filter{!$0.parents.isEmpty}.count,
              "gen",tree.members.map{$0.generation}.max() ?? 0,"pets",w.people.count-w.population,w.kennel?.births ?? -1,
              "wild",tally,w.ecology.count.births,w.ecology.count.aged,w.ecology.count.starved,w.ecology.count.caught,
              "arrived",w.ecology.count.arrivals ?? 0,"mutations",w.ecology.stock?.mutations ?? -1,"branches",w.ecology.lineages.count,"runtime",clock)
        fflush(stdout)
        if year==1 || year%10==0 || year==years {
            let before=Date()
            try store.save(&a)
            let saved=Date()
            let restored=try store.load()
            let loaded=Date()
            try Test.same(restored.world,w)
            let size=try FileManager.default.attributesOfItem(atPath:store.url.path)[.size] as? Int ?? 0
            print("store",year,size,saved.timeIntervalSince(before),loaded.timeIntervalSince(saved))
            a=restored
            Study.require(a.snapshots.count<=18)
            try Test.same(a.past(a.world.tick).world,a.world)
            fflush(stdout)
        }
    }
    let final=a.world
    if years<=12 {a.snapshots=[]}
    try Test.same(a.past(final.tick).world,final)
    print("years OK",seed,years,"from zero",a.snapshots.isEmpty)
}
