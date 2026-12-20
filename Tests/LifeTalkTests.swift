import Foundation
import simd

func lifeTalkTests() throws {
    // The old prompt, selection and vocabulary remain active for classic
    // worlds. The new interaction must not require a model or any network.
    var classic=Archive(seed:13)
    for _ in 0..<2530 {classic.forward()}
    let old=Study.value(classic.world.invitation())
    Study.require(old.voices==nil && old.text.contains("最近の約束なし"))
    Study.require(old.perspective(first:true)=="あなたが散歩に誘う側。")

    let region=Region.japan(false)
    var setting=Setting()
    setting.coastline=true;setting.terrain=1;setting.latitude=region.lat;setting.climate=region.climate
    setting.altitude=Float(region.heights.reduce(0){$0+max($1,0)})/Float(region.heights.count)
    var base=Archive.natural(seed:81,setting:setting,region:region,
                             at:Date(timeIntervalSince1970:1_797_224_400),zone:TimeZone(secondsFromGMT:32400)!)
    base.advanceCalendar(120*Season.day)
    try lifeTalkUpgrade(setting,region)
    for lane:Float in [-1.24,0,1.24] {try lifeTalkKitchenTrip(base,lane)}
    var w=base.world
    let actors=w.people.indices.filter{ i in
        guard let r=w.resident(w.people[i]) else {return false}
        return r.alive && r.age(w.familyTime)>=18
    }
    Study.require(actors.count>=3 && w.era>=1 && w.lifeStart != nil)
    let first=actors[0],near=actors[1],far=actors[2]
    let a=Study.value(w.people[first].identity),b=Study.value(w.people[near].identity),c=Study.value(w.people[far].identity)
    lifeTalkCityKitchen(w,first,near)
    w.rain=false
    let side:Float=w.kitchen(P(6,-1.24)) != nil ? 1 : -1
    for i in actors {w.people[i].flee=w.tick+1}
    for (k,i) in [first,near,far].enumerated() {
        let p=P((6+0.7*Float(k))*side,-1.24)
        w.people[i].p=p;w.people[i].goal=p;w.people[i].next=w.tick+100
        w.people[i].trip=nil;w.people[i].crossing=nil;w.people[i].flee=0;w.people[i].intent="休憩";w.people[i].visitID=nil;w.people[i].nearSince=nil;w.people[i].passage=nil;w.people[i].detour=nil
        w.people[i].hunger=0.12;w.people[i].thirst=0.12
        let id=Study.value(w.people[i].identity)
        var life=Study.value(w.lineage?.members[id].life)
        life.goal=i==first ? .friends:.water
        life.progress=0;life.lastPractice=0;life.bonds=[];life.mood = .calm;life.feeling=nil;life.strength=0;life.continuity?.other=nil
        w.lineage!.members[id].life=life
    }
    w.people[first].thirst=0.75
    Study.require(w.validResidentLives)
    Study.require(w.meeting(false)?.helper==b)
    let before=w
    let tick=w.tick,day=w.day
    w.lineage!.members[a].life!.remember(.receivedMeal,tick,day,other:c)
    w.lineage!.members[c].life!.remember(.gaveMeal,tick,day,other:a)
    let encounter=Study.value(w.nextConversation(ahead:0))
    Study.require(encounter.helper==c && encounter.receiver==a && encounter.meal==false)
    Study.require(encounter.perspective(first:true).contains("食事をもらった"))
    Study.require(encounter.perspective(first:false).contains("食事を届けた"))
    Study.require(!encounter.text.contains("食事をもらった") && !encounter.text.contains("食事を届けた"))
    let payload=try PropertyListEncoder().encode(encounter)
    let stored=try PropertyListDecoder().decode(Meeting.self,from:payload)
    Study.require(stored.voices==nil && stored.text==encounter.text && stored.receiver==a && stored.helper==c)
    let protected=w
    for _ in 0..<10 {_=w.nextConversation(ahead:18);_=w.invitation();_=w.meeting(true)}
    try Test.same(w,protected)

    // Use the asker's trust, not the prospective helper's trust in the asker.
    w.lineage!.members[a].life!.bonds[0].trust = -20
    w.lineage!.members[c].life!.bonds[0].trust=100
    Study.require(w.meeting(false)?.helper==b)
    w=protected
    w.people[far].atCup=BowlVisit(key:"held",slot:w.people[far].p,start:tick)
    Study.require(w.refusal(encounter)=="helper-left")
    Study.require(w.meeting(false)?.helper==b)
    w=protected
    w.people[first].atCup=BowlVisit(key:"held",slot:w.people[first].p,start:tick)
    Study.require(w.refusal(encounter)=="requester-left")
    Study.require(w.meeting(false)==nil)
    w=protected
    w.people[far].intent="普請"
    Study.require(w.refusal(encounter)=="schedule")
    Study.require(w.meeting(false)?.helper==b)
    // Never feed another neighbour's reply or memory into this exchange.
    w.people[far].flee=w.tick+1
    w.council=Agreement(meeting:encounter,answer:Answer(ask:true,agree:true,request:"",reply:"第三者の発言"),phase:4)
    let different=Study.value(w.meeting(false))
    Study.require(different.helper==b && different.voices?.first.exchange==nil)
    Study.require(!different.text.contains("第三者") && !different.perspective(first:true).contains("もらった"))
    Study.require(!different.accepts("この前はありがとう。水をもらえる？",true,false))
    Study.require(!different.accepts("食事はもらったよ。水をもらえる？",true,false))

    // Remove both shared history and the bond. An important episode can
    // still be retained by one resident, without changing the other's mind.
    w=protected
    w.lineage!.members[a].life!.bonds=[]
    w.lineage!.members[c].life=before.lineage!.members[c].life
    w.people[near].flee=w.tick+1
    let asymmetric=Study.value(w.meeting(false))
    Study.require(asymmetric.voices?.first.exchange == .receivedMeal && asymmetric.voices?.second.exchange==nil)
    Study.require(asymmetric.accepts("あのときはありがとう。水をもらえる？",true,false))
    Study.require(asymmetric.accepts("今日はありがとう。水をもらえる？",true,false))
    Study.require(!asymmetric.accepts("この前はありがとう。水をもらえる？",true,false))
    Study.require(!asymmetric.accepts("この前はありがとう。水を汲んでくるよ。",false,true))

    w=before
    w.people[far].flee=w.tick+1
    w.people[first].thirst=0.15
    // With the same two residents and an unchanged clock, a quieter
    // neighbour can be moved to initiate by either loneliness or a goal.
    var neutral=w
    neutral.lineage!.members[a].life!.goal = .water
    let lessLikely=Study.value(neutral.invitation()).helper
    var lonely=neutral
    lonely.lineage!.members[lessLikely].life!.remember(.alone,tick,day)
    Study.require(lonely.invitation()?.receiver==lessLikely)
    let companion=lessLikely==a ? b:a
    let strong=Study.value(lonely.invitation()?.voices)
    lonely.lineage!.members[lessLikely].life!.strength=6
    let faded=Study.value(lonely.talkVoices(lonely.lineage!.members[lessLikely],lonely.lineage!.members[companion]))
    Study.require(strong.first.feeling == .lonely && faded.first.feeling == .calm)
    Study.require(strong.invitationPreference(family:false)>faded.invitationPreference(family:false))
    neutral.lineage!.members[lessLikely].life!.goal = .friends
    Study.require(neutral.invitation()?.receiver==lessLikely)
    w.lineage!.members[a].life!.remember(.alone,tick,day)
    Study.require(w.invitation()?.receiver==a)
    let invitation=Study.value(w.invitation())
    Study.require(invitation.perspective(first:true).contains("寂しい"))
    Study.require(!invitation.perspective(first:false).contains("寂しい"))
    var privately=w
    privately.lineage!.members[a].life!.purpose = .neighbours
    privately.lineage!.members[b].life!.purpose = .food
    let pair=Study.value(privately.invitation())
    Study.require(pair.perspective(first:true).contains(LifePurpose.neighbours.label))
    Study.require(!pair.perspective(first:true).contains(LifePurpose.food.label))
    Study.require(!pair.perspective(first:false).contains(LifePurpose.neighbours.label))
    Study.require(pair.perspective(first:false).contains(LifePurpose.food.label))
    Study.require(!invitation.accepts("夕方にまた一緒に散歩しない？",true,false))
    Study.require(!invitation.accepts("また、夕方に散歩しない？",true,false))
    Study.require(!invitation.accepts("あの時ありがとう。夕方に散歩しない？",true,false))
    Study.require(!invitation.coherentRecall("お料理、ありがたくて。",false))
    Study.require(!invitation.coherentRecall("あの子の様子を聞かせて。",true))
    let exchanges:[(LifeEvent,LifeEvent)]=[
        (.receivedWater,.gaveWater),(.gaveWater,.receivedWater),(.receivedMeal,.gaveMeal),(.gaveMeal,.receivedMeal),
        (.walked,.walked),(.declined,.turnedDown),(.turnedDown,.declined),
        (.cancelledWalk,.cancelledWalk),(.cancelledHelp,.cancelledHelp)]
    for (x,y) in exchanges {
        var one=w
        one.lineage!.members[a].life!.remember(x,tick,day,other:b)
        one.lineage!.members[b].life!.remember(y,tick,day,other:a)
        let voices=Study.value(one.talkVoices(one.lineage!.members[a],one.lineage!.members[b]))
        for meal:Bool? in [nil,true,false] {
            var m=invitation
            if let meal {m.meal=meal;m.rendezvous=nil;m.slots=nil}
            m.voices=voices
            if meal==nil {
                Study.require(m.accepts("あの時ありがとう。夕方に散歩しない？",true,false)==voices.first.received)
                Study.require(!m.accepts("あの時ありがとう。夕方五時に散歩しない？",true,false))
                Study.require(m.accepts("あの時はありがとう。"+m.hourLabel+"に橋で会おう。",false,true)==voices.second.received)
                Study.require(!m.accepts("あの時はありがとう。九時か"+m.hourLabel+"に橋で会おう。",false,true))
            }
            for (first,agree) in [(true,false),(false,true),(false,false)] {
                let line=Study.value(m.personalLine(first:first,agree:agree))
                Study.require(m.accepts(line,first,agree),"invalid fallback \(x)/\(y) \(m.item): \(line)")
            }
            for role in [true,false] {
                let speaker=voices.speaker(role)
                Study.require(m.coherentRecall(speaker.gratitude,role)==speaker.received)
                if m.rendezvous != nil {
                    Study.require(!m.coherentRecall("16時に橋で会おう。お料理、ありがたくて。",role))
                    Study.require(!m.coherentRecall("お弁当ありがとう。夕方に散歩しない？",role))
                }
                Study.require(!m.coherentRecall("前回は手伝ってくれたね。",role))
                if speaker.exchange != .walked {Study.require(!m.coherentRecall("一緒に歩いたね。",role))}
            }
        }
    }
    // The model's silence, a stale answer or a hazard before the reply
    // must not create a debt, a refusal or a successful hand-off.
    let quiet=Answer(ask:false,agree:false,request:"",reply:"",engine:"study",silent:true)
    base.world=w
    var test=base
    Study.require(test.resolve(invitation,quiet))
    test.world.assignmentStep()
    Study.require(test.world.lineage?.members[a].life==w.lineage?.members[a].life)
    var water=before
    water.people[far].flee=water.tick+1
    let m=Study.value(water.meeting(false))
    let yes=Answer(ask:true,agree:true,request:"水を一杯もらえる？",reply:"うん、水を汲んでくるね。",engine:"study")
    test.world=water
    test.world.tick+=161
    Study.require(!test.resolve(m,yes))
    test=base
    test.world=water
    test.snapshots=[Snapshot(world:water,count:test.commands.count)]
    Study.require(test.resolve(m,yes) && test.world.council?.meeting.voices==nil)
    var live=test
    live.advanceCalendar(600)
    let recording=try PropertyListEncoder().encode(live)
    let reopened=try PropertyListDecoder().decode(Archive.self,from:recording)
    var player=reopened.past(water.tick)
    player.seek(live.world.tick,reopened.commands)
    try Test.same(live.world,player.world)
    Study.require(reopened.validClock && reopened.world.council?.complete==true)
    if let job=reopened.world.council,job.phase==4 {
        var month=reopened
        month.advanceCalendar(30*Season.day)
        Study.require(month.validClock)
        let recipient=Study.value(month.world.lineage?.members[a].life)
        let courier=Study.value(month.world.lineage?.members[b].life)
        let memory=TalkVoice(recipient,with:b,at:month.world.tick,day:month.world.day)
        Study.require(recipient.lastExchange(with:b)?.tick==job.at && courier.lastExchange(with:a)?.tick==job.at)
        Study.require(memory.exchange == .receivedWater && memory.daysAgo==30 && memory.gratitude=="あのときはありがとう。")
    }
    test.world.people[near].flee=water.tick+1
    test.world.assignmentStep()
    Study.require(test.world.lineage?.members[a].life==water.lineage?.members[a].life)
    var stopped=water
    stopped.council=Agreement(meeting:m,answer:yes,phase:2,amount:1,at:tick-12)
    stopped.people[near].trip=1
    stopped.assignmentStep()
    Study.require(stopped.council?.phase==6 && stopped.water==water.water+1)
    Study.require(stopped.lineage?.members[a].life?.lastExchange(with:b)?.kind == .cancelledHelp)
    var selfService=water
    let declined=Answer(ask:true,agree:false,request:yes.request,reply:"ごめんね。")
    selfService.council=Agreement(meeting:m,answer:declined,phase:7,at:tick-10)
    selfService.people[first].p=m.site
    selfService.assignmentStep()
    Study.require(selfService.council?.phase==9)
    Study.require(selfService.lineage?.members[a].life?.lastExchange(with:b)?.kind == .turnedDown)
    Study.require(selfService.lineage?.members[b].life?.lastExchange(with:a)?.kind == .declined)
    // Complete the last motion step, then call the handler repeatedly.
    // Only the real transfer changes either person's recollection.
    for meal in [false,true] {
        var copy=water
        copy.people[first].hunger=0.75
        let job=Study.value(copy.meeting(meal))
        copy.council=Agreement(meeting:job,answer:yes,phase:3,amount:1,at:copy.tick-21)
        copy.people[first].heading=side*Float.pi/2
        copy.people[near].heading = -side*Float.pi/2
        copy.assignmentStep()
        Study.require(copy.council?.phase==4)
        Study.require(copy.lineage?.members[a].life?.lastExchange(with:b)?.kind==(meal ? .receivedMeal:.receivedWater))
        Study.require(copy.lineage?.members[b].life?.lastExchange(with:a)?.kind==(meal ? .gaveMeal:.gaveWater))
        let finished=copy
        copy.assignmentStep();copy.assignmentStep()
        try Test.same(copy,finished)
    }
    // Drive refusal and cancellation through the real walk state machine.
    for counter in [false,true] {
        var copy=w
        let no=Answer(ask:true,agree:false,request:"夕方に散歩しない？",reply:"ごめんね。",confirmed:counter ? false:nil)
        copy.council=Agreement(meeting:invitation,answer:no,phase:10,at:w.tick-72)
        copy.assignmentStep()
        Study.require(copy.council?.phase==15)
        Study.require(copy.lineage?.members[a].life?.lastExchange(with:b)?.kind==(counter ? .declined:.turnedDown))
        Study.require(copy.lineage?.members[b].life?.lastExchange(with:a)?.kind==(counter ? .turnedDown:.declined))
    }
    var walking=w,route=invitation
    route.slots=nil
    let together=Answer(ask:true,agree:true,request:"夕方に散歩しない？",reply:"うん、橋で会おう。")
    walking.council=Agreement(meeting:route,answer:together,phase:13,at:tick-88)
    walking.people[first].p=P(3.96*side,5.6);walking.people[near].p=P(3.96*side,6.3)
    walking.assignmentStep()
    Study.require(walking.council?.phase==14)
    Study.require(walking.lineage?.members[a].life?.lastExchange(with:b)?.kind == .walked)
    Study.require(walking.lineage?.members[b].life?.lastExchange(with:a)?.kind == .walked)
    w.council=Agreement(meeting:invitation,answer:yes,phase:11,at:w.tick-100)
    w.people[near].trip=1
    w.assignmentStep()
    Study.require(w.council?.phase==6 && w.lineage?.members[a].life?.lastExchange(with:b)?.kind == .cancelledWalk)
    print("life-talk directions, isolated prompts, choices, wording and outcomes passed")
}

private func lifeTalkCityKitchen(_ source:World,_ first:Int,_ second:Int) {
    var city=source
    city.era=4;city.rain=false
    for i in city.lots.indices {city.lots[i].use = .vacant}
    for i in [1,15,27] {city.lots[i].use = .home}
    for i in city.people.indices {city.people[i].flee=city.tick+1}
    let start=P(-6,1.28),helper=P(-7,1.28)
    for i in [first,second] {
        city.people[i].p=i==first ? start:helper
        city.people[i].trip=nil;city.people[i].crossing=nil;city.people[i].flee=0;city.people[i].atCup=nil
        city.people[i].hunger=i==first ? 0.94:0.2;city.people[i].thirst=0.2
    }
    Study.require(city.city && city.meeting(true)?.kitchen==15)
    Study.require(city.kitchen(start,courier:P(-7,-1.28))==1)
    Study.require(city.kitchen(start,courier:P(-7,0.55))==1)
    var legacy=city
    legacy.lifeStart=nil
    let previous=Study.value(legacy.meeting(true))
    Study.require(previous.kitchen==1)
    // Even after the upgrade the destination of a recorded agreement is fixed.
    city.lifeStart=previous.started+1
    city.tick=previous.started+48
    let yes=Answer(ask:true,agree:true,request:"食事を一人分もらえる？",reply:"食事を持ってくるね。")
    city.council=Agreement(meeting:previous,answer:yes,phase:0,at:previous.started)
    city.assignmentStep()
    Study.require(city.council?.phase==1 && city.people[second].goal==previous.site)
    city.lots[15].use = .vacant
    Study.require(city.kitchen(start,courier:helper)==1)
    city.lots[1].use = .vacant
    Study.require(city.kitchen(start,courier:helper)==nil) // 27 is outside 16m.
}

// The kitchen by the next parallel street used to take longer to reach
// and leave than the entire old timeout. Keep this an actual walking test.
private func lifeTalkKitchenTrip(_ source:Archive,_ lane:Float)throws {
    var trial=source,w=source.world
    let adults=w.people.compactMap{w.resident($0)}.filter{
        $0.alive && $0.age(w.familyTime)>=18 && ($0.life?.memories.first?.tick ?? w.tick)<=w.tick-80
    }.sorted{$0.personality.y>$1.personality.y}
    Study.require(adults.count>=2)
    let first=adults[0].id,second=adults[adults.count-1].id
    for i in w.people.indices where w.people[i].identity != nil {
        let id=w.people[i].identity
        guard id==first || id==second else {w.people[i].flee=w.tick+1;continue}
        let p=P(id==first ? 6:7,lane)
        w.people[i].p=p;w.people[i].goal=p;w.people[i].next=w.tick+100
        w.people[i].thirst=0.2;w.people[i].hunger=id==first ? 0.94:0.2
        w.people[i].trip=nil;w.people[i].crossing=nil;w.people[i].flee=0;w.people[i].intent="休憩";w.people[i].visitID=nil;w.people[i].nearSince=nil;w.people[i].passage=nil;w.people[i].detour=nil
    }
    w.rain=false;trial.world=w
    let m=Study.value(w.meeting(true)),limit=w.deliveryLimit(m)
    Study.require(m.helper==second && m.receiver==first && (481...960).contains(limit))
    var onBoundary=w
    onBoundary.lifeStart=m.started
    Study.require(onBoundary.deliveryLimit(m)==limit)
    let yes=Answer(ask:true,agree:true,request:"食事を一人分もらえる？",reply:"食事を持ってくるね。")
    trial.snapshots=[Snapshot(world:w,count:trial.commands.count)]
    Study.require(trial.resolve(m,yes))
    while trial.world.tick-m.started<limit && trial.world.council?.phase != 2 && trial.world.council?.complete==false {
        trial.forward()
    }
    let carrying=trial.world
    Study.require(carrying.council?.phase==2 && carrying.council?.amount==1)
    Study.require(carrying.lineage?.members[first].life?.lastExchange(with:second)==nil)
    func cancelled(_ state:World) {
        var copy=state
        copy.assignmentStep();copy.assignmentStep()
        Study.require(copy.council?.phase==6 && copy.food==state.food+1 && copy.council?.amount==0)
        Study.require(copy.lineage?.members[first].life?.lastExchange(with:second)?.kind == .cancelledHelp)
    }
    var inherited=carrying
    inherited.lifeStart=m.started+1
    inherited.tick=max(inherited.tick,m.started+480)
    Study.require(inherited.deliveryLimit(m)==480)
    cancelled(inherited)
    var removed=carrying
    removed.lots[Study.value(m.kitchen)].use = .vacant
    cancelled(removed)
    var fleeing=carrying
    let runner=Study.value(fleeing.people.firstIndex{$0.identity==second})
    fleeing.people[runner].flee=fleeing.tick+5
    cancelled(fleeing)
    var expired=carrying
    expired.tick=m.started+limit
    cancelled(expired)
    let saved=try PropertyListEncoder().encode(trial)
    trial=try PropertyListDecoder().decode(Archive.self,from:saved)
    trial.advanceCalendar(m.started+limit+1-carrying.tick)
    let final=trial.world
    Study.require(final.council?.phase==4 && trial.validClock)
    Study.require(final.lineage?.members[first].life?.lastExchange(with:second)?.kind == .receivedMeal)
    Study.require(final.lineage?.members[second].life?.lastExchange(with:first)?.kind == .gaveMeal)
    var player=trial.past(w.tick)
    player.seek(final.tick,trial.commands)
    try Test.same(final,player.world)
    print("life-talk kitchen lane",lane,"delivery",Study.value(final.council).at-m.started,"limit",limit,"refunds and replay passed")
}

private func lifeTalkUpgrade(_ template:Setting,_ region:Region)throws {
    // Advance the v7 simulation without calling forward(), which migrates.
    // Take copies of that settlement at each historical feature boundary.
    let date=Date(timeIntervalSince1970:1_797_224_400)
    var setting=template
    setting.origin=CivilOrigin(date,TimeZone(secondsFromGMT:32400)!)
    setting.sparrowVersion=1;setting.streetVersion=2
    var old=Archive(seed:81,setting:setting,region:region)
    old.lastWall=CivilOrigin.instant(date)
    old.setInterval(Season.pulse)
    for _ in 0..<(120*Season.day/Season.pulse) {old.world.step()}
    old.setInterval(1)
    for version in 7...11 {
        if version==8 {old.startHouseholds()}
        if version==9 {old.startHydrology()}
        if version==10 {old.startWaterworks();old.startSparrowNesting()}
        if version==11 {old.startHousing()}
        var trial=old,w=old.world
        let adults=w.people.indices.filter{ i in
            guard let actor=w.resident(w.people[i]) else {return false}
            return actor.alive && actor.age(w.familyTime)>=18
        }
        Study.require(adults.count>=2 && trial.dynamics==version && trial.validClock,"missing v\(version) fixture")
        let side:Float=w.kitchen(P(6,-1.24)) != nil ? 1 : -1
        for i in w.people.indices where w.people[i].identity != nil {w.people[i].flee=w.tick+1}
        for (k,i) in adults.prefix(2).enumerated() {
            let p=P((6+Float(k))*side,-1.24)
            w.people[i].p=p;w.people[i].goal=p;w.people[i].next=w.tick+50
            w.people[i].trip=nil;w.people[i].crossing=nil;w.people[i].flee=0;w.people[i].intent="休憩";w.people[i].visitID=nil;w.people[i].nearSince=nil;w.people[i].passage=nil;w.people[i].detour=nil
            w.people[i].thirst=0.15;w.people[i].hunger=k==0 ? 0.94:0.15
        }
        w.rain=false
        let m=Study.value(w.meeting(true),"no kitchen in v\(version)")
        Study.require(m.voices==nil && w.deliveryLimit(m)==480)
        let yes=Answer(ask:true,agree:true,request:"食事を一人分もらえる？",reply:"食事を持ってくるね。")
        trial.world=w
        trial.snapshots=[Snapshot(world:w,count:trial.commands.count)]
        Study.require(trial.resolve(m,yes) && trial.validClock)
        let data=try PropertyListEncoder().encode(trial)
        trial=try PropertyListDecoder().decode(Archive.self,from:data)
        trial.forward()
        let live=trial.world
        Study.require(trial.dynamics==13 && trial.validClock && live.lifeStart==m.started+1)
        Study.require(live.council?.meeting.started==m.started && live.deliveryLimit(m)==480)
        var after=live
        after.council=nil
        let fresh=Study.value(after.meeting(true))
        Study.require(fresh.started==after.lifeStart && fresh.voices != nil)
        let differentStreet=abs(Walkway.row(fresh.site))>=10
        Study.require((after.deliveryLimit(fresh)>480)==differentStreet)
        var player=trial.past(w.tick)
        player.seek(live.tick,trial.commands)
        try Test.same(live,player.world)
        print("life-talk v\(version)→12",m.started,"→",fresh.started,"limits",live.deliveryLimit(m),after.deliveryLimit(fresh))
    }
}
