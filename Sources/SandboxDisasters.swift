import Foundation
import simd

enum DisasterKind: Int, CaseIterable, Codable {
    case explosion = 21
    case meteor = 22
    case tsunami = 23
    case heavyMeteor = 24
    case giantMeteor = 25

    var isMeteor: Bool { self == .meteor || leavesCrater }
    var leavesCrater: Bool { self == .heavyMeteor || self == .giantMeteor }

    var title: String {
        switch self {
        case .explosion: return "爆発"
        case .meteor: return "隕石"
        case .heavyMeteor: return "大型隕石"
        case .giantMeteor: return "特大隕石"
        case .tsunami: return "津波"
        }
    }

    var newsTitle: String {
        switch self {
        case .explosion: return "爆発が発生しました"
        case .meteor: return "隕石が落下しました"
        case .heavyMeteor: return "大型隕石が落下しました"
        case .giantMeteor: return "特大隕石が落下しました"
        case .tsunami: return "津波が発生しました"
        }
    }

    var actionTitle: String {
        switch self {
        case .explosion: return "爆発を起こす"
        case .meteor: return "隕石を落とす"
        case .heavyMeteor: return "大型隕石を落とす"
        case .giantMeteor: return "特大隕石を落とす"
        case .tsunami: return "津波を起こす"
        }
    }

    func stage(at age: Int) -> String {
        switch self {
        case .explosion: return age < 8 ? "衝撃波" : "煙が広がる"
        case .meteor, .heavyMeteor, .giantMeteor:
            if age < Self.meteorImpactTick { return "接近中" }
            return age < Self.meteorImpactTick + 23 ? "衝突" : "衝突跡"
        case .tsunami:
            if age < Self.waveArrivalTick { return "接近中" }
            return age < Self.waveTravelEndTick ? "波が押し寄せる" : "波が引く"
        }
    }

    static let meteorImpactTick = 19
    static let waveArrivalTick = 62
    static let waveTravelEndTick = 80
    static let waveHalfWidth: Float = 10
    static let waveStart: Float = -44

    var previewRadius: Float {
        switch self {
        case .explosion: return 7
        case .meteor: return 9
        case .heavyMeteor: return 13
        case .giantMeteor: return 18
        case .tsunami: return Self.waveHalfWidth
        }
    }

    var activeTicks: Int {
        switch self {
        case .explosion: return 100
        case .meteor: return 90
        case .heavyMeteor: return 115
        case .giantMeteor: return 145
        case .tsunami: return 125
        }
    }

    var lifetimeTicks: Int { isMeteor ? 850 : activeTicks }

    var craterRadius: Float {
        switch self {
        case .heavyMeteor: return 6.8
        case .giantMeteor: return 10.4
        default: return 0
        }
    }

    var craterDepth: Float {
        switch self {
        case .heavyMeteor: return 1.9
        case .giantMeteor: return 3.1
        default: return 0
        }
    }

    var damageTicks: Int {
        switch self {
        case .meteor: return 360
        case .heavyMeteor: return 560
        case .giantMeteor: return 780
        default: return 240
        }
    }

    func permits(_ p: P, coastal: Bool) -> Bool {
        p.x.isFinite && p.y.isFinite && abs(p.x) < 31 && abs(p.y) < 31
            && (self != .tsunami || coastal)
    }

    static func waveFront(at target: P, age: Float) -> Float {
        let arrival = Float(waveArrivalTick)
        if age <= arrival { return waveStart + (target.y - waveStart) * sat(age / arrival) }
        return target.y + 9 * sat((age - arrival) / Float(waveTravelEndTick - waveArrivalTick))
    }

    func valid(_ event: Event, coastal: Bool) -> Bool {
        permits(event.p, coastal: coastal) && event.name == nil && event.agreement == nil
            && event.branchID == nil && event.recipient == nil && event.rim == nil
            && event.cupReturn == nil && event.span == nil
    }
}

struct ImpactCrater: Codable, Equatable {
    let center: P
    let kind: DisasterKind
    let impactTick: Int
    var radius: Float { kind.craterRadius }
    var depth: Float { kind.craterDepth }

    func displacement(at point: P) -> Float {
        let fraction = distance_squared(center, point) / (radius * radius)
        guard fraction < 1 else { return 0 }
        let inner = 1 - fraction
        let lip = smooth(0.64, 0.81, fraction) * (1 - smooth(0.81, 1, fraction))
        return depth * (0.13 * lip - inner * inner)
    }

    func blocksWalking(_ point: P) -> Bool {
        let limit = radius * 0.74
        return distance_squared(center, point) < limit * limit
    }

    func overlaps(_ parcel: P) -> Bool {
        let separation = simd_max(abs(parcel - center) - P(3.45, 3.1), P.zero)
        return length(separation) < radius * 0.82
    }
}

extension World {
    func impactDisplacement(_ p: P) -> Float {
        guard let impactCraters else { return 0 }
        let edge = max(abs(p.x), abs(p.y))
        guard edge < 36 else { return 0 }
        var bowl: Float = 0
        var lip: Float = 0
        for crater in impactCraters {
            let shift = crater.displacement(at: p)
            bowl = min(bowl, shift)
            lip = max(lip, shift)
        }
        return (bowl < 0 ? bowl : lip) * (1 - smooth(33.5, 36, edge))
    }

    func impactGround(_ p: P) -> Float { ground(p) + terrainDisplacement(p) }

    func impactFloor(_ p: P) -> Float {
        let displacement = terrainDisplacement(p)
        if bridge(p) && impactBridgeDestroyed { return ground(p) + displacement }
        if displacement != 0 && setting.coastline { return beach(p) + displacement }
        return floorY(p) + displacement
    }

    var impactBridgeDestroyed: Bool {
        impactCraters?.contains { crater in
            let separation = simd_max(abs(crater.center) - P(3.4, 1.25), P.zero)
            return length(separation) < crater.radius * 0.74
        } ?? false
    }

    func craterBlocksLot(_ j: Int) -> Bool {
        impactCraters?.contains { $0.overlaps(site(j)) } ?? false
    }

    mutating func keepWalkersOutsideCraters() {
        guard let impactCraters else { return }
        let limit: Float = 30.8
        let turns: [Float] = [0, 0.20, -0.20, 0.65, -0.65, 1.3, -1.3, 1.95, -1.95, .pi]
        for i in people.indices where people[i].passage?.inside != true {
            let position = people[i].p
            guard impactCraters.contains(where: { $0.blocksWalking(position) }) else { continue }
            var closest: P?
            var separation = Float.infinity
            for crater in impactCraters where crater.blocksWalking(position) {
                let offset = position - crater.center
                // Test the near side of the rim first, then wider angles
                // when another crater or the village border blocks that side.
                let bearing = atan2(offset.y, offset.x)
                for turn in turns {
                    let angle = bearing + turn
                    let candidate = crater.center + P(cos(angle), sin(angle)) * (crater.radius * 0.74 + 0.02)
                    let travel = distance_squared(candidate, position)
                    if travel < separation && abs(candidate.x) <= limit && abs(candidate.y) <= limit
                        && !impactCraters.contains(where: { $0.blocksWalking(candidate) }) {
                        closest = candidate
                        separation = travel
                    }
                }
            }
            if let closest {
                people[i].p = closest
                people[i].detour = nil
            }
        }
    }


    func canTriggerDisaster(_ kind: DisasterKind, at p: P) -> Bool {
        kind.permits(p, coastal: setting.coastline)
    }

    var activeSandboxDisaster: Event? {
        effects.last {
            guard let kind = DisasterKind(rawValue: $0.kind) else { return false }
            return $0.tick >= 0 && tick >= $0.tick && tick - $0.tick < kind.activeTicks
        }
    }

    func sandboxFlightSource(for place: P) -> P? {
        for event in effects.reversed() {
            guard let kind = DisasterKind(rawValue: event.kind) else { continue }
            let age = tick - event.tick
            switch kind {
            case .explosion, .meteor, .heavyMeteor, .giantMeteor:
                let impact = kind.isMeteor ? DisasterKind.meteorImpactTick : 0
                if (impact...impact + 85).contains(age) && distance(place, event.p) < kind.previewRadius + 9 {
                    return event.p
                }
            case .tsunami:
                if (1..<165).contains(age) && abs(place.x - event.p.x) < DisasterKind.waveHalfWidth + 4 {
                    return place - P(0, 1)
                }
            }
        }
        return nil
    }

    mutating func startSandboxDisaster(_ event: Event, _ kind: DisasterKind) {
        guard event.tick == tick, kind.valid(event, coastal: setting.coastline) else { return }
        effects.append(event)
        if kind == .explosion { impactSandboxDisaster(event, kind) }
    }

    mutating func stepSandboxDisasters() {
        for event in effects {
            guard let kind = DisasterKind(rawValue: event.kind) else { continue }
            let age = tick - event.tick
            switch kind {
            case .explosion: break
            case .meteor, .heavyMeteor, .giantMeteor:
                if age == DisasterKind.meteorImpactTick { impactSandboxDisaster(event, kind) }
            case .tsunami:
                if (1...DisasterKind.waveTravelEndTick).contains(age) { floodSandboxDisaster(event, age: age) }
            }
        }
    }

    private mutating func impactSandboxDisaster(_ event: Event, _ kind: DisasterKind) {
        if kind.leavesCrater {
            let crater = ImpactCrater(center: event.p, kind: kind, impactTick: tick)
            if impactCraters == nil { impactCraters = [] }
            impactCraters?.append(crater)
        }
        var lost = 0
        for j in lots.indices {
            let separation = simd_max(abs(site(j) - event.p) - P(3.45, 3.1), P.zero)
            if length(separation) <= kind.previewRadius && damageSandboxLot(j, duration: kind.damageTicks) {
                lost += 1
            }
            if kind.leavesCrater && craterBlocksLot(j) { lots[j].plan = .vacant }
        }
        let refugeRadius = kind.previewRadius + 5
        for j in people.indices where distance(people[j].p, event.p) < refugeRadius {
            people[j].flee = max(people[j].flee, tick + 85)
            people[j].next = tick
        }
        finishSandboxDamage(lost)
    }

    private mutating func floodSandboxDisaster(_ event: Event, age: Int) {
        let front = DisasterKind.waveFront(at: event.p, age: Float(age))
        let previous = DisasterKind.waveFront(at: event.p, age: Float(age - 1))
        let width = DisasterKind.waveHalfWidth
        var lost = 0
        for j in lots.indices {
            let q = site(j)
            guard previous < q.y, q.y <= front else { continue }
            let lateral = abs(q.x - event.p.x) / width
            guard lateral < 1 else { continue }
            let depth = (1 - lateral * lateral) * 1.65 - ground(q) - impactDisplacement(q)
            let threshold: Float = lots[j].use == .tower ? 0.61 : lots[j].use == .farm ? 0.12 : 0.33
            if depth > threshold && damageSandboxLot(j, duration: 290) { lost += 1 }
        }
        for j in people.indices {
            let p = people[j].p
            if abs(p.x - event.p.x) < width + 2 && (front - 2...front + 6).contains(p.y) {
                people[j].flee = max(people[j].flee, tick + 85)
                people[j].next = tick
            }
        }
        finishSandboxDamage(lost)
    }

    private mutating func damageSandboxLot(_ j: Int, duration: Int) -> Bool {
        guard lots[j].use != .vacant || lots[j].work > 0 else { return false }
        if lots[j].use != .vacant { lots[j].plan = lots[j].use }
        lots[j].renewal = nil
        lots[j].homeSince = nil
        lots[j].use = .vacant
        lots[j].work = 0
        lots[j].damage = duration
        return true
    }

    private mutating func finishSandboxDamage(_ lost: Int) {
        if lost > 0 {
            food = max(0, food - Float(lost * 6))
            spendWater(Float(lost * 5), kind: .hazard, floor: 0)
            habitat = max(0.06, habitat - Float(lost) * 0.025)
            if lifeStart != nil { updateAddresses() }
            clearDamagedEntrances()
        }
        if lifeStart != nil { updateSafety() }
    }

    mutating func clearDamagedEntrances() {
        guard socialStart != nil else { return }
        for i in people.indices {
            guard let passage = people[i].passage, !builtDoor(passage.lot) else { continue }
            var p = people[i]
            _ = atHome(&p)
            people[i] = p
        }
    }
}
