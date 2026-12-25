import Foundation
import simd

enum SculptMode: Int, Codable, CaseIterable, Equatable {
    case dig = 1
    case raise = 2
    case smooth = 3

    var title: String {
        switch self {
        case .dig: return "掘る"
        case .raise: return "盛る"
        case .smooth: return "ならす"
        }
    }

    var cliName: String {
        switch self {
        case .dig: return "dig"
        case .raise: return "raise"
        case .smooth: return "smooth"
        }
    }

    init?(cliName: String) {
        switch cliName.lowercased() {
        case "dig", "carve": self = .dig
        case "raise", "mound": self = .raise
        case "smooth", "level": self = .smooth
        default: return nil
        }
    }

    var symbol: String {
        switch self {
        case .dig: return "arrow.down.to.line"
        case .raise: return "arrow.up.to.line"
        case .smooth: return "waveform.path"
        }
    }

    var hint: String {
        switch self {
        case .dig: return "ドラッグして地面や川岸を掘る（右クリック / Esc で終了）"
        case .raise: return "ドラッグして砂利や土を盛る（右クリック / Esc で終了）"
        case .smooth: return "ドラッグして段差や斜面をならす（右クリック / Esc で終了）"
        }
    }

    var menuTag: Int { 380 + rawValue }

    static func menuTool(_ tag: Int) -> Self? {
        allCases.first { $0.menuTag == tag }
    }
}

struct SculptOp: Codable, Equatable {
    static let minRadius: Float = 0.6
    static let maxRadius: Float = 5.0
    static let minStrength: Float = 0.15
    static let maxStrength: Float = 1.5
    static let maxSegmentLength: Float = 16.0
    static let domainLimit: Float = 30.8

    let mode: SculptMode
    let from: P
    let to: P
    let radius: Float
    let strength: Float

    init(mode: SculptMode, from: P, to: P, radius: Float = 1.8, strength: Float = 0.75) {
        self.mode = mode
        self.from = from
        self.to = to
        self.radius = radius
        self.strength = strength
    }

    var valid: Bool {
        from.x.isFinite && from.y.isFinite && to.x.isFinite && to.y.isFinite
            && radius.isFinite && strength.isFinite
            && abs(from.x) <= Self.domainLimit && abs(from.y) <= Self.domainLimit
            && abs(to.x) <= Self.domainLimit && abs(to.y) <= Self.domainLimit
            && (Self.minRadius...Self.maxRadius).contains(radius)
            && (Self.minStrength...Self.maxStrength).contains(strength)
            && distance(from, to) <= Self.maxSegmentLength
    }

    var clamped: SculptOp {
        let f = simd_clamp(from, P(repeating: -Self.domainLimit), P(repeating: Self.domainLimit))
        var t = simd_clamp(to, P(repeating: -Self.domainLimit), P(repeating: Self.domainLimit))
        let delta = t - f
        let len = length(delta)
        if len > Self.maxSegmentLength {
            t = f + (delta / len) * Self.maxSegmentLength
        }
        return SculptOp(
            mode: mode,
            from: f,
            to: t,
            radius: max(Self.minRadius, min(Self.maxRadius, radius)),
            strength: max(Self.minStrength, min(Self.maxStrength, strength))
        )
    }

    /// Splits a stroke segment into one or more valid segments each within `maxSegmentLength`
    /// so long drags or CLI paths reach the exact target endpoint.
    static func segments(mode: SculptMode, from: P, to: P,
                         radius: Float = 1.8, strength: Float = 0.75) -> [SculptOp] {
        guard from.x.isFinite && from.y.isFinite && to.x.isFinite && to.y.isFinite,
              radius.isFinite && strength.isFinite else { return [] }
        let f = simd_clamp(from, P(repeating: -Self.domainLimit), P(repeating: Self.domainLimit))
        let t = simd_clamp(to, P(repeating: -Self.domainLimit), P(repeating: Self.domainLimit))
        let r = max(Self.minRadius, min(Self.maxRadius, radius))
        let s = max(Self.minStrength, min(Self.maxStrength, strength))
        let delta = t - f
        let len = length(delta)
        if len <= Self.maxSegmentLength {
            return [SculptOp(mode: mode, from: f, to: t, radius: r, strength: s)]
        }
        let count = max(2, Int(ceil(len / Self.maxSegmentLength)))
        var out: [SculptOp] = []
        out.reserveCapacity(count)
        var prev = f
        for step in 1...count {
            let next = step == count ? t : (f + delta * (Float(step) / Float(count)))
            out.append(SculptOp(mode: mode, from: prev, to: next, radius: r, strength: s))
            prev = next
        }
        return out
    }
}

/// Real-time aggregated fluid acoustics for spatial babbling stream, rapid chatter,
/// and waterfall roar synthesis.
struct FluidAcousticMetrics: Equatable {
    var streamEnergy: Float = 0
    var streamPan: Float = 0
    var rapidEnergy: Float = 0
    var waterfallEnergy: Float = 0
    var waterfallPan: Float = 0
    var proximity: Float = 0.35
}

/// Sparse 8x8 block of little-endian quantized Int16 / UInt16 values.
struct SculptTile: Codable, Equatable {
    static let edge = 8
    static let count = edge * edge
    static let byteCount = count * 2

    let key: UInt16
    var values: Data

    var valid: Bool { values.count == Self.byteCount }
}

/// Deterministic 96x96 virtual-pipe shallow-water state over [-32, 32] m.
/// Stored as sparse 8x8 tiles so snapshots and Mac/iOS sync remain compact
/// and bit-exact across platforms.
struct RiverFluidState: Codable, Equatable {
    static let gridSize = 96
    static let tilesPerAxis = gridSize / SculptTile.edge // 12
    static let halfExtent: Float = 32.0
    static let cellSize: Float = (halfExtent * 2.0) / Float(gridSize) // 0.666667 m
    static let depthScale: Float = 8000.0 // 0.125 mm per unit, range [0, 8.19 m]
    static let fluxScale: Float = 2000.0  // 0.0005 m^2/s per unit, range [-16.38, +16.38]
    static let maxDepth: Float = 8.0
    static let maxFlux: Float = 12.0

    var depthTiles: [SculptTile] = []
    var fluxXTiles: [SculptTile] = []
    var fluxZTiles: [SculptTile] = []
    var steps: Int = 0

    var isValid: Bool {
        (0...(Int.max / 2)).contains(steps) && checkTiles(depthTiles) && checkTiles(fluxXTiles) && checkTiles(fluxZTiles)
    }

    private func checkTiles(_ list: [SculptTile]) -> Bool {
        let maxKey = UInt16(Self.tilesPerAxis * Self.tilesPerAxis)
        var prev: Int = -1
        for tile in list {
            guard tile.key < maxKey, Int(tile.key) > prev, tile.valid else { return false }
            prev = Int(tile.key)
        }
        return true
    }

    static func cellCenter(_ gx: Int, _ gz: Int) -> P {
        let x = -halfExtent + (Float(gx) + 0.5) * cellSize
        let z = -halfExtent + (Float(gz) + 0.5) * cellSize
        return P(x, z)
    }

    func decodeDepth() -> [Float] {
        var out = [Float](repeating: 0, count: Self.gridSize * Self.gridSize)
        let inv: Float = 1.0 / Self.depthScale
        for tile in depthTiles where tile.valid {
            let tx = Int(tile.key) % Self.tilesPerAxis
            let tz = Int(tile.key) / Self.tilesPerAxis
            tile.values.withUnsafeBytes { raw in
                for ly in 0..<SculptTile.edge {
                    let row = (tz * SculptTile.edge + ly) * Self.gridSize + tx * SculptTile.edge
                    for lx in 0..<SculptTile.edge {
                        let lo = raw[(ly * SculptTile.edge + lx) * 2]
                        let hi = raw[(ly * SculptTile.edge + lx) * 2 + 1]
                        let bits = UInt16(lo) | (UInt16(hi) << 8)
                        out[row + lx] = Float(bits) * inv
                    }
                }
            }
        }
        return out
    }

    func decodeFluxX() -> [Float] { decodeSigned(fluxXTiles) }
    func decodeFluxZ() -> [Float] { decodeSigned(fluxZTiles) }

    private func decodeSigned(_ tiles: [SculptTile]) -> [Float] {
        var out = [Float](repeating: 0, count: Self.gridSize * Self.gridSize)
        let inv: Float = 1.0 / Self.fluxScale
        for tile in tiles where tile.valid {
            let tx = Int(tile.key) % Self.tilesPerAxis
            let tz = Int(tile.key) / Self.tilesPerAxis
            tile.values.withUnsafeBytes { raw in
                for ly in 0..<SculptTile.edge {
                    let row = (tz * SculptTile.edge + ly) * Self.gridSize + tx * SculptTile.edge
                    for lx in 0..<SculptTile.edge {
                        let lo = raw[(ly * SculptTile.edge + lx) * 2]
                        let hi = raw[(ly * SculptTile.edge + lx) * 2 + 1]
                        let bits = Int16(bitPattern: UInt16(lo) | (UInt16(hi) << 8))
                        out[row + lx] = Float(bits) * inv
                    }
                }
            }
        }
        return out
    }

    private static func encodeDepth(_ grid: [Float]) -> [SculptTile] {
        var tiles: [SculptTile] = []
        var bytes = [UInt8](repeating: 0, count: SculptTile.byteCount)
        for tz in 0..<tilesPerAxis {
            for tx in 0..<tilesPerAxis {
                var nonZero = false
                for ly in 0..<SculptTile.edge {
                    let row = (tz * SculptTile.edge + ly) * gridSize + tx * SculptTile.edge
                    for lx in 0..<SculptTile.edge {
                        let v = grid[row + lx]
                        let clamped = v.isFinite ? max(0, min(maxDepth, v)) : 0
                        let q = UInt16(min(Float(UInt16.max), (clamped * depthScale).rounded()))
                        if q > 0 { nonZero = true }
                        let o = (ly * SculptTile.edge + lx) * 2
                        bytes[o] = UInt8(q & 0xff)
                        bytes[o + 1] = UInt8(q >> 8)
                    }
                }
                if nonZero {
                    let key = UInt16(tz * tilesPerAxis + tx)
                    tiles.append(SculptTile(key: key, values: Data(bytes)))
                }
            }
        }
        return tiles
    }

    private static func encodeSigned(_ grid: [Float]) -> [SculptTile] {
        var tiles: [SculptTile] = []
        var bytes = [UInt8](repeating: 0, count: SculptTile.byteCount)
        for tz in 0..<tilesPerAxis {
            for tx in 0..<tilesPerAxis {
                var nonZero = false
                for ly in 0..<SculptTile.edge {
                    let row = (tz * SculptTile.edge + ly) * gridSize + tx * SculptTile.edge
                    for lx in 0..<SculptTile.edge {
                        let v = grid[row + lx]
                        let clamped = v.isFinite ? max(-maxFlux, min(maxFlux, v)) : 0
                        let q = Int16(max(Float(Int16.min + 1), min(Float(Int16.max), (clamped * fluxScale).rounded())))
                        if q != 0 { nonZero = true }
                        let bits = UInt16(bitPattern: q)
                        let o = (ly * SculptTile.edge + lx) * 2
                        bytes[o] = UInt8(bits & 0xff)
                        bytes[o + 1] = UInt8(bits >> 8)
                    }
                }
                if nonZero {
                    let key = UInt16(tz * tilesPerAxis + tx)
                    tiles.append(SculptTile(key: key, values: Data(bytes)))
                }
            }
        }
        return tiles
    }

    func sampleDepth(at p: P) -> Float {
        let fx = (p.x + Self.halfExtent) / Self.cellSize - 0.5
        let fz = (p.y + Self.halfExtent) / Self.cellSize - 0.5
        let x0 = Int(floor(fx))
        let z0 = Int(floor(fz))
        let tx = max(0, min(1, fx - Float(x0)))
        let tz = max(0, min(1, fz - Float(z0)))
        func fetch(_ gx: Int, _ gz: Int) -> Float {
            guard gx >= 0, gx < Self.gridSize, gz >= 0, gz < Self.gridSize else { return 0 }
            let key = UInt16((gz / SculptTile.edge) * Self.tilesPerAxis + (gx / SculptTile.edge))
            guard let tile = findTile(depthTiles, key: key), tile.valid else { return 0 }
            let o = ((gz % SculptTile.edge) * SculptTile.edge + (gx % SculptTile.edge)) * 2
            let bits = tile.values.withUnsafeBytes { (raw: UnsafeRawBufferPointer) -> UInt16 in
                UInt16(raw[o]) | (UInt16(raw[o + 1]) << 8)
            }
            return Float(bits) / Self.depthScale
        }
        let d00 = fetch(x0, z0)
        let d10 = fetch(x0 + 1, z0)
        let d01 = fetch(x0, z0 + 1)
        let d11 = fetch(x0 + 1, z0 + 1)
        return (d00 * (1 - tx) + d10 * tx) * (1 - tz) + (d01 * (1 - tx) + d11 * tx) * tz
    }

    func sampleVelocity(at p: P) -> P {
        let gx = max(0, min(Self.gridSize - 1, Int(floor((p.x + Self.halfExtent) / Self.cellSize))))
        let gz = max(0, min(Self.gridSize - 1, Int(floor((p.y + Self.halfExtent) / Self.cellSize))))
        let h = sampleDepth(at: p)
        guard h > 0.008 else { return .zero }
        func fetchSigned(_ list: [SculptTile], _ x: Int, _ z: Int) -> Float {
            guard x >= 0, x < Self.gridSize, z >= 0, z < Self.gridSize else { return 0 }
            let key = UInt16((z / SculptTile.edge) * Self.tilesPerAxis + (x / SculptTile.edge))
            guard let tile = findTile(list, key: key), tile.valid else { return 0 }
            let o = ((z % SculptTile.edge) * SculptTile.edge + (x % SculptTile.edge)) * 2
            let bits = tile.values.withUnsafeBytes { (raw: UnsafeRawBufferPointer) -> Int16 in
                Int16(bitPattern: UInt16(raw[o]) | (UInt16(raw[o + 1]) << 8))
            }
            return Float(bits) / Self.fluxScale
        }
        let qx = 0.5 * (fetchSigned(fluxXTiles, max(0, gx - 1), gz) + fetchSigned(fluxXTiles, gx, gz))
        let qz = 0.5 * (fetchSigned(fluxZTiles, gx, max(0, gz - 1)) + fetchSigned(fluxZTiles, gx, gz))
        let denom = max(0.06, h)
        return P(max(-6, min(6, qx / denom)), max(-6, min(6, qz / denom)))
    }

    private func findTile(_ list: [SculptTile], key: UInt16) -> SculptTile? {
        var lo = 0
        var hi = list.count - 1
        while lo <= hi {
            let mid = (lo + hi) >> 1
            let k = list[mid].key
            if k == key { return list[mid] }
            if k < key { lo = mid + 1 } else { hi = mid - 1 }
        }
        return nil
    }

    func hasDepthExceeding(_ threshold: Float, minX: Float, maxX: Float, minZ: Float, maxZ: Float) -> Bool {
        guard !depthTiles.isEmpty else { return false }
        let gx0 = max(0, min(Self.gridSize - 1, Int(floor((minX + Self.halfExtent) / Self.cellSize))))
        let gx1 = max(0, min(Self.gridSize - 1, Int(floor((maxX + Self.halfExtent) / Self.cellSize))))
        let gz0 = max(0, min(Self.gridSize - 1, Int(floor((minZ + Self.halfExtent) / Self.cellSize))))
        let gz1 = max(0, min(Self.gridSize - 1, Int(floor((maxZ + Self.halfExtent) / Self.cellSize))))
        let tx0 = gx0 / SculptTile.edge, tx1 = gx1 / SculptTile.edge
        let tz0 = gz0 / SculptTile.edge, tz1 = gz1 / SculptTile.edge
        let rawThreshold = UInt16(min(Float(UInt16.max), (threshold * Self.depthScale).rounded(.down)))
        for tz in tz0...tz1 {
            for tx in tx0...tx1 {
                let key = UInt16(tz * Self.tilesPerAxis + tx)
                guard let tile = findTile(depthTiles, key: key), tile.valid else { continue }
                let lx0 = max(0, gx0 - tx * SculptTile.edge)
                let lx1 = min(SculptTile.edge - 1, gx1 - tx * SculptTile.edge)
                let ly0 = max(0, gz0 - tz * SculptTile.edge)
                let ly1 = min(SculptTile.edge - 1, gz1 - tz * SculptTile.edge)
                let hit = tile.values.withUnsafeBytes { (raw: UnsafeRawBufferPointer) -> Bool in
                    for ly in ly0...ly1 {
                        for lx in lx0...lx1 {
                            let o = (ly * SculptTile.edge + lx) * 2
                            let bits = UInt16(raw[o]) | (UInt16(raw[o + 1]) << 8)
                            if bits > rawThreshold { return true }
                        }
                    }
                    return false
                }
                if hit { return true }
            }
        }
        return false
    }

    func vegetationWetHash(minX: Float, maxX: Float, minZ: Float, maxZ: Float, threshold: Float = 0.08) -> Int {
        guard !depthTiles.isEmpty else { return 0 }
        let gx0 = max(0, min(Self.gridSize - 1, Int(floor((minX + Self.halfExtent) / Self.cellSize))))
        let gx1 = max(0, min(Self.gridSize - 1, Int(floor((maxX + Self.halfExtent) / Self.cellSize))))
        let gz0 = max(0, min(Self.gridSize - 1, Int(floor((minZ + Self.halfExtent) / Self.cellSize))))
        let gz1 = max(0, min(Self.gridSize - 1, Int(floor((maxZ + Self.halfExtent) / Self.cellSize))))
        let tx0 = gx0 / SculptTile.edge, tx1 = gx1 / SculptTile.edge
        let tz0 = gz0 / SculptTile.edge, tz1 = gz1 / SculptTile.edge
        let rawThreshold = UInt16(min(Float(UInt16.max), (threshold * Self.depthScale).rounded(.down)))
        var h: UInt64 = 14695981039346656037
        for tz in tz0...tz1 {
            for tx in tx0...tx1 {
                let key = UInt16(tz * Self.tilesPerAxis + tx)
                guard let tile = findTile(depthTiles, key: key), tile.valid else { continue }
                let lx0 = max(0, gx0 - tx * SculptTile.edge)
                let lx1 = min(SculptTile.edge - 1, gx1 - tx * SculptTile.edge)
                let ly0 = max(0, gz0 - tz * SculptTile.edge)
                let ly1 = min(SculptTile.edge - 1, gz1 - tz * SculptTile.edge)
                tile.values.withUnsafeBytes { (raw: UnsafeRawBufferPointer) in
                    for ly in ly0...ly1 {
                        for lx in lx0...lx1 {
                            let o = (ly * SculptTile.edge + lx) * 2
                            let bits = UInt16(raw[o]) | (UInt16(raw[o + 1]) << 8)
                            if bits > rawThreshold {
                                let cell = UInt64((tz * SculptTile.edge + ly) * Self.gridSize + (tx * SculptTile.edge + lx))
                                h = (h ^ (cell &+ 1)) &* 1099511628211
                            }
                        }
                    }
                }
            }
        }
        return Int(truncatingIfNeeded: h)
    }

    static func initial(bed: (P) -> Float, coastal: Bool, tide: Float) -> RiverFluidState {
        let n = gridSize
        var h = [Float](repeating: 0, count: n * n)
        let qx = [Float](repeating: 0, count: n * n)
        var qz = [Float](repeating: 0, count: n * n)
        for gz in 0..<n {
            for gx in 0..<n {
                let p = cellCenter(gx, gz)
                let b = bed(p)
                let idx = gz * n + gx
                // Natural river slopes gently from +0.06 m at north mouth to 0/tide at south.
                let slopeHead: Float = 0.06 * sat((p.y + 30.0) / 60.0)
                let baseLevel: Float = coastal && p.y < -29.5
                    ? tide * (1 - smooth(-34, -29.5, p.y))
                    : slopeHead
                if bank(p) < 2.6 || (coastal && p.y < -30.0) {
                    let depth = max(0, baseLevel - b)
                    if depth > 0.002 {
                        h[idx] = depth
                        qz[idx] = -0.35 * depth
                    }
                }
            }
        }
        return RiverFluidState(
            depthTiles: encodeDepth(h),
            fluxXTiles: encodeSigned(qx),
            fluxZTiles: encodeSigned(qz),
            steps: 0
        )
    }

    mutating func step(bed: (P) -> Float, coastal: Bool, tide: Float, rain: Bool,
                       riverFlow: Float, substeps: Int) {
        guard substeps > 0 else { return }
        let n = Self.gridSize
        let dx = Self.cellSize
        let dt: Float = 0.045
        let gravity: Float = 9.81
        let damping: Float = 1.0 / (1.0 + 1.35 * dt)
        let rainAdd: Float = rain ? 0.0018 * dt : 0
        let discharge = max(0.35, min(2.2, riverFlow))

        var b = [Float](repeating: 0, count: n * n)
        for gz in 0..<n {
            for gx in 0..<n {
                let v = bed(Self.cellCenter(gx, gz))
                b[gz * n + gx] = v.isFinite ? v : 0
            }
        }
        var h = decodeDepth()
        var qx = decodeSigned(fluxXTiles)
        var qz = decodeSigned(fluxZTiles)
        var nextH = h

        for _ in 0..<substeps {
            // 1. Upstream headwater inflow & rain contribution.
            for gz in 0..<n {
                let pz = -Self.halfExtent + (Float(gz) + 0.5) * dx
                for gx in 0..<n {
                    let idx = gz * n + gx
                    let px = -Self.halfExtent + (Float(gx) + 0.5) * dx
                    let p = P(px, pz)
                    if rainAdd > 0 && abs(px) < 30.2 && abs(pz) < 30.2 {
                        h[idx] = min(Self.maxDepth, h[idx] + rainAdd)
                    }
                    // North river headwater feeder (z in [28.5, 31.4]): sustains continuous flow
                    // and builds realistic head behind any user-raised dam or waterfall weir.
                    if pz >= 28.5 && pz <= 31.4 && bank(p) < 2.25 {
                        let targetSurface = max(b[idx] + 0.24, 0.08 + 0.04 * discharge)
                        let maxHead = min(b[idx] + 0.65, 1.05)
                        let currentSurface = b[idx] + h[idx]
                        if currentSurface < targetSurface {
                            let add = min(maxHead - currentSurface, (targetSurface - currentSurface) * 0.35 + 0.018 * discharge * dt)
                            h[idx] = max(0, min(Self.maxDepth, h[idx] + max(0, add)))
                        }
                    }
                    // South outlet drains cleanly to bay/valley datum.
                    if pz <= -30.5 && (bank(p) < 3.4 || coastal) {
                        let outLevel: Float = coastal ? tide : 0.0
                        let target = max(0, outLevel - b[idx])
                        h[idx] += (target - h[idx]) * 0.42
                    }
                }
            }

            // 2. Update pipe fluxes qx (between gx and gx+1) and qz (between gz and gz+1).
            for gz in 0..<n {
                let row = gz * n
                for gx in 0..<n {
                    let idx = row + gx
                    let h0 = h[idx]
                    let eta0 = b[idx] + h0
                    if gx + 1 < n {
                        let rIdx = idx + 1
                        let h1 = h[rIdx]
                        if h0 > 0.0005 || h1 > 0.0005 {
                            let eta1 = b[rIdx] + h1
                            let hFace = max(0, max(eta0, eta1) - max(b[idx], b[rIdx]))
                            let grad = (eta0 - eta1) / dx
                            var f = (qx[idx] + dt * gravity * hFace * grad) * damping
                            let limit = 0.45 * (dx / dt) * max(h0, h1)
                            f = max(-limit, min(limit, f))
                            qx[idx] = f.isFinite ? f : 0
                        } else {
                            qx[idx] = 0
                        }
                    } else {
                        qx[idx] = 0
                    }
                    if gz + 1 < n {
                        let uIdx = idx + n
                        let h1 = h[uIdx]
                        if h0 > 0.0005 || h1 > 0.0005 {
                            let eta1 = b[uIdx] + h1
                            let hFace = max(0, max(eta0, eta1) - max(b[idx], b[uIdx]))
                            let grad = (eta0 - eta1) / dx
                            var f = (qz[idx] + dt * gravity * hFace * grad) * damping
                            let limit = 0.45 * (dx / dt) * max(h0, h1)
                            f = max(-limit, min(limit, f))
                            qz[idx] = f.isFinite ? f : 0
                        } else {
                            qz[idx] = 0
                        }
                    } else {
                        qz[idx] = 0
                    }
                }
            }

            // 3. Positivity-preserving outflow scaling (guarantees h >= 0 everywhere).
            var scale = [Float](repeating: 1, count: n * n)
            for gz in 0..<n {
                let row = gz * n
                for gx in 0..<n {
                    let idx = row + gx
                    var outSum: Float = 0
                    if gx + 1 < n && qx[idx] > 0 { outSum += qx[idx] }
                    if gx > 0 && qx[idx - 1] < 0 { outSum -= qx[idx - 1] }
                    if gz + 1 < n && qz[idx] > 0 { outSum += qz[idx] }
                    if gz > 0 && qz[idx - n] < 0 { outSum -= qz[idx - n] }
                    if outSum > 1e-6 {
                        let maxOut = (h[idx] * dx) / dt
                        if outSum > maxOut {
                            scale[idx] = max(0, maxOut / outSum)
                        }
                    }
                }
            }
            for gz in 0..<n {
                let row = gz * n
                for gx in 0..<n {
                    let idx = row + gx
                    if gx + 1 < n {
                        let f = qx[idx]
                        qx[idx] = f >= 0 ? f * scale[idx] : f * scale[idx + 1]
                    }
                    if gz + 1 < n {
                        let f = qz[idx]
                        qz[idx] = f >= 0 ? f * scale[idx] : f * scale[idx + n]
                    }
                }
            }

            // 4. Integrate depths and apply clean open perimeter absorption.
            let invDx = dt / dx
            for gz in 0..<n {
                let row = gz * n
                for gx in 0..<n {
                    let idx = row + gx
                    var net: Float = 0
                    if gx + 1 < n { net -= qx[idx] }
                    if gx > 0 { net += qx[idx - 1] }
                    if gz + 1 < n { net -= qz[idx] }
                    if gz > 0 { net += qz[idx - n] }
                    var d = h[idx] + net * invDx
                    if !d.isFinite || d < 0.00001 { d = 0 }
                    // Open perimeter edge absorbs water cleanly so nothing piles up at diorama wall.
                    if gx == 0 || gx == n - 1 || gz == 0 || gz == n - 1 {
                        d *= 0.65
                    }
                    // Gentle seepage only on thin dry-land film when not raining.
                    if !rain && d > 0 && d < 0.004 {
                        d = max(0, d - 0.0008 * dt)
                    }
                    nextH[idx] = min(Self.maxDepth, d)
                }
            }
            h = nextH
            if steps < Int.max / 2 { steps += 1 }
        }

        depthTiles = Self.encodeDepth(h)
        fluxXTiles = Self.encodeSigned(qx)
        fluxZTiles = Self.encodeSigned(qz)
    }
}

/// Short-lived dust/pebble/splash particle burst spawned by a sculpt stroke.
struct SculptBurst: Codable, Equatable {
    static let lifetimeTicks = 16
    let tick: Int
    let p: P
    let mode: SculptMode
    let radius: Float
    let wet: Bool
}

/// Persistent terrain sculpt heightfield (256x256 sparse 8x8 tiles over [-32, 32] m)
/// coupled with the deterministic shallow-water fluid state.
struct TerrainSculpt: Codable, Equatable {
    static let gridSize = 256
    static let tilesPerAxis = gridSize / SculptTile.edge // 32
    static let halfExtent: Float = 32.0
    static let pitch: Float = (halfExtent * 2.0) / Float(gridSize) // 0.25 m
    static let heightScale: Float = 2000.0 // 0.5 mm precision
    static let minDelta: Float = -3.2
    static let maxDelta: Float = 3.5

    var tiles: [SculptTile] = []
    var fluid: RiverFluidState = RiverFluidState()
    var bursts: [SculptBurst] = []
    var revision: Int = 0

    var isValid: Bool {
        guard (0...(Int.max / 2)).contains(revision), fluid.isValid, bursts.count <= 32 else { return false }
        let maxKey = UInt16(Self.tilesPerAxis * Self.tilesPerAxis)
        var prev = -1
        for tile in tiles {
            guard tile.key < maxKey, Int(tile.key) > prev, tile.valid else { return false }
            prev = Int(tile.key)
        }
        return bursts.allSatisfy {
            $0.tick >= 0 && $0.p.x.isFinite && $0.p.y.isFinite
                && abs($0.p.x) <= SculptOp.domainLimit + 1 && abs($0.p.y) <= SculptOp.domainLimit + 1
                && $0.radius.isFinite && $0.radius > 0 && $0.radius <= SculptOp.maxRadius
        }
    }

    private func findTileIndex(key: UInt16) -> Int? {
        var lo = 0
        var hi = tiles.count - 1
        while lo <= hi {
            let mid = (lo + hi) >> 1
            let k = tiles[mid].key
            if k == key { return mid }
            if k < key { lo = mid + 1 } else { hi = mid - 1 }
        }
        return nil
    }

    func cellDelta(_ gx: Int, _ gz: Int) -> Float {
        guard gx >= 0, gx < Self.gridSize, gz >= 0, gz < Self.gridSize else { return 0 }
        let key = UInt16((gz / SculptTile.edge) * Self.tilesPerAxis + (gx / SculptTile.edge))
        guard let idx = findTileIndex(key: key) else { return 0 }
        let tile = tiles[idx]
        guard tile.valid else { return 0 }
        let o = ((gz % SculptTile.edge) * SculptTile.edge + (gx % SculptTile.edge)) * 2
        let bits = tile.values.withUnsafeBytes { (raw: UnsafeRawBufferPointer) -> Int16 in
            Int16(bitPattern: UInt16(raw[o]) | (UInt16(raw[o + 1]) << 8))
        }
        return Float(bits) / Self.heightScale
    }

    /// Bilinear terrain height delta in metres. Fades cleanly to 0 near domain edges.
    func displacement(at p: P) -> Float {
        let edge = max(abs(p.x), abs(p.y))
        guard edge < Self.halfExtent, !tiles.isEmpty else { return 0 }
        let fx = (p.x + Self.halfExtent) / Self.pitch - 0.5
        let fz = (p.y + Self.halfExtent) / Self.pitch - 0.5
        let x0 = Int(floor(fx))
        let z0 = Int(floor(fz))
        let tx = max(0, min(1, fx - Float(x0)))
        let tz = max(0, min(1, fz - Float(z0)))
        let h00 = cellDelta(x0, z0)
        let h10 = cellDelta(x0 + 1, z0)
        let h01 = cellDelta(x0, z0 + 1)
        let h11 = cellDelta(x0 + 1, z0 + 1)
        let raw = (h00 * (1 - tx) + h10 * tx) * (1 - tz) + (h01 * (1 - tx) + h11 * tx) * tz
        let fade = 1 - smooth(30.4, 31.8, edge)
        return raw * fade
    }

    func hasDisplacementExceeding(_ threshold: Float, minX: Float, maxX: Float, minZ: Float, maxZ: Float) -> Bool {
        guard !tiles.isEmpty else { return false }
        let gx0 = max(0, min(Self.gridSize - 1, Int(floor((minX + Self.halfExtent) / Self.pitch))))
        let gx1 = max(0, min(Self.gridSize - 1, Int(floor((maxX + Self.halfExtent) / Self.pitch))))
        let gz0 = max(0, min(Self.gridSize - 1, Int(floor((minZ + Self.halfExtent) / Self.pitch))))
        let gz1 = max(0, min(Self.gridSize - 1, Int(floor((maxZ + Self.halfExtent) / Self.pitch))))
        let tx0 = gx0 / SculptTile.edge, tx1 = gx1 / SculptTile.edge
        let tz0 = gz0 / SculptTile.edge, tz1 = gz1 / SculptTile.edge
        let inv: Float = 1.0 / Self.heightScale
        for tz in tz0...tz1 {
            for tx in tx0...tx1 {
                let key = UInt16(tz * Self.tilesPerAxis + tx)
                guard let idx = findTileIndex(key: key) else { continue }
                let tile = tiles[idx]
                guard tile.valid else { continue }
                let lx0 = max(0, gx0 - tx * SculptTile.edge)
                let lx1 = min(SculptTile.edge - 1, gx1 - tx * SculptTile.edge)
                let ly0 = max(0, gz0 - tz * SculptTile.edge)
                let ly1 = min(SculptTile.edge - 1, gz1 - tz * SculptTile.edge)
                let hit = tile.values.withUnsafeBytes { (raw: UnsafeRawBufferPointer) -> Bool in
                    for ly in ly0...ly1 {
                        let pz = -Self.halfExtent + (Float(tz * SculptTile.edge + ly) + 0.5) * Self.pitch
                        for lx in lx0...lx1 {
                            let o = (ly * SculptTile.edge + lx) * 2
                            let bits = Int16(bitPattern: UInt16(raw[o]) | (UInt16(raw[o + 1]) << 8))
                            let v = abs(Float(bits) * inv)
                            if v <= threshold { continue }
                            let px = -Self.halfExtent + (Float(tx * SculptTile.edge + lx) + 0.5) * Self.pitch
                            let fade = 1 - smooth(30.4, 31.8, max(abs(px), abs(pz)))
                            if v * fade > threshold { return true }
                        }
                    }
                    return false
                }
                if hit { return true }
            }
        }
        return false
    }

    func denseGrid() -> [Float] {
        var grid = [Float](repeating: 0, count: Self.gridSize * Self.gridSize)
        let inv: Float = 1.0 / Self.heightScale
        for tile in tiles where tile.valid {
            let tx = Int(tile.key) % Self.tilesPerAxis
            let tz = Int(tile.key) / Self.tilesPerAxis
            tile.values.withUnsafeBytes { raw in
                for ly in 0..<SculptTile.edge {
                    let row = (tz * SculptTile.edge + ly) * Self.gridSize + tx * SculptTile.edge
                    for lx in 0..<SculptTile.edge {
                        let o = (ly * SculptTile.edge + lx) * 2
                        let bits = Int16(bitPattern: UInt16(raw[o]) | (UInt16(raw[o + 1]) << 8))
                        grid[row + lx] = Float(bits) * inv
                    }
                }
            }
        }
        return grid
    }

    private mutating func storeGrid(_ grid: [Float]) {
        var result: [SculptTile] = []
        var bytes = [UInt8](repeating: 0, count: SculptTile.byteCount)
        for tz in 0..<Self.tilesPerAxis {
            for tx in 0..<Self.tilesPerAxis {
                var nonZero = false
                for ly in 0..<SculptTile.edge {
                    let row = (tz * SculptTile.edge + ly) * Self.gridSize + tx * SculptTile.edge
                    for lx in 0..<SculptTile.edge {
                        let v = grid[row + lx]
                        let clamped = v.isFinite ? max(Self.minDelta, min(Self.maxDelta, v)) : 0
                        let q = Int16(max(Float(Int16.min + 1), min(Float(Int16.max), (clamped * Self.heightScale).rounded())))
                        if q != 0 { nonZero = true }
                        let bits = UInt16(bitPattern: q)
                        let o = (ly * SculptTile.edge + lx) * 2
                        bytes[o] = UInt8(bits & 0xff)
                        bytes[o + 1] = UInt8(bits >> 8)
                    }
                }
                if nonZero {
                    let key = UInt16(tz * Self.tilesPerAxis + tx)
                    result.append(SculptTile(key: key, values: Data(bytes)))
                }
            }
        }
        tiles = result
    }

    mutating func apply(_ op: SculptOp, baseHeight: (P) -> Float) {
        let clamped = op.clamped
        let dist = distance(clamped.from, clamped.to)
        let stepSpacing = max(0.22, clamped.radius * 0.28)
        let stamps = max(1, min(64, Int(ceil(dist / stepSpacing)) + 1))

        let minX = min(clamped.from.x, clamped.to.x) - clamped.radius - Self.pitch
        let maxX = max(clamped.from.x, clamped.to.x) + clamped.radius + Self.pitch
        let minZ = min(clamped.from.y, clamped.to.y) - clamped.radius - Self.pitch
        let maxZ = max(clamped.from.y, clamped.to.y) + clamped.radius + Self.pitch

        let gx0 = max(1, Int(floor((minX + Self.halfExtent) / Self.pitch)))
        let gx1 = min(Self.gridSize - 2, Int(ceil((maxX + Self.halfExtent) / Self.pitch)))
        let gz0 = max(1, Int(floor((minZ + Self.halfExtent) / Self.pitch)))
        let gz1 = min(Self.gridSize - 2, Int(ceil((maxZ + Self.halfExtent) / Self.pitch)))
        guard gx0 <= gx1, gz0 <= gz1 else { return }

        var grid = denseGrid()
        let r2 = clamped.radius * clamped.radius
        let perStampDelta: Float = clamped.strength * 0.16

        if clamped.mode == .smooth {
            // Pre-compute total height in the affected box so smoothing operates on actual elevation.
            var total = [Float](repeating: 0, count: Self.gridSize * Self.gridSize)
            for gz in max(0, gz0 - 1)...min(Self.gridSize - 1, gz1 + 1) {
                let pz = -Self.halfExtent + (Float(gz) + 0.5) * Self.pitch
                for gx in max(0, gx0 - 1)...min(Self.gridSize - 1, gx1 + 1) {
                    let px = -Self.halfExtent + (Float(gx) + 0.5) * Self.pitch
                    let idx = gz * Self.gridSize + gx
                    total[idx] = baseHeight(P(px, pz)) + grid[idx]
                }
            }
            for s in 0..<stamps {
                let u = stamps == 1 ? 0 : Float(s) / Float(stamps - 1)
                let center = clamped.from + (clamped.to - clamped.from) * u
                var nextTotal = total
                for gz in gz0...gz1 {
                    let pz = -Self.halfExtent + (Float(gz) + 0.5) * Self.pitch
                    for gx in gx0...gx1 {
                        let px = -Self.halfExtent + (Float(gx) + 0.5) * Self.pitch
                        let p = P(px, pz)
                        let d2 = distance_squared(p, center)
                        guard d2 < r2 else { continue }
                        let falloff = (1 - d2 / r2)
                        let w = falloff * falloff * min(0.55, clamped.strength * 0.34)
                        let fade = 1 - smooth(29.8, 31.2, max(abs(px), abs(pz)))
                        let idx = gz * Self.gridSize + gx
                        let avg = (
                            total[idx - 1] + total[idx + 1]
                            + total[idx - Self.gridSize] + total[idx + Self.gridSize]
                            + total[idx] * 2
                        ) / 6.0
                        let blended = total[idx] + (avg - total[idx]) * w * fade
                        let base = baseHeight(p)
                        let delta = max(Self.minDelta, min(Self.maxDelta, blended - base))
                        grid[idx] = delta
                        nextTotal[idx] = base + delta
                    }
                }
                total = nextTotal
            }
        } else {
            let sign: Float = clamped.mode == .dig ? -1.0 : 1.0
            for s in 0..<stamps {
                let u = stamps == 1 ? 0 : Float(s) / Float(stamps - 1)
                let center = clamped.from + (clamped.to - clamped.from) * u
                for gz in gz0...gz1 {
                    let pz = -Self.halfExtent + (Float(gz) + 0.5) * Self.pitch
                    for gx in gx0...gx1 {
                        let px = -Self.halfExtent + (Float(gx) + 0.5) * Self.pitch
                        let d2 = distance_squared(P(px, pz), center)
                        guard d2 < r2 else { continue }
                        let falloff = 1 - d2 / r2
                        let kernel = falloff * falloff
                        let fade = 1 - smooth(29.8, 31.2, max(abs(px), abs(pz)))
                        let idx = gz * Self.gridSize + gx
                        let next = grid[idx] + sign * perStampDelta * kernel * fade
                        grid[idx] = max(Self.minDelta, min(Self.maxDelta, next))
                    }
                }
            }
        }

        storeGrid(grid)
        if revision < Int.max / 2 { revision += 1 }
    }
}

extension World {
    static let sculptEventKind = 26

    var hasTerrainSculpt: Bool {
        terrainSculpt != nil
    }

    var hasDeformedTerrain: Bool {
        terrainSculpt != nil || (impactCraters?.isEmpty == false)
    }

    func sculptDisplacement(_ p: P) -> Float {
        terrainSculpt?.displacement(at: p) ?? 0
    }

    func terrainDisplacement(_ p: P) -> Float {
        impactDisplacement(p) + sculptDisplacement(p)
    }

    func terrainGround(_ p: P) -> Float {
        (setting.coastline ? beach(p) : ground(p)) + terrainDisplacement(p)
    }

    func dynamicWaterDepth(_ p: P) -> Float {
        guard let sculpt = terrainSculpt else {
            return max(0, -ground(p) - impactDisplacement(p))
        }
        return sculpt.fluid.sampleDepth(at: p)
    }

    func dynamicWaterVelocity(_ p: P) -> P {
        guard let sculpt = terrainSculpt else {
            return bank(p) < 2.1 ? P(0, -0.37) : .zero
        }
        return sculpt.fluid.sampleVelocity(at: p)
    }

    func dynamicWaterSurface(_ p: P) -> Float {
        terrainGround(p) + dynamicWaterDepth(p)
    }

    func terrainSlope(_ p: P) -> Float {
        let d: Float = 0.25
        let gx = (terrainGround(p + P(d, 0)) - terrainGround(p - P(d, 0))) / (2 * d)
        let gz = (terrainGround(p + P(0, d)) - terrainGround(p - P(0, d))) / (2 * d)
        return hypot(gx, gz)
    }

    func sculptBlocksLot(_ j: Int) -> Bool {
        guard let sculpt = terrainSculpt else { return false }
        let c = site(j)
        // Check every 0.25 m heightfield cell and 0.67 m fluid cell across the 6.3 x 4.72 m house footprint
        // so even a minimum-radius brush digging inside the foundation is never missed.
        let minX = c.x - 3.15, maxX = c.x + 3.15
        let minZ = c.y - 2.36, maxZ = c.y + 2.36
        if sculpt.hasDisplacementExceeding(0.22, minX: minX, maxX: maxX, minZ: minZ, maxZ: maxZ) {
            return true
        }
        if sculpt.fluid.hasDepthExceeding(0.12, minX: minX, maxX: maxX, minZ: minZ, maxZ: maxZ) {
            return true
        }
        return false
    }

    func woodlandSculptKey(for j: Int) -> Int {
        guard let sculpt = terrainSculpt else { return 0 }
        let c = lotCenter(j)
        let w: Float = j < 12 ? 4.01 : 4.5
        let wetHash = sculpt.fluid.vegetationWetHash(minX: c.x - w, maxX: c.x + w, minZ: c.y - 5.0, maxZ: c.y + 5.0)
        return Int(truncatingIfNeeded: (UInt64(bitPattern: Int64(sculpt.revision)) &* 0x9e3779b97f4a7c15) ^ UInt64(bitPattern: Int64(wetHash)))
    }

    func sculptBlocksVegetation(_ p: P) -> Bool {
        guard let sculpt = terrainSculpt else { return false }
        let delta = sculpt.displacement(at: p)
        if delta < -0.14 || abs(delta) > 0.45 { return true }
        if sculpt.fluid.sampleDepth(at: p) > 0.08 { return true }
        return false
    }

    func sculptBlocksWalking(_ p: P) -> Bool {
        guard let sculpt = terrainSculpt else { return false }
        if bridge(p) && hasBridge && !impactBridgeDestroyed && abs(sculpt.displacement(at: p)) < 0.35 {
            return false
        }
        let depth = sculpt.fluid.sampleDepth(at: p)
        if depth > 0.11 { return true }
        let delta = sculpt.displacement(at: p)
        if abs(delta) > 0.18 && terrainSlope(p) > 1.25 { return true }
        return false
    }

    mutating func applySculpt(_ event: Event) {
        guard event.kind == Self.sculptEventKind,
              let op = event.sculpt, op.valid else { return }
        let coastal = setting.coastline
        let currentTide = tide
        let currentRain = rain
        let flow = Float(atmosphere?.river ?? 1.0)
        let craters = impactCraters
        func baseHeight(_ p: P) -> Float {
            var craterShift: Float = 0
            if let craters {
                let edge = max(abs(p.x), abs(p.y))
                if edge < 36 {
                    var bowl: Float = 0
                    var lip: Float = 0
                    for c in craters {
                        let s = c.displacement(at: p)
                        bowl = min(bowl, s)
                        lip = max(lip, s)
                    }
                    craterShift = (bowl < 0 ? bowl : lip) * (1 - smooth(33.5, 36, edge))
                }
            }
            return (coastal ? beach(p) : ground(p)) + craterShift
        }

        var sculpt: TerrainSculpt
        if let existing = terrainSculpt {
            sculpt = existing
        } else {
            sculpt = TerrainSculpt()
            sculpt.fluid = RiverFluidState.initial(bed: baseHeight, coastal: coastal, tide: currentTide)
        }
        sculpt.apply(op, baseHeight: baseHeight)

        // Immediately relax fluid for 2 substeps so depth & flow respond on the very same tick.
        let sculptSnapshot = sculpt
        let fullBed: (P) -> Float = { p in baseHeight(p) + sculptSnapshot.displacement(at: p) }
        sculpt.fluid.step(bed: fullBed, coastal: coastal, tide: currentTide,
                          rain: currentRain, riverFlow: flow, substeps: 2)

        // Record short-lived sculpt burst for dust/pebble/splash visual feedback.
        let wet = sculpt.fluid.sampleDepth(at: op.to) > 0.015
            || sculpt.fluid.sampleDepth(at: op.from) > 0.015
        let burst = SculptBurst(tick: tick, p: op.to, mode: op.mode, radius: op.radius, wet: wet)
        sculpt.bursts.append(burst)
        if sculpt.bursts.count > 24 {
            sculpt.bursts.removeFirst(sculpt.bursts.count - 24)
        }
        terrainSculpt = sculpt

        // Clear any damaged/undercut structures or pending builds on heavily sculpted lots.
        var cleared = false
        for j in lots.indices where sculptBlocksLot(j) {
            if lots[j].use != .vacant || lots[j].work > 0 {
                lots[j].use = .vacant
                lots[j].plan = .vacant
                lots[j].work = 0
                lots[j].renewal = nil
                lots[j].homeSince = nil
                cleared = true
            } else if lots[j].plan != .vacant {
                lots[j].plan = .vacant
            }
        }
        if cleared {
            if lifeStart != nil { updateAddresses(); updateSafety() }
            clearDamagedEntrances()
        }
        keepEntitiesGroundedAndDry()
    }

    mutating func stepTerrainFluid() {
        guard var sculpt = terrainSculpt else { return }
        let coastal = setting.coastline
        let currentTide = tide
        let currentRain = rain
        let flow = Float(atmosphere?.river ?? 1.0)
        let snap = self
        let fullBed: (P) -> Float = { p in snap.terrainGround(p) }
        sculpt.fluid.step(bed: fullBed, coastal: coastal, tide: currentTide,
                          rain: currentRain, riverFlow: flow, substeps: 2)
        let nowTick = tick
        sculpt.bursts.removeAll { nowTick - $0.tick > SculptBurst.lifetimeTicks || nowTick < $0.tick }
        terrainSculpt = sculpt
        keepEntitiesGroundedAndDry()
    }

    /// Lightweight spatial fluid acoustic metrics aggregated from the active shallow-water
    /// state (or baseline stream when unsculpted) to drive real-time babbling brook,
    /// rapid stone-chatter, and waterfall roar synthesis without GPU readback stalls.
    func fluidAcoustics(listenerPos: V, listenerRight: V) -> FluidAcousticMetrics {
        guard !setting.volcano else { return FluidAcousticMetrics() }

        let riverNorm = max(0.35, min(2.0, Float(atmosphere?.river ?? 1.2) / 1.2))
        guard let sculpt = terrainSculpt, !sculpt.fluid.depthTiles.isEmpty else {
            let lz = max(-29.0, min(29.0, listenerPos.z))
            let sx = stream(lz)
            let nearest = V(sx, 0.0, lz)
            let delta = nearest - listenerPos
            let dist = length(delta)
            let atten = 1.0 / (1.0 + dist * dist * 0.045)
            let panRaw: Float = dist > 0.05 ? max(-1, min(1, dot(delta / dist, listenerRight))) : 0
            let pan = panRaw * smooth(0.05, 1.2, dist) * 0.85
            let rapidReach = smooth(-17.5, -15.0, lz) * (1 - smooth(-7.0, -4.5, lz))
            let streamE = min(1.4, (0.48 + 0.25 * riverNorm) * atten)
            let rapidE = min(1.2, (0.14 + 0.52 * rapidReach) * riverNorm * atten)
            let prox = 1.0 / (1.0 + dist * 0.14)
            return FluidAcousticMetrics(
                streamEnergy: streamE,
                streamPan: pan,
                rapidEnergy: rapidE,
                waterfallEnergy: 0,
                waterfallPan: pan,
                proximity: prox
            )
        }

        let fluid = sculpt.fluid
        let n = RiverFluidState.gridSize
        let depths = fluid.decodeDepth()
        let fluxX = fluid.decodeFluxX()
        let fluxZ = fluid.decodeFluxZ()
        let dx = RiverFluidState.cellSize
        let coastal = setting.coastline

        var streamSum: Float = 0
        var streamPanNum: Float = 0
        var rapidSum: Float = 0
        var fallSum: Float = 0
        var fallPanNum: Float = 0
        var nearWeight: Float = 0
        var proxNum: Float = 0

        @inline(__always)
        func bedHeight(_ gx: Int, _ gz: Int) -> Float {
            let cx = max(0, min(n - 1, gx))
            let cz = max(0, min(n - 1, gz))
            let p = RiverFluidState.cellCenter(cx, cz)
            let base = coastal ? beach(p) : ground(p)
            return base + impactDisplacement(p) + sculptDisplacement(p)
        }

        for tile in fluid.depthTiles where tile.valid {
            let tx = Int(tile.key) % RiverFluidState.tilesPerAxis
            let tz = Int(tile.key) / RiverFluidState.tilesPerAxis
            let xStart = tx * SculptTile.edge
            let zStart = tz * SculptTile.edge
            for ly in 0..<SculptTile.edge {
                let gz = zStart + ly
                let row = gz * n
                for lx in 0..<SculptTile.edge {
                    let gx = xStart + lx
                    let idx = row + gx
                    let h = depths[idx]
                    guard h > 0.006 else { continue }

                    let p = RiverFluidState.cellCenter(gx, gz)
                    let b0 = bedHeight(gx, gz)
                    let pos3 = V(p.x, b0 + h, p.y)
                    let delta = pos3 - listenerPos
                    let distSq = length_squared(delta)
                    if distSq > 46.0 * 46.0 { continue }
                    let dist = sqrt(distSq)
                    let atten = 1.0 / (1.0 + distSq * 0.115)
                    let pan: Float = dist > 0.05 ? max(-1, min(1, dot(delta / dist, listenerRight))) * smooth(0.05, 1.0, dist) : 0

                    let qx = 0.5 * ((gx > 0 ? fluxX[idx - 1] : 0) + fluxX[idx])
                    let qz = 0.5 * ((gz > 0 ? fluxZ[idx - n] : 0) + fluxZ[idx])
                    let hEff = max(0.035, h)
                    let vx = max(-5.0, min(5.0, qx / (dx * hEff)))
                    let vz = max(-5.0, min(5.0, qz / (dx * hEff)))
                    let speed = hypot(vx, vz)

                    let bL = bedHeight(gx - 1, gz)
                    let bR = bedHeight(gx + 1, gz)
                    let bB = bedHeight(gx, gz - 1)
                    let bT = bedHeight(gx, gz + 1)
                    let dbx = (bR - bL) / (2.0 * dx)
                    let dbz = (bT - bB) / (2.0 * dx)
                    let slope = hypot(dbx, dbz)
                    let downhill = max(0, -(vx * dbx + vz * dbz))

                    var uphillDrop: Float = 0
                    if gx > 0 && depths[idx - 1] > 0.012 { uphillDrop = max(uphillDrop, bL - b0) }
                    if gx + 1 < n && depths[idx + 1] > 0.012 { uphillDrop = max(uphillDrop, bR - b0) }
                    if gz > 0 && depths[idx - n] > 0.012 { uphillDrop = max(uphillDrop, bB - b0) }
                    if gz + 1 < n && depths[idx + n] > 0.012 { uphillDrop = max(uphillDrop, bT - b0) }

                    let sculptBump = max(0, sculptDisplacement(p))
                    let moundNear = (gx > 0 && depths[idx - 1] < 0.012 ? 1 : 0)
                        + (gx + 1 < n && depths[idx + 1] < 0.012 ? 1 : 0)
                        + (gz > 0 && depths[idx - n] < 0.012 ? 1 : 0)
                        + (gz + 1 < n && depths[idx + n] < 0.012 ? 1 : 0)
                    let edgeChatter: Float = (moundNear > 0 && speed > 0.14) ? (0.28 + 0.45 * smooth(0.02, 0.25, sculptBump)) : 0

                    let depthW = smooth(0.006, 0.12, h)
                    let sContrib = depthW * (0.22 + 1.45 * speed) * atten
                    let rContrib = depthW * (smooth(0.32, 1.35, speed) + edgeChatter * smooth(0.12, 0.65, speed)) * atten
                    // Physical waterfall acoustic power scales with hydraulic potential-energy dissipation:
                    // falling discharge (h * downhill) over steep drops.
                    let fallSlope = smooth(0.18, 0.75, slope)
                    let fallPower = min(0.65, h) * (downhill + 0.35 * speed * smooth(0.08, 0.36, uphillDrop))
                    let fContrib = fallSlope * fallPower * atten

                    streamSum += sContrib
                    streamPanNum += sContrib * pan
                    rapidSum += rContrib
                    fallSum += fContrib
                    fallPanNum += fContrib * pan
                    let pW = (sContrib + fContrib * 2.0)
                    nearWeight += pW
                    proxNum += pW * (1.0 / (1.0 + dist * 0.14))
                }
            }
        }

        let streamEnergy = min(2.5, 2.2 * tanh(streamSum * 0.022 * riverNorm))
        let rapidEnergy = min(2.5, 2.1 * tanh(rapidSum * 0.055 * riverNorm))
        let waterfallEnergy = min(3.0, 2.8 * tanh(fallSum * 0.14 * riverNorm))
        let streamPan = streamSum > 1e-4 ? max(-1, min(1, streamPanNum / streamSum)) : 0
        let waterfallPan = fallSum > 1e-4 ? max(-1, min(1, fallPanNum / fallSum)) : streamPan
        let proximity = nearWeight > 1e-4 ? max(0.08, min(1.0, proxNum / nearWeight)) : 0.25

        return FluidAcousticMetrics(
            streamEnergy: streamEnergy,
            streamPan: streamPan,
            rapidEnergy: rapidEnergy,
            waterfallEnergy: waterfallEnergy,
            waterfallPan: waterfallPan,
            proximity: proximity
        )
    }

    /// Keeps walkers (residents, pets) and terrestrial wildlife safely on dry,
    /// navigable banks whenever terrain sculpting floods or excavates beneath them,
    /// and steers fish away from newly raised dry gravel mounds.
    mutating func keepEntitiesGroundedAndDry() {
        guard terrainSculpt != nil else { return }
        let limit: Float = 30.6
        let angles: [Float] = [0, 0.45, -0.45, 0.9, -0.9, 1.45, -1.45, 2.1, -2.1, 2.7, -2.7, .pi]
        let radii: [Float] = [0.6, 1.2, 2.0, 3.0, 4.4, 6.2]

        for i in people.indices where people[i].passage?.inside != true {
            let pos = people[i].p
            guard sculptBlocksWalking(pos) else { continue }
            var found: P?
            for r in radii where found == nil {
                for a in angles {
                    let cand = pos + P(cos(a), sin(a)) * r
                    guard abs(cand.x) <= limit, abs(cand.y) <= limit else { continue }
                    if !sculptBlocksWalking(cand) && !(impactCraters?.contains(where: { $0.blocksWalking(cand) }) ?? false) {
                        found = cand
                        break
                    }
                }
            }
            if let safe = found {
                people[i].p = safe
                people[i].detour = nil
            }
        }

        for i in ecology.animals.indices {
            let sp = ecology.animals[i].species
            let pos = ecology.animals[i].p
            if sp == .hare || sp == .fox {
                guard sculptBlocksWalking(pos) else { continue }
                for r in radii {
                    var relocated = false
                    for a in angles {
                        let cand = pos + P(cos(a), sin(a)) * r
                        guard abs(cand.x) <= limit, abs(cand.y) <= limit else { continue }
                        if !sculptBlocksWalking(cand) {
                            ecology.animals[i].p = cand
                            relocated = true
                            break
                        }
                    }
                    if relocated { break }
                }
            } else if sp == .fish {
                let depth = dynamicWaterDepth(pos)
                if depth < 0.05 {
                    for r in [0.5, 1.0, 1.8, 2.8, 4.0] as [Float] {
                        var relocated = false
                        for a in angles {
                            let cand = pos + P(cos(a), sin(a)) * r
                            guard abs(cand.x) <= limit, abs(cand.y) <= limit else { continue }
                            if dynamicWaterDepth(cand) >= 0.08 {
                                ecology.animals[i].p = cand
                                relocated = true
                                break
                            }
                        }
                        if relocated { break }
                    }
                }
            }
        }
    }
}
