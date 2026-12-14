import Foundation
import simd

func waterTrials() throws {
    var a=Archive()
    var distinct=Set<String>()
    for _ in 1...4200 {
        a.forward()
        if a.world.tick%30 != 0 {continue}
        let humans=a.world.people.filter{$0.species==0}.sorted{$0.thirst>$1.thirst}
        guard humans.count>=2,humans[0].thirst>humans[1].thirst+0.12,
              let id=humans[0].actorKey,!distinct.contains(id) else {continue}
        var b=a
        b.inject(2,humans[0].p,request:"trial")
        for _ in 0..<38 {b.forward()}
        let took=b.world.sips?.contains{$0.actor==id && $0.selected==true}==true
        print("unique",a.world.tick,id,humans[0].thirst,humans[1].thirst,took)
        if took {distinct.insert(id)}
        try Test.same(b.world,b.past(b.world.tick).world)
    }
    var c=Archive()
    for _ in 0..<363 {c.forward()}
    c.inject(2,c.world.people[0].p,request:"pair",legacy:true)
    for _ in 0..<40 {c.forward()}
    let confirmed=Set((c.world.sips ?? []).filter{$0.selected==true}.map{$0.actor})
    Study.require(confirmed.contains("person:0") && confirmed.contains("person:3"))
    let data=try PropertyListEncoder().encode(c)
    let loaded=try PropertyListDecoder().decode(Archive.self,from:data)
    try Test.same(c.world,loaded.past(c.world.tick).world)
    // A drink beside a newly placed gift, without choosing to go to it.
    var nearby=Archive()
    let p=nearby.world.people[0].p
    nearby.inject(2,p,request:"vicinity",legacy:true)
    nearby.world.people[0].intent="水飲み"
    nearby.world.people[0].next=55
    nearby.world.people[0].goal=p
    nearby.forward()
    Study.require(nearby.world.sips?.first{$0.actor=="person:0"}?.selected==false)
    print("water evidence OK",confirmed.sorted())
}

// Reconstruct the isolated external client run from the event and its fixed
// seed. Compare against the final read-only observation from that process.
func visitorReplay()throws {
    let raw=try Data(contentsOf:URL(fileURLWithPath:"Tests/Fixtures/visit1.json"))
    let observed=try JSONSerialization.jsonObject(with:raw) as! [String:Any]
    // Reconstruct the exact simulation revision that produced visit1.json.
    var legacy=Setting()
    legacy.sparrowVersion=nil
    var a=Archive(setting:legacy)
    a.id=UUID(uuidString:observed["world"] as! String)!
    for _ in 0..<488 {a.forward()}
    let key="kan-pet-drink1",target="pet:4"
    let cat=a.world.people.first{$0.actorKey==target}!
    Study.require(cat.species==2)
    a.inject(2,cat.p,request:key,recipient:target,legacy:true)
    while a.world.tick<592 {
        a.forward()
        if [489,499,585,592].contains(a.world.tick),let e=a.world.sips?.first(where:{$0.actor==target}) {
            print("pet",a.world.tick,e.before,e.after,e.selected==true)
        }
    }
    let file=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer {try? FileManager.default.removeItem(at:file)}
    let store=Store(url:file.appendingPathComponent("visitor.plist"))
    try store.save(&a)
    let loaded=try store.load()
    let w=loaded.past(592).world
    try Test.same(w,a.world)
    Study.require(w.tick==observed["tick"] as! Int && w.era==observed["era"] as! Int && w.rain==observed["rain"] as! Bool)
    func number(_ record:[String:Any],_ field:String)->Float {(record[field] as! NSNumber).floatValue}
    Study.require(w.food==number(observed,"food") && w.water==number(observed,"water"))
    let people=observed["people"] as! [[String:Any]],animals=observed["wildlife"] as! [[String:Any]]
    let lots=observed["lots"] as! [[String:Any]],drinks=observed["drinks"] as! [[String:Any]]
    Study.require(w.people.count==people.count && w.ecology.animals.count==animals.count && w.lots.count==lots.count && w.sips?.count==drinks.count)
    for (a,p) in zip(w.people,people){
        Study.require(a.actorKey==p["id"] as? String && a.thirst==number(p,"thirst") && a.hunger==number(p,"hunger"))
        Study.require(a.p==P(number(p,"x"),number(p,"z")) && a.intent==p["intent"] as! String)
    }
    for (a,p) in zip(w.ecology.animals,animals){
        Study.require("wild:"+String(a.id)==p["id"] as! String && a.energy==number(p,"energy"))
        Study.require(a.p==P(number(p,"x"),number(p,"z")) && a.state==p["state"] as! String)
    }
    for (a,p) in zip(w.lots,lots){
        Study.require(String(describing:a.use)==p["use"] as! String && Float(a.damage)==number(p,"damage"))
    }
    for (e,p) in zip(w.sips!,drinks) {
        Study.require(e.actor==p["actor"] as! String && e.tick==p["tick"] as! Int && e.request==key)
        Study.require(e.before==number(p,"before") && e.after==number(p,"after"))
        Study.require((e.selected==true)==(p["source"] as! String=="selectedGift"))
    }
    print("external observation + disk + replay OK",w.tick,people.count,animals.count,lots.count,drinks.count)
}

func rimTrials()throws {
    // The first lap must coincide with the recorded sip for every identity.
    // Interpolation and rewinding must not change the simulation.
    for species in [1,2] {
        var a=Person(species:species,p:.zero,goal:.zero)
        Study.require(a.drinkingMotion(1).dip==0)
        a.atCup=BowlVisit(key:"rim",slot:.zero,start:0)
        var last:Float=0
        for tick in 1...7 {
            a.atCup?.hold=tick
            Study.require(abs(a.drinkingMotion(0).dip-last)<0.00001)
            last=a.drinkingMotion(1).dip
            if tick<7 {Study.require(a.drinkingMotion(1).lap<1)}
        }
        Study.require(last==1 && a.drinkingMotion(1).lap==1)
        for age in 1...5 {
            a.atCup?.leaving=age
            Study.require(abs(a.drinkingMotion(0).dip-last)<0.00001)
            let next=a.drinkingMotion(1).dip
            Study.require(next<last)
            last=next
        }
        Study.require(last==0)
    }
    try cupTiming()
    try visitorReplay()
    var baseline=Archive()
    for _ in 0..<488 {baseline.forward()}
    for target in ["pet:4","pet:5","person:2"] {
        var a=baseline
        let p=a.world.people.first{$0.actorKey==target}!.p
        guard let bowl=a.inject(2,p,request:"rim",recipient:target) else {Study.fail("placement")}
        print("placed",target,p,bowl)
        var control=a.world
        for i in control.people.indices {control.people[i].flee=control.tick+30}
        for _ in 0..<22 {control.step()}
        Study.require((control.sips ?? []).isEmpty)
        var minDistance:Float=99,minOther:Float=99
        for j in 1...160 {
            a.forward()
            for sip in a.world.sips ?? [] where sip.tick==a.world.tick {
                let actor=a.world.people.first{$0.actorKey==sip.actor}!
                Study.require((actor.atCup?.hold ?? 0)>=(actor.species==0 ? 17:7))
                Study.require(abs(distance(actor.p,bowl)-actor.reach(a.world.tick))<0.026)
            }
            if j==13 {a=try PropertyListDecoder().decode(Archive.self,from:PropertyListEncoder().encode(a))}
            let active=a.world.people.filter{$0.atCup != nil}
            Study.require(active.count<=1)
            for b in a.world.people {
                let d=distance(b.p,bowl)
                minDistance=min(minDistance,d)
                if b.atCup==nil {minOther=min(minOther,d)}
                if j%10==1 && b.actorKey==target {print(j,b.intent,d,b.atCup?.hold ?? -1,b.thirst)}
            }
        }
        print("min",minDistance,minOther,"sips",(a.world.sips ?? []).map{($0.actor,$0.tick,$0.before,$0.after)})
        Study.require(a.world.sips?.first?.actor==target && minOther>=0.36)
        try Test.same(a.world,a.past(a.world.tick).world)
    }
}

// Current commands allow a deliberate cup return. Old records carry no flag.
func cupTiming()throws {
    var base=Archive()
    for _ in 0..<488 {base.forward()}
    let actor=base.world.people.first{$0.identity==2}!
    for current in [false,true] {
        var a=base
        _=a.inject(2,actor.p,request:"timing",recipient:"person:2")
        if !current {
            a.commands[a.commands.count-1].cupReturn=nil
            a.world.gifts[a.world.gifts.count-1].cupReturn=nil
            a.world.effects[a.world.effects.count-1].cupReturn=nil
        }
        var release=0
        var thirst:Float?
        for _ in 1...112 {
            a.forward()
            let subject=a.world.people.first{$0.identity==2}!
            if subject.atCup?.hold==20 {
                var interruption=a.world
                let idx=interruption.people.firstIndex{$0.identity==2}!
                interruption.people[idx].flee=interruption.tick+30
                let prior=interruption.sips?.first?.after
                interruption.step()
                Study.require(interruption.people[idx].atCup==nil && interruption.people[idx].intent != "水飲み")
                Study.require(interruption.sips?.first?.after==prior)
                print("cup interrupted",current,interruption.people[idx].intent)
            }
            if let step=subject.atCup?.leaving {
                release+=1
                if step==0 {thirst=subject.thirst}
                Study.require(abs(subject.thirst-(thirst!+Float(step)*0.00082))<0.00001)
                if step==3 {
                    let copy=try PropertyListDecoder().decode(Archive.self,from:PropertyListEncoder().encode(a))
                    try Test.same(copy.past(copy.world.tick).world,a.world)
                    a=copy
                }
            }
        }
        print("cup return ticks",current,release)
        Study.require(release==(current ? 23:6))
        Study.require(a.world.sips?.filter{$0.actor=="person:2" && $0.request=="timing"}.count==1)
        try Test.same(a.world,a.past(a.world.tick).world)
    }
}
