import Foundation
import simd

/// Compact visual/behavioral role for a sparrow participating in an eave nest.
/// Stored as an optional Int on Critter so v0/v1/v9 saves remain untouched.
enum SparrowNestRole: Int {
    case none = 0
    case nestling = 1        // chick inside nest cup
    case fledging = 2        // chick gliding/fluttering from eave to ground
    case carryStraw = 3      // parent flying with dried grass/straw in bill
    case carryFood = 4       // parent flying with insect/caterpillar in bill
    case weaveNest = 5       // parent perched at eave weaving straw into nest
    case incubate = 6        // parent sitting in nest cup warming eggs/hatchlings
    case feedChick = 7       // parent perched at eave feeding chick bill-to-bill
    case guardPerch = 8      // parent perched on eave beam watching/sheltering
    case fledgling = 9       // recently fledged juvenile near house, begging/learning
}

/// Exact world-space eave cavity geometry for a traditional house or cottage lot.
/// Reproduces the exact deterministic layout of Construction.swift and Architecture.swift
/// so the nest, perch beam, approach corridor and overhead shelter match the rendered mesh.
struct SparrowEaveSite {
    let lot: Int
    let isCottage: Bool
    let houseBase: V
    let houseYaw: Float
    let right: V
    let forward: V           // outward normal from front facade toward street
    let nestWorld: V         // bottom-center of nest sitting flush on beam top
    let perchWorld: V        // top surface of timber beam ledge right in front of nest opening
    let guardWorld: V        // secondary perch on nearby beam/joist for partner
    let approachWorld: V     // clear air point outside the eave drip line for smooth entry/exit
    let guardApproachWorld: V // dedicated far-side approach point so waiting partner never crosses nest front or camera
    let landingWorld: V      // safe open ground point in front of the house for fledging
    let viewSide: Float      // +1 or -1 lateral side (opposite guardWorld) for unobstructed side-3/4 observation
    let roofClearance: Float // vertical gap between beam top and roof underboard/rafter
    let beamHalfWidth: Float // half-width of the supporting timber beam/joist

    var outwardYaw: Float { atan2(forward.x, forward.z) }
    var inwardYaw: Float { atan2(-forward.x, -forward.z) }
    var nestP: P { P(nestWorld.x, nestWorld.z) }
    var perchP: P { P(perchWorld.x, perchWorld.z) }
    var guardP: P { P(guardWorld.x, guardWorld.z) }
    var approachP: P { P(approachWorld.x, approachWorld.z) }
    var guardApproachP: P { P(guardApproachWorld.x, guardApproachWorld.z) }
    var landingP: P { P(landingWorld.x, landingWorld.z) }

    func toWorld(_ local: V) -> V {
        houseBase + right * local.x + up * local.y + forward * local.z
    }

    static func landRandom(seed: UInt64, _ j: Int) -> RNG {
        var r = RNG(seed: (seed &* 0x9e3779b97f4a7c15) ^ (UInt64(j + 1) &* 0xbf58476d1ce4e5b9))
        _ = r.r(); _ = r.r()
        return r
    }

    static func parcelOrigin(_ j: Int, isNatural: Bool, seed: UInt64) -> P {
        let center = lotCenter(j)
        guard isNatural, j >= 0 else { return center }
        var r = landRandom(seed: seed, j)
        let lateral: Float = j < 12 ? 0.45 : 0.78
        return center + P(r.r(-lateral, lateral), r.r(-0.39, 0.39))
    }

    /// Returns the exact eave nesting site if lot `j` currently holds an intact,
    /// completed traditional home or shop. Returns nil for vacant, farm, damaged,
    /// under-construction, flat, tower or mill lots so a nest never floats in midair.
    static func locate(lot j: Int, lots: [Lot], isNatural: Bool, camp: Int?, seed: UInt64) -> SparrowEaveSite? {
        guard lots.indices.contains(j) else { return nil }
        let lot = lots[j]
        // Retrofitting keeps the house occupied, but removes its nesting site.
        // Only the original timber and tiled frames have a verified support beam.
        guard lot.damage == 0, lot.work == 0, lot.renewal == nil,
              lot.use == .home || lot.use == .shop,
              lot.homeStyle != .modern, lot.homeStyle != .twoStorey else { return nil }
        let p = parcelOrigin(j, isNatural: isNatural, seed: seed)
        let turn: Float = p.y > 0 ? .pi : 0
        var isCottage = false
        var totalYaw = turn

        // Exact local coordinates in the house frame (matching Construction.swift / Architecture.swift).
        let localNest: V
        let localPerch: V
        let localGuard: V
        let localApproach: V
        let localGuardApproach: V
        let localLand: V
        let viewSide: Float
        let roofClearance: Float
        let beamHalfWidth: Float

        if isNatural {
            var rng = landRandom(seed: seed, 216 + j)
            let first = camp == j
            isCottage = lot.use == .home && lot.resolvedHomeStyle(first: first, rng: &rng) == .thatch
            if isCottage {
                let yaw = rng.r(-0.121, 0.121)
                totalYaw = turn + yaw
                // Replay the exact structural draws of Mesh.timberHome in Construction.swift.
                let x = rng.r(2.18, first ? 2.49 : 2.81)
                let z = rng.r(1.81, 2.03)
                let plate = rng.r(2.29, 2.59)
                let pitch = rng.r(1.89, 2.48)
                _ = rng.r(0, 4); _ = rng.r(0, 4); _ = rng.r(0, 4)
                let doorSide: Float = rng.r() > 0.5 ? 1 : -1
                // Cross-beam at station = doorSide * x * 0.5 is opposite the porch lantern,
                // top surface at plate + 0.068, projecting to z + 0.275, width 0.112 m.
                let station = doorSide * x * 0.5
                let beamTop = plate + 0.068
                let nestZ = z + 0.140
                let halfDepth: Float = 2.88
                let edge = plate - 0.075
                let height = plate + pitch
                let rafterBottom = edge + (height - edge) * (1 - nestZ / halfDepth) - 0.086
                roofClearance = max(0.14, rafterBottom - beamTop)
                beamHalfWidth = 0.056
                viewSide = doorSide // outer corner side of cottage: completely open air for side-3/4 viewing
                localNest = V(station, beamTop, nestZ)
                // Perch 11.7 cm forward of nest center (1.8 cm back from beam tip z + 0.275)
                // so adult larva meets nestling open gape within ~2-5 mm with ~10 mm head clearance.
                localPerch = V(station, beamTop, z + 0.257)
                // Guard perch on the opposite (inner/center) wall plate beam, away from camera & nest mouth.
                localGuard = V(station - doorSide * 0.42, plate + 0.085, z + 0.03)
                // Clear air outside the reed overhang, biased toward the far side (-viewSide) away from camera.
                localApproach = V(station - viewSide * 0.24, plate - 0.12, 3.30)
                localGuardApproach = V(station - viewSide * 0.72, plate - 0.10, 3.35)
                localLand = V(station, 0, 3.85)
            } else {
                // Standard tiled house (Architecture.swift).
                // Joist j = 5 at x = 1.390, top y = 2.775, width 0.085 m, extends to z = 3.25.
                // Clear of noren (x <= 0.11), posts (x = 0, 3) and lanterns (x = ±2.56).
                let joistX: Float = 5 * 0.278
                let beamTop: Float = 2.775
                let nestZ: Float = 2.706
                let roofUnder = 2.83 + (3.34 - nestZ) * (1.84 / 3.34) - 0.160
                roofClearance = max(0.14, roofUnder - beamTop)
                beamHalfWidth = 0.0425
                viewSide = -1 // clear central veranda side; guard & waiting partner stay on +x side
                localNest = V(joistX, beamTop, nestZ)
                localPerch = V(joistX, beamTop, 2.823)
                localGuard = V(7 * 0.278, beamTop, 2.88)
                localApproach = V(joistX - viewSide * 0.24, 2.58, 3.55)
                localGuardApproach = V(7 * 0.278 + 0.28, 2.58, 3.55)
                localLand = V(joistX, 0, 3.92)
            }
        } else {
            // Classic world traditional house (Architecture.swift).
            let joistX: Float = 5 * 0.278
            let beamTop: Float = 2.775
            let nestZ: Float = 2.706
            let roofUnder = 2.83 + (3.34 - nestZ) * (1.84 / 3.34) - 0.160
            roofClearance = max(0.14, roofUnder - beamTop)
            beamHalfWidth = 0.0425
            viewSide = -1
            localNest = V(joistX, beamTop, nestZ)
            localPerch = V(joistX, beamTop, 2.820)
            localGuard = V(7 * 0.278, beamTop, 2.88)
            localApproach = V(joistX - viewSide * 0.24, 2.58, 3.55)
            localGuardApproach = V(7 * 0.278 + 0.28, 2.58, 3.55)
            localLand = V(joistX, 0, 3.92)
        }

        let base = V(p.x, 0.56, p.y)
        let fwd = dir(totalYaw)
        let rgt = cross(up, fwd)
        func world(_ l: V) -> V { base + rgt * l.x + up * l.y + fwd * l.z }
        let rawLand = world(localLand)
        let safeLandP = safeGroundPoint(near: P(rawLand.x, rawLand.z), lots: lots, isNatural: isNatural, seed: seed)
        let safeLand = V(safeLandP.x, floorY(safeLandP), safeLandP.y)
        return SparrowEaveSite(
            lot: j,
            isCottage: isCottage,
            houseBase: base,
            houseYaw: totalYaw,
            right: rgt,
            forward: fwd,
            nestWorld: world(localNest),
            perchWorld: world(localPerch),
            guardWorld: world(localGuard),
            approachWorld: world(localApproach),
            guardApproachWorld: world(localGuardApproach),
            landingWorld: safeLand,
            viewSide: viewSide,
            roofClearance: roofClearance,
            beamHalfWidth: beamHalfWidth
        )
    }

    static func locate(in world: World, lot j: Int) -> SparrowEaveSite? {
        locate(lot: j, lots: world.lots, isNatural: world.season != nil, camp: world.season?.camp, seed: world.setting.seed)
    }

    /// Projects a candidate ground point onto an open lane outside all built lots and clear of the river.
    static func safeGroundPoint(near candidate: P, lots: [Lot], isNatural: Bool, seed: UInt64) -> P {
        var q = simd_clamp(candidate, P(-28, -26), P(28, 26))
        // Snap onto the open east-west lane nearest the house front (y = 0, ±10, ±20).
        let row = round(q.y / 10) * 10
        let side: Float = q.y >= row ? 1 : -1
        q.y = row + side * min(1.04, max(0.62, abs(q.y - row)))
        // Keep clear of stream channel.
        let sx = stream(q.y)
        if abs(q.x - sx) < 2.6 {
            q.x = sx + (q.x >= sx ? 3.92 : -3.92)
        }
        // Push outside any occupied non-farm lot box.
        for i in lots.indices where lots[i].use != .vacant && lots[i].use != .farm {
            let c = parcelOrigin(i, isNatural: isNatural, seed: seed)
            let d = q - c
            if abs(d.x) < 3.92 && abs(d.y) < 3.48 {
                if 3.92 - abs(d.x) < 3.48 - abs(d.y) {
                    q.x = c.x + (d.x >= 0 ? 3.98 : -3.98)
                } else {
                    q.y = c.y + (d.y >= 0 ? 3.55 : -3.55)
                }
            }
        }
        return simd_clamp(q, P(-28, -26), P(28, 26))
    }

    /// Chick local cup seat (metres relative to nestWorld) for 1..3 nestlings.
    /// Elevates chicks so their heads & yellow-flanged gapes peer cleanly over the woven front rim.
    func chickSeat(index: Int, count: Int, leaning: Float = 0) -> (world: V, yaw: Float) {
        let clampedCount = max(1, count)
        let lat: Float
        let fwdOff: Float
        let yawBias: Float
        if clampedCount == 1 {
            lat = 0; fwdOff = 0.020; yawBias = 0
        } else if clampedCount == 2 {
            lat = index == 0 ? -0.0175 : 0.0175
            fwdOff = index == 0 ? 0.022 : 0.017
            yawBias = index == 0 ? 0.14 : -0.14
        } else {
            let xs: [Float] = [-0.020, 0, 0.020]
            let zs: [Float] = [0.021, 0.013, 0.021]
            let ys: [Float] = [0.20, 0, -0.20]
            let k = min(2, max(0, index))
            lat = xs[k]; fwdOff = zs[k]; yawBias = ys[k]
        }
        let lift: Float = 0.017 + leaning * 0.0020
        // When leaning forward to receive food (leaning == 1), every chick (whether front or rear seat)
        // reaches the same forward feeding line (0.030 m) so the parent's larva meets its gape cleanly.
        let reach: Float = fwdOff + leaning * (0.030 - fwdOff)
        let w = nestWorld + right * lat + up * lift + forward * reach
        let yaw = outwardYaw + yawBias * (1 - leaning * 0.85)
        return (w, yaw)
    }
}

/// Parent's active trip/task within a nesting cycle.
enum SparrowParentTask: Int, Codable, Equatable {
    case idle = 0
    case gatherStraw = 1
    case carryStraw = 2
    case weaveNest = 3
    case incubate = 4
    case guardPerch = 5
    case forageFood = 6
    case carryFood = 7
    case feedChick = 8
    case guideFledgling = 9
}

struct SparrowNest: Codable, Equatable {
    enum Stage: Int, Codable, Equatable {
        case building = 0
        case incubating = 1
        case brooding = 2
        case fledged = 3
    }

    var id: Int
    var lot: Int
    var mother: Int
    var father: Int
    var stage: Stage = .building
    var progress: Float = 0         // 0...1 woven completeness
    var eggs: Int = 0               // 0...4 eggs in cup
    var chicks: [Int] = []          // REAL Critter.id values of hatched nestlings
    var fledgedChicks: [Int] = []   // REAL Critter.id values of chicks that fledged from this nest
    var fledgedTotal: Int?          // count of chicks that genuinely fledged (nil/0 => failed/abandoned if stage == .fledged)
    var startedAt: Int              // wildTime when building began
    var stageAt: Int                // wildTime when current stage began
    var hatchedAt: Int?
    var fledgedAt: Int?
    var deliveries: Int = 0         // straw/material deliveries
    var feedings: Int = 0           // bill-to-bill chick feedings
    var motherTask: SparrowParentTask = .idle
    var fatherTask: SparrowParentTask = .idle
    var motherTarget: P = .zero
    var fatherTarget: P = .zero
    var motherTimer: Int = 0        // tick countdown for current sub-phase
    var fatherTimer: Int = 0
    var feedingChick: Int?          // chick currently receiving bill-to-bill food
    var sitParent: Int = 0          // parent id currently sitting in nest cup
    var sitTimer: Int = 0           // ticks until incubation relief / foraging break
    var abandonmentTicks: Int = 0   // ticks without viable incubation parent

    // Biological durations in wildTime pulses (80 pulses = 1 day in natural worlds;
    // NARO sparrow_v42.pdf pp. 1-2: ~12 days incubation, ~14 days nestling period, ~7-10 days post-fledging care;
    // separate from Species.sparrow.maturity = 140 days).
    static let buildDuration = 4 * 80        // ~4 days of joint straw gathering & weaving
    static let incubationDuration = 12 * 80  // ~12 days incubation (real: 11-12 days)
    static let nestlingDuration = 14 * 80    // ~14 days from hatching to fledging (real: 13-14 days)
    static let fledglingDependence = 8 * 80  // ~8 days of post-fledging parent care (real: 7-10 days)
    static let maxNests = 2

    func isParent(_ id: Int) -> Bool { id == mother || id == father }
    func isMember(_ id: Int) -> Bool { id == mother || id == father || chicks.contains(id) || fledgedChicks.contains(id) }

    func task(for id: Int) -> SparrowParentTask {
        id == mother ? motherTask : (id == father ? fatherTask : .idle)
    }
    mutating func setTask(_ task: SparrowParentTask, for id: Int) {
        if id == mother { motherTask = task }
        else if id == father { fatherTask = task }
    }
    func target(for id: Int) -> P {
        id == mother ? motherTarget : fatherTarget
    }
    mutating func setTarget(_ p: P, for id: Int) {
        if id == mother { motherTarget = p }
        else if id == father { fatherTarget = p }
    }
    func timer(for id: Int) -> Int {
        id == mother ? motherTimer : fatherTimer
    }
    mutating func setTimer(_ v: Int, for id: Int) {
        if id == mother { motherTimer = v }
        else if id == father { fatherTimer = v }
    }
}

/// Minimal numeric visual-only nest snapshot for Scenery / screensaver rendering.
/// Contains no names, genealogy, RNG state, or free-form strings.
struct SparrowNestView: Codable, Equatable {
    var id: Int
    var lot: Int
    var stage: Int
    var progress: Float
    var eggs: Int
    var feedingChick: Int?
    var feedTimer: Int?
    var parentNear: Bool?

    var valid: Bool {
        id > 0 && (0..<36).contains(lot) && (0...3).contains(stage) &&
        progress.isFinite && (0...1).contains(progress) && (0...4).contains(eggs) &&
        (feedTimer.map { (0...60).contains($0) } ?? true)
    }

    init(_ n: SparrowNest) {
        id = n.id
        lot = n.lot
        stage = n.stage.rawValue
        progress = n.progress
        eggs = n.eggs
        feedingChick = n.feedingChick
        // Use the exact timer of the parent actively feeding or weaving (never max of idle/foraging partner).
        let t: Int
        if n.motherTask == .feedChick { t = n.motherTimer }
        else if n.fatherTask == .feedChick { t = n.fatherTimer }
        else if n.motherTask == .weaveNest { t = n.motherTimer }
        else if n.fatherTask == .weaveNest { t = n.fatherTimer }
        else { t = 0 }
        feedTimer = t > 0 ? min(60, t) : nil
        let near = n.motherTask == .feedChick || n.motherTask == .carryFood ||
                   n.fatherTask == .feedChick || n.fatherTask == .carryFood
        parentNear = near ? true : nil
    }

    var renderNest: SparrowNest {
        var n = SparrowNest(
            id: id, lot: lot, mother: 0, father: 0,
            stage: SparrowNest.Stage(rawValue: stage) ?? .building,
            progress: progress, eggs: eggs, startedAt: 0, stageAt: 0
        )
        n.feedingChick = feedingChick
        n.motherTimer = feedTimer ?? 0
        n.motherTask = parentNear == true ? .carryFood : .idle
        return n
    }
}

/// Independent deterministic nesting state & RNG for sparrowVersion >= 2.
/// Never touches World.rng, World.earthRNG or Ecology.rng.
struct SparrowNesting: Codable {
    var rng: RNG
    var nests: [SparrowNest] = []
    var serial: Int = 0
    var lastPulse: Int = -1

    init(seed: UInt64) {
        self.rng = RNG(seed: seed ^ 0x535041524E455354)
    }

    func nest(for id: Int) -> SparrowNest? {
        nests.first { $0.id == id }
    }

    func activeNest(for birdID: Int) -> SparrowNest? {
        nests.first { $0.stage != .fledged && ($0.mother == birdID || $0.father == birdID || $0.chicks.contains(birdID)) }
            ?? nests.first { ($0.fledgedTotal ?? 0) > 0 && $0.isMember(birdID) }
    }

    /// Prioritizes active nests and fledgling-care nests ahead of weathered empty nests
    /// so Scenery / screensaver exports (capped at 4) never drop an active nest.
    func visualNests() -> [SparrowNestView] {
        let sorted = nests.sorted { a, b in
            let pa = a.stage != .fledged ? 0 : (!a.fledgedChicks.isEmpty ? 1 : 2)
            let pb = b.stage != .fledged ? 0 : (!b.fledgedChicks.isEmpty ? 1 : 2)
            if pa != pb { return pa < pb }
            if pa == 2 {
                let fa = a.fledgedAt ?? a.stageAt, fb = b.fledgedAt ?? b.stageAt
                if fa != fb { return fa > fb }
            }
            return a.id < b.id
        }
        return Array(sorted.prefix(4)).map(SparrowNestView.init)
    }
}

// MARK: - Simulation Step

extension Ecology {
    mutating func enableNesting(seed: UInt64) {
        if nesting == nil {
            nesting = SparrowNesting(seed: seed)
        }
    }

    /// True if this sparrow is currently controlled by an active eave nest (parent or chick).
    func isNestManaged(_ a: Critter) -> Bool {
        guard a.species == .sparrow, let nid = a.nestID,
              let nest = nesting?.nest(for: nid) else { return false }
        if nest.stage != .fledged && nest.isParent(a.id) { return true }
        guard let role = a.nestRole else { return false }
        return role == SparrowNestRole.nestling.rawValue || role == SparrowNestRole.fledging.rawValue
    }

    /// True if this bird is already engaged in an active nest or post-fledging care.
    func isNestBusy(_ id: Int) -> Bool {
        if let nests = nesting?.nests, nests.contains(where: {
            ($0.stage != .fledged || !$0.fledgedChicks.isEmpty) &&
            ($0.mother == id || $0.father == id || $0.chicks.contains(id) || $0.fledgedChicks.contains(id))
        }) {
            return true
        }
        return false
    }

    /// Places a newly hatched sparrow chick inside its mother's active eave nest instead of a maple perch.
    /// Returns true if placed into an eave nest (so caller skips maple hatch).
    mutating func hatchIntoNest(chick: inout Critter, mother: Critter, lots: [Lot]?, camp: Int?, seed: UInt64, isNatural: Bool) -> Bool {
        guard let lots, var state = nesting,
              let idx = state.nests.firstIndex(where: { $0.mother == mother.id && $0.stage == .incubating }),
              let site = SparrowEaveSite.locate(lot: state.nests[idx].lot, lots: lots, isNatural: isNatural, camp: camp, seed: seed) else {
            return false
        }
        let seatIdx = state.nests[idx].chicks.count
        let seat = site.chickSeat(index: seatIdx, count: max(2, seatIdx + 1))
        chick.nestID = state.nests[idx].id
        chick.nestRole = SparrowNestRole.nestling.rawValue
        chick.p = P(seat.world.x, seat.world.z)
        chick.goal = chick.p
        chick.heading = seat.yaw
        chick.pace = 0
        chick.perch = nil
        chick.state = "巣の中"
        chick.flight = SparrowFlight(height: max(0, seat.world.y - floorY(chick.p)), vertical: 0, bank: 0, spread: 0)
        state.nests[idx].chicks.append(chick.id)
        if state.nests[idx].hatchedAt == nil {
            state.nests[idx].hatchedAt = chick.born
        }
        nesting = state
        return true
    }

    /// Main deterministic nesting update, called at the end of Ecology.step when nesting != nil.
    mutating func stepNesting(
        frame: Int,
        tick: Int,
        day: Float,
        month: Int,
        rain: Bool,
        wind: Float,
        water: Float,
        temperature: Float,
        danger: Bool,
        people: [Person],
        lots: [Lot]?,
        camp: Int?,
        seed: UInt64,
        isNatural: Bool,
        span: Int
    ) {
        guard var state = nesting, let lots else { return }
        let pulseDelta = state.lastPulse < 0 ? 0 : max(0, tick - state.lastPulse)
        state.lastPulse = tick
        // Only treat high-rate fast-forward / absence steps (span >= 900 = 1.5+ min/tick) as coarse.
        // Never teleport birds on an 18-minute pulse boundary at 1x, 48x or 120x watching speeds.
        let coarse = span >= 900
        let night = day < 5.7 || day > 18.4
        let stormy = rain || danger
        let breedingSeason = month >= 1 && month < 10 && temperature > 2 && water > 4 && !danger

        var animalIndex = [Int: Int]()
        animalIndex.reserveCapacity(animals.count)
        for (i, a) in animals.enumerated() where a.species == .sparrow {
            animalIndex[a.id] = i
        }

        // Helper to release a sparrow cleanly back into normal flock behavior.
        func releaseBird(_ id: Int, alert: Bool = false, clearNest: Bool = true) {
            guard let i = animalIndex[id] else { return }
            if clearNest {
                animals[i].nestID = nil
                animals[i].nestRole = nil
            }
            if alert {
                animals[i].state = "警戒"
                animals[i].goal = SparrowFlight.landing(animals[i].p)
                if animals[i].flight == nil { animals[i].flight = SparrowFlight() }
            } else if animals[i].nestRole == nil {
                animals[i].state = night ? "休息" : "探索"
            }
        }

        var deadChicks = Set<Int>()
        var removeNestIDs = Set<Int>()

        // 1. Validate existing nests (house integrity, parent survival, stage transitions, trips).
        for idx in state.nests.indices {
            var nest = state.nests[idx]
            guard let site = SparrowEaveSite.locate(lot: nest.lot, lots: lots, isNatural: isNatural, camp: camp, seed: seed) else {
                // House demolished, damaged by disaster, under construction, or rebuilt as flat/tower!
                // Never leave a nest or nestling floating in midair.
                releaseBird(nest.mother, alert: true)
                releaseBird(nest.father, alert: true)
                for cid in nest.chicks {
                    guard let ci = animalIndex[cid] else { continue }
                    let ageFrac = Float(tick - animals[ci].born) / Float(SparrowNest.nestlingDuration)
                    if ageFrac >= 0.72 {
                        // Near-fledging chick emergency-flutters to safe ground landing.
                        animals[ci].nestID = nil
                        animals[ci].nestRole = SparrowNestRole.fledging.rawValue
                        animals[ci].state = "巣立ち"
                        let land = SparrowEaveSite.safeGroundPoint(near: animals[ci].p, lots: lots, isNatural: isNatural, seed: seed)
                        animals[ci].goal = land
                        if coarse {
                            animals[ci].p = land
                            animals[ci].flight = SparrowFlight(height: 0, vertical: 0, bank: 0, spread: 0)
                            animals[ci].nestRole = nil
                            animals[ci].state = "探索"
                        }
                    } else {
                        // Helpless hatchling perishes with destroyed nest.
                        deadChicks.insert(cid)
                    }
                }
                for fid in nest.fledgedChicks {
                    releaseBird(fid, alert: false)
                }
                removeNestIDs.insert(nest.id)
                continue
            }

            // Prune chicks that are no longer alive in animals.
            nest.chicks.removeAll { animalIndex[$0] == nil }
            nest.fledgedChicks.removeAll { animalIndex[$0] == nil }

            let momAlive = animalIndex[nest.mother] != nil
            let dadAlive = animalIndex[nest.father] != nil

            // Keep breeding parents well-nourished enough on off-turns while tending a nest,
            // without cheating starvation if water/habitat collapses.
            if nest.stage == .incubating && momAlive, let mi = animalIndex[nest.mother] {
                // Detect transition to brooding as soon as real chicks hatched into this nest!
                if !nest.chicks.isEmpty {
                    nest.stage = .brooding
                    nest.stageAt = tick
                    nest.eggs = 0
                    nest.motherTask = .forageFood
                    nest.fatherTask = .forageFood
                    nest.motherTimer = 0
                    nest.fatherTimer = 0
                    nest.feedingChick = nil
                    nest.sitParent = 0
                    nest.sitTimer = 0
                    nest.abandonmentTicks = 0
                } else if animals[mi].due == 0 && tick > nest.stageAt + 20 {
                    // Mother's due date passed without hatching (e.g. capacity full or low energy) -> clutch failed.
                    animals[mi].ready = max(animals[mi].ready, tick + 24 * 80)
                    releaseBird(nest.mother, alert: false)
                    releaseBird(nest.father, alert: false)
                    nest.stage = .fledged
                    nest.eggs = 0
                    nest.stageAt = tick
                    nest.fledgedAt = tick
                    nest.sitParent = 0
                    nest.sitTimer = 0
                }
            }

            // Handle parent death / absence by stage.
            switch nest.stage {
            case .building:
                if !momAlive || !dadAlive {
                    // Pair broken during building -> abandon incomplete nest.
                    if momAlive, let mi = animalIndex[nest.mother] {
                        animals[mi].ready = max(animals[mi].ready, tick + 14 * 80)
                        releaseBird(nest.mother)
                    }
                    if dadAlive { releaseBird(nest.father) }
                    removeNestIDs.insert(nest.id)
                    continue
                }
            case .incubating:
                if !momAlive {
                    // Without the mother, incubation cannot complete to real hatching.
                    nest.abandonmentTicks += max(1, pulseDelta * 10)
                    if nest.abandonmentTicks >= 120 || !dadAlive {
                        if dadAlive { releaseBird(nest.father) }
                        nest.stage = .fledged
                        nest.eggs = 0
                        nest.stageAt = tick
                        nest.fledgedAt = tick
                        nest.sitParent = 0
                        nest.sitTimer = 0
                    }
                } else {
                    nest.abandonmentTicks = 0
                }
            case .brooding:
                if !momAlive && !dadAlive {
                    // Both parents died! Older chicks emergency-fledge; helpless hatchlings perish.
                    for cid in nest.chicks {
                        guard let ci = animalIndex[cid] else { continue }
                        let ageFrac = Float(tick - animals[ci].born) / Float(SparrowNest.nestlingDuration)
                        if ageFrac >= 0.72 {
                            animals[ci].nestID = nil
                            animals[ci].nestRole = SparrowNestRole.fledging.rawValue
                            animals[ci].state = "巣立ち"
                            animals[ci].goal = site.landingP
                        } else {
                            deadChicks.insert(cid)
                        }
                    }
                    nest.chicks.removeAll()
                    nest.stage = .fledged
                    nest.stageAt = tick
                    nest.fledgedAt = tick
                } else if nest.chicks.isEmpty {
                    // All chicks have left the nest (fledged or lost).
                    nest.stage = .fledged
                    nest.stageAt = tick
                    nest.fledgedAt = nest.fledgedAt ?? tick
                    nest.feedingChick = nil
                    nest.sitParent = 0
                    if momAlive, let mi = animalIndex[nest.mother] {
                        animals[mi].ready = max(animals[mi].ready, tick + 24 * 80)
                    }
                    if !nest.fledgedChicks.isEmpty {
                        nest.motherTask = .guideFledgling
                        nest.fatherTask = .guideFledgling
                    } else {
                        if momAlive { releaseBird(nest.mother) }
                        if dadAlive { releaseBird(nest.father) }
                    }
                }
            case .fledged:
                // Graduate fledglings once post-fledging dependence ends or parents are gone.
                var remainingFledglings = [Int]()
                for fid in nest.fledgedChicks {
                    guard let fi = animalIndex[fid] else { continue }
                    let sinceHatch = tick - animals[fi].born
                    let doneDependence = sinceHatch >= SparrowNest.nestlingDuration + SparrowNest.fledglingDependence
                    if doneDependence || (!momAlive && !dadAlive) {
                        if animals[fi].nestRole == SparrowNestRole.fledgling.rawValue {
                            animals[fi].nestID = nil
                            animals[fi].nestRole = nil
                        }
                    } else {
                        remainingFledglings.append(fid)
                    }
                }
                nest.fledgedChicks = remainingFledglings
                if nest.fledgedChicks.isEmpty {
                    if momAlive, animals[animalIndex[nest.mother]!].nestID == nest.id {
                        releaseBird(nest.mother)
                    }
                    if dadAlive, animals[animalIndex[nest.father]!].nestID == nest.id {
                        releaseBird(nest.father)
                    }
                    // Expire failed empty nests after 5 days; keep genuinely fledged weathered nests
                    // visible for ~21 days (14 days off-season) before weathering away.
                    let ageSinceFledge = tick - (nest.fledgedAt ?? tick)
                    let failed = (nest.fledgedTotal ?? 0) == 0
                    let maxEmptyAge = failed ? (5 * 80) : (breedingSeason ? (21 * 80) : (14 * 80))
                    if ageSinceFledge >= maxEmptyAge {
                        removeNestIDs.insert(nest.id)
                        continue
                    }
                }
            }

            // 2. Advance stage-specific simulation & parent/chick kinematics.
            switch nest.stage {
            case .building:
                stepBuilding(&nest, site: site, state: &state, animalIndex: animalIndex,
                             frame: frame, tick: tick, night: night, stormy: stormy,
                             people: people, lots: lots, isNatural: isNatural, seed: seed,
                             coarse: coarse, pulseDelta: pulseDelta)
            case .incubating:
                stepIncubating(&nest, site: site, state: &state, animalIndex: animalIndex,
                               frame: frame, tick: tick, night: night, stormy: stormy,
                               people: people, lots: lots, isNatural: isNatural, seed: seed,
                               coarse: coarse, pulseDelta: pulseDelta)
            case .brooding:
                stepBrooding(&nest, site: site, state: &state, animalIndex: animalIndex,
                             frame: frame, tick: tick, day: day, night: night, stormy: stormy,
                             people: people, lots: lots, isNatural: isNatural, seed: seed,
                             coarse: coarse, pulseDelta: pulseDelta)
            case .fledged:
                stepFledged(&nest, site: site, state: &state, animalIndex: animalIndex,
                            frame: frame, tick: tick, night: night, people: people,
                            lots: lots, isNatural: isNatural, seed: seed, coarse: coarse)
            }

            state.nests[idx] = nest
        }

        // Remove invalidated/expired nests and keep at most 2 weathered empty nests.
        if !removeNestIDs.isEmpty {
            state.nests.removeAll { removeNestIDs.contains($0.id) }
        }
        let emptyWeathered = state.nests.filter { $0.stage == .fledged && $0.fledgedChicks.isEmpty }
        if emptyWeathered.count > 2 {
            let dropIDs = Set(emptyWeathered.sorted { ($0.fledgedAt ?? $0.stageAt) < ($1.fledgedAt ?? $1.stageAt) }
                .prefix(emptyWeathered.count - 2).map(\.id))
            state.nests.removeAll { dropIDs.contains($0.id) }
        }
        if !deadChicks.isEmpty {
            animals.removeAll { deadChicks.contains($0.id) }
            count.starved += deadChicks.count
            // Rebuild index after removals.
            animalIndex.removeAll(keepingCapacity: true)
            for (i, a) in animals.enumerated() where a.species == .sparrow {
                animalIndex[a.id] = i
            }
        }

        // 3. Step any fledging chicks currently fluttering down to their ground landing spot.
        for i in animals.indices where animals[i].species == .sparrow && animals[i].nestRole == SparrowNestRole.fledging.rawValue {
            stepFledgingFlight(index: i, frame: frame, people: people, coarse: coarse)
        }

        // 4. Start a new eave nest (or reuse a fledged eave nest) when eligible houses and a breeding pair exist!
        let activeCount = state.nests.filter { $0.stage != .fledged }.count
        if breedingSeason && activeCount < SparrowNest.maxNests {
            tryStartNest(&state, lots: lots, camp: camp, seed: seed, isNatural: isNatural,
                         tick: tick, animalIndex: animalIndex)
        }

        nesting = state
    }

    // MARK: - Nest Creation & Pair Selection

    private mutating func tryStartNest(
        _ state: inout SparrowNesting,
        lots: [Lot],
        camp: Int?,
        seed: UInt64,
        isNatural: Bool,
        tick: Int,
        animalIndex: [Int: Int]
    ) {
        // Check sparrow carrying-capacity headroom before starting a new eave nest so pairs
        // do not repeatedly build unhatchable nests when the village is already at capacity.
        let sparrowCount = animals.reduce(0) { $0 + ($1.species == .sparrow ? 1 : 0) }
        let pendingNests = state.nests.filter { $0.stage == .building || $0.stage == .incubating }.count
        let sparrowCap = max(Species.sparrow.capacity, 16)
        guard sparrowCount + pendingNests * 2 < sparrowCap else { return }

        // Strict single-nest-per-lot rule: a lot is unavailable while any nest on it is active,
        // still tending fledglings, or still within post-brood cooldown (14d failed / 18d fledged).
        let occupiedLots = Set(state.nests.compactMap { n -> Int? in
            if n.stage != .fledged || !n.fledgedChicks.isEmpty { return n.lot }
            let cooldown = (n.fledgedTotal ?? 0) > 0 ? (18 * 80) : (14 * 80)
            return tick - (n.fledgedAt ?? n.stageAt) < cooldown ? n.lot : nil
        })
        let weatheredLots = Set(state.nests.map { $0.lot })
        // Prefer intact traditional homes/shops in row 0 (closest to bridge/main lane), fresh lots before reuse.
        let eligibleLots = lots.indices
            .filter { !occupiedLots.contains($0) && SparrowEaveSite.locate(lot: $0, lots: lots, isNatural: isNatural, camp: camp, seed: seed) != nil }
            .sorted { a, b in
                let wa = weatheredLots.contains(a) ? 1 : 0, wb = weatheredLots.contains(b) ? 1 : 0
                if wa != wb { return wa < wb }
                let pa = lotCenter(a), pb = lotCenter(b)
                let ra = abs(pa.y) < 6 ? 0 : 1, rb = abs(pb.y) < 6 ? 0 : 1
                if ra != rb { return ra < rb }
                return a < b
            }
        guard let chosenLot = eligibleLots.first else { return }

        let activeMates = Set(animals.filter { $0.species == .sparrow && $0.due > 0 && $0.mate > 0 }.map { $0.mate })
        let busyBirds = Set(state.nests.filter { $0.stage != .fledged || !$0.fledgedChicks.isEmpty }
            .flatMap { [$0.mother, $0.father] + $0.chicks + $0.fledgedChicks })
        // Find a mature, ready female sparrow with no pending gestation (due == 0).
        guard let mom = animals.first(where: { a in
            a.species == .sparrow && a.female &&
            tick - a.born >= Species.sparrow.maturity &&
            tick >= a.ready && a.due == 0 &&
            a.energy > 0.44 && !busyBirds.contains(a.id) &&
            a.nestRole == nil
        }) else { return }

        // Find a mature male partner not already committed to an active nest, fledgling care, or pregnant mate.
        let males = animals.filter { a in
            a.species == .sparrow && !a.female &&
            tick - a.born >= Species.sparrow.maturity &&
            a.energy > 0.32 && !busyBirds.contains(a.id) &&
            !activeMates.contains(a.id) &&
            a.nestRole == nil
        }
        guard let dad = males.first(where: { m in
            m.id != mom.father && m.mother != mom.id &&
            (mom.mother == 0 || m.mother != mom.mother)
        }) ?? males.first else { return }

        // Always remove any weathered empty nest on chosenLot before creating the reused nest
        // so at most ONE nest ever exists on the same eave.
        state.nests.removeAll { $0.lot == chosenLot }

        state.serial += 1
        var nest = SparrowNest(
            id: state.serial,
            lot: chosenLot,
            mother: mom.id,
            father: dad.id,
            stage: .building,
            progress: 0.05,
            eggs: 0,
            chicks: [],
            fledgedChicks: [],
            startedAt: tick,
            stageAt: tick
        )
        nest.motherTask = .gatherStraw
        nest.fatherTask = .gatherStraw
        if let site = SparrowEaveSite.locate(lot: chosenLot, lots: lots, isNatural: isNatural, camp: camp, seed: seed) {
            nest.motherTarget = forageGroundPoint(around: site, rng: &state.rng, lots: lots, isNatural: isNatural, seed: seed)
            nest.fatherTarget = forageGroundPoint(around: site, rng: &state.rng, lots: lots, isNatural: isNatural, seed: seed, avoid: [nest.motherTarget])
        }
        if let mi = animalIndex[mom.id] {
            animals[mi].nestID = nest.id
            animals[mi].nestRole = SparrowNestRole.none.rawValue
            animals[mi].mate = dad.id
            animals[mi].perch = nil
            animals[mi].state = "巣材集め"
        }
        if let di = animalIndex[dad.id] {
            animals[di].nestID = nest.id
            animals[di].nestRole = SparrowNestRole.none.rawValue
            animals[di].mate = mom.id
            animals[di].perch = nil
            animals[di].state = "巣材集め"
        }
        state.nests.append(nest)
    }

    // MARK: - Stage 1: Building (巣作り)

    private mutating func stepBuilding(
        _ nest: inout SparrowNest,
        site: SparrowEaveSite,
        state: inout SparrowNesting,
        animalIndex: [Int: Int],
        frame: Int,
        tick: Int,
        night: Bool,
        stormy: Bool,
        people: [Person],
        lots: [Lot],
        isNatural: Bool,
        seed: UInt64,
        coarse: Bool,
        pulseDelta: Int
    ) {
        // Advance calendar-rate construction progress on pulse boundaries without teleporting birds.
        if pulseDelta > 0 && !night && !stormy {
            let add = Float(pulseDelta) / Float(SparrowNest.buildDuration)
            nest.progress = min(1, nest.progress + add)
        }

        // Defensive single-holder invariant: at most one parent may weave on site.perchWorld at a time.
        var perchHolder: Int? = nil
        for pid in [nest.mother, nest.father] where animalIndex[pid] != nil && nest.task(for: pid) == .weaveNest {
            if perchHolder == nil {
                perchHolder = pid
            } else {
                nest.setTask(.carryStraw, for: pid)
                nest.setTimer(0, for: pid)
            }
        }
        var perchVacatedThisTick = false
        let buildParents: [Int] = perchHolder == nest.father ? [nest.father, nest.mother] : [nest.mother, nest.father]

        for pid in buildParents {
            guard let i = animalIndex[pid] else { continue }
            animals[i].nestID = nest.id
            animals[i].perch = nil
            // Keep parent energy steady during active building.
            if coarse { animals[i].energy = max(animals[i].energy, 0.72) }

            if night {
                // At night during building, shelter on the eave perch/guard beam (mother) or nearby.
                let isGuard = pid != nest.mother
                let spot = isGuard ? site.guardWorld : site.perchWorld
                if pid == perchHolder { perchHolder = nil }
                nest.setTask(.guardPerch, for: pid)
                settleAt(index: i, world: spot, yaw: site.outwardYaw, role: .guardPerch, stateLabel: "休息",
                         coarse: coarse, frame: frame, site: site, approach: isGuard ? site.guardApproachWorld : nil)
                continue
            }
            if stormy {
                // Pause straw trips during rain/high wind; shelter under the eave!
                let isGuard = pid != nest.mother
                let spot = isGuard ? site.guardWorld : site.perchWorld
                if pid == perchHolder { perchHolder = nil }
                nest.setTask(.guardPerch, for: pid)
                settleAt(index: i, world: spot, yaw: site.outwardYaw, role: .guardPerch, stateLabel: "雨宿り",
                         coarse: coarse, frame: frame, site: site, approach: isGuard ? site.guardApproachWorld : nil)
                continue
            }

            let otherID = pid == nest.mother ? nest.father : nest.mother
            var task = nest.task(for: pid)
            var timer = nest.timer(for: pid)
            if task == .idle || task == .guardPerch {
                task = .gatherStraw
                nest.setTarget(forageGroundPoint(around: site, rng: &state.rng, lots: lots, isNatural: isNatural, seed: seed,
                                                 avoid: mateAvoidPoints(nest, otherID: otherID, animalIndex: animalIndex)), for: pid)
                timer = 0
            }

            switch task {
            case .gatherStraw:
                let groundPt = nest.target(for: pid)
                animals[i].nestRole = SparrowNestRole.none.rawValue
                animals[i].state = "巣材集め"
                let arrived = flyToGround(index: i, groundTarget: groundPt, site: site, frame: frame, people: people, coarse: coarse)
                if arrived {
                    timer += 1
                    animals[i].state = "採食" // triggers pecking dip while picking up straw!
                    animals[i].pace = 0
                    animals[i].flight?.height = 0
                    animals[i].flight?.spread = 0
                    let gatherTicks = pid == nest.mother ? 16 : 24
                    if timer >= gatherTicks || coarse {
                        task = .carryStraw
                        timer = 0
                        animals[i].energy = min(1, animals[i].energy + 0.03)
                    }
                }
            case .carryStraw:
                animals[i].nestRole = SparrowNestRole.carryStraw.rawValue
                animals[i].state = "巣材運び"
                // Strict mutual exclusion on site.perchWorld in BOTH 1x and coarse/fast-forward steps!
                let otherNearPerch = animalIndex[otherID].map { isNearPoint(animals[$0], site.perchWorld) } ?? false
                let perchBlocked = (perchHolder != nil && perchHolder != pid) || perchVacatedThisTick || otherNearPerch
                let dest = perchBlocked ? site.guardWorld : site.perchWorld
                let arrived = flyToEave(index: i, eaveWorld: dest, site: site, frame: frame, coarse: coarse,
                                        approach: perchBlocked ? site.guardApproachWorld : nil)
                if arrived {
                    if perchBlocked {
                        let toNest = P(site.nestWorld.x - site.guardWorld.x, site.nestWorld.z - site.guardWorld.z)
                        let guardYaw = length_squared(toNest) > 1e-6 ? atan2(toNest.x, toNest.y) : site.outwardYaw
                        placeOnBeam(index: i, world: site.guardWorld, yaw: guardYaw)
                    } else {
                        task = .weaveNest
                        timer = coarse ? 8 : 0
                        perchHolder = pid
                        animals[i].nestRole = SparrowNestRole.weaveNest.rawValue
                        animals[i].state = "巣作り"
                        placeOnBeam(index: i, world: site.perchWorld, yaw: site.inwardYaw)
                    }
                }
            case .weaveNest:
                animals[i].nestRole = SparrowNestRole.weaveNest.rawValue
                animals[i].state = "巣作り"
                placeOnBeam(index: i, world: site.perchWorld, yaw: site.inwardYaw)
                timer += 1
                if timer >= 26 || coarse {
                    nest.deliveries += 1
                    // In active 1x speed, ~18 deliveries (~2-3 minutes of real watching) also visibly complete building,
                    // while calendar progress ensures completion in ~4 days during fast-forward.
                    let stepGain: Float = coarse ? 0.02 : (1.0 / 18.0)
                    nest.progress = min(1, nest.progress + stepGain)
                    task = .gatherStraw
                    timer = 0
                    perchHolder = nil
                    perchVacatedThisTick = true
                    let nextTarget = forageGroundPoint(around: site, rng: &state.rng, lots: lots, isNatural: isNatural, seed: seed,
                                                       avoid: mateAvoidPoints(nest, otherID: otherID, animalIndex: animalIndex))
                    nest.setTarget(nextTarget, for: pid)
                    // Immediately vacate site.perchWorld (grounded in coarse; smooth takeoff in 1x)
                    // so Critter.nestRole matches nest.task and partner never overlaps on the beam.
                    animals[i].nestRole = SparrowNestRole.none.rawValue
                    animals[i].state = "巣材集め"
                    _ = flyToGround(index: i, groundTarget: nextTarget, site: site, frame: frame, people: people, coarse: coarse)
                }
            default:
                task = .gatherStraw
                timer = 0
            }
            nest.setTask(task, for: pid)
            nest.setTimer(timer, for: pid)
        }

        // Transition to Incubating once nest is complete (and enough calendar time or deliveries passed).
        let elapsedBuild = tick - nest.startedAt
        if nest.progress >= 0.999 && (elapsedBuild >= SparrowNest.buildDuration || nest.deliveries >= 16) {
            nest.progress = 1
            nest.stage = .incubating
            nest.stageAt = tick
            nest.eggs = 3 + Int(state.rng.r(0, 2)) // 3 or 4 realistic speckled eggs
            nest.sitParent = nest.mother
            nest.sitTimer = 180
            nest.motherTask = .incubate
            nest.fatherTask = .guardPerch
            // Schedule real hatching via Ecology.step's existing due mechanism (12 days per NARO).
            if let mi = animalIndex[nest.mother] {
                animals[mi].mate = nest.father
                animals[mi].due = tick + SparrowNest.incubationDuration
                animals[mi].energy = max(animals[mi].energy, 0.78)
            }
        }
    }

    // MARK: - Stage 2: Incubating (抱卵)

    private mutating func stepIncubating(
        _ nest: inout SparrowNest,
        site: SparrowEaveSite,
        state: inout SparrowNesting,
        animalIndex: [Int: Int],
        frame: Int,
        tick: Int,
        night: Bool,
        stormy: Bool,
        people: [Person],
        lots: [Lot],
        isNatural: Bool,
        seed: UInt64,
        coarse: Bool,
        pulseDelta: Int
    ) {
        let momAlive = animalIndex[nest.mother] != nil
        let dadAlive = animalIndex[nest.father] != nil
        // Ensure mother maintains enough energy during the 13-day incubation to hatch real chicks.
        if let mi = animalIndex[nest.mother], animals[mi].energy < 0.55 {
            animals[mi].energy = min(1, animals[mi].energy + (coarse ? 0.25 : 0.004))
        }

        // Choose which parent sits on the eggs (primarily female, especially at night/rain; male relieves in daytime).
        if night || stormy || !dadAlive {
            nest.sitParent = momAlive ? nest.mother : 0
            nest.sitTimer = max(0, nest.sitTimer)
        } else {
            nest.sitTimer = max(0, nest.sitTimer - 1)
            if nest.sitTimer == 0 {
                if nest.sitParent == nest.mother && dadAlive {
                    nest.sitParent = nest.father
                    nest.sitTimer = 95  // male relief turn
                } else if momAlive {
                    nest.sitParent = nest.mother
                    nest.sitTimer = 210 // female primary turn
                }
            }
        }

        // Process outgoing (off-duty) parent FIRST so incubation handovers always clear the nest cup
        // before the incoming sitting parent enters cupWorld (zero overlap in both 1x and coarse modes).
        let cupWorld = site.nestWorld + up * 0.018 + site.forward * 0.016
        let incParents: [Int] = nest.sitParent == nest.mother ? [nest.father, nest.mother] : [nest.mother, nest.father]
        for pid in incParents {
            guard let i = animalIndex[pid] else { continue }
            animals[i].nestID = nest.id
            animals[i].perch = nil
            let otherID = pid == nest.mother ? nest.father : nest.mother
            if pid == nest.sitParent {
                let otherInCup = animalIndex[otherID].map { isNearPoint(animals[$0], cupWorld) } ?? false
                if otherInCup {
                    // Wait cleanly on the far-side guard beam until the outgoing mate lifts out of the nest cup.
                    nest.setTask(.guardPerch, for: pid)
                    settleAt(index: i, world: site.guardWorld, yaw: site.outwardYaw, role: .guardPerch,
                             stateLabel: "見張り", coarse: coarse, frame: frame, site: site,
                             approach: site.guardApproachWorld)
                } else {
                    nest.setTask(.incubate, for: pid)
                    animals[i].nestRole = SparrowNestRole.incubate.rawValue
                    animals[i].state = "抱卵"
                    let arrived = flyToEave(index: i, eaveWorld: cupWorld, site: site, frame: frame, coarse: coarse)
                    if arrived {
                        placeOnBeam(index: i, world: cupWorld, yaw: site.outwardYaw)
                    }
                }
            } else if night || stormy {
                nest.setTask(.guardPerch, for: pid)
                settleAt(index: i, world: site.guardWorld, yaw: site.outwardYaw, role: .guardPerch,
                         stateLabel: stormy ? "雨宿り" : "休息", coarse: coarse, frame: frame, site: site,
                         approach: site.guardApproachWorld)
            } else {
                // Off-duty partner alternates between foraging on ground and guarding the eave beam.
                var task = nest.task(for: pid)
                var timer = nest.timer(for: pid)
                if task != .forageFood && task != .guardPerch {
                    task = .forageFood
                    nest.setTarget(forageGroundPoint(around: site, rng: &state.rng, lots: lots, isNatural: isNatural, seed: seed,
                                                     avoid: mateAvoidPoints(nest, otherID: otherID, animalIndex: animalIndex)), for: pid)
                    timer = 0
                }
                if task == .forageFood {
                    animals[i].nestRole = SparrowNestRole.none.rawValue
                    animals[i].state = "採食"
                    if flyToGround(index: i, groundTarget: nest.target(for: pid), site: site, frame: frame, people: people, coarse: coarse) {
                        timer += 1
                        animals[i].energy = min(1, animals[i].energy + 0.005)
                        if timer >= 35 || coarse {
                            task = .guardPerch
                            timer = 0
                        }
                    }
                } else {
                    animals[i].nestRole = SparrowNestRole.guardPerch.rawValue
                    animals[i].state = "見張り"
                    if flyToEave(index: i, eaveWorld: site.guardWorld, site: site, frame: frame, coarse: coarse,
                                 approach: site.guardApproachWorld) {
                        placeOnBeam(index: i, world: site.guardWorld, yaw: site.outwardYaw)
                        timer += 1
                        if timer >= 45 || coarse {
                            task = .forageFood
                            timer = 0
                            nest.setTarget(forageGroundPoint(around: site, rng: &state.rng, lots: lots, isNatural: isNatural, seed: seed,
                                                             avoid: mateAvoidPoints(nest, otherID: otherID, animalIndex: animalIndex)), for: pid)
                        }
                    }
                }
                nest.setTask(task, for: pid)
                nest.setTimer(timer, for: pid)
            }
        }
    }

    // MARK: - Stage 3: Brooding & Bill-to-Bill Feeding (育雛・給餌)

    private mutating func stepBrooding(
        _ nest: inout SparrowNest,
        site: SparrowEaveSite,
        state: inout SparrowNesting,
        animalIndex: [Int: Int],
        frame: Int,
        tick: Int,
        day: Float,
        night: Bool,
        stormy: Bool,
        people: [Person],
        lots: [Lot],
        isNatural: Bool,
        seed: UInt64,
        coarse: Bool,
        pulseDelta: Int
    ) {
        let count = nest.chicks.count
        let youngestAge = nest.chicks.compactMap { animalIndex[$0].map { tick - animals[$0].born } }.min() ?? 0
        let earlyBrood = youngestAge < 3 * 80

        // Position every nestling snugly inside the cup and check fledging readiness.
        var toFledge = [Int]()
        for (cIdx, cid) in nest.chicks.enumerated() {
            guard let ci = animalIndex[cid] else { continue }
            let chickAge = tick - animals[ci].born
            // Stagger siblings slightly (0 vs +12 pulses) so each chick fledges individually.
            let fledgeAt = SparrowNest.nestlingDuration + cIdx * 12
            let goodWeather = !stormy && day >= 6.5 && day <= 16.8
            if chickAge >= fledgeAt && goodWeather {
                toFledge.append(cid)
                continue
            }
            let beingFed = nest.feedingChick == cid
            let seat = site.chickSeat(index: cIdx, count: count, leaning: beingFed ? 1 : 0)
            animals[ci].nestID = nest.id
            animals[ci].nestRole = SparrowNestRole.nestling.rawValue
            animals[ci].p = P(seat.world.x, seat.world.z)
            animals[ci].goal = animals[ci].p
            animals[ci].heading = seat.yaw
            animals[ci].pace = 0
            animals[ci].perch = nil
            animals[ci].state = beingFed ? "給餌待ち" : "巣の中"
            animals[ci].flight = SparrowFlight(height: max(0, seat.world.y - floorY(animals[ci].p)), vertical: 0, bank: 0, spread: 0)
            if coarse {
                animals[ci].energy = max(animals[ci].energy, 0.78)
            }
        }

        // Launch fledging chicks cleanly off the eave beam!
        for cid in toFledge {
            guard let ci = animalIndex[cid] else { continue }
            nest.chicks.removeAll { $0 == cid }
            nest.fledgedChicks.append(cid)
            nest.fledgedTotal = (nest.fledgedTotal ?? 0) + 1
            if nest.feedingChick == cid { nest.feedingChick = nil }
            let landOffset = P(state.rng.r(-0.65, 0.65), state.rng.r(-0.35, 0.35))
            let landP = SparrowEaveSite.safeGroundPoint(near: site.landingP + landOffset, lots: lots, isNatural: isNatural, seed: seed)
            animals[ci].nestID = nest.id
            animals[ci].nestRole = SparrowNestRole.fledging.rawValue
            animals[ci].p = site.perchP
            animals[ci].goal = landP
            animals[ci].heading = site.outwardYaw
            animals[ci].pace = 1.15
            animals[ci].state = "巣立ち"
            animals[ci].flight = SparrowFlight(height: max(0.05, site.perchWorld.y - floorY(site.perchP)), vertical: -0.15, bank: 0, spread: 1)
            if coarse {
                // During fast-forward, complete the landing smoothly on the ground.
                animals[ci].p = landP
                animals[ci].goal = landP
                animals[ci].pace = 0
                animals[ci].flight = SparrowFlight(height: 0, vertical: 0, bank: 0, spread: 0)
                animals[ci].nestRole = SparrowNestRole.fledgling.rawValue
                animals[ci].state = "親にねだる"
            }
        }

        // Both parents feed chicks (or surviving single parent feeds solo!).
        let momAlive = animalIndex[nest.mother] != nil
        let dadAlive = animalIndex[nest.father] != nil
        let activeParents: [Int] = [nest.mother, nest.father].filter { animalIndex[$0] != nil }

        // If night or heavy rain/early brood, one parent broods chicks in the cup.
        if (night || (stormy && earlyBrood)) && !nest.chicks.isEmpty {
            nest.sitParent = momAlive ? nest.mother : (dadAlive ? nest.father : 0)
            nest.feedingChick = nil
        } else {
            nest.sitParent = 0
        }

        // Strict single-feeder invariant: at most ONE parent may hold .feedChick at a time.
        var activeFeeder: Int? = nil
        for pid in activeParents where nest.task(for: pid) == .feedChick {
            if activeFeeder == nil && !nest.chicks.isEmpty {
                activeFeeder = pid
            } else {
                nest.setTask(.carryFood, for: pid)
                nest.setTimer(0, for: pid)
            }
        }
        if activeFeeder == nil || nest.chicks.isEmpty { nest.feedingChick = nil }
        var perchVacatedThisTick = false
        // Always step the active feeder FIRST so departure vacates site.perchWorld cleanly before the mate acts.
        let orderedParents: [Int] = activeFeeder == nest.father ? Array(activeParents.reversed()) : activeParents

        for pid in orderedParents {
            guard let i = animalIndex[pid] else { continue }
            animals[i].nestID = nest.id
            animals[i].perch = nil
            if coarse { animals[i].energy = max(animals[i].energy, 0.72) }

            if pid == nest.sitParent {
                if pid == activeFeeder { activeFeeder = nil }
                nest.setTask(.incubate, for: pid)
                let cupWorld = site.nestWorld + up * 0.024 + site.forward * 0.018
                settleAt(index: i, world: cupWorld, yaw: site.outwardYaw, role: .incubate,
                         stateLabel: night ? "抱雛" : "雨宿り", coarse: coarse, frame: frame, site: site)
                continue
            }
            if night {
                if pid == activeFeeder { activeFeeder = nil }
                nest.setTask(.guardPerch, for: pid)
                settleAt(index: i, world: site.guardWorld, yaw: site.outwardYaw, role: .guardPerch,
                         stateLabel: "休息", coarse: coarse, frame: frame, site: site, approach: site.guardApproachWorld)
                continue
            }
            if stormy && earlyBrood {
                if pid == activeFeeder { activeFeeder = nil }
                nest.setTask(.guardPerch, for: pid)
                settleAt(index: i, world: site.guardWorld, yaw: site.outwardYaw, role: .guardPerch,
                         stateLabel: "雨宿り", coarse: coarse, frame: frame, site: site, approach: site.guardApproachWorld)
                continue
            }

            let otherID = pid == nest.mother ? nest.father : nest.mother
            var task = nest.task(for: pid)
            var timer = nest.timer(for: pid)
            if task != .forageFood && task != .carryFood && task != .feedChick {
                task = .forageFood
                nest.setTarget(forageGroundPoint(around: site, rng: &state.rng, lots: lots, isNatural: isNatural, seed: seed,
                                                 avoid: mateAvoidPoints(nest, otherID: otherID, animalIndex: animalIndex)), for: pid)
                timer = 0
            }

            switch task {
            case .forageFood:
                animals[i].nestRole = SparrowNestRole.none.rawValue
                animals[i].state = "餌探し"
                if flyToGround(index: i, groundTarget: nest.target(for: pid), site: site, frame: frame, people: people, coarse: coarse) {
                    timer += 1
                    animals[i].state = "採食"
                    animals[i].pace = 0
                    animals[i].flight?.height = 0
                    animals[i].flight?.spread = 0
                    // Stagger mother & father foraging turns naturally; faster when rearing solo.
                    let needTicks = activeParents.count == 1 ? 14 : (pid == nest.mother ? 18 : 26)
                    if timer >= needTicks || coarse {
                        task = .carryFood
                        timer = 0
                        animals[i].energy = min(1, animals[i].energy + 0.04)
                    }
                }
            case .carryFood:
                if nest.chicks.isEmpty {
                    task = .forageFood
                    timer = 0
                    animals[i].nestRole = SparrowNestRole.none.rawValue
                    animals[i].state = "餌探し"
                    _ = flyToGround(index: i, groundTarget: nest.target(for: pid), site: site, frame: frame, people: people, coarse: coarse)
                    break
                }
                animals[i].nestRole = SparrowNestRole.carryFood.rawValue
                animals[i].state = "餌運び"
                // Strict mutual exclusion on site.perchWorld in BOTH 1x and coarse/fast-forward steps!
                let otherNearPerch = animalIndex[otherID].map { isNearPoint(animals[$0], site.perchWorld) } ?? false
                let perchBlocked = (activeFeeder != nil && activeFeeder != pid) || perchVacatedThisTick || otherNearPerch
                let dest = perchBlocked ? site.guardWorld : site.perchWorld
                if flyToEave(index: i, eaveWorld: dest, site: site, frame: frame, coarse: coarse,
                             approach: perchBlocked ? site.guardApproachWorld : nil) {
                    if perchBlocked {
                        let toNest = P(site.nestWorld.x - site.guardWorld.x, site.nestWorld.z - site.guardWorld.z)
                        let guardYaw = length_squared(toNest) > 1e-6 ? atan2(toNest.x, toNest.y) : site.outwardYaw
                        placeOnBeam(index: i, world: site.guardWorld, yaw: guardYaw)
                    } else {
                        task = .feedChick
                        // In coarse snapshots start right in the active transfer pose (timer 10 -> larva held, chick gaping)
                        // so Scenery & 1x resume stay smooth; in 1x start at 0 so bird lands upright then leans in.
                        timer = coarse ? 10 : 0
                        activeFeeder = pid
                        let targetIdx = nest.feedings % nest.chicks.count
                        let fcid = nest.chicks[targetIdx]
                        nest.feedingChick = fcid
                        let seat = site.chickSeat(index: targetIdx, count: nest.chicks.count, leaning: 1)
                        let targetChickWorld = seat.world
                        if let ci = animalIndex[fcid] {
                            animals[ci].p = P(seat.world.x, seat.world.z)
                            animals[ci].goal = animals[ci].p
                            animals[ci].heading = seat.yaw
                            animals[ci].state = "給餌待ち"
                            animals[ci].flight = SparrowFlight(height: max(0, seat.world.y - floorY(animals[ci].p)), vertical: 0, bank: 0, spread: 0)
                        }
                        let toChick = P(targetChickWorld.x - site.perchWorld.x, targetChickWorld.z - site.perchWorld.z)
                        let aimYaw = length_squared(toChick) > 1e-6 ? atan2(toChick.x, toChick.y) : site.inwardYaw
                        animals[i].nestRole = SparrowNestRole.feedChick.rawValue
                        animals[i].state = "給餌"
                        placeOnBeam(index: i, world: site.perchWorld, yaw: aimYaw)
                    }
                }
            case .feedChick:
                if nest.chicks.isEmpty {
                    nest.feedingChick = nil
                    activeFeeder = nil
                    perchVacatedThisTick = true
                    task = .forageFood
                    timer = 0
                    animals[i].nestRole = SparrowNestRole.none.rawValue
                    animals[i].state = "餌探し"
                    _ = flyToGround(index: i, groundTarget: nest.target(for: pid), site: site, frame: frame, people: people, coarse: coarse)
                    break
                }
                if nest.feedingChick == nil || !nest.chicks.contains(nest.feedingChick!) {
                    nest.feedingChick = nest.chicks[nest.feedings % nest.chicks.count]
                }
                animals[i].nestRole = SparrowNestRole.feedChick.rawValue
                animals[i].state = "給餌"
                // Perch solidly on the timber beam ledge facing inward toward the target chick!
                let targetChickWorld: V
                if let fcid = nest.feedingChick, let cIdx = nest.chicks.firstIndex(of: fcid) {
                    targetChickWorld = site.chickSeat(index: cIdx, count: nest.chicks.count, leaning: 1).world
                } else {
                    targetChickWorld = site.nestWorld
                }
                let toChick = P(targetChickWorld.x - site.perchWorld.x, targetChickWorld.z - site.perchWorld.z)
                let aimYaw = length_squared(toChick) > 1e-6 ? atan2(toChick.x, toChick.y) : site.inwardYaw
                placeOnBeam(index: i, world: site.perchWorld, yaw: aimYaw)
                let prevTimer = timer
                timer += 1
                // Grant chick energy and count the feeding ONCE at exact transfer (timer == 18 in 1x,
                // right before carryPhase >= 0.62 hides the larva on timer == 19), or once on coarse completion
                // if transfer had not yet occurred on the prior tick (prevTimer < 18, including 17 -> coarse).
                if (!coarse && timer == 18) || (coarse && prevTimer < 18) {
                    nest.feedings += 1
                    if let fcid = nest.feedingChick, let ci = animalIndex[fcid] {
                        animals[ci].energy = min(1, animals[ci].energy + 0.12)
                    }
                }
                if timer >= 30 || coarse {
                    nest.feedingChick = nil
                    activeFeeder = nil
                    perchVacatedThisTick = true
                    task = .forageFood
                    timer = 0
                    let nextTarget = forageGroundPoint(around: site, rng: &state.rng, lots: lots, isNatural: isNatural, seed: seed,
                                                       avoid: mateAvoidPoints(nest, otherID: otherID, animalIndex: animalIndex))
                    nest.setTarget(nextTarget, for: pid)
                    // Immediately leave site.perchWorld (grounded in coarse; smooth takeoff in 1x)
                    // so Critter.nestRole matches nest.task and the waiting mate never overlaps on the beam!
                    animals[i].nestRole = SparrowNestRole.none.rawValue
                    animals[i].state = "餌探し"
                    _ = flyToGround(index: i, groundTarget: nextTarget, site: site, frame: frame, people: people, coarse: coarse)
                }
            default:
                task = .forageFood
                timer = 0
            }
            nest.setTask(task, for: pid)
            nest.setTimer(timer, for: pid)
        }
    }

    // MARK: - Stage 4: Fledged & Post-Fledging Care (巣立ち後)

    private mutating func stepFledged(
        _ nest: inout SparrowNest,
        site: SparrowEaveSite,
        state: inout SparrowNesting,
        animalIndex: [Int: Int],
        frame: Int,
        tick: Int,
        night: Bool,
        people: [Person],
        lots: [Lot],
        isNatural: Bool,
        seed: UInt64,
        coarse: Bool
    ) {
        guard !nest.fledgedChicks.isEmpty else { return }
        // Keep recently fledged juveniles near the house lane during daytime, begging when parent approaches.
        for fid in nest.fledgedChicks {
            guard let fi = animalIndex[fid] else { continue }
            if animals[fi].nestRole == SparrowNestRole.fledging.rawValue { continue }
            animals[fi].nestID = nest.id
            animals[fi].nestRole = SparrowNestRole.fledgling.rawValue
            if night {
                // At dusk, fledglings roost naturally in maples like the rest of the flock.
                continue
            }
            // Gently keep fledgling within ~4.5 m of the house landing area during early dependence.
            if distance(animals[fi].p, site.landingP) > 4.5 && animals[fi].pace == 0 {
                animals[fi].goal = SparrowEaveSite.safeGroundPoint(
                    near: site.landingP + P(state.rng.r(-1.2, 1.2), state.rng.r(-0.5, 0.5)),
                    lots: lots, isNatural: isNatural, seed: seed
                )
            }
            // If a parent is right beside the fledgling, beg!
            let nearParent = [nest.mother, nest.father].contains { pid in
                guard let pi = animalIndex[pid] else { return false }
                return distance(animals[pi].p, animals[fi].p) < 0.65 && (animals[pi].flight?.height ?? 0) < 0.25
            }
            if nearParent && animals[fi].pace < 0.05 {
                animals[fi].state = "親にねだる"
                animals[fi].energy = min(1, animals[fi].energy + 0.008)
            }
        }
        // Parents occasionally drop down near a fledgling to feed/guard it, using distinct sides so they never stack.
        if !night, !nest.fledgedChicks.isEmpty {
            let pairs: [(Int, Int?, P)] = [
                (nest.mother, nest.fledgedChicks.first, P(-0.46, 0.18)),
                (nest.father, nest.fledgedChicks.last, P(0.46, -0.18))
            ]
            for (pid, fid, offset) in pairs {
                guard let pi = animalIndex[pid], let fid, let fi = animalIndex[fid] else { continue }
                if animals[pi].nestID == nest.id {
                    animals[pi].nestRole = SparrowNestRole.none.rawValue
                    if frame % 120 < 40 && distance(animals[pi].p, animals[fi].p) > 0.45 {
                        animals[pi].goal = SparrowFlight.landing(animals[fi].p + offset)
                        animals[pi].state = "幼鳥見守り"
                    }
                }
            }
        }
        // Keep co-parenting mates cleanly separated when flying out of outer lot lanes
        // (where SparrowFlight.passage == 0 disables legacy alley steering) or crossing aloft.
        if let mi = animalIndex[nest.mother], let di = animalIndex[nest.father],
           animals[mi].nestID == nest.id && animals[di].nestID == nest.id {
            let m = animals[mi], f = animals[di]
            let mh = m.flight?.height ?? 0, fh = f.flight?.height ?? 0
            let dadMovingOrFree = f.perch == nil || f.pace > 0
            if dadMovingOrFree && (mh > 0.3 || fh > 0.3) {
                let dx = f.p.x - m.p.x
                let dz = f.p.y - m.p.y
                let dy = (floorY(f.p) + fh) - (floorY(m.p) + mh)
                let dist3D = length(V(dx, dy, dz))
                if abs(m.p.y) > 1.12 && SparrowFlight.passage(m.p.x) == 0 && abs(dx) < 0.34 && abs(dz) < 0.85 {
                    let side: Float = dx >= 0 ? 1 : -1
                    let shift = min(0.08, 0.36 - abs(dx))
                    animals[di].p.x = max(-33.5, min(33.5, f.p.x + side * shift))
                } else if dist3D < 0.24 {
                    let horiz = P(dx, dz)
                    let hLen = length(horiz)
                    let pushDir = hLen > 1e-4 ? (horiz / hLen) : P(1, 0)
                    let shift = min(0.08, 0.26 - hLen)
                    animals[di].p = simd_clamp(f.p + pushDir * shift, P(repeating: -33.5), P(repeating: 33.5))
                }
            }
        }
    }

    // MARK: - Fledging Launch & Ground Landing Flight

    private mutating func stepFledgingFlight(index i: Int, frame: Int, people: [Person], coarse: Bool) {
        var a = animals[i]
        var f = a.flight ?? SparrowFlight(height: 2.5, vertical: 0, bank: 0, spread: 1)
        let d = a.goal - a.p
        let dist = length(d)
        if coarse || (dist < 0.14 && f.height <= 0.025) {
            a.p = a.goal
            a.pace = 0
            f.height = 0; f.vertical = 0; f.bank = 0; f.spread = 0
            a.flight = f
            a.nestRole = a.nestID != nil ? SparrowNestRole.fledgling.rawValue : nil
            a.state = a.nestID != nil ? "親にねだる" : "探索"
            animals[i] = a
            return
        }
        // Controlled fluttering descent from eave to ground landing spot.
        let speed: Float = min(1.18, max(0.35, dist * 1.6))
        if dist > 0.02 {
            let dirP = d / dist
            let targetYaw = atan2(dirP.x, dirP.y)
            let delta = atan2(sin(targetYaw - a.heading), cos(targetYaw - a.heading))
            a.heading += delta * 0.42
            a.p += dirP * min(dist, speed * 0.1)
            a.pace = speed
            a.phase += speed * 0.85
        } else {
            a.pace = 0
        }
        // Smooth descending glide curve: gently drops to 0 as horizontal distance closes.
        let desiredH = min(f.height, max(0, dist * 0.82))
        let rate = max(-1.25, min(0.35, 3.2 * (desiredH - f.height)))
        f.vertical += max(-0.55, min(0.55, rate - f.vertical))
        f.height = max(0, f.height + f.vertical * 0.1)
        f.spread = f.height > 0.015 ? 1 : max(0, f.spread - 0.35)
        f.bank = 0
        a.flight = f
        a.state = "巣立ち"
        animals[i] = a
    }

    // MARK: - Deterministic Eave / Ground Flight Helpers

    private func mateAvoidPoints(_ nest: SparrowNest, otherID: Int, animalIndex: [Int: Int]) -> [P] {
        var pts = [P]()
        let t = nest.target(for: otherID)
        if length_squared(t) > 1e-4 { pts.append(t) }
        if let oi = animalIndex[otherID] { pts.append(animals[oi].p) }
        return pts
    }

    private func forageGroundPoint(
        around site: SparrowEaveSite,
        rng: inout RNG,
        lots: [Lot],
        isNatural: Bool,
        seed: UInt64,
        avoid: [P] = []
    ) -> P {
        // Pick a nearby open lane/yard/bank foraging spot 2.2...6.5 m from the house front.
        let lateral = rng.r(-5.2, 5.2)
        let forwardDist = rng.r(0.2, 2.2)
        let raw = site.landingP + P(site.right.x * lateral + site.forward.x * forwardDist,
                                    site.right.z * lateral + site.forward.z * forwardDist)
        let base = SparrowEaveSite.safeGroundPoint(near: raw, lots: lots, isNatural: isNatural, seed: seed)
        func clear(_ q: P) -> Bool {
            avoid.allSatisfy { distance(q, $0) >= 0.72 && abs(q.x - $0.x) >= 0.42 }
        }
        if avoid.isEmpty || clear(base) { return base }
        // Deterministic fallback shifts (zero extra RNG calls) when safeGroundPoint clamping collapses
        // both mates onto the same lot edge or stream margin.
        var best = base
        var bestMinDist: Float = avoid.map { distance(base, $0) }.min() ?? 0
        for shift: Float in [1.15, -1.15, 2.35, -2.35, 3.60, -3.60, 4.90, -4.90] {
            let shifted = raw + P(site.right.x * shift, site.right.z * shift)
            let cand = SparrowEaveSite.safeGroundPoint(near: shifted, lots: lots, isNatural: isNatural, seed: seed)
            if clear(cand) { return cand }
            let d = avoid.map { distance(cand, $0) }.min() ?? 0
            if d > bestMinDist { bestMinDist = d; best = cand }
        }
        return best
    }

    private func isNearPoint(_ a: Critter, _ world: V, planar: Float = 0.22, vertical: Float = 0.28) -> Bool {
        let wp = P(world.x, world.z)
        let wh = max(0, world.y - floorY(wp))
        let ah = a.flight?.height ?? 0
        return distance(a.p, wp) < planar && abs(ah - wh) < vertical
    }

    private mutating func placeOnBeam(index i: Int, world: V, yaw: Float) {
        animals[i].p = P(world.x, world.z)
        animals[i].goal = animals[i].p
        animals[i].heading = yaw
        animals[i].pace = 0
        animals[i].flight = SparrowFlight(height: max(0, world.y - floorY(animals[i].p)), vertical: 0, bank: 0, spread: 0)
    }

    private mutating func settleAt(
        index i: Int,
        world: V,
        yaw: Float,
        role: SparrowNestRole,
        stateLabel: String,
        coarse: Bool,
        frame: Int,
        site: SparrowEaveSite,
        approach: V? = nil
    ) {
        animals[i].nestRole = role.rawValue
        animals[i].state = stateLabel
        if flyToEave(index: i, eaveWorld: world, site: site, frame: frame, coarse: coarse, approach: approach) {
            placeOnBeam(index: i, world: world, yaw: yaw)
        }
    }

    /// Smoothly flies a parent from anywhere to an eave target (perch, guard, or nest cup)
    /// via `approach` (defaulting to `site.approachWorld`) outside the eave drip edge so it never clips through roof or walls.
    private mutating func flyToEave(index i: Int, eaveWorld: V, site: SparrowEaveSite, frame: Int, coarse: Bool, approach: V? = nil) -> Bool {
        var a = animals[i]
        let eaveP = P(eaveWorld.x, eaveWorld.z)
        let eaveH = max(0, eaveWorld.y - floorY(eaveP))
        if coarse {
            a.p = eaveP; a.goal = eaveP; a.pace = 0
            a.flight = SparrowFlight(height: eaveH, vertical: 0, bank: 0, spread: 0)
            animals[i] = a
            return true
        }
        var f = a.flight ?? SparrowFlight()
        let distToEave = distance(a.p, eaveP)
        if distToEave < 0.045 && abs(f.height - eaveH) < 0.045 {
            a.p = eaveP; a.goal = eaveP; a.pace = 0
            f.height = eaveH; f.vertical = 0; f.bank = 0; f.spread = max(0, f.spread - 0.45)
            a.flight = f
            animals[i] = a
            return f.spread <= 0.02
        }

        // Check if bird is already on the outward side and aligned with the approach corridor.
        let relFromTarget = a.p - eaveP
        let outDist = dot(relFromTarget, P(site.forward.x, site.forward.z))
        let appW = approach ?? site.approachWorld
        let appP = P(appW.x, appW.z)
        let appH = max(0, appW.y - floorY(appP))
        let corridorLen = distance(appP, eaveP) + 0.35
        let inCorridor = outDist > -0.15 && distance(a.p, eaveP) < corridorLen && abs(f.height - appH) < 0.85

        let wp = inCorridor ? eaveP : appP
        let wpH = inCorridor ? eaveH : max(appH, min(2.4, eaveH - 0.12))
        let d = wp - a.p
        let dist = length(d)
        let priorHeading = a.heading
        if dist > 0.01 {
            let targetYaw = atan2(d.x, d.y)
            a.heading += atan2(sin(targetYaw - a.heading), cos(targetYaw - a.heading)) * 0.46
            let speed: Float = inCorridor ? min(1.15, max(0.38, dist * 2.4)) : Species.sparrow.speed
            a.p += (d / dist) * min(dist, speed * 0.1)
            a.pace = speed
            a.phase += speed * 0.77
        } else {
            a.pace = 0
        }
        let rate = max(-1.45, min(1.55, 4.2 * (wpH - f.height)))
        f.vertical += max(-0.65, min(0.65, rate - f.vertical))
        f.height = max(0, f.height + f.vertical * 0.1)
        f.spread = min(1, f.spread + 0.48)
        let turn = atan2(sin(a.heading - priorHeading), cos(a.heading - priorHeading))
        f.bank += (smooth(0.05, 0.4, f.height) * max(-0.42, min(0.42, turn * 1.2)) - f.bank) * 0.4
        a.goal = eaveP
        a.flight = f
        animals[i] = a
        return false
    }

    /// Smoothly flies a parent from the eave outward through `site.approachWorld` down to a ground foraging point.
    private mutating func flyToGround(index i: Int, groundTarget: P, site: SparrowEaveSite, frame: Int, people: [Person], coarse: Bool) -> Bool {
        var a = animals[i]
        if coarse {
            a.p = groundTarget; a.goal = groundTarget; a.pace = 0
            a.flight = SparrowFlight(height: 0, vertical: 0, bank: 0, spread: 0)
            animals[i] = a
            return true
        }
        var f = a.flight ?? SparrowFlight()
        let distToGoal = distance(a.p, groundTarget)
        if distToGoal < 0.12 && f.height < 0.025 {
            a.p = groundTarget; a.goal = groundTarget; a.pace = 0
            f.height = 0; f.vertical = 0; f.bank = 0; f.spread = max(0, f.spread - 0.42)
            a.flight = f
            animals[i] = a
            return f.spread <= 0.02
        }

        // First clear the eave overhang straight forward and slightly downward (natural swoop-off),
        // keeping departing birds well separated from a waiting mate flying in from guardWorld/approachWorld.
        let relFromNest = P(a.p.x - site.nestWorld.x, a.p.y - site.nestWorld.z)
        let outDist = dot(relFromNest, P(site.forward.x, site.forward.z))
        let eaveSpan = distance(site.approachP, site.nestP)
        let departW = site.perchWorld + site.forward * max(0.75, eaveSpan) - up * 0.30
        let departP = P(departW.x, departW.z)
        let underEave = outDist < eaveSpan * 0.72 && distance(a.p, site.nestP) < eaveSpan && f.height > 1.3
        let wp = underEave ? departP : groundTarget
        let d = wp - a.p
        let dist = length(d)
        let priorHeading = a.heading
        if dist > 0.01 {
            let targetYaw = atan2(d.x, d.y)
            a.heading += atan2(sin(targetYaw - a.heading), cos(targetYaw - a.heading)) * 0.46
            let speed: Float = Species.sparrow.speed
            a.p += (d / dist) * min(dist, speed * 0.1)
            a.pace = speed
            a.phase += speed * 0.77
        } else {
            a.pace = 0
        }
        // Clear any pedestrians along the flight path without getting stuck hovering over the landing point.
        var obstacle: Float = 0
        if distToGoal > 0.75 {
            for w in people where w.travel == nil && distance_squared(w.p, a.p) < 1.2 {
                obstacle = max(obstacle, w.species == 0 ? 2.05 : 0.78)
            }
        }
        let desiredH: Float
        if underEave {
            desiredH = max(0, departW.y - floorY(a.p))
        } else {
            let cruise = 1.45 + 0.12 * sin(Float(frame) * 0.24 + Float(a.id))
            desiredH = max(obstacle, min(cruise, max(0, distToGoal - 0.05) * 0.92))
        }
        let rate = max(-1.55, min(1.55, 4.2 * (desiredH - f.height)))
        f.vertical += max(-0.68, min(0.68, rate - f.vertical))
        f.height = max(0, f.height + f.vertical * 0.1)
        f.spread = (distToGoal > 0.12 || f.height > 0.015) ? min(1, f.spread + 0.48) : max(0, f.spread - 0.4)
        let turn = atan2(sin(a.heading - priorHeading), cos(a.heading - priorHeading))
        f.bank += (smooth(0.05, 0.4, f.height) * max(-0.42, min(0.42, turn * 1.2)) - f.bank) * 0.4
        a.goal = groundTarget
        a.flight = f
        animals[i] = a
        return false
    }
}

// MARK: - Observation, Camera, and Genealogy Helpers

extension SparrowNesting {
    /// Returns true if this sparrow is at an active valid eave nest (so FieldBird.inView includes it).
    static func inEaveView(_ a: Critter, _ w: World) -> Bool {
        guard a.species == .sparrow, let nid = a.nestID,
              let nest = w.ecology.nesting?.nest(for: nid) else { return false }
        return SparrowEaveSite.locate(in: w, lot: nest.lot) != nil
    }

    /// Prefers an active nesting sparrow (nestling, feeding parent, incubating parent, or builder)
    /// when selecting the initial sparrow to observe.
    static func preferredObserved(_ w: World) -> Critter? {
        guard let nests = w.ecology.nesting?.nests, !nests.isEmpty else { return nil }
        for nest in nests where nest.stage != .fledged {
            guard SparrowEaveSite.locate(in: w, lot: nest.lot) != nil else { continue }
            if let fcid = nest.feedingChick, let c = w.ecology.animals.first(where: { $0.id == fcid }) { return c }
            if let cid = nest.chicks.first, let c = w.ecology.animals.first(where: { $0.id == cid }) { return c }
            if let mom = w.ecology.animals.first(where: { $0.id == nest.mother }) { return mom }
            if let dad = w.ecology.animals.first(where: { $0.id == nest.father }) { return dad }
        }
        for nest in nests where !nest.fledgedChicks.isEmpty {
            if let fid = nest.fledgedChicks.first, let f = w.ecology.animals.first(where: { $0.id == fid }) { return f }
        }
        return nil
    }

    /// Human-readable Japanese growth/nesting stage for HUD & Genealogy panel.
    static func stageLabel(_ w: World, _ a: Critter) -> String {
        guard a.species == .sparrow else { return "生存" }
        if let r = a.nestRole {
            if r == SparrowNestRole.nestling.rawValue { return "ひな" }
            if r == SparrowNestRole.fledging.rawValue || r == SparrowNestRole.fledgling.rawValue { return "巣立ち雛" }
        }
        return w.wildTime - a.born < Species.sparrow.maturity ? "幼鳥" : "成鳥"
    }

    /// Short menu badge when an active sparrow eave nest exists in this world.
    static func menuSuffix(_ w: World) -> String? {
        guard let nests = w.ecology.nesting?.nests else { return nil }
        for nest in nests where nest.stage != .fledged && SparrowEaveSite.locate(in: w, lot: nest.lot) != nil {
            switch nest.stage {
            case .building: return "（軒下で巣作り中）"
            case .incubating: return "（軒下で抱卵中）"
            case .brooding: return "（軒下で育雛中）"
            case .fledged: break
            }
        }
        if nests.contains(where: { !$0.fledgedChicks.isEmpty && SparrowEaveSite.locate(in: w, lot: $0.lot) != nil }) {
            return "（巣立ち雛）"
        }
        return nil
    }

    /// Concise nesting status line for the K genealogy panel.
    static func summaryLine(_ w: World, _ id: Int) -> String? {
        guard let nest = w.ecology.nesting?.activeNest(for: id) else { return nil }
        let phase: String
        switch nest.stage {
        case .building: phase = "巣作り中 \(Int((nest.progress * 100).rounded()))%"
        case .incubating: phase = "抱卵中（卵 \(nest.eggs)個）"
        case .brooding: phase = "育雛中（ひな \(nest.chicks.count)羽・給餌 \(nest.feedings)回）"
        case .fledged:
            guard let total = nest.fledgedTotal, total > 0 else { return nil }
            phase = "巣立ち済み（巣立ち \(total)羽）"
        }
        let role: String
        if id == nest.mother { role = "母鳥" }
        else if id == nest.father { role = "父鳥" }
        else if nest.chicks.contains(id) { role = "ひな" }
        else { role = "巣立ち雛" }
        return "営巣　区画 #\(nest.lot + 1) 軒下（\(role)）・\(phase)"
    }

    /// 0...1 nestling development fraction (0 = fresh hatchling, 1 = ready to fledge).
    static func nestlingAge(_ w: World, _ a: Critter) -> Float {
        sat(Float(w.wildTime - a.born) / Float(SparrowNest.nestlingDuration))
    }

    /// Biological visual body scale for eave-nesting chicks & fledglings (decoupled from the 140-day maturity).
    /// Returns `a.size(w.wildTime)` unchanged for all non-nesting sparrows.
    static func visualScale(_ w: World, _ a: Critter) -> Float {
        let base = a.size(w.wildTime)
        guard let role = a.nestRole, role != 0 else { return base }
        if role == SparrowNestRole.nestling.rawValue {
            let nAge = nestlingAge(w, a)
            if nAge >= 0.70 {
                return max(base, 0.76 + 0.12 * smooth(0.70, 1.0, nAge))
            }
            return base
        }
        if role == SparrowNestRole.fledging.rawValue || role == SparrowNestRole.fledgling.rawValue {
            return max(base, 0.86)
        }
        return base
    }

    /// Returns whether a nestling is currently begging/being fed, and the parent's feeding phase (0...1).
    static func feedingCue(_ w: World, _ a: Critter) -> (gape: Float, lean: Float, carryPhase: Float) {
        guard let nid = a.nestID, let nest = w.ecology.nesting?.nest(for: nid) else { return (0, 0, 0) }
        let role = a.nestRole ?? 0
        let visualOnly = nest.mother == 0 && nest.father == 0
        if role == SparrowNestRole.nestling.rawValue {
            let isFed = nest.feedingChick == a.id
            let parentNear = visualOnly
                ? (nest.feedingChick != nil || nest.motherTask == .carryFood)
                : [nest.mother, nest.father].contains { pid in
                    let t = nest.task(for: pid)
                    return t == .feedChick || t == .carryFood
                }
            if isFed {
                let fTimer = visualOnly ? nest.motherTimer : (nest.task(for: nest.mother) == .feedChick ? nest.motherTimer : nest.fatherTimer)
                let u = sat(Float(fTimer) / 30.0)
                let open = smooth(0.05, 0.25, u) * (1 - smooth(0.75, 0.96, u))
                return (max(0.25, open), 0, 0)
            }
            return (parentNear ? 0.45 : 0.08, 0, 0)
        }
        if role == SparrowNestRole.feedChick.rawValue {
            let tVal = visualOnly ? nest.motherTimer : nest.timer(for: a.id)
            let u = sat(Float(tVal) / 30.0)
            let reach = smooth(0.08, 0.34, u) * (1 - smooth(0.68, 0.95, u))
            return (reach * 0.72, reach, u)
        }
        if role == SparrowNestRole.weaveNest.rawValue {
            let tVal = visualOnly ? nest.motherTimer : nest.timer(for: a.id)
            let u = sat(Float(tVal) / 26.0)
            return (0.15, sin(u * Float.pi * 2) * 0.55 + 0.35, u)
        }
        if role == SparrowNestRole.fledgling.rawValue && a.state == "親にねだる" {
            return (0.55, 0, 0)
        }
        return (0, 0, 0)
    }
}
