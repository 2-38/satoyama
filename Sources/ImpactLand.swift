import Metal
import simd

/// The original grid carries craters and real-time terrain sculpting into depth,
/// tessellation, shadows and reflections. A cached copy keeps the base terrain immutable.
struct ImpactLand {
    let source: MTLBuffer
    let craters: [ImpactCrater]
    let sculptRevision: Int
    let sculptTiles: [SculptTile]
    let batch: Batch

    init?(_ ground: Batch, _ world: World, _ craters: [ImpactCrater], _ device: MTLDevice) {
        guard let grid = ground.groundGrid,
              let copy = device.makeBuffer(bytes: ground.verts.contents(), length: ground.verts.length) else { return nil }
        source = ground.verts
        self.craters = craters
        self.sculptRevision = world.terrainSculpt?.revision ?? 0
        self.sculptTiles = world.terrainSculpt?.tiles ?? []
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
        let hasSculpt = world.terrainSculpt != nil

        for j in 0..<(side * side) {
            let p = P(soil[j].p.x, soil[j].p.z)
            let craterShift = world.impactDisplacement(p)
            let sculptShift = hasSculpt ? world.sculptDisplacement(p) : 0
            let shift = craterShift + sculptShift
            if shift == 0 { continue }
            soil[j].p.y += shift
            altered[j] = true
            if craterShift != 0 {
                let bare = smooth(0.003, 0.18, abs(craterShift))
                let layers = 0.055 * sin(8.4 * soil[j].p.y + 0.83 * p.x + 0.54 * p.y)
                let scorched = 0.40 + layers + 0.11 * smooth(-1.6, 0.18, craterShift)
                soil[j].c.y += bare * (scorched - soil[j].c.y)
                soil[j].c.z *= 1 - bare
            }
            if sculptShift != 0 {
                // Suppress static turf/grass blades where earth is dug or raised;
                // transient water wetness is applied dynamically in Scene.msl from fluidInfo.
                let sculptBare = smooth(0.02, 0.14, abs(sculptShift))
                soil[j].c.z *= 1 - sculptBare
            }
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
            var changed = false
            var surviving: [Fitting] = []
            surviving.reserveCapacity(props.items.count)
            for item in props.items {
                let p = P(item.transform.anchor.x, item.transform.anchor.z)
                if craters.contains(where: { distance_squared($0.center, p) < $0.radius * $0.radius * 0.82 }) {
                    changed = true
                    continue
                }
                var updated = item
                if hasSculpt {
                    let delta = world.sculptDisplacement(p)
                    let probe: Float = 0.25
                    let localSculpt = max(
                        abs(delta),
                        max(abs(world.sculptDisplacement(p + P(probe, 0))), abs(world.sculptDisplacement(p - P(probe, 0)))),
                        max(abs(world.sculptDisplacement(p + P(0, probe))), abs(world.sculptDisplacement(p - P(0, probe))))
                    )
                    if localSculpt > 0.008 {
                        let slope = world.terrainSlope(p)
                        // Clear props undercut by digging or sitting on steep carved faces.
                        if item.shape == .pebble {
                            if abs(delta) > 0.38 || slope > 0.68 {
                                changed = true
                                continue
                            }
                            if abs(delta) > 0.008 {
                                var transform = item.transform
                                transform.anchor.y += delta - 0.04 * smooth(0.05, 0.35, abs(delta))
                                updated = Fitting(shape: item.shape, transform: transform, size: item.size, radius: item.radius)
                                changed = true
                            }
                        } else {
                            if delta < -0.06 || abs(delta) > 0.25 || slope > 0.52 {
                                changed = true
                                continue
                            }
                            if abs(delta) > 0.008 {
                                var transform = item.transform
                                transform.anchor.y += delta
                                updated = Fitting(shape: item.shape, transform: transform, size: item.size, radius: item.radius)
                                changed = true
                            }
                        }
                    }
                }
                surviving.append(updated)
            }
            if changed {
                surface.parts = surviving.isEmpty ? nil : Parts(surviving, device)
            }
        }
        batch = surface
    }
}
