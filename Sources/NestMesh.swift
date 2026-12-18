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

        let mid = (site.nestWorld + site.perchWorld) * 0.5 + up * 0.056
        let targetCenter = role == SparrowNestRole.guardPerch.rawValue
            ? (center * 0.55 + mid * 0.45)
            : (mid * 0.78 + center * 0.22)
        // True side-3/4 profile on the guaranteed clear side opposite guardWorld & partner arrival lane.
        let desiredYaw = site.outwardYaw + site.viewSide * 1.12
        let desiredPitch: Float = 0.01
        let desiredRadius: Float = role == SparrowNestRole.feedChick.rawValue ? 0.34
            : role == SparrowNestRole.nestling.rawValue ? 0.32
            : 0.39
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
        let pCup = smooth(0.14, 0.56, p)
        let pDome = smooth(0.50, 0.94, p)
        let pLine = smooth(0.74, 1.0, p)

        let wear: Float = weathered ? 0.84 : 1.0
        let strawLight = rgb(0xd8c18c) * wear
        let strawGold = rgb(0xc09d60) * wear
        let strawTan = rgb(0x98784a) * wear
        let strawDark = rgb(0x6b5133) * wear
        let strawOlive = rgb(0x8b8452) * wear
        let twigCol = rgb(0x5b422b) * wear

        func pickStraw(_ r: inout RNG) -> V {
            let u = r.r()
            let base = u < 0.24 ? strawLight : u < 0.56 ? strawGold : u < 0.80 ? strawTan : u < 0.92 ? strawDark : strawOlive
            return base * r.r(0.86, 1.14)
        }

        // 1. C1-continuous, bottom-to-top fibrous core cavity with a smooth elliptical arched doorway.
        // Strictly bounded by the current built height so half-built nests are open woven cups (never floating
        // or showing a premature dark helmet) and finished nests give 25+ mm headroom above an incubating bird.
        let baseH: Float = 0.015 + 0.010 * pBase
        let cupTop: Float = 0.025 + 0.026 * pCup
        let domeMax: Float = min(roofClearance - 0.008, 0.138)
        let domeH: Float = cupTop + max(0.01, domeMax - cupTop) * pDome
        let builtH: Float = pDome > 0.02 ? domeH : (0.012 + (cupTop - 0.012) * smooth(0.0, 0.55, p))
        let rx: Float = 0.058 + 0.017 * pCup
        let rz: Float = 0.060 + 0.017 * pCup
        let coreRx: Float = rx * 0.78
        let coreRz: Float = rz * 0.78
        let coreH: Float = pDome > 0.06 ? (domeH * 0.90) : min(builtH * 0.56, 0.016)

        let segU = lod == 2 ? 26 : lod == 1 ? 14 : 9
        let segV = lod == 2 ? 14 : lod == 1 ? 8 : 5
        let stride = UInt32(segU + 1)

        // Smooth C1 radius profile across all vFrac in [0, 1] (zero jump at v = 0.18!).
        func bowlRadius(_ vFrac: Float) -> Float {
            if pDome <= 0.06 {
                return 0.78 + 0.22 * sin(vFrac * Float.pi * 0.55)
            }
            let baseFlat = 0.76 * (1 - smooth(0.0, 0.22, vFrac))
            let bodyArch = sin(pow(vFrac, 0.74) * Float.pi * 0.92)
            return max(0.18, baseFlat + (0.20 + 0.80 * bodyArch) * smooth(0.0, 0.22, vFrac))
        }

        // Smooth elliptical arched front doorway half-angle (0 at lip/crown, wide ±78° across face/head).
        func doorHalfAngle(_ vFrac: Float) -> Float {
            guard pDome > 0.06 else { return 0 }
            let vLo: Float = 0.23, vHi: Float = 0.86
            guard vFrac > vLo && vFrac < vHi else { return 0 }
            let tArch = (vFrac - vLo) / (vHi - vLo) // 0..1
            let oval = sqrt(max(0, 1 - pow(2 * tArch - 1, 2)))
            return 1.36 * oval * smooth(0.06, 0.35, pDome)
        }

        // Outer & inner fibrous cavity backing with smooth arched doorway (zero stair-stepped edges!).
        for inward in [false, true] {
            let shellStart = start
            let rMul: Float = inward ? 0.93 : 1.0
            for iv in 0...segV {
                let vFrac = Float(iv) / Float(segV)
                let yRaw = vFrac * coreH
                let rScale = bowlRadius(vFrac)
                let openHalf = doorHalfAngle(vFrac)
                for iu in 0...segU {
                    let uFrac = Float(iu) / Float(segU)
                    let a = openHalf + uFrac * (tau - 2 * openHalf)
                    let ca = cos(a), sa = sin(a)
                    let x = sa * coreRx * rMul * rScale
                    let z = ca * coreRz * rMul * rScale
                    let y: Float = iv == 0 ? 0 : max(0, yRaw * (inward ? 0.985 : 1.0))
                    var norm = normalize(V(sa * 0.9, (vFrac - 0.36) * 1.10, ca * 0.9))
                    if inward { norm = -norm }
                    let ao: Float = inward ? (0.30 + 0.22 * vFrac) : (0.44 + 0.26 * smooth(0.05, 0.75, vFrac))
                    let col = (inward ? strawDark * 0.62 : strawTan * 0.72) * (0.88 + 0.14 * sin(a * 7 + vFrac * 13))
                    add(V(x, y, z), norm, col, 0, 0, ao)
                    if iv > 0 && iu > 0 {
                        let cur = shellStart + UInt32(iv) * stride + UInt32(iu)
                        if inward {
                            face(cur - stride - 1, cur - 1, cur, cur - stride)
                        } else {
                            face(cur - stride - 1, cur - stride, cur, cur - 1)
                        }
                    }
                }
            }
        }

        // Subtle recessed dark-straw inner cup floor (strictly below the braided rim, never protruding!).
        if pCup > 0.05 {
            let cupColor = strawDark * 0.74
            let cupSeg = lod == 2 ? 16 : lod == 1 ? 10 : 6
            let cupRings = lod == 2 ? 4 : 3
            let cupStride = UInt32(cupSeg + 1)
            let cupStart = start
            let cRx: Float = 0.036 * (0.75 + 0.25 * pCup)
            let cRz: Float = 0.038 * (0.75 + 0.25 * pCup)
            for ir in 0...cupRings {
                let f = Float(ir) / Float(cupRings)
                let y = 0.015 + f * f * 0.008
                for iu in 0...cupSeg {
                    let a = Float(iu) * tau / Float(cupSeg)
                    let x = sin(a) * cRx * f
                    let z = cos(a) * cRz * f + 0.004
                    let n = normalize(V(-sin(a) * f * 0.5, 1.0, -cos(a) * f * 0.5))
                    let ao: Float = 0.40 + 0.34 * f
                    add(V(x, y, z), n, cupColor * (0.88 + 0.12 * f), 0, 0, ao)
                    if ir > 0 && iu > 0 {
                        let k = cupStart + UInt32(ir) * cupStride + UInt32(iu)
                        face(k - cupStride - 1, k - 1, k, k - cupStride)
                    }
                }
            }
        }

        // 2. Fine, organic, criss-crossed overlapping dry grass & straw blades forming the true 4K nest!
        // Strictly grows bottom-to-top with `builtH` (ZERO floating twigs during building), tapers smoothly
        // at both ends, curves with 8 segments at LOD 2, and leaves a wide clear arched doorway.
        let baseStrands = lod == 2 ? 70 : lod == 1 ? 16 : 5
        let cupStrands  = lod == 2 ? 96 : lod == 1 ? 22 : 5
        let wallStrands = lod == 2 ? 128 : lod == 1 ? 24 : 4
        let roofStrands = lod == 2 ? 116 : lod == 1 ? 20 : 4
        let steps = lod == 2 ? 8 : lod == 1 ? 4 : 2
        let radialSides = lod == 2 ? 5 : 3

        // Layer A: Foundation twigs & stems anchored flush on the timber beam (grows first with pBase).
        let nBase = max(4, Int(Float(baseStrands) * (0.30 + 0.70 * pBase)))
        for idx in 0..<nBase {
            let fLayer = Float(idx) / Float(max(1, baseStrands - 1))
            let yMid = 0.0025 + fLayer * max(0.006, min(builtH * 0.55, baseH))
            let radius = rng.r(0.042, rx * 1.04)
            let arcSpan = rng.r(0.70, 1.55)
            let a0 = rng.r(0, tau)
            let diag: Float = (idx % 2 == 0 ? 1 : -1) * rng.r(0.003, 0.009)
            let thickness = rng.r(0.00060, 0.00125)
            let col = rng.r() < 0.38 ? twigCol * rng.r(0.84, 1.16) : pickStraw(&rng)
            var pts = [V]()
            pts.reserveCapacity(steps + 1)
            for s in 0...steps {
                let f = Float(s) / Float(steps)
                let ang = a0 + (f - 0.5) * arcSpan
                let rLocal = radius * (1 + 0.05 * sin(f * Float.pi))
                let yLocal = max(0.0018, min(builtH, yMid + (f - 0.5) * diag + 0.002 * sin(f * Float.pi)))
                pts.append(V(sin(ang) * rLocal, yLocal, cos(ang) * rLocal * (rz / max(0.01, rx))))
            }
            strawTube(pts, radius: thickness, color: col, sides: radialSides, tipWind: 0)
        }

        // Layer B: Woven cup bowl & braided front lip (grows smoothly up to min(builtH, 0.032 m), full 360°).
        let nCup = Int(Float(cupStrands) * pCup)
        for idx in 0..<nCup {
            let u = Float(idx) / Float(max(1, cupStrands - 1))
            let cupCeiling = min(builtH, 0.031)
            let yMid = 0.011 + u * max(0.005, cupCeiling - 0.011) + rng.r(-0.002, 0.002)
            let radius = (0.043 + 0.023 * sin(u * 1.6 + 0.35)) * rng.r(0.88, 1.07)
            let arcSpan = rng.r(0.85, 1.75)
            let a0 = rng.r(0, tau)
            let diag: Float = (idx % 2 == 0 ? 1 : -1) * rng.r(0.004, 0.012)
            let thickness = rng.r(0.00045, 0.00100)
            let col = pickStraw(&rng)
            var pts = [V]()
            pts.reserveCapacity(steps + 1)
            for s in 0...steps {
                let f = Float(s) / Float(steps)
                let ang = a0 + (f - 0.5) * arcSpan
                let rLocal = radius * (1 + 0.04 * sin(f * Float.pi))
                let yLocal = max(0.004, min(cupCeiling + 0.002, yMid + (f - 0.5) * diag + 0.0025 * sin(f * Float.pi)))
                pts.append(V(sin(ang) * rLocal, yLocal, cos(ang) * rLocal * (rz / max(0.01, rx))))
            }
            strawTube(pts, radius: thickness, color: col, sides: radialSides, tipWind: 0)
        }

        // Layer C: Criss-crossed side & back woven walls + interior grass lining + braided doorway cheek rim!
        let nWall = Int(Float(wallStrands) * smooth(0.02, 0.90, pDome))
        for idx in 0..<nWall {
            let u = Float(idx) / Float(max(1, wallStrands - 1))
            let wallCeiling = max(0.036, domeH * 0.86)
            let yMid = 0.028 + u * (wallCeiling - 0.028) + rng.r(-0.004, 0.004)
            let vApprox = sat(yMid / max(0.04, domeH))
            let clearA = max(1.26, doorHalfAngle(vApprox) - 0.03)
            let isInnerLining = (idx % 5 == 0)
            let rFactor: Float = isInnerLining ? rng.r(0.75, 0.84) : rng.r(0.84, 1.05)
            let maxArc = max(0.45, tau - clearA * 2 - 0.06)
            let arcSpan = rng.r(min(0.65, maxArc), min(1.85, maxArc))
            let aMin = clearA + arcSpan * 0.5
            let aMax = tau - clearA - arcSpan * 0.5
            let a0 = rng.r(aMin, max(aMin, aMax))
            // Alternating diagonal weave angles (±12..24 mm vertical slope across the arc) for true woven texture!
            let diag: Float = (idx % 2 == 0 ? 1 : -1) * rng.r(0.010, 0.024)
            let thickness = isInnerLining ? rng.r(0.00038, 0.00070) : rng.r(0.00048, 0.00105)
            let col = isInnerLining ? (strawLight * 0.82) : pickStraw(&rng)
            var pts = [V]()
            pts.reserveCapacity(steps + 1)
            for s in 0...steps {
                let f = Float(s) / Float(steps)
                let ang = a0 + (f - 0.5) * arcSpan
                let yLocal = max(0.025, min(domeH - 0.004, yMid + (f - 0.5) * diag + 0.004 * sin(f * Float.pi)))
                let rLocal = rx * bowlRadius(sat(yLocal / max(0.04, domeH))) * rFactor * (1 + 0.04 * sin(f * Float.pi))
                pts.append(V(sin(ang) * rLocal, yLocal, cos(ang) * rLocal * (rz / max(0.01, rx))))
            }
            strawTube(pts, radius: thickness, color: col, sides: radialSides, tipWind: 0)
        }
        // Braided cheek-rim grass stems hugging the smooth elliptical doorway border (left & right).
        let rimStrands = lod == 2 ? 36 : lod == 1 ? 10 : 0
        let nRim = Int(Float(rimStrands) * smooth(0.08, 0.92, pDome))
        for idx in 0..<nRim {
            let sideSign: Float = (idx % 2 == 0) ? 1 : -1
            let v0 = rng.r(0.18, 0.62)
            let v1 = min(0.90, v0 + rng.r(0.22, 0.44))
            let aOff = rng.r(-0.02, 0.24)
            let rFactor = rng.r(0.76, 0.90)
            let thickness = rng.r(0.00042, 0.00088)
            let col = pickStraw(&rng)
            var pts = [V]()
            pts.reserveCapacity(steps + 1)
            for s in 0...steps {
                let f = Float(s) / Float(steps)
                let vf = v0 + (v1 - v0) * f
                let ang = sideSign > 0 ? (doorHalfAngle(vf) + aOff) : (tau - doorHalfAngle(vf) - aOff)
                let yLocal = max(0.020, min(domeH - 0.004, vf * coreH * 1.02))
                let rLocal = rx * bowlRadius(vf) * rFactor
                pts.append(V(sin(ang) * rLocal, yLocal, cos(ang) * rLocal * (rz / max(0.01, rx))))
            }
            strawTube(pts, radius: thickness, color: col, sides: radialSides, tipWind: 0)
        }

        // Layer D: Thick organic woven roof canopy & overhanging brow (passes cleanly at y >= 0.104 m,
        // giving 20+ mm clearance above the incubating parent's crown while hiding the core completely).
        let nRoof = Int(Float(roofStrands) * smooth(0.12, 1.0, pDome))
        for idx in 0..<nRoof {
            let u = Float(idx) / Float(max(1, roofStrands - 1))
            let thickness = rng.r(0.00046, 0.00102)
            let col = pickStraw(&rng)
            var pts = [V]()
            pts.reserveCapacity(steps + 1)
            if idx % 3 == 0 {
                let xSide = rng.r(-rx * 0.82, rx * 0.82)
                let zBack = -rz * rng.r(0.68, 1.02)
                let zFront = rz * rng.r(0.05, 0.60)
                let yBack = rng.r(domeH * 0.52, domeH * 0.78)
                let yCrown = min(roofClearance - 0.005, domeH * rng.r(0.92, 1.04))
                let yBrow = max(0.104, min(yCrown - 0.004, domeH * rng.r(0.80, 0.90)))
                for s in 0...steps {
                    let f = Float(s) / Float(steps)
                    let px = xSide * (1 - 0.24 * sin(f * Float.pi))
                    let pz = zBack + (zFront - zBack) * f
                    let yBase = yBack * (1 - f) + yBrow * f
                    let yArch = (yCrown - yBase) * sin(f * Float.pi)
                    pts.append(V(px, max(0.040, min(roofClearance - 0.004, yBase + yArch)), pz))
                }
            } else {
                let zSlice = rng.r(-rz * 0.82, rz * 0.54)
                let spanX = sqrt(max(0.0004, 1 - (zSlice / (rz * 1.12)) * (zSlice / (rz * 1.12)))) * rx * rng.r(0.86, 1.06)
                let yFoot = zSlice > 0.004 ? max(0.094, domeH * 0.74) : rng.r(0.048, domeH * 0.76)
                let yPeak = min(roofClearance - 0.004, domeH * (0.90 + 0.13 * u) * rng.r(0.94, 1.05))
                let zTilt = rng.r(-0.015, 0.015)
                for s in 0...steps {
                    let f = Float(s) / Float(steps)
                    let th = f * Float.pi
                    let px = -cos(th) * spanX
                    let py = yFoot + (yPeak - yFoot) * sin(th)
                    let pz = zSlice + (f - 0.5) * zTilt
                    pts.append(V(px, max(0.040, min(roofClearance - 0.004, py)), pz))
                }
            }
            strawTube(pts, radius: thickness, color: col, sides: radialSides, tipWind: 0)
        }

        // 3. Delicate protruding dry grass wisps & fine stray fibers (strictly within builtH & outside doorway).
        let wispCount = lod == 2 ? 48 : lod == 1 ? 10 : 0
        let activeWisps = Int(Float(wispCount) * (0.25 + 0.75 * p))
        for _ in 0..<activeWisps {
            let ang = rng.r(1.36, tau - 1.36)
            let y0 = rng.r(0.008, max(0.014, builtH * 0.92))
            let vApprox = sat(y0 / max(0.04, domeH))
            let r0 = rx * bowlRadius(vApprox) * rng.r(0.76, 0.98)
            let root = V(sin(ang) * r0, y0, cos(ang) * r0)
            let outDir = normalize(V(sin(ang) + rng.r(-0.38, 0.38), rng.r(-0.24, 0.48), cos(ang) + rng.r(-0.28, 0.28)))
            let len = rng.r(0.014, 0.038)
            let p1 = root + outDir * (len * 0.35) + up * rng.r(-0.003, 0.004)
            let p2 = root + outDir * (len * 0.72) + up * rng.r(-0.006, 0.004)
            var tip = root + outDir * len + up * rng.r(-0.010, 0.003)
            tip.y = max(0.003, min(min(builtH + 0.008, roofClearance - 0.004), tip.y))
            let wFlex = (0.006 + 0.010 * sat(wind)) * (y0 / max(0.03, domeH))
            strawTube([root, p1, p2, tip], radius: rng.r(0.00030, 0.00062), color: pickStraw(&rng), sides: lod == 2 ? 4 : 3, tipWind: wFlex)
        }

        // 4. Soft curved downy lining feathers tucked snugly INSIDE the cup bowl (never poking out as white shards!).
        if lod == 2 && pLine > 0.05 {
            let featherCount = max(6, Int(22 * pLine))
            for k in 0..<featherCount {
                let a = Float(k) * tau / Float(featherCount) + rng.r(-0.14, 0.14)
                let rIn = rng.r(0.012, 0.025)
                let p0 = V(sin(a) * rIn, 0.017 + rng.r(0, 0.005), cos(a) * rIn + 0.003)
                let tan = normalize(V(cos(a), rng.r(0.08, 0.24), -sin(a)))
                let len = rng.r(0.010, 0.017)
                let p1 = p0 + tan * (len * 0.5) + up * 0.0018
                let p2 = p0 + tan * len + up * 0.0008
                let tone = k % 3 == 0 ? rgb(0xddd2be) : k % 3 == 1 ? rgb(0xcabaa0) : rgb(0xb7ab98)
                strawTube([p0, p1, p2], radius: rng.r(0.0010, 0.0016), color: tone * wear, sides: 4, tipWind: 0)
            }
        }

        // 5. Speckled Passer montanus eggs (19.4 mm x 14.0 mm) with >= 19.5 mm pairwise separation (ZERO overlap!).
        if eggs > 0 {
            let eggCount = min(4, eggs)
            let offsets: [V] = [
                V(-0.0098, 0.0232,  0.0108),
                V( 0.0098, 0.0232,  0.0102),
                V(-0.0096, 0.0232, -0.0098),
                V( 0.0098, 0.0232, -0.0098)
            ]
            let yaws: [Float] = [0.35, -0.55, 2.60, -2.45]
            for e in 0..<eggCount {
                drawSparrowEgg(at: offsets[e], yaw: yaws[e], lod: lod)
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
            // Natural dry grass blade taper: full in mid-stem, delicately tapered at both ends.
            let taper = 0.24 + 0.76 * sin(f * Float.pi)
            let r = radius * taper
            let w = tipWind * f * f
            let rowStart = start
            for j in 0..<sides {
                let a = Float(j) * tau / Float(sides)
                let n = sx * cos(a) + sy * sin(a)
                // Flattened dry grass / rice straw blade cross-section (not a round pipe!).
                let q = p + sx * (cos(a) * r * 1.52) + sy * (sin(a) * r * 0.56)
                add(q, n, color * (0.88 + 0.16 * sin(a)), 0, w, 0.86)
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

        // True world-space growth across days 0..10 (hatchling ~28 mm -> feathered nestling ~54 mm).
        let scaleBody: Float = 0.70 + 0.44 * smooth(0.0, 0.70, a)

        let skin = rgb(0xd99982)
        let skinDark = rgb(0xb87764)
        let downCol = rgb(0xd8ccb8)
        let pinBrown = rgb(0x7c5a40)
        let breastBuff = rgb(0xd6cab6)
        let yellowFlange = rgb(0xf6d32d) // unmistakable bright yellow gape flange (黄色い口角)!
        let throatRed = rgb(0xd44d45)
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

        // Stretched altricial neck & large rounded head reaching cleanly over the nest rim toward the parent's bill.
        let neckBase = bodyCenter + V(0, ry * 0.55, rz * 0.42)
        let headPos = bodyCenter + V(wobble, ry + 0.0062 * scaleBody + 0.0052 * g, rz * 0.45 + 0.0072 * g)
        rod(toLocal(neckBase), toLocal(headPos - V(0, 0.004, 0.0015)), rad(0.0056 * scaleBody), rad(0.0050 * scaleBody), bodyCol, 0, near ? 10 : 6)

        let headR = V(0.0098, 0.0090, 0.0106) * scaleBody
        let headPitch: Float = -0.24 * g // tilt head gently upward so open yellow gape meets parent larva cleanly!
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
