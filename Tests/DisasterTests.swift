import Foundation
import simd

func disasterTests() throws {
    let region = Region.japan(false)
    let date = Date(timeIntervalSince1970: 1_797_224_400)
    let zone = TimeZone(secondsFromGMT: 9 * 3600)!
    var village = Archive.natural(seed: 81, setting: region.villageSetting(), region: region, at: date, zone: zone)
    village.advanceCalendar(180 * Season.day)
    let settled = village.world.lots.indices.filter {
        village.world.lots[$0].use != .vacant && village.world.lots[$0].damage == 0
    }
    let lot = Study.value(settled.min { village.world.site($0).y < village.world.site($1).y })
    let target = village.world.site(lot)
    Study.require(village.format == 1 && village.validClock && village.world.setting.coastline)
    var inland = Archive()
    let inlandBefore = inland.commands.count
    Study.require(!inland.triggerDisaster(.tsunami, at: .zero) && inland.format == 1)
    Study.require(inland.commands.count == inlandBefore)
    var invalid = village
    Study.require(!invalid.triggerDisaster(.explosion, at: P(.infinity, 0)))
    Study.require(!invalid.triggerDisaster(.meteor, at: P(31, 0)))
    Study.require(invalid.commands.count == village.commands.count && invalid.format == 1)

    let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: folder) }
    for kind in DisasterKind.allCases {
        var copy = village
        let remote = Store(url: folder.appendingPathComponent("\(kind.rawValue).plist"))
        try remote.save(&copy)
        let originalURL = remote.earlierWorld(copy)
        let originalBytes = try Data(contentsOf: remote.url)
        let start = copy.world.tick
        let impact: Int
        switch kind {
        case .explosion: impact = 0
        case .meteor: impact = DisasterKind.meteorImpactTick
        case .tsunami: impact = DisasterKind.waveArrivalTick
        }
        Study.require(copy.triggerDisaster(kind, at: target))
        Study.require(copy.format == Archive.disasterFormat && copy.validClock)
        if impact > 0 {
            for _ in 1..<impact { copy.forward() }
            Study.require(copy.world.lots[lot].damage == 0, "impacted too early")
            copy.forward()
        }
        Study.require(copy.world.tick == start + impact)
        Study.require(copy.world.lots[lot].damage > 0 && copy.world.lots[lot].use == .vacant, kind.title)
        Study.require(copy.history.contains { $0.category == 2 && $0.title == kind.newsTitle })
        try remote.save(&copy)
        let backup = try Data(contentsOf: originalURL)
        Study.require(backup == originalBytes)
        var loaded = try remote.load()
        try Test.same(copy.world, loaded.world)
        let old = loaded
        loaded.snapshots.removeAll()
        try Test.same(copy.world, loaded.past(copy.world.tick).world)
        for _ in 0..<30 { loaded.forward(); copy.forward() }
        try Test.same(copy.world, loaded.world)

        var bad = old
        bad.format = 1
        let corrupt = Store(url: folder.appendingPathComponent("legacy-\(kind.rawValue).plist"))
        try PropertyListEncoder().encode(bad).write(to: corrupt.url)
        do {
            _ = try corrupt.load()
            Study.fail("accepted disaster history in the original format")
        } catch StoreError.version {}
    }
    print("SANDBOX_DISASTERS_OK", "explosion=immediate", "meteor=19", "tsunami=62", "save=ok", "replay=ok")
}
