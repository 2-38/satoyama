import MetalKit
import simd

/// Headless M4 Max Metal verification, 4K comparative stills, synchronized-audio demo video,
/// and GPU frame-time benchmark for Phase 2 (Crystal-Clear Mountain Stream Optics,
/// 3D Waterfall Curtain, Summer Forest Atmosphere, Cumulonimbus Clouds & Spatial Audio).
func summerStreamStudy(_ renderer: Renderer) throws {
    let args = CommandLine.arguments
    let folder = args.firstIndex(of: "--out").flatMap { args.dropFirst($0 + 1).first } ?? "summer-stream-study"
    let out = URL(fileURLWithPath: folder, isDirectory: true)
    try FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)

    let region = Region.japan(false)
    let jst = TimeZone(secondsFromGMT: 9 * 3600)!
    var comps = DateComponents()
    comps.calendar = Calendar(identifier: .gregorian)
    comps.timeZone = jst
    comps.year = 2026
    comps.month = 7   // Peak Japanese summer (July -> 0-indexed month 6)
    comps.day = 24
    comps.hour = 14
    comps.minute = 15
    let summerOrigin = CivilOrigin(comps.date ?? Date(timeIntervalSince1970: 1_784_870_400), jst)
    let setting = Setting(origin: summerOrigin, coastline: true, latitude: region.lat, climate: region.climate, terrain: 1)
    let size = args.contains("--small") ? (1600, 900) : (3840, 2160)

    renderer.region(region, 81)
    renderer.steadyDaylight = true
    renderer.studySunHour = 14.2
    renderer.airborne = false
    renderer.showLandscape = true
    renderer.depthOfField = true
    renderer.fluidSubsteps = 8

    func makeSummerVillage(seed: UInt64, ticks: Int = 160) -> Archive {
        var a = Archive(seed: seed, setting: setting, region: region)
        for _ in 0..<ticks { a.forward() }
        // Ensure crisp sunlit clear summer sky (avoid random rain shower during visual capture).
        a.world.rain = false
        a.world.atmosphere?.cloud = 0.65
        a.world.atmosphere?.wind = 0.42
        a.world.atmosphere?.river = 1.45
        return a
    }

    func keepClearSummer(_ a: inout Archive) {
        a.world.rain = false
        a.world.atmosphere?.cloud = 0.65
        a.world.atmosphere?.wind = 0.42
        a.world.atmosphere?.river = 1.45
    }

    func warmFluid(_ a: Archive, frames: Int = 24) throws {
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

    // --- 01: Crystal-Clear Mountain Stream Macro (Refraction + Caustics + Ferns + Motes) ---
    var sceneClear = makeSummerVillage(seed: 203, ticks: 140)
    let clZ: Float = 19.2
    let clX = stream(clZ)
    Study.require(sceneClear.sculptTerrain(SculptOp(mode: .dig, from: P(clX - 1.5, clZ + 2.8), to: P(clX - 1.5, clZ - 2.8), radius: 1.35, strength: 0.30)))
    Study.require(sceneClear.sculptTerrain(SculptOp(mode: .dig, from: P(clX + 1.5, clZ + 2.8), to: P(clX + 1.5, clZ - 2.8), radius: 1.35, strength: 0.30)))
    for _ in 0..<24 { sceneClear.forward(); keepClearSummer(&sceneClear) }
    let camClear = Camera.watch(from: V(clX + 1.15, 0.72, clZ - 3.65), to: V(clX - 0.15, 0.12, clZ + 2.2))
    renderer.fluid.reset()
    try warmFluid(sceneClear, frames: 40)
    try shot(sceneClear.world, "01-clear-stream-caustics-4k", camera: camClear)

    // --- 02: Phase 2 Scene A — Levee Breach & Rushing Clear Emerald Channel ---
    var sceneA = makeSummerVillage(seed: 201, ticks: 160)
    let leveeZ: Float = 13.0
    let riverAX = stream(leveeZ)
    let basinStart = P(riverAX + 5.0, leveeZ + 1.6)
    let basinEnd = P(riverAX + 5.2, leveeZ - 4.0)
    for _ in 0..<3 {
        Study.require(sceneA.sculptTerrain(SculptOp(mode: .dig, from: basinStart, to: basinEnd, radius: 2.4, strength: 0.72)))
    }
    for _ in 0..<3 {
        Study.require(sceneA.sculptTerrain(SculptOp(mode: .smooth, from: basinStart, to: basinEnd, radius: 3.0, strength: 0.90)))
    }
    for _ in 0..<20 { sceneA.forward(); keepClearSummer(&sceneA) }
    let breachFrom = P(riverAX + 0.6, leveeZ + 0.6)
    let breachTo = P(riverAX + 4.8, leveeZ - 0.3)
    for _ in 0..<5 {
        Study.require(sceneA.sculptTerrain(SculptOp(mode: .dig, from: breachFrom, to: breachTo, radius: 2.0, strength: 0.72)))
        sceneA.forward(); keepClearSummer(&sceneA)
    }
    Study.require(sceneA.sculptTerrain(SculptOp(mode: .smooth, from: breachFrom, to: breachTo, radius: 2.4, strength: 0.75)))
    for _ in 0..<26 { sceneA.forward(); keepClearSummer(&sceneA) }
    let camA = Camera.watch(from: V(riverAX + 8.4, 3.4, leveeZ - 6.6), to: V(riverAX + 2.5, 0.0, leveeZ + 0.4))
    renderer.fluid.reset()
    try warmFluid(sceneA, frames: 48)
    try shot(sceneA.world, "02-sceneA-levee-breach-4k", camera: camA)

    // --- 03: Phase 2 Scene B — Wide 3D Waterfall Curtain & Emerald Plunge Pool ---
    // Sculpt a natural 0.85 m rocky waterfall step directly below the brimming north headwater
    // with a brimming downstream plunge pool (gentle exit lip so the pool stays rich emerald!).
    var sceneB = makeSummerVillage(seed: 205, ticks: 140)
    let wfZ: Float = 21.0
    let wfX = stream(wfZ)
    func setupWaterfall(_ a: inout Archive) {
        // Excavate compact plunge pool (0.85 m drop) right below the lip while keeping downstream sill intact.
        for _ in 0..<3 {
            Study.require(a.sculptTerrain(SculptOp(mode: .dig, from: P(wfX - 1.9, wfZ - 2.3), to: P(wfX + 1.9, wfZ - 2.3), radius: 1.95, strength: 0.78)))
        }
        Study.require(a.sculptTerrain(SculptOp(mode: .smooth, from: P(wfX - 1.8, wfZ - 2.6), to: P(wfX + 1.8, wfZ - 4.2), radius: 2.0, strength: 0.65)))
        // Raise rocky weir shoulder ONLY on the left half (blocking x < wfX + 0.05), leaving right lip pouring freely!
        for _ in 0..<3 {
            Study.require(a.sculptTerrain(SculptOp(mode: .raise, from: P(wfX - 2.1, wfZ + 0.35), to: P(wfX - 0.10, wfZ + 0.35), radius: 1.25, strength: 0.82)))
        }
        // Open right spillway crest cleanly below headwater surface so thick water cascades immediately!
        for _ in 0..<3 {
            Study.require(a.sculptTerrain(SculptOp(mode: .dig, from: P(wfX + 0.85, wfZ + 1.5), to: P(wfX + 0.85, wfZ - 1.0), radius: 1.45, strength: 0.82)))
        }
        for _ in 0..<50 { a.forward(); keepClearSummer(&a) }
    }
    setupWaterfall(&sceneB)
    for step in 0..<5 {
        let cutX = wfX - 0.05 - Float(step) * 0.36
        Study.require(sceneB.sculptTerrain(SculptOp(mode: .dig, from: P(cutX, wfZ + 1.2), to: P(cutX, wfZ - 0.6), radius: 1.25, strength: 0.68)))
        sceneB.forward(); keepClearSummer(&sceneB)
    }
    for _ in 0..<30 { sceneB.forward(); keepClearSummer(&sceneB) }
    let camB = Camera.watch(from: V(wfX - 1.05, 1.48, wfZ - 5.6), to: V(wfX + 0.05, -0.18, wfZ + 0.1))
    renderer.fluid.reset()
    try warmFluid(sceneB, frames: 72)
    try shot(sceneB.world, "03-sceneB-waterfall-curtain-4k", camera: camB)

    // --- 04: Phase 2 Scene C — Shallow Stream Caustics + Glossy Wet Gravel Mound ---
    var sceneC = makeSummerVillage(seed: 203, ticks: 140)
    let shZ: Float = 20.5
    let shX = stream(shZ)
    let moundPt = P(shX, shZ)
    func setupShallow(_ a: inout Archive) {
        Study.require(a.sculptTerrain(SculptOp(mode: .dig, from: P(shX - 1.6, shZ + 2.4), to: P(shX - 1.6, shZ - 2.4), radius: 1.4, strength: 0.35)))
        Study.require(a.sculptTerrain(SculptOp(mode: .dig, from: P(shX + 1.6, shZ + 2.4), to: P(shX + 1.6, shZ - 2.4), radius: 1.4, strength: 0.35)))
        for _ in 0..<24 { a.forward(); keepClearSummer(&a) }
    }
    setupShallow(&sceneC)
    for _ in 0..<6 {
        Study.require(sceneC.sculptTerrain(SculptOp(mode: .raise, from: moundPt, to: moundPt, radius: 1.25, strength: 0.92)))
        sceneC.forward(); keepClearSummer(&sceneC)
    }
    for _ in 0..<18 { sceneC.forward(); keepClearSummer(&sceneC) }
    let camC = Camera.watch(from: V(shX + 1.9, 2.35, shZ - 3.3), to: V(shX, -0.02, shZ + 0.2))
    renderer.fluid.reset()
    try warmFluid(sceneC, frames: 44)
    try shot(sceneC.world, "04-sceneC-wet-gravel-caustics-4k", camera: camC)

    // --- 05: Summer Forest Vista + Towering Cumulonimbus Clouds (入道雲) ---
    // Look northward along the emerald fern-lined stream toward azimuth ~+1.48 rad where the giant thunderhead rises!
    let camSky = Camera.watch(from: V(stream(-12.5) + 0.65, 1.35, -12.5), to: V(stream(14.0) + 1.2, 6.2, 14.0))
    try shot(sceneClear.world, "05-summer-forest-cumulonimbus-4k", camera: camSky)

    // --- 06: Japanese Rhinoceros Beetle (カブトムシ) Macro on Mossy Maple Trunk ---
    try warmFluid(sceneClear, frames: 2)
    if let trunk = renderer.lastBeetleTrunk {
        let camBeetle = SummerBeetle.macroCamera(trunk: trunk)
        try shot(sceneClear.world, "06-kabuto-beetle-macro-4k", camera: camBeetle)
    }

    // --- 07: Settled Satoyama Village + Timber Bridge + Sculpted Summer River + Cumulonimbus ---
    // Classic settled setting advanced to day 6 (month = 6 = July) so cottages, bridge, residents,
    // sculpted emerald side-channel, lush summer foliage, and towering Cumulonimbus shine together!
    let villageSetting = Setting(coastline: true, latitude: region.lat, climate: region.climate, terrain: 1)
    var sceneD = Archive(seed: 201, setting: villageSetting, region: region)
    for _ in 0..<220 { sceneD.forward() }
    sceneD.world.tick = 11_600 // day 6 -> month 6 (July)
    keepClearSummer(&sceneD)
    let dZ: Float = 5.2
    let dX = stream(dZ)
    for _ in 0..<4 {
        Study.require(sceneD.sculptTerrain(SculptOp(mode: .dig, from: P(dX + 0.8, dZ + 1.0), to: P(dX + 5.2, dZ - 0.8), radius: 1.9, strength: 0.95)))
        Study.require(sceneD.sculptTerrain(SculptOp(mode: .dig, from: P(dX + 5.2, dZ - 0.8), to: P(dX + 4.8, dZ - 4.2), radius: 1.9, strength: 0.95)))
    }
    for _ in 0..<2 {
        Study.require(sceneD.sculptTerrain(SculptOp(mode: .smooth, from: P(dX + 2.5, dZ), to: P(dX + 5.0, dZ - 3.5), radius: 2.5, strength: 0.85)))
    }
    for _ in 0..<32 { sceneD.forward(); keepClearSummer(&sceneD) }
    let camD = Camera.watch(from: V(0.6, 6.2, -8.2), to: V(2.2, 0.8, 5.2))
    renderer.fluid.reset()
    try warmFluid(sceneD, frames: 42)
    try shot(sceneD.world, "07-village-summer-integration-4k", camera: camD)

    // --- M4 Max 4K & 1080p Real-Time GPU Frame-Time Benchmark (Full Phase 2 Active) ---
    func benchmarkGPU(width: Int, height: Int, label: String, frames: Int = 36) throws {
        let desc = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm, width: width, height: height, mipmapped: false)
        desc.storageMode = .private
        desc.usage = [.renderTarget, .shaderRead]
        let target = Study.value(renderer.device.makeTexture(descriptor: desc))
        renderer.camera = camB
        renderer.preview = .zero
        renderer.sculptPreviewMode = 0
        renderer.fluidSubsteps = 6
        var times: [Double] = []
        times.reserveCapacity(frames)
        for i in 0..<(frames + 6) {
            let cmd = renderer.draw(sceneB.world, target)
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
        print(String(format: "GPU_BENCH_P2 %@ %dx%d frames=%d min=%.2fms p50=%.2fms p95=%.2fms p99=%.2fms avg=%.2fms",
                     label, width, height, times.count, times.first ?? 0, p50, p95, p99, avg))
    }
    try benchmarkGPU(width: 3840, height: 2160, label: "4K-phase2-full")
    try benchmarkGPU(width: 1920, height: 1080, label: "1080p-phase2-full")

    // --- Synchronized Audio + Video Real-Time Demo Movie (21s @ 30fps = 630 frames, H.264 + AAC) ---
    if args.contains("--clip") {
        var liveA = makeSummerVillage(seed: 201, ticks: 160)
        for _ in 0..<3 {
            Study.require(liveA.sculptTerrain(SculptOp(mode: .dig, from: basinStart, to: basinEnd, radius: 2.4, strength: 0.72)))
        }
        for _ in 0..<3 {
            Study.require(liveA.sculptTerrain(SculptOp(mode: .smooth, from: basinStart, to: basinEnd, radius: 3.0, strength: 0.90)))
        }
        for _ in 0..<22 { liveA.forward(); keepClearSummer(&liveA) }

        var liveB = makeSummerVillage(seed: 205, ticks: 140)
        setupWaterfall(&liveB)

        var liveC = makeSummerVillage(seed: 203, ticks: 140)
        setupShallow(&liveC)

        var liveForest = makeSummerVillage(seed: 203, ticks: 140)
        Study.require(liveForest.sculptTerrain(SculptOp(mode: .dig, from: P(clX - 1.5, clZ + 2.8), to: P(clX - 1.5, clZ - 2.8), radius: 1.35, strength: 0.30)))
        Study.require(liveForest.sculptTerrain(SculptOp(mode: .dig, from: P(clX + 1.5, clZ + 2.8), to: P(clX + 1.5, clZ - 2.8), radius: 1.35, strength: 0.30)))
        for _ in 0..<20 { liveForest.forward(); keepClearSummer(&liveForest) }

        try warmFluid(liveForest, frames: 2)
        let beetleCam = renderer.lastBeetleTrunk.map { SummerBeetle.macroCamera(trunk: $0) }
            ?? camClear

        // Synchronized 48 kHz stereo PCM audio track recorded frame-by-frame with the real camera & fluid state.
        let pcmURL = out.appendingPathComponent(".summer-stream-audio-\(UUID().uuidString).f32")
        Study.require(FileManager.default.createFile(atPath: pcmURL.path, contents: nil))
        let pcmHandle = try FileHandle(forWritingTo: pcmURL)
        defer { try? pcmHandle.close(); try? FileManager.default.removeItem(at: pcmURL) }

        var forestSynth = SpatialStreamForestSynth(seed: 0x5A70_2026)
        var ambL = Ambience(rng: RNG(seed: 81))
        var ambR = Ambience(rng: RNG(seed: 9173))
        var audioBlock = [P](repeating: .zero, count: 1600) // 48000 / 30 fps
        var audioPeak: Float = 0
        var warmError: Error?
        var pcmWriteError: Error?

        func tryWarm(_ archive: Archive, frames: Int) {
            guard warmError == nil else { return }
            do {
                try warmFluid(archive, frames: frames)
            } catch {
                warmError = error
            }
        }

        renderer.fluidSubsteps = 6
        let totalFrames = 630 // 21.0 seconds @ 30 fps
        let finalVideoURL = out.appendingPathComponent("summer-stream-demo.mp4")
        let tempVideoBase = out.appendingPathComponent(".summer-stream-video-\(UUID().uuidString)").path
        let tempVideoURL = URL(fileURLWithPath: tempVideoBase + ".mp4")
        defer { try? FileManager.default.removeItem(at: tempVideoURL) }

        try movie(renderer, tempVideoBase, totalFrames) { f in
            if f == 0 {
                renderer.fluid.reset()
                tryWarm(liveA, frames: 20)
            } else if f == 150 {
                renderer.fluid.reset()
                tryWarm(liveB, frames: 32)
            } else if f == 330 {
                renderer.fluid.reset()
                tryWarm(liveC, frames: 24)
            } else if f == 480 {
                renderer.fluid.reset()
                tryWarm(liveForest, frames: 16)
            }

            let activeWorld: World
            if f < 150 {
                // Part 1 (00:00 - 00:05): Levee breach -> crystal-clear water rushing into side channel
                let k = f
                let orbit = Float(k) / 150.0
                renderer.camera = Camera.watch(
                    from: V(riverAX + 8.4 - 1.1 * orbit, 3.4 - 0.3 * orbit, leveeZ - 6.5 + 0.9 * orbit),
                    to: V(riverAX + 2.6, 0.0, leveeZ + 0.5)
                )
                if k >= 20 && k <= 76 && k % 4 == 0 {
                    let u = Float(k - 20) / 56.0
                    let pt = breachFrom + (breachTo - breachFrom) * u
                    _ = liveA.sculptTerrain(SculptOp(mode: .dig, from: breachFrom, to: pt, radius: 1.85, strength: 0.58))
                    renderer.preview = F(V(pt.x, liveA.world.impactFloor(pt), pt.y), 1.85)
                    renderer.sculptPreviewMode = SculptMode.dig.rawValue
                } else {
                    renderer.preview = .zero
                    renderer.sculptPreviewMode = 0
                }
                if k % 3 == 0 { liveA.forward(); keepClearSummer(&liveA) }
                renderer.fraction = Float(k % 3) / 3.0
                activeWorld = liveA.world
            } else if f < 330 {
                // Part 2 (00:05 - 00:11): Waterfall lip widening -> 3D waterfall curtain & booming roar
                let k = f - 150
                let orbit = Float(k) / 180.0
                renderer.camera = Camera.watch(
                    from: V(wfX - 0.95 + 0.45 * orbit, 1.32, wfZ - 5.3 + 0.35 * orbit),
                    to: V(wfX + 0.05 - 0.30 * orbit, -0.20, wfZ + 0.2)
                )
                if k >= 22 && k <= 94 && k % 4 == 0 {
                    let u = Float(k - 22) / 72.0
                    let cutX = wfX - 0.05 - 1.70 * u
                    _ = liveB.sculptTerrain(SculptOp(mode: .dig, from: P(cutX, wfZ + 1.2), to: P(cutX, wfZ - 0.6), radius: 1.25, strength: 0.45))
                    let pt = P(cutX, wfZ + 0.15)
                    renderer.preview = F(V(pt.x, liveB.world.impactFloor(pt), pt.y), 1.25)
                    renderer.sculptPreviewMode = SculptMode.dig.rawValue
                } else {
                    renderer.preview = .zero
                    renderer.sculptPreviewMode = 0
                }
                if k % 3 == 0 { liveB.forward(); keepClearSummer(&liveB) }
                renderer.fraction = Float(k % 3) / 3.0
                activeWorld = liveB.world
            } else if f < 480 {
                // Part 3 (00:11 - 00:16): Shallow clear stream caustics + raising wet gravel mound
                let k = f - 330
                let orbit = Float(k) / 150.0
                renderer.camera = Camera.watch(
                    from: V(shX + 1.85 - 0.75 * orbit, 2.25 - 0.18 * orbit, shZ - 3.2 + 0.28 * orbit),
                    to: V(shX, -0.05, shZ + 0.1)
                )
                if k >= 20 && k <= 76 && k % 4 == 0 {
                    _ = liveC.sculptTerrain(SculptOp(mode: .raise, from: moundPt, to: moundPt, radius: 1.28, strength: 0.46))
                    renderer.preview = F(V(moundPt.x, liveC.world.impactFloor(moundPt), moundPt.y), 1.28)
                    renderer.sculptPreviewMode = SculptMode.raise.rawValue
                } else {
                    renderer.preview = .zero
                    renderer.sculptPreviewMode = 0
                }
                if k % 3 == 0 { liveC.forward(); keepClearSummer(&liveC) }
                renderer.fraction = Float(k % 3) / 3.0
                activeWorld = liveC.world
            } else {
                // Part 4 (00:16 - 00:21): Beetle macro bokeh -> lush summer stream & towering Cumulonimbus!
                let k = f - 480
                renderer.preview = .zero
                renderer.sculptPreviewMode = 0
                if k < 60 {
                    // 2.0s gentle macro orbit on the rhinoceros beetle clinging to the mossy maple bark.
                    let u = Float(k) / 60.0
                    var cam = beetleCam
                    cam.yaw += (u - 0.5) * 0.14
                    renderer.camera = cam
                } else {
                    // 3.0s sweeping upward reveal from the sunlit fern-lined stream to the towering Cumulonimbus!
                    let u = smooth(0, 1, Float(k - 60) / 90.0)
                    let eye = V(stream(-12.5) + 0.65 - 0.25 * u, 1.05 + 0.35 * u, -12.5 + 1.2 * u)
                    let target = V(stream(14.0) + 1.2, 0.4 + 6.4 * u, 14.0)
                    renderer.camera = Camera.watch(from: eye, to: target)
                }
                if k % 3 == 0 { liveForest.forward(); keepClearSummer(&liveForest) }
                renderer.fraction = Float(k % 3) / 3.0
                activeWorld = liveForest.world
            }

            // Synthesize synchronized stereo 48 kHz audio for this exact frame!
            let cam = renderer.camera
            let lPos = Soundscape.listenerPosition(cam)
            let lRight = Soundscape.cameraRight(cam)
            let cue = SummerForestCue.make(activeWorld, listenerPos: lPos, listenerRight: lRight, fade: 1, paused: false, underground: false)
            let ambMix = Soundscape.mix(activeWorld, cam.center)
            for sIdx in 0..<audioBlock.count {
                let fSig = forestSynth.sample(cue)
                let aL = ambL.sample(ambMix.0, ambMix.1 * 0.35, false, 0.16)
                let aR = ambR.sample(ambMix.0, ambMix.1 * 0.35, false, 0.16)
                let mixL = fSig.x + aL * 0.65 + aR * 0.15
                let mixR = fSig.y + aR * 0.65 + aL * 0.15
                let outL = abs(mixL) > 0.84 ? 0.84 * tanh(mixL / 0.84) : mixL
                let outR = abs(mixR) > 0.84 ? 0.84 * tanh(mixR / 0.84) : mixR
                audioPeak = max(audioPeak, abs(outL), abs(outR))
                audioBlock[sIdx] = P(outL, outR)
            }
            if pcmWriteError == nil {
                do {
                    try audioBlock.withUnsafeBytes { try pcmHandle.write(contentsOf: Data($0)) }
                } catch {
                    pcmWriteError = error
                }
            }

            return activeWorld
        }

        if let warmError { throw warmError }
        if let pcmWriteError { throw pcmWriteError }
        try pcmHandle.close()
        Study.require(audioPeak > 0.02 && audioPeak < 0.88, "Demo audio peak out of bounds: \(audioPeak)")
        print(String(format: "DEMO_AUDIO_SYNTH frames=%d peak=%.3f", totalFrames, audioPeak))

        // Mux synchronized stereo AAC 192k soundtrack cleanly into a temp file, then atomically publish summer-stream-demo.mp4.
        let muxedURL = out.appendingPathComponent(".summer-stream-mux-\(UUID().uuidString).mp4")
        defer { try? FileManager.default.removeItem(at: muxedURL) }
        let ffmpeg = Process()
        ffmpeg.executableURL = URL(fileURLWithPath: "/opt/homebrew/bin/ffmpeg")
        let fadeOutStart = max(0.0, Double(totalFrames) / 30.0 - 0.35)
        ffmpeg.arguments = [
            "-nostdin", "-loglevel", "error", "-y",
            "-i", tempVideoURL.path,
            "-f", "f32le", "-ar", "48000", "-ac", "2", "-i", pcmURL.path,
            "-map", "0:v:0", "-map", "1:a:0",
            "-c:v", "copy", "-c:a", "aac", "-b:a", "192k",
            "-af", String(format: "afade=t=in:st=0:d=0.25,afade=t=out:st=%.2f:d=0.35", fadeOutStart),
            "-movflags", "+faststart",
            muxedURL.path
        ]
        try ffmpeg.run()
        ffmpeg.waitUntilExit()
        Study.require(ffmpeg.terminationStatus == 0, "ffmpeg audio mux failed with status \(ffmpeg.terminationStatus)")
        if FileManager.default.fileExists(atPath: finalVideoURL.path) {
            _ = try FileManager.default.replaceItemAt(finalVideoURL, withItemAt: muxedURL, backupItemName: nil, options: [])
        } else {
            try FileManager.default.moveItem(at: muxedURL, to: finalVideoURL)
        }
    }

    renderer.preview = .zero
    renderer.sculptPreviewMode = 0
    renderer.studySunHour = nil
    print("SUMMER_STREAM_STUDY_OK", out.path)
}
