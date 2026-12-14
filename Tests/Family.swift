import Foundation
import simd
func familyTests()throws {
    var wild=[Stock](),pets=[Stock]()
    for seed:UInt64 in [5,19,81] {
        var w=World(seed:seed)
        for t in 1...145000 {
            w.step()
            if t%5000==0 {
                let ids=w.people.compactMap{$0.identity}
                Study.require(Set(ids).count==w.population && w.lineage!.members.filter{$0.alive}.count==w.population)
            }
            if t==13000 {w=try PropertyListDecoder().decode(World.self,from:PropertyListEncoder().encode(w))}
        }
        wild.append(w.ecology.stock!);pets.append(w.kennel!.stock!)
        let f=w.lineage!
        var relatives=[Float](),strangers=[Float](),siblings=[Float]()
        func delta(_ a:Resident,_ b:Resident)->Float {
            (0..<8).map{abs(a.inherited[$0]-b.inherited[$0])}.reduce(0,+)/8
        }
        for m in f.members {
            for p in m.parents {
                Study.require(p<m.id && m.born>=f.members[p].born+18*yearTicks)
                relatives.append(delta(m,f.members[p]))
                if let b=f.members.first(where:{!f.related($0.id,m.id)}){strangers.append(delta(m,b))}
            }
            if m.children.count>1 {siblings.append(delta(f.members[m.children[0]],f.members[m.children[1]]))}
            var last=0
            for u in m.unions {
                Study.require(!f.related(m.id,u.partner) && u.start>=last && m.age(u.start)>=18 && (u.start-m.born)>=18*yearTicks)
                last=u.end ?? Int.max
            }
        }
        func avg(_ a:[Float])->Float {a.reduce(0,+)/Float(max(1,a.count))}
        let gen=f.members.map{$0.generation}.max()!
        print("kin",seed,"members",f.members.count,"generations",gen,"births",relatives.count/2,"mean difference parents unrelated siblings",avg(relatives),avg(strangers),avg(siblings))
        fflush(stdout)
        Study.require(gen>=4 && avg(relatives)<avg(strangers) && avg(siblings)>0)
    }
    compareKin(wild,false)
    compareKin(pets,true)
}

// Use the next independent seed's founders for the unrelated reference.
// Within a single world both companion populations can descend from one pair.
func compareKin(_ trials:[Stock],_ pets:Bool) {
    let kinds=pets ? [1,2]:Species.allCases.map{$0.rawValue}
    var paired=[Float](),baseline=[Float](),litters=[Float]()
    for kind in kinds {
        let label=pets ? (kind==1 ? "dog":"cat"):Species(rawValue:kind)!.name
        var n=0
        for (j,stock) in trials.enumerated() {
            let group=stock.family.values.filter{$0.kind==kind}.sorted{$0.id<$1.id}
            let controls=trials[(j+1)%trials.count].family.values.filter{$0.kind==kind && $0.mother==0}.sorted{$0.id<$1.id}
            for child in group where child.mother>0 {
                n+=1
                func delta(_ q:Pedigree)->Float {
                    (0..<8).map{abs(child.genes[$0]-q.genes[$0])}.reduce(0,+)/8
                }
                for parent in [child.mother,child.father] {
                    Study.require(parent<child.id && stock.family[parent]?.kind==kind)
                    paired.append(delta(stock.family[parent]!))
                    baseline.append(delta(controls[(parent+child.id)%controls.count]))
                }
                if let sibling=group.first(where:{$0.id<child.id && $0.mother==child.mother && $0.father==child.father && $0.born==child.born}) {litters.append(delta(sibling))}
            }
        }
        print("animal births",label,n)
    }
    func mean(_ a:[Float])->Float {a.reduce(0,+)/Float(max(1,a.count))}
    print("animal kin pets",pets,paired.count,mean(paired),"other seed",mean(baseline),"siblings",litters.count,mean(litters))
    fflush(stdout)
    Study.require(mean(paired)<mean(baseline) && mean(litters)>0)
}
