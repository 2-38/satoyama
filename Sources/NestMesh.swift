import Foundation
import simd

/// What a parent sparrow is holding in its bill during nesting.
enum SparrowCarryKind {
    case none
    case straw   // bundle of dried grass/straw scraps for nest building
    case larva   // green insect larva (caterpillar) for chick feeding
}

extension SparrowNesting {
    /// Unobstructed under-eave 3/4 camera framing when watching a sparrow at or inside an eave nest.
    static func eaveCamera(_ w: World, _ a: Critter, _ center: V,
                           after previous: Camera?, elapsed: Float, reduced: Bool) -> Camera? {
        guard let nid = a.nestID, let role = a.nestRole,
              [SparrowNestRole.nestling.rawValue,
               SparrowNestRole.weaveNest.rawValue,
               SparrowNestRole.incubate.rawValue,
               SparrowNestRole.feedChick.rawValue,
               SparrowNestRole.guardPerch.rawValue].contains(role),
              let nest = w.ecology.nesting?.nest(for: nid),
              let site = SparrowEaveSite.locate(in: w, lot: nest.lot) else { return nil }

        let mid = (site.nestWorld + site.perchWorld) * 0.5 + up * 0.048
        let targetCenter = role == SparrowNestRole.guardPerch.rawValue
            ? (center * 0.6 + mid * 0.4)
            : (mid * 0.72 + center * 0.28)
        let sideSign: Float = site.isCottage ? 0.56 : -0.52
        let desiredYaw = site.outwardYaw + sideSign
        let desiredPitch: Float = -0.06
        let desiredRadius: Float = role == SparrowNestRole.feedChick.rawValue ? 0.36
            : role == SparrowNestRole.nestling.rawValue ? 0.33
            : 0.41
        var next = Camera(center: targetCenter, yaw: desiredYaw, pitch: desiredPitch, radius: desiredRadius)
        if let prior = previous, distance(prior.center, targetCenter) < 1.8 && prior.radius < 1.2 {
            let seconds = min(0.06, max(0, elapsed))
            let ease = 1 - exp(-seconds * 5.0)
            let limit = seconds * (reduced ? 0.18 : 0.95)
            let dYaw = atan2(sin(desiredYaw - prior.yaw), cos(desiredYaw - prior.yaw))
            next.yaw = prior.yaw + max(-limit, min(limit, dYaw * ease))
            next.pitch = prior.pitch + (desiredPitch - prior.pitch) * ease
            next.radius = prior.radius + (desiredRadius - prior.radius) * ease
            next.center = prior.center + (targetCenter - prior.center) * ease
        }
        return next
    }
}

extension Mesh {
    /// Renders all active (and recently fledged) eave sparrow nests in world space.
    /// Immediately omits any nest whose supporting house was demolished, damaged or rebuilt.
    func sparrowNests(_ w: World, _ eye: V, _ t: Float) {
        guard let nests = w.ecology.nesting?.nests, !nests.isEmpty else { return }
        let wind = Float(w.atmosphere?.wind ?? 0.5)
        for nest in nests {
            guard let site = SparrowEaveSite.locate(in: w, lot: nest.lot) else { continue }
            let dist = distance(eye, site.nestWorld)
            let lod = dist < 2.6 ? 2 : dist < 9.5 ? 1 : 0
            pose(site.nestWorld, site.outwardYaw)
            buildSparrowNest(
                progress: nest.progress,
                eggs: nest.stage == .incubating ? nest.eggs : 0,
                weathered: nest.stage == .fledged,
                roofClearance: site.roofClearance,
                seed: UInt64(nest.id) &* 0x9e3779b9 ^ UInt64(nest.lot + 17),
                wind: wind,
                lod: lod
            )
        }
        pose()
    }

    /// Woven Passer montanus eave nest resting flush at local y == 0 (beam top),
    /// with forward (+z) rounded side entrance facing the parent perch ledge.
    func buildSparrowNest(
        progress: Float,
        eggs: Int,
        weathered: Bool,
        roofClearance: Float,
        seed: UInt64,
        wind: Float,
        lod: Int
    ) {
        let p = sat(progress)
        guard p > 0.01 else { return }
        var rng = RNG(seed: seed ^ 0x4E455354)
        let pBase = smooth(0.0, 0.28, p)
        let pCup = smooth(0.16, 0.62, p)
        let pDome = smooth(0.46, 0.92, p)
        let pLine = smooth(0.72, 1.0, p)

        let wear: Float = weathered ? 0.84 : 1.0
        let strawLight = rgb(0xd7be86) * wear
        let strawGold = rgb(0xc29e5e) * wear
        let strawTan = rgb(0x9a7848) * wear
        let strawDark = rgb(0x6d5232) * wear
        let strawOlive = rgb(0x8e8650) * wear
        let twigCol = rgb(0x5b422b) * wear

        func pickStraw(_ r: inout RNG) -> V {
            let u = r.r()
            let base = u < 0.25 ? strawLight : u < 0.56 ? strawGold : u < 0.80 ? strawTan : u < 0.92 ? strawDark : strawOlive
            return base * r.r(0.88, 1.12)
        }

        // 1. Structural woven body shell (opaque core with recessed cup & forward entrance).
        // Ensures zero light leaks at all LODs and clean distant silhouette.
        let baseH: Float = 0.018 + 0.014 * pBase
        let cupTop: Float = 0.030 + 0.044 * pCup
        let domeMax: Float = min(roofClearance - 0.012, 0.128)
        let domeH: Float = cupTop + max(0.01, domeMax - cupTop) * pDome
        let rx: Float = 0.056 + 0.016 * pCup
        let rz: Float = 0.058 + 0.016 * pCup

        let segU = lod == 2 ? 22 : lod == 1 ? 14 : 9
        let segV = lod == 2 ? 12 : lod == 1 ? 7 : 5

        // Build outer woven bowl + back/top dome leaving a rounded forward (+z) entrance opening.
        let stride = UInt32(segU + 1)
        let shellStart = start
        for iv in 0...segV {
            let vFrac = Float(iv) / Float(segV) // 0 = bottom on beam, 1 = dome apex
            let yRaw = vFrac * domeH
            for iu in 0...segU {
                let uFrac = Float(iu) / Float(segU)
                let a = uFrac * tau // 0 = +z (front entrance), pi = -z (back wall)
                let ca = cos(a), sa = sin(a)
                // Carve forward side-entrance above the front lip (ca > 0.35 and vFrac > 0.34).
                let frontMask = smooth(0.28, 0.82, ca) * smooth(0.32, 0.62, vFrac)
                let radiusScale: Float
                if vFrac < 0.18 {
                    // Flat contact base seated flush on the timber beam.
                    radiusScale = 0.72 + 0.28 * smooth(0, 0.18, vFrac)
                } else {
                    // Rounded globular swell, tapering into the dome crown.
                    let domeCurve = sin(smooth(0.14, 1.0, vFrac) * Float.pi * 0.88)
                    radiusScale = 0.20 + 0.82 * max(0, domeCurve)
                }
                let jitter = 1 + 0.065 * sin(a * 5 + vFrac * 9 + Float(seed % 17)) * (1 - smooth(0.85, 1.0, vFrac))
                let x = sa * rx * radiusScale * jitter
                var z = ca * rz * radiusScale * jitter
                var y = max(0, yRaw)
                // Tuck front entrance rim smoothly downward into the cup lip.
                if frontMask > 0.001 && pDome > 0.05 {
                    let lipY = 0.036 + 0.012 * pCup
                    y = y + (lipY - y) * frontMask * 0.86
                    z -= frontMask * 0.014
                }
                // Flatten bottom ring strictly to y = 0 so it sits flush on beam top.
                if iv == 0 { y = 0 }
                let norm = normalize(V(sa * 0.9, (vFrac - 0.32) * 1.15, ca * 0.9))
                let ao: Float = 0.56 + 0.38 * smooth(0.05, 0.75, vFrac) * (1 - 0.35 * frontMask)
                let col = strawTan * (0.78 + 0.24 * sin(a * 3 + vFrac * 6) * 0.5 + 0.12)
                add(V(x, y, z), norm, col, 0, 0, ao)
                if iv > 0 && iu > 0 {
                    let cur = shellStart + UInt32(iv) * stride + UInt32(iu)
                    face(cur - stride - 1, cur - stride, cur, cur - 1)
                }
            }
        }

        // Recessed inner cup bowl (dark warm interior with soft feather-lined floor).
        if pCup > 0.05 {
            let cupColor = pLine > 0.1
                ? strawDark * (1 - 0.45 * pLine) + rgb(0xcabaa2) * (0.45 * pLine)
                : strawDark * 0.88
            let cupSeg = lod == 2 ? 18 : lod == 1 ? 10 : 6
            let cupRings = lod == 2 ? 6 : 3
            let cupStride = UInt32(cupSeg + 1)
            let cupStart = start
            let cRx: Float = 0.039 * (0.75 + 0.25 * pCup)
            let cRz: Float = 0.041 * (0.75 + 0.25 * pCup)
            for ir in 0...cupRings {
                let f = Float(ir) / Float(cupRings) // 0 = cup floor center, 1 = cup rim
                let y = 0.019 + f * f * (0.025 + 0.012 * pCup)
                for iu in 0...cupSeg {
                    let a = Float(iu) * tau / Float(cupSeg)
                    let x = sin(a) * cRx * f
                    let z = cos(a) * cRz * f + 0.008
                    let n = normalize(V(-sin(a) * f * 0.7, 1.0, -cos(a) * f * 0.7))
                    let ao: Float = 0.38 + 0.44 * f
                    add(V(x, y, z), n, cupColor * (0.85 + 0.18 * f), 0, 0, ao)
                    if ir > 0 && iu > 0 {
                        let k = cupStart + UInt32(ir) * cupStride + UInt32(iu)
                        face(k - cupStride - 1, k - 1, k, k - cupStride)
                    }
                }
            }
        }

        // 2. Overlapping woven straw & twig strands (the defining 4K visual texture!).
        let strandBudget = lod == 2 ? 156 : lod == 1 ? 38 : 10
        let activeStrands = max(4, Int(Float(strandBudget) * (0.20 + 0.80 * p)))
        let radialSides = lod == 2 ? 5 : 3
        for idx in 0..<activeStrands {
            let layerFrac = Float(idx) / Float(max(1, strandBudget - 1))
            // Layer 0..0.28: foundation twigs & coarse stems on the beam.
            // Layer 0.28..0.68: woven cup rim & side walls.
            // Layer 0.68..1.0: arched back/side dome roof & tucked overhang straws.
            let yMid: Float
            let radius: Float
            let arcSpan: Float
            let thickness: Float
            let col: V
            if layerFrac < 0.26 {
                yMid = rng.r(0.004, max(0.008, baseH + 0.010))
                radius = rng.r(0.044, rx * 1.06)
                arcSpan = rng.r(0.75, 1.65)
                thickness = rng.r(0.0014, 0.0024)
                col = rng.r() < 0.35 ? twigCol * rng.r(0.85, 1.15) : pickStraw(&rng)
            } else if layerFrac < 0.68 {
                let u = (layerFrac - 0.26) / 0.42
                yMid = 0.016 + u * max(0.016, cupTop - 0.014) + rng.r(-0.005, 0.005)
                radius = (0.046 + 0.022 * sin(u * 2.4)) * rng.r(0.92, 1.09)
                arcSpan = rng.r(0.85, 1.95)
                thickness = rng.r(0.0011, 0.0020)
                col = pickStraw(&rng)
            } else {
                guard pDome > 0.08 else { continue }
                let u = (layerFrac - 0.68) / 0.32
                yMid = cupTop - 0.006 + u * max(0.01, domeH - cupTop + 0.006)
                radius = rx * (1.02 - 0.56 * u * u) * rng.r(0.92, 1.08)
                arcSpan = rng.r(0.9, 2.1)
                thickness = rng.r(0.0010, 0.0018)
                col = pickStraw(&rng)
            }
            var a0 = rng.r(0, tau)
            // Keep the front entrance clear on upper layers so chicks/eggs remain unobstructed!
            if yMid > 0.046 {
                // Bias angle toward sides and back (0.55 ... tau - 0.55).
                a0 = rng.r(0.65, tau - 0.65 - arcSpan * 0.4)
            }
            let pitchSlope = rng.r(-0.016, 0.018)
            let steps = lod == 2 ? 4 : 2
            var pts = [V]()
            pts.reserveCapacity(steps + 1)
            for s in 0...steps {
                let f = Float(s) / Float(steps)
                let ang = a0 + (f - 0.5) * arcSpan
                let rLocal = radius * (1 + 0.06 * sin(f * Float.pi))
                let yLocal = max(0.002, min(roofClearance - 0.006, yMid + (f - 0.5) * pitchSlope + 0.004 * sin(f * Float.pi)))
                let px = sin(ang) * rLocal
                let pz = cos(ang) * rLocal * (rz / max(0.01, rx))
                // Gently arch dome strands over the back ceiling.
                let domeLift: Float = (layerFrac >= 0.68 && cos(ang) < 0.15) ? 0.010 * sin(f * Float.pi) : 0
                pts.append(V(px, yLocal + domeLift, pz))
            }
            strawTube(pts, radius: thickness, color: col, sides: radialSides, tipWind: 0)
        }

        // 3. Loose protruding exterior wisps & dried grass ends (subtle wind sway on tips only).
        let wispCount = lod == 2 ? 32 : lod == 1 ? 8 : 0
        let activeWisps = Int(Float(wispCount) * (0.25 + 0.75 * p))
        for _ in 0..<activeWisps {
            let ang = rng.r(0.35, tau - 0.35)
            let y0 = rng.r(0.014, max(0.022, domeH * 0.92))
            let r0 = rx * rng.r(0.74, 0.96)
            let root = V(sin(ang) * r0, y0, cos(ang) * r0)
            let outDir = normalize(V(sin(ang) + rng.r(-0.4, 0.4), rng.r(-0.28, 0.52), cos(ang) + rng.r(-0.3, 0.3)))
            let len = rng.r(0.020, 0.052)
            let mid = root + outDir * (len * 0.52) + up * rng.r(-0.005, 0.007)
            var tip = root + outDir * len + up * rng.r(-0.012, 0.006)
            tip.y = max(0.003, min(roofClearance - 0.004, tip.y))
            let wFlex = (0.006 + 0.010 * sat(wind)) * (y0 / max(0.03, domeH))
            strawTube([root, mid, tip], radius: rng.r(0.00075, 0.00125), color: pickStraw(&rng), sides: lod == 2 ? 4 : 3, tipWind: wFlex)
        }

        // 4. Soft downy lining feathers inside the cup (Passer montanus nests are thickly feather-lined).
        if lod == 2 && pLine > 0.05 {
            let featherCount = max(4, Int(24 * pLine))
            for k in 0..<featherCount {
                let a = Float(k) * tau / Float(featherCount) + rng.r(-0.14, 0.14)
                let rIn = rng.r(0.024, 0.039)
                let root = V(sin(a) * rIn, 0.020 + rng.r(0, 0.010), cos(a) * rIn + 0.006)
                let tangent = normalize(V(cos(a), rng.r(0.18, 0.55), -sin(a)))
                let end = root + tangent * rng.r(0.014, 0.024)
                let normal = normalize(V(-sin(a), 0.75, -cos(a)))
                let side = normalize(cross(tangent, normal)) * rng.r(0.0032, 0.0050)
                let tone = k % 3 == 0 ? rgb(0xebe1ce) : k % 3 == 1 ? rgb(0xd7c6ab) : rgb(0xbdb4a6)
                vane(root, end, side, normal, normal * 0.0016, tone * wear, rgb(0xf4eee0) * wear, 0.25, false)
            }
        }

        // 5. Speckled Passer montanus eggs inside the nest cup during incubation.
        if eggs > 0 {
            let eggCount = min(4, eggs)
            let offsets: [V] = [
                V(-0.011, 0.0275, 0.012),
                V(0.011, 0.0275, 0.010),
                V(0.000, 0.0272, -0.006),
                V(-0.009, 0.0272, -0.005)
            ]
            for e in 0..<eggCount {
                drawSparrowEgg(at: offsets[e], yaw: Float(e) * 1.37 + 0.4, lod: lod)
            }
        }
    }

    private func strawTube(_ pts: [V], radius: Float, color: V, sides: Int, tipWind: Float) {
        guard pts.count >= 2 else { return }
        let stride = UInt32(sides)
        for idx in pts.indices {
            let f = Float(idx) / Float(pts.count - 1)
            let p = pts[idx]
            let tan = normalize(pts[min(pts.count - 1, idx + 1)] - pts[max(0, idx - 1)])
            let ref = abs(tan.y) > 0.92 ? east : up
            let sx = normalize(cross(ref, tan))
            let sy = cross(tan, sx)
            let r = radius * (1 - 0.35 * f)
            let w = tipWind * f * f
            let rowStart = start
            for j in 0..<sides {
                let a = Float(j) * tau / Float(sides)
                let n = sx * cos(a) + sy * sin(a)
                // Slight natural oval cross-section like crushed grass stems.
                let q = p + sx * (cos(a) * r * 1.25) + sy * (sin(a) * r * 0.78)
                add(q, n, color * (0.90 + 0.14 * sin(a)), 0, w, 0.86)
                if idx > 0 {
                    let next = rowStart + UInt32((j + 1) % sides)
                    let cur = rowStart + UInt32(j)
                    face(cur - stride, next - stride, next, cur)
                }
            }
        }
    }

    /// Passer montanus egg (~19.4 mm x 14.0 mm): ovoidal shell, pale grey-cream ground
    /// with warm sepia-brown speckling concentrated near the blunt pole.
    private func drawSparrowEgg(at center: V, yaw: Float, lod: Int) {
        let rings = lod == 2 ? 12 : lod == 1 ? 6 : 4
        let sides = lod == 2 ? 14 : lod == 1 ? 8 : 6
        let rx: Float = 0.0070, ry: Float = 0.0068, rz: Float = 0.0097
        let fDir = V(sin(yaw), 0.14, cos(yaw))
        let zAxis = normalize(fDir)
        let xAxis = normalize(cross(up, zAxis))
        let yAxis = cross(zAxis, xAxis)
        let ground = rgb(0xdad5c9)
        let speckle = rgb(0x6e533d)
        let stride = UInt32(sides + 1)
        let first = start
        for ir in 0...rings {
            let v = Float(ir) / Float(rings)
            let phi = v * Float.pi
            let z = -cos(phi) // -1 blunt pole, +1 pointed pole
            // Authentic avian egg asymmetry: fuller at blunt end, slightly tapered toward pointed end.
            let taper = 1 - 0.14 * z
            let ringR = sin(phi) * taper
            for iu in 0...sides {
                let u = Float(iu) / Float(sides)
                let theta = u * tau
                let lx = cos(theta) * ringR * rx
                let ly = sin(theta) * ringR * ry
                let lz = z * rz
                let p = center + xAxis * lx + yAxis * ly + zAxis * lz
                let n = normalize(xAxis * (cos(theta) * ringR) + yAxis * (sin(theta) * ringR) + zAxis * z)
                let pat = sin(theta * 7 + z * 19) * cos(theta * 11 - z * 13) + 0.5 * sin(theta * 17 + z * 23)
                let bluntBand = smooth(0.45, -0.65, z)
                let dotMask = smooth(0.32, 0.78, pat + bluntBand * 0.48)
                let col = ground + (speckle - ground) * (dotMask * (0.45 + 0.35 * bluntBand))
                add(p, n, col, 0, 0, 0.78)
                if ir > 0 && iu > 0 {
                    let cur = first + UInt32(ir) * stride + UInt32(iu)
                    face(cur - stride - 1, cur - stride, cur, cur - 1)
                }
            }
        }
    }

    // MARK: - Altricial Nestling Mesh (Hatchling -> Pin-Feathers -> Pre-Fledging)

    /// Renders a Passer montanus nestling (nestlingAge 0.0...0.72) sitting inside the nest cup,
    /// with pink skin -> emerging brown feather tracts, sparse natal down, and animated
    /// wide-open yellow-flanged gape (黄色い口角) for 4K bill-to-bill feeding inspection.
    /// Compensates for Mesh.sparrowPose's adult-maturity `size` scale so the rendered world-space
    /// nestling matches true Passer montanus nestling millimetres and meets the parent's larva cleanly.
    func sparrowNestling(
        _ t: Float,
        age: Float,
        gape: Float,
        phase: Float,
        near: Bool,
        size: Float = 1
    ) {
        let bird = FieldBird.sparrow
        let a = sat(age)
        let feather = smooth(0.20, 0.68, a)
        let g = sat(gape)
        // Map real-world metres above the nest cup floor into pre-sparrowPose local coordinates:
        // world = cupFloor + rotate(wLocal) after sparrowPose multiplies by `size`.
        let invScale: Float = 1.0 / max(0.32, size)
        func toLocal(_ wLocal: V) -> V { wLocal * invScale - up * bird.height }
        func rad(_ metres: Float) -> Float { metres * invScale }

        // True world-space growth across days 0..10 (hatchling ~26 mm -> feathered nestling ~52 mm).
        let scaleBody: Float = 0.62 + 0.48 * smooth(0.0, 0.70, a)

        let skin = rgb(0xd99982)
        let skinDark = rgb(0xb87764)
        let downCol = rgb(0xd8ccb8)
        let pinBrown = rgb(0x7c5a40)
        let breastBuff = rgb(0xd6cab6)
        let yellowFlange = rgb(0xf4ce36) // unmistakable bright yellow gape flange (黄色い口角)!
        let throatRed = rgb(0xc94a43)
        let billHorn = rgb(0x8a7459) + (rgb(0x4a3d34) - rgb(0x8a7459)) * feather

        let bodyCol = skin + (breastBuff - skin) * (feather * 0.85)
        let backCol = skinDark + (pinBrown - skinDark) * feather
        let segs = near ? 18 : 8

        // Subtle breathing + hungry begging stretch upward/forward toward the feeding parent.
        let wobble = sin(t * 14.5 + phase) * 0.0014 * g
        let breathe = sin(t * 4.8 + phase) * 0.0007
        let rx = 0.0135 * scaleBody
        let ry = 0.0118 * scaleBody
        let rz = 0.0175 * scaleBody
        let bodyCenter = V(0, ry + 0.001 + breathe, -0.002)

        // Plump altricial belly & emerging dorsal feather mantle.
        let bodyStart = start
        let bRings = near ? 12 : 6
        let bStride = UInt32(segs + 1)
        for ir in 0...bRings {
            let vf = Float(ir) / Float(bRings)
            let phi = vf * Float.pi
            let sy = -cos(phi)
            let rr = sin(phi)
            for iu in 0...segs {
                let th = Float(iu) * tau / Float(segs)
                let lx = sin(th) * rr * rx
                let ly = sy * ry
                let lz = cos(th) * rr * rz
                let p = bodyCenter + V(lx, ly, lz)
                let n = normalize(V(sin(th) * rr / rx, sy / ry, cos(th) * rr / rz))
                let dorsal = smooth(-0.1, 0.55, sy)
                let col = bodyCol + (backCol - bodyCol) * (dorsal * (0.35 + 0.65 * feather))
                add(toLocal(p), n, col, feather > 0.4 ? 35 : 0, 0, 0.85)
                if ir > 0 && iu > 0 {
                    let k = bodyStart + UInt32(ir) * bStride + UInt32(iu)
                    face(k - bStride - 1, k - bStride, k, k - 1)
                }
            }
        }

        // Stubby wing buds -> emerging pin-feather wing pads.
        for s: Float in [-1, 1] {
            let wingRoot = bodyCenter + V(s * rx * 0.88, ry * 0.18, 0.002)
            let wingTip = bodyCenter + V(s * (rx * 0.96 + 0.0016 * g), -ry * 0.10, -rz * (0.72 + 0.25 * feather))
            let wingCol = skinDark + (rgb(0x5d4433) - skinDark) * feather
            rod(toLocal(wingRoot), toLocal(wingTip), rad(0.0038 * scaleBody), rad(0.0025 * scaleBody), wingCol, 15, near ? 10 : 6)
            if near && feather > 0.25 {
                for k in 0..<4 {
                    let f = Float(k) / 3
                    let r0 = wingRoot + (wingTip - wingRoot) * (0.2 + 0.6 * f) + V(s * 0.0018, 0.0015, 0)
                    let r1 = r0 + V(s * 0.0008, -0.0016, -0.0075 * feather)
                    vane(toLocal(r0), toLocal(r1), up * rad(0.0018 * feather), V(s, 0.3, 0), V(s * rad(0.0006), 0, 0), rgb(0x634836), rgb(0xdcc6a0), 0.72, false)
                }
            }
        }

        // Stretched altricial neck & large rounded head reaching toward the parent's bill (~52 mm above beamTop at g=1).
        let neckBase = bodyCenter + V(0, ry * 0.55, rz * 0.42)
        let headPos = bodyCenter + V(wobble, ry + 0.0075 * scaleBody + 0.0075 * g, rz * 0.42 + 0.0070 * g)
        rod(toLocal(neckBase), toLocal(headPos - V(0, 0.004, 0.0015)), rad(0.0056 * scaleBody), rad(0.0050 * scaleBody), bodyCol, 0, near ? 10 : 6)

        let headR = V(0.0098, 0.0090, 0.0106) * scaleBody
        let headPitch: Float = -0.32 * g // tilt head gently upward so open gape meets parent larva cleanly!
        let headRot = simd_float3x3(simd_quatf(angle: headPitch, axis: east))
        func hPt(_ local: V) -> V { toLocal(headPos + headRot * local) }

        let headStart = start
        let hRings = near ? 10 : 6
        let hStride = UInt32(segs + 1)
        for ir in 0...hRings {
            let vf = Float(ir) / Float(hRings)
            let phi = vf * Float.pi
            let sy = -cos(phi)
            let rr = sin(phi)
            for iu in 0...segs {
                let th = Float(iu) * tau / Float(segs)
                let local = V(sin(th) * rr * headR.x, sy * headR.y, cos(th) * rr * headR.z)
                let nLocal = normalize(V(sin(th) * rr / headR.x, sy / headR.y, cos(th) * rr / headR.z))
                let crown = smooth(0.15, 0.72, sy)
                let col = bodyCol + (rgb(0x88644a) - bodyCol) * (crown * feather)
                add(hPt(local), headRot * nLocal, col, feather > 0.4 ? 35 : 0, 0, 0.90)
                if ir > 0 && iu > 0 {
                    let k = headStart + UInt32(ir) * hStride + UInt32(iu)
                    face(k - hStride - 1, k - hStride, k, k - 1)
                }
            }
        }

        // Sparse wispy pale natal down tufts on crown & back (most visible on young hatchlings).
        if near && a < 0.55 {
            let downAmt = 1 - smooth(0.28, 0.55, a)
            for k in 0..<9 {
                let ang = Float(k) * 0.72 - 2.8
                let rootW = headPos + headRot * V(sin(ang) * headR.x * 0.55, headR.y * 0.85, cos(ang) * headR.z * 0.45)
                let tipW = rootW + V(sin(ang) * 0.0024, 0.0044 * downAmt, cos(ang) * 0.0016)
                rod(toLocal(rootW), toLocal(tipW), rad(0.00045), rad(0.00014), downCol, 0, 4)
            }
        }

        // Eyes: closed dark swollen lids for days 0-4, open shiny black beads from day 4+.
        for s: Float in [-1, 1] {
            let eyePos = hPt(V(s * headR.x * 0.84, headR.y * 0.16, headR.z * 0.42))
            let eyeOut = headRot * normalize(V(s, 0.14, 0.38))
            if a < 0.28 {
                oval(eyePos, V(0.0020, 0.0017, 0.0023) * (scaleBody * invScale), rgb(0x5c4749), 0, near ? 10 : 6)
            } else if near {
                birdEye(eyePos, eyeOut, headRot * up, rad(0.0017 * scaleBody), rgb(0x4b3526), rgb(0x52392c))
            } else {
                oval(eyePos, V(repeating: rad(0.0018 * scaleBody)), rgb(0x141313), 22, 6)
            }
        }

        // Articulated Nestling Bill + Vivid Yellow Fleshy Gape Flanges (黄色い口角) + Pink-Red Palate!
        let billRoot = V(0, -headR.y * 0.06, headR.z * 0.78)
        let billLen: Float = (0.0072 + 0.0024 * a) * scaleBody
        let billW: Float = 0.0036 * scaleBody
        let upperRot = simd_float3x3(simd_quatf(angle: -0.44 * g, axis: east))
        let lowerRot = simd_float3x3(simd_quatf(angle: 0.54 * g, axis: east))
        let bSeg = near ? 12 : 6

        for (jawSign, jawRot) in [(Float(1), upperRot), (Float(-1), lowerRot)] {
            let tipLocal = billRoot + jawRot * V(0, jawSign * 0.0004, billLen)
            let midLocal = billRoot + jawRot * V(0, jawSign * 0.0011, billLen * 0.45)
            let rStart = rad(billW * (jawSign > 0 ? 0.85 : 0.78))
            rod(hPt(billRoot + jawRot * V(0, jawSign * 0.0008, 0)), hPt(midLocal), rStart, rStart * 0.62, billHorn, 0, bSeg)
            rod(hPt(midLocal), hPt(tipLocal), rStart * 0.62, rad(0.0004), billHorn, 0, bSeg)
            if g > 0.08 {
                let innerA = billRoot + jawRot * V(0, jawSign * 0.00025, 0.0010)
                let innerB = billRoot + jawRot * V(0, jawSign * 0.00025, billLen * 0.78)
                rod(hPt(innerA), hPt(innerB), rStart * 0.68, rStart * 0.25, throatRed, 0, max(6, bSeg - 2))
            }
        }
        // Bright yellow swollen gape flanges along both mouth corners (unmistakable in 4K close-up!).
        for s: Float in [-1, 1] {
            let corner = billRoot + V(s * billW * 0.98, 0, -0.0006)
            let upperLip = billRoot + upperRot * V(s * billW * 0.76, 0.0007, billLen * 0.56)
            let lowerLip = billRoot + lowerRot * V(s * billW * 0.74, -0.0007, billLen * 0.56)
            let flangeR = rad((0.00145 + 0.00040 * g) * scaleBody)
            oval(hPt(corner), V(flangeR * 1.15, flangeR * 1.15, flangeR * 1.35), yellowFlange, 0, near ? 10 : 6)
            rod(hPt(corner), hPt(upperLip), flangeR * 0.92, flangeR * 0.42, yellowFlange, 0, near ? 8 : 5)
            rod(hPt(corner), hPt(lowerLip), flangeR * 0.92, flangeR * 0.42, yellowFlange, 0, near ? 8 : 5)
        }
        if g > 0.12 {
            oval(hPt(billRoot + V(0, 0, 0.0010)), V(rad(billW * 0.78), rad(billW * 0.68 * g), rad(0.0026)), throatRed, 0, near ? 10 : 6)
        }
    }

    // MARK: - Parent Bill Carry (Straw Bundle vs Green Insect Larva)

    /// Renders either golden dried straw scraps (nest building) or a segmented pale-green
    /// insect larva / caterpillar (chick feeding) directly in the sparrow's articulated head frame.
    func sparrowBillCarry(
        kind: SparrowCarryKind,
        pinch: V,
        tip: (V) -> V,
        neck: simd_float3x3,
        t: Float,
        phase: Float,
        near: Bool
    ) {
        switch kind {
        case .none:
            return
        case .straw:
            // 5 distinct curved golden dry straw/grass blades pinched crosswise in the beak (6-11 cm span).
            let count = near ? 5 : 3
            let colors = [rgb(0xdcc284), rgb(0xc49e58), rgb(0xe4d19c), rgb(0xb08a4c), rgb(0xcfb16f)]
            let lengths: [Float] = [0.052, 0.044, 0.058, 0.039, 0.048]
            let tilts: [Float] = [0.16, -0.22, 0.04, 0.34, -0.11]
            let zSweep: [Float] = [-0.014, -0.022, -0.009, -0.018, -0.026]
            let sides = near ? 5 : 3
            for k in 0..<count {
                let col = colors[k % colors.count]
                let halfL = lengths[k % lengths.count]
                let tilt = tilts[k % tilts.count]
                let back = zSweep[k % zSweep.count]
                let sway = sin(t * 7.5 + phase + Float(k) * 1.4) * 0.0035
                let r: Float = near ? (0.00085 + Float(k % 2) * 0.00028) : 0.00125
                let pL2 = tip(pinch + V(-halfL, -halfL * tilt - 0.006 + sway, back * 1.25))
                let pL1 = tip(pinch + V(-halfL * 0.48, -halfL * tilt * 0.4 + sway * 0.3, back * 0.45))
                let pC  = tip(pinch + V(0, Float(k - 2) * 0.00045, Float(k % 3 - 1) * 0.0005))
                let pR1 = tip(pinch + V(halfL * 0.48, halfL * tilt * 0.4 - sway * 0.3, back * 0.45))
                let pR2 = tip(pinch + V(halfL, halfL * tilt - 0.007 - sway, back * 1.25))
                let pts = [pL2, pL1, pC, pR1, pR2]
                for s in 0..<(pts.count - 1) {
                    let r0 = r * (s == 0 ? 0.65 : 1.0)
                    let r1 = r * (s == pts.count - 2 ? 0.65 : 1.0)
                    rod(pts[s], pts[s + 1], r0, r1, col, 0, sides)
                }
            }
        case .larva:
            // Segmented fresh leaf-green moth larva / caterpillar (~22 mm long, ~3.4 mm diameter),
            // held crosswise in the parent's bill — unmistakably distinct from golden straw!
            let segCount = near ? 9 : 5
            let totalLen: Float = 0.022
            let wriggle = sin(t * 15.0 + phase) * 0.0016
            let greenBody = rgb(0x7cb342)
            let greenStripe = rgb(0xb4d968)
            let headCap = rgb(0x6b4728)
            for s in 0..<segCount {
                let u = Float(s) / Float(segCount - 1) - 0.5 // -0.5 ... +0.5
                let archY = -0.0038 * (4 * u * u) + wriggle * u * 2
                let archZ = 0.0022 * (1 - 4 * u * u)
                let center = tip(pinch + V(u * totalLen, archY, archZ))
                let taper = 0.68 + 0.32 * sin(Float(s + 1) / Float(segCount + 1) * Float.pi)
                let rad: Float = 0.00185 * taper
                let col: V
                if s == 0 {
                    col = headCap // darker amber-brown larval head capsule
                } else {
                    col = (s % 2 == 0) ? greenBody : (greenBody * 0.65 + greenStripe * 0.35)
                }
                oval(center, V(rad * 1.28, rad * 0.96, rad * 0.98), col, 0, near ? 10 : 6)
            }
        }
    }
}
