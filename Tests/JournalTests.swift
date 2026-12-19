import Foundation

/// Permanent pure-Swift regression suite for Journal (`J`) catalog, filtering,
/// headline resolution, migration boundaries, 201st-item eviction, future-leak guards,
/// classic clock parity, and read-only async `ReplayJump`.
func journalTests() throws {
    let encoder = JSONEncoder()
    encoder.outputFormatting = .sortedKeys

    let tempDir = FileManager.default.temporaryDirectory
        .appendingPathComponent("satoyama-journal-tests-" + UUID().uuidString, isDirectory: true)
    defer { try? FileManager.default.removeItem(at: tempDir) }
    try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)

    // 1. Build Hiroshima Bay seed 81 (2026-12-14 14:00 JST) + 730 days via production reopen(at:).
    let start = Date(timeIntervalSince1970: 1_797_224_400) // 2026-12-14 14:00:00 +09:00
    let zone = TimeZone(secondsFromGMT: 9 * 3600)!
    let region = Region.japan(false)
    Study.require(region.name == "広島湾" && region.climate != nil)
    var setting = Setting()
    setting.coastline = region.waterFraction > 0.025 && region.waterFraction < 0.998
    setting.volcano = false
    setting.terrain = 1
    setting.latitude = region.lat
    setting.climate = region.climate
    setting.altitude = Float(region.heights.reduce(0) { $0 + max($1, 0) }) / Float(region.heights.count)

    var archive = Archive.natural(seed: 81, setting: setting, region: region, at: start, zone: zone)
    let elapsed730 = archive.reopen(at: start.addingTimeInterval(730.0 * 86400.0))
    Study.require(elapsed730 > 0)

    let plistURL = tempDir.appendingPathComponent("hiroshima81_730d.plist")
    let store = Store(url: plistURL)
    try store.save(&archive)
    let plistBytesBefore = try Data(contentsOf: plistURL)
    let loaded = try store.load()
    let archiveBytesBefore = try encoder.encode(loaded)

    // 2. Full history, recent 12 vs all vs milestones, return headline resolution.
    let headline = Study.value(JournalHeadline.resolve(in: loaded, elapsed: elapsed730), "missing 730d return headline")
    Study.require(headline.title == Archive.firstApartment)
    let full = JournalCatalog.build(archive: loaded, horizonTick: loaded.world.tick, filter: JournalFilter(), headline: headline)
    Study.require(full.totalVisibleCount == loaded.history.count && full.totalVisibleCount > 12)
    Study.require(full.entries.count == loaded.history.count && full.evictedCount == 0 && !full.hasEarlierEvicted)
    Study.require(full.visibleHeadline == headline)

    let evHome = Study.value(full.entries.first(where: { $0.title == "最初の家が建ちました" }), "missing first home")
    let evShuku = Study.value(full.entries.first(where: { $0.title == "「宿場町」の時代へ" }), "missing shukubamachi")
    let evBldg = Study.value(full.entries.first(where: { $0.title == Archive.firstApartment }), "missing first apartment")
    Study.require(evHome.tick > 0 && evHome.tick < evShuku.tick && evShuku.tick < evBldg.tick && evBldg.tick < loaded.world.tick)
    Study.require(evHome.day >= 2 && evShuku.day > evHome.day && evBldg.day > evShuku.day)
    Study.require(evHome.replayability == .exact && evShuku.replayability == .exact && evBldg.replayability == .exact)
    Study.require(evBldg.isReturnHeadline && !evHome.isReturnHeadline)

    let recent = JournalCatalog.build(
        archive: loaded,
        horizonTick: loaded.world.tick,
        filter: JournalFilter(scope: .recent12),
        headline: headline
    )
    Study.require(recent.entries.count == 12)
    Study.require(!recent.entries.contains(where: { $0.number == evHome.number }))
    Study.require(!recent.entries.contains(where: { $0.number == evShuku.number }))
    Study.require(!recent.entries.contains(where: { $0.number == evBldg.number }))

    let milestones = JournalCatalog.build(
        archive: loaded,
        horizonTick: loaded.world.tick,
        filter: JournalFilter(scope: .milestones),
        headline: headline
    )
    Study.require(milestones.entries.contains(where: { $0.number == evHome.number }))
    Study.require(milestones.entries.contains(where: { $0.number == evShuku.number }))
    Study.require(milestones.entries.contains(where: { $0.number == evBldg.number }))
    Study.require(milestones.entries.count < full.entries.count)
    Study.require(milestones.milestoneVisibleCount == milestones.entries.count)

    // Verify category labels and that a non-milestone return headline (e.g. pet adoption in cat 0)
    // is counted identically in both `milestoneVisibleCount` and `.milestones` scope entries.
    Study.require(JournalCatalog.categoryName(for: 0) == "住民・動物")
    Study.require(JournalCatalog.categoryName(for: 1) == "建築・時代")
    var petHeadlineArchive = loaded
    petHeadlineArchive.record(0, "佐々木 蒼が猫を迎えました")
    let adoptedNews = Study.value(petHeadlineArchive.history.last)
    Study.require(!JournalCatalog.isMilestone(adoptedNews))
    let adoptedHL = JournalHeadline.recorded(
        eventNumber: adoptedNews.number,
        tick: adoptedNews.tick,
        day: petHeadlineArchive.world.day,
        title: adoptedNews.title,
        gapLabel: "2日ぶり",
        replayability: .exact
    )
    let adoptedFull = JournalCatalog.build(archive: petHeadlineArchive, horizonTick: petHeadlineArchive.world.tick, headline: adoptedHL)
    let adoptedMilestones = JournalCatalog.build(
        archive: petHeadlineArchive,
        horizonTick: petHeadlineArchive.world.tick,
        filter: JournalFilter(scope: .milestones),
        headline: adoptedHL
    )
    Study.require(adoptedFull.milestoneVisibleCount == adoptedMilestones.entries.count)
    Study.require(adoptedMilestones.entries.contains(where: { $0.number == adoptedNews.number && $0.isReturnHeadline }))

    // 3. Date, kind, and query filtering (digits, full-width digits, day range, year, Japanese keyword).
    Study.require(JournalQueryRule.parse("17") == .day(17))
    Study.require(JournalQueryRule.parse("１７日目") == .day(17))
    Study.require(JournalQueryRule.parse("17〜150") == .dayRange(min: 17, max: 150))
    Study.require(JournalQueryRule.parse("150-17") == .dayRange(min: 17, max: 150))
    Study.require(JournalQueryRule.parse("2年目") == .year(2))
    Study.require(JournalQueryRule.parse("ビル") == .text("ビル"))

    let byHomeDay = JournalCatalog.build(archive: loaded, horizonTick: loaded.world.tick, filter: JournalFilter(query: "\(evHome.day)"))
    Study.require(byHomeDay.entries.contains(where: { $0.number == evHome.number }))

    let byRange = JournalCatalog.build(archive: loaded, horizonTick: loaded.world.tick, filter: JournalFilter(category: 1, query: "\(evHome.day)〜\(evShuku.day + 4)"))
    Study.require(byRange.entries.contains(where: { $0.number == evHome.number }))
    Study.require(byRange.entries.contains(where: { $0.number == evShuku.number }))
    Study.require(!byRange.entries.contains(where: { $0.number == evBldg.number }))

    let bldgYear = JournalCatalog.build(archive: loaded, horizonTick: loaded.world.tick, filter: JournalFilter(date: .year(evBldg.year)))
    Study.require(bldgYear.entries.allSatisfy { $0.year == evBldg.year })
    Study.require(bldgYear.entries.contains(where: { $0.number == evBldg.number }))
    if evBldg.year != evHome.year {
        Study.require(!bldgYear.entries.contains(where: { $0.number == evHome.number }))
    }

    let byText = JournalCatalog.build(archive: loaded, horizonTick: loaded.world.tick, filter: JournalFilter(query: "宿場町"))
    Study.require(byText.entries.map(\.number) == [evShuku.number])

    // 4. Same-tick multiple events: distinct by News.number, sorted newest number first.
    let multiTick = Study.value(full.entries.first(where: { $0.sameTickCount >= 2 })?.tick, "expected a same-tick multi-event group")
    let sameTickGroup = full.entries.filter { $0.tick == multiTick }
    Study.require(sameTickGroup.count >= 2)
    Study.require(sameTickGroup.allSatisfy { $0.sameTickCount == sameTickGroup.count })
    Study.require(Set(sameTickGroup.map(\.number)).count == sameTickGroup.count)
    Study.require(sameTickGroup.map(\.number) == sameTickGroup.map(\.number).sorted(by: >))

    // 5. Future-leak prevention when browsing an earlier T horizon.
    let pastCatalog = JournalCatalog.build(
        archive: loaded,
        horizonTick: evHome.tick,
        filter: JournalFilter(),
        headline: headline
    )
    Study.require(pastCatalog.entries.allSatisfy { $0.tick <= evHome.tick })
    Study.require(!pastCatalog.entries.contains(where: { $0.number == evShuku.number || $0.number == evBldg.number }))
    Study.require(pastCatalog.availableYears == [1])
    Study.require(pastCatalog.visibleHeadline == nil, "future headline must not leak on past horizon")

    // 6. 201st-item eviction & evicted headline future-leak guard.
    var overflow = loaded
    let originalBldgNumber = evBldg.number
    for i in 0..<205 {
        overflow.record(0, "試験の記録 \(i)")
    }
    Study.require(overflow.history.count == 200 && overflow.serial == loaded.serial + 205)
    Study.require(!overflow.history.contains(where: { $0.number == originalBldgNumber }))
    let evictedHL = Study.value(JournalHeadline.resolve(in: overflow, elapsed: elapsed730), "expected evicted headline")
    if case .evicted(let title, _, _) = evictedHL {
        Study.require(title == "初めてのビルが完成しました")
    } else {
        Study.fail("headline should be marked .evicted once pushed past 200-item cap")
    }
    let liveOverflow = JournalCatalog.build(archive: overflow, horizonTick: overflow.world.tick, headline: evictedHL)
    Study.require(liveOverflow.evictedCount == overflow.serial - 200 && liveOverflow.evictedCount > 0)
    Study.require(!liveOverflow.hasEarlierEvicted)
    Study.require(liveOverflow.visibleHeadline == evictedHL)

    // On a past horizon, NEVER expose `.evicted` headline or future `evictedCount`!
    let pastOverflow = JournalCatalog.build(archive: overflow, horizonTick: overflow.world.tick - 1, headline: evictedHL)
    Study.require(pastOverflow.visibleHeadline == nil, "evicted headline has no exact tick and must not show on past horizon")
    Study.require(pastOverflow.evictedCount == 0, "past horizon must not leak future archive.serial count")
    Study.require(pastOverflow.hasEarlierEvicted)

    // 7. Old save / migration boundary (synthetic v2 save loaded through real Store.load()).
    var legacy = Archive(seed: 13)
    for _ in 0..<600 { legacy.forward() }
    legacy.record(1, "旧版途中の出来事")
    for _ in 0..<600 { legacy.forward() }
    legacy.dynamics = 2
    let boundaryTick = legacy.world.tick // 1200
    let legacyURL = tempDir.appendingPathComponent("legacy_v2.plist")
    let legacyStore = Store(url: legacyURL)
    try PropertyListEncoder().encode(legacy).write(to: legacyURL, options: .atomic)
    var migrated = try legacyStore.load()
    Study.require(migrated.migration?.world.tick == boundaryTick)
    migrated.record(1, "移行境界ちょうど")
    for _ in 0..<240 { migrated.forward() }
    migrated.record(1, "移行後の出来事")

    let migCatalog = JournalCatalog.build(archive: migrated, horizonTick: migrated.world.tick)
    let beforeMig = Study.value(migCatalog.entries.first(where: { $0.title == "旧版途中の出来事" }))
    let atMig = Study.value(migCatalog.entries.first(where: { $0.title == "移行境界ちょうど" }))
    let afterMig = Study.value(migCatalog.entries.first(where: { $0.title == "移行後の出来事" }))
    Study.require(!beforeMig.replayability.isReplayable)
    Study.require(atMig.replayability == .exact && afterMig.replayability == .exact)
    let clampedJump = ReplayJump(migrated, beforeMig.tick)
    Study.require(clampedJump.target == boundaryTick, "ReplayJump clamps pre-migration ticks, so Journal must reject them")

    // 8. Classic (non-season) clock and day parity with World.clockLabel / World.day.
    var classicWorld = World(seed: 5)
    for targetTick in [0, 1, 2, 50, 99, 100, 488, 1200, 1599, 1600, 2399, 2400, 4812] {
        while classicWorld.tick < targetTick { classicWorld.step() }
        Study.require(
            JournalCatalog.clock(forTick: targetTick, timeline: nil) == classicWorld.clockLabel,
            "classic clock mismatch at tick \(targetTick)"
        )
        Study.require(
            JournalCatalog.day(forTick: targetTick, timeline: nil) == classicWorld.day,
            "classic day mismatch at tick \(targetTick)"
        )
    }

    // 9. Async ReplayJump exactness, cancellation, wrong-world rejection, and zero mutation.
    for ev in [evHome, evShuku, evBldg] {
        let job = ReplayJump(loaded, ev.tick)
        let pb = Study.value(job.result(in: loaded.id, wait: true), "ReplayJump failed at tick \(ev.tick)")
        Study.require(pb.world.tick == ev.tick)
        Study.require(job.result(in: UUID(), wait: true) == nil, "wrong world ID must be rejected")
        let syncPast = loaded.past(ev.tick)
        try Test.same(pb.world, syncPast.world)
    }
    let cancelledJob = ReplayJump(loaded, evBldg.tick)
    cancelledJob.cancel()
    Study.require(cancelledJob.result(in: loaded.id, wait: true) == nil, "cancelled jump must return nil")

    // Verify archive in memory and plist on disk remained 100% immutable.
    let archiveBytesAfter = try encoder.encode(loaded)
    let plistBytesAfter = try Data(contentsOf: plistURL)
    Study.require(archiveBytesAfter == archiveBytesBefore)
    Study.require(plistBytesAfter == plistBytesBefore)

    // 10. Short absence (8 hours) produces headline only when warranted and never requires auto-open.
    var shortWorld = loaded
    let shortElapsed = shortWorld.reopen(at: start.addingTimeInterval(730.0 * 86400.0 + 8.0 * 3600.0))
    Study.require(shortElapsed == 8 * Season.hour)
    Study.require(JournalHeadline.resolve(in: shortWorld, elapsed: shortElapsed) == nil)

    print("journal tests OK", full.totalVisibleCount, "events, eviction/migration/horizon/clock/replay verified")
}
