import Foundation
import simd

struct Companion:Codable {
    var id:Int, born:Int, mother:Int=0,father:Int=0, female:Bool
    var genes:Inheritance?
    var due=0,sire=0,ready=0
    func growth(_ t:Int)->Float {0.35+0.65*smooth(0,16000,Float(t-born))}
}
struct Kennel:Codable {
    var stock:Stock?
    var serial=0,births=0,aged=0,grandchildren=0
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
            people[j].pet=Companion(id:record.serial,born:born,female:female)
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
            if !p.female || tick-p.born<18000 {continue}
            let n=plan.filter{people[$0].species==s}.count+offspring.filter{$0.species==s}.count
            let limit=min(8,4+housing/9)
            if p.due>0 && tick>=p.due {
                if food>3 && water>2 {
                    for k in 0..<max(0,min(2,limit-n)) {
                        record.serial+=1
                        let o=a.p+P(k==0 ? -0.28:0.28,0.24)
                        var child=Companion(id:record.serial,born:tick,mother:p.id,father:p.sire,female:k==0)
                        child.genes=record.stock?.birth(child.id,s,tick,p.id,p.sire)
                        let young=Person(species:s,p:o,goal:a.p,trait:record.rng.r(),pet:child)
                        offspring.append(young)
                        record.births+=1;food-=1;water-=0.5
                        if p.mother>0 {record.grandchildren+=1}
                    }
                }
                p.ready=tick+11400;p.due=0
            }
            if n<limit && p.due==0 && tick>p.ready && a.hunger<0.9 && a.thirst<0.9 && food>12 && water>10 && !activeHazard && month<10 {
                if let mate=plan.first(where:{i in
                    guard let m=people[i].pet else {return false}
                    return people[i].species==s && !m.female && tick-m.born>=18000 && m.id != p.father && m.mother != p.id && (p.mother==0 || m.mother != p.mother)
                }){
                    let q=people[mate]
                    if distance(a.p,q.p)<1.82 {
                        p.due=tick+(season==nil ? 5040:1512);p.sire=q.pet!.id
                    } else if a.crossing==nil && record.rng.r()<0.14 {
                        people[j].goal=q.p;people[j].next=self.tick+180;people[j].intent="求愛"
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
    mutating func fish(_ ecology:inout Ecology,_ tick:Int,_ active:Bool,_ wildTime:Int?=nil,_ pulse:Bool=true){
        if pulse {energy=max(0,energy-0.00072)}
        if target==0 && active && pulse && energy<0.76 && (start==0 || tick-start>62) {
            if let prey=ecology.animals.filter({$0.species == .fish && $0.size(wildTime ?? tick)<1.01}).min(by:{distance_squared($0.p,P(1.6,5.2))<distance_squared($1.p,P(1.6,5.2))}),distance(prey.p,P(1.6,5.2))<1.93 {
                start=tick;target=prey.id;point=prey.p;attempts+=1
            }
        }
        if target==0 {return}
        if let j=ecology.animals.firstIndex(where:{$0.id==target}) {
            if tick-start<7 {point=ecology.animals[j].p}
            if tick-start==7 {
                ecology.animals[j].state="逃走";ecology.animals[j].next=tick+17
                ecology.animals[j].goal=point+P(-1.4,1.2)
            }
            if tick-start==11 {
                if distance(point,ecology.animals[j].p)<0.42 && rng.r()<0.55 {
                    ecology.animals.remove(at:j)
                    ecology.count.caught+=1;ecology.lastKill=point;ecology.killTick=tick
                    lastMeal=tick;caught+=1;energy=min(1,energy+0.31)
                } else {escapes+=1}
            }
        }
        if tick-start>=25 {target=0}
    }
}
