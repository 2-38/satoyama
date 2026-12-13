import Foundation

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
    c.inject(2,c.world.people[0].p,request:"pair")
    for _ in 0..<40 {c.forward()}
    let confirmed=Set((c.world.sips ?? []).filter{$0.selected==true}.map{$0.actor})
    precondition(confirmed.contains("person:0") && confirmed.contains("person:3"))
    let data=try PropertyListEncoder().encode(c)
    let loaded=try PropertyListDecoder().decode(Archive.self,from:data)
    try Test.same(c.world,loaded.past(c.world.tick).world)
    // A drink beside a newly placed gift, without choosing to go to it.
    var nearby=Archive()
    let p=nearby.world.people[0].p
    nearby.inject(2,p,request:"vicinity")
    nearby.world.people[0].intent="水飲み"
    nearby.world.people[0].next=55
    nearby.world.people[0].goal=p
    nearby.forward()
    precondition(nearby.world.sips?.first{$0.actor=="person:0"}?.selected==false)
    print("water evidence OK",confirmed.sorted())
}

// Reconstruct the isolated external client run from the event and its fixed
// seed. Compare against the final read-only observation from that process.
func visitorReplay()throws {
    let raw=try Data(contentsOf:URL(fileURLWithPath:"Tests/Fixtures/visit1.json"))
    let observed=try JSONSerialization.jsonObject(with:raw) as! [String:Any]
    var a=Archive()
    a.id=UUID(uuidString:observed["world"] as! String)!
    for _ in 0..<488 {a.forward()}
    let key="kan-pet-drink1",target="pet:4"
    let cat=a.world.people.first{$0.actorKey==target}!
    precondition(cat.species==2)
    a.inject(2,cat.p,request:key,recipient:target)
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
    precondition(w.tick==observed["tick"] as! Int && w.era==observed["era"] as! Int && w.rain==observed["rain"] as! Bool)
    func number(_ record:[String:Any],_ field:String)->Float {(record[field] as! NSNumber).floatValue}
    precondition(w.food==number(observed,"food") && w.water==number(observed,"water"))
    let people=observed["people"] as! [[String:Any]],animals=observed["wildlife"] as! [[String:Any]]
    let lots=observed["lots"] as! [[String:Any]],drinks=observed["drinks"] as! [[String:Any]]
    precondition(w.people.count==people.count && w.ecology.animals.count==animals.count && w.lots.count==lots.count && w.sips?.count==drinks.count)
    for (a,p) in zip(w.people,people){
        precondition(a.actorKey==p["id"] as? String && a.thirst==number(p,"thirst") && a.hunger==number(p,"hunger"))
        precondition(a.p==P(number(p,"x"),number(p,"z")) && a.intent==p["intent"] as! String)
    }
    for (a,p) in zip(w.ecology.animals,animals){
        precondition("wild:"+String(a.id)==p["id"] as! String && a.energy==number(p,"energy"))
        precondition(a.p==P(number(p,"x"),number(p,"z")) && a.state==p["state"] as! String)
    }
    for (a,p) in zip(w.lots,lots){
        precondition(String(describing:a.use)==p["use"] as! String && Float(a.damage)==number(p,"damage"))
    }
    for (e,p) in zip(w.sips!,drinks) {
        precondition(e.actor==p["actor"] as! String && e.tick==p["tick"] as! Int && e.request==key)
        precondition(e.before==number(p,"before") && e.after==number(p,"after"))
        precondition((e.selected==true)==(p["source"] as! String=="selectedGift"))
    }
    print("external observation + disk + replay OK",w.tick,people.count,animals.count,lots.count,drinks.count)
}
