import Foundation
import simd

/// Owner of the live village. Touch, saving and playback all enter here on the
/// main thread. Rendering receives immutable copies, never the live session.
final class VillageSession {
    enum Gift: Int, CaseIterable {
        case meal = 1, water
        var title: String { self == .meal ? "食事" : "水" }
        var symbol: String { self == .meal ? "fork.knife" : "drop.fill" }
    }

    enum Stop: CaseIterable {
        case arrival, firstHome, tomorrow, month, year

        func interval(in world: World) -> Int {
            switch self {
            case .arrival: return 30 * Season.day
            case .firstHome: return 120 * Season.day
            case .tomorrow: return Season.day
            case .month: return 30 * Season.day
            case .year: return Season.year
            }
        }

        func reached(in world: World) -> Bool {
            switch self {
            case .arrival: return world.season?.camp != nil
            case .firstHome: return world.season?.settled != nil
            default: return false
            }
        }

        var title: String {
            switch self {
            case .arrival: return "人が来るまで"
            case .firstHome: return "家が建つまで"
            case .tomorrow: return "1日進める"
            case .month: return "30日進める"
            case .year: return "1年進める"
            }
        }
    }

    let slot: UUID
    let store: Store
    private(set) var live: Archive
    private(set) var past: World?
    private(set) var jump: ReplayJump?
    private(set) var rate = 1
    private(set) var paused = false
    private(set) var goal: (stop: Stop, elapsed: Int)?
    private(set) var through: Int?
    private var carry = 0.0
    private var checkpoint: Checkpoint?
    var world: World { past ?? live.world }
    var reviewing: Bool { past != nil || jump != nil }
    var canAct: Bool { !reviewing && through == nil }
    var daylight: Bool { !reviewing && !paused && rate >= 86_400 }
    var blend: Float { paused || reviewing || rate > 4 ? 1 : min(1, Float(carry)) }

    init(_ archive: Archive, slot: UUID, in shelf: VillageShelf) {
        self.slot = slot
        self.live = archive
        self.store = shelf.store(for: slot)
    }

    deinit { jump?.cancel() }

    // Reserve only the interval before this opening. Holding a sheet open
    // is a deliberate pause and cannot erase a still-unapplied absence.
    func enter(at date: Date) {
        let now = CivilOrigin.instant(date)
        guard let last = live.lastWall, now > last else { return }
        through = now
        carry = 0
    }

    func hold(at date: Date) {
        guard through == nil else { return }
        live.lastWall = max(live.lastWall ?? 0, CivilOrigin.instant(date))
    }

    @discardableResult
    func catchUp(maximum: Int = 12 * Season.pulse) -> Int {
        guard let end = through, let cursor = live.lastWall else { return 0 }
        let step = live.resume(at: end, limit: maximum)
        if cursor + step >= end { through = nil }
        return step
    }

    func play(_ speed: Int) {
        guard canAct, Season.rates.contains(speed) else { return }
        rate = speed
        paused = false
        goal = nil
        carry = 0
    }

    func pause() {
        guard canAct else { return }
        paused = true
        if goal != nil { rate = 1 }
        goal = nil
        carry = 0
    }

    func fastForward(_ stop: Stop) {
        guard canAct, !stop.reached(in: live.world), let time = live.world.season else { return }
        play(stop == .tomorrow ? 86_400 : 604_800)
        goal = (stop, time.elapsed + stop.interval(in: live.world))
    }

    // Bounded work per frame. All time steps go through the desktop log,
    // including a short last step when arriving at an exact date.
    @discardableResult
    func advance(seconds: Double, budget: Double = 0.005) -> String? {
        guard canAct, !paused, seconds.isFinite, seconds > 0 else { return nil }
        let span = Season.span(at: rate)
        let stepRate = Double(rate * 10) / Double(span)
        carry = min(carry + min(seconds, 1) * stepRate, max(1, stepRate))
        guard carry >= 1 else { return nil }
        let start = ProcessInfo.processInfo.systemUptime
        repeat {
            let distance = goal.map { $0.elapsed - (live.world.season?.elapsed ?? 0) } ?? span
            let duration = min(span, distance)
            if duration > 0 {
                if duration == 1 {
                    live.setInterval(1)
                    live.forward()
                } else {
                    live.advanceCalendar(duration, reset: false)
                }
            }
            carry -= 1
            if let goal, goal.stop.reached(in: live.world) || distance <= span {
                let result = goal.stop.reached(in: live.world)
                pause()
                switch goal.stop {
                case .arrival: return result ? "最初の住民が訪れました" : "30日経過。まだ人は来ていません"
                case .firstHome: return result ? "最初の家が建ちました" : "120日経過。家はまだ建っていません"
                default: return "\(world.day)日目に到着しました"
                }
            }
        } while carry >= 1 && ProcessInfo.processInfo.systemUptime - start < budget
        return nil
    }

    @discardableResult
    func give(_ gift: Gift, at point: P) -> P? {
        guard canAct, abs(point.x) < 31, abs(point.y) < 31 else { return nil }
        // A bowl can move to the nearest free place. The meal stays at
        // the exact tap, so reject submerged, bridged and occupied ground.
        if gift == .meal {
            guard !bridge(point), ground(point) > 0.44,
                  !world.lots.indices.contains(where: { world.builtDoor($0) && world.roofHeight($0, point) != nil }) else {
                return nil
            }
        }
        return live.inject(gift.rawValue, point)
    }

    @discardableResult
    func trigger(_ kind: DisasterKind, at point: P) -> Bool {
        guard canAct, live.triggerDisaster(kind, at: point) else { return false }
        play(1)
        return true
    }

    @discardableResult
    func sculpt(_ op: SculptOp) -> Bool {
        guard canAct else { return false }
        return live.sculptTerrain(op)
    }

    @discardableResult
    func review(tick: Int) -> Bool {
        guard canAct, tick >= 0, tick <= live.world.tick,
              JournalCatalog.replayability(forTick: tick, in: live) == .exact else { return false }
        jump = ReplayJump(live, tick)
        return true
    }

    func pollReview(wait: Bool = false) {
        guard let jump, let playback = jump.result(in: live.id, wait: wait) else { return }
        past = playback.world
        self.jump = nil
    }

    func returnToPresent(at date: Date) {
        guard reviewing else { return }
        jump?.cancel()
        jump = nil
        past = nil
        hold(at: date)
    }

    /// A completed write only updates the durable head. Ticks and gifts made
    /// while it ran remain live. A conflict always goes back to the player.
    @discardableResult
    func finishSave(wait: Bool = false) throws -> Bool {
        guard let job = checkpoint else { return true }
        do {
            if try !job.finish(&live, wait) { return false }
        } catch {
            checkpoint = nil
            throw error
        }
        checkpoint = nil
        return true
    }

    @discardableResult
    func autosave(at date: Date) throws -> Bool {
        guard canAct, try finishSave() else { return false }
        hold(at: date)
        checkpoint = Checkpoint(live, store)
        return true
    }

    // On backgrounding, only the present is saved, even in a memory.
    func flush(at date: Date) throws {
        try finishSave(wait: true)
        hold(at: date)
        try store.save(&live)
    }
}
