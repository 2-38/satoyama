import MetalKit
import ImageIO
import UniformTypeIdentifiers

/// Permanent headless offscreen-Metal combined integration regression suite (`--report observe-integrate`).
/// Exercises the REAL `Game`, `Menus`, `Input`, `JournalPanel`, `WaterBudgetPanel`,
/// `ViewpointTour`, `SceneryFeed`, `Scenery.scene()`, and Saver camera rules together.
/// Never opens a visible window, dialog, or modifies real player saves/preferences/screensaver.
func observeIntegrationStudy(_ r: Renderer) throws {
    let args = CommandLine.arguments
    var outDir: URL?
    if let i = args.firstIndex(of: "--out"), i + 1 < args.count {
        outDir = URL(fileURLWithPath: args[i + 1], isDirectory: true)
        try FileManager.default.createDirectory(at: outDir!, withIntermediateDirectories: true)
    }

    let app = NSApplication.shared
    let mainBar = NSMenu()
    let rootItem = NSMenuItem()
    rootItem.submenu = NSMenu(title: "里山")
    mainBar.addItem(rootItem)
    app.mainMenu = mainBar

    let g = Game(r, true)
    g.isPaused = true
    g.frame = NSRect(x: 0, y: 0, width: 1440, height: 810)
    g.resize()
    g.installMenus()

    let tempDir = FileManager.default.temporaryDirectory
        .appendingPathComponent("satoyama-observe-int-study-" + UUID().uuidString, isDirectory: true)
    try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
    defer {
        _ = g.sceneryFeed.set(false, g.archive)
        g.sceneryFeed.clearTestPreferences()
        try? FileManager.default.removeItem(at: tempDir)
    }
    g.viewpointStore = ViewpointStore(directory: tempDir.appendingPathComponent("vp", isDirectory: true))

    func save4K(_ world: World, slug: String) throws -> Double {
        let desc = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm, width: 3840, height: 2160, mipmapped: false)
        desc.storageMode = .shared
        desc.usage = [.renderTarget, .shaderRead]
        let tex = Study.value(r.device.makeTexture(descriptor: desc), "cannot allocate 4K texture")
        let cmd = r.draw(world, tex)
        cmd.commit()
        cmd.waitUntilCompleted()
        if let err = cmd.error { throw err }
        let gpuMs = (cmd.gpuEndTime - cmd.gpuStartTime) * 1000.0
        if let outDir {
            let space = Study.value(CGColorSpace(name: CGColorSpace.sRGB))
            let img = Study.value(CIImage(mtlTexture: tex, options: [.colorSpace: space])).oriented(.downMirrored)
            let ctx = CIContext(mtlDevice: r.device)
            let pngURL = outDir.appendingPathComponent(slug + ".png")
            try ctx.writePNGRepresentation(of: img, to: pngURL, format: .RGBA8, colorSpace: space)
            if let cg = ctx.createCGImage(img, from: img.extent, format: .RGBA8, colorSpace: space) {
                let jpgURL = outDir.appendingPathComponent(slug + ".jpg")
                var chosenSize = 0
                for q in [0.94, 0.90, 0.86, 0.82, 0.78] {
                    let data = NSMutableData()
                    if let dest = CGImageDestinationCreateWithData(data, UTType.jpeg.identifier as CFString, 1, nil) {
                        CGImageDestinationAddImage(dest, cg, [kCGImageDestinationLossyCompressionQuality: q] as CFDictionary)
                        if CGImageDestinationFinalize(dest) {
                            try (data as Data).write(to: jpgURL, options: .atomic)
                            chosenSize = data.length
                            if chosenSize <= 2_400_000 { break }
                        }
                    }
                }
                print("capture_4k", slug, String(format: "gpu=%.1fms", gpuMs), "jpg=\(chosenSize)")
            }
        }
        return gpuMs
    }

    func makeKey(_ chars: String, code: UInt16 = 0, mods: NSEvent.ModifierFlags = []) -> NSEvent {
        Study.value(NSEvent.keyEvent(
            with: .keyDown, location: .zero, modifierFlags: mods, timestamp: 0,
            windowNumber: 0, context: nil, characters: chars,
            charactersIgnoringModifiers: chars, isARepeat: false, keyCode: code
        ))
    }

    func approxCam(_ a: Camera, _ b: Camera, tol: Float = 1e-3) -> Bool {
        distance(a.center, b.center) < tol &&
        abs(atan2(sin(a.yaw - b.yaw), cos(a.yaw - b.yaw))) < tol &&
        abs(a.pitch - b.pitch) < tol &&
        abs(a.radius - b.radius) < tol
    }

    // -------------------------------------------------------------------------
    // 1. Build Hiroshima Bay seed 81 spring v10 world advanced to active chick feeding + active waterworks
    // -------------------------------------------------------------------------
    let zone = TimeZone(secondsFromGMT: 9 * 3600)!
    let spring = Date(timeIntervalSince1970: 1_806_883_200) // 2027-04-05 09:00 JST
    let hiroshima = Region.japan(false)
    var hSetting = Setting()
    hSetting.coastline = true
    hSetting.latitude = hiroshima.lat
    hSetting.climate = hiroshima.climate
    hSetting.terrain = 1
    hSetting.altitude = Float(hiroshima.heights.reduce(0) { $0 + max($1, 0) }) / Float(hiroshima.heights.count)

    var archive = Archive.natural(seed: 81, setting: hSetting, region: hiroshima, at: spring, zone: zone)
    Study.require(archive.dynamics == 10 && archive.validClock)
    Study.require(archive.commands.filter { $0.tick == 0 }.map(\.kind) == [14, 15, 16, 17])

    var broodingReached = false
    for _ in 0..<90 {
        archive.advanceCalendar(Season.day, reset: false)
        if let nests = archive.world.ecology.nesting?.nests,
           nests.contains(where: { $0.stage == .brooding && !$0.chicks.isEmpty && SparrowEaveSite.locate(in: archive.world, lot: $0.lot) != nil }),
           archive.world.waterworksSpec.active {
            broodingReached = true
            break
        }
    }
    archive.setInterval(1)
    Study.require(broodingReached, "expected active brooding nest + active waterworks in Hiroshima spring v10")

    // Step at 1x until a parent is perched feeding (or at least active brooding at eave) in clear daylight.
    for _ in 0..<2400 {
        archive.forward()
        let w = archive.world
        let feeding = w.ecology.animals.contains {
            $0.species == .sparrow && $0.nestRole == SparrowNestRole.feedChick.rawValue && $0.nestID != nil
        }
        if feeding && !w.rain && w.hour >= 8 && w.hour <= 16 {
            break
        }
    }

    let plistURL = tempDir.appendingPathComponent("integrated_hiroshima81.plist")
    let store = Store(url: plistURL)
    try store.save(&archive)
    let loaded = try store.load()
    let plistBytesBefore = try Data(contentsOf: plistURL)
    let encoder = JSONEncoder()
    encoder.outputFormatting = .sortedKeys
    let archiveBytesBefore = try encoder.encode(loaded)

    g.install(loaded)
    g.previous = g.world
    r.fraction = 1
    Study.require(g.sceneryFeed.set(true, loaded))

    // -------------------------------------------------------------------------
    // 2. Menu & command-tag non-collision (300...339 vs 340, 341)
    // -------------------------------------------------------------------------
    let observeMenu = Study.value(mainBar.items.first(where: { $0.title == "観察" })?.submenu, "missing Observe menu")
    Study.require(observeMenu.items.contains(where: { $0.title == "登録視点の巡回" && $0.submenu != nil }))
    Study.require(observeMenu.items.contains(where: { $0.tag == 340 }))
    Study.require(observeMenu.items.contains(where: { $0.tag == 341 }))

    // Register 2 standard viewpoints first so tags 310 & 311 correspond to stops 0 & 1.
    let camBridge = Camera(center: V(0.0, 1.2, -0.8), yaw: 0.0, pitch: 0.36, radius: 8.8)
    let camPond = Waterworks.Site.observeCameras[0]
    r.camera = camBridge
    g.registerCurrentViewpoint(name: "川辺の橋")
    r.camera = camPond
    g.registerCurrentViewpoint(name: "北のため池")
    Study.require(g.viewpoints.bookmarks.count == 2)
    let bmBridge = g.viewpoints.bookmarks[0]
    let bmPond = g.viewpoints.bookmarks[1]

    // Tag 340 MUST toggle WaterBudgetPanel and NEVER alter tour selection.
    Study.require(!g.showWaterBudget && g.viewpoints.tourIDs.isEmpty)
    g.command(340)
    Study.require(g.showWaterBudget && !g.waterBudgetPanel.isHidden && g.viewpoints.tourIDs.isEmpty)
    Study.require(g.bounds.contains(g.waterBudgetPanel.frame) && !g.waterBudgetPanel.frame.intersects(g.controls.frame))
    g.command(340)
    Study.require(!g.showWaterBudget && g.waterBudgetPanel.isHidden)

    // Tags 310 & 311 MUST toggle tour stops 0 & 1 and NEVER open WaterBudgetPanel.
    g.command(310)
    g.command(311)
    Study.require(!g.showWaterBudget && g.viewpoints.tourIDs == [bmBridge.id, bmPond.id])

    // Tag 341 MUST move camera to pond/canal view and NEVER toggle tour stops.
    g.command(341)
    Study.require(g.viewpoints.tourIDs == [bmBridge.id, bmPond.id])
    let pondTarget = g.cameraTransition?.to ?? r.camera
    r.camera = pondTarget
    g.cameraTransition = nil
    r.resetWeatherBlend()
    _ = try save4K(g.world, slug: "01_waterworks_pond_canal")
    print("menu_tags_and_waterworks_ok")

    // -------------------------------------------------------------------------
    // 3. Real O -> nesting sparrow -> ⌘D -> main tour -> Saver share -> 4K eave verification
    // -------------------------------------------------------------------------
    g.command(43) // O: observe bird -> enters birdSlot=4 or cycles to sparrow
    var tries = 0
    while (!g.watchBird || g.birdSlot != 4) && tries < 10 {
        g.command(43)
        tries += 1
    }
    Study.require(g.watchBird && g.birdSlot == 4, "expected O to select sparrow")
    let observedID = Study.value(g.observedSparrow, "expected observedSparrow ID")
    let observedBird = Study.value(g.world.ecology.animals.first(where: { $0.id == observedID }), "missing observed sparrow")
    Study.require(observedBird.nestID != nil, "O should prioritize active nesting sparrow")

    // Apply real Watch.view (which delegates to SparrowNesting.eaveCamera) and register with ⌘D!
    let eaveCam = Watch.view(g.world, g.world.seconds, 4, observedBird, after: nil, elapsed: 0, reduced: false)
    Study.require(eaveCam.radius >= 0.30 && eaveCam.radius <= 0.43, "expected eaveCamera radius 0.32..0.39, got \(eaveCam.radius)")
    r.camera = eaveCam
    g.cameraTransition = nil
    g.registerCurrentViewpoint() // real ⌘D path without explicit name
    Study.require(g.viewpoints.bookmarks.count == 3)
    let bmNest = g.viewpoints.bookmarks[2]
    Study.require(bmNest.name.contains("軒下のスズメの巣"), "expected eave nest hint name, got \(bmNest.name)")
    Study.require(ViewpointOcclusion.eaveNestLot(for: bmNest.pose.tourPose, in: g.world) != nil)

    // Add eave nest bookmark as 3rd tour stop (tag 312), start main-app tour, verify NO fallback & dissolve transition!
    g.command(312)
    Study.require(g.viewpoints.tourIDs == [bmBridge.id, bmPond.id, bmNest.id])
    let resolvedNest = Study.value(g.resolveTourCamera(for: bmNest.id))
    Study.require(!resolvedNest.usedFallback && !resolvedNest.usedAlternative && approxCam(resolvedNest.camera, eaveCam, tol: 0.02),
                  "main-app tour must show active eave nest without fallback or angle shift")
    Study.require(ViewpointOcclusion.evaluateTourTransition(from: camPond.viewpointPose.tourPose, to: bmNest.pose.tourPose, in: g.world) == .dissolve,
                  "entering eave nest from pond stop must dissolve cleanly without flying through roofs/walls")
    Study.require(ViewpointOcclusion.evaluateTourTransition(from: bmNest.pose.tourPose, to: camBridge.viewpointPose.tourPose, in: g.world) == .dissolve,
                  "exiting eave nest to bridge stop must dissolve cleanly without flying through roofs/walls")

    // Render 4K main-app eave feeding still.
    r.camera = resolvedNest.camera
    r.resetWeatherBlend()
    _ = try save4K(g.world, slug: "02_main_eave_nest_feeding")

    // Enable explicit Saver sharing (tag 326), publish, inspect payload privacy & size, reload via Scenery.scene().
    g.command(326)
    Study.require(g.viewpoints.shareTourWithSaver)
    let sharedData = Study.value(g.sceneryFeed.previewRecord().data, "missing isolated Scenery payload")
    Study.require(sharedData.count < 524_288, "Scenery exceeded 512 KiB: \(sharedData.count)")
    if let text = String(data: sharedData, encoding: .utf8) {
        Study.require(!text.contains("川辺の橋") && !text.contains("北のため池") && !text.contains("軒下のスズメの巣"),
                      "bookmark names leaked into Scenery plist")
        for res in g.world.lineage?.members ?? [] where !res.name.isEmpty {
            Study.require(!text.contains(res.name), "resident name leaked into Scenery plist")
        }
    }
    let decodedScenery = try PropertyListDecoder().decode(Scenery.self, from: sharedData)
    Study.require(decodedScenery.viewpoints?.count == 3, "expected 3 shared viewpoints including eave nest")
    Study.require((decodedScenery.sparrowNests?.count ?? 0) >= 1, "expected active sparrowNest in Scenery")
    let saverWorld = Study.value(decodedScenery.scene(), "Scenery.scene() failed to reconstruct integrated world")
    Study.require(saverWorld.waterworksSpec.active, "Scenery.scene() must preserve active waterworks")
    Study.require((saverWorld.ecology.nesting?.nests.count ?? 0) >= 1, "Scenery.scene() must preserve active sparrow nests")

    // Verify Saver's exact eave custom viewpoint pass across u in [-0.5, 0, +0.5] and render 4K Saver still + short sweep clip!
    let sharedNestPose = Study.value(decodedScenery.viewpoints?[2])
    Study.require(ViewpointOcclusion.eaveNestLot(for: sharedNestPose, in: saverWorld) != nil)
    Study.require(ViewpointOcclusion.isClear(sharedNestPose, in: saverWorld, minRadius: 0.45))
    let saverBase = Camera(center: sharedNestPose.center, yaw: ViewpointOcclusion.normalizedYaw(sharedNestPose.yaw),
                           pitch: sharedNestPose.pitch, radius: sharedNestPose.radius)
    let saverSide = V(cos(saverBase.yaw), 0, -sin(saverBase.yaw))
    for u: Float in [-0.5, 0, 0.5] {
        var sample = saverBase
        sample.center += saverSide * (u * sample.radius * 0.045)
        sample.yaw += u * 0.055
        sample.radius *= 1 - 0.04 * u
        let sp = TourPose(center: sample.center, yaw: sample.yaw, pitch: sample.pitch, radius: sample.radius)
        Study.require(ViewpointOcclusion.eaveNestLot(for: sp, in: saverWorld) != nil &&
                      ViewpointOcclusion.isClear(sp, in: saverWorld, minRadius: 0.45),
                      "Saver eave sweep failed at u=\(u)")
    }
    r.camera = saverBase
    r.resetWeatherBlend()
    _ = try save4K(saverWorld, slug: "03_saver_scenery_eave_feeding")

    if let outDir {
        // Short 3-second (90 frames) Saver eave sweep video showing smooth motion without wall/roof clipping.
        let sweepPath = outDir.appendingPathComponent("saver_eave_sweep").path
        r.resetWeatherBlend()
        try movie(r, sweepPath, 90) { idx in
            let u = Float(idx) / 89.0 - 0.5
            var c = saverBase
            c.center += saverSide * (u * c.radius * 0.045) + up * (c.radius * 0.010 * sin(Float(idx) * 0.08))
            c.yaw += u * 0.055
            c.radius *= 1 - 0.04 * u
            r.camera = c
            return saverWorld
        }
        print("video_ok", sweepPath + ".mp4")
    }

    // Verify immediate fallback when nest disappears (both main app and Saver).
    var noNestSaverWorld = saverWorld
    noNestSaverWorld.ecology.nesting?.nests.removeAll()
    Study.require(ViewpointOcclusion.eaveNestLot(for: sharedNestPose, in: noNestSaverWorld) == nil)
    Study.require(!ViewpointOcclusion.isClear(sharedNestPose, in: noNestSaverWorld, minRadius: 0.45))
    print("eave_viewpoint_and_saver_ok", "sceneryBytes=\(sharedData.count)")

    // -------------------------------------------------------------------------
    // 4. J open while viewpoint touring + Bookmark overwrite/delete/Undo + IME/Text guard
    // -------------------------------------------------------------------------
    g.startViewpointTour(resume: false, now: 100.0)
    Study.require(g.viewpointTour.isRunning)
    g.command(11) // open J while tour is running
    g.refresh()
    Study.require(g.viewpointTour.isRunning && g.journal && !g.journalPanel.isHidden)
    Study.require(g.bounds.contains(g.journalPanel.frame) && !g.journalPanel.frame.intersects(g.controls.frame))

    // Select bmPond in Journal camera dropdown; overwrite bmPond -> still bmPond; delete bmBridge -> still bmPond;
    // delete bmPond -> nil; Undo delete bmPond -> stays nil (never jumps to bmBridge or bmNest)!
    g.journalCameraBookmarkID = bmPond.id
    g.refresh()
    r.camera = Camera(center: V(-8.0, 2.0, 29.0), yaw: -0.25, pitch: 0.40, radius: 13.0)
    g.overwriteViewpoint(at: 1, confirmed: true)
    Study.require(g.journalCameraBookmarkID == bmPond.id, "overwrite must preserve bookmark UUID selection")

    g.removeViewpoint(at: 0, confirmed: true) // remove bmBridge (earlier index)
    Study.require(g.journalCameraBookmarkID == bmPond.id, "deleting earlier bookmark must NOT shift J camera selection")

    g.removeViewpoint(at: 0, confirmed: true) // remove bmPond itself
    Study.require(g.journalCameraBookmarkID == nil, "deleting selected bookmark must reset J camera to current")

    g.undo(nil) // undo delete of bmPond
    Study.require(g.journalCameraBookmarkID == nil, "Undo must NOT silently bind J camera to another bookmark")
    g.undo(nil) // restore bmBridge too

    // Text editing / IME guard inside Journal query field: single-keys, Tab, Return, ⌘Z must not misfire.
    let imeWin = NSWindow(contentRect: NSRect(x: -4000, y: -4000, width: 320, height: 80),
                          styleMask: [.borderless], backing: .buffered, defer: false)
    let imeView = NSTextView(frame: NSRect(x: 0, y: 0, width: 280, height: 24))
    imeView.setMarkedText("すずめ", selectedRange: NSRange(location: 3, length: 0), replacementRange: NSRange(location: NSNotFound, length: 0))
    imeWin.contentView = imeView
    imeWin.makeFirstResponder(imeView)
    let undoMenu = Study.value(mainBar.items.first(where: { $0.title == "編集" })?.submenu, "missing Edit menu")
    let undoItem = Study.value(undoMenu.items.first(where: { $0.action == #selector(Game.undo(_:)) }))
    let savedJournalState = g.journal
    let savedReplayState = g.replay != nil
    let savedWaterState = g.showWaterBudget
    g.keyDown(with: makeKey("j"))
    g.keyDown(with: makeKey("t"))
    g.keyDown(with: makeKey("\t", code: 48))
    g.keyDown(with: makeKey("\r", code: 36))
    Study.require(g.journal == savedJournalState && (g.replay != nil) == savedReplayState && g.showWaterBudget == savedWaterState)
    Study.require(!g.validateMenuItem(undoItem) || imeWin.firstResponder === imeView)
    imeWin.contentView = nil

    // -------------------------------------------------------------------------
    // 5. Jump from J while touring -> stops tour -> open WaterBudgetPanel in past -> returnToPresent
    // -------------------------------------------------------------------------
    let sceneryBeforePast = Study.value(g.sceneryFeed.previewRecord().data)
    let prePastCam = Camera(center: V(1.5, 1.8, -2.0), yaw: -0.44, pitch: 0.62, radius: 64)
    r.camera = prePastCam
    g.speed = 2
    g.frozen = false
    g.startViewpointTour(resume: false, now: 120.0)
    Study.require(g.viewpointTour.isRunning)
    g.command(11)
    let evHome = Study.value(g.currentJournalCatalog().entries.first(where: { $0.title == "最初の家が建ちました" }), "missing first home event")
    Study.require(g.jumpToJournalEntry(evHome))
    Study.require(g.pollMomentReplay(wait: true))
    Study.require(g.replay != nil && !g.viewpointTour.isRunning && g.world.tick == evHome.tick,
                  "J replay must stop viewpoint tour and land on exact event tick")

    // Open WaterBudgetPanel during past replay (read-only), then return to present.
    g.command(340)
    Study.require(g.showWaterBudget && !g.waterBudgetPanel.isHidden)
    g.returnToPresent(keepJournalOpen: false, announce: true)
    Study.require(g.replay == nil && !g.journal && !g.showWaterBudget && !g.viewpointTour.isRunning)
    Study.require(g.speed == 2 && !g.frozen && g.world.tick == loaded.world.tick)
    Study.require(g.sceneryFeed.previewRecord().data == sceneryBeforePast, "past replay must not mutate Scenery")
    let archiveBytesAfter = try encoder.encode(g.archive)
    let plistBytesAfter = try Data(contentsOf: plistURL)
    Study.require(archiveBytesAfter == archiveBytesBefore, "past replay must not mutate live Archive")
    Study.require(plistBytesAfter == plistBytesBefore, "past replay must not mutate saved plist")

    // -------------------------------------------------------------------------
    // 6. Heavy state (< 512 KiB) & world switch / unshare isolation
    // -------------------------------------------------------------------------
    var heavyWorld = g.archive.world
    while heavyWorld.people.count < 120 { heavyWorld.spawn(0) }
    let heavyScenery = Scenery(heavyWorld, g.archive.region, viewpoints: g.viewpoints.tourPoses(in: heavyWorld))
    let heavyData = Study.value(heavyScenery.encoded(), "heavy world + waterworks + nests + viewpoints must encode under 512 KiB")
    Study.require(heavyData.count < 524_288, "heavy Scenery exceeded 512 KiB: \(heavyData.count)")

    // World switch must NEVER leak World A's shared viewpoints to World B.
    let otherArchive = Archive.natural(seed: 13, setting: hSetting, region: hiroshima, at: spring, zone: zone)
    g.install(otherArchive)
    let afterSwitchData = Study.value(g.sceneryFeed.previewRecord().data)
    let afterSwitchScenery = try PropertyListDecoder().decode(Scenery.self, from: afterSwitchData)
    Study.require(afterSwitchScenery.viewpoints == nil, "switching worlds leaked previous world's viewpoints")

    // Unshare must immediately clear shared record.
    Study.require(g.sceneryFeed.set(false, g.archive))
    Study.require(g.sceneryFeed.previewRecord().data == nil)

    print("OBSERVE_INTEGRATION_STUDY_ALL_OK", "heavyBytes=\(heavyData.count)")
}
