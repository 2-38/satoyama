import Foundation
import simd

func olderArchive(_ path:URL)throws {
    var live=Archive()
    for _ in 0..<1213 {live.forward()}
    let store=Store(url:path)
    let work=Checkpoint(live,store)
    live.inject(2,P(4,0))
    for _ in 0..<130 {live.forward()}
    let done=try work.finish(&live,true)
    Study.require(done && live.world.tick==1343 && live.commands.count==1 && live.generation==1)
    try store.save(&live)
    let restored=try store.load()
    try Test.same(live.world,restored.world)
    print("background save advanced while writing",live.generation,live.world.tick)
    for name in ["memories","kin5"] {
        let original=URL(fileURLWithPath:"Captures/"+name+"/memory-test.plist")
        if !FileManager.default.fileExists(atPath:original.path) {continue}
        let bytes=try Data(contentsOf:original)
        let source=Store(url:original)
        var a=try source.load()
        let baseline=a.world
        Study.require(baseline.tick==8300 && a.migration != nil && baseline.lineage != nil)
        for _ in 0..<981 {a.forward()}
        try Test.same(a.past(baseline.tick).world,baseline)
        try Test.same(a.past(a.world.tick).world,a.world)
        let reread=try Data(contentsOf:original)
        Study.require(reread==bytes)
        print("older save read only",name,bytes.count,baseline.tick,a.world.tick)
    }
}

func pathTests() {
    // World-space clearances of actual door stones, pot rows and lanterns.
    Study.require(!Walkway.visible(P(4.38,-1.11),P(4.76,-1.74)))
    Study.require(Walkway.visible(P(5,1.2),P(5.81,1.21)))
    var violations=0,observations=0
    for seed:UInt64 in [5,13,81] {
        var w=World(seed:seed)
        for tick in 1...16500 {
            w.step()
            if tick%4 != 0 {continue}
            for a in w.people where a.species==0 && a.crossing==nil && a.trip==nil {
                let p=a.p
                observations+=1
                if !Walkway.clear(p) {if violations<4 {print("invalid",#line,p)}; violations+=1}
                for j in [0,1,2,3] where w.lots[j].use == .home {
                    let q=lotCenter(j)
                    let l=(p-q)*(q.y>0 ? -1:1)
                    if distance(l,Walkway.gardenLamp)<0.65 {if violations<4 {print("invalid",#line,p)}; violations+=1}
                    if abs(l.x)<3.47 && l.y > -2.46 && l.y<3.48 {if violations<4 {print("invalid",#line,p)}; violations+=1}
                    if abs(l.x+0.5)<1.62 && abs(l.y-Walkway.stepOffset)<0.442 {if violations<4 {print("invalid",#line,p)}; violations+=1}
                    for x:Float in [-2.58,-2.12,0.88,1.21] {
                        if distance(l,P(x,3.01))<0.434 {if violations<4 {print("invalid",#line,p)}; violations+=1}
                    }
                }
            }
        }
    }
    print("path checks",observations,"violations",violations);fflush(stdout)
    Study.require(violations==0)
}
