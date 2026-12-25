import Foundation
import simd

// Summer forest understory ferns (シダ / Dryopteris-style arching rosettes),
// mossy riverbank stone clusters, and the summer Japanese rhinoceros beetle
// (カブトムシ / Trypoxylus dichotomus) clinging to a mossy riverside maple trunk.

extension Mesh {
    /// Arching woodland fern rosette (シダ) encoded with Scene.msl's fern pinna chart
    /// (m in 4.06...4.39, in.c.w = -3.0 + side) for crisp midribs, paired veins,
    /// sunlit edge sheen, and backlit emerald subsurface glow.
    func riverFern(_ level: Int) {
        let frondCount = [5, 8, 11, 13][level]
        let pairCount = [5, 8, 11, 15][level]
        var rng = RNG(seed: 0x51DA_1024)

        for f in 0..<frondCount {
            let ringFrac = Float(f) / Float(max(1, frondCount - 1))
            let azimuth = Float(f) * 2.399963 + rng.r(-0.18, 0.18)
            let forward = dir(azimuth)

            // Inner fronds stand slightly steeper and fresher; outer fronds arch gracefully outward.
            let length = rng.r(0.38, 0.66) * (0.72 + 0.34 * ringFrac)
            let launch = rng.r(0.42, 0.72) + (1 - ringFrac) * 0.34
            let droop = rng.r(0.45, 0.78) * (0.65 + 0.45 * ringFrac)
            let basePitch = cos(launch)
            let baseLift = sin(launch)
            let rootOffset = forward * rng.r(0.008, 0.028) - up * 0.014

            let innerCol = rgb(0x2d6221) * rng.r(0.86, 1.12)
            let outerCol = rgb(0x5da134) * rng.r(0.88, 1.14)
            let stemCol = rgb(0x304a1e)

            func spine(_ u: Float) -> V {
                let reach = length * (u * basePitch + 0.24 * u * u)
                let lift = length * (u * baseLift - droop * u * u * (0.45 + 0.38 * u))
                return rootOffset + forward * reach + up * lift
            }

            // Slender central rachis stem (stipe -> apex).
            if level >= 1 {
                let segs = level >= 2 ? 6 : 4
                var prev = spine(0)
                for s in 1...segs {
                    let u = Float(s) / Float(segs)
                    let next = spine(u)
                    let r0: Float = 0.0042 * (1 - 0.75 * Float(s - 1) / Float(segs))
                    let r1: Float = 0.0042 * (1 - 0.75 * u)
                    rod(prev, next, r0, r1, stemCol, 4, level >= 2 ? 4 : 3)
                    prev = next
                }
            }

            // Paired pinnae (leaflets) along the arching rachis.
            for pIdx in 0..<pairCount {
                let u = 0.16 + 0.80 * (Float(pIdx) + 0.5) / Float(pairCount)
                let center = spine(u)
                let nextPt = spine(min(1.0, u + 0.04))
                let tangent = normalize(nextPt - center)
                let lateral = normalize(cross(up, tangent))
                let bladeUp = normalize(cross(tangent, lateral))

                // Natural lanceolate frond silhouette: widest around u = 0.32, tapering to a sharp tip.
                let silhouette = sin(Float.pi * pow(sat((u - 0.10) / 0.90), 0.72))
                let pinnaLen = length * (0.11 + 0.19 * silhouette) * rng.r(0.90, 1.10)
                let pinnaWidth = pinnaLen * (0.24 + 0.08 * (1 - u))
                let tint = innerCol + (outerCol - innerCol) * sat(u * 0.85 + ringFrac * 0.25)

                for side: Float in [-1, 1] {
                    let splay = normalize(lateral * side + tangent * 0.32 + bladeUp * (0.14 - 0.18 * u))
                    let across = normalize(cross(bladeUp, splay))
                    let mid = center + splay * (pinnaLen * 0.52) + bladeUp * (pinnaLen * 0.04)
                    let tip = center + splay * pinnaLen - bladeUp * (pinnaLen * 0.05)
                    let nBase = normalize(bladeUp + lateral * (side * 0.18))
                    let nTip = normalize(bladeUp + tangent * 0.14)

                    // Encode Scene.msl's fern pinna shader chart:
                    // m = 4.06 + 0.33 * r (along pinna), c.w (ao) = -3.0 + side (-4 .. -2), wind = 0 .. 1.
                    let k = start
                    add(center - across * (pinnaWidth * 0.45), nBase, tint * 0.78, 4.06, 0, -3.92)
                    add(center + across * (pinnaWidth * 0.45), nBase, tint * 0.78, 4.06, 0, -2.08)
                    add(mid + across * (pinnaWidth * 0.56), nBase, tint * 0.98, 4.22, 0.5, -2.02)
                    add(mid - across * (pinnaWidth * 0.56), nBase, tint * 0.98, 4.22, 0.5, -3.98)
                    add(tip, nTip, tint * 1.12, 4.38, 1.0, -3.0)
                    face(k, k + 1, k + 2, k + 3)
                    i += [k + 3, k + 2, k + 4]
                }
            }
        }
    }

    /// Places lush woodland ferns and extra mossy river boulders along the damp stream banks
    /// using an independent RNG stream so existing Nature.swift placements stay bit-exact.
    func placeRiverFernsAndMossStones(coastal: Bool, unbuilt: Bool) {
        guard instanced else { return }
        var fernRng = RNG(seed: 0x51DA_FE89)

        // Lush fern clusters hugging damp riverbanks and waterfall shoulders.
        for _ in 0..<280 {
            let z = fernRng.r(-28.4, 28.4)
            let side: Float = fernRng.r() < 0.5 ? -1 : 1
            let offset = fernRng.r(1.62, 3.38)
            let p = P(stream(z) + side * offset, z)
            if abs(z) < 1.85 || abs(p.x) > 3.68 { continue }
            if coastal && z < -28.0 { continue }
            // Preserve bridge abutments & close-look wildlife clearings.
            if !unbuilt && distance(abs(p), Shimizu.bank) < 0.72 { continue }
            if min(RiverTurtle.pond.clearance(p), RiverTurtle.slider.clearance(p)) < 0.55 { continue }
            if distance(p, SunLizard.logCenter) < 0.65 || distance(p, CoilBank.shelf) < 0.78 { continue }
            if coastal && (distance(p, Papilio.xuthus.patch) < 0.65 || distance(p, BankFlower.site) < 0.65
                || distance(p, BankDaisy.site) < 0.85 || distance(p, BankDaisy.clump) < 0.85
                || distance(p, Ringless.bed) < 0.75) { continue }

            let base = pos(p) - up * 0.018
            let scale = fernRng.r(0.68, 1.38) * (1.12 - 0.14 * smooth(1.7, 3.3, offset))
            let theta = fernRng.r(0, tau)
            let zAxis = dir(theta), xAxis = cross(up, zAxis)
            let tilt = fernRng.r(-0.14, 0.14)
            let upTilt = normalize(up + dir(theta + 1.1) * tilt)
            let col = V(fernRng.r(0.84, 1.06), fernRng.r(0.94, 1.14), fernRng.r(0.80, 1.02))
            fit(.riverFern, base, xAxis * scale, upTilt * scale, zAxis * scale, col,
                size: 0.62 * scale, bounds: 0.74 * scale, phase: theta, wind: 0.022 * scale)
        }

        // Additional mossy river boulders & submerged cobbles along the stream margins.
        for _ in 0..<210 {
            let z = fernRng.r(-28.5, 28.5)
            let side: Float = fernRng.r() < 0.5 ? -1 : 1
            let p = P(stream(z) + side * fernRng.r(1.18, 2.52), z)
            if abs(z) < 1.65 || abs(p.x) > 3.25 { continue }
            if coastal && z < -28.0 { continue }
            if distance(p, SunLizard.logCenter) < 0.55 || distance(p, CoilBank.shelf) < 0.68 { continue }
            let r = fernRng.r(0.08, 0.28)
            let size = V(r * fernRng.r(1.05, 1.42), r * fernRng.r(0.46, 0.88), r * fernRng.r(0.90, 1.24))
            var seat = pos(p) - up * (0.28 * size.y)
            if !unbuilt {
                let gap = distance(abs(p), Shimizu.bank)
                if gap < 0.35 + 1.24 * size.x { continue }
            }
            seat = streamSeat(seat, size)
            let tint = stone * fernRng.r(0.58, 1.06)
            rock(seat, size, tint, fernRng.r(0.78, 1.0), 3)
        }
    }

    func placeWoodlandFern(_ p: P, _ scale: Float, _ rng: inout RNG, lift: Float = 0) {
        guard instanced else { return }
        let base = V(p.x, ground(p) + lift - 0.015, p.y)
        let theta = rng.r(0, tau)
        let zAxis = dir(theta), xAxis = cross(up, zAxis)
        let col = V(rng.r(0.84, 1.04), fernScaleTone(rng.r(0.92, 1.12)), rng.r(0.78, 0.98))
        fit(.riverFern, base, xAxis * scale, up * scale, zAxis * scale, col,
            size: 0.62 * scale, bounds: 0.74 * scale, phase: theta, wind: 0.020 * scale)
    }

    private func fernScaleTone(_ v: Float) -> Float { v }

    /// Japanese Rhinoceros Beetle (カブトムシ / Trypoxylus dichotomus) male model in local metres:
    /// +Z points forward (toward horn tip), +Y points dorsally (away from bark), +X is right,
    /// tarsi rest at y = 0 on the host tree bark. Total length ~72 mm (body ~48 mm + horn ~24 mm).
    func kabutoBeetle(_ level: Int) {
        let seg = [6, 10, 14, 18][level]
        let chitin = rgb(0x642a16)       // glossy chestnut-mahogany elytra
        let thoraxCol = rgb(0x3c180c)    // polished dark mahogany pronotum & horns
        let legCol = rgb(0x2d1209)
        let mat: Float = 340             // glossy beetle chitin shader in Scene.msl (unused material ID)

        // Paired convex elytra (left & right wing covers with central suture line).
        let elytraY: Float = 0.0155
        for side: Float in [-1, 1] {
            oval(V(side * 0.0068, elytraY, -0.0105), V(0.0086, 0.0095, 0.0185), chitin, mat, seg, 0.05)
        }
        // Subtle scutellum triangle at the base of the elytra.
        oval(V(0, elytraY + 0.0065, 0.0045), V(0.0038, 0.0028, 0.0042), thoraxCol, mat, max(5, seg / 2), 0.04)

        // Domed, broad pronotum (thoracic shield) and underside abdomen.
        oval(V(0, 0.0142, 0.0128), V(0.0132, 0.0098, 0.0096), thoraxCol, mat, seg, 0.04)
        oval(V(0, 0.0082, -0.0045), V(0.0115, 0.0054, 0.0205), legCol, mat, max(5, seg / 2), 0.04)

        // Compact head capsule + glossy dark compound eyes.
        oval(V(0, 0.0105, 0.0225), V(0.0062, 0.0052, 0.0054), thoraxCol, mat, max(5, seg / 2), 0.04)
        if level >= 1 {
            for side: Float in [-1, 1] {
                oval(V(side * 0.0058, 0.0110, 0.0235), V(0.0021, 0.0021, 0.0023), rgb(0x110c0a), mat, max(5, seg / 2), 0.02)
            }
        }

        // Smaller curved thoracic horn projecting forward-upward from pronotum crest.
        let tBase = V(0, 0.0220, 0.0152)
        let tMid = V(0, 0.0268, 0.0218)
        let tTip = V(0, 0.0294, 0.0268)
        rod(tBase, tMid, 0.0028, 0.0019, thoraxCol, mat, max(5, seg / 2))
        rod(tMid, tTip, 0.0019, 0.0011, thoraxCol, mat, max(5, seg / 2))
        if level >= 1 {
            for side: Float in [-1, 1] {
                rod(tTip, tTip + V(side * 0.0020, 0.0014, 0.0018), 0.0010, 0.0004, thoraxCol, mat, 4)
            }
        }

        // Iconic long upward-curving forked Y-tip cephalic rhinoceros horn (頭角).
        let h0 = V(0, 0.0115, 0.0265)
        let h1 = V(0, 0.0148, 0.0345)
        let h2 = V(0, 0.0220, 0.0415)
        let h3 = V(0, 0.0315, 0.0458)
        let hSegs = max(6, seg / 2)
        rod(h0, h1, 0.0031, 0.0026, thoraxCol, mat, hSegs)
        rod(h1, h2, 0.0026, 0.0022, thoraxCol, mat, hSegs)
        rod(h2, h3, 0.0022, 0.0018, thoraxCol, mat, hSegs)
        // Four-pronged classic Japanese kabutomushi crown fork!
        for side: Float in [-1, 1] {
            let forkMid = h3 + V(side * 0.0046, 0.0052, 0.0024)
            rod(h3, forkMid, 0.0016, 0.0011, thoraxCol, mat, max(5, hSegs - 1))
            rod(forkMid, forkMid + V(side * 0.0026, 0.0040, 0.0016), 0.0010, 0.00035, thoraxCol, mat, 4)
            if level >= 1 {
                rod(forkMid, forkMid + V(side * 0.0010, 0.0036, -0.0022), 0.0009, 0.0003, thoraxCol, mat, 4)
            }
        }

        // Clubbed lamellate antennae flanking the head.
        if level >= 1 {
            for side: Float in [-1, 1] {
                let a0 = V(side * 0.0045, 0.0095, 0.0250)
                let a1 = V(side * 0.0102, 0.0106, 0.0286)
                let a2 = V(side * 0.0132, 0.0124, 0.0315)
                rod(a0, a1, 0.0007, 0.0005, legCol, mat, 4)
                rod(a1, a2, 0.0005, 0.0009, rgb(0x6d3a1c), mat, 4)
            }
        }

        // Six articulated clinging legs (coxa -> femur -> tibia -> tarsal claws resting at y = 0).
        let legSpecs: [(z0: Float, knee: V, foot: V)] = [
            (0.0155, V(0.0225, 0.0115, 0.0245), V(0.0285, 0.0006, 0.0335)),  // front pair
            (0.0025, V(0.0235, 0.0105, 0.0010), V(0.0305, 0.0006, -0.0045)), // middle pair
            (-0.0085, V(0.0220, 0.0102, -0.0175), V(0.0275, 0.0006, -0.0305)) // hind pair
        ]
        for spec in legSpecs {
            for side: Float in [-1, 1] {
                let hip = V(side * 0.0095, 0.0082, spec.z0)
                let knee = V(side * spec.knee.x, spec.knee.y, spec.knee.z)
                let ankle = V(side * (spec.foot.x * 0.84), 0.0038, spec.foot.z * 0.88)
                let foot = V(side * spec.foot.x, spec.foot.y, spec.foot.z)
                rod(hip, knee, 0.0022, 0.0017, legCol, mat, max(4, seg / 3))
                rod(knee, ankle, 0.0016, 0.0011, legCol, mat, max(4, seg / 3))
                rod(ankle, foot, 0.0010, 0.00055, legCol, mat, 4)
                if level >= 2 {
                    // Subtle tibial grip spur + twin tarsal claws gripping the bark.
                    let spurDir = normalize(knee - hip)
                    rod(knee * 0.55 + ankle * 0.45, knee * 0.55 + ankle * 0.45 + spurDir * 0.0028, 0.0006, 0.0002, legCol, mat, 3)
                }
            }
        }
    }
}

/// Positions and frames the summer Japanese rhinoceros beetle on a mossy riverside maple trunk.
enum SummerBeetle {
    static let mapleSite = Mesh.riverMaples[0].0 // P(-3.3, -4.5) beside the shaded clear stream
    static let trunkS: Float = 0.66
    static let trunkAngle: Float = 0.85

    static func visible(_ world: World) -> Bool {
        guard !world.setting.volcano, !world.rain else { return false }
        let localMonth = (world.month + (world.setting.latitude < 0 ? 6 : 0)) % 12
        guard (5...8).contains(localMonth) else { return false } // June - September
        guard world.hour >= 5.5 && world.hour <= 20.5 else { return false }
        return abs(world.sculptDisplacement(mapleSite)) < 0.35
    }

    static func findMapleTrunk(in parts: Parts?) -> Placement? {
        guard let parts else { return nil }
        var best: Placement?
        var bestDistSq: Float = 1.8 * 1.8
        for (start, count, shape) in parts.spans where shape == .bole {
            for item in parts.items[start..<(start + count)] {
                let p = P(item.transform.anchor.x, item.transform.anchor.z)
                let d2 = distance_squared(p, mapleSite)
                if d2 < bestDistSq {
                    bestDistSq = d2
                    best = item.transform
                }
            }
        }
        return best
    }

    /// Evaluates the exact parametric maple bole surface point and outward normal from Bark.swift.
    private static func boleLocalPoint(angle a: Float, s: Float) -> V {
        let taper: Float = 0.592
        let height: Float = 1 + 2.45 / 1.32
        let upper: Float = 0.218
        let lean = 0.21 * sin(s * 4) - 0.125 * s
        let crease = a + 0.037 * sin(9 * s + 2 * a) + lean * 0.33
        let facet = 0.05 * sin(7 * crease + 0.4) + 0.038 * cos(5 * crease - 0.21)
        let curl = 0.092 * sin(s * 8.3 + a) + 0.033 * sin(s * 17)
        let deep = pow(max(0, cos(6 * a + 0.37 + 0.18 * sin(a * 4))), 4)
        let flare = pow(1 - smooth(-0.01, 0.46, s), 2)
        let q = s <= 1 ? 1 - (1 - taper) * sat(s) : taper + (upper - taper) * (s - 1) / (height - 1)
        var r = q * (1 + facet + 0.036 * cos(2 * crease + 1.3))
        r += flare * (0.14 + 0.59 * deep)
        let line = 22 * crease + 3 * curl + sin(5 * a)
        r *= 1 + 0.014 * sin(line) + 0.008 * sin(47 * crease + 0.41 + curl)
        let center = dir(s * 3.85) * (0.136 * sin(s * Float.pi) * q)
        return center + dir(a) * r + up * s
    }

    static func surfaceFrame(trunk: Placement) -> (origin: V, right: V, outward: V, climb: V) {
        func worldAt(_ a: Float, _ s: Float) -> V {
            let loc = boleLocalPoint(angle: a, s: s)
            return trunk.anchor.xyz + trunk.x.xyz * loc.x + trunk.y.xyz * loc.y + trunk.z.xyz * loc.z
        }
        // Choose the azimuth on the trunk facing sunward-southeast across the stream.
        var bestA = trunkAngle
        var bestDot: Float = -2
        let wantDir = normalize(V(0.86, 0.0, 0.50))
        let centerRef = trunk.anchor.xyz + trunk.y.xyz * trunkS
        for k in 0..<24 {
            let a = tau * Float(k) / 24.0
            let pt = worldAt(a, trunkS)
            let d = normalize(V(pt.x - centerRef.x, 0, pt.z - centerRef.z))
            let sc = dot(d, wantDir)
            if sc > bestDot {
                bestDot = sc
                bestA = a
            }
        }
        let p0 = worldAt(bestA, trunkS)
        let da = worldAt(bestA + 0.04, trunkS) - worldAt(bestA - 0.04, trunkS)
        let ds = worldAt(bestA, trunkS + 0.02) - worldAt(bestA, trunkS - 0.02)
        var outward = normalize(cross(da, ds))
        if dot(outward, p0 - centerRef) < 0 { outward = -outward }
        let climb = normalize(ds - outward * dot(ds, outward))
        // Right-handed orthonormal basis: (right x outward) == +climb.
        let right = normalize(cross(outward, climb))
        // Seat tarsi cleanly on top of the outer bark flutes (never recessed inside bark grooves).
        return (p0 + outward * 0.012, right, outward, climb)
    }

    static func place(_ mesh: Mesh, _ world: World, _ trunk: Placement, _ time: Float) {
        guard visible(world) else { return }
        mesh.pose() // Reset any prior dynamic actor pose transform so world coordinates stay exact!
        let f = surfaceFrame(trunk: trunk)
        let sway = sin(time * 0.85) * 0.04
        let climb = normalize(f.climb + f.right * sway)
        let right = normalize(cross(f.outward, climb))
        let scale: Float = 1.35 // prominent ~90 mm male specimen for unmistakable macro detail
        mesh.fit(.kabuto, f.origin, right * scale, f.outward * scale, climb * scale,
                 V(repeating: 1), size: 0.11 * scale, bounds: 0.13 * scale)
    }

    /// Dramatic macro camera framing the beetle's curved forked horn in 3/4 side profile on
    /// the mossy maple trunk with creamy bokeh of the sunlit emerald stream and summer sky behind it.
    static func macroCamera(trunk: Placement) -> Camera {
        let f = surfaceFrame(trunk: trunk)
        let subject = f.origin + f.outward * 0.024 + f.climb * 0.018
        let eye = subject + f.outward * 0.145 + f.right * 0.175 - f.climb * 0.010
        return Camera.watch(from: eye, to: subject)
    }
}
