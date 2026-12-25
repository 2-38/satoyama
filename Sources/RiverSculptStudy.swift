import MetalKit
import simd

/// Headless M4 Max Metal verification, 4K comparative stills, real-time demo video,
/// and GPU frame-time benchmark for Phase 1 (Terrain Sculpting x Shallow-Water Fluid).
func riverSculptStudy(_ renderer: Renderer) throws {
    let args = CommandLine.arguments
    let folder = args.firstIndex(of: "--out").flatMap { args.dropFirst($0 + 1).first } ?? "river-sculpt-study"
    let out = URL(fileURLWithPath: folder, isDirectory: true)
    try FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)

    let region = Region.japan(false)
    let setting = Setting(coastline: true, latitude: region.lat, climate: region.climate, terrain: 1)
    let size = args.contains("--small") ? (1600, 900) : (3840, 2160)

    renderer.region(region, 81)
    renderer.steadyDaylight = true
    renderer.studySunHour = 13.5
    renderer.airborne = false
    renderer.showLandscape = true
    renderer.fluidSubsteps = 8

    func makeVillage(seed: UInt64, ticks: Int = 180) -> Archive {
        var a = Archive(seed: seed, setting: setting, region: region)
        for _ in 0..<ticks { a.forward() }
        return a
    }

    func warmFluid(_ a: Archive, frames: Int = 20) throws {
        let desc = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm, width: 640, height: 360, mipmapped: false)
        desc.storageMode = .private
        desc.usage = [.renderTarget, .shaderRead]
        let tmp = Study.value(renderer.device.makeTexture(descriptor: desc))
        for _ in 0..<frames {
            let cmd = renderer.draw(a.world, tmp)
            cmd.commit()
            cmd.waitUntilCompleted()
            if let error = cmd.error { throw error }
        }
    }

    func shot(_ world: World, _ name: String, camera: Camera, preview: F = .zero, mode: Int = 0) throws {
        renderer.camera = camera
        renderer.preview = preview
        renderer.sculptPreviewMode = mode
        renderer.fraction = 1
        try capture(renderer, world, out.appendingPathComponent(name + ".png").path, size.0, size.1)
    }

    // --- SCENE A: Levee Breach & Live New River Channel (natural shallow sunlit bend) ---
    var sceneA = makeVillage(seed: 201, ticks: 180)
    let leveeZ: Float = 13.0
    let riverAX = stream(leveeZ)
    let basinStart = P(riverAX + 5.2, leveeZ + 1.8)
    let basinEnd = P(riverAX + 5.4, leveeZ - 4.2)
    // Carve a natural sloped side channel behind a grassy/sandy levee, then soften banks.
    for _ in 0..<4 {
        Study.require(sceneA.sculptTerrain(SculptOp(mode: .dig, from: basinStart, to: basinEnd, radius: 2.3, strength: 1.05)))
    }
    for _ in 0..<2 {
        Study.require(sceneA.sculptTerrain(SculptOp(mode: .smooth, from: basinStart, to: basinEnd, radius: 2.8, strength: 0.9)))
    }
    for _ in 0..<25 { sceneA.forward() }

    let camA = Camera.watch(from: V(riverAX + 8.6, 3.6, leveeZ - 6.8), to: V(riverAX + 2.6, 0.0, leveeZ + 0.5))
    renderer.fluid.reset()
    try warmFluid(sceneA, frames: 28)
    try shot(sceneA.world, "01-sceneA-before-levee", camera: camA)

    let breachFrom = P(riverAX + 0.8, leveeZ + 0.6)
    let breachTo = P(riverAX + 5.0, leveeZ - 0.3)
    for step in 0..<6 {
        let u = Float(step) / 5.0
        let pt = breachFrom + (breachTo - breachFrom) * u
        Study.require(sceneA.sculptTerrain(SculptOp(mode: .dig, from: breachFrom, to: breachTo, radius: 1.85, strength: 0.95)))
        sceneA.forward()
        try warmFluid(sceneA, frames: 8)
        if step == 2 {
            try shot(sceneA.world, "02-sceneA-carving-breach", camera: camA,
                     preview: F(V(pt.x, sceneA.world.impactFloor(pt), pt.y), 1.85), mode: SculptMode.dig.rawValue)
        }
    }
    for _ in 0..<24 { sceneA.forward() }
    try warmFluid(sceneA, frames: 32)
    try shot(sceneA.world, "03-sceneA-channel-rushing", camera: camA)
    Study.require(sceneA.world.dynamicWaterDepth(P(riverAX + 5.0, leveeZ - 1.5)) > 0.08, "Scene A channel should be flooded")

    // --- SCENE B: Waterfall Lip Widening (roaring ~0.85m waterfall drop into sunlit emerald plunge pool) ---
    // Positioned right below the brimming north headwater (z = 21.5) so thick continuous discharge
    // cascades immediately off the open right lip into a brimming emerald plunge pool!
    var sceneB = makeVillage(seed: 202, ticks: 140)
    let wfZ: Float = 21.5
    let wfX = stream(wfZ)
    func setupWaterfall(_ a: inout Archive) {
        // Excavate compact downstream plunge pool & outflow apron (z = wfZ - 2.0 .. wfZ - 5.5).
        for _ in 0..<4 {
            Study.require(a.sculptTerrain(SculptOp(mode: .dig, from: P(wfX - 1.8, wfZ - 2.2), to: P(wfX + 1.8, wfZ - 2.2), radius: 2.0, strength: 0.92)))
            Study.require(a.sculptTerrain(SculptOp(mode: .dig, from: P(wfX - 0.8, wfZ - 3.6), to: P(wfX + 0.8, wfZ - 5.2), radius: 2.0, strength: 0.72)))
        }
        // Build rocky weir lip ONLY on the left half (blocking x < wfX + 0.1 up to y ~ +0.40 m),
        // leaving the right half completely open below the +0.20 m headwater surface!
        for _ in 0..<3 {
            Study.require(a.sculptTerrain(SculptOp(mode: .raise, from: P(wfX - 2.0, wfZ + 0.4), to: P(wfX - 0.15, wfZ + 0.4), radius: 1.3, strength: 0.85)))
        }
        for _ in 0..<35 { a.forward() }
    }
    setupWaterfall(&sceneB)

    let camB = Camera.watch(from: V(wfX - 0.9, 1.35, wfZ - 5.4), to: V(wfX + 0.05, -0.22, wfZ + 0.2))
    renderer.fluid.reset()
    try warmFluid(sceneB, frames: 56)
    try shot(sceneB.world, "04-sceneB-narrow-waterfall", camera: camB)

    // Carve left rocky bank beside waterfall to widen the falling sheet in real time!
    for step in 0..<6 {
        let cutX = wfX - 0.10 - Float(step) * 0.34
        Study.require(sceneB.sculptTerrain(SculptOp(mode: .dig, from: P(cutX, wfZ + 1.4), to: P(cutX, wfZ - 1.2), radius: 1.35, strength: 0.95)))
        sceneB.forward()
        try warmFluid(sceneB, frames: 12)
        if step == 2 {
            let pt = P(cutX, wfZ + 0.2)
            try shot(sceneB.world, "05-sceneB-widening-lip", camera: camB,
                     preview: F(V(pt.x, sceneB.world.impactFloor(pt), pt.y), 1.35), mode: SculptMode.dig.rawValue)
        }
    }
    for _ in 0..<24 { sceneB.forward() }
    try warmFluid(sceneB, frames: 42)
    try shot(sceneB.world, "06-sceneB-wide-waterfall", camera: camB)

    // --- SCENE C: Shallow Clear Stream Wet Gravel Mound Splitting Flow ---
    var sceneC = makeVillage(seed: 203, ticks: 140)
    let shZ: Float = 20.5
    let shX = stream(shZ)
    let moundPt = P(shX, shZ)
    func setupShallow(_ a: inout Archive) {
        // Lightly broaden the natural brimming reach (keep bed submerged & flat across full width!).
        Study.require(a.sculptTerrain(SculptOp(mode: .dig, from: P(shX - 1.6, shZ + 2.4), to: P(shX - 1.6, shZ - 2.4), radius: 1.4, strength: 0.35)))
        Study.require(a.sculptTerrain(SculptOp(mode: .dig, from: P(shX + 1.6, shZ + 2.4), to: P(shX + 1.6, shZ - 2.4), radius: 1.4, strength: 0.35)))
        for _ in 0..<25 { a.forward() }
    }
    setupShallow(&sceneC)

    let camC = Camera.watch(from: V(shX + 1.9, 2.35, shZ - 3.3), to: V(shX, -0.02, shZ + 0.2))
    renderer.fluid.reset()
    try warmFluid(sceneC, frames: 44)
    try shot(sceneC.world, "07-sceneC-shallow-stream", camera: camC)

    // Raise a gleaming wet gravel dome right in the center of the brimming stream (splitting flow left & right!).
    for step in 0..<6 {
        Study.require(sceneC.sculptTerrain(SculptOp(mode: .raise, from: moundPt, to: moundPt, radius: 1.25, strength: 0.92)))
        sceneC.forward()
        try warmFluid(sceneC, frames: 8)
        if step == 2 {
            try shot(sceneC.world, "08-sceneC-raising-mound", camera: camC,
                     preview: F(V(moundPt.x, sceneC.world.impactFloor(moundPt), moundPt.y), 1.25), mode: SculptMode.raise.rawValue)
        }
    }
    for _ in 0..<18 { sceneC.forward() }
    try warmFluid(sceneC, frames: 32)
    try shot(sceneC.world, "09-sceneC-split-flow-wet-gravel", camera: camC)

    // --- SCENE D: Village + Residents + Bridge + Trees + Sculpted River Integration ---
    var sceneD = makeVillage(seed: 201, ticks: 220)
    let dZ: Float = 5.2
    let dX = stream(dZ)
    for _ in 0..<4 {
        Study.require(sceneD.sculptTerrain(SculptOp(mode: .dig, from: P(dX + 0.8, dZ + 1.0), to: P(dX + 5.2, dZ - 0.8), radius: 1.9, strength: 0.95)))
        Study.require(sceneD.sculptTerrain(SculptOp(mode: .dig, from: P(dX + 5.2, dZ - 0.8), to: P(dX + 4.8, dZ - 4.2), radius: 1.9, strength: 0.95)))
    }
    for _ in 0..<2 {
        Study.require(sceneD.sculptTerrain(SculptOp(mode: .smooth, from: P(dX + 2.5, dZ), to: P(dX + 5.0, dZ - 3.5), radius: 2.5, strength: 0.85)))
    }
    for _ in 0..<35 { sceneD.forward() }
    let camD = Camera.watch(from: V(0.6, 5.8, -8.5), to: V(2.2, 0.3, 4.5))
    renderer.fluid.reset()
    try warmFluid(sceneD, frames: 32)
    try shot(sceneD.world, "10-village-integration-4k", camera: camD)

    // --- M4 Max 4K & 1080p Real-Time GPU Frame-Time Benchmark ---
    func benchmarkGPU(width: Int, height: Int, label: String, frames: Int = 36) throws {
        let desc = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm, width: width, height: height, mipmapped: false)
        desc.storageMode = .private
        desc.usage = [.renderTarget, .shaderRead]
        let target = Study.value(renderer.device.makeTexture(descriptor: desc))
        renderer.camera = camA
        renderer.preview = .zero
        renderer.sculptPreviewMode = 0
        renderer.fluidSubsteps = 6
        var times: [Double] = []
        times.reserveCapacity(frames)
        for i in 0..<(frames + 6) {
            let cmd = renderer.draw(sceneA.world, target)
            cmd.commit()
            cmd.waitUntilCompleted()
            if let error = cmd.error { throw error }
            if i >= 6 {
                times.append((cmd.gpuEndTime - cmd.gpuStartTime) * 1000.0)
            }
        }
        times.sort()
        let avg = times.reduce(0, +) / Double(times.count)
        let p50 = times[times.count / 2]
        let p95 = times[min(times.count - 1, Int(Double(times.count) * 0.95))]
        let p99 = times[min(times.count - 1, Int(Double(times.count) * 0.99))]
        print(String(format: "GPU_BENCH %@ %dx%d frames=%d min=%.2fms p50=%.2fms p95=%.2fms p99=%.2fms avg=%.2fms",
                     label, width, height, times.count, times.first ?? 0, p50, p95, p99, avg))
    }
    try benchmarkGPU(width: 3840, height: 2160, label: "4K-fluid-active")
    try benchmarkGPU(width: 1920, height: 1080, label: "1080p-fluid-active")

    // --- Real-Time Headless Demo Video (17s @ 30fps = 510 frames covering Scenes A, B, C) ---
    if args.contains("--clip") {
        var liveA = makeVillage(seed: 201, ticks: 180)
        for _ in 0..<4 {
            Study.require(liveA.sculptTerrain(SculptOp(mode: .dig, from: basinStart, to: basinEnd, radius: 2.3, strength: 1.05)))
        }
        for _ in 0..<2 {
            Study.require(liveA.sculptTerrain(SculptOp(mode: .smooth, from: basinStart, to: basinEnd, radius: 2.8, strength: 0.9)))
        }
        for _ in 0..<25 { liveA.forward() }

        var liveB = makeVillage(seed: 202, ticks: 140)
        setupWaterfall(&liveB)

        var liveC = makeVillage(seed: 203, ticks: 140)
        setupShallow(&liveC)

        renderer.fluidSubsteps = 6
        let totalFrames = 510 // 170 frames (~5.67s) per scene = 17.0s @ 30fps
        try movie(renderer, out.appendingPathComponent("river-sculpt-demo").path, totalFrames) { f in
            if f == 0 { renderer.fluid.reset() }
            if f == 170 { renderer.fluid.reset() }
            if f == 340 { renderer.fluid.reset() }

            if f < 170 {
                // Scene A: Levee breach (0.0s - 5.67s)
                let k = f
                let orbit = Float(k) / 170.0
                renderer.camera = Camera.watch(
                    from: V(riverAX + 8.6 - 0.9 * orbit, 3.6 - 0.25 * orbit, leveeZ - 6.8 + 0.8 * orbit),
                    to: V(riverAX + 2.6, 0.0, leveeZ + 0.5)
                )
                if k >= 24 && k <= 88 && k % 4 == 0 {
                    let u = Float(k - 24) / 64.0
                    let pt = breachFrom + (breachTo - breachFrom) * u
                    _ = liveA.sculptTerrain(SculptOp(mode: .dig, from: breachFrom, to: pt, radius: 1.85, strength: 0.56))
                    renderer.preview = F(V(pt.x, liveA.world.impactFloor(pt), pt.y), 1.85)
                    renderer.sculptPreviewMode = SculptMode.dig.rawValue
                } else {
                    renderer.preview = .zero
                    renderer.sculptPreviewMode = 0
                }
                if k % 3 == 0 { liveA.forward() }
                renderer.fraction = Float(k % 3) / 3.0
                return liveA.world
            } else if f < 340 {
                // Scene B: Waterfall lip widening (5.67s - 11.33s)
                let k = f - 170
                let orbit = Float(k) / 170.0
                renderer.camera = Camera.watch(
                    from: V(wfX - 0.9 + 0.4 * orbit, 1.35, wfZ - 5.4 + 0.3 * orbit),
                    to: V(wfX + 0.05 - 0.3 * orbit, -0.22, wfZ + 0.2)
                )
                if k >= 24 && k <= 92 && k % 4 == 0 {
                    let u = Float(k - 24) / 68.0
                    let cutX = wfX - 0.15 - 1.75 * u
                    _ = liveB.sculptTerrain(SculptOp(mode: .dig, from: P(cutX, wfZ + 1.4), to: P(cutX, wfZ - 1.4), radius: 1.35, strength: 0.62))
                    let pt = P(cutX, wfZ + 0.2)
                    renderer.preview = F(V(pt.x, liveB.world.impactFloor(pt), pt.y), 1.35)
                    renderer.sculptPreviewMode = SculptMode.dig.rawValue
                } else {
                    renderer.preview = .zero
                    renderer.sculptPreviewMode = 0
                }
                if k % 3 == 0 { liveB.forward() }
                renderer.fraction = Float(k % 3) / 3.0
                return liveB.world
            } else {
                // Scene C: Shallow stream wet gravel mound (11.33s - 17.0s)
                let k = f - 340
                let orbit = Float(k) / 170.0
                renderer.camera = Camera.watch(
                    from: V(shX + 1.9 - 0.7 * orbit, 2.35 - 0.15 * orbit, shZ - 3.3 + 0.25 * orbit),
                    to: V(shX, -0.05, shZ + 0.1)
                )
                if k >= 24 && k <= 84 && k % 4 == 0 {
                    _ = liveC.sculptTerrain(SculptOp(mode: .raise, from: moundPt, to: moundPt, radius: 1.28, strength: 0.45))
                    renderer.preview = F(V(moundPt.x, liveC.world.impactFloor(moundPt), moundPt.y), 1.28)
                    renderer.sculptPreviewMode = SculptMode.raise.rawValue
                } else {
                    renderer.preview = .zero
                    renderer.sculptPreviewMode = 0
                }
                if k % 3 == 0 { liveC.forward() }
                renderer.fraction = Float(k % 3) / 3.0
                return liveC.world
            }
        }
    }

    renderer.preview = .zero
    renderer.sculptPreviewMode = 0
    renderer.studySunHour = nil
    print("RIVER_SCULPT_STUDY_OK", out.path)
}
