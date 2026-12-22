import Metal
import simd

/// The original grid carries the crater into depth, tessellation, shadows
/// and reflections. A cached copy keeps the pre-impact terrain immutable.
struct ImpactLand {
    let source: MTLBuffer
    let craters: [ImpactCrater]
    let batch: Batch

    init?(_ ground: Batch, _ world: World, _ craters: [ImpactCrater], _ device: MTLDevice) {
        guard let grid = ground.groundGrid,
              let copy = device.makeBuffer(bytes: ground.verts.contents(), length: ground.verts.length) else { return nil }
        source = ground.verts
        self.craters = craters
        var surface = ground
        surface.verts = copy
        let vertices = copy.contents().bindMemory(to: Vertex.self, capacity: copy.length / MemoryLayout<Vertex>.stride)
        let side = SoilGrid.side + 1
        let half = SoilGrid.radius
        let pitch = SoilGrid.pitch
        let soil = vertices.advanced(by: grid.vertex)
        var altered = [Bool](repeating: false, count: side * side)
        var low: Float = 0
        var high: Float = 0.56
        for j in 0..<(side * side) {
            let p = P(soil[j].p.x, soil[j].p.z)
            let shift = world.impactDisplacement(p)
            guard shift != 0 else { continue }
            soil[j].p.y += shift
            let bare = smooth(0.003, 0.18, abs(shift))
            let layers = 0.055 * sin(8.4 * soil[j].p.y + 0.83 * p.x + 0.54 * p.y)
            let scorched = 0.40 + layers + 0.11 * smooth(-1.6, 0.18, shift)
            soil[j].c.y += bare * (scorched - soil[j].c.y)
            soil[j].c.z *= 1 - bare
            altered[j] = true
            low = min(low, soil[j].p.y)
            high = max(high, soil[j].p.y)
        }
        for row in 1..<(2 * half) {
            for col in 1..<(2 * half) {
                let j = row * side + col
                if altered[j] || altered[j - 1] || altered[j + 1] || altered[j - side] || altered[j + side] {
                    let normal = normalize(V(soil[j - 1].p.y - soil[j + 1].p.y, 2 * pitch,
                                             soil[j - side].p.y - soil[j + side].p.y))
                    soil[j].n = F(normal, soil[j].n.w)
                }
            }
        }
        // The display pedestal has a lid just below the old ground plane.
        // Its walls still meet the edge of the scene and the floor sits below the new cut.
        if let lid = ground.dioramaBox, low < -0.87 {
            for j in lid where vertices[j].n.y > 0.99 {
                vertices[j].p.y = min(vertices[j].p.y, low - 0.12)
            }
        }

        let end = grid.index + 6 * SoilGrid.side * SoilGrid.side
        surface.parcels = ground.parcels.map { group in
            guard group.end > grid.index, group.start < end else { return group }
            var a = group.low
            var b = group.high
            a.y = min(a.y, low - 0.03)
            b.y = max(b.y, high + 0.03)
            return DrawRange(start: group.start, end: group.end, low: a, high: b, masked: group.masked,
                             basin: group.basin, soil: group.soil, surface: group.surface)
        }
        if let props = ground.parts {
            let surviving = props.items.filter {
                let p = P($0.transform.anchor.x, $0.transform.anchor.z)
                return !craters.contains { distance_squared($0.center, p) < $0.radius * $0.radius * 0.82 }
            }
            if surviving.count != props.items.count {
                surface.parts = surviving.isEmpty ? nil : Parts(surviving, device)
            }
        }
        batch = surface
    }
}
