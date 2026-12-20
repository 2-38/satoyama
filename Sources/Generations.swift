import Foundation
import simd

struct Companion:Codable {
    var id:Int, born:Int, mother:Int=0,father:Int=0, female:Bool
    var genes:Inheritance?
    var keeper:Int?,home:Int?
    var placed:PetPlacement?
    var due=0,sire=0,ready=0
    func growth(_ t:Int)->Float {0.35+0.65*smooth(0,16000,Float(t-born))}
}
struct Kennel:Codable {
    var stock:Stock?
    var serial=0,births=0,aged=0,grandchildren=0
    var adoptions:Int?,lastWelcome:Int?,lastKind:Int?,host:Int?
    var rng=RNG(seed:1123)
}
extension World {
    mutating func pets(){
        let tick=petTime
        var record=kennel ?? Kennel(rng:RNG(seed:setting.seed &+ 857))
        var offspring=[Person]()
        let plan=people.indices.filter{people[$0].species>0}
        for j in plan where people[j].pet==nil {
            record.serial+=1
            let species=people[j].species
            let female=plan.first{people[$0].species==species}==j
            let born=tick-Int(record.rng.r(19300,57200))
            var pet=Companion(id:record.serial,born:born,female:female)
            if season?.households != nil {
                let count=plan.compactMap{i in people[i].species==species ? people[i].pet:nil}
                let females=count.filter{$0.female}.count
                if 2*females != count.count {pet.female=2*females<count.count}
                if record.lastWelcome==season?.days && record.lastKind==species {pet.keeper=record.host}
            }
            people[j].pet=pet
        }
        if record.stock==nil {record.stock=Stock(setting.seed &+ 997)}
        for j in plan where people[j].pet?.genes==nil {
            let p=people[j].pet!
            let dna=record.stock?.birth(p.id,people[j].species,p.born,p.mother,p.father)
            people[j].pet?.genes=dna
        }
        for j in plan {
            let a=people[j],s=a.species
            var p=a.pet!
            if season?.households != nil {
                let households=lineage?.members.filter(housedAdult) ?? []
                if socialStart != nil {
                    matchHousehold(&p,a,households)
                } else {
                    let anchor=households.first(where:{$0.id==p.keeper}) ?? households.min {
                        distance_squared(entrance($0.home),a.p)<distance_squared(entrance($1.home),a.p)
                    }
                    if let anchor {p.keeper=anchor.id;p.home=anchor.home}
                }
                people[j].pet=p
            }
            if !p.female || tick-p.born<18000 {continue}
            let n=plan.filter{people[$0].species==s}.count+offspring.filter{$0.species==s}.count
            let limit=min(8,4+housing/9)
            if p.due>0 && tick>=p.due {
                if food>3 && water>2 {
                    for k in 0..<max(0,min(2,limit-n)) {
                        record.serial+=1
                        let o=a.p+P(k==0 ? -0.28:0.28,0.24)
                        var child=Companion(id:record.serial,born:tick,mother:p.id,father:p.sire,female:k==0)
                        child.keeper=p.keeper;child.home=p.home
                        child.genes=record.stock?.birth(child.id,s,tick,p.id,p.sire)
                        var young=Person(species:s,p:o,goal:a.p,trait:record.rng.r(),pet:child)
                        placeNewcomer(&young,at:child.home,others:offspring)
                        offspring.append(young)
                        record.births+=1;food-=1
                        if hasWaterworks {spendWater(0.5,kind:.settlement,floor:0)} else {water-=0.5}
                        if p.mother>0 {record.grandchildren+=1}
                    }
                }
                p.ready=tick+11400;p.due=0
            }
            if a.passage==nil && a.detour==nil && n<limit && p.due==0 && tick>p.ready && a.hunger<0.9 && a.thirst<0.9 && food>12 && water>10 && !activeHazard && month<10 {
                if let mate=plan.first(where:{i in
                    guard people[i].passage==nil,let m=people[i].pet,people[i].detour==nil else {return false}
                    if season?.households != nil {
                        if people[i].flee>self.tick || a.flee>self.tick || people[i].hunger>0.91 || people[i].thirst>0.91 {return false}
                        if p.father != 0 && p.father==m.father {return false}
                        if record.closeKin(p,m) {return false}
                    }
                    return people[i].species==s && !m.female && tick-m.born>=18000 && m.id != p.father && m.mother != p.id && (p.mother==0 || m.mother != p.mother)
                }){
                    let q=people[mate]
                    if distance(a.p,q.p)<1.82 {
                        p.due=tick+(season==nil ? 5040:1512);p.sire=q.pet!.id
                    } else if a.crossing==nil && record.rng.r()<0.14 {
                        if season?.households != nil {
                            if q.crossing==nil && q.trip==nil && a.trip==nil && gifts.isEmpty &&
                                q.intent != "求愛" && a.intent != "求愛" {
                                let meeting=Walkway.project(entrance(p.home ?? 0),era)
                                for i in [j,mate] {
                                    people[i].goal=Walkway.project(meeting+P(i==j ? 0.44:-0.44,0),era)
                                    people[i].next=self.tick+320;people[i].intent="求愛"
                                }
                            }
                        } else {people[j].goal=q.p;people[j].next=self.tick+180;people[j].intent="求愛"}
                    }
                }
            }
            people[j].pet=p
        }
        for j in plan.reversed() {
            if tick-people[j].pet!.born >= (people[j].species==1 ? 128000:152000) {
                people.remove(at:j);record.aged+=1
            }
        }
        people+=offspring;kennel=record
    }
}

struct Kingfisher:Codable {
    var target=0, start=0, point=P(1.32,5.2)
    var caught=0, attempts=0, escapes=0
    var energy:Float=0.41
    var rng=RNG(seed:8854)
    var lastMeal = -100
    func dive(_ tick:Float)->Float {
        if target==0 {return 0}
        let u=tick-Float(start)
        return smooth(0,11,u)*(1-smooth(12,25,u))
    }
    func divePhase(_ tick:Float)->(depth:Float,velocity:Float) {
        if target==0 {return (0,0)}
        let d=dive(tick)
        let dt:Float=0.05
        return (d,(dive(tick+dt)-dive(tick-dt))/(2*dt))
    }
    // Chikuma River observations found smaller prey in the diet of the
    // Common Kingfisher. Use rendered total length as a size cue, not a
    // species label or a hard cut-off derived from a single nest survey.
    static func preySize(_ fish:Critter,_ age:Int)->Float {
        let length=0.165*fish.fishScale(age)
        return 1-0.94*smooth(0.081,0.149,length)
    }
    mutating func fish(_ ecology:inout Ecology,_ tick:Int,_ active:Bool,_ wildTime:Int?=nil,_ pulse:Bool=true,
                       riverLife:Bool=false,riverWater:Float=7){
        if pulse {energy=max(0,energy-0.00072)}
        if target==0 && active && pulse && energy<0.76 && (start==0 || tick-start>62) {
            if riverLife {
                let river=RiverReach(riverWater)
                var best:Float=0,choice:Critter?
                for a in ecology.animals where a.species == .fish {
                    let d=distance(a.p,P(1.6,5.2))
                    guard d<1.93 else {continue}
                    let size=Self.preySize(a,wildTime ?? tick)
                    let value=size*size*river.access(a)*(1-0.36*d)
                    if value>best {best=value;choice=a}
                }
                if let choice,rng.r()<best {
                    start=tick;target=choice.id;point=choice.p;attempts+=1
                }
            } else if let prey=ecology.animals.filter({$0.species == .fish && $0.size(wildTime ?? tick)<1.01}).min(by:{distance_squared($0.p,P(1.6,5.2))<distance_squared($1.p,P(1.6,5.2))}),distance(prey.p,P(1.6,5.2))<1.93 {
                start=tick;target=prey.id;point=prey.p;attempts+=1
            }
        }
        if target==0 {return}
        if let j=ecology.animals.firstIndex(where:{$0.id==target}) {
            if tick-start<7 {point=ecology.animals[j].p}
            if tick-start==7 {
                ecology.animals[j].state="逃走";ecology.animals[j].next=tick+17
                if riverLife {
                    ecology.animals[j].goal=RiverReach(riverWater).escape(ecology.animals[j],from:P(2.68,5.2))
                } else {ecology.animals[j].goal=point+P(-1.4,1.2)}
            }
            if tick-start==11 {
                let prey=ecology.animals[j]
                var chance:Float=0.55
                if riverLife {
                    let size=Self.preySize(prey,wildTime ?? tick)
                    let access=RiverReach(riverWater).access(prey)
                    chance*=(0.48+0.52*size)*(0.38+0.62*access)
                }
                if distance(point,prey.p)<0.42 && rng.r()<chance {
                    ecology.animals.remove(at:j)
                    ecology.count.caught+=1;ecology.lastKill=point;ecology.killTick=tick
                    lastMeal=tick;caught+=1;energy=min(1,energy+0.31)
                } else {escapes+=1}
            }
        }
        if tick-start>=25 {target=0}
    }
}

extension Kennel {
    // Parent, child, siblings and first cousins must not form a pair.
    func closeKin(_ a:Companion,_ b:Companion)->Bool {
        func ancestors(_ x:Companion)->Set<Int> {
            var ids:Set<Int>=[x.id,x.mother,x.father]
            for parent in [x.mother,x.father] where parent>0 {
                if let person=stock?.family[parent] {
                    ids.insert(person.mother);ids.insert(person.father)
                }
            }
            ids.remove(0)
            return ids
        }
        return !ancestors(a).isDisjoint(with:ancestors(b))
    }
}

extension World {
    // Adoption needs an actual household, a vacant place and supplies.
    // Replenish small or related groups occasionally, without creating a
    // replacement of a departed pet or attributing it to a local litter.
    mutating func welcomePet(_ homes:[Int],_ day:Int) {
        guard !activeHazard,!homes.isEmpty,food>=18,water>=18,population>=5,
              var record=kennel,let tree=lineage,
              day-(record.lastWelcome ?? 0)>=180 else {return}
        let residents=tree.members.filter{$0.alive && $0.age(familyTime)>=18 && homes.contains($0.home)}
        let owners=Set(people.compactMap{$0.pet?.keeper})
        let available=residents.filter{!owners.contains($0.id)}
        guard !available.isEmpty else {return}
        let host=available[(day/30+record.serial)%available.count]
        let options:[Int] = (day/30)%2==0 ? [1,2]:[2,1]
        for s in options {
            let family=people.compactMap{$0.species==s ? $0.pet:nil}
            guard family.count<min(6,2+homes.count/2), !family.contains(where:{$0.due>0}) else {continue}
            let compatible=family.contains{a in a.female && family.contains(where:{b in !b.female && !record.closeKin(a,b)})}
            if family.count>=2 && compatible {continue}
            let chance:Float=family.isEmpty ? 0.72:family.count==1 ? 0.42:0.15
            if record.rng.r()>=chance {continue}
            newArrival(s,host.home)
            record.host=host.id;record.lastWelcome=day;record.lastKind=s
            if lifeStart != nil {
                let today=self.day
                lineage?.members[host.id].life?.remember(.adopted,tick,today)
            }
            record.adoptions=(record.adoptions ?? 0)+1
            food-=1
            if hasWaterworks {spendWater(0.5,kind:.settlement,floor:0)} else {water-=0.5}
            break
        }
        kennel=record
    }
}

// A young animal may go to one other household. Parentage and the
// original keeper are distinct from the adult looking after it now.
struct PetPlacement:Codable {
    var tick:Int,from:Int,to:Int
}

extension World {
    // Follow a moving carer at a short offset. Do not send all companion
    // animals towards the first neighbour, a doorway or the head of a queue.
    func besideKeeper(_ a:Person)->P? {
        guard let pet=a.pet,let id=pet.keeper,
              let owner=people.first(where:{$0.identity==id}),
              owner.passage==nil,owner.detour==nil,owner.crossing==nil,
              owner.flee<=tick,owner.trip==nil,owner.atCup==nil,
              !busyWalking(owner),owner.intent != "帰宅",!activeHazard,
              abs(owner.p.x)>5.68,abs(owner.p.x)<28.3,
              owner.p.x*a.p.x>0 || hasBridge else {return nil}
        let p=owner.p,r=Walkway.row(p)
        let gap:Float=(a.species==1 ? 0.85:1.06)+0.09*Float(pet.id%3)
        var dir:Float=abs(p.x)<6.95 ? 1:abs(p.x)>26.8 ? -1:
            (abs(owner.goal.x)-abs(p.x)>0.12 ? -1:1)
        if abs(p.x)>6.95 && abs(p.x)<26.8 && abs(owner.goal.x-p.x)<0.2 {
            dir=pet.id.isMultiple(of:2) ? -1:1
        }
        let x=copysign(min(28.25,max(5.8,abs(p.x)+dir*gap)),p.x)
        return Walkway.project(P(x,r+copysign(city ? 1.28:min(1.26,abs(p.y-r)),p.y-r)),era)
    }

    // A name on the same lease and a nearby door are different costs:
    // several households can live in the same apartment building.
    private func careLoad(_ adult:Resident,_ excluding:Int,_ kind:Int)->(family:Int,same:Int,door:Int) {
        var family=0,same=0,door=0
        for person in people {
            guard let pet=person.pet,pet.id != excluding,
                  let keeper=pet.keeper,let line=lineage,line.members.indices.contains(keeper) else {continue}
            let other=line.members[keeper]
            if adult.household==other.household {
                family+=1
                if person.species==kind {same+=1}
            }
            if adult.home==other.home {door+=1}
        }
        return (family,same,door)
    }

    // Evaluate all three at the positions recorded for this tick. In fast
    // forward a person can walk across a street within one update.
    mutating func introduceCompanions() {
        guard socialStart != nil,!rain,!activeHazard,food>=18,water>=18,
              hour>=7,hour<19,gifts.isEmpty,let line=lineage else {return}
        for j in people.indices {
            let a=people[j]
            guard var p=a.pet,p.mother>0,p.placed==nil,p.due==0,let id=p.keeper,
                  a.passage==nil,a.detour==nil,a.trip==nil,a.crossing==nil,a.atCup==nil,
                  a.flee<=tick,a.intent != "求愛",a.pace<0.2,
                  line.members.indices.contains(id) else {continue}
            let age=petTime-p.born,old=line.members[id]
            guard age >= (a.species==1 ? 84:98)*24,age<365*24,
                  housedAdult(old),old.life?.continuity != nil,
                  careLoad(old,p.id,a.species).family>=2,
                  let mother=people.first(where:{$0.pet?.id==p.mother}),mother.pet?.keeper==id,
                  let giver=people.first(where:{$0.identity==id}),giver.pace<0.2,
                  Walkway.visible(giver.p,a.p,within:1.8) else {continue}
            var next:Resident?,best = -Float.infinity
            for person in people where person.pace<0.2 && person.identity != id {
                guard let adult=resident(person),housedAdult(adult),
                      adult.household != old.household,adult.home != old.home,
                      let life=adult.life,life.continuity != nil,
                      adult.familyOf(id) || old.familyOf(adult.id) ||
                      (life.trust(id)>=5 && (old.life?.trust(adult.id) ?? 0)>=5),
                      willingToTalk(person,by:old),willingToTalk(giver,by:adult),
                      Walkway.visible(a.p,person.p),
                      Walkway.visible(giver.p,person.p,within:1.8) else {continue}
                let load=careLoad(adult,p.id,a.species)
                guard load.family==0,load.door<2 else {continue}
                let score=adult.personality.y+0.015*Float(life.trust(id))-0.4*distance(a.p,person.p)
                if score>best {best=score;next=adult}
            }
            guard let host=next else {continue}
            p.keeper=host.id;p.home=host.home
            p.placed=PetPlacement(tick:tick,from:id,to:host.id)
            people[j].pet=p
            let today=day
            lineage?.members[id].life?.remember(.entrustedPet,tick,today,other:host.id,companion:p.id)
            lineage?.members[host.id].life?.remember(.welcomedPet,tick,today,other:id,companion:p.id)
            return
        }
    }

    private func housedAdult(_ m:Resident)->Bool {
        m.alive && m.age(familyTime)>=18 && lots.indices.contains(m.home)
            && [.home,.flat,.tower].contains(lots[m.home].use)
    }

    private mutating func matchHousehold(_ p:inout Companion,_ a:Person,_ residents:[Resident]) {
        guard let start=socialStart,!residents.isEmpty else {return}
        let today=day
        if let id=p.keeper,let line=lineage,line.members.indices.contains(id),line.members[id].alive {
            let old=line.members[id]
            // A damaged house or a move does not dissolve the attachment.
            guard residents.contains(where:{$0.id==id}) else {return}
            p.home=old.home
            return
        }
        // Pick a first home for a newcomer, or find a carer after a
        // keeper leaves. Keep the existing family in the latter case.
        let previous=p.keeper.flatMap { id in
            lineage?.members.indices.contains(id)==true ? lineage?.members[id].household:nil
        }
        var best = -Float.infinity,choice:Resident?
        for adult in residents {
            let load=careLoad(adult,p.id,a.species)
            let meters=distance(entrance(adult.home),a.p)
            let continuity:Float=previous==adult.household ? 60:0
            let prefer=continuity+adult.personality.y*3-min(16,meters*0.50)
            let score=prefer-Float(load.family)*17-Float(load.door)*7-Float(load.same)*3
            if score>best {best=score;choice=adult}
        }
        guard let host=choice else {return}
        if p.keeper==nil,p.mother==0,tick>start,host.life?.continuity != nil {
            lineage?.members[host.id].life?.remember(.adopted,tick,today,companion:p.id)
        }
        p.keeper=host.id;p.home=host.home
    }
}
