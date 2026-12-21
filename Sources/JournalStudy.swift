import AppKit
import CoreImage
import CryptoKit
import MetalKit

/// Headless, offscreen Metal + real `Game`/`Input`/`Menus`/`JournalPanel` verification
/// and 4K evidence capture suite for Item 154 (`J` Journal & shared `MomentReplay`).
/// Never opens a visible window, dialog, or touches player preferences, saves, or screen saver data.
func journalStudy(_ r: Renderer) throws {
    let args = CommandLine.arguments
    let outDir: URL? = {
        guard let i = args.firstIndex(of: "--out"), i + 1 < args.count else { return nil }
        return URL(fileURLWithPath: args[i + 1], isDirectory: true)
    }()
    let auditDir: URL? = {
        guard let i = args.firstIndex(of: "--audit-dir"), i + 1 < args.count else { return nil }
        return URL(fileURLWithPath: args[i + 1], isDirectory: true)
    }()
    if let outDir {
        try FileManager.default.createDirectory(at: outDir, withIntermediateDirectories: true)
    }

    let app = NSApplication.shared
    let mainBar = NSMenu()
    let rootItem = NSMenuItem()
    rootItem.submenu = NSMenu(title: "里山")
    mainBar.addItem(rootItem)
    app.mainMenu = mainBar

    let g = Game(r, true)
    defer {
        _ = g.sceneryFeed.set(false, g.archive)
        g.sceneryFeed.clearTestPreferences()
    }
    g.isPaused = true
    g.frame = NSRect(x: 0, y: 0, width: 1440, height: 810)
    g.resize()
    g.installMenus()

    let tempDir = FileManager.default.temporaryDirectory
        .appendingPathComponent("satoyama-journal-study-" + UUID().uuidString, isDirectory: true)
    defer { try? FileManager.default.removeItem(at: tempDir) }
    try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
    g.viewpointStore = ViewpointStore(directory: tempDir.appendingPathComponent("viewpoints", isDirectory: true))

    let encoder = JSONEncoder()
    encoder.outputFormatting = .sortedKeys

    func pixelDiff(_ a: [UInt8], _ b: [UInt8]) -> (maxDiff: Int, diffPixels: Int, mae: Double, exactRatio: Double) {
        Study.require(a.count == b.count && !a.isEmpty)
        var maxD = 0
        var sumD: Int64 = 0
        var exact = 0
        let pixels = a.count / 4
        for p in 0..<pixels {
            let i = p * 4
            let d0 = abs(Int(a[i]) - Int(b[i]))
            let d1 = abs(Int(a[i + 1]) - Int(b[i + 1]))
            let d2 = abs(Int(a[i + 2]) - Int(b[i + 2]))
            let dm = max(d0, max(d1, d2))
            if dm == 0 { exact += 1 }
            if dm > maxD { maxD = dm }
            sumD += Int64(d0 + d1 + d2)
        }
        return (maxD, pixels - exact, Double(sumD) / Double(pixels * 3), Double(exact) / Double(pixels))
    }

    func sha256Hex(_ data: Data) -> String {
        SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }

    func approxCam(_ a: Camera, _ b: Camera, tol: Float = 1e-4) -> Bool {
        distance(a.center, b.center) < tol &&
        abs(atan2(sin(a.yaw - b.yaw), cos(a.yaw - b.yaw))) < tol &&
        abs(a.pitch - b.pitch) < tol &&
        abs(a.radius - b.radius) < tol
    }

    func makeKey(_ s: String, chars: String? = nil, mods: NSEvent.ModifierFlags = [], code: UInt16 = 0) -> NSEvent {
        Study.value(NSEvent.keyEvent(
            with: .keyDown, location: .zero, modifierFlags: mods, timestamp: 0,
            windowNumber: 0, context: nil, characters: chars ?? s,
            charactersIgnoringModifiers: s, isARepeat: false, keyCode: code
        ))
    }

    func assertHitTestable(_ view: NSView, _ name: String) {
        Study.require(!view.isHiddenOrHasHiddenAncestor, "\(name) unexpectedly hidden")
        let pt = g.hud.convert(NSPoint(x: view.bounds.midX, y: view.bounds.midY), from: view)
        let hit = g.hud.hitTest(pt)
        Study.require(hit === view || (hit?.isDescendant(of: view) == true), "\(name) hitTest failed: got \(String(describing: hit))")
    }

    func capturePanelSnapshot(_ filename: String) throws {
        guard let outDir else { return }
        g.refresh()
        g.layoutSubtreeIfNeeded()
        g.hud.layoutSubtreeIfNeeded()
        g.journalPanel.layoutSubtreeIfNeeded()
        let panel = g.journalPanel
        let frame = panel.frame
        let wrapper = NSView(frame: NSRect(origin: .zero, size: frame.size))
        wrapper.wantsLayer = true
        wrapper.appearance = NSAppearance(named: .darkAqua)
        wrapper.layer?.backgroundColor = NSColor(white: 0.10, alpha: 0.96).cgColor
        wrapper.layer?.cornerRadius = 21

        // Render directly from the real JournalPanel offscreen without creating any NSWindow.
        guard let rep = panel.bitmapImageRepForCachingDisplay(in: panel.bounds) else {
            Study.fail("bitmapImageRepForCachingDisplay failed for \(filename)")
        }
        panel.appearance = NSAppearance(named: .darkAqua)
        panel.wantsLayer = true
        let prevBg = panel.layer?.backgroundColor
        let prevRadius = panel.layer?.cornerRadius ?? 0
        panel.layer?.backgroundColor = NSColor(white: 0.11, alpha: 0.96).cgColor
        panel.layer?.cornerRadius = 21
        panel.cacheDisplay(in: panel.bounds, to: rep)
        panel.layer?.backgroundColor = prevBg
        panel.layer?.cornerRadius = prevRadius

        guard let png = rep.representation(using: .png, properties: [:]) else {
            Study.fail("PNG encoding failed for \(filename)")
        }
        try png.write(to: outDir.appendingPathComponent(filename), options: .atomic)
        print("panel_snapshot", filename, Int(panel.bounds.width), Int(panel.bounds.height), png.count)
    }

    // 4K offscreen Metal capture helper
    let width = 3840, height = 2160
    let desc = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm, width: width, height: height, mipmapped: false)
    desc.storageMode = .shared
    desc.usage = [.renderTarget, .shaderRead]
    let outTex = Study.value(r.device.makeTexture(descriptor: desc), "cannot allocate 4K texture")
    let space = Study.value(CGColorSpace(name: CGColorSpace.sRGB))
    let ciContext = CIContext(mtlDevice: r.device)

    func render4K(_ world: World, saveBaseName: String? = nil, targetJPEGBytes: Int = 2_000_000) throws -> (bytes: [UInt8], sha: String, gpuMs: Double, pngBytes: Int, jpgBytes: Int, jpgQ: Double) {
        r.fraction = 1
        let cmd = r.draw(world, outTex, portrait: nil)
        cmd.commit()
        cmd.waitUntilCompleted()
        if let err = cmd.error { throw err }
        let gpuMs = (cmd.gpuEndTime - cmd.gpuStartTime) * 1000.0

        var bytes = [UInt8](repeating: 0, count: width * height * 4)
        bytes.withUnsafeMutableBytes { ptr in
            outTex.getBytes(ptr.baseAddress!, bytesPerRow: width * 4,
                            from: MTLRegionMake2D(0, 0, width, height), mipmapLevel: 0)
        }
        let sha = sha256Hex(Data(bytes))
        var pngBytes = 0, jpgBytes = 0, jpgQ = 0.0

        if let base = saveBaseName, let outDir {
            let image = Study.value(CIImage(mtlTexture: outTex, options: [.colorSpace: space])).oriented(.downMirrored)
            let pngURL = outDir.appendingPathComponent(base + ".png")
            try ciContext.writePNGRepresentation(of: image, to: pngURL, format: .RGBA8, colorSpace: space)
            pngBytes = (try FileManager.default.attributesOfItem(atPath: pngURL.path)[.size] as? Int) ?? 0

            var bestData: Data?
            var bestQ = 0.90
            for q in [0.96, 0.94, 0.92, 0.90, 0.88, 0.85, 0.82, 0.78, 0.74, 0.70] {
                let opts: [CIImageRepresentationOption: Any] = [
                    CIImageRepresentationOption(rawValue: kCGImageDestinationLossyCompressionQuality as String): q
                ]
                if let data = ciContext.jpegRepresentation(of: image, colorSpace: space, options: opts) {
                    bestData = data
                    bestQ = q
                    if data.count <= targetJPEGBytes + 250_000 { break }
                }
            }
            if let jpgData = bestData {
                try jpgData.write(to: outDir.appendingPathComponent(base + ".jpg"), options: .atomic)
                jpgBytes = jpgData.count
                jpgQ = bestQ
            }
        }
        return (bytes, sha, gpuMs, pngBytes, jpgBytes, jpgQ)
    }

    // -------------------------------------------------------------------------
    // 1. Build Hiroshima Bay seed 81 (2026-12-14 14:00 JST) + 730 days
    // -------------------------------------------------------------------------
    let start = Date(timeIntervalSince1970: 1_797_224_400)
    let zone = TimeZone(secondsFromGMT: 9 * 3600)!
    let hiroshima = Region.japan(false)
    Study.require(hiroshima.name == "広島湾" && hiroshima.climate != nil)
    var setting = Setting()
    setting.coastline = hiroshima.waterFraction > 0.025 && hiroshima.waterFraction < 0.998
    setting.volcano = false
    setting.terrain = 1
    setting.latitude = hiroshima.lat
    setting.climate = hiroshima.climate
    setting.altitude = Float(hiroshima.heights.reduce(0) { $0 + max($1, 0) }) / Float(hiroshima.heights.count)

    var archive = Archive.natural(seed: 81, setting: setting, region: hiroshima, at: start, zone: zone)
    let elapsed730 = archive.reopen(at: start.addingTimeInterval(730.0 * 86400.0))
    let plistURL = tempDir.appendingPathComponent("hiroshima81_730d.plist")
    let store = Store(url: plistURL)
    try store.save(&archive)
    let plistHashBefore = sha256Hex(try Data(contentsOf: plistURL))
    let loaded = try store.load()
    let archiveHashBefore = sha256Hex(try encoder.encode(loaded))

    // Seed isolated scenery feed with live world so we verify replay never overwrites saver data.
    Study.require(g.sceneryFeed.set(true, loaded))
    g.sceneryFeed.publish(loaded, flush: true)
    let saverBefore = g.sceneryFeed.previewRecord().data
    Study.require(saverBefore != nil, "expected isolated scenery snapshot")

    g.install(loaded)
    g.journalHeadline = JournalHeadline.resolve(in: g.archive, elapsed: elapsed730)
    Study.require(!g.journal, "J must never auto-open after absence")

    // Exact survey camera from item143 MilestoneRenderStudy.
    let surveyCam = Camera(center: V(0, 1.5, -2), yaw: -0.44, pitch: 0.64, radius: 104)
    r.camera = surveyCam
    r.resetWeatherBlend()
    g.previous = g.world

    // 4K Live Before + back-to-back baseline repeatability check on identical world & camera
    let liveBefore4K = try render4K(g.world, saveBaseName: "00_live_before_day731")
    r.resetWeatherBlend()
    let liveBeforeRepeat4K = try render4K(g.world)
    let diffSameCam = pixelDiff(liveBefore4K.bytes, liveBeforeRepeat4K.bytes)
    print("4k_live_before", "tick=\(g.world.tick)", "day=\(g.world.day)", "sha=\(liveBefore4K.sha.prefix(16))",
          String(format: "gpu=%.1fms", liveBefore4K.gpuMs), "png=\(liveBefore4K.pngBytes)", "jpg=\(liveBefore4K.jpgBytes)")
    print("4k_same_cam_baseline", "maxDiff=\(diffSameCam.maxDiff)", "diffPixels=\(diffSameCam.diffPixels)",
          String(format: "mae=%.8f exact=%.6f", diffSameCam.mae, diffSameCam.exactRatio))

    // -------------------------------------------------------------------------
    // 2. Open J via real keyboard `j`, inspect layout & hitTest at 1440x810 and 900x560
    // -------------------------------------------------------------------------
    g.keyDown(with: makeKey("j"))
    Study.require(g.journal && !g.journalPanel.isHidden && g.log.isHidden)
    g.refresh()
    g.layoutSubtreeIfNeeded()
    g.hud.layoutSubtreeIfNeeded()
    Study.require(g.bounds.contains(g.journalPanel.frame), "JournalPanel must fit inside 1440x810")
    Study.require(!g.journalPanel.frame.intersects(g.controls.frame), "JournalPanel must not overlap controls")
    Study.require(g.journalPanel.catalog?.totalVisibleCount == loaded.history.count)
    Study.require(g.journalPanel.headlineBanner.isHidden == false && g.journalPanel.headlineActionButton.isEnabled)
    let scope = g.journalPanel.scopeControl
    let total = loaded.history.count
    let milestones = Study.value(g.journalPanel.catalog).milestoneVisibleCount
    Study.require(scope.segmentCount == 3 && scope.selectedSegment == JournalScope.all.rawValue)
    for value in [JournalScope.milestones, .recent12, .all] {
        let x = scope.bounds.width * (CGFloat(value.rawValue) + 0.5) / CGFloat(scope.segmentCount)
        let center = g.hud.convert(NSPoint(x: x, y: scope.bounds.midY), from: scope)
        let hit = g.hud.hitTest(center)
        Study.require(hit === scope || hit?.isDescendant(of: scope) == true, "scope hit failed: \(value.title)")
        scope.selectedSegment = value.rawValue
        Study.require(scope.sendAction(scope.action, to: scope.target))
        let count = value == .all ? total : value == .milestones ? milestones : min(total, 12)
        Study.require(g.journalFilter.scope == value && g.journalPanel.catalog?.entries.count == count)
    }
    let records = g.journalPanel.visibleRowButtons
    Study.require(records.count == total && total > 1)
    assertHitTestable(records[0], "first event")
    assertHitTestable(records[1], "second event")
    g.journalSelectedEvent = records[0].eventNumber
    g.refresh()
    let rowBuilds = g.journalPanel.rowRebuildCount
    g.moveJournalSelection(delta: 1)
    Study.require(g.journalSelectedEvent == records[1].eventNumber)
    g.moveJournalSelection(delta: -1)
    Study.require(g.journalSelectedEvent == records[0].eventNumber)
    Study.require(g.journalPanel.rowRebuildCount == rowBuilds)
    g.journalPanel.scrollSelectedRowIntoView(records[total - 1].eventNumber)
    assertHitTestable(records[total - 1], "last event after scrolling")
    g.journalPanel.scrollSelectedRowIntoView(records[0].eventNumber)
    print("journal_scope_selection_hits_ok", "events=\(total)", "milestones=\(milestones)")
    assertHitTestable(g.journalPanel.headlineActionButton, "headlineActionButton")
    assertHitTestable(g.journalPanel.kindPopup, "kindPopup")
    assertHitTestable(g.journalPanel.datePopup, "datePopup")
    assertHitTestable(g.journalPanel.cameraPopup, "cameraPopup")
    assertHitTestable(g.journalPanel.queryField, "queryField")
    assertHitTestable(Study.value(g.buttons[41], "close button"), "buttons[41]")
    try capturePanelSnapshot("panel_wide_live.png")

    // Narrow minimum window size 900x560 layout & snapshot check
    g.frame = NSRect(x: 0, y: 0, width: 900, height: 560)
    g.resize()
    g.refresh()
    Study.require(g.bounds.contains(g.journalPanel.frame), "JournalPanel must fit inside 900x560")
    Study.require(!g.journalPanel.frame.intersects(g.controls.frame), "JournalPanel must not overlap controls at 900x560")
    try capturePanelSnapshot("panel_narrow_900x560.png")

    // Restore 1440x810
    g.frame = NSRect(x: 0, y: 0, width: 1440, height: 810)
    g.resize()
    g.refresh()

    // -------------------------------------------------------------------------
    // 3. Jump via real J UI to the actual recorded milestones of this natural world
    //    (first home, shukubamachi, first building) and compare 4K frames with T
    // -------------------------------------------------------------------------
    var shotRows = ["slug,event_number,tick,day,clock,jump_ms,gpu_ms,png_bytes,jpg_bytes,jpg_q,j_vs_t_pixel_diff,camera_exact"]

    // First home: click real row button by News.number
    let evHome = Study.value(g.journalPanel.catalog?.entries.first(where: { $0.title == "最初の家が建ちました" }), "missing first home in v12")
    let evBldgExpected = Study.value(g.journalPanel.catalog?.entries.first(where: { $0.title == Archive.firstApartment }), "missing first building in v12")
    let homeRow = Study.value(g.journalPanel.rowButton(forEventNumber: evHome.number), "missing row for first home")
    let t0Home = CFAbsoluteTimeGetCurrent()
    homeRow.performClick(nil)
    Study.require(g.pendingMoment != nil && g.replay != nil && g.frozen)
    Study.require(g.pollMomentReplay(wait: true))
    let jumpMsHome = (CFAbsoluteTimeGetCurrent() - t0Home) * 1000.0
    Study.require(g.world.tick == evHome.tick && g.world.day == evHome.day && g.frozen && approxCam(r.camera, surveyCam))
    Study.require(g.activeMoment?.origin == .journal(eventNumber: evHome.number))
    assertHitTestable(g.journalPanel.returnButton, "returnButton")
    try capturePanelSnapshot("panel_wide_past_day17.png")

    r.resetWeatherBlend()
    let jDay17 = try render4K(g.world, saveBaseName: "01_j_day17_first_home")
    r.resetWeatherBlend()
    let tDay17 = try render4K(g.archive.past(evHome.tick).world)
    let diff17 = pixelDiff(jDay17.bytes, tDay17.bytes)
    Study.require(diff17.maxDiff <= 1 && diff17.mae < 1e-4, "4K first home J vs T mismatch: max=\(diff17.maxDiff) mae=\(diff17.mae)")
    shotRows.append("j_first_home,\(evHome.number),\(evHome.tick),\(g.world.day),\(g.world.clockLabel),\(String(format: "%.2f", jumpMsHome)),\(String(format: "%.2f", jDay17.gpuMs)),\(jDay17.pngBytes),\(jDay17.jpgBytes),\(String(format: "%.2f", jDay17.jpgQ)),\(diff17.maxDiff),true")
    print("4k_first_home_ok", "tick=\(g.world.tick)", "day=\(g.world.day)", "maxDiff=\(diff17.maxDiff)", String(format: "mae=%.8f exact=%.6f jump=%.2fms gpu=%.1fms", diff17.mae, diff17.exactRatio, jumpMsHome, jDay17.gpuMs))

    // Shukubamachi: filter by query "宿場町" + keyboard Return!
    g.journalFilter.query = "宿場町"
    g.refresh()
    let evShuku = Study.value(g.journalPanel.catalog?.entries.first(where: { $0.title == "「宿場町」の時代へ" }), "missing shukubamachi in v12")
    Study.require(g.journalPanel.catalog?.entries.count == 1 && g.journalSelectedEvent == evShuku.number)
    let t0Shuku = CFAbsoluteTimeGetCurrent()
    g.keyDown(with: makeKey("\r", code: 36))
    Study.require(g.pollMomentReplay(wait: true))
    let jumpMsShuku = (CFAbsoluteTimeGetCurrent() - t0Shuku) * 1000.0
    Study.require(g.world.tick == evShuku.tick && g.world.day == evShuku.day && g.frozen && approxCam(r.camera, surveyCam))
    r.resetWeatherBlend()
    let jDay146 = try render4K(g.world, saveBaseName: "02_j_day146_shukubamachi")
    r.resetWeatherBlend()
    let tDay146 = try render4K(g.archive.past(evShuku.tick).world)
    let diff146 = pixelDiff(jDay146.bytes, tDay146.bytes)
    Study.require(diff146.maxDiff <= 1 && diff146.mae < 1e-4, "4K shukubamachi J vs T mismatch: max=\(diff146.maxDiff) mae=\(diff146.mae)")
    shotRows.append("j_shukubamachi,\(evShuku.number),\(evShuku.tick),\(g.world.day),\(g.world.clockLabel),\(String(format: "%.2f", jumpMsShuku)),\(String(format: "%.2f", jDay146.gpuMs)),\(jDay146.pngBytes),\(jDay146.jpgBytes),\(String(format: "%.2f", jDay146.jpgQ)),\(diff146.maxDiff),true")
    print("4k_shukubamachi_ok", "tick=\(g.world.tick)", "day=\(g.world.day)", "maxDiff=\(diff146.maxDiff)", String(format: "mae=%.8f exact=%.6f jump=%.2fms gpu=%.1fms", diff146.mae, diff146.exactRatio, jumpMsShuku, jDay146.gpuMs))

    // First building: jump via Return Headline card button (even while list filter is active!)
    let t0Bldg = CFAbsoluteTimeGetCurrent()
    g.journalPanel.headlineActionButton.performClick(nil)
    Study.require(g.pollMomentReplay(wait: true))
    let jumpMsBldg = (CFAbsoluteTimeGetCurrent() - t0Bldg) * 1000.0
    Study.require(g.world.tick == evBldgExpected.tick && g.world.day == evBldgExpected.day && g.frozen && approxCam(r.camera, surveyCam))
    r.resetWeatherBlend()
    let jApartment = try render4K(g.world, saveBaseName: "03_j_day\(g.world.day)_first_building")
    r.resetWeatherBlend()
    let tApartment = try render4K(g.archive.past(evBldgExpected.tick).world)
    let diffApartment = pixelDiff(jApartment.bytes, tApartment.bytes)
    Study.require(diffApartment.maxDiff <= 1 && diffApartment.mae < 1e-4, "4K first building J vs T mismatch: max=\(diffApartment.maxDiff) mae=\(diffApartment.mae)")
    let bldgNum = Study.value(g.activeMoment?.origin.journalEventNumber)
    shotRows.append("j_first_building,\(bldgNum),\(evBldgExpected.tick),\(g.world.day),\(g.world.clockLabel),\(String(format: "%.2f", jumpMsBldg)),\(String(format: "%.2f", jApartment.gpuMs)),\(jApartment.pngBytes),\(jApartment.jpgBytes),\(String(format: "%.2f", jApartment.jpgQ)),\(diffApartment.maxDiff),true")
    print("4k_first_building_ok", "tick=\(g.world.tick)", "day=\(g.world.day)", "maxDiff=\(diffApartment.maxDiff)", String(format: "mae=%.8f exact=%.6f jump=%.2fms gpu=%.1fms", diffApartment.mae, diffApartment.exactRatio, jumpMsBldg, jApartment.gpuMs))

    // Clear filter via real button
    g.journalPanel.clearFilterButton.performClick(nil)
    Study.require(g.journalFilter.isDefault)

    // -------------------------------------------------------------------------
    // 4. Registered Viewpoint UUID stability (delete earlier bookmark vs delete selected)
    // -------------------------------------------------------------------------
    let poseA = ViewpointPose(center: V(-6, 1.8, 4), yaw: 0.72, pitch: 0.50, radius: 74)
    let poseB = ViewpointPose(center: V(3, 1.5, -1), yaw: -1.10, pitch: 0.48, radius: 52)
    guard case .added(_, let bmA) = g.viewpoints.register(poseA, name: "西の山側", hint: nil, in: g.archive.world),
          case .added(_, let bmB) = g.viewpoints.register(poseB, name: "集落の近く", hint: nil, in: g.archive.world) else {
        Study.fail("failed to register test bookmarks")
    }
    g.refresh()
    // Select bookmark B via real cameraPopup
    g.journalPanel.cameraPopup.selectItem(withTag: 2)
    g.journalPanel.cameraPopup.sendAction(g.journalPanel.cameraPopup.action, to: g.journalPanel.cameraPopup.target)
    Study.require(g.journalCameraBookmarkID == bmB.id)
    Study.require(approxCam(r.camera, Camera(poseB.sanitized(for: g.world)!)))

    // Delete bookmark A (index 0, BEFORE bmB) -> selection must remain on bmB by UUID!
    Study.require(g.viewpoints.remove(at: 0)?.id == bmA.id)
    g.refresh()
    Study.require(g.journalCameraBookmarkID == bmB.id, "deleting earlier bookmark must NOT shift selection to another bookmark")
    let apartmentBookmark = try render4K(g.world, saveBaseName: "04_j_day\(g.world.day)_bookmark")
    print("4k_bookmark_ok", "bm=\(bmB.name)", "sha=\(apartmentBookmark.sha.prefix(16))")

    // Delete bmB itself -> selection must cleanly fall back to nil ("今の視点のまま")
    Study.require(g.viewpoints.remove(at: 0)?.id == bmB.id)
    g.refresh()
    Study.require(g.journalCameraBookmarkID == nil, "deleting selected bookmark must reset to current camera")
    print("bookmark_uuid_ok")

    // -------------------------------------------------------------------------
    // 5. Return to Present via real "現在へ" button + verify 4K pixel & live/file/saver identity
    // -------------------------------------------------------------------------
    g.journalPanel.returnButton.performClick(nil)
    Study.require(g.replay == nil && g.activeMoment == nil && g.pendingMoment == nil && g.momentReturn == nil)
    Study.require(g.world.tick == loaded.world.tick &&
                  r.camera.center == surveyCam.center && r.camera.yaw == surveyCam.yaw &&
                  r.camera.pitch == surveyCam.pitch && r.camera.radius == surveyCam.radius,
                  "camera must be bit-identical on return")

    r.resetWeatherBlend()
    let liveAfter4K = try render4K(g.world, saveBaseName: "05_live_after_return_day731")
    let diffLive = pixelDiff(liveBefore4K.bytes, liveAfter4K.bytes)
    let allowedMAE = max(1e-4, diffSameCam.mae * 4.0)
    let allowedExact = min(0.99999, diffSameCam.exactRatio - 1e-5)
    Study.require(diffLive.mae <= allowedMAE && diffLive.exactRatio >= allowedExact,
                  "4K Live Before vs After Return mismatch: max=\(diffLive.maxDiff) diffPixels=\(diffLive.diffPixels) mae=\(diffLive.mae) exact=\(diffLive.exactRatio) baseline_mae=\(diffSameCam.mae) baseline_exact=\(diffSameCam.exactRatio)")
    let archiveHashAfter = sha256Hex(try encoder.encode(g.archive))
    let plistHashAfter = sha256Hex(try Data(contentsOf: plistURL))
    Study.require(archiveHashAfter == archiveHashBefore, "Live Archive mutated during J replay!")
    Study.require(plistHashAfter == plistHashBefore, "Save plist mutated during J replay!")
    Study.require(g.sceneryFeed.previewRecord().data == saverBefore, "SceneryFeed mutated during J replay!")
    shotRows.append("live_after_return,0,\(g.world.tick),\(g.world.day),\(g.world.clockLabel),0.00,\(String(format: "%.2f", liveAfter4K.gpuMs)),\(liveAfter4K.pngBytes),\(liveAfter4K.jpgBytes),\(String(format: "%.2f", liveAfter4K.jpgQ)),\(diffLive.diffPixels),true")
    print("4k_return_identical_ok", "maxDiff=\(diffLive.maxDiff)", "diffPixels=\(diffLive.diffPixels)", String(format: "mae=%.8f exact=%.6f", diffLive.mae, diffLive.exactRatio))

    // Render short comparison video (Present -> Day 17 -> Day 146 -> first apartment -> Present)
    if let outDir {
        let videoPath = outDir.appendingPathComponent("journal_comparison").path
        let wLive = g.archive.world
        let w17 = g.archive.past(evHome.tick).world
        let w146 = g.archive.past(evShuku.tick).world
        let wApartment = g.archive.past(evBldgExpected.tick).world
        let seq: [(World, Int)] = [(wLive, 45), (w17, 60), (w146, 60), (wApartment, 60), (wLive, 45)]
        var timelineWorlds = [World]()
        for (w, count) in seq {
            for _ in 0..<count { timelineWorlds.append(w) }
        }
        r.camera = surveyCam
        r.resetWeatherBlend()
        try movie(r, videoPath, timelineWorlds.count) { idx in
            if idx == 0 || timelineWorlds[idx].tick != timelineWorlds[idx - 1].tick {
                r.resetWeatherBlend()
            }
            return timelineWorlds[idx]
        }
        print("comparison_video_ok", videoPath + ".mp4", "frames=\(timelineWorlds.count)")
    }

    if let outDir {
        try shotRows.joined(separator: "\n").appending("\n").write(
            to: outDir.appendingPathComponent("journal_4k_shots.csv"),
            atomically: true, encoding: .utf8
        )
    }

    // -------------------------------------------------------------------------
    // 6. Edge Cases: Async cancel, Rapid sequential clicks, World switch mid-jump,
    //    Same-tick selection by News.number, Read-only guards
    // -------------------------------------------------------------------------
    // 6a. Async cancel mid-flight
    Study.require(g.replayMoment(MomentReplayRequest(tick: evBldgExpected.tick, label: "集合住宅", origin: .journal(eventNumber: bldgNum))))
    Study.require(g.pendingMoment != nil)
    g.journalPanel.cancelJumpButton.performClick(nil)
    Study.require(g.pendingMoment == nil && g.replay == nil && approxCam(r.camera, surveyCam))
    print("async_cancel_ok")

    // 6b. Rapid sequential selection (A -> B -> C)
    Study.require(g.replayMoment(MomentReplayRequest(tick: evHome.tick, label: "家", origin: .journal(eventNumber: evHome.number))))
    Study.require(g.replayMoment(MomentReplayRequest(tick: evShuku.tick, label: "宿場町", origin: .journal(eventNumber: evShuku.number))))
    Study.require(g.replayMoment(MomentReplayRequest(tick: evBldgExpected.tick, label: "集合住宅", origin: .journal(eventNumber: bldgNum))))
    Study.require(g.pollMomentReplay(wait: true))
    Study.require(g.world.tick == evBldgExpected.tick && g.activeMoment?.origin == .journal(eventNumber: bldgNum))
    print("rapid_switch_ok")

    // 6c. Read-only guards while in replay (tools 1..5, save, scenery toggle must not mutate)
    g.command(1); Study.require(g.tool == 0)
    g.command(2); Study.require(g.tool == 0)
    g.command(3); Study.require(g.tool == 0)
    g.command(5)
    g.command(14)
    g.command(38) // attempt unshare while in replay must be blocked
    Study.require(g.sceneryFeed.enabled && g.sceneryFeed.previewRecord().data == saverBefore)
    let archiveHashReadOnly = sha256Hex(try encoder.encode(g.archive))
    Study.require(archiveHashReadOnly == archiveHashBefore)
    print("readonly_guards_ok")

    // 6d. Same-tick multiple events distinguished by News.number
    let multiTick = Study.value(g.journalPanel.catalog?.entries.first(where: { $0.sameTickCount >= 2 })?.tick, "expected same-tick multi-event group")
    let sameTickEntries = g.journalPanel.catalog?.entries.filter { $0.tick == multiTick } ?? []
    Study.require(sameTickEntries.count >= 2)
    for entry in sameTickEntries {
        Study.require(g.jumpToJournalEntry(entry))
        if g.pendingMoment != nil { Study.require(g.pollMomentReplay(wait: true)) }
        Study.require(g.world.tick == multiTick && g.journalSelectedEvent == entry.number && g.activeMoment?.origin == .journal(eventNumber: entry.number))
    }
    g.returnToPresent(keepJournalOpen: true)
    print("same_tick_number_ok")

    // 6e. World switch mid-jump
    let otherArchive = Archive.natural(seed: 13, setting: setting, region: hiroshima, at: start, zone: zone)
    Study.require(g.replayMoment(MomentReplayRequest(tick: evBldgExpected.tick, label: "集合住宅", origin: .journal(eventNumber: bldgNum))))
    Study.require(g.pendingMoment != nil)
    g.install(otherArchive)
    Study.require(g.pendingMoment == nil && g.activeMoment == nil && g.momentReturn == nil && g.replay == nil && g.jump == nil)
    Study.require(g.archive.id == otherArchive.id)
    print("world_switch_mid_jump_ok")

    // Reinstall Hiroshima 730d for remaining UI checks
    g.install(loaded)
    g.journalHeadline = JournalHeadline.resolve(in: g.archive, elapsed: elapsed730)

    // -------------------------------------------------------------------------
    // 7. Full Restoration: Camera, Speed, Frozen, Carry, Tracking, Selection,
    //    Underground, Status remaining time, ReturnThrough via 現在へ / T / Esc
    // -------------------------------------------------------------------------
    // Case A: portrait follow + speed=2 + frozen=true + carry=0.73 + statusRemaining + returnThrough
    let customCam = Camera(center: V(4, 2.2, -3), yaw: 0.55, pitch: 0.42, radius: 16)
    r.camera = customCam
    g.speed = 2
    g.frozen = true
    g.carry = 0.73
    g.follow = 0
    g.portraitMode = true
    g.returnThrough = 9_999_999
    g.say("残り時間テスト", 12)
    g.command(11) // open J — must NOT wipe live tracking!
    Study.require(g.follow == 0 && g.portraitMode)
    Study.require(g.jumpToJournalEntry(evHome))
    Study.require(g.pollMomentReplay(wait: true))
    Study.require(g.world.tick == evHome.tick && g.follow == nil && !g.portraitMode)
    // Return via "現在へ"
    g.journalPanel.returnButton.performClick(nil)
    Study.require(g.replay == nil && approxCam(r.camera, customCam))
    Study.require(g.speed == 2 && g.frozen == true && abs(g.carry - 0.73) < 1e-9)
    Study.require(g.follow == 0 && g.portraitMode && g.returnThrough == 9_999_999)
    Study.require(g.status == "残り時間テスト" && g.until > CACurrentMediaTime() + 5)

    // Case B: wildlifeID + speed=1 + frozen=false + carry=0.41 -> return via `T`
    g.releaseFollow()
    g.until = 0
    if let critter = g.world.ecology.animals.first(where: { $0.canObserve }) {
        g.wildlifeID = critter.id
    }
    let expectedWild = g.wildlifeID
    g.speed = 1
    g.frozen = false
    g.carry = 0.41
    Study.require(g.jumpToJournalEntry(evShuku))
    Study.require(g.pollMomentReplay(wait: true))
    g.keyDown(with: makeKey("t"))
    Study.require(g.replay == nil && !g.journal && g.speed == 1 && !g.frozen && abs(g.carry - 0.41) < 1e-9 && g.wildlifeID == expectedWild)

    // Case C: inspectedLot + underground + Esc (1st Esc closes J, 2nd Esc exits replay)
    g.wildlifeID = nil
    g.inspectedLot = 0
    g.renderer.underground.mode = 1
    g.renderer.underground.depth = 14
    g.command(11) // open J — must preserve inspectedLot and underground!
    Study.require(g.inspectedLot == 0 && g.renderer.underground.mode == 1)
    Study.require(g.jumpToJournalEntry(evHome))
    Study.require(g.pollMomentReplay(wait: true))
    Study.require(g.renderer.underground.mode == 0 && g.inspectedLot == nil)
    // 1st Esc closes J panel while remaining in first-home past
    g.keyDown(with: makeKey("\u{1b}", code: 53))
    Study.require(!g.journal && g.replay != nil && g.world.tick == evHome.tick)
    // 2nd Esc returns to Present and restores inspectedLot + underground!
    g.keyDown(with: makeKey("\u{1b}", code: 53))
    Study.require(g.replay == nil && g.inspectedLot == 0 && g.renderer.underground.mode == 1 && g.renderer.underground.depth == 14)
    g.renderer.underground.mode = 0
    g.inspectedLot = nil
    print("full_restoration_ok")

    // -------------------------------------------------------------------------
    // 8. Future-leak prevention when opening J during T replay
    // -------------------------------------------------------------------------
    g.command(8) // enter T replay (starts at tick 0)
    Study.require(g.replay != nil)
    g.scrub.doubleValue = Double(evHome.tick)
    g.seek()
    Study.require(g.world.tick == evHome.tick)
    g.command(11) // open J
    let pastCat = Study.value(g.journalPanel.catalog)
    Study.require(pastCat.entries.allSatisfy { $0.tick <= evHome.tick }, "future event leaked during T replay!")
    Study.require(pastCat.visibleHeadline == nil, "future headline leaked during T replay!")
    Study.require(pastCat.availableYears == [1], "future year leaked during T replay!")
    Study.require(!g.replayMoment(MomentReplayRequest(tick: evBldgExpected.tick, label: "未来", origin: .moment(label: "future"))), "must block jumping past T horizon")
    g.command(8) // exit T replay
    print("future_leak_guard_ok")

    // -------------------------------------------------------------------------
    // 9. IME composition safety (`hasMarkedText()` on real NSTextView)
    // -------------------------------------------------------------------------
    g.command(11)
    let imeView = NSTextView(frame: NSRect(x: 0, y: 0, width: 160, height: 24))
    imeView.setMarkedText("びる", selectedRange: NSRange(location: 2, length: 0), replacementRange: NSRange(location: NSNotFound, length: 0))
    Study.require(imeView.hasMarkedText(), "IME marked text must be active")
    let selBeforeIME = g.journalSelectedEvent
    Study.require(!g.journalPanel.control(g.journalPanel.queryField, textView: imeView, doCommandBy: #selector(NSResponder.insertNewline(_:))))
    Study.require(!g.journalPanel.control(g.journalPanel.queryField, textView: imeView, doCommandBy: #selector(NSResponder.cancelOperation(_:))))
    Study.require(!g.journalPanel.control(g.journalPanel.queryField, textView: imeView, doCommandBy: #selector(NSResponder.moveDown(_:))))
    Study.require(!g.journalPanel.control(g.journalPanel.queryField, textView: imeView, doCommandBy: #selector(NSResponder.moveUp(_:))))
    Study.require(g.replay == nil && g.journal && g.journalSelectedEvent == selBeforeIME, "IME keys must not trigger jump/close/move")

    imeView.unmarkText()
    Study.require(!imeView.hasMarkedText())
    Study.require(g.journalPanel.control(g.journalPanel.queryField, textView: imeView, doCommandBy: #selector(NSResponder.moveDown(_:))))
    Study.require(g.journalSelectedEvent != selBeforeIME, "moveDown must advance selection once IME finishes")
    print("ime_safety_ok")

    // -------------------------------------------------------------------------
    // 10. 200-item live / fast-forward performance & scroll preservation (0 unnecessary rebuilds)
    // -------------------------------------------------------------------------
    var busyArchive = loaded
    for i in 0..<205 {
        busyArchive.record(0, "混雑記録 \(i)")
    }
    g.install(busyArchive)
    g.command(11)
    g.refresh()
    Study.require(g.journalPanel.listScroll.contentView.bounds.origin.y < 1.0, "new world journal must start scrolled to top")
    Study.require(g.journalPanel.catalog?.entries.count == 200 && g.journalPanel.catalog?.evictedCount == busyArchive.serial - 200)
    Study.require(!g.journalPanel.noticeLabel.isHidden && g.journalPanel.noticeLabel.stringValue.contains("200件"))
    try capturePanelSnapshot("panel_wide_200_evicted.png")

    // Scroll down manually and verify live ticks with no new events cause ZERO row/popup rebuilds and preserve scroll.
    let targetScrollY: CGFloat = 220
    g.journalPanel.listScroll.contentView.scroll(to: NSPoint(x: 0, y: targetScrollY))
    g.journalPanel.listScroll.reflectScrolledClipView(g.journalPanel.listScroll.contentView)
    let rebuildsBefore = g.journalPanel.rowRebuildCount
    let popupsBefore = g.journalPanel.popupRebuildCount
    let serialBefore = g.archive.serial
    var advancedQuietTicks = 0
    for _ in 0..<30 {
        let prevSerial = g.archive.serial
        g.archive.forward()
        if g.archive.serial != prevSerial { break }
        advancedQuietTicks += 1
        g.refresh()
    }
    Study.require(advancedQuietTicks > 0 && g.archive.serial == serialBefore)
    Study.require(g.journalPanel.rowRebuildCount == rebuildsBefore, "quiet live ticks must cause 0 row rebuilds")
    Study.require(g.journalPanel.popupRebuildCount == popupsBefore, "quiet live ticks must cause 0 popup rebuilds")
    Study.require(abs(g.journalPanel.listScroll.contentView.bounds.origin.y - targetScrollY) < 1.0, "manual scroll must stay preserved")
    print("live_200_zero_rebuild_ok", "quietTicks=\(advancedQuietTicks)", "scrollY=\(g.journalPanel.listScroll.contentView.bounds.origin.y)")

    // -------------------------------------------------------------------------
    // 11. Old save migration boundary UI rejection vs post-migration success
    // -------------------------------------------------------------------------
    var legacy = Archive(seed: 13)
    for _ in 0..<600 { legacy.forward() }
    legacy.record(1, "旧版の記録")
    for _ in 0..<600 { legacy.forward() }
    legacy.dynamics = 2
    let legURL = tempDir.appendingPathComponent("legacy_ui.plist")
    try PropertyListEncoder().encode(legacy).write(to: legURL, options: .atomic)
    var migrated = try Store(url: legURL).load()
    migrated.record(1, "移行後の記録")
    g.install(migrated)
    g.command(11)
    g.refresh()
    let preRow = Study.value(g.journalPanel.visibleRowButtons.first(where: { $0.entry?.title == "旧版の記録" }))
    let postRow = Study.value(g.journalPanel.visibleRowButtons.first(where: { $0.entry?.title == "移行後の記録" }))
    preRow.performClick(nil)
    Study.require(g.replay == nil && g.pendingMoment == nil, "pre-migration click must NOT enter misleading replay")
    postRow.performClick(nil)
    Study.require(g.pollMomentReplay(wait: true) && g.world.tick == migrated.migration?.world.tick)
    g.returnToPresent()
    print("migration_ui_ok")

    // -------------------------------------------------------------------------
    // 12. Optional audit fixtures verification (`old730`, `many`, `mixed`, `split`)
    // -------------------------------------------------------------------------
    if let auditDir {
        func verifyAudit(_ name: String) throws {
            let plist = auditDir.appendingPathComponent(name + ".plist")
            let csv = auditDir.appendingPathComponent(name + "-worlds.csv")
            guard FileManager.default.fileExists(atPath: plist.path) else { return }
            let origBytes = try Data(contentsOf: plist)
            let a = try Store(url: plist).load()
            g.install(a)
            g.command(11)
            g.refresh()
            let cat = Study.value(g.journalPanel.catalog)

            // Parse reference SHA-256 table
            var refSHA = [Int: String]()
            if let text = try? String(contentsOf: csv, encoding: .utf8) {
                for line in text.split(separator: "\n").dropFirst() {
                    let cols = line.split(separator: ",", omittingEmptySubsequences: false)
                    if cols.count >= 3, let f = Int(cols[0]) {
                        refSHA[f] = String(cols[2])
                    }
                }
            }

            // Pick representative entries (first, middle, last, plus same-tick duplicate-title entries)
            var targets = [JournalEntry]()
            if let first = cat.entries.first { targets.append(first) }
            if cat.entries.count > 2 { targets.append(cat.entries[cat.entries.count / 2]) }
            if let last = cat.entries.last, last.number != targets.first?.number { targets.append(last) }
            if name == "old730" {
                // Verify exact fixed-date historical milestones on the legacy v9 world (days 17, 146, 370).
                for (expectedTick, expectedDay, expectedTitle) in [
                    (1280, 17, "最初の家が建ちました"),
                    (11600, 146, "「宿場町」の時代へ"),
                    (29520, 370, "初めてのビルが完成しました")
                ] {
                    let fixed = Study.value(cat.entries.first(where: { $0.tick == expectedTick && $0.title == expectedTitle }),
                                            "old730 missing fixed milestone tick=\(expectedTick)")
                    Study.require(fixed.day == expectedDay)
                    targets.append(fixed)
                }
            }
            if name == "many" {
                // Verify 4 same-tick identical-title entries remain distinct by News.number
                let dupTick = cat.entries.filter { $0.tick == 4162 }
                Study.require(dupTick.count == 4 && Set(dupTick.map(\.number)).count == 4)
                targets.append(contentsOf: dupTick)
            }
            if name == "split" {
                // Exercise reusable `.lineage(branchID:)` entry point directly!
                if let spec = cat.entries.first(where: { $0.category == 7 }) {
                    Study.require(g.replayMoment(MomentReplayRequest(
                        tick: spec.tick, label: spec.title, origin: .lineage(branchID: 1), keepJournalOpen: false
                    )))
                    Study.require(g.pollMomentReplay(wait: true) && g.world.tick == spec.tick && !g.journal)
                    if let expected = refSHA[spec.tick] {
                        let actualSHA = sha256Hex(try encoder.encode(g.world))
                        Study.require(actualSHA == expected, "split lineage SHA mismatch")
                    }
                    g.returnToPresent()
                    g.command(11)
                }
            }
            for entry in targets where entry.replayability.isReplayable {
                Study.require(g.jumpToJournalEntry(entry))
                if g.pendingMoment != nil { Study.require(g.pollMomentReplay(wait: true)) }
                Study.require(g.world.tick == entry.tick && g.journalSelectedEvent == entry.number)
                if let expected = refSHA[entry.tick] {
                    let actualSHA = sha256Hex(try encoder.encode(g.world))
                    Study.require(actualSHA == expected, "\(name) SHA mismatch at tick \(entry.tick)")
                }
            }
            g.returnToPresent()
            let afterBytes = try Data(contentsOf: plist)
            Study.require(afterBytes == origBytes, "\(name).plist mutated!")
            print("audit_fixture_ok", name, "entries=\(cat.entries.count)", "checked=\(targets.count)")
        }

        for name in ["old730", "many", "mixed", "split"] {
            try verifyAudit(name)
        }
    }

    print("JOURNAL STUDY ALL PASS")
}
