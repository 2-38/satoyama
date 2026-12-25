import SwiftUI
import simd

enum VillageSheet: String, Identifiable {
    case library, clock, observe, journal, life, water, help
    var id: String { rawValue }
}

@MainActor
final class MobileGame: ObservableObject {
    let shelf: VillageShelf
    private(set) var preview: Archive
    private(set) var session: VillageSession?
    private(set) var lens = TouchLens.bay(aspect: 0.6)
    private var outside: TouchLens?
    private var presentLens: TouchLens?
    private var presentOutside: TouchLens?
    private(set) var size = P(390, 844)
    private var lastTime: Double?
    private var lastSave = 0.0
    private var lastUpdate = 0.0
    private var dirty = true
    private var away = false
    private var savedError = false
    private var showing: UUID?
    private var bannerJob: Task<Void, Never>?
    let audio = VillageAudio()
    @Published var soundEnabled = UserDefaults.standard.object(forKey: "villageSound") as? Bool ?? true {
        didSet {
            UserDefaults.standard.set(soundEnabled, forKey: "villageSound")
            if !soundEnabled { audio.suspend() } else { audio.reset() }
        }
    }
    private var selection: UInt64
    private(set) var land: MobileLand = .hiroshima
    @Published var shelfList = VillageShelf.Listing()
    @Published var sharedVillages = VillageSync.Library()
    @Published var syncMessage: String?
    @Published private(set) var folderConnected = VillageSync.hasFolder
    @Published var sheet: VillageSheet? {
        didSet {
            lastTime = nil
            dirty = true
            if sheet != nil { cancelDisaster(); endSculpt() }
        }
    }
    @Published var gift: VillageSession.Gift?
    @Published var message: String?
    @Published var problem: String?
    @Published var graphicsError: String?
    @Published var busy = false
    @Published private(set) var importJob: VillageImport?
    @Published var afternoon = true
    @Published var controlsHidden = false {
        didSet { if controlsHidden { cancelDisaster(); endSculpt() } }
    }
    @Published var lifeID: Int?
    @Published var mark: P?
    private var markTime = 0.0
    @Published private(set) var disaster: DisasterKind?
    @Published private(set) var disasterTarget: P?
    private var disasterTargetHome: Int?
    @Published var sculptMode: SculptMode? {
        didSet { if oldValue != sculptMode { dirty = true } }
    }
    @Published var sculptRadius: Float = 1.8 {
        didSet { if oldValue != sculptRadius { dirty = true } }
    }
    @Published var sculptStrength: Float = 0.75 {
        didSet { if oldValue != sculptStrength { dirty = true } }
    }
    private var sculptPreviewPoint: P?
    private var lastSculptPoint: P?

    init(shelf: VillageShelf = .local, seed: UInt64 = .random(in: 1...999_999)) {
        selection = seed
        self.shelf = shelf
        preview = MobileLand.hiroshima.start(seed: selection, afternoon: true)
    }

    var world: World { session?.world ?? preview.world }
    var archive: Archive { session?.live ?? preview }
    var aspect: Float { size.x / max(size.y, 1) }
    var showingScene: Bool { showing == archive.id }
    var regionName: String { archive.region?.name ?? land.name }
    var canTouch: Bool { session != nil && sheet == nil && !busy && showingScene }
    var reviewing: Bool { session?.reviewing ?? false }
    var ready: Bool { session?.canAct == true && !busy }
    var canStageDisaster: Bool {
        ready && canTouch && !away && !controlsHidden && problem == nil && graphicsError == nil
    }
    var disasterMark: P? {
        guard let point = disasterTarget else { return nil }
        let height = disasterTargetHome.flatMap { world.roofHeight($0, point) } ?? world.impactFloor(point)
        return TouchProjection(lens.resolved(in: world), size: size)
            .screen(V(point.x, height + 0.25, point.y))
    }
    var reviewProgress: Int? { session?.jump?.progressPercent }
    var status: String? {
        if busy { return "村を開いています" }
        if !showingScene { return "地形を描いています" }
        if let progress = reviewProgress { return "記録を再生中　\(progress)%" }
        if let through = session?.through, let end = session?.live.lastWall {
            let seconds = max(0, (through - end) / 10)
            if seconds > 3600 { return "留守を反映中　残り\(seconds / 3600)時間" }
            return "留守を反映中"
        }
        return nil
    }

    func refreshShelf() async {
        let storage = shelf
        do { shelfList = try await Task.detached(priority: .userInitiated) { try storage.list() }.value }
        catch { problem = "保存先を読み取れませんでした。" }
    }

    func choose(_ place: MobileLand) {
        guard session == nil, !busy, place != land else { return }
        land = place
        preview = place.start(seed: selection, afternoon: true)
        lens = .bay(aspect: aspect)
        changed()
    }

    func start(seed: UInt64? = nil, now: Date = Date()) {
        guard session == nil, !busy else { return }
        do {
            var village: Archive
            if afternoon && seed == nil {
                // The selected bay is the village the player actually gets.
                village = preview
                village.lastWall = CivilOrigin.instant(now)
            } else {
                village = land.start(seed: seed ?? selection, afternoon: afternoon, now: now)
            }
            let (slot, stored) = try shelf.insert(village)
            mount(stored, slot: slot)
        } catch { report(error) }
    }

    func open(_ id: UUID, now: Date = Date()) async {
        guard session == nil, !busy else { return }
        let storage = shelf
        busy = true
        defer { busy = false }
        do {
            let village = try await Task.detached(priority: .userInitiated) { try storage.open(id) }.value
            mount(village, slot: id)
            session?.enter(at: now)
        } catch { report(error) }
    }

    func exportCopy(_ id: UUID) async -> Data? {
        guard session == nil, !busy else { return nil }
        busy = true
        defer { busy = false }
        let storage = shelf
        do {
            return try await Task.detached(priority: .userInitiated) {
                try VillageTransfer.data(for: storage.open(id))
            }.value
        } catch { report(error); return nil }
    }

    func takeCopy(from url: URL) async {
        guard session == nil, !busy else { return }
        busy = true
        let job = VillageImport()
        importJob = job
        defer { importJob = nil; busy = false }
        do {
            var copy = try await job.rebuild(url)
            guard !job.poll().1 && !away else { return }
            copy.lastWall = CivilOrigin.instant(Date())
            let (slot, saved) = try shelf.insert(copy)
            mount(saved, slot: slot)
            session?.pause()
            announce("写しを別の村として開きました")
        } catch is CancellationError {
            return
        } catch let error as VillageTransfer.Problem {
            problem = error.errorDescription
        } catch { report(error) }
    }

    func connectSyncFolder(_ url: URL) async {
        guard session == nil, !busy else { return }
        do {
            let bookmark = try VillageSync.remember(url)
            UserDefaults.standard.set(bookmark, forKey: VillageSync.preference)
            folderConnected = true
            await refreshSync()
        } catch { reportSync(error) }
    }

    func disconnectSyncFolder() {
        guard session == nil, !busy else { return }
        UserDefaults.standard.removeObject(forKey: VillageSync.preference)
        folderConnected = false
        sharedVillages = VillageSync.Library()
        syncMessage = nil
    }

    func refreshSync(using supplied: VillageSync? = nil) async {
        guard !busy, folderConnected || supplied != nil else { return }
        busy = true
        defer { busy = false }
        syncMessage = nil
        do {
            let sync = try supplied ?? VillageSync.configured()
            let entries = try await VillageSync.work { try sync.listing() }
            sharedVillages = entries
        } catch {
            sharedVillages = VillageSync.Library()
            reportSync(error)
        }
    }

    private func syncWork<T>(_ operation: @escaping @Sendable (VillageImport) throws -> T) async throws -> T {
        let job = VillageImport()
        importJob = job
        busy = true
        defer { busy = false; importJob = nil }
        return try await VillageSync.work { try operation(job) }
    }

    func handOff(slot: UUID? = nil, using supplied: VillageSync? = nil) async {
        guard !busy, !away, (slot != nil ? session == nil : ready) else { return }
        do {
            let sync = try supplied ?? VillageSync.configured()
            let local: Archive
            let playing = session
            if let playing {
                cancelDisaster()
                playing.pause()
                try playing.flush(at: Date())
                local = playing.live
            } else if let slot {
                local = try shelf.open(slot)
            } else { return }
            let entry = try await syncWork { job in
                try sync.publish(local, progress: job.update)
            }
            if let playing, session === playing, !away {
                unmount()
                sheet = .library
            }
            await refreshSync(using: sync)
            syncMessage = entry.label + "を同期フォルダに保存しました。もう一方に届くまで時間がかかることがあります。"
        } catch is CancellationError { return }
        catch { reportSync(error) }
    }

    func openShared(_ entry: VillageSync.Entry, asCopy: Bool = false,
                    using supplied: VillageSync? = nil) async {
        guard session == nil, !busy, !away else { return }
        do {
            let sync = try supplied ?? VillageSync.configured()
            let root = shelf.root
            let result = try await syncWork { job in
                let archive = try sync.receive(entry.revision, asCopy: asCopy, progress: job.update)
                try job.update(100)
                return try VillageSync.install(archive, in: root, asCopy: asCopy)
            }
            guard !away, let slot = UUID(uuidString: result.store.url.deletingPathExtension().lastPathComponent) else { return }
            mount(result.archive, slot: slot)
            session?.pause()
            announce(asCopy ? "写しを開きました" : result.keptLocal ? "この端末の続きから再開しました" : "同期した村を開きました")
        } catch is CancellationError { return }
        catch { reportSync(error) }
    }

    private func reportSync(_ error: Error) {
        problem = (error as? LocalizedError)?.errorDescription ?? "同期フォルダにアクセスできません。場所を選び直すか、少し待って更新してください。"
    }

    private func mount(_ village: Archive, slot: UUID) {
        session = VillageSession(village, slot: slot, in: shelf)
        if village.world.setting.terrain == 2 { land = .hakodate }
        else { land = .hiroshima }
        lens = .river(aspect: aspect)
        outside = nil
        presentLens = nil
        presentOutside = nil
        controlsHidden = false
        lifeID = nil
        gift = nil
        cancelDisaster()
        endSculpt()
        sheet = nil
        savedError = false
        lastSave = ProcessInfo.processInfo.systemUptime
        changed()
    }

    func leave() {
        guard !busy, let session else { return }
        do {
            try session.flush(at: Date())
            unmount()
        } catch { report(error) }
    }

    private func unmount() {
        self.session = nil
        selection = UInt64.random(in: 1...999_999)
        preview = land.start(seed: selection, afternoon: true)
        lens = .bay(aspect: aspect)
        mark = nil
        gift = nil
        cancelDisaster()
        endSculpt()
        sheet = nil
        bannerJob?.cancel()
        message = nil
        changed()
        Task { await refreshShelf() }
    }

    private func report(_ error: Error) {
        switch error {
        case StoreError.conflict:
            problem = "別の記録が保存されています。上書きしませんでした。"
        case StoreError.version:
            problem = "この記録は読み取れません。元のデータはそのままです。"
        default:
            problem = "記録にアクセスできませんでした。空き容量と端末のロックを確認してください。"
        }
    }

    func save(quiet: Bool = false, at date: Date = Date()) {
        guard let session else { return }
        do {
            try session.flush(at: date)
            lastSave = ProcessInfo.processInfo.systemUptime
            savedError = false
            if !quiet { announce("現在の村を保存しました") }
        } catch { report(error); savedError = true }
    }

    func active(_ phase: ScenePhase, at date: Date = Date()) {
        lastTime = nil
        if phase != .active {
            audio.suspend()
            cancelDisaster()
        }
        switch phase {
        case .active:
            if away { session?.enter(at: date) }
            away = false
            changed()
        case .background:
            importJob?.cancel()
            if !away { save(quiet: true, at: date) }
            away = true
        default: break
        }
    }

    func invalidateSurface() { dirty = true }

    func rendered(_ id: UUID?, error: String?) {
        if let error { audio.suspend(); graphicsError = error; return }
        guard let id else { dirty = true; return }
        guard id == archive.id else { return }
        showing = id
        lastTime = nil
        changed()
    }

    private func changed() {
        dirty = true
        objectWillChange.send()
    }

    func announce(_ text: String) {
        message = text
        bannerJob?.cancel()
        bannerJob = Task { [weak self] in
            try? await Task.sleep(for: .seconds(2.6))
            if !Task.isCancelled { self?.message = nil }
        }
        if UIAccessibility.isVoiceOverRunning {
            UIAccessibility.post(notification: .announcement, argument: text)
        }
    }

    private func tick(_ now: Double, elapsed: Double) {
        guard let session, showingScene, !busy, graphicsError == nil else { return }
        do {
            _ = try session.finishSave()
            if session.through != nil {
                session.catchUp()
                if session.through == nil {
                    session.hold(at: Date())
                    announce("留守のあいだの変化を反映しました")
                }
            } else if session.jump != nil {
                session.pollReview()
                if session.past != nil { changed() }
            } else if sheet == nil && problem == nil && !session.reviewing {
                let stop = session.goal?.stop
                if let text = session.advance(seconds: elapsed) {
                    if stop == .arrival || stop == .firstHome { homeView(camp: true) }
                    announce(text)
                }
                if !savedError && now - lastSave >= 30 {
                    if try session.autosave(at: Date()) { lastSave = now }
                }
            }
        } catch {
            savedError = true
            report(error)
        }
        if now - lastUpdate > 0.24, sheet == nil {
            lastUpdate = now
            objectWillChange.send()
        }
    }

    func frame(at now: Double, size current: P) -> VillageFrame? {
        guard current.x > 1, current.y > 1, !away, graphicsError == nil else { return nil }
        if current != size {
            size = current
            if session == nil { lens = .bay(aspect: aspect) }
            else if lens.room != nil, let subject = lens.subject {
                _ = lens.focus(on: subject, in: world, aspect: aspect)
            }
            dirty = true
        }
        let elapsed = max(0, now - (lastTime ?? now))
        lastTime = now
        if mark != nil && now - markTime > 1.3 { mark = nil }
        tick(now, elapsed: elapsed)
        let travelling = lens.sightCamera?.travelling == true && sheet == nil && problem == nil
        let audible = lens.sightCamera?.sight == .orbit ? travelling :
            (session.map { !$0.paused && $0.rate <= 4 && $0.canAct } ?? false)
        if !soundEnabled || !audible || !showingScene || sheet != nil || problem != nil { audio.suspend() }
        let moving = session.map { !$0.paused && !$0.reviewing && sheet == nil || $0.through != nil } ?? false
        guard moving || travelling || dirty || !showingScene else { return nil }
        dirty = false
        let world = self.world
        let record = archive
        let fraction = session?.blend ?? 1
        if !lens.follow(in: world, aspect: aspect, region: record.region, fraction: fraction,
                        elapsed: sheet == nil && problem == nil ? Float(elapsed) : 0,
                        reduced: UIAccessibility.isReduceMotionEnabled) {
            disengage()
        }
        let camera = lens.resolved(in: world)
        if soundEnabled && audible && showingScene && sheet == nil && problem == nil {
            audio.update(world: world, camera: camera, indoors: lens.room != nil, sight: lens.sightCamera,
                         fraction: fraction, now: now)
        }
        let preview: F
        let sculptPreviewMode: Int
        if let mode = sculptMode, let pt = sculptPreviewPoint {
            preview = F(V(pt.x, world.impactFloor(pt), pt.y), sculptRadius)
            sculptPreviewMode = mode.rawValue
        } else if let disaster, let target = disasterTarget {
            preview = F(pos(target), disaster.previewRadius)
            sculptPreviewMode = 0
        } else {
            preview = .zero
            sculptPreviewMode = sculptMode?.rawValue ?? 0
        }
        return VillageFrame(id: record.id, world: world, region: record.region, seed: record.origin,
                            camera: camera, framing: lens.framing, visit: lens.room, preview: preview,
                            sculptPreviewMode: sculptPreviewMode,
                            airborne: lens.sightCamera?.sight.airborne ?? false, voyage: lens.sightCamera?.voyage,
                            daylight: session?.daylight ?? true, fraction: fraction, timestamp: now)
    }

    func accept(_ angle: Camera, for request: AnimalFraming) {
        guard lens.framing == request else { return }
        lens.accept(angle, for: request)
        dirty = true
    }

    func drag(_ delta: P, move: Bool) {
        guard canTouch else { return }
        if move {
            // A pinch also moves the midpoint of the two touches. Do not
            // lose the subject because the two fingers drifted together.
            guard lens.subject == nil else { return }
            outside = nil
            lens.pan(delta, height: size.y)
        } else { lens.orbit(delta) }
        dirty = true
        if disasterTarget != nil { objectWillChange.send() }
    }

    func zoom(_ scale: Float) {
        guard canTouch else { return }
        lens.magnify(scale)
        dirty = true
        if disasterTarget != nil { objectWillChange.send() }
    }

    func tap(_ point: P) {
        guard canTouch else { return }
        if controlsHidden { controlsHidden = false; return }
        guard lens.room == nil, lens.sightCamera == nil, reviewProgress == nil else { return }
        let projection = TouchProjection(lens.resolved(in: world), size: size)
        if disaster != nil {
            aimDisaster(at: point, using: projection)
            return
        }
        if let gift {
            guard let hit = projection.terrain(point, in: world, buildings: true), hit.home == nil,
                  let place = session?.give(gift, at: hit.ground) else {
                announce("家や川から離れた、開けた地面を選んでください")
                return
            }
            self.gift = nil
            mark = projection.screen(world.footing(place))
            markTime = lastTime ?? ProcessInfo.processInfo.systemUptime
            announce(gift == .water ? "水の器を置きました" : "食事を置きました")
            changed()
            return
        }
        if let subject = projection.subject(point, in: world) {
            focus(subject)
        } else if let hit = projection.terrain(point, in: world, buildings: true), let lot = hit.home,
                  let layout = HouseLayout(world, lot) {
            focus(.home(HouseVisit(lot: lot, floor: layout.bestFloor(world))))
        } else if lens.subject != nil {
            disengage()
        } else if let hit = projection.terrain(point, in: world, buildings: false) {
            lens.camera.center = world.footing(hit.ground) + up * 0.6
            changed()
        }
    }

    func prepare(_ item: VillageSession.Gift) {
        guard ready else { return }
        cancelDisaster()
        endSculpt()
        if lens.subject != nil { disengage() }
        if lens.camera.radius > 90 { homeView() }
        gift = item
        sheet = nil
        message = nil
        changed()
    }

    func prepareDisaster(_ kind: DisasterKind) {
        guard canStageDisaster, kind != .tsunami || world.setting.coastline else { return }
        if lens.subject != nil { disengage() }
        if lens.camera.radius > 90 { homeView() }
        gift = nil
        mark = nil
        message = nil
        cancelDisaster()
        endSculpt()
        disaster = kind
    }

    func aimDisasterAtCenter() {
        aimDisaster(at: size * 0.5, using: TouchProjection(lens.resolved(in: world), size: size))
    }

    private func aimDisaster(at point: P, using projection: TouchProjection) {
        guard canStageDisaster, let disaster else { return }
        guard let hit = projection.terrain(point, in: world, buildings: true),
              world.canTriggerDisaster(disaster, at: hit.ground) else {
            disasterTarget = nil
            disasterTargetHome = nil
            announce("村の地面か水辺を選んでください")
            dirty = true
            return
        }
        disasterTargetHome = hit.home
        disasterTarget = hit.ground
        message = nil
        dirty = true
        if UIAccessibility.isVoiceOverRunning {
            UIAccessibility.post(notification: .announcement, argument: "場所を選びました")
        }
    }

    func confirmDisaster() {
        guard canStageDisaster, let disaster, let disasterTarget else { return }
        guard session?.trigger(disaster, at: disasterTarget) == true else {
            self.disasterTarget = nil
            disasterTargetHome = nil
            announce("発生できませんでした。場所を選び直してください")
            dirty = true
            return
        }
        cancelDisaster()
        announce(disaster.title + "の演出を開始しました")
        changed()
    }

    func cancelDisaster() {
        if disaster != nil { disaster = nil }
        if disasterTarget != nil {
            disasterTarget = nil
            dirty = true
        }
        disasterTargetHome = nil
    }

    var canSculpt: Bool {
        canStageDisaster && !world.setting.volcano && lens.room == nil && lens.sightCamera == nil
    }

    func beginSculpt(_ mode: SculptMode = .dig) {
        guard canSculpt else { return }
        if lens.subject != nil { disengage() }
        if lens.camera.radius > 75 { homeView() }
        gift = nil
        mark = nil
        cancelDisaster()
        sculptMode = mode
        lastSculptPoint = nil
        sculptPreviewPoint = nil
        announce(mode.title + "・1本指ドラッグで編集、2本指で視点移動")
        changed()
    }

    func endSculpt() {
        if sculptMode != nil {
            sculptMode = nil
            lastSculptPoint = nil
            sculptPreviewPoint = nil
            dirty = true
        }
    }

    func sculptStroke(at screenPoint: P, began: Bool, ended: Bool) {
        guard canTouch, let mode = sculptMode else { return }
        if ended {
            lastSculptPoint = nil
            dirty = true
            return
        }
        let projection = TouchProjection(lens.resolved(in: world), size: size)
        guard let hit = projection.terrain(screenPoint, in: world, buildings: false) else { return }
        let p = hit.ground
        sculptPreviewPoint = p
        dirty = true
        let start = began ? p : (lastSculptPoint ?? p)
        if began || lastSculptPoint == nil || distance(start, p) >= 0.16 {
            let segments = SculptOp.segments(mode: mode, from: start, to: p, radius: sculptRadius, strength: sculptStrength)
            var reached: P?
            var hitLimit = false
            for seg in segments {
                guard session?.sculpt(seg) == true else {
                    if session?.live.canRecordActions(1) == false { hitLimit = true }
                    break
                }
                reached = seg.to
            }
            if hitLimit {
                announce("一時停止中の操作上限に達しました。再生して少し進めると続けられます")
            }
            if let reached {
                lastSculptPoint = reached
                sculptPreviewPoint = reached
            }
        }
    }

    func focus(_ subject: TouchLens.Subject) {
        var target = lens
        guard target.focus(on: subject, in: world, aspect: aspect) else {
            announce("今はここを観察できません")
            return
        }
        if lens.subject == nil { outside = lens }
        lens = target
        if case .resident(let id) = subject { lifeID = id }
        gift = nil
        cancelDisaster()
        endSculpt()
        sheet = nil
        changed()
    }

    func selectSight(_ index: Int) {
        lens.sightCamera?.select(index, in: world)
        changed()
    }

    func toggleJourney() {
        guard lens.sightCamera?.sight == .orbit else { return }
        lens.sightCamera?.travel()
        lastTime = nil
        changed()
    }

    func nextStage() {
        lens.sightCamera?.skip()
        changed()
    }

    func disengage() {
        lens = outside ?? .river(aspect: aspect)
        outside = nil
        changed()
    }

    func homeView(camp: Bool = false, bay: Bool = false) {
        outside = nil
        if camp { lens = .camp(in: world, aspect: aspect) }
        else { lens = bay ? .bay(aspect: aspect) : .river(aspect: aspect) }
        gift = nil
        cancelDisaster()
        endSculpt()
        sheet = nil
        changed()
    }

    func show(_ panel: VillageSheet) {
        guard !busy else { return }
        gift = nil
        sheet = panel
    }

    func togglePause() {
        guard ready, let session else { return }
        if session.paused { session.play(session.rate) }
        else { session.pause() }
        changed()
    }

    func play(_ rate: Int) {
        session?.play(rate)
        sheet = nil
        changed()
    }

    func advance(to stop: VillageSession.Stop) {
        guard ready else { return }
        gift = nil
        cancelDisaster()
        session?.fastForward(stop)
        sheet = nil
        changed()
    }

    func review(_ tick: Int) {
        guard session?.review(tick: tick) == true else { return }
        presentLens = lens
        presentOutside = outside
        lens = .river(aspect: aspect)
        outside = nil
        gift = nil
        cancelDisaster()
        endSculpt()
        sheet = nil
        changed()
    }

    func present() {
        guard reviewing else { return }
        session?.returnToPresent(at: Date())
        lens = presentLens ?? .river(aspect: aspect)
        outside = presentOutside
        presentLens = nil
        presentOutside = nil
        sheet = nil
        changed()
    }
}
