import MetalKit

// Headless, offscreen Metal + real Game/Menus/Store/Scenery/Agent integration regression suite.
// Exercises combined interactions across v9 hydrology, per-lot farm moisture display/inspection,
// post-rain resident return, viewpoint history/bookmarks, text-editing guards, PiP/replay/underground
// boundaries, Scenery roundtrip, shader uniform non-leakage, and live-to-replay determinism.
// Never opens a visible window, modal dialog, or touches player preferences/saves.
func integrationStudy(_ r: Renderer) throws {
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
        .appendingPathComponent("satoyama-integration-study-" + UUID().uuidString, isDirectory: true)
    defer { try? FileManager.default.removeItem(at: tempDir) }
    try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
    g.viewpointStore = ViewpointStore(directory: tempDir.appendingPathComponent("Viewpoints", isDirectory: true))

    let start = Date(timeIntervalSince1970: 1_797_224_400)
    let zone = TimeZone(secondsFromGMT: 9 * 3600)!
    let t0 = CivilOrigin.instant(start)
    let hiroshima = Region.japan(false)
    var hSetting = Setting()
    hSetting.coastline = true; hSetting.terrain = 1
    hSetting.latitude = hiroshima.lat; hSetting.climate = hiroshima.climate

    // Build an established Hiroshima Bay world (day 185) with multiple completed farms and residents.
    var live = Archive.natural(seed: 81, setting: hSetting, region: hiroshima, at: start, zone: zone)
    _ = live.resume(at: t0 + 185 * Season.day)
    let farms = live.world.lots.indices
        .filter { live.world.lots[$0].use == .farm && live.world.lots[$0].damage == 0 && live.world.lots[$0].work == 0 }
        .sorted { bank(live.world.site($0)) < bank(live.world.site($1)) }
    let homes = live.world.lots.indices
        .filter { live.world.lots[$0].use == .home && live.world.lots[$0].damage == 0 && live.world.lots[$0].work == 0 }
    Study.require(farms.count >= 2 && !homes.isEmpty, "expected >=2 completed farms and >=1 home")
    let lowFarm = farms.first!
    let upFarm = farms.last!
    let homeLot = homes.first!

    // Save the live world to an isolated store file so we can verify zero mutation during observation/replay.
    let worldFile = tempDir.appendingPathComponent(live.id.uuidString + ".plist")
    let diskStore = Store(url: worldFile)
    try diskStore.save(&live)
    let diskBytesBefore = try Data(contentsOf: worldFile)

    g.install(live)
    g.previous = g.world
    r.fraction = 1

    let encoder = JSONEncoder()
    encoder.outputFormatting = .sortedKeys
    let worldBytesBefore = try encoder.encode(g.world)
    let archiveBytesBefore = try encoder.encode(g.archive)

    let texW = 960, texH = 540
    let desc = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm, width: texW, height: texH, mipmapped: false)
    desc.storageMode = .shared
    desc.usage = [.renderTarget, .shaderRead]
    let outTex = Study.value(r.device.makeTexture(descriptor: desc), "cannot allocate integration texture")

    func renderFrame(_ world: World? = nil) -> [UInt8] {
        let cmd = r.draw(world ?? g.world, outTex)
        cmd.commit(); cmd.waitUntilCompleted()
        Study.require(cmd.error == nil, "Metal draw error: \(String(describing: cmd.error))")
        g.lastView = r.portraitView ?? r.camera
        var bytes = [UInt8](repeating: 0, count: texW * texH * 4)
        bytes.withUnsafeMutableBytes { ptr in
            outTex.getBytes(ptr.baseAddress!, bytesPerRow: texW * 4,
                            from: MTLRegionMake2D(0, 0, texW, texH), mipmapLevel: 0)
        }
        return bytes
    }

    func roiMeanRGB(_ bytes: [UInt8]) -> (r: Double, g: Double, b: Double) {
        var sr = 0.0, sg = 0.0, sb = 0.0, n = 0.0
        for y in (texH * 35 / 100)..<(texH * 75 / 100) {
            for x in (texW * 30 / 100)..<(texW * 70 / 100) {
                let idx = (y * texW + x) * 4
                sb += Double(bytes[idx]) / 255.0
                sg += Double(bytes[idx + 1]) / 255.0
                sr += Double(bytes[idx + 2]) / 255.0
                n += 1
            }
        }
        return (sr / n, sg / n, sb / n)
    }

    func maxPixelDiff(_ a: [UInt8], _ b: [UInt8]) -> Int {
        var best = 0
        for i in stride(from: 0, to: a.count, by: 4) {
            let d = max(abs(Int(a[i]) - Int(b[i])),
                        max(abs(Int(a[i + 1]) - Int(b[i + 1])), abs(Int(a[i + 2]) - Int(b[i + 2]))))
            if d > best { best = d }
        }
        return best
    }

    func project(_ worldPoint: V) -> NSPoint? {
        let clip = r.matrix * F(worldPoint, 1)
        guard clip.w > 0.01 else { return nil }
        let ndc = P(clip.x / clip.w, clip.y / clip.w)
        guard abs(ndc.x) < 0.92 && abs(ndc.y) < 0.92 else { return nil }
        return NSPoint(x: CGFloat((ndc.x + 1) * 0.5) * g.bounds.width,
                       y: CGFloat((ndc.y + 1) * 0.5) * g.bounds.height)
    }

    func makeKey(_ s: String, mods: NSEvent.ModifierFlags = [], code: UInt16 = 0) -> NSEvent {
        Study.value(NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: mods, timestamp: 0,
                                     windowNumber: 0, context: nil, characters: s,
                                     charactersIgnoringModifiers: s, isARepeat: false, keyCode: code))
    }

    func makeMouse(_ type: NSEvent.EventType, _ pt: NSPoint, clicks: Int = 1, mods: NSEvent.ModifierFlags = []) -> NSEvent {
        Study.value(NSEvent.mouseEvent(with: type, location: pt, modifierFlags: mods, timestamp: 1,
                                       windowNumber: 0, context: nil, eventNumber: 1, clickCount: clicks, pressure: 1))
    }

    func makeMenuItem(_ tag: Int) -> NSMenuItem {
        let item = NSMenuItem(title: "", action: #selector(Game.menuCommand(_:)), keyEquivalent: "")
        item.tag = tag; item.target = g
        return item
    }

    func approxCam(_ a: Camera, _ b: Camera, tol: Float = 1e-4) -> Bool {
        distance(a.center, b.center) < tol &&
        abs(atan2(sin(a.yaw - b.yaw), cos(a.yaw - b.yaw))) < tol &&
        abs(a.pitch - b.pitch) < tol &&
        abs(a.radius - b.radius) < tol
    }

    // -------------------------------------------------------------------------
    // 1. Farm click inspection <-> viewpoint history, bookmarks, drag/zoom, Esc, G/R/U, world switch.
    // -------------------------------------------------------------------------
    let farmPos = pos(g.world.site(lowFarm)) + up * 0.45
    let preFarmCam = Camera(center: farmPos + V(4.5, 0.8, 4.5), yaw: 0.35, pitch: 0.48, radius: 16.0)
    r.camera = preFarmCam
    _ = renderFrame()
    let farmPt = Study.value(project(farmPos), "farm lot must project on screen")

    // Single click on farm focuses it, shows moisture note, and records pre-farm pose in history!
    g.mouseDown(with: makeMouse(.leftMouseDown, farmPt))
    g.mouseUp(with: makeMouse(.leftMouseUp, farmPt, clicks: 1))
    Study.require(g.inspectedLot == lowFarm, "clicking farm must set inspectedLot=\(lowFarm), got \(String(describing: g.inspectedLot))")
    Study.require(g.viewpoints.history.canGoBack, "clicking farm must record prior viewpoint in history")
    g.refresh()
    Study.require(g.note.stringValue.contains("畑 #\(lowFarm + 1)") && g.note.stringValue.contains("%") && g.note.stringValue.contains("Esc 解除"),
                  "farm note must show lot moisture status: \(g.note.stringValue)")

    // Orbit drag & zoom keep farm inspection alive without crashing or bloating history.
    let histCountAfterFarm = g.viewpoints.history.backStack.count
    g.mouseDown(with: makeMouse(.leftMouseDown, NSPoint(x: 400, y: 400)))
    g.mouseDragged(with: makeMouse(.leftMouseDragged, NSPoint(x: 440, y: 410)))
    g.mouseUp(with: makeMouse(.leftMouseUp, NSPoint(x: 440, y: 410)))
    g.zoomGarden(0.92)
    Study.require(g.inspectedLot == lowFarm, "orbit/zoom should keep farm inspection active")
    Study.require(g.viewpoints.history.backStack.count == histCountAfterFarm, "orbit/zoom must not bloat history")

    // Back (⌘[) returns to exact pre-farm viewpoint AND clears inspectedLot!
    Study.require(mainBar.performKeyEquivalent(with: makeKey("[", mods: .command, code: 30)), "⌘[ must step back from farm")
    Study.require(approxCam(r.camera, preFarmCam), "⌘[ must restore exact pre-farm camera")
    Study.require(g.inspectedLot == nil, "⌘[ must clear inspectedLot")
    g.refresh()
    Study.require(!g.note.stringValue.contains("畑 #"), "farm note must clear after ⌘[")

    // Click farm again, register as Bookmark #1 (⌘D), press G (overview) -> inspectedLot clears; ⌘1 recalls farm pose cleanly!
    _ = renderFrame()
    let farmPt2 = Study.value(project(farmPos), "farm lot projection 2")
    g.mouseDown(with: makeMouse(.leftMouseDown, farmPt2))
    g.mouseUp(with: makeMouse(.leftMouseUp, farmPt2, clicks: 1))
    Study.require(g.inspectedLot == lowFarm)
    let farmCam = r.camera
    Study.require(mainBar.performKeyEquivalent(with: makeKey("d", mods: .command, code: 2)), "⌘D must register farm viewpoint")
    Study.require(g.viewpoints.bookmarks.count == 1)
    g.command(9) // G overview
    Study.require(g.inspectedLot == nil, "G overview must clear inspectedLot")
    g.refresh()
    Study.require(!g.note.stringValue.contains("畑 #"), "G overview must clear stale farm status note")
    Study.require(mainBar.performKeyEquivalent(with: makeKey("1", mods: .command, code: 18)), "⌘1 must recall farm bookmark")
    Study.require(approxCam(r.camera, farmCam) && g.inspectedLot == nil, "⌘1 recall must match farm pose with clean selection")

    // Farm click -> underground (U) clears inspectedLot; Esc / pan / double-click ground all clear inspectedLot cleanly.
    g.inspectedLot = lowFarm
    g.command(17) // U underground
    Study.require(r.underground.mode == 1 && g.inspectedLot == nil, "entering underground must clear inspectedLot")
    g.command(9) // return to surface
    g.inspectedLot = lowFarm
    g.back() // Esc
    Study.require(g.inspectedLot == nil, "Esc must clear inspectedLot")
    g.inspectedLot = lowFarm
    g.panCamera(dx: 24, dy: 0)
    Study.require(g.inspectedLot == nil, "pan must clear inspectedLot")

    // Single-click farm from portrait-close radius must not zoom inside stalks (floor >= 3.6).
    r.camera = Camera(center: farmPos + V(0, 0.4, 2.2), yaw: 0, pitch: 0.35, radius: 1.4)
    _ = renderFrame()
    if let closeFarmPt = project(farmPos) {
        g.mouseDown(with: makeMouse(.leftMouseDown, closeFarmPt))
        g.mouseUp(with: makeMouse(.leftMouseUp, closeFarmPt, clicks: 1))
        if g.inspectedLot == lowFarm {
            Study.require(r.camera.radius >= 3.59, "single-click farm from close range must clamp radius >= 3.6: \(r.camera.radius)")
        }
        g.detachCameraTracking()
    }
    print("integration_farm_viewpoint_ok", lowFarm, upFarm)

    // -------------------------------------------------------------------------
    // 2. Resident selection + genealogy + portrait + viewpoint recall release,
    //    PiP boundary, mid-transition rapid jump, text-edit guard, write-failure guard.
    // -------------------------------------------------------------------------
    g.command(42) // follow resident
    g.command(23) // open genealogy
    Study.require(g.follow != nil && g.genealogy != nil)
    Study.require(mainBar.performKeyEquivalent(with: makeKey("1", mods: .command, code: 18)), "⌘1 from resident+genealogy")
    Study.require(g.follow == nil && g.genealogy == nil && !g.portraitMode && g.inspectedLot == nil,
                  "recalling bookmark must release follow, portrait, genealogy, and inspectedLot")

    // Mid-transition rapid consecutive jump check (activeSurfaceCamera uses transition destination).
    g.viewpoints.history.clear()
    let poseX = Camera(center: V(2, 1.3, -2), yaw: -0.5, pitch: 0.35, radius: 10)
    let poseY = Camera(center: V(-6, 1.3, 5), yaw: 0.8, pitch: 0.4, radius: 8)
    let poseZ = Camera(center: V(8, 1.4, 8), yaw: -1.1, pitch: 0.42, radius: 11)
    r.camera = poseX
    g.cameraTransition = CameraTransition(from: poseX, to: poseY, start: CACurrentMediaTime(), duration: 0.38)
    Study.require(approxCam(g.activeSurfaceCamera, poseY), "activeSurfaceCamera must return transition target during animation")
    g.recordViewpointBeforeJump(to: poseZ)
    g.cameraTransition = nil
    r.camera = poseZ
    g.goBackViewpoint()
    Study.require(approxCam(r.camera, poseY), "back after rapid mid-transition jump must return cleanly to Y, not interpolated mid-pose")

    // PiP boundary guard (deferred, never ordered front).
    let offPiP = WatchingPanel(contentRect: NSRect(x: 0, y: 0, width: 320, height: 180),
                               styleMask: [.borderless], backing: .buffered, defer: true)
    g.watchPanel = offPiP
    Study.require(!g.validateMenuItem(makeMenuItem(200)) && !g.validateMenuItem(makeMenuItem(201)) &&
                  !g.validateMenuItem(makeMenuItem(202)) && !g.validateMenuItem(makeMenuItem(210)),
                  "PiP mode must disable all viewpoint menu actions")
    g.watchPanel = nil

    // Text-editing guard blocks direct overwrite/rename/remove/removeAll too.
    let offWin = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 400, height: 200),
                          styleMask: [.titled], backing: .buffered, defer: true)
    let box = NSView(frame: NSRect(x: 0, y: 0, width: 400, height: 200))
    let editor = NSTextView(frame: NSRect(x: 0, y: 0, width: 200, height: 30))
    box.addSubview(g); box.addSubview(editor)
    offWin.contentView = box
    Study.require(offWin.makeFirstResponder(editor) && offWin.firstResponder is NSText)
    let beforeEditName = g.viewpoints.bookmarks[0].name
    g.renameViewpoint(at: 0, to: "改名不可")
    g.removeViewpoint(at: 0, confirmed: true)
    g.removeAllViewpoints(confirmed: true)
    Study.require(g.viewpoints.bookmarks.count == 1 && g.viewpoints.bookmarks[0].name == beforeEditName,
                  "direct viewpoint mutations must be guarded during text editing")
    g.removeFromSuperview(); offWin.contentView = nil

    // Write failure handling on ViewpointStore must not crash and must notify user.
    let blocker = tempDir.appendingPathComponent("blocker-file")
    try Data("x".utf8).write(to: blocker)
    let savedStore = g.viewpointStore
    g.viewpointStore = ViewpointStore(directory: blocker)
    r.camera = Camera(center: V(-4, 1.3, -4), yaw: 0.2, pitch: 0.35, radius: 9)
    g.registerCurrentViewpoint(name: "書込失敗テスト")
    Study.require((g.status.contains("保存できませんでした") || g.status.contains("保存できなかった")) &&
                  g.viewpoints.bookmarks.count == 1,
                  "write failure must report save failure status and roll back: \(g.status)")
    g.viewpointStore = savedStore
    g.removeAllViewpoints(confirmed: true)
    print("integration_boundaries_ok")

    // -------------------------------------------------------------------------
    // 3. Agent/CLI observe & follow + Scenery roundtrip + visual farm moisture & shader non-leakage.
    // -------------------------------------------------------------------------
    g.agentMode = 3
    let obs = g.agentRequest(["op": "observe", "section": "lots"])
    Study.require(obs["ok"] as? Bool == true)
    let lotEntries = Study.value(obs["lots"] as? [Object], "lots array")
    let farmEntry = Study.value(lotEntries.first { ($0["id"] as? Int) == lowFarm }, "lowFarm entry")
    Study.require(farmEntry["moisture"] != nil && farmEntry["yieldFactor"] != nil,
                  "v9 observe lots must expose moisture and yieldFactor for .farm")
    let homeEntry = Study.value(lotEntries.first { ($0["id"] as? Int) == homeLot }, "homeLot entry")
    Study.require(homeEntry["moisture"] == nil && homeEntry["yieldFactor"] == nil,
                  "non-farm lots must not expose farm moisture fields")

    // Agent follow clears inspectedLot and records viewpoint history.
    g.inspectedLot = lowFarm
    g.viewpoints.history.clear()
    let targetPerson = Study.value(g.world.people.first { $0.species == 0 }?.actorKey, "resident key")
    let followRes = g.agentRequest(["op": "follow", "world": g.archive.id.uuidString, "request": "int_follow_1", "target": targetPerson])
    Study.require(followRes["ok"] as? Bool == true && g.inspectedLot == nil && g.follow != nil && g.viewpoints.history.canGoBack,
                  "agent follow must clear inspectedLot and record viewpoint history")
    g.detachCameraTracking()
    g.agentMode = 0
    // Remove test-only agent request mutation so we can check pure observation immutability separately.
    g.archive.agentRequests = nil

    // Confirm observation/viewpoint/replay left world, archive, and disk file untouched.
    let worldBytesAfter = try encoder.encode(g.world)
    let archiveBytesAfter = try encoder.encode(g.archive)
    let diskBytesAfter = try Data(contentsOf: worldFile)
    Study.require(worldBytesBefore == worldBytesAfter && archiveBytesBefore == archiveBytesAfter && diskBytesBefore == diskBytesAfter,
                  "observation and viewpoint actions must leave World, Archive, and disk file byte-for-byte identical")

    // Visual moisture check (dry vs wet) + Scenery roundtrip + ZERO u.field shader leakage onto adjacent home lot!
    r.studySunHour = 14.5
    var visWorld = g.world
    visWorld.rain = false
    visWorld.reservoir.wetTop = 0.45
    visWorld.reservoir.fast = 0

    // Farm close-up: dry (0.10) vs wet (0.95) must render distinctly brighter when dry.
    let closeFarmCam = Camera(center: pos(visWorld.site(lowFarm)) + up * 0.4, yaw: 0.4, pitch: 0.55, radius: 5.2)
    r.camera = closeFarmCam
    visWorld.lots[lowFarm].moisture = 0.10
    let dryImg = renderFrame(visWorld)
    let dryRGB = roiMeanRGB(dryImg)
    visWorld.lots[lowFarm].moisture = 0.95
    let wetImg = renderFrame(visWorld)
    let wetRGB = roiMeanRGB(wetImg)
    Study.require(dryRGB.r > wetRGB.r + 0.04,
                  String(format: "dry farm must render brighter than wet farm: dryR=%.4f wetR=%.4f", dryRGB.r, wetRGB.r))

    // Scenery roundtrip preserves Lot.moisture & identical visual rendering (via r.picture like SatoyamaSaver)!
    let scenery = Scenery(visWorld, g.archive.region)
    let sceneryData = Study.value(scenery.encoded(), "Scenery must encode")
    let decodedScenery = try PropertyListDecoder().decode(Scenery.self, from: sceneryData)
    let saverWorld = Study.value(decodedScenery.scene(), "Scenery.scene() must decode v9 world")
    Study.require(saverWorld.lots[lowFarm].moisture == visWorld.lots[lowFarm].moisture,
                  "Scenery roundtrip must preserve Lot.moisture")
    let liveFieldState = Study.value(visWorld.farmVisualState(lowFarm))
    let saverFieldState = Study.value(saverWorld.farmVisualState(lowFarm))
    Study.require(liveFieldState.x == saverFieldState.x && liveFieldState.z == saverFieldState.z && liveFieldState.w == 1 && saverFieldState.w == 1,
                  "Scenery roundtrip must preserve farm visual moisture and surface wetness")
    r.picture = decodedScenery
    let saverPopImg = renderFrame(saverWorld)
    r.picture = nil
    let saverPopRGB = roiMeanRGB(saverPopImg)
    let saverRoiDelta = max(abs(wetRGB.r - saverPopRGB.r), max(abs(wetRGB.g - saverPopRGB.g), abs(wetRGB.b - saverPopRGB.b)))
    Study.require(saverRoiDelta < 0.005, String(format: "populated Scenery farm ROI mismatch: delta=%.6f", saverRoiDelta))

    // Pure terrain+farm Scenery roundtrip (without pedestrians/wildlife whose Scenery poses intentionally omit live footRoom):
    var staticVis = visWorld
    staticVis.people = []; staticVis.ecology.animals = []
    let staticLiveImg = renderFrame(staticVis)
    let staticScenery = Scenery(staticVis, g.archive.region)
    let staticData = Study.value(staticScenery.encoded(), "static Scenery must encode")
    let staticDecoded = try PropertyListDecoder().decode(Scenery.self, from: staticData)
    let staticSaverWorld = Study.value(staticDecoded.scene(), "static Scenery.scene() must decode")
    r.picture = staticDecoded
    let staticSaverImg = renderFrame(staticSaverWorld)
    r.picture = nil
    let saverDiff = maxPixelDiff(staticLiveImg, staticSaverImg)
    Study.require(saverDiff <= 2, "static Scenery rendered farm must match live world pixel-for-pixel (maxDiff=\(saverDiff))")

    // Corrupted Scenery (NaN / out-of-range moisture) must be safely rejected (returns nil).
    var badScenery = decodedScenery
    badScenery.plots?[lowFarm].moisture = 1.5
    Study.require(badScenery.scene() == nil, "out-of-range Lot.moisture in Scenery must be rejected")
    badScenery.plots?[lowFarm].moisture = .nan
    Study.require(badScenery.scene() == nil, "NaN Lot.moisture in Scenery must be rejected")

    // Shader leakage check: render a non-farm home lot close-up (house facade fills center ROI)
    // while toggling ALL farm lots between 0.08 and 0.96.
    // Home lot, streets, residents, and roof must NOT change due to u.field leakage!
    Study.require(visWorld.farmVisualState(homeLot) == nil, "home lot must have nil farmVisualState")
    let homeCam = Camera(center: pos(visWorld.site(homeLot)) + up * 1.8, yaw: 0.0, pitch: 0.24, radius: 5.5)
    r.camera = homeCam
    for f in farms { visWorld.lots[f].moisture = 0.08 }
    let homeWithDryFarms = renderFrame(visWorld)
    for f in farms { visWorld.lots[f].moisture = 0.96 }
    let homeWithWetFarms = renderFrame(visWorld)
    // Check central ROI of home lot (building facade/roof/shoji): must be identical (<= 1/255 GPU jitter).
    let homeDryMean = roiMeanRGB(homeWithDryFarms)
    let homeWetMean = roiMeanRGB(homeWithWetFarms)
    let homeDelta = max(abs(homeDryMean.r - homeWetMean.r), max(abs(homeDryMean.g - homeWetMean.g), abs(homeDryMean.b - homeWetMean.b)))
    Study.require(homeDelta < 0.002, String(format: "u.field leaked onto non-farm home lot: delta=%.6f", homeDelta))
    r.studySunHour = nil
    print(String(format: "integration_visual_ok dryR=%.4f wetR=%.4f saverMaxDiff=%d homeLeakDelta=%.6f",
                 dryRGB.r, wetRGB.r, saverDiff, homeDelta))

    // -------------------------------------------------------------------------
    // 4. World switch clears inspectedLot & isolates bookmarks; live rain->dry->farm-work
    //    advances cleanly and replays identically from tick 0.
    // -------------------------------------------------------------------------
    g.inspectedLot = lowFarm
    let other = Archive.natural(seed: 99, setting: hSetting, region: hiroshima, at: start, zone: zone)
    g.install(other)
    Study.require(g.inspectedLot == nil, "switching world must clear inspectedLot")

    // Advance the live world using the recorded weather toggle (Event kind 5) + natural weather
    // through rain -> clear return + 畑仕事, then verify byte-identical replay from tick 0!
    var sim = live
    if !sim.world.rain { sim.inject(5, .zero) } // recorded rain toggle (48 pulses)
    for _ in 0..<48 { sim.advanceCalendar(Season.pulse, reset: false) }
    var sawFarmWork = false
    var dryRun = 0
    var maxShelterAfterDry5 = 0
    var prevCrossing = Set<Int>()
    for _ in 0..<(14 * 80) {
        sim.advanceCalendar(Season.pulse, reset: false)
        if sim.world.rain { dryRun = 0 } else { dryRun += 1 }
        if dryRun >= 5 && !sim.world.activeHazard {
            // Exclude residents completing a bridge crossing (including the single step-off tick), commute, or evacuation.
            let sh = sim.world.people.filter {
                $0.species == 0 && $0.intent == "雨宿り" && $0.crossing == nil && $0.trip == nil &&
                $0.flee <= sim.world.tick && !prevCrossing.contains($0.identity ?? -1)
            }.count
            if sh > maxShelterAfterDry5 { maxShelterAfterDry5 = sh }
        }
        prevCrossing = Set(sim.world.people.compactMap { $0.crossing != nil ? $0.identity : nil })
        if sim.world.people.contains(where: { $0.species == 0 && $0.intent == "畑仕事" }) { sawFarmWork = true }
    }
    Study.require(maxShelterAfterDry5 == 0, "shelter residents must return within 5 dry pulses (no hazard): \(maxShelterAfterDry5)")
    Study.require(sawFarmWork, "expected residents performing 畑仕事 during live progression")
    let simFile = tempDir.appendingPathComponent("live-replay.plist")
    let simStore = Store(url: simFile)
    try simStore.save(&sim)
    var reloadedSim = try simStore.load()
    reloadedSim.snapshots = []
    let replayedWorld = reloadedSim.past(reloadedSim.world.tick).world
    let replayedBytes = try encoder.encode(replayedWorld)
    let liveSimBytes = try encoder.encode(sim.world)
    Study.require(replayedBytes == liveSimBytes,
                  "live world with rain->dry->farm-work must replay identically from tick 0")

    // Rewind check on Game: entering replay updates farmVisualState to earlier tick without altering disk file.
    let simFileBeforeReplay = try Data(contentsOf: simFile)
    g.install(sim)
    g.command(8) // enter replay at tick 0 (wilderness, no farms)
    Study.require(g.replay != nil && g.world.farmVisualState(lowFarm) == nil,
                  "rewind to tick 0 must have nil farmVisualState")
    g.command(8) // exit replay
    Study.require(g.replay == nil && g.world.farmVisualState(lowFarm) != nil,
                  "returning to present must restore farmVisualState")
    let simFileAfterReplay = try Data(contentsOf: simFile)
    Study.require(simFileAfterReplay == simFileBeforeReplay,
                  "replay enter/exit must not alter world file on disk")

    // Select a real house during construction, use both entry points, and
    // verify that the same address is inspectable after the work finishes.
    var village=live
    for d in 186...430 {
        village.resume(at:t0+d*Season.day)
        if village.world.lots.contains(where:{$0.renewal?.target == .twoStorey}) {break}
    }
    let address=Study.value(village.world.lots.firstIndex{$0.renewal?.target == .twoStorey})
    let liveBefore=try encoder.encode(village.world)
    g.install(village)
    r.camera=Camera(center:pos(g.world.site(address))+up*2.5,yaw:0.28,pitch:0.86,radius:23)
    let back=r.camera
    _=renderFrame()
    Study.require(g.validateMenuItem(makeMenuItem(342)))
    g.command(342)
    Study.require(g.inspectedLot==address && g.note.stringValue.contains("建て替え"))
    let view=r.camera
    Study.require(ViewpointOcclusion.isClear(view.viewpointPose.tourPose,in:g.world,extraRoots:r.groveRoots))
    g.command(200)
    Study.require(g.inspectedLot==nil && approxCam(r.camera,back))
    _=renderFrame()
    let roof=Study.value(project(pos(g.world.site(address))+up*4.2))
    g.mouseDown(with:makeMouse(.leftMouseDown,roof))
    g.mouseUp(with:makeMouse(.leftMouseUp,roof))
    Study.require(g.inspectedLot==address && approxCam(r.camera,view),"clicking roof must inspect the same plot")
    let liveAfter=try encoder.encode(g.world)
    Study.require(liveBefore==liveAfter)
    g.command(0)
    Study.require(g.inspectedLot==nil)
    let started=village.world.tick
    while village.world.lots[address].renewal != nil && village.world.tick-started<40*80 {
        village.advanceCalendar(Season.pulse,reset:false)
    }
    let record=Study.value(village.history.last{$0.title.contains("建て替え")})
    Study.require(record.tick==village.world.tick && village.world.lots[address].homeStyle == .twoStorey)
    g.install(village)
    g.command(342)
    Study.require(g.inspectedLot==address && g.note.stringValue.contains("二階建て住宅"))
    Study.require(!g.note.stringValue.contains("建て替え"))
    print("housing menu, roof click, back, completion and identity OK",address+1,record.tick)
    village.advanceCalendar(60*Season.day)
    g.install(village)
    let block=Study.value(g.world.lots.firstIndex{$0.use == .flat})
    _=renderFrame()
    g.observeHome(block)
    Study.require(g.inspectedLot==block && g.note.stringValue.contains("三階建て"))
    let roots=r.homeViewRoots
    let obstacles=ViewpointOcclusion.frontageObstacles(g.world,except:block,trees:roots)
    let center=g.world.site(block)
    let front=pos(center)+V(0,0,center.y>0 ? -2.55:2.55)
    for y:Float in [1.35,5,8.3] {
        Study.require(!obstacles(r.camera.eye,front+up*y),"the workshop or trees obscure the apartment")
    }
    print("apartment entrance and upper floors visible",block+1)
    // A maple on the river bank used to cover the door of house 12
    // even when the ray to its roof and the camera itself were clear.
    let byRiver=11
    Study.require(g.world.lots[byRiver].use == .home)
    let maple=pos(P(-2.9,14))+up*4.7
    let doorway=pos(g.world.site(byRiver))+V(0,1.35,-2.55)
    for panel:Float in [0,0.35] {
        let lens=g.world.homeCamera(byRiver,trees:roots,panelFraction:panel)
        for sample in 0...12 {
            let point=lens.eye+(doorway-lens.eye)*Float(sample)/12
            Study.require(distance(point,maple)>4.2,"maple leaves in front of the riverside entrance")
        }
    }
    print("river maple clear of entrance, with and without journal")
    // A journal jump keeps the chosen camera. A subsequent explicit
    // inspection must leave the house clear of the open journal.
    let beforeJournal=try encoder.encode(g.archive.world)
    g.command(11)
    g.journalFilter.category=1
    g.journalFilter.query="#\(address+1) "
    g.refresh()
    let events=Study.value(g.journalPanel.catalog).entries.filter {
        $0.title.contains("二階建て") && $0.title.contains("建て替え")
    }.sorted{$0.tick<$1.tick}
    Study.require(events.count==2)
    for event in events {
        g.journalSelectedEvent=event.number
        Study.require(g.activateSelectedJournalEntry())
        Study.require(!g.validateMenuItem(makeMenuItem(342)))
        Study.require(g.pollMomentReplay(wait:true) && g.world.tick==event.tick)
        _=renderFrame()
        g.command(342)
        _=renderFrame()
        Study.require(g.inspectedLot==address && !g.journalPanel.isHidden)
        let center=pos(g.world.site(address))
        for x:Float in [-2.8,0,2.8] {
            let screen=Study.value(project(center+V(x,3.9,0)))
            Study.require(screen.x<g.journalPanel.frame.minX && screen.y>g.note.frame.maxY)
        }
    }
    let wideFrame=g.frame
    g.frame=NSRect(x:0,y:0,width:900,height:560)
    g.resize()
    g.refresh()
    g.observeHome(address)
    let lens=r.camera
    let projection=lens.vp(Float(g.bounds.width/g.bounds.height))*look(lens.eye,lens.center)
    let lotCenter=pos(g.world.site(address))
    for x:Float in [-2.8,2.8] {
        for z:Float in [-1.9,1.9] {
            let q=projection*F(lotCenter+V(x,4.4,z),1)
            let u=CGFloat(0.5+0.5*q.x/q.w)*g.bounds.width
            Study.require(q.w>0 && u>0 && u<g.journalPanel.frame.minX,"compact journal covers the house")
        }
    }
    g.frame=wideFrame
    g.resize()
    g.command(8)
    let afterJournal=try encoder.encode(g.world)
    Study.require(g.replay==nil && beforeJournal==afterJournal)
    print("housing journal: both work events, clear of the open panel, exact return")
    print("INTEGRATION_STUDY_ALL_OK")
}
