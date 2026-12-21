import AppKit

extension World {
    func lifeMember(_ id: Int?) -> Resident? {
        guard let id, let members = lineage?.members, members.indices.contains(id),
              members[id].id == id else { return nil }
        return members[id]
    }

    fileprivate var lifeRoster: [Int] {
        people.compactMap { a in
            guard a.species == 0, let member = lifeMember(a.identity), member.alive else { return nil }
            return member.id
        }
    }

    fileprivate func lifeActor(_ id: Int?) -> Int? {
        guard let id, lifeMember(id)?.alive == true else { return nil }
        return people.firstIndex { $0.species == 0 && $0.identity == id }
    }
}

extension Game {
    var canOpenLifePanel: Bool {
        guard creation == nil, watchPanel == nil, !hasActiveTextInput,
              !isMainGameWindowBlocked else { return false }
        return showLife || (pendingMoment == nil && jump == nil)
    }

    func toggleLifePanel() {
        guard canOpenLifePanel else { return }
        let indoors = excursion?.visibleResident(world)
        if indoors == nil || excursion?.letterActor != nil { finishExcursion() }
        if hudHidden { command(15) }
        if showLife {
            closeDetails()
        } else {
            let familyID = genealogy.flatMap { $0.group == 0 ? $0.id : nil }
            let trackedID = follow.flatMap { world.people.indices.contains($0) ? world.people[$0].identity : nil }
            closeDetails()
            summaryOpen = false
            tool = 0
            renderer.preview = .zero
            updateToolCursor()
            showLife = true
            lifePanel.open(self, preferred: indoors ?? familyID ?? trackedID)
        }
        refresh()
    }

    /// Following is visual only. Neither selection nor a historical visit writes a viewpoint or save.
    fileprivate func focusLifeMember(_ id: Int) {
        if excursion?.home != nil {
            // Leave a current close-up in place when opening N for that same
            // person. Choosing someone else must never keep the previous room.
            if excursion?.letterActor == nil && excursion?.visibleResident(world) == id { return }
            finishExcursion()
        }
        let w = world
        guard let m = w.lifeMember(id) else { return }
        if let i = w.lifeActor(id), follow == i, renderer.underground.mode == 0 {
            let a = w.people[i]
            if w.era != 4 || ConversationView(w, a, a, singleTraffic: true).trafficMask(renderer.camera.eye, 0) == 0 {
                return
            }
        }
        detachCameraTracking()
        guard let i = w.lifeActor(id) else { return }
        renderer.underground.mode = 0
        renderer.resetWeatherBlend()
        let a = w.people[i], height = m.stature(w.familyTime)
        if let outside = w.entranceView(a) {
            follow = i
            transitionCamera(to: outside, duration: 0)
            return
        }
        let center = pos(a.p) + up * height
        let radius = height * 2.6 + 0.9
        let scene = ConversationView(w, a, a, singleTraffic: true)
        let trees = renderer.homeViewRoots
        let aspect = Float(max(1, bounds.width) / max(1, bounds.height))
        var target = Camera(center: center, yaw: a.heading + 0.36, pitch: 0.19, radius: radius)
        var best = Float.infinity
        // A frozen memory has no frames for follow-camera smoothing to recover
        // from a passer-by. Prefer a clear face and torso on the very first frame.
        // Along a narrow street a resident can face the wall. Allow the
        // camera to step around or closer before shooting through the house.
        let sides: [Float] = [0.36, -0.36, 0.60, -0.60, 0.72, -0.72, 0, 1.04, -1.04, 1.36, -1.36,
                              1.56, -1.56, 1.74, -1.74, 2.02, -2.02, 2.38, -2.38, 2.76, -2.76, .pi]
        for scale: Float in [1, 0.8, 0.64] {
            if (1 - scale) * radius * 8 >= best { break }
            for pitch: Float in [0.19, 0.37, 0.56] {
                for side in sides {
                    var cost = abs(side - 0.36) * 0.65 + (pitch - 0.19) * 2.5 + max(0, abs(side) - 1.36) * 9
                    guard cost < best else { continue }
                    let candidate = Camera(center: center, yaw: a.heading + side, pitch: pitch, radius: radius * scale).unobstructed(w)
                    cost += max(0, radius - candidate.radius) * 8
                    // Both subjects in this single-person view are the same
                    // resident. Count the three landmarks once. A hand
                    // crossing the orbit is preferable to losing the face.
                    let covered = scene.coverage(candidate.eye, 0)
                    if covered & 1 != 0 { cost += 38 }
                    if covered & 2 != 0 { cost += 22 }
                    if covered & 4 != 0 { cost += 7 }
                    // Even a brief occlusion lasts indefinitely in a paused
                    // memory. Score the vehicle at the recorded instant.
                    let car = scene.trafficMask(candidate.eye, 0)
                    if car != 0 { cost += car & 1 != 0 ? 72 : 54 }
                    cost += scene.backdrop(candidate.eye, 0) * 0.9
                    cost += scene.middle(candidate.eye, center, aspect) * 1.2
                    guard cost < best else { continue }
                    if !ViewpointOcclusion.isClear(candidate.viewpointPose.tourPose, in: w, extraRoots: trees) {
                        cost += ViewpointOcclusion.isCenterInsideBuilding(candidate.eye, in: w) ? 200 : 90
                    }
                    if cost < best { best = cost; target = candidate }
                }
            }
        }
        follow = i
        // Avoid flying through buildings when moving to a distant household.
        let easy = ViewpointOcclusion.evaluateTourTransition(
            from: renderer.camera.viewpointPose.tourPose, to: target.viewpointPose.tourPose,
            in: w, extraRoots: trees) == .smoothFlight
        transitionCamera(to: target, duration: easy ? 0.34 : 0)
    }
}

/// N uses the same glass, bottom-bar clearance and close control as the other observation panels.
/// Only stable resident IDs survive a frame. In particular, a past view never borrows a live biography.
final class LifePanel: NSView {
    enum Page: Int, CaseIterable {
        case now, memories, ties, letters
        var title: String {
            switch self {
            case .now: return "いま"
            case .memories: return "記憶"
            case .ties: return "つながり"
            case .letters: return "便り"
            }
        }
    }

    private enum Link: Equatable {
        case visit(LifeMemory)
        case relative(Int)
        var title: String {
            switch self {
            case .visit: return "その時へ"
            case .relative: return "この人へ"
            }
        }
    }

    private struct Status: Equatable {
        let action: String
        var needs: [String] = []
        var symbol: String {
            switch action {
            case "畑仕事": return "leaf"
            case "水飲み": return "drop"
            case "ごはん": return "fork.knife"
            case "普請": return "hammer"
            case "休息", "休憩", "ひと休み", "夜の休息": return "bed.double"
            case "交流", "相談", "頼む", "返事", "聞く": return "bubble.left.and.bubble.right"
            case "荷運び": return "shippingbox"
            case "見守る": return "eye"
            case "待ち合わせ": return "clock"
            case "受け取る", "水を渡す", "食事を渡す": return "hand.raised"
            case "転出": return "suitcase"
            case "故人": return "book.closed"
            case "避難": return "exclamationmark.triangle"
            case "追跡できません": return "person"
            default: return "figure.walk"
            }
        }
    }

    private struct Entry: Equatable {
        let caption: String
        let heading: String
        var body = ""
        var symbol = "book"
        var fraction: CGFloat?
        var link: Link?
        var activities: [String] = []
    }

    private static func feelingSymbol(_ mood: LifeMood) -> String {
        switch mood {
        case .joy: return "face.smiling"
        case .calm: return "leaf"
        case .pride: return "star"
        case .worry: return "cloud"
        case .sadness: return "cloud.rain"
        case .lonely: return "moon"
        }
    }

    private static func memorySymbol(_ kind: LifeEvent) -> String {
        switch kind {
        case .married: return "heart"
        case .born, .childBorn: return "figure.and.child.holdinghands"
        case .arrived, .moved: return "suitcase"
        case .firstHouse, .rebuilt, .lostHome: return "house"
        case .achieved, .fulfilled: return "checkmark.circle"
        case .practiced, .chosePurpose, .changedGoal: return "flag"
        case .adopted, .entrustedPet, .welcomedPet: return "pawprint"
        case .met: return "person.2"
        case .walked: return "figure.walk"
        case .gaveMeal, .receivedMeal, .shortFood: return "fork.knife"
        case .gaveWater, .receivedWater, .shortWater: return "drop"
        case .sentNews, .sentReply: return "paperplane"
        case .readNews, .readReply: return "envelope.open"
        default: return "clock"
        }
    }

    /// A small, value-only description of what is actually visible. Advancing a tick
    /// without changing any displayed facts must not rebuild the scroll document.
    private struct Sheet: Equatable {
        let title, name, subtitle: String
        let count: Int
        let selected, available, tracking, past, loading: Bool
        let page: Page
        let entries: [Entry]
        var status: Status?
    }

    private final class Document: NSView {
        override var isFlipped: Bool { true }
    }

    /// The time axis belongs to the row so that scrolling never leaves
    /// a marker behind, even if a new memory is inserted above the reader.
    private final class Row: NSView {
        var separator: CGFloat?
        var axis: (CGFloat, CGFloat, Bool, Bool)?
        override var isFlipped: Bool { true }
        override func draw(_ rect: NSRect) {
            let path = NSBezierPath()
            NSColor.separatorColor.setStroke()
            path.lineWidth = 1
            if let left = separator {
                path.move(to: NSPoint(x: left, y: 0.5))
                path.line(to: NSPoint(x: bounds.maxX, y: 0.5))
            }
            if let (x, center, first, last) = axis {
                if !first {
                    path.move(to: NSPoint(x: x, y: 0))
                    path.line(to: NSPoint(x: x, y: center - 13))
                }
                if !last {
                    path.move(to: NSPoint(x: x, y: center + 13))
                    path.line(to: NSPoint(x: x, y: bounds.maxY))
                }
            }
            path.stroke()
        }
    }

    private final class Pages: NSView {
        var selection = NSRect.zero {
            didSet { if oldValue != selection { needsDisplay = true } }
        }
        override func draw(_ rect: NSRect) {
            NSColor.quaternaryLabelColor.setFill()
            let radius = bounds.height / 2
            NSBezierPath(roundedRect: bounds, xRadius: radius, yRadius: radius).fill()
            NSColor.labelColor.setFill()
            let h = selection.height / 2
            NSBezierPath(roundedRect: selection, xRadius: h, yRadius: h).fill()
        }
    }

    private final class JumpButton: NSButton {
        var link: Link?
        var memberID: Int?
        var archiveID: UUID?
        override func resetCursorRects() {
            super.resetCursorRects()
            addCursorRect(bounds, cursor: .pointingHand)
        }
    }

    private weak var game: Game?
    private var archiveID: UUID?
    private(set) var selectedID: Int?
    private(set) var page = Page.now
    private var awaiting: (id: Int, memory: LifeMemory, request: MomentReplayRequest)?
    private var arrived: (id: Int, memory: LifeMemory)?
    private var liveSelection: (id: Int, page: Page, offset: CGFloat)?
    private var savedOffset: CGFloat?
    private var sheet: Sheet?
    private var memoryStamps = [Int: String]()
    private var lastScale: CGFloat = 0
    private var lastSize: NSSize = .zero
    private(set) var rebuilds = 0

    let title = NSTextField(labelWithString: "")
    let subtitle = NSTextField(labelWithString: "")
    private let scrollHint = NSTextField(labelWithString: "")
    let previousButton = NSButton(), nextButton = NSButton(), personButton = NSButton()
    let followButton = NSButton(), returnButton = NSButton()
    let tabs = Page.allCases.map { _ in NSButton() }
    private let face = ResidentPortrait()
    private let statusIcons = (0..<3).map { _ in NSImageView() }
    private let statusLabels = (0..<3).map { _ in NSTextField(labelWithString: "") }
    private let pages = Pages()
    let scroll = PassiveScrollView()
    private let document = Document()
    override var isFlipped: Bool { true }

    var visibleID: Int? {
        guard let game, game.showLife, game.archive.id == archiveID, game.jump == nil else { return nil }
        return game.world.lifeMember(selectedID)?.id
    }

    private var activeGame: Game? {
        guard let game, game.showLife, !isHidden, !game.hudHidden,
              game.archive.id == archiveID, game.canOpenLifePanel else { return nil }
        return game
    }

    func open(_ game: Game, preferred: Int?) {
        archiveID = game.archive.id
        let w = game.world
        selectedID = w.lifeMember(preferred)?.id ?? w.lifeRoster.first ?? w.lineage?.members.last?.id
        page = .now
        savedOffset = 0
        if let id = selectedID { game.focusLifeMember(id) }
    }

    func dismiss(cancelJump: Bool) {
        if let game, game.excursion?.letterActor != nil { game.finishExcursion() }
        let ownJump = awaiting?.request == game?.pendingMoment?.request && awaiting != nil
        archiveID = nil
        selectedID = nil
        awaiting = nil
        arrived = nil
        liveSelection = nil
        sheet = nil
        memoryStamps.removeAll()
        savedOffset = nil
        if cancelJump && ownJump { game?.cancelMomentJump() }
    }

    func willScrub() {
        if let game, game.excursion?.home != nil { game.finishExcursion() }
        awaiting = nil
        arrived = nil
    }

    // Mouse selection already set the orbit and the actor index.
    func selectClicked(_ id: Int) {
        guard let game, game.archive.id == archiveID, game.jump == nil,
              game.world.lifeMember(id) != nil else { return }
        selectedID = id
        savedOffset = 0
    }

    func select(_ id: Int) {
        guard let game = activeGame, game.jump == nil, game.world.lifeMember(id) != nil else { return }
        selectedID = id
        savedOffset = 0
        game.focusLifeMember(id)
        game.refresh()
        game.window?.makeFirstResponder(game)
    }

    func step(reverse: Bool) {
        guard let game = activeGame, game.jump == nil else { return }
        let ids = game.world.lifeRoster
        guard !ids.isEmpty else { return }
        let current = selectedID.flatMap { ids.firstIndex(of: $0) } ?? (reverse ? 0 : -1)
        select(ids[(current + (reverse ? ids.count - 1 : 1)) % ids.count])
    }

    @objc private func previous() { step(reverse: true) }
    @objc private func nextPerson() { step(reverse: false) }

    func residentMenu() -> NSMenu {
        let menu = NSMenu()
        guard let game = activeGame, game.jump == nil else { return menu }
        let w = game.world
        func add(_ m: Resident, to menu: NSMenu) {
            let item = menu.addItem(withTitle: "\(m.name)　#\(m.id + 1)　\(m.age(w.familyTime))歳",
                                    action: #selector(choosePerson(_:)), keyEquivalent: "")
            item.tag = m.id
            item.target = self
            item.representedObject = game.archive.id
            item.state = m.id == selectedID ? .on : .off
        }
        for id in w.lifeRoster {
            if let person = w.lifeMember(id) { add(person, to: menu) }
        }
        if let members = w.lineage?.members {
            let former = members.reversed().filter { !$0.alive }
            if !former.isEmpty {
                let sub = NSMenu()
                menu.addItem(withTitle: "転出した人・故人", action: nil, keyEquivalent: "").submenu = sub
                for m in former { add(m, to: sub) }
            }
        }
        return menu
    }

    @objc private func choosePerson(_ sender: NSMenuItem) {
        guard let id = sender.representedObject as? UUID, id == archiveID else { return }
        select(sender.tag)
    }

    @objc private func showPeople() {
        guard let game = activeGame, game.window != nil else { return }
        residentMenu().popUp(positioning: nil, at: NSPoint(x: 0, y: personButton.bounds.height + 4), in: personButton)
        game.window?.makeFirstResponder(game)
    }

    @objc private func toggleTracking() {
        guard let game = activeGame, let id = visibleID, let index = game.world.lifeActor(id) else { return }
        if game.follow == index { game.releaseFollow() }
        else { game.focusLifeMember(id) }
        game.refresh()
        game.window?.makeFirstResponder(game)
    }

    @objc private func choosePage(_ sender: NSButton) {
        guard let game = activeGame, game.jump == nil, let next = Page(rawValue: sender.tag) else { return }
        page = next
        savedOffset = 0
        game.refresh()
        game.window?.makeFirstResponder(game)
    }

    @objc private func useLink(_ sender: NSButton) {
        guard let button = sender as? JumpButton, button.isDescendant(of: document), button.archiveID == archiveID,
              let id = visibleID, button.memberID == id, let link = button.link else { return }
        switch link {
        case .relative(let other): select(other)
        case .visit(let moment): _ = visit(moment)
        }
    }

    /// A memory links to its recorded tick and actor, never to a guessed date or place.
    /// Revalidate the row because the world can change while a mouse button is held.
    @discardableResult
    func visit(_ memory: LifeMemory) -> Bool {
        guard let game = activeGame, let id = visibleID, let m = game.world.lifeMember(id),
              m.life?.memories.contains(memory) == true, memory.tick >= 0,
              memory.tick <= game.world.tick, memory.tick <= game.journalHorizonTick,
              JournalCatalog.replayability(forTick: memory.tick, in: game.archive).isReplayable else { return false }
        let stamp = memoryStamps[memory.tick] ?? SeasonTimeline(game.archive.world, game.archive.commands)?.stamp(memory.tick)
        let label = m.name + "　" + (stamp ?? "\(memory.day)日目")
        let request = MomentReplayRequest(tick: memory.tick, label: label, origin: .moment(label: label),
                                          keepJournalOpen: false)
        // A quick second visit supersedes the previous cancellation toast.
        if game.status == "移動を中止しました" { game.until = 0 }
        if game.replay == nil { liveSelection = (id, page, scroll.contentView.bounds.minY) }
        awaiting = (id, memory, request)
        guard game.replayMoment(request) else {
            awaiting = nil
            if game.replay == nil { liveSelection = nil }
            return false
        }
        // The return state now owns any live message. Do not leak it into the past.
        if game.until > 0 { game.until = 0; game.refresh() }
        game.window?.makeFirstResponder(game)
        return true
    }

    @objc private func returnOrCancel() {
        guard let game = activeGame else { return }
        if game.pendingMoment != nil {
            awaiting = nil
            game.cancelMomentJump()
        } else { returnToLive(keepOpen: true) }
        game.window?.makeFirstResponder(game)
    }

    func returnToLive(keepOpen: Bool) {
        guard let game, game.replay != nil else { return }
        // Plain T playback has no saved viewer state. A historical actor index
        // must never be re-used for the different person now occupying it.
        var trackedID: Int?
        if game.momentReturn == nil && game.conversationReturn == nil {
            if let i = game.follow, game.world.people.indices.contains(i) {
                trackedID = game.world.people[i].identity
            }
            game.releaseFollow()
        }
        // Returning to a consultation re-opens its own panel.
        if !keepOpen || game.conversationReturn != nil { game.closeDetails(cancelLifeJump: false) }
        game.returnToPresent()
        if let id = trackedID {
            game.focusLifeMember(id)
            game.refresh()
        }
    }

    private func settle(_ game: Game) {
        if game.replay == nil { arrived = nil }
        if game.replay == nil, let live = liveSelection {
            selectedID = live.id
            page = live.page
            savedOffset = live.offset
            liveSelection = nil
        }
        guard let arrival = awaiting, game.pendingMoment == nil else { return }
        awaiting = nil
        guard let active = game.activeMoment, active.archiveID == archiveID,
              active.origin == arrival.request.origin, active.tick == arrival.request.tick,
              game.world.tick == active.tick else { return }
        selectedID = arrival.id
        arrived = (arrival.id, arrival.memory)
        page = .now
        savedOffset = 0
        if arrival.memory.note == nil || !showHandset(game,arrival.id) {
            game.focusLifeMember(arrival.id)
        }
    }

    // MARK: - Present the record at the displayed tick

    /// Walking past a crowd does not count as spending time with someone.
    /// A later encounter can leave the original feeling in place.
    static func feelingReason(_ life: ResidentLife, on day: Int) -> String {
        let end = min(day, life.finalDay ?? day)
        guard life.feeling == .alone, life.changedAt <= end, life.lastContact <= end else {
            return life.moodReason
        }
        let days = end - life.lastContact
        if life.lastContact >= life.changedAt {
            let when = life.lastContact == life.changedAt ? "その日" : "\(life.lastContact)日目"
            return "人恋しくなった\n\(when)に顔を合わせた後も寂しさが残る"
        }
        // The first day is also the initial value for lastContact. It
        // does not, by itself, prove that an encounter took place.
        if life.lastContact == (life.memories.first?.day ?? life.purposeSince) {
            return "人恋しくなった\n直近\(days)日間、対面での交流記録がない"
        }
        return "\(life.moodReason)\n最後の対面は\(life.lastContact)日目（\(days)日前）"
    }

    private func portrait(_ m: Resident, life: ResidentLife, in w: World) -> [Entry] {
        let strength = min(100, max(0, life.strength))
        let moodTitle = m.alive ? "気持ち" : "最後に記録した気持ち"
        var explanation = Self.feelingReason(life, on: w.day)
        if m.alive, let outlook = w.lifeOutlook(m.id), !outlook.isEmpty, outlook != life.goal.detail {
            explanation += "\n" + outlook
        }
        var feeling = Entry(caption: strength == 0 ? moodTitle : "\(moodTitle)　強さ \(strength) / 100",
                            heading: life.mood.label, body: explanation, symbol: Self.feelingSymbol(life.mood))
        if let cause = life.feeling {
            feeling.body = "\(life.changedAt)日目　" + explanation
            if let memory = life.memories.last(where: {
                $0.day == life.changedAt && $0.kind == cause && $0.tick <= w.tick &&
                (life.continuity == nil || $0.tick == life.feelingTick)
            }),
               memory.tick < w.tick, cause != .fulfilled {
                feeling.link = .visit(memory)
                if memory.other != nil || memory.lot != nil {
                    feeling.body = "\(memory.day)日目　\(memory.text(in: w))\n" + explanation
                }
            }
        }
        // A new adult direction has its own years. Keep the previous period
        // in memories, and never roll a departed person’s record forward.
        let fulfillment = life.memories.last { $0.kind == .fulfilled && $0.purpose == life.purpose && $0.tick <= w.tick }
        let progressText = m.alive ? life.purposeProgress
            : life.purposeProgress.replacingOccurrences(of: "今期", with: "最終期")
        let lastDay = life.finalDay ?? w.day
        let year = max(0, lastDay - life.purposeSince) / 365
        let start = life.purposeSince + year * 365
        let end = m.alive ? start + 364 : lastDay
        var purposeText = life.purpose.detail + "\n第\(year + 1)期　\(start)〜\(end)日目"
        if let sustained=life.sustainedPractice(lastDay) {
            purposeText+="\n"+(m.alive ? sustained:sustained.replacingOccurrences(of:"今期",with:"最終期"))
        }
        if let fulfillment { purposeText += "\n\(fulfillment.day)日目に人生の目標を達成" }
        var purpose = Entry(caption: "人生の目標　" + progressText,
                            heading: life.purpose.label, body: purposeText,
                            symbol: fulfillment != nil ? "checkmark.circle" : "flag",
                            fraction: CGFloat(life.purposeFraction))
        if let fulfillment, fulfillment.tick < w.tick { purpose.link = .visit(fulfillment) }

        let past = life.memories.last { $0.kind == .achieved && $0.tick <= w.tick }
        let done = life.progress >= life.target
        let goalTitle = (m.alive ? "今の目標" : "当時の目標") + (done ? "　達成" : "")
        let span = done && life.lastPractice > 0 ? "\(life.goalSince)〜\(life.lastPractice)日目" : "\(life.goalSince)日目から"
        let progress = "\(life.progress) / \(life.target)\(life.goal.unit)"
        let goal = Entry(caption: "\(goalTitle)　\(span)　　\(progress)",
                         heading: life.goal.label, body: "きっかけ　\(life.goalReason)\n取り組み　\(life.goal.detail)",
                         symbol: "scope", fraction: CGFloat(life.progress) / CGFloat(max(1, life.target)))
        let labels: [LifeGoal: String] = [.learn: "村で学ぶ", .fields: "畑仕事", .craft: "家づくり",
                                        .family: "家族と過ごす", .friends: "仲間と過ごす", .water: "水の世話"]
        let experience = LifeGoal.allCases.compactMap { kind -> String? in
            guard life.experience.indices.contains(kind.rawValue) else { return nil }
            let days = life.experience[kind.rawValue]
            guard days > 0 else { return nil }
            return "\(labels[kind] ?? kind.label) \(days)日"
        }
        var entries = [feeling]
        if let note=w.shelterNote(m) {
            var shelter=Entry(caption: "暮らし", heading: "家を直すあいだ", body: note, symbol: "house")
            if let loss=life.memories.last(where:{$0.kind == .lostHome && $0.lot == life.lostAddress}),
               loss.tick < w.tick { shelter.link = .visit(loss) }
            entries.append(shelter)
        }
        if let other = life.otherFeeling, other.tick <= w.tick {
            let event = life.memories.last { $0.kind == other.cause && $0.tick == other.tick && $0.day == other.day }
            let reason = event.map { $0.text(in: w) } ?? other.cause.reason
            let title = m.alive ? "もう一つの気持ち" : "同じ頃の気持ち"
            var second = Entry(caption: "\(title)　強さ \(other.strength) / 100",
                               heading: other.mood.label, body: "\(other.day)日目　" + reason,
                               symbol: Self.feelingSymbol(other.mood))
            if let event, event.tick < w.tick { second.link = .visit(event) }
            entries.append(second)
        }
        entries.append(purpose)
        if let choice = life.continuity?.direction, choice.tick <= w.tick {
            let what = labels[choice.experience] ?? choice.experience.label
            var change = Entry(caption: "\(choice.day)日目　成人して選んだ道",
                               heading: "きっかけは\(choice.days)日間の\(what)",
                               body: "以前の目標　\(choice.previous.label)\n取り組んだ年数　通算\(choice.years)年",
                               symbol: "point.topleft.down.to.point.bottomright.curvepath")
            if let event = life.memories.first(where: { $0.kind == .chosePurpose && $0.tick == choice.tick }),
               event.tick < w.tick { change.link = .visit(event) }
            entries.append(change)
        }
        entries.append(goal)
        if let echo=w.earlierExperience(m) {
            var old = Entry(caption: echo.cue + "にまつわる記憶",
                            heading: echo.record.text(in: w), body: "\(echo.record.day)日目",
                            symbol: "clock.arrow.circlepath")
            old.link = .visit(echo.record)
            entries.append(old)
        }
        if let arrived, arrived.id == m.id, arrived.memory.tick == w.tick,
           life.memories.contains(arrived.memory) {
            entries.insert(Entry(caption: arrived.memory.note == nil ? "この時の記憶" : "この時の便り",
                                 heading: arrived.memory.text(in: w), body: arrived.memory.phoneLine,
                                 symbol: Self.memorySymbol(arrived.memory.kind)), at: 0)
        }
        if life.achieved > 0 || !experience.isEmpty {
            let heading = done ? "" : (past.map { "\($0.day)日目　\($0.text(in: w))" } ?? "")
            entries.append(Entry(caption: "これまでの経験　目標達成 \(life.achieved)回",
                                 heading: heading, symbol: "chart.bar", activities: experience))
        }
        return entries
    }

    // Present only memories that belong to the selected person at this
    // instant. A correspondent may have read or written a reply that the
    // selected person has not seen yet. Never borrow that event here.
    private func letters(_ m:Resident,in w:World,game:Game)->[Entry] {
        guard w.horizons.smartphone else {
            return [Entry(caption:"便り",heading:"まだスマホのない時代です",
                          body:"Z の年表でスマホが届く時期を確認できます。")]
        }
        let records=(m.life?.memories ?? []).reversed().filter{$0.note != nil && $0.tick<=w.tick}
        if records.contains(where:{memoryStamps[$0.tick]==nil}) {
            let timeline=SeasonTimeline(game.archive.world,game.archive.commands)
            for event in records {
                memoryStamps[event.tick]=timeline?.stamp(event.tick) ?? "\(event.day)日目"
            }
        }
        var rows=[Entry]()
        for event in records {
            let selected=event.tick==w.tick
            let caption=memoryStamps[event.tick] ?? "\(event.day)日目"
            let exact=event.tick >= (game.archive.migration?.world.tick ?? 0)
            rows.append(Entry(caption:caption+(selected ? "　この時刻":""),
                              heading:event.text(in:w),body:event.phoneLine,
                              symbol:Self.memorySymbol(event.kind),link:!selected && exact ? .visit(event):nil))
        }
        if rows.isEmpty {
            rows.append(Entry(caption:"スマホの便り",heading:"この人の便りはまだありません",
                              body:"夜、別の家で暮らす家族や親しい人に、近況を知らせることがあります。"))
        }
        // Keep a short route into this part of the village even if the
        // selected person has no mail. The chooser contains names only.
        let recent=w.lifeRoster.compactMap { id->(Resident,Int)? in
            guard id != m.id,let person=w.lifeMember(id),
                  let last=person.life?.memories.last(where:{$0.note != nil && $0.tick<=w.tick}) else {return nil}
            return (person,last.tick)
        }.sorted{$0.1 != $1.1 ? $0.1>$1.1:$0.0.id<$1.0.id}
        for (person,_) in recent.prefix(4) {
            rows.append(Entry(caption:"最近、便りを交わした人",heading:person.name,link:.relative(person.id)))
        }
        return rows
    }

    private func showHandset(_ game:Game,_ id:Int)->Bool {
        let w=game.world
        guard game.canVisitRoom,game.replay != nil,let i=w.lifeActor(id),
              let lot=w.people[i].passage?.lot,let floor=HouseLayout(w,lot)?.floor(for:i),
              let room=RoomPlan(w,HouseVisit(lot:lot,floor:floor)),let seat=room.mats.first(where:{$0.index==i}),
              let point=room.observing(w,seat,close:false),point.object == .smartphone else {return false}
        // This brief room view belongs to N. Starting a normal excursion
        // would dismiss the panel and lose its saved selection and scroll.
        game.releaseFollow()
        game.excursion=Excursion(destination:.home(point.place),lens:point.lens,letterActor:id)
        game.excursion?.read(point,in:w)
        return true
    }

    private func memories(_ life: ResidentLife, in w: World, game: Game) -> [Entry] {
        let records = life.memories.reversed().filter { $0.tick >= 0 && $0.tick <= w.tick }
        if records.isEmpty {
            return [Entry(caption: "これまでの記憶", heading: "まだ記憶がありません",
                          body: "本人が経験した出来事が、ここに残ります。")]
        }
        // The interval can change many times during a day. Reuse exact
        // timestamps for this bounded set of memories until a new one appears.
        if records.contains(where: { memoryStamps[$0.tick] == nil }) {
            let timeline = SeasonTimeline(game.archive.world, game.archive.commands)
            memoryStamps.removeAll(keepingCapacity: true)
            for event in records {
                memoryStamps[event.tick] = timeline?.stamp(event.tick) ?? "\(event.day)日目"
            }
        }
        return records.map { event in
            let selected = game.replay != nil && event.tick == w.tick
            let exact = event.tick >= (game.archive.migration?.world.tick ?? 0)
            let achieved = event.kind == .achieved || event.kind == .fulfilled
            var caption = memoryStamps[event.tick] ?? "\(event.day)日目"
            if achieved { caption += event.kind == .fulfilled ? "　人生の目標を達成" : "　目標達成" }
            if selected { caption += "　再生中" }
            return Entry(caption: caption, heading: event.text(in: w),
                         body: exact ? "" : "この時点の村は再生できません。",
                         symbol: Self.memorySymbol(event.kind),
                         link: !selected && exact ? .visit(event) : nil)
        }
    }

    private func ties(_ m: Resident, in w: World) -> [Entry] {
        var people = [(Int, String)](), seen = Set<Int>()
        func include(_ id: Int, _ relation: String) {
            if id != m.id && seen.insert(id).inserted { people.append((id, relation)) }
        }
        if let spouse = m.partner { include(spouse, "配偶者") }
        for id in m.parents { include(id, "親") }
        for id in m.children { include(id, "子") }
        for union in m.unions { include(union.partner, "かつての配偶者") }
        let bonds = (m.life?.bonds ?? []).filter { $0.tick <= w.tick }
        for b in bonds.sorted(by: { $0.tick != $1.tick ? $0.tick > $1.tick : $0.other < $1.other }) {
            include(b.other, "交流相手")
        }
        let entries = people.compactMap { id, relation -> Entry? in
            guard let relative = w.lifeMember(id) else { return nil }
            var caption = relation
            if !relative.alive { caption += relative.died == nil ? "　転出" : "　故人" }
            var detail = ""
            if let bond = bonds.first(where: { $0.other == id }) {
                let sign = bond.trust > 0 ? "+" : ""
                caption += "　本人からの信頼 \(sign)\(bond.trust)"
                let remembered = m.life?.memories.last { $0.other == id && $0.tick <= w.tick }
                if let event = bond.exchange ?? remembered, event.tick <= w.tick {
                    detail = "\(event.day)日目　\(event.text(in: w))"
                } else {
                    detail = "前回の交流　\(bond.day)日目"
                }
                if let meetings = bond.shared, meetings.last <= w.day {
                    detail += "\n一緒に過ごした日　通算\(meetings.count)日（直近は\(meetings.last)日目）"
                }
            }
            return Entry(caption: caption, heading: "\(relative.name)　#\(id + 1)",
                         body: detail, symbol: "person", link: .relative(id))
        }
        if !entries.isEmpty { return entries }
        return [Entry(caption: "つながり", heading: "家族や交流の記録はありません",
                      body: "家系や、本人が関わった相手がここに並びます。")]
    }

    private func makeSheet(_ game: Game) -> Sheet {
        let past = game.replay != nil
        // During a seek the temporary Playback may still contain the present.
        // Suppress even the resident's name until the requested frame is ready.
        if game.jump != nil {
            return Sheet(title: "住民の人生", name: "移動中", subtitle: "", count: 0, selected: false,
                         available: false, tracking: false, past: past, loading: true, page: page,
                         entries: [Entry(caption: "過去の記録", heading: "その時の村を再生しています")])
        }
        let w = game.world
        let title = "住民の人生　\(past ? "過去 " : "")\(w.day)日目"
        let roster = w.lifeRoster
        let count = roster.count
        if selectedID == nil { selectedID = roster.first }
        guard let m = w.lifeMember(selectedID) else {
            let heading = count == 0 ? "この時点では住民がいません" : "この時点ではまだ記録がありません"
            let body = count == 0 ? "住民が村へ来ると、その人の記録を読めます。" : "名前の欄から、この時点の住民を選べます。"
            return Sheet(title: title, name: count == 0 ? "住民なし" : "住民を選ぶ", subtitle: "",
                         count: count, selected: false, available: false, tracking: false, past: past, loading: false,
                         page: page, entries: [Entry(caption: "暮らしの記録", heading: heading, body: body)])
        }
        let actor = w.lifeActor(m.id)
        let action = actor.map { w.people[$0].intent } ?? (m.died != nil ? "故人" : (m.departed != nil ? "転出" : "追跡できません"))
        let description = "#\(m.id + 1)　\(m.age(w.familyTime))歳　第\(m.generation)世代"
        var status = Status(action: action)
        if let i = actor, i == game.follow, !game.portraitMode {
            let person = w.people[i]
            status.needs = ["空腹 \(Int(person.hunger * 100))%", "渇き \(Int(person.thirst * 100))%"]
        }
        let rows: [Entry]
        if page == .ties {
            rows = ties(m, in: w)
        } else if let life = m.life, let start = w.lifeStart, w.tick >= start {
            if page == .letters {rows=letters(m,in:w,game:game)}
            else {rows = page == .now ? portrait(m, life: life, in: w) : memories(life, in: w, game: game)}
        } else {
            let why: String
            if w.season == nil {
                why = "クラシック世界には、気持ちや人生の目標の記録がありません。"
            } else if w.lifeStart == nil && !past {
                why = "村の時間が進んだところから、暮らしを記録します。"
            } else {
                why = "この時点までに記録された気持ちや目標はありません。"
            }
            rows = [Entry(caption: "暮らしの記録", heading: "記録なし", body: why + "\n家族は「つながり」で確認できます。")]
        }
        return Sheet(title: title, name: m.name, subtitle: description, count: count, selected: true,
                     available: actor != nil, tracking: actor != nil && actor == game.follow, past: past,
                     loading: false, page: page, entries: rows, status: status)
    }

    // MARK: - Native controls and a scrolling, self-sizing document

    private var muted: NSColor {
        // Dates, ages and counts still carry information when the window
        // is inactive. Leave the quieter secondary tint for the symbols.
        NSWorkspace.shared.accessibilityDisplayShouldIncreaseContrast ? .labelColor : .inspectorCaption
    }

    private func style(_ button: NSButton, _ text: String, _ action: Selector, _ tip: String,
                       icon: String? = nil, plain: Bool = false) {
        button.title = text
        button.bezelStyle = .flexiblePush
        button.borderShape = .capsule
        button.isBordered = !plain
        button.showsBorderOnlyWhileMouseInside = false
        button.contentTintColor = .labelColor
        button.imageHugsTitle = true
        button.imageScaling = .scaleProportionallyDown
        if let icon {
            button.image = NSImage(systemSymbolName: icon, accessibilityDescription: nil)
            button.imagePosition = text.isEmpty ? .imageOnly : .imageLeading
        }
        button.target = self
        button.action = action
        button.toolTip = tip
        button.setAccessibilityLabel(tip)
    }

    func prepare(_ game: Game) {
        self.game = game
        setAccessibilityLabel("住民の人生")
        title.textColor = .inspectorCaption
        subtitle.textColor = .inspectorCaption
        scrollHint.alignment = .center
        scrollHint.textColor = .inspectorCaption
        addSubview(scrollHint)
        for field in [title, subtitle] + statusLabels {
            field.lineBreakMode = .byTruncatingTail
            addSubview(field)
        }
        addSubview(face)
        for icon in statusIcons {
            icon.setAccessibilityElement(false)
            addSubview(icon)
        }
        style(previousButton, "", #selector(previous), "前の住民へ（⇧Tab）", icon: "chevron.left", plain: true)
        style(nextButton, "", #selector(nextPerson), "次の住民へ（Tab）", icon: "chevron.right", plain: true)
        style(personButton, "", #selector(showPeople), "住民を選ぶ", icon: "chevron.down", plain: true)
        personButton.imagePosition = .imageTrailing
        personButton.alignment = .left
        style(followButton, "追う", #selector(toggleTracking), "この住民を追う", icon: "viewfinder")
        style(returnButton, "現在へ", #selector(returnOrCancel), "現在の村に戻る", icon: "arrow.uturn.backward")
        for button in [previousButton, nextButton, personButton, followButton, returnButton] {
            addSubview(button)
        }
        pages.setAccessibilityLabel("表示する内容")
        addSubview(pages)
        for p in Page.allCases {
            let tab = tabs[p.rawValue]
            style(tab, p.title, #selector(choosePage(_:)), p.title, plain: true)
            tab.tag = p.rawValue
            pages.addSubview(tab)
        }
        scroll.drawsBackground = false
        scroll.borderType = .noBorder
        scroll.hasVerticalScroller = true
        scroll.hasHorizontalScroller = false
        scroll.autohidesScrollers = true
        scroll.documentView = document
        scroll.setAccessibilityLabel("人生の記録")
        addSubview(scroll)
    }

    private func image(_ view: NSImageView, _ symbol: String, _ size: CGFloat, _ color: NSColor) {
        view.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)
        view.symbolConfiguration = NSImage.SymbolConfiguration(pointSize: size, weight: .medium)
        view.contentTintColor = color
        view.imageScaling = .scaleProportionallyDown
    }

    private func label(_ text: String, font: NSFont, color: NSColor, in parent: NSView,
                       x: CGFloat, y: CGFloat, width: CGFloat) -> CGFloat {
        guard !text.isEmpty else { return y }
        let field = NSTextField(wrappingLabelWithString: text)
        field.textColor = color
        field.font = font
        field.maximumNumberOfLines = 0
        field.lineBreakMode = .byWordWrapping
        let available = max(1, width)
        let size = field.cell?.cellSize(forBounds: NSRect(x: 0, y: 0, width: available, height: 8_192))
        let h = ceil(size?.height ?? font.pointSize * 2) + 2
        field.frame = NSRect(x: x, y: y, width: available, height: h)
        parent.addSubview(field)
        return field.frame.maxY
    }

    private func row(_ entry: Entry, at index: Int, of count: Int, y: CGFloat, width: CGFloat,
                     scale k: CGFloat, compact: Bool) -> Row {
        let row = Row()
        let inset: CGFloat = (compact ? 7 : 11) * k
        let timeline = page == .memories || page == .letters
        let caption = NSFont.monospacedDigitSystemFont(ofSize: 13 * k, weight: .medium)
        let left: CGFloat
        if case .relative(let id) = entry.link, let game {
            let portrait = ResidentPortrait(frame: NSRect(x: 0, y: inset, width: 40 * k, height: 40 * k))
            portrait.show(game, id)
            row.addSubview(portrait)
            left = 49 * k
        } else {
            let icon = NSImageView(frame: NSRect(x: 0, y: inset, width: 22 * k, height: 19 * k))
            icon.setAccessibilityElement(false)
            image(icon, entry.symbol, 15 * k, timeline && index > 0 ? .secondaryLabelColor : .controlAccentColor)
            row.addSubview(icon)
            left = 29 * k
            if timeline { row.axis = (icon.frame.midX, icon.frame.midY, index == 0, index == count - 1) }
        }
        if index > 0 { row.separator = left }
        let span = max(1, width - left)
        let linkWidth = max(92, 84 * k)
        let textWidth = span - (entry.link != nil ? linkWidth + 2 * k : 0)
        var pos = label(entry.caption, font: caption, color: muted, in: row, x: left, y: inset, width: textWidth)
        if !entry.heading.isEmpty {
            pos = label(entry.heading, font: .systemFont(ofSize: (entry.link == nil || !timeline ? 16 : 14.5) * k,
                                                       weight: .semibold),
                        color: .labelColor, in: row, x: left, y: pos + 2 * k, width: textWidth)
        }
        if let link = entry.link {
            let jump = JumpButton()
            jump.archiveID = archiveID
            jump.memberID = selectedID
            jump.link = link
            let mark: String
            switch link {
            case .relative: mark = "chevron.right"
            case .visit: mark = "clock.arrow.circlepath"
            }
            style(jump, link.title, #selector(useLink(_:)), "\(entry.caption)　\(entry.heading)　\(link.title)",
                  icon: mark, plain: true)
            jump.font = .systemFont(ofSize: 13 * k, weight: .medium)
            jump.imagePosition = .imageTrailing
            jump.frame = NSRect(x: width - linkWidth, y: max(inset, (pos + inset - 32 * k) / 2),
                                width: linkWidth, height: 32 * k)
            row.addSubview(jump)
            pos = max(pos, jump.frame.maxY)
        }
        if let value = entry.fraction {
            let bar = NSProgressIndicator(frame: NSRect(x: left, y: pos + 2 * k, width: span, height: 10 * k))
            bar.style = .bar
            bar.controlSize = .small
            bar.isIndeterminate = false
            bar.minValue = 0
            bar.maxValue = 1
            bar.doubleValue = Double(min(1, max(0, value)))
            bar.setAccessibilityLabel(entry.caption)
            row.addSubview(bar)
            pos = bar.frame.maxY
        }
        if !entry.body.isEmpty {
            pos = label(entry.body, font: .systemFont(ofSize: 13.5 * k), color: .labelColor,
                        in: row, x: left, y: pos + 4 * k, width: span)
        }
        // Keep a task and its cumulative day count together at the minimum window size.
        let half = (span - 8 * k) / 2
        for i in stride(from: 0, to: entry.activities.count, by: 2) {
            let start = pos + 3 * k
            for j in i..<min(i + 2, entry.activities.count) {
                let x = left + CGFloat(j - i) * (half + 8 * k)
                let end = label(entry.activities[j], font: .monospacedDigitSystemFont(ofSize: 13 * k, weight: .medium),
                                color: .labelColor, in: row, x: x, y: start, width: half)
                pos = max(pos, end)
            }
        }
        row.frame = NSRect(x: 0, y: y, width: width, height: ceil(pos + inset))
        return row
    }

    private func renderEntries(_ data: Sheet, area: NSRect, scale k: CGFloat, resized: Bool) {
        let entries = data.entries
        // When new memories arrive while reading an older one, keep that row under the reader's eyes.
        var offset = savedOffset ?? scroll.contentView.bounds.minY
        var anchor: (link: Link, inset: CGFloat)?
        if savedOffset == nil, offset > 0, let previous = sheet?.entries {
            for (row, entry) in zip(document.subviews, previous) where row.frame.maxY > offset {
                if let link = entry.link { anchor = (link, offset - row.frame.minY) }
                break
            }
        }
        // A passing animal or a change of task can insert a single memory
        // between the goal and experience rows. Keep focus on the unchanged
        // buttons and avoid rebuilding the fixed part of a live biography.
        let stable = !resized && savedOffset == nil && page == .now && sheet?.page == page
            && data.selected && sheet?.subtitle == data.subtitle && sheet?.past == data.past
            && area.minY == scroll.frame.minY
        scroll.frame = area
        let width = max(1, scroll.contentSize.width - 9 * k)
        // At the minimum window height keep the type and the replay
        // buttons full size. Take the space from row margins instead.
        let compact = area.height < 340 * k
        var reusable: [(first: Bool, entry: Entry, view: NSView)] = []
        if stable, let old = sheet, document.frame.width == width {
            reusable = zip(old.entries, document.subviews).enumerated().map { index, pair in
                (index == 0, pair.0, pair.1)
            }
        }
        var rows: [NSView] = []
        var y: CGFloat = 0
        for (index, entry) in entries.enumerated() {
            if let anchor, anchor.link == entry.link { offset = y + anchor.inset }
            let view: NSView
            if let match = reusable.firstIndex(where: {
                $0.first == (index == 0) && $0.entry == entry
            }) {
                view = reusable.remove(at: match).view
                if view.frame.minY != y { view.setFrameOrigin(NSPoint(x: 0, y: y)) }
            } else {
                view = row(entry, at: index, of: entries.count, y: y, width: width, scale: k, compact: compact)
            }
            rows.append(view)
            y = view.frame.maxY
        }
        document.subviews = rows
        // Hug short records. For longer lists start with complete rows and
        // a visible scroll hint instead of clipping the next line in half.
        let natural = document.subviews.last?.frame.maxY ?? y
        let overflow = natural > area.height
        let limit = max(1, area.height - (overflow ? 25 * k : 0))
        let complete = document.subviews.last { $0.frame.maxY <= limit }?.frame.maxY
        let visible = overflow ? (complete ?? limit) : natural
        scroll.frame.size.height = visible
        scrollHint.isHidden = !overflow
        if overflow {
            let count = page == .now ? "" : "全\(entries.count)件　"
            scrollHint.stringValue = count + "上下にスクロール"
            scrollHint.font = .systemFont(ofSize: 12.5 * k, weight: .medium)
            scrollHint.frame = NSRect(x: area.minX, y: scroll.frame.maxY + 6 * k,
                                      width: area.width - 9 * k, height: 19 * k)
        }
        document.frame = NSRect(x: 0, y: 0, width: width, height: max(scroll.contentSize.height, natural))
        let clipped = max(0, min(offset, document.bounds.height - scroll.contentSize.height))
        scroll.contentView.scroll(to: NSPoint(x: 0, y: clipped))
        scroll.reflectScrolledClipView(scroll.contentView)
        savedOffset = nil
        rebuilds += 1
    }

    func update(_ game: Game, available: NSRect, scale: CGFloat) {
        guard game.showLife else { return }
        if archiveID != game.archive.id {
            dismiss(cancelJump: false)
            archiveID = game.archive.id
            page = .now
            savedOffset = 0
        }
        settle(game)
        let data = makeSheet(game)
        let width = min(available.width, max(374, min(426 * scale, available.width * 0.41)))
        let height = min(available.height, (data.page == .now ? 785 : 655) * scale)
        let k = min(scale, width / 356, max(0.7, height / 300))
        let availableSize = NSSize(width: width, height: height)
        let resized = lastSize != availableSize || lastScale != k
        // Keep the in-flight percentage out of Sheet. Reading the real
        // replay counter should only repaint this fixed-width title.
        let heading = game.jump.map { "\(data.title)　移動中　\($0.progressPercent)%" } ?? data.title
        if title.stringValue != heading {
            title.stringValue = heading
            title.toolTip = heading
        }
        if !resized && sheet == data && savedOffset == nil {
            let point = NSPoint(x: available.maxX - width, y: available.maxY - frame.height)
            if point != frame.origin { setFrameOrigin(point) }
            return
        }
        lastSize = availableSize
        lastScale = k
        let compact = height < 500 * k
        let inset = (compact ? 15 : 18) * k
        let span = width - 2 * inset
        let noResidents = !data.selected && data.count == 0
        let right = width - inset
        let titleY = max(12 * k, 13)
        title.textColor = data.selected ? muted : .labelColor
        title.font = .monospacedDigitSystemFont(ofSize: (data.selected ? 13 : 15) * k, weight: .medium)
        title.frame = NSRect(x: inset, y: titleY, width: max(1, width - inset - 45 - (data.past ? 95 * k : 0)),
                             height: 22 * k)
        returnButton.isHidden = !data.past
        let cancel = data.loading && game.pendingMoment != nil
        returnButton.title = cancel ? "中止" : "現在へ"
        returnButton.image = NSImage(systemSymbolName: cancel ? "stop.fill" : "arrow.uturn.backward",
                                     accessibilityDescription: nil)
        returnButton.setAccessibilityLabel(returnButton.title)
        returnButton.toolTip = returnButton.title
        returnButton.font = .systemFont(ofSize: 13 * k, weight: .medium)
        returnButton.frame = NSRect(x: width - 45 - 94 * k, y: max(8, 8 * k), width: 94 * k, height: 31 * k)

        let row = (compact ? 37 : 42) * k
        let size = (compact ? 47 : 52) * k
        face.frame = NSRect(x: inset, y: row, width: size, height: size)
        face.show(game, data.selected ? selectedID : nil, selected: data.tracking)
        let textX = face.frame.maxX + 9 * k
        let edge = max(34, 31 * k)
        let heightOfButton = 32 * k
        let actionY = max(42, row + (size - heightOfButton) / 2)
        let followWidth = (data.available ? 92 : 98) * k
        followButton.frame = NSRect(x: right - followWidth, y: actionY, width: followWidth, height: heightOfButton)
        nextButton.frame = NSRect(x: followButton.frame.minX - 5 * k - edge, y: actionY, width: edge, height: heightOfButton)
        previousButton.frame = NSRect(x: nextButton.frame.minX - edge, y: actionY, width: edge, height: heightOfButton)
        previousButton.isEnabled = data.count > 1 || (data.count == 1 && !data.available)
        nextButton.isEnabled = previousButton.isEnabled
        personButton.title = data.name
        personButton.setAccessibilityLabel(data.name + "　住民を選ぶ")
        personButton.toolTip = data.name + "　住民を選ぶ"
        personButton.isEnabled = data.count > 0 || data.selected
        let nameWidth = max(1, previousButton.frame.minX - textX)
        personButton.font = .systemFont(ofSize: 20 * k, weight: .semibold)
        let measured = personButton.intrinsicContentSize.width
        if measured > nameWidth {
            personButton.font = .systemFont(ofSize: max(15, 20 * (nameWidth - 4) / measured) * k, weight: .semibold)
        }
        personButton.frame = NSRect(x: textX, y: row - k, width: nameWidth, height: 29 * k)
        followButton.font = .systemFont(ofSize: 13 * k, weight: .medium)
        followButton.isEnabled = data.available
        followButton.title = data.tracking ? "追跡中" : (data.available ? "追う" : "記録のみ")
        followButton.image = data.available ? NSImage(systemSymbolName: data.tracking ? "scope" : "viewfinder",
                                                       accessibilityDescription: nil) : nil
        followButton.imagePosition = data.available ? .imageLeading : .noImage
        followButton.toolTip = data.tracking ? "追跡をやめる" : followButton.title
        followButton.setAccessibilityLabel(followButton.toolTip)
        followButton.state = data.tracking ? .on : .off
        followButton.bezelColor = data.tracking ? .controlAccentColor : nil
        followButton.tintProminence = data.tracking ? .secondary : .automatic

        subtitle.font = .monospacedDigitSystemFont(ofSize: 13 * k, weight: .regular)
        subtitle.textColor = muted
        subtitle.stringValue = data.subtitle
        subtitle.toolTip = data.subtitle
        if subtitle.intrinsicContentSize.width > nameWidth {
            subtitle.stringValue = data.subtitle.replacingOccurrences(of: "　", with: " ")
        }
        subtitle.frame = NSRect(x: textX, y: row + 28 * k, width: nameWidth,
                                height: 20 * k)
        let statusY = row + size + (compact ? 5 : 8) * k
        let status = data.status.map { [$0.action] + $0.needs } ?? []
        // Reserve both full readings even at 0%. Neither icon moves as a
        // percentage changes and the last digit stays clear of the cell inset.
        let statusFont = NSFont.monospacedDigitSystemFont(ofSize: 13 * k, weight: .regular)
        let reading = (["空腹 100%", "渇き 100%"] as [NSString]).map {
            ceil($0.size(withAttributes: [.font: statusFont]).width + 8 * k)
        }.max() ?? 0
        var end = right
        for i in statusLabels.indices.reversed() {
            let field = statusLabels[i], icon = statusIcons[i]
            field.isHidden = !status.indices.contains(i)
            icon.isHidden = field.isHidden
            if field.isHidden { continue }
            field.font = statusFont
            field.textColor = .labelColor
            field.stringValue = status[i]
            field.toolTip = status[i]
            let symbol = i == 0 ? (data.status?.symbol ?? "person") : (i == 1 ? "fork.knife" : "drop")
            image(icon, symbol, 13 * k, .secondaryLabelColor)
            let x = i == 0 ? inset : end - reading - 22 * k
            icon.frame = NSRect(x: x, y: statusY, width: 18 * k, height: 19 * k)
            field.frame = NSRect(x: x + 22 * k, y: statusY, width: max(1, end - x - 22 * k), height: 20 * k)
            end = x - (compact ? 13 : 21) * k
        }

        let tabsY = (data.status == nil ? row + size : statusY + 20 * k) + (compact ? 6 : 10) * k
        pages.frame = NSRect(x: inset, y: tabsY, width: span, height: 33 * k)
        let tabWidth = (span - 4 * k) / CGFloat(tabs.count)
        for (index, button) in tabs.enumerated() {
            let selected = index == page.rawValue
            button.frame = NSRect(x: 2 * k + tabWidth * CGFloat(index), y: 2 * k, width: tabWidth, height: 29 * k)
            button.isEnabled = !data.loading
            if selected { pages.selection = button.frame }
            let color: NSColor = selected ? .windowBackgroundColor : .labelColor
            let font = NSFont.systemFont(ofSize: 13 * k, weight: selected ? .semibold : .regular)
            button.state = selected ? .on : .off
            button.contentTintColor = color
            button.attributedTitle = NSAttributedString(string: Page.allCases[index].title,
                                                        attributes: [.foregroundColor: color, .font: font])
            button.setAccessibilityLabel(button.title + (selected ? "　選択中" : ""))
        }
        for control in [previousButton, personButton, nextButton, followButton] + tabs {
            control.isHidden = noResidents
        }
        pages.isHidden = noResidents
        subtitle.isHidden = noResidents
        scrollHint.textColor = muted
        let top = noResidents ? max(44, row) : pages.frame.maxY + (compact ? 4 : 7) * k
        if resized || savedOffset != nil || sheet?.entries != data.entries || scroll.frame.minY != top {
            let area = NSRect(x: inset, y: top, width: span + 9 * k, height: max(1, height - top - 11 * k))
            renderEntries(data, area: area, scale: k, resized: resized)
        }
        let used = min(height, (scrollHint.isHidden ? scroll.frame.maxY : scrollHint.frame.maxY) + 11 * k)
        let box = NSRect(x: available.maxX - width, y: available.maxY - used, width: width, height: used)
        if frame != box { frame = box }
        sheet = data
    }

    // Verify the real rendered rows through the offscreen study, without exposing mutable state.
    var renderedText: [String] {
        guard let sheet else { return [] }
        let status = sheet.status.map { [$0.action] + $0.needs } ?? []
        return [title.stringValue, sheet.name, sheet.subtitle] + status +
            sheet.entries.flatMap { [$0.caption, $0.heading, $0.body] + $0.activities }
    }
    var renderedMemoryTicks: [Int] {
        (sheet?.entries ?? []).compactMap {
            if case .visit(let event) = $0.link { return event.tick }
            return nil
        }
    }
    var rowButtons: [NSButton] {
        document.subviews.flatMap { $0.subviews.compactMap { $0 as? JumpButton } }
    }
}
