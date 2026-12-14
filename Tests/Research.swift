import Foundation
import simd

func researchTests() throws {
    let profile=(-500...500).map{Cone.height(Cone.vent+P(Float($0),0))}
    print("cone",profile.max()!,profile.first!,profile.last!,Cone.paths.map{$0.last!})
    var porters=World(seed:2,setting:Setting(coastline:true,volcano:true))
    var west:Float=0,bridgePeak=0,crossings=0,spacing:Float=100, collisions=0
    var origins=[Int:Float]()
    var carGap:Float=10, overlap=0
    for t in 1...18000 {
        porters.step()
        west=min(west,porters.people[0].p.x)
        if t<9600 {continue}
        for j in 0..<14 {
            let car=Car(j,porters.seconds)
            for a in porters.people {
                let gap=abs(a.p-car.p)
                if gap.x<1.72 {carGap=min(carGap,gap.y-0.83);if gap.y<1.14 {overlap+=1}}
            }
        }
        let group=porters.people.indices.filter{bridge(porters.people[$0].p)}
        bridgePeak=max(bridgePeak,group.count)
        for j in group {
            let p=porters.people[j].p
            if origins[j]==nil {origins[j]=p.x}
            for k in group where k>j {
                let gap=distance(p,porters.people[k].p)
                spacing=min(spacing,gap)
                if gap<0.45 {collisions+=1}
            }
        }
        for j in Array(origins.keys) where !group.contains(j) && j<porters.people.count {
            if porters.people[j].p.x*origins[j]!<0 {crossings+=1}
            origins[j]=nil
        }
    }
    print("vehicle clearance to centre",carGap,"body overlap",overlap)
    print("west",west,"bridge peak",bridgePeak,"through",crossings,"minimum centres",spacing,"under45cm",collisions)
    for _ in 0..<86000 {porters.step()}
    print("district visits",porters.districts!.map{$0.visits},"development",porters.districts!.map{$0.stage})
    var pets=World(seed:81,setting:Setting(coastline:true,terrain:1))
    var peaks=[0,0]
    for t in 1...195000 {
        pets.step()
        if t%20==0 {
            for k in 1...2 {peaks[k-1]=max(peaks[k-1],pets.people.filter{$0.species==k}.count)}
        }
        if t==10000 { pets=try PropertyListDecoder().decode(World.self,from:PropertyListEncoder().encode(pets)) }
    }
    print("pets",pets.kennel!.births,pets.kennel!.aged,pets.kennel!.grandchildren,peaks,"kingfisher",pets.fisher!)
    Study.require(peaks.max()!<=8)
    Study.require(pets.ecology.serial==pets.ecology.animals.count+pets.ecology.count.starved+pets.ecology.count.aged+pets.ecology.count.caught)
    var cycle=Atmosphere(), bed=Reservoir(), storms=0
    let stock=cycle.balance(bed)
    for t in 1...30000 {
        if t==500 {cycle.override=40}
        if cycle.step(&bed,Float((t+80)%240)*0.1,17,12,110,Float(t),0.72){storms+=1}
        if t==82 {cycle=try JSONDecoder().decode(Atmosphere.self,from:JSONEncoder().encode(cycle))}
        Study.require(abs(cycle.balance(bed)-stock)<1e-7)
    }
    print("catchment",storms,cycle.returned,cycle.fromSea,cycle.external,cycle.balance(bed)-stock)
    Study.require(cycle.fromSea>10)
    for (lat,lon) in [(34.261,132.409),(-34.0,151.1),(82.0,179.99),(-78.5,-179.99),(90.0,12.0)] {
        let globe=Globe(lat:lat,lon:lon)
        let (a,b)=globe.coordinate(0,0)!
        Study.require(abs(a-lat)<0.0001 && abs(Globe.wrap(b-lon))<0.0001)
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
        Study.require(abs(r.total-initial-8.7)<0.00001)
    }
    var boat=Ferry(),food:Float=15
    for tick in 0..<750 {
        boat.sail(false,&food,4)
        Study.require(abs(boat.partner+food+boat.cargo-165)<0.001)
        Study.require(boat.passengers+boat.visitors<=2)
        if tick==211 {boat=try JSONDecoder().decode(Ferry.self,from:JSONEncoder().encode(boat))}
    }
    Study.require(boat.completed==1 && food==18 && boat.passengers==0)
    boat.sail(true,&food,4);Study.require(boat.phase==0 && boat.cancelled==1)
    var event=Hazard(tick:0,kind:6,p:.zero,intensity:2,depth:5,wind:1)
    Study.require(event.shake(P(1,1))>event.shake(P(26,26)))
    Study.require(event.inundation(P(3,-29),0.56)>event.inundation(P(3,-29),3))
    let ash=event.ash(P(8,0));event.wind = -1
    Study.require(event.ash(P(8,0))<ash)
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
                        Study.require(copy.animals.map{$0.due}==e.animals.map{$0.due})
                    }
                }
                Study.require(e.count.youngParents==0)
                Study.require(e.serial==e.animals.count+e.count.starved+e.count.aged+e.count.caught)
                births+=e.count.births;caught+=e.count.caught;starved+=e.count.starved;descendants+=e.count.grandchildren
            }
            print("ecology",predators,food,"mean hares",Double(trend)/2160,"births",births,"kills",caught,"hunger",starved,"descendants",descendants)
        }
    }
}
