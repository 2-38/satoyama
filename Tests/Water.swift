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
