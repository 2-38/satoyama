import Foundation
import simd

func researchTests() throws {
    for (lat,lon) in [(34.261,132.409),(-34.0,151.1),(82.0,179.99),(-78.5,-179.99),(90.0,12.0)] {
        let globe=Globe(lat:lat,lon:lon)
        let (a,b)=globe.coordinate(0,0)!
        precondition(abs(a-lat)<0.0001 && abs(Globe.wrap(b-lon))<0.0001)
        let region=globe.terrain(try Data(contentsOf:URL(fileURLWithPath:"Assets/relief.bin"),options:.mappedIfSafe))
        print("geography",lat,lon,region.waterFraction)
    }
    for base:Double in [0,3.95] {
        var r=Reservoir(soil:base,slow:0), first=0
        let initial=r.total
        for t in 1...150 {
            r.step(t<=30 ? 0.29:0)
            if first==0 && r.flux>0.02 {first=t}
        }
        print("rain",base,"lag",first,"balance",r.total-initial-8.7,"discharge",r.discharged)
        precondition(abs(r.total-initial-8.7)<0.00001)
    }
    var boat=Ferry(),food:Float=15
    for tick in 0..<750 {
        boat.sail(false,&food,4)
        precondition(abs(boat.partner+food+boat.cargo-165)<0.001)
        precondition(boat.passengers+boat.visitors<=2)
        if tick==211 {boat=try JSONDecoder().decode(Ferry.self,from:JSONEncoder().encode(boat))}
    }
    precondition(boat.completed==1 && food==18 && boat.passengers==0)
    boat.sail(true,&food,4);precondition(boat.phase==0 && boat.cancelled==1)
    var event=Hazard(tick:0,kind:6,p:.zero,intensity:2,depth:5,wind:1)
    precondition(event.shake(P(1,1))>event.shake(P(26,26)))
    precondition(event.inundation(P(3,-29),0.56)>event.inundation(P(3,-29),3))
    let ash=event.ash(P(8,0));event.wind = -1
    precondition(event.ash(P(8,0))<ash)
    var total=[0,0,0]
    for seed:UInt64 in [11,29,74] {
        var w=World(seed:seed,setting:Setting(coastline:true,volcano:true))
        for _ in 0..<90000 {
            w.step()
            if w.tick%100==0 || w.tick%100==78 {
                for h in w.hazards where h.tick==w.tick {total[h.kind-6]+=1}
            }
        }
        print("hazard run",seed,w.era,w.population,w.ferry.completed,w.ferry.cancelled)
    }
    print("natural quake wave eruption",total)
    for predators in [false,true] {
        for food in [false,true] {
            var trend=0,births=0,caught=0,starved=0,descendants=0
            for seed:UInt64 in [1,17,31,519] {
                var e=Ecology(seed:seed,predators:predators)
                e.fertility=0.19;e.subsidy=food ? 0.19:0
                e.grass=8;e.plankton=12
                for t in 1...54000 {
                    e.step(t,Float(t%2400)/100,(t/4800+4)%12,false,30,0.85,0,[],false,[],17)
                    if t%100==0 {trend+=e.animals.filter{$0.species == .hare}.count}
                    if t==8200 && e.animals.contains(where:{$0.due>0}) {
                        let copy=try JSONDecoder().decode(Ecology.self,from:JSONEncoder().encode(e))
                        precondition(copy.animals.map{$0.due}==e.animals.map{$0.due})
                    }
                }
                precondition(e.count.youngParents==0)
                precondition(e.serial==e.animals.count+e.count.starved+e.count.aged+e.count.caught)
                births+=e.count.births;caught+=e.count.caught;starved+=e.count.starved;descendants+=e.count.grandchildren
            }
            print("ecology",predators,food,"mean hares",Double(trend)/2160,"births",births,"kills",caught,"hunger",starved,"descendants",descendants)
        }
    }
}
