import Foundation
import simd

/// Permanent pure-Swift regression suite for Item 154 (Wings / Phylogeny divergence replay & comparison):
/// - Exact divergence tick calculation for classic and multi-speed Season worlds
/// - Live vs extinct butterfly specimen selection (matching `Mesh.specimens`) with zero gene mutation
/// - Failure reason coverage (extinct, missing ancestor, missing descendant, juvenile-only, both missing, pre-split, fish)
/// - Secondary lineage (`meadow` with non-nil `ancestor`) pairing
/// - History 200-item eviction recovery (replaying divergence purely from `Branch.born` + `SeasonTimeline`)
/// - Migration boundary rejection (pre-migration rejected, post-migration exact)
/// - Future-leak horizon guard during `T` replay
/// - Unambiguous vs ambiguous `J` -> `Y` speciation event matching (renamed ok, same-title/same-tick rejected)
/// - Cross-world isolation (same `Branch.id == 58000` across distinct worlds)
/// - Optional `--audit-dir` verification against Mac-generated old-version audit fixtures
func lineageTests(auditDir: URL? = nil) throws {
    let encoder = JSONEncoder()
    encoder.outputFormatting = .sortedKeys

    let tempDir = FileManager.default.temporaryDirectory
        .appendingPathComponent("satoyama-lineage-tests-" + UUID().uuidString, isDirectory: true)
    defer { try? FileManager.default.removeItem(at: tempDir) }
    try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)

    // -------------------------------------------------------------------------
    // 1. Classic world natural divergence (seed 17, split at tick 48000, renamed at 48000)
    // -------------------------------------------------------------------------
    var legacySetting = Setting()
    legacySetting.streetVersion = nil
    legacySetting.sparrowVersion = nil
    var seed17 = Archive(seed: 17, setting: legacySetting)
    while seed17.world.tick < 47999 { seed17.world.step() }
    seed17.snapshots = [Snapshot(world: seed17.world, count: 0)]
    seed17.forward()
    seed17.upgradeSparrows()
    let branch17 = Study.value(seed17.world.ecology.divergence?.branch, "seed 17 did not diverge")
    Study.require(branch17.id == 58000 && branch17.born == 48000)
    seed17.rename("水辺のチョウ", branch17.id)
    for _ in 0..<2800 { seed17.forward() }
    let seed17BeforeBytes = try encoder.encode(seed17)

    // Exact divergence tick & availability in live classic world
    Study.require(LineageCatalog.divergenceTick(for: branch17, in: seed17) == 48000)
    let avail17 = LineageCatalog.availability(for: branch17, in: seed17, horizonTick: seed17.world.tick)
    Study.require(avail17 == .exact(tick: 48000, day: 21, clock: "08:00"))

    // Async ReplayJump matches sync archive.past(48000), preserves genes & immutability
    let jump17 = ReplayJump(seed17, 48000)
    let past17 = Study.value(jump17.result(in: seed17.id, wait: true), "ReplayJump failed at 48000")
    Study.require(past17.world.tick == 48000 && past17.world.wildTime == 48000)
    Study.require(jump17.result(in: UUID(), wait: true) == nil, "wrong archive ID must be rejected")
    try Test.same(past17.world, seed17.past(48000).world)

    let eval17Split = LineageComparison.evaluate(in: past17.world, branchID: branch17.id)
    guard case .ready(let b17AtSplit, let anc17, let desc17, let ancCount17, let descCount17, _, _) = eval17Split else {
        Study.fail("expected ready butterfly comparison at seed 17 split tick 48000")
    }
    Study.require(b17AtSplit.name == "水辺のチョウ")
    Study.require(ancCount17 > 0 && descCount17 > 0 && anc17.branch == nil && desc17.branch == 58000)
    // Verify real individual genes are completely unmodified compared to world state
    let realAnc17 = Study.value(past17.world.ecology.animals.first(where: { $0.id == anc17.id }))
    let realDesc17 = Study.value(past17.world.ecology.animals.first(where: { $0.id == desc17.id }))
    Study.require(Divergence.traits(anc17) == Divergence.traits(realAnc17))
    Study.require(Divergence.traits(desc17) == Divergence.traits(realDesc17))
    let seed17AfterBytes = try encoder.encode(seed17)
    Study.require(seed17AfterBytes == seed17BeforeBytes, "replay mutated live archive")

    // -------------------------------------------------------------------------
    // 2. Extinct butterfly in live -> unavailable live, ready at divergence moment,
    //    and clear distinction between live extinction and past survival
    // -------------------------------------------------------------------------
    var extinctArchive = seed17
    extinctArchive.world.ecology.animals.removeAll { $0.species == .butterfly && $0.branch == 58000 }
    extinctArchive.world.ecology.surveyHabitats(extinctArchive.world.wildTime)
    let extinctBranch = Study.value(extinctArchive.world.ecology.divergence?.branch)
    Study.require(extinctBranch.extinct == extinctArchive.world.wildTime && extinctBranch.population == 0)

    let liveExtinctSummary = Study.value(LineageCatalog.summary(
        for: 58000,
        in: extinctArchive,
        displayedWorld: extinctArchive.world,
        horizonTick: extinctArchive.world.tick,
        isReplay: false
    ))
    Study.require(!liveExtinctSummary.comparison.isReady)
    if case .missingDescendant(_, _, let dTotal) = liveExtinctSummary.comparison {
        Study.require(dTotal == 0)
    } else {
        Study.fail("expected .missingDescendant when live branch is extinct")
    }
    Study.require(liveExtinctSummary.liveExtinctDay != nil && liveExtinctSummary.displayedExtinctDay != nil)
    let extReason = Study.value(liveExtinctSummary.comparison.unavailableReason(
        inPast: false,
        canReplayDivergence: true,
        divergenceStamp: liveExtinctSummary.divergenceStamp,
        liveExtinctDay: liveExtinctSummary.liveExtinctDay
    ))
    Study.require(extReason.contains("絶滅") && extReason.contains("21日目 08:00"))

    // Replay back to tick 48000: live is extinct, displayed past is alive & ready to compare!
    let pastExtinct = extinctArchive.past(48000).world
    let pastExtinctSummary = Study.value(LineageCatalog.summary(
        for: 58000,
        in: extinctArchive,
        displayedWorld: pastExtinct,
        horizonTick: extinctArchive.world.tick,
        isReplay: true
    ))
    Study.require(pastExtinctSummary.isAtDivergenceMoment)
    Study.require(pastExtinctSummary.liveExtinctDay != nil, "must retain live extinction record")
    Study.require(pastExtinctSummary.displayedExtinctDay == nil, "branch was alive at divergence tick")
    Study.require(pastExtinctSummary.comparison.isReady)
    Study.require(pastExtinctSummary.displayedAncestorAdults == ancCount17 && pastExtinctSummary.displayedDescendantAdults == descCount17)

    // Renamed AFTER split: live name differs from divergence-moment name!
    var lateRenameArchive = seed17
    lateRenameArchive.rename("夕焼けのチョウ", 58000)
    let lateSummary = Study.value(LineageCatalog.summary(
        for: 58000,
        in: lateRenameArchive,
        displayedWorld: lateRenameArchive.past(48000).world,
        horizonTick: lateRenameArchive.world.tick,
        isReplay: true
    ))
    Study.require(lateSummary.referenceBranch.name == "夕焼けのチョウ")
    Study.require(lateSummary.displayedBranch?.name == "水辺のチョウ")
    Study.require(lateSummary.hasNameChangedSinceDisplayed)

    // -------------------------------------------------------------------------
    // 3. All missing-specimen, juvenile-only, pre-split, secondary ancestor, & fish cases
    // -------------------------------------------------------------------------
    // Pre-split world (tick 47999): branch not present in world
    let preSplitWorld = seed17.past(47999).world
    if case .branchNotPresentInWorld(let id, _) = LineageComparison.evaluate(in: preSplitWorld, branchID: 58000) {
        Study.require(id == 58000)
    } else {
        Study.fail("expected .branchNotPresentInWorld at tick 47999")
    }

    // Missing ancestor adults (0 ancestor butterflies)
    var noAncWorld = past17.world
    noAncWorld.ecology.animals.removeAll { $0.species == .butterfly && $0.branch == nil }
    if case .missingAncestor(_, let dAdults, let aTotal) = LineageComparison.evaluate(in: noAncWorld, branchID: 58000) {
        Study.require(dAdults == descCount17 && aTotal == 0)
    } else {
        Study.fail("expected .missingAncestor")
    }

    // Juvenile-only descendant (non-empty population, 0 adults with size > 0.99)
    var juvWorld = past17.world
    for i in juvWorld.ecology.animals.indices where juvWorld.ecology.animals[i].species == .butterfly && juvWorld.ecology.animals[i].branch == 58000 {
        juvWorld.ecology.animals[i].born = juvWorld.wildTime
    }
    if case .missingDescendant(_, let aAdults, let dTotal) = LineageComparison.evaluate(in: juvWorld, branchID: 58000) {
        Study.require(aAdults == ancCount17 && dTotal > 0)
    } else {
        Study.fail("expected .missingDescendant for juvenile-only descendants")
    }

    // Missing both groups
    var emptyWorld = past17.world
    emptyWorld.ecology.animals.removeAll { $0.species == .butterfly }
    if case .missingBoth(_, let aTotal, let dTotal) = LineageComparison.evaluate(in: emptyWorld, branchID: 58000) {
        Study.require(aTotal == 0 && dTotal == 0)
    } else {
        Study.fail("expected .missingBoth")
    }

    // Fish lineage is strictly excluded from butterfly specimen comparison
    var fishWorld = World(seed: 3)
    let fishBranch = Branch(
        id: 58001, name: "下瀬のアオウオ", born: 48000, generation: 4,
        differences: V(0.2, 0.2, 0.2), acceptance: 0.3, population: 4,
        ancestor: nil, kind: .fish, area: "下流"
    )
    fishWorld.ecology.channel = Divergence(kind: .fish)
    fishWorld.ecology.channel?.branch = fishBranch
    var taggedFish = 0
    for i in fishWorld.ecology.animals.indices where fishWorld.ecology.animals[i].species == .fish {
        fishWorld.ecology.animals[i].branch = 58001
        taggedFish += 1
        if taggedFish >= 4 { break }
    }
    Study.require(taggedFish > 0, "fresh world must contain fish")
    if case .notButterfly(let sp) = LineageComparison.evaluate(in: fishWorld, branchID: 58001) {
        Study.require(sp == .fish)
    } else {
        Study.fail("fish lineage must return .notButterfly")
    }
    let fishTarget = LineageCatalog.observableAnimal(in: fishWorld, branchID: 58001, species: .fish)
    Study.require(fishTarget != nil && fishTarget?.species == .fish && fishTarget?.branch == 58001)

    // Secondary butterfly lineage (`meadow` with ancestor = 58000) pairs parent 58000 vs child 58002
    var meadowWorld = past17.world
    let meadowBranch = Branch(
        id: 58002, name: "南野のヒメチョウ", born: 48000, generation: 6,
        differences: V(-0.18, 0.16, 0.12), acceptance: 0.31, population: 3,
        ancestor: 58000, kind: .butterfly, area: "西岸南側"
    )
    meadowWorld.ecology.meadow = Divergence(kind: .butterfly, parent: 58000)
    meadowWorld.ecology.meadow?.branch = meadowBranch
    var moved = 0
    for i in meadowWorld.ecology.animals.indices where meadowWorld.ecology.animals[i].species == .butterfly && meadowWorld.ecology.animals[i].branch == 58000 && meadowWorld.ecology.animals[i].size(meadowWorld.wildTime) > 0.99 {
        meadowWorld.ecology.animals[i].branch = 58002
        moved += 1
        if moved >= 3 { break }
    }
    if case .ready(_, let parentRep, let childRep, _, _, _, _) = LineageComparison.evaluate(in: meadowWorld, branchID: 58002) {
        Study.require(parentRep.branch == 58000 && childRep.branch == 58002)
    } else {
        Study.fail("secondary meadow lineage must pair ancestor 58000 with child 58002")
    }

    // -------------------------------------------------------------------------
    // 4. Multi-speed SeasonTimeline mapping & 200-item history eviction recovery
    // -------------------------------------------------------------------------
    let start = Date(timeIntervalSince1970: 1_797_224_400)
    let zone = TimeZone(secondsFromGMT: 9 * 3600)!
    let south = Region.japan(false)
    var natSetting = Setting()
    natSetting.coastline = south.waterFraction > 0.025 && south.waterFraction < 0.998
    natSetting.terrain = 1
    natSetting.latitude = south.lat
    natSetting.climate = south.climate
    natSetting.altitude = Float(south.heights.reduce(0) { $0 + max($1, 0) }) / Float(south.heights.count)
    var multiSpeed = Archive.natural(seed: 43, setting: natSetting, region: south, at: start, zone: zone)
    for pair in [(1, 31), (12, 129), (30, 178), (900, 143)] {
        multiSpeed.setInterval(pair.0)
        for _ in 0..<pair.1 { multiSpeed.forward() }
    }
    multiSpeed.setInterval(Season.pulse)
    for _ in 0..<40 { multiSpeed.forward() }
    let testBornPulse = multiSpeed.world.wildTime - 10
    let tl = Study.value(SeasonTimeline(multiSpeed.world, multiSpeed.commands))
    let expectedFrame = tl.frame(at: testBornPulse * Season.pulse)
    Study.require(expectedFrame != testBornPulse, "multi-speed world frame must differ from raw wildTime pulse")
    let syntheticNatBranch = Branch(
        id: 10000 + testBornPulse, name: "川西のヒメチョウ", born: testBornPulse, generation: 5,
        differences: V(0.18, 0.15, 0.12), acceptance: 0.32, population: 6,
        ancestor: nil, kind: .butterfly, area: "西岸"
    )
    Study.require(LineageCatalog.divergenceTick(for: syntheticNatBranch, in: multiSpeed) == expectedFrame)
    Study.require(multiSpeed.past(expectedFrame).world.wildTime == testBornPulse)

    // 200-item eviction: evict category-7 news completely, divergence tick must STILL resolve exactly!
    var evictedArchive = seed17
    for i in 0..<205 { evictedArchive.record(0, "押し出し記録 \(i)") }
    Study.require(evictedArchive.history.count == 200 && !evictedArchive.history.contains(where: { $0.category == 7 }))
    let evictedSummary = Study.value(LineageCatalog.summary(
        for: 58000,
        in: evictedArchive,
        displayedWorld: evictedArchive.world,
        horizonTick: evictedArchive.world.tick,
        isReplay: false
    ))
    Study.require(evictedSummary.newsEvicted)
    Study.require(evictedSummary.divergenceTick == 48000 && evictedSummary.availability.isReplayable)
    try Test.same(evictedArchive.past(48000).world, past17.world)

    // -------------------------------------------------------------------------
    // 5. Migration boundary rejection (pre-migration vs post-migration)
    // -------------------------------------------------------------------------
    var migSource = seed17
    migSource.dynamics = 2
    let migURL = tempDir.appendingPathComponent("lineage_mig.plist")
    try PropertyListEncoder().encode(migSource).write(to: migURL, options: .atomic)
    let migrated = try Store(url: migURL).load()
    let migTick = Study.value(migrated.migration?.world.tick)
    Study.require(migTick == seed17.world.tick && migTick > 48000)
    let migAvail = LineageCatalog.availability(for: branch17, in: migrated, horizonTick: migrated.world.tick)
    if case .beforeMigration(let tick, let boundary, _) = migAvail {
        Study.require(tick == 48000 && boundary == migTick && !migAvail.isReplayable)
    } else {
        Study.fail("pre-migration divergence must be rejected as .beforeMigration")
    }

    // -------------------------------------------------------------------------
    // 6. Future-leak guard during T replay horizon
    // -------------------------------------------------------------------------
    let beforeHorizonBranches = LineageCatalog.visibleBranches(
        in: seed17,
        displayedWorld: preSplitWorld,
        horizonTick: 47999,
        isReplay: true
    )
    Study.require(beforeHorizonBranches.isEmpty, "future branch must not leak before its split during T replay")
    let futureAvail = LineageCatalog.availability(for: branch17, in: seed17, horizonTick: 47999)
    Study.require(futureAvail == .beyondHorizon(tick: 48000) && !futureAvail.isReplayable)

    // -------------------------------------------------------------------------
    // 7. Unambiguous vs ambiguous J -> Y speciation matching (never guess!)
    // -------------------------------------------------------------------------
    let cat7News17 = Study.value(seed17.history.first(where: { $0.category == 7 }))
    // Unambiguous even after branch was renamed ("川西のヒメチョウ" in news, "水辺のチョウ" in branch)
    let resolved17 = LineageCatalog.uniqueBranch(for: cat7News17, in: seed17, horizonTick: seed17.world.tick)
    Study.require(resolved17?.id == 58000)
    // Must not match when horizon is before tick 48000
    Study.require(LineageCatalog.uniqueBranch(for: cat7News17, in: seed17, horizonTick: 47999, displayedWorld: preSplitWorld, isReplay: true) == nil)

    // Ambiguous duplicate same-title & same-tick news -> MUST return nil!
    var ambigArchive = seed17
    ambigArchive.history.append(News(number: 999, tick: cat7News17.tick, category: 7, title: cat7News17.title, day: cat7News17.day))
    Study.require(LineageCatalog.uniqueBranch(for: cat7News17, in: ambigArchive, horizonTick: ambigArchive.world.tick) == nil, "duplicate same-title/same-tick news must NOT guess")

    // Distinct regions on the same tick (butterfly 西岸 + fish 下流) -> unambiguous by immutable region!
    var dualSpeciesArchive = seed17
    dualSpeciesArchive.world.ecology.channel = Divergence(kind: .fish)
    dualSpeciesArchive.world.ecology.channel?.branch = fishBranch
    let fishNews = News(number: 998, tick: 48000, category: 7, title: "架空種「下瀬のアオウオ」が下流で分岐", day: nil)
    dualSpeciesArchive.history.append(fishNews)
    Study.require(LineageCatalog.uniqueBranch(for: cat7News17, in: dualSpeciesArchive, horizonTick: dualSpeciesArchive.world.tick)?.id == 58000)
    Study.require(LineageCatalog.uniqueBranch(for: fishNews, in: dualSpeciesArchive, horizonTick: dualSpeciesArchive.world.tick)?.id == 58001)

    // Two branches sharing BOTH same tick AND same region -> ambiguous, MUST return nil!
    var sameRegionAmbig = seed17
    var dupBranch = branch17
    dupBranch.id = 58099
    sameRegionAmbig.world.ecology.meadow = Divergence(kind: .butterfly, parent: nil)
    sameRegionAmbig.world.ecology.meadow?.branch = dupBranch
    Study.require(LineageCatalog.uniqueBranch(for: cat7News17, in: sameRegionAmbig, horizonTick: sameRegionAmbig.world.tick) == nil, "same-tick same-region branches must NOT guess")

    // -------------------------------------------------------------------------
    // 8. Optional audit fixtures verification (classic-1-extinct, classic-1-split, south-43-split, split)
    // -------------------------------------------------------------------------
    if let auditDir {
        let branchesDir = auditDir.appendingPathComponent("branches", isDirectory: true)
        let dataDir = auditDir.appendingPathComponent("data", isDirectory: true)

        func loadCopy(_ url: URL) throws -> (Archive, Data, URL) {
            let dst = tempDir.appendingPathComponent(UUID().uuidString + "-" + url.lastPathComponent)
            try FileManager.default.copyItem(at: url, to: dst)
            let before = try Data(contentsOf: dst)
            let archive = try Store(url: dst).load()
            return (archive, before, dst)
        }

        let extURL = branchesDir.appendingPathComponent("classic-1-extinct.plist")
        if FileManager.default.fileExists(atPath: extURL.path) {
            let (ext, before, dst) = try loadCopy(extURL)
            let b = Study.value(ext.world.ecology.divergence?.branch)
            Study.require(b.id == 58000 && b.born == 48000 && b.extinct == 73200 && ext.world.tick == 73200)
            Study.require(LineageCatalog.divergenceTick(for: b, in: ext) == 48000)
            Study.require(!LineageComparison.evaluate(in: ext.world, branchID: 58000).isReady)
            let p = ext.past(48000).world
            guard case .ready(_, _, _, let aN, let dN, _, _) = LineageComparison.evaluate(in: p, branchID: 58000) else {
                Study.fail("classic-1-extinct must be ready at tick 48000")
            }
            Study.require(aN == 13 && dN == 13)
            let afterExt = try Data(contentsOf: dst)
            Study.require(afterExt == before)
            print("audit classic-1-extinct OK adults=\(aN)/\(dN)")
        }

        let split1URL = branchesDir.appendingPathComponent("classic-1-split.plist")
        if FileManager.default.fileExists(atPath: split1URL.path) {
            let (sp1, before, dst) = try loadCopy(split1URL)
            let liveEval = LineageComparison.evaluate(in: sp1.world, branchID: 58000)
            Study.require(liveEval.isReady)
            let p = sp1.past(48000).world
            guard case .ready(_, _, _, let aN, let dN, _, _) = LineageComparison.evaluate(in: p, branchID: 58000) else {
                Study.fail("classic-1-split must be ready at tick 48000")
            }
            Study.require(aN == 13 && dN == 13)
            let afterSp1 = try Data(contentsOf: dst)
            Study.require(afterSp1 == before)
            print("audit classic-1-split OK adults=\(aN)/\(dN)")
        }

        let south43URL = branchesDir.appendingPathComponent("south-43-split.plist")
        if FileManager.default.fileExists(atPath: south43URL.path) {
            let (s43, before, dst) = try loadCopy(south43URL)
            let b = Study.value(s43.world.ecology.divergence?.branch)
            Study.require(b.born == 88800)
            Study.require(LineageCatalog.divergenceTick(for: b, in: s43) == 89269)
            let p = s43.past(89269).world
            Study.require(p.wildTime == 88800)
            guard case .ready(_, _, _, let aN, let dN, _, _) = LineageComparison.evaluate(in: p, branchID: b.id) else {
                Study.fail("south-43-split must be ready at frame 89269")
            }
            Study.require(aN == 9 && dN == 11)
            // Evict history completely and verify frame 89269 still resolves identically!
            var s43Evicted = s43
            for i in 0..<205 { s43Evicted.record(0, "押し出し \(i)") }
            Study.require(!s43Evicted.history.contains(where: { $0.category == 7 }))
            Study.require(LineageCatalog.divergenceTick(for: b, in: s43Evicted) == 89269)
            let afterS43 = try Data(contentsOf: dst)
            Study.require(afterS43 == before)
            print("audit south-43-split OK frame=89269 adults=\(aN)/\(dN)")
        }

        let split17URL = dataDir.appendingPathComponent("split.plist")
        if FileManager.default.fileExists(atPath: split17URL.path) {
            let (sp17, before, dst) = try loadCopy(split17URL)
            let b = Study.value(sp17.world.ecology.divergence?.branch)
            Study.require(b.id == 58000 && b.born == 48000 && b.name == "水辺のチョウ")
            let p = sp17.past(48000).world
            guard case .ready(_, _, _, let aN, let dN, _, _) = LineageComparison.evaluate(in: p, branchID: 58000) else {
                Study.fail("split.plist must be ready at tick 48000")
            }
            Study.require(aN == 10 && dN == 12)
            let n7 = Study.value(sp17.history.first(where: { $0.category == 7 }))
            Study.require(LineageCatalog.uniqueBranch(for: n7, in: sp17, horizonTick: sp17.world.tick)?.id == 58000)
            let afterSp17 = try Data(contentsOf: dst)
            Study.require(afterSp17 == before)
            print("audit split.plist OK adults=\(aN)/\(dN)")
        }
    }

    print("lineage tests OK")
}
