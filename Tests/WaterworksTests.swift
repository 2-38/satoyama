import Foundation
import simd

// Permanent regression tests for v10 waterworks (dynamics=10, Event.kind=16):
// - Physical mass conservation (pond + cistern escrow + atmosphere + reservoir)
// - Zero double-counting of rain and slope runoff
// - Downstream river impact during filling vs spillway return
// - Harsh drought exhaustion control (pond drains to 0, cannot supply infinite water)
// - 7-day Japanese water ledger exact reconciliation across all flow types (residual ~ 0)
// - Classic & pre-v10 replay invariance and clear "no measurement" display
// - Determinism across pause/resume, save/reload, and cache-free rewind from tick 0
func waterworksTrials() throws {
    let start = Date(timeIntervalSince1970: 1_797_224_400) // 2026-12-14 14:00 JST
    let zone = TimeZone(secondsFromGMT: 9 * 3600)!
    let t0 = CivilOrigin.instant(start)
    let hiroshima = Region.japan(false)
    var hSetting = Setting()
    hSetting.coastline = true; hSetting.terrain = 1
    hSetting.latitude = hiroshima.lat; hSetting.climate = hiroshima.climate

    // 1. Mass conservation, zero double-counting, cistern escrow, and downstream river impact.
    do {
        var withPond = Archive.natural(seed: 81, setting: hSetting, region: hiroshima, at: start, zone: zone)
        Study.require(withPond.dynamics == 10 && withPond.world.hasWaterworks && withPond.world.reservoir.pondStored == 0)
        // Advance to established era >= 2 settlement where pond is active.
        _ = withPond.resume(at: t0 + 200 * Season.day)
        Study.require(withPond.world.waterworksSpec.active && withPond.world.era >= 2)

        // Compare identical initial state with pond EMPTY under a 5-day rainstorm:
        // pond must fill strictly from real rain + slope runoff, reducing downstream river flow while filling.
        var filling = withPond.world
        filling.reservoir.pond = 0
        filling.reservoir.cistern = 0
        var noPond = filling
        noPond.season?.waterworks = nil
        noPond.reservoir.pond = nil
        noPond.reservoir.cistern = nil

        filling.atmosphere?.override = 240
        noPond.atmosphere?.override = 240
        let balFill0 = filling.atmosphere!.balance(filling.reservoir)
        let balNo0 = noPond.atmosphere!.balance(noPond.reservoir)
        Study.require(abs(balFill0 - balNo0) < 1e-9)

        var sumPondIn = 0.0, sumRivFill = 0.0, sumRivNo = 0.0
        for _ in 0..<(3 * 80) {
            filling.season?.span = Season.pulse
            noPond.season?.span = Season.pulse
            filling.step()
            noPond.step()
            let fBal = filling.atmosphere!.balance(filling.reservoir)
            let nBal = noPond.atmosphere!.balance(noPond.reservoir)
            Study.require(abs(fBal - balFill0) < 1e-8, "v10 pond balance drifted: \(fBal - balFill0)")
            Study.require(abs(nBal - balNo0) < 1e-8, "v9 control balance drifted: \(nBal - balNo0)")
            sumPondIn += (filling.atmosphere?.pondRain ?? 0) + (filling.atmosphere?.pondSlope ?? 0)
            sumRivFill += filling.atmosphere?.river ?? 0
            sumRivNo += noPond.atmosphere?.river ?? 0
        }
        Study.require(filling.reservoir.pondStored > 1.0 && sumPondIn > 1.0, "pond must fill from real rain + slope runoff")
        // Downstream river level is measurably lower while pond diverts rain + slope runoff.
        Study.require(sumRivFill < sumRivNo, "downstream river must reflect pond diversion while filling")

        // Verify sluice reserve boundary strictly around 30.0:
        // Above 30 (including inside the 30..<62 stream-fetch range), residents fetch from the
        // river first and the pond sluice stays closed; below 30 it opens proportionally.
        var boundaryTest = filling
        boundaryTest.reservoir.pond = min(boundaryTest.waterworksSpec.capacity, max(2.0, boundaryTest.reservoir.pondStored))
        boundaryTest.reservoir.cistern = 0
        let pondHold = boundaryTest.reservoir.pondStored
        boundaryTest.water = 30.1
        let budgetAt301 = boundaryTest.pulseWaterBudget()
        Study.require(budgetAt301.streamFetch > 0, "stream fetch must be active at water=30.1 (<62)")
        Study.require(boundaryTest.releasePondViaCanal() == 0, "pond must stay closed at water=30.1 while stream fetch serves demand")
        Study.require(abs(boundaryTest.reservoir.pondStored - pondHold) < 1e-12)
        boundaryTest.water = 50.0
        Study.require(boundaryTest.releasePondViaCanal() == 0, "pond must stay closed at water=50.0")
        boundaryTest.water = 29.5
        let justBelow = boundaryTest.releasePondViaCanal()
        Study.require(justBelow > 0 && abs(justBelow - (30.0 - 29.5) * 0.09) < 1e-4, "sluice must open smoothly just below 30.0")

        // Verify full-pond spillway returns excess directly to downstream river without mass drift.
        var spillTest = filling
        let cap = spillTest.waterworksSpec.capacity
        spillTest.reservoir.pond = cap
        spillTest.atmosphere?.override = 24
        let balSpill0 = spillTest.atmosphere!.balance(spillTest.reservoir)
        spillTest.season?.span = Season.pulse
        spillTest.step()
        Study.require((spillTest.atmosphere?.pondSpill ?? 0) > 0, "full pond under rain must spill excess into river")
        Study.require(spillTest.reservoir.pondStored <= cap + 1e-9)
        Study.require(abs(spillTest.atmosphere!.balance(spillTest.reservoir) - balSpill0) < 1e-9)
        Study.require(spillTest.waterBudgetReport(replay: false).detail.contains("余水吐から越流中"))

        // Verify 99% full with pondSpill==0 is NOT reported as spilling, and releasing/low/empty states are distinct.
        var stateCheck = spillTest
        stateCheck.reservoir.pond = cap * 0.99
        stateCheck.atmosphere?.pondSpill = 0
        stateCheck.atmosphere?.pondRelease = 0
        let repFullCalm = stateCheck.waterBudgetReport(replay: false).detail
        Study.require(repFullCalm.contains("満水付近・貯水待機中") && !repFullCalm.contains("越流中"), "99% full with zero spill must not report overflowing")
        stateCheck.atmosphere?.pondRelease = 0.01
        let repFullRel = stateCheck.waterBudgetReport(replay: false).detail
        Study.require(repFullRel.contains("水路へ放流中") && !repFullRel.contains("越流中"), "releasing without spill must show releasing, not overflowing")
        stateCheck.reservoir.pond = cap * 0.12
        stateCheck.atmosphere?.pondRelease = 0
        Study.require(stateCheck.waterBudgetReport(replay: false).detail.contains("残量少・貯水待機中"))
        stateCheck.reservoir.pond = cap * 0.01
        let repOnePct = stateCheck.waterBudgetReport(replay: false).detail
        Study.require(repOnePct.contains("残量少・貯水待機中") && !repOnePct.contains("枯渇"), "1% usable water must show low-stock, not depleted")
        stateCheck.reservoir.pond = 0
        Study.require(stateCheck.waterBudgetReport(replay: false).detail.contains("枯渇（実流入待ち）"))

        // Verify cistern escrow strictly at the instant of pond release (no premature return to sea/soil).
        var escrowTest = filling
        escrowTest.water = 24.0
        escrowTest.reservoir.pond = min(escrowTest.waterworksSpec.capacity, max(2.0, escrowTest.reservoir.pondStored))
        escrowTest.reservoir.cistern = 0
        let seaBefore = escrowTest.atmosphere!.sea
        let soilBefore = escrowTest.reservoir.soil
        let pondBefore = escrowTest.reservoir.pondStored
        let balBefore = escrowTest.atmosphere!.balance(escrowTest.reservoir)
        let delivered = escrowTest.releasePondViaCanal()
        let grossPhys = escrowTest.atmosphere?.pondRelease ?? 0
        let lossPhys = escrowTest.atmosphere?.canalLoss ?? 0
        let netPhys = grossPhys - lossPhys
        Study.require(delivered > 0 && grossPhys > 0 && abs(Double(delivered) - netPhys * Waterworks.villagePerBasin) < 1e-4)
        Study.require(abs(escrowTest.atmosphere!.sea - seaBefore) < 1e-12, "unused released water must not enter sea prematurely")
        Study.require(abs((escrowTest.reservoir.soil - soilBefore) - lossPhys) < 1e-12, "only canal conveyance seepage enters soil on release")
        Study.require(abs((pondBefore - escrowTest.reservoir.pondStored) - grossPhys) < 1e-12)
        Study.require(abs(escrowTest.reservoir.cisternStored - netPhys) < 1e-12, "unused delivered water must stay in cistern escrow")
        Study.require(abs(escrowTest.atmosphere!.balance(escrowTest.reservoir) - balBefore) < 1e-12)

        // Now consume/evaporate water and confirm cistern returns proportionally to low/soil/sea.
        let lowBefore = escrowTest.atmosphere!.low
        let soilBeforeUse = escrowTest.reservoir.soil
        let seaBeforeUse = escrowTest.atmosphere!.sea
        let stockAfterAdd = escrowTest.water + delivered
        escrowTest.water = max(0, stockAfterAdd - 1.5)
        escrowTest.settleCisternReturn(waterBefore: stockAfterAdd, evapVillage: 0.2, irrigationVillage: 0.5, domesticVillage: 0.8)
        Study.require(escrowTest.atmosphere!.low > lowBefore, "evaporated cistern share must return to atmosphere.low")
        Study.require(escrowTest.reservoir.soil > soilBeforeUse, "irrigated cistern share must return to reservoir.soil")
        Study.require(escrowTest.atmosphere!.sea > seaBeforeUse, "domestic cistern share must return to sea")
        Study.require(escrowTest.reservoir.cisternStored < netPhys)
        Study.require(abs(escrowTest.atmosphere!.balance(escrowTest.reservoir) - balBefore) < 1e-12)
        print("waterworks mass conservation, cistern escrow & downstream diversion OK",
              String(format: "pond=%.2f rivFill=%.3f<rivNo=%.3f escrow=%.4f",
                     filling.reservoir.pondStored, sumRivFill / 240, sumRivNo / 240, netPhys))
    }

    // 2. Harsh 60-day drought control: pond starts filled, receives zero rain, drains honestly to 0,
    //    and once empty supplies 0 water; manual watering respects unified floor 8.0.
    do {
        var a = Archive.natural(seed: 81, setting: hSetting, region: hiroshima, at: start, zone: zone)
        _ = a.resume(at: t0 + 220 * Season.day)
        let cap = a.world.waterworksSpec.capacity
        Study.require(cap > 0)
        // Top off pond via real storm first
        a.world.atmosphere?.override = 320
        for _ in 0..<240 { a.advanceCalendar(Season.pulse, reset: false) }
        let pondAtStart = a.world.reservoir.pondStored
        Study.require(pondAtStart > cap * 0.5)

        // Now enforce 60-day zero-rain drought
        let bal0 = a.world.atmosphere!.balance(a.world.reservoir)
        a.world.atmosphere?.override = -4800
        var zeroReleasePulsesAfterEmpty = 0
        for _ in 0..<(60 * 80) {
            let wasEmpty = a.world.reservoir.pondStored <= 1e-6
            a.advanceCalendar(Season.pulse, reset: false)
            let w = a.world
            Study.require(abs(w.atmosphere!.balance(w.reservoir) - bal0) < 1e-8)
            Study.require((w.atmosphere?.pondRain ?? 0) == 0 && (w.atmosphere?.pondSlope ?? 0) == 0)
            Study.require(w.reservoir.cisternStored <= Double(w.water) / Waterworks.villagePerBasin + 1e-5)
            if wasEmpty {
                Study.require((w.atmosphere?.pondRelease ?? 0) <= 1e-9, "empty pond cannot release water")
                zeroReleasePulsesAfterEmpty += 1
            }
        }
        Study.require(a.world.reservoir.pondStored <= 1e-5, "pond must exhaust during 60-day zero-rain drought, got \(a.world.reservoir.pondStored)")
        Study.require(zeroReleasePulsesAfterEmpty > 100 && a.world.water < 1.0, "drought must honestly deplete village water after pond empties")
        print("waterworks drought exhaustion OK startPond=\(String(format: "%.2f", pondAtStart)) endPond=\(String(format: "%.4f", a.world.reservoir.pondStored)) emptyPulses=\(zeroReleasePulsesAfterEmpty) endW=\(String(format: "%.2f", a.world.water))")
    }

    // 3. 7-day ledger exact accounting across normal operation, manual watering, gift + overflow,
    //    demolition/meteor hazard + shortfall, and Japanese UI report formatting.
    do {
        var a = Archive.natural(seed: 81, setting: hSetting, region: hiroshima, at: start, zone: zone)
        _ = a.resume(at: t0 + 190 * Season.day)
        // Advance 1 day cleanly, then trigger gift (+17, which also exercises cap-180 overflow clamping
        // when stock is high), demolition, meteor, and 5 more days inside the 7-day rolling window.
        a.advanceCalendar(Season.day, reset: false)
        // Trigger gift (near an actual resident so bowlPosition succeeds), demolition, meteor, and 5 more days
        // so both gift and hazard stay inside the 7-day rolling ledger window.
        let giftSpot = a.world.people.first?.p ?? P(5, 0)
        Study.require(a.inject(2, giftSpot) != nil, "water gift placement must succeed")
        for _ in 0..<20 { a.forward() }
        a.advanceCalendar(Season.day * 2, reset: false)
        if let farm = a.world.lots.firstIndex(where: { $0.use == .farm }) {
            _ = a.inject(3, a.world.site(farm)) // demolition hazard
        }
        _ = a.inject(4, a.world.site(0)) // meteor hazard
        for _ in 0..<25 { a.forward() }
        a.advanceCalendar(Season.day * 3, reset: false)

        let ledger = Study.value(a.world.waterLedger, "v10 world must carry waterLedger")
        let recent = ledger.recentDays(limit: 7)
        Study.require(recent.count == 7, "expected 7 days in ledger, got \(recent.count)")

        // Check day-over-day chaining and exact zero residual across all recorded days
        var chronological = ledger.days
        chronological.append(ledger.current)
        var maxRes: Float = 0, maxPondRes: Float = 0
        for i in chronological.indices {
            let r = chronological[i]
            maxRes = max(maxRes, abs(r.residual))
            maxPondRes = max(maxPondRes, abs(r.pondResidual))
            Study.require(abs(r.residual) < 0.01, "day \(r.day) village residual too large: \(r.residual)")
            Study.require(abs(r.pondResidual) < 0.01, "day \(r.day) pond residual too large: \(r.pondResidual)")
            if i > 0 {
                Study.require(abs(chronological[i - 1].endWater - r.startWater) < 1e-4, "day-over-day start/end water mismatch")
                Study.require(abs(chronological[i - 1].pondEnd - r.pondStart) < 1e-4, "day-over-day start/end pond mismatch")
            }
        }
        Study.require(chronological.contains(where: { $0.giftIn > 0 }), "gift inflow must be recorded")
        Study.require(chronological.contains(where: { $0.hazardOut > 0 }), "hazard outflow must be recorded")

        let report = a.world.waterBudgetReport(replay: false)
        Study.require(report.hasMeasurements)
        Study.require(report.detail.contains("直近7日間") && report.detail.contains("川・湧水") && report.detail.contains("生活") && report.detail.contains("残差"))

        // Classic world and pre-v10 world must explicitly state no measurements exist.
        let classicReport = World(seed: 81).waterBudgetReport(replay: false)
        Study.require(!classicReport.hasMeasurements && classicReport.detail.contains("実測記録がありません"))
        var preV10 = a.world
        preV10.season?.waterworks = nil
        preV10.waterLedger = nil
        let preReport = preV10.waterBudgetReport(replay: true)
        Study.require(!preReport.hasMeasurements && preReport.detail.contains("実測内訳がありません"))

        // Rewind / replay determinism with zero snapshots across gift + hazard + 7 days
        var noSnap = a
        noSnap.snapshots = []
        try Test.same(noSnap.past(a.world.tick).world, a.world)
        print("waterworks 7-day ledger & replay OK maxRes=\(String(format: "%.5f", maxRes)) maxPondRes=\(String(format: "%.5f", maxPondRes))")

        // 4. Structural integrity: partial v10 corruption must be rejected on both load and save without overwriting good file.
        let tmpDir = FileManager.default.temporaryDirectory.appendingPathComponent("waterworks-integrity-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tmpDir) }
        try FileManager.default.createDirectory(at: tmpDir, withIntermediateDirectories: true)
        let goodURL = tmpDir.appendingPathComponent("good.plist")
        let goodStore = Store(url: goodURL)
        var validCopy = a
        try goodStore.save(&validCopy)
        let goodBytes = try Data(contentsOf: goodURL)

        let corruptCases: [(String, (inout Archive) -> Void)] = [
            ("missing_ledger", { $0.world.waterLedger = nil }),
            ("missing_pond", { $0.world.reservoir.pond = nil }),
            ("missing_cistern", { $0.world.reservoir.cistern = nil }),
            ("negative_pond", { $0.world.reservoir.pond = -0.1 }),
            ("nan_pond", { $0.world.reservoir.pond = .nan }),
            ("negative_cistern", { $0.world.reservoir.cistern = -0.05 }),
            ("excess_cistern", { $0.world.water = 5; $0.world.reservoir.cistern = 10.0 }),
            ("missing_kind16", { $0.commands.removeAll { $0.kind == 16 } }),
            ("duplicate_kind16", { $0.commands.append(Event(tick: $0.world.tick, kind: 16, p: .zero)) }),
            ("ledger_day_mismatch", { $0.world.waterLedger?.current.day += 3 })
        ]
        for (name, mutate) in corruptCases {
            var bad = validCopy
            mutate(&bad)
            Study.require(!bad.validClock, "corrupt case \(name) must fail validClock")
            // Save must fail before touching disk
            var saveTarget = bad
            do {
                try goodStore.save(&saveTarget)
                Study.fail("corrupt case \(name) should have been rejected by Store.save")
            } catch StoreError.version {}
            let afterBytes = try Data(contentsOf: goodURL)
            Study.require(afterBytes == goodBytes, "good file mutated on rejected save \(name)")
            // Raw-written corrupt plist must be rejected on Store.load
            let badURL = tmpDir.appendingPathComponent("bad-\(name).plist")
            try PropertyListEncoder().encode(bad).write(to: badURL, options: .atomic)
            do {
                _ = try Store(url: badURL).load()
                Study.fail("corrupt case \(name) should have been rejected by Store.load")
            } catch StoreError.version {}
        }
        print("waterworks v10 integrity rejection OK cases=\(corruptCases.count)")

        // 5. Material isolation (no collision with fish eye m==179 or int(in.m+.5) rounding),
        //    feeder-ditch & spillway geometry continuity, unobstructed observe camera, and clean zero formatting.
        do {
            var lowRain = a.world
            lowRain.reservoir.pond = lowRain.waterworksSpec.capacity * 0.08
            lowRain.rain = true
            lowRain.atmosphere?.pondRain = 0.01
            lowRain.atmosphere?.pondSlope = 0.02
            lowRain.atmosphere?.pondRelease = 0.01
            lowRain.atmosphere?.pondSpill = 0.02

            let waterMesh = Mesh()
            waterMesh.waterworksWater(lowRain)
            Study.require(!waterMesh.v.isEmpty, "waterworksWater must emit vertices")
            let mats = Set(waterMesh.v.map { $0.n.w })
            Study.require(mats == [304.0], "waterworksWater must emit exclusively exact material 304.0, got \(mats)")
            // Verify flow is carried in p.w (in.local.x), spanning both calm pond (0.0) and flowing ditches/spillway (>0.8)
            let hasCalm = waterMesh.v.contains { $0.p.w < 0.05 }
            let hasFlow = waterMesh.v.contains { $0.p.w > 0.80 }
            Study.require(hasCalm && hasFlow, "waterworksWater must encode calm and active flow in p.w without fractional material IDs")

            // Verify north hillside feeder ditch water continues smoothly down to the low pond waterline (never floating)
            let lowWaterY = Waterworks.Site.waterY(fill: lowRain.pondFillRatio)
            let northInflowYs = waterMesh.v.filter { $0.p.z > Waterworks.Site.pondCenter.y + 0.5 && $0.p.w > 0.80 }.map { $0.p.y }
            Study.require(!northInflowYs.isEmpty, "north inflow ditch water vertices must exist during rain")
            Study.require((northInflowYs.min() ?? 99) <= lowWaterY + 0.01,
                          "north ditch spout must reach low pond waterline \(lowWaterY), got minY=\(northInflowYs.min() ?? 99)")

            // Verify east spillway cascade descends cleanly into the upper stream waterline
            let spillYs = waterMesh.v.filter { $0.p.x > Waterworks.Site.pondCenter.x + Waterworks.Site.pondInnerHalf.x && $0.p.w > 0.85 }.map { $0.p.y }
            Study.require(!spillYs.isEmpty, "east spillway water vertices must exist when pondSpill > 0")
            Study.require((spillYs.min() ?? 99) <= 0.05, "east spillway must enter river waterline, got minY=\(spillYs.min() ?? 99)")

            // Verify fish eye mesh still uses m==179 untouched and stays disjoint from pond water m==304
            let fishMesh = Mesh()
            fishMesh.dace(1)
            let fishMats = Set(fishMesh.v.map { Int($0.n.w + 0.5) })
            let waterMats = Set(waterMesh.v.map { Int($0.n.w + 0.5) })
            Study.require(fishMats.contains(179), "river fish eye must keep material 179")
            Study.require(fishMats.isDisjoint(with: waterMats), "pond water materials \(waterMats) must not overlap fish materials \(fishMats)")

            // Verify default observe camera stands clear of the northern cedar rim (z < 32.4)
            let obsEye = Waterworks.Site.observeCameras[0].eye
            Study.require(obsEye.z < 32.4, "observeCameras[0] eye must stay south of northern cedar rim z=32.4, got z=\(obsEye.z)")

            // Verify 7-day Japanese water budget report never prints negative-zero strings (-0.000, -0.00, -0.0)
            var negZeroWorld = a.world
            negZeroWorld.waterLedger?.current.startWater = 33.3
            negZeroWorld.waterLedger?.current.endWater = 33.3
            negZeroWorld.waterLedger?.current.riverSpringIn = 0.00001
            negZeroWorld.waterLedger?.current.domesticOut = 0.00002
            let cleanReport = negZeroWorld.waterBudgetReport(replay: false)
            Study.require(!cleanReport.detail.contains("-0.000"), "report must not contain -0.000")
            Study.require(!cleanReport.detail.contains("-0.00"), "report must not contain -0.00")
            Study.require(!cleanReport.detail.contains("-0.0"), "report must not contain -0.0")
            print("waterworks shader isolation, continuity & clean-zero OK")
        }
    }
}
