import MetalKit

/// Real-engine offscreen Metal verification & 4K capture suite for eave-nesting sparrows (`--report nesting`).
/// Tests real Archive.natural progression (Hiroshima Bay & Hakodate Bay), exact 3D mesh/contact geometry,
/// LOD validity, Game/O/Tab/K tracking, rain sheltering, house demolition cleanup, and renders 4K PNGs + MP4s.
func sparrowNestStudy(_ r: Renderer) throws {
    let zone = Study.value(TimeZone(secondsFromGMT: 9 * 3600))
    let spring = Date(timeIntervalSince1970: 1_775_347_200) // 2026-04-05 09:00 JST

    // 1. Verify nest & nestling & bill-carry mesh geometry across all 3 LODs and growth stages.
    var prevTris = Int.max
    for lod in [2, 1, 0] {
        var trisAtLod = 0
        for prog: Float in [0.15, 0.55, 1.0] {
            let m = Mesh()
            m.buildSparrowNest(progress: prog, eggs: prog > 0.9 ? 4 : 0, weathered: false,
                               roofClearance: 0.24, seed: 81, wind: 0.6, lod: lod)
            Study.require(!m.i.isEmpty && m.i.count % 3 == 0 && Int(Study.value(m.i.max())) < m.v.count)
            Study.require(m.v.allSatisfy { length_squared($0.p).isFinite && length_squared($0.c).isFinite && abs(length_squared($0.n.xyz) - 1) < 0.005 })
            let ys = m.v.map { $0.p.y }
            let loY = Study.value(ys.min()), hiY = Study.value(ys.max())
            Study.require(loY >= -0.003 && loY <= 0.006 && hiY <= 0.241)
            if prog > 0.9 { trisAtLod = m.i.count / 3 }
        }
        print("nest-lod", lod, "triangles", trisAtLod)
        Study.require(trisAtLod > 0 && trisAtLod < prevTris)
        prevTris = trisAtLod
    }
    for age: Float in [0.05, 0.35, 0.65] {
        for gape: Float in [0.0, 1.0] {
            let m = Mesh()
            m.sparrowNestling(0.4, age: age, gape: gape, phase: 1.2, near: true)
            Study.require(!m.i.isEmpty && m.i.count % 3 == 0 && Int(Study.value(m.i.max())) < m.v.count)
            Study.require(m.v.allSatisfy { length_squared($0.p).isFinite && abs(length_squared($0.n.xyz) - 1) < 0.005 })
            // Verify bright yellow gape flange vertices exist (r > 0.85, g > 0.70, b < 0.35).
            let yellowCount = m.v.filter { $0.c.x > 0.85 && $0.c.y > 0.70 && $0.c.z < 0.35 }.count
            Study.require(yellowCount > 20)
            // Verify mat==0 skin vertices use true wind==0 and bounded sculptural AO (never mm-scale coordinates!).
            let skinVerts = m.v.filter { $0.n.w == 0 }
            Study.require(skinVerts.allSatisfy { $0.p.w == 0 && $0.c.w >= 0.45 && $0.c.w <= 1.01 })
        }
    }
    // Verify straw carry vs larva carry are both valid and visually distinct.
    var strawSpanX: Float = 0, larvaGreenCount = 0
    for (role, label) in [(SparrowNestRole.carryStraw.rawValue, "straw"), (SparrowNestRole.carryFood.rawValue, "larva")] {
        let m = Mesh()
        let fl = SparrowFlight(height: 1.5, spread: 1)
        m.treeSparrow(0.5, 0.2, true, false, fl, age: 1, phase: 0.4, near: true, nestRole: role)
        Study.require(!m.i.isEmpty && m.v.allSatisfy { length_squared($0.p).isFinite && abs(length_squared($0.n.xyz) - 1) < 0.005 })
        let front = m.v.filter { $0.p.z > 0.025 && $0.p.y > 0.005 }
        if label == "straw" {
            let wide = front.filter { abs($0.p.x) > 0.024 }
            strawSpanX = (wide.map { $0.p.x }.max() ?? 0) - (wide.map { $0.p.x }.min() ?? 0)
        } else {
            larvaGreenCount = front.filter { $0.c.y > $0.c.x * 1.15 && $0.c.y > $0.c.z * 1.35 }.count
        }
    }
    print("carry-check strawSpanMM", strawSpanX * 1000, "larvaGreenVerts", larvaGreenCount)
    Study.require(strawSpanX > 0.075 && larvaGreenCount > 30)
    // Verify closed bill (gape=0) stays 100% sealed while open begging bill (gape=0.8) cleanly separates upper/lower jaws.
    let closedBillM = Mesh()
    closedBillM.treeSparrow(0.5, 0, false, false, nil, age: 0.09, phase: 0.4, near: true, nestRole: SparrowNestRole.nestling.rawValue, nestlingAge: 0.9, gape: 0)
    let openBillM = Mesh()
    openBillM.treeSparrow(0.5, 0, false, false, nil, age: 0.09, phase: 0.4, near: true, nestRole: SparrowNestRole.nestling.rawValue, nestlingAge: 0.9, gape: 0.8)
    Study.require(!closedBillM.i.isEmpty && closedBillM.v.allSatisfy { length_squared($0.p).isFinite && abs(length_squared($0.n.xyz) - 1) < 0.005 })
    Study.require(!openBillM.i.isEmpty && openBillM.v.allSatisfy { length_squared($0.p).isFinite && abs(length_squared($0.n.xyz) - 1) < 0.005 })
    let closedRed = closedBillM.v.filter { $0.c.x > 0.68 && $0.c.y < 0.38 && $0.c.z < 0.38 }.count
    let openRed = openBillM.v.filter { $0.c.x > 0.68 && $0.c.y < 0.38 && $0.c.z < 0.38 }.count
    let closedMaxZ = closedBillM.v.map { $0.p.z }.max() ?? 0
    let openMaxZ = openBillM.v.map { $0.p.z }.max() ?? 0
    let closedTipY = closedBillM.v.filter { $0.p.z > closedMaxZ - 0.006 }.map { $0.p.y }
    let openTipY = openBillM.v.filter { $0.p.z > openMaxZ - 0.006 }.map { $0.p.y }
    let closedSpanMM = ((closedTipY.max() ?? 0) - (closedTipY.min() ?? 0)) * 1000
    let openSpanMM = ((openTipY.max() ?? 0) - (openTipY.min() ?? 0)) * 1000
    print("bill-check closedSpanMM", closedSpanMM, "openSpanMM", openSpanMM, "closedRed", closedRed, "openRed", openRed)
    Study.require(closedRed == 0 && openRed > 20 && closedSpanMM < 5.0 && openSpanMM > closedSpanMM + 2.5)
    fflush(stdout)

    // 2. Run real Hiroshima Bay natural progression (seed 81) and capture 4K stages & videos!
    _ = NSApplication.shared
    let g = Game(r, true)
    g.isPaused = true; g.stillUI = true
    g.resize()
    let hiroshima = Region.japan(false)
    var hSetting = Setting()
    hSetting.coastline = true; hSetting.latitude = hiroshima.lat; hSetting.climate = hiroshima.climate; hSetting.terrain = 1
    g.archive = Archive.natural(seed: 81, setting: hSetting, region: hiroshima, at: spring, zone: zone)
    r.region(hiroshima, 81)

    func advanceToStage(_ a: inout Archive, _ target: SparrowNest.Stage) -> SparrowNest {
        for _ in 0..<(140 * 4) {
            if let n = a.world.ecology.nesting?.nests.first(where: { $0.stage == target }) {
                a.setInterval(1)
                return n
            }
            a.advanceCalendar(6 * Season.hour, reset: false)
        }
        Study.fail("did not reach stage \(target)")
    }
    func setDayClear(_ a: inout Archive) {
        while a.world.hour < 10.5 || a.world.hour > 14.5 {
            a.advanceCalendar(Season.hour)
        }
        a.setInterval(1)
        if a.world.rain { a.inject(5, .zero) }
        a.world.atmosphere?.override = -48
        a.world.atmosphere?.downpour = false
        a.world.rain = false
    }

    // Advance to building stage on the first house.
    let buildNest = advanceToStage(&g.archive, .building)
    setDayClear(&g.archive)
    let site = Study.value(SparrowEaveSite.locate(in: g.world, lot: buildNest.lot))
    print("hiroshima81 nest lot", buildNest.lot, "cottage", site.isCottage,
          "day", g.world.day, "tick", g.world.tick, "parents", buildNest.mother, buildNest.father)

    // Fixed comparison camera for this exact house eave (matches in-game SparrowNesting.eaveCamera side-3/4 profile!).
    let eaveMid = (site.nestWorld + site.perchWorld) * 0.5 + up * 0.055
    let fixedEaveCam = Camera(center: eaveMid, yaw: site.outwardYaw + site.viewSide * 1.12, pitch: 0.01, radius: 0.36)
    let farLodCam = Camera(center: eaveMid - up * 0.35, yaw: site.outwardYaw + site.viewSide * 0.72, pitch: 0.14, radius: 11.5)

    // 01: Same house/camera/time BEFORE nest exists (clean eave reference, v1/empty nest comparison).
    var bareWorld = g.world
    bareWorld.ecology.nesting?.nests.removeAll()
    bareWorld.ecology.animals.removeAll { $0.nestID == buildNest.id }
    r.fraction = 1; r.reportHUD = nil
    r.camera = fixedEaveCam
    try capture(r, bareWorld, "01-eave-before.png", 3840, 2160)

    // Advance building to ~55% progress and catch a parent carrying straw / weaving at the eave!
    for _ in 0..<600 {
        g.archive.forward()
        if let n = g.world.ecology.nesting?.nest(for: buildNest.id), n.progress >= 0.45,
           g.world.ecology.animals.contains(where: { $0.nestID == buildNest.id && $0.nestRole == SparrowNestRole.weaveNest.rawValue }) {
            break
        }
    }
    // Render 6s video of straw delivery & weaving (building-straw.mp4) and 4K still (02-building-straw.png)!
    r.camera = fixedEaveCam
    try capture(r, g.world, "02-building-straw.png", 3840, 2160)
    var filmArchive = g.archive
    var prevW = filmArchive.world
    try movie(r, "building-straw", 180) { frame in
        if frame % 3 == 0 { prevW = filmArchive.world; filmArchive.forward() }
        r.fraction = Float(frame % 3) / 3
        let w = filmArchive.world.interpolated(from: prevW, r.fraction)
        r.camera = fixedEaveCam
        return w
    }

    // 03: Incubating stage (completed dome nest + parent sitting in cup).
    _ = advanceToStage(&g.archive, .incubating)
    setDayClear(&g.archive)
    for _ in 0..<80 { g.archive.forward() }
    // Verify incubating parent sits cleanly inside the arched doorway without crown clipping the nest ceiling.
    if let incBird = g.world.ecology.animals.first(where: { $0.nestID == buildNest.id && $0.nestRole == SparrowNestRole.incubate.rawValue }) {
        let m = Mesh()
        let ageScale = SparrowNesting.visualScale(g.world, incBird)
        let scale = ageScale * incBird.frameScale
        m.pose(FieldBird.sparrowCenter(g.world, incBird, g.world.seconds, ageScale), incBird.heading)
        let growth = Float(g.world.wildTime - incBird.born) / Float(Species.sparrow.maturity)
        m.treeSparrow(g.world.seconds, 0, false, false, incBird.flight, age: growth, phase: Float(incBird.id) * 1.563,
                      near: true, size: scale, pace: 0, groundHop: false, nestRole: SparrowNestRole.incubate.rawValue)
        m.sparrowPose(0, scale, incBird.flight)
        let crownAboveBeamMM = ((m.v.map { $0.p.y }.max() ?? 0) - site.nestWorld.y) * 1000
        let bellyAboveBeamMM = ((m.v.map { $0.p.y }.min() ?? 0) - site.nestWorld.y) * 1000
        print("incubating-fit bellyMM", bellyAboveBeamMM, "crownMM", crownAboveBeamMM)
        Study.require(bellyAboveBeamMM >= 16 && bellyAboveBeamMM <= 32 && crownAboveBeamMM <= 96)
    }
    r.fraction = 1; r.reportHUD = nil
    r.camera = fixedEaveCam
    try capture(r, g.world, "03-incubating.png", 3840, 2160)

    // Reusable real-world-space 3D mesh builder & feeding-contact auditor (works for BOTH
    // young/mid altricial nestlings and late feathered pre-fledging nestlings!).
    func buildBirdMesh(_ a: Critter, _ w: World) -> Mesh {
        let m = Mesh()
        let ageScale = SparrowNesting.visualScale(w, a)
        let scale = ageScale * a.frameScale
        let o = FieldBird.sparrowCenter(w, a, w.seconds, ageScale)
        m.pose(o, a.heading)
        let role = a.nestRole ?? 0
        let cue = SparrowNesting.feedingCue(w, a)
        let nAge = role == SparrowNestRole.nestling.rawValue ? SparrowNesting.nestlingAge(w, a) : 1
        let growth = Float(w.wildTime - a.born) / Float(Species.sparrow.maturity)
        m.treeSparrow(w.seconds, 0, false, false, a.flight, age: growth, phase: Float(a.id) * 1.563,
                      near: true, size: scale, pace: a.pace, groundHop: false,
                      nestRole: role, nestlingAge: nAge, gape: cue.gape, feedLean: cue.lean, carryPhase: cue.carryPhase)
        m.sparrowPose(0, scale, a.flight)
        return m
    }

    func auditFeedingContact(
        _ arch: inout Archive,
        nestID: Int,
        site: SparrowEaveSite,
        region: Region,
        label: String,
        maxTransferGapMM: Float,
        minHeadGapMM: Float
    ) -> (transfer: Archive, vidStart: Archive) {
        var transferSnapshot = arch
        var vidStartSnapshot = arch
        var foundTransfer = false
        var foundVidStart = false
        var samples = 0
        var visitsCompleted = 0
        var fedChicks = Set<Int>()
        var transferGapMMByChick = [Int: Float]()
        var worstHeadGapMM: Float = .infinity
        var worstFootGapMM: Float = 0
        var releaseVerifiedVisits = 0
        var lastCheckedTransferKey = -1

        for _ in 0..<950 {
            arch.forward()
            guard let n = arch.world.ecology.nesting?.nest(for: nestID),
                  let feeder = arch.world.ecology.animals.first(where: { $0.nestID == nestID && $0.nestRole == SparrowNestRole.feedChick.rawValue }),
                  let fcid = n.feedingChick,
                  let chick = arch.world.ecology.animals.first(where: { $0.id == fcid }) else { continue }
            let tCur = n.timer(for: feeder.id)
            if tCur == 8 && !foundVidStart {
                foundVidStart = true
                vidStartSnapshot = arch
            }
            if tCur == 19 {
                // Verify exact post-transfer larva disappearance on tick 19 (carryPhase = 19/30 >= 0.62)
                // while parent's feet remain planted and head remains clear of chick!
                let pmPost = buildBirdMesh(feeder, arch.world)
                let postLarva = pmPost.v.filter { $0.c.y > $0.c.x * 1.15 && $0.c.y > $0.c.z * 1.35 }
                Study.require(postLarva.isEmpty, "\(label) larva still present at timer 19")
                let toePostY = Study.value(pmPost.v.map { $0.p.y }.min(), "missing post-transfer parent mesh")
                worstFootGapMM = max(worstFootGapMM, abs(toePostY - site.perchWorld.y) * 1000)
                print("feed-post-release", label, "visit", visitsCompleted + 1, "timer", tCur,
                      "larvaVerts", postLarva.count, "feeder", feeder.id, "chick", fcid,
                      "day", arch.world.day, "tick", arch.world.tick)
                fflush(stdout)
                releaseVerifiedVisits += 1
                visitsCompleted += 1
                if foundTransfer && visitsCompleted >= 2 && fedChicks.count >= min(2, n.chicks.count) { break }
                continue
            }
            guard (8...18).contains(tCur) else { continue }
            // Verify Scenery feedingCue parity on every consecutive feeding tick including exact transfer tick 18!
            let sCheck = Study.value(Scenery(arch.world, region).scene(), "invalid scenery during feeding")
            for liveBird in arch.world.ecology.animals where liveBird.nestID == nestID {
                let sBird = Study.value(sCheck.ecology.animals.first { $0.id == liveBird.id })
                let cLive = SparrowNesting.feedingCue(arch.world, liveBird)
                let cScen = SparrowNesting.feedingCue(sCheck, sBird)
                Study.require(abs(cLive.gape - cScen.gape) < 1e-4 &&
                              abs(cLive.lean - cScen.lean) < 1e-4 &&
                              abs(cLive.carryPhase - cScen.carryPhase) < 1e-4)
            }
            let pm = buildBirdMesh(feeder, arch.world)
            let cm = buildBirdMesh(chick, arch.world)
            let toeMinY = Study.value(pm.v.map { $0.p.y }.min(), "missing parent mesh")
            let footGapMM = abs(toeMinY - site.perchWorld.y) * 1000
            let larvaVerts = pm.v.filter { $0.c.y > $0.c.x * 1.15 && $0.c.y > $0.c.z * 1.35 }.map { $0.p.xyz }
            let gapeVerts = cm.v.filter {
                ($0.c.x > 0.85 && $0.c.y > 0.70 && $0.c.z < 0.35) ||
                ($0.c.x > 0.68 && $0.c.y < 0.38 && $0.c.z < 0.38)
            }.map { $0.p.xyz }
            Study.require(!larvaVerts.isEmpty && !gapeVerts.isEmpty)
            var minLarvaToGape: Float = .infinity
            for lp in larvaVerts {
                for gp in gapeVerts { minLarvaToGape = min(minLarvaToGape, distance(lp, gp)) }
            }
            let larvaCenter = larvaVerts.reduce(V.zero, +) / Float(larvaVerts.count)
            let gapeCenter = gapeVerts.reduce(V.zero, +) / Float(gapeVerts.count)
            // Measure parent head/coat (material 35) vs chick head/body non-gape vertices to detect any head/cheek collision.
            let pCrown = pm.v.filter { $0.n.w == 35 }.map { $0.p.xyz }
            let cBody = cm.v.filter {
                !($0.c.x > 0.85 && $0.c.y > 0.70 && $0.c.z < 0.35) &&
                !($0.c.x > 0.68 && $0.c.y < 0.38 && $0.c.z < 0.38)
            }.map { $0.p.xyz }
            var minHeadGap: Float = .infinity
            for pp in stride(from: 0, to: pCrown.count, by: 4) {
                let p = pCrown[pp]
                for cp in stride(from: 0, to: cBody.count, by: 4) {
                    minHeadGap = min(minHeadGap, distance(p, cBody[cp]))
                }
            }
            var minSiblingGap: Float = .infinity
            if let otherID = n.chicks.first(where: { $0 != fcid }),
               let other = arch.world.ecology.animals.first(where: { $0.id == otherID }) {
                let om = buildBirdMesh(other, arch.world)
                let cHigh = cm.v.filter { $0.p.y > site.nestWorld.y + 0.056 }.map { $0.p.xyz }
                let oHigh = om.v.filter { $0.p.y > site.nestWorld.y + 0.056 }.map { $0.p.xyz }
                for a in stride(from: 0, to: cHigh.count, by: 6) {
                    for b in stride(from: 0, to: oHigh.count, by: 6) {
                        minSiblingGap = min(minSiblingGap, distance(cHigh[a], oHigh[b]))
                    }
                }
                Study.require(minSiblingGap * 1000 > 1.5)
            }
            let deltaLG = larvaCenter - gapeCenter
            if visitsCompleted == 0 || (15...18).contains(tCur) {
                print("feed-vertex-contact", label, "visit", visitsCompleted + 1, "timer", tCur,
                      "footGapMM", footGapMM,
                      "minLarvaToGapeMM", minLarvaToGape * 1000,
                      "centroidLarvaToGapeMM", distance(larvaCenter, gapeCenter) * 1000,
                      "dYmm", deltaLG.y * 1000, "dFwdmm", dot(deltaLG, site.forward) * 1000,
                      "minHeadBodyGapMM", minHeadGap * 1000,
                      "siblingHeadGapMM", minSiblingGap.isFinite ? minSiblingGap * 1000 : -1,
                      "feeder", feeder.id, "chick", chick.id, "day", arch.world.day, "tick", arch.world.tick)
                fflush(stdout)
            }
            worstFootGapMM = max(worstFootGapMM, footGapMM)
            worstHeadGapMM = min(worstHeadGapMM, minHeadGap * 1000)
            samples += 1
            if tCur == 18 {
                let key = visitsCompleted * 10000 + fcid
                if key != lastCheckedTransferKey {
                    lastCheckedTransferKey = key
                    fedChicks.insert(fcid)
                    transferGapMMByChick[fcid] = minLarvaToGape * 1000
                    let gapeMinY = gapeVerts.map(\.y).min() ?? gapeCenter.y
                    let dYmm = deltaLG.y * 1000
                    Study.require(minLarvaToGape * 1000 < maxTransferGapMM,
                                  "\(label) timer=18 larva gap \(minLarvaToGape * 1000)mm >= \(maxTransferGapMM)mm for chick \(fcid)")
                    Study.require(dYmm > -2.5 && dYmm < 3.0 && larvaCenter.y >= gapeMinY - 0.0005,
                                  "\(label) timer=18 larva vertical misalignment dYmm=\(dYmm) below lower jaw for chick \(fcid)")
                    if !foundTransfer {
                        foundTransfer = true
                        transferSnapshot = arch
                    }
                }
            }
        }
        let worstTransferGapMM = transferGapMMByChick.values.max() ?? .infinity
        print("feed-contact-summary", label, "samples", samples, "visits", visitsCompleted,
              "chicksFed", Array(fedChicks).sorted(), "worstFootGapMM", worstFootGapMM,
              "worstTransfer18GapMM", worstTransferGapMM, "minHeadClearanceMM", worstHeadGapMM,
              "releaseVerified", releaseVerifiedVisits)
        fflush(stdout)
        Study.require(foundTransfer && samples >= 12 && visitsCompleted >= 2 && fedChicks.count >= 2 && releaseVerifiedVisits >= 2)
        Study.require(worstFootGapMM < 1.5 && worstTransferGapMM < maxTransferGapMM && worstHeadGapMM > minHeadGapMM)
        return (transferSnapshot, foundVidStart ? vidStartSnapshot : transferSnapshot)
    }

    // 04: Brooding & bill-to-bill feeding (day 6 mid-age nestling: young/mid lofted mesh + exact timer=18 transfer!).
    let broodNest = advanceToStage(&g.archive, .brooding)
    if let hatched = broodNest.hatchedAt {
        let want = max(0, hatched + 6 * 80 - g.world.wildTime)
        if want > 0 { g.archive.advanceCalendar(want * Season.pulse) }
    }
    setDayClear(&g.archive)
    let feedAudit = auditFeedingContact(
        &g.archive, nestID: broodNest.id, site: site, region: hiroshima,
        label: "day6-nestling", maxTransferGapMM: 2.5, minHeadGapMM: 4.0
    )
    g.archive = feedAudit.transfer

    // Capture 4K exact transfer moment (timer == 18) from BOTH ±1.15 rad oblique sides,
    // plus immediate post-transfer tick (timer == 19, larva vanished cleanly inside gape)!
    r.fraction = 1; r.reportHUD = nil
    let closeFeedCam = Camera(center: eaveMid + up * 0.005, yaw: site.outwardYaw - site.viewSide * 1.15, pitch: 0.04, radius: 0.29)
    let obliqueFeedCam = Camera(center: eaveMid + up * 0.004, yaw: site.outwardYaw + site.viewSide * 1.12, pitch: 0.04, radius: 0.28)
    r.camera = closeFeedCam
    try capture(r, g.world, "04-feeding-closeup.png", 3840, 2160)
    r.camera = obliqueFeedCam
    try capture(r, g.world, "04c-feeding-oblique.png", 3840, 2160)
    // Capture immediate post-transfer frame (timer == 19, 1 tick after transfer) from the exact same camera!
    var postFeed = g.archive
    postFeed.forward()
    r.camera = closeFeedCam
    try capture(r, postFeed.world, "04d-feeding-after.png", 3840, 2160)

    // Verify Scenery/screensaver round-trip preserves the eave nest and parent/chick visual roles
    // without exporting names, genealogy or RNG, and renders identically from the restored Scenery!
    let sceneryObj = Scenery(g.world, hiroshima)
    let sceneryData = try PropertyListEncoder().encode(sceneryObj)
    Study.require(sceneryData.count < 512 * 1024)
    let sceneryDecoded = try PropertyListDecoder().decode(Scenery.self, from: sceneryData)
    let sceneryWorld = Study.value(sceneryDecoded.scene(), "invalid scenery with sparrow nests")
    Study.require(sceneryWorld.ecology.nesting?.nests.count == g.world.ecology.nesting?.nests.count)
    Study.require(sceneryWorld.ecology.nesting?.nests.first?.lot == broodNest.lot)
    Study.require(sceneryWorld.ecology.nesting?.nests.first?.mother == 0 && sceneryWorld.ecology.nesting?.nests.first?.father == 0)
    Study.require(sceneryWorld.ecology.animals.contains { $0.nestID == broodNest.id && $0.nestRole == SparrowNestRole.feedChick.rawValue })
    Study.require(sceneryWorld.ecology.animals.contains { $0.nestID == broodNest.id && $0.nestRole == SparrowNestRole.nestling.rawValue })
    r.camera = closeFeedCam
    try capture(r, sceneryWorld, "04b-scenery-feeding.png", 3840, 2160)
    print("scenery round-trip OK bytes", sceneryData.count, "nests", sceneryWorld.ecology.nesting?.nests.count ?? 0)

    // 05: Exercise real Game UI: O/sparrow selection, menu badge, Tab cycling, K genealogy & Return parent/child jump!
    let enc = JSONEncoder(); enc.outputFormatting = .sortedKeys
    let frozenBefore = try enc.encode(g.world)
    g.command(104) // select Sparrow
    let initialObs = Study.value(g.observedSparrow)
    Study.require(g.watchBird && g.birdSlot == 4)
    Study.require(SparrowNesting.menuSuffix(g.world)?.contains("育雛") == true)
    // Open K genealogy on a real hatched chick (using real in-game Watch.view / eaveCamera!) and jump to mother & father!
    if let liveChick = g.world.ecology.nesting?.nest(for: broodNest.id)?.chicks.first {
        g.observedSparrow = liveChick
        g.familyToggle()
        Study.require(g.genealogy?.group == 2 && g.genealogy?.id == liveChick)
        let cardText = Study.value(g.genealogy?.text(g.world))
        Study.require(cardText.contains("営巣") && cardText.contains("母 #\(broodNest.mother)") && cardText.contains("父 #\(broodNest.father)"))
        r.fraction = 1
        let chickCritter = Study.value(g.world.ecology.animals.first { $0.id == liveChick })
        r.camera = Watch.view(g.world, g.world.seconds, 4, chickCritter)
        g.snapshotHUD()
        try capture(r, g.world, "05-feeding-family-hud.png", 3840, 2160)
        r.reportHUD = nil
        // Jump to mother and back to chick via real family menu action!
        let momItem = Study.value(g.familyChoices().items.first { $0.tag == broodNest.mother })
        g.showRelative(momItem)
        Study.require(g.observedSparrow == broodNest.mother && g.genealogy?.id == broodNest.mother)
        let childItem = Study.value(g.familyChoices().items.first { $0.tag == liveChick })
        g.showRelative(childItem)
        Study.require(g.observedSparrow == liveChick && g.genealogy?.id == liveChick)
        g.familyToggle()
        Study.require(g.genealogy == nil)
    }
    // Verify eaveCamera angle stability: continuous observation of the same chick/parent NEVER oscillates
    // across feedingChick transitions (nil -> chick1 -> nil -> chick2 -> nil) on BOTH viewSide == -1 and +1 eaves,
    // while Tab to chick2 provides the opposite ±0.86 oblique angle and guardWorld stays clear of the view cone!
    if let liveNest = g.world.ecology.nesting?.nest(for: broodNest.id), liveNest.chicks.count >= 2 {
        let c1 = Study.value(g.world.ecology.animals.first { $0.id == liveNest.chicks[0] })
        let c2 = Study.value(g.world.ecology.animals.first { $0.id == liveNest.chicks[1] })
        let otherSideLot = g.world.lots.indices.first { j in
            guard let s = SparrowEaveSite.locate(in: g.world, lot: j) else { return false }
            return s.viewSide != site.viewSide
        }
        var testLots = [liveNest.lot]
        if let alt = otherSideLot { testLots.append(alt) }
        for testLot in testLots {
            var testW = g.world
            if let idx = testW.ecology.nesting?.nests.firstIndex(where: { $0.id == liveNest.id }) {
                testW.ecology.nesting?.nests[idx].lot = testLot
            }
            let tSite = Study.value(SparrowEaveSite.locate(in: testW, lot: testLot))
            var yawsC1 = [Float]()
            var yawsC2 = [Float]()
            for fedID: Int? in [nil, c1.id, nil, c2.id, nil] {
                if let idx = testW.ecology.nesting?.nests.firstIndex(where: { $0.id == liveNest.id }) {
                    testW.ecology.nesting?.nests[idx].feedingChick = fedID
                }
                let cam1 = Study.value(SparrowNesting.eaveCamera(testW, c1, tSite.nestWorld, after: nil, elapsed: 0, reduced: false))
                let cam2 = Study.value(SparrowNesting.eaveCamera(testW, c2, tSite.nestWorld, after: nil, elapsed: 0, reduced: false))
                yawsC1.append(cam1.yaw)
                yawsC2.append(cam2.yaw)
                // Guard perch must NEVER sit between camera and nest (either outside FOV cone or strictly behind nest).
                for cam in [cam1, cam2] {
                    let lookDir = normalize(cam.center - cam.eye)
                    let toGuard = normalize(tSite.guardWorld - cam.eye)
                    let guardDist = distance(tSite.guardWorld, cam.eye)
                    let targetDist = distance(cam.center, cam.eye)
                    Study.require(dot(lookDir, toGuard) < 0.80 || guardDist > targetDist + 0.12)
                }
            }
            Study.require(yawsC1.allSatisfy { abs($0 - yawsC1[0]) < 1e-5 })
            Study.require(yawsC2.allSatisfy { abs($0 - yawsC2[0]) < 1e-5 })
            let dTab = abs(atan2(sin(yawsC1[0] - yawsC2[0]), cos(yawsC1[0] - yawsC2[0])))
            Study.require(dTab > 2.0 && dTab < 2.6)
            print("eave-camera-stability lot", testLot, "viewSide", tSite.viewSide,
                  "c1Yaw", yawsC1[0], "c2Yaw", yawsC2[0], "dTabRad", dTab)
        }
    }
    // Verify paused/frozen inspection never mutated world or wildTime!
    let frozenAfter = try enc.encode(g.world)
    Study.require(frozenAfter == frozenBefore)
    print("UI O/Tab/K/frozen OK initialObs", initialObs)

    // Render 6s bill-to-bill feeding video (feeding-chick.mp4) starting at timer == 8 through transfer (18), release (19), and departure!
    var feedVid = feedAudit.vidStart
    var fPrev = feedVid.world
    try movie(r, "feeding-chick", 180) { frame in
        if frame % 3 == 0 { fPrev = feedVid.world; feedVid.forward() }
        r.fraction = Float(frame % 3) / 3
        let w = feedVid.world.interpolated(from: fPrev, r.fraction)
        r.camera = closeFeedCam
        return w
    }

    // 08: Far LOD vista capture from street/village (~11.5m away).
    r.fraction = 1; r.reportHUD = nil
    r.camera = farLodCam
    try capture(r, g.world, "08-far-lod.png", 3840, 2160)

    // 09: Same eave camera under rain sheltering!
    var rainArchive = g.archive
    rainArchive.inject(5, .zero)
    if !rainArchive.world.rain { rainArchive.inject(5, .zero) }
    for _ in 0..<80 { rainArchive.forward() }
    r.fraction = 1; r.reportHUD = nil
    r.camera = fixedEaveCam
    try capture(r, rainArchive.world, "09-rain-shelter.png", 3840, 2160)

    // 10: Exact same camera immediately after house demolition (kind == 3) -> ZERO floating nest!
    var demoArchive = g.archive
    demoArchive.inject(3, demoArchive.world.site(broodNest.lot))
    demoArchive.forward()
    Study.require(demoArchive.world.ecology.nesting?.nest(for: broodNest.id) == nil)
    r.fraction = 1; r.reportHUD = nil
    r.camera = fixedEaveCam
    try capture(r, demoArchive.world, "10-after-demolish.png", 3840, 2160)

    // 06: Pre-fledging day 12.5 feathered nestlings peering out of the nest cup — audit real 3D mesh contact
    // on the late feathered treeSparrow nestling model too (ZERO cheek piercing or forehead overlap)!
    if let hatched = broodNest.hatchedAt {
        let want = max(0, hatched + SparrowNest.nestlingDuration - 120 - g.world.wildTime)
        if want > 0 { g.archive.advanceCalendar(want * Season.pulse) }
    }
    setDayClear(&g.archive)
    let preFeedAudit = auditFeedingContact(
        &g.archive, nestID: broodNest.id, site: site, region: hiroshima,
        label: "day13-prefledge", maxTransferGapMM: 2.5, minHeadGapMM: 4.0
    )
    g.archive = preFeedAudit.transfer
    let preChicks = g.world.ecology.nesting?.nest(for: broodNest.id)?.chicks ?? []
    Study.require(!preChicks.isEmpty)
    print("prefledge-day", g.world.day, "tick", g.world.tick, "chicks", preChicks,
          "ageFrac", preChicks.first.flatMap { cid in g.world.ecology.animals.first(where: { $0.id == cid }).map { SparrowNesting.nestlingAge(g.world, $0) } } ?? 0)
    r.fraction = 1; r.reportHUD = nil
    r.camera = closeFeedCam
    try capture(r, g.world, "06-prefledge-nestling.png", 3840, 2160)
    r.camera = obliqueFeedCam
    try capture(r, g.world, "06b-prefledge-oblique.png", 3840, 2160)
    // Capture immediate post-transfer frame (timer == 19, larva vanished cleanly inside gape) on day 13!
    var prePostFeed = g.archive
    prePostFeed.forward()
    r.camera = closeFeedCam
    try capture(r, prePostFeed.world, "06c-prefledge-after.png", 3840, 2160)

    // 07 & fledging-glide.mp4: Advance to exact fledging launch & ground landing at 1x speed!
    let chickIDs = g.world.ecology.nesting?.nest(for: broodNest.id)?.chicks ?? []
    Study.require(!chickIDs.isEmpty)
    if let hatched = broodNest.hatchedAt {
        let fledgePulse = hatched + SparrowNest.nestlingDuration
        if g.world.wildTime < fledgePulse - 1 {
            g.archive.advanceCalendar((fledgePulse - 1 - g.world.wildTime) * Season.pulse)
        }
        if g.world.hour < 6.45 || g.world.hour > 16.5 {
            let targetHour: Float = 6.47
            let dh = targetHour >= g.world.hour ? (targetHour - g.world.hour) : (24 - g.world.hour + targetHour)
            let tenths = Int(dh * Float(Season.hour))
            if tenths > 0 { g.archive.advanceCalendar(tenths) }
        }
        if g.world.hour < 6.5 {
            let rem = Int((6.5 - g.world.hour) * Float(Season.hour))
            if rem > 20 { g.archive.advanceCalendar(rem - 10) }
        } else if let rem = g.world.season.map({ Season.pulse - ($0.elapsed % Season.pulse) }), rem > 25 {
            g.archive.advanceCalendar(rem - 10)
        }
        g.archive.setInterval(1)
        g.archive.world.rain = false; g.archive.world.atmosphere?.downpour = false; g.archive.world.atmosphere?.override = -48
        for _ in 0..<240 {
            g.archive.forward()
            if g.world.ecology.animals.contains(where: { chickIDs.contains($0.id) && $0.nestRole == SparrowNestRole.fledging.rawValue }) {
                break
            }
        }
    }
    let launching = Study.value(g.world.ecology.animals.first(where: { chickIDs.contains($0.id) && $0.nestRole == SparrowNestRole.fledging.rawValue }), "fledging chick did not launch")
    do {
        let fledgeID = launching.id
        var flArchive = g.archive
        var flPrev = flArchive.world
        // A nearby passer-by can send a juvenile back into the air before
        // the movie ends. Capture the actual transition out of the glide.
        var touchdown: World?
        func advanceFlight() {
            flPrev = flArchive.world
            flArchive.forward()
            if touchdown == nil {
                let b = Study.value(flArchive.world.ecology.animals.first { $0.id == fledgeID })
                if b.nestRole != SparrowNestRole.fledging.rawValue {
                    Study.require(b.nestRole == SparrowNestRole.fledgling.rawValue && b.flight?.height == 0,
                                  "first glide ended without ground contact")
                    touchdown = flArchive.world
                }
            }
        }
        try movie(r, "fledging-glide", 150) { frame in
            if frame % 3 == 0 { advanceFlight() }
            r.fraction = Float(frame % 3) / 3
            let w = flArchive.world.interpolated(from: flPrev, r.fraction)
            let b = w.ecology.animals.first { $0.id == fledgeID }
            r.camera = Watch.view(w, w.seconds + (r.fraction - 1) * 0.1, 4, b, after: frame == 0 ? nil : r.camera, elapsed: 1.0 / 30)
            return w
        }
        let endHeight = flArchive.world.ecology.animals.first { $0.id == fledgeID }?.flight?.height
        for _ in 0..<70 where touchdown == nil { advanceFlight() }
        let ground = Study.value(touchdown, "no fledgling touchdown within 120 steps")
        let landed = Study.value(ground.ecology.animals.first { $0.id == fledgeID })
        let lAgeScale = SparrowNesting.visualScale(ground, landed)
        let lCenter = FieldBird.sparrowCenter(ground, landed, ground.seconds, lAgeScale)
        let lScale = lAgeScale * landed.frameScale
        let lFootGapMM = abs((lCenter.y - FieldBird.sparrow.height * lScale) - ground.footing(landed.p).y) * 1000
        print("fledge-landing chick", fledgeID, "footGapMM", lFootGapMM, "p", landed.p,
              "step", ground.tick - g.world.tick, "heightAtStep50", endHeight ?? -1)
        Study.require(lFootGapMM < 0.5)
        // Verify fledgling begging cue ("親にねだる") survives Scenery round-trip!
        let fScen = Study.value(Scenery(ground, hiroshima).scene(), "invalid scenery after fledging")
        let fScenBird = Study.value(fScen.ecology.animals.first { $0.id == fledgeID })
        let fLiveCue = SparrowNesting.feedingCue(ground, landed)
        let fScenCue = SparrowNesting.feedingCue(fScen, fScenBird)
        Study.require(abs(fLiveCue.gape - fScenCue.gape) < 1e-4)
        r.fraction = 1; r.reportHUD = nil
        r.camera = Watch.view(ground, ground.seconds, 4, landed)
        try capture(r, ground, "07-fledging-landing.png", 3840, 2160)
    }

    // 11: Hakodate Bay natural progression (seed 81) 4K verification!
    let hakodate = Region.japan(true)
    var nSetting = Setting()
    nSetting.coastline = true; nSetting.latitude = hakodate.lat; nSetting.climate = hakodate.climate; nSetting.terrain = 2
    var northArch = Archive.natural(seed: 81, setting: nSetting, region: hakodate, at: spring, zone: zone)
    r.region(hakodate, 81)
    let northBrood = advanceToStage(&northArch, .brooding)
    if let hatched = northBrood.hatchedAt {
        let want = max(0, hatched + 6 * 80 - northArch.world.wildTime)
        if want > 0 { northArch.advanceCalendar(want * Season.pulse) }
    }
    setDayClear(&northArch)
    for _ in 0..<250 {
        northArch.forward()
        if northArch.world.ecology.animals.contains(where: { $0.nestID == northBrood.id && $0.nestRole == SparrowNestRole.feedChick.rawValue }) {
            break
        }
    }
    let nSite = Study.value(SparrowEaveSite.locate(in: northArch.world, lot: northBrood.lot))
    let nMid = (nSite.nestWorld + nSite.perchWorld) * 0.5 + up * 0.055
    r.fraction = 1; r.reportHUD = nil
    r.camera = Camera(center: nMid, yaw: nSite.outwardYaw - nSite.viewSide * 1.15, pitch: 0.04, radius: 0.30)
    try capture(r, northArch.world, "11-hakodate-nesting.png", 3840, 2160)
    print("hakodate81 nest lot", northBrood.lot, "cottage", nSite.isCottage,
          "day", northArch.world.day, "tick", northArch.world.tick, "chicks", northBrood.chicks)

    // 12: Exact SceneryRoundTripTest.produce repro (Hakodate seed 81, daily advanceCalendar(Season.day, reset:false)):
    //     verify zero overlapping parents on site.perchWorld, exact Scenery parity, and capture 4K!
    var reproArch = Archive.natural(seed: 81, setting: nSetting, region: hakodate, at: spring, zone: zone)
    var reproNest: SparrowNest?
    // The first breeding date follows village growth. Use the same first-season
    // window as NestTests and check the actual brood on that daily tick.
    for _ in 1...90 {
        reproArch.advanceCalendar(Season.day, reset: false)
        if let n = reproArch.world.ecology.nesting?.nests.first(where: { $0.stage == .brooding && !$0.chicks.isEmpty }) {
            reproNest = n
            break
        }
    }
    let rNest = Study.value(reproNest, "hakodate daily repro did not reach brooding")
    let rMom = Study.value(reproArch.world.ecology.animals.first { $0.id == rNest.mother })
    let rDad = Study.value(reproArch.world.ecology.animals.first { $0.id == rNest.father })
    Study.require(!(rMom.nestRole == SparrowNestRole.feedChick.rawValue && rDad.nestRole == SparrowNestRole.feedChick.rawValue))
    Study.require(distance(rMom.p, rDad.p) > 0.25)
    Study.require(!(rNest.motherTask == .feedChick && rNest.fatherTask == .feedChick))
    let rView = SparrowNestView(rNest)
    Study.require(rView.valid)
    if rMom.nestRole == SparrowNestRole.feedChick.rawValue || rDad.nestRole == SparrowNestRole.feedChick.rawValue {
        Study.require(rNest.feedingChick != nil && rView.feedingChick == rNest.feedingChick && rView.parentNear == true)
    }
    let rChick = Study.value(reproArch.world.ecology.animals.first { $0.id == rNest.chicks[0] })
    let rCenter = FieldBird.sparrowCenter(reproArch.world, rChick, reproArch.world.seconds, SparrowNesting.visualScale(reproArch.world, rChick))
    let rCam = Study.value(SparrowNesting.eaveCamera(reproArch.world, rChick, rCenter, after: nil, elapsed: 0, reduced: true))
    r.fraction = 1; r.reportHUD = nil
    r.camera = rCam
    try capture(r, reproArch.world, "12-hakodate-repro-fixed.png", 3840, 2160)
    let rScenData = try PropertyListEncoder().encode(Scenery(reproArch.world, hakodate))
    let rScenWorld = Study.value(try PropertyListDecoder().decode(Scenery.self, from: rScenData).scene())
    for liveBird in reproArch.world.ecology.animals where liveBird.nestID == rNest.id {
        let sBird = Study.value(rScenWorld.ecology.animals.first { $0.id == liveBird.id })
        let c1 = SparrowNesting.feedingCue(reproArch.world, liveBird)
        let c2 = SparrowNesting.feedingCue(rScenWorld, sBird)
        Study.require(abs(c1.gape - c2.gape) < 1e-4 && abs(c1.lean - c2.lean) < 1e-4 && abs(c1.carryPhase - c2.carryPhase) < 1e-4)
    }
    r.camera = rCam
    try capture(r, rScenWorld, "12b-hakodate-repro-scenery.png", 3840, 2160)
    print("hakodate-daily-repro tick", reproArch.world.tick, "lot", rNest.lot,
          "momRole", rMom.nestRole ?? -1, "dadRole", rDad.nestRole ?? -1,
          "parentDistM", distance(rMom.p, rDad.p), "feedingChick", rNest.feedingChick ?? -1,
          "sceneryBytes", rScenData.count)
    print("sparrowNestStudy complete")
    fflush(stdout)
}
