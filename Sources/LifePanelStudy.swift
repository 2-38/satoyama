import MetalKit
import CoreImage
import Darwin

/// --report life-panel [--out directory [--capture]]
/// Exercises the real menu, keyboard, camera, scrolling, and async replay paths.
/// No NSWindow is presented. Both worlds and all local files belong to this study.
func lifePanelStudy(_ r: Renderer) throws {
    let args = CommandLine.arguments
    var out: URL?
    if let i = args.firstIndex(of: "--out") {
        Study.require(i + 1 < args.count && !args[i + 1].hasPrefix("-"), "missing --out directory")
        let dir = URL(fileURLWithPath: args[i + 1], isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        out = dir
    }
    let capture = args.contains("--capture")
    Study.require(!capture || out != nil, "--capture needs --out")
    let tmp = FileManager.default.temporaryDirectory.appendingPathComponent("satoyama-life-" + UUID().uuidString)
    try FileManager.default.createDirectory(at: tmp, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: tmp) }

    let app = NSApplication.shared
    let mainMenu = NSMenu(), appItem = NSMenuItem()
    appItem.submenu = NSMenu(title: "里山")
    mainMenu.addItem(appItem)
    app.mainMenu = mainMenu
    let game = Game(r, true), encoder = JSONEncoder()
    Study.require(game.sceneryFeed.inMemory, "observation study must never write user preferences")
    defer { game.sceneryFeed.clearTestPreferences() }
    game.isPaused = true
    game.store = Store(url: tmp.appendingPathComponent("village.plist"))
    game.viewpointStore = ViewpointStore(directory: tmp.appendingPathComponent("viewpoints"))
    game.installMenus()
    let panel = game.lifePanel
    encoder.outputFormatting = .sortedKeys
    let menu = Study.value(mainMenu.item(withTitle: "観察")?.submenu?.item(withTag: 343), "N missing from 観察")
    let close = Study.value(game.buttons[41])
    func key(_ text: String, _ flags: NSEvent.ModifierFlags = [], code: UInt16 = 0, repeatKey: Bool = false) {
        let event = Study.value(NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: flags,
                                                timestamp: 0, windowNumber: 0, context: nil,
                                                characters: text, charactersIgnoringModifiers: text,
                                                isARepeat: repeatKey, keyCode: code))
        game.keyDown(with: event)
    }
    func resize(_ width: CGFloat, _ height: CGFloat) {
        game.frame = NSRect(x: 0, y: 0, width: width, height: height)
        game.resize()
        game.refresh()
        game.layoutSubtreeIfNeeded()
        game.hud.layoutSubtreeIfNeeded()
    }
    func assertHit(_ button: NSButton) {
        let center = NSPoint(x: button.bounds.midX, y: button.bounds.midY)
        let hit = game.hud.hitTest(game.hud.convert(center, from: button))
        Study.require(!button.isHiddenOrHasHiddenAncestor && (hit === button || hit?.isDescendant(of: button) == true),
                      "life button blocked: \(button.title)")
    }
    func checkLayout() {
        Study.require(game.bounds.contains(panel.frame) && !panel.frame.intersects(game.controls.frame))
        Study.require(!panel.frame.intersects(game.scrub.frame.offsetBy(dx: game.controls.frame.minX,
                                                                      dy: game.controls.frame.minY)) || game.scrub.isHidden)
        Study.require(panel.bounds.contains(panel.scroll.frame) && panel.scroll.frame.height > 150,
                      "N panel \(panel.bounds) scroll \(panel.scroll.frame) rows \(panel.scroll.documentView?.subviews.prefix(3).map { $0.frame } ?? [])")
        Study.require(!panel.personButton.frame.intersects(panel.followButton.frame))
        let doc = Study.value(panel.scroll.documentView)
        let viewport = panel.scroll.contentView.bounds
        var bottom: CGFloat = 0
        for card in doc.subviews {
            Study.require(doc.bounds.contains(card.frame) && card.frame.minY >= bottom, "life row clipped")
            if viewport.minY < 1 && card.frame.minY < viewport.maxY - 1 {
                Study.require(card.frame.maxY <= viewport.maxY + 1, "partial row on opening a page")
            }
            for child in card.subviews {
                Study.require(card.bounds.insetBy(dx: -1, dy: -1).contains(child.frame), "life label clipped")
            }
            bottom = card.frame.maxY
        }
        Study.require(panel.subtitle.intrinsicContentSize.width <= panel.subtitle.frame.width + 1, "resident subtitle cut off")
        for button in [panel.personButton, panel.followButton, panel.previousButton, panel.nextButton, close] + panel.tabs {
            assertHit(button)
        }
        if game.replay != nil { assertHit(panel.returnButton) }
    }
    func checkPurpose(_ record: ResidentLife) {
        let text = panel.renderedText.joined()
        let number = (game.world.day - record.purposeSince) / 365
        let lower = record.purposeSince + number * 365
        Study.require(panel.renderedText.contains(record.purpose.label) && text.contains("人生の目標"))
        Study.require(text.contains(record.purpose.detail) && text.contains(record.purposeProgress))
        Study.require(text.contains("第\(number + 1)期　\(lower)〜\(lower + 364)日目"))
        Study.require(panel.renderedText.contains(record.goal.label) && text.contains("今の目標"))
        Study.require(text.contains("日目に人生の目標を達成") == (record.purposeYears >= 3))
    }
    func shot(_ name: String) throws {
        guard let out else { return }
        game.refresh()
        game.hud.layoutSubtreeIfNeeded()
        // A windowless host has no backdrop. Use the real solid accessibility material.
        game.applyMaterial(solidTest: true)
        r.fraction = 1
        let file = out.appendingPathComponent(name)
        game.still(file.path)
        if let index = game.follow, game.world.people.indices.contains(index) {
            let actor = game.world.people[index]
            let view = ConversationView(game.world, actor, actor, singleTraffic: true)
            print("life_panel_coverage", name, view.coverage(r.camera.eye, 0), "traffic", view.trafficMask(r.camera.eye, 0), "clear",
                  ViewpointOcclusion.isClear(r.camera.viewpointPose.tourPose, in: game.world, extraRoots: r.homeViewRoots),
                  "lensInside", ViewpointOcclusion.isCenterInsideBuilding(r.camera.eye, in: game.world))
        }
        let png = file.appendingPathExtension("png")
        let image = Study.value(CIImage(contentsOf: png))
        Study.require(image.extent.width == game.drawableSize.width && image.extent.height == game.drawableSize.height)
        let context = CIContext(mtlDevice: r.device)
        let space = Study.value(CGColorSpace(name: CGColorSpace.sRGB))
        for quality in [0.95, 0.9, 0.85, 0.8, 0.7, 0.6] {
            let option = CIImageRepresentationOption(rawValue: kCGImageDestinationLossyCompressionQuality as String)
            guard let data = context.jpegRepresentation(of: image, colorSpace: space, options: [option: quality]) else { continue }
            if data.count <= 2_000_000 || quality == 0.6 {
                try data.write(to: file.appendingPathExtension("jpg"), options: .atomic)
                break
            }
        }
        print("life_panel_shot", name, Int(image.extent.width), Int(image.extent.height),
              "resident", panel.visibleID ?? -1, "day", game.world.day, "tick", game.world.tick)
    }

    // Existing classic files and the empty first day of a natural world have no invented memories.
    resize(900, 560)
    key("n", .command)
    key("n", .option)
    key("n", repeatKey: true)
    Study.require(!game.showLife && game.creation == nil)
    key("n")
    Study.require(game.showLife && panel.renderedText.joined().contains("クラシック"))
    key("n")
    let start = Date(timeIntervalSince1970: 1_797_224_400)
    let zone = Study.value(TimeZone(secondsFromGMT: 9 * 3600))
    let bay = Region.japan(false)
    var settings = Setting()
    settings.coastline = true
    settings.terrain = 1
    settings.latitude = bay.lat
    settings.climate = bay.climate
    settings.altitude = Float(bay.heights.reduce(0) { $0 + max($1, 0) }) / Float(bay.heights.count)
    let seed: UInt64 = args.contains("--repair-memory") ? 1 : args.contains("--companion-memory") ? 11 : 81
    var archive = Archive.natural(seed: seed, setting: settings, region: bay, at: start, zone: zone)
    if args.contains("--repair-memory") {
        // Use a natural loss and the first actual repair. Never inject an
        // event, mark a house repaired by hand, or seed an actor's memories.
        archive.setInterval(Season.pulse)
        for _ in 0..<(370*80) {
            archive.forward()
            if archive.world.lineage?.members.contains(where: { archive.world.shelterNote($0) != nil }) == true { break }
        }
        let lost = archive.world
        let member = Study.value(lost.lineage?.members.first {
            lost.shelterNote($0) != nil && lost.builtDoor($0.home)
        })
        let id = member.id, lot = Study.value(member.life?.lostAddress)
        let record = Study.value(member.life?.memories.last { $0.kind == .lostHome && $0.lot == lot })
        Study.require(lost.tick == record.tick && !lost.builtDoor(lot))
        for _ in 0..<(80*45) {
            archive.forward()
            if archive.world.builtDoor(lot) { break }
        }
        let returned = Study.value(archive.world.lineage?.members[id])
        let returnTick = archive.world.tick
        Study.require(returned.home == lot && returned.life?.lostAddress == nil)
        let repaired = Study.value(returned.life?.memories.last {
            $0.kind == .rebuilt && $0.lot == lot && $0.tick == returnTick
        })
        archive.advanceCalendar(Season.day)
        try game.store.save(&archive)
        let loaded = try game.store.load()
        game.install(loaded)
        let disk = try Data(contentsOf: game.store.url)
        let initial = try encoder.encode(game.archive)
        let feed = game.sceneryFeed.previewRecord().data
        let before = loaded.past(record.tick - 1).world
        Study.require(before.builtDoor(lot) && before.lineage?.members[id].home == lot)
        resize(1920, 1080)
        key("n")
        panel.select(id)
        for memory in [record, repaired] {
            panel.tabs[LifePanel.Page.memories.rawValue].performClick(nil)
            let ordered = Study.value(game.world.lineage?.members[id].life).memories.reversed()
            let index = Study.value(Array(ordered).firstIndex(of: memory))
            let button = panel.rowButtons[index]
            button.scrollToVisible(button.bounds)
            assertHit(button)
            button.performClick(nil)
            Study.require(game.pollMomentReplay(wait: true))
            Study.require(game.world.tick == memory.tick && panel.visibleID == id && panel.page == .now)
            let active = Study.value(game.world.lineage?.members[id])
            let tree = Selection(group: 0, id: id).text(game.world)
            if memory.kind == .lostHome {
                Study.require(tree.contains("一時滞在 #\(member.home + 1)"))
                let note = Study.value(game.world.shelterNote(active))
                Study.require(panel.renderedText.contains(note) && active.home == member.home)
                resize(900, 560)
                checkLayout()
                resize(1920, 1080)
                checkLayout()
                try shot("01_temporary_home")
            } else {
                Study.require(tree.contains("住居 \(lot + 1)") && !tree.contains("一時滞在"))
                Study.require(active.home == lot && game.world.shelterNote(active) == nil)
                Study.require(!panel.renderedText.contains("家を直すあいだ"))
                checkLayout()
                try shot("02_home_again")
            }
            print("repair_memory", id, memory.day, memory.tick, active.home, memory.text(in: game.world))
            panel.returnButton.performClick(nil)
            Study.require(game.replay == nil && panel.visibleID == id && game.world.tick == loaded.world.tick)
        }
        let end = try encoder.encode(game.archive)
        let final = try Data(contentsOf: game.store.url)
        Study.require(initial == end && disk == final && feed == game.sceneryFeed.previewRecord().data)
        print("REPAIR_MEMORY_OK", id, lot, member.home, returned.home, "unchanged archive, disk and scenery")
        return
    }
    if args.contains("--companion-memory") {
        // Play the same handover from the two residents' own recollections.
        // There is no fabricated pet, encounter or placement in this study.
        archive.setInterval(Season.pulse)
        for _ in 0..<(400*80) {
            archive.forward()
            if archive.world.people.contains(where: { $0.pet?.placed != nil }) { break }
        }
        let found = Study.value(archive.world.people.first { $0.pet?.placed != nil }?.pet)
        let event = Study.value(found.placed)
        let tick = archive.world.tick
        Study.require(event.tick == tick && found.keeper == event.to)
        archive.advanceCalendar(3 * Season.day)
        try game.store.save(&archive)
        let loaded = try game.store.load()
        game.install(loaded)
        let disk = try Data(contentsOf: game.store.url)
        let initial = try encoder.encode(game.archive)
        let feed = game.sceneryFeed.previewRecord().data
        let justBefore = loaded.past(tick - 1).world
        let animal = Study.value(justBefore.people.first { $0.pet?.id == found.id }?.pet)
        Study.require(animal.placed == nil && animal.keeper == event.from)
        resize(1920, 1080)
        for (id, peer, kind, title) in [(event.from, event.to, LifeEvent.entrustedPet, "giver"),
                                         (event.to, event.from, .welcomedPet, "host")] {
            let member = Study.value(game.world.lineage?.members[id])
            let memory = Study.value(member.life?.memories.first {
                $0.kind == kind && $0.other == peer && $0.companion == found.id && $0.tick == tick
            })
            Study.require(justBefore.lineage?.members[id].life?.memories.contains(memory) == false)
            if !game.showLife { key("n") }
            panel.select(id)
            panel.tabs[LifePanel.Page.memories.rawValue].performClick(nil)
            let ordered = Study.value(member.life).memories.reversed()
            let index = Study.value(Array(ordered).firstIndex(of: memory))
            Study.require(panel.visibleID == id && panel.renderedMemoryTicks[index] == tick)
            let button = panel.rowButtons[index]
            button.scrollToVisible(button.bounds)
            checkLayout()
            assertHit(button)
            try shot("companion_" + title + "_today")
            button.performClick(nil)
            Study.require(game.pollMomentReplay(wait: true))
            Study.require(game.world.tick == tick && panel.visibleID == id && panel.page == .now)
            Study.require(panel.renderedText.contains(memory.text(in: game.world)))
            Study.require(game.world.people.first { $0.pet?.id == found.id }?.pet?.keeper == event.to)
            checkLayout()
            try shot("companion_" + title + "_then")
            print("companion_memory", id, memory.day, tick, memory.text(in: game.world))
            panel.returnButton.performClick(nil)
            Study.require(game.replay == nil && panel.visibleID == id && game.world.tick == loaded.world.tick)
        }
        let end = try encoder.encode(game.archive)
        let final = try Data(contentsOf: game.store.url)
        Study.require(initial == end && disk == final && feed == game.sceneryFeed.previewRecord().data)
        print("COMPANION_MEMORY_OK", found.id, "from", event.from, "to", event.to, "unchanged archive, disk and scenery")
        return
    }
    game.install(archive)
    game.menuCommand(menu)
    Study.require(game.showLife && panel.visibleID == nil && !panel.followButton.isEnabled)
    Study.require(panel.personButton.isHidden && panel.tabs.allSatisfy(\.isHidden))
    Study.require(game.validateMenuItem(menu) && menu.state == .on && panel.renderedMemoryTicks.isEmpty)
    try shot("00_first_day")
    close.performClick(nil)
    Study.require(!game.showLife && panel.isHidden)
    game.creation = Globe()
    Study.require(!game.validateMenuItem(menu))
    game.command(343)
    Study.require(!game.showLife)
    game.creation = nil

    archive.reopen(at: start.addingTimeInterval(365.0 * 86_400))
    try game.store.save(&archive)
    let loaded = try game.store.load()
    game.install(loaded)
    let diskBefore = try Data(contentsOf: game.store.url)
    let archiveBefore = try encoder.encode(game.archive)
    let feedBefore = game.sceneryFeed.previewRecord().data
    let members = Study.value(game.world.lineage).members
    let current = members.filter { m in
        m.alive && m.life != nil && game.world.people.contains { $0.identity == m.id }
    }
    Study.require(current.count > 1)
    // Choose one actual resident observable both at the end of the first
    // year and at a later life milestone, preferring a daylight scene.
    for year in [3, 5] {
        archive.reopen(at: start.addingTimeInterval(Double(365 * year) * 86_400))
    }
    Study.require(archive.world.day == 5 * 365 + 1)
    let old = Study.value(archive.world.lineage).members
    let milestones = old.filter { person in
        person.alive && (person.life?.purposeYears ?? 0) >= 3 &&
            archive.world.people.contains { $0.identity == person.id }
    }
    let fiveYears = Study.value(SeasonTimeline(archive.world, archive.commands))
    let daytime = milestones.filter { person in
        guard let event = person.life?.memories.first(where: { $0.kind == .fulfilled }) else { return false }
        let local = (fiveYears.start + fiveYears.elapsed(at: event.tick)) % Season.day
        return (8...16).contains(local / Season.hour)
    }
    func score(_ m: Resident) -> Int {
        guard let life = m.life else { return 0 }
        var value = life.memories.count + life.strength / 5 + life.bonds.count * 2
        if life.achieved > 0 { value += 30 }
        if m.partner != nil || !m.children.isEmpty { value += 20 }
        if life.memories.contains(where: { $0.other != nil }) { value += 10 }
        return value
    }
    let eligible = current.filter { m in milestones.contains { $0.id == m.id } }
    let bright = eligible.filter { m in daytime.contains { $0.id == m.id } }
    let member = Study.value((bright.isEmpty ? eligible : bright).max { score($0) < score($1) })
    let life = Study.value(member.life)
    let id = member.id
    game.follow = game.world.people.firstIndex { $0.identity == id }
    key("n")
    Study.require(game.showLife && panel.visibleID == id && !panel.isHidden && game.log.isHidden)
    Study.require(panel.renderedText.contains(life.mood.label) && panel.renderedText.contains(life.goal.label))
    let reason = LifePanel.feelingReason(life, on: game.world.day)
    Study.require(panel.renderedText.joined().contains(reason) && panel.renderedText.joined().contains(life.goalReason))
    // A newly arrived person may not have met anyone yet. A later
    // encounter need not immediately erase a previously strong mood.
    var lonely = life
    lonely.feeling = .alone
    lonely.mood = .lonely
    lonely.memories = [LifeMemory(kind: .arrived, tick: 0, day: 40)]
    // A later choice of direction must not erase the first observation.
    lonely.purposeSince = 58
    lonely.changedAt = 65
    lonely.lastContact = 40
    Study.require(LifePanel.feelingReason(lonely, on: 70).contains("直近30日間、交流の記録がない"))
    lonely.lastContact = 44
    Study.require(LifePanel.feelingReason(lonely, on: 65).contains("最後の交流は44日目（21日前）"))
    Study.require(LifePanel.feelingReason(lonely, on: 70).contains("最後の交流は44日目（26日前）"))
    lonely.finalDay = 69
    Study.require(LifePanel.feelingReason(lonely, on: 700).contains("最後の交流は44日目（25日前）"))
    lonely.lastContact = 65
    Study.require(LifePanel.feelingReason(lonely, on: 70).contains("その日に交流した後も寂しさが残る"))
    lonely.lastContact = 68
    Study.require(LifePanel.feelingReason(lonely, on: 70).contains("68日目に交流した後も寂しさが残る"))
    Study.require(panel.renderedText.joined().contains("\(life.progress) / \(life.target)\(life.goal.unit)"))
    checkPurpose(life)
    checkLayout()
    var trafficChecks = 0
    for person in current {
        panel.select(person.id)
        Study.require(panel.visibleID == person.id && game.world.people[Study.value(game.follow)].identity == person.id)
        let actor = game.world.people[Study.value(game.follow)]
        let view = ConversationView(game.world, actor, actor, singleTraffic: true)
        if let vehicle = view.vehicles.first?.first {
            Study.require(view.trafficMask(r.camera.eye, 0) == 0, "initial view obscured by traffic")
            // A previously followed resident can be selected again at a
            // frozen instant. A blocked orbit must not be reused forever.
            let offset = vehicle.cabin - r.camera.eye
            r.camera.center += offset
            Study.require(view.trafficMask(r.camera.eye, 0) != 0)
            panel.select(person.id)
            Study.require(view.trafficMask(r.camera.eye, 0) == 0, "reused an obstructed follow camera")
            trafficChecks += 1
        }
        let account = Study.value(person.life)
        checkPurpose(account)
        checkLayout()
    }
    Study.require(trafficChecks > 0)
    print("life_panel_traffic", trafficChecks, "initial and reselected views clear")
    panel.select(id)
    key("\t", code: 48)
    Study.require(panel.visibleID != id && game.follow != nil)
    key("\u{19}", .shift, code: 48)
    Study.require(panel.visibleID == id && game.world.people[Study.value(game.follow)].identity == id)
    Study.require(panel.residentMenu().item(withTag: id)?.state == .on)
    panel.followButton.performClick(nil)
    Study.require(game.follow == nil && panel.visibleID == id)
    game.revealConversation(at: 1)
    Study.require(!game.showTalk, "unsolicited talk covered the resident")
    panel.followButton.performClick(nil)
    Study.require(game.world.people[Study.value(game.follow)].identity == id)
    let count = panel.rebuilds
    for _ in 0..<80 { game.refresh() }
    Study.require(count == panel.rebuilds, "paused panel rebuilt unnecessarily")
    try shot("01_today_small")
    resize(1920, 1080)
    checkLayout()
    try shot("02_today_4k")

    panel.tabs[LifePanel.Page.ties.rawValue].performClick(nil)
    checkLayout()
    try shot("03_ties_4k")
    let relativeButton = Study.value(panel.rowButtons.first, "no connection to follow in annual sample")
    assertHit(relativeButton)
    relativeButton.performClick(nil)
    let other = Study.value(panel.visibleID)
    Study.require(other != id)
    key("k")
    Study.require(game.genealogy?.group == 0 && game.genealogy?.id == other && !game.showLife)
    key("n")
    Study.require(game.genealogy == nil && panel.visibleID == other)
    panel.select(id)
    panel.tabs[LifePanel.Page.memories.rawValue].performClick(nil)
    let memories = life.memories.reversed().filter { $0.tick >= 0 && $0.tick <= game.world.tick }
    Study.require(panel.renderedMemoryTicks == memories.map(\.tick))
    let first = Study.value(panel.rowButtons.first)
    assertHit(first)
    let document = Study.value(panel.scroll.documentView)
    let clip = panel.scroll.contentView
    clip.scroll(to: NSPoint(x: 0, y: max(0, document.bounds.height - clip.bounds.height)))
    assertHit(Study.value(panel.rowButtons.last))
    clip.scroll(to: .zero)
    try shot("04_memories_4k")
    resize(900, 560)
    checkLayout()
    try shot("05_memories_small")
    resize(1920, 1080)
    print("life_panel_observation_ok", "current", current.count, "selected", member.name, "mood", life.mood.label,
          "goal", life.goal.label, "achieved", life.achieved, "memories", memories.count, "bonds", life.bonds.count)

    // Cancel a real row click, then visit an earlier record and check exact T parity.
    let click = Study.value(panel.rowButtons.first)
    click.performClick(nil)
    Study.require(game.pendingMoment != nil && game.frozen && panel.visibleID == nil)
    Study.require(panel.renderedMemoryTicks.isEmpty && !panel.renderedText.contains(member.name))
    Study.require(panel.title.stringValue.hasSuffix("%") && panel.returnButton.title == "中止")
    panel.returnButton.performClick(nil)
    Study.require(game.pendingMoment == nil && game.replay == nil && panel.visibleID == id)
    Study.require(!panel.title.stringValue.contains("移動中"))
    let timeline = Study.value(SeasonTimeline(game.world, game.archive.commands))
    let olderEvents = memories.filter { $0.tick > 0 && $0.day < game.world.day - 1 }
    let daylightEvents = olderEvents.filter { event in
        let local = (timeline.start + timeline.elapsed(at: event.tick)) % Season.day
        return (8...16).contains(local / Season.hour)
    }
    let target = Study.value(daylightEvents.first { $0.other != nil }
        ?? daylightEvents.first { $0.goal != nil } ?? daylightEvents.first ?? olderEvents.first)
    Study.require(panel.renderedText.contains { $0.hasPrefix(timeline.stamp(target.tick)) })
    let expected = game.archive.past(target.tick).world
    let expectedLife = Study.value(expected.lineage?.members.first(where: { $0.id == id })?.life)
    game.speed = 1
    game.frozen = false
    game.carry = 0.25
    let camera = r.camera, follow = game.follow
    Study.require(panel.visit(target))
    Study.require(game.pollMomentReplay(wait: true))
    Study.require(game.note.stringValue != "移動を中止しました", "stale cancellation notice during a new visit")
    Study.require(game.world.tick == target.tick && game.world.day == expected.day && game.frozen)
    Study.require(panel.visibleID == id && game.world.people[Study.value(game.follow)].identity == id)
    Study.require(game.world.lineage?.members[id].life == expectedLife)
    Study.require(panel.page == .now && !panel.returnButton.isHidden)
    Study.require(panel.renderedText.contains(target.text(in: expected)))
    checkPurpose(expectedLife)
    checkLayout()
    try shot("06_then_4k")
    panel.tabs[LifePanel.Page.memories.rawValue].performClick(nil)
    Study.require(panel.renderedMemoryTicks.allSatisfy { $0 <= target.tick })
    if let future = memories.first(where: { $0.tick > target.tick }) {
        Study.require(!panel.visit(future), "future record exposed during a historical visit")
    }
    game.command(14)
    panel.step(reverse: false)
    panel.returnButton.performClick(nil)
    Study.require(game.replay == nil && game.pendingMoment == nil && game.activeMoment == nil)
    Study.require(panel.visibleID == id && panel.page == .memories && game.follow == follow)
    Study.require(game.speed == 1 && !game.frozen && game.carry == 0.25)
    Study.require(camera.center == r.camera.center && camera.yaw == r.camera.yaw &&
                  camera.pitch == r.camera.pitch && camera.radius == r.camera.radius)
    Study.require(panel.renderedMemoryTicks == memories.map(\.tick))

    // Scrubbing to before the resident arrived cannot display the future name, story or relationships.
    Study.require(panel.visit(target))
    Study.require(game.pollMomentReplay(wait: true))
    game.scrub.doubleValue = 0
    game.seek()
    Study.require(game.world.tick == 0 && panel.visibleID == nil && game.follow == nil)
    Study.require(!panel.renderedText.contains(member.name) && panel.renderedMemoryTicks.isEmpty)
    key("t")
    Study.require(game.replay == nil && !game.showLife && game.follow == follow)
    let archiveAfter = try encoder.encode(game.archive)
    let diskAfter = try Data(contentsOf: game.store.url)
    Study.require(archiveBefore == archiveAfter && diskBefore == diskAfter)
    Study.require(game.sceneryFeed.previewRecord().data == feedBefore)
    print("life_panel_replay_ok", "day", target.day, "time", timeline.clock(target.tick), "tick", target.tick,
          "memory", target.text(in: expected),
          "camera=exact archive=exact disk=exact scenery=exact")

    // A plain timeline lacks a MomentReturnState. In a temporary playback only,
    // move this actor to a different index and make sure the return follows the ID.
    var shifted = game.archive.past(game.world.tick)
    let beforeIndex = Study.value(shifted.world.people.firstIndex { $0.identity == id })
    let otherIndex = Study.value(shifted.world.people.firstIndex { $0.identity != nil && $0.identity != id })
    shifted.world.people.swapAt(beforeIndex, otherIndex)
    game.replay = shifted
    game.previous = shifted.world
    game.releaseFollow()
    key("n")
    panel.select(id)
    Study.require(game.follow == otherIndex)
    panel.returnButton.performClick(nil)
    Study.require(game.follow == beforeIndex && panel.visibleID == id)
    // The final period of a former resident does not roll forward with the
    // village. Use an isolated playback copy to exercise this even in a quiet year.
    var priorResident = game.archive.past(game.world.tick)
    let leftAt = priorResident.world.familyTime, finalDay = priorResident.world.day
    priorResident.world.lineage?.members[id].departed = leftAt
    priorResident.world.lineage?.members[id].life?.finalDay = finalDay
    priorResident.world.people.remove(at: beforeIndex)
    game.releaseFollow()
    game.replay = priorResident
    game.previous = priorResident.world
    game.refresh()
    let previousText = panel.renderedText.joined()
    Study.require(previousText.contains("最終期") && !previousText.contains("今期"))
    Study.require(previousText.contains("〜\(finalDay)日目"))
    Study.require(panel.visibleID == id && !panel.followButton.isEnabled && game.follow == nil)
    // Simulate a read-only, pre-feature playback without mutating its archive.
    var older = game.archive.past(game.world.tick)
    older.world.lifeStart = nil
    for i in members.indices { older.world.lineage?.members[i].life = nil }
    game.replay = older
    game.previous = older.world
    game.follow = beforeIndex
    game.refresh()
    Study.require(panel.renderedText.contains("記録なし") && panel.renderedMemoryTicks.isEmpty)
    panel.tabs[LifePanel.Page.memories.rawValue].performClick(nil)
    Study.require(!panel.visit(target) && panel.renderedMemoryTicks.isEmpty)
    key("t")
    Study.require(game.replay == nil && !game.showLife && game.follow == beforeIndex)

    // Same IDs in another world cannot inherit selections, pending jumps, or clickable rows.
    key("n")
    game.advance(0.5)
    game.refresh()
    Study.require(game.world.tick > loaded.world.tick && panel.visibleID == id)
    key("j")
    Study.require(game.journal && !game.showLife)
    key("n")
    Study.require(!game.journal && game.showLife)
    key("y")
    Study.require(game.guide && !game.showLife)
    key("n")
    game.command(340)
    Study.require(game.showWaterBudget && !game.showLife)
    key("n")
    game.command(26)
    Study.require(game.showTalk && !game.showLife)
    key("n")
    panel.select(id)
    Study.require(panel.visit(target))
    game.install(Archive(seed: 37))
    game.refresh()
    Study.require(game.pendingMoment == nil && !game.showLife && panel.selectedID == nil)
    key("n")
    let otherID = panel.visibleID
    click.performClick(nil)
    Study.require(game.pendingMoment == nil && game.replay == nil && panel.visibleID == otherID)
    key("\u{1b}", code: 53)
    Study.require(!game.showLife && panel.isHidden)

    // Let the same people grow older. Their long-term aim can outlive
    // several daily goals and its first milestone stays independently visitable.
    let mature = Study.value(milestones.first { $0.id == id })
    let record = Study.value(mature.life)
    Study.require(life.purpose == record.purpose && life.purposeSince == record.purposeSince)
    let success = record.memories.filter { $0.kind == .fulfilled }
    Study.require(success.count == 1)
    let milestone = Study.value(success.first)
    game.install(archive)
    key("n")
    panel.select(mature.id)
    checkPurpose(record)
    checkLayout()
    Study.require(panel.renderedMemoryTicks.contains(milestone.tick))
    try shot("07_five_years_4k")
    resize(900, 560)
    checkLayout()
    resize(1920, 1080)
    let beforeVisit = game.world.tick
    Study.require(panel.visit(milestone) && game.pollMomentReplay(wait: true))
    let atMilestone = Study.value(game.world.lineage?.members[mature.id].life)
    Study.require(game.world.tick == milestone.tick && atMilestone.purposeYears == 3)
    Study.require(atMilestone.purpose == record.purpose && atMilestone.purposeSince == record.purposeSince)
    Study.require(panel.renderedText.contains(milestone.text(in: game.world)))
    checkPurpose(atMilestone)
    checkLayout()
    try shot("08_fulfillment_4k")
    panel.returnButton.performClick(nil)
    Study.require(game.replay == nil && game.world.tick == beforeVisit && panel.visibleID == mature.id)
    checkPurpose(record)
    Study.require(game.world.lineage?.members[mature.id].life == record)
    try shot("09_returned_4k")
    print("life_panel_years_ok", "resident", mature.name, "day", game.world.day, "purpose", record.purpose.label,
          "since", record.purposeSince, "met", milestone.day, "time", fiveYears.clock(milestone.tick), "years", record.purposeYears,
          "ongoing", record.goal.label, "fulfilled", milestones.count)

    // Force a large gap between the nearest snapshot and a real memory.
    // Sample the worker's progress without polling its result into the UI.
    var sparse = archive
    sparse.snapshots.removeAll()
    game.install(sparse)
    key("n")
    panel.select(id)
    Study.require(panel.visit(milestone))
    let job = Study.value(game.jump)
    let builds = panel.rebuilds
    let end = CACurrentMediaTime() + 2
    while job.progressPercent < 10 && CACurrentMediaTime() < end {
        Thread.sleep(forTimeInterval: 0.01)
        game.refresh()
    }
    let lower = job.progressPercent
    game.refresh()
    let value = Study.value(Int(panel.title.stringValue.split(separator: "　").last?.dropLast() ?? ""))
    Study.require(value >= lower && value <= job.progressPercent && (0...100).contains(value))
    Study.require(panel.title.intrinsicContentSize.width <= panel.title.frame.width + 1)
    Study.require(panel.visibleID == nil && panel.returnButton.title == "中止")
    assertHit(panel.returnButton)
    try shot("10_loading_4k")
    Study.require(panel.rebuilds == builds, "rebuilding the loading panel to display progress")
    panel.returnButton.performClick(nil)
    Study.require(game.jump == nil && game.pendingMoment == nil && game.replay == nil)
    Study.require(panel.visibleID == id && game.world.tick == beforeVisit && !panel.title.stringValue.contains("%"))
    Study.require(job.result(in: sparse.id, wait: true) == nil)
    print("life_panel_progress_ok", "percent", value, "rebuilds=0 cancelled=restored")

    if capture, let out {
        try lifePanelMovie(game, first: loaded, later: archive, id: id, milestone: milestone,
                           to: out.appendingPathComponent("life_panel_4k.mp4"))
    }

    // Like the other menu studies, attach an editor to a never-presented
    // window and verify that marked Japanese text owns ordinary keys and Tab.
    let hidden = NSWindow(contentRect: NSRect(x: -4000, y: -4000, width: 900, height: 560),
                          styleMask: [.borderless], backing: .buffered, defer: true)
    let host = NSView(frame: NSRect(x: 0, y: 0, width: 900, height: 560))
    let editor = NSTextView(frame: NSRect(x: 0, y: 0, width: 220, height: 24))
    host.addSubview(game)
    host.addSubview(editor)
    hidden.contentView = host
    hidden.makeFirstResponder(editor)
    editor.setMarkedText("きおく", selectedRange: NSRange(location: 3, length: 0),
                         replacementRange: NSRange(location: NSNotFound, length: 0))
    Study.require(!hidden.isVisible && editor.hasMarkedText() && game.hasActiveTextInput)
    key("n")
    key("\t", code: 48)
    game.command(343)
    Study.require(!game.validateMenuItem(menu) && hidden.firstResponder === editor && panel.visibleID == mature.id)
    editor.unmarkText()
    game.removeFromSuperview()
    hidden.contentView = nil
    print("life_panel_coverage_ok", "annualResidents", current.count, "former=preserved ime=guarded")
    print("LIFE_PANEL_OK", "selection=stable classic=honest worldSwitch=isolated")
}

/// A 14-second, soundless recording of the real scene, camera and controls.
/// Switch between two checkpoints of the same world. Only the test copies
/// advance; the saved record and the player's desktop are never opened.
private func lifePanelMovie(_ game: Game, first: Archive, later: Archive, id: Int,
                            milestone: LifeMemory, to url: URL) throws {
    Study.require(game.testing && game.window == nil && first.id == later.id)
    let width = 3840, height = 2160, rate = 30, duration = 14
    let dt = 1 / Double(rate), panel = game.lifePanel, r = game.renderer
    let space = Study.value(CGColorSpace(name: CGColorSpace.sRGB))
    let context = CIContext(mtlDevice: r.device, options: [.cacheIntermediates: false])
    let bounds = CGRect(x: 0, y: 0, width: CGFloat(width), height: CGFloat(height))
    let desc = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm, width: width,
                                                        height: height, mipmapped: false)
    desc.usage = [.renderTarget, .shaderRead]
    let texture = Study.value(r.device.makeTexture(descriptor: desc))
    let encoder = Process(), pipe = Pipe()
    encoder.executableURL = URL(fileURLWithPath: "/opt/homebrew/bin/ffmpeg")
    encoder.arguments = ["-loglevel", "error", "-y", "-f", "rawvideo", "-pix_fmt", "bgra",
                         "-s", "\(width)x\(height)", "-r", String(rate), "-i", "-", "-an",
                         "-vf", "scale=out_color_matrix=bt709,format=yuv420p", "-c:v", "h264_videotoolbox",
                         "-b:v", "28M", "-color_primaries", "bt709", "-color_trc", "bt709",
                         "-colorspace", "bt709", "-movflags", "+faststart", url.path]
    encoder.standardInput = pipe
    let input = pipe.fileHandleForWriting
    Study.require(fcntl(input.fileDescriptor, F_SETNOSIGPIPE, 1) != -1, "cannot protect movie pipe")
    try encoder.run()
    defer {
        try? input.close()
        if encoder.isRunning { encoder.waitUntilExit() }
    }
    func open(_ snapshot: Archive) {
        game.install(snapshot)
        game.until = 0
        game.frozen = false
        game.command(343)
        panel.select(id)
        game.applyMaterial(solidTest: true)
    }

    var pixels = Data(count: width * height * 4)
    let start = CACurrentMediaTime()
    for i in 0..<(duration * rate) {
        try autoreleasepool {
            switch i {
            case 0: open(first)
            case 3 * rate: panel.tabs[LifePanel.Page.ties.rawValue].performClick(nil)
            case 5 * rate: panel.tabs[LifePanel.Page.memories.rawValue].performClick(nil)
            case 7 * rate: open(later)
            case 10 * rate:
                Study.require(panel.visit(milestone) && game.pollMomentReplay(wait: true))
                Study.require(game.world.tick == milestone.tick && game.frozen)
            case 12 * rate:
                panel.returnButton.performClick(nil)
                Study.require(game.replay == nil && !game.frozen)
            default: break
            }
            game.advance(dt)
            if i % 4 == 0 { game.refresh() }
            let fraction = Float(game.carry)
            let w = game.world.interpolated(from: game.previous, fraction)
            let index = Study.value(game.follow)
            Study.require(panel.visibleID == id && w.people.indices.contains(index) && w.people[index].identity == id)
            if i % rate == 0 {
                print("life_panel_movie", i, "day", w.day, "tick", w.tick, "page", panel.page.title)
                fflush(stdout)
            }
            r.fraction = fraction
            game.centerTrackedActor(w, dt)
            let command = game.renderTrackedScene(w, fraction, dt, start + Double(i) * dt, texture)
            command.commit()
            command.waitUntilCompleted()
            Study.require(command.status == .completed, "life movie frame failed")
            let scene = Study.value(CIImage(mtlTexture: texture, options: [.colorSpace: space])).oriented(.downMirrored)
            let hud = game.hud
            hud.layoutSubtreeIfNeeded()
            let image = Study.value(hud.bitmapImageRepForCachingDisplay(in: hud.bounds))
            hud.cacheDisplay(in: hud.bounds, to: image)
            let overlay = CIImage(cgImage: Study.value(image.cgImage)).transformed(by:
                CGAffineTransform(scaleX: CGFloat(width) / CGFloat(image.pixelsWide),
                                  y: CGFloat(height) / CGFloat(image.pixelsHigh)))
            // The bitmap destination writes top-down rows. Only the source
            // Metal texture needs correcting for the CIImage coordinate system.
            let frame = overlay.composited(over: scene)
            pixels.withUnsafeMutableBytes { bytes in
                context.render(frame, toBitmap: bytes.baseAddress!, rowBytes: width * 4,
                               bounds: bounds, format: .BGRA8, colorSpace: space)
            }
            try input.write(contentsOf: pixels)
        }
    }
    try input.close()
    encoder.waitUntilExit()
    Study.require(encoder.terminationStatus == 0 && game.world.tick > later.world.tick)
    print("LIFE_PANEL_MOVIE_OK", width, height, rate, duration * rate, "resident", id)
}
