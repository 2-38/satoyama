import MetalKit

// Headless, offscreen Metal + real Game/Menus verification for viewpoint history & bookmarks.
// Never opens a visible window, dialog, or touches player preferences/saves.
func viewpointStudy(_ r: Renderer) throws {
    let app = NSApplication.shared
    let mainBar = NSMenu()
    let rootItem = NSMenuItem()
    let appSub = NSMenu(title: "里山")
    rootItem.submenu = appSub
    mainBar.addItem(rootItem)
    app.mainMenu = mainBar

    let g = Game(r, true)
    g.isPaused = true
    g.frame = NSRect(x: 0, y: 0, width: 1440, height: 810)
    g.resize()
    g.installMenus()

    let tempDir = FileManager.default.temporaryDirectory
        .appendingPathComponent("satoyama-viewpoint-study-" + UUID().uuidString, isDirectory: true)
    defer { try? FileManager.default.removeItem(at: tempDir) }
    g.viewpointStore = ViewpointStore(directory: tempDir)

    // Build a deterministic Hiroshima Bay village at tick 488.
    let bay = Region.japan(false)
    var baySetting = Setting(coastline: true, latitude: bay.lat, climate: bay.climate, terrain: 1)
    baySetting.volcano = false
    var bayArchive = Archive(seed: 81, setting: baySetting, region: bay)
    for _ in 0..<488 { bayArchive.forward() }
    bayArchive.world.rain = false
    g.install(bayArchive)
    g.previous = g.world
    r.fraction = 1

    let encoder = JSONEncoder()
    encoder.outputFormatting = .sortedKeys
    let initialWorldData = try encoder.encode(g.world)
    let initialArchiveData = try encoder.encode(g.archive)

    func approxCam(_ a: Camera, _ b: Camera, tol: Float = 1e-5) -> Bool {
        distance(a.center, b.center) < tol &&
        abs(atan2(sin(a.yaw - b.yaw), cos(a.yaw - b.yaw))) < tol &&
        abs(a.pitch - b.pitch) < tol &&
        abs(a.radius - b.radius) < tol
    }

    func makeMenuItem(_ tag: Int) -> NSMenuItem {
        let item = NSMenuItem(title: "", action: #selector(Game.menuCommand(_:)), keyEquivalent: "")
        item.tag = tag
        item.target = g
        return item
    }

    func collectShortcuts(_ menu: NSMenu, into seen: inout [String: String]) {
        for item in menu.items {
            if !item.keyEquivalent.isEmpty {
                let mods = item.keyEquivalentModifierMask.intersection([.command, .shift, .option, .control]).rawValue
                let key = "\(mods):\(item.keyEquivalent)"
                if let prior = seen[key] {
                    Study.fail("shortcut conflict for \(key): '\(prior)' vs '\(item.title)'")
                }
                seen[key] = item.title
            }
            if let sub = item.submenu {
                collectShortcuts(sub, into: &seen)
            }
        }
    }

    // 1. Initial menu validation & shortcut uniqueness.
    Study.require(!g.validateMenuItem(makeMenuItem(200)), "Back must start disabled")
    Study.require(!g.validateMenuItem(makeMenuItem(201)), "Forward must start disabled")
    Study.require(g.validateMenuItem(makeMenuItem(202)), "Register must start enabled")
    Study.require(!g.validateMenuItem(makeMenuItem(290)), "Delete all must start disabled")

    var shortcutMap = [String: String]()
    collectShortcuts(mainBar, into: &shortcutMap)
    let cmdMask = NSEvent.ModifierFlags.command.rawValue
    Study.require(shortcutMap["\(cmdMask):["] == "前の視点へ戻る", "⌘[ must map to Back")
    Study.require(shortcutMap["\(cmdMask):]"] == "次の視点へ進む", "⌘] must map to Forward")
    Study.require(shortcutMap["\(cmdMask):d"] == "この視点を登録", "⌘D must map to Register")
    print("menu_shortcuts_base_ok", shortcutMap.count)

    // Bare single-key commands [, ], d, 1..5 must remain unaffected.
    func makeKey(_ s: String, mods: NSEvent.ModifierFlags = [], code: UInt16 = 0) -> NSEvent {
        Study.value(NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: mods, timestamp: 0,
                                     windowNumber: 0, context: nil, characters: s,
                                     charactersIgnoringModifiers: s, isARepeat: false, keyCode: code))
    }
    let speed0 = g.speed
    g.keyDown(with: makeKey("]"))
    Study.require(g.speed == speed0 + 1, "bare ']' must still increase speed")
    g.keyDown(with: makeKey("["))
    Study.require(g.speed == speed0, "bare '[' must still decrease speed")
    g.keyDown(with: makeKey("1"))
    Study.require(g.tool == 1, "bare '1' must still select food tool")
    g.keyDown(with: makeKey("0"))
    Study.require(g.tool == 0)

    // 2. 4K Real-Device Offscreen Render A -> B -> A (Back) and A -> C/D/U -> A (Bookmark ⌘1).
    let width = 3840, height = 2160
    let desc = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm, width: width, height: height, mipmapped: false)
    desc.storageMode = .shared
    desc.usage = [.renderTarget, .shaderRead]
    let outTex = Study.value(r.device.makeTexture(descriptor: desc), "cannot allocate 4K texture")
    let space = Study.value(CGColorSpace(name: CGColorSpace.sRGB))
    let ciContext = CIContext(mtlDevice: r.device)

    func render4K(_ fileName: String) throws -> (bytes: [UInt8], gpuMs: Double) {
        let cmd = r.draw(g.world, outTex)
        cmd.commit()
        cmd.waitUntilCompleted()
        if let err = cmd.error { throw err }
        let gpuMs = (cmd.gpuEndTime - cmd.gpuStartTime) * 1000.0
        var bytes = [UInt8](repeating: 0, count: width * height * 4)
        bytes.withUnsafeMutableBytes { ptr in
            outTex.getBytes(ptr.baseAddress!, bytesPerRow: width * 4,
                            from: MTLRegionMake2D(0, 0, width, height), mipmapLevel: 0)
        }
        let image = Study.value(CIImage(mtlTexture: outTex, options: [.colorSpace: space])).oriented(.downMirrored)
        try ciContext.writePNGRepresentation(of: image, to: URL(fileURLWithPath: fileName), format: .RGBA8, colorSpace: space)
        return (bytes, gpuMs)
    }

    func pixelDiff(_ a: [UInt8], _ b: [UInt8]) -> (maxDiff: Int, mae: Double, exactRatio: Double) {
        Study.require(a.count == b.count && !a.isEmpty)
        var maxD = 0
        var sumD: Int64 = 0
        var exactPixels = 0
        let totalPixels = a.count / 4
        for i in stride(from: 0, to: a.count, by: 4) {
            let d0 = abs(Int(a[i]) - Int(b[i]))
            let d1 = abs(Int(a[i + 1]) - Int(b[i + 1]))
            let d2 = abs(Int(a[i + 2]) - Int(b[i + 2]))
            let m = max(d0, max(d1, d2))
            if m > maxD { maxD = m }
            if m == 0 { exactPixels += 1 }
            sumD += Int64(d0 + d1 + d2)
        }
        let mae = Double(sumD) / Double(totalPixels * 3)
        let ratio = Double(exactPixels) / Double(totalPixels)
        return (maxD, mae, ratio)
    }

    // Deterministic daylight for pixel-exact A -> B -> A verification.
    r.studySunHour = 14.5

    let cameraA = Camera(center: V(3.4, 1.35, -1.8), yaw: -0.62, pitch: 0.28, radius: 9.2)
    r.camera = cameraA
    // Warm up caches once before capturing A.
    let warmCmd = r.draw(g.world, outTex)
    warmCmd.commit(); warmCmd.waitUntilCompleted()

    // Register Viewpoint A via menu keyEquivalent ⌘D.
    Study.require(mainBar.performKeyEquivalent(with: makeKey("d", mods: .command, code: 2)), "⌘D must trigger registration via mainMenu")
    Study.require(g.viewpoints.bookmarks.count == 1, "Viewpoint A must register")
    let bm1Name = g.viewpoints.bookmarks[0].name
    let bm1Item = makeMenuItem(210)
    Study.require(g.validateMenuItem(bm1Item) && bm1Item.state == .on, "active bookmark must show checkmark")

    let (bytesA, gpuA) = try render4K("view-A-before.png")
    // Render the exact same camera A a second time without moving it to measure baseline GPU repeatability.
    let repeatCmd = r.draw(g.world, outTex)
    repeatCmd.commit(); repeatCmd.waitUntilCompleted()
    var bytesA2 = [UInt8](repeating: 0, count: width * height * 4)
    bytesA2.withUnsafeMutableBytes { ptr in
        outTex.getBytes(ptr.baseAddress!, bytesPerRow: width * 4,
                        from: MTLRegionMake2D(0, 0, width, height), mipmapLevel: 0)
    }
    let diffSameCam = pixelDiff(bytesA, bytesA2)

    // Jump to Viewpoint B (Overview G).
    g.command(9)
    Study.require(!approxCam(r.camera, cameraA, tol: 0.5), "B must differ significantly from A")
    Study.require(g.validateMenuItem(makeMenuItem(200)), "Back must be enabled after jump A->B")
    Study.require(!g.validateMenuItem(makeMenuItem(201)), "Forward must remain disabled after jump")
    let (bytesB, gpuB) = try render4K("view-B-detour.png")
    let diffAB = pixelDiff(bytesA, bytesB)
    Study.require(diffAB.mae > 5.0, "Frame B must visibly differ from Frame A: mae=\(diffAB.mae)")

    // Return A <- B via menu keyEquivalent ⌘[ (JIS keyCode 30).
    Study.require(mainBar.performKeyEquivalent(with: makeKey("[", mods: .command, code: 30)), "⌘[ (JIS) must trigger Back via mainMenu")
    let camAfterBack = r.camera
    Study.require(camAfterBack.center == cameraA.center && camAfterBack.yaw == cameraA.yaw &&
                  camAfterBack.pitch == cameraA.pitch && camAfterBack.radius == cameraA.radius,
                  "Back must restore bit-identical camera parameters")
    Study.require(g.validateMenuItem(makeMenuItem(201)), "Forward must be enabled after Back")
    let (bytesABack, gpuABack) = try render4K("view-A-back.png")
    let diffBack = pixelDiff(bytesA, bytesABack)
    Study.require(diffBack.maxDiff <= 1 && diffBack.mae < 1e-4, "4K A->B->A(Back) mismatch: maxDiff=\(diffBack.maxDiff) mae=\(diffBack.mae)")

    // Forward A -> B via menu keyEquivalent ⌘] (JIS keyCode 42), then wander across modes.
    Study.require(mainBar.performKeyEquivalent(with: makeKey("]", mods: .command, code: 42)), "⌘] (JIS) must trigger Forward via mainMenu")
    Study.require(approxCam(r.camera, g.defaultCamera, tol: 1e-5), "Forward must return to B")

    g.command(10) // bridge
    g.command(42) // follow resident
    Study.require(g.follow != nil)
    g.command(52) // portrait mode
    Study.require(g.portraitMode && g.follow != nil)
    g.command(20) // wildlife
    Study.require(g.wildlifeID != nil && g.follow == nil && !g.portraitMode)
    if !Watch.slots(g.world).isEmpty {
        g.command(43) // bird
        Study.require(g.watchBird)
    }
    if g.world.hasHarbour {
        g.command(50) // ferry
        Study.require(g.watchFerry)
    }
    if !g.cachedCloseLooks(.wood).isEmpty {
        g.command(CloseLook.wood.rawValue)
        Study.require(g.inspectingSite)
    }
    g.command(17) // underground cut
    Study.require(r.underground.mode == 1)
    Study.require(!g.validateMenuItem(makeMenuItem(202)), "Register must be disabled underground")
    Study.require(g.validateMenuItem(makeMenuItem(200)), "Back must stay enabled underground")
    Study.require(g.validateMenuItem(makeMenuItem(210)), "Bookmark recall must stay enabled underground")

    // Recall Bookmark 1 via menu keyEquivalent ⌘1 directly from underground!
    Study.require(mainBar.performKeyEquivalent(with: makeKey("1", mods: .command, code: 18)), "⌘1 must recall Bookmark 1 via mainMenu")
    Study.require(r.underground.mode == 0 && g.follow == nil && g.wildlifeID == nil && !g.watchBird && !g.watchFerry && !g.inspectingSite && !g.portraitMode,
                  "Bookmark recall must cleanly exit underground and detach all tracking")
    let camAfterBm = r.camera
    Study.require(camAfterBm.center == cameraA.center && camAfterBm.yaw == cameraA.yaw &&
                  camAfterBm.pitch == cameraA.pitch && camAfterBm.radius == cameraA.radius,
                  "Bookmark 1 must restore bit-identical camera parameters")
    let (bytesABm, gpuABm) = try render4K("view-A-bookmark.png")
    let diffBm = pixelDiff(bytesA, bytesABm)
    let diffBackVsBm = pixelDiff(bytesABack, bytesABm)
    Study.require(diffBm.maxDiff <= 1 && diffBm.mae < 1e-4, "4K A->wander->Bookmark1 mismatch: maxDiff=\(diffBm.maxDiff) mae=\(diffBm.mae)")

    // 3. Measure 15 warm 4K GPU frames (p50/p95/p99) & cumulative static geometry vertices.
    var gpuSamples = [Double]()
    for _ in 0..<15 {
        let cmd = r.draw(g.world, outTex)
        cmd.commit(); cmd.waitUntilCompleted()
        gpuSamples.append((cmd.gpuEndTime - cmd.gpuStartTime) * 1000.0)
    }
    let sortedGPU = gpuSamples.sorted()
    func pct(_ p: Double) -> Double { sortedGPU[Int(Double(sortedGPU.count - 1) * p)] }
    let vertexStride = MemoryLayout<Vertex>.stride
    let worldVerts = r.worldBatch.verts.length / vertexStride
    let tileVerts = r.tiles.values.reduce(0) { $0 + $1.1.verts.length / vertexStride }
    let cumulativeStaticVerts = worldVerts + tileVerts

    print(String(format: "render_4k_ok name=%@ A=%.2fms B=%.2fms A_back=%.2fms A_bm=%.2fms sameCam_max=%d sameCam_mae=%.8f diffAB_mae=%.2f diffBack_max=%d diffBack_mae=%.8f diffBack_exact=%.6f diffBm_max=%d diffBm_mae=%.8f diffBm_exact=%.6f diffBackVsBm_max=%d camExact=%@ gpu_p50_95_99=%.2f/%.2f/%.2f geometry_static_verts=%d",
                 bm1Name, gpuA, gpuB, gpuABack, gpuABm,
                 diffSameCam.maxDiff, diffSameCam.mae, diffAB.mae,
                 diffBack.maxDiff, diffBack.mae, diffBack.exactRatio,
                 diffBm.maxDiff, diffBm.mae, diffBm.exactRatio,
                 diffBackVsBm.maxDiff,
                 (camAfterBack.center == cameraA.center && camAfterBm.center == cameraA.center) ? "true" : "false",
                 pct(0.5), pct(0.95), pct(0.99), cumulativeStaticVerts))

    r.studySunHour = nil

    // 4. Underground -> Back exits underground without pushing underground camera into Forward stack.
    g.viewpoints.history.clear()
    r.camera = cameraA
    g.command(17) // surface A -> underground
    Study.require(r.underground.mode == 1)
    g.command(200) // Back -> surface A
    Study.require(r.underground.mode == 0 && approxCam(r.camera, cameraA, tol: 1e-6))
    Study.require(!g.validateMenuItem(makeMenuItem(201)), "Underground camera must not enter Forward stack")

    // 5. Globe interaction: presentAtlas disables viewpoint items; finishCreation re-enables; Back recovers pre-globe view.
    r.camera = cameraA
    g.presentAtlas()
    Study.require(g.creation != nil)
    Study.require(!g.validateMenuItem(makeMenuItem(200)) && !g.validateMenuItem(makeMenuItem(202)) && !g.validateMenuItem(makeMenuItem(210)),
                  "Globe mode must disable all viewpoint commands")
    g.finishCreation()
    Study.require(g.creation == nil && g.validateMenuItem(makeMenuItem(200)))
    g.command(200)
    Study.require(approxCam(r.camera, cameraA, tol: 1e-6), "Back after cancelled globe must return to pre-globe viewpoint")

    // 6. Replay interaction: replay allows Back/Forward/Bookmark recall for observation
    // while blocking persistent bookmark writes without mutating replay tick or archive.
    g.command(8) // enter replay
    Study.require(g.replay != nil)
    let replayTickBefore = g.world.tick
    let replaySpeedBefore = g.speed
    let replayFrozenBefore = g.frozen
    let cameraReplayDetour = Camera(center: V(6.5, 1.4, 4.0), yaw: 0.7, pitch: 0.35, radius: 7.5)
    r.camera = cameraReplayDetour
    Study.require(!g.validateMenuItem(makeMenuItem(202)), "Register must disable during replay")
    Study.require(g.validateMenuItem(makeMenuItem(210)), "Bookmark recall must stay enabled during replay")
    g.command(202) // blocked during replay
    Study.require(g.viewpoints.bookmarks.count == 1, "Register must not persist during replay")
    g.command(210) // recall #1 during replay
    Study.require(approxCam(r.camera, cameraA, tol: 1e-6))
    g.command(200) // back to detour pose during replay
    Study.require(approxCam(r.camera, cameraReplayDetour, tol: 1e-5))
    Study.require(g.world.tick == replayTickBefore && g.speed == replaySpeedBefore && g.frozen == replayFrozenBefore,
                  "Viewpoint navigation during replay must not alter replay time or speed")
    g.command(8) // exit replay
    Study.require(g.replay == nil)
    r.camera = cameraReplayDetour
    g.command(202) // register #2 back in live world
    Study.require(g.viewpoints.bookmarks.count == 2)

    // 7. Resize interaction (900x560 -> 1440x810 -> 1920x1080).
    for sz in [NSSize(width: 900, height: 560), NSSize(width: 1440, height: 810), NSSize(width: 1920, height: 1080)] {
        g.frame = NSRect(origin: .zero, size: sz)
        g.resize()
        g.command(210)
        Study.require(approxCam(r.camera, cameraA, tol: 1e-6), "Resize \(sz) must preserve recalled camera")
    }

    // 8. Invalid camera guard on live Game.
    let savedBeforeNaN = r.camera
    r.camera = Camera(center: V(.nan, 1, 0), yaw: 0, pitch: 0.3, radius: 10)
    Study.require(!g.validateMenuItem(makeMenuItem(202)), "NaN camera must disable Register")
    let countBeforeNaN = g.viewpoints.bookmarks.count
    g.command(202)
    Study.require(g.viewpoints.bookmarks.count == countBeforeNaN, "NaN camera must never register")
    r.camera = savedBeforeNaN

    // 9. Readonly guard: reading/recalling allowed, writing/deleting disabled.
    g.readonly = true
    Study.require(g.validateMenuItem(makeMenuItem(210)), "Readonly must still allow bookmark recall")
    Study.require(!g.validateMenuItem(makeMenuItem(202)), "Readonly must disable Register")
    Study.require(!g.validateMenuItem(makeMenuItem(230)), "Readonly must disable Overwrite")
    Study.require(!g.validateMenuItem(makeMenuItem(250)), "Readonly must disable Rename")
    Study.require(!g.validateMenuItem(makeMenuItem(270)), "Readonly must disable Delete")
    Study.require(!g.validateMenuItem(makeMenuItem(290)), "Readonly must disable Delete All")
    g.readonly = false

    // 10. Fill up to maxBookmarks (12), verify ⌘1..⌘9 shortcuts have zero conflicts, test overwrite/rename/delete/reload across worlds!
    for i in g.viewpoints.bookmarks.count..<ViewpointBook.maxBookmarks {
        r.camera = Camera(center: V(Float(i) * 2.1 - 11, 1.3, Float(i % 4) * 4.5 - 6), yaw: Float(i) * 0.4, pitch: 0.32, radius: 6 + Float(i))
        g.command(202)
    }
    Study.require(g.viewpoints.bookmarks.count == ViewpointBook.maxBookmarks)
    Study.require(!g.validateMenuItem(makeMenuItem(202)), "Register must disable at max capacity")
    var fullShortcuts = [String: String]()
    collectShortcuts(mainBar, into: &fullShortcuts)
    for d in 1...9 {
        Study.require(fullShortcuts["\(cmdMask):\(d)"] != nil, "⌘\(d) must be bound in savedViewpointsMenu")
    }
    print("menu_shortcuts_full_ok", fullShortcuts.count)

    // Rename & Overwrite & Delete.
    g.renameViewpoint(at: 0, to: "川と橋の定番")
    Study.require(g.viewpoints.bookmarks[0].name == "川と橋の定番")
    let poseNew = Camera(center: V(4.2, 1.5, -2.2), yaw: -0.45, pitch: 0.31, radius: 8.5)
    r.camera = poseNew
    g.overwriteViewpoint(at: 1, confirmed: true)
    Study.require(approxCam(Camera(g.viewpoints.bookmarks[1].pose), poseNew, tol: 1e-5))
    g.removeViewpoint(at: 11, confirmed: true)
    Study.require(g.viewpoints.bookmarks.count == ViewpointBook.maxBookmarks - 1)

    // 10b. Anti-bloat during manual pan/zoom/repeated jumps & continuous Back/Forward alternation.
    g.viewpoints.history.clear()
    r.camera = cameraA
    for _ in 0..<20 { g.panCamera(dx: 12, dy: -8); g.zoomGarden(0.98) }
    Study.require(!g.viewpoints.history.canGoBack, "manual pan/zoom must never bloat viewpoint history")
    for _ in 0..<8 { g.command(9) } // repeated G must record at most 1 entry
    Study.require(g.viewpoints.history.backStack.count == 1, "repeated G must not bloat history: \(g.viewpoints.history.backStack.count)")
    for _ in 0..<8 { g.command(10) } // repeated R
    Study.require(g.viewpoints.history.backStack.count == 2, "repeated R must not bloat history: \(g.viewpoints.history.backStack.count)")
    for _ in 0..<6 {
        g.command(200) // Back
        g.command(201) // Forward
    }
    Study.require(g.viewpoints.history.backStack.count == 2 && !g.viewpoints.history.canGoForward)

    // 10c. Text-editing guard: when an NSText editor is firstResponder (unshown window, never ordered front),
    // digits and ⌘ viewpoint shortcuts must NOT misfire into Game.
    let offWindow = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 400, height: 200),
                             styleMask: [.titled], backing: .buffered, defer: true)
    let container = NSView(frame: NSRect(x: 0, y: 0, width: 400, height: 200))
    let editor = NSTextView(frame: NSRect(x: 0, y: 0, width: 200, height: 30))
    container.addSubview(g)
    container.addSubview(editor)
    offWindow.contentView = container
    Study.require(offWindow.makeFirstResponder(editor) && offWindow.firstResponder is NSText)
    Study.require(!g.validateMenuItem(makeMenuItem(200)), "⌘[ must disable during text editing")
    Study.require(!g.validateMenuItem(makeMenuItem(201)), "⌘] must disable during text editing")
    Study.require(!g.validateMenuItem(makeMenuItem(202)), "⌘D must disable during text editing")
    Study.require(!g.validateMenuItem(makeMenuItem(210)), "⌘1 must disable during text editing")
    let camBeforeEdit = r.camera
    let toolBeforeEdit = g.tool
    let speedBeforeEdit = g.speed
    let bmCountBeforeEdit = g.viewpoints.bookmarks.count
    let histCountBeforeEdit = g.viewpoints.history.backStack.count
    // AppKit's performKeyEquivalent may return true for a matched-but-disabled menu item
    // without invoking its action; verify zero state changes across all ⌘ and bare keys.
    _ = mainBar.performKeyEquivalent(with: makeKey("1", mods: .command, code: 18))
    _ = mainBar.performKeyEquivalent(with: makeKey("[", mods: .command, code: 30))
    _ = mainBar.performKeyEquivalent(with: makeKey("]", mods: .command, code: 42))
    _ = mainBar.performKeyEquivalent(with: makeKey("d", mods: .command, code: 2))
    g.keyDown(with: makeKey("1"))
    g.keyDown(with: makeKey("2"))
    g.keyDown(with: makeKey("]"))
    g.keyDown(with: makeKey("g"))
    Study.require(g.tool == toolBeforeEdit && g.speed == speedBeforeEdit &&
                  r.camera.center == camBeforeEdit.center &&
                  r.camera.yaw == camBeforeEdit.yaw &&
                  r.camera.pitch == camBeforeEdit.pitch &&
                  r.camera.radius == camBeforeEdit.radius &&
                  g.viewpoints.bookmarks.count == bmCountBeforeEdit &&
                  g.viewpoints.history.backStack.count == histCountBeforeEdit,
                  "digits and ⌘ shortcuts must not misfire during text editing")
    g.removeFromSuperview()
    offWindow.contentView = nil
    print("text_edit_and_antibloat_ok")

    // World switch isolation: installing another world clears history & hides bayArchive bookmarks;
    // mutations in otherArchive must NOT touch bayArchive's persisted bookmarks!
    let expectedCount = g.viewpoints.bookmarks.count
    let bayFileURL = Study.value(g.viewpointStore.fileURL(for: bayArchive.id))
    let bayBytesBeforeOther = try Data(contentsOf: bayFileURL)
    let otherArchive = Archive.natural(seed: 101, setting: baySetting, region: bay)
    g.install(otherArchive)
    Study.require(g.viewpoints.bookmarks.isEmpty && !g.viewpoints.history.canGoBack && !g.viewpoints.history.canGoForward,
                  "Switching to another world must isolate bookmarks and clear history")
    r.camera = Camera(center: V(5, 1.4, -3), yaw: 0.4, pitch: 0.3, radius: 8)
    g.command(202)
    g.renameViewpoint(at: 0, to: "別世界の仮視点")
    g.removeAllViewpoints(confirmed: true)
    let bayBytesAfterOther = try Data(contentsOf: bayFileURL)
    Study.require(bayBytesAfterOther == bayBytesBeforeOther,
                  "Register/rename/delete in another world must not alter bayArchive viewpoints file")

    g.install(bayArchive)
    Study.require(g.viewpoints.bookmarks.count == expectedCount && g.viewpoints.bookmarks[0].name == "川と橋の定番",
                  "Returning to original world must restore its persisted bookmarks")

    // Remove all cleans up sidecar.
    g.removeAllViewpoints(confirmed: true)
    Study.require(g.viewpoints.bookmarks.isEmpty)

    // 11. Final immutability check: live g.archive and g.world are byte-for-byte identical.
    let finalWorldData = try encoder.encode(g.world)
    let finalArchiveData = try encoder.encode(g.archive)
    Study.require(initialWorldData == finalWorldData && initialArchiveData == finalArchiveData,
                  "All viewpoint operations must leave Archive and World byte-for-byte unchanged")

    print("VIEWPOINTS_STUDY_ALL_OK")
}
