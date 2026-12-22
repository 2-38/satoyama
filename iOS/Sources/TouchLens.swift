import Foundation
import simd

/// Coordinates are in view points, with the origin at the upper left. Neither
/// the device's scale nor adaptive Metal resolution changes the tap radius.
struct TouchProjection {
    let matrix: M
    let eye: V
    let size: P

    init(_ camera: Camera, size: P) {
        self.size = size
        eye = camera.eye
        matrix = camera.vp(size.x / max(size.y, 1)) * look(eye, camera.center)
    }

    func screen(_ point: V) -> P? {
        let q = matrix * F(point, 1)
        guard q.w > 0.001, q.z >= 0 else { return nil }
        return size * (P(q.x, -q.y) / q.w + 1) * 0.5
    }

    func terrain(_ point: P, in world: World, buildings: Bool) -> (ground: P, home: Int?)? {
        guard size.x > 0, size.y > 0, point.x >= 0, point.y >= 0,
              point.x <= size.x, point.y <= size.y else { return nil }
        let unit = point / size * 2 - 1
        let ray = matrix.inverse * F(unit.x, -unit.y, 0.5, 1)
        guard ray.w > 0 else { return nil }
        let d = normalize(ray.xyz / ray.w - eye)
        let limit = max(250, min(600, eye.y * 3))
        var depth: Float = 0.04
        if d.y < -0.001, eye.y > 44 { depth = max(depth, (eye.y - 44) / -d.y) }
        func hit(_ t: Float) -> (P, Int?)? {
            let q = eye + d * t
            let p = P(q.x, q.z)
            guard max(abs(p.x), abs(p.y)) < 31 else { return nil }
            if buildings, q.y < 44 {
                for lot in world.lots.indices where world.builtDoor(lot) {
                    if let height = world.roofHeight(lot, p), q.y <= height { return (p, lot) }
                }
            }
            if q.y <= world.impactFloor(p) { return (p, nil) }
            return nil
        }
        var previous = depth
        while depth < limit {
            if hit(depth) != nil {
                for _ in 0..<9 {
                    let mid = (previous + depth) * 0.5
                    if hit(mid) == nil { previous = mid } else { depth = mid }
                }
                return hit(depth)
            }
            previous = depth
            depth += 0.36
        }
        return nil
    }

    func subject(_ tap: P, in world: World) -> TouchLens.Subject? {
        var best: TouchLens.Subject?
        var nearest: Float = 23
        func consider(_ p: V, _ object: TouchLens.Subject) {
            guard let screen = screen(p) else { return }
            let gap = distance(screen, tap)
            guard gap < nearest else { return }
            // A person projected onto a roof may be in the next street.
            // Test the actual tap ray against the same roof profile used to
            // enter homes, including cottages and apartment blocks.
            let length = distance(eye, p)
            guard length > 0.001 else { return }
            let direction = (eye - p) / length
            for lot in world.lots.indices where world.builtDoor(lot) {
                let center = world.site(lot)
                let offset = center - P(p.x, p.z)
                let horizontal = P(direction.x, direction.z)
                let speed = simd_length(horizontal)
                let middle = dot(offset, horizontal) / max(0.00001, speed * speed)
                let closest = min(length, max(0, middle))
                guard distance(offset, horizontal * closest) < 5.7 else { continue }
                let extent = 5.7 / max(0.00001, speed)
                var t = max(0.16, middle - extent)
                let end = min(length, middle + extent)
                while t < end {
                    let q = p + t * direction
                    if let height = world.roofHeight(lot, P(q.x, q.z)), q.y < height { return }
                    t += 0.22
                }
            }
            nearest = gap
            best = object
        }
        for a in world.people where a.species == 0 && a.passage?.inside != true {
            guard let resident = world.resident(a) else { continue }
            let stature = resident.stature(world.familyTime)
            let foot = world.footing(a.p)
            for height: Float in [0.58, 1.10, 1.51] {
                consider(foot + up * height * stature, .resident(resident.id))
            }
        }
        for animal in world.ecology.animals where animal.canObserve {
            let focus = animal.focus(world.seconds, in: world)
            if distance(focus, eye) < 48 {
                consider(focus, .animal(animal.id))
            }
        }
        return best
    }
}

struct AnimalFraming: Equatable {
    let id: Int
    let scale: Float
    let token = UUID()
}

struct TouchLens {
    enum Subject: Equatable {
        case resident(Int), animal(Int), home(HouseVisit), sight(VillageSight)
    }
    var camera: Camera
    private(set) var framing: AnimalFraming?
    private(set) var subject: Subject?
    var sightCamera: SightCamera?
    private var indoor: HouseVisit? = nil
    private var streetCamera: Camera? = nil
    var room: HouseVisit? {
        if case .home(let place) = subject { return place }
        return indoor
    }

    init(camera: Camera) { self.camera = camera }

    // Look upstream from the east bank. The western approach to the
    // station is also the air shuttle's descent corridor in later years.
    static func river(aspect: Float) -> Self {
        Self(camera: Camera(center: V(0, 0.6, -2), yaw: 0.23, pitch: 0.76, radius: aspect < 0.8 ? 62 : 55))
    }

    static func bay(aspect: Float) -> Self {
        let c = Camera(center: V(0, 0.6, -14), yaw: 0.095, pitch: 0.28, radius: aspect < 0.8 ? 74 : 63)
        return Self(camera: c)
    }

    static func camp(in world: World, aspect: Float) -> Self {
        guard let j = world.season?.camp else { return river(aspect: aspect) }
        let center = world.site(j)
        return Self(camera: Camera(center: pos(center) + up, yaw: center.y > 0 ? 2.74 : -0.36,
                                   pitch: 0.57, radius: aspect < 0.8 ? 25 : 18))
    }

    mutating func focus(on target: Subject, in world: World, aspect: Float) -> Bool {
        let narrow = aspect < 0.8
        framing = nil
        indoor = nil
        streetCamera = nil
        sightCamera = nil
        switch target {
        case .sight(let sight):
            var route = SightCamera(sight)
            guard let view = route.resolve(world, aspect: aspect) else { return false }
            camera = view
            sightCamera = route
        case .resident(let id):
            guard let actor = world.people.firstIndex(where: { $0.species == 0 && $0.identity == id }) else { return false }
            let person = world.people[actor]
            camera = Camera(center: world.footing(person.p) + up, yaw: person.heading + 0.31,
                            pitch: 0.18, radius: narrow ? 3.45 : 2.9)
            subject = target
            return follow(in: world, aspect: aspect)
        case .animal(let id):
            guard let animal = world.ecology.animals.first(where: { $0.id == id && $0.canObserve }) else { return false }
            let factor: Float = narrow ? 1.85 : 1.15
            framing = AnimalFraming(id: id, scale: factor)
            camera = animal.inspection(world, world.seconds, framing: factor)
        case .home(let visit):
            guard let shell = RoomShell(world, visit) else { return false }
            camera = shell.view(aspect: aspect)
        }
        subject = target
        return true
    }

    // The renderer owns the exact trunks and shrubs. Accept one entrance
    // angle, only if no camera gesture or selection has superseded it.
    mutating func accept(_ angle: Camera, for request: AnimalFraming) {
        guard framing == request else { return }
        framing = nil
        camera.pitch = angle.pitch
        camera.yaw = angle.yaw
    }

    /// Stable identifiers survive death, arrivals and changes of array order.
    mutating func follow(in world: World, aspect: Float, region: Region? = nil, fraction: Float = 1,
                         elapsed: Float = 0, reduced: Bool = false) -> Bool {
        switch subject {
        case .sight:
            guard let view = sightCamera?.resolve(world, aspect: aspect, region: region, fraction: fraction,
                                                   elapsed: elapsed, reduced: reduced) else { return false }
            camera = view
        case .resident(let id):
            guard let actor = world.people.firstIndex(where: { $0.species == 0 && $0.identity == id }) else { return false }
            let p = world.people[actor]
            if let step = p.passage, step.inside {
                if indoor?.lot != step.lot {
                    guard let layout = HouseLayout(world, step.lot) else { return false }
                    let visit = HouseVisit(lot: step.lot, floor: layout.bestFloor(world, for: actor))
                    guard let shell = RoomShell(world, visit) else { return false }
                    if indoor == nil { streetCamera = camera }
                    indoor = visit
                    camera = shell.view(aspect: aspect)
                }
                return true
            }
            if let streetCamera {
                camera = streetCamera
                self.streetCamera = nil
                indoor = nil
            }
            let height = (world.resident(p)?.stature(world.familyTime) ?? 1) * 1.12
            camera.center = world.footing(p.p) + height * up
        case .animal(let id):
            guard let animal = world.ecology.animals.first(where: { $0.id == id && $0.canObserve }) else { return false }
            camera.center = animal.focus(world.seconds, in: world)
        case .home(let visit):
            guard let shell = RoomShell(world, visit) else { return false }
            camera.center = shell.center + up * 0.63
        case nil: break
        }
        return true
    }

    func resolved(in world: World) -> Camera {
        if room != nil || sightCamera != nil { return camera }
        if case .animal(let id) = subject, world.ecology.animals.first(where: { $0.id == id })?.species == .fish {
            return camera
        }
        return camera.aboveGround(world).unobstructed(world)
    }

    mutating func orbit(_ delta: P) {
        guard delta.x.isFinite, delta.y.isFinite else { return }
        if sightCamera != nil { sightCamera?.move(delta, zoom: 1); return }
        framing = nil
        camera.yaw = (camera.yaw - delta.x * 0.007).truncatingRemainder(dividingBy: tau)
        let minimum: Float = subject == nil ? 0.085 : -0.32
        camera.pitch = min(1.49, max(minimum, camera.pitch + delta.y * 0.006))
    }

    mutating func magnify(_ scale: Float) {
        guard scale > 0, scale.isFinite, scale != 1 else { return }
        framing = nil
        let range: ClosedRange<Float>
        switch subject {
        case .sight: sightCamera?.move(.zero, zoom: scale); return
        case .home: range = 1.4...38
        case .resident: range = indoor == nil ? 0.72...14 : 1.4...38
        case .animal: range = 0.13...12
        case nil: range = 2.5...240
        }
        camera.radius = min(range.upperBound, max(range.lowerBound, camera.radius / scale))
    }

    mutating func pan(_ delta: P, height: Float) {
        guard subject == nil, delta.x.isFinite, delta.y.isFinite, height > 0 else { return }
        framing = nil
        let forward = dir(camera.yaw)
        let shift = (cross(up, forward) * delta.x + forward * delta.y / max(0.35, sin(camera.pitch)))
            * camera.radius / (height * 1.07)
        camera.center.x = max(-31, min(31, camera.center.x - shift.x))
        camera.center.z = max(-31, min(31, camera.center.z - shift.z))
        camera.center.y = max(0.48, min(camera.center.y, 2))
        subject = nil
        camera.radius = max(2.5, camera.radius)
    }
}
