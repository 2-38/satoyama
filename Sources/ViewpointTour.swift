import Foundation
import simd

/// Pure local numeric camera framing shared between main-app tour and screensaver.
/// Never carries names, UUIDs, geographic coordinates, person info, or history.
struct TourPose: Codable, Equatable {
    var center: V
    var yaw: Float
    var pitch: Float
    var radius: Float

    var eye: V { center + (dir(yaw) * cos(pitch) + up * sin(pitch)) * radius }

    var isFinite: Bool {
        center.x.isFinite && center.y.isFinite && center.z.isFinite &&
        yaw.isFinite && pitch.isFinite && radius.isFinite && radius > 0
    }
}

/// Interleaves 1–3 user-ordered viewpoints among the 9 standard screensaver
/// compositions while preserving every standard shot and user order.
enum SceneryTourSchedule {
    static let maxStops = 3

    enum Slot: Equatable {
        case standard(pass: Int, kind: Int)
        case custom(pass: Int, order: Int, fallbackKind: Int)
    }

    static func slot(forShotIndex index: Int, customCount: Int) -> Slot {
        let safeIndex = max(0, index)
        let k = max(0, min(maxStops, customCount))
        guard k > 0 else {
            return .standard(pass: safeIndex / 9, kind: safeIndex % 9)
        }
        let cycle = 9 + k
        let pass = safeIndex / cycle
        let pos = safeIndex % cycle
        if pos < 3 {
            return .standard(pass: pass, kind: pos)
        }
        if pos == 3 {
            return .custom(pass: pass, order: 0, fallbackKind: 0)
        }
        if k == 1 {
            return .standard(pass: pass, kind: pos - 1)
        }
        if pos < 7 {
            return .standard(pass: pass, kind: pos - 1)
        }
        if pos == 7 {
            return .custom(pass: pass, order: 1, fallbackKind: 7)
        }
        if k == 2 {
            return .standard(pass: pass, kind: pos - 2)
        }
        if pos < 11 {
            return .standard(pass: pass, kind: pos - 2)
        }
        return .custom(pass: pass, order: 2, fallbackKind: 1)
    }
}

/// Geometry-level validation and occlusion checks for custom viewpoints across
/// normal, coastal, volcanic, and multi-era worlds (works at any camera radius).
enum ViewpointOcclusion {
    static func normalizedYaw(_ yaw: Float) -> Float {
        guard yaw.isFinite else { return 0 }
        if yaw > -Float.pi && yaw <= Float.pi { return yaw }
        let n = atan2(sin(yaw), cos(yaw))
        return n.isFinite ? n : 0
    }

    static func groundHeight(at p: P, in world: World) -> Float {
        world.setting.volcano ? Cone.height(p) : floorY(p)
    }

    static func isValidForWorld(
        center: V,
        yaw: Float,
        pitch: Float,
        radius: Float,
        in world: World,
        minRadius: Float = 0.24
    ) -> Bool {
        guard center.x.isFinite, center.y.isFinite, center.z.isFinite,
              yaw.isFinite, pitch.isFinite, radius.isFinite else {
            return false
        }
        let volcano = world.setting.volcano
        let xLimit: Float = volcano ? 1496 : 36
        let zMin: Float = volcano ? -1496 : (world.setting.coastline ? -88 : -36)
        let zMax: Float = volcano ? 1496 : 36
        let yMin: Float = volcano ? -10 : -6
        let yMax: Float = volcano ? 420 : 48
        let maxRadius: Float = volcano ? 6800 : 230

        guard abs(center.x) <= xLimit,
              center.z >= zMin && center.z <= zMax,
              center.y >= yMin && center.y <= yMax,
              pitch >= -0.58 && pitch <= 1.51,
              radius >= minRadius && radius <= maxRadius else {
            return false
        }
        return true
    }

    /// Strict narrow allow-list for a viewpoint framing an active sparrow eave nest
    /// on an existing intact traditional house. Returns the nest's lot index only when:
    /// - an active nest exists on an intact house (`SparrowEaveSite.locate != nil`),
    /// - target center matches that nest/perch,
    /// - distance (0.28...0.72 m), pitch (-0.28...0.08 rad), and outward angle (±0.85 rad)
    ///   stay within the safe under-eave envelope, and
    /// - eye and sightline stay strictly outside the front wall and below the roof overhang.
    /// Reverts immediately to standard occlusion checks once the nest or house is gone.
    static func eaveNestLot(for pose: TourPose, in world: World) -> Int? {
        guard pose.isFinite,
              pose.radius >= 0.28 && pose.radius <= 0.72,
              pose.pitch >= -0.28 && pose.pitch <= 0.08,
              let nests = world.ecology.nesting?.nests, !nests.isEmpty else {
            return nil
        }
        let eye = pose.eye
        guard eye.x.isFinite, eye.y.isFinite, eye.z.isFinite else { return nil }
        for nest in nests {
            guard nest.progress > 0.05,
                  let site = SparrowEaveSite.locate(in: world, lot: nest.lot) else { continue }
            let anchor = (site.nestWorld + site.perchWorld) * 0.5 + up * 0.048
            guard distance(pose.center, anchor) <= 0.34 else { continue }
            let dYaw = abs(normalizedYaw(pose.yaw - site.outwardYaw))
            guard dYaw <= 0.85 else { continue }

            func toLocal(_ p: V) -> V {
                let d = p - site.houseBase
                return V(dot(d, site.right), d.y, dot(d, site.forward))
            }
            let nestL = toLocal(site.nestWorld)
            let centerL = toLocal(pose.center)
            let eyeL = toLocal(eye)
            let wallFrontZ: Float = site.isCottage ? (nestL.z - 0.064) : 2.38
            guard eyeL.z >= wallFrontZ + 0.14,
                  centerL.z >= wallFrontZ + 0.02,
                  abs(eyeL.x - nestL.x) <= 0.75 else {
                continue
            }

            let halfDepth: Float = site.isCottage ? 2.88 : 3.34
            let edgeCeilingY: Float = site.isCottage
                ? ((nestL.y - 0.068) - 0.075 - 0.086)
                : (2.83 - 0.120)
            let nestCeilingY = nestL.y + site.roofClearance
            let denom = max(0.05, halfDepth - nestL.z)
            var clearUnderRoof = true
            for t: Float in [0.0, 0.25, 0.50, 0.75, 1.0] {
                let q = eyeL + (centerL - eyeL) * t
                if q.z < wallFrontZ + 0.02 {
                    clearUnderRoof = false
                    break
                }
                if q.z <= halfDepth + 0.06 {
                    let u = max(0, (q.z - nestL.z) / denom)
                    let roofY = nestCeilingY + (edgeCeilingY - nestCeilingY) * u
                    if q.y > roofY - 0.008 {
                        clearUnderRoof = false
                        break
                    }
                }
            }
            if clearUnderRoof {
                return nest.lot
            }
        }
        return nil
    }

    static func isClear(
        center: V,
        yaw: Float,
        pitch: Float,
        radius: Float,
        in world: World,
        minRadius: Float = 0.24
    ) -> Bool {
        let pose = TourPose(center: center, yaw: normalizedYaw(yaw), pitch: pitch, radius: radius)
        let activeEaveLot: Int? = minRadius <= 0.45 ? eaveNestLot(for: pose, in: world) : nil
        let effectiveMinRadius: Float = activeEaveLot != nil ? min(minRadius, 0.28) : minRadius
        guard isValidForWorld(center: center, yaw: yaw, pitch: pitch, radius: radius, in: world, minRadius: effectiveMinRadius) else {
            return false
        }
        let eye = pose.eye
        guard eye.x.isFinite, eye.y.isFinite, eye.z.isFinite else { return false }

        // 1. Eye must stay safely above local terrain/ground.
        let eyeMargin: Float = world.setting.volcano ? 0.50 : 0.22
        let eyeGround = groundHeight(at: P(eye.x, eye.z), in: world)
        if eye.y < eyeGround + eyeMargin { return false }

        // 2. Sightline from eye to target must not pass through terrain hills/banks.
        let ray = center - eye
        let skipNearCenter = max(0.8, radius * 0.14)
        for t: Float in [0.10, 0.25, 0.40, 0.55, 0.70, 0.85] {
            if (1 - t) * radius <= skipNearCenter { continue }
            let q = eye + ray * t
            let g = groundHeight(at: P(q.x, q.z), in: world)
            if q.y < g + 0.08 { return false }
        }

        // 3. Building footprints (home, shop, mill, flat, tower) at any radius.
        for j in world.lots.indices {
            if j == activeEaveLot { continue }
            let use = world.lots[j].use
            guard use == .home || use == .shop || use == .mill || use == .flat || use == .tower else { continue }
            let site = world.site(j)
            let halfX: Float = (use == .tower || use == .flat) ? 4.02 : 3.83
            let halfZ: Float = (use == .tower || use == .flat) ? 3.92 : 3.72
            let baseY = floorY(site)
            let roofHeight: Float
            switch use {
            case .tower:
                var rng = RNG(seed: UInt64(j + 112))
                roofHeight = max(16.0, Float(Int(rng.r(5, j < 12 ? 8 : 13))) * 2.85 + 1.8)
            case .flat:
                roofHeight = 15.5
            default:
                roofHeight = 6.8
            }
            let minY = baseY - 0.5
            let maxY = max(roofHeight, baseY + roofHeight)

            // 3a. Eye inside or pressed right against a building volume.
            if abs(eye.x - site.x) <= halfX + 0.45 &&
               abs(eye.z - site.y) <= halfZ + 0.45 &&
               eye.y >= minY && eye.y <= maxY + 0.35 {
                return false
            }

            // Quick bounding reject before slab test.
            let midX = (eye.x + center.x) * 0.5
            let midZ = (eye.z + center.z) * 0.5
            let span = radius * 0.5 + max(halfX, halfZ) + 1.0
            if abs(midX - site.x) > span || abs(midZ - site.y) > span { continue }

            // 3b. Exact 3D ray-AABB intersection from eye (t=0) to center (t=1).
            var tNear: Float = 0
            var tFar: Float = 1
            let bounds: [(o: Float, d: Float, lo: Float, hi: Float)] = [
                (eye.x, ray.x, site.x - halfX, site.x + halfX),
                (eye.y, ray.y, minY, maxY),
                (eye.z, ray.z, site.y - halfZ, site.y + halfZ)
            ]
            var hit = true
            for axis in bounds {
                if abs(axis.d) < 1e-6 {
                    if axis.o < axis.lo || axis.o > axis.hi {
                        hit = false
                        break
                    }
                } else {
                    let a = (axis.lo - axis.o) / axis.d
                    let b = (axis.hi - axis.o) / axis.d
                    tNear = max(tNear, min(a, b))
                    tFar = min(tFar, max(a, b))
                    if tNear > tFar {
                        hit = false
                        break
                    }
                }
            }
            guard hit && tFar > 0 && tNear < 1 else { continue }

            let targetInsideLot =
                abs(center.x - site.x) <= halfX + 0.6 &&
                abs(center.z - site.y) <= halfZ + 0.6 &&
                center.y <= maxY + 0.6

            if radius < 28 {
                if !targetInsideLot {
                    if tNear < 0.92 { return false }
                } else {
                    if tNear * radius < min(1.8, radius * 0.40) { return false }
                }
            } else {
                // High overview: only obstructed if a building looms close in front of the lens.
                if tNear * radius < 12.0 || tNear < 0.50 { return false }
            }
        }

        return true
    }

    static func isClear(_ pose: TourPose, in world: World, minRadius: Float = 0.24) -> Bool {
        isClear(center: pose.center, yaw: pose.yaw, pitch: pose.pitch, radius: pose.radius, in: world, minRadius: minRadius)
    }
}

/// Deterministic state machine for main-app registered-viewpoint touring
/// (start, ordered cycling across 1–3 stops, stop/pause, resume, and pre-tour return).
struct ViewpointTourSession: Equatable {
    static let normalHoldSeconds: Double = 10.0
    static let reducedHoldSeconds: Double = 12.0
    static let normalTransitionSeconds: Double = 1.4

    private(set) var isRunning = false
    private(set) var activeStopID: UUID?
    private(set) var activeOrderIndex: Int = 0
    private(set) var pausedStopID: UUID?
    private(set) var stopStartedAt: Double = 0
    private(set) var lastUsedFallback = false
    private(set) var preTourPose: TourPose?

    func resumeIndex(in tourIDs: [UUID]) -> Int? {
        guard !isRunning, let id = pausedStopID else { return nil }
        return tourIDs.firstIndex(of: id)
    }

    func canResume(in tourIDs: [UUID]) -> Bool {
        resumeIndex(in: tourIDs) != nil
    }

    mutating func begin(tourIDs: [UUID], resume: Bool, preTourPose: TourPose?, now: Double) -> UUID? {
        guard !tourIDs.isEmpty else {
            stop(keepResume: false)
            return nil
        }
        let startIndex: Int
        if resume, let idx = pausedStopID.flatMap({ tourIDs.firstIndex(of: $0) }) {
            startIndex = idx
        } else {
            startIndex = 0
            if let preTourPose, preTourPose.isFinite {
                self.preTourPose = preTourPose
            }
        }
        if self.preTourPose == nil, let preTourPose, preTourPose.isFinite {
            self.preTourPose = preTourPose
        }
        let stopID = tourIDs[startIndex]
        isRunning = true
        activeStopID = stopID
        activeOrderIndex = startIndex
        pausedStopID = stopID
        stopStartedAt = now
        lastUsedFallback = false
        return stopID
    }

    mutating func stop(keepResume: Bool) {
        if keepResume, let current = activeStopID {
            pausedStopID = current
        } else if !keepResume {
            pausedStopID = nil
        }
        isRunning = false
        activeStopID = nil
        lastUsedFallback = false
    }

    mutating func reset() {
        isRunning = false
        activeStopID = nil
        activeOrderIndex = 0
        pausedStopID = nil
        stopStartedAt = 0
        lastUsedFallback = false
        preTourPose = nil
    }

    mutating func clearPreTourPose() {
        preTourPose = nil
    }

    /// Keep active/paused pointers consistent after bookmark edits, deletions, or undo/redo.
    /// Returns true if a running tour had to stop because stops changed or emptied.
    @discardableResult
    mutating func reconcile(with tourIDs: [UUID]) -> Bool {
        if tourIDs.isEmpty {
            let wasRunning = isRunning
            stop(keepResume: false)
            return wasRunning
        }
        if let paused = pausedStopID, !tourIDs.contains(paused) {
            pausedStopID = tourIDs.first
        }
        guard isRunning else { return false }
        if let current = activeStopID, let idx = tourIDs.firstIndex(of: current) {
            activeOrderIndex = idx
            return false
        }
        pausedStopID = tourIDs.first
        isRunning = false
        activeStopID = nil
        lastUsedFallback = false
        return true
    }

    /// Advance to the next stop in order when the hold interval elapses.
    /// Returns the newly entered stop UUID if an advance occurred.
    mutating func step(now: Double, tourIDs: [UUID], reduceMotion: Bool) -> UUID? {
        guard isRunning, !tourIDs.isEmpty else { return nil }
        let hold = reduceMotion ? Self.reducedHoldSeconds : Self.normalHoldSeconds
        guard now - stopStartedAt >= hold else { return nil }
        let currentIndex = activeStopID.flatMap { tourIDs.firstIndex(of: $0) } ?? activeOrderIndex
        let nextIndex = (currentIndex + 1) % tourIDs.count
        let nextID = tourIDs[nextIndex]
        activeOrderIndex = nextIndex
        activeStopID = nextID
        pausedStopID = nextID
        stopStartedAt = now
        return nextID
    }

    mutating func markFallback(_ used: Bool) {
        lastUsedFallback = used
    }
}
