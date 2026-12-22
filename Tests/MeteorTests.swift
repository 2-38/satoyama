import Foundation
import simd

func meteorTests() throws {
    let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: folder) }
    let store = Store(url: folder.appendingPathComponent("meteor.plist"))
    var village = Archive()
    Study.require(village.triggerDisaster(.meteor, at: P(30, 30)))
    try store.save(&village)
    let oldURL = store.earlierWorld(village)
    let oldBytes = try Data(contentsOf: store.url)
    let parcel = village.world.site(0)
    let place = P(9, -5)
    let originalGround = ground(place)
    let impact = DisasterKind.meteorImpactTick

    for kind: DisasterKind in [.heavyMeteor, .giantMeteor] {
        let start = village.world.tick
        Study.require(village.triggerDisaster(kind, at: place))
        Study.require(village.format == Archive.meteorFormat && village.validClock)
        let count = village.world.impactCraters?.count ?? 0
        let previousHeight = village.world.impactGround(place)
        for _ in 1..<impact { village.forward() }
        Study.require(village.world.impactGround(place) == previousHeight)
        Study.require((village.world.impactCraters?.count ?? 0) == count)
        village.forward()
        Study.require(village.world.tick == start + impact && village.validClock)
        let crater = Study.value(village.world.impactCraters?.last)
        Study.require(crater.kind == kind && crater.center == place && crater.impactTick == start + impact)
        Study.require(abs(village.world.impactGround(place) - (originalGround - kind.craterDepth)) < 0.001)
        let rim = place + P(kind.craterRadius * 0.9, 0)
        Study.require(village.world.impactDisplacement(rim) > 0)
        Study.require(village.world.impactDisplacement(P(-25, 25)) == 0)
        Study.require(village.world.craterBlocksLot(0) && village.world.lots[0].use == .vacant)
        Study.require(village.world.impactFloor(parcel) == village.world.footing(parcel).y)
        Study.require(village.history.contains { $0.tick == crater.impactTick && $0.title == kind.newsTitle })
        try store.save(&village)
        let loaded = try store.load()
        try Test.same(village.world, loaded.world)

        var invalid = loaded
        invalid.format = Archive.disasterFormat
        Study.require(!invalid.validClock)
        invalid.format = Archive.meteorFormat
        invalid.world.impactCraters = nil
        Study.require(!invalid.validClock)

        var replay = loaded
        replay.snapshots.removeAll()
        try Test.same(village.world, replay.past(village.world.tick).world)
    }

    let backup = try Data(contentsOf: oldURL)
    Study.require(oldBytes == backup)
    let survivingGround = village.world.impactGround(place)
    Study.require(village.triggerDisaster(.explosion, at: P(-26, 20)) && village.format == Archive.meteorFormat)
    for _ in 0...DisasterKind.giantMeteor.lifetimeTicks { village.forward() }
    Study.require(!village.world.effects.contains { $0.kind == DisasterKind.giantMeteor.rawValue })
    Study.require(village.world.impactGround(place) == survivingGround && village.validClock)
    Study.require(village.world.lots[0].use == .vacant && village.world.lots[0].work == 0)
    Study.require(village.world.people.allSatisfy {
        distance($0.p, place) >= DisasterKind.giantMeteor.craterRadius * 0.74 - 0.001
    })
    var replay = village
    replay.snapshots.removeAll()
    try Test.same(village.world, replay.past(village.world.tick).world)
    print("METEOR_CRATERS_OK", "impact=19", "persistence=ok", "replay=ok", "construction=blocked")
}
