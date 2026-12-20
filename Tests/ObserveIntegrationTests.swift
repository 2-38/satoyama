import Foundation
import simd

/// Permanent pure-Swift cross-feature integration regression suite covering:
/// 1. v13 migration ordering (14 -> 15 -> 16 -> 17 -> 18 -> 19 -> 20), setting templates, kind=12->17, kind=13, classic isolation
/// 2. v10 sparrow nesting partial-corruption rejection (non-destructive on Store.load / Store.save)
/// 3. Strict eave-nest viewpoint occlusion allow-list vs normal strict bounds/obstruction & nest removal fallback
func observeIntegrationTests() throws {
    let tempDir = FileManager.default.temporaryDirectory
        .appendingPathComponent("satoyama-observe-integrate-" + UUID().uuidString, isDirectory: true)
    defer { try? FileManager.default.removeItem(at: tempDir) }
    try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)

    let zone = TimeZone(secondsFromGMT: 9 * 3600)!
    let spring = Date(timeIntervalSince1970: 1_806_883_200) // 2027-04-05 09:00 JST
    let hiroshima = Region.japan(false)
    var hSetting = Setting()
    hSetting.coastline = true
    hSetting.latitude = hiroshima.lat
    hSetting.climate = hiroshima.climate
    hSetting.terrain = 1

    // -------------------------------------------------------------------------
    // 1. Setting templates, tick-0 ordering (14,15,16,17,18,19,20), kind=12->17, kind=13, classic isolation
    // -------------------------------------------------------------------------
    var v10Template = hSetting
    v10Template.sparrowVersion = 2
    v10Template.streetVersion = 2
    var legacyTemplate = hSetting
    legacyTemplate.sparrowVersion = nil
    legacyTemplate.streetVersion = nil

    for (label, template) in [("default", hSetting), ("v10Template", v10Template), ("legacyTemplate", legacyTemplate)] {
        var fresh = Archive.natural(seed: 81, setting: template, region: hiroshima, at: spring, zone: zone)
        Study.require(fresh.dynamics == 13 && fresh.validClock, "\(label): expected valid v13")
        Study.require(fresh.commands.filter { $0.tick == 0 }.map(\.kind) == [14, 15, 16, 17, 18, 19, 20], "\(label): expected 14,15,16,17,18,19,20 at tick 0")
        Study.require(fresh.world.setting.sparrowVersion == 2 && fresh.world.ecology.nesting != nil)
        Study.require(fresh.world.season?.waterworks == 1 && fresh.world.waterLedger != nil)
        // Advance with mixed time-speed (kind=13) and verify snapshotless tick-0 replay.
        fresh.advanceCalendar(3 * Season.day)
        fresh.setInterval(12)
        for _ in 0..<20 { fresh.forward() }
        fresh.setInterval(1)
        for _ in 0..<20 { fresh.forward() }
        let expected = fresh.world
        fresh.snapshots = []
        try Test.same(fresh.past(expected.tick).world, expected)
    }

    // Tick-0 kind=12 -> kind=17 sequence on classic archive replays from tick 0 without snapshots.
    var classicZeroSetting = Setting()
    classicZeroSetting.sparrowVersion = nil
    var classicZero = Archive(seed: 17, setting: classicZeroSetting)
    classicZero.upgradeSparrows()
    classicZero.startSparrowNesting()
    Study.require(classicZero.commands.filter { $0.tick == 0 }.map(\.kind) == [12, 17])
    for _ in 0..<120 { classicZero.forward() }
    let classicExpected = classicZero.world
    classicZero.snapshots = []
    try Test.same(classicZero.past(classicExpected.tick).world, classicExpected)

    // Classic archive without season is NEVER treated as natural on live progression.
    var pureClassic = Archive(seed: 17)
    Study.require(pureClassic.world.season == nil && (pureClassic.dynamics ?? 1) <= 4)
    for _ in 0..<60 { pureClassic.forward() }
    Study.require(pureClassic.world.season == nil)
    Study.require(pureClassic.commands.filter { (14...20).contains($0.kind) }.isEmpty)
    Study.require(pureClassic.world.ecology.nesting == nil && pureClassic.world.waterLedger == nil)
    Study.require(pureClassic.validClock)

    // -------------------------------------------------------------------------
    // 2. v10 Sparrow Partial-Corruption Rejection (non-destructive)
    // -------------------------------------------------------------------------
    var healthy = Archive.natural(seed: 81, setting: hSetting, region: hiroshima, at: spring, zone: zone)
    healthy.advanceCalendar(45 * Season.day)
    let healthyURL = tempDir.appendingPathComponent("v13_sparrow_healthy.plist")
    let healthyStore = Store(url: healthyURL)
    try healthyStore.save(&healthy)
    let healthyDiskBytes = try Data(contentsOf: healthyURL)
    let healthyLoaded = try healthyStore.load()
    Study.require(healthyLoaded.dynamics == 13 && healthyLoaded.validClock)

    let sparrowCorruptions: [(String, (inout Archive) -> Void)] = [
        ("missing_kind17", { $0.commands.removeAll { $0.kind == 17 } }),
        ("duplicate_kind17", { $0.commands.append(Event(tick: $0.world.tick, kind: 17, p: .zero)) }),
        ("future_kind17", {
            if let i = $0.commands.firstIndex(where: { $0.kind == 17 }) {
                $0.commands[i] = Event(tick: $0.world.tick + 10, kind: 17, p: .zero)
            }
        }),
        ("missing_nesting", { $0.world.ecology.nesting = nil }),
        ("bad_sparrow_version", { $0.world.setting.sparrowVersion = 1 }),
        ("bad_nest_lot", {
            let cur = $0.world.ecology.nesting?.serial ?? 0
            $0.world.ecology.nesting?.serial = max(cur, 999)
            $0.world.ecology.nesting?.nests.append(
                SparrowNest(id: 999, lot: 99, mother: 1, father: 2, stage: .building, progress: 0.5,
                            eggs: 0, chicks: [], fledgedChicks: [], fledgedTotal: 0,
                            startedAt: 0, stageAt: 0)
            )
        }),
        ("nan_nest_progress", {
            let cur = $0.world.ecology.nesting?.serial ?? 0
            $0.world.ecology.nesting?.serial = max(cur, 998)
            $0.world.ecology.nesting?.nests.append(
                SparrowNest(id: 998, lot: 35, mother: 1, father: 2, stage: .building, progress: .nan,
                            eggs: 0, chicks: [], fledgedChicks: [], fledgedTotal: 0,
                            startedAt: 0, stageAt: 0)
            )
        }),
        ("negative_mother_timer", {
            let cur = $0.world.ecology.nesting?.serial ?? 0
            $0.world.ecology.nesting?.serial = max(cur, 997)
            $0.world.ecology.nesting?.nests.append(
                SparrowNest(id: 997, lot: 35, mother: 1, father: 2, stage: .building, progress: 0.4,
                            eggs: 0, chicks: [], fledgedChicks: [], fledgedTotal: nil,
                            startedAt: 0, stageAt: 0, motherTimer: -5)
            )
        }),
        ("duplicate_nest_id", {
            let cur = $0.world.ecology.nesting?.serial ?? 0
            $0.world.ecology.nesting?.serial = max(cur, 996)
            $0.world.ecology.nesting?.nests = [
                SparrowNest(id: 996, lot: 0, mother: 1, father: 2, stage: .building, progress: 0.4, startedAt: 0, stageAt: 0),
                SparrowNest(id: 996, lot: 1, mother: 3, father: 4, stage: .building, progress: 0.4, startedAt: 0, stageAt: 0)
            ]
        }),
        ("duplicate_nest_lot", {
            let cur = $0.world.ecology.nesting?.serial ?? 0
            $0.world.ecology.nesting?.serial = max(cur, 995)
            $0.world.ecology.nesting?.nests = [
                SparrowNest(id: 994, lot: 0, mother: 1, father: 2, stage: .building, progress: 0.4, startedAt: 0, stageAt: 0),
                SparrowNest(id: 995, lot: 0, mother: 3, father: 4, stage: .building, progress: 0.4, startedAt: 0, stageAt: 0)
            ]
        }),
        ("same_mother_father", {
            let cur = $0.world.ecology.nesting?.serial ?? 0
            $0.world.ecology.nesting?.serial = max(cur, 993)
            $0.world.ecology.nesting?.nests = [
                SparrowNest(id: 993, lot: 0, mother: 7, father: 7, stage: .building, progress: 0.4, startedAt: 0, stageAt: 0)
            ]
        }),
        ("nest_id_exceeds_serial", {
            $0.world.ecology.nesting?.serial = 1
            $0.world.ecology.nesting?.nests = [
                SparrowNest(id: 5, lot: 0, mother: 1, father: 2, stage: .building, progress: 0.4, startedAt: 0, stageAt: 0)
            ]
        }),
        ("negative_serial", {
            $0.world.ecology.nesting?.serial = -1
        }),
        ("nan_mother_target", {
            let cur = $0.world.ecology.nesting?.serial ?? 0
            $0.world.ecology.nesting?.serial = max(cur, 992)
            $0.world.ecology.nesting?.nests = [
                SparrowNest(id: 992, lot: 0, mother: 1, father: 2, stage: .building, progress: 0.4,
                            startedAt: 0, stageAt: 0, motherTarget: P(.nan, 0))
            ]
        }),
        ("inf_father_target", {
            let cur = $0.world.ecology.nesting?.serial ?? 0
            $0.world.ecology.nesting?.serial = max(cur, 991)
            $0.world.ecology.nesting?.nests = [
                SparrowNest(id: 991, lot: 0, mother: 1, father: 2, stage: .building, progress: 0.4,
                            startedAt: 0, stageAt: 0, fatherTarget: P(0, .infinity))
            ]
        }),
        ("stage_before_started", {
            let cur = $0.world.ecology.nesting?.serial ?? 0
            $0.world.ecology.nesting?.serial = max(cur, 990)
            $0.world.ecology.nesting?.nests = [
                SparrowNest(id: 990, lot: 0, mother: 1, father: 2, stage: .incubating, progress: 1.0,
                            startedAt: 100, stageAt: 50)
            ]
        }),
        ("reversed_17_before_16", {
            if let i16 = $0.commands.firstIndex(where: { $0.kind == 16 }),
               let i17 = $0.commands.firstIndex(where: { $0.kind == 17 }) {
                $0.commands.swapAt(i16, i17)
            }
        }),
        ("mismatched_16_17_tick", {
            if let i17 = $0.commands.firstIndex(where: { $0.kind == 17 }) {
                $0.commands[i17] = Event(tick: $0.commands[i17].tick + 1, kind: 17, p: .zero)
            }
        }),
        ("orphan_nest_role", {
            if let idx = $0.world.ecology.animals.firstIndex(where: { $0.species == .sparrow }) {
                $0.world.ecology.animals[idx].nestID = nil
                $0.world.ecology.animals[idx].nestRole = SparrowNestRole.feedChick.rawValue
            }
        }),
        ("invalid_nest_role", {
            if let idx = $0.world.ecology.animals.firstIndex(where: { $0.species == .sparrow }) {
                $0.world.ecology.animals[idx].nestID = 1
                $0.world.ecology.animals[idx].nestRole = 99
            }
        })
    ]

    // Verify legitimate transient emergency fledging (nestID == nil, nestRole == .fledging)
    // on building collapse IS accepted and saveable!
    var emergencyFledge = healthyLoaded
    if let idx = emergencyFledge.world.ecology.animals.firstIndex(where: { $0.species == .sparrow }) {
        emergencyFledge.world.ecology.animals[idx].nestID = nil
        emergencyFledge.world.ecology.animals[idx].nestRole = SparrowNestRole.fledging.rawValue
    }
    Study.require(emergencyFledge.validClock, "emergency fledging (nestID==nil, nestRole==.fledging) must remain saveable")

    // Verify real Store.openWorld migration path on natural v9:
    // (a) opening at the exact saved wall timestamp (0 absence) keeps v9 untouched & creates no Versions backup;
    // (b) opening with positive elapsed absence advances via reopen -> v13 (16->17->18->19->20), and first save backs up exact original v9 bytes in Versions/.
    var v9OpenSetting = hSetting
    v9OpenSetting.origin = CivilOrigin(spring, zone)
    v9OpenSetting.sparrowVersion = 1
    var v9Saved = Archive(seed: 81, setting: v9OpenSetting, region: hiroshima)
    v9Saved.lastWall = CivilOrigin.instant(spring)
    v9Saved.startHouseholds()
    v9Saved.startHydrology()
    let v9Dir = tempDir.appendingPathComponent("openworld_v9", isDirectory: true)
    try FileManager.default.createDirectory(at: v9Dir, withIntermediateDirectories: true)
    let v9URL = v9Dir.appendingPathComponent("world_v9.plist")
    let v9Store = Store(url: v9URL)
    try v9Store.save(&v9Saved)
    let v9OrigBytes = try Data(contentsOf: v9URL)
    let v9BackupURL = v9Store.earlierWorld(v9Saved)

    // (a) Zero absence elapsed -> stays v9, no Versions backup
    let zeroOpen = try v9Store.openWorld(seed: 81, offerNature: false, at: spring)
    Study.require(zeroOpen.elapsed == 0 && zeroOpen.archive.dynamics == 9 && zeroOpen.archive.world.season?.waterworks == nil && zeroOpen.archive.world.ecology.nesting == nil)
    Study.require(!FileManager.default.fileExists(atPath: v9BackupURL.path))
    let v9AfterZero = try Data(contentsOf: v9URL)
    Study.require(v9AfterZero == v9OrigBytes)

    // (b) Positive absence elapsed (1 hour) -> reopen transitions to v13 (16 -> 17 -> 18 -> 19 -> 20), first save writes exact original bytes to Versions/
    var awayOpen = try v9Store.openWorld(seed: 81, offerNature: false, at: spring.addingTimeInterval(3600))
    Study.require(awayOpen.elapsed == Season.hour && awayOpen.archive.dynamics == 13 && awayOpen.archive.validClock)
    Study.require(awayOpen.archive.commands.filter { (16...20).contains($0.kind) }.map(\.kind) == [16, 17, 18, 19, 20])
    Study.require(!FileManager.default.fileExists(atPath: v9BackupURL.path), "Versions backup happens on first save, not before")
    try v9Store.save(&awayOpen.archive)
    Study.require(FileManager.default.fileExists(atPath: v9BackupURL.path), "first save after v9->v13 openWorld must preserve original bytes in Versions/")
    let backupBytes = try Data(contentsOf: v9BackupURL)
    Study.require(backupBytes == v9OrigBytes, "Versions backup bytes must match original v9 plist byte-for-byte")

    // Verify pre-v10 natural world contaminated with kind=17 or nesting is rejected!
    var v9ContamSetting = hSetting
    v9ContamSetting.origin = CivilOrigin(spring, zone)
    var v9Contam = Archive(seed: 81, setting: v9ContamSetting, region: hiroshima)
    v9Contam.lastWall = CivilOrigin.instant(spring)
    v9Contam.startHouseholds()
    v9Contam.startHydrology()
    Study.require(v9Contam.dynamics == 9 && v9Contam.validClock)
    v9Contam.startSparrowNesting()
    Study.require(v9Contam.dynamics == 9 && !v9Contam.validClock, "pre-v10 natural with kind=17/nesting must be rejected")

    for (label, corrupt) in sparrowCorruptions {
        var broken = healthyLoaded
        corrupt(&broken)
        Study.require(!broken.validClock, "expected validClock == false for \(label)")

        let brokenURL = tempDir.appendingPathComponent("corrupt_\(label).plist")
        try PropertyListEncoder().encode(broken).write(to: brokenURL, options: .atomic)
        do {
            _ = try Store(url: brokenURL).load()
            Study.fail("Store.load accepted corrupted v10 sparrow archive: \(label)")
        } catch StoreError.version {
            // Expected non-destructive rejection.
        }
        var saveAttempt = broken
        do {
            try healthyStore.save(&saveAttempt)
            Study.fail("Store.save overwrote healthy archive with corrupted v10 sparrow state: \(label)")
        } catch StoreError.version {
            // Expected non-destructive rejection.
        }
        let afterHealthyBytes = try Data(contentsOf: healthyURL)
        Study.require(afterHealthyBytes == healthyDiskBytes, "healthy disk bytes modified on \(label)")
    }

    // -------------------------------------------------------------------------
    // 3. Strict Eave-Nest Viewpoint Occlusion Exemption & Fallback
    // -------------------------------------------------------------------------
    var nestArchive = Archive.natural(seed: 81, setting: hSetting, region: hiroshima, at: spring, zone: zone)
    var foundNest: SparrowNest?
    var foundSite: SparrowEaveSite?
    for _ in 0..<80 {
        nestArchive.advanceCalendar(Season.day, reset: false)
        if let nests = nestArchive.world.ecology.nesting?.nests,
           let n = nests.first(where: { $0.stage == .brooding && $0.progress > 0.5 }),
           let site = SparrowEaveSite.locate(in: nestArchive.world, lot: n.lot) {
            foundNest = n
            foundSite = site
            break
        }
    }
    nestArchive.setInterval(1)
    let activeNest = Study.value(foundNest, "expected active brooding nest in Hiroshima spring v13")
    let eaveSite = Study.value(foundSite, "expected valid eave site for active nest")
    let wNest = nestArchive.world

    let mid = (eaveSite.nestWorld + eaveSite.perchWorld) * 0.5 + up * 0.056
    let primaryYaw = eaveSite.outwardYaw + 1.15
    let oppositeYaw = eaveSite.outwardYaw - 1.15

    // Both real SparrowNesting.eaveCamera oblique sides (+1.15 rad and Tab -1.15 rad)
    // across real radii (0.32, 0.34, 0.39) and pitch 0.04 must pass both main tour (0.24) and Saver (0.45)!
    for yaw in [primaryYaw, oppositeYaw] {
        for r: Float in [0.32, 0.34, 0.39] {
            let pose = TourPose(center: mid, yaw: yaw, pitch: 0.04, radius: r)
            Study.require(ViewpointOcclusion.eaveNestLot(for: pose, in: wNest) == activeNest.lot,
                          "expected eaveNestLot match for yaw=\(yaw) radius=\(r)")
            Study.require(ViewpointOcclusion.isClear(pose, in: wNest, minRadius: 0.45),
                          "active eave nest viewpoint must pass Saver minRadius=0.45 at r=\(r)")
            Study.require(ViewpointOcclusion.isClear(pose, in: wNest, minRadius: 0.24),
                          "active eave nest viewpoint must pass main tour minRadius=0.24 at r=\(r)")
        }
    }

    let validEavePose = TourPose(center: mid, yaw: primaryYaw, pitch: 0.04, radius: 0.34)
    // Transitioning between an open bridge view and the under-eave nest MUST dissolve (never fly through walls/eaves).
    let bridgePose = TourPose(center: V(0, 1.2, -0.8), yaw: 0, pitch: 0.36, radius: 8.8)
    Study.require(ViewpointOcclusion.evaluateTourTransition(from: bridgePose, to: validEavePose, in: wNest) == .dissolve)
    Study.require(ViewpointOcclusion.evaluateTourTransition(from: validEavePose, to: bridgePose, in: wNest) == .dissolve)

    // Non-oblique directions (straight-on front, shallow oblique, wall-grazing on either side, behind wall),
    // bad pitch (through roof), and out-of-envelope radii MUST all be rejected!
    for badYaw in [
        eaveSite.outwardYaw,
        eaveSite.outwardYaw + 0.50,
        eaveSite.outwardYaw - 0.50,
        eaveSite.outwardYaw + 0.84,
        eaveSite.outwardYaw - 0.84,
        eaveSite.outwardYaw + 1.42,
        eaveSite.outwardYaw - 1.42,
        eaveSite.outwardYaw + .pi
    ] {
        let badPose = TourPose(center: mid, yaw: badYaw, pitch: 0.04, radius: 0.34)
        Study.require(ViewpointOcclusion.eaveNestLot(for: badPose, in: wNest) == nil,
                      "non-eaveCamera direction yaw=\(badYaw) must be rejected")
        Study.require(!ViewpointOcclusion.isClear(badPose, in: wNest, minRadius: 0.45),
                      "non-eaveCamera direction yaw=\(badYaw) must not pass Saver minRadius=0.45")
    }

    Study.require(ViewpointOcclusion.eaveNestLot(for: TourPose(center: mid, yaw: primaryYaw, pitch: 0.22, radius: 0.34), in: wNest) == nil)
    Study.require(!ViewpointOcclusion.isClear(TourPose(center: mid, yaw: primaryYaw, pitch: 0.22, radius: 0.34), in: wNest, minRadius: 0.45))

    Study.require(ViewpointOcclusion.eaveNestLot(for: TourPose(center: mid, yaw: primaryYaw, pitch: 0.04, radius: 0.18), in: wNest) == nil)
    Study.require(!ViewpointOcclusion.isClear(TourPose(center: mid, yaw: primaryYaw, pitch: 0.04, radius: 0.18), in: wNest, minRadius: 0.45))

    Study.require(ViewpointOcclusion.eaveNestLot(for: TourPose(center: mid, yaw: primaryYaw, pitch: 0.04, radius: 0.56), in: wNest) == nil)

    // Normal ultra-close viewpoint NOT at an active nest MUST still be rejected by Saver minRadius=0.45.
    let nonNestClose = TourPose(center: V(0, 1.5, 0), yaw: 0.4, pitch: 0.2, radius: 0.36)
    Study.require(ViewpointOcclusion.eaveNestLot(for: nonNestClose, in: wNest) == nil)
    Study.require(!ViewpointOcclusion.isClear(nonNestClose, in: wNest, minRadius: 0.45))

    // Once the nest is gone OR the house is damaged/rebuilt/demolished, normal strict checks MUST resume immediately.
    var noNestWorld = wNest
    noNestWorld.ecology.nesting?.nests.removeAll()
    Study.require(ViewpointOcclusion.eaveNestLot(for: validEavePose, in: noNestWorld) == nil)
    Study.require(!ViewpointOcclusion.isClear(validEavePose, in: noNestWorld, minRadius: 0.45))
    Study.require(!ViewpointOcclusion.isClear(validEavePose, in: noNestWorld, minRadius: 0.24))

    var damagedHouseWorld = wNest
    damagedHouseWorld.lots[activeNest.lot].damage = 120
    Study.require(ViewpointOcclusion.eaveNestLot(for: validEavePose, in: damagedHouseWorld) == nil)
    Study.require(!ViewpointOcclusion.isClear(validEavePose, in: damagedHouseWorld, minRadius: 0.45))

    var flatRebuiltWorld = wNest
    flatRebuiltWorld.lots[activeNest.lot].use = .flat
    Study.require(ViewpointOcclusion.eaveNestLot(for: validEavePose, in: flatRebuiltWorld) == nil)
    Study.require(!ViewpointOcclusion.isClear(validEavePose, in: flatRebuiltWorld, minRadius: 0.45))

    print("observe integration unit tests OK (v13 templates/14-19, sparrow corruption x\(sparrowCorruptions.count), eave occlusion + fallback)")
}
