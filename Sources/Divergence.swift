import Foundation
import simd

struct Branch:Codable {
    var id:Int, name:String, born:Int, extinct:Int?=nil
    var generation:Int, differences:V, acceptance:Float
    var population=0, nectar:Float=0
}
struct Divergence:Codable {
    // Riparian meadow populations. The separating channel may become passable again.
    var crossingAt=Int.max
    var nectar=P(12,12)
    var streak=0, observedGeneration=1
    var last=V.zero
    var ratio:Float=1
    var branch:Branch?
    static func traits(_ a:Critter)->V {
        guard let g=a.genes else {return V(repeating:0.5)}
        return V(g[0],g[1],g[5])
    }
    static func compatibility(_ a:Critter,_ b:Critter)->Float {
        let d=traits(a)-traits(b)
        return exp(-15*length_squared(d))
    }
    mutating func survey(_ animals:inout [Critter],_ tick:Int,_ stock:Stock?) {
        if var b=branch {
            b.population=animals.filter{$0.branch==b.id}.count
            if b.population==0 && b.extinct==nil {b.extinct=tick}
            branch=b;return
        }
        guard tick<crossingAt else {streak=0;return}
        let adults=animals.filter{$0.species == .butterfly && tick-$0.born >= Species.butterfly.maturity}
        let a=adults.filter{$0.bankID==0},b=adults.filter{$0.bankID==1}
        guard a.count>=3,b.count>=3,a.contains(where:{$0.female}),b.contains(where:{$0.female}),a.contains(where:{!$0.female}),b.contains(where:{!$0.female}) else {streak=0;return}
        func generation(_ group:[Critter])->Int {
            let g=group.map{stock?.family[$0.id]?.generation ?? 1}.sorted()
            return g[g.count/2]
        }
        let gen=min(generation(a),generation(b))
        guard gen>observedGeneration else {return}
        observedGeneration=gen
        func mean(_ group:[Critter])->V { group.reduce(V.zero){$0+Self.traits($1)}/Float(group.count) }
        func acceptance(_ a:[Critter],_ b:[Critter])->Float {
            var n:Float=0,sum:Float=0
            for x in a {for y in b where x.female != y.female {sum+=Self.compatibility(x,y);n+=1}}
            return sum/max(n,1)
        }
        let d=mean(b)-mean(a)
        ratio=acceptance(a,b)/max(0.001,0.5*(acceptance(a,a)+acceptance(b,b)))
        let visible=max(abs(d.x),abs(d.y))
        if ratio<0.38 && visible>0.14 && abs(d.z)>0.10 && (streak==0 || dot(last,d)>0) {
            streak+=1
        } else {streak=0}
        last=d
        guard streak>=3 else {return}
        let id=10000+tick
        for j in animals.indices where animals[j].species == .butterfly && animals[j].bankID==1 {animals[j].branch=id}
        branch=Branch(id:id,name:"川西のヒメチョウ",born:tick,generation:gen,differences:d,acceptance:ratio,population:animals.filter{$0.branch==id}.count)
    }
}
