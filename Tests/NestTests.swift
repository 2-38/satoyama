import Foundation
import simd

/// Permanent regression suite for eave-nesting sparrows (sparrowVersion == 2, Event kind == 17).
/// Exercises the real simulation, kinship stock, weather, disasters, parent loss, pulse boundaries,
/// save/reload/rewind determinism, and legacy v9/old-archive compatibility.
func sparrowNestTrials(auditDir: URL? = nil) throws {
    let zone = TimeZone(secondsFromGMT: 9 * 3600)!
    // Spring start (2026-04-05 09:00 JST) so breeding season begins immediately once the first house finishes.
    let spring = Date(timeIntervalSince1970: 1_775_347_200)
    // Winter start (2026-12-14 09:00 JST, same epoch as Year.swift) to verify seasonal transition into spring.
    let winter = Date(timeIntervalSince1970: 1_797_224_400)

    // 1. Natural progression across Hiroshima Bay and Hakodate Bay (multiple seeds).
    for (north, seed, startDate) in [
        (false, UInt64(81), spring),
        (true,  UInt64(81), spring),
        (false, UInt64(13), spring),
        (true,  UInt64(37), winter)
    ] {
        let region = Region.japan(north)
        var setting = Setting()
        setting.coastline = true
        setting.latitude = region.lat
        setting.climate = region.climate
        setting.terrain = north ? 2 : 1
        var a = Archive.natural(seed: seed, setting: setting, region: region, at: startDate, zone: zone)
        Study.require(a.dynamics == 13 && a.world.setting.sparrowVersion == 2 && a.world.ecology.nesting != nil)
        Study.require(a.commands.filter { $0.tick == 0 }.map(\.kind) == [14, 15, 16, 17, 18, 19, 20])

        // While still wilderness (no house built yet), ZERO eave nests may exist.
        a.advanceCalendar(3 * Season.day)
        Study.require(a.world.lots.allSatisfy { $0.use == .vacant })
        Study.require(a.world.ecology.nesting?.nests.isEmpty == true)

        var sawBuilding = false
        var sawIncubating = false
        var sawBrooding = false
        var sawFledged = false
        var trackedNestID: Int?
        var trackedMother = 0
        var trackedFather = 0
        var trackedChicks = [Int]()
        var broodingTick = 0

        // Advance day-by-day up to 210 days to observe full natural lifecycle.
        for _ in 0..<210 {
            a.advanceCalendar(Season.day, reset: false)
            if let nests = a.world.ecology.nesting?.nests {
                for nest in nests {
                    // Every active nest must sit on a real intact house/shop with valid eave clearance.
                    let site = Study.value(SparrowEaveSite.locate(in: a.world, lot: nest.lot), "floating nest on lot \(nest.lot)")
                    Study.require(site.roofClearance >= 0.14 && site.beamHalfWidth >= 0.04)
                    if trackedNestID == nil {
                        trackedNestID = nest.id
                        trackedMother = nest.mother
                        trackedFather = nest.father
                    }
                    if nest.id == trackedNestID {
                        switch nest.stage {
                        case .building:
                            sawBuilding = true
                        case .incubating:
                            sawIncubating = true
                            Study.require((3...4).contains(nest.eggs))
                        case .brooding:
                            sawBrooding = true
                            if trackedChicks.isEmpty && !nest.chicks.isEmpty {
                                trackedChicks = nest.chicks
                                broodingTick = a.world.tick
                                // Verify every hatched chick is a REAL Critter with real Stock genealogy (never forged!).
                                for cid in trackedChicks {
                                    let chick = Study.value(a.world.ecology.animals.first { $0.id == cid }, "missing real chick \(cid)")
                                    Study.require(chick.species == .sparrow)
                                    Study.require(chick.mother == trackedMother && chick.father == trackedFather)
                                    Study.require(chick.nestID == nest.id && chick.nestRole == SparrowNestRole.nestling.rawValue)
                                    let record = Study.value(a.world.ecology.stock?.family[cid], "missing genealogy record for chick \(cid)")
                                    Study.require(record.mother == trackedMother && record.father == trackedFather)
                                    Study.require(record.kind == Species.sparrow.rawValue)
                                }
                            }
                        case .fledged:
                            if !trackedChicks.isEmpty { sawFledged = true }
                        }
                    }
                }
            }
            if sawFledged { break }
        }
        a.setInterval(1)
        print("nest-natural", north ? "hakodate" : "hiroshima", "seed", seed,
              "day", a.world.day, "building", sawBuilding, "incubating", sawIncubating,
              "brooding", sawBrooding, "fledged", sawFledged, "chicks", trackedChicks,
              "parents", trackedMother, trackedFather, "broodTick", broodingTick)
        fflush(stdout)
        Study.require(sawBuilding && sawIncubating && sawBrooding && sawFledged)
        Study.require(!trackedChicks.isEmpty)

        // Verify post-fledging independence and permanent K genealogy linkage.
        a.advanceCalendar(12 * Season.day)
        for cid in trackedChicks {
            let record = Study.value(a.world.ecology.stock?.family[cid])
            Study.require(record.mother == trackedMother && record.father == trackedFather)
            if let live = a.world.ecology.animals.first(where: { $0.id == cid }) {
                Study.require(live.nestRole == nil)
            }
        }

        // Verify save/load + full from-zero rewind determinism.
        let encoded = try PropertyListEncoder().encode(a)
        var decoded = try PropertyListDecoder().decode(Archive.self, from: encoded)
        try Test.same(a.world, decoded.world)
        let midTick = broodingTick > 0 ? broodingTick : a.world.tick / 2
        let midSnap = decoded.past(midTick).world
        decoded.snapshots = []
        try Test.same(decoded.past(midTick).world, midSnap)
        try Test.same(decoded.past(a.world.tick).world, a.world)
    }

    // 2. Real-time 1x, 48x (span=12) and 120x (span=30) pulse-boundary continuity test!
    // Must NEVER teleport a flying/perched parent or chick across an 18-minute pulse boundary.
    try testPulseBoundaryContinuity(start: spring, zone: zone)

    // 3. Real-time active feeding, straw delivery, fledging descent & landing test.
    try testRealtimeTripsAndFledging(start: spring, zone: zone)

    // 4. House demolition, meteor, disaster damage, and high-rise upgrade -> zero floating nests.
    try testHouseLossAndDisasters(start: spring, zone: zone)

    // 5. Parent death / absence in building, incubating, brooding (mother-only, father-only, both) & orphan fledgling.
    try testParentDeathScenarios(start: spring, zone: zone)

    // 6. Rain & high wind sheltering + deferred fledging.
    try testRainAndWindSheltering(start: spring, zone: zone)

    // 7. Legacy v0/v1/v9 isolation + idempotent kind=17 mid-stream upgrade + no double mating.
    try testLegacyIsolationAndUpgrade(start: spring, zone: zone)

    // 8. Visual-only SparrowNestView cue parity (exact active feeder/weaver timer & parentNear).
    try testVisualNestViewCueParity()

    // 9. Strict perch/cup mutual exclusion, Hakodate seed 81 daily repro, 1x handoff,
    //    exact single energy/feeding grant, chick rotation, and mixed-speed determinism.
    try testPerchExclusionAndHandoff(spring: spring, zone: zone)

    // 10. Ground/flight parent separation (Hakodate Sep 21 seed 2 & seed 18) and
    //     non-negative sitTimer + save/load integrity when mother vanishes during father relief.
    try testApproachSeparationAndReliefTimer(zone: zone)

    // 11. Full 365-day every-pulse natural year audit across Hiroshima Bay & Hakodate Bay
    //     (single-nest-per-lot, zero parent overlap, zero dual feed/weave, visualNests(), replay & save/load).
    try testFullYearAudit(zone: zone)

    // 12. Optional audit fixtures (old730.plist, mixed.plist) read-only copy verification.
    if let auditDir {
        try testAuditFixtures(auditDir)
    }
    print("sparrowNestTrials OK")
    fflush(stdout)
}

private func makeSpringHiroshima(_ seed: UInt64, _ start: Date, _ zone: TimeZone) -> Archive {
    let region = Region.japan(false)
    var setting = Setting()
    setting.coastline = true
    setting.latitude = region.lat
    setting.climate = region.climate
    setting.terrain = 1
    return Archive.natural(seed: seed, setting: setting, region: region, at: start, zone: zone)
}

private func advanceUntilStage(_ a: inout Archive, _ target: SparrowNest.Stage, maxDays: Int = 90) -> SparrowNest {
    for _ in 0..<(maxDays * 4) {
        if let n = a.world.ecology.nesting?.nests.first(where: { $0.stage == target }) {
            a.setInterval(1)
            return n
        }
        a.advanceCalendar(6 * Season.hour, reset: false)
    }
    Study.fail("did not reach nesting stage \(target)")
}

private func testPulseBoundaryContinuity(start: Date, zone: TimeZone) throws {
    var a = makeSpringHiroshima(81, start, zone)
    _ = advanceUntilStage(&a, .building)
    // Position the clock 30 ticks before an 18-minute pulse boundary during daytime.
    for span in [1, 12, 30] {
        var b = a
        b.world.rain = false
        b.world.atmosphere?.downpour = false
        b.world.atmosphere?.override = -48
        if let s = b.world.season {
            let rem = Season.pulse - (s.elapsed % Season.pulse)
            if rem > span * 40 {
                b.advanceCalendar(rem - span * 25, reset: false)
            }
        }
        b.setInterval(span)
        var crossedPulse = false
        var maxPlanar: Float = 0
        var maxHeight: Float = 0
        for _ in 0..<60 {
            let before = Dictionary(uniqueKeysWithValues: b.world.ecology.animals.filter { $0.species == .sparrow }.map { ($0.id, $0) })
            let prevPulse = b.world.wildTime
            b.forward()
            if b.world.wildTime > prevPulse { crossedPulse = true }
            for cur in b.world.ecology.animals where cur.species == .sparrow {
                guard let prev = before[cur.id], let pf = prev.flight, let cf = cur.flight else { continue }
                let dp = distance(prev.p, cur.p)
                let dh = abs(pf.height - cf.height)
                maxPlanar = max(maxPlanar, dp)
                maxHeight = max(maxHeight, dh)
                Study.require(dp < 0.25 && dh < 0.22 && cf.validPose)
            }
        }
        print("pulse-boundary span", span, "crossed", crossedPulse, "maxPlanar", maxPlanar, "maxHeight", maxHeight)
        Study.require(crossedPulse)
    }
}

private func testRealtimeTripsAndFledging(start: Date, zone: TimeZone) throws {
    var a = makeSpringHiroshima(81, start, zone)
    // Advance to building in daytime.
    var nest = advanceUntilStage(&a, .building)
    while a.world.hour < 8 || a.world.hour > 15 {
        a.advanceCalendar(Season.hour)
    }
    a.setInterval(1)
    a.world.rain = false
    a.world.atmosphere?.downpour = false
    a.world.atmosphere?.override = -48
    if let refreshed = a.world.ecology.nesting?.nest(for: nest.id) { nest = refreshed }
    Study.require(nest.stage == .building)
    let startDeliveries = nest.deliveries
    var sawCarryStraw = false
    var sawWeave = false
    for _ in 0..<600 {
        let prev = a.world
        a.forward()
        let mid = a.world.interpolated(from: prev, 0.5)
        Study.require(mid.ecology.animals.count == a.world.ecology.animals.count)
        for b in a.world.ecology.animals where b.nestID == nest.id {
            if b.nestRole == SparrowNestRole.carryStraw.rawValue { sawCarryStraw = true }
            if b.nestRole == SparrowNestRole.weaveNest.rawValue { sawWeave = true }
        }
        if let cur = a.world.ecology.nesting?.nest(for: nest.id), cur.deliveries > startDeliveries, sawCarryStraw, sawWeave {
            break
        }
    }
    Study.require(sawCarryStraw && sawWeave)
    let afterDeliveries = a.world.ecology.nesting?.nest(for: nest.id)?.deliveries ?? 0
    Study.require(afterDeliveries > startDeliveries)

    // Advance to brooding (real hatched chicks!) and watch real-time larva carry & bill-to-bill feeding.
    nest = advanceUntilStage(&a, .brooding)
    while a.world.hour < 8 || a.world.hour > 15 {
        a.advanceCalendar(Season.hour)
    }
    a.setInterval(1)
    a.world.rain = false
    a.world.atmosphere?.override = -48
    let startFeedings = nest.feedings
    var sawCarryFood = false
    var sawFeedChick = false
    for _ in 0..<500 {
        a.forward()
        for b in a.world.ecology.animals where b.nestID == nest.id {
            if b.nestRole == SparrowNestRole.carryFood.rawValue { sawCarryFood = true }
            if b.nestRole == SparrowNestRole.feedChick.rawValue { sawFeedChick = true }
        }
        if let cur = a.world.ecology.nesting?.nest(for: nest.id), cur.feedings > startFeedings, sawCarryFood, sawFeedChick {
            break
        }
    }
    Study.require(sawCarryFood && sawFeedChick)
    let afterFeedings = a.world.ecology.nesting?.nest(for: nest.id)?.feedings ?? 0
    Study.require(afterFeedings > startFeedings)

    // Advance to just before day 14 of brooding, then cross the fledging trigger at 1x speed to observe live launch & landing!
    guard let hatchedAt = a.world.ecology.nesting?.nest(for: nest.id)?.hatchedAt else { Study.fail("missing hatchedAt") }
    let fledgePulse = hatchedAt + SparrowNest.nestlingDuration
    let preTarget = fledgePulse - 2
    let needPulses = max(0, preTarget - a.world.wildTime)
    if needPulses > 0 {
        a.advanceCalendar(needPulses * Season.pulse)
    }
    let chickIDs = a.world.ecology.nesting?.nest(for: nest.id)?.chicks ?? []
    Study.require(!chickIDs.isEmpty)
    // If it's evening/night, advance to 06:28 (just before 06:30 fledging window) so chicks stay in nest until 1x!
    if a.world.hour < 6.45 || a.world.hour > 16.5 {
        let targetHour: Float = 6.47
        let dh = targetHour >= a.world.hour ? (targetHour - a.world.hour) : (24 - a.world.hour + targetHour)
        let tenths = Int(dh * Float(Season.hour))
        if tenths > 0 { a.advanceCalendar(tenths) }
    }
    // Now advance to 10 ticks before the next pulse (or fledgePulse) while keeping rain off.
    if a.world.wildTime < fledgePulse - 1 {
        a.advanceCalendar((fledgePulse - 1 - a.world.wildTime) * Season.pulse)
    }
    if a.world.hour < 6.5 {
        let remToSixThirty = Int((6.5 - a.world.hour) * Float(Season.hour))
        if remToSixThirty > 20 { a.advanceCalendar(remToSixThirty - 10) }
    } else if let rem = a.world.season.map({ Season.pulse - ($0.elapsed % Season.pulse) }), rem > 25 {
        a.advanceCalendar(rem - 10)
    }
    a.setInterval(1)
    a.world.rain = false; a.world.atmosphere?.downpour = false; a.world.atmosphere?.override = -48
    for _ in 0..<80 {
        a.forward()
        if a.world.ecology.animals.contains(where: { chickIDs.contains($0.id) && $0.nestRole == SparrowNestRole.fledging.rawValue }) {
            break
        }
    }
    var sawFledgingAirborne = false
    var sawLandedFledgling = false
    for _ in 0..<180 {
        let prev = a.world
        a.forward()
        for cid in chickIDs {
            guard let c = a.world.ecology.animals.first(where: { $0.id == cid }), let f = c.flight else { continue }
            if c.nestRole == SparrowNestRole.fledging.rawValue && f.height > 0.1 {
                sawFledgingAirborne = true
                if let p = prev.ecology.animals.first(where: { $0.id == cid }), let pf = p.flight {
                    Study.require(abs(pf.height - f.height) < 0.22 && distance(p.p, c.p) < 0.22)
                }
            }
            if c.nestRole == SparrowNestRole.fledgling.rawValue && f.height == 0 {
                sawLandedFledgling = true
                // Landed chick must be outside house wall box.
                if let n = a.world.ecology.nesting?.nest(for: nest.id) {
                    let d = abs(c.p - a.world.site(n.lot))
                    Study.require(d.x > 3.5 || d.y > 3.2)
                }
            }
        }
        if sawFledgingAirborne && sawLandedFledgling { break }
    }
    print("realtime trips OK: deliveries", startDeliveries, "->", afterDeliveries,
          "feedings", startFeedings, "->", afterFeedings,
          "fledgingAir", sawFledgingAirborne, "landed", sawLandedFledgling)
    Study.require(sawFledgingAirborne && sawLandedFledgling)
}

private func testHouseLossAndDisasters(start: Date, zone: TimeZone) throws {
    var base = makeSpringHiroshima(81, start, zone)
    let nest = advanceUntilStage(&base, .brooding)
    let lotIdx = nest.lot
    let sitePos = base.world.site(lotIdx)

    // Case A: Player demolishes the nesting house (kind == 3).
    var demo = base
    demo.inject(3, sitePos)
    demo.forward()
    Study.require(demo.world.ecology.nesting?.nest(for: nest.id) == nil)
    Study.require(SparrowEaveSite.locate(in: demo.world, lot: lotIdx) == nil)
    // Surviving parents must have valid flight poses and cleared nestID.
    for pid in [nest.mother, nest.father] {
        if let p = demo.world.ecology.animals.first(where: { $0.id == pid }) {
            Study.require(p.nestID == nil && p.flight?.validPose == true)
        }
    }

    // Case B: House upgraded to modern apartment (.flat) or .tower.
    var upgraded = base
    upgraded.world.lots[lotIdx].use = .flat
    upgraded.forward()
    Study.require(upgraded.world.ecology.nesting?.nest(for: nest.id) == nil)

    // Case C: Disaster damages house (lot.damage > 0) when chicks are near fledging (>= 72% age).
    var disaster = base
    if let hatched = nest.hatchedAt {
        let delta = max(0, hatched + Int(Float(SparrowNest.nestlingDuration) * 0.80) - disaster.world.wildTime)
        if delta > 0 { disaster.advanceCalendar(delta * Season.pulse) }
    }
    if let active = disaster.world.ecology.nesting?.nest(for: nest.id), !active.chicks.isEmpty {
        let oldChicks = active.chicks
        disaster.setInterval(1)
        disaster.world.lots[lotIdx].damage = 320
        disaster.forward()
        Study.require(disaster.world.ecology.nesting?.nest(for: nest.id) == nil)
        // Near-fledging chicks should emergency-fledge rather than vanish or float!
        for cid in oldChicks {
            let c = Study.value(disaster.world.ecology.animals.first { $0.id == cid }, "older chick should emergency-fledge")
            Study.require(c.nestRole == SparrowNestRole.fledging.rawValue)
        }
    }
    print("house loss, upgrade & disaster cleanup OK")
}

private func testParentDeathScenarios(start: Date, zone: TimeZone) throws {
    // A. Father dies during incubating -> mother completes incubation & hatches real chicks solo!
    var incBase = makeSpringHiroshima(81, start, zone)
    let incNest = advanceUntilStage(&incBase, .incubating)
    var soloMom = incBase
    soloMom.world.ecology.animals.removeAll { $0.id == incNest.father }
    var hatchedSolo = false
    for _ in 0..<20 {
        soloMom.advanceCalendar(Season.day, reset: false)
        if let n = soloMom.world.ecology.nesting?.nest(for: incNest.id), n.stage == .brooding, !n.chicks.isEmpty {
            hatchedSolo = true; break
        }
    }
    Study.require(hatchedSolo)

    // B. Mother dies during incubating -> nest abandons cleanly and father returns to flock, NEVER shown as fledged!
    var noMom = incBase
    noMom.world.ecology.animals.removeAll { $0.id == incNest.mother }
    noMom.setInterval(1)
    for _ in 0..<150 { noMom.forward() }
    let abandoned = noMom.world.ecology.nesting?.nest(for: incNest.id)
    Study.require(abandoned == nil || (abandoned?.stage == .fledged && (abandoned?.fledgedTotal ?? 0) == 0))
    // Failed empty nest must NEVER be reported as "巣立ち済み" for either parent (even if surviving father later starts a new nest).
    Study.require(SparrowNesting.summaryLine(noMom.world, incNest.mother) == nil)
    Study.require(!(SparrowNesting.summaryLine(noMom.world, incNest.father)?.contains("巣立ち済み") ?? false))
    Study.require(!(SparrowNesting.menuSuffix(noMom.world)?.contains("巣立ち") ?? false))
    if let dad = noMom.world.ecology.animals.first(where: { $0.id == incNest.father }) {
        Study.require(dad.nestID == nil || abandoned?.stage == .fledged)
    }

    // C. One parent dies during brooding (test BOTH father-only and mother-only survival) -> chicks still fed & fledge!
    var broodBase = makeSpringHiroshima(81, start, zone)
    let broodNest = advanceUntilStage(&broodBase, .brooding)
    for killMother in [false, true] {
        var solo = broodBase
        let victim = killMother ? broodNest.mother : broodNest.father
        let survivor = killMother ? broodNest.father : broodNest.mother
        solo.world.ecology.animals.removeAll { $0.id == victim }
        solo.setInterval(1)
        solo.world.rain = false
        solo.world.atmosphere?.override = -48
        while solo.world.hour < 8 || solo.world.hour > 15 { solo.advanceCalendar(Season.hour) }
        solo.setInterval(1)
        let beforeFeed = solo.world.ecology.nesting?.nest(for: broodNest.id)?.feedings ?? 0
        for _ in 0..<450 { solo.forward() }
        let afterFeed = solo.world.ecology.nesting?.nest(for: broodNest.id)?.feedings ?? 0
        Study.require(afterFeed > beforeFeed)
        Study.require(solo.world.ecology.animals.contains { $0.id == survivor })
    }

    // D. Both parents die during early brooding -> helpless chicks perish cleanly, no stuck nest!
    var bothDead = broodBase
    bothDead.world.ecology.animals.removeAll { $0.id == broodNest.mother || $0.id == broodNest.father }
    bothDead.setInterval(1)
    bothDead.forward()
    let closed = bothDead.world.ecology.nesting?.nest(for: broodNest.id)
    Study.require(closed == nil || (closed?.stage == .fledged && closed?.chicks.isEmpty == true))
    print("parent death / solo rearing scenarios OK")
}

private func testRainAndWindSheltering(start: Date, zone: TimeZone) throws {
    var a = makeSpringHiroshima(81, start, zone)
    let nest = advanceUntilStage(&a, .building)
    while a.world.hour < 8 || a.world.hour > 15 { a.advanceCalendar(Season.hour) }
    a.setInterval(1)
    // Force rain on!
    a.inject(5, .zero)
    if !a.world.rain { a.inject(5, .zero) }
    Study.require(a.world.rain)
    var sawShelter = false
    for _ in 0..<120 {
        a.forward()
        if a.world.ecology.animals.contains(where: { $0.nestID == nest.id && $0.state == "雨宿り" }) {
            sawShelter = true; break
        }
    }
    Study.require(sawShelter)

    // Verify fledging-age chick waits during rain instead of launching into a downpour.
    var b = makeSpringHiroshima(81, start, zone)
    let bNest = advanceUntilStage(&b, .brooding)
    if let hatched = bNest.hatchedAt {
        let delta = max(0, hatched + SparrowNest.nestlingDuration + 4 - b.world.wildTime)
        if delta > 0 { b.advanceCalendar(delta * Season.pulse) }
    }
    if let live = b.world.ecology.nesting?.nest(for: bNest.id), !live.chicks.isEmpty {
        b.setInterval(1)
        b.world.rain = true
        b.world.atmosphere?.override = 48
        let countBefore = live.chicks.count
        for _ in 0..<20 { b.forward() }
        let countAfter = b.world.ecology.nesting?.nest(for: bNest.id)?.chicks.count ?? 0
        Study.require(countAfter == countBefore)
    }
    print("rain and wind sheltering OK")
}

private func testLegacyIsolationAndUpgrade(start: Date, zone: TimeZone) throws {
    // 1. Classic v0 (sparrowVersion == nil) -> kind=12 -> kind=17 (idempotent) -> full from-0 replay!
    var legacySetting = Setting()
    legacySetting.sparrowVersion = nil
    var c = Archive(seed: 81, setting: legacySetting)
    for _ in 0..<60 { c.forward() }
    let pre12 = c.world
    c.forward()
    c.upgradeSparrows()
    for _ in 0..<60 { c.forward() }
    let pre17 = c.world
    Study.require(pre17.ecology.nesting == nil && pre17.setting.sparrowVersion == 1)
    c.forward()
    c.startSparrowNesting()
    c.startSparrowNesting() // idempotent!
    Study.require(c.commands.filter { $0.kind == 17 }.count == 1)
    Study.require(c.world.setting.sparrowVersion == 2 && c.world.ecology.nesting != nil)
    for _ in 0..<180 { c.forward() }
    let post17 = c.world
    c.snapshots = []
    try Test.same(c.past(pre12.tick).world, pre12)
    try Test.same(c.past(pre17.tick).world, pre17)
    try Test.same(c.past(post17.tick).world, post17)

    // 2. Simulated existing v9 natural world (sparrowVersion == 1, NO kind=16/17/18/19):
    //    (a) pure v9 progression + read-only replay keeps dynamics=9, waterworks=nil, nesting=nil
    //    (b) first live `forward()` upgrades automatically via kind=16 -> kind=17 -> kind=18 -> kind=19 -> kind=20 -> dynamics=13
    let region = Region.japan(false)
    var v9Setting = Setting()
    v9Setting.coastline = true
    v9Setting.latitude = region.lat
    v9Setting.climate = region.climate
    v9Setting.terrain = 1
    v9Setting.origin = CivilOrigin(start, zone)
    v9Setting.sparrowVersion = 1
    var v9 = Archive(seed: 81, setting: v9Setting, region: region)
    v9.lastWall = CivilOrigin.instant(start)
    v9.startHouseholds()
    v9.startHydrology()
    // Advance 35 days as pure v9 (simulating pre-v10 binary without live v10 upgrade).
    var rem = 35 * Season.day
    while rem > 0 {
        let amount = v9.world.spanForActions(min(rem, Season.pulse))
        v9.setInterval(amount)
        v9.world.step()
        rem -= amount
    }
    v9.setInterval(1)
    Study.require(v9.dynamics == 9 && v9.world.season?.waterworks == nil && v9.world.setting.sparrowVersion == 1 && v9.world.ecology.nesting == nil)
    Study.require(v9.commands.filter { (16...20).contains($0.kind) }.isEmpty)
    let beforeUpgrade = v9.world
    // Read-only past replay of v9 must NEVER upgrade or alter state.
    var v9ReadOnly = v9
    v9ReadOnly.snapshots = []
    try Test.same(v9ReadOnly.past(beforeUpgrade.tick).world, beforeUpgrade)
    Study.require(v9ReadOnly.dynamics == 9 && v9ReadOnly.world.ecology.nesting == nil)
    // Remember any female already pregnant before upgrade so she is never double-mated.
    let prePregnant = Set(beforeUpgrade.ecology.animals.filter { $0.species == .sparrow && $0.due > 0 }.map { $0.id })

    // First live tick triggers automatic 16 -> 17 -> 18 -> 19 -> 20 upgrade to dynamics=13.
    let cmdCountBeforeUpgrade = v9.commands.count
    v9.forward()
    v9.startWaterworks() // idempotent
    v9.startSparrowNesting() // idempotent
    let addedUpgradeKinds = v9.commands.dropFirst(cmdCountBeforeUpgrade).filter { (16...20).contains($0.kind) }.map(\.kind)
    Study.require(addedUpgradeKinds == [16, 17, 18, 19, 20], "v9 live upgrade must record 16, 17, 18, 19 and 20 once in order")
    Study.require(v9.dynamics == 13 && v9.world.season?.waterworks == 1 && v9.world.setting.sparrowVersion == 2 && v9.world.ecology.nesting != nil)
    let rightAfterUpgrade = v9.world
    let upgradeTick = rightAfterUpgrade.tick
    v9.forward()

    var sawNextNest = false
    for _ in 0..<60 {
        v9.advanceCalendar(Season.day, reset: false)
        if let nests = v9.world.ecology.nesting?.nests, !nests.isEmpty {
            sawNextNest = true
            // None of the previously pregnant females should have been hijacked while due > 0.
            for n in nests where n.stage == .building {
                if let mom = v9.world.ecology.animals.first(where: { $0.id == n.mother }) {
                    Study.require(mom.due == 0)
                }
            }
            if nests.contains(where: { $0.stage == .brooding }) { break }
        }
    }
    v9.setInterval(1)
    Study.require(sawNextNest)
    let afterUpgrade = v9.world

    // Verify full replay from tick 0 without snapshots crosses the kind=16/17/18/19/20 boundary bit-identically!
    v9.snapshots = []
    try Test.same(v9.past(beforeUpgrade.tick).world, beforeUpgrade)
    try Test.same(v9.past(upgradeTick).world, rightAfterUpgrade)
    try Test.same(v9.past(afterUpgrade.tick).world, afterUpgrade)
    print("legacy isolation & mid-stream kind=16->17->18->19->20 replay OK (prePregnant:", prePregnant.count, ")")
}

private func testAuditFixtures(_ root: URL) throws {
    let tmp = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: tmp) }
    try FileManager.default.createDirectory(at: tmp, withIntermediateDirectories: true)

    for name in ["old730.plist", "mixed.plist"] {
        let src = root.appendingPathComponent(name)
        guard FileManager.default.fileExists(atPath: src.path) else {
            Study.fail("missing audit fixture \(src.path)")
        }
        let origBytes = try Data(contentsOf: src)
        let copyURL = tmp.appendingPathComponent(name)
        try origBytes.write(to: copyURL)

        let a = try Store(url: copyURL).load()
        let saved = a.world
        Study.require(saved.ecology.nesting == nil && saved.season?.waterworks == nil)
        Study.require((a.dynamics ?? 1) <= 9)

        // (a) Read-only load & bit-exact replay of the old archive (with and without snapshots)
        // must NEVER upgrade dynamics or enable nesting/waterworks.
        let sparrowKinBefore = saved.ecology.stock?.family.values.filter { $0.kind == Species.sparrow.rawValue }.count ?? 0
        try Test.same(a.past(saved.tick).world, saved)
        var fromZero = a
        fromZero.snapshots = []
        try Test.same(fromZero.past(saved.tick).world, saved)
        Study.require(a.dynamics == fromZero.dynamics && (a.dynamics ?? 1) <= 9 && a.world.ecology.nesting == nil)

        // (b) First live progression (`forward()`) upgrades v9 -> v13 via kind=16 -> kind=17 -> kind=18 -> kind=19 -> kind=20 once in order,
        // preserves Versions backup on save, and replays pre/at/post upgrade from tick 0 without snapshots.
        let countBefore = a.commands.count
        var upgraded = try Store(url: copyURL).load()
        let preTick = upgraded.world.tick
        let preWorld = upgraded.world
        upgraded.forward()
        let optTick = upgraded.world.tick
        upgraded.startWaterworks()
        upgraded.startSparrowNesting()
        let newKinds = upgraded.commands.dropFirst(countBefore).filter { (16...20).contains($0.kind) }.map(\.kind)
        Study.require(newKinds == [16, 17, 18, 19, 20], "live upgrade of \(name) must record 16, 17, 18, 19 and 20")
        Study.require(upgraded.dynamics == 13 && upgraded.world.season?.waterworks == 1 && upgraded.world.ecology.nesting != nil)
        let rightAfterOptIn = upgraded.world
        for _ in 0..<120 { upgraded.forward() }
        let postWorld = upgraded.world
        let sparrowKinAfter = postWorld.ecology.stock?.family.values.filter { $0.kind == Species.sparrow.rawValue }.count ?? 0
        Study.require(sparrowKinAfter >= sparrowKinBefore)
        upgraded.snapshots = []
        try Test.same(upgraded.past(preTick).world, preWorld)
        try Test.same(upgraded.past(optTick).world, rightAfterOptIn)
        try Test.same(upgraded.past(postWorld.tick).world, postWorld)

        // Original fixture file must remain 100% byte-identical and untouched.
        let afterBytes = try Data(contentsOf: src)
        Study.require(origBytes == afterBytes)
        print("audit fixture", name, "dynamics", a.dynamics ?? -1, "-> 13 tick", saved.tick,
              "sparrowKin", sparrowKinBefore, "cmds", countBefore, "read-only replay + live 16->17->18->19->20 OK")
        fflush(stdout)
    }
}

private func testVisualNestViewCueParity() throws {
    var live = World(seed: 81)
    var state = SparrowNesting(seed: 81)
    var nest = SparrowNest(id: 1, lot: 1, mother: 10, father: 11, stage: .brooding,
                           progress: 1, eggs: 0, chicks: [20, 21], fledgedChicks: [],
                           startedAt: 0, stageAt: 0)
    // Case 1: Mother actively feeding (timer 9) while father is foraging with a LARGER timer (25)!
    nest.motherTask = .feedChick; nest.motherTimer = 9
    nest.fatherTask = .forageFood; nest.fatherTimer = 25
    nest.feedingChick = 20
    state.nests = [nest]
    live.ecology.nesting = state

    func makeBird(_ id: Int, _ role: SparrowNestRole, _ st: String = "") -> Critter {
        var c = Critter(id: id, species: .sparrow, female: id == 10, p: .zero, goal: .zero, born: 0)
        c.nestID = 1; c.nestRole = role.rawValue; c.state = st
        return c
    }
    let birds = [
        makeBird(10, .feedChick, "給餌"),
        makeBird(11, .none, "採食"),
        makeBird(20, .nestling, "給餌待ち"),
        makeBird(21, .nestling, "巣の中")
    ]
    live.ecology.animals = birds

    let view1 = SparrowNestView(nest)
    Study.require(view1.valid && view1.feedTimer == 9 && view1.parentNear == true)
    var visual = live
    var vState = SparrowNesting(seed: 81)
    vState.nests = [view1.renderNest]
    visual.ecology.nesting = vState
    for b in birds {
        let a = SparrowNesting.feedingCue(live, b)
        let c = SparrowNesting.feedingCue(visual, b)
        Study.require(abs(a.gape - c.gape) < 1e-4 && abs(a.lean - c.lean) < 1e-4 && abs(a.carryPhase - c.carryPhase) < 1e-4)
    }

    // Case 2: Father carrying food toward nest while feedingChick == nil -> chicks still show parentNear gape!
    nest.motherTask = .forageFood; nest.motherTimer = 19
    nest.fatherTask = .carryFood; nest.fatherTimer = 0
    nest.feedingChick = nil
    live.ecology.nesting?.nests = [nest]
    let view2 = SparrowNestView(nest)
    Study.require(view2.valid && view2.feedTimer == nil && view2.parentNear == true)
    visual.ecology.nesting?.nests = [view2.renderNest]
    for cid in [20, 21] {
        let b = birds.first { $0.id == cid }!
        let a = SparrowNesting.feedingCue(live, b)
        let c = SparrowNesting.feedingCue(visual, b)
        Study.require(abs(a.gape - 0.45) < 1e-4 && abs(a.gape - c.gape) < 1e-4)
    }

    // Case 3: Father weaving nest (timer 14) while mother is gathering straw (timer 22)!
    nest.stage = .building; nest.progress = 0.6
    nest.motherTask = .gatherStraw; nest.motherTimer = 22
    nest.fatherTask = .weaveNest; nest.fatherTimer = 14
    live.ecology.nesting?.nests = [nest]
    let view3 = SparrowNestView(nest)
    Study.require(view3.valid && view3.feedTimer == 14 && view3.parentNear == nil)
    visual.ecology.nesting?.nests = [view3.renderNest]
    let weaver = makeBird(11, .weaveNest, "巣作り")
    let wLive = SparrowNesting.feedingCue(live, weaver)
    let wVis = SparrowNesting.feedingCue(visual, weaver)
    Study.require(abs(wLive.lean - wVis.lean) < 1e-4 && abs(wLive.carryPhase - wVis.carryPhase) < 1e-4)
    print("SparrowNestView cue parity OK")
}

private func testFullYearAudit(zone: TimeZone) throws {
    // Exact audit epoch: 2026-12-14 14:00 JST, daily advanceCalendar(Season.day, reset: false) for 365 days.
    let winter14 = Date(timeIntervalSince1970: 1_797_242_400)
    let tmp = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: tmp) }
    try FileManager.default.createDirectory(at: tmp, withIntermediateDirectories: true)

    for north in [false, true] {
        let region = Region.japan(north)
        var setting = Setting()
        setting.coastline = true
        setting.latitude = region.lat
        setting.climate = region.climate
        setting.terrain = north ? 2 : 1
        var a = Archive.natural(seed: 81, setting: setting, region: region, at: winter14, zone: zone)

        var overlapDays = 0
        var droppedActiveDays = 0
        var doubleBookedDays = 0
        var maxSimultaneous = 0
        var broodingDays = 0
        var fledgedBroods = Set<Int>()
        var samePoint = 0
        var feedingRoles = 0
        var feedingTasks = 0
        var weavingRoles = 0
        var weavingTasks = 0
        var incubateBoth = 0
        var roleTaskMismatch = 0

        for _ in 0..<365 {
            var remaining = Season.day
            while remaining > 0 {
                let consumed = a.world.spanForActions(min(remaining, Season.pulse))
                a.setInterval(consumed)
                a.forward()
                remaining -= consumed
                if let nests = a.world.ecology.nesting?.nests, !nests.isEmpty {
                    let animals = a.world.ecology.animals
                    for n in nests where n.stage != .fledged {
                        if n.motherTask == .feedChick && n.fatherTask == .feedChick { feedingTasks += 1 }
                        if n.motherTask == .weaveNest && n.fatherTask == .weaveNest { weavingTasks += 1 }
                        guard let m = animals.first(where: { $0.id == n.mother && $0.nestID == n.id }),
                              let f = animals.first(where: { $0.id == n.father && $0.nestID == n.id }) else { continue }
                        if m.nestRole == SparrowNestRole.feedChick.rawValue && (n.motherTask != .feedChick || n.feedingChick == nil) { roleTaskMismatch += 1 }
                        if f.nestRole == SparrowNestRole.feedChick.rawValue && (n.fatherTask != .feedChick || n.feedingChick == nil) { roleTaskMismatch += 1 }
                        if m.nestRole == f.nestRole {
                            if m.nestRole == SparrowNestRole.feedChick.rawValue { feedingRoles += 1 }
                            if m.nestRole == SparrowNestRole.weaveNest.rawValue { weavingRoles += 1 }
                            if m.nestRole == SparrowNestRole.incubate.rawValue { incubateBoth += 1 }
                        }
                        if let hm = m.flight?.height, let hf = f.flight?.height, hm > 1.8 && hf > 1.8 {
                            if length_squared(m.p - f.p) < 0.00000025 && abs(hm - hf) < 0.0005 {
                                samePoint += 1
                            }
                        }
                    }
                }
            }
            guard let nesting = a.world.ecology.nesting else {
                Study.fail("nesting unexpectedly nil during 365-day audit")
            }
            let nests = nesting.nests
            maxSimultaneous = max(maxSimultaneous, nests.count)
            Study.require(nests.count <= 4)

            // 1. Strict single-nest-per-lot invariant.
            if Set(nests.map(\.lot)).count != nests.count {
                overlapDays += 1
            }

            // 2. Every nest must sit on a valid intact traditional eave.
            for n in nests {
                Study.require(SparrowEaveSite.locate(in: a.world, lot: n.lot) != nil)
                if n.stage == .brooding && !n.chicks.isEmpty { broodingDays += 1 }
                if (n.fledgedTotal ?? 0) > 0 { fledgedBroods.insert(n.id) }
            }

            // 3. No parent double-booked across active or fledgling-care nests.
            var seenParents = Set<Int>()
            for n in nests where n.stage != .fledged || !n.fledgedChicks.isEmpty {
                for pid in [n.mother, n.father] {
                    if !seenParents.insert(pid).inserted { doubleBookedDays += 1 }
                }
            }

            // 4. Every active nest & fledgling-care nest must survive visualNests() export for Scenery.
            let exportedIDs = Set(nesting.visualNests().map(\.id))
            let requiredIDs = Set(nests.filter { $0.stage != .fledged || !$0.fledgedChicks.isEmpty }.map(\.id))
            if !requiredIDs.isSubset(of: exportedIDs) {
                droppedActiveDays += 1
            }
        }
        let totalBuilt = a.world.ecology.nesting?.serial ?? 0
        print("year-audit", north ? "hakodate" : "hiroshima",
              "totalBuilt", totalBuilt, "maxSimultaneous", maxSimultaneous,
              "overlapDays", overlapDays, "doubleBookedDays", doubleBookedDays,
              "droppedActiveDays", droppedActiveDays,
              "samePoint", samePoint, "feedRoles", feedingRoles, "feedTasks", feedingTasks,
              "weaveRoles", weavingRoles, "weaveTasks", weavingTasks,
              "incBoth", incubateBoth, "roleMismatch", roleTaskMismatch,
              "broodingDays", broodingDays, "fledgedBroods", fledgedBroods.count)
        fflush(stdout)
        Study.require(overlapDays == 0 && doubleBookedDays == 0 && droppedActiveDays == 0)
        Study.require(samePoint == 0 && feedingRoles == 0 && feedingTasks == 0 &&
                      weavingRoles == 0 && weavingTasks == 0 && incubateBoth == 0 && roleTaskMismatch == 0)
        Study.require(totalBuilt >= 1 && totalBuilt <= 12)
        Study.require(broodingDays > 0 && !fledgedBroods.isEmpty)

        // Verify save/load & full from-zero replay of the 365-day world!
        let saveURL = tmp.appendingPathComponent(north ? "year-hakodate.plist" : "year-hiroshima.plist")
        try Store(url: saveURL).save(&a)
        var loaded = try Store(url: saveURL).load()
        try Test.same(loaded.world, a.world)
        loaded.snapshots = []
        try Test.same(loaded.past(a.world.tick).world, a.world)
    }
}

private func testPerchExclusionAndHandoff(spring: Date, zone: TimeZone) throws {
    // 1. Exact SceneryRoundTripTest.produce repro: Hakodate seed 81, 2026-04-05 09:00 JST,
    //    Sample the first real brood. Wildlife reacts to residents walking outdoors,
    //    so neither IDs nor the first breeding date are fixed across dynamics versions.
    let hakodate = Region.japan(true)
    var setting = Setting()
    setting.coastline = true
    setting.latitude = hakodate.lat
    setting.climate = hakodate.climate
    setting.terrain = 2
    var a = Archive.natural(seed: 81, setting: setting, region: hakodate, at: spring, zone: zone)
    var foundBrood = false
    for _ in 1...90 {
        a.advanceCalendar(Season.day, reset: false)
        if let n = a.world.ecology.nesting?.nests.first(where: { $0.stage == .brooding && !$0.chicks.isEmpty }) {
            foundBrood = true
            let mom = Study.value(a.world.ecology.animals.first { $0.id == n.mother })
            let dad = Study.value(a.world.ecology.animals.first { $0.id == n.father })
            // Never both feedChick and never superimposed on the same coordinate!
            Study.require(!(mom.nestRole == SparrowNestRole.feedChick.rawValue && dad.nestRole == SparrowNestRole.feedChick.rawValue))
            Study.require(!(n.motherTask == .feedChick && n.fatherTask == .feedChick))
            Study.require(distance(mom.p, dad.p) > 0.25)
            // Verify SparrowNestView & feedingCue consistency right on the coarse snapshot tick!
            let view = SparrowNestView(n)
            Study.require(view.valid)
            if mom.nestRole == SparrowNestRole.feedChick.rawValue || dad.nestRole == SparrowNestRole.feedChick.rawValue {
                Study.require(n.feedingChick != nil && view.feedingChick == n.feedingChick && view.parentNear == true)
            }
            var vWorld = a.world
            var vState = SparrowNesting(seed: 81)
            vState.nests = [view.renderNest]
            vWorld.ecology.nesting = vState
            for bird in a.world.ecology.animals where bird.nestID == n.id {
                let c1 = SparrowNesting.feedingCue(a.world, bird)
                let c2 = SparrowNesting.feedingCue(vWorld, bird)
                Study.require(abs(c1.gape - c2.gape) < 1e-4 && abs(c1.lean - c2.lean) < 1e-4 && abs(c1.carryPhase - c2.carryPhase) < 1e-4)
            }
            print("hakodate-coarse-brood tick", a.world.tick, "lot", n.lot,
                  "momRole", mom.nestRole ?? -1, "dadRole", dad.nestRole ?? -1,
                  "parentDistM", distance(mom.p, dad.p), "feedingChick", n.feedingChick ?? -1)
            break
        }
    }
    Study.require(foundBrood)

    // 2. Resume 1x speed directly from the coarse brooding tick and verify smooth handoff,
    //    exact 17/18/19 -> coarse and coarse -> 1x boundaries, single energy/feeding grant per feed,
    //    larva release at timer 18->19, and chick rotation!
    a.setInterval(1)
    if a.world.rain { a.inject(5, .zero) }
    let nestID = Study.value(a.world.ecology.nesting?.nests.first(where: { $0.stage == .brooding })?.id)
    var fedChicks = [Int]()
    var lastFeedingChick: Int? = a.world.ecology.nesting?.nest(for: nestID)?.feedingChick
    if let fc = lastFeedingChick { fedChicks.append(fc) }
    var sawCoarseToNormal = false
    if let n0 = a.world.ecology.nesting?.nest(for: nestID),
       let feederID = [n0.mother, n0.father].first(where: { n0.task(for: $0) == .feedChick }),
       n0.timer(for: feederID) == 10 {
        sawCoarseToNormal = true
    }
    var sawLarvaPresent = false
    var sawLarvaReleased = false
    var maxStepPlanar: Float = 0
    var maxStepHeight: Float = 0
    var prevFeedings = a.world.ecology.nesting?.nest(for: nestID)?.feedings ?? 0
    var singleFeedIncrements = 0
    var saw17ToCoarseGrant = false
    var saw18ToCoarseNoDouble = false
    var saw19ToCoarseNoDouble = false

    for _ in 0..<220 {
        let beforeMap = Dictionary(uniqueKeysWithValues: a.world.ecology.animals.filter { $0.nestID == nestID }.map { ($0.id, $0) })
        let prevNest = Study.value(a.world.ecology.nesting?.nest(for: nestID))
        a.forward()
        let curNest = Study.value(a.world.ecology.nesting?.nest(for: nestID))
        let mom = Study.value(a.world.ecology.animals.first { $0.id == curNest.mother })
        let dad = Study.value(a.world.ecology.animals.first { $0.id == curNest.father })

        // Never both feeding, never superimposed at eave height!
        Study.require(!(mom.nestRole == SparrowNestRole.feedChick.rawValue && dad.nestRole == SparrowNestRole.feedChick.rawValue))
        Study.require(!(curNest.motherTask == .feedChick && curNest.fatherTask == .feedChick))
        if let hm = mom.flight?.height, let hf = dad.flight?.height, hm > 1.8 && hf > 1.8 {
            let sep3D = length(V(mom.p.x - dad.p.x, hm - hf, mom.p.y - dad.p.y))
            let nearPerch = hm > 2.1 || hf > 2.1 || mom.pace == 0 || dad.pace == 0
            Study.require(sep3D > (nearPerch ? 0.18 : 0.08))
        }
        // Continuous 1x motion (no teleport when transitioning out of coarse or leaving perch!).
        for b in [mom, dad] {
            if let old = beforeMap[b.id] {
                maxStepPlanar = max(maxStepPlanar, distance(old.p, b.p))
                maxStepHeight = max(maxStepHeight, abs((old.flight?.height ?? 0) - (b.flight?.height ?? 0)))
            }
        }
        // Check exact larva hide boundary (timer 18 carryPhase=0.60 < 0.62 -> timer 19 carryPhase=0.633 >= 0.62)
        // AND exact 1x -> coarse boundary at timer 17 (must grant once), 18 (must not double-grant), and 19 (must not double-grant)!
        for p in [mom, dad] where p.nestRole == SparrowNestRole.feedChick.rawValue {
            let t = curNest.timer(for: p.id)
            let cue = SparrowNesting.feedingCue(a.world, p)
            if t == 17, !saw17ToCoarseGrant, let fc = curNest.feedingChick {
                var mixed = a
                if let ci = mixed.world.ecology.animals.firstIndex(where: { $0.id == fc }) {
                    mixed.world.ecology.animals[ci].energy = 0.80
                }
                let fBefore = curNest.feedings
                mixed.setInterval(900)
                mixed.forward()
                let fAfter = mixed.world.ecology.nesting?.nest(for: nestID)?.feedings ?? -1
                let eAfter = mixed.world.ecology.animals.first { $0.id == fc }?.energy ?? 0
                Study.require(fAfter == fBefore + 1 && eAfter >= 0.88)
                saw17ToCoarseGrant = true
            } else if t == 18 {
                Study.require(cue.carryPhase < 0.62)
                sawLarvaPresent = true
                if !saw18ToCoarseNoDouble, let fc = curNest.feedingChick {
                    var mixed = a
                    if let ci = mixed.world.ecology.animals.firstIndex(where: { $0.id == fc }) {
                        mixed.world.ecology.animals[ci].energy = 0.80
                    }
                    let fBefore = curNest.feedings
                    mixed.setInterval(900)
                    mixed.forward()
                    let fAfter = mixed.world.ecology.nesting?.nest(for: nestID)?.feedings ?? -1
                    let eAfter = mixed.world.ecology.animals.first { $0.id == fc }?.energy ?? 0
                    Study.require(fAfter == fBefore && eAfter <= 0.81)
                    saw18ToCoarseNoDouble = true
                }
            } else if t == 19 {
                Study.require(cue.carryPhase >= 0.62)
                sawLarvaReleased = true
                if !saw19ToCoarseNoDouble, let fc = curNest.feedingChick {
                    var mixed = a
                    if let ci = mixed.world.ecology.animals.firstIndex(where: { $0.id == fc }) {
                        mixed.world.ecology.animals[ci].energy = 0.80
                    }
                    let fBefore = curNest.feedings
                    mixed.setInterval(900)
                    mixed.forward()
                    let fAfter = mixed.world.ecology.nesting?.nest(for: nestID)?.feedings ?? -1
                    let eAfter = mixed.world.ecology.animals.first { $0.id == fc }?.energy ?? 0
                    Study.require(fAfter == fBefore && eAfter <= 0.81)
                    saw19ToCoarseNoDouble = true
                }
            }
        }
        // Track exact single increment per feeding (never +2 in a single tick at 1x!).
        if curNest.feedings != prevFeedings {
            Study.require(curNest.feedings == prevFeedings + 1)
            // Verify the target chick gained energy ONCE at transfer, not again at timer 30.
            if let fc = prevNest.feedingChick, let oldC = beforeMap[fc],
               let newC = a.world.ecology.animals.first(where: { $0.id == fc }) {
                Study.require(newC.energy >= oldC.energy)
            }
            singleFeedIncrements += 1
            prevFeedings = curNest.feedings
        }
        if let fc = curNest.feedingChick, fc != lastFeedingChick {
            fedChicks.append(fc)
            lastFeedingChick = fc
        }
    }
    print("hakodate-1x-handoff maxPlanar", maxStepPlanar, "maxHeight", maxStepHeight,
          "increments", singleFeedIncrements, "fedOrder", fedChicks,
          "coarseTo1x", sawCoarseToNormal, "larvaPresent", sawLarvaPresent, "larvaReleased", sawLarvaReleased,
          "b17", saw17ToCoarseGrant, "b18", saw18ToCoarseNoDouble, "b19", saw19ToCoarseNoDouble)
    Study.require(maxStepPlanar < 0.22 && maxStepHeight < 0.25)
    Study.require(sawCoarseToNormal && sawLarvaPresent && sawLarvaReleased && saw17ToCoarseGrant && saw18ToCoarseNoDouble && saw19ToCoarseNoDouble)
    Study.require(singleFeedIncrements >= 2 && Set(fedChicks).count >= 2)

    // Verify deterministic save/load AND zero-snapshot replay across mixed coarse -> 1x -> coarse!
    let tmp = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: tmp) }
    try FileManager.default.createDirectory(at: tmp, withIntermediateDirectories: true)
    let mixedURL = tmp.appendingPathComponent("hakodate-mixed.plist")
    try Store(url: mixedURL).save(&a)
    let loadedMixed = try Store(url: mixedURL).load()
    try Test.same(loadedMixed.world, a.world)
    a.advanceCalendar(Season.day, reset: false)
    let afterMixedWorld = a.world
    a.snapshots = []
    try Test.same(a.past(afterMixedWorld.tick).world, afterMixedWorld)

    // 3. Verify incubation cup-handover & building perch mutual exclusion at 1x speed (Hiroshima seed 81).
    var h = makeSpringHiroshima(81, spring, zone)
    let bNest = advanceUntilStage(&h, .building)
    h.world.rain = false; h.world.atmosphere?.downpour = false; h.world.atmosphere?.override = -48
    for _ in 0..<180 {
        h.forward()
        guard let n = h.world.ecology.nesting?.nest(for: bNest.id), n.stage == .building else { break }
        Study.require(!(n.motherTask == .weaveNest && n.fatherTask == .weaveNest))
        if let m = h.world.ecology.animals.first(where: { $0.id == n.mother }),
           let f = h.world.ecology.animals.first(where: { $0.id == n.father }),
           let hm = m.flight?.height, let hf = f.flight?.height, hm > 1.8 && hf > 1.8 {
            let sep3D = length(V(m.p.x - f.p.x, hm - hf, m.p.y - f.p.y))
            let nearPerch = hm > 2.1 || hf > 2.1 || m.pace == 0 || f.pace == 0
            Study.require(sep3D > (nearPerch ? 0.18 : 0.08))
        }
    }
    let incNest = advanceUntilStage(&h, .incubating)
    h.world.rain = false; h.world.atmosphere?.downpour = false; h.world.atmosphere?.override = -48
    for _ in 0..<240 {
        h.forward()
        guard let n = h.world.ecology.nesting?.nest(for: incNest.id), n.stage == .incubating else { break }
        if let m = h.world.ecology.animals.first(where: { $0.id == n.mother }),
           let f = h.world.ecology.animals.first(where: { $0.id == n.father }) {
            Study.require(!(m.nestRole == SparrowNestRole.incubate.rawValue && f.nestRole == SparrowNestRole.incubate.rawValue))
            if let hm = m.flight?.height, let hf = f.flight?.height, hm > 1.8 && hf > 1.8 {
                let sep3D = length(V(m.p.x - f.p.x, hm - hf, m.p.y - f.p.y))
                let nearPerch = hm > 2.1 || hf > 2.1 || m.pace == 0 || f.pace == 0
                Study.require(sep3D > (nearPerch ? 0.18 : 0.08))
            }
        }
    }
    print("perch exclusion, incubation handover & mixed-speed determinism OK")
}

private func testApproachSeparationAndReliefTimer(zone: TimeZone) throws {
    var cal = Calendar(identifier: .gregorian)
    cal.timeZone = zone
    let sep21 = Study.value(cal.date(from: DateComponents(timeZone: zone, year: 2026, month: 9, day: 21, hour: 14)))
    let hakodate = Region.japan(true)
    var setting = Setting()
    setting.coastline = hakodate.waterFraction > 0.025 && hakodate.waterFraction < 0.998
    setting.volcano = false
    setting.terrain = 2
    setting.latitude = hakodate.lat
    setting.climate = hakodate.climate
    setting.altitude = Float(hakodate.heights.reduce(0) { $0 + max($1, 0) }) / Float(hakodate.heights.count)

    let tmp = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: tmp) }
    try FileManager.default.createDirectory(at: tmp, withIntermediateDirectories: true)

    var checkedRelief = false
    for seed: UInt64 in [2, 18] {
        var a = Archive.natural(seed: seed, setting: setting, region: hakodate, at: sep21, zone: zone)
        var minGroundSep: Float = .infinity
        var minAloftSep: Float = .infinity
        var closeGround = 0
        var closeAloft = 0
        var negativeSitTimers = 0
        for _ in 1...120 {
            var remaining = Season.day
            while remaining > 0 {
                let consumed = a.world.spanForActions(min(remaining, Season.pulse))
                a.setInterval(consumed)
                a.forward()
                remaining -= consumed
                guard let nests = a.world.ecology.nesting?.nests else { continue }
                for (ni, n) in nests.enumerated() where n.stage != .fledged || !n.fledgedChicks.isEmpty {
                    if n.sitTimer < 0 { negativeSitTimers += 1 }
                    // Exercise exact mother-vanished during father relief (sitTimer == 1) & verify save/load!
                    if !checkedRelief && seed == 2 && n.stage == .incubating && !a.world.rain && a.world.tick % 80 == 0 {
                        var copy = a
                        copy.world.ecology.nesting!.nests[ni].sitParent = n.father
                        copy.world.ecology.nesting!.nests[ni].sitTimer = 1
                        copy.world.ecology.animals.removeAll { $0.id == n.mother }
                        copy.setInterval(1)
                        var reachedAbandoned = false
                        for step in 1...150 {
                            copy.forward()
                            let cur = copy.world.ecology.nesting?.nest(for: n.id)
                            let st = cur?.sitTimer ?? 0
                            if step == 1 { Study.require(st == 0) }
                            Study.require(st >= 0)
                            if cur?.stage == .fledged { reachedAbandoned = true }
                            if [1, 2, 8, 119, 120, 150].contains(step) {
                                let url = tmp.appendingPathComponent("relief-\(step).plist")
                                try Store(url: url).save(&copy)
                                let loaded = try Store(url: url).load()
                                Study.require(loaded.world.tick == copy.world.tick)
                                Study.require((loaded.world.ecology.nesting?.nest(for: n.id)?.sitTimer ?? 0) >= 0)
                            }
                        }
                        Study.require(reachedAbandoned)
                        checkedRelief = true
                    }
                    let animals = a.world.ecology.animals
                    guard let m = animals.first(where: { $0.id == n.mother && $0.nestID == n.id }),
                          let f = animals.first(where: { $0.id == n.father && $0.nestID == n.id }) else { continue }
                    let mh = m.flight?.height ?? 0, fh = f.flight?.height ?? 0
                    let locM = V(m.p.x, floorY(m.p) + mh, m.p.y)
                    let locF = V(f.p.x, floorY(f.p) + fh, f.p.y)
                    let gap = length(locM - locF)
                    minGroundSep = min(minGroundSep, gap)
                    if gap < 0.08 { closeGround += 1 }
                    if mh > 1.8 && fh > 1.8 {
                        minAloftSep = min(minAloftSep, gap)
                        if gap < 0.08 { closeAloft += 1 }
                    }
                }
            }
        }
        print("approach-audit hakodate sep21 seed", seed,
              "minAnyM", minGroundSep, "closeAny", closeGround,
              "minAloftM", minAloftSep, "closeAloft", closeAloft,
              "negSitTimer", negativeSitTimers)
        Study.require(closeGround == 0 && closeAloft == 0 && negativeSitTimers == 0)
    }
    Study.require(checkedRelief)
    print("approach separation & non-negative relief timer OK")
}
