import Foundation
import simd

func terrainSculptTests() throws {
    let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: folder) }

    // 1. Brush mechanics (dig, raise, smooth), bounds validation, edge preservation.
    var a = Archive(seed: 81)
    let bankSpot = P(4.2, 4.0)
    let beforeY = a.world.terrainGround(bankSpot)

    let badOp = SculptOp(mode: .dig, from: P(45, 0), to: P(45, 0), radius: 2.0, strength: 0.8)
    Study.require(!badOp.valid)

    Study.require(a.sculptTerrain(SculptOp(mode: .dig, from: bankSpot, to: bankSpot, radius: 1.8, strength: 1.0)))
    Study.require(a.sculptTerrain(SculptOp(mode: .dig, from: bankSpot, to: bankSpot, radius: 1.8, strength: 1.0)))
    let dugY = a.world.terrainGround(bankSpot)
    Study.require(dugY < beforeY - 0.25, "dig must lower ground (\(beforeY) -> \(dugY))")
    Study.require(a.format == Archive.sculptFormat && a.validClock)

    let moundSpot = P(-6.0, 2.0)
    let moundBefore = a.world.terrainGround(moundSpot)
    Study.require(a.sculptTerrain(SculptOp(mode: .raise, from: moundSpot, to: moundSpot, radius: 2.0, strength: 1.0)))
    Study.require(a.sculptTerrain(SculptOp(mode: .raise, from: moundSpot, to: moundSpot, radius: 2.0, strength: 1.0)))
    let raisedY = a.world.terrainGround(moundSpot)
    Study.require(raisedY > moundBefore + 0.25, "raise must lift ground (\(moundBefore) -> \(raisedY))")

    let slopeBeforeSmooth = a.world.terrainSlope(moundSpot + P(0.9, 0))
    for _ in 0..<4 {
        Study.require(a.sculptTerrain(SculptOp(mode: .smooth, from: moundSpot, to: moundSpot, radius: 2.4, strength: 1.0)))
    }
    let smoothedY = a.world.terrainGround(moundSpot)
    Study.require(smoothedY < raisedY && a.world.terrainSlope(moundSpot + P(0.9, 0)) < slopeBeforeSmooth + 0.05,
                  "smooth must soften peaks")
    Study.require(abs(a.world.sculptDisplacement(P(31.9, 0))) < 0.001, "diorama boundary must stay flush")

    // 2. Scene A: Carve a levee separating the river from a dry dug side-channel; water rushes in.
    var levee = Archive(seed: 101)
    let basinPt = P(6.5, 4.0)
    for _ in 0..<6 {
        Study.require(levee.sculptTerrain(SculptOp(mode: .dig, from: P(5.4, 5.5), to: P(7.2, 2.0), radius: 2.0, strength: 1.2)))
    }
    for _ in 0..<15 { levee.forward() }
    let dryDepthBeforeBreach = levee.world.dynamicWaterDepth(basinPt)
    Study.require(dryDepthBeforeBreach < 0.04, "side basin should start dry behind levee (depth=\(dryDepthBeforeBreach))")

    // Now dig straight through the levee connecting the river centerline to the lower side basin.
    let riverEdge = P(stream(4.5), 4.5)
    for _ in 0..<6 {
        Study.require(levee.sculptTerrain(SculptOp(mode: .dig, from: riverEdge, to: basinPt, radius: 1.8, strength: 1.2)))
    }
    for _ in 0..<45 { levee.forward() }
    let depthAfterBreach = levee.world.dynamicWaterDepth(basinPt)
    let breachMid = (riverEdge + basinPt) * 0.5
    let breachDepth = levee.world.dynamicWaterDepth(breachMid)
    Study.require(breachDepth > 0.08 && depthAfterBreach > 0.08,
                  "water must rush through carved levee (breach=\(breachDepth), basin=\(depthAfterBreach))")

    // 3. Scene B: Widen a waterfall lip; water spreads onto the newly carved flank.
    var falls = Archive(seed: 102)
    let weirZ: Float = 8.0
    let cx = stream(weirZ)
    // Raise a rock weir across the river, then carve a narrow right-side notch.
    for _ in 0..<7 {
        Study.require(falls.sculptTerrain(SculptOp(mode: .raise, from: P(cx - 3.6, weirZ), to: P(cx + 3.6, weirZ), radius: 2.0, strength: 1.2)))
    }
    // Deepen plunge pool downstream of weir.
    for _ in 0..<5 {
        Study.require(falls.sculptTerrain(SculptOp(mode: .dig, from: P(cx - 2.6, weirZ - 3.0), to: P(cx + 2.6, weirZ - 3.0), radius: 2.2, strength: 1.1)))
    }
    // Carve initial narrow notch on the right side (cx + 1.0).
    for _ in 0..<5 {
        Study.require(falls.sculptTerrain(SculptOp(mode: .dig, from: P(cx + 1.0, weirZ + 1.4), to: P(cx + 1.0, weirZ - 1.4), radius: 1.3, strength: 1.1)))
    }
    for _ in 0..<65 { falls.forward() }
    let leftLip = P(cx - 1.3, weirZ)
    let depthLeftBefore = falls.world.dynamicWaterDepth(leftLip)
    // Carve away the left waterfall bank to widen the waterfall crest.
    for _ in 0..<6 {
        Study.require(falls.sculptTerrain(SculptOp(mode: .dig, from: P(cx - 1.3, weirZ + 1.5), to: P(cx - 1.3, weirZ - 1.5), radius: 1.5, strength: 1.2)))
    }
    for _ in 0..<50 { falls.forward() }
    let depthLeftAfter = falls.world.dynamicWaterDepth(leftLip)
    Study.require(depthLeftAfter > depthLeftBefore + 0.05 && depthLeftAfter > 0.06,
                  "carving waterfall lip must widen flow onto flank (\(depthLeftBefore) -> \(depthLeftAfter))")

    // 4. Scene C: Raise a gravel mound in a flowing shallow stream; water splits left & right around it.
    var split = Archive(seed: 103)
    let streamZ: Float = -6.0
    let midX = stream(streamZ)
    let centerPt = P(midX, streamZ)
    // Gently widen the reach slightly, then initialize fluid.
    Study.require(split.sculptTerrain(SculptOp(mode: .dig, from: P(midX - 2.2, streamZ + 2), to: P(midX - 2.2, streamZ - 2), radius: 1.5, strength: 0.9)))
    Study.require(split.sculptTerrain(SculptOp(mode: .dig, from: P(midX + 2.2, streamZ + 2), to: P(midX + 2.2, streamZ - 2), radius: 1.5, strength: 0.9)))
    for _ in 0..<25 { split.forward() }
    let centerDepthBefore = split.world.dynamicWaterDepth(centerPt)
    Study.require(centerDepthBefore > 0.15, "stream center should be wet before mounding (\(centerDepthBefore))")
    // Raise gravel mound in the middle of the stream.
    for _ in 0..<6 {
        Study.require(split.sculptTerrain(SculptOp(mode: .raise, from: centerPt, to: centerPt, radius: 1.35, strength: 1.1)))
    }
    for _ in 0..<40 { split.forward() }
    let centerDepthAfter = split.world.dynamicWaterDepth(centerPt)
    let leftBranch = split.world.dynamicWaterDepth(P(midX - 2.0, streamZ))
    let rightBranch = split.world.dynamicWaterDepth(P(midX + 2.0, streamZ))
    Study.require(centerDepthAfter < 0.04, "raised gravel mound crest must emerge dry/wet above stream (\(centerDepthAfter))")
    Study.require(leftBranch > 0.08 && rightBranch > 0.08,
                  "stream must split around both sides of mound (left=\(leftBranch), right=\(rightBranch))")

    // 5. Numerical stability under extreme stress: continuous digging, rain, giant meteor, fast-forward.
    var stress = Archive(seed: 104)
    stress.world.rain = true
    for k in 0..<8 {
        let z = Float(-14 + k * 4)
        Study.require(stress.sculptTerrain(SculptOp(mode: .dig, from: P(-5, z), to: P(5, z), radius: 2.5, strength: 1.5)))
        Study.require(stress.sculptTerrain(SculptOp(mode: .raise, from: P(8, z), to: P(10, z), radius: 2.2, strength: 1.5)))
    }
    Study.require(stress.triggerDisaster(.giantMeteor, at: P(3, -2)))
    for _ in 0..<180 { stress.forward() }
    let sculptState = Study.value(stress.world.terrainSculpt)
    let depths = sculptState.fluid.decodeDepth()
    let deltas = sculptState.denseGrid()
    Study.require(depths.allSatisfy { $0.isFinite && $0 >= 0 && $0 <= RiverFluidState.maxDepth },
                  "all fluid depths must stay finite and non-negative under stress")
    Study.require(deltas.allSatisfy { $0.isFinite && $0 >= TerrainSculpt.minDelta && $0 <= TerrainSculpt.maxDelta },
                  "all terrain deltas must remain finite and bounded")
    Study.require(stress.validClock)

    // 6. Entity grounding, walker dry-bank safety & lot blocking.
    var village = Archive(seed: 105)
    let walkerStart = village.world.people[0].p
    // Carve a deep channel directly from the river across walkerStart.
    for _ in 0..<7 {
        Study.require(village.sculptTerrain(SculptOp(mode: .dig, from: P(stream(walkerStart.y), walkerStart.y), to: walkerStart, radius: 2.2, strength: 1.3)))
    }
    for _ in 0..<45 { village.forward() }
    for person in village.world.people where person.passage?.inside != true {
        Study.require(!village.world.sculptBlocksWalking(person.p),
                      "walker must not stand inside flooded carved channel at \(person.p)")
        Study.require(abs(village.world.footing(person.p).y - village.world.impactFloor(person.p)) < 0.06,
                      "walker footing must match sculpted terrain")
    }
    for animal in village.world.ecology.animals where animal.species == .hare || animal.species == .fox {
        Study.require(!village.world.sculptBlocksWalking(animal.p),
                      "terrestrial animal must not stand inside flooded carved channel")
    }
    let lotPt = village.world.site(0)
    for _ in 0..<4 {
        Study.require(village.sculptTerrain(SculptOp(mode: .dig, from: lotPt, to: lotPt, radius: 2.4, strength: 1.2)))
    }
    Study.require(village.world.sculptBlocksLot(0) && village.world.lots[0].use == .vacant,
                  "heavily sculpted lot must clear and block construction")

    // 7. Save/load compatibility, Versions/ automatic backup on format 1 -> 4 upgrade, and exact replay.
    let store = Store(url: folder.appendingPathComponent("sculpt.plist"))
    var legacy = Archive(seed: 106)
    for _ in 0..<15 { legacy.forward() }
    Study.require(legacy.format == 1)
    try store.save(&legacy)
    let priorBackupURL = store.earlierWorld(legacy)
    let priorBytes = try Data(contentsOf: store.url)

    Study.require(legacy.sculptTerrain(SculptOp(mode: .dig, from: P(0.5, 4), to: P(5.5, 2), radius: 1.8, strength: 1.1)))
    Study.require(legacy.sculptTerrain(SculptOp(mode: .raise, from: P(stream(-5), -5), to: P(stream(-5), -5), radius: 1.5, strength: 1.0)))
    for _ in 0..<25 { legacy.forward() }
    Study.require(legacy.format == Archive.sculptFormat && legacy.validClock)

    try store.save(&legacy)
    let backupBytes = try Data(contentsOf: priorBackupURL)
    Study.require(backupBytes == priorBytes, "upgrade to format 4 must preserve prior file in Versions/")

    let loaded = try store.load()
    try Test.same(legacy.world, loaded.world)

    var corrupted = loaded
    corrupted.format = Archive.meteorFormat
    Study.require(!corrupted.validClock, "format < 4 must reject sculpted worlds")
    corrupted.format = Archive.sculptFormat
    corrupted.world.terrainSculpt = nil
    Study.require(!corrupted.validClock, "format 4 with sculpt commands must require terrainSculpt")

    var replay = loaded
    replay.snapshots.removeAll()
    try Test.same(legacy.world, replay.past(legacy.world.tick).world)

    // 8. CodeRabbit regression checks: long segment splitting, min-brush lot detection,
    //    inland rain accumulation, counter bounds, snapshot corruption, per-tick cap, intact bridge footing, damaged blocked lot.
    let splitSegs = SculptOp.segments(mode: .dig, from: P(-20, 0), to: P(20, 0), radius: 1.5, strength: 0.8)
    Study.require(splitSegs.count == 3 && splitSegs.first?.from == P(-20, 0) && splitSegs.last?.to == P(20, 0)
                  && splitSegs.allSatisfy { $0.valid },
                  "long sculpt segments must split cleanly to the exact destination")

    // Minimum-radius brush inside a house foundation between sample points.
    var minBrush = Archive(seed: 107)
    let offCenter = minBrush.world.site(0) + P(1.2, 1.0)
    for _ in 0..<5 {
        Study.require(minBrush.sculptTerrain(SculptOp(mode: .dig, from: offCenter, to: offCenter, radius: SculptOp.minRadius, strength: 1.2)))
    }
    Study.require(minBrush.world.sculptBlocksLot(0), "minimum-radius dig inside foundation must be detected")

    // Dry inland rainfall accumulation (must not be wiped by zero threshold or quantization).
    var rainWorld = Archive(seed: 108)
    Study.require(rainWorld.sculptTerrain(SculptOp(mode: .dig, from: P(-18, 12), to: P(-18, 12), radius: 2.0, strength: 0.5)))
    rainWorld.world.rain = true
    for _ in 0..<12 { rainWorld.forward() }
    let inlandRainDepth = rainWorld.world.dynamicWaterDepth(P(-18, 12))
    Study.require(inlandRainDepth > 0.0005, "sustained rain must accumulate in dry inland basin (depth=\(inlandRainDepth))")

    // Counter upper-bound validation & corrupted snapshot terrainSculpt rejection.
    var badCounter = loaded
    badCounter.world.terrainSculpt?.revision = Int.max
    Study.require(!badCounter.validClock, "overflowing revision must fail validation")
    badCounter = loaded
    badCounter.world.terrainSculpt?.fluid.steps = Int.max
    Study.require(!badCounter.validClock, "overflowing fluid steps must fail validation")
    var badSnap = loaded
    var corruptSnapWorld = loaded.world
    corruptSnapWorld.terrainSculpt?.fluid.depthTiles = [SculptTile(key: 144, values: Data(count: SculptTile.byteCount))]
    badSnap.snapshots.append(Snapshot(world: corruptSnapWorld, count: badSnap.commands.count))
    Study.require(!badSnap.validClock, "corrupted terrainSculpt in snapshot must fail validation")

    // Per-tick cap alignment with VillageTransfer across sculpt, inject, rename, and setInterval.
    // Use Archive.natural so season != nil and initial upgrade prefix commands are present at tick 0.
    let naturalRegion = Region.japan(false)
    var capped = Archive.natural(seed: 109, setting: naturalRegion.villageSetting(), region: naturalRegion,
                                 at: Date(timeIntervalSince1970: 1_700_000_000), zone: TimeZone(secondsFromGMT: 0)!)
    Study.require(capped.setInterval(6) && capped.world.season?.span == 6,
                  "setInterval must succeed before reaching per-tick cap")
    var accepted = 0
    for _ in 0..<(Archive.perTickActionLimit + 10) {
        if capped.sculptTerrain(SculptOp(mode: .dig, from: P(5, 5), to: P(5, 5), radius: 1.0, strength: 0.2)) {
            accepted += 1
        }
    }
    Study.require(accepted == Archive.perTickUserActionLimit - 1
                  && capped.actionsAtCurrentTick() == Archive.perTickUserActionLimit,
                  "user actions must reserve 1 slot for setInterval (accepted=\(accepted), atTick=\(capped.actionsAtCurrentTick()))")
    let countAtUserCap = capped.commands.count
    Study.require(capped.inject(1, P(0, 0)) == nil && capped.commands.count == countAtUserCap,
                  "inject must be rejected at per-tick user cap without mutating commands")
    Study.require(!capped.rename("上限確認") && capped.commands.count == countAtUserCap,
                  "rename must return false at per-tick user cap without mutating commands")
    // Reserved final slot allows setInterval once so calendar advancement still succeeds.
    Study.require(capped.setInterval(12) && capped.world.season?.span == 12
                  && capped.actionsAtCurrentTick() == Archive.perTickActionLimit,
                  "reserved slot must allow setInterval once at user cap")
    let countAtHardCap = capped.commands.count
    Study.require(!capped.setInterval(6) && capped.world.season?.span == 12 && capped.commands.count == countAtHardCap,
                  "setInterval must fail at hard cap without changing span or commands")
    // resume/advanceCalendar must not advance lastWall past actual steps if setInterval is blocked at hard cap.
    let wallBefore = Study.value(capped.lastWall)
    let consumed = capped.resume(at: wallBefore + 1)
    Study.require(consumed == 0 && capped.lastWall == wallBefore,
                  "resume must not advance cursor when tick is at hard cap (consumed=\(consumed))")
    // Advancing one tick unlocks the next tick's budget cleanly.
    capped.forward()
    Study.require(capped.canRecordUserAction() && capped.setInterval(1) && capped.world.season?.span == 1,
                  "next tick must restore action capacity")

    // Intact bridge footing stays at bridge deck height when ground underneath is dug slightly.
    var bridgeCheck = Archive(seed: 110)
    let bridgePt = P(0, 0)
    Study.require(bridge(bridgePt) && bridgeCheck.world.hasBridge)
    let bridgeDeckY = floorY(bridgePt)
    Study.require(bridgeCheck.sculptTerrain(SculptOp(mode: .dig, from: bridgePt, to: bridgePt, radius: 1.2, strength: 0.4)))
    Study.require(abs(bridgeCheck.world.footing(bridgePt).y - bridgeDeckY) < 0.001,
                  "intact bridge footing must remain on bridge deck")

    // Damaged lot blocked by sculpt clears plan when damage reaches 0 on a simulation tick.
    var damagedLot = Archive(seed: 111)
    let lpt = damagedLot.world.site(2)
    for _ in 0..<4 {
        Study.require(damagedLot.sculptTerrain(SculptOp(mode: .dig, from: lpt, to: lpt, radius: 2.0, strength: 1.2)))
    }
    damagedLot.world.lots[2].use = .vacant
    damagedLot.world.lots[2].plan = .home
    damagedLot.world.lots[2].damage = 10
    damagedLot.world.lots[2].work = 0
    for _ in 0..<10 { damagedLot.forward() }
    Study.require(damagedLot.world.lots[2].damage == 0 && damagedLot.world.lots[2].plan == .vacant && damagedLot.world.lots[2].work == 0,
                  "blocked damaged lot must clear plan once damage reaches 0")

    print("TERRAIN_SCULPT_OK",
          "levee=\(String(format: "%.2f->%.2f", dryDepthBeforeBreach, depthAfterBreach))",
          "falls=\(String(format: "%.2f->%.2f", depthLeftBefore, depthLeftAfter))",
          "split=(\(String(format: "%.2f", leftBranch)),\(String(format: "%.2f", centerDepthAfter)),\(String(format: "%.2f", rightBranch)))",
          "stability=ok", "grounding=ok", "persistence=ok", "versionsBackup=ok", "replay=ok", "reviewChecks=ok")
}
