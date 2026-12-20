import Foundation
import simd

private func lifeVillage(_ north:Bool,_ seed:UInt64,_ summer:Bool=false)->Archive {
    let region=Region.japan(north)
    var setting=Setting()
    setting.coastline=true;setting.terrain=north ? 2:1;setting.latitude=region.lat;setting.climate=region.climate
    setting.altitude=Float(region.heights.reduce(0){$0+max($1,0)})/Float(region.heights.count)
    let day=Date(timeIntervalSince1970:summer ? 1_781_413_200:1_797_224_400)
    return Archive.natural(seed:seed,setting:setting,region:region,at:day,zone:TimeZone(secondsFromGMT:32400)!)
}

func residentLifeTests() throws {
    Study.require(Archive.replayPointLimit(records:4_406,lives:false)==2)
    Study.require(Archive.replayPointLimit(records:4_406,lives:true)==18)
    Study.require(Archive.replayPointLimit(records:6_163,lives:true)==12)
    Study.require(Archive.replayPointLimit(records:0,lives:true)==18)
    Study.require(Archive.replayPointLimit(records:Int.max,lives:true)==2)
    var a=lifeVillage(false,81)
    Study.require(a.world.lifeStart==0 && a.world.lineage==nil && a.world.validResidentLives)
    a.advanceCalendar(14*Season.day,reset:false)
    let founders=Study.value(a.world.lineage).members
    Study.require(founders.count==3 && founders.allSatisfy{$0.life?.memories.first?.kind == .arrived})
    let mark=a.world
    a.advanceCalendar(166*Season.day,reset:false)
    let live=a.world
    let line=Study.value(live.lineage)
    Study.require(live.validResidentLives && a.validClock)
    Study.require(line.members.count>=10)
    let lives=line.members.compactMap{$0.life}
    Study.require(lives.count==line.members.count)
    Study.require(Set(lives.map{$0.goal}).count>1)
    Study.require(lives.prefix(3).allSatisfy{$0.memories.contains{$0.kind == .firstHouse}})
    let first=Study.value(lives.first?.memories.first)
    let back=a.past(first.tick).world
    Study.require(back.lineage?.members.first?.life?.memories.first==first)
    Study.require(a.past(first.tick-1).world.lineage?.members.first==nil)
    try Test.same(a.past(mark.tick).world,mark)
    var replay=a
    replay.snapshots=[]
    try Test.same(replay.past(live.tick).world,live)
    // No snapshots to mask a deep stack in a background housing decision.
    // A cancelled jump cannot replace this world or another world.
    for offset in 0..<6 {
        let old=ReplayJump(replay,live.tick-offset)
        old.cancel()
        Study.require(old.result(in:a.id,wait:true)==nil)
    }
    let last=ReplayJump(replay,live.tick)
    Study.require(last.result(in:UUID())==nil)
    Study.require((0...100).contains(last.progressPercent))
    try Test.same(Study.value(last.result(in:a.id,wait:true)).world,live)
    Study.require(last.progressPercent==100)

    // Same person, same environment. Only the concern, ambition or
    // affinity is changed. No random samples go into personalErrand.
    var w=live
    w.rain=false;w.hazards=[];w.council=nil
    let actors=w.people.indices.filter{w.people[$0].identity != nil}
    let j=actors[0],k=actors[1],h=actors[2]
    let id=Study.value(w.people[j].identity),one=Study.value(w.people[k].identity),two=Study.value(w.people[h].identity)
    for i in actors {
        w.people[i].p=P(22,20);w.people[i].goal=w.people[i].p;w.people[i].intent="休息"
        w.people[i].pace=0;w.people[i].detour=nil;w.people[i].passage=nil
        w.people[i].hunger=0.1;w.people[i].thirst=0.1;w.people[i].atCup=nil
        w.people[i].visitID=nil;w.people[i].nearSince=nil
        w.people[i].flee=0;w.people[i].assignment=nil;w.people[i].trip=nil;w.people[i].crossing=nil
    }
    w.people[j].p=P(7,0);w.people[k].p=P(9,0);w.people[h].p=P(10,0)
    w.people[j].hunger=0.1;w.people[j].thirst=0.1
    while ((w.tick*37+id*19+w.day*7)%101)>12 {w.tick+=1}
    let p=w.people[j]
    var m=line.members[id]
    m.life=ResidentLife(goal:.water,motive:.caution,day:w.day,target:20)
    let priority=w.personalErrand(p,j,m,m.home,2,nil)
    Study.require(priority?.0=="水場の見回り")
    var checking=w
    checking.lineage?.members[id]=m
    var atTap=p
    atTap.goal=Study.value(priority).1
    atTap.p=atTap.goal
    atTap.intent="水飲み"
    checking.recordPractice(atTap)
    Study.require(checking.lineage?.members[id].life?.progress==0)
    atTap.intent="水場の見回り"
    checking.recordPractice(atTap)
    Study.require(checking.lineage?.members[id].life?.progress==1)
    // Exercise World.decide, not just the ranking helper. On the same
    // policy draw a different aim must change an actual route. A visitor
    // with an unmet need still takes care of that need first.
    var choices=0
    for trial in 1...40 {
        var water=checking
        water.rng=RNG(seed:UInt64(trial))
        var fields=water
        fields.lineage?.members[id].life?.goal = .fields
        var first=p,second=p
        water.decide(&first,j)
        fields.decide(&second,j)
        if first.intent=="水場の見回り" {
            Study.require(second.intent=="畑仕事" && first.goal != second.goal)
            Study.require(water.rng.seed==fields.rng.seed)
            choices+=1
        }
    }
    Study.require(choices>0)
    lifeStreetCorners(w,j)
    m.life?.goal = .fields
    Study.require(w.personalErrand(p,j,m,m.home,2,nil)?.0=="畑仕事")
    m.life?.remember(.alone,w.tick,w.day)
    Study.require(w.personalErrand(p,j,m,m.home,2,nil)?.0=="交流")
    Study.require(w.companionForVisit(p,m,family:false)?.identity==one)
    m.life?.remember(.receivedMeal,w.tick,w.day,other:two)
    // Let somebody else have a turn on the day of the handover. A day
    // later the person who helped is favoured over the nearer stranger.
    Study.require(w.companionForVisit(p,m,family:false)?.identity==one)
    w.season?.elapsed+=Season.day
    Study.require(w.companionForVisit(p,m,family:false)?.identity==two)
    var needy=p;needy.thirst=0.92
    Study.require(w.lifePriority(needy,m,2)==nil)
    needy=p;needy.flee=w.tick+1
    Study.require(w.lifePriority(needy,m,2)==nil)
    Study.require(w.lifePriority(p,m,0)==nil && w.lifePriority(p,m,1)==nil)
    w.rain=true;Study.require(w.lifePriority(p,m,2)==nil);w.rain=false

    // No progress in transit or at a site that does not exist. Once at
    // a real field, a day counts exactly once at any speed.
    var worker=p
    var learner=ResidentLife(goal:.fields,motive:.curious,day:w.day,target:2)
    learner.remember(.continued,w.tick,w.day)
    w.lineage?.members[id].life=learner
    worker.intent="畑仕事";worker.goal=w.entrance(Study.value(w.lots.firstIndex{$0.use == .farm}))
    worker.p=worker.goal+P(0,4)
    w.recordPractice(worker)
    Study.require(w.lineage?.members[id].life?.progress==0)
    worker.p=worker.goal
    for _ in 0..<100 {w.recordPractice(worker)}
    Study.require(w.lineage?.members[id].life?.progress==1)
    let then=w.day
    w.season?.elapsed+=Season.day
    w.recordPractice(worker)
    let result=Study.value(w.lineage?.members[id].life)
    Study.require(result.achieved==1 && result.progress==2 && result.mood == .pride)
    Study.require(result.experience[LifeGoal.fields.rawValue]==2 && result.lastPractice==then+1)
    for _ in 0..<8 {w.season?.elapsed+=Season.day;w.dailyLives()}
    Study.require(w.lineage?.members[id].life?.goal != .fields)
    Study.require(w.lineage?.members[id].life?.achieved==1)

    var long=ResidentLife(goal:.water,motive:.caution,day:1,target:24)
    long.remember(.arrived,1,1)
    long.remember(.receivedWater,3,3,other:one)
    long.remember(.married,4,4,other:two)
    for i in 5...111 {long.remember(.declined,i,i,other:two)}
    Study.require(long.memories.count==ResidentLife.memoryLimit && long.memories[0].kind == .arrived)
    Study.require(long.memories.contains{$0.kind == .married})
    Study.require(long.lastExchange(with:one)?.kind == .receivedWater)
    long.remember(.bereaved,112,112,other:two)
    long.remember(.met,113,113,other:one)
    Study.require(long.mood == .sadness && long.feeling == .bereaved)
    for d in 113...188 {long.fade(d,m.personality)}
    Study.require(long.mood == .calm && long.strength==0 && long.feeling==nil)

    var purpose=ResidentLife(goal:.fields,motive:.curious,day:100,target:27)
    purpose.remember(.arrived,1,100)
    for period in [0,2,4,5] {
        for index in 0..<purpose.purpose.days {
            let d=100+365*period+index
            // Doing two different things in one day counts only once.
            purpose.practice(.fields,d,d);purpose.practice(.water,d,d)
            Study.require(purpose.yearDays==index+1)
        }
        let next=100+365*(period+1)
        purpose.newYear(next)
        Study.require(purpose.yearDays==0)
        if period==2 {Study.require(purpose.purposeYears==2 && purpose.purposeFraction<1)}
    }
    Study.require(purpose.purposeYears==4 && purpose.purposeFraction==1)
    for t in 3000...3100 {purpose.remember(.practiced,t,t,aim:.fields)}
    Study.require(purpose.memories.filter{$0.kind == .fulfilled}.count==1)
    let milestone=Study.value(purpose.memories.first{$0.kind == .fulfilled})
    Study.require(milestone.purpose == .food && milestone.day==100+365*4+purpose.purpose.days-1)

    // A local impact must affect the actual family. Looking at the result
    // does not change the original world and cannot leak into an earlier tick.
    let plot=line.members[id].home
    Study.require(plot>=0)
    a.advanceCalendar(Season.pulse)
    let before=a.world
    a.inject(3,a.world.site(plot))
    Study.require(a.world.lineage?.members[id].life?.memories.contains{$0.kind == .lostHome && $0.lot==plot}==true)
    Study.require(a.world.validResidentLives)
    try Test.same(a.past(live.tick).world,live)
    try Test.same(a.past(before.tick).world,a.world)
    let invalid:[(inout ResidentLife)->Void]=[
        {$0.target = -1},{$0.progress=$0.target+1},{$0.experience=[]},{$0.practicedOn=[]},
        {$0.lastContact=Int.max},{$0.address=Int.max},{$0.memories[0].tick=Int.max},
        {$0.memories[0].other=id},{$0.memories.removeAll()},{$0.bonds=[LifeBond(other:id,trust:3,tick:1,day:1)]},
        {$0.mood = .joy;$0.strength=0},
        {$0.mood = .joy;$0.feeling = .lostHome;$0.strength=17},
        {$0.mood = .sadness;$0.feeling = .turnedDown;$0.strength=100},
        {$0.mood = .worry;$0.feeling = .changedGoal;$0.strength=17},{$0.goalSince = -1},{$0.memories[0].day=0},
        {$0.yearDays=Int.max},{$0.purposeYears = -1},{$0.lastContribution=Int.max},
        {$0.purposeSince=Int.min},{$0.feelingTick=Int.max}
    ]
    for damage in invalid {
        var bad=live
        damage(&bad.lineage!.members[id].life!)
        Study.require(!bad.validResidentLives)
    }
    var duplicate=live
    duplicate.people[j].identity=duplicate.people[k].identity
    Study.require(!duplicate.validResidentLives)
    duplicate.people.remove(at:j)
    Study.require(!duplicate.validResidentLives)
    print("LIFE_OK",live.day,"residents",line.members.count,"goals",Set(lives.map{$0.goal}).count,"different routes",choices,
          "earned",lives.map{$0.achieved}.reduce(0,+),"malformed",invalid.count)
}

private func lifeStreetCorners(_ input:World,_ j:Int) {
    // An intermediate corner used to count as an arrival before turning
    // along the river. Cover both stopping radii and mirrored approaches.
    for sign:Float in [-1,1] {
        for gift in [false,true] {
            var w=input
            w.era=2
            w.season?.span=1
            w.tick=14_410
            w.gifts=gift ? [Event(tick:w.tick,kind:1,p:P(24,20))]:[]
            for i in w.people.indices {
                w.people[i].next=w.tick+440
                w.people[i].p=P(17,20)
                w.people[i].goal=w.people[i].p
            }
            let start=P(sign*(gift ? 4.205:4.0888715),-0.06556829)
            w.people[j].p=start
            w.people[j].goal=P(sign*8.057432,11.39)
            w.people[j].pace=0
            w.people[j].intent="お使い"
            w.people[j].atCup=nil
            var old=w
            old.socialStart=nil
            old.lifeStart=nil
            for i in old.lineage!.members.indices {old.lineage?.members[i].life=nil}
            for _ in 0..<65 {
                let p=w.people[j].p
                w.step()
                old.step()
                Study.require(Walkway.clear(w.people[j].p))
                Study.require(distance(w.people[j].p,p)<0.17,"jump \(p) -> \(w.people[j].p) gift=\(gift)")
            }
            Study.require(old.people[j].p==start && w.people[j].p.y>4,"old \(old.people[j].p) -> new \(w.people[j].p)")
        }
    }
}

// Annual save + resume from the recorded calendar. Optional longer runs also
// verify that a departed resident's final memories cannot change afterwards.
func lifeYears() throws {
    let args=CommandLine.arguments
    func option(_ key:String)->String? {
        guard let i=args.firstIndex(of:key),args.indices.contains(i+1) else {return nil}
        return args[i+1]
    }
    let north=args.contains("--north"),summer=args.contains("--summer")
    let seed=option("--seed").flatMap{UInt64($0)} ?? 81
    let years=option("--life-years").flatMap{Int($0)} ?? 5
    Study.require((1...120).contains(years))
    let dir=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer {try? FileManager.default.removeItem(at:dir)}
    let store=Store(url:dir.appendingPathComponent("life.plist"))
    let mountain=args.contains("--mountain")
    var a=mountain ? Archive.natural(seed:seed,at:Date(timeIntervalSince1970:summer ? 1_781_413_200:1_797_224_400),
        zone:TimeZone(secondsFromGMT:32400)!):lifeVillage(north,seed,summer)
    if mountain {print("mountain",seed,"summer",summer)}
    var endings=[Int:ResidentLife]()
    var starts=[Int:LifeMemory](),goals=Set<LifeGoal>(),moods=Set<LifeMood>()
    var old=[Int:LifeGoal](),changes=0,retirements=0
    print("cohort,seed,north,summer,year,pop,born,dead,gen,goals,moods,changes,achieved,active,kin,bonds,foodLow,waterLow,empty,bytes,sec")
    for year in 1...years {
        var foodLow=0,waterLow=0,empty=0
        let t=Date()
        for n in 1...365 {
            a.advanceCalendar(Season.day,reset:false)
            let w=a.world
            guard let line=w.lineage else {continue}
            if w.water<10 {waterLow+=1}
            if w.water<=0 {empty+=1}
            if w.food<10 {foodLow+=1}
            if n%7==0 || n==365 {
                Study.require(w.validResidentLives,"day \(w.day)")
                for m in line.members {
                    let l=Study.value(m.life)
                    let first=Study.value(l.memories.first)
                    if let start=starts[m.id] {Study.require(start==first)}
                    else {
                        Study.require(first.kind==(m.parents.isEmpty ? .arrived:.born))
                        starts[m.id]=first
                    }
                    if !m.parents.isEmpty {
                        for parent in m.parents {
                            let ancestor=Study.value(line.members[parent].life)
                            Study.require(Study.value(ancestor.memories.first).tick<=first.tick)
                            Study.require(!l.memories.contains{$0.kind == .childBorn && $0.other==m.id})
                        }
                    }
                    if let prior=endings[m.id] {Study.require(l==prior)}
                    if !m.alive {endings[m.id]=l;continue}
                    if let prior=old[m.id],prior != l.goal {changes+=1}
                    old[m.id]=l.goal
                    goals.insert(l.goal);moods.insert(l.mood)
                    Study.require(l.bonds.count<=ResidentLife.bondLimit && l.memories.count<=ResidentLife.memoryLimit)
                }
            }
        }
        a.setInterval(1)
        Study.require(a.validClock)
        let line=Study.value(a.world.lineage)
        let living=line.members.filter{$0.alive}
        let lives=living.compactMap{$0.life}
        Study.require(living.count==a.world.population && lives.count==living.count)
        let achieved=line.members.reduce(0){$0+($1.life?.achieved ?? 0)}
        let active=lives.filter{$0.experience.contains(where:{$0>0})}.count
        let bonds=lives.reduce(0){$0+$1.bonds.count}
        let kin=living.filter{!$0.children.isEmpty || $0.partner != nil}.count
        let born=line.members.filter{!$0.parents.isEmpty}.count
        let fulfilled=line.members.compactMap{$0.life}.filter{$0.purposeYears>=3}.count
        let distinct=Set(lives.map{$0.purpose}).count
        print("life_milestones",year,"fulfilled",fulfilled,"total",line.members.count,
              "purposes",distinct,"active",active,"bonds",bonds)
        let generation=Study.value(line.members.map{$0.generation}.max())
        try store.save(&a)
        let size=try Data(contentsOf:store.url).count
        let restored=try store.load()
        let cap=Archive.replayPointLimit(records:a.world.ecology.stock?.family.count ?? 0,lives:true)
        Study.require(restored.snapshots.count<=cap && restored.snapshots.first?.world.tick==600)
        try Test.same(restored.world,a.world)
        try Test.same(restored.past(a.world.tick).world,a.world)
        a=restored
        if year==1 || year==years || retirements != endings.count {
            for m in living.prefix(4) {
                let life=Study.value(m.life)
                let at=Study.value(life.memories.first)
                let past=a.past(at.tick).world
                Study.require(past.lineage?.members[m.id].life?.memories.first==at)
            }
        }
        retirements=endings.count
        let clock=String(format:"%.3f",Date().timeIntervalSince(t))
        print("cohort,\(seed),\(north),\(summer),\(year),\(living.count),\(born),\(endings.count),\(generation),\(goals.count),\(moods.count),\(changes),\(achieved),\(active),\(kin),\(bonds),\(foodLow),\(waterLow),\(empty),\(size),\(clock)")
        fflush(stdout)
    }
    Study.require(!starts.isEmpty && goals.count>=3 && moods.count>=3 && changes>0)
    let w=a.world
    for m in Study.value(w.lineage).members.prefix(8) {
        let l=Study.value(m.life)
        print("life",m.id,m.name,"born",m.born,"alive",m.alive,l.goal.label,l.progress,l.target,
              "achieved",l.achieved,l.mood.label,l.experience,"bonds",l.bonds.count,
              "purpose",l.purpose.label,l.purposeYears,l.yearDays)
    }
    print("LIFE_YEARS_OK",seed,years,"lives",starts.count,"retained",endings.count)
}
