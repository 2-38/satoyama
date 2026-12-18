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

/// Pure, deterministic comparison evaluation for butterfly lineages.
/// Kept alongside `Divergence` with zero Journal/UI dependencies so `Mesh.specimens(_:_:)`
/// compiles cleanly across main app, `SAVER`, `DETAIL_STUDY`, and pure-Swift CLI tests.
enum LineageComparison {
    enum Status {
        case ready(
            branch: Branch,
            ancestor: Critter,
            descendant: Critter,
            ancestorAdults: Int,
            descendantAdults: Int,
            ancestorTotal: Int,
            descendantTotal: Int
        )
        case notButterfly(species: Species)
        case branchNotPresentInWorld(branchID: Int, worldDay: Int)
        case missingDescendant(branch: Branch, ancestorAdults: Int, descendantTotal: Int)
        case missingAncestor(branch: Branch, descendantAdults: Int, ancestorTotal: Int)
        case missingBoth(branch: Branch, ancestorTotal: Int, descendantTotal: Int)

        var isReady: Bool {
            if case .ready = self { return true }
            return false
        }

        var pair: (ancestor: Critter, descendant: Critter)? {
            if case .ready(_, let ancestor, let descendant, _, _, _, _) = self {
                return (ancestor, descendant)
            }
            return nil
        }

        /// Human-readable Japanese explanation for why comparison is unavailable (nil when ready).
        func unavailableReason(
            inPast: Bool,
            canReplayDivergence: Bool,
            divergenceStamp: String?,
            liveExtinctDay: Int?
        ) -> String? {
            let replayHint: String = {
                guard !inPast, canReplayDivergence else { return "" }
                if let stamp = divergenceStamp {
                    return "「分岐当時へ（E）」で\(stamp)へ戻ると当時の実個体で比較できます。"
                }
                return "「分岐当時へ（E）」で分岐当時の実個体で比較できます。"
            }()

            switch self {
            case .ready:
                return nil
            case .notButterfly(let species):
                return "\(species.name)の系統は蝶の同寸比較の対象外です。分岐日の水中観察をご利用ください。"
            case .branchNotPresentInWorld(_, let worldDay):
                return "表示中の時点（\(worldDay)日目）にはこの系統がまだ分岐していません。"
            case .missingDescendant(let branch, _, let descendantTotal):
                if branch.extinct != nil || (liveExtinctDay != nil && !inPast) {
                    return "現在この系統は絶滅しているため比較できません。\(replayHint)"
                }
                if descendantTotal > 0 {
                    return "新系統は未成熟個体のみ（\(descendantTotal)匹）で、比較できる成体がいません。\(replayHint)"
                }
                return "新系統の成体がいないため比較できません。\(replayHint)"
            case .missingAncestor(_, _, let ancestorTotal):
                if ancestorTotal > 0 {
                    return "祖先群は未成熟個体のみ（\(ancestorTotal)匹）で、比較できる成体がいません。\(replayHint)"
                }
                return "祖先群の成体がいないため比較できません。\(replayHint)"
            case .missingBoth(let branch, let ancestorTotal, let descendantTotal):
                if branch.extinct != nil || (liveExtinctDay != nil && !inPast) {
                    return "現在は新系統が絶滅しており、祖先群の成体も揃っていません。\(replayHint)"
                }
                if ancestorTotal + descendantTotal > 0 {
                    return "両群とも未成熟個体のみで、比較できる成体が揃っていません。\(replayHint)"
                }
                return "表示中の時点では両群とも成体がいないため比較できません。\(replayHint)"
            }
        }
    }

    /// Adult butterflies eligible for the specimen plate, matching `Mesh.specimens` verbatim.
    static func adultButterflies(in world: World, branch: Int?) -> [Critter] {
        world.ecology.animals.filter {
            $0.species == .butterfly && $0.branch == branch && $0.size(world.wildTime) > 0.99
        }
    }

    /// Choose the real adult individual closest to the population trait mean without altering genes.
    static func representative(in world: World, branch: Int?) -> (critter: Critter, adults: Int)? {
        let group = adultButterflies(in: world, branch: branch)
        guard !group.isEmpty else { return nil }
        let mean = group.reduce(V.zero) { $0 + Divergence.traits($1) } / Float(group.count)
        guard let chosen = group.min(by: {
            distance(Divergence.traits($0), mean) < distance(Divergence.traits($1), mean)
        }) else {
            return nil
        }
        return (chosen, group.count)
    }

    /// Evaluate specimen comparison eligibility strictly for `branchID` in `world`.
    static func evaluate(in world: World, branchID: Int, fallbackBranch: Branch? = nil) -> Status {
        guard let branch = world.ecology.lineages.first(where: { $0.id == branchID }) else {
            if let fallback = fallbackBranch, (fallback.kind ?? .butterfly) != .butterfly {
                return .notButterfly(species: fallback.kind ?? .fish)
            }
            return .branchNotPresentInWorld(branchID: branchID, worldDay: world.day)
        }
        let kind = branch.kind ?? .butterfly
        guard kind == .butterfly else {
            return .notButterfly(species: kind)
        }

        let ancestorTotal = world.ecology.animals.filter {
            $0.species == .butterfly && $0.branch == branch.ancestor
        }.count
        let descendantTotal = world.ecology.animals.filter {
            $0.species == .butterfly && $0.branch == branch.id
        }.count

        let ancestorRep = representative(in: world, branch: branch.ancestor)
        let descendantRep = representative(in: world, branch: branch.id)

        switch (ancestorRep, descendantRep) {
        case (let a?, let d?):
            return .ready(
                branch: branch,
                ancestor: a.critter,
                descendant: d.critter,
                ancestorAdults: a.adults,
                descendantAdults: d.adults,
                ancestorTotal: ancestorTotal,
                descendantTotal: descendantTotal
            )
        case (nil, nil):
            return .missingBoth(
                branch: branch,
                ancestorTotal: ancestorTotal,
                descendantTotal: descendantTotal
            )
        case (let a?, nil):
            return .missingDescendant(
                branch: branch,
                ancestorAdults: a.adults,
                descendantTotal: descendantTotal
            )
        case (nil, let d?):
            return .missingAncestor(
                branch: branch,
                descendantAdults: d.adults,
                ancestorTotal: ancestorTotal
            )
        }
    }
}
