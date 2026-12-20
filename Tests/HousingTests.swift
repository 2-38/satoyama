import Foundation
import simd

/// A normal calendar, with no forced era, gifts, edits to population or changes to the weather.
func housingTests() throws {
    let start=Date(timeIntervalSince1970:1_797_224_400)
    let zone=TimeZone(secondsFromGMT:9*3600)!
    let region=Region.japan(false)
    var setting=Setting()
    setting.coastline=true
    setting.terrain=1
    setting.latitude=region.lat
    setting.climate=region.climate
    setting.altitude=Float(region.heights.reduce(0){$0+max($1,0)})/Float(region.heights.count)
    var town=Archive.natural(seed:81,setting:setting,region:region,at:start,zone:zone)
    try checkInheritedTown(town)
    let root=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer {try? FileManager.default.removeItem(at:root)}
    let store=Store(url:root.appendingPathComponent("work.plist"))
    var starts=0,completed=0,tiled=false,checked=false,apartment=false
    var styles=Set<Int>()
    var halfway:World?
    for d in 1...440 {
        let previous=town.world
        town.resume(at:CivilOrigin.instant(start)+d*Season.day)
        let w=town.world
        let clock=Study.value(w.season)
        Study.require(w.validHousingState && town.validClock,"invalid housing day \(w.day)")
        Study.require(w.lots.filter{$0.renewal != nil}.count<=1 && !w.lots.contains{$0.use == .tower || $0.plan == .tower})
        if let first=clock.camp,clock.settled != nil {
            Study.require(w.homeStyle(at:first) == .thatch && w.lots[first].renewal==nil)
            Study.require(w.housingLabel(first)?.contains("最初の家")==true)
        }
        for j in w.lots.indices {
            let lot=w.lots[j],old=previous.lots[j]
            if lot.plan == .home && old.key==0 {
                Study.require(lot.homeStyle==w.newHomeStyle(at:j))
                if w.era>=1 {Study.require(lot.homeStyle != .thatch);tiled=true}
            }
            if let r=lot.renewal {
                Study.require(w.lots.allSatisfy{$0.work==0} && w.housing==previous.housing && lot.use == .home)
                Study.require(w.ecology.nesting?.nests.contains{$0.lot==j} != true)
                Study.require(w.housingLabel(j)?.contains("建て替え")==true)
                let visible=r.progress<0.5 ? w.homeStyle(at:j):r.target
                Study.require(w.visibleHomeStyle(at:j)==visible)
                if old.renewal==nil {
                    starts+=1
                    Study.require(r.days==r.remaining && old.use == .home)
                    Study.require(town.history.contains{$0.category==1 && $0.title.contains("#\(j+1) ") &&
                        $0.title.contains("建て替えが始まり") && $0.day==w.day})
                } else {
                    Study.require(Study.value(old.renewal).remaining==r.remaining+1)
                }
                if r.target == .twoStorey && r.remaining*2==r.days && halfway==nil {
                    // Replaying this tick also applies the next day's speed
                    // command. Save at precisely that point in the command stream.
                    town.setInterval(Season.pulse)
                    let mid=town.world
                    halfway=mid
                    try store.save(&town)
                    town=try store.load()
                    try Test.same(mid,town.world)
                    var replay=town
                    replay.snapshots=[]
                    try Test.same(mid,replay.past(mid.tick).world)
                    var interrupted=town
                    interrupted.inject(3,w.site(j))
                    Study.require(interrupted.world.lots[j].renewal==nil && interrupted.world.lots[j].damage>0)
                    Study.require(interrupted.world.lots[j].homeSince==nil && interrupted.validClock)
                    interrupted.advanceCalendar(14*Season.day)
                    Study.require(!interrupted.history.contains{$0.tick>w.tick && $0.title.contains("建て替えました")})
                    Study.require(interrupted.validClock)
                    try Test.same(interrupted.past(interrupted.world.tick).world,interrupted.world)
                }
            } else if let finished=old.renewal {
                completed+=1
                styles.insert(finished.target.rawValue)
                Study.require(lot.homeStyle==finished.target && lot.homeSince==clock.days && finished.remaining==1)
                Study.require(w.housing==previous.housing && !Study.value(w.housingLabel(j)).contains("建て替え"))
                Study.require(town.history.contains{$0.category==1 && $0.title.contains("#\(j+1) ") &&
                    $0.title.contains("建て替えました") && $0.day==w.day})
            }
            if lot.plan == .flat && old.key==0 {
                Study.require(!checked && w.population>=26 && w.housing-w.population<=2)
                Study.require(w.era==4 && clock.days>=356 && (clock.crowdedDays ?? 0)>=14)
                Study.require(w.lots.indices.filter{w.lots[$0].use.beds>0}.allSatisfy{address in
                    w.people.contains{w.resident($0)?.home==address}
                })
                Study.require(town.history.contains{$0.title.contains("三階建ての集合住宅に着工") && $0.day==w.day})
                checkDemand(w,site:j)
                checkConstructionCrew(w,site:j)
                checkHouseholdMoves(w)
                checked=true
            }
            if lot.use == .flat && old.plan == .flat {
                Study.require(!apartment && clock.highRise==clock.days && clock.days>=365)
                Study.require(town.firstBuildingNews?.title==Archive.firstApartment && w.housing==previous.housing+10)
                Study.require(w.people.contains{w.resident($0)?.home==j})
                apartment=true
            }
        }
    }
    let sample=Study.value(halfway)
    Study.require(checked && apartment && tiled && completed>=3 && starts==completed)
    Study.require(styles==Set([HomeStyle.tile,.modern,.twoStorey].map{$0.rawValue}))
    town.snapshots=[]
    try Test.same(sample,town.past(sample.tick).world)
    try Test.same(town.world,town.past(town.world.tick).world)
    print("Housing OK",completed,"renewals, first apartment day",Study.value(town.world.season?.highRise)+1,
          "occupied, damage, demand, full replay and mid-project save")
}

// At the very same date, a little spare capacity or a short-lived squeeze
// must postpone construction. A second block has stronger requirements.
private func checkDemand(_ sample:World,site:Int) {
    var town=sample
    town.lots[site]=Lot()
    var s=Study.value(town.season)
    s.crowdedDays=0
    for _ in 1...13 {Study.require(town.residentialProject(&s,ample:true)==nil)}
    Study.require(town.residentialProject(&s,ample:true) == .flat)
    Study.require(town.residentialProject(&s,ample:false)==nil && s.crowdedDays==0)
    town.lots[site]=Lot(use:.home,homeStyle:.modern)
    for _ in 1...40 {Study.require(town.residentialProject(&s,ample:true)==nil)}
    Study.require(s.crowdedDays==0)
    town.lots[site]=Lot(use:.flat)
    s.highRise=s.days
    var line=Study.value(town.lineage)
    while town.population<35 {
        let id=line.register(town.familyTime,site,"転入")
        town.people.append(Person(species:0,p:town.site(site),goal:town.site(site),identity:id))
        town.population+=1
    }
    town.lineage=line
    for _ in 1...30 {Study.require(town.residentialProject(&s,ample:true)==nil)}
    s.elapsed+=90*Season.day
    s.crowdedDays=0
    for _ in 1...29 {Study.require(town.residentialProject(&s,ample:true)==nil)}
    Study.require(town.residentialProject(&s,ample:true) == .tower)
    let next=Study.value(town.chooseLand(.tower,around:s.camp))
    Study.require((5...6).contains(Use.tower.floors(at:next)))
    Study.require(town.lots.indices.allSatisfy{j in
        town.lots[j].use != .home || town.homeStyle(at:j) != .thatch || distance(town.site(j),town.site(next))>=12
    })
    // With only tall designs available, build another three-storey block.
    let last=Study.value(town.lots.indices.first{town.lots[$0].key==0 && Use.tower.floors(at:$0)>6})
    for j in town.lots.indices where town.lots[j].key==0 && j != last {town.lots[j]=Lot(use:.farm)}
    Study.require(town.chooseLand(.tower,around:s.camp)==nil)
    town.season=s
    town.settle()
    Study.require(town.lots[last].plan == .flat)
}

private func checkConstructionCrew(_ sample:World,site:Int) {
    var town=sample
    for i in town.people.indices {town.people[i].intent="散歩"}
    let workers=town.people.indices.filter{town.people[$0].species==0}
    var posts=[P]()
    for i in workers.prefix(3) {
        let spot=Study.value(town.constructionPost(at:site,for:i))
        Study.require(posts.allSatisfy{distance($0,spot)>1.5})
        town.people[i].intent="普請"
        town.people[i].goal=town.sidewalk(town.people[i],i,spot)
        posts.append(spot)
    }
    Study.require(town.constructionPost(at:site,for:workers[3])==nil)
    town.finishConstruction(at:site)
    Study.require(workers.prefix(3).allSatisfy{town.people[$0].intent != "普請" && town.people[$0].next==town.tick})
    town.season?.housingVersion=nil
    Study.require(town.constructionPost(at:site,for:workers[0])==town.entrance(site))
}

private func checkInheritedTown(_ fresh:Archive)throws {
    // Reproduce the old schedule: several unused houses, plus a tower
    // already being built at the end of the first year.
    var inherited=fresh
    inherited.commands.removeAll{$0.kind==18 || $0.kind==19 || $0.kind==20}
    inherited.world.socialStart=nil
    inherited.world.lifeStart=nil
    inherited.lifePriorInactive=nil
    inherited.socialPriorInactive=nil
    inherited.dynamics=10
    inherited.world.season?.housingVersion=nil
    inherited.setInterval(Season.pulse)
    for _ in 0..<(365*80) {inherited.world.step()}
    inherited.setInterval(1)
    Study.require(inherited.validClock && inherited.world.housing>inherited.world.population)
    let old=inherited.world
    let tower=Study.value(old.lots.firstIndex{$0.plan == .tower})
    let cottages=old.lots.indices.filter{old.lots[$0].use == .home && old.homeStyle(at:$0) == .thatch}
    Study.require(cottages.count>1)
    inherited.forward()
    Study.require(inherited.dynamics==13 && inherited.world.lots[tower].work==old.lots[tower].work)
    Study.require(cottages.allSatisfy{inherited.world.homeStyle(at:$0) == .thatch})
    inherited.advanceCalendar(365*Season.day)
    let now=inherited.world
    Study.require(inherited.validClock && now.lots[tower].use == .tower)
    Study.require(now.lots.filter{$0.use == .tower || $0.use == .flat}.count==1)
    Study.require(cottages.contains{now.homeStyle(at:$0) == .modern} && cottages.contains{now.homeStyle(at:$0) == .twoStorey})
    Study.require(now.homeStyle(at:Study.value(now.season?.camp)) == .thatch)
    inherited.snapshots=[]
    try Test.same(old,inherited.past(old.tick).world)
    try Test.same(now,inherited.past(now.tick).world)
    print("v10 occupied village: existing tower kept, spare capacity used, original year replays exactly")
}

private func checkHouseholdMoves(_ sample:World) {
    var w=sample
    var line=Lineage()
    // Two families (3+2) in a cottage, two more (2+1) next door.
    // Only an exchange can make both cottages fit everyone.
    let families=[0,0,0,3,3,5,5,7]
    let a=0,b=1
    for (i,family) in families.enumerated() {
        let id=line.register(0,i<5 ? a:b,"試験")
        line.members[id].household=family
    }
    w.lineage=line
    w.lots[a]=Lot(use:.home,homeStyle:.tile)
    w.lots[b]=Lot(use:.home,homeStyle:.modern)
    w.people=[Person(species:1,p:.zero,goal:.zero,pet:Companion(id:1,born:0,female:true,keeper:0,home:a))]
    let occupied=w.shareAvailableHomes([a,b])
    Study.require(occupied[a]==4 && occupied[b]==4)
    let after=Study.value(w.lineage)
    for family in Set(families) {
        Study.require(Set(after.members.filter{$0.household==family}.map{$0.home}).count==1)
    }
    Study.require(after.members[0].home==b && w.people.first?.pet?.home==b)

    // A newborn takes a cottage to 5/4. Another has one free room but
    // cannot fit either family. First make space in a third cottage.
    let c=2
    w.lots[c]=Lot(use:.home,homeStyle:.tile)
    var village=Lineage()
    let households=[0,0,0,3,3,5,5,5,8,9,10,11]
    for (i,family) in households.enumerated() {
        let id=village.register(0,i<5 ? a:i<8 ? b:c,"試験")
        village.members[id].household=family
    }
    w.lineage=village
    let first=w.shareAvailableHomes([a,b,c])
    Study.require(first[a]==5 && first[b]==4 && first[c]==3)
    let settled=w.shareAvailableHomes([a,b,c])
    Study.require(settled[a]==4 && settled[b]==4 && settled[c]==4)
    let stable=Study.value(w.lineage).members.map{$0.home}
    for family in Set(households) {
        Study.require(Set(households.indices.filter{households[$0]==family}.map{stable[$0]}).count==1)
    }
    _=w.shareAvailableHomes([a,b,c])
    Study.require(Study.value(w.lineage).members.map{$0.home}==stable)
}
