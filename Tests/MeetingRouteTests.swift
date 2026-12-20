import Foundation
import simd

// A recorded v12 village, advanced by the same pulses as the original run.
// Keep the first live Archive.forward() available for a migration mid-trip.
private func villageBeforeRoutes(north:Bool=false,seed:UInt64=81,days:Int=120)->Archive {
    let region=Region.japan(north)
    let date=Date(timeIntervalSince1970:1_797_224_400)
    var setting=Setting()
    setting.coastline=true;setting.terrain=north ? 2:1;setting.latitude=region.lat;setting.climate=region.climate
    setting.altitude=Float(region.heights.reduce(0){$0+max($1,0)})/Float(region.heights.count)
    setting.origin=CivilOrigin(date,TimeZone(secondsFromGMT:32400)!)
    setting.sparrowVersion=1;setting.streetVersion=2
    var a=Archive(seed:seed,setting:setting,region:region)
    a.lastWall=CivilOrigin.instant(date)
    a.startHouseholds();a.startHydrology();a.startWaterworks();a.startSparrowNesting()
    a.startHousing();a.startResidentLives()
    a.setInterval(Season.pulse)
    for _ in 0..<(days*Season.day/Season.pulse) {a.world.step()}
    a.setInterval(1)
    Study.require(a.world.socialStart==nil && a.dynamics==12 && a.validClock)
    return a
}

private func routePair(_ w:inout World,_ side:Float,_ lane:Float,_ item:String,x:Float=6,offset:Float=1) {
    let adults=w.people.compactMap{w.resident($0)}.filter{
        $0.alive && $0.age(w.familyTime)>=18 && ($0.life?.memories.first?.tick ?? w.tick)<=w.tick-80
    }.sorted{$0.personality.y>$1.personality.y}
    Study.require(adults.count>=2)
    let receiver=adults[0].id,helper=adults[adults.count-1].id
    for i in w.people.indices where w.people[i].identity != nil {
        let id=w.people[i].identity
        guard id==receiver || id==helper else {w.people[i].flee=w.tick+1;continue}
        let p=P(side*(id==helper ? x+offset:x),lane)
        w.people[i].p=p;w.people[i].goal=p;w.people[i].next=w.tick+100
        w.people[i].trip=nil;w.people[i].atCup=nil;w.people[i].crossing=nil
        w.people[i].flee=0;w.people[i].intent="休憩"
        w.people[i].thirst=id==receiver && item=="水" ? 0.94:0.2
        w.people[i].hunger=id==receiver && item=="食事" ? 0.94:0.2
    }
    w.rain=false
}

private func checkStep(_ w:World,_ i:Int,_ prior:Person) {
    let now=w.people[i]
    Study.require(distance(prior.p,now.p)<0.15,"step at \(w.tick)")
    if now.crossing==nil {Study.require(Walkway.clear(now.p))}
    if prior.crossing==nil && now.crossing==nil {
        Study.require(Walkway.clear((prior.p+now.p)*0.5),"cut corner")
    }
    if w.city {
        for q in [now.p,(prior.p+now.p)*0.5] where abs(q.x)>5.16 && abs(q.x)<28.3 {
            Study.require(abs(q.y-Walkway.row(q))>=1.15,"road at \(w.tick)")
        }
    }
}

private func streetDirections(_ source:World) {
    var w=source
    w.era=4
    Study.require(w.city)
    for sign:Float in [-1,1] {
        for x:Float in [7,25] {
            for lane:Float in [-1,1] {
                let start=P(sign*x,10+lane*1.28)
                let goal=P(sign*(x+1),10-lane*1.28)
                var a=Person(species:0,p:start,goal:goal,intent:"帰宅")
                // Someone inside the house no longer occupies the pavement.
                var inside=Person(species:0,p:start+P(sign*(x<15 ? -0.8:0.8),0),goal:goal,intent:"夜の休息")
                inside.passage=Doorway(lot:0,step:Doorway.frames,arrived:w.season?.elapsed)
                w.people=[a,inside]
                var changed=false
                for _ in 0..<180 {
                    let before=a
                    let moving=w.walkStreet(&a,0,1)
                    w.people[0]=a
                    checkStep(w,0,before)
                    if (a.p.y-10)*lane<0 {
                        if !changed {Study.require(x<15 ? abs(a.p.x)<5.16:abs(a.p.x)>28.3)}
                        changed=true
                    }
                    if !moving {break}
                }
                Study.require(changed && distance(a.p,goal)<0.20)
            }
        }
    }
}

private func routeDelivery(_ source:Archive,_ side:Float)throws {
    var trial=source
    // There is exactly one kitchen on this bank. The caller stands in
    // front of the courier, on the other side of the road from that door.
    trial.world.era=4
    let index=Study.value(trial.world.lots.indices.first{j in
        let p=trial.world.entrance(j)
        return p.x*side>6 && p.x*side<12 && abs(p.y)>0.9 && abs(p.y)<1.58
    })
    let door=trial.world.entrance(index)
    for i in trial.world.lots.indices where trial.world.lots[i].use == .home {trial.world.lots[i].use = .vacant}
    trial.world.lots[index].use = .home
    routePair(&trial.world,side,-copysign(1.28,door.y),"食事")
    let m=Study.value(trial.world.meeting(true))
    Study.require(m.kitchen==index && m.site==door && trial.world.deliveryLimit(m)==480)
    let i=Study.value(trial.world.people.firstIndex{$0.identity==m.helper})
    let j=Study.value(trial.world.people.firstIndex{$0.identity==m.receiver})
    let yes=Answer(ask:true,agree:true,request:"食事を一人分もらえる？",reply:"食事を持ってくるね。")
    trial.snapshots=[Snapshot(world:trial.world,count:trial.commands.count)]
    Study.require(trial.resolve(m,yes))
    var collected=false,handoff=0
    while trial.world.tick-m.started<480 && trial.world.council?.complete==false {
        let before=trial.world
        trial.forward()
        let w=trial.world,job=Study.value(w.council)
        for k in [i,j] {
            checkStep(w,k,before.people[k])
            if job.phase==0 || job.phase==3 {Study.require(w.people[k].p==before.people[k].p)}
        }
        if job.phase==8 {
            Study.require(distance(w.people[i].p,door)<0.39)
            collected=true
        }
        if before.council?.phase==8 && job.phase==2 {
            Study.require(job.amount==1 && before.food-w.food==1)
            var blocked=w
            blocked.hazards.append(Hazard(tick:w.tick,kind:6,p:.zero,intensity:1,depth:1,wind:0))
            blocked.assignmentStep();blocked.assignmentStep()
            Study.require(blocked.food==w.food+1 && blocked.council?.phase==6 && blocked.council?.amount==0)
        }
        if job.phase==3 {Study.require(w.faceToFace(i,j));handoff+=1}
    }
    Study.require(collected && handoff==21 && trial.world.council?.phase==4)
    try Test.same(trial.past(trial.world.tick).world,trial.world)
}

private func routeMigration(_ source:Archive)throws {
    var trial=source
    routePair(&trial.world,1,-1.24,"水")
    let m=Study.value(trial.world.meeting(false))
    trial.snapshots=[Snapshot(world:trial.world,count:trial.commands.count)]
    let yes=Answer(ask:true,agree:true,request:"水を一杯もらえる？",reply:"水を汲んでくるね。")
    Study.require(trial.resolve(m,yes))
    for _ in 0..<58 {trial.world.step()}
    let prior=trial.world
    Study.require(prior.council?.phase==1 && prior.socialStart==nil)
    trial.forward()
    let migrated=trial.world
    Study.require(trial.dynamics==13 && migrated.socialStart==prior.tick+1 && trial.validClock)
    Study.require(migrated.council?.meeting.site==m.site && migrated.council?.meeting.started==m.started)
    let bytes=try PropertyListEncoder().encode(trial)
    trial=try PropertyListDecoder().decode(Archive.self,from:bytes)
    while trial.world.tick-m.started<480 && trial.world.council?.complete==false {trial.forward()}
    Study.require(trial.world.council?.phase==4 && trial.world.council?.amount==0)
    try Test.same(trial.past(prior.tick).world,prior)
    try Test.same(trial.past(migrated.tick).world,migrated)
    try Test.same(trial.past(trial.world.tick).world,trial.world)
}

private func routeStroll(_ source:Archive)throws {
    var trial=source
    routePair(&trial.world,1,-1.24,"散歩")
    let m=Study.value(trial.world.invitation())
    let target=Study.value(m.slots?.first{Meeting.label($0)=="17時"})
    let yes=Answer(ask:true,agree:true,request:"夕方、一緒に散歩しない？",reply:"17時に橋で会おう。",proposed:target,confirmed:true)
    trial.snapshots=[Snapshot(world:trial.world,count:trial.commands.count)]
    Study.require(trial.resolve(m,yes))
    let i=Study.value(trial.world.people.firstIndex{$0.identity==m.helper})
    let j=Study.value(trial.world.people.firstIndex{$0.identity==m.receiver})
    var approached=false,paired=0
    while trial.world.tick-m.started<1400 && trial.world.council?.complete==false {
        let before=trial.world
        trial.setInterval(before.spanForActions(Season.pulse))
        trial.forward()
        let w=trial.world,job=Study.value(w.council)
        for k in [i,j] {
            if job.phase==10 {Study.require(w.people[k].p==before.people[k].p)}
            if job.phase==12 || job.phase==13 {checkStep(w,k,before.people[k])}
        }
        if job.phase==12 && !approached {
            var rain=w
            rain.rain=true
            var cancelled=job
            rain.stroll(&cancelled,rain.tick+50)
            Study.require(cancelled.phase==6 && cancelled.progress==nil)
            var late=job
            rain.rain=false
            rain.stroll(&late,rain.tick-45)
            Study.require(late.phase==6 && late.progress==nil)
            approached=true
        }
        if job.phase==13 {
            Study.require(w.untilAppointment(target)<=0 && w.people[i].crossing==nil && w.people[j].crossing==nil)
            if paired==0 {Study.require(distance(w.people[i].p,w.people[j].p)<1.4)}
            paired+=1
        }
    }
    let last=Study.value(trial.world.council)
    Study.require(approached && paired>=42 && last.phase==14 && last.progress?.completed==true)
    try Test.same(trial.past(trial.world.tick).world,trial.world)
}

// Starting on opposite sides of a crowded corner used to leave the
// carrier just short of the intake or the pair separated by a queue.
// Do not substitute a different source, lengthen the deadline or hand
// the item over while the recipient is still walking up.
private func busyIntake()throws {
    let town=villageBeforeRoutes(north:true,seed:18,days:365)
    Study.require(town.world.city)
    let starts:[(Float,Float,Float,Bool)]=[
        (-1,10.5,-0.83,false),(-1,11.5,-0.83,false),(-1,10.5,1,false),
        (1,9,-0.83,false),(1,10.5,-0.83,false),(-1,11.5,-0.83,true)
    ]
    for (side,x,offset,meal) in starts {
        var a=town
        let item=meal ? "食事":"水"
        routePair(&a.world,side,1.28,item,x:x,offset:offset)
        let m=Study.value(a.world.meeting(meal))
        Study.require(m.item==item && a.world.deliveryLimit(m)==480)
        if !meal {Study.require(m.site==P(side*4.08,1.28))}
        a.startSocialLife()
        let i=Study.value(a.world.people.firstIndex{$0.identity==m.helper})
        let j=Study.value(a.world.people.firstIndex{$0.identity==m.receiver})
        a.snapshots=[Snapshot(world:a.world,count:a.commands.count)]
        let yes=Answer(ask:true,agree:true,request:item+"を一人分もらえる？",reply:item+"を持ってくるね。")
        Study.require(a.resolve(m,yes))
        var drawn=0,contact=0
        while a.world.tick-m.started<480 && a.world.council?.complete==false {
            let before=a.world
            a.forward()
            let w=a.world,job=Study.value(w.council)
            for k in [i,j] {checkStep(w,k,before.people[k])}
            Study.require(job.meeting.site==m.site && job.meeting.started==m.started)
            if job.phase==8 {
                Study.require(distance(w.people[i].p,m.site)<0.39)
                drawn+=1
            }
            if job.phase==3 {
                Study.require(w.faceToFace(i,j) && distance(w.people[i].p,w.people[j].p)<0.88)
                contact+=1
            }
        }
        Study.require(drawn==12 && contact==21 && a.world.council?.phase==4,
                      "blocked delivery \(item) \(side*x) offset \(offset)")
        try Test.same(a.past(a.world.tick).world,a.world)
        print("BUSY_DELIVERY_OK",item,side*x,offset,a.world.tick-m.started,"ticks")
    }
}

func meetingRouteTests()throws {
    try busyIntake()
    var village=villageBeforeRoutes()
    try routeMigration(village)
    village.forward()
    streetDirections(village.world)
    for side:Float in [-1,1] {try routeDelivery(village,side)}
    try routeStroll(village)
    print("meeting routes, handoff, deadlines and replay OK")
}
