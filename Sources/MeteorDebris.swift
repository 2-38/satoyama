import Foundation
import simd

struct MeteorFragment {
    struct Pose {
        var position: V
        var angle: Float

        func rotation(around axis: V) -> simd_quatf { simd_quatf(angle: angle, axis: axis) }
    }

    static let interval: Float = 1 / 48
    static let gravity: Float = 9.81
    let geometry: [V]
    let axis: V
    let color: V
    let radius: Float
    let frames: [Pose]
    let firstContact: Float?
    let settledAt: Float

    static func outsideTerrain(_ point: P, in world: World) -> Bool {
        let edge = Float(SoilGrid.radius) * SoilGrid.pitch
        return !world.setting.volcano && max(abs(point.x), abs(point.y)) > edge
    }

    static func supportHeight(_ point: P, in world: World) -> Float {
        // A fragment thrown over the edge drops below the rendered board.
        outsideTerrain(point, in: world) ? -6 : world.impactFloor(point)
    }

    init(_ crater: ImpactCrater, in world: World, index: Int, rng: inout RNG) {
        let scale = crater.kind == .giantMeteor ? Float(1.32) : 1
        let angle = rng.r(0, tau)
        let direction = dir(angle)
        let side = dir(angle + Float.pi * 0.5)
        let launch = crater.center + P(direction.x, direction.z) * crater.radius * rng.r(0.08, 0.51)
        let size = (index < 16 ? rng.r(0.29, 0.65) : rng.r(0.095, 0.31)) * scale
        let masonry = index < 16 && index.isMultiple(of: 3) && world.lots.indices.contains {
            let delta = abs(world.site($0) - launch)
            return delta.x < 4.9 && delta.y < 4.5 && crater.overlaps(world.site($0))
        }
        let profile = masonry ? V(1.04, 0.32, 0.93) : V(repeating: 1)
        let shape = [
            V(0.14, rng.r(0.61, 0.90), -0.12),
            V(-0.15, -rng.r(0.59, 0.82), 0.12),
            V(rng.r(0.86, 1.06), 0.05, 0.12),
            V(0.13, -0.11, rng.r(0.72, 1.04)),
            V(-rng.r(0.74, 1.03), 0.10, -0.06),
            V(-0.10, -0.04, -rng.r(0.62, 1.03))
        ].map { $0 * size * profile }
        geometry = shape
        axis = normalize(V(rng.r(-1, 1), rng.r(0.18, 0.97), rng.r(-1, 1)))
        let shade = index.isMultiple(of: 2) ? rgb(0x8c7870) : rgb(0xa16d54)
        color = (masonry ? shade : index % 4 == 0 ? rgb(0x41322a) : rgb(0x795744)) * rng.r(0.70, 1.34)
        radius = shape.map { length($0) }.max() ?? size
        let spinAxis = axis
        let boundingRadius = radius
        let step = Self.interval
        let acceleration = -Self.gravity * up
        var spin = rng.r(5, 13) * (index % 2 == 0 ? 1 : -1)
        var rotation = rng.r(0, tau)
        var speed = scale * (direction * rng.r(2.0, 8.5) + side * rng.r(-1.7, 1.7) + up * rng.r(4.7, 13.0))
        let surface = Self.supportHeight(launch, in: world)
        var p = V(launch.x, surface + radius + 0.13, launch.y)
        var trajectory = [Pose(position: p, angle: rotation)]
        trajectory.reserveCapacity(200)
        var contact: Float?
        var hits = 0

        func floor(_ q: V) -> Float { Self.supportHeight(P(q.x, q.z), in: world) }
        func clearance(_ q: V) -> Float { q.y - floor(q) - boundingRadius }
        func normal(_ q: V) -> V {
            let d: Float = 0.08
            return normalize(V(floor(q - east * d) - floor(q + east * d), 2 * d,
                               floor(q - south * d) - floor(q + south * d)))
        }
        func advance(_ dt: Float) -> V { p + speed * dt + acceleration * (0.5 * dt * dt) }
        // Intersect a short ballistic segment with the actual bowl and rim.
        // Restitution and friction remove energy on every ground contact.
        for frame in 1...384 {
            let next = advance(step)
            let half = advance(step * 0.5)
            if clearance(half) <= 0 || clearance(next) <= 0 {
                var a: Float = 0
                var b = clearance(half) <= 0 ? step * 0.5 : step
                for _ in 0..<8 {
                    let mid = (a + b) * 0.5
                    if clearance(advance(mid)) > 0 { a = mid }
                    else { b = mid }
                }
                p = advance(b)
                p.y = floor(p) + boundingRadius + 0.002
                hits += 1
                if contact == nil { contact = Float(frame - 1) * step + b }
                let n = normal(p)
                let incoming = speed + acceleration * b
                let approach = min(0, dot(incoming, n))
                let tangent = incoming - n * approach
                rotation += spin * b
                spin *= 0.53
                if hits >= 5 || (-approach < 0.72 && length(tangent) < 1.5) {
                    trajectory.append(Pose(position: p, angle: rotation))
                    break
                }
                speed = 0.57 * tangent - n * (0.36 * approach)
                // The unused fraction of this interval repeats the same ballistic motion.
                let remaining = step - b
                p = advance(remaining)
                p.y = max(p.y, floor(p) + boundingRadius + 0.002)
                speed += acceleration * remaining
                rotation += spin * remaining
            } else {
                p = next
                speed += acceleration * step
                rotation += spin * step
            }
            trajectory.append(Pose(position: p, angle: rotation))
        }
        // Lower the centre to the support vertex of the settled orientation.
        // A conservative flight sphere keeps the tumbling geometry out of the ground.
        let q = simd_quatf(angle: rotation, axis: spinAxis)
        let rest = shape.map { q.act($0) }.map { floor(p + $0) - $0.y }.max() ?? floor(p)
        trajectory[trajectory.count - 1] = Pose(position: V(p.x, rest + 0.002, p.z), angle: rotation)
        firstContact = contact
        settledAt = Float(trajectory.count - 1) * step
        frames = trajectory
    }

    func sample(at age: Float) -> Pose {
        let t = min(Float(frames.count - 1), max(0, age) / Self.interval)
        let i = Int(t)
        if i == frames.count - 1 { return frames[i] }
        let a = frames[i], b = frames[i + 1]
        let fraction = t - Float(i)
        return Pose(position: a.position + (b.position - a.position) * fraction,
                    angle: a.angle + (b.angle - a.angle) * fraction)
    }
}

struct MeteorDebris {
    let crater: ImpactCrater
    let fragments: [MeteorFragment]

    init(crater: ImpactCrater, in world: World) {
        self.crater = crater
        var seed = UInt64(truncatingIfNeeded: crater.impactTick) &* 0x9e3779b97f4a7c15
        seed ^= UInt64(crater.center.x.bitPattern) << 32 | UInt64(crater.center.y.bitPattern)
        var rng = RNG(seed: seed)
        let count = crater.kind == .giantMeteor ? 72 : 44
        fragments = (0..<count).map { MeteorFragment(crater, in: world, index: $0, rng: &rng) }
    }
}

final class MeteorDebrisCache {
    private var impacts = [ImpactCrater]()
    private var coastal = false
    private var tracks = [MeteorDebris]()

    func draw(_ mesh: Mesh, _ world: World, _ time: Float, _ eye: V) {
        let craters = world.impactCraters ?? []
        if craters != impacts || coastal != world.setting.coastline {
            impacts = craters
            coastal = world.setting.coastline
            tracks = craters.suffix(4).map { MeteorDebris(crater: $0, in: world) }
        }
        for track in tracks {
            let crater = track.crater
            let age = max(0, time - Float(crater.impactTick) * 0.1)
            let spot = V(crater.center.x, world.impactFloor(crater.center), crater.center.y)
            let range = length(spot - eye)
            if range > 160 { continue }
            if let view = mesh.plumageView {
                let delta = spot - view.eye
                if !view.sees(delta, dot(delta, view.direction), crater.radius + 23) { continue }
            }
            let count = range < 44 ? track.fragments.count : range < 76 ? 32 : 16
            for (index, fragment) in track.fragments.prefix(count).enumerated() {
                let pose = fragment.sample(at: age)
                let point = P(pose.position.x, pose.position.z)
                if pose.position.y < -3.9 && MeteorFragment.outsideTerrain(point, in: world) { continue }
                mesh.meteorFragment(fragment, pose, age, index)
            }
        }
    }
}

private extension Mesh {
    func meteorFragment(_ fragment: MeteorFragment, _ pose: MeteorFragment.Pose, _ age: Float, _ index: Int) {
        let rotation = pose.rotation(around: fragment.axis)
        let points = fragment.geometry.map { pose.position + rotation.act($0) }
        let heat = 1 - smooth(0.12, 1.65 + Float(index % 7) * 0.13, age)
        let tint = fragment.color * (1 - 0.28 * heat)
        for j in 0..<4 {
            let a = points[2 + j], b = points[2 + (j + 1) % 4]
            for (point, x, y) in [(points[0], b, a), (points[1], a, b)] {
                let normal = normalize(cross(x - point, y - point))
                let start = self.start
                let shade = 0.74 + 0.23 * Float((j + index * 3) % 4) / 3
                let color = tint * shade
                add(point, normal, color, 3)
                add(x, normal, color, 3)
                add(y, normal, color, 3)
                i += [start, start + 1, start + 2]
            }
        }
        if index % 3 == 0 && heat > 0.31 && age < (fragment.firstContact ?? 0) {
            let last = fragment.sample(at: max(0, age - 0.052)).position
            if distance(last, pose.position) > 0.02 {
                rod(pose.position, last, fragment.radius * 0.17 * heat, 0.008, rgb(0xf67631) * heat, 12, 4)
            }
        }
    }
}
