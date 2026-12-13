import Foundation
import simd
func familyTests()throws {
    for seed:UInt64 in [5,19,81] {
        var w=World(seed:seed)
        for t in 1...145000 {
            w.step()
            if t%5000==0 {
                let ids=w.people.compactMap{$0.identity}
                precondition(Set(ids).count==w.population && w.lineage!.members.filter{$0.alive}.count==w.population)
            }
            if t==13000 {w=try PropertyListDecoder().decode(World.self,from:PropertyListEncoder().encode(w))}
        }
        let f=w.lineage!
        var relatives=[Float](),strangers=[Float](),siblings=[Float]()
        func delta(_ a:Resident,_ b:Resident)->Float {
            (0..<8).map{abs(a.inherited[$0]-b.inherited[$0])}.reduce(0,+)/8
        }
        for m in f.members {
            for p in m.parents {
                precondition(p<m.id && m.born>=f.members[p].born+18*yearTicks)
                relatives.append(delta(m,f.members[p]))
                if let b=f.members.first(where:{!f.related($0.id,m.id)}){strangers.append(delta(m,b))}
            }
            if m.children.count>1 {siblings.append(delta(f.members[m.children[0]],f.members[m.children[1]]))}
            var last=0
            for u in m.unions {
                precondition(!f.related(m.id,u.partner) && u.start>=last && m.age(u.start)>=18 && (u.start-m.born)>=18*yearTicks)
                last=u.end ?? Int.max
            }
        }
        func avg(_ a:[Float])->Float {a.reduce(0,+)/Float(max(1,a.count))}
        let gen=f.members.map{$0.generation}.max()!
        print("kin",seed,"members",f.members.count,"generations",gen,"births",relatives.count/2,"mean difference parents unrelated siblings",avg(relatives),avg(strangers),avg(siblings))
        fflush(stdout)
        precondition(gen>=4 && avg(relatives)<avg(strangers) && avg(siblings)>0)
    }
}
