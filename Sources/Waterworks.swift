import Foundation
import simd

// Era-appropriate irrigation pond (ため池) and canal (水路) connected to the
// closed physical catchment (Atmosphere + Reservoir) and village water budget.
// Active only when season.waterworks != nil (dynamics >= 10, Event.kind == 16).
enum Waterworks {
    // Fixed physical conversion from basin-depth units to village water stock units.
    // A full era-4 pond (6.8 basin units) represents ~95.2 village stock units,
    // matching Hiroshima Bay's winter seasonal deficit (~70-90 units) without
    // inventing water or inflating village storage capacity.
    static let villagePerBasin: Double = 14.0

    // Unified irrigation reserve floor and gentle tapering zone (v10).
    static let irrigationFloor: Float = 8.0
    static let irrigationTaperTop: Float = 20.0

    enum Stage: Int, Codable {
        case none = 0
        case earthen = 1     // 農村: 土堰堤ため池・素掘り水路
        case masonry = 2     // 宿場町: 石積み護岸ため池・石組水路
        case canalized = 3   // 工業・電化: 改修ため池・幹線水路
        case modern = 4      // 現代都市: コンクリート護岸調整池・管理水路

        var label: String {
            switch self {
            case .none: return "未整備（山里）"
            case .earthen: return "土堰堤ため池・素掘り水路"
            case .masonry: return "石積みため池・石組水路"
            case .canalized: return "改修ため池・幹線水路"
            case .modern: return "コンクリート護岸調整池・管理水路"
            }
        }
    }

    struct Spec {
        let stage: Stage
        let capacity: Double       // physical pond capacity in basin-depth units
        let areaFrac: Double       // direct rainfall catchment fraction (subtracted from land rain)
        let slopeFrac: Double      // hillside surface runoff capture fraction (subtracted from river runoff)
        let seepRate: Double       // per-pulse bed seepage fraction into groundwater (reservoir.slow)
        let canalLoss: Double      // conveyance seepage fraction along canal into topsoil (reservoir.soil)
        let maxGateVillage: Double // max sluice delivery per pulse in village units

        var active: Bool { stage != .none && capacity > 0 }
        var capacityVillage: Float { Float(capacity * Waterworks.villagePerBasin) }
    }

    static let inactive = Spec(
        stage: .none, capacity: 0, areaFrac: 0, slopeFrac: 0,
        seepRate: 0, canalLoss: 0, maxGateVillage: 0
    )

    static func spec(era: Int, settled: Bool, active: Bool) -> Spec {
        guard active && settled && era >= 1 else { return inactive }
        switch era {
        case 1:
            return Spec(stage: .earthen, capacity: 3.4, areaFrac: 0.008, slopeFrac: 0.08,
                        seepRate: 0.00012, canalLoss: 0.14, maxGateVillage: 0.18)
        case 2:
            return Spec(stage: .masonry, capacity: 4.8, areaFrac: 0.011, slopeFrac: 0.11,
                        seepRate: 0.00007, canalLoss: 0.08, maxGateVillage: 0.22)
        case 3:
            return Spec(stage: .canalized, capacity: 5.8, areaFrac: 0.014, slopeFrac: 0.14,
                        seepRate: 0.000035, canalLoss: 0.04, maxGateVillage: 0.26)
        default:
            return Spec(stage: .modern, capacity: 6.8, areaFrac: 0.016, slopeFrac: 0.16,
                        seepRate: 0.00002, canalLoss: 0.025, maxGateVillage: 0.30)
        }
    }

    // Smooth irrigation taper in v10: 1.0 when water >= 20, smoothly dropping to 0.0 at floor 8.0.
    static func irrigationScale(water: Float) -> Float {
        sat((water - irrigationFloor) / max(0.001, irrigationTaperTop - irrigationFloor))
    }

    // Terrain-anchored coordinates for the valley-foot pond, catchment ditches,
    // spillway chute, sluice gate, and distribution canal.
    // All coordinates sit cleanly outside the 36 parcel lots (max z <= 28.54),
    // road corridors, footpaths, bridge, and northern cedar rim (z >= 32.4).
    enum Site {
        static let pondCenter = P(-8.4, 30.35)
        static let pondInnerHalf = P(2.55, 1.12)
        static let pondOuterHalf = P(3.15, 1.62)
        static let bedY: Float = 0.63
        static let crestY: Float = 1.18
        static let fullWaterY: Float = 1.09
        static let emptyWaterY: Float = 0.65

        // Sluice gate on south embankment feeding the main terrace canal at z = 28.60
        static let sluicePos = P(-8.4, 28.70)
        static let canalZ: Float = 28.60
        static let canalEastX: Float = -3.45
        static let canalSouthEndZ: Float = 22.8

        static func canalWestX(for stage: Stage) -> Float {
            switch stage {
            case .none: return -8.4
            case .earthen: return -16.5
            case .masonry: return -21.0
            case .canalized, .modern: return -27.2
            }
        }

        static func waterY(fill: Float) -> Float {
            emptyWaterY + (fullWaterY - emptyWaterY) * sat(fill)
        }
    }
}

extension World {
    var hasWaterworks: Bool { season?.waterworks != nil }

    var waterworksSpec: Waterworks.Spec {
        Waterworks.spec(era: era, settled: season?.settled != nil, active: hasWaterworks)
    }

    var pondFillRatio: Float {
        let cap = waterworksSpec.capacity
        guard cap > 0 else { return 0 }
        return sat(Float(reservoir.pondStored / cap))
    }

    var pondVolumeVillageEq: Float {
        Float(reservoir.pondStored * Waterworks.villagePerBasin)
    }

    var pondCapacityVillageEq: Float {
        waterworksSpec.capacityVillage
    }

    mutating func enableWaterworks() {
        guard season != nil, season?.waterworks == nil else { return }
        season?.waterworks = 1
        // Start pond and pond-origin cistern escrow at 0 on activation/migration
        // so physical mass conservation (Atmosphere.balance) is untouched.
        if reservoir.pond == nil { reservoir.pond = 0 }
        if reservoir.cistern == nil { reservoir.cistern = 0 }
        let elapsed = season?.elapsed ?? 0
        let originTime = setting.origin?.time ?? 0
        let partial = tick > 0 || elapsed > 0 || originTime > 0
        waterLedger = WaterLedger(
            day: day,
            calendarMonth: month + 1,
            clock: clockLabel,
            water: water,
            pond: Float(reservoir.pondStored),
            pondCapacity: Float(waterworksSpec.capacity),
            partial: partial
        )
    }

    // Release stored pond water through the sluice gate and canal during dry spells
    // once village stock dips below 30 (strictly below the 62 stream-fetch threshold).
    // Unused delivered water is held in reservoir.cistern until actually consumed,
    // evaporated, or spilled, preventing premature return/double-use in the basin.
    mutating func releasePondViaCanal() -> Float {
        let spec = waterworksSpec
        guard spec.active, !isWilderness, !activeHazard else {
            atmosphere?.pondRelease = 0
            atmosphere?.canalLoss = 0
            return 0
        }
        let stored = reservoir.pondStored
        guard stored > 1e-6 else {
            atmosphere?.pondRelease = 0
            atmosphere?.canalLoss = 0
            return 0
        }

        // Open sluice strictly as a dry-spell reserve once village water drops below 30
        // (well below the 62 stream-fetch threshold so residents always draw naturally from
        // the flowing river first and the pond does not empty prematurely before winter).
        let stockDeficit = max(0, 30.0 - water)
        let wantVillage = min(Float(spec.maxGateVillage), stockDeficit * 0.09)
        guard wantVillage > 1e-5 else {
            atmosphere?.pondRelease = 0
            atmosphere?.canalLoss = 0
            return 0
        }

        let eff = max(0.1, 1.0 - spec.canalLoss)
        let grossNeedPhys = Double(wantVillage) / (Waterworks.villagePerBasin * eff)
        let grossPhys = min(stored, grossNeedPhys)
        let lossPhys = grossPhys * spec.canalLoss
        let netPhys = grossPhys - lossPhys
        let deliveredVillage = Float(netPhys * Waterworks.villagePerBasin)

        // Exact physical mass conservation:
        // pond loses grossPhys; canal seepage enters soil immediately;
        // netPhys enters reservoir.cistern (unused village escrow) and stays there
        // until actually consumed, evaporated, or spilled.
        reservoir.pond = max(0, stored - grossPhys)
        reservoir.soil += lossPhys
        reservoir.cistern = reservoir.cisternStored + netPhys
        if var air = atmosphere {
            air.pondRelease = grossPhys
            air.canalLoss = lossPhys
            atmosphere = air
        }
        waterLedger?.recordPondRelease(
            grossPhys: Float(grossPhys),
            canalLossPhys: Float(lossPhys),
            pondAfter: Float(reservoir.pondStored),
            pondCapacity: Float(spec.capacity)
        )
        return deliveredVillage
    }

    // Return the pond-origin share of actually consumed/evaporated/overflowed village water
    // from reservoir.cistern back to the physical catchment (evap -> low, irrigation -> soil,
    // overflow -> river, domestic/other drainage -> sea).
    mutating func settleCisternReturn(
        waterBefore: Float,
        evapVillage: Float = 0,
        irrigationVillage: Float = 0,
        domesticVillage: Float = 0,
        overflowVillage: Float = 0
    ) {
        guard hasWaterworks else { return }
        var held = reservoir.cisternStored
        guard held > 0 else { return }
        let denom = max(Double(waterBefore), held * Waterworks.villagePerBasin, 1e-6)
        let share = min(1.0, (held * Waterworks.villagePerBasin) / denom)
        func take(_ villageAmt: Float) -> Double {
            guard villageAmt > 0 && held > 0 else { return 0 }
            let req = (Double(villageAmt) / Waterworks.villagePerBasin) * share
            let moved = min(held, req)
            held -= moved
            return moved
        }
        let evapPhys = take(evapVillage)
        let irrPhys = take(irrigationVillage)
        let ovfPhys = take(overflowVillage)
        let domPhys = take(domesticVillage)
        // Enforce physical cap: unused pond-origin water in cistern cannot exceed total village stock.
        let maxHeld = max(0.0, Double(water) / Waterworks.villagePerBasin)
        let excessPhys = max(0.0, held - maxHeld)
        held -= excessPhys

        reservoir.cistern = max(0.0, held)
        reservoir.soil += irrPhys
        if var air = atmosphere {
            air.low += evapPhys
            air.river += ovfPhys
            air.sea += domPhys + excessPhys
            atmosphere = air
        }
    }

    mutating func rolloverWaterLedger() {
        guard hasWaterworks else { return }
        let d = day, m = month + 1, w = water
        let p = Float(reservoir.pondStored), cap = Float(waterworksSpec.capacity)
        waterLedger?.rolloverIfNeeded(day: d, calendarMonth: m, water: w, pond: p, pondCapacity: cap)
    }

    mutating func addWater(_ amount: Float, kind: WaterFlowKind) {
        if hasWaterworks {
            waterLedger?.applyInflow(&water, amount: amount, kind: kind)
        } else {
            water += amount
        }
    }

    mutating func spendWater(_ amount: Float, kind: WaterFlowKind, floor: Float = 0) {
        if hasWaterworks {
            let before = water
            if waterLedger != nil {
                waterLedger?.applyOutflow(&water, amount: amount, kind: kind, floor: floor)
            } else {
                water = floor > 0 ? max(floor, water - amount) : max(0, water - amount)
            }
            let drawn = max(0, before - water)
            switch kind {
            case .manualIrrigation:
                settleCisternReturn(waterBefore: before, irrigationVillage: drawn)
            case .domestic, .settlement, .hazard, .gift:
                settleCisternReturn(waterBefore: before, domesticVillage: drawn)
            }
        } else {
            water = floor > 0 ? max(floor, water - amount) : max(0, water - amount)
        }
    }
}

extension WaterDayRecord {
    var isValid: Bool {
        let nonNeg: [Float] = [
            startWater, endWater, riverSpringIn, streamFetchIn, rainCatchIn,
            pondReleaseIn, giftIn, settlementIn, unbackedIn,
            domesticOut, autoIrrigationOut, manualIrrigationOut, storageEvapOut,
            settlementOut, hazardOut, overflowClamped, shortfallUnmet,
            pondStart, pondEnd, pondCapacity, pondRainIn, pondSlopeIn,
            pondEvapOut, pondSeepOut, pondSpillOut, pondReleasePhys, canalLossPhys
        ]
        guard day >= 1, (1...12).contains(calendarMonth) else { return false }
        return nonNeg.allSatisfy { $0.isFinite && $0 >= 0 }
    }
}

extension WaterLedger {
    func isValid(worldDay: Int) -> Bool {
        guard startedDay >= 1, startedDay <= worldDay,
              days.count <= Self.maxHistoryDays,
              current.day == worldDay, current.isValid else { return false }
        var prevDay = 0
        for r in days {
            guard r.isValid, r.day > prevDay, r.day < current.day else { return false }
            prevDay = r.day
        }
        return true
    }
}

#if !SAVER
extension Archive {
    // Structural integrity check for v10 waterworks boundaries, ledger, and physical reservoirs.
    // Rejects missing/duplicate Event.kind==16, missing waterLedger, or non-finite/negative pond/cistern.
    var validWaterworksState: Bool {
        let kind16 = commands.filter { $0.kind == 16 }
        guard let time = world.season else {
            return kind16.isEmpty && world.waterLedger == nil && world.reservoir.pond == nil && world.reservoir.cistern == nil
        }
        if dynamics == 10 {
            guard time.waterworks == 1,
                  kind16.count == 1,
                  kind16[0].tick >= 0, kind16[0].tick <= world.tick,
                  let pond = world.reservoir.pond, pond.isFinite, pond >= 0,
                  let cistern = world.reservoir.cistern, cistern.isFinite, cistern >= 0,
                  cistern <= Double(world.water) / Waterworks.villagePerBasin + 0.05,
                  let ledger = world.waterLedger, ledger.isValid(worldDay: world.day) else {
                return false
            }
            return true
        }
        // Pre-v10 (dynamics 7, 8, 9) must not carry v10 boundary events or v10 state.
        return time.waterworks == nil && kind16.isEmpty && world.waterLedger == nil
            && world.reservoir.pond == nil && world.reservoir.cistern == nil
    }
}
#endif
