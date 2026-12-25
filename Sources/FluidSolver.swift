import Foundation
import Metal
import simd

/// GPU 256x256 virtual-pipe shallow-water solver and dynamic river/waterfall surface renderer.
/// Zero-cost when a world has no terrain sculpting; engages immediately on first sculpt or
/// when loading a sculpted world (warm-starting directly from persisted RiverFluidState).
final class FluidSolver {
    static let gridSize = 256
    static let tileEdge = 8
    static let tilesPerAxis = gridSize / tileEdge // 32
    static let tileCount = tilesPerAxis * tilesPerAxis // 1024

    struct Params {
        var dt: Float
        var dx: Float
        var gravity: Float
        var damping: Float
        var rain: Float
        var riverFlow: Float
        var tide: Float
        var coastal: Float
        var time: Float
        var wetDecay: Float
        var foamDecay: Float
        var active: Float
    }

    private let device: MTLDevice
    private let fluxPipe: MTLComputePipelineState
    private let integratePipe: MTLComputePipelineState
    private let surfacePipe: MTLRenderPipelineState
    private let sprayPipe: MTLRenderPipelineState
    private let motesPipe: MTLRenderPipelineState

    private let terrainTex: MTLTexture     // rg32Float: (bedHeight, sculptDelta)
    private let depthTex: [MTLTexture]     // r32Float ping-pong
    private let fluxTex: [MTLTexture]      // rgba32Float ping-pong
    private let stateTex: [MTLTexture]     // rgba16Float ping-pong: (vx, vz, foam, wet)
    let infoTex: MTLTexture                // rgba16Float: (depth, wet, sculptDelta, foam)
    let fallbackInfo: MTLTexture           // 1x1 zero texture when fluid is inactive

    private let tileIndices: MTLBuffer
    private let tileIndexCount: Int

    private var ping = 0
    private var syncedWorldSeed: UInt64?
    private var syncedSculptRev = -1
    private var syncedCraterCount = -1
    private var syncedCoastal: Bool?
    private var lastSimTick = -1
    private var initialized = false
    private var activeTileMask = [Bool](repeating: true, count: tileCount)

    var isActive: Bool { initialized }

    init(_ device: MTLDevice, _ library: MTLLibrary) throws {
        self.device = device
        guard let fluxFn = library.makeFunction(name: "fluidFluxCS"),
              let intFn = library.makeFunction(name: "fluidIntegrateCS"),
              let surfVS = library.makeFunction(name: "fluidVS"),
              let surfFS = library.makeFunction(name: "fluidFS"),
              let sprayVS = library.makeFunction(name: "fluidSprayVS"),
              let sprayFS = library.makeFunction(name: "fluidSprayFS"),
              let motesVS = library.makeFunction(name: "sunMotesVS"),
              let motesFS = library.makeFunction(name: "sunMotesFS") else {
            throw NSError(domain: "Satoyama.Fluid", code: 1,
                          userInfo: [NSLocalizedDescriptionKey: "Missing Metal Fluid shaders"])
        }
        fluxPipe = try device.makeComputePipelineState(function: fluxFn)
        integratePipe = try device.makeComputePipelineState(function: intFn)

        let surfDesc = MTLRenderPipelineDescriptor()
        surfDesc.vertexFunction = surfVS
        surfDesc.fragmentFunction = surfFS
        surfDesc.colorAttachments[0].pixelFormat = .rgba16Float
        surfDesc.depthAttachmentPixelFormat = .depth32Float
        surfacePipe = try device.makeRenderPipelineState(descriptor: surfDesc)

        let sprayDesc = MTLRenderPipelineDescriptor()
        sprayDesc.vertexFunction = sprayVS
        sprayDesc.fragmentFunction = sprayFS
        sprayDesc.colorAttachments[0].pixelFormat = .rgba16Float
        sprayDesc.colorAttachments[0].isBlendingEnabled = true
        sprayDesc.colorAttachments[0].sourceRGBBlendFactor = .sourceAlpha
        sprayDesc.colorAttachments[0].destinationRGBBlendFactor = .oneMinusSourceAlpha
        sprayDesc.colorAttachments[0].rgbBlendOperation = .add
        sprayDesc.colorAttachments[0].sourceAlphaBlendFactor = .zero
        sprayDesc.colorAttachments[0].destinationAlphaBlendFactor = .one
        sprayDesc.colorAttachments[0].alphaBlendOperation = .add
        sprayDesc.depthAttachmentPixelFormat = .depth32Float
        sprayPipe = try device.makeRenderPipelineState(descriptor: sprayDesc)

        let motesDesc = MTLRenderPipelineDescriptor()
        motesDesc.vertexFunction = motesVS
        motesDesc.fragmentFunction = motesFS
        motesDesc.colorAttachments[0].pixelFormat = .rgba16Float
        motesDesc.colorAttachments[0].isBlendingEnabled = true
        motesDesc.colorAttachments[0].sourceRGBBlendFactor = .sourceAlpha
        motesDesc.colorAttachments[0].destinationRGBBlendFactor = .one
        motesDesc.colorAttachments[0].rgbBlendOperation = .add
        motesDesc.colorAttachments[0].sourceAlphaBlendFactor = .zero
        motesDesc.colorAttachments[0].destinationAlphaBlendFactor = .one
        motesDesc.colorAttachments[0].alphaBlendOperation = .add
        motesDesc.depthAttachmentPixelFormat = .depth32Float
        motesPipe = try device.makeRenderPipelineState(descriptor: motesDesc)

        func makeTex(_ format: MTLPixelFormat, _ size: Int = Self.gridSize, shared: Bool = false) throws -> MTLTexture {
            let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: format, width: size, height: size, mipmapped: false)
            d.storageMode = shared ? .shared : .private
            d.usage = shared ? [.shaderRead] : [.shaderRead, .shaderWrite]
            guard let t = device.makeTexture(descriptor: d) else { throw CocoaError(.coderValueNotFound) }
            return t
        }

        terrainTex = try makeTex(.rg32Float, shared: false)
        depthTex = [try makeTex(.r32Float), try makeTex(.r32Float)]
        fluxTex = [try makeTex(.rgba32Float), try makeTex(.rgba32Float)]
        stateTex = [try makeTex(.rgba16Float), try makeTex(.rgba16Float)]
        infoTex = try makeTex(.rgba16Float)

        let fallback = try makeTex(.rgba16Float, 1, shared: true)
        let zeroHalf: [UInt16] = [0, 0, 0, 0]
        zeroHalf.withUnsafeBytes {
            fallback.replace(region: MTLRegionMake2D(0, 0, 1, 1), mipmapLevel: 0,
                             withBytes: $0.baseAddress!, bytesPerRow: 8)
        }
        fallbackInfo = fallback

        // Index buffer for one 8x8 quad tile (9x9 vertices).
        let edge = Self.tileEdge
        var ix = [UInt16]()
        ix.reserveCapacity(edge * edge * 6)
        for row in 0..<edge {
            for col in 0..<edge {
                let a = UInt16(row * (edge + 1) + col)
                let b = a + UInt16(edge + 1)
                ix.append(contentsOf: [a, b, a + 1, b, b + 1, a + 1])
            }
        }
        guard let buf = device.makeBuffer(bytes: ix, length: ix.count * 2) else {
            throw CocoaError(.coderValueNotFound)
        }
        tileIndices = buf
        tileIndexCount = ix.count
    }

    func reset() {
        initialized = false
        syncedWorldSeed = nil
        syncedSculptRev = -1
        syncedCraterCount = -1
        syncedCoastal = nil
        lastSimTick = -1
    }

    /// Synchronizes terrain heightfield and advances the 256x256 GPU shallow-water solver.
    /// Returns true when the dynamic fluid layer is active and should be rendered.
    @discardableResult
    func update(_ cmd: MTLCommandBuffer, _ world: World, substeps: Int = 6) -> Bool {
        guard let sculpt = world.terrainSculpt, !world.setting.volcano else {
            if initialized { reset() }
            return false
        }

        let cratersCount = world.impactCraters?.count ?? 0
        let worldSwitched = syncedWorldSeed != world.setting.seed
            || syncedCoastal != world.setting.coastline
            || !initialized
            || (lastSimTick >= 0 && world.tick < lastSimTick)
            || (lastSimTick >= 0 && world.tick - lastSimTick > 40)

        let terrainChanged = worldSwitched
            || syncedSculptRev != sculpt.revision
            || syncedCraterCount != cratersCount

        if terrainChanged {
            guard uploadTerrain(cmd, world, sculpt) else { return initialized }
            syncedSculptRev = sculpt.revision
            syncedCraterCount = cratersCount
        }

        var stepsToRun = max(1, min(16, substeps))
        if worldSwitched {
            guard uploadInitialFluid(cmd, world, sculpt) else { return false }
            syncedWorldSeed = world.setting.seed
            syncedCoastal = world.setting.coastline
            initialized = true
            stepsToRun = max(stepsToRun, 14)
        }
        lastSimTick = world.tick

        guard let compute = cmd.makeComputeCommandEncoder() else { return initialized }
        let groups = MTLSize(width: Self.gridSize / 16, height: Self.gridSize / 16, depth: 1)
        let threads = MTLSize(width: 16, height: 16, depth: 1)

        var params = Params(
            dt: 0.024,
            dx: 0.25,
            gravity: 9.81,
            damping: 0.962,
            rain: world.rain ? 1.0 : 0.0,
            riverFlow: max(0.6, min(2.2, Float(world.atmosphere?.river ?? 1.2))),
            tide: world.tide,
            coastal: world.setting.coastline ? 1.0 : 0.0,
            time: world.seconds,
            wetDecay: 0.026,
            foamDecay: 0.55,
            active: 1.0
        )

        for _ in 0..<stepsToRun {
            let src = ping
            let dst = 1 - ping

            compute.setComputePipelineState(fluxPipe)
            compute.setTexture(terrainTex, index: 0)
            compute.setTexture(depthTex[src], index: 1)
            compute.setTexture(fluxTex[src], index: 2)
            compute.setTexture(fluxTex[dst], index: 3)
            compute.setBytes(&params, length: MemoryLayout<Params>.stride, index: 0)
            compute.dispatchThreadgroups(groups, threadsPerThreadgroup: threads)

            compute.setComputePipelineState(integratePipe)
            compute.setTexture(terrainTex, index: 0)
            compute.setTexture(depthTex[src], index: 1)
            compute.setTexture(fluxTex[dst], index: 2)
            compute.setTexture(stateTex[src], index: 3)
            compute.setTexture(depthTex[dst], index: 4)
            compute.setTexture(stateTex[dst], index: 5)
            compute.setTexture(infoTex, index: 6)
            compute.setBytes(&params, length: MemoryLayout<Params>.stride, index: 0)
            compute.dispatchThreadgroups(groups, threadsPerThreadgroup: threads)

            ping = dst
        }
        compute.endEncoding()
        return true
    }

    private func stageCopy<T>(_ cmd: MTLCommandBuffer, _ data: [T], format: MTLPixelFormat, into target: MTLTexture) -> Bool {
        let n = Self.gridSize
        let desc = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: format, width: n, height: n, mipmapped: false)
        desc.storageMode = .shared
        desc.usage = .shaderRead
        guard let staging = device.makeTexture(descriptor: desc) else { return false }
        data.withUnsafeBytes { raw in
            staging.replace(region: MTLRegionMake2D(0, 0, n, n), mipmapLevel: 0,
                            withBytes: raw.baseAddress!, bytesPerRow: n * MemoryLayout<T>.stride)
        }
        guard let blit = cmd.makeBlitCommandEncoder() else { return false }
        blit.copy(from: staging, sourceSlice: 0, sourceLevel: 0,
                  sourceOrigin: MTLOrigin(x: 0, y: 0, z: 0),
                  sourceSize: MTLSize(width: n, height: n, depth: 1),
                  to: target, destinationSlice: 0, destinationLevel: 0,
                  destinationOrigin: MTLOrigin(x: 0, y: 0, z: 0))
        blit.endEncoding()
        return true
    }

    private func uploadTerrain(_ cmd: MTLCommandBuffer, _ world: World, _ sculpt: TerrainSculpt) -> Bool {
        let n = Self.gridSize
        let dx: Float = 64.0 / Float(n)
        let deltas = sculpt.denseGrid()
        var rg = [SIMD2<Float>](repeating: .zero, count: n * n)
        let coastal = world.setting.coastline
        for gz in 0..<n {
            let pz = -32.0 + (Float(gz) + 0.5) * dx
            let row = gz * n
            for gx in 0..<n {
                let px = -32.0 + (Float(gx) + 0.5) * dx
                let p = P(px, pz)
                let base = coastal ? beach(p) : ground(p)
                let crater = world.impactDisplacement(p)
                let edgeFade = 1 - smooth(30.4, 31.8, max(abs(px), abs(pz)))
                let d = deltas[row + gx] * edgeFade
                rg[row + gx] = SIMD2<Float>(base + crater + d, d)
            }
        }
        return stageCopy(cmd, rg, format: .rg32Float, into: terrainTex)
    }

    private func uploadInitialFluid(_ cmd: MTLCommandBuffer, _ world: World, _ sculpt: TerrainSculpt) -> Bool {
        let n = Self.gridSize
        let dx: Float = 64.0 / Float(n)

        var depthData = [Float](repeating: 0, count: n * n)
        var fluxData = [SIMD4<Float>](repeating: .zero, count: n * n)
        var stateData = [SIMD4<Float16>](repeating: .zero, count: n * n)

        let fluid = sculpt.fluid
        for gz in 0..<n {
            let pz = -32.0 + (Float(gz) + 0.5) * dx
            let row = gz * n
            for gx in 0..<n {
                let px = -32.0 + (Float(gx) + 0.5) * dx
                let p = P(px, pz)
                let h = max(0, fluid.sampleDepth(at: p))
                depthData[row + gx] = h
                let vel = fluid.sampleVelocity(at: p)
                let wet: Float = h > 0.003 ? 1.0 : (world.rain ? 0.45 : 0.0)
                stateData[row + gx] = SIMD4<Float16>(Float16(vel.x), Float16(vel.y), 0, Float16(wet))
                if h > 0.005 {
                    let qx = vel.x * h * dx
                    let qz = vel.y * h * dx
                    fluxData[row + gx] = SIMD4<Float>(max(0, -qx), max(0, qx), max(0, -qz), max(0, qz))
                }
            }
        }

        ping = 0
        guard stageCopy(cmd, depthData, format: .r32Float, into: depthTex[0]),
              stageCopy(cmd, fluxData, format: .rgba32Float, into: fluxTex[0]),
              stageCopy(cmd, stateData, format: .rgba16Float, into: stateTex[0]) else {
            return false
        }
        return true
    }

    func draw(_ encoder: MTLRenderCommandEncoder, _ view: ViewCone,
              _ readDepth: MTLDepthStencilState, _ lessDepth: MTLDepthStencilState) {
        guard initialized else { return }
        var visible = [UInt16]()
        visible.reserveCapacity(256)
        let tileWorld: Float = 2.0
        for tz in 0..<Self.tilesPerAxis {
            let cz = -32.0 + (Float(tz) + 0.5) * tileWorld
            for tx in 0..<Self.tilesPerAxis {
                let cx = -32.0 + (Float(tx) + 0.5) * tileWorld
                let d = V(cx, 0, cz) - view.eye
                if view.sees(d, dot(d, view.direction), 2.8) {
                    visible.append(UInt16(tz * Self.tilesPerAxis + tx))
                }
            }
        }
        guard !visible.isEmpty else { return }

        encoder.setRenderPipelineState(surfacePipe)
        encoder.setDepthStencilState(lessDepth)
        visible.withUnsafeBytes {
            encoder.setVertexBytes($0.baseAddress!, length: $0.count, index: 0)
        }
        encoder.setVertexTexture(terrainTex, index: 0)
        encoder.setVertexTexture(depthTex[ping], index: 1)
        encoder.setVertexTexture(stateTex[ping], index: 2)
        encoder.setFragmentTexture(terrainTex, index: 29)
        encoder.setFragmentTexture(depthTex[ping], index: 30)
        encoder.drawIndexedPrimitives(
            type: .triangle,
            indexCount: tileIndexCount,
            indexType: .uint16,
            indexBuffer: tileIndices,
            indexBufferOffset: 0,
            instanceCount: visible.count
        )

        // Draw dynamic waterfall mist plumes & crisp breach spray droplets without overwriting depth.
        encoder.setRenderPipelineState(sprayPipe)
        encoder.setDepthStencilState(readDepth)
        encoder.setVertexTexture(terrainTex, index: 0)
        encoder.setVertexTexture(depthTex[ping], index: 1)
        encoder.setVertexTexture(stateTex[ping], index: 2)
        encoder.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4, instanceCount: 64 * 64 * 3)
        encoder.setDepthStencilState(lessDepth)
    }

    func drawSunMotes(_ encoder: MTLRenderCommandEncoder,
                      _ readDepth: MTLDepthStencilState, _ lessDepth: MTLDepthStencilState) {
        encoder.setRenderPipelineState(motesPipe)
        encoder.setDepthStencilState(readDepth)
        encoder.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4, instanceCount: 16 * 8 * 16)
        encoder.setDepthStencilState(lessDepth)
    }
}
