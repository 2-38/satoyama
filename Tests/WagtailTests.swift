import Foundation
import simd

private func wagtailVillage(_ north:Bool=false,previous:Bool=false)->Archive {
    let region=Region.japan(north)
    var setting=Setting()
    setting.coastline=true;setting.terrain=north ? 2:1;setting.latitude=region.lat;setting.climate=region.climate
    setting.altitude=Float(region.heights.reduce(0){$0+max($1,0)})/Float(region.heights.count)
    let date=Date(timeIntervalSince1970:1_797_224_400),zone=TimeZone(secondsFromGMT:32400)!
    if !previous {return Archive.natural(seed:81,setting:setting,region:region,at:date,zone:zone)}
    setting.origin=CivilOrigin(date,zone)
    setting.sparrowVersion=1;setting.streetVersion=2
    var a=Archive(seed:81,setting:setting,region:region)
    a.lastWall=CivilOrigin.instant(date)
    a.startHouseholds();a.startHydrology();a.startWaterworks();a.startSparrowNesting()
    a.startHousing();a.startResidentLives()
    return a
}

// Keep the rock, food, random draws, animal positions and everything
// outside the two birds identical in the behavioural comparisons.
private func bankTrial(_ source:World)->World {
    var w=source
    w.people=[];w.ecology.animals=[]
    w.tick+=40
    var pair=Wagtails(start:Study.value(w.socialStart))
    for id in Wagtail.allCases {
        let i=id == .white ? 5:2
        let patch=WagtailSite.all[i],p=patch.feet(3)
        pair.scene[id]=WagtailPose(p:p,level:patch.level(p,w),yaw:patch.heading(3))
        pair.lives?[id]=WagtailMind(site:i,pause:3,at:w.tick)
    }
    w.wagtails=pair
    Study.require(w.validWagtails && Wagtail.white.present(w) && Wagtail.black.present(w))
    return w
}

private func beat(_ world:inout World) {
    let prior=Study.value(world.wagtails).scene
    world.tick+=1
    world.stepWagtails()
    Study.require(world.validWagtails)
    let next=Study.value(world.wagtails).scene
    for id in Wagtail.allCases {
        Study.require(distance(prior[id].p,next[id].p)<0.492 && abs(prior[id].level-next[id].level)<0.342)
    }
}

private func wagtailEncounters(_ source:World) {
    var eating=bankTrial(source)
    let p=Study.value(eating.wagtails).scene.white.p
    eating.wagtails?.lives?.white.pause=0
    for _ in 0..<4 {beat(&eating)}
    Study.require(eating.wagtails?.lives?.white.strike==5)
    var alarm=eating,empty=eating
    empty.wagtails?.scene.insects[5]=0
    beat(&empty)
    Study.require(empty.wagtails?.scene.insects[5]==0 && empty.wagtails?.lives?.white.learned[5].reward==0)
    beat(&eating)
    Study.require(eating.wagtails?.scene.insects[5]==2 && eating.wagtails?.scene.white.peck==1)
    Study.require(Study.value(eating.wagtails?.lives).white.learned[5].reward>0)
    let cat=p-P(1.16,0)
    alarm.people=[Person(species:2,p:cat,goal:p,heading:.pi/2,pace:1,pet:Companion(id:1,born:0,female:false))]
    var far=alarm
    far.people[0].trip=1
    beat(&far)
    Study.require(far.wagtails==eating.wagtails)
    var hungry=alarm
    hungry.wagtails?.lives?.black.hunger=0.8
    beat(&alarm);beat(&hungry)
    Study.require(alarm.wagtails?.scene.insects[5]==3 && alarm.wagtails?.lives?.white.strike==0)
    Study.require(alarm.wagtails?.lives?.white.action == .flush && alarm.wagtails?.lives?.black.airborne==false)
    Study.require(alarm.fieldReaction(slot:8)?.contains("猫")==true)
    Study.require(alarm.fieldWitness(alarm.people[0])?.contains("ハクセキレイ")==true)
    beat(&alarm);beat(&hungry)
    Study.require(alarm.wagtails?.lives?.black.action == .alarmed && alarm.wagtails?.lives?.black.airborne==true)
    Study.require(hungry.wagtails?.lives?.black.action == .alarmed && hungry.wagtails?.lives?.black.airborne==false)
    Study.require(alarm.wagtails?.lives?.black.encounters.isEmpty==true)
    let memory=Study.value(alarm.wagtails?.lives).white.encounters
    Study.require(memory.count==1 && memory[0].fear>0)
    var moved=alarm
    moved.people=[]
    beat(&moved)
    Study.require(moved.wagtails?.lives?.white.encounters.isEmpty==true && moved.wagtails?.lives?.white.subject==nil)

    // The same cat seen again from beyond the neutral flight radius.
    var recalled=bankTrial(source)
    recalled.tick+=100
    recalled.wagtails?.lives?.white.encounters=memory
    recalled.people=alarm.people
    recalled.people[0].p=p-P(2.77,0)
    var stranger=recalled
    stranger.people[0].pet?.id=2
    beat(&recalled);beat(&stranger)
    Study.require(recalled.wagtails?.lives?.white.action == .flush)
    Study.require(recalled.fieldReaction(slot:8)?.contains("前にも")==true)
    Study.require(stranger.wagtails?.lives?.white.airborne==false)
    Study.require(stranger.wagtails?.lives?.white.encounters.isEmpty==true)

    // A harmless pass has the opposite effect. Swapping only the actor
    // matters even though the outline and motion are exactly the same.
    var calm=bankTrial(source)
    calm.people=[Person(species:0,p:p-P(0,1.2),goal:p-P(0,3),heading:.pi,pace:1,identity:4)]
    beat(&calm)
    Study.require(Study.value(calm.wagtails?.lives).white.encounters[0].fear<0)
    beat(&calm)
    Study.require(calm.wagtails?.lives?.white.action != .tolerate)
    calm.tick+=100
    calm.people[0].p=p-P(0,0.80)
    var meal=calm
    meal.wagtails?.lives?.white.strike=5
    meal.wagtails?.lives?.white.pause=0
    meal.wagtails?.scene.white.peck=sin(5*Float.pi/8)
    var missed=meal
    missed.wagtails?.lives?.white.encounters=[]
    beat(&meal);beat(&missed)
    Study.require(meal.wagtails?.scene.insects[5]==2 && missed.wagtails?.scene.insects[5]==3)
    Study.require(meal.fieldReaction(slot:8)?.contains("人のそば")==true)
    Study.require(meal.fieldWitness(meal.people[0])?.contains("虫を捕らえた")==true)
    var fresh=calm
    fresh.people[0].identity=5
    beat(&calm);beat(&fresh)
    Study.require(calm.wagtails?.lives?.white.action == .tolerate && calm.wagtails?.lives?.white.airborne==false)
    Study.require(fresh.wagtails?.lives?.white.action == .flush)
    Study.require(calm.fieldWitness(calm.people[0]) != nil && calm.fieldReaction(slot:7)==nil)
    var sparrow=bankTrial(source)
    sparrow.ecology.animals=[Critter(id:11,species:.sparrow,female:true,p:p-P(0,1),goal:p,born:0,
                                     flight:SparrowFlight(height:0.3,vertical:1.2,bank:0,spread:1))]
    beat(&sparrow)
    Study.require(sparrow.wagtails?.lives?.white.action == .flush && sparrow.fieldWitness(sparrow.ecology.animals[0]) != nil)
    print("wagtails interrupted catch, cat recognition, calm pass, sparrow, hunger and alarm relay")
}

private func wagtailForaging(_ source:World) {
    var w=bankTrial(source)
    var travel=0,changed=0,meals=0,yielded=0
    for _ in 0..<1700 {
        var blank=w
        for id in Wagtail.allCases {
            blank.wagtails?.lives?[id].learned=Array(repeating:GroundExperience(),count:WagtailSite.all.count)
        }
        let prior=Study.value(w.wagtails)
        beat(&w);beat(&blank)
        let pair=Study.value(w.wagtails)
        for id in Wagtail.allCases {
            let pose=pair.scene[id],brain=Study.value(pair.lives)[id]
            if brain.airborne {travel+=1}
            if brain.at==w.tick {
                if brain.action == .catchFly {
                    let old=prior.scene.insects[brain.site]
                    let food=WagtailSite.all[brain.site].insect(old)
                    let bill=pose.p+0.05*P(sin(pose.yaw),cos(pose.yaw))
                    Study.require(old>0 && pair.scene.insects[brain.site]==old-1 && distance(bill,food)<0.003)
                    meals+=1
                }
                if brain.action == .yield {yielded+=1}
                if [.avoid,.waryPlace,.returnForFood].contains(brain.action) {
                    Study.require(blank.wagtails?.lives?[id].site != brain.site)
                    changed+=1
                }
            }
        }
        Study.require(distance(pair.scene.white.p,pair.scene.black.p)>0.35 ||
                      abs(pair.scene.white.level-pair.scene.black.level)>0.2)
    }
    Study.require(travel>200 && meals>10 && changed>1 && yielded>0)
    print("wagtails offscreen",travel,"airborne poses",meals,"contacts",changed,"experienced choices",yielded,"yields")
}


// A feeding neighbour can be displaced, but cannot lose an insect to a
// remote bird. It must first be approached and the visitor must land.
private func wagtailCompetition(_ source:World) {
    var trial=bankTrial(source)
    trial.wagtails?.lives?.white.pause=0
    for _ in 0..<4 {beat(&trial)}
    trial.wagtails?.lives?.black.strike=0
    trial.wagtails?.lives?.black.pause=0
    trial.wagtails?.scene.black.peck=0
    trial.wagtails?.scene.insects[2]=0
    var chase:World?
    for step in 0..<16 {
        var active=trial
        active.tick+=step
        beat(&active)
        if active.wagtails?.lives?.black.action == .chase {chase=active;break}
    }
    var w=Study.value(chase)
    Study.require(w.wagtails?.scene.insects[5]==2 && w.wagtails?.lives?.black.site==5)
    var yield=false,second=false
    for _ in 0..<60 {
        beat(&w)
        let minds=Study.value(w.wagtails?.lives)
        if minds.white.action == .yield {yield=true}
        if minds.black.action == .catchFly && minds.black.at==w.tick {
            Study.require(minds.black.site==5 && !minds.black.airborne && minds.white.learned[5].displaced>0.25)
            Study.require(w.wagtails?.scene.insects[5]==1 && yield)
            second=true
            break
        }
    }
    Study.require(second)
    // Same future destination, different visible approach headings.
    var averted=bankTrial(source)
    let p=Study.value(averted.wagtails).scene.white.p
    averted.wagtails?.lives?.black=WagtailMind(site:5,airborne:true,at:averted.tick)
    averted.wagtails?.scene.black=WagtailPose(p:p+P(1.2,0),level:2.2,yaw:.pi/2,spread:1)
    var inbound=averted
    inbound.wagtails?.scene.black.yaw = -.pi/2
    beat(&averted);beat(&inbound)
    Study.require(averted.wagtails?.lives?.white.action != .yield && inbound.wagtails?.lives?.white.action == .yield)
    print("wagtails landed competition and visible approach")
}

private func wagtailTimeLapse()throws {
    var a=wagtailVillage()
    var returning=bankTrial(a.world)
    returning.setting.origin?.time=0
    returning.wagtails?.lives?.white.learned[2].reward=0.6
    var unsafe=returning,unknown=returning
    unsafe.wagtails?.lives?.white.learned[2].risk=0.6
    unknown.wagtails?.lives?.white.learned[2].reward=0
    beat(&returning);beat(&unsafe);beat(&unknown)
    Study.require(returning.wagtails?.lives?.white.site==2 && unsafe.wagtails?.lives?.white.site==0)
    Study.require(unknown.wagtails?.lives?.white.site==0 && returning.wagtails?.lives?.white.action == .roost)

    a.setInterval(Season.pulse)
    var away=0,night=0
    for _ in 0..<(30*Season.day/Season.pulse) {
        a.forward()
        let w=a.world
        let minds=Study.value(w.wagtails?.lives)
        Study.require(w.validWagtails)
        for id in Wagtail.allCases {
            let b=minds[id]
            if !id.present(w) {
                Study.require(b.action == .roost && w.fieldReaction(slot:id.rawValue)==nil)
                night+=1
            } else if b.at==w.tick && b.action == .catchFly && b.site != id.home {
                Study.require(w.wagtails?.scene[id].peck==1 && !b.airborne)
                away+=1
            }
        }
    }
    Study.require(away>0 && night>0 && a.validClock)
    a.snapshots=[]
    try Test.same(a.world,a.past(a.world.tick).world)
    print("wagtails 30 days",night,"out of sight",away,"meals beyond home rocks")
}

private func wagtailChronicle()throws {
    var a=wagtailVillage(previous:true)
    for _ in 0..<47 {a.world.step()}
    let previous=a.world
    Study.require(a.dynamics==12 && a.validClock && previous.wagtails==nil)
    a.forward()
    let boundary=a.world
    Study.require(a.dynamics==13 && a.validClock && boundary.socialStart==boundary.tick && boundary.wagtails==nil)
    a.forward()
    Study.require(a.validClock && a.world.wagtails?.lives != nil)
    a.advanceCalendar(Season.day*2)
    for _ in 0..<236 {a.forward()}
    let live=a.world
    for _ in 0..<143 {a.forward()}
    let data=try PropertyListEncoder().encode(a)
    var b=try PropertyListDecoder().decode(Archive.self,from:data)
    Study.require(b.validClock)
    b.snapshots=[]
    for moment in [previous,boundary,live,a.world] {try Test.same(b.past(moment.tick).world,moment)}
    for _ in 0..<60 {a.forward();b.forward()}
    try Test.same(a.world,b.world)
    let active=Study.value(b.world.wagtails)
    func reject(_ damage:(inout Wagtails)->Void) {
        var invalid=active
        damage(&invalid)
        var broken=b
        broken.world.wagtails=invalid
        Study.require(!broken.validClock)
        broken.snapshots=[Snapshot(world:broken.world,count:broken.commands.count)]
        broken.world=b.world
        Study.require(!broken.validClock)
        broken.migration=broken.snapshots[0];broken.snapshots=[]
        Study.require(!broken.validClock)
    }
    reject{$0.scene.insects[0]=4}
    reject{$0.scene.white.level = .nan}
    reject{$0.lives=nil}
    reject{$0.lives?.renewal=[]}
    reject{$0.lives?.black.site=99}
    reject{$0.lives?.white.learned.removeLast()}
    reject{$0.lives?.white.learned[2].depleted=Int.max}
    reject{$0.lives?.white.hunger=1.1}
    reject{$0.lives?.white.action = .flush;$0.lives?.white.subject=nil}
    reject{$0.lives?.black.encounters=[BankEncounter(actor:BankVisitor(Person(species:0,p:.zero,goal:.zero,identity:Int.max))!,at:live.tick,fear:0)]}
    b.world.wagtails=nil
    Study.require(!b.validClock)
    for var other in [Archive(seed:81),wagtailVillage(true),Archive.natural(seed:81)] {
        for _ in 0..<100 {other.forward()}
        Study.require(other.validClock && other.world.wagtails==nil)
        other.world.wagtails=active
        Study.require(!other.validClock)
    }
    print("wagtails v12-13 replay at",previous.tick,boundary.tick,live.tick,"and",a.world.tick,"plus invalid snapshots")
}

func wagtailTests()throws {
    let w=wagtailVillage().world
    wagtailEncounters(w)
    wagtailCompetition(w)
    wagtailForaging(w)
    try wagtailTimeLapse()
    try wagtailChronicle()
}
