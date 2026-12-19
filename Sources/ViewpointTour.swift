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

enum TourTransitionMode: Equatable {
    case smoothFlight
    case dissolve
}

// Slab test shared by the free camera and saved viewpoints. Use the segment
// in all three axes so a descending boom can land on the roof as well as a wall.
private func buildingEntry(from eye: V, to target: V, lo: V, hi: V) -> Float? {
    let ray = target - eye
    var near: Float = 0, far: Float = 1
    for axis in 0..<3 {
        if abs(ray[axis]) < 1e-6 {
            if eye[axis] < lo[axis] || eye[axis] > hi[axis] { return nil }
        } else {
            let a = (lo[axis] - eye[axis]) / ray[axis]
            let b = (hi[axis] - eye[axis]) / ray[axis]
            near = max(near, min(a, b))
            far = min(far, max(a, b))
            if near > far { return nil }
        }
    }
    return far > 0 && near < 1 ? near : nil
}

/// The modern houses in Construction.swift turn by exactly 0 or π. Include
/// their porches, projecting eaves and temporary scaffold, but leave the
/// pedestrian entrance at 3.65 m open. Older buildings keep their old bounds.
struct HomeEnvelope {
    let site: P
    let halfX: Float = 3.56, halfZ: Float = 3.03
    let localTop: Float
    var bottom: Float { 0.56 - 0.15 }
    var top: Float { 0.56 + localTop }

    init?(_ w: World, _ j: Int) {
        let lot = w.lots[j]
        guard lot.damage == 0, (lot.work > 0 ? lot.plan : lot.use) == .home,
              lot.homeStyle != nil || lot.renewal != nil else { return nil }
        let style = w.visibleHomeStyle(at: j)
        guard style == .modern || style == .twoStorey else { return nil }
        site = w.site(j)
        // An occupied renewal always has a roof. Only an empty parcel
        // progresses through the foundation and bare-frame stages.
        let t = w.constructed(lot, j)
        if t < 0.12 { localTop = 0.62 }
        else if t < 0.23 { localTop = 0.90 }
        else if t < 0.39 { localTop = 2.85 }
        else if t < 0.50 { localTop = style == .twoStorey ? 5.65 : 2.85 }
        else { localTop = style == .twoStorey ? 6.85 : 4.24 }
    }

    func firstHit(from a: V, to b: V) -> Float? {
        let lo = V(site.x - halfX, bottom, site.y - halfZ)
        let hi = V(site.x + halfX, top, site.y + halfZ)
        return buildingEntry(from: a, to: b, lo: lo, hi: hi).map { $0 * distance(a, b) }
    }
}

/// Geometry-level validation and occlusion checks for custom viewpoints across
/// normal, coastal, volcanic, and multi-era worlds (works at any camera radius).
enum ViewpointOcclusion {
    struct CanopyVolume {
        let center: V
        let rx: Float
        let ry: Float
    }

    // Same bank maple sites as Mesh.riverMaples so main-app tour and saver agree.
    static let riverMapleSites: [P] = [
        P(-3.3, -4.5), P(3.4, 9.4), P(2.7, -12),
        P(-2.9, 14), P(-3, -20), P(3.19, 18)
    ]

    static func canopyVolumes(in world: World, extraRoots: [P] = []) -> [CanopyVolume] {
        guard !world.setting.volcano else { return [] }
        var volumes = [CanopyVolume]()
        volumes.reserveCapacity(riverMapleSites.count + 16)
        for p in riverMapleSites {
            volumes.append(CanopyVolume(center: V(p.x, floorY(p) + 4.7, p.y), rx: 3.1, ry: 2.5))
        }
        if world.season == nil {
            // Exact vacant-lot trees from Architecture.plot (j < 16 maple, j >= 16 cedar).
            for j in world.lots.indices {
                let lot = world.lots[j]
                guard lot.use == .vacant, lot.damage == 0, lot.work == 0 else { continue }
                let site = world.site(j)
                let sign: Float = site.y > 0 ? -1 : 1
                if j < 16 {
                    let root = P(site.x + sign * 2.1, site.y + sign * (-0.75))
                    volumes.append(CanopyVolume(center: V(root.x, floorY(root) + 4.7, root.y), rx: 3.2, ry: 2.6))
                } else {
                    let root = P(site.x + sign * 1.0, site.y)
                    volumes.append(CanopyVolume(center: V(root.x, floorY(root) + 4.4, root.y), rx: 2.2, ry: 3.0))
                }
            }
        } else {
            for p in extraRoots {
                if riverMapleSites.contains(where: { distance($0, p) < 0.6 }) { continue }
                volumes.append(CanopyVolume(center: V(p.x, floorY(p) + 4.5, p.y), rx: 2.7, ry: 2.5))
            }
        }
        return volumes
    }

    static func isFoliageObstructed(
        eye: V,
        center: V,
        radius: Float,
        in world: World,
        extraRoots: [P] = []
    ) -> Bool {
        // Never reject intentional branch/detail close-ups (< 3.5m) or high panoramas (>= 28m).
        guard radius >= 3.5 && radius < 28 else { return false }
        let canopies = canopyVolumes(in: world, extraRoots: extraRoots)
        guard !canopies.isEmpty else { return false }
        let ray = center - eye
        for canopy in canopies {
            for t: Float in [0.0, 0.14, 0.28] {
                let q = eye + ray * t
                let dx = (q.x - canopy.center.x) / canopy.rx
                let dy = (q.y - canopy.center.y) / canopy.ry
                let dz = (q.z - canopy.center.z) / canopy.rx
                if dx * dx + dy * dy + dz * dz < 1.0 {
                    return true
                }
            }
        }
        return false
    }

    static func building(_ j: Int, in world: World)
        -> (site: P, halfX: Float, halfZ: Float, minY: Float, maxY: Float)? {
        if let house = HomeEnvelope(world, j) {
            return (house.site, house.halfX, house.halfZ, house.bottom, house.top)
        }
        let use = world.lots[j].use
        guard use == .home || use == .shop || use == .mill || use == .flat || use == .tower else { return nil }
        let site = world.site(j)
        let halfX: Float = (use == .tower || use == .flat) ? 4.02 : 3.83
        let halfZ: Float = (use == .tower || use == .flat) ? 3.92 : 3.72
        let baseY = floorY(site)
        let roofHeight: Float
        switch use {
        case .tower:
            roofHeight = max(16.0, Float(use.floors(at:j)) * 2.85 + 1.8)
        case .flat:
            roofHeight = 15.5
        default:
            roofHeight = 6.8
        }
        return (site, halfX, halfZ, baseY - 0.5, max(roofHeight, baseY + roofHeight))
    }

    /// Check the whole segment to the facade, not just the part nearest
    /// the camera. A clear view of the roof alone can hide an entire floor.
    static func frontageObstacles(_ world:World,except site:Int,trees:[P])->(V,V)->Bool {
        let structures=world.lots.indices.compactMap { j -> (V,V)? in
            guard j != site,let b=building(j,in:world) else {return nil}
            let top=world.lots[j].use == .mill ? max(11,b.maxY):b.maxY
            return (V(b.site.x-b.halfX,b.minY,b.site.y-b.halfZ),V(b.site.x+b.halfX,top,b.site.y+b.halfZ))
        }
        let crowns=canopyVolumes(in:world,extraRoots:trees).map{ tree -> CanopyVolume in
            if max(abs(tree.center.x),abs(tree.center.z))<31 {return tree}
            // The cedars on the edge of the diorama can be over nine metres tall.
            return CanopyVolume(center:tree.center+up*0.7,rx:2.1,ry:4.4)
        }
        return { eye,front in
            for (lo,hi) in structures where buildingEntry(from:eye,to:front,lo:lo,hi:hi) != nil {return true}
            for crown in crowns {
                let scales=V(crown.rx,crown.ry,crown.rx)
                let start=(eye-crown.center)/scales,dir=(front-eye)/scales
                let t=sat(-dot(start,dir)/max(0.0001,dot(dir,dir)))
                if length_squared(start+dir*t)<1 {return true}
            }
            return false
        }
    }

    static func isCenterInsideBuilding(_ center: V, in world: World) -> Bool {
        for j in world.lots.indices {
            guard let (site, halfX, halfZ, minY, maxY) = building(j, in: world) else { continue }
            if abs(center.x - site.x) <= halfX + 0.3 &&
               abs(center.z - site.y) <= halfZ + 0.3 &&
               center.y >= minY && center.y <= maxY {
                return true
            }
        }
        return false
    }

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
    /// - distance (0.29...0.46 m), pitch (-0.14...0.16 rad), and yaw match one of the
    ///   two real `SparrowNesting.eaveCamera` oblique sides (`±1.15 rad` ± 0.18 rad),
    ///   rejecting front-on, shallow, grazing, and rear directions, and
    /// - eye and sightline stay strictly outside the front wall and below the roof overhang.
    /// Reverts immediately to standard occlusion checks once the nest or house is gone.
    static func eaveNestLot(for pose: TourPose, in world: World) -> Int? {
        guard pose.isFinite,
              pose.radius >= 0.29 && pose.radius <= 0.46,
              pose.pitch >= -0.14 && pose.pitch <= 0.16,
              let nests = world.ecology.nesting?.nests, !nests.isEmpty else {
            return nil
        }
        let eye = pose.eye
        guard eye.x.isFinite, eye.y.isFinite, eye.z.isFinite else { return nil }
        for nest in nests {
            guard nest.progress > 0.05,
                  let site = SparrowEaveSite.locate(in: world, lot: nest.lot) else { continue }
            let anchor = (site.nestWorld + site.perchWorld) * 0.5 + up * 0.056
            guard distance(pose.center, anchor) <= 0.34 else { continue }
            let signedYaw = normalizedYaw(pose.yaw - site.outwardYaw)
            let leftDelta = abs(normalizedYaw(signedYaw - 1.15))
            let rightDelta = abs(normalizedYaw(signedYaw + 1.15))
            guard leftDelta <= 0.18 || rightDelta <= 0.18 else { continue }

            func toLocal(_ p: V) -> V {
                let d = p - site.houseBase
                return V(dot(d, site.right), d.y, dot(d, site.forward))
            }
            let nestL = toLocal(site.nestWorld)
            let centerL = toLocal(pose.center)
            let eyeL = toLocal(eye)
            let wallFrontZ: Float = site.isCottage ? (nestL.z - 0.064) : 2.38
            guard eyeL.z >= wallFrontZ + 0.12,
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
        extraRoots: [P] = [],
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
            guard let (site, halfX, halfZ, minY, maxY) = building(j, in: world) else { continue }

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
            let lo = V(site.x - halfX, minY, site.y - halfZ)
            let hi = V(site.x + halfX, maxY, site.y + halfZ)
            guard let tNear = buildingEntry(from: eye, to: center, lo: lo, hi: hi) else { continue }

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

        if isFoliageObstructed(eye: eye, center: center, radius: radius, in: world, extraRoots: extraRoots) {
            return false
        }

        return true
    }

    static func isClear(_ pose: TourPose, in world: World, extraRoots: [P] = [], minRadius: Float = 0.24) -> Bool {
        isClear(center: pose.center, yaw: pose.yaw, pitch: pose.pitch, radius: pose.radius, in: world, extraRoots: extraRoots, minRadius: minRadius)
    }

    /// Resolve a tour viewpoint without altering the stored pose:
    /// 1) Return the exact pose if clear.
    /// 2) If obstructed by foreground trees/buildings while the target itself is valid and open,
    ///    search nearby clear angles aimed at the same target center.
    /// 3) Return nil if invalid or no clear nearby angle exists (caller falls back to standard shot).
    static func resolveTourPose(
        _ original: TourPose,
        in world: World,
        extraRoots: [P] = [],
        minRadius: Float = 0.24,
        extraClear: ((TourPose) -> Bool)? = nil
    ) -> (pose: TourPose, adjusted: Bool)? {
        let clean = TourPose(
            center: original.center,
            yaw: normalizedYaw(original.yaw),
            pitch: original.pitch,
            radius: original.radius
        )
        let activeEave = minRadius <= 0.45 && eaveNestLot(for: clean, in: world) != nil
        let effectiveMinRadius: Float = activeEave ? min(minRadius, 0.28) : minRadius
        guard isValidForWorld(
            center: clean.center,
            yaw: clean.yaw,
            pitch: clean.pitch,
            radius: clean.radius,
            in: world,
            minRadius: effectiveMinRadius
        ) else {
            return nil
        }
        if isClear(clean, in: world, extraRoots: extraRoots, minRadius: minRadius) &&
           (extraClear?(clean) ?? true) {
            return (clean, false)
        }
        // Keep active eave-nest framing strictly inside its exact under-eave cone; never shift it arbitrarily.
        if activeEave {
            return nil
        }
        // If the target point itself is buried inside a building, fall back to a standard shot.
        if isCenterInsideBuilding(clean.center, in: world) {
            return nil
        }
        let maxR: Float = world.setting.volcano ? 6800 : 230
        let yawOffsets: [Float] = [0, 0.58, -0.58, 1.18, -1.18, 2.05, -2.05, Float.pi]
        let pitchCandidates: [Float] = [
            max(0.32, min(1.18, clean.pitch)),
            max(0.48, min(1.18, clean.pitch + 0.20))
        ]
        let radiusScales: [Float] = [1.0, 0.72, 0.50]
        for rScale in radiusScales {
            let r = max(max(minRadius, min(clean.radius, 4.2)), min(maxR, clean.radius * rScale))
            for pitch in pitchCandidates {
                for dYaw in yawOffsets {
                    if rScale == 1.0 && abs(pitch - clean.pitch) < 1e-4 && dYaw == 0 { continue }
                    let candidate = TourPose(
                        center: clean.center,
                        yaw: normalizedYaw(clean.yaw + dYaw),
                        pitch: pitch,
                        radius: r
                    )
                    if isClear(candidate, in: world, extraRoots: extraRoots, minRadius: minRadius) &&
                       (extraClear?(candidate) ?? true) {
                        return (candidate, true)
                    }
                }
            }
        }
        return nil
    }

    static func isPointClearOfObstacles(_ point: V, in world: World, checkCanopy: Bool, extraRoots: [P] = []) -> Bool {
        guard point.x.isFinite, point.y.isFinite, point.z.isFinite else { return false }
        let eyeMargin: Float = world.setting.volcano ? 0.50 : 0.22
        if point.y < groundHeight(at: P(point.x, point.z), in: world) + eyeMargin { return false }
        for j in world.lots.indices {
            guard let (site, halfX, halfZ, minY, maxY) = building(j, in: world) else { continue }
            if abs(point.x - site.x) <= halfX + 0.45 &&
               abs(point.z - site.y) <= halfZ + 0.45 &&
               point.y >= minY && point.y <= maxY + 0.35 {
                return false
            }
        }
        if checkCanopy {
            for canopy in canopyVolumes(in: world, extraRoots: extraRoots) {
                let dx = (point.x - canopy.center.x) / canopy.rx
                let dy = (point.y - canopy.center.y) / canopy.ry
                let dz = (point.z - canopy.center.z) / canopy.rx
                if dx * dx + dy * dy + dz * dz < 1.0 {
                    return false
                }
            }
        }
        return true
    }

    /// Evaluate whether main-app tour transition from `from` to `to` can safely fly smoothly
    /// without passing through roofs, walls, ground, eaves, or tree crowns.
    /// Uses dissolve for long jumps, close-up/eave entry-exit, or any obstructed intermediate sample.
    static func evaluateTourTransition(
        from: TourPose,
        to: TourPose,
        in world: World,
        extraRoots: [P] = []
    ) -> TourTransitionMode {
        guard from.isFinite && to.isFinite else { return .dissolve }
        let centerDist = distance(from.center, to.center)
        let eyeDist = distance(from.eye, to.eye)
        let minScale = min(from.radius, to.radius)
        if centerDist > max(22.0, minScale * 2.5) || eyeDist > max(26.0, minScale * 3.0) {
            return .dissolve
        }
        if minScale < 3.5 && eyeDist > 6.0 {
            return .dissolve
        }
        // Sample uniformly in curve parameter k (0..1) so cubic ease-out does not leave
        // wide spatial gaps near t = 0 where a thin roof, eave, or canopy could be skipped.
        let samples = 64
        var prevEye = from.eye
        for step in 1..<samples {
            let k = Float(step) / Float(samples)
            let mid = ViewpointTourSession.poseAtFactor(from: from, to: to, k: k)
            if !isClear(mid, in: world, extraRoots: extraRoots, minRadius: 0.24) {
                return .dissolve
            }
            let checkCanopy = mid.radius >= 3.5 && mid.radius < 28
            if !isPointClearOfObstacles(mid.eye, in: world, checkCanopy: checkCanopy, extraRoots: extraRoots) {
                return .dissolve
            }
            let segMid = (prevEye + mid.eye) * 0.5
            if !isPointClearOfObstacles(segMid, in: world, checkCanopy: checkCanopy, extraRoots: extraRoots) {
                return .dissolve
            }
            prevEye = mid.eye
        }
        return .smoothFlight
    }
}

/// Deterministic state machine for main-app registered-viewpoint touring
/// (start, ordered cycling across 1–3 stops, stop/pause, resume, and pre-tour return).
struct ViewpointTourSession: Equatable {
    static let normalHoldSeconds: Double = 10.0
    static let reducedHoldSeconds: Double = 12.0
    static let normalTransitionSeconds: Double = 1.4
    static let dissolveDurationNormal: Double = 0.95
    static let dissolveDurationReduced: Double = 1.25

    static func poseAtFactor(from: TourPose, to: TourPose, k rawK: Float) -> TourPose {
        let k = sat(rawK)
        let dYaw = atan2(sin(to.yaw - from.yaw), cos(to.yaw - from.yaw))
        let r0 = max(0.01, from.radius), r1 = max(0.01, to.radius)
        return TourPose(
            center: from.center + (to.center - from.center) * k,
            yaw: from.yaw + dYaw * k,
            pitch: from.pitch + (to.pitch - from.pitch) * k,
            radius: r0 * pow(r1 / r0, k)
        )
    }

    static func interpolatedPose(from: TourPose, to: TourPose, progress u: Float) -> TourPose {
        let t = sat(u)
        let k = 1 - pow(1 - t, 3)
        return poseAtFactor(from: from, to: to, k: k)
    }

    private(set) var isRunning = false
    private(set) var activeStopID: UUID?
    private(set) var activeOrderIndex: Int = 0
    private(set) var pausedStopID: UUID?
    private(set) var stopStartedAt: Double = 0
    private(set) var lastUsedFallback = false
    private(set) var lastUsedAlternative = false
    private(set) var lastTransitionMode: TourTransitionMode = .smoothFlight
    private(set) var dissolveStartedAt: Double?
    private(set) var dissolveDuration: Double = 0
    private(set) var hasRenderedFrame = false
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
        lastUsedAlternative = false
        lastTransitionMode = .smoothFlight
        dissolveStartedAt = nil
        dissolveDuration = 0
        hasRenderedFrame = false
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
        lastUsedAlternative = false
        dissolveStartedAt = nil
        dissolveDuration = 0
        hasRenderedFrame = false
    }

    mutating func reset() {
        isRunning = false
        activeStopID = nil
        activeOrderIndex = 0
        pausedStopID = nil
        stopStartedAt = 0
        lastUsedFallback = false
        lastUsedAlternative = false
        lastTransitionMode = .smoothFlight
        dissolveStartedAt = nil
        dissolveDuration = 0
        hasRenderedFrame = false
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
    mutating func step(now: Double, tourIDs: [UUID], reduceMotion: Bool, holdOverride: Double? = nil) -> UUID? {
        guard isRunning, !tourIDs.isEmpty else { return nil }
        let hold = holdOverride ?? (reduceMotion ? Self.reducedHoldSeconds : Self.normalHoldSeconds)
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

    mutating func markResolution(alternative: Bool, fallback: Bool) {
        lastUsedAlternative = alternative
        lastUsedFallback = fallback
    }

    mutating func markTransitionMode(_ mode: TourTransitionMode) {
        lastTransitionMode = mode
    }

    mutating func markRenderedFrame() {
        if isRunning { hasRenderedFrame = true }
    }

    mutating func beginDissolve(at now: Double, duration: Double) {
        dissolveStartedAt = now
        dissolveDuration = max(0.05, duration)
    }

    mutating func clearDissolve() {
        dissolveStartedAt = nil
        dissolveDuration = 0
    }

    func dissolveProgress(at now: Double) -> Float? {
        guard let start = dissolveStartedAt, dissolveDuration > 0 else { return nil }
        return smooth(0, Float(dissolveDuration), Float(max(0, now - start)))
    }
}
