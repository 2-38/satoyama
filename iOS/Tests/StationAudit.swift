import Foundation
import simd

/// Intersect the optical axis with the actual stationary railway triangles.
/// A projected cab can fit the frame while a tunnel wall fills every pixel.
struct StationAudit {
    private struct Face {
        let origin, u, v, low, high: V

        func blocks(_ eye: V, _ ray: V, _ a: V, _ b: V) -> Bool {
            if high.x < a.x || low.x > b.x || high.y < a.y || low.y > b.y || high.z < a.z || low.z > b.z {
                return false
            }
            let p = cross(ray, v)
            let determinant = dot(u, p)
            if abs(determinant) < 1e-7 { return false }
            let delta = eye - origin
            let x = dot(delta, p) / determinant
            if x < 0 || x > 1 { return false }
            let q = cross(delta, u)
            let y = dot(ray, q) / determinant
            if y < 0 || x + y > 1 { return false }
            let t = dot(v, q) / determinant
            return t >= 0 && t < 1
        }
    }

    private var faces = [Face]()

    init(_ world: World) {
        let mesh = Mesh()
        mesh.railwayStatic(world)
        for index in stride(from: 0, to: mesh.i.count, by: 3) {
            let a = mesh.v[Int(mesh.i[index])].p.xyz
            let b = mesh.v[Int(mesh.i[index + 1])].p.xyz
            let c = mesh.v[Int(mesh.i[index + 2])].p.xyz
            let low = simd_min(a, simd_min(b, c))
            let high = simd_max(a, simd_max(b, c))
            if high.y < 6 || low.y > 16 || high.z < Railway.track || low.z > 53 { continue }
            faces.append(Face(origin: a, u: b - a, v: c - a, low: low, high: high))
        }
    }

    func obstruction(_ camera: Camera) -> V? {
        let eye = camera.eye, ray = camera.center - eye
        let a = simd_min(eye, camera.center), b = simd_max(eye, camera.center)
        return faces.first(where: { $0.blocks(eye, ray, a, b) })?.origin
    }
}
