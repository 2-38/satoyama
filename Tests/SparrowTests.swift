import Foundation
import simd

func sparrowTrials() throws {
    var body = 0, pets = 0, overlap = 0, arrived = 0, rests = 0
    var birds = 0, starts = 0, stops = 0, crossings = 0, buildings = 0
    var peak: Float = 0, peakPlanar: Float = 0, peakElevation: Float = 0
    for seed: UInt64 in [81,13,37] {
        let s = Setting(coastline: true, terrain: 1)
        var a = Archive(seed: seed, setting: s)
        for tick in 1...4800 {
            let previous = a.world
            a.forward()
            let mid = a.world.interpolated(from: previous, 0.5)
            let roosts = a.world.ecology.animals.compactMap { $0.perch }
            Study.require(roosts.count == Set(roosts).count)
            if [1550, 1770, 3950, 4170].contains(tick) {
                let birds = a.world.ecology.animals.filter { $0.species == .sparrow }
                let asleep = birds.filter { b in
                    guard let n = b.perch, let f = b.flight else { return false }
                    return distance(pos(b.p)+up*f.height, SparrowFlight.roost(n)) < 0.002 && f.spread == 0
                }
                print("tree",seed,tick,"perched",asleep.count,"birds",birds.count)
                if tick == 1770 || tick == 4170 { Study.require(!birds.isEmpty && asleep.count == birds.count) }
            }
            for (j,b) in a.world.ecology.animals.enumerated() where b.species == .sparrow {
                guard let f = b.flight else { Study.fail("missing pose") }
                Study.require(f.height >= 0 && f.height < 3.12 && abs(f.bank) < 0.46 && (0...1).contains(f.spread))
                if abs(b.p.y) > 1.30 && SparrowFlight.passage(b.p.x) == 0 { buildings += 1 }
                for i in a.world.lots.indices where a.world.lots[i].use != .farm && a.world.lots[i].use != .vacant {
                    let d = abs(b.p - lotCenter(i))
                    Study.require(d.x > 3.8 || d.y > 3.3)
                }
                guard let p=previous.ecology.animals.first(where: { $0.id == b.id }), let g=p.flight else { continue }
                birds += 1
                if g.height == 0 && f.height > 0 { starts += 1 }
                if g.height > 0 && f.height == 0 { stops += 1 }
                if abs(b.p.x) < 2.9 { crossings += 1 }
                if f.height == 0 { rests += 1 }
                for resident in a.world.people {
                    if resident.travel != nil { continue }
                    let human = resident.species == 0
                    let height: Float = human ? (a.world.resident(resident)?.stature(tick) ?? 1)*1.79 : (resident.species == 1 ? 0.59 : 0.38)
                    let gap = distance(resident.p, b.p)
                    if gap < (human ? 0.33 : 0.36) && f.height < height {
                        if human { body += 1 } else { pets += 1 }
                        if f.height == 0 { arrived += 1 }
                    }
                }
                for other in a.world.ecology.animals where other.id < b.id && other.species == .sparrow {
                    if distance(b.p, other.p) < 0.10 && abs(f.height - (other.flight?.height ?? 0)) < 0.07 {
                        overlap += 1
                    }
                }
                let delta = distance(p.p, b.p)
                let step = abs(g.height - f.height)
                peak = max(peak, step)
                let heightStep = abs((floorY(p.p) + g.height) - (floorY(b.p) + f.height))
                peakElevation = max(peakElevation, heightStep)
                peakPlanar = max(peakPlanar, delta)
                Study.require(step < 0.187 && delta < 0.23)
                Study.require(mid.ecology.animals[j].flight == g.between(f, 0.5))
            }
            if tick == 1723 {
                let bytes = try PropertyListEncoder().encode(a)
                let decoded = try PropertyListDecoder().decode(Archive.self, from: bytes)
                try Test.same(a.world, decoded.past(tick).world)
                a = decoded
            }
        }
        a.snapshots = []
        try Test.same(a.world, a.past(4800).world)
    }
    print("body",body,"pets",pets,"birds",overlap,"on ground",arrived,"rest",rests)
    print("sparrows", birds, "departed", starts, "landed", stops, "height step", peak,
          "ground step", peakPlanar,"world step",peakElevation, "midstream", crossings, "outside lanes", buildings)
    Study.require(body == 0 && pets == 0 && overlap == 0)
    Study.require(arrived == 0 && peakElevation < 0.26 && rests > 1000)
    Study.require(birds > 8000 && starts > 50 && stops > 50 && buildings == 0)

    var old = Setting()
    old.sparrowVersion = nil
    var a = Archive(setting: old)
    for _ in 0..<88 { a.forward() }
    let past = a.world
    let testRoot = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at:testRoot) }
    let store = Store(url:testRoot.appendingPathComponent("branch.plist"))
    try store.save(&a)
    let original = try Data(contentsOf:store.url)
    a = try store.load()
    Study.require(a.dynamics == 3 && a.world.setting.sparrowVersion == nil)
    a.forward()
    let p = a.world
    a.upgradeSparrows()
    a.upgradeSparrows()
    let unopened = try Data(contentsOf:store.url)
    Study.require(original == unopened && a.dynamics == 4)
    Study.require(a.commands.filter { $0.kind == 12 }.count == 1)
    for (b,c) in zip(p.ecology.animals,a.world.ecology.animals) where b.species == .sparrow {
        Study.require(b.p == c.p && b.flight == nil && c.flight != nil)
        let expected: Float = b.pace > 0 && b.state != "休息" ? 1.6 + sin(p.seconds*2+Float(b.id)) : 0
        Study.require(abs(expected - c.flight!.height) < 0.0001)
    }
    for _ in 0..<700 { a.forward() }
    a.snapshots = []
    try store.save(&a)
    a = try store.load()
    Study.require(a.dynamics == 4 && a.world.setting.sparrowVersion == 1)
    try Test.same(a.past(past.tick).world, past)
    try Test.same(a.world, a.past(a.world.tick).world)
    print("legacy sparrow replay OK")
}
