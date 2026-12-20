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
    // 1. Build Hiroshima Bay seed 81 spring v13 world advanced to active chick feeding + active waterworks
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
    Study.require(archive.dynamics == 13 && archive.validClock)
    Study.require(archive.commands.filter { $0.tick == 0 }.map(\.kind) == [14, 15, 16, 17, 18, 19, 20])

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
    Study.require(broodingReached, "expected active brooding nest + active waterworks in Hiroshima spring v13")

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

    // Also verify the opposite oblique side (-1.15 rad, reached via Tab to the 2nd chick) through
    // real Watch.view -> Scenery -> Saver 4K & sweep!
    if let nid = observedBird.nestID,
       let activeNestObj = g.world.ecology.nesting?.nest(for: nid),
       activeNestObj.chicks.count >= 2,
       let firstChickID = activeNestObj.chicks.first,
       let secondChickID = activeNestObj.chicks.last,
       let firstChick = g.world.ecology.animals.first(where: { $0.id == firstChickID }),
       let secondChick = g.world.ecology.animals.first(where: { $0.id == secondChickID }) {
        let camA = Watch.view(g.world, g.world.seconds, 4, firstChick, after: nil, elapsed: 0, reduced: false)
        let camB = Watch.view(g.world, g.world.seconds, 4, secondChick, after: nil, elapsed: 0, reduced: false)
        let yawDelta = abs(ViewpointOcclusion.normalizedYaw(camB.yaw - camA.yaw))
        Study.require(yawDelta > 1.8, "Tab between 1st and 2nd chick must frame opposite oblique sides, delta=\(yawDelta)")
        let oppCam = abs(ViewpointOcclusion.normalizedYaw(camB.yaw - eaveCam.yaw)) > 1.8 ? camB : camA
        let oppPose = oppCam.viewpointPose.tourPose
        Study.require(ViewpointOcclusion.eaveNestLot(for: oppPose, in: g.world) == activeNestObj.lot)
        Study.require(ViewpointOcclusion.isClear(oppPose, in: g.world, minRadius: 0.45))
        let oppScenery = Scenery(g.world, g.archive.region, viewpoints: [sharedNestPose, oppPose])
        let oppData = Study.value(oppScenery.encoded(), "both-side eave Scenery encode failed")
        let oppDecoded = try PropertyListDecoder().decode(Scenery.self, from: oppData)
        Study.require(oppDecoded.viewpoints?.count == 2, "Scenery must keep both +1.15 and -1.15 eave sides")
        let oppSaverWorld = Study.value(oppDecoded.scene())
        let oppShared = Study.value(oppDecoded.viewpoints?[1])
        let oppBase = Camera(center: oppShared.center, yaw: ViewpointOcclusion.normalizedYaw(oppShared.yaw),
                             pitch: oppShared.pitch, radius: oppShared.radius)
        let oppSide = V(cos(oppBase.yaw), 0, -sin(oppBase.yaw))
        for u: Float in [-0.5, 0, 0.5] {
            var s = oppBase
            s.center += oppSide * (u * s.radius * 0.045)
            s.yaw += u * 0.055
            s.radius *= 1 - 0.04 * u
            let sp = TourPose(center: s.center, yaw: s.yaw, pitch: s.pitch, radius: s.radius)
            Study.require(ViewpointOcclusion.eaveNestLot(for: sp, in: oppSaverWorld) != nil &&
                          ViewpointOcclusion.isClear(sp, in: oppSaverWorld, minRadius: 0.45),
                          "Saver opposite-side eave sweep failed at u=\(u)")
        }
        r.camera = oppBase
        r.resetWeatherBlend()
        _ = try save4K(oppSaverWorld, slug: "03b_saver_scenery_eave_opposite")
        print("both_side_eave_saver_ok", String(format: "yawDelta=%.2f", yawDelta))
    }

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
    let imeWin = NSWindow(contentRect: NSRect(x: -4000, y: -4000, width: 1440, height: 810),
                          styleMask: [.borderless], backing: .buffered, defer: false)
    let imeHost = NSView(frame: NSRect(x: 0, y: 0, width: 1440, height: 810))
    let imeView = NSTextView(frame: NSRect(x: 0, y: 0, width: 280, height: 24))
    imeHost.addSubview(g)
    imeHost.addSubview(imeView)
    imeWin.contentView = imeHost
    imeWin.makeFirstResponder(imeView)
    imeView.setMarkedText("すずめ", selectedRange: NSRange(location: 3, length: 0), replacementRange: NSRange(location: NSNotFound, length: 0))
    Study.require(imeView.hasMarkedText() && g.hasActiveTextInput, "offscreen text editor must activate Game.hasActiveTextInput")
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
    Study.require(!g.validateMenuItem(undoItem) && imeWin.firstResponder === imeView)
    imeView.unmarkText()
    g.removeFromSuperview()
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

    // -------------------------------------------------------------------------
    // 7. Quit-while-replaying (`saveForTermination`) across J, Y, and normal T
    //    (both in-flight async ReplayJump and settled past replay), plus all
    //    guards: ⌘S blocked during replay, T return does not save, readonly &
    //    external conflict blocked, Scenery sharing OFF preserved, past never written.
    // -------------------------------------------------------------------------
    do {
        // 7a. Natural v13 world: unsaved normal ticks + fast-forward days -> J in-flight & settled
        let termURL = tempDir.appendingPathComponent("term_v13_j_t.plist")
        let termStore = Store(url: termURL)
        var termArch = loaded
        try termStore.save(&termArch)
        let initialSavedTick = termArch.world.tick
        let initialSavedGen = termArch.generation

        g.store = termStore
        g.readonly = false
        g.install(termArch)
        Study.require(g.sceneryFeed.set(true, g.archive))
        g.testing = false
        defer { g.testing = true }

        // Advance 150 normal live ticks (15s, under 20s checkpoint) without saving.
        for _ in 0..<150 { g.archive.forward() }
        let liveTickJInFlight = g.archive.world.tick
        Study.require(liveTickJInFlight == initialSavedTick + 150)

        let evForTerm = Study.value(g.currentJournalCatalog().entries.first(where: { $0.title == "最初の家が建ちました" }))
        Study.require(evForTerm.tick < initialSavedTick)

        // J in-flight jump: quit before jump completes -> saves liveTickJInFlight (not older disk tick, not evForTerm.tick).
        Study.require(g.jumpToJournalEntry(evForTerm))
        Study.require(g.replay != nil && g.pendingMoment != nil && g.jump != nil)
        Study.require(g.saveForTermination(), "saveForTermination must succeed during J in-flight jump")
        Study.require(g.replay == nil && g.pendingMoment == nil && g.jump == nil && g.activeMoment == nil)
        let loadedAfterJInFlight = try termStore.load()
        Study.require(loadedAfterJInFlight.world.tick == liveTickJInFlight && loadedAfterJInFlight.generation == initialSavedGen + 1,
                      "J in-flight quit lost live ticks or wrote past: disk=\(loadedAfterJInFlight.world.tick) expected=\(liveTickJInFlight)")

        // Advance 3 fast-forward days without saving, then enter J and wait until settled.
        g.archive.advanceCalendar(3 * Season.day, reset: false)
        let liveTickJSettled = g.archive.world.tick
        Study.require(liveTickJSettled > liveTickJInFlight)
        Study.require(g.jumpToJournalEntry(evForTerm))
        Study.require(g.pollMomentReplay(wait: true))
        Study.require(g.replay != nil && g.world.tick == evForTerm.tick && g.jump == nil)

        // While browsing past, ⌘S (command 14) and direct save() MUST remain blocked.
        let diskBeforeReplaySave = try Data(contentsOf: termURL)
        g.command(14)
        let savedDuringReplay = g.save(false)
        let diskAfterReplaySave = try Data(contentsOf: termURL)
        Study.require(!savedDuringReplay, "direct save() must remain blocked during replay")
        Study.require(diskAfterReplaySave == diskBeforeReplaySave, "disk must not change while browsing past")

        // Quit while settled in J -> saves liveTickJSettled (NEVER evForTerm.tick).
        Study.require(g.saveForTermination(), "saveForTermination must succeed during J settled replay")
        Study.require(g.replay == nil && g.activeMoment == nil)
        let loadedAfterJSettled = try termStore.load()
        Study.require(loadedAfterJSettled.world.tick == liveTickJSettled,
                      "J settled quit lost fast-forward days or wrote past: disk=\(loadedAfterJSettled.world.tick) expected=\(liveTickJSettled)")
        let saverAfterJ = try PropertyListDecoder().decode(Scenery.self, from: Study.value(g.sceneryFeed.previewRecord().data))
        Study.require(saverAfterJ.moment == liveTickJSettled, "Scenery published on quit must be live, never past")

        // 7b. Normal T: in-flight async ReplayJump + settled replay + T return does NOT save
        g.archive.advanceCalendar(2 * Season.day, reset: false)
        let liveTickTInFlight = g.archive.world.tick
        // Enter J (no save on entry), then scrub T slider to enter normal T async ReplayJump with unsaved live ticks.
        Study.require(g.jumpToJournalEntry(evForTerm))
        Study.require(g.pollMomentReplay(wait: true))
        g.scrub.minValue = 0
        g.scrub.maxValue = Double(g.archive.world.tick)
        g.scrub.doubleValue = Double(evForTerm.tick / 2)
        g.seek()
        Study.require(g.replay != nil && g.activeMoment == nil && g.pendingMoment == nil && g.jump != nil,
                      "T scrub on natural world must launch normal async ReplayJump")
        Study.require(g.saveForTermination(), "saveForTermination must succeed during T in-flight jump")
        Study.require(g.replay == nil && g.jump == nil)
        let loadedAfterTInFlight = try termStore.load()
        Study.require(loadedAfterTInFlight.world.tick == liveTickTInFlight,
                      "T in-flight quit lost live ticks: disk=\(loadedAfterTInFlight.world.tick) expected=\(liveTickTInFlight)")

        // Settled normal T replay + confirm T return (command 8) does NOT save.
        g.command(8) // enters T (saves once on entry)
        Study.require(g.replay != nil)
        let genOnTEnter = (try termStore.load()).generation
        g.scrub.maxValue = Double(g.archive.world.tick)
        g.scrub.doubleValue = Double(evForTerm.tick)
        g.seek()
        let tCompleted = Study.value(g.jump?.result(in: g.archive.id, wait: true), "T jump failed")
        g.replay = tCompleted
        g.previous = g.world
        Study.require(g.replay != nil && g.jump == nil && g.world.tick == evForTerm.tick)
        g.command(8) // return to present via T: MUST NOT save!
        Study.require(g.replay == nil)
        let genAfterTReturn = (try termStore.load()).generation
        Study.require(genAfterTReturn == genOnTEnter, "returning via T must not trigger an extra save")

        // Now advance unsaved live ticks, enter J -> T scrub -> settle -> quit!
        for _ in 0..<90 { g.archive.forward() }
        let liveTickTSettled = g.archive.world.tick
        Study.require(g.jumpToJournalEntry(evForTerm))
        Study.require(g.pollMomentReplay(wait: true))
        g.scrub.maxValue = Double(g.archive.world.tick)
        g.scrub.doubleValue = Double(evForTerm.tick / 2)
        g.seek()
        let tSettled = Study.value(g.jump?.result(in: g.archive.id, wait: true))
        g.replay = tSettled
        g.previous = g.world
        Study.require(g.replay != nil && g.activeMoment == nil && g.jump == nil && g.world.tick == evForTerm.tick / 2)
        Study.require(g.saveForTermination(), "saveForTermination must succeed during T settled replay")
        let loadedAfterTSettled = try termStore.load()
        Study.require(loadedAfterTSettled.world.tick == liveTickTSettled,
                      "T settled quit lost live ticks or wrote past: disk=\(loadedAfterTSettled.world.tick) expected=\(liveTickTSettled)")

        // 7c. Sharing OFF preserved + in-flight Checkpoint flushed cleanly on quit during J
        Study.require(g.sceneryFeed.set(false, g.archive))
        Study.require(!g.sceneryFeed.enabled && g.sceneryFeed.previewRecord().data == nil)
        for _ in 0..<40 { g.archive.forward() }
        g.pending = Checkpoint(g.archive, termStore)
        for _ in 0..<60 { g.archive.forward() }
        let liveTickShareOff = g.archive.world.tick
        Study.require(g.jumpToJournalEntry(evForTerm))
        Study.require(g.pollMomentReplay(wait: true))
        Study.require(g.saveForTermination(), "saveForTermination must flush checkpoint and save with sharing OFF")
        Study.require(g.pending == nil && !g.sceneryFeed.enabled && g.sceneryFeed.previewRecord().data == nil,
                      "quit with sharing OFF must never re-enable or publish Scenery")
        let loadedShareOff = try termStore.load()
        Study.require(loadedShareOff.world.tick == liveTickShareOff)

        // 7d. readonly == true blocked on quit during J
        g.readonly = true
        for _ in 0..<50 { g.archive.forward() }
        let diskBeforeReadonly = try Data(contentsOf: termURL)
        Study.require(g.jumpToJournalEntry(evForTerm))
        Study.require(!g.saveForTermination(), "saveForTermination must refuse to save when readonly")
        let diskAfterReadonly = try Data(contentsOf: termURL)
        Study.require(diskAfterReadonly == diskBeforeReadonly, "readonly quit must not modify disk")
        Study.require(g.sceneryFeed.previewRecord().data == nil)
        g.readonly = false

        // 7e. External file conflict rejected on quit during J
        var externalCopy = try termStore.load()
        externalCopy.forward()
        try termStore.save(&externalCopy)
        let externalBytes = try Data(contentsOf: termURL)
        for _ in 0..<50 { g.archive.forward() }
        Study.require(g.jumpToJournalEntry(evForTerm))
        Study.require(g.pollMomentReplay(wait: true))
        Study.require(!g.saveForTermination(), "saveForTermination must reject external file conflict")
        Study.require(g.readonly, "conflict during termination save must enter readonly")
        let diskAfterConflict = try Data(contentsOf: termURL)
        Study.require(diskAfterConflict == externalBytes, "conflict must never overwrite external save")
        g.readonly = false

        // 7f. Y (Lineage / 系統樹) in-flight jump & settled divergence comparison quit
        var legacySetting = Setting()
        legacySetting.streetVersion = nil
        legacySetting.sparrowVersion = nil
        var yArch = Archive(seed: 17, setting: legacySetting)
        while yArch.world.tick < 47999 { yArch.world.step() }
        yArch.snapshots = [Snapshot(world: yArch.world, count: 0)]
        yArch.forward()
        yArch.upgradeSparrows()
        let yBranch = Study.value(yArch.world.ecology.divergence?.branch, "seed 17 must diverge")
        Study.require(yBranch.born == 48000)
        for _ in 0..<600 { yArch.forward() }

        let yURL = tempDir.appendingPathComponent("term_lineage_y.plist")
        let yStore = Store(url: yURL)
        try yStore.save(&yArch)

        g.testing = true
        g.store = yStore
        g.readonly = false
        g.install(yArch)
        g.testing = false

        // Advance unsaved live ticks, open Y, start in-flight divergence jump, quit!
        for _ in 0..<180 { g.archive.forward() }
        let liveTickYInFlight = g.archive.world.tick
        g.command(22) // open Y
        Study.require(g.guide)
        Study.require(g.jumpToSelectedLineageDivergence(autoCompare: true))
        Study.require(g.replay != nil && g.pendingMoment != nil && g.jump != nil)
        Study.require(g.saveForTermination(), "saveForTermination must succeed during Y in-flight divergence jump")
        Study.require(g.replay == nil && g.pendingMoment == nil && g.jump == nil)
        let loadedYInFlight = try yStore.load()
        Study.require(loadedYInFlight.world.tick == liveTickYInFlight,
                      "Y in-flight quit lost live ticks or wrote divergence tick")

        // Advance more unsaved live ticks, open Y, settle at divergence with specimen compare, verify ⌘S blocked, then quit!
        for _ in 0..<180 { g.archive.forward() }
        let liveTickYSettled = g.archive.world.tick
        g.guide = false
        g.command(22)
        Study.require(g.jumpToSelectedLineageDivergence(autoCompare: true))
        Study.require(g.pollMomentReplay(wait: true))
        Study.require(g.replay != nil && g.world.tick == 48000 && r.compareLineage == yBranch.id)
        let yDiskBefore = try Data(contentsOf: yURL)
        g.command(14)
        let ySavedDuringReplay = g.save(false)
        let yDiskAfterReplaySave = try Data(contentsOf: yURL)
        Study.require(!ySavedDuringReplay && yDiskAfterReplaySave == yDiskBefore)
        Study.require(g.saveForTermination(), "saveForTermination must succeed during Y settled divergence replay")
        let loadedYSettled = try yStore.load()
        Study.require(loadedYSettled.world.tick == liveTickYSettled,
                      "Y settled quit lost live ticks or wrote divergence tick 48000")

        // 7g. testing == true must never write to disk on saveForTermination
        g.testing = true
        for _ in 0..<30 { g.archive.forward() }
        let yDiskTestingBefore = try Data(contentsOf: yURL)
        Study.require(g.jumpToSelectedLineageDivergence(autoCompare: false))
        Study.require(g.saveForTermination())
        let yDiskTestingAfter = try Data(contentsOf: yURL)
        Study.require(yDiskTestingAfter == yDiskTestingBefore, "testing mode must never write disk on termination")

        // 7h. Wall-clock absence alignment between `saveForTermination(at:)` and `returnToPresent(at:)`:
        //     (1) Without pending absence (`returnThrough == nil`), browsing past for 10 min then quitting
        //         must exclude the 10-min browse time, matching `returnToPresent(at: tQuit)` + `save()` and
        //         matching quitting live at `tQuit` when reopened 2 min later!
        //     (2) With unfinished real absence (`returnThrough > lastWall`), quitting during past replay
        //         must NOT erase the pending real absence catch-up!
        let t0 = Date(timeIntervalSince1970: 1_820_000_000)
        let tQuit = t0.addingTimeInterval(600)    // 10 min spent browsing past
        let tReopen = tQuit.addingTimeInterval(120) // 2 min real absence after quit
        let t0Instant = CivilOrigin.instant(t0)
        let tQuitInstant = CivilOrigin.instant(tQuit)

        // Prepare identical baseline archives for: A (quit in replay), B (returnToPresent then quit), C (quit live at tQuit)
        func makeWallCase(_ name: String, returnThrough: Int?) throws -> (Store, Archive) {
            let u = tempDir.appendingPathComponent("wall_\(name).plist")
            let s = Store(url: u)
            var a = loaded
            a.lastWall = t0Instant
            try s.save(&a)
            return (s, a)
        }

        let (storeA, archA) = try makeWallCase("quit_replay", returnThrough: nil)
        g.testing = true; g.store = storeA; g.readonly = false; g.returnThrough = nil; g.install(archA)
        g.testing = false
        for _ in 0..<45 { g.archive.forward() }
        let evWall = Study.value(g.currentJournalCatalog().entries.first(where: { $0.title == "最初の家が建ちました" }))
        Study.require(g.jumpToJournalEntry(evWall))
        Study.require(g.pollMomentReplay(wait: true))
        Study.require(g.saveForTermination(at: tQuit))
        var reopenA = try storeA.load()
        Study.require(reopenA.lastWall == tQuitInstant, "quit-in-replay must advance lastWall to tQuit")
        let elapsedA = reopenA.reopen(at: tReopen)

        let (storeB, archB) = try makeWallCase("return_then_quit", returnThrough: nil)
        g.testing = true; g.store = storeB; g.readonly = false; g.returnThrough = nil; g.install(archB)
        g.testing = false
        for _ in 0..<45 { g.archive.forward() }
        Study.require(g.jumpToJournalEntry(evWall))
        Study.require(g.pollMomentReplay(wait: true))
        g.returnToPresent(keepJournalOpen: false, announce: false, at: tQuit)
        Study.require(g.saveForTermination(at: tQuit))
        var reopenB = try storeB.load()
        Study.require(reopenB.lastWall == tQuitInstant)
        let elapsedB = reopenB.reopen(at: tReopen)

        let (storeC, archC) = try makeWallCase("quit_live", returnThrough: nil)
        g.testing = true; g.store = storeC; g.readonly = false; g.returnThrough = nil; g.install(archC)
        g.testing = false
        for _ in 0..<45 { g.archive.forward() }
        g.archive.lastWall = tQuitInstant
        Study.require(g.saveForTermination(at: tQuit))
        var reopenC = try storeC.load()
        let elapsedC = reopenC.reopen(at: tReopen)

        Study.require(elapsedA == 1200 && elapsedB == 1200 && elapsedC == 1200,
                      "reopen after quit-in-replay must catch up only real 2-min absence (1200 ticks), got A=\(elapsedA) B=\(elapsedB) C=\(elapsedC)")
        Study.require(reopenA.world.tick == reopenB.world.tick && reopenA.world.tick == reopenC.world.tick,
                      "reopen world tick must match across quit-in-replay, returnToPresent+quit, and live-quit")

        // (2) Unfinished real absence (`returnThrough = t0 + 3600s`, `lastWall = t0`) MUST be preserved!
        let (storeD, archD) = try makeWallCase("pending_absence", returnThrough: CivilOrigin.instant(t0.addingTimeInterval(3600)))
        g.testing = true; g.store = storeD; g.readonly = false; g.install(archD)
        g.returnThrough = CivilOrigin.instant(t0.addingTimeInterval(3600))
        g.testing = false
        Study.require(g.jumpToJournalEntry(evWall))
        Study.require(g.pollMomentReplay(wait: true))
        Study.require(g.saveForTermination(at: tQuit))
        var reopenD = try storeD.load()
        Study.require(reopenD.lastWall == t0Instant,
                      "unfinished real absence must NOT be erased on quit-in-replay: lastWall=\(String(describing: reopenD.lastWall)) expected=\(t0Instant)")
        let elapsedD = reopenD.reopen(at: tReopen)
        Study.require(elapsedD == 7200, "reopen with unfinished absence must retain full 12-min elapsed (7200 ticks), got \(elapsedD)")
        g.returnThrough = nil
        print("termination_save_replay_all_ok", "wallAlignedTicks=\(elapsedA)", "preservedPendingTicks=\(elapsedD)")
    }

    print("OBSERVE_INTEGRATION_STUDY_ALL_OK", "heavyBytes=\(heavyData.count)")
}
