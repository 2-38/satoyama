import Foundation
import simd

// Shared geometric queries for the 3 km volcanic basin. Keeps all visual
// terrain, road, terrace, house and forest grounding strictly synchronized
// with the coarse 4 m basin mesh without altering Cone.height or simulation.
enum Basin {
    static let roadEnds: [(Int, Int)] = [(0, 206), (1, 1334), (2, 1145)]

    static func roadEnd(_ j: Int) -> Int {
        if j == 0 { return 206 }
        return j % 2 == 1 ? 1334 : 1145
    }

    static func gradient(_ p: P) -> P {
        let dx = (Cone.height(p + P(2, 0)) - Cone.height(p - P(2, 0))) * 0.25
        let dz = (Cone.height(p + P(0, 2)) - Cone.height(p - P(0, 2))) * 0.25
        return P(dx, dz)
    }

    static func slope(_ p: P) -> Float {
        length(gradient(p))
    }

    static func normal(_ p: P) -> V {
        let g = gradient(p)
        return normalize(V(-g.x, 1, -g.y))
    }

    // Exact piecewise-linear elevation of the 4 m mountain grid triangle at p.
    static func meshHeight(_ p: P) -> Float {
        let border = max(abs(p.x), abs(p.y))
        if border <= 36 { return beach(p) }
        let fx = (p.x + 1500) * 0.25
        let fz = (p.y + 1500) * 0.25
        let l = max(0, min(749, Int(floor(fx))))
        let j = max(0, min(749, Int(floor(fz))))
        let u = max(0, min(1, fx - Float(l)))
        let v = max(0, min(1, fz - Float(j)))
        let x0 = -1500 + Float(l) * 4
        let z0 = -1500 + Float(j) * 4
        let h00 = Cone.height(P(x0, z0))
        let h11 = Cone.height(P(x0 + 4, z0 + 4))
        if u >= v {
            let h10 = Cone.height(P(x0 + 4, z0))
            return h00 + u * (h10 - h00) + v * (h11 - h10)
        }
        let h01 = Cone.height(P(x0, z0 + 4))
        return h00 + u * (h11 - h01) + v * (h01 - h00)
    }

    static func surfaceY(_ p: P, lift: Float = 0) -> Float {
        max(Cone.height(p), meshHeight(p)) + lift
    }

    static func floorMinY(_ p: P, height: Float? = nil) -> Float {
        min(height ?? Cone.height(p), meshHeight(p))
    }

    // Coastal beach ribbon along the actual shoreline only; zero on inland plains.
    static func beachFactor(_ p: P, height: Float? = nil) -> Float {
        let h = height ?? Cone.height(p)
        let coastal = p.y - Cone.shore(p.x)
        let shoreRibbon = (1 - smooth(1.5, 16.5, coastal)) * (1 - smooth(0.85, 2.5, h))
        let villageBeach = (1 - smooth(-31.2, -30.0, p.y)) * (1 - smooth(36, 46, abs(p.x)))
        return max(shoreRibbon, villageBeach)
    }

    // Organic, non-periodic tone variation for the basin ground mesh.
    static func macroTone(_ p: P) -> Float {
        let a = sin(p.x * 0.013 + p.y * 0.007) * cos(p.y * 0.011 - p.x * 0.005)
        let b = sin(p.x * 0.037 - p.y * 0.029) * cos(p.x * 0.019 + p.y * 0.031)
        return 0.94 + 0.045 * a + 0.025 * b
    }

    static func mountainVertexColor(_ p: P, height: Float? = nil) -> V {
        let border = max(abs(p.x), abs(p.y))
        let nearVillage = 1 - smooth(36, 128, border)
        return V(macroTone(p), beachFactor(p, height: height), nearVillage)
    }

    // Distance from p to any active trail road segment.
    static func roadClearance(_ p: P) -> Float {
        var best: Float = 1e6
        if p.x < -24 && p.x > -Float(roadEnd(0)) - 12 {
            let base = max(29, min(Float(roadEnd(0)), -p.x))
            for d: Float in [-4, 0, 4] {
                let s = max(29, min(Float(roadEnd(0)), base + d))
                best = min(best, distance(p, Trail.path(0, s)))
            }
        }
        if p.x > 24 && p.x < Float(roadEnd(1)) + 12 {
            let base = max(29, min(Float(roadEnd(1)), p.x))
            for d: Float in [-4, 0, 4] {
                let s = max(29, min(Float(roadEnd(1)), base + d))
                best = min(best, distance(p, Trail.path(1, s)))
            }
        }
        if p.y > 24 && p.y < Float(roadEnd(2)) + 12 {
            let base = max(29, min(Float(roadEnd(2)), p.y))
            for d: Float in [-4, 0, 4] {
                let s = max(29, min(Float(roadEnd(2)), base + d))
                best = min(best, distance(p, Trail.path(2, s)))
            }
        }
        return best
    }

    // 0: unsuitable (steep mountain/water/town), 1: flat valley paddy, 2: gentle foothill terrace.
    static func fieldKind(_ center: P, halfX: Float, halfZ: Float) -> Int {
        var minH: Float = 1e6
        var maxH: Float = -1e6
        var maxS: Float = 0
        for j in 0...4 {
            let vz = (Float(j) * 0.25 - 0.5) * 2
            for l in 0...4 {
                let vx = (Float(l) * 0.25 - 0.5) * 2
                let pt = center + P(vx * halfX, vz * halfZ)
                if abs(pt.x) < 40.5 && abs(pt.y) < 40.5 { return 0 }
                let h = Cone.height(pt)
                if h < 0.35 || beachFactor(pt) > 0.32 { return 0 }
                let s = slope(pt)
                minH = min(minH, h)
                maxH = max(maxH, h)
                maxS = max(maxS, s)
            }
        }
        if maxS > 0.33 || maxH > 58 || (maxH - minH) > 7.8 { return 0 }
        if maxS <= 0.19 && (maxH - minH) <= 3.6 { return 1 }
        return 2
    }

    // Forest clearing respects topographic slope so steep volcanic slopes stay
    // forested down to the valley edge instead of carving bald circles uphill.
    static func isClearedForForest(_ p: P, slope cachedSlope: Float? = nil) -> Bool {
        if roadClearance(p) < 5.4 { return true }
        let s = cachedSlope ?? slope(p)
        if s > 0.26 { return false }
        for hub in Trail.hubs {
            let d2 = distance_squared(p, hub)
            if d2 < 142 * 142 {
                // Keep a tighter yard around steep hillside hubs; full fields on flat plains.
                let limit: Float = s > 0.20 ? 112 : 142
                if d2 < limit * limit { return true }
            }
        }
        return false
    }

    // Aperiodic organic woodland openings to replace the periodic sine/cosine polka dots.
    static func isNaturalGlade(_ p: P, height: Float? = nil) -> Bool {
        // Keep the lower volcanic slopes naturally forested without bare holes.
        if length(p - Cone.vent) < 520 && (height ?? Cone.height(p)) < 75 { return false }
        let a = sin(p.x * 0.0083 + p.y * 0.0051) + cos(p.y * 0.0097 - p.x * 0.0043)
        let b = sin(p.x * 0.0191 - p.y * 0.0149 + 1.3) * cos(p.x * 0.0067 + p.y * 0.0173)
        let c = sin(p.x * 0.031 + p.y * 0.027 - 0.8)
        return (a * 0.55 + b * 0.45 + c * 0.18) < -1.18
    }

    // Buildable house stations around a hub: shifts away from steep volcano walls
    // when a hub sits right against the mountain foot (such as Hub 0).
    static func houseSites(_ index: Int, _ stage: Int) -> [(p: P, normal: P, minY: Float, maxY: Float, centerY: Float)] {
        let axial = index > 0 && index % 2 == 0
        let center = Trail.lengths[index]
        let maxStation = Float(roadEnd(index)) - 3
        let target = max(1, stage * 6 + 2) + 1
        var footprints = [P]()
        var result = [(p: P, normal: P, minY: Float, maxY: Float, centerY: Float)]()

        // Try standard rows first, then fall back slightly toward the flat valley side if needed.
        let maxAttempts = target + 24
        for attempt in 0..<maxAttempts {
            if result.count >= target { break }
            let l = attempt
            let row = l / 2
            let offsetRow: Float
            if row < 5 {
                offsetRow = Float(row - 2)
            } else if row < 12 {
                offsetRow = Float(row - 7)
            } else {
                offsetRow = -Float(row - 9)
            }
            var station = center + offsetRow * 12.4
            if station > maxStation {
                // Mirror steep overflow onto the gentle valley approach side.
                station = center - (station - center) - 12.4
            }
            if station < 48 || station > maxStation { continue }
            let side: Float = l % 2 == 0 ? 1 : -1
            let axis = normalize(Trail.path(index, station + 1) - Trail.path(index, station - 1))
            let normal = P(-axis.y, axis.x) * side
            let street = Trail.path(index, station)
            let p = street + normal * (row < 5 ? 11.3 : 24.6)
            if abs(p.x) < 44 && abs(p.y) < 44 { continue }
            if footprints.contains(where: { distance($0, p) < 10.8 }) { continue }
            let offset = axial ? p.y : abs(p.x)
            let pathGap = (-12...12).map { distance(Trail.path(index, max(29, min(Float(roadEnd(index)), offset + Float($0)))), p) }.min()!
            if pathGap < 8.2 { continue }

            let cY = surfaceY(p)
            if cY < 0.45 || beachFactor(p) > 0.35 { continue }
            var minY: Float = cY
            var maxY: Float = cY
            var maxS = slope(p)
            for dx: Float in [-3.8, 3.8] {
                for dz: Float in [-3.8, 3.8] {
                    let corner = p + P(dx, dz)
                    minY = min(minY, floorMinY(corner))
                    maxY = max(maxY, surfaceY(corner))
                    maxS = max(maxS, slope(corner))
                }
            }
            if maxS > 0.34 || (maxY - minY) > 2.4 { continue }
            footprints.append(p)
            result.append((p, normal, minY, maxY, cY))
        }
        return result
    }
}

extension Mesh {
    // Stitch the 0.2 m playable terrain border (|x|=36 or |z|=36) cleanly to
    // the 4.0 m mountain ring at |x|=40 or |z|=40 so there is zero height crack.
    private func stitchPlayableRim() {
        let steps = 180 // 0.4 m spacing along each 72 m side (exact divisor of 4.0 m -> 10 per cell)
        let inner: Float = 36
        let outer: Float = 40

        func emitStrip(_ isHorizontal: Bool, _ sign: Float) {
            // Interpolate outer edge height linearly between the 4 m grid nodes so
            // it shares the exact edge of the coarse mountain mesh at ±40.
            func outerPoint(_ t: Float) -> P { isHorizontal ? P(t, sign * outer) : P(sign * outer, t) }
            func innerPoint(_ t: Float) -> P { isHorizontal ? P(t, sign * inner) : P(sign * inner, t) }
            func outerY(_ t: Float) -> Float {
                let c0 = floor(t * 0.25) * 4
                let u = (t - c0) * 0.25
                let a = Cone.height(outerPoint(c0))
                let b = Cone.height(outerPoint(c0 + 4))
                return a + (b - a) * u
            }

            let baseIdx = start
            for i in 0...steps {
                let t = -inner + Float(i) * (72 / Float(steps))
                let pi = innerPoint(t)
                let po = outerPoint(t)
                let qi = V(pi.x, beach(pi), pi.y)
                let qo = V(po.x, outerY(t), po.y)
                add(qi, Basin.normal(pi), Basin.mountainVertexColor(pi), 27)
                add(qo, Basin.normal(po), Basin.mountainVertexColor(po), 27)
                if i > 0 {
                    let k = baseIdx + UInt32(i * 2)
                    // Keep consistent upward-facing winding on all 4 sides.
                    if (isHorizontal && sign > 0) || (!isHorizontal && sign < 0) {
                        face(k - 2, k, k + 1, k - 1)
                    } else {
                        face(k - 2, k - 1, k + 1, k)
                    }
                }
            }
            // Close the two 4x4 corner triangles at ±36..±40 cleanly.
            for endSign: Float in [-1, 1] {
                let cInner = isHorizontal ? P(endSign * inner, sign * inner) : P(sign * inner, endSign * inner)
                let cOuterA = isHorizontal ? P(endSign * inner, sign * outer) : P(sign * outer, endSign * inner)
                let cOuterB = isHorizontal ? P(endSign * outer, sign * outer) : P(sign * outer, endSign * outer)
                let k = start
                add(V(cInner.x, beach(cInner), cInner.y), Basin.normal(cInner), Basin.mountainVertexColor(cInner), 27)
                add(V(cOuterA.x, Cone.height(cOuterA), cOuterA.y), Basin.normal(cOuterA), Basin.mountainVertexColor(cOuterA), 27)
                add(V(cOuterB.x, Cone.height(cOuterB), cOuterB.y), Basin.normal(cOuterB), Basin.mountainVertexColor(cOuterB), 27)
                if (isHorizontal && sign * endSign > 0) || (!isHorizontal && sign * endSign < 0) {
                    i += [k, k + 2, k + 1]
                } else {
                    i += [k, k + 1, k + 2]
                }
            }
        }

        emitStrip(true, -1)
        emitStrip(true, 1)
        emitStrip(false, -1)
        emitStrip(false, 1)
    }

    // Soften the transition immediately outside the 72x72 m playable square with
    // cohesive satoyama copse trees using the same hero cedar/maple instances as
    // the village so there is zero stylistic jump between foreground and outskirts.
    private func villagePerimeterTransition() {
        guard instanced else { return }
        var rng = RNG(seed: 44197)
        let anchors: [P] = [
            P(-46, 52), P(-62, 56), P(-56, -18), P(48, 44), P(58, -14),
            P(52, 16), P(-18, 52), P(16, 56), P(66, 54), P(-68, 44)
        ]
        for anchor in anchors {
            let count = Int(rng.r(2, 4))
            for _ in 0..<count {
                let p = anchor + P(rng.r(-8.5, 8.5), rng.r(-8.5, 8.5))
                if max(abs(p.x), abs(p.y)) <= 38.5 { continue }
                if Basin.beachFactor(p) > 0.16 || Cone.height(p) < 0.42 { continue }
                if Basin.roadClearance(p) < 6.8 { continue }
                let q = V(p.x, Basin.floorMinY(p), p.y)
                let h = rng.r(5.6, 10.4)
                if rng.r() < 0.48 {
                    cedar(q, h, &rng, true)
                } else {
                    let tint = rgb([0x5a7833, 0x6b8538, 0x4f6b2e, 0x7b8d3c][Int(rng.r(0, 4))]) * rng.r(0.86, 1.12)
                    maple(q, h * 0.145, tint, &rng)
                }
            }
        }
    }

    func mountain(trails: Bool = true) {
        box(V(0, -91, 0), V(3048, 145, 3048), rgb(0xa67549), 2)
        v.reserveCapacity(v.count + 751 * 751)
        i.reserveCapacity(i.count + 750 * 750 * 6)
        // Reuse shared half-grid Cone.height samples across adjacent 4 m nodes:
        // (x+2, z) for column l equals (x-2, z) for column l+1, and (x, z+2) for row j
        // equals (x, z-2) for row j+1. Bit-exact to Basin.normal(p).
        var hNorth = [Float](repeating: 0, count: 751)
        for l in 0...750 {
            hNorth[l] = Cone.height(P(-1500 + Float(l) * 4, -1502))
        }
        for j in 0...750 {
            let z = -1500 + Float(j) * 4
            var hWest = Cone.height(P(-1502, z))
            for l in 0...750 {
                let x = -1500 + Float(l) * 4
                let p = P(x, z)
                let q = Cone.point(p)
                let hEast = Cone.height(P(x + 2, z))
                let hSouth = Cone.height(P(x, z + 2))
                let dx = (hEast - hWest) * 0.25
                let dz = (hSouth - hNorth[l]) * 0.25
                hWest = hEast
                hNorth[l] = hSouth
                let n = normalize(V(-dx, 1, -dz))
                let k = start
                add(q, n, Basin.mountainVertexColor(p, height: q.y), 27)
                // Leave [-40, 40] open for the 0.2 m playable terrain + perimeter stitch collar.
                if l > 0 && j > 0 && !(p.x > -40 && p.x <= 40 && p.y > -40 && p.y <= 40) {
                    face(k - 752, k - 751, k, k - 1)
                }
            }
        }
        stitchPlayableRim()
        for s: Float in [-1, 1] {
            for i in 0..<750 {
                let x = Float(i) * 4 - 1500
                for (p, d) in [(P(x, 1500 * s), P(4, 0)), (P(1500 * s, x), P(0, 4))] {
                    let a = Cone.point(p), b = Cone.point(p + d)
                    quad(a, b, V(b.x, -20, b.z), V(a.x, -20, a.z), stone, 19)
                }
            }
            for y: Float in [-35, -136] {
                box(V(s * 1524, y, 0), V(1, 4, 3048), rgb(0xd7b574), 7)
                box(V(0, y, s * 1524), V(3048, 4, 1), rgb(0xd7b574), 7)
            }
        }
        villagePerimeterTransition()
        if !trails { return }
        for (j, end) in Basin.roadEnds {
            // Build each trail as a single watertight shared-vertex ribbon. Sample at
            // 0.25 m across the village berm (29..38) so the curved 0.2 m terrain ridge
            // never pokes through a 1 m chord, then 1 m out to the hamlet terminus.
            var stations = [Float]()
            stations.reserveCapacity(end + 32)
            for q in 0..<36 { stations.append(29 + Float(q) * 0.25) }
            for k in 38...end { stations.append(Float(k)) }

            var ringStart = [UInt32]()
            ringStart.reserveCapacity(stations.count)

            for s in stations {
                let p = Trail.path(j, s)
                let pPrev = Trail.path(j, max(29, s - 1))
                let pNext = Trail.path(j, min(Float(end), s + 1))
                let along = normalize(pNext - pPrev)
                let side = P(-along.y, along.x)

                let entry = smooth(29.0, 36.0, s)
                let exit = 1 - smooth(Float(end - 5), Float(end), s)
                let endFade = entry * exit
                let halfW = 1.98 * (0.78 + 0.22 * entry) * (0.68 + 0.32 * exit)
                let vergeW = halfW * 1.56
                // Keep road strictly above both the 4 m mountain mesh and valley paddies (+0.058 m)
                // while clearing the convex village berm crest at 29..36 cleanly.
                let liftC = 0.054 + 0.094 * entry
                let liftE = 0.042 + 0.088 * entry

                let kInt = Int(s.rounded())
                if abs(s - Float(kInt)) < 0.001 && kInt >= 36 && kInt < end - 2 && kInt % 18 == 0 && Trail.hubs.contains(where: { distance($0, p) < 104 }) {
                    let poleP = p + side * (halfW * 1.18)
                    if Basin.slope(poleP) < 0.34 {
                        let baseY = Basin.floorMinY(poleP) - 0.55
                        let groundY = Basin.surfaceY(poleP)
                        let foot = V(poleP.x, baseY, poleP.y)
                        let top = V(poleP.x, groundY + 3.1, poleP.y)
                        rod(foot, top, 0.081, 0.057, timber, 2, 8)
                        let head = top - V(side.x, 0, side.y) * (halfW * 0.57)
                        rod(V(poleP.x, groundY + 2.94, poleP.y), head, 0.038, 0.035, timber, 2, 8)
                        box(head, V(0.37, 0.175, 0.37), rgb(0xffdd93), 6)
                    }
                }

                let pOL = p - side * vergeW
                let pL = p - side * halfW
                let pC = p
                let pR = p + side * halfW
                let pOR = p + side * vergeW

                // Compensate only positive convex bulge across the road cross-section (e.g.
                // village berm crest) so linear side slopes never lift or float.
                let pML = (pL + pC) * 0.5, pMR = (pR + pC) * 0.5
                let baseC = Basin.surfaceY(pC, lift: liftC)
                let baseL = Basin.surfaceY(pL, lift: liftE)
                let baseR = Basin.surfaceY(pR, lift: liftE)
                let liftMid = (liftC + liftE) * 0.5
                let bulgeL = max(0, Basin.surfaceY(pML, lift: liftMid) - (baseL + baseC) * 0.5)
                let bulgeR = max(0, Basin.surfaceY(pMR, lift: liftMid) - (baseR + baseC) * 0.5)
                let yC = baseC + max(bulgeL, bulgeR)
                let yL = baseL + bulgeL
                let yR = baseR + bulgeR
                let vergeDrop: Float = 0.03 + 0.06 * entry
                let yOL = min(yL - 0.025, Basin.floorMinY(pOL) - vergeDrop)
                let yOR = min(yR - 0.025, Basin.floorMinY(pOR) - vergeDrop)

                let nC = Basin.normal(pC)
                let nL = Basin.normal(pL)
                let nR = Basin.normal(pR)
                let nOL = Basin.normal(pOL)
                let nOR = Basin.normal(pOR)
                let nearV = 1 - smooth(36, 62, max(abs(p.x), abs(p.y)))

                // Material 29 vertex payload: c.x = acrossAbs (0 center, 1 edge, 1.35 verge),
                // c.y = endFade (0..1), c.z = nearVillage (0..1); wind stays 0 (no sway).
                let baseK = start
                ringStart.append(baseK)
                add(V(pOL.x, yOL, pOL.y), nOL, V(1.35, endFade, nearV), 29)
                add(V(pL.x, yL, pL.y), nL, V(0.92, endFade, nearV), 29)
                add(V(pC.x, yC, pC.y), nC, V(0.00, endFade, nearV), 29)
                add(V(pR.x, yR, pR.y), nR, V(0.92, endFade, nearV), 29)
                add(V(pOR.x, yOR, pOR.y), nOR, V(1.35, endFade, nearV), 29)

                if ringStart.count >= 2 {
                    let prev = ringStart[ringStart.count - 2]
                    let curr = baseK
                    for strip: UInt32 in 0..<4 {
                        face(prev + strip, curr + strip, curr + strip + 1, prev + strip + 1)
                    }
                }
            }
        }
    }

    // Smooth terrain-conforming paddy/crop parcel with midpoint clearance guard
    // and grounded earthen bund rims so zero z-fighting or floating edges occur.
    private func valleyField(_ center: P, _ halfX: Float, _ halfZ: Float, _ col: V, _ rng: inout RNG) {
        let nx = max(4, Int(ceil(halfX * 2 / 3.5)))
        let nz = max(4, Int(ceil(halfZ * 2 / 3.5)))
        let rows = nz + 1, cols = nx + 1
        var pts = [P](repeating: .zero, count: rows * cols)
        var ys = [Float](repeating: 0, count: rows * cols)
        for j in 0...nz {
            let vz = (Float(j) / Float(nz) - 0.5) * 2
            for l in 0...nx {
                let vx = (Float(l) / Float(nx) - 0.5) * 2
                let q = center + P(vx * halfX, vz * halfZ)
                pts[j * cols + l] = q
                // Stay strictly above the 4 m mountain mesh (+0.056 m) yet strictly below
                // crossing trail roads (+0.130..0.148 m) so roads never sink into paddies.
                ys[j * cols + l] = Basin.surfaceY(q, lift: 0.056)
            }
        }
        // Guarantee triangle interiors stay strictly above the 4 m mountain mesh.
        for j in 0..<nz {
            for l in 0..<nx {
                let i00 = j * cols + l, i10 = i00 + 1, i01 = i00 + cols, i11 = i01 + 1
                let mid = (pts[i00] + pts[i10] + pts[i01] + pts[i11]) * 0.25
                let interp = (ys[i00] + ys[i10] + ys[i01] + ys[i11]) * 0.25
                let need = Basin.meshHeight(mid) + 0.048 - interp
                if need > 0 {
                    ys[i00] += need; ys[i10] += need; ys[i01] += need; ys[i11] += need
                }
            }
        }
        let stripeAxis = rng.r() < 0.5
        let baseIdx = start
        for j in 0...nz {
            for l in 0...nx {
                let idx = j * cols + l
                let q = pts[idx]
                let n = Basin.normal(q)
                let furrow: Float = ((stripeAxis ? l : j) % 2 == 0) ? 0.96 : 1.03
                let shade = furrow * rng.r(0.95, 1.03)
                add(V(q.x, ys[idx], q.y), n, col * shade, 3)
                if l > 0 && j > 0 {
                    let k = baseIdx + UInt32(idx)
                    face(k - UInt32(cols) - 1, k - UInt32(cols), k, k - 1)
                }
            }
        }
        // Grounded earthen bund rims (畦) dropping below terrain on all 4 edges.
        let bund = rgb(0x6d753f) * rng.r(0.88, 1.06)
        func emitRim(_ a: P, _ ya: Float, _ b: P, _ yb: Float, _ outward: P) {
            let ao = a + outward * 0.45, bo = b + outward * 0.45
            let topA = V(a.x, ya, a.y), topB = V(b.x, yb, b.y)
            let botA = V(ao.x, Basin.floorMinY(ao) - 0.26, ao.y)
            let botB = V(bo.x, Basin.floorMinY(bo) - 0.26, bo.y)
            let n = normalize(V(outward.x, 0.65, outward.y))
            quad(topA, topB, botB, botA, bund, 3, n)
        }
        for l in 0..<nx {
            emitRim(pts[l + 1], ys[l + 1], pts[l], ys[l], P(0, -1))
            let b0 = nz * cols + l
            emitRim(pts[b0], ys[b0], pts[b0 + 1], ys[b0 + 1], P(0, 1))
        }
        for j in 0..<nz {
            let l0 = j * cols, l1 = (j + 1) * cols
            emitRim(pts[l0], ys[l0], pts[l1], ys[l1], P(-1, 0))
            let r0 = j * cols + nx, r1 = (j + 1) * cols + nx
            emitRim(pts[r1], ys[r1], pts[r0], ys[r0], P(1, 0))
        }
    }

    // Authentic Japanese contour-stepped terraced paddies (棚田) for gentle foothills.
    private func terracedField(_ center: P, _ halfX: Float, _ halfZ: Float, _ col: V, _ rng: inout RNG) {
        let g = Basin.gradient(center)
        let gLen = length(g)
        let down = gLen > 1e-4 ? -g / gLen : P(1, 0)
        let across = P(-down.y, down.x)
        let spanDown = min(halfX, halfZ) * 1.9
        let spanAcross = min(halfX, halfZ) * 1.85
        let steps = 3
        let stepDepth = spanDown / Float(steps)
        let wallCol = rgb(0x7c7565)
        let bundCol = rgb(0x66703c)

        for s in 0..<steps {
            let u0 = -spanDown * 0.5 + Float(s) * stepDepth + 0.15
            let u1 = u0 + stepDepth - 0.45
            let halfW = spanAcross * 0.5
            // Measure peak surface elevation across this terrace strip so the flat
            // deck sits strictly above the terrain with zero mesh penetration.
            var deckY: Float = -1e6
            for a in 0...4 {
                let va = (Float(a) * 0.25 - 0.5) * 2 * halfW
                for b in 0...2 {
                    let vb = u0 + (u1 - u0) * Float(b) * 0.5
                    let pt = center + down * vb + across * va
                    deckY = max(deckY, Basin.surfaceY(pt, lift: 0.08))
                }
            }
            let p00 = center + down * u0 - across * halfW
            let p10 = center + down * u0 + across * halfW
            let p11 = center + down * u1 + across * halfW
            let p01 = center + down * u1 - across * halfW
            let c00 = V(p00.x, deckY, p00.y)
            let c10 = V(p10.x, deckY, p10.y)
            let c11 = V(p11.x, deckY, p11.y)
            let c01 = V(p01.x, deckY, p01.y)
            let stepTint = col * rng.r(0.92, 1.07)
            quad(c00, c10, c11, c01, stepTint, 3, up)

            // Narrow raised earthen lip along the downhill edge of each paddy.
            let lip0 = center + down * (u1 - 0.35) - across * halfW
            let lip1 = center + down * (u1 - 0.35) + across * halfW
            let l00 = V(lip0.x, deckY + 0.06, lip0.y)
            let l10 = V(lip1.x, deckY + 0.06, lip1.y)
            let l11 = V(p11.x, deckY + 0.06, p11.y)
            let l01 = V(p01.x, deckY + 0.06, p01.y)
            quad(l00, l10, l11, l01, bundCol, 3, up)

            // Sloped dry-stone / earth retaining wall (石垣) anchored deep below terrain.
            func wall(_ a: P, _ b: P, _ outward: P, _ materialColor: V) {
                let ao = a + outward * 0.55, bo = b + outward * 0.55
                let topA = V(a.x, deckY + 0.05, a.y)
                let topB = V(b.x, deckY + 0.05, b.y)
                let botA = V(ao.x, min(deckY - 0.35, Basin.floorMinY(ao) - 0.55), ao.y)
                let botB = V(bo.x, min(deckY - 0.35, Basin.floorMinY(bo) - 0.55), bo.y)
                quad(topA, topB, botB, botA, materialColor, 3, normalize(V(outward.x, 0.32, outward.y)))
            }
            wall(p01, p11, down, wallCol * rng.r(0.88, 1.04))
            wall(p10, p00, -down, bundCol)
            wall(p00, p01, -across, wallCol * 0.92)
            wall(p11, p10, across, wallCol * 0.92)
        }
    }

    func hamlet(_ index: Int, _ stage: Int, _ near: Bool) {
        let hub = Trail.hubs[index]
        var rng = RNG(seed: UInt64(index * 548 + 989))
        let palette = [0x8ea346, 0x9b9648, 0x76903c, 0xa2a54f, 0x5d7534]
        for a in -4...4 {
            for b in -4...4 {
                let p = hub + P(Float(a) * 31, Float(b) * 31)
                if distance(p, hub) > 120 + Float(stage) * 7 { continue }
                // Split into realistic Japanese paddy sub-plots (14x29 m or 29x14 m) so
                // farmland organically hugs the foot of the volcano & curved bay shore.
                let splitX = (a + b + index) & 1 == 0
                let subCenters: [(P, Float, Float)] = splitX
                    ? [(p + P(-7.6, 0), 7.15, 14.7), (p + P(7.6, 0), 7.15, 14.7)]
                    : [(p + P(0, -7.6), 14.7, 7.15), (p + P(0, 7.6), 14.7, 7.15)]
                for (sc, hx, hz) in subCenters {
                    let col = rgb(palette[Int(rng.r(0, Float(palette.count)))])
                    let kind = Basin.fieldKind(sc, halfX: hx, halfZ: hz)
                    if kind == 1 {
                        valleyField(sc, hx, hz, col, &rng)
                    } else if kind == 2 && Basin.roadClearance(sc) > max(hx, hz) + 3.2 {
                        terracedField(sc, hx, hz, col, &rng)
                    }
                }
            }
        }
        let sites = Basin.houseSites(index, stage)
        for (l, site) in sites.enumerated() {
            let p = site.p, normal = site.normal
            let seatY = max(site.centerY, site.maxY - 0.34) + 0.16
            let o = V(p.x, seatY, p.y)
            let plinthBottom = site.minY - 0.68
            let plinthHeight = max(1.2, seatY - plinthBottom)
            if stage < 0 {
                oval(o, V(4, 1.5, 3), stone, 3, 9, 0.29)
                continue
            }
            let floors = stage >= 3 && l % 3 == 1 ? 3 : 1
            let h = Float(floors) * 2.96
            pose(o, atan2(-normal.x, -normal.y))
            if near {
                var local = RNG(seed: UInt64(377 + index * 37 + l * 439))
                // Grounded stone plinth reaching safely beneath the lowest slope corner.
                box(-up * (plinthHeight * 0.5), V(7.84, plinthHeight, 7.04), stone, 24)
                if floors > 1 { urban(.flat, l, &local) }
                else { house(l % 4 == 0, &local) }
                for j in 0...11 {
                    let point = o + forward * (3.5 + Float(j) * 0.44)
                    let y = Basin.surfaceY(P(point.x, point.z), lift: 0.14)
                    box(V(0, y - o.y, 3.5 + Float(j) * 0.44), V(local.r(0.87, 1.21), 0.12, 0.39), stone * local.r(0.8, 1.19), 24)
                }
                for x in 0...4 {
                    for k in 0...9 {
                        let q = V(1.14 + Float(x) * 0.53, 0, 4.1 + Float(k) * 0.37)
                        let v = o + rotate(q)
                        let base = q + up * (Basin.surfaceY(P(v.x, v.z), lift: 0.06) - o.y)
                        let green = rgb(l % 2 == 0 ? 0x639532 : 0x9caa40) * local.r(0.71, 1.18)
                        for j in 0...6 {
                            let d = dir(Float(j) * 2.4)
                            blade(base, base + d * 0.25 + up * local.r(0.19, 0.54), cross(d, up) * 0.052, green, 0.046)
                        }
                    }
                }
                pose()
                continue
            }
            // Grounded stone retaining plinth (石垣) beneath far hamlet buildings.
            box(-up * (plinthHeight * 0.5), V(7.46, plinthHeight, 5.66), stone * 0.88, 3)
            box(up * (h * 0.5), V(7.1, h + 0.15, 5.3), rgb(0xd6bd94) * rng.r(0.72, 1.08), 3)
            for side: Float in [-1, 1] {
                let slope = V(0, -1, 1.72 * side)
                block(up * (h + 0.82) + south * 1.72 * side, east * 4, slope, normalize(cross(east, slope)) * 0.14, rgb(0x515256), 7)
                for y in 0..<floors {
                    for j in -2...2 {
                        box(V(Float(j) * 1.36, 1.58 + Float(y) * 2.96, side * 2.66), V(1.05, 1.8, 0.06), timber, 5)
                    }
                }
            }
            pose()
        }
    }

    // 4-LOD lightweight organic mountain trees (Japanese cedar/cypress & satoyama broadleaf).
    // Uses flared root collars with mossy contact-shadow mounds (grounding trunks cleanly
    // on both flat meadows and steep slopes) and rounded/feathered multi-tier crowns (m=97
    // foliage, m=98 bark) without spiky diamond facets or alpha-test flicker.
    // Broadleaf (all LODs), Cedar L0, and reflection silhouettes are closed outward-CW solids
    // so hardware backface culling halves rasterizer load without visual loss.
    func mountainTree(_ level: Int, _ conifer: Bool) {
        let core = V(repeating: 1)
        let barkCol = conifer ? rgb(0x4a3425) : rgb(0x584737)
        let trunkSides = [3, 5, 6, 7][level]

        // Outward-CW cylinder segment (front-facing in Metal's default .clockwise winding).
        func cwRod(_ a: V, _ b: V, _ r0: Float, _ r1: Float, _ col: V, _ m: Float, _ count: Int) {
            let axis = normalize(b - a)
            let x = normalize(cross(axis, abs(axis.y) > 0.95 ? east : up))
            let z = cross(axis, x)
            let k = start
            for j in 0..<count {
                let f = Float(j) * tau / Float(count)
                let n = x * cos(f) + z * sin(f)
                add(a + n * r0, n, col, m)
                add(b + n * r1, n, col, m)
                let l = k + UInt32(j * 2), h = k + UInt32(((j + 1) % count) * 2)
                face(l, l + 1, h + 1, h)
            }
        }

        // Soft multi-ring ruffled foliage puff (closed outward-CW organic silhouette).
        func foliagePuff(_ o: V, _ span: V, _ sides: Int, _ rings: Int, _ phase: Float, _ gain: Float) {
            let ringStart = start
            for r in 0...rings {
                let u = Float(r) / Float(rings)
                let y = 2 * u - 1
                let w = pow(max(0, 1 - y * y), 0.46)
                for k in 0..<sides {
                    let angle = Float(k) * tau / Float(sides) + phase
                    let d = dir(angle)
                    let uneven = 1 + 0.15 * sin(angle * 3 + phase * 1.7 + u * 2.0) + 0.08 * cos(angle * 5 - u * 2.6)
                    let waveY = 0.11 * sin(angle * 4 + phase) * w
                    let p = o + span * (d * (w * uneven) + up * (y + waveY))
                    let n = normalize(d * (0.14 + w) + up * (y * 0.88 + 0.28))
                    let ao = max(0.42, min(1.0, 0.48 + 0.54 * u + 0.07 * sin(angle * 3 + phase)))
                    let shade = (0.58 + 0.48 * u) * (1 + 0.10 * sin(angle * 3 + phase)) * gain
                    add(p, n, core * shade, 97, angle, ao)
                    if r > 0 {
                        let cur = ringStart + UInt32(r * sides + k)
                        let nxt = ringStart + UInt32(r * sides + (k + 1) % sides)
                        let prev = cur - UInt32(sides)
                        let prevNxt = nxt - UInt32(sides)
                        if r > 1 { i += [prev, nxt, prevNxt] }
                        if r < rings { i += [nxt, prev, cur] }
                    }
                }
            }
        }

        // Flared trunk base + mossy contact-shadow root collar (outward-CW) so trunks visually
        // seat into both sunlit valley grass and steep volcanic slopes (L0 stays ultra-lean).
        func emitGroundedRoot(_ rTrunk: Float, _ rFlare: Float, _ rCollar: Float) {
            if level == 0 {
                cwRod(-up * 0.38, up * 0.14, rTrunk * 1.15, rTrunk, barkCol * 0.72, 98, trunkSides)
                return
            }
            // Root flare segment from -0.38 up to +0.14 with darkened soil-contact AO.
            let flareBase = start
            for k in 0..<trunkSides {
                let a = Float(k) * tau / Float(trunkSides)
                let d = dir(a)
                add(d * (rFlare * 1.15) - up * 0.38, d, barkCol * 0.52, 98, 0, 0.36)
                add(d * rFlare + up * 0.01, normalize(d + up * 0.22), barkCol * 0.66, 98, 0, 0.48)
                add(d * rTrunk + up * 0.14, d, barkCol * 0.92, 98, 0, 0.78)
                let cur = flareBase + UInt32(k * 3)
                let nxt = flareBase + UInt32(((k + 1) % trunkSides) * 3)
                face(cur, cur + 1, nxt + 1, nxt)
                face(cur + 1, cur + 2, nxt + 2, nxt + 1)
            }
            // Compact sloped mossy root-shadow skirt hugging the base (-0.36..+0.07).
            let cSides = max(5, trunkSides)
            let topC = start
            add(up * 0.065, up, core * 0.38, 97, 0.2, 0.38)
            let ringC = start
            for k in 0..<cSides {
                let a = Float(k) * tau / Float(cSides) + 0.31
                let d = dir(a)
                let wavy = 1 + 0.18 * sin(a * 3 + 0.7)
                add(d * (rCollar * wavy) - up * 0.04, normalize(d * 0.55 + up * 0.83), core * 0.44, 97, a, 0.42)
                add(d * (rCollar * 1.24 * wavy) - up * 0.36, d, core * 0.36, 97, a, 0.36)
            }
            for k in 0..<cSides {
                let cur = ringC + UInt32(k * 2)
                let nxt = ringC + UInt32(((k + 1) % cSides) * 2)
                i += [topC, nxt, cur]
                face(cur, nxt, nxt + 1, cur + 1)
            }
        }

        if conifer {
            if level == 0 {
                // Closed outward-CW 3-tier staggered sugi silhouette (28 tris total, backface-cullable).
                cwRod(-up * 0.38, up * 0.44, 0.076, 0.028, barkCol * 0.85, 98, 3)
                foliagePuff(up * 0.32, V(0.82, 0.21, 0.78), 4, 2, 0.25, 0.80)
                foliagePuff(up * 0.59, V(0.58, 0.21, 0.56), 4, 2, 1.04, 0.92)
                foliagePuff(up * 0.84, V(0.32, 0.19, 0.31), 3, 2, 1.82, 1.04)
                return
            }
            emitGroundedRoot(0.066, 0.125, 0.28)
            rod(up * 0.12, up * 0.92, 0.066, 0.012, barkCol, 98, trunkSides)

            // Soft, blunt-tipped feathery cedar bough pad with upward Japanese-sugi tip curl
            // and shadowed underside — reads as layered evergreen needles, not sharp spikes.
            func boughPad(_ root: V, _ angle: Float, _ reach: Float, _ halfW: Float, _ arch: Float, _ droop: Float, _ gain: Float) {
                let d = dir(angle)
                let side = cross(up, d)
                let mid = root + d * (reach * 0.54) + up * arch
                let tipBase = root + d * (reach * 0.90) + up * (droop - reach * 0.03)
                let tipUp = root + d * reach + up * (droop + reach * 0.06)
                let left = mid - side * halfW - up * (halfW * 0.14)
                let right = mid + side * halfW - up * (halfW * 0.14)
                let tipL = tipBase - side * (halfW * 0.46)
                let tipR = tipBase + side * (halfW * 0.46)
                let ridge = mid + up * (halfW * 0.30)

                let nL = normalize(up * 0.78 - side * 0.48 + d * 0.24)
                let nR = normalize(up * 0.78 + side * 0.48 + d * 0.24)
                let nT = normalize(up * 0.84 + d * 0.46)
                let nB = normalize(-up * 0.76 + d * 0.34)

                let k = start
                // 7-vertex blunt feathered needle fan (upper + underside, 8 tris/pad).
                add(root, normalize(up * 0.45 + d * 0.55), core * (0.50 * gain), 97, angle, 0.48) // 0
                add(ridge, normalize(up * 0.90 + d * 0.28), core * (1.04 * gain), 97, angle, 0.96) // 1
                add(left, nL, core * (0.82 * gain), 97, angle, 0.78) // 2
                add(right, nR, core * (0.84 * gain), 97, angle, 0.80) // 3
                add(tipL, nT, core * (1.02 * gain), 97, angle, 0.96) // 4
                add(tipR, nT, core * (1.02 * gain), 97, angle, 0.96) // 5
                add(tipUp, nT, core * (1.08 * gain), 97, angle, 1.00) // 6
                add(mid - up * (halfW * 0.20), nB, core * (0.44 * gain), 97, angle, 0.44) // 7
                i += [k, k + 2, k + 1,  k + 1, k + 2, k + 4,
                      k, k + 1, k + 3,  k + 1, k + 5, k + 3,
                      k + 1, k + 4, k + 6,  k + 1, k + 6, k + 5,
                      k, k + 7, k + 4,  k, k + 5, k + 7]
            }

            let tierCount = [3, 6, 8, 10][level]
            let frondsPerTier = [3, 4, 5, 6][level]
            for t in 0..<tierCount {
                let u = Float(t) / Float(max(1, tierCount - 1))
                let y = 0.14 + u * 0.78
                let r = (0.94 * pow(1 - u * 0.79, 0.76) + 0.14) * (1 + 0.11 * sin(Float(t) * 2.3))
                let phase = Float(t) * 2.39996
                let wobble = dir(phase * 1.3) * (0.030 * (1 - u * 0.6))
                let gain = 0.74 + 0.30 * u

                if level >= 2 && t < tierCount - 2 {
                    for b in 0..<2 {
                        let ba = phase + Float(b) * Float.pi + 0.45
                        let bRoot = up * (y - 0.02)
                        rod(bRoot, bRoot + dir(ba) * (r * 0.54) - up * 0.02, 0.020, 0.007, barkCol, 98, 4)
                    }
                }
                let n = t == tierCount - 1 ? max(3, frondsPerTier - 1) : frondsPerTier
                for f in 0..<n {
                    let a = phase + Float(f) * (tau / Float(n)) + 0.22 * sin(Float(f * 3 + t))
                    let reach = r * (0.80 + 0.24 * sin(a * 2.7 + Float(t) * 1.4))
                    let halfW = reach * 0.46 * (0.88 + 0.20 * cos(a * 3.1))
                    let arch = reach * (0.06 + 0.08 * u)
                    let droop = reach * (-0.14 + 0.28 * u * u)
                    let root = wobble + up * (y + 0.022 * sin(a * 2 + Float(t)))
                    boughPad(root, a, reach, halfW, arch, droop, gain * (0.88 + 0.18 * sin(a * 3 + Float(t))))
                }
            }
            let apexCount = 3
            for f in 0..<apexCount {
                let a = Float(f) * (tau / Float(apexCount)) + 0.6
                boughPad(up * 0.87, a, 0.20, 0.11, 0.07, 0.12, 1.05)
            }
            return
        }

        // Broadleaf satoyama crown (oak / beech / maple): grounded root flare, dark forked
        // limbs, and soft overlapping multi-ring bumpy foliage puffs (closed outward-CW solid).
        if level == 0 {
            cwRod(-up * 0.38, up * 0.46, 0.076, 0.032, barkCol * 0.85, 98, 3)
            foliagePuff(V(-0.08, 0.72, 0.05), V(0.68, 0.30, 0.65), 5, 2, 0.4, 1.00)
            foliagePuff(V(0.28, 0.56, -0.14), V(0.50, 0.25, 0.48), 5, 2, 2.2, 0.88)
            return
        }
        emitGroundedRoot(0.068, 0.138, 0.32)
        cwRod(up * 0.12, up * 0.46, 0.068, 0.032, barkCol, 98, trunkSides)
        let forkCount = [0, 3, 4, 5][level]
        for j in 0..<forkCount {
            let a = Float(j) * (tau / Float(forkCount)) + 0.38 + 0.16 * sin(Float(j) * 2.3)
            let d = dir(a)
            let end = up * (0.60 + 0.10 * sin(Float(j) * 2.1)) + d * (0.34 + 0.08 * cos(Float(j) * 1.7))
            cwRod(up * 0.36, end, 0.028, 0.011, barkCol, 98, max(4, trunkSides - 2))
        }

        // Layered primary crown puffs + smaller irregular outer sub-puffs break up the skyline
        // organically without any needle-like spikes.
        let mainSides = [5, 5, 6, 6][level]
        let mainRings = [2, 3, 3, 4][level]
        let mainCount = [3, 5, 8, 10][level]
        let subCount = [0, 4, 9, 14][level]

        foliagePuff(up * 0.78, V(0.56, 0.26, 0.54), mainSides, mainRings, 0.8, 1.04)
        for j in 0..<mainCount {
            let v = Float(j) / Float(mainCount)
            let a = 2.39996 * Float(j) + 0.35
            let d = dir(a)
            let ringR = 0.52 - 0.18 * v + 0.08 * sin(Float(j) * 2.5)
            let y = 0.48 + 0.30 * v + 0.05 * cos(Float(j) * 3.1)
            let center = d * ringR + up * y
            let r = (0.37 - 0.08 * v) * (0.90 + 0.18 * sin(Float(j) * 1.9))
            let gain = 0.78 + 0.26 * v
            foliagePuff(center, V(r, r * 0.62, r * 0.92), mainSides, mainRings, a, gain)
        }
        // Small rounded secondary bough tufts nestled around the outer crown margin.
        for j in 0..<subCount {
            let v = Float(j) / Float(max(1, subCount))
            let a = 2.39996 * Float(j) + 1.45
            let d = dir(a)
            let ringR = 0.64 - 0.26 * v + 0.10 * cos(Float(j) * 2.9)
            let y = 0.44 + 0.42 * v + 0.06 * sin(Float(j) * 3.7)
            let r = (0.24 - 0.05 * v) * (0.86 + 0.24 * sin(Float(j) * 2.3))
            foliagePuff(d * ringR + up * y, V(r, r * 0.64, r * 0.90), 5, 2, a + 0.6, 0.84 + 0.24 * v)
        }
    }

    // Ultra-lean 12-triangle closed outward-CW silhouette for the half-resolution rippled
    // planar water reflection pass (preserves species contour & per-tree colour at 1/4 cost).
    func mountainTreeReflection(_ conifer: Bool) {
        let core = V(repeating: 1)
        func puff(_ o: V, _ span: V, _ phase: Float, _ gain: Float) {
            let sides = 3, rings = 2
            let ringStart = start
            for r in 0...rings {
                let u = Float(r) / Float(rings)
                let y = 2 * u - 1
                let w = pow(max(0, 1 - y * y), 0.46)
                for k in 0..<sides {
                    let angle = Float(k) * tau / Float(sides) + phase
                    let d = dir(angle)
                    let uneven = 1 + 0.12 * sin(angle * 3 + phase)
                    let p = o + span * (d * (w * uneven) + up * y)
                    let n = normalize(d * (0.16 + w) + up * (y * 0.88 + 0.26))
                    let ao = max(0.42, min(1.0, 0.48 + 0.52 * u))
                    let shade = (0.58 + 0.46 * u) * gain
                    add(p, n, core * shade, 97, angle, ao)
                    if r > 0 {
                        let cur = ringStart + UInt32(r * sides + k)
                        let nxt = ringStart + UInt32(r * sides + (k + 1) % sides)
                        let prev = cur - UInt32(sides)
                        let prevNxt = nxt - UInt32(sides)
                        if r > 1 { i += [prev, nxt, prevNxt] }
                        if r < rings { i += [nxt, prev, cur] }
                    }
                }
            }
        }
        if conifer {
            puff(up * 0.34, V(0.78, 0.34, 0.74), 0.25, 0.78)
            puff(up * 0.73, V(0.46, 0.29, 0.44), 1.30, 1.00)
        } else {
            puff(V(-0.08, 0.68, 0.04), V(0.72, 0.34, 0.68), 0.40, 0.98)
            puff(V(0.24, 0.44, -0.10), V(0.50, 0.28, 0.48), 1.55, 0.82)
        }
    }

    func grove(_ x: Int, _ z: Int, _ close: Bool) {
        var rng = RNG(seed: UInt64((x + 6) * 2093 + (z + 6) * 7683 + 9182))
        let cellCenter = P(Float(x) * 250 + 125, Float(z) * 250 + 125)
        // Compensate surface-area foreshortening on steep volcano flank cells.
        let attempts = distance(cellCenter, Cone.vent) < 620 ? 1080 : 780
        for _ in 0..<attempts {
            let p = P(Float(x) * 250 + rng.r(4, 246), Float(z) * 250 + rng.r(4, 246))
            let q = Cone.point(p)
            let h = rng.r(6.0, 16.5)
            let tone = rng.r()
            let scaleTint = rng.r(0.76, 1.18)
            let treeline = 144 + 24 * sin(p.x * 0.019 + p.y * 0.011) + 12 * cos(p.y * 0.041 - p.x * 0.017)
            if q.y < 0.42 || q.y > treeline { continue }
            if abs(p.x) < 42 && abs(p.y) < 42 { continue }
            if Basin.beachFactor(p, height: q.y) > 0.24 { continue }
            let s = Basin.slope(p)
            if Basin.isClearedForForest(p, slope: s) { continue }
            if Basin.isNaturalGlade(p, height: q.y) { continue }
            // Keep open valley flat meadow clear around the central coastal plain.
            if q.y < 4.8 && abs(p.y - 32) < 126 && s < 0.14 && p.x > -175 && p.x < 185 { continue }
            // Thin only near the high rocky crater treeline, never on lower forested flanks.
            if q.y > 105 && s > 1.12 && rng.r() < 0.48 { continue }

            // Natural Japanese satoyama species mix: broadleaf richer on lower warm slopes,
            // evergreen sugi/hinoki denser on higher mountain slopes and cool gullies.
            let elevFactor = smooth(18, 92, q.y)
            let patch = 0.5 + 0.5 * sin(p.x * 0.014 - p.y * 0.012) * cos(p.x * 0.008 + p.y * 0.016)
            let coniferChance = min(0.92, max(0.32, 0.48 + 0.40 * elevFactor + 0.16 * (patch - 0.5)))
            let conifer = tone < coniferChance

            // Stunt height naturally near the volcanic treeline.
            let stunt = 1 - 0.42 * smooth(treeline - 34, treeline, q.y)
            let treeH = h * stunt
            // Seat root slightly deeper on steep volcano slopes so trunks stay anchored.
            let seatDrop = min(1.4, max(0, (s - 0.5) * 0.75))
            let root = V(p.x, Basin.floorMinY(p, height: q.y) - seatDrop, p.y)

            let color: V
            if conifer {
                let cHex = rng.r() < 0.45 ? 0x354d2b : (rng.r() < 0.6 ? 0x455c33 : 0x2c4226)
                color = rgb(cHex) * scaleTint
            } else {
                let bPick = rng.r()
                let bHex: Int
                if bPick < 0.05 { bHex = 0x8e6334 }
                else if bPick < 0.38 { bHex = 0x5f7b34 }
                else if bPick < 0.72 { bHex = 0x4d692f }
                else { bHex = 0x728538 }
                color = rgb(bHex) * scaleTint
            }

            if instanced {
                let zDir = dir(rng.r(0, tau))
                let xDir = cross(up, zDir)
                let girth = treeH * (conifer ? rng.r(0.28, 0.40) : rng.r(0.45, 0.63))
                fit(conifer ? .mountainCedar : .mountainBroadleaf, root,
                    xDir * girth, up * treeH, zDir * girth, color,
                    size: treeH, bounds: treeH * 1.15, phase: rng.r(0, tau))
            } else {
                var local = RNG(seed: rng.seed)
                if !conifer { maple(root, treeH * 0.149, color, &local) }
                else { cedar(root, treeH, &local, true) }
            }
        }
    }
}
