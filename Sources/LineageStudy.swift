import AppKit
import CoreImage
import CryptoKit
import MetalKit

/// Headless, offscreen Metal + real `Game`/`Input`/`Menus`/`LineagePanel`/`JournalPanel` verification
/// and 4K evidence capture suite for Item 154 (Wings / Phylogeny divergence replay & comparison).
/// Never opens a visible window, dialog, or touches player preferences, saves, or screen saver data.
func lineageStudy(_ r: Renderer) throws {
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
        r.reportHUD = nil
        r.compareLineage = nil
    }
    g.isPaused = true
    g.frame = NSRect(x: 0, y: 0, width: 1440, height: 810)
    g.resize()
    g.installMenus()

    let tempDir = FileManager.default.temporaryDirectory
        .appendingPathComponent("satoyama-wings-study-" + UUID().uuidString, isDirectory: true)
    defer { try? FileManager.default.removeItem(at: tempDir) }
    try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
    g.viewpointStore = ViewpointStore(directory: tempDir.appendingPathComponent("viewpoints", isDirectory: true))

    let encoder = JSONEncoder()
    encoder.outputFormatting = .sortedKeys

    func sha256Hex(_ data: Data) -> String {
        SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }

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

    func approxCam(_ a: Camera, _ b: Camera, tol: Float = 1e-4) -> Bool {
        distance(a.center, b.center) < tol &&
        abs(atan2(sin(a.yaw - b.yaw), cos(a.yaw - b.yaw))) < tol &&
        abs(a.pitch - b.pitch) < tol &&
        abs(a.radius - b.radius) < tol
    }

    func makeKey(_ s: String, chars: String? = nil, mods: NSEvent.ModifierFlags = [], code: UInt16 = 0, repeating: Bool = false) -> NSEvent {
        Study.value(NSEvent.keyEvent(
            with: .keyDown, location: .zero, modifierFlags: mods, timestamp: 0,
            windowNumber: 0, context: nil, characters: chars ?? s,
            charactersIgnoringModifiers: s, isARepeat: repeating, keyCode: code
        ))
    }

    func assertHitTestable(_ view: NSView, _ name: String) {
        Study.require(!view.isHiddenOrHasHiddenAncestor, "\(name) unexpectedly hidden")
        let pt = g.hud.convert(NSPoint(x: view.bounds.midX, y: view.bounds.midY), from: view)
        let hit = g.hud.hitTest(pt)
        Study.require(hit === view || (hit?.isDescendant(of: view) == true), "\(name) hitTest failed: got \(String(describing: hit))")
    }

    func capturePanelSnapshot(_ panel: NSView, _ filename: String) throws {
        guard let outDir else { return }
        g.refresh()
        g.layoutSubtreeIfNeeded()
        g.hud.layoutSubtreeIfNeeded()
        panel.layoutSubtreeIfNeeded()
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
            for q in [0.96, 0.94, 0.92, 0.90, 0.88, 0.85, 0.82, 0.78, 0.74, 0.70, 0.65] {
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

    func loadAuditCopy(_ relativePath: String) throws -> (archive: Archive, url: URL, beforeHash: String) {
        guard let auditDir else {
            Study.fail("missing --audit-dir for \(relativePath)")
        }
        let src = auditDir.appendingPathComponent(relativePath)
        Study.require(FileManager.default.fileExists(atPath: src.path), "missing audit file: \(src.path)")
        let dst = tempDir.appendingPathComponent(UUID().uuidString + "-" + src.lastPathComponent)
        try FileManager.default.copyItem(at: src, to: dst)
        let beforeHash = sha256Hex(try Data(contentsOf: dst))
        let archive = try Store(url: dst).load()
        return (archive, dst, beforeHash)
    }

    // -------------------------------------------------------------------------
    // 1. classic-1-extinct.plist: Extinct at Day 31 (tick 73200),
    //    natural divergence at Day 21 08:00 (tick 48000, 13 & 13 adults)
    // -------------------------------------------------------------------------
    let extLoad = try loadAuditCopy("branches/classic-1-extinct.plist")
    let extArchiveBeforeHash = sha256Hex(try encoder.encode(extLoad.archive))

    // Seed isolated scenery feed to verify replay never publishes past state to saver.
    Study.require(g.sceneryFeed.set(true, extLoad.archive))
    g.sceneryFeed.publish(extLoad.archive, flush: true)
    let saverBefore = g.sceneryFeed.previewRecord().data
    Study.require(saverBefore != nil)

    g.install(extLoad.archive)
    let meadowCam = Camera(center: V(0, 1.18, 10), yaw: Float.pi, pitch: 0.19, radius: 7.5)
    r.camera = meadowCam
    g.speed = 2
    g.frozen = true
    g.carry = 0.62
    g.previous = g.world

    // 4K live Day 31 before opening Y
    let extLive4K = try render4K(g.world, saveBaseName: "01_classic1_extinct_live_day31")
    print("4k_extinct_live", "tick=\(g.world.tick)", "day=\(g.world.day)", "sha=\(extLive4K.sha.prefix(16))",
          String(format: "gpu=%.1fms", extLive4K.gpuMs), "png=\(extLive4K.pngBytes)", "jpg=\(extLive4K.jpgBytes)")

    // Open Y via real keyDown("y")
    g.keyDown(with: makeKey("y"))
    Study.require(g.guide && !g.lineagePanel.isHidden && g.log.isHidden)
    g.refresh()
    g.layoutSubtreeIfNeeded()
    g.hud.layoutSubtreeIfNeeded()
    Study.require(g.bounds.contains(g.lineagePanel.frame), "LineagePanel must fit inside 1440x810")
    Study.require(!g.lineagePanel.frame.intersects(g.controls.frame), "LineagePanel must not overlap controls")
    assertHitTestable(g.lineagePanel.divergenceButton, "divergenceButton")
    assertHitTestable(g.lineagePanel.divergenceCompareButton, "divergenceCompareButton")
    assertHitTestable(g.lineagePanel.compareButton, "compareButton")
    assertHitTestable(g.lineagePanel.trackButton, "trackButton")
    assertHitTestable(g.lineagePanel.renameButton, "renameButton")
    assertHitTestable(Study.value(g.buttons[41]), "buttons[41]")

    let extLiveSummary = Study.value(g.lineagePanel.currentSummary)
    Study.require(extLiveSummary.branchID == 58000 && extLiveSummary.divergenceTick == 48000)
    Study.require(extLiveSummary.liveExtinctDay == 31 && !extLiveSummary.comparison.isReady)
    Study.require(!g.lineagePanel.compareButton.isEnabled && g.lineagePanel.divergenceButton.isEnabled && g.lineagePanel.divergenceCompareButton.isEnabled)
    try capturePanelSnapshot(g.lineagePanel, "panel_classic1_extinct_live.png")

    // Compact layout check (900x560)
    g.frame = NSRect(x: 0, y: 0, width: 900, height: 560)
    g.resize()
    g.refresh()
    g.layoutSubtreeIfNeeded()
    Study.require(g.bounds.contains(g.lineagePanel.frame), "LineagePanel must fit inside 900x560")
    Study.require(!g.lineagePanel.frame.intersects(g.controls.frame), "LineagePanel must not overlap controls at 900x560")
    try capturePanelSnapshot(g.lineagePanel, "panel_classic1_extinct_compact.png")

    // At the minimum size, the detail document scrolls underneath fixed commands.
    g.frame.size = NSSize(width: 900, height: 500)
    g.resize()
    g.refresh()
    g.layoutSubtreeIfNeeded()
    let detailScroll = g.lineagePanel.scroll
    let document = Study.value(detailScroll.documentView)
    let bottom = document.bounds.height - detailScroll.contentSize.height
    Study.require(bottom > 0 && g.bounds.contains(g.lineagePanel.frame))
    Study.require(!g.lineagePanel.frame.intersects(g.controls.frame))
    detailScroll.contentView.scroll(to: NSPoint(x: 0, y: bottom))
    detailScroll.reflectScrolledClipView(detailScroll.contentView)
    g.refresh()
    Study.require(abs(detailScroll.contentView.bounds.minY - bottom) <= 1)
    for action in [g.lineagePanel.compareButton, g.lineagePanel.divergenceButton, g.lineagePanel.divergenceCompareButton,
                   g.lineagePanel.trackButton, g.lineagePanel.renameButton] {
        Study.require(!action.frame.intersects(detailScroll.frame))
        assertHitTestable(action, action.title)
    }
    print("lineage_compact_scroll_actions_ok", "viewport=\(detailScroll.contentSize.height)", "scroll=\(bottom)")

    g.frame = NSRect(x: 0, y: 0, width: 1440, height: 810)
    g.resize()
    g.refresh()

    // Modifier-key guard: Command/Control/Option combos must NEVER trigger lineage keys
    g.keyDown(with: makeKey("e", mods: [.command]))
    g.keyDown(with: makeKey("e", repeating: true))
    Study.require(g.replay == nil && g.pendingMoment == nil && g.excursion == nil)

    // Pressing X while extinct in live must NOT set stale compareLineage and must explain why
    g.keyDown(with: makeKey("x"))
    Study.require(r.compareLineage == nil && g.status.contains("絶滅"))

    // Press real `e` to jump to divergence moment via Game.replayMoment(.lineage(branchID: 58000))
    g.keyDown(with: makeKey("e"))
    Study.require(g.pendingMoment != nil)
    Study.require(g.pollMomentReplay(wait: true))
    Study.require(g.replay != nil && g.world.tick == 48000 && g.world.wildTime == 48000)
    Study.require(g.activeMoment?.origin == .lineage(branchID: 58000))
    Study.require(g.guide && !g.lineagePanel.isHidden)

    let extSplitSummary = Study.value(g.lineagePanel.currentSummary)
    Study.require(extSplitSummary.isAtDivergenceMoment)
    Study.require(extSplitSummary.liveExtinctDay == 31 && extSplitSummary.displayedExtinctDay == nil)
    Study.require(extSplitSummary.displayedAncestorAdults == 13 && extSplitSummary.displayedDescendantAdults == 13)
    Study.require(extSplitSummary.comparison.isReady)
    Study.require(g.lineagePanel.compareButton.isEnabled && !g.lineagePanel.renameButton.isEnabled)
    assertHitTestable(g.lineagePanel.returnButton, "returnButton")
    try capturePanelSnapshot(g.lineagePanel, "panel_classic1_extinct_split.png")

    // Past-mode naming prohibition check via real Return key
    let cmdsBeforePastRename = g.archive.commands.count
    g.keyDown(with: makeKey("\r", code: 36))
    Study.require(g.archive.commands.count == cmdsBeforePastRename && g.status.contains("過去再生中"))

    // Capture 4K divergence world (same camera as live)
    r.camera = meadowCam
    let extSplitWorld4K = try render4K(g.world, saveBaseName: "01b_classic1_extinct_split_day21")
    print("4k_extinct_split_world", "tick=\(g.world.tick)", "day=\(g.world.day)", "sha=\(extSplitWorld4K.sha.prefix(16))")

    // Press real `x` at tick 48000 -> real Mesh.specimens comparison of extinct lineage's tick-48000 adults!
    g.keyDown(with: makeKey("x"))
    Study.require(r.compareLineage == 58000)
    g.refresh()
    g.layoutSubtreeIfNeeded()
    Study.require(g.bounds.contains(g.lineagePanel.frame), "compact compare bar must fit in bounds")
    Study.require(g.lineagePanel.frame.minY > g.bounds.height * 0.72, "compact compare bar must stay cleanly above both butterflies")
    assertHitTestable(g.lineagePanel.compareButton, "compact compareButton")
    assertHitTestable(g.lineagePanel.returnButton, "compact returnButton")
    try capturePanelSnapshot(g.lineagePanel, "panel_classic1_extinct_compare_bar.png")
    guard case .ready(_, let extAnc, let extDesc, let extAncN, let extDescN, _, _) = extSplitSummary.comparison else {
        Study.fail("expected ready comparison for classic-1-extinct at 48000")
    }
    let extSplitCompare4K = try render4K(g.world, saveBaseName: "02_classic1_extinct_split_compare_4k")
    print("4k_extinct_split_compare", "tick=\(g.world.tick)", "anc=#\(extAnc.id)(\(extAncN))", "desc=#\(extDesc.id)(\(extDescN))",
          "sha=\(extSplitCompare4K.sha.prefix(16))", String(format: "gpu=%.1fms", extSplitCompare4K.gpuMs),
          "png=\(extSplitCompare4K.pngBytes)", "jpg=\(extSplitCompare4K.jpgBytes)")

    // Verify pixel-exact parity with direct independent archive.past(48000) + Mesh.specimens!
    let directPast48000 = extLoad.archive.past(48000).world
    let directCompare4K = try render4K(directPast48000)
    let diffExtDirect = pixelDiff(extSplitCompare4K.bytes, directCompare4K.bytes)
    Study.require(diffExtDirect.maxDiff == 0 && diffExtDirect.diffPixels == 0, "real UI path must match direct past(48000) specimen render byte-for-byte")
    print("4k_extinct_parity_ok", "maxDiff=\(diffExtDirect.maxDiff)", "diffPixels=\(diffExtDirect.diffPixels)")

    // Short comparison MP4 video for classic-1-extinct flow (Live Day 31 -> Split Day 21 -> X Specimens -> Return Day 31)
    if let outDir {
        let videoBase = outDir.appendingPathComponent("wings_extinct_flow").path
        let savedCam = r.camera
        r.camera = meadowCam
        r.compareLineage = nil
        g.returnToPresentFromLineage()
        g.until = 0
        g.guide = true
        g.refresh()
        g.snapshotHUD()
        let liveWorldSnap = g.world
        let splitWorldSnap = directPast48000

        try movie(r, videoBase, 180) { i in
            if i == 0 {
                g.returnToPresentFromLineage()
                g.until = 0
                g.guide = true
                r.compareLineage = nil
                r.camera = meadowCam
                g.snapshotHUD()
                return liveWorldSnap
            } else if i == 45 {
                _ = g.jumpToSelectedLineageDivergence(autoCompare: false)
                _ = g.pollMomentReplay(wait: true)
                g.until = 0
                r.camera = meadowCam
                g.snapshotHUD()
                return splitWorldSnap
            } else if i == 90 {
                _ = g.toggleLineageComparison()
                g.until = 0
                g.snapshotHUD()
                return splitWorldSnap
            } else if i == 145 {
                g.returnToPresentFromLineage()
                g.guide = true
                r.compareLineage = nil
                r.camera = meadowCam
                g.snapshotHUD()
                return liveWorldSnap
            }
            return i >= 45 && i < 145 ? splitWorldSnap : liveWorldSnap
        }
        r.reportHUD = nil
        r.camera = savedCam
        // Re-enter split compare briefly to test T return cleanly
        _ = g.jumpToSelectedLineageDivergence(autoCompare: true)
        Study.require(g.pollMomentReplay(wait: true) && r.compareLineage == 58000)
        print("video_ok", videoBase + ".mp4")
    }

    // Return to Present via real `t` key -> verify exact MomentReturnState & immutability
    g.keyDown(with: makeKey("t"))
    Study.require(g.replay == nil && !g.guide && r.compareLineage == nil && g.world.tick == 73200)
    Study.require(approxCam(r.camera, meadowCam))
    Study.require(g.speed == 2 && g.frozen == true && abs(g.carry - 0.62) < 1e-9)
    let extArchiveAfterHash = sha256Hex(try encoder.encode(g.archive))
    let extDiskAfterHash = sha256Hex(try Data(contentsOf: extLoad.url))
    Study.require(extArchiveAfterHash == extArchiveBeforeHash, "live archive mutated")
    Study.require(extDiskAfterHash == extLoad.beforeHash, "plist on disk mutated")
    Study.require(g.sceneryFeed.previewRecord().data == saverBefore, "sceneryFeed mutated during replay")
    print("classic1_extinct_return_and_immutability_ok")

    // Also verify one-click `divergenceCompareButton` (and Shift+X) from live
    g.keyDown(with: makeKey("y"))
    g.refresh()
    g.lineagePanel.divergenceCompareButton.performClick(nil)
    Study.require(g.pollMomentReplay(wait: true) && g.world.tick == 48000 && r.compareLineage == 58000)
    g.lineagePanel.returnButton.performClick(nil)
    Study.require(g.replay == nil && g.guide && r.compareLineage == nil && g.world.tick == 73200)
    print("one_click_divergence_compare_ok")

    // -------------------------------------------------------------------------
    // 2. classic-1-split.plist: Existing active X comparison preserved + matches tick 48000
    // -------------------------------------------------------------------------
    let sp1Load = try loadAuditCopy("branches/classic-1-split.plist")
    g.install(sp1Load.archive)
    g.keyDown(with: makeKey("y"))
    g.refresh()
    g.keyDown(with: makeKey("x"))
    Study.require(g.replay == nil && r.compareLineage == 58000)
    let sp1LiveCompare4K = try render4K(g.world, saveBaseName: "03_classic1_live_compare_4k")
    print("4k_classic1_live_compare", "tick=\(g.world.tick)", "sha=\(sp1LiveCompare4K.sha.prefix(16))",
          String(format: "gpu=%.1fms", sp1LiveCompare4K.gpuMs), "png=\(sp1LiveCompare4K.pngBytes)", "jpg=\(sp1LiveCompare4K.jpgBytes)")

    // Jumping to divergence 48000 from classic-1-split matches classic-1-extinct's tick-48000 plate pixel-for-pixel!
    g.keyDown(with: makeKey("e"))
    Study.require(g.pollMomentReplay(wait: true) && g.world.tick == 48000)
    g.keyDown(with: makeKey("x"))
    Study.require(r.compareLineage == 58000)
    let sp1SplitCompare4K = try render4K(g.world)
    let diffSplitVsExtinct = pixelDiff(sp1SplitCompare4K.bytes, extSplitCompare4K.bytes)
    Study.require(diffSplitVsExtinct.maxDiff == 0 && diffSplitVsExtinct.diffPixels == 0, "classic-1-split and classic-1-extinct must produce identical tick-48000 4K specimens")
    g.keyDown(with: makeKey("t"))
    let sp1DiskAfterHash = sha256Hex(try Data(contentsOf: sp1Load.url))
    Study.require(sp1DiskAfterHash == sp1Load.beforeHash)
    print("classic1_split_vs_extinct_exact_match_ok")

    // -------------------------------------------------------------------------
    // 3. south-43-split.plist: Hiroshima Bay multi-speed (b.born=88800 -> exact frame 89269, 9 & 11 adults)
    //    AND 200-item history eviction recovery
    // -------------------------------------------------------------------------
    let s43Load = try loadAuditCopy("branches/south-43-split.plist")
    let s43BeforeArchiveHash = sha256Hex(try encoder.encode(s43Load.archive))
    g.install(s43Load.archive)
    g.keyDown(with: makeKey("y"))
    g.refresh()
    let s43LiveSummary = Study.value(g.lineagePanel.currentSummary)
    Study.require(s43LiveSummary.referenceBranch.born == 88800 && s43LiveSummary.divergenceTick == 89269)
    Study.require(s43LiveSummary.comparison.isReady)

    // Live X comparison at tick 91669
    g.keyDown(with: makeKey("x"))
    Study.require(r.compareLineage == s43LiveSummary.branchID)
    let s43LiveCompare4K = try render4K(g.world, saveBaseName: "04_south43_live_compare_4k")
    print("4k_south43_live_compare", "tick=\(g.world.tick)", "day=\(g.world.day)", "sha=\(s43LiveCompare4K.sha.prefix(16))",
          "png=\(s43LiveCompare4K.pngBytes)", "jpg=\(s43LiveCompare4K.jpgBytes)")

    // Jump to exact frame 89269 (NOT 88800!) via real `e`, then compare via real `x`
    g.keyDown(with: makeKey("e"))
    Study.require(g.pollMomentReplay(wait: true))
    Study.require(g.world.tick == 89269 && g.world.wildTime == 88800 && g.world.day == 1111)
    let s43SplitSummary = Study.value(g.lineagePanel.currentSummary)
    Study.require(s43SplitSummary.isAtDivergenceMoment)
    Study.require(s43SplitSummary.displayedAncestorAdults == 9 && s43SplitSummary.displayedDescendantAdults == 11)
    try capturePanelSnapshot(g.lineagePanel, "panel_south43_split.png")

    g.keyDown(with: makeKey("x"))
    Study.require(r.compareLineage == s43SplitSummary.branchID)
    let s43SplitCompare4K = try render4K(g.world, saveBaseName: "05_south43_split_compare_4k")
    print("4k_south43_split_compare", "tick=\(g.world.tick)", "wildTime=\(g.world.wildTime)", "adults=9/11",
          "sha=\(s43SplitCompare4K.sha.prefix(16))", "png=\(s43SplitCompare4K.pngBytes)", "jpg=\(s43SplitCompare4K.jpgBytes)")
    g.keyDown(with: makeKey("t"))
    Study.require(g.replay == nil && g.world.tick == 91669)
    let s43ArchiveAfterHash = sha256Hex(try encoder.encode(g.archive))
    let s43DiskAfterHash = sha256Hex(try Data(contentsOf: s43Load.url))
    Study.require(s43ArchiveAfterHash == s43BeforeArchiveHash)
    Study.require(s43DiskAfterHash == s43Load.beforeHash)

    // Evict all 200 history slots on a copy of south-43-split -> must STILL replay to exact frame 89269!
    var s43Evicted = s43Load.archive
    for i in 0..<205 { s43Evicted.record(0, "履歴押し出し \(i)") }
    Study.require(!s43Evicted.history.contains(where: { $0.category == 7 }))
    g.install(s43Evicted)
    g.keyDown(with: makeKey("y"))
    g.refresh()
    Study.require(g.lineagePanel.currentSummary?.newsEvicted == true)
    g.keyDown(with: makeKey("x", mods: [.shift]))
    Study.require(g.pollMomentReplay(wait: true) && g.world.tick == 89269 && r.compareLineage == s43SplitSummary.branchID)
    let s43EvictedCompare4K = try render4K(g.world)
    let diffEvicted = pixelDiff(s43EvictedCompare4K.bytes, s43SplitCompare4K.bytes)
    Study.require(diffEvicted.maxDiff == 0 && diffEvicted.diffPixels == 0, "evicted-history divergence compare must match byte-for-byte")
    g.keyDown(with: makeKey("t"))
    print("south43_multispeed_and_eviction_ok")

    // -------------------------------------------------------------------------
    // 4. split.plist (seed 17, SAME Branch.id == 58000, renamed "水辺のチョウ", 10 & 12 adults)
    //    + Cross-world isolation + J -> Y handoff + Ambiguous J guard
    // -------------------------------------------------------------------------
    let sp17Load = try loadAuditCopy("data/split.plist")
    // Install classic-1-extinct first, select 58000, then switch worlds to split.plist (also 58000!)
    g.install(extLoad.archive)
    g.keyDown(with: makeKey("y"))
    g.refresh()
    Study.require(g.selectedLineageID == 58000 && g.lineagePanel.currentSummary?.referenceBranch.name == "川西のヒメチョウ")

    g.install(sp17Load.archive)
    Study.require(g.selectedLineageID == nil && !g.guide && r.compareLineage == nil, "world switch must clear all lineage state")

    // Test J -> Y handoff on renamed branch in split.plist
    g.keyDown(with: makeKey("j"))
    g.refresh()
    let sp17Cat = Study.value(g.journalPanel.catalog)
    let sp17Cat7 = Study.value(sp17Cat.entries.first(where: { $0.category == 7 }))
    Study.require(sp17Cat7.title.contains("川西のヒメチョウ") && sp17Cat7.tick == 48000)
    Study.require(g.jumpToJournalEntry(sp17Cat7))
    Study.require(g.pollMomentReplay(wait: true) && g.world.tick == 48000)
    g.refresh()
    Study.require(!g.journalPanel.lineageActionButton.isHidden, "unambiguous renamed cat-7 event must expose Y handoff button")
    assertHitTestable(g.journalPanel.lineageActionButton, "journalPanel.lineageActionButton")
    try capturePanelSnapshot(g.journalPanel, "panel_seed17_journal_handoff.png")

    // Click handoff button -> switches seamlessly to Y with branch 58000 & compareLineage active!
    g.journalPanel.lineageActionButton.performClick(nil)
    g.refresh()
    Study.require(!g.journal && g.guide && r.compareLineage == 58000)
    let sp17Summary = Study.value(g.lineagePanel.currentSummary)
    Study.require(sp17Summary.referenceBranch.name == "水辺のチョウ")
    Study.require(sp17Summary.displayedAncestorAdults == 10 && sp17Summary.displayedDescendantAdults == 12)
    let sp17Compare4K = try render4K(g.world, saveBaseName: "06_seed17_split_compare_4k")
    let diffWorlds = pixelDiff(sp17Compare4K.bytes, extSplitCompare4K.bytes)
    Study.require(diffWorlds.diffPixels > 1000, "distinct worlds with same Branch.id 58000 must render distinct real specimens")
    print("4k_seed17_split_compare", "adults=10/12", "diffPixelsVsSeed1=\(diffWorlds.diffPixels)",
          "sha=\(sp17Compare4K.sha.prefix(16))", "png=\(sp17Compare4K.pngBytes)", "jpg=\(sp17Compare4K.jpgBytes)")
    g.keyDown(with: makeKey("t"))
    let sp17DiskAfterHash = sha256Hex(try Data(contentsOf: sp17Load.url))
    Study.require(sp17DiskAfterHash == sp17Load.beforeHash)

    // Ambiguous J record (duplicate same-title & same-tick cat-7 news) -> MUST NOT show handoff button!
    var ambigSplit = sp17Load.archive
    let origCat7 = Study.value(ambigSplit.history.first(where: { $0.category == 7 }))
    ambigSplit.history.append(News(number: 99, tick: origCat7.tick, category: 7, title: origCat7.title, day: origCat7.day))
    g.install(ambigSplit)
    g.keyDown(with: makeKey("j"))
    g.refresh()
    let ambigEntry = Study.value(g.journalPanel.catalog?.entries.first(where: { $0.number == origCat7.number }))
    Study.require(g.jumpToJournalEntry(ambigEntry))
    Study.require(g.pollMomentReplay(wait: true))
    g.refresh()
    Study.require(g.resolvedBranchForActiveJournalMoment() == nil && g.journalPanel.lineageActionButton.isHidden, "ambiguous cat-7 event must NOT offer branch handoff")
    g.keyDown(with: makeKey("t"))
    print("j_to_y_unambiguous_and_ambiguous_ok")

    // -------------------------------------------------------------------------
    // 5. Rapid async spam, cancellation, T-horizon future-leak guard, Migration boundary
    // -------------------------------------------------------------------------
    g.install(extLoad.archive)
    let preSpamCam = Camera(center: V(2, 1.5, 6), yaw: 0.4, pitch: 0.3, radius: 12)
    r.camera = preSpamCam
    g.keyDown(with: makeKey("y"))
    g.refresh()
    // Fire 3 rapid divergence jumps, cancel mid-flight -> returns cleanly to live
    g.keyDown(with: makeKey("e"))
    g.keyDown(with: makeKey("e"))
    g.keyDown(with: makeKey("x", mods: [.shift]))
    g.cancelMomentJump()
    Study.require(g.replay == nil && g.pendingMoment == nil && g.pendingLineagePostAction == nil && approxCam(r.camera, preSpamCam))
    // Fire again and let last one settle
    g.keyDown(with: makeKey("e"))
    g.keyDown(with: makeKey("x", mods: [.shift]))
    Study.require(g.pollMomentReplay(wait: true) && g.world.tick == 48000 && r.compareLineage == 58000)
    g.keyDown(with: makeKey("t"))
    Study.require(g.replay == nil && approxCam(r.camera, preSpamCam))

    // T-horizon guard: scrub to tick 10000 (before tick 48000 split) -> Y must NOT leak future branch!
    g.command(8)
    g.scrub.doubleValue = 10000
    g.seek()
    Study.require(g.world.tick == 10000)
    g.keyDown(with: makeKey("y"))
    g.refresh()
    Study.require(g.visibleLineageBranches().isEmpty && g.lineagePanel.currentSummary == nil)
    Study.require(!g.replayMoment(MomentReplayRequest(tick: 48000, label: "未来分岐", origin: .lineage(branchID: 58000), keepJournalOpen: false)))
    g.command(8)

    // Migration boundary UI guard: pre-migration divergence disabled & rejected!
    var migBase = extLoad.archive
    migBase.dynamics = 2
    let migURL = tempDir.appendingPathComponent("wings_mig.plist")
    try PropertyListEncoder().encode(migBase).write(to: migURL, options: .atomic)
    let migLoaded = try Store(url: migURL).load()
    g.install(migLoaded)
    g.keyDown(with: makeKey("y"))
    g.refresh()
    Study.require(!g.lineagePanel.divergenceButton.isEnabled && g.lineagePanel.divergenceCompareButton.isHidden)
    g.keyDown(with: makeKey("e"))
    Study.require(g.replay == nil && g.pendingMoment == nil && g.status.contains("旧版移行前"))
    print("async_spam_horizon_migration_ok")

    // -------------------------------------------------------------------------
    // 6. Q cycling & Small Fish underwater divergence observation (no butterfly confusion)
    // -------------------------------------------------------------------------
    // Build a world with real live fish in the stream + both butterfly & fish lineages at tick 1200
    // to exercise multi-branch Q cycling and fish underwater divergence UX end-to-end.
    var dualArchive = Archive(seed: 3)
    for _ in 0..<1200 { dualArchive.forward() }
    let butterflyDualID = 11200
    let fishID = 11201
    var bfTagged = 0
    var fishTagged = 0
    for i in dualArchive.world.ecology.animals.indices {
        let a = dualArchive.world.ecology.animals[i]
        if a.species == .butterfly && bfTagged < 4 {
            dualArchive.world.ecology.animals[i].branch = butterflyDualID
            bfTagged += 1
        } else if a.species == .fish && fishTagged < 6 {
            dualArchive.world.ecology.animals[i].branch = fishID
            fishTagged += 1
        }
    }
    Study.require(bfTagged > 0 && fishTagged > 0)
    dualArchive.world.ecology.divergence?.branch = Branch(
        id: butterflyDualID, name: "川西のヒメチョウ", born: 1200, generation: 4,
        differences: V(0.18, 0.16, 0.12), acceptance: 0.31, population: bfTagged,
        ancestor: nil, kind: .butterfly, area: "西岸"
    )
    dualArchive.world.ecology.channel = Divergence(kind: .fish)
    dualArchive.world.ecology.channel?.branch = Branch(
        id: fishID, name: "下瀬のアオウオ", born: 1200, generation: 5,
        differences: V(0.19, -0.17, 0.14), acceptance: 0.29, population: fishTagged,
        ancestor: nil, kind: .fish, area: "下流"
    )
    // Snapshot at tick 1200 so archive.past(1200) replays directly to the split moment.
    dualArchive.snapshots = [Snapshot(world: dualArchive.world, count: dualArchive.commands.count)]
    for _ in 0..<600 { dualArchive.forward() }

    g.install(dualArchive)
    g.keyDown(with: makeKey("y"))
    g.refresh()
    Study.require(g.visibleLineageBranches().count == 2)
    Study.require(g.selectedLineageID == butterflyDualID)
    // Cycle with real Q to fish branch
    g.keyDown(with: makeKey("q"))
    Study.require(g.selectedLineageID == fishID)
    g.refresh()
    Study.require(g.lineagePanel.compareButton.isHidden && g.lineagePanel.divergenceCompareButton.isHidden)
    Study.require(g.lineagePanel.divergenceButton.isEnabled && g.lineagePanel.divergenceButton.title.contains("水中"))
    // Pressing X on fish must NOT enable butterfly compareLineage
    g.keyDown(with: makeKey("x"))
    Study.require(r.compareLineage == nil && g.status.contains("小魚"))
    // Pressing E on fish jumps to tick 1200 and focuses underwater camera on a real fish of branch 11201!
    g.keyDown(with: makeKey("e"))
    Study.require(g.pollMomentReplay(wait: true) && g.world.tick == 1200)
    Study.require(r.compareLineage == nil && g.wildlifeID != nil && g.isUnderwaterCamera)
    try capturePanelSnapshot(g.lineagePanel, "panel_fish_divergence.png")
    let fish4K = try render4K(g.world, saveBaseName: "07_fish_divergence_underwater_4k")
    print("4k_fish_divergence_underwater", "wildlifeID=\(g.wildlifeID ?? -1)", "sha=\(fish4K.sha.prefix(16))",
          "png=\(fish4K.pngBytes)", "jpg=\(fish4K.jpgBytes)")
    // Shift+Q cycles cleanly back to butterfly
    g.keyDown(with: makeKey("q", mods: [.shift]))
    Study.require(g.selectedLineageID == butterflyDualID)
    g.keyDown(with: makeKey("t"))
    Study.require(g.replay == nil && g.wildlifeID == nil)
    print("fish_underwater_and_q_cycle_ok")

    // -------------------------------------------------------------------------
    // 7. IME composition guard verification (with JournalPanel active & NSTextView marked text)
    // -------------------------------------------------------------------------
    g.install(sp17Load.archive)
    g.keyDown(with: makeKey("j"))
    let imeView = NSTextView(frame: NSRect(x: 0, y: 0, width: 160, height: 24))
    imeView.setMarkedText("ちょう", selectedRange: NSRange(location: 3, length: 0), replacementRange: NSRange(location: NSNotFound, length: 0))
    Study.require(imeView.hasMarkedText())
    Study.require(!g.journalPanel.control(g.journalPanel.queryField, textView: imeView, doCommandBy: #selector(NSResponder.insertNewline(_:))))
    Study.require(g.replay == nil && !g.guide)
    imeView.unmarkText()
    print("ime_guard_ok")

    print("WINGS STUDY ALL PASS")
}
