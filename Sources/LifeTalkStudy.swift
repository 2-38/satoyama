import Foundation
import simd

// Use copies of one settlement, never a player slot. Cast the same two adults
// in every arm. Only the circumstances are set, never a model decision.
func lifeTalkStudy() throws {
    let region=Region.japan(false)
    var setting=Setting()
    setting.coastline=true;setting.terrain=1
    setting.latitude=region.lat;setting.climate=region.climate
    setting.altitude=Float(region.heights.reduce(0){$0+max($1,0)})/Float(region.heights.count)
    var base=Archive.natural(seed:81,setting:setting,region:region,
                             at:Date(timeIntervalSince1970:1_797_224_400),zone:TimeZone(secondsFromGMT:32400)!)
    base.advanceCalendar(120*Season.day)
    var w=base.world
    let adults=w.people.compactMap{w.resident($0)}.filter{
        $0.alive && $0.age(w.familyTime)>=18 && ($0.life?.memories.first?.tick ?? w.tick)<=w.tick-80
    }
        .sorted{$0.personality.y>$1.personality.y}
    Study.require(adults.count>=2 && w.era>=1 && w.lifeStart != nil)
    let first=adults[0].id,second=adults[adults.count-1].id
    let side:Float=w.kitchen(P(6,-1.24)) != nil ? 1 : -1
    func meetByRoad(_ scene:inout World) {
        for i in scene.people.indices where scene.people[i].identity != nil {
            let id=scene.people[i].identity
            guard id==first || id==second else {scene.people[i].flee=scene.tick+1;continue}
            let p=P((id==first ? 6:7)*side,-1.24)
            scene.people[i].p=p;scene.people[i].goal=p;scene.people[i].next=scene.tick+100
            scene.people[i].thirst=0.2;scene.people[i].hunger=0.2
            scene.people[i].trip=nil;scene.people[i].crossing=nil;scene.people[i].flee=0;scene.people[i].intent="休憩";scene.people[i].visitID=nil;scene.people[i].nearSince=nil;scene.people[i].passage=nil;scene.people[i].detour=nil
        }
        scene.rain=false
    }
    meetByRoad(&w)
    base.world=w
    let asker=Study.value(w.people.firstIndex{$0.identity==first})
    let helper=Study.value(w.people.firstIndex{$0.identity==second})
    let encoder=JSONEncoder();encoder.outputFormatting = .sortedKeys
    try ResidentEngine.shared.loadStudy()
    defer {ResidentEngine.shared.stop()}
    print("life-talk model",ResidentEngine.shared.model.title,"controlled pair",first,second,"day",w.day)
    var total=0,spoken=0,generated=0
    var delivered:Archive?
    func run(_ label:String,_ a:LifeEvent?=nil,_ b:LifeEvent?=nil,lonely:Int=0,meal:Bool?=nil,busy:Bool=false,
             continuing:Archive?=nil)throws {
        var trial=continuing ?? base
        for id in [first,second] where continuing==nil {
            let other=id==first ? second:first
            var life=Study.value(trial.world.lineage?.members[id].life)
            life.goal=id==first ? .friends:(meal==true ? .fields:.water)
            life.motive=id==first ? .visitor:.practice
            life.progress=0;life.lastPractice=0;life.goalSince=w.day
            life.mood = .calm;life.strength=0;life.feeling=nil;life.continuity?.other=nil
            if lonely>0 && id==first {life.mood = .lonely;life.strength=lonely;life.feeling = .alone}
            let exchange=(id==first ? a:b).map{LifeMemory(kind:$0,tick:w.tick-80,day:w.day-1,other:other)}
            life.bonds.removeAll{$0.other==other}
            if life.bonds.count>=ResidentLife.bondLimit {life.bonds.removeFirst()}
            life.bonds.append(LifeBond(other:other,trust:18,tick:w.tick-80,day:w.day-1,exchange:exchange))
            trial.world.lineage!.members[id].life=life
        }
        if let meal {
            if meal {trial.world.people[asker].hunger=0.94}
            else {trial.world.people[asker].thirst=0.94}
        }
        if busy {trial.world.people[helper].intent="普請"}
        Study.require(trial.world.validResidentLives,"invalid controlled lives in \(label)")
        let m=Study.value(trial.world.nextConversation(ahead:18),"missing \(label)")
        let reversed=continuing != nil && m.receiver==second
        Study.require(m.receiver==(reversed ? second:first) && m.helper==(reversed ? first:second) && m.meal==meal,
                      "different pair or purpose in \(label)")
        Study.require(m.voices?.first.exchange==(reversed ? b:a) && m.voices?.second.exchange==(reversed ? a:b))
        print("life-talk speakers",label,m.receiver,m.helper)
        print("case",label,"first",m.perspective(first:true),"second",m.perspective(first:false))
        trial.snapshots=[Snapshot(world:trial.world,count:trial.commands.count)]
        let ready=DispatchSemaphore(value:0)
        var reply:Answer?
        let task=LocalTalk.shared.request(m){answer,elapsed in
            print("life-talk latency",elapsed)
            reply=answer;ready.signal()
        }
        guard ready.wait(timeout:.now()+50) == .success,let answer=reply else {
            task.cancel();Study.fail("missing inference in \(label)")
        }
        Study.require(trial.resolve(m,answer),"invalid model result in \(label)")
        Study.require(trial.world.council?.meeting.voices==nil)
        if answer.ask {
            Study.require(!busy || !answer.agree)
            spoken+=1;generated+=answer.fullLines ?? 0
        } else {Study.require(answer.silent==true)}
        let start=trial.world.tick
        if answer.ask {trial.advanceCalendar(meal==nil ? 6*Season.hour:w.deliveryLimit(m)+1)}
        let saved=try PropertyListEncoder().encode(trial)
        let copy=try PropertyListDecoder().decode(Archive.self,from:saved)
        Study.require(copy.validClock,"invalid recording in \(label)")
        var film=copy.past(start)
        film.seek(trial.world.tick,copy.commands)
        let live=try encoder.encode(trial.world),replayed=try encoder.encode(film.world)
        Study.require(live==replayed && trial.world.council?.complete==true,"replay mismatch in \(label)")
        if label=="water",copy.world.council?.phase==4 {delivered=copy}
        total+=1
        print("life-talk result",label,"ask",answer.ask,"agree",answer.agree,
              answer.request,answer.firstGenerated==true,answer.reply,answer.replyGenerated==true,
              "phase",Study.value(trial.world.council).phase,"replay",live==replayed)
        print("outcome",label,Study.value(trial.world.council).receipt)
        fflush(stdout)
    }
    try run("neutral")
    try run("lonely",lonely:48)
    try run("faded",lonely:6)
    try run("received",.receivedWater,.gaveWater)
    try run("delivered",.gaveMeal,.receivedMeal)
    try run("walked",.walked,.walked)
    try run("cancelled",.cancelledWalk,.cancelledWalk)
    try run("water",meal:false)
    try run("water-busy",meal:false,busy:true)
    try run("meal",.turnedDown,.declined,meal:true)
    // Unlike the controlled recollections above, this pair really exchanged
    // water, was saved, and met again. Restage just the roadside encounter.
    if let delivered,let job=delivered.world.council {
        for days in [0,30] {
            var again=delivered
            if days==0 {
                while again.world.tick-job.at<=340 {again.forward()}
            } else {
                again.advanceCalendar(days*Season.day)
                // Keep the evacuation real. Wait until the village is safe
                // rather than staging a friendly chat during a disaster.
                for _ in 0..<14 {
                    if !again.world.activeHazard {break}
                    Study.require(again.world.nextConversation(ahead:18)==nil)
                    print("life-talk evacuation takes priority on day",again.world.day)
                    again.advanceCalendar(Season.day)
                }
                Study.require(!again.world.activeHazard)
            }
            meetByRoad(&again.world)
            Study.require(again.world.lineage?.members[first].life?.lastExchange(with:second)?.tick==job.at)
            Study.require(again.world.lineage?.members[second].life?.lastExchange(with:first)?.tick==job.at)
            print("life-talk saved delivery",job.at,"next encounter",again.world.tick,"days",again.world.day-w.day)
            try run(days==0 ? "after-water":"month-after-water",.receivedWater,.gaveWater,continuing:again)
        }
    } else {
        print("life-talk no completed water transfer to revisit")
    }
    Study.require(spoken>0 && generated>0)
    print("life-talk passed",total,"spoken",spoken,"silent",total-spoken,
          "model lines",generated,"other two-turn lines",spoken*2-generated)
}
