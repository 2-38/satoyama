import Foundation
import simd

struct Branch:Codable {
    var id:Int, name:String, born:Int, extinct:Int?=nil
    var generation:Int, differences:V, acceptance:Float
    var population=0, nectar:Float=0
    var ancestor:Int?,kind:Species?,area:String?
    var region:String {area ?? "西岸"}
}
struct Divergence:Codable {
    // Riparian meadow populations. The separating channel may become passable again.
    var crossingAt=Int.max
    var nectar=P(12,12)
    var streak=0, observedGeneration=1
    var last=V.zero
    var ratio:Float=1
    var branch:Branch?
    var kind:Species?
    var parent:Int?
    var startGeneration:Int?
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
        let species=kind ?? .butterfly
        let sub=kind != nil
        let reference=parent
        let adults=animals.filter{$0.species==species && $0.branch==reference && tick-$0.born>=species.maturity}
        let a=adults.filter{(sub ? $0.patch:$0.bankID)==0},b=adults.filter{(sub ? $0.patch:$0.bankID)==1}
        guard a.count>=3,b.count>=3,a.contains(where:{$0.female}),b.contains(where:{$0.female}),a.contains(where:{!$0.female}),b.contains(where:{!$0.female}) else {streak=0;return}
        func generation(_ group:[Critter])->Int {
            let g=group.map{stock?.family[$0.id]?.generation ?? 1}.sorted()
            return g[g.count/2]
        }
        let gen=min(generation(a),generation(b))
        if sub && startGeneration==nil {startGeneration=gen;observedGeneration=gen}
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
        let id=10000+tick+(species == .fish ? 1:sub ? 2:0)
        for j in animals.indices where animals[j].species==species && animals[j].branch==reference && (sub ? animals[j].patch:animals[j].bankID)==1 {animals[j].branch=id}
        branch=Branch(id:id,name:species == .fish ? "下瀬のアオウオ":sub ? "南野のヒメチョウ":"川西のヒメチョウ",born:tick,generation:gen,differences:d,acceptance:ratio,population:animals.filter{$0.branch==id}.count,ancestor:parent,kind:species,area:species == .fish ? "下流":sub ? "西岸南側":"西岸")
    }
}


extension Ecology {
    var lineages:[Branch] {
        [divergence?.branch,channel?.branch,meadow?.branch].compactMap{$0}
    }
    mutating func surveyHabitats(_ tick:Int) {
        divergence?.survey(&animals,tick,stock)
        channel?.survey(&animals,tick,stock)
        // When the western lineage is established, separate its two flower patches.
        if meadow==nil,let b=divergence?.branch,b.population>=10 {
            meadow=Divergence(kind:.butterfly,parent:b.id)
            for i in animals.indices where animals[i].branch==b.id {
                animals[i].patch=animals[i].p.y<10.5 ? 0:1
            }
        }
        meadow?.survey(&animals,tick,stock)
        if let id=divergence?.branch?.id {
            divergence?.branch?.population=animals.filter{$0.branch==id}.count
        }
    }
}
