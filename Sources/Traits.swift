import Foundation
import simd
struct Pedigree:Codable {
    var id:Int,kind:Int,born:Int,mother:Int,father:Int,generation:Int
    var genes:Inheritance
    var seen=0,offspring=0
    var pigment:Float {genes[0]}
}
struct Stock:Codable {
    var family=[Int:Pedigree]()
    var rng:RNG
    var mutations=0
    init(_ seed:UInt64){rng=RNG(seed:seed &+ 19751)}
    mutating func birth(_ id:Int,_ kind:Int,_ t:Int,_ a:Int=0,_ b:Int=0)->Inheritance {
        if let individual=family[id] {return individual.genes}
        let x=family[a],y=family[b]
        let dna=Inheritance(&rng,x?.genes,y?.genes)
        if dna.mutated {mutations+=1}
        let generation=1+max(x?.generation ?? 0,y?.generation ?? 0)
        family[id]=Pedigree(id:id,kind:kind,born:t,mother:a,father:b,generation:generation,genes:dna)
        family[a]?.offspring+=1;family[b]?.offspring+=1
        return dna
    }
    func cohorts(_ kind:Int)->[(Int,Int,Int,Int)]{
        let counts=Dictionary(grouping:family.values.filter{$0.kind==kind},by:{$0.generation})
        return counts.keys.sorted().map{ g in
            let group=counts[g]!
            return (g,group.count,group.filter{$0.pigment>0.5}.count,group.filter{$0.genes.mutated}.count)
        }
    }
}
extension Critter {
    var temper:V {simd_clamp((genes?.temperament ?? V(repeating:0.5))+(memory ?? .zero),.zero,V(repeating:1))}
    var alertRadius:Float {0.85+temper.z*1.55}
}
