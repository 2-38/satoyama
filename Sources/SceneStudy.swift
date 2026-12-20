import MetalKit

// Exercise the same compact representation delivered to a separate .saver.
// Compare the scene under identical light and framing, before display dimming.
func inspectScenery(_ r:Renderer)throws {
    try inspectPictureEdges()
    try inspectWagtailScene()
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

func inspectWagtailScene()throws {
    let region=Region.japan(false)
    let setting=Setting(coastline:true,latitude:region.lat,climate:region.climate,terrain:1)
    var w=Archive.natural(seed:18,setting:setting,region:region,
        at:Date(timeIntervalSince1970:1_797_224_400),zone:TimeZone(secondsFromGMT:32400)!).world
    var frames=[Scenery.Motion](),states=[WagtailScene]()
    for j in 0..<36 {
        w.step()
        let birds=Study.value(w.wagtails).scene
        states.append(birds)
        frames.append(Scenery.Motion(w,100+Double(j)*0.1))
        for id in Wagtail.allCases {
            let i=id.rawValue
            Study.require(Watch.slots(w).contains(i) && id.present(w))
            let field=Study.value(FieldBird(rawValue:i))
            let camera=Watch.view(w,w.seconds,i)
            Study.require(distance(camera.center,birds[id].center(field.height))<0.001)
        }
    }
    var pic=Scenery(w,region)
    pic.motion=frames
    let encoder=PropertyListEncoder()
    let bytes=try encoder.encode(pic)
    // A private update alone cannot change even one byte of the published
    // poses. Compare the narrow channel separately from unrelated scenery.
    let before=try encoder.encode(pic.wagtails)
    w.wagtails?.lives?.white.learned[0].risk=0.94
    w.wagtails?.lives?.white.subject=BankVisitor(Person(species:0,p:.zero,goal:.zero,identity:876543))
    w.wagtails?.lives?.white.action = .wary
    let after=try encoder.encode(Scenery(w,region).wagtails)
    Study.require(before==after && Scenery.Motion(w,103.5).wagtails==frames.last?.wagtails)
    let saved=try PropertyListDecoder().decode(Scenery.self,from:bytes)
    var copy=Study.value(saved.scene()),picture:Scenery?=saved
    Study.require(copy.wagtails?.lives==nil && copy.wagtails?.scene==states.last && bytes.count<524288)
    let playback=Scenery.Playback(saved)
    for j in 1..<states.count {
        playback.apply(&copy,&picture,102.65+(Double(j)-0.75)*0.1)
        Study.require(copy.wagtails?.scene==states[j-1].between(states[j],0.25))
    }
    var bad=saved
    bad.wagtails?.black.peck = .nan;Study.require(bad.scene()==nil)
    bad=saved;bad.wagtails?.insects.append(0);Study.require(bad.scene()==nil)
    bad=saved;bad.motion?[2].wagtails?.white.spread=5;Study.require(bad.scene()==nil)
    bad=saved;bad.wagtails=nil;Study.require(bad.scene()==nil)
    print("wagtails",states.count,"shared poses and O cameras",bytes.count,"bytes")
    inspectWagtailMesh()
    inspectWagtailWatch(w)
}

// Inspect the actual generated vertices. The tip must meet the insect,
// and the toes must still touch the perch when the body bends to feed.
private func inspectWagtailMesh() {
    for id in Wagtail.allCases {
        let field=Study.value(FieldBird(rawValue:id.rawValue))
        let mesh=Mesh()
        var bird=WagtailPose(p:.zero,level:0,yaw:0)
        bird.peck=1
        mesh.pose(bird.center(field.height))
        mesh.plumage(field,1.73,0,false,false,nil,bird)
        let aim=V(0,0.0023,0.05)
        let nearest=Study.value(mesh.v.lazy.map{distance(aim,$0.p.xyz)}.min())
        let toe=Study.value(mesh.v.lazy.filter{abs($0.p.z)<0.018}.map{$0.p.y}.min())
        let head=Study.value(mesh.v.lazy.filter{$0.p.z>0.035}.map{$0.p.y}.min())
        Study.require(nearest<0.0003 && abs(toe)<0.001 && head>0.001)
        print("wagtail mesh",id,"bill error",nearest,"feet",toe)
    }
}

private func inspectWagtailWatch(_ input:World) {
    var w=input
    var previous=[Camera?](repeating:nil,count:2)
    var outer:Float=0
    for _ in 0..<420 {
        let last=w
        w.step()
        for u:Float in [0,1/3,2/3] {
            let now=w.interpolated(from:last,u)
            let pose=Study.value(now.wagtails).scene
            for id in Wagtail.allCases {
                let reduced=id == .black
                let camera=Watch.view(now,now.seconds,id.rawValue,nil,after:previous[id.home],elapsed:1/30,reduced:reduced)
                let field=Study.value(FieldBird(rawValue:id.rawValue))
                let center=pose[id].center(field.height)
                let z=normalize(camera.center-camera.eye)
                let x=normalize(cross(z,up))
                let p=center-camera.eye
                let depth=dot(p,z)
                let gap=max(abs(dot(p,x))*9/16,abs(dot(p,cross(x,z))))*2.14/depth
                Study.require(depth>0.12 && gap<0.95,"O camera lost \(id) at \(now.tick)")
                outer=max(outer,gap)
                previous[id.home]=camera
            }
        }
    }
    print("wagtail O tracking 2520 views, furthest normalised centre",outer)
}
