import MetalKit

// Exercise the same compact representation delivered to a separate .saver.
// Compare the scene under identical light and framing, before display dimming.
func inspectScenery(_ r:Renderer)throws {
    try inspectPictureEdges()
    for north in [false,true] {
        let region=Region.japan(north)
        let tag=north ? "north":"south"
        var w=World(seed:81,setting:Setting(coastline:true,latitude:region.lat,climate:region.climate,terrain:north ? 2:1))
        for t in [488,48080,96080] {
            while w.tick<t {w.step()}
            var scene=Scenery(w,region)
            scene.motion=(0..<36).map{Scenery.Motion(w,Double($0)*0.1)}
            let data=try PropertyListEncoder().encode(scene)
            let decoded=try PropertyListDecoder().decode(Scenery.self,from:data)
            guard let copy=decoded.scene(),let land=decoded.region else {Study.fail("missing picture")}
            Study.require(copy.tick==w.tick && copy.people.count==w.people.count)
            let houses=BayRelief(region),restored=BayRelief(land)
            var humans=0,colors=0,orders=0,poses=0,candidates=[Int]()
            for i in w.people.indices {
                let a=w.people[i],b=copy.people[i]
                if a.pace != b.pace {poses+=1}
                if let person=w.resident(a) {
                    let age=person.age(w.familyTime)
                    humans+=1
                    let original=Outfit(Study.value(a.identity),age,w.era>=3,a.assignment != nil)
                    let figure=decoded.figure(i)
                    let received=Outfit(Study.value(figure?.serial ?? b.identity),age,copy.era>=3,figure?.working ?? (b.assignment != nil))
                    if original.coat != received.coat {colors+=1}
                    if original.worker != received.worker {orders+=1}
                    if a.identity != b.identity && age>=18 {candidates.append(i)}
                }
            }
            let counts=zip(w.community.values,copy.community.values).filter{$0 != $1}.count
            print(tag,t,"residents",humans,"coat",colors,"work",orders,"stride",poses,"abundance",counts,
                  "bounds",houses.columns,restored.columns,"light",w.daylight,decoded.sunlight ?? copy.daylight,
                  "wet",w.reservoir.wetTop,copy.reservoir.wetTop,"bytes",data.count)
            Study.require(colors==0 && poses==0 && orders==0 && counts==0 && data.count<524288)
            Study.require(houses.elevation==restored.elevation && decoded.sunlight==w.daylight)
            Study.require(w.reservoir.wetTop==copy.reservoir.wetTop && Watch.slots(w)==Watch.slots(copy))
            if t==488 || !north {
                let id=candidates.min{length_squared(w.people[$0].p)<length_squared(w.people[$1].p)} ?? Study.value(w.people.firstIndex{$0.species==0})
                let a=w.people[id]
                let focus=pos(a.p)+up*(w.resident(a)?.stature(t) ?? 1)
                print("subject",id,a.p,a.identity ?? -1,copy.people[id].identity ?? -1)
                let view=Camera(center:focus+up*0.25,yaw:a.heading+0.52,pitch:0.25,radius:2.5).unobstructed(w)
                for shadow in [false,true] {
                    let test=shadow ? copy:w
                    r.picture=shadow ? decoded:nil
                    r.region(shadow ? land:region,test.setting.seed)
                    let name="\(tag)-\(t)-"+(shadow ? "shared":"game")
                    r.camera=Camera(center:V(0,0,-69),yaw:-0.14,pitch:0.88,radius:61)
                    try capture(r,test,name+"-bay.png",1600,900)
                    r.camera=view
                    try capture(r,test,name+"-life.png",1600,900)
                }
            }
        }
    }
}

private func inspectPictureEdges()throws {
    let decoder=PropertyListDecoder()
    let marker="not-for-the-saver"
    var w=World(seed:81,setting:Setting(coastline:true,latitude:-58.4375))
    for _ in 0..<488 {w.step()}
    Study.require(w.people.count>=3 && w.lineage?.members.isEmpty==false)
    w.lineage?.members[0].name=marker
    w.people[0].intent="頼む";w.people[1].intent="返事"
    w.people[2].intent=marker
    w.gifts.append(Event(tick:w.tick,kind:2,p:w.people[0].p,name:marker,recipient:marker))
    let whereMet=Meeting(started:475,helper:1,receiver:0,site:w.people[0].p,text:marker)
    let words=Answer(ask:true,agree:true,request:marker,reply:marker)
    w.council=Agreement(meeting:whereMet,answer:words,at:475)
    let region=Region(lat:-58.4375,lon:179.25,width:32,heights:Array(repeating:1,count:288*144),name:marker,source:marker)
    var item=Scenery(w,region)
    Study.require(item.figure(0)?.expression?.engaged==true && item.figure(2)?.pose==nil)
    Study.require(item.setting?.latitude != region.lat && item.setting?.climate==nil && item.sunlight != nil)
    Study.require(item.region?.heights==region.heights && item.region?.lon==0 && item.region?.lat==0)
    guard let bird = w.ecology.animals.firstIndex(where: { $0.flight != nil }) else {Study.fail("missing sparrow")}
    let birdID = w.ecology.animals[bird].id
    w.ecology.animals[bird].flight = SparrowFlight()
    let talk=Scenery.Motion(w,100)
    let climb = SparrowFlight(height:0.15, vertical:1.5, bank:0.20, spread:0.91)
    w.ecology.animals[bird].flight = climb
    w.ecology.animals.reverse()
    w.council?.phase=3;w.council?.at=w.tick;w.people[0].intent="受け取る"
    w.people[1].intent="水を渡す";w.tick+=1
    let pass=Scenery.Motion(w,100.1)
    w.council=nil;w.people[0].intent="水飲み";w.people[1].intent="散歩";w.tick+=1
    w.people[0].atCup=BowlVisit(key:marker,slot:w.people[0].p,start:w.tick-8,hold:8)
    let drink=Scenery.Motion(w,100.2)
    w.people[0].atCup=nil;w.people[0].intent="散歩";w.tick+=1
    w.people.swapAt(0,1)
    item=Scenery(w,region)
    item.motion=[talk,pass,drink,Scenery.Motion(w,100.3)]
    let data=Study.value(item.encoded(),"unable to pack scenery")
    Study.require(data.range(of:Data(marker.utf8))==nil)
    let saved=try decoder.decode(Scenery.self,from:data)
    let trail=Scenery.Playback(saved)
    for i in 0..<4 {
        var at=Study.value(saved.scene(),"invalid snapshot"),frame:Scenery?=saved
        trail.apply(&at,&frame,102.65+Double(i)*0.1-0.00000001)
        let person=at.people[1]
        Study.require(person.intent==["頼む","受け取る","水飲み","散歩"][i])
        Study.require((person.atCup?.hold==8)==(i==2) && (frame?.figure(1)?.expression?.engaged==true)==(i==0))
        Study.require((frame?.passing != nil)==(i==1))
    }
    var mid=Study.value(saved.scene(),"invalid snapshot"),picture:Scenery?=saved
    trail.apply(&mid,&picture,102.70)
    let pose=Study.value(mid.ecology.animals.first(where: { $0.id == birdID })?.flight)
    Study.require(abs(pose.height-0.075)<0.00001 && abs(pose.spread-0.455)<0.00001)
    var invalid=saved
    Study.require(invalid.wild?.isEmpty==false)
    invalid.wild?[0].flight=SparrowFlight(height:.nan)
    Study.require(invalid.scene()==nil)
    for j in w.ecology.animals.indices {item.wild?[j].flight=nil}
    item.motion=nil;item.extendedCoast=nil;item.abundance=nil;item.groundWater=nil;item.sunlight=nil
    for i in w.people.indices {
        item.figures?[i].pose=nil;item.figures?[i].pace=nil;item.figures?[i].working=nil
    }
    let old=try decoder.decode(Scenery.self,from:Study.value(item.encoded(),"unable to pack scenery"))
    Study.require(Study.value(old.scene(),"invalid snapshot").people.count==w.people.count)
    item.abundance=[99];Study.require(item.scene()==nil);item.abundance=nil
    item.figures?[0].serial=Int.max;Study.require(item.scene()==nil)
    var crowded=w
    crowded.people=(0..<128).map{w.people[$0%w.people.count]}
    crowded.ecology.animals=(0..<256).map{w.ecology.animals[$0%w.ecology.animals.count]}
    var maximum=Scenery(crowded,region)
    maximum.motion=(0..<36).map{ j in
        crowded.people[0].p.x=Float(j)
        return Scenery.Motion(crowded,100+Double(j)*0.1)
    }
    let raw=try PropertyListEncoder().encode(maximum)
    let packed=Study.value(maximum.encoded(),"unable to pack scenery")
    let result=try decoder.decode(Scenery.self,from:packed)
    Study.require(result.scene()?.people.count==128 && packed.count<524288)
    if raw.count>=524288 {Study.require(result.motion==nil)}
    print("gesture clock, privacy, reordered actors and legacy OK; dense scene",raw.count,packed.count)
}
