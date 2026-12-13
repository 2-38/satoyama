import Foundation
import simd

func geneticTrial()throws {
    for seed:UInt64 in [1,5,9,13,17,21,33,81] {
        for stop in [Int.max,0,8100] {
            var w=World(seed:seed)
            w.ecology.divergence!.crossingAt=stop
            for tick in 1...66000 {
                w.step()
                if tick==19000 {w=try PropertyListDecoder().decode(World.self,from:PropertyListEncoder().encode(w))}
            }
            let d=w.ecology.divergence!
            print("isolation",seed,stop,"born",d.branch?.born ?? -1,"population",d.branch?.population ?? 0,"median generation",d.observedGeneration,"difference",d.last,"ratio",d.ratio)
            if stop != Int.max {precondition(d.branch==nil)}
            fflush(stdout)
        }
    }
}
func predatorTrial(){
    for seed:UInt64 in [5,9,13,81] {
        let start=Ecology(seed:seed)
        for fox in [true,false] {
            for shade:Float in [0.16,0.86] {
                var e=start
                e.substrate=shade
                e.animals.removeAll{$0.species != .hare && (!fox || $0.species != .fox)}
                for tick in 1...130000 {
                    e.step(tick,Float(tick%2400)*0.01,(tick/4800+4)%12,false,30,0.86,0,[],false,[],18)
                }
                let h=e.animals.filter{$0.species == .hare}
                let mean=h.reduce(Float(0)){$0+($1.genes?[0] ?? 0)}/Float(max(h.count,1))
                print("hare",seed,"fox",fox,"background",shade,"alive",h.count,"pigment",mean,"kills",e.count.caught,"mutations",e.stock!.mutations)
            }
        }
        fflush(stdout)
    }
}
func splitRecovery()throws {
    // Reproduce the original simulation (both older streets and flight)
    // from tick zero, then apply both upgrades on the recorded split tick.
    var legacy = Setting()
    legacy.streetVersion = nil
    legacy.sparrowVersion = nil
    var a=Archive(seed:17,setting:legacy)
    while a.world.tick<47999 {a.world.step()}
    a.snapshots=[Snapshot(world:a.world,count:0)]
    a.forward()
    a.upgradeSparrows()
    guard let id=a.world.ecology.divergence?.branch?.id else {preconditionFailure("seed 17 did not diverge")}
    a.rename("水辺のチョウ")
    a=try PropertyListDecoder().decode(Archive.self,from:PropertyListEncoder().encode(a))
    for _ in 0..<2800 {a.forward()}
    let p=a.past(48000)
    precondition(a.history.filter{$0.category==7}.count==1 && a.world.ecology.divergence?.branch?.id==id)
    precondition(p.world.ecology.divergence?.branch?.name=="水辺のチョウ" && a.past(47999).world.ecology.divergence?.branch==nil)
    precondition(a.commands.map { $0.kind } == [11,12,9])
    a.snapshots = []
    try Test.same(a.past(a.world.tick).world, a.world)
    print("branch replay OK",id)
}

// Isolated aquatic reaches without predators versus two western meadow fragments.
func lineageTrial()throws {
    for seed:UInt64 in [3,7,11,15,19,23,27,31] {
        var e=Ecology(seed:seed,predators:false)
        e.animals.removeAll{$0.species != .fish}
        for tick in 1...167000 {
            e.step(tick,Float(tick%2400)*0.01,(tick/4800+4)%12,false,30,0.86,0,[],false,[],18)
            if tick==96000 {e=try PropertyListDecoder().decode(Ecology.self,from:PropertyListEncoder().encode(e))}
        }
        let c=e.channel!
        print("fish",seed,c.observedGeneration,c.streak,c.branch?.born ?? -1,c.branch?.population ?? 0,c.ratio,c.last)
        fflush(stdout)
    }
    for seed:UInt64 in [1,17,33] {
        var w=World(seed:seed)
        for _ in 0..<167000 {w.step()}
        print("meadow",seed,w.ecology.lineages.map{$0.id},w.ecology.meadow?.observedGeneration ?? 0,w.ecology.meadow?.ratio ?? 1)
    }
}
