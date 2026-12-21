import Foundation
import simd

/// A sight exists only when the current (possibly historical) world supports
/// it. Looking through a camera never touches a real device or a saved tick.
enum VillageSight: Hashable, CaseIterable, Identifiable {
    case river, train, plane, street, drone, shuttle, orbit
    var id: Self { self }

    var chapter: Horizons.Chapter? {
        switch self {
        case .river: return nil
        case .train: return .steam
        case .plane: return .propeller
        case .street: return .street
        case .drone: return .drone
        case .shuttle: return .shuttle
        case .orbit: return .orbit
        }
    }

    var title: String {
        switch self {
        case .river: return "川の流れ"
        case .train: return "鉄道"
        case .plane: return "飛行機"
        case .street: return "街頭カメラ"
        case .drone: return "ドローン"
        case .shuttle: return "空の連絡便"
        case .orbit: return "宇宙旅行"
        }
    }

    var icon: String {
        switch self {
        case .river: return "water.waves"
        case .train: return "tram"
        case .plane: return "airplane"
        case .street: return "video"
        case .drone: return "scope"
        case .shuttle: return "airplane.departure"
        case .orbit: return "globe.asia.australia"
        }
    }

    var airborne: Bool { self == .drone || self == .plane || self == .train || self == .shuttle }

    func available(in world: World) -> Bool {
        if let chapter { return world.horizons.reached(chapter) }
        return !world.setting.volcano
    }

    func views(in world: World) -> [String] {
        switch self {
        case .river: return ["水面", "水中", "早瀬"]
        case .train: return ["列車", "ホーム", "鉄橋", "全景"] + (world.horizons.solarStation ? ["発電所"] : [])
        case .plane: return ["並走", "遠景"]
        case .street: return Lookout.stations(world).map(\.title)
        case .drone: return ["上空", "追跡", "機体"]
        case .shuttle: return ["追跡", "機内", "全景"]
        case .orbit: return ["打ち上げ", "船内", "船外"]
        }
    }
}

/// Flight time belongs to the viewing session, independent of the village's
/// clock. The controls work at a pause or during read-only journal replay.
struct SightCamera {
    let sight: VillageSight
    private(set) var index = 0
    private(set) var seconds: Float = 0
    private(set) var voyage: SpaceVoyage?
    private(set) var travelling = false
    private var previous: Camera?
    private var angle: Float = 0
    private var tilt: Float = 0
    private var scale: Float = 1

    init(_ sight: VillageSight) { self.sight = sight }

    mutating func select(_ i: Int, in world: World) {
        guard sight.views(in: world).indices.contains(i) else { return }
        index = i
        angle = 0; tilt = 0; scale = 1
        previous = nil
    }

    mutating func travel() { if sight == .orbit { travelling.toggle() } }
    mutating func skip() {
        guard sight == .orbit else { return }
        seconds = SpaceVoyage.next(seconds).0
        travelling = false
    }

    mutating func move(_ delta: P, zoom: Float) {
        guard zoom > 0, zoom.isFinite, delta.x.isFinite, delta.y.isFinite else { return }
        switch sight {
        case .shuttle, .orbit, .drone:
            guard sight != .drone || index != 0 else { return }
            let inside = index == 1 && sight != .drone
            let x: Float = inside ? 0.50 : .pi
            let y: Float = inside ? 0.25 : 0.74
            angle = min(x, max(-x, angle - delta.x * 0.007))
            tilt = min(y, max(-y, tilt + delta.y * 0.006))
            scale = min(inside ? 1.21 : 2.2, max(inside ? 0.82 : 0.68, scale / zoom))
        default: break
        }
    }

    mutating func resolve(_ world: World, aspect: Float, region: Region? = nil, fraction: Float = 1,
                          elapsed: Float = 0, reduced: Bool = false) -> Camera? {
        guard aspect.isFinite, aspect > 0, sight.available(in: world) else { return nil }
        let narrow = max(1, min(1.85, 0.89 / aspect))
        switch sight {
        case .river:
            return RiverView(rawValue: index)?.camera(in: world)
        case .train:
            switch index {
            case 0:
                guard let run = Railway.run(world, fraction) else { return nil }
                let base = Railway.camera(run, after: previous, elapsed: elapsed, reduced: reduced)
                previous = base
                return Self.trainCamera(base, run, aspect: aspect)
            case 1: return Camera(center: V(-23.3, 6.903, 47.001), yaw: -0.37, pitch: 0.31, radius: 5.72)
            case 2: return Camera(center: V(7, 5.82, Railway.track), yaw: -0.947, pitch: -0.046, radius: 11.84)
            case 3: return Camera(center: V(-6.06, 4.08, 45.5), yaw: 0.32, pitch: 0.585, radius: 65.34 * narrow)
            case 4: return world.horizons.solarStation ? StationPower.view : nil
            default: return nil
            }
        case .plane:
            guard let camera = Airliners.camera(in: world, close: index == 0, fraction: fraction),
                  let plane = Airliners.flight(world, fraction) else { return nil }
            return Self.planeCamera(camera, plane, aspect: aspect, close: index == 0)
        case .street:
            let posts = Lookout.stations(world)
            guard posts.indices.contains(index) else { return nil }
            return posts[index].camera
        case .drone:
            return SurveyFlight(world, fraction).chase(index, offset: angle, pitch: tilt, zoom: scale * narrow)
        case .shuttle:
            return AirShuttle(world, fraction).camera(index, aspect: aspect, angle: angle,
                                                      tilt: tilt, zoom: scale, reduced: reduced)
        case .orbit:
            if travelling { seconds += max(0, min(0.1, elapsed)) }
            voyage = SpaceVoyage(world, region, index, seconds: seconds, aspect: aspect, angle: angle,
                                  tilt: tilt, scale: scale, reduced: reduced)
            return voyage?.camera
        }
    }

    // A side-on view of the carriage works in landscape. In a narrow
    // viewport, look back along the train from beyond the cab while it
    // stops. Keep the eye on the safe side of the station wall throughout.
    private static func trainCamera(_ base: Camera, _ run: Railway.Run, aspect: Float) -> Camera {
        guard !run.line.closed else { return base }
        let weight = 1 - smooth(0.86, 1.36, aspect)
        let station = run.pass ? 0 : weight * (1 - smooth(0.42, 11, abs(run.x - Railway.stop)))
        let tight = run.line.express && run.direction < 0
        let inset: Float = run.line.express ? (tight ? 1.26 : 2.1) : 1.45
        let forward = run.line.half - inset
        let aim = V(run.x + run.direction * forward, Railway.top + 2.06, Railway.track + 0.16)
        var result = base
        result.center += (aim - base.center) * station
        result.yaw += (1.136 * run.direction - base.yaw) * station
        result.pitch += (0.284 - base.pitch) * station
        result.radius *= 1 + 0.36 * weight
        result.radius += (14.15 - result.radius) * station
        // The westbound express reaches x = -41.87 at its stop. Pulling
        // back by the same distance as on the eastbound service would put
        // the eye through the west portal. Raise it inside the tunnel mouth
        // instead. The PV canopy and lamps occupy a different strip on the
        // platform, so limit the whole sight line, not just the lens.
        var eye = result.eye
        eye.x = min(46.5, max(-46.5, eye.x))
        if tight { eye.y = max(eye.y, Railway.top + 3.4 + 3.1 * station) }
        let low = min(eye.x, result.center.x), high = max(eye.x, result.center.x)
        let canopy = smooth(-37, -32, high) * (1 - smooth(-18, -14, low))
        let platform = smooth(-47, -43, high) * (1 - smooth(-4, 0, low))
        let limit: Float = 51.76 - 2.98 * platform - 1.48 * canopy
        eye.z = min(limit, max(Railway.track + 2.03, eye.z))
        eye.y = max(eye.y, Railway.top + 3.52)
        return Camera.watch(from: eye, to: result.center)
    }

    // Solve for the two edges of the horizontal frustum in aircraft space.
    // A single aspect multiplier clips the nose or near wing on a banked
    // turn. The coarse mesh gives the envelope without loading the fine LOD.
    private static func planeCamera(_ base: Camera, _ flight: Airliners.Flight, aspect: Float, close: Bool) -> Camera {
        let axis = normalize(base.eye - base.center)
        let right = normalize(cross(up, axis))
        let vertical = cross(axis, right)
        let inverse = flight.matrix.transpose
        let x = inverse * right, y = inverse * vertical, z = inverse * axis
        let k = 2.14 / (max(0.12, aspect) * (close ? 0.87 : 0.61))
        let size = flight.design.length
        let center = inverse * ((base.center - flight.center) / size)
        var left: Float = 0, limit: Float = 0, height: Float = 0
        for v in Airliners.silhouette(flight.design) {
            let p = v.p.xyz - center
            let side = k * dot(p, x)
            let depth = dot(p, z)
            left = max(left, depth - side)
            limit = max(limit, depth + side)
            height = max(height, depth + abs(dot(p, y)) * 2.14 / 0.58)
        }
        var result = base
        let distance = max(base.radius / size, height, (left + limit) * 0.5)
        let shift = min(max(0, limit - distance), distance - left)
        result.center += right * (shift * size / k)
        result.radius = distance * size
        return result
    }

    func sound(_ world: World, camera: Camera, fraction: Float) -> JourneySound {
        switch sight {
        case .river: return JourneySound(stream: world, lens: camera)
        case .train:
            if let run = Railway.run(world, fraction), !run.line.closed { return JourneySound(train: run, lens: camera) }
        case .plane:
            if let plane = Airliners.flight(world, fraction) { return JourneySound(plane: plane, lens: camera) }
        case .shuttle: return JourneySound(shuttle: AirShuttle(world, fraction), lens: camera, cabin: index == 1)
        case .drone: return JourneySound(drone: SurveyFlight(world, fraction), lens: camera)
        case .orbit:
            if let voyage, travelling { return JourneySound(voyage: voyage) }
        case .street: break
        }
        return JourneySound()
    }
}
