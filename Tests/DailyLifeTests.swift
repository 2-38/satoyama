import Foundation
import simd

private func dailyVillage(_ seed:UInt64=81)->Archive {
    let bay=Region.japan(false)
    var s=Setting()
    s.coastline=true;s.terrain=1;s.latitude=bay.lat;s.climate=bay.climate
    s.altitude=Float(bay.heights.reduce(0){$0+max($1,0)})/Float(bay.heights.count)
    return Archive.natural(seed:seed,setting:s,region:bay,at:Date(timeIntervalSince1970:1_797_224_400),
                           zone:TimeZone(secondsFromGMT:32400)!)
}

func dailyLifeTests()throws {
    var a=dailyVillage()
    Study.require(a.validClock && a.dynamics==13 && a.socialPriorInactive==[])
    Study.require(a.world.localWeekday==1 && a.world.socialStart==0)
    let n=a.commands.count
    a.startSocialLife()
    Study.require(a.commands.count==n && a.commands.last?.kind==20)
    a.advanceCalendar(109*Season.day)
    let live=a.world
    Study.require(live.validResidentLives && a.validClock)
    let members=Study.value(live.lineage).members
    Study.require(members.count>=3 && members.allSatisfy{$0.life?.continuity != nil})
    try rhythmTimes(live,members[0])
    try visitPairs(live)
    try streetCorners(live)
    apartmentEntrances()
    try entryStates(live)
    try householdRecovery(a)
    shelterChoices(live)
    movingInTogether(live)
    try feelingsAndPlans()
    try returningToPlans(live)
    try dailyHistory(a)
    try adoptionHistory()
    print("DAILY_LIFE_OK",members.count,"people",live.day,"day")
}

// At Hakodate (June start, seed 2), a newlywed occupied bed 5 of 4
// while their partner's apartment stood empty for the next three days.
// Reproduce the choice directly, without depending on the wedding date.
private func movingInTogether(_ live:World) {
    var w=live
    let cottage=1,tower=13,other=4
    w.lots=Array(repeating:Lot(),count:live.lots.count)
    w.lots[cottage]=Lot(use:.home);w.lots[tower]=Lot(use:.tower)
    let today=w.familyTime
    var start=Lineage()
    for j in [tower,cottage,cottage,cottage,cottage] {_=start.register(today,j,"試験")}
    w.people=[Person(species:1,p:.zero,goal:.zero,pet:Companion(id:0,born:0,female:true,keeper:1,home:cottage))]
    w.lineage=start;w.lifeStart=nil;w.beginResidentLives()
    start=Study.value(w.lineage)
    var line=start
    Study.require(w.formHousehold(1,with:0,&line,homes:[cottage,tower]))
    w.lineage=line;w.updateAddresses()
    let pair=Study.value(w.lineage).members
    Study.require(pair.prefix(2).allSatisfy{$0.home==tower && $0.household==1 && $0.life?.address==tower})
    Study.require(pair.dropFirst(2).allSatisfy{$0.home==cottage})
    Study.require(w.people.first?.pet?.home==tower)
    // Losing a partner does not detach a dependent child. With no room at
    // either home the family and its pet can move directly into a third one.
    line=start
    w.lots[tower]=Lot(use:.home);w.lots[other]=Lot(use:.home)
    _=line.register(today,tower,"出生",[0,2])
    for _ in 0..<2 {_=line.register(today,tower,"試験")}
    let all=[cottage,tower,other]
    var displaced=line
    displaced.members[1].life?.lostAddress=other
    Study.require(!w.formHousehold(1,with:0,&displaced,homes:all))
    Study.require(displaced.members[0].household==0 && displaced.members[1].home==cottage)
    Study.require(w.formHousehold(1,with:0,&line,homes:all))
    Study.require([0,1,5].allSatisfy{line.members[$0].household==1 && line.members[$0].home==other})
    Study.require(w.people.first?.pet?.home==other)
    // When there is room in either original house prefer the least
    // disruption, including children. Lot traversal must have no effect.
    line=start
    w.lots[cottage]=Lot(use:.flat)
    line.members[4].departed=today
    _=line.register(today,tower,"出生",[0,2])
    var reversed=line
    Study.require(w.formHousehold(1,with:0,&line,homes:all))
    Study.require(w.formHousehold(1,with:0,&reversed,homes:Array(all.reversed())))
    Study.require(line.members.map{$0.home}==reversed.members.map{$0.home})
    Study.require([0,1,5].allSatisfy{line.members[$0].home==tower})
    // The former household head has died. The surviving parent remains
    // with their minor child when the household acquires a new head.
    line.members[1].died=today
    Study.require(w.formHousehold(0,&line,homes:all))
    Study.require(line.members[5].household==0 && line.members[5].home==line.members[0].home)
}

private func adoptionHistory()throws {
    // A passer-by near a dog used to acquire it even if its keeper
    // was still in another street.
    var first=dailyVillage()
    first.setInterval(Season.pulse)
    for _ in 0..<16734 {first.forward()}
    let dog=Study.value(first.world.people.first{$0.pet?.id==6}?.pet)
    Study.require(dog.placed==nil && dog.keeper==1)
    var a=dailyVillage(11)
    a.setInterval(Season.pulse)
    var seen=false
    for _ in 0..<(80*400) {
        a.forward()
        let w=a.world
        guard let j=w.people.firstIndex(where:{$0.pet?.placed != nil}) else {continue}
        let pet=Study.value(w.people[j].pet),move=Study.value(pet.placed)
        let line=Study.value(w.lineage)
        let old=line.members[move.from],new=line.members[move.to]
        Study.require(a.validClock && pet.mother>0 && move.tick==w.tick && pet.keeper==new.id &&
                      pet.home==new.home && old.household != new.household && old.home != new.home)
        let elapsed=w.petTime-pet.born
        Study.require(elapsed>=(w.people[j].species==1 ? 84:98)*24 && elapsed<365*24)
        let before=a.past(w.tick-1).world
        let prior=Study.value(before.people.first{$0.pet?.id==pet.id}?.pet)
        Study.require(prior.placed==nil && prior.keeper==old.id && prior.mother==pet.mother && prior.father==pet.father)
        let i=Study.value(w.people.firstIndex{$0.identity==old.id})
        let k=Study.value(w.people.firstIndex{$0.identity==new.id})
        let giver=w.people[i],receiver=w.people[k],animal=w.people[j]
        Study.require([giver,receiver,animal].allSatisfy{$0.pace<0.2 && $0.passage==nil})
        Study.require(Walkway.visible(giver.p,animal.p,within:1.8) &&
                      Walkway.visible(giver.p,receiver.p,within:1.8) &&
                      Walkway.visible(receiver.p,animal.p))
        // Replay the decision at the end of the same step. A missing
        // participant, a busy person or a moving pet should preclude the move.
        var atScene=w
        atScene.people[j].pet?.placed=nil
        atScene.people[j].pet?.keeper=old.id
        atScene.people[j].pet?.home=old.home
        for test in 0...5 {
            var scene=atScene
            switch test {
            case 1: scene.people[i].p.x = -giver.p.x
            case 2: scene.people[i].intent="畑仕事"
            case 3: scene.people[k].pace=1
            case 4: scene.people[j].p.x = -animal.p.x
            case 5: scene.people[j].pace=1
            default: break
            }
            let locations=scene.people.map(\.p)
            scene.introduceCompanions()
            Study.require(scene.people[j].pet?.placed?.to==(test==0 ? new.id:nil))
            Study.require(scene.people.map(\.p)==locations)
        }
        for (who,other,kind) in [(old,new,LifeEvent.entrustedPet),(new,old,.welcomedPet)] {
            let life=Study.value(who.life)
            let i=Study.value(life.memories.firstIndex{$0.kind==kind && $0.companion==pet.id})
            let m=life.memories[i]
            Study.require(m.tick==w.tick && m.other==other.id && m.text(in:w).contains(other.name))
            Study.require(before.lineage?.members[who.id].life?.memories.contains(m)==false)
            var invalid=a
            invalid.world.lineage?.members[who.id].life?.memories[i].companion=nil
            Study.require(!invalid.validClock)
            invalid=a;invalid.world.lineage?.members[who.id].life?.memories[i].tick+=1
            Study.require(!invalid.validClock)
        }
        var invalid=a
        invalid.world.people[j].pet?.placed?.from=move.to
        Study.require(!invalid.validClock)
        invalid=a;invalid.world.people[j].pet?.placed=nil
        Study.require(!invalid.validClock)
        var copy=try PropertyListDecoder().decode(Archive.self,from:PropertyListEncoder().encode(a))
        Study.require(copy.validClock)
        copy.snapshots=[]
        try Test.same(copy.past(w.tick-1).world,before)
        try Test.same(copy.past(w.tick).world,w)
        a.advanceCalendar(5*Season.day)
        let later=Study.value(a.world.people.first{$0.pet?.id==pet.id}?.pet)
        Study.require(later.placed?.tick==move.tick && later.keeper==new.id && a.validClock)
        try petReminders(a.world,pet.id,old.id,new.id)
        print("pet household",w.day,pet.id,old.id,new.id,move.tick,"both memories, before and after OK")
        seen=true
        break
    }
    Study.require(seen,"a naturally rehomed young pet")
}

// Use the actual two records from the same litter. Only the locations
// and intervening feelings are controlled here so we can isolate each cue.
private func petReminders(_ w:World,_ animal:Int,_ giver:Int,_ host:Int)throws {
    var seen=w
    let before=seen
    let pet=Study.value(seen.people.firstIndex{$0.pet?.id==animal})
    let kind=seen.people[pet].species==1 ? "犬":"猫"
    let p=P(6,-1.24)
    seen.people[pet].p=p
    seen.people[pet].passage=nil
    for id in [giver,host] {
        let j=Study.value(seen.people.firstIndex{$0.identity==id})
        seen.people[j].p=p+P(0.7,0)
        seen.people[j].passage=nil
        seen.people[j].nearSince=nil
        var life=Study.value(w.lineage?.members[id].life)
        life.bonds=[]
        life.memories.removeAll{$0.kind.exchange}
        life.feelingTick=0
        life.continuity?.other=nil
        seen.lineage?.members[id].life=life
    }
    let line=Study.value(seen.lineage)
    var leads=Set<String>()
    for (i,j) in [(giver,host),(host,giver)] {
        let speaker=line.members[i],listener=line.members[j]
        let cue=Study.value(seen.earlierExperience(speaker))
        Study.require(cue.cue=="そばの"+kind && cue.record.companion==animal && cue.record.other==j)
        let voices=Study.value(seen.talkVoices(speaker,listener))
        let topic=Study.value(voices.companion)
        Study.require(topic.formerKeeper==(i==giver) && topic.id==animal && topic.lead.contains(kind))
        leads.insert(topic.lead)
        var talk=Meeting(started:w.tick,helper:j,receiver:i,site:p,text:"散歩",rendezvous:800,voices:voices)
        let words=Study.value(talk.personalLine(first:true,agree:false))
        Study.require(words.hasPrefix(topic.lead) && talk.accepts(words,true,false))
        Study.require(!talk.accepts(topic.lead+"あの子は元気だね。夕方に散歩しない？",true,false))
        let data=try PropertyListEncoder().encode(talk)
        let copy=try PropertyListDecoder().decode(Meeting.self,from:data)
        Study.require(copy.voices==nil)
        var lost=listener
        lost.life?.memories.removeAll{$0.companion==animal}
        talk.voices=seen.talkVoices(speaker,lost)
        Study.require(talk.voices?.companion==nil && !talk.accepts(words,true,false))
        var away=seen
        away.people[pet].p=P(-6,-1.24)
        Study.require(away.earlierExperience(speaker)?.record.companion != animal)
        away.people[pet].pet?.keeper=nil
        Study.require(away.talkVoices(speaker,listener)?.companion==nil)
    }
    Study.require(leads.count==2)
    try Test.same(w,before)
}

private func rhythmTimes(_ live:World,_ m:Resident)throws {
    Study.require(DailyRhythm.weekday(0)==4 && DailyRhythm.weekday(-5)==6)
    Study.require(DailyRhythm.group(2)==1 && DailyRhythm.group(3)==2 && DailyRhythm.group(4)==0)
    var young:[Int]=[],older:[Int]=[],weekend:[Int]=[]
    for id in 0..<381 {
        var p=m;p.id=id;p.household=id/3
        func profile(_ age:Int,_ day:Int)->DailyRhythm {
            DailyRhythm(seed:81,resident:p,age:age,evening:day)
        }
        let monday=profile(22,4),saturday=profile(22,2),retired=profile(67,4)
        Study.require(monday==profile(22,4))
        for sample in [monday,saturday,retired,profile(4,-1),profile(93,8)] {
            Study.require((330...720).contains(sample.wake-sample.bed))
            Study.require(!sample.resting(at:sample.bed-1) && sample.resting(at:sample.bed))
            Study.require(sample.resting(at:sample.wake-1) && !sample.resting(at:sample.wake))
        }
        young.append(monday.wake);weekend.append(saturday.wake);older.append(retired.wake)
    }
    let ordinary=young.sorted()[190]
    Study.require(older.sorted()[190]+40<ordinary && ordinary+40<weekend.sorted()[190])
    Study.require(Set(young).count>70)
    var w=live
    let elapsed=Study.value(w.season).elapsed
    let now=Study.value(w.localTenths)%Season.day
    w.season?.elapsed=elapsed+Season.day-now-1
    let evening=Study.value(w.night(m))
    w.season?.elapsed+=1
    let morning=Study.value(w.night(m))
    Study.require(evening.minute==1439 && morning.minute==1440 && evening.schedule==morning.schedule)
    print("schedule medians, minutes past midnight",ordinary-1440,weekend.sorted()[190]-1440,
          older.sorted()[190]-1440)
}

private func visitPairs(_ source:World)throws {
    var w=source
    w.rain=false;w.hazards=[];w.council=nil;w.gifts=[]
    let actors=w.people.filter{(w.resident($0)?.age(w.familyTime) ?? 0)>=18}
    Study.require(actors.count>=3)
    let one=Study.value(actors[0].identity),two=Study.value(actors[1].identity)
    w.people=Array(actors.prefix(3))
    for i in w.people.indices {
        let q=P([8,9.04,13][i],1.28)
        w.people[i].p=q;w.people[i].goal=q;w.people[i].heading=i==1 ? -.pi/2:.pi/2
        w.people[i].intent=i==2 ? "散歩":"交流";w.people[i].pace=0
        w.people[i].hunger=0.15;w.people[i].thirst=0.15
        w.people[i].trip=nil;w.people[i].crossing=nil;w.people[i].flee=0
        w.people[i].passage=nil;w.people[i].detour=nil;w.people[i].atCup=nil
        w.people[i].visitID=i==0 ? two:i==1 ? one:nil
        w.people[i].nearSince=nil;w.people[i].next=w.tick+60
    }
    for id in [one,two] {w.lineage?.members[id].life?.bonds=[]}
    let initial=w
    func met(_ v:World,_ x:Int,_ y:Int)->Int {
        v.lineage?.members[x].life?.bonds.first{$0.other==y}?.shared?.count ?? 0
    }
    w.settleVisits()
    Study.require(w.people[0].nearSince==w.tick && w.people[1].nearSince==w.tick)
    let length=World.exchangeTicks(one,two,w.tick)
    Study.require(length==World.exchangeTicks(two,one,w.tick) && (36...60).contains(length))
    Study.require(Set((0..<50).map{World.exchangeTicks(one,two,$0)}).count>2)
    for _ in 1..<length {
        w.tick+=1;w.settleVisits()
        Study.require(met(w,one,two)==0 && met(w,two,one)==0)
    }
    // An interruption on the very last beat still breaks continuity.
    for reason in 0..<7 {
        var interrupted=w
        switch reason {
        case 0:interrupted.people[1].pace=1
        case 1:interrupted.people[2].p=P(8.52,1.28)
        case 2:interrupted.people[1].intent="普請"
        case 3:interrupted.people[1].thirst=0.95
        case 4:interrupted.people[1].flee=w.tick+35
        case 5:interrupted.people[1].p=P(9.04,-1.28)
        default:interrupted.people[1].p=P(9.04,11.28)
        }
        interrupted.tick+=1;interrupted.settleVisits()
        Study.require(met(interrupted,one,two)==0 && met(interrupted,two,one)==0)
        Study.require(interrupted.people[0].nearSince==nil && interrupted.people[1].nearSince==nil)
    }
    let bytes=try PropertyListEncoder().encode(w)
    var loaded=try PropertyListDecoder().decode(World.self,from:bytes)
    loaded.people.swapAt(0,1)
    loaded.tick+=1;loaded.settleVisits()
    w.tick+=1;w.settleVisits()
    Study.require(met(w,one,two)==1 && met(w,two,one)==1)
    Study.require(met(loaded,one,two)==1 && met(loaded,two,one)==1)
    Study.require(w.people.allSatisfy{$0.visitID==nil && $0.nearSince==nil})
    w.sharedTime(one,two,.met)
    Study.require(met(w,one,two)==1 && met(w,two,one)==1)
    var fast=initial
    fast.season?.span=Season.pulse
    fast.settleVisits()
    Study.require(met(fast,one,two)==0)
    fast.tick+=1;fast.settleVisits()
    Study.require(met(fast,one,two)==1 && met(fast,two,one)==1)
    var change=initial
    change.settleVisits()
    change.season?.span=Season.pulse
    change.tick+=1;change.settleVisits()
    Study.require(met(change,one,two)==1)
    var bystander=initial
    bystander.people[1].visitID=nil;bystander.people[1].intent="水飲み"
    bystander.people[2].p=P(8.17,2.13);bystander.people[2].goal=bystander.people[2].p
    for _ in 1...90 {bystander.tick+=1;bystander.settleVisits()}
    Study.require(met(bystander,one,two)==0 && bystander.lineage?.members[one].life?.bonds.isEmpty==true)
}

private func apartmentEntrances() {
    var seenOne=false,seenTwo=false
    for z:Float in [-25,-15,-5,5,15,25] {
        for k in -39...39 {
            let p=P(8,z+Float(k)/100)
            let a=ApartmentEntry(p.y,fitStreet:true)
            let street=z-copysign(5,z)
            let space=abs(p.y-street)-Walkway.crossLimit
            let tile=VerandaEntry(p.y)
            Study.require(space-2.25-tile.depth>=0.299 && tile.edge<=tile.depth &&
                          tile.platform>=0.479 && tile.depth-tile.platform>=0.279)
            for angle:Float in [-0.121,0,0.121] {
                let tread=EntranceClearance.cottage(p.y,2.81,2.03,sin(angle))
                let far=(2.03+tread)*cos(angle)+1.42*abs(sin(angle))
                Study.require(space-far>=0.299 && tread>0.79 && tread<=1.20)
            }
            let clearance=space-2.71
            Study.require(clearance-a.depth>=0.299 && clearance-a.post-0.048>0.28)
            Study.require(a.post-0.048>0.214 && a.platform>0.255)
            if a.platform==a.depth {seenOne=true}
            else {seenTwo=true;Study.require(a.depth-a.platform>0.31)}
        }
    }
    Study.require(seenOne && seenTwo)
}

private func entryStates(_ live:World)throws {
    var w=live
    w.rain=false;w.hazards=[];w.council=nil;w.gifts=[]
    let index=Study.value(w.people.firstIndex{p in
        guard let m=w.resident(p) else {return false}
        return w.builtDoor(m.home) && m.age(w.familyTime)>=18
    })
    let m=Study.value(w.resident(w.people[index]))
    let door=w.threshold(at:m.home)
    Study.require(door.height>0.56 && door.halfWidth>0.4 && door.platform<door.lowerStep)
    let now=Study.value(w.localTenths)%Season.day
    w.season?.elapsed+=Season.day+2*Season.hour-now
    var p=w.people[index]
    w.people.removeAll()
    p.p=w.nightDestination(m,m.home);p.pace=0;p.goal=p.p;p.trip=nil;p.atCup=nil
    p.visitID=nil;p.nearSince=nil;p.passage=nil;p.detour=nil;p.crossing=nil
    p.intent="帰宅";p.hunger=0.1;p.thirst=0.1;p.flee=0
    Study.require(w.arriveHome(&p))
    Study.require(p.passage?.step==1 && !Study.value(p.passage).inside)
    w.people=[p]
    Study.require(w.validSocialPositions)
    var clash=p
    clash.passage=nil
    Study.require(!w.arriveHome(&clash))
    for i in 2...Doorway.frames {
        w.tick+=1;w.season?.elapsed+=1
        Study.require(w.atHome(&p))
        Study.require(p.passage?.step==i)
        w.people[0]=p
    }
    Study.require(p.passage?.inside==true && p.passage?.indoorsSince==w.season?.elapsed)
    var bad=w
    bad.people[0].passage?.indoorsSince=0;Study.require(!bad.validSocialPositions)
    bad=w;bad.people[0].passage?.indoorsSince=Int.max;Study.require(!bad.validSocialPositions)
    bad=w
    bad.people[0].passage?.step=Doorway.frames+1;Study.require(!bad.validSocialPositions)
    bad=w;bad.people[0].passage?.leaving=true;Study.require(!bad.validSocialPositions)
    bad=w;bad.people[0].passage?.arrived=nil;Study.require(!bad.validSocialPositions)
    bad=w;bad.people[0].passage?.lot=Int.max;Study.require(!bad.validSocialPositions)
    bad=w;bad.people[0].nearSince=w.tick;Study.require(!bad.validSocialPositions)
    bad=w;bad.people[0].intent="交流";Study.require(!bad.validSocialPositions)
    // An early arrival from a fast calendar must not leave and enter
    // again just because observation resumes at a finer time step.
    var quiet=w
    quiet.season?.elapsed+=18*Season.hour
    let evening=Study.value(quiet.night(m))
    quiet.season?.elapsed+=(evening.schedule.bed-54-evening.minute)*600
    var home=p
    home.passage?.arrived=Study.value(quiet.season).elapsed-Doorway.frames
    quiet.season?.span=Season.pulse
    Study.require(quiet.windingDown(home,m))
    quiet.season?.span=1
    Study.require(quiet.windingDown(home,m) && quiet.atHome(&home) && home.passage?.inside==true)
    var late=home
    late.passage=nil
    Study.require(!quiet.windingDown(late,m))
    home.thirst=0.96
    Study.require(!quiet.windingDown(home,m))
    let frozen=p
    // The wake-up gate and the hazard gate both need an empty landing.
    w.season?.elapsed+=11*Season.hour
    var other=frozen
    other.passage?.step=1
    w.people.append(other)
    Study.require(w.atHome(&p) && p.passage?.inside==true)
    w.people.removeLast()
    for _ in 1..<Doorway.frames {
        Study.require(w.atHome(&p) && p.passage?.leaving==true)
        w.people[0]=p
        w.tick+=1
    }
    Study.require(!w.atHome(&p) && p.passage==nil && Walkway.clear(p.p))
    w.season?.elapsed-=11*Season.hour
    p=frozen;p.flee=w.tick+100
    w.people[0]=p
    Study.require(w.atHome(&p) && p.passage?.leaving==true)
    p=frozen
    w.lots[m.home].damage=1
    Study.require(!w.atHome(&p) && p.passage==nil && p.intent=="避難")
}

private func feelingsAndPlans()throws {
    var l=ResidentLife(goal:.family,motive:.caution,day:1,target:10)
    l.continuity=LifeContinuity(1,1,13)
    l.remember(.born,1,1)
    l.remember(.bereaved,20,2,other:9)
    l.remember(.met,21,2,other:1)
    Study.require(l.feeling == .bereaved && l.otherFeeling?.cause == .met && l.feelingTick==20)
    let bytes=try PropertyListEncoder().encode(l)
    let restored=try PropertyListDecoder().decode(ResidentLife.self,from:bytes)
    Study.require(restored==l)
    for day in 3...11 {l.passDay(day,V(repeating:0.5))}
    Study.require(l.feeling == .bereaved && l.strength==82 && l.otherFeeling==nil)
    for day in 12...53 {l.passDay(day,V(repeating:0.5))}
    Study.require(l.mood == .calm && l.otherFeeling==nil)
    var dates=SharedDays(15)
    dates.include(15);dates.include(2)
    Study.require(dates.count==1)
    dates.include(23);dates.include(103)
    Study.require(dates.count==3 && dates.valid(1,103) && !dates.valid(16,103))
    l.bonds=[LifeBond(other:3,trust:23,tick:400,day:103,shared:dates)]
    Study.require(!l.acquainted(with:3,on:104) && l.acquainted(with:3,on:105))
    Study.require(!l.acquainted(with:3,on:194) && !l.acquainted(with:2,on:105))
    for day in 54...64 {
        for _ in 0..<5 {l.practice(.water,day*10,day)}
    }
    var early=l
    early.reflectOnGrowingUp(18,.zero,650,65)
    Study.require(early.purpose == .home && early.continuity?.direction==nil)
    l.practice(.water,650,65)
    l.reflectOnGrowingUp(17,.zero,660,66)
    Study.require(l.purpose == .home)
    l.reflectOnGrowingUp(18,.zero,670,67)
    Study.require(l.purpose == .food && l.continuity?.direction?.previous == .home)
    Study.require(l.continuity?.direction?.days==12 && l.purposeSince==67)
    let at18=l
    l.reflectOnGrowingUp(21,.zero,680,68)
    Study.require(l==at18)
    var unknown=ResidentLife(goal:.craft,motive:.caution,day:13,target:10)
    unknown.continuity=LifeContinuity(1,13,31)
    unknown.reflectOnGrowingUp(31,.zero,2,13)
    Study.require(unknown.continuity?.exploration==nil && unknown.purpose == .village)
}

private func dailyHistory(_ source:Archive)throws {
    var a=source
    a.snapshots=[]
    try Test.same(a.past(a.world.tick).world,a.world)
    let saved=try PropertyListEncoder().encode(a)
    var b=try PropertyListDecoder().decode(Archive.self,from:saved)
    Study.require(b.validClock)
    var c=a
    for delta in [1,12,30,120,900,Season.pulse,1,1,30,Season.day] {
        c.advanceCalendar(delta)
        b.advanceCalendar(delta)
        Study.require(c.validClock && b.validClock)
    }
    try Test.same(c.world,b.world)
    b.snapshots=[]
    try Test.same(b.past(b.world.tick).world,b.world)
    let s=Study.value(a.commands.firstIndex{$0.kind==20})
    let first=Study.value(a.world.people.compactMap(\.identity).first)
    var bad=a
    bad.commands.remove(at:s);Study.require(!bad.validClock)
    bad=a;bad.commands.insert(a.commands[s],at:s);Study.require(!bad.validClock)
    bad=a;bad.commands[s].p=P(1,2);Study.require(!bad.validClock)
    bad=a;bad.commands[s].span=1;Study.require(!bad.validClock)
    bad=a;bad.world.socialStart=nil;Study.require(!bad.validClock)
    bad=a;bad.socialPriorInactive=nil;Study.require(!bad.validClock)
    bad=a;bad.socialPriorInactive=[first];Study.require(!bad.validClock)
    bad=a;bad.world.lineage?.members[first].life?.continuity=nil;Study.require(!bad.validClock)
    bad=a;bad.world.lineage?.members[first].life?.continuity?.exploration=[0];Study.require(!bad.validClock)
    bad=a;bad.world.people[0].visitID=Int.max;Study.require(!bad.validClock)
    bad=a;bad.world.people[0].nearSince=a.world.tick+1;Study.require(!bad.validClock)
    bad=a;bad.world.lineage?.members[first].life?.continuity?.other =
        FeelingTrace(cause:.bereaved,tick:a.world.tick+1,day:a.world.day,strength:93)
    Study.require(!bad.validClock)
    var later=a
    let line=later.world.lineage
    let clock=later.world.familyTime
    later.world.lineage?.leave(first,clock,true)
    later.world.people.removeAll{$0.identity==first}
    later.world.population-=1
    later.world.recordFamilyChanges(from:line)
    Study.require(later.validClock)
    later.world.lineage?.members[first].life?.continuity=nil
    Study.require(!later.validClock)
}

private func returningToPlans(_ live:World)throws {
    var l=ResidentLife(goal:.water,motive:.caution,day:1,target:40)
    l.continuity=LifeContinuity(1,1,20)
    l.remember(.arrived,1,1)
    for start in [1,366,731] {
        for d in start..<(start+35) {l.contribute(d,d);l.contribute(d,d)}
        let previous=(start-1)/365
        Study.require(l.yearDays==l.purpose.days && l.purposeYears==previous)
        Study.require(!l.completedYear && l.continuity?.quarters==1)
        Study.require(!l.purposeOpportunity(start+64) && l.purposeOpportunity(start+92))
        l.contribute(start+92,start+92)
        Study.require(l.purposeYears==previous && l.continuity?.quarters==3)
        l.contribute(start+183,start+183)
        Study.require(l.completedYear && l.purposeYears==previous+1)
        Study.require(l.continuity?.quarters==7)
        l.contribute(start+320,start+320)
        Study.require(l.purposeYears==previous+1 && l.continuity?.quarters==15)
        Study.require(l.validDirection(l.memories[0],start+320,start+320,1,true))
    }
    Study.require(l.memories.filter{$0.kind == .fulfilled}.count==1)
    let bytes=try PropertyListEncoder().encode(l)
    let same=try PropertyListDecoder().decode(ResidentLife.self,from:bytes)
    Study.require(same==l)
    var invalid=l
    invalid.continuity?.quarters=128
    Study.require(!invalid.validDirection(invalid.memories[0],1051,1051,1,true))
    var old=ResidentLife(goal:.water,motive:.caution,day:1,target:40)
    old.remember(.arrived,1,1)
    for d in 1..<old.purpose.days {old.contribute(d,d)}
    old.continuity=LifeContinuity(51,51,20)
    Study.require(!old.countsQuarters(51) && old.countsQuarters(366))
    old.contribute(52,52)
    Study.require(old.purposeYears==1 && old.continuity?.quarters==0)
    old.newYear(366);old.contribute(366,366)
    Study.require(old.purposeYears==1 && old.yearDays==1 && old.continuity?.quarters==1)
    // A previous practice is visible only from a later date with
    // the matching activity. The UI cannot alter the original record.
    var w=live
    let i=Study.value(w.people.firstIndex{$0.identity != nil})
    let id=Study.value(w.people[i].identity)
    let event=LifeMemory(kind:.practiced,tick:w.tick-1,day:w.day-1,goal:.water)
    w.people[i].intent="水場の見回り";w.people[i].passage=nil;w.people[i].visitID=nil
    w.lineage?.members[id].life?.memories=[event]
    w.lineage?.members[id].life?.feelingTick=0
    w.lineage?.members[id].life?.continuity?.other=nil
    let m=Study.value(w.lineage?.members[id])
    let before=w
    Study.require(w.earlierExperience(m)?.record==event)
    try Test.same(w,before)
    w.people[i].intent="普請"
    Study.require(w.earlierExperience(m)==nil)
    w.people[i].intent="水場の見回り";w.tick=event.tick
    Study.require(w.earlierExperience(m)==nil)
}

private func streetCorners(_ live:World)throws {
    // A loose group should form a file before the narrow pavement starts.
    // Otherwise two abreast at the mouth can wedge a third against the wall.
    for side:Float in [-1,1] {
        var w=live
        w.era=4;w.council=nil;w.gifts=[];w.season?.span=1
        let group:[(Float,Float,Int)]=[(4.57,0.44,0),(3.87,1.185,2),(4.333,1.293,1),
                                      (5.142,0.865,2),(4.145,0.76,0),(4.664,0.907,1),
                                      (5.132,0.353,1),(4.94,1.30,0)]
        w.people=group.enumerated().map { i,t in
            Person(species:t.2,p:P(side*t.0,20+t.1),goal:P(side*(18-Float(i)*0.82),21.28))
        }
        for _ in 0..<160 {
            w.tick+=1
            for j in w.people.indices {
                var a=w.people[j]
                let from=a.p
                _=w.walkStreet(&a,j,1)
                Study.require(distance(a.p,from)<0.1601 && Walkway.clear(a.p))
                for k in w.people.indices where k != j {
                    let gap:Float=a.species==0 && w.people[k].species==0 ? 0.52:0.475
                    Study.require(distance(a.p,w.people[k].p)>gap-0.0002)
                }
                w.people[j]=a
            }
        }
        Study.require(w.people.allSatisfy{abs($0.p.x)>5.16},"group stuck at corner \(w.people.map{$0.p})")
    }
    // Reserve the continuous path with the same radius as subsequent
    // footfalls. Even a neighbour already 0.03 mm inside may not enter it.
    var w=live
    w.era=4;w.council=nil;w.gifts=[];w.season?.span=1
    let r=StreetPass(start:P(9,11.28),end:P(9,8.72),began:w.tick)
    w.people=[Person(species:0,p:r.start,goal:r.end,detour:r)]
    Study.require(!w.clearOfPassers(P(9.51997,10.5),true))
    Study.require(w.clearOfPassers(P(9.53,10.5),true))
    Study.require(!w.clearOfPassers(P(8.53,9.8),false))
    Study.require(w.clearOfPassers(P(8.51,9.8),false))
}

// Exercise a real occupied doorway, including the paused tick shared by
// demolition, immediate save, re-open and a replay without checkpoints.
private func householdRecovery(_ source:Archive)throws {
    var a=source
    a.setInterval(Season.pulse)
    let path=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at:path,withIntermediateDirectories:true)
    defer {try? FileManager.default.removeItem(at:path)}
    let store=Store(url:path.appendingPathComponent("refuge.plist"))
    for _ in 0..<240 {
        a.forward()
        if a.world.people.contains(where:{$0.identity != nil && $0.passage?.inside==true}) {break}
    }
    let p=Study.value(a.world.people.first{$0.identity != nil && $0.passage?.inside==true})
    let id=Study.value(p.identity),home=Study.value(p.passage).lot
    let before=a.world
    Study.require(before.builtDoor(home))
    a.inject(3,before.site(home))
    let displaced=a.world
    let line=Study.value(displaced.lineage)
    let family=line.members.filter{$0.alive && $0.household==line.members[id].household}
    let host=line.members[id].home
    Study.require(displaced.awaitingRepair(home) && !displaced.builtDoor(home))
    print("REPAIR start",before.day,id,home,"host",host,"social",displaced.validSocialPositions,"clock",a.validClock)
    Study.require(!displaced.people.contains{$0.passage?.lot==home},"a door still contains a resident after demolition")
    Study.require(displaced.validSocialPositions && a.validClock,"cannot save at the paused impact")
    Study.require(displaced.builtDoor(host) && host != home && family.allSatisfy{$0.home==host})
    Study.require(line.members[id].life?.lostAddress==home && line.members[id].life?.address==home)
    Study.require(displaced.shelterNote(line.members[id]) != nil)
    for m in family {
        for pet in displaced.people.compactMap(\.pet) where pet.keeper==m.id {Study.require(pet.home==host)}
    }
    try store.save(&a)
    var b=try store.load()
    b.snapshots=[]
    try Test.same(b.world,displaced)
    try Test.same(b.past(b.world.tick).world,displaced)
    for _ in 0..<80*16 {
        a.forward();b.forward()
        if b.world.builtDoor(home) {break}
    }
    Study.require(b.world.builtDoor(home) && b.validClock)
    let back=Study.value(b.world.lineage).members[id]
    let life=Study.value(back.life)
    Study.require(back.home==home && life.address==home && life.lostAddress==nil)
    Study.require(b.world.shelterNote(back)==nil && life.memories.contains{$0.kind == .rebuilt && $0.lot==home && $0.tick>before.tick})
    Study.require(!life.memories.contains{$0.kind == .moved && $0.tick>=before.tick},"temporary shelter was recorded as a permanent move")
    try Test.same(a.world,b.world)
    b.snapshots=[]
    try Test.same(b.past(b.world.tick).world,b.world)
    print("REPAIR return",b.world.day,id,home,"replay and save OK")
}

// Move together a second time when the first host also loses their house.
// A child born during the repairs can return with its family but has no
// memory of losing a home before it was born.
private func shelterChoices(_ live:World) {
    var w=live
    var line=Lineage()
    let origin=0,kin=2,friend=3,empty=4
    w.lots=Array(repeating:Lot(),count:live.lots.count)
    for j in [origin,kin,friend,empty] {w.lots[j]=Lot(use:.home)}
    for at in [origin,origin,kin,friend] {_=line.register(0,at,"試験")}
    line.members[0].household=1
    line.members[1].parents=[2]
    line.members[2].children=[1]
    w.lineage=line
    w.people=[Person(species:1,p:.zero,goal:.zero,pet:Companion(id:1,born:0,female:true,keeper:0,home:origin))]
    w.lifeStart=nil
    w.beginResidentLives()
    let now=w.tick,today=w.day
    w.lineage?.members[0].life?.bonds=[LifeBond(other:3,trust:16,tick:now,day:today)]
    w.lineage?.members[3].life?.bonds=[LifeBond(other:0,trust:16,tick:now,day:today)]
    func requireFamily(_ w:World,_ dest:Int) {
        let same=Study.value(w.lineage).members.filter{$0.household==1}
        Study.require(same.count>=2 && same.allSatisfy{$0.home==dest} && w.people.first?.pet?.home==dest)
    }
    let ruined=Lot(plan:.home,damage:180)
    w.lots[origin]=ruined
    w.updateAddresses()
    requireFamily(w,kin)
    w.lots[kin]=ruined
    w.updateAddresses()
    requireFamily(w,friend)
    var hosting=w
    _=hosting.shareAvailableHomes([friend,empty])
    // The vacant house does not justify evicting the host.
    Study.require(hosting.lineage?.members[3].home==friend)
    var noFriend=w
    noFriend.lots[friend]=ruined
    noFriend.updateAddresses()
    requireFamily(noFriend,empty)
    noFriend.lots[empty]=ruined
    noFriend.updateAddresses()
    requireFamily(noFriend,-1)
    Study.require(Study.value(noFriend.shelterNote(Study.value(noFriend.lineage).members[0])).contains("野営地"))
    var arrival=w
    var near=Lineage()
    for _ in 0..<4 {_=near.register(0,friend,"試験")}
    _=near.register(0,empty,"試験")
    arrival.lots[friend].renewal=HomeRenewal(target:.modern,days:10,remaining:8)
    Study.require(arrival.newcomerHome(near:arrival.entrance(friend),preferred:friend,near,[friend,empty])==empty)
    Study.require(arrival.newcomerHome(near:arrival.entrance(friend),preferred:-1,near,[]) == -1)
    let before=Study.value(w.lineage)
    let birthday=w.familyTime
    let baby=Study.value(w.lineage?.register(birthday,friend,"出生",[1,0]))
    w.recordFamilyChanges(from:before)
    requireFamily(w,friend)
    let infant=Study.value(w.lineage).members[baby]
    Study.require(infant.life?.address==nil && infant.life?.lostAddress==origin,
                  "a newborn registered the host's temporary address as its permanent home")
    Study.require(w.shelterNote(infant) != nil)
    w.lots[origin]=Lot(use:.home)
    w.updateAddresses()
    requireFamily(w,origin)
    let returned=Study.value(w.lineage).members
    let early=Study.value(returned[baby].life)
    Study.require(early.address==origin && early.lostAddress==nil && early.memories.contains{$0.kind == .firstHouse})
    Study.require(!early.memories.contains{[.lostHome,.rebuilt,.moved].contains($0.kind)})
    for i in [0,1] {
        let memories=Study.value(returned[i].life).memories
        Study.require(memories.filter{$0.kind == .lostHome}.map{$0.lot}==[origin])
        Study.require(!memories.contains{$0.kind == .moved})
    }
    print("SHELTER_CHOICES_OK kin, friend, vacancy, camp, pet, newborn, return")
}
