import Foundation
import simd

// Era-appropriate 3D geometry for the terrain-connected irrigation pond (ため池),
// hillside catchment ditches (集水路), spillway (余水吐), sluice gate (樋門),
// water-level gauge (量水標), and agricultural distribution canal (農業用水路).
// Active only for v10 worlds (season.waterworks != nil) from era 1 onward.
extension Mesh {
    // Cache key for static embankment and canal masonry (independent of water level).
    static func waterworksStaticKey(_ world: World) -> Int {
        let spec = world.waterworksSpec
        guard spec.active else { return 0 }
        return spec.stage.rawValue * 10 + (world.setting.volcano ? 1 : 0)
    }

    func waterworksStatic(_ world: World) {
        let spec = world.waterworksSpec
        guard spec.active else { return }
        let stage = spec.stage
        let c = Waterworks.Site.pondCenter
        let inH = Waterworks.Site.pondInnerHalf
        let outH = Waterworks.Site.pondOuterHalf
        let floorH = P(inH.x - 0.50, inH.y - 0.36)
        let bedY = Waterworks.Site.bedY
        let crestY = Waterworks.Site.crestY

        pose()

        // Material & color palette adapted to the settlement era
        let isEarthen = stage == .earthen
        let isMasonry = stage == .masonry
        let isModern = stage == .modern
        let wallMat: Float = isEarthen ? 19 : 168
        let capMat: Float = isEarthen ? 1 : 168
        let bedMat: Float = isModern ? 168 : 19
        let wallCol: V = isEarthen ? rgb(0x6e5941) : (isMasonry ? rgb(0x8c897e) : (isModern ? rgb(0xa3a6a4) : rgb(0x88867d)))
        let innerBankCol: V = isEarthen ? rgb(0x594835) : (isMasonry ? rgb(0x76746a) : rgb(0x848987))
        let capCol: V = isEarthen ? rgb(0x6a7c44) : (isMasonry ? rgb(0x989488) : rgb(0xb4b7b4))
        let bedCol: V = isModern ? rgb(0x525856) : rgb(0x3f372b)
        let timberCol = rgb(0x6e4a2d)
        let ironCol = rgb(0x3b4046)
        let redWheelCol = rgb(0xa33329)

        // 1. Pond bed (gently recessed dark moist floor above local terrain)
        quad(
            V(c.x - floorH.x, bedY, c.y - floorH.y),
            V(c.x + floorH.x, bedY, c.y - floorH.y),
            V(c.x + floorH.x, bedY, c.y + floorH.y),
            V(c.x - floorH.x, bedY, c.y + floorH.y),
            bedCol, bedMat, up
        )

        // Helper to build one sloped trapezoidal embankment ring from inner floor -> inner top -> outer top -> outer toe
        func ringPoints(_ hx: Float, _ hz: Float, _ y: Float, groundSnap: Bool = false) -> [V] {
            let pts: [P] = [
                P(c.x - hx, c.y - hz),
                P(c.x + hx, c.y - hz),
                P(c.x + hx, c.y + hz),
                P(c.x - hx, c.y + hz)
            ]
            return pts.map { p in
                let py = groundSnap ? min(y, ground(p) - 0.14) : y
                return V(p.x, py, p.y)
            }
        }

        let rFloor = ringPoints(floorH.x, floorH.y, bedY)
        let rInMid = ringPoints(floorH.x + (inH.x - floorH.x) * 0.55, floorH.y + (inH.y - floorH.y) * 0.55, bedY + (crestY - bedY) * 0.52)
        let rInTop = ringPoints(inH.x, inH.y, crestY)
        let rOutTop = ringPoints(outH.x - 0.28, outH.y - 0.24, crestY)
        let rOutToe = ringPoints(outH.x + 0.34, outH.y + 0.34, bedY - 0.12, groundSnap: true)

        func stitchRing(_ a: [V], _ b: [V], _ col: V, _ mat: Float, flip: Bool = false) {
            for k in 0..<4 {
                let n = (k + 1) % 4
                if flip {
                    quad(a[k], a[n], b[n], b[k], col, mat)
                } else {
                    quad(a[k], b[k], b[n], a[n], col, mat)
                }
            }
        }
        // Lower damp inner bank (visibly darker wet zone exposed when pond draws down)
        stitchRing(rFloor, rInMid, innerBankCol * 0.72, wallMat, flip: true)
        // Upper inner bank
        stitchRing(rInMid, rInTop, innerBankCol, wallMat, flip: true)
        // Embankment crest walkway
        stitchRing(rInTop, rOutTop, capCol, capMat, flip: true)
        // Outer embankment slope grounded into real hillside/terrace terrain
        stitchRing(rOutTop, rOutToe, isEarthen ? rgb(0x63763e) : wallCol, isEarthen ? 1 : wallMat, flip: true)

        // Era-specific embankment detailing
        if isEarthen {
            // Stone riprap (捨て石) along the inner waterline to prevent wave erosion
            var rng = RNG(seed: 15401)
            for k in 0..<34 {
                let t = Float(k) / 34.0
                let side = k % 4
                let u = (t * 4.0).truncatingRemainder(dividingBy: 1.0) * 2.0 - 1.0
                let px: Float
                let pz: Float
                switch side {
                case 0: px = c.x + u * (inH.x - 0.25); pz = c.y - inH.y + 0.18
                case 1: px = c.x + inH.x - 0.18; pz = c.y + u * (inH.y - 0.25)
                case 2: px = c.x + u * (inH.x - 0.25); pz = c.y + inH.y - 0.18
                default: px = c.x - inH.x + 0.18; pz = c.y + u * (inH.y - 0.25)
                }
                let r = rng.r(0.11, 0.20)
                oval(V(px, bedY + rng.r(0.14, 0.36), pz), V(r * 1.2, r * 0.7, r), stone * rng.r(0.75, 1.05), 168, 7, 0.2)
            }
        } else {
            // Dressed coping stones along the south & east inner rim
            let stonesN = 14
            for k in 0..<stonesN {
                let u = -inH.x + (Float(k) + 0.5) * (inH.x * 2 / Float(stonesN))
                let tint: Float = (k % 2 == 0) ? 1.02 : 0.94
                box(V(c.x + u, crestY + 0.03, c.y - inH.y - 0.16), V(inH.x * 2 / Float(stonesN) - 0.03, 0.07, 0.34), capCol * tint, capMat)
                box(V(c.x + u, crestY + 0.03, c.y + inH.y + 0.16), V(inH.x * 2 / Float(stonesN) - 0.03, 0.07, 0.34), capCol * tint, capMat)
            }
            // Stone access steps descending into the pond on the south-west inner bank (水汲み・点検段)
            for s in 0..<4 {
                let sf = Float(s)
                let sy = crestY - 0.11 - sf * 0.12
                let sz = c.y - inH.y + 0.12 + sf * 0.15
                box(V(c.x - 1.55, sy, sz), V(0.76, 0.09, 0.22), stone * (0.95 - sf * 0.06), 168)
            }
        }

        // Modern safety handrail along the south crest (era 3-4)
        if stage.rawValue >= 3 {
            let railZ = c.y - outH.y + 0.34
            let postXs: [Float] = [-10.9, -9.8, -9.0, -7.8, -6.9, -5.9]
            for px in postXs {
                rod(V(px, crestY, railZ), V(px, crestY + 0.56, railZ), 0.025, 0.022, ironCol, 7, 6)
            }
            // Left and right rails (leaving gap at sluice gate x = -8.4)
            rod(V(-10.9, crestY + 0.52, railZ), V(-9.0, crestY + 0.52, railZ), 0.022, 0.022, ironCol, 7, 6)
            rod(V(-10.9, crestY + 0.28, railZ), V(-9.0, crestY + 0.28, railZ), 0.016, 0.016, ironCol, 7, 6)
            rod(V(-7.8, crestY + 0.52, railZ), V(-5.9, crestY + 0.52, railZ), 0.022, 0.022, ironCol, 7, 6)
            rod(V(-7.8, crestY + 0.28, railZ), V(-5.9, crestY + 0.28, railZ), 0.016, 0.016, ironCol, 7, 6)
        }

        // 2. Water-level gauge post (量水標) standing visibly inside the pond near the sluice
        let gaugeP = P(c.x + 0.95, c.y - inH.y + 0.42)
        let gaugeBaseY = bedY - 0.05
        let gaugeTopY = crestY + 0.22
        let gaugeH = gaugeTopY - gaugeBaseY
        if isEarthen {
            // Simple notched timber depth pole
            rod(V(gaugeP.x, gaugeBaseY, gaugeP.y), V(gaugeP.x, gaugeTopY, gaugeP.y), 0.042, 0.036, timberCol, 2, 6)
        } else {
            // Enameled white-and-red graduated metric staff (readable in 4K close-up!)
            box(V(gaugeP.x, gaugeBaseY + gaugeH * 0.5, gaugeP.y), V(0.085, gaugeH, 0.04), rgb(0xebe8df), 3)
            let bands = 6
            for b in 0..<bands {
                let by = Waterworks.Site.emptyWaterY + (Waterworks.Site.fullWaterY - Waterworks.Site.emptyWaterY) * (Float(b) / Float(bands - 1))
                let markCol = (b == bands - 1) ? redWheelCol : rgb(0x284366)
                box(V(gaugeP.x, by, gaugeP.y - 0.023), V(0.072, 0.024, 0.008), markCol, 7)
            }
        }

        // 3. Two hillside catchment feeder ditches (山側集水路) embedded cleanly into the northern slope
        // with a grounded intake sill (suppressing protruding grass) and inner-bank apron down to the pond bed.
        for dx: Float in [-1.55, 1.55] {
            let fx = c.x + dx
            let zStart: Float = 32.55
            let zRim: Float = c.y + inH.y
            let zToe: Float = c.y + floorH.y + 0.05
            let rimY: Float = crestY - 0.06
            let toeY: Float = bedY + 0.02
            let halfW: Float = 0.24
            var pts: [(z: Float, y: Float)] = []
            let hillSteps = 4
            for k in 0...hillSteps {
                let t = Float(k) / Float(hillSteps)
                let z = zStart + (zRim - zStart) * t
                let y = (k == hillSteps) ? rimY : max(rimY + 0.04, ground(P(fx, z)) + 0.09)
                pts.append((z, y))
            }
            // Grounded intake sill & masonry apron at the upper hillside mouth to seal grass out
            let intakeY = pts[0].y
            box(V(fx, intakeY - 0.10, zStart + 0.08), V((halfW + 0.16) * 2, 0.28, 0.28), wallCol * 0.90, wallMat)
            // Inner-bank apron connecting rim down to pond floor
            pts.append((zRim + (zToe - zRim) * 0.5, (rimY + toeY) * 0.5))
            pts.append((zToe, toeY))
            for k in 0..<(pts.count - 1) {
                let za = pts[k].z, ya = pts[k].y
                let zb = pts[k + 1].z, yb = pts[k + 1].y
                // Solid grounded bed slab (thick underside hides any grass blades beneath the channel)
                quad(V(fx - halfW, ya, za), V(fx + halfW, ya, za), V(fx + halfW, yb, zb), V(fx - halfW, yb, zb), bedCol * 1.05, wallMat)
                // Side cheeks anchored into terrain
                for s: Float in [-1, 1] {
                    let sx = fx + s * (halfW + 0.08)
                    let dropA = min(ya - 0.14, ground(P(sx, za)) - 0.12)
                    let dropB = min(yb - 0.14, ground(P(sx, zb)) - 0.12)
                    let a = V(sx, ya + 0.14, za), b = V(sx, yb + 0.14, zb)
                    let c0 = V(sx, dropA, za), d0 = V(sx, dropB, zb)
                    if s > 0 { quad(c0, d0, b, a, wallCol, wallMat) }
                    else { quad(d0, c0, a, b, wallCol, wallMat) }
                    // Top coping lip of cheek
                    let innerX = fx + s * halfW
                    if s > 0 {
                        quad(V(innerX, ya + 0.14, za), V(sx, ya + 0.14, za), V(sx, yb + 0.14, zb), V(innerX, yb + 0.14, zb), capCol * 0.95, capMat)
                    } else {
                        quad(V(sx, ya + 0.14, za), V(innerX, ya + 0.14, za), V(innerX, yb + 0.14, zb), V(sx, yb + 0.14, zb), capCol * 0.95, capMat)
                    }
                }
            }
        }

        // 4. East spillway weir & stepped chute (余水吐) carrying excess overflow cleanly into the upper stream
        do {
            let spZ = c.y
            let x0 = c.x + inH.x - 0.04  // -5.89
            let x1: Float = -1.35        // enters upper stream west waterline cleanly
            let steps = 6
            let halfW: Float = 0.44
            for k in 0..<steps {
                let t0 = Float(k) / Float(steps)
                let t1 = Float(k + 1) / Float(steps)
                let xa = x0 + (x1 - x0) * t0
                let xb = x0 + (x1 - x0) * t1
                let ya = Waterworks.Site.fullWaterY * (1 - t0) + (-0.02) * t0
                let yb = Waterworks.Site.fullWaterY * (1 - t1) + (-0.02) * t1
                // Stepped stone/concrete bed
                quad(V(xa, ya, spZ - halfW), V(xb, yb, spZ - halfW), V(xb, yb, spZ + halfW), V(xa, ya, spZ + halfW), wallCol * 0.85, capMat)
                // Side retaining curbs
                for s: Float in [-1, 1] {
                    let sz = spZ + s * (halfW + 0.09)
                    box(V((xa + xb) * 0.5, (ya + yb) * 0.5 + 0.09, sz), V((xb - xa) + 0.04, 0.24, 0.18), wallCol, wallMat)
                }
            }
        }

        // 5. South sluice gate (斜樋 / 樋門) & settling/division basin (分水槽)
        let sx = Waterworks.Site.sluicePos.x
        let sz = Waterworks.Site.sluicePos.y
        let canalZ = Waterworks.Site.canalZ
        let canalBedY: Float = 0.57
        let canalWallTopY: Float = 0.75

        // Continuous sluice throat floor connecting pond inner south bank to the main terrace canal
        box(V(sx, canalBedY - 0.02, (canalZ + (c.y - inH.y)) * 0.5),
            V(0.76, 0.10, abs((c.y - inH.y) - canalZ) + 0.34), bedCol * 1.1, isEarthen ? 19 : capMat)

        // Headwall piers flanking the sluice outlet
        for s: Float in [-1, 1] {
            box(V(sx + s * 0.42, (crestY + canalBedY) * 0.5, sz + 0.16), V(0.24, crestY - canalBedY + 0.12, 0.68), wallCol * 0.94, capMat)
        }
        // Sluice lintel / gate mechanism
        if stage.rawValue <= 2 {
            // Timber sluice gate & stop-boards (木樋・角落し)
            box(V(sx, crestY + 0.04, sz + 0.12), V(1.12, 0.11, 0.16), timberCol, 2)
            box(V(sx, bedY + 0.22, sz + 0.16), V(0.60, 0.44, 0.06), timberCol * 0.85, 2)
            for s: Float in [-1, 1] {
                rod(V(sx + s * 0.16, bedY + 0.2, sz + 0.12), V(sx + s * 0.16, crestY + 0.34, sz + 0.12), 0.026, 0.024, timberCol * 0.75, 2, 6)
            }
        } else {
            // Modern steel sluice frame, threaded stem, and circular handwheel
            box(V(sx, crestY + 0.05, sz + 0.12), V(1.08, 0.10, 0.18), wallCol * 1.06, 3)
            box(V(sx, bedY + 0.22, sz + 0.16), V(0.62, 0.46, 0.05), ironCol, 7)
            rod(V(sx, bedY + 0.35, sz + 0.14), V(sx, crestY + 0.54, sz + 0.14), 0.024, 0.024, ironCol, 7, 8)
            // Handwheel rim
            let wheelY = crestY + 0.54
            let wheelC = V(sx, wheelY, sz + 0.14)
            let wheelR: Float = 0.18
            for k in 0..<10 {
                let a0 = Float(k) * tau / 10
                let a1 = Float(k + 1) * tau / 10
                rod(wheelC + V(cos(a0) * wheelR, 0, sin(a0) * wheelR),
                    wheelC + V(cos(a1) * wheelR, 0, sin(a1) * wheelR), 0.018, 0.018, redWheelCol, 7, 6)
            }
            rod(wheelC - east * wheelR, wheelC + east * wheelR, 0.014, 0.014, redWheelCol, 7, 6)
            rod(wheelC - south * wheelR, wheelC + south * wheelR, 0.014, 0.014, redWheelCol, 7, 6)
        }

        // 6. Distribution Canals (農業用水路)
        // Helper: U-shaped open canal segment grounded cleanly into terrain
        func canalSegment(_ a: P, _ b: P, halfInner: Float = 0.24, wallThick: Float = 0.11) {
            let d = b - a
            let len = length(d)
            guard len > 0.05 else { return }
            let dir2 = d / len
            let side = P(-dir2.y, dir2.x)
            let mid = (a + b) * 0.5
            let yaw = atan2(dir2.x, dir2.y)
            pose(V(mid.x, 0, mid.y), yaw)
            let bedCenterY = canalBedY - 0.04
            let wallH = canalWallTopY - bedCenterY + 0.12
            // Floor slab
            box(V(0, bedCenterY, 0), V((halfInner + wallThick) * 2, 0.10, len + 0.06), bedCol * 1.1, isEarthen ? 19 : capMat)
            // Left and right canal walls
            let cWallMat: Float = isEarthen ? 2 : capMat
            let cWallCol: V = isEarthen ? timberCol * 0.92 : wallCol
            for s: Float in [-1, 1] {
                box(V(s * (halfInner + wallThick * 0.5), bedCenterY + wallH * 0.5, 0),
                    V(wallThick, wallH, len + 0.04), cWallCol, cWallMat)
            }
            // Small diversion turnouts (分水口) / foot-slabs spaced naturally along the canal
            let count = Int(len / 5.5)
            for k in 1...max(1, count) where count > 0 {
                let zOff = -len * 0.5 + Float(k) * (len / Float(count + 1))
                box(V(0, canalWallTopY + 0.025, zOff), V((halfInner + wallThick) * 2 + 0.14, 0.055, 0.56),
                    isEarthen ? timberCol : capCol * 1.04, isEarthen ? 2 : capMat)
            }
            _ = side
            pose()
        }

        let westX = Waterworks.Site.canalWestX(for: stage)
        let eastX = Waterworks.Site.canalEastX
        let southEndZ = Waterworks.Site.canalSouthEndZ

        // Main east-west terrace canal along z = 28.60 (behind north lots, clear of all buildings/paths)
        canalSegment(P(westX, canalZ), P(eastX, canalZ))
        // South feeder branch along upper west bank terrace (x = -3.45, z = 28.60 -> 22.8)
        canalSegment(P(eastX, canalZ), P(eastX, southEndZ))
        // Corner junction masonry cap at (eastX, canalZ)
        box(V(eastX, canalBedY + 0.06, canalZ), V(0.76, 0.20, 0.76), wallCol, capMat)

        // Small farm turnout notches facing south toward north-row lots (x = -8, -17, -26)
        for tx: Float in [-8.4, -15.8, -24.5] where tx >= westX + 0.6 {
            box(V(tx, canalBedY + 0.07, canalZ - 0.34), V(0.46, 0.18, 0.34), isEarthen ? timberCol : wallCol * 0.92, isEarthen ? 2 : capMat)
        }
    }

    // Dynamic water surfaces (pond water at exact fill level, flowing canal ribbon,
    // catchment ditch inflow, and spillway overflow cascade). Uses dedicated material 304.
    func waterworksWater(_ world: World) {
        let spec = world.waterworksSpec
        guard spec.active else { return }
        let stage = spec.stage
        let fill = world.pondFillRatio
        let c = Waterworks.Site.pondCenter
        let inH = Waterworks.Site.pondInnerHalf
        let floorH = P(inH.x - 0.50, inH.y - 0.36)
        let waterY = Waterworks.Site.waterY(fill: fill)

        pose()

        // 1. Pond water surface (expands outward along trapezoidal inner embankment as fill rises!)
        // Shown whenever usable water remains (reservoir.pondStored > 1e-6); vanishes cleanly when empty.
        if world.reservoir.pondStored > 1e-6 {
            let t = sat((waterY - Waterworks.Site.bedY) / max(0.01, Waterworks.Site.crestY - Waterworks.Site.bedY))
            let hx = floorH.x + (inH.x - floorH.x) * t + 0.04
            let hz = floorH.y + (inH.y - floorH.y) * t + 0.04
            // Authentic agricultural pond water tint: rich olive-teal when earthen, clearer blue-teal when lined
            let deepCol: V = stage == .earthen ? rgb(0x1f473c) : (stage == .masonry ? rgb(0x1a4444) : rgb(0x18434e))
            let shallowCol: V = stage == .earthen ? rgb(0x3c5c46) : rgb(0x2e5b5c)
            let nx = 14, nz = 7
            let baseIdx = start
            for iz in 0...nz {
                let vz = Float(iz) / Float(nz) * 2 - 1
                let pz = c.y + vz * hz
                for ix in 0...nx {
                    let vx = Float(ix) / Float(nx) * 2 - 1
                    let px = c.x + vx * hx
                    let edge = min(1 - abs(vx), 1 - abs(vz))
                    let depthFactor = sat(edge * 2.2) * (0.35 + 0.65 * fill)
                    let col = shallowCol + (deepCol - shallowCol) * depthFactor
                    // m = 304.0: calm pond water, ao channel carries depthFactor
                    add(V(px, waterY, pz), up, col, 304.0, 0, depthFactor)
                }
            }
            let stride = UInt32(nx + 1)
            for iz in 0..<nz {
                for ix in 0..<nx {
                    let a = baseIdx + UInt32(iz) * stride + UInt32(ix)
                    face(a, a + 1, a + 1 + stride, a + stride)
                }
            }
        }

        // 2. Catchment inflow trickles down the north hillside ditches (deep blue-teal gentle channel flow)
        // and aerates ONLY at the steep inner-bank plunge into the current pond waterline.
        let inflowActive = world.rain || (world.atmosphere?.pondRain ?? 0) > 1e-5 || (world.atmosphere?.pondSlope ?? 0) > 1e-5
        if inflowActive {
            let centerCol = rgb(0x16424c)
            let edgeCol = rgb(0x285960)
            let tFill = sat((waterY - Waterworks.Site.bedY) / max(0.01, Waterworks.Site.crestY - Waterworks.Site.bedY))
            let zRim: Float = c.y + inH.y
            let zToe: Float = c.y + floorH.y + 0.05
            let zWaterEdge: Float = (world.reservoir.pondStored > 1e-6)
                ? (zToe + (zRim - zToe) * tFill - 0.04)
                : zToe
            let yWaterTarget: Float = (world.reservoir.pondStored > 1e-6)
                ? (waterY - 0.015)
                : (Waterworks.Site.bedY + 0.04)
            let rimY: Float = Waterworks.Site.crestY - 0.02
            let hw: Float = 0.20
            for dx: Float in [-1.55, 1.55] {
                let fx = c.x + dx
                let zStart: Float = 32.50
                var pts: [(z: Float, y: Float, flow: Float)] = []
                let hillSteps = 4
                for k in 0...hillSteps {
                    let t = Float(k) / Float(hillSteps)
                    let z = zStart + (zRim - zStart) * t
                    let y = (k == hillSteps) ? rimY : max(rimY + 0.04, ground(P(fx, z)) + 0.12)
                    // Gentle hillside run stays below foam threshold (flow = 0.36); lip starts accelerating (0.55)
                    let f: Float = (k == hillSteps) ? 0.55 : 0.36
                    pts.append((z, y, f))
                }
                // Steep inner-bank plunge into the pond surface gets localized splash-in foam (flow = 0.88)
                pts.append((zWaterEdge, yWaterTarget, 0.88))
                for k in 0..<(pts.count - 1) {
                    let za = pts[k].z, ya = pts[k].y, fa = pts[k].flow
                    let zb = pts[k + 1].z, yb = pts[k + 1].y, fb = pts[k + 1].flow
                    let n = normalize(V(0, za - zb, yb - ya))
                    // 3-column ribbon (left edge -> deep center -> right edge) shows channel depth & current
                    let k0 = start
                    add(V(fx - hw, ya, za), n, edgeCol, 304.0, fa, 0.25)
                    add(V(fx, ya + 0.004, za), n, centerCol, 304.0, fa, 0.78)
                    add(V(fx + hw, ya, za), n, edgeCol, 304.0, fa, 0.25)
                    add(V(fx - hw, yb, zb), n, edgeCol, 304.0, fb, 0.25)
                    add(V(fx, yb + 0.004, zb), n, centerCol, 304.0, fb, 0.78)
                    add(V(fx + hw, yb, zb), n, edgeCol, 304.0, fb, 0.25)
                    face(k0, k0 + 1, k0 + 4, k0 + 3)
                    face(k0 + 1, k0 + 2, k0 + 5, k0 + 4)
                }
            }
        }

        // 3. East spillway overflow cascade ONLY when water is actually spilling over the weir.
        // Weir crest flows smoothly teal; stepped drops aerate into localized lacy whitewater into the upper stream.
        let spilling = (world.atmosphere?.pondSpill ?? 0) > 1e-6
        if spilling {
            let spZ = c.y
            let x0 = c.x + inH.x - 0.10
            let x1: Float = -1.30
            let steps = 6
            let hw: Float = 0.38
            let spCol = rgb(0x225460)
            for k in 0..<steps {
                let t0 = Float(k) / Float(steps)
                let t1 = Float(k + 1) / Float(steps)
                let xa = x0 + (x1 - x0) * t0
                let xb = x0 + (x1 - x0) * t1
                let ya = (Waterworks.Site.fullWaterY + 0.02) * (1 - t0) + 0.01 * t0
                let yb = (Waterworks.Site.fullWaterY + 0.02) * (1 - t1) + 0.01 * t1
                let n = normalize(V(ya - yb, xb - xa, 0))
                let fa: Float = (k == 0) ? 0.48 : 0.86
                let fb: Float = 0.88
                let k0 = start
                add(V(xa, ya, spZ - hw), n, spCol, 304.0, fa, 0.45)
                add(V(xb, yb, spZ - hw), n, spCol, 304.0, fb, 0.45)
                add(V(xb, yb, spZ + hw), n, spCol, 304.0, fb, 0.45)
                add(V(xa, ya, spZ + hw), n, spCol, 304.0, fa, 0.45)
                face(k0, k0 + 1, k0 + 2, k0 + 3)
            }
        }

        // 4. Distribution canal water ribbon (deeper & actively flowing when releasing; shallow residual when pond has water; dry when empty)
        let releasing = (world.atmosphere?.pondRelease ?? 0) > 1e-6
        if releasing || fill > 0.10 {
            let canalZ = Waterworks.Site.canalZ
            let westX = Waterworks.Site.canalWestX(for: stage)
            let eastX = Waterworks.Site.canalEastX
            let southEndZ = Waterworks.Site.canalSouthEndZ
            let levelY: Float = releasing ? 0.695 : (0.615 + 0.045 * fill)
            let hw: Float = 0.23
            let flowVal: Float = releasing ? 0.48 : 0.08
            let flowCol = releasing ? rgb(0x255360) : rgb(0x20474b)
            let depthA: Float = releasing ? 0.55 : 0.26

            func ribbon(_ x0: Float, _ z0: Float, _ x1: Float, _ z1: Float) {
                let k0 = start
                add(V(x0, levelY, z0), up, flowCol, 304.0, flowVal, depthA)
                add(V(x1, levelY, z0), up, flowCol, 304.0, flowVal, depthA)
                add(V(x1, levelY, z1), up, flowCol, 304.0, flowVal, depthA)
                add(V(x0, levelY, z1), up, flowCol, 304.0, flowVal, depthA)
                face(k0, k0 + 1, k0 + 2, k0 + 3)
            }
            // Main east-west terrace canal water
            ribbon(westX, canalZ - hw, eastX + hw, canalZ + hw)
            // South feeder canal water
            ribbon(eastX - hw, southEndZ, eastX + hw, canalZ - hw)
            // Short sluice throat connecting pond embankment to canal
            ribbon(Waterworks.Site.sluicePos.x - 0.24, canalZ + hw, Waterworks.Site.sluicePos.x + 0.24, c.y - inH.y + 0.22)
        }
    }
}

extension Waterworks.Site {
    // Observation camera presets for inspecting the pond water surface, gauge, spillway, and canal
    // cleanly from south of the northern cedar rim (z < 32.4).
    static let observeCameras: [Camera] = [
        Camera(center: V(-7.8, 0.92, 29.8), yaw: -1.35, pitch: 0.44, radius: 9.2),
        Camera(center: V(-7.6, 0.92, 29.8), yaw: 1.18, pitch: 0.36, radius: 6.8),
        Camera(center: V(-6.4, 0.88, 27.6), yaw: 0.92, pitch: 0.44, radius: 8.6)
    ]
}
