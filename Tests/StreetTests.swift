import Foundation
import simd

private struct Footfall {
    var occupants=[Int](),through=0, close=0, pets=0
    mutating func step(_ w:World,_ previous:World) {
        var count=0
        for (j,a) in w.people.enumerated() {
            if abs(abs(a.p.x)-4.15)<1.8 && abs(a.p.y)<2 {
                count+=1
                if a.species != 0 {pets+=1}
                if w.people[..<j].contains(where:{distance_squared($0.p,a.p)<0.48*0.48}) {close+=1}
            }
            guard previous.people.indices.contains(j) else {continue}
            let b=previous.people[j]
            if let sign=b.crossing,a.crossing==nil,a.p.x*sign>4.72,abs(a.p.y)<1.2,
               distance(a.p,b.p)<0.21 {through+=1}
        }
        occupants.append(count)
    }
    func report(_ revision:Bool) {
        print("revised",revision,"samples",occupants.count,"mean",Double(occupants.reduce(0,+))/Double(occupants.count),
              "p95",occupants.sorted()[occupants.count*95/100],"pets",pets,"close",close,"crossings",through)
    }
}

func streetTests()throws {
    var still=WalkLog(.zero,P(0,0.9))
    for _ in 0..<95 {still.track(.zero,P(0,0.9))}
    Study.require(!still.completed)
    for i in 0..<80 {let p=P(0,Float(i)*0.1);still.track(p,p)}
    Study.require(!still.completed && still.together==0)
    var w=World(seed:13)
    while w.tick<2530 {w.step()}
    let m=w.invitation()!
    let c=Agreement(meeting:m,answer:Answer(ask:true,agree:true,request:"夕方に散歩しない？",reply:m.hourLabel+"に橋で会おう。"),phase:12,at:w.tick)
    for phase in [12,13] {
        var b=w,j=c
        j.phase=phase
        let p=b.people.first{$0.identity==m.helper}!.p
        let q=b.people.first{$0.identity==m.receiver}!.p
        if phase==13 {j.progress=WalkLog(p,q)}
        for k in 0...45 {
            b.tick=w.tick+k
            if phase==12 {
                for i in b.people.indices where b.people[i].identity==m.helper {b.people[i].p=P(24,0)}
            }
            b.stroll(&j,w.tick)
            if j.complete {break}
        }
        print("timeout",phase,b.tick-w.tick,j.receipt)
        Study.require(j.phase==6 && b.tick-w.tick==(phase==12 ? 45:30))
    }
    for seed:UInt64 in [5,13,81] {
        var base=World(seed:seed)
        while base.tick<7300 {base.step()}
        print("weekdays",seed,base.era,base.population)
        for current in [false,true] {
            var meter=Footfall(),sample=base
            sample.setting.streetVersion=current ? 2:nil
            for _ in 0..<4800 {
                let prior=sample
                sample.step()
                meter.step(sample,prior)
            }
            meter.report(current)
        }
    }
    let file=URL(fileURLWithPath:"Captures/plan4/encounter.plist")
    if FileManager.default.fileExists(atPath:file.path) {
        let old=try Store(url:file).load()
        try Test.same(old.world,old.past(old.world.tick).world)
        let start=old.commands.last(where:{$0.kind==10})!.tick
        for current in [false,true] {
            var a=old
            a.world=old.past(start).world
            a.snapshots.removeAll{$0.world.tick>start}
            if current {a.upgradeStreets()}
            var meter=Footfall(),phase=10
            for _ in 0..<1200 {
                let prev=a.world
                if current {a.forward()} else {a.world.step()}
                meter.step(a.world,prev)
                if let c=a.world.council,c.phase != phase {
                    phase=c.phase
                    print("stroll",current,a.world.tick,phase,c.receipt,c.progress?.together ?? 0)
                }
                if current && a.world.tick==8025 {
                    a=try PropertyListDecoder().decode(Archive.self,from:PropertyListEncoder().encode(a))
                }
            }
            meter.report(current)
            if current {
                try Test.same(a.world,a.past(a.world.tick).world)
                Study.require(a.world.council?.progress?.completed==true && phase==14)
            }
        }
    }
}
