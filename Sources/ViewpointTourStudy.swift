import MetalKit

// Headless, offscreen Metal + real Game/Menus/SceneryFeed verification for
// registered-viewpoint touring, explicit screensaver sharing, and Undo/Redo (⌘Z / ⇧⌘Z).
// Never opens a visible window, dialog, or touches player preferences/saves/screensaver.
func viewpointTourStudy(_ r: Renderer) throws {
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
        .appendingPathComponent("satoyama-vptour-study-" + UUID().uuidString, isDirectory: true)
    defer {
        _ = g.sceneryFeed.set(false, g.archive)
        g.sceneryFeed.clearTestPreferences()
        try? FileManager.default.removeItem(at: tempDir)
    }
    g.viewpointStore = ViewpointStore(directory: tempDir)

    let bay = Region.japan(false)
    let baySetting = Setting(coastline: true, volcano: false, latitude: bay.lat, climate: bay.climate, terrain: 1)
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

    func approxCam(_ a: Camera, _ b: Camera, tol: Float = 1e-4) -> Bool {
        distance(a.center, b.center) < tol &&
        abs(atan2(sin(a.yaw - b.yaw), cos(a.yaw - b.yaw))) < tol &&
        abs(a.pitch - b.pitch) < tol &&
        abs(a.radius - b.radius) < tol
    }

    let editMenu = Study.value(mainBar.items.first(where: { $0.title == "編集" })?.submenu, "missing Edit menu")
    let undoItem = Study.value(editMenu.items.first(where: { $0.action == #selector(Game.undo(_:)) }), "missing Undo menu item")
    let redoItem = Study.value(editMenu.items.first(where: { $0.action == #selector(Game.redo(_:)) }), "missing Redo menu item")
    func makeTagItem(_ tag: Int) -> NSMenuItem {
        let item = NSMenuItem(title: "", action: #selector(Game.menuCommand(_:)), keyEquivalent: "")
        item.tag = tag
        item.target = g
        return item
    }

    // 1. Initial disabled state & titles.
    Study.require(!g.validateMenuItem(undoItem) && undoItem.title == "取り消す")
    Study.require(!g.validateMenuItem(redoItem) && redoItem.title == "やり直す")
    Study.require(!g.validateMenuItem(makeTagItem(300)), "tour start must disable before selecting stops")
    Study.require(!g.validateMenuItem(makeTagItem(326)), "saver share must disable before selecting stops")
    Study.require(!g.viewpoints.shareTourWithSaver, "saver share must default OFF")

    // 2. Register 3 distinct viewpoints in Hiroshima Bay & verify Undo/Redo for all 5 edit operations.
    let camBridge = Camera(center: V(0.0, 1.2, -0.8), yaw: 0.0, pitch: 0.36, radius: 8.8)
    let camVillage = Camera(center: V(8.0, 1.35, 4.0), yaw: 2.96, pitch: 0.48, radius: 5.25)
    let camHarbour = Camera(center: V(-11.04, 1.658, -48.73), yaw: 0.583, pitch: 0.219, radius: 9.53)
    let camExtra = Camera(center: V(-3.0, 3.0, 1.0), yaw: -0.58, pitch: 0.81, radius: 48.0)

    r.camera = camBridge
    g.registerCurrentViewpoint(name: "秘密名_橋")
    Study.require(g.viewpoints.bookmarks.count == 1)
    Study.require(g.validateMenuItem(undoItem) && undoItem.title == "視点の登録を取り消す")
    Study.require(!g.validateMenuItem(redoItem) && redoItem.title == "やり直す")

    // Undo + Redo register.
    g.undo(nil)
    Study.require(g.viewpoints.bookmarks.isEmpty)
    Study.require(!g.validateMenuItem(undoItem) && undoItem.title == "取り消す")
    Study.require(g.validateMenuItem(redoItem) && redoItem.title == "視点の登録をやり直す")
    Study.require(g.viewpointStore.loadState(for: g.archive).bookmarks.isEmpty)
    g.redo(nil)
    Study.require(g.viewpoints.bookmarks.count == 1 && g.viewpoints.bookmarks[0].name == "秘密名_橋")
    Study.require(g.viewpointStore.loadState(for: g.archive).bookmarks.count == 1)

    r.camera = camVillage
    g.registerCurrentViewpoint(name: "秘密名_畑")
    r.camera = camHarbour
    g.registerCurrentViewpoint(name: "秘密名_港")
    Study.require(g.viewpoints.bookmarks.count == 3)

    // Rename + Undo + Redo.
    g.renameViewpoint(at: 0, to: "川と橋の定番")
    Study.require(g.viewpoints.bookmarks[0].name == "川と橋の定番")
    Study.require(g.validateMenuItem(undoItem) && undoItem.title == "視点名の変更を取り消す")
    g.undo(nil)
    Study.require(g.viewpoints.bookmarks[0].name == "秘密名_橋")
    Study.require(g.validateMenuItem(redoItem) && redoItem.title == "視点名の変更をやり直す")
    g.redo(nil)
    Study.require(g.viewpoints.bookmarks[0].name == "川と橋の定番")

    // Overwrite + Undo + Redo.
    r.camera = camExtra
    g.overwriteViewpoint(at: 1, confirmed: true)
    Study.require(approxCam(Camera(g.viewpoints.bookmarks[1].pose), camExtra))
    Study.require(g.validateMenuItem(undoItem) && undoItem.title == "視点の上書きを取り消す")
    g.undo(nil)
    Study.require(approxCam(Camera(g.viewpoints.bookmarks[1].pose), camVillage))
    g.redo(nil)
    Study.require(approxCam(Camera(g.viewpoints.bookmarks[1].pose), camExtra))
    g.undo(nil) // Restore camVillage for tour captures.
    Study.require(approxCam(Camera(g.viewpoints.bookmarks[1].pose), camVillage))

    // Remove single + Undo + Redo.
    let idHarbour = g.viewpoints.bookmarks[2].id
    g.removeViewpoint(at: 2, confirmed: true)
    Study.require(g.viewpoints.bookmarks.count == 2)
    Study.require(g.validateMenuItem(undoItem) && undoItem.title == "視点の削除を取り消す")
    g.undo(nil)
    Study.require(g.viewpoints.bookmarks.count == 3 && g.viewpoints.bookmarks[2].id == idHarbour)
    Study.require(g.validateMenuItem(redoItem) && redoItem.title == "視点の削除をやり直す")
    g.redo(nil)
    Study.require(g.viewpoints.bookmarks.count == 2)
    g.undo(nil)
    Study.require(g.viewpoints.bookmarks.count == 3)

    // Remove all + Undo + Redo.
    g.removeAllViewpoints(confirmed: true)
    Study.require(g.viewpoints.bookmarks.isEmpty)
    Study.require(g.validateMenuItem(undoItem) && undoItem.title == "視点の全削除を取り消す")
    g.undo(nil)
    Study.require(g.viewpoints.bookmarks.count == 3)
    Study.require(g.validateMenuItem(redoItem) && redoItem.title == "視点の全削除をやり直す")
    g.redo(nil)
    Study.require(g.viewpoints.bookmarks.isEmpty)
    g.undo(nil)
    Study.require(g.viewpoints.bookmarks.count == 3)
    print("undo_redo_all_five_ops_ok")

    // 3. Write-failure rollback consistency (memory, menu, disk, and undo stack stay in sync!).
    let blockedFile = tempDir.appendingPathComponent("blocked-file")
    try Data("x".utf8).write(to: blockedFile, options: .atomic)
    let goodStore = g.viewpointStore
    g.viewpointStore = ViewpointStore(directory: blockedFile)
    let snapBeforeFail = g.viewpoints.snapshot
    let undoCountBeforeFail = g.viewpointEdits.undoStack.count
    g.renameViewpoint(at: 0, to: "保存失敗テスト")
    Study.require(g.viewpoints.snapshot == snapBeforeFail, "failed rename must roll back memory")
    Study.require(g.viewpointEdits.undoStack.count == undoCountBeforeFail, "failed rename must not push undo")
    g.removeViewpoint(at: 0, confirmed: true)
    Study.require(g.viewpoints.snapshot == snapBeforeFail, "failed delete must roll back memory")
    g.removeAllViewpoints(confirmed: true)
    Study.require(g.viewpoints.snapshot == snapBeforeFail, "failed removeAll must roll back memory")
    r.camera = camExtra
    g.overwriteViewpoint(at: 0, confirmed: true)
    Study.require(g.viewpoints.snapshot == snapBeforeFail, "failed overwrite must roll back memory")
    g.registerCurrentViewpoint(name: "失敗登録")
    Study.require(g.viewpoints.snapshot == snapBeforeFail, "failed register must roll back memory")
    // Undo failure must also roll back cleanly without losing the undo entry!
    g.undo(nil)
    Study.require(g.viewpoints.snapshot == snapBeforeFail && g.viewpointEdits.undoStack.count == undoCountBeforeFail,
                  "failed undo save must roll back without popping undo stack")
    g.viewpointStore = goodStore
    // Also test real POSIX read-only directory where sidecar plist already exists (removeItem fails with EACCES).
    try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: tempDir.path)
    defer { try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: tempDir.path) }
    g.removeAllViewpoints(confirmed: true)
    Study.require(g.viewpoints.snapshot == snapBeforeFail && g.viewpointEdits.undoStack.count == undoCountBeforeFail,
                  "read-only directory removeAll failure must roll back memory and undo stack")
    try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: tempDir.path)
    Study.require(g.viewpointStore.loadState(for: g.archive) == snapBeforeFail, "disk must match rolled-back memory")
    print("write_failure_rollback_ok")

    // 4. Tour stop selection (1..3 ordered), explicit saver sharing (default OFF), privacy, 512KiB & old-host compatibility!
    Study.require(g.sceneryFeed.set(true, g.archive))
    let beforeShareData = Study.value(g.sceneryFeed.previewRecord().data)
    let beforeShareScene = try PropertyListDecoder().decode(Scenery.self, from: beforeShareData)
    Study.require(beforeShareScene.viewpoints == nil, "Scenery viewpoints must be nil while sharing is OFF")

    // Select 3 stops in custom order: Bridge (0) -> Village (1) -> Harbour (2).
    g.command(310) // Bridge #1
    g.command(311) // Village #2
    g.command(312) // Harbour #3
    Study.require(g.viewpoints.tourIDs == g.viewpoints.bookmarks.map(\.id))
    Study.require(!g.viewpoints.shareTourWithSaver, "selecting stops must NOT auto-enable saver sharing")
    let afterSelectData = Study.value(g.sceneryFeed.previewRecord().data)
    let afterSelectScene = try PropertyListDecoder().decode(Scenery.self, from: afterSelectData)
    Study.require(afterSelectScene.viewpoints == nil)

    // Explicitly enable saver sharing for this world!
    g.command(326)
    Study.require(g.viewpoints.shareTourWithSaver)
    let sharedData = Study.value(g.sceneryFeed.previewRecord().data)
    Study.require(sharedData.count < 524_288, "shared Scenery must stay under 512 KiB: \(sharedData.count)")
    // Privacy scan: NO bookmark names, NO UUID strings, NO geographic latitude/source strings!
    for forbidden in ["川と橋の定番", "秘密名_畑", "秘密名_港", g.archive.id.uuidString, g.viewpoints.bookmarks[0].id.uuidString, bay.name ?? "広島湾"] {
        Study.require(sharedData.range(of: Data(forbidden.utf8)) == nil, "Scenery must NEVER leak '\(forbidden)'")
    }
    let decodedShared = try PropertyListDecoder().decode(Scenery.self, from: sharedData)
    let sharedViews = Study.value(decodedShared.viewpoints)
    Study.require(sharedViews.count == 3)
    Study.require(approxCam(Camera(center: sharedViews[0].center, yaw: sharedViews[0].yaw, pitch: sharedViews[0].pitch, radius: sharedViews[0].radius), camBridge))
    Study.require(approxCam(Camera(center: sharedViews[1].center, yaw: sharedViews[1].yaw, pitch: sharedViews[1].pitch, radius: sharedViews[1].radius), camVillage))
    Study.require(approxCam(Camera(center: sharedViews[2].center, yaw: sharedViews[2].yaw, pitch: sharedViews[2].pitch, radius: sharedViews[2].radius), camHarbour))

    // Old-host compatibility: decode new Scenery data (with viewpoints) into a legacy struct lacking `viewpoints`.
    struct LegacySceneryProbe: Decodable {
        let seed: UInt64
        let time: Int
        let era: Int
        let terrain: Int
        let rain: Bool
        let coast: Bool
        let mountain: Bool
        let uses: [Use]
    }
    let legacyDecoded = try PropertyListDecoder().decode(LegacySceneryProbe.self, from: sharedData)
    Study.require(legacyDecoded.seed == g.world.setting.seed && legacyDecoded.era == g.world.era && legacyDecoded.uses.count == 36)
    print("scenery_privacy_size_compat_ok bytes=\(sharedData.count) views=\(sharedViews.count)")

    // 4b. Oversized / unencodable Scenery failure must clear prior shared data rather than leaving stale viewpoints!
    let scratch = SceneryFeed(inMemory: true)
    Study.require(g.sceneryFeed.inMemory && scratch.previewRecord().data == nil)
    Study.require(scratch.writeForStudy(decodedShared))
    Study.require(scratch.previewRecord().data != nil)
    var oversized = Scenery(g.world, bay, viewpoints: sharedViews)
    oversized.heights = Data(repeating: 1, count: 600_000)
    Study.require(oversized.encoded() == nil, "600KB heights payload must exceed 512KiB budget")
    Study.require(!scratch.writeForStudy(oversized), "share of oversized Scenery must return false")
    Study.require(scratch.previewRecord().data == nil,
                  "failed Scenery.share must clear prior shared record so stale viewpoints cannot persist")
    Study.require(g.sceneryFeed.previewRecord().data == sharedData, "study records crossed between games")
    // Invalid (NaN) viewpoint passed into Scenery.init must be dropped cleanly without poisoning valid scene.
    let nanScenery = Scenery(g.world, bay, viewpoints: [TourPose(center: V(.nan, 1, 0), yaw: 0, pitch: 0.3, radius: 10)])
    Study.require(nanScenery.viewpoints == nil && nanScenery.encoded() != nil)
    print("scenery_encode_failure_cleanup_ok")

    // 5. Coordinator-requested edge checks:
    // 5a. Share ON -> rename & delete -> explicit Share OFF -> Undo & Redo must NEVER resurrect sharing!
    // Also test while frozen (paused) at the EXACT SAME tick!
    g.frozen = true
    let pausedTick = g.world.tick
    g.renameViewpoint(at: 0, to: "一時改名")
    g.removeViewpoint(at: 2, confirmed: true) // removes Harbour from tour too
    let afterDelShared = try PropertyListDecoder().decode(Scenery.self, from: Study.value(g.sceneryFeed.previewRecord().data))
    Study.require(afterDelShared.viewpoints?.count == 2, "deleting shared stop must immediately update Scenery")

    // Explicitly turn sharing OFF while paused at identical tick!
    g.command(326)
    Study.require(!g.viewpoints.shareTourWithSaver && g.world.tick == pausedTick)
    let afterOffData = Study.value(g.sceneryFeed.previewRecord().data)
    let afterOffScene = try PropertyListDecoder().decode(Scenery.self, from: afterOffData)
    Study.require(afterOffScene.viewpoints == nil, "unsharing while paused at identical tick must clear Scenery viewpoints immediately")

    // Undo delete, Undo rename, Redo rename, Redo delete -> sharing MUST stay OFF in memory, disk, AND Scenery!
    g.undo(nil) // restores Harbour
    Study.require(g.viewpoints.bookmarks.count == 3 && !g.viewpoints.shareTourWithSaver)
    let s1 = try PropertyListDecoder().decode(Scenery.self, from: Study.value(g.sceneryFeed.previewRecord().data))
    Study.require(s1.viewpoints == nil)
    g.undo(nil) // restores name
    Study.require(g.viewpoints.bookmarks[0].name == "川と橋の定番" && !g.viewpoints.shareTourWithSaver)
    let s2 = try PropertyListDecoder().decode(Scenery.self, from: Study.value(g.sceneryFeed.previewRecord().data))
    Study.require(s2.viewpoints == nil)
    g.redo(nil)
    Study.require(!g.viewpoints.shareTourWithSaver)
    g.undo(nil)
    Study.require(g.viewpoints.bookmarks[0].name == "川と橋の定番" && !g.viewpoints.shareTourWithSaver)

    // 5b. Unrelated tour reorder must NOT be rewound by Undo of an earlier rename!
    g.renameViewpoint(at: 1, to: "改名畑")
    // Explicitly reorder tour: clear -> Harbour(2), Bridge(0), Village(1).
    g.command(325)
    g.command(312)
    g.command(310)
    g.command(311)
    let customOrder = g.viewpoints.tourIDs
    g.undo(nil) // Undo rename of Village
    Study.require(g.viewpoints.bookmarks[1].name == "秘密名_畑")
    Study.require(g.viewpoints.tourIDs == customOrder, "undoing rename must NOT rewind newer tour selection order")

    // Restore order Bridge(0), Village(1), Harbour(2) and re-enable sharing for async race check.
    g.command(325)
    g.command(310); g.command(311); g.command(312)
    g.command(326)
    Study.require(g.viewpoints.shareTourWithSaver)

    // 5c. Async queue stale-write guard + paused identical-tick world switch!
    // Queue non-flushed async publish for bayArchive (with 3 shared viewpoints), then IMMEDIATELY switch
    // to another paused world at the EXACT SAME tick (488) with sharing OFF, and drain queue!
    g.sceneryFeed.publish(g.archive, flush: false)
    var worldB = Archive(seed: 13, setting: baySetting, region: bay)
    for _ in 0..<488 { worldB.forward() }
    Study.require(worldB.world.tick == bayArchive.world.tick)
    g.install(worldB)
    g.sceneryFeed.flushPendingWrites()
    Study.require(!g.viewpoints.shareTourWithSaver && g.viewpoints.bookmarks.isEmpty)
    Study.require(!g.validateMenuItem(undoItem) && undoItem.title == "取り消す", "world switch must clear undo stack")
    let afterSwitchData = Study.value(g.sceneryFeed.previewRecord().data)
    let afterSwitchScene = try PropertyListDecoder().decode(Scenery.self, from: afterSwitchData)
    Study.require(afterSwitchScene.seed == worldB.world.setting.seed && afterSwitchScene.viewpoints == nil,
                  "paused identical-tick world switch must drop prior world's viewpoints even with async queue in flight")

    // Switch back to bayArchive -> persisted bookmarks, order, and share flag restored; undo stack empty!
    g.install(bayArchive)
    Study.require(g.viewpoints.bookmarks.count == 3 && g.viewpoints.tourIDs.count == 3 && g.viewpoints.shareTourWithSaver)
    Study.require(!g.validateMenuItem(undoItem) && undoItem.title == "取り消す", "reload must start with empty undo stack")
    g.frozen = false
    print("coordinator_invariants_and_async_race_ok")

    // 6. Guards: Text editing, IME marked text, Multi-window, PiP, Past replay, Globe, Underground!
    // Prepare one undoable edit so Undo would be enabled if not guarded.
    g.renameViewpoint(at: 0, to: "橋の定番")
    Study.require(g.validateMenuItem(undoItem) && undoItem.title == "視点名の変更を取り消す")

    // 6a. Text editing + IME marked text guard (unshown window, NEVER ordered front!).
    let offWindow = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 420, height: 200),
                             styleMask: [.titled], backing: .buffered, defer: true)
    let container = NSView(frame: NSRect(x: 0, y: 0, width: 420, height: 200))
    let editor = NSTextView(frame: NSRect(x: 0, y: 0, width: 220, height: 32))
    editor.allowsUndo = true
    container.addSubview(g)
    container.addSubview(editor)
    offWindow.contentView = container
    Study.require(offWindow.makeFirstResponder(editor) && offWindow.firstResponder is NSText)
    let textUndo = Study.value(editor.undoManager, "NSTextView must have an UndoManager")
    textUndo.groupsByEvent = false
    textUndo.beginUndoGrouping()
    editor.insertText("元の文字", replacementRange: NSRange(location: 0, length: 0))
    textUndo.endUndoGrouping()
    textUndo.beginUndoGrouping()
    editor.insertText("追記", replacementRange: NSRange(location: editor.string.count, length: 0))
    textUndo.endUndoGrouping()
    Study.require(editor.string == "元の文字追記")
    Study.require(!g.validateMenuItem(undoItem) && undoItem.title == "取り消す", "Game undo must disable during text editing")
    Study.require(!g.validateMenuItem(makeTagItem(300)), "tour must disable during text editing")
    Study.require(!g.validateMenuItem(makeTagItem(326)), "saver share must disable during text editing")
    // Real AppKit responder-chain undo starts at firstResponder (NSTextView), NOT Game!
    Study.require(offWindow.firstResponder?.tryToPerform(#selector(Game.undo(_:)), with: nil) == true)
    Study.require(editor.string == "元の文字", "⌘Z must undo NSTextView text")
    Study.require(g.viewpoints.bookmarks[0].name == "橋の定番", "⌘Z in text editor must NOT undo Game viewpoints")
    Study.require(offWindow.firstResponder?.tryToPerform(#selector(Game.redo(_:)), with: nil) == true)
    Study.require(editor.string == "元の文字追記", "⇧⌘Z must redo NSTextView text")
    Study.require(g.viewpoints.bookmarks[0].name == "橋の定番", "⇧⌘Z in text editor must NOT affect Game viewpoints")
    textUndo.groupsByEvent = true
    // IME marked text guard:
    editor.setMarkedText("はし", selectedRange: NSRange(location: 2, length: 0), replacementRange: NSRange(location: NSNotFound, length: 0))
    Study.require(editor.hasMarkedText() && g.hasActiveTextInput)
    g.undo(nil)
    Study.require(g.viewpoints.bookmarks[0].name == "橋の定番", "IME composition must block Game undo")
    editor.unmarkText()
    g.removeFromSuperview()
    offWindow.contentView = nil

    // 6b. Past replay guard (T): allows recalling existing viewpoints to observe,
    // pauses running tour, blocks ALL persistent edits (menu, direct commands, ⌘D, confirmed deletes, undo/redo, tour/share),
    // and keeps viewpoint file, edit history, and shared Scenery completely unchanged!
    g.startViewpointTour(resume: false, now: 10.0)
    Study.require(g.viewpointTour.isRunning)
    let snapBeforeReplay = g.viewpoints.snapshot
    let undoStackBeforeReplay = g.viewpointEdits.undoStack
    let redoStackBeforeReplay = g.viewpointEdits.redoStack
    let plistURLBeforeReplay = Study.value(g.viewpointStore.fileURL(for: g.archive.id))
    let plistBytesBeforeReplay = try Data(contentsOf: plistURLBeforeReplay)
    let sceneryBeforeReplay = Study.value(g.sceneryFeed.previewRecord().data)
    g.command(8) // enter replay (T)
    Study.require(g.replay != nil && !g.viewpointTour.isRunning, "entering replay must pause running tour")
    Study.require(!g.validateMenuItem(undoItem) && undoItem.title == "取り消す", "replay must disable viewpoint undo")
    Study.require(!g.validateMenuItem(redoItem) && redoItem.title == "やり直す", "replay must disable viewpoint redo")
    Study.require(!g.validateMenuItem(makeTagItem(202)), "replay must disable register (⌘D)")
    Study.require(!g.validateMenuItem(makeTagItem(230)), "replay must disable overwrite")
    Study.require(!g.validateMenuItem(makeTagItem(250)), "replay must disable rename")
    Study.require(!g.validateMenuItem(makeTagItem(270)), "replay must disable remove")
    Study.require(!g.validateMenuItem(makeTagItem(290)), "replay must disable removeAll")
    Study.require(!g.validateMenuItem(makeTagItem(300)), "replay must disable tour start")
    Study.require(!g.validateMenuItem(makeTagItem(310)), "replay must disable tour selection")
    Study.require(!g.validateMenuItem(makeTagItem(325)), "replay must disable tour clear")
    Study.require(!g.validateMenuItem(makeTagItem(326)), "replay must disable saver share toggle")
    // Existing bookmarks can still be recalled for observation during replay.
    Study.require(g.validateMenuItem(makeTagItem(212)), "replay must still allow recalling existing bookmarks")
    g.command(212)
    Study.require(approxCam(r.camera, camHarbour), "bookmark recall must work during replay")
    // Attempt every persistent mutation directly & via ⌘D while in replay:
    r.camera = camExtra
    let cmdDEvent = Study.value(NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: .command, timestamp: 0,
                                                 windowNumber: 0, context: nil, characters: "d",
                                                 charactersIgnoringModifiers: "d", isARepeat: false, keyCode: 2))
    _ = mainBar.performKeyEquivalent(with: cmdDEvent)
    g.command(202)
    g.registerCurrentViewpoint(name: "過去の登録試行")
    g.overwriteViewpoint(at: 0, confirmed: true)
    g.renameViewpoint(at: 0, to: "過去の改名試行")
    g.removeViewpoint(at: 0, confirmed: true)
    g.removeAllViewpoints(confirmed: true)
    g.command(310)
    g.command(325)
    g.command(326)
    g.undo(nil)
    g.redo(nil)
    let plistBytesDuringReplay = try Data(contentsOf: plistURLBeforeReplay)
    Study.require(g.viewpoints.snapshot == snapBeforeReplay, "replay must not mutate bookmarks, tour order, or share flag")
    Study.require(plistBytesDuringReplay == plistBytesBeforeReplay, "replay must not modify viewpoint plist file")
    Study.require(g.viewpointEdits.undoStack == undoStackBeforeReplay && g.viewpointEdits.redoStack == redoStackBeforeReplay,
                  "replay must not mutate undo/redo history")
    Study.require(g.sceneryFeed.previewRecord().data == sceneryBeforeReplay, "replay must never overwrite or clear saver Scenery")
    g.command(8) // exit replay
    Study.require(g.replay == nil && g.validateMenuItem(undoItem))

    // 6c. Underground guard: pauses running tour, disables tour start/resume.
    g.startViewpointTour(resume: false, now: 20.0)
    Study.require(g.viewpointTour.isRunning)
    g.command(17) // underground cut
    Study.require(r.underground.mode == 1 && !g.viewpointTour.isRunning)
    Study.require(!g.validateMenuItem(makeTagItem(300)), "underground must disable tour start")
    g.command(9) // back to surface
    Study.require(r.underground.mode == 0)

    // 6d. Globe creation guard: pauses running tour, disables undo/redo/tour/share.
    g.startViewpointTour(resume: false, now: 30.0)
    g.presentAtlas()
    Study.require(g.creation != nil && !g.viewpointTour.isRunning)
    Study.require(!g.validateMenuItem(undoItem) && undoItem.title == "取り消す")
    Study.require(!g.validateMenuItem(makeTagItem(300)) && !g.validateMenuItem(makeTagItem(326)))
    g.finishCreation()
    Study.require(g.creation == nil)

    // 6e. PiP (WatchingPanel) guard (unshown panel, NEVER ordered front!).
    let pipPanel = WatchingPanel(contentRect: NSRect(x: 0, y: 0, width: 480, height: 270),
                                 styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
    g.watchPanel = pipPanel
    Study.require(!g.validateMenuItem(undoItem) && undoItem.title == "取り消す", "PiP must disable undo")
    Study.require(!g.validateMenuItem(makeTagItem(300)) && !g.validateMenuItem(makeTagItem(326)), "PiP must disable tour & share")
    g.undo(nil)
    Study.require(g.viewpoints.bookmarks[0].name == "橋の定番")
    g.watchPanel = nil

    // 6f. Readonly guard.
    g.readonly = true
    Study.require(!g.validateMenuItem(undoItem) && undoItem.title == "取り消す", "readonly must disable undo")
    Study.require(!g.validateMenuItem(makeTagItem(326)), "readonly must disable saver share toggle")
    g.readonly = false
    print("all_guards_ok")

    // 7. Main-app touring cycle, stop, manual detour, resume, pre-tour return, and occlusion fallback!
    r.studySunHour = 14.5
    let preTourCam = Camera(center: V(-3.0, 3.0, 1.0), yaw: -0.58, pitch: 0.81, radius: 52.0)
    r.camera = preTourCam
    g.startViewpointTour(resume: false, now: 100.0)
    Study.require(g.viewpointTour.isRunning && g.viewpointTour.activeOrderIndex == 0 && !g.viewpointTour.lastUsedFallback)
    Study.require(approxCam(r.camera, camBridge))

    let captureAssets = CommandLine.arguments.contains("--capture")
    if captureAssets {
        try capture(r, g.world, "tour-stop1-bridge.png", 3840, 2160)
    }

    // Advance to Stop 2 (Village/Farm).
    g.advanceViewpointTour(now: 110.5)
    Study.require(g.viewpointTour.activeOrderIndex == 1 && !g.viewpointTour.lastUsedFallback)
    Study.require(approxCam(r.camera, camVillage))
    if captureAssets {
        try capture(r, g.world, "tour-stop2-village.png", 3840, 2160)
    }

    // Stop (Esc), manually pan away, then Resume -> returns to Stop 2!
    g.back()
    Study.require(!g.viewpointTour.isRunning && g.viewpointTour.canResume(in: g.viewpoints.tourIDs))
    g.panCamera(dx: 80, dy: 40)
    Study.require(!approxCam(r.camera, camVillage, tol: 0.2))
    g.startViewpointTour(resume: true, now: 120.0)
    Study.require(g.viewpointTour.isRunning && g.viewpointTour.activeOrderIndex == 1)
    Study.require(approxCam(r.camera, camVillage))

    // Advance to Stop 3 (Harbour).
    g.advanceViewpointTour(now: 130.5)
    Study.require(g.viewpointTour.activeOrderIndex == 2 && !g.viewpointTour.lastUsedFallback)
    Study.require(approxCam(r.camera, camHarbour))
    if captureAssets {
        try capture(r, g.world, "tour-stop3-harbour.png", 3840, 2160)
    }

    // Wrap back to Stop 1 (Bridge).
    g.advanceViewpointTour(now: 141.0)
    Study.require(g.viewpointTour.activeOrderIndex == 0 && approxCam(r.camera, camBridge))

    // Return to pre-tour camera!
    g.command(302)
    Study.require(!g.viewpointTour.isRunning && approxCam(r.camera, preTourCam))
    print("main_app_tour_cycle_stop_resume_return_ok")

    // 8. Foliage-buried pose near-target evasion (preserving original saved pose) +
    // full building-buried target standard-composition fallback!
    // 8a. Problematic farm pose V(8,1.2,5) yaw=-0.42 pitch=0.44 r=11.5 (buried in Lot 6 / river maple crown):
    // manual recall still uses exact pose, while tour avoids leaves via a nearby clear angle around V(8,1.2,5)!
    var foliageArchive = bayArchive
    foliageArchive.id = UUID()
    let buriedFarmCam = Camera(center: V(8.0, 1.2, 5.0), yaw: -0.42, pitch: 0.44, radius: 11.5)
    Study.require(!ViewpointOcclusion.isClear(buriedFarmCam.viewpointPose.tourPose, in: foliageArchive.world),
                  "buried farm pose must be detected as foliage-obstructed")
    g.install(foliageArchive)
    r.camera = buriedFarmCam
    g.registerCurrentViewpoint(name: "樹冠退避試験")
    let savedBuriedPose = g.viewpoints.bookmarks[0].pose
    // Manual recall preserves the user's exact saved framing.
    r.camera = camBridge
    g.recallViewpoint(at: 0)
    Study.require(approxCam(r.camera, buriedFarmCam), "manual recall must keep exact stored pose")
    // Tour detects foliage obstruction, keeps stored bookmark untouched, and picks a clear near-target angle!
    g.command(310)
    g.startViewpointTour(resume: false, now: 180.0)
    Study.require(g.viewpointTour.isRunning && g.viewpointTour.lastUsedAlternative && !g.viewpointTour.lastUsedFallback,
                  "foliage-buried farm stop must resolve to a clear near-target alternative")
    Study.require(g.viewpoints.bookmarks[0].pose == savedBuriedPose,
                  "tour evasion must never overwrite the user's stored bookmark pose")
    Study.require(distance(r.camera.center, buriedFarmCam.center) < 1e-4 &&
                  ViewpointOcclusion.isClear(r.camera.viewpointPose.tourPose, in: g.world),
                  "evaded camera must stay focused on the target farm from a clear angle")
    if captureAssets {
        try capture(r, g.world, "tour-foliage-evaded.png", 3840, 2160)
    }
    g.stopViewpointTour(keepResume: false, silent: true)
    print("foliage_near_target_evasion_ok")

    // 8b. Tower built directly over the saved target -> no clear nearby angle -> safe fallback to standard overview!
    var occArchive = bayArchive
    occArchive.id = UUID()
    let vacantLot = Study.value(occArchive.world.lots.indices.first { occArchive.world.lots[$0].use == .vacant }, "need vacant lot")
    let site = occArchive.world.site(vacantLot)
    let occPose = Camera(center: V(site.x, floorY(site) + 2.2, site.y), yaw: -1.75, pitch: 0.28, radius: 4.1)
    Study.require(ViewpointOcclusion.isClear(occPose.viewpointPose.tourPose, in: occArchive.world))
    g.install(occArchive)
    r.camera = occPose
    g.registerCurrentViewpoint(name: "遮蔽試験視点")
    g.command(310)
    g.startViewpointTour(resume: false, now: 200.0)
    Study.require(g.viewpointTour.isRunning && !g.viewpointTour.lastUsedFallback && !g.viewpointTour.lastUsedAlternative && approxCam(r.camera, occPose))
    if captureAssets {
        try capture(r, g.world, "tour-obstructed-before.png", 3840, 2160)
    }
    g.stopViewpointTour(keepResume: false, silent: true)

    // Now grow a tower directly on that lot so the target itself is inside the tower!
    occArchive.world.lots[vacantLot].use = .tower
    g.archive = occArchive
    g.previous = g.world
    g.startViewpointTour(resume: false, now: 220.0)
    Study.require(g.viewpointTour.isRunning && g.viewpointTour.lastUsedFallback, "building-buried target must fall back to standard framing")
    Study.require(approxCam(r.camera, g.defaultCamera), "fallback must use standard overview framing")
    if captureAssets {
        try capture(r, g.world, "tour-obstructed-fallback.png", 3840, 2160)
    }
    g.stopViewpointTour(keepResume: false, silent: true)
    print("obstruction_fallback_ok")

    // 9. Mid-dissolve stop/cancel/reduceMotion/replay/world-switch cleanup checks (zero afterimage or share/return breakage)
    // AND real main-app tour video + trajectory verification calling the EXACT same Game implementation!
    g.install(bayArchive)
    Study.require(g.viewpoints.bookmarks.count == 3 && g.viewpoints.tourIDs.count == 3 && g.viewpoints.shareTourWithSaver)
    let shareBeforeTour = Study.value(g.sceneryFeed.previewRecord().data)

    // 9a. Mid-dissolve Esc / pan / replay / reduceMotion / world-switch cleanup.
    r.camera = camBridge
    g.startViewpointTour(resume: false, now: 300.0, allowFlightInTesting: true)
    g.viewpointTour.markRenderedFrame()
    // Advance Stop 0 (Bridge) -> Stop 1 (Farm) -> Stop 2 (Harbour: triggers dissolve!).
    g.stepViewpointTourFrame(at: 310.5, allowFlightInTesting: true)
    g.viewpointTour.markRenderedFrame()
    g.stepViewpointTourFrame(at: 321.0, allowFlightInTesting: true)
    Study.require(g.viewpointTour.lastTransitionMode == .dissolve && g.viewpointTour.dissolveStartedAt != nil,
                  "Farm->Harbour must trigger dissolve")
    g.stepViewpointTourFrame(at: 321.4, allowFlightInTesting: true)
    Study.require(r.saver.x == -1 && r.saver.z > 0 && r.saver.z < 1, "mid-dissolve must blend cleanly with saver.x == -1")
    // Stop mid-dissolve via Esc -> zero afterimage, zero captureTransition, share untouched!
    g.back()
    Study.require(!g.viewpointTour.isRunning && g.viewpointTour.dissolveStartedAt == nil &&
                  r.saver == .zero && !r.captureTransition && r.outgoing == nil,
                  "stopping mid-dissolve must clear all dissolve state with zero afterimage")
    Study.require(g.sceneryFeed.previewRecord().data == shareBeforeTour, "stopping tour must not disturb saver share")

    // Resume with reduceMotion ON -> must dissolve with zero camera flight, and cancel cleanly on world switch!
    g.reduceMotion = true
    g.startViewpointTour(resume: true, now: 330.0, allowFlightInTesting: true)
    g.viewpointTour.markRenderedFrame()
    g.stepViewpointTourFrame(at: 342.5, allowFlightInTesting: true)
    Study.require(g.cameraTransition == nil && g.viewpointTour.lastTransitionMode == .dissolve && g.viewpointTour.dissolveStartedAt != nil,
                  "reduceMotion tour must dissolve without camera flight")
    g.install(worldB)
    Study.require(!g.viewpointTour.isRunning && r.saver == .zero && !r.captureTransition && r.outgoing == nil,
                  "world switch mid-dissolve must clear dissolve state cleanly")
    g.reduceMotion = false
    g.install(bayArchive)
    print("tour_dissolve_cleanup_and_reduce_motion_ok")

    // 9b. Real main-app tour video (16s = 480 frames @ 30fps, 4.0s per stop) using the EXACT Game tour transition code!
    // Verifies every single frame's camera pose is unobstructed and logs full trajectory CSV.
    if captureAssets {
        g.install(bayArchive)
        let holdSec = 4.0
        var prevW = g.archive.world
        r.region(bay, 81)
        r.camera = preTourCam
        g.startViewpointTour(resume: false, now: 0.0, allowFlightInTesting: true)
        g.syncTourDissolve(at: 0.0)
        var csv = "frame,time_s,stop_index,transition_mode,in_flight,dissolve_z,cx,cy,cz,eye_x,eye_y,eye_z,is_clear\n"
        var sawDissolveFarmToHarbour = false
        var sawDissolveHarbourToBridge = false
        var smoothFlightFrames = 0
        var dissolveFrames = 0
        var lastStop = g.viewpointTour.activeOrderIndex

        try movie(r, "main-tour-cycle", 480) { frame in
            let simTime = Double(frame) / 30.0
            if frame > 0 && frame % 3 == 0 {
                prevW = g.archive.world
                g.archive.forward()
            }
            let frac = Float(frame % 3) / 3.0
            r.fraction = frac
            let w = g.archive.world.interpolated(from: prevW, frac)

            if frame > 0 {
                g.viewpointTour.markRenderedFrame()
                g.stepViewpointTourFrame(at: simTime, holdOverride: holdSec, allowFlightInTesting: true)
            }
            let stopIdx = g.viewpointTour.activeOrderIndex
            let mode = g.viewpointTour.lastTransitionMode
            if stopIdx != lastStop {
                if lastStop == 1 && stopIdx == 2 && mode == .dissolve { sawDissolveFarmToHarbour = true }
                if lastStop == 2 && stopIdx == 0 && mode == .dissolve { sawDissolveHarbourToBridge = true }
                lastStop = stopIdx
            }
            let inFlight = g.cameraTransition != nil
            if inFlight { smoothFlightFrames += 1 }
            let dz: Float = (r.saver.x < 0 && r.saver.z < 1) ? r.saver.z : 1.0
            if dz < 1.0 { dissolveFrames += 1 }
            let cam = r.camera
            let clear = ViewpointOcclusion.isClear(cam.viewpointPose.tourPose, in: w, minRadius: 0.24)
            Study.require(clear, "frame \(frame) t=\(simTime)s must never penetrate roofs, walls, ground, or tree crowns")
            csv += String(format: "%d,%.3f,%d,%@,%@,%0.4f,%.3f,%.3f,%.3f,%.3f,%.3f,%.3f,%@\n",
                          frame, simTime, stopIdx,
                          mode == .dissolve ? "dissolve" : "smoothFlight",
                          inFlight ? "true" : "false",
                          dz,
                          cam.center.x, cam.center.y, cam.center.z,
                          cam.eye.x, cam.eye.y, cam.eye.z,
                          clear ? "true" : "false")
            return w
        }
        try csv.write(toFile: "tour-trajectory.csv", atomically: true, encoding: .utf8)
        g.stopViewpointTour(keepResume: false, silent: true)
        Study.require(r.saver == .zero && !r.captureTransition && r.outgoing == nil)
        Study.require(sawDissolveFarmToHarbour && sawDissolveHarbourToBridge,
                      "long/obstructed legs Farm->Harbour and Harbour->Bridge must use dissolve")
        Study.require(dissolveFrames >= 40, "dissolve frames must actually render across transitions: \(dissolveFrames)")
        print("main_tour_video_ok frames=480 smooth_flight_frames=\(smoothFlightFrames) dissolve_frames=\(dissolveFrames)")
    }

    r.studySunHour = nil

    // Restore original bayArchive and verify zero mutation to original archive/world data.
    g.install(bayArchive)
    let finalWorldData = try encoder.encode(g.world)
    let finalArchiveData = try encoder.encode(g.archive)
    Study.require(finalWorldData == initialWorldData && finalArchiveData == initialArchiveData,
                  "all tour and undo tests must leave World and Archive byte-for-byte unchanged")

    print("VIEWPOINT_TOUR_STUDY_ALL_OK")
}
