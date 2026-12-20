import AppKit
import QuartzCore

/// Snapshot of live viewer state captured before entering read-only moment replay.
/// Restored verbatim on "現在へ" or `T` so returning never loses camera, tracking,
/// selection, playback speed, pause state, or remaining sub-tick / status time.
struct MomentReturnState {
    let archiveID: UUID
    let camera: Camera
    let speed: Int
    let paused: Bool
    let carry: Double
    let previous: World
    let follow: Int?
    let portraitMode: Bool
    let wildlifeID: Int?
    let inspectedLot: Int?
    let watchFerry: Bool
    let watchBird: Bool
    let observedSparrow: Int?
    let birdSlot: Int
    let watchTalk: Bool
    let underground: Subsurface
    let closeLook: (kind: CloseLook, site: Int, base: Camera)?
    let status: String
    let statusRemaining: Double

    init(_ game: Game, now: Double = CACurrentMediaTime()) {
        archiveID = game.archive.id
        camera = game.cameraTransition?.to ?? game.renderer.camera
        speed = game.speed
        paused = game.frozen
        carry = game.carry
        previous = game.previous
        follow = game.follow
        portraitMode = game.portraitMode
        wildlifeID = game.wildlifeID
        inspectedLot = game.inspectedLot
        watchFerry = game.watchFerry
        watchBird = game.watchBird
        observedSparrow = game.observedSparrow
        birdSlot = game.birdSlot
        watchTalk = game.watchTalk
        underground = game.renderer.underground
        closeLook = game.closeLook
        status = game.status
        statusRemaining = max(0, game.until - now)
    }

    func apply(to game: Game, now: Double = CACurrentMediaTime(), announceReturn: Bool) {
        guard game.archive.id == archiveID else { return }
        game.cameraTransition = nil
        game.renderer.camera = camera
        game.speed = speed
        game.frozen = paused
        game.carry = carry
        game.previous = previous
        game.follow = follow
        game.portraitMode = portraitMode
        if portraitMode && follow != nil {
            game.renderer.portraitLens.begin()
        }
        game.wildlifeID = wildlifeID
        game.inspectedLot = inspectedLot
        game.watchFerry = watchFerry
        game.watchBird = watchBird
        game.observedSparrow = observedSparrow
        game.birdSlot = birdSlot
        game.watchTalk = watchTalk
        game.renderer.underground = underground
        game.closeLook = closeLook
        game.renderer.resetWeatherBlend()
        if statusRemaining > 0.05 && !status.isEmpty {
            game.status = status
            game.until = now + statusRemaining
        } else if announceReturn {
            game.say("現在に戻りました")
        } else {
            game.until = 0
        }
    }
}

/// In-flight asynchronous `ReplayJump` tracked by token and world ID.
final class PendingMomentJump {
    let id = UUID()
    let job: ReplayJump
    let request: MomentReplayRequest
    let archiveID: UUID
    let horizonTick: Int

    init(job: ReplayJump, request: MomentReplayRequest, archiveID: UUID, horizonTick: Int) {
        self.job = job
        self.request = request
        self.archiveID = archiveID
        self.horizonTick = horizonTick
    }
}

extension Game {
    /// Upper tick bound visible to the journal list.
    /// - Live: `archive.world.tick`.
    /// - Entered via `J` / `replayMoment`: retains the horizon from which the user started browsing,
    ///   so hopping across historical milestones stays possible without ever leaking beyond that horizon.
    /// - Entered via `T` timeline scrubbing: bounded by the current replay tick so future events never leak.
    var journalHorizonTick: Int {
        guard replay != nil else { return archive.world.tick }
        if let active = activeMoment, active.archiveID == archive.id {
            return min(archive.world.tick, active.horizonTick)
        }
        if let pending = pendingMoment, pending.archiveID == archive.id {
            return min(archive.world.tick, pending.horizonTick)
        }
        let currentTick = jump?.target ?? replay?.world.tick ?? archive.world.tick
        return max(0, min(archive.world.tick, currentTick))
    }

    /// Build the current filtered journal catalog for the active archive and horizon.
    func currentJournalCatalog() -> JournalCatalog {
        JournalCatalog.build(
            archive: archive,
            horizonTick: journalHorizonTick,
            filter: journalFilter,
            headline: journalHeadline
        )
    }

    /// Shared read-only replay entry point used by `J` (Journal) and reusable by
    /// future features such as `Y` butterfly lineage divergence inspection.
    @discardableResult
    func replayMoment(_ request: MomentReplayRequest) -> Bool {
        finishExcursion()
        if targetEra != nil {stopCalendar(arrived:false)}
        guard creation == nil else { return false }

        let replayability = JournalCatalog.replayability(forTick: request.tick, in: archive)
        guard replayability.isReplayable else {
            if let explanation = replayability.explanation {
                say(explanation, 5)
            }
            refresh()
            return false
        }

        let horizon = journalHorizonTick
        guard request.tick <= horizon else {
            say("現在の時点より先のため再生できません", 4)
            refresh()
            return false
        }

        if let num = request.origin.journalEventNumber {
            journalSelectedEvent = num
        }

        // Fast path: already settled on the exact requested tick in this world.
        if let active = activeMoment,
           active.archiveID == archive.id,
           pendingMoment == nil,
           jump == nil,
           replay?.world.tick == request.tick {
            frozen = true
            speed = 0
            carry = 0
            previous = world
            detachTrackingForMomentReplay()
            applyMomentCamera(request.camera)
            activeMoment = MomentReplaySession(
                archiveID: archive.id,
                tick: request.tick,
                label: request.label,
                origin: request.origin,
                horizonTick: horizon
            )
            finishLineageMomentArrival(for: request)
            if !request.keepJournalOpen { journal = false }
            refresh()
            resize()
            return true
        }

        // Capture live state exactly once when entering moment replay from live.
        viewpointTour.stop(keepResume: false)
        if replay == nil {
            stopTalk()
            if momentReturn == nil {
                momentReturn = MomentReturnState(self)
            }
            conversationReturn = nil
            tool = 0
            renderer.preview = .zero
            updateToolCursor()
            // Freeze live immediately using a read-only placeholder while async ReplayJump runs.
            replay = Playback(world: archive.world, index: archive.commands.count)
            previous = archive.world
        } else {
            jump?.cancel()
            jump = nil
        }

        renderer.compareLineage = nil
        detachTrackingForMomentReplay()
        frozen = true
        speed = 0
        carry = 0

        let job = ReplayJump(archive, request.tick)
        let pending = PendingMomentJump(job: job, request: request, archiveID: archive.id, horizonTick: horizon)
        pendingMoment = pending
        jump = job
        refresh()
        resize()
        return true
    }

    /// Poll or wait for an in-flight moment `ReplayJump` and apply it only if still current.
    @discardableResult
    func pollMomentReplay(wait: Bool = false) -> Bool {
        guard let pending = pendingMoment else { return false }
        guard pending.archiveID == archive.id, jump === pending.job else {
            pending.job.cancel()
            pendingMoment = nil
            return false
        }
        guard let completed = pending.job.result(in: archive.id, wait: wait) else {
            return false
        }
        guard completed.world.tick == pending.request.tick else {
            pendingMoment = nil
            pendingLineagePostAction = nil
            jump = nil
            say("指定した時点を正確に再現できませんでした", 4)
            refresh()
            return false
        }

        pendingMoment = nil
        replay = completed
        previous = completed.world
        frozen = true
        speed = 0
        carry = 0
        renderer.resetWeatherBlend()
        detachTrackingForMomentReplay()
        applyMomentCamera(pending.request.camera)
        activeMoment = MomentReplaySession(
            archiveID: archive.id,
            tick: completed.world.tick,
            label: pending.request.label,
            origin: pending.request.origin,
            horizonTick: pending.horizonTick
        )
        finishLineageMomentArrival(for: pending.request)
        if !pending.request.keepJournalOpen {
            journal = false
        }
        refresh()
        resize()
        return true
    }

    /// Cancel an in-flight async jump without corrupting live or settled past state.
    func cancelMomentJump() {
        guard let pending = pendingMoment else { return }
        pending.job.cancel()
        pendingMoment = nil
        pendingLineagePostAction = nil
        jump?.cancel()
        jump = nil
        if activeMoment == nil && momentReturn != nil {
            returnToPresent(keepJournalOpen: journal, keepGuideOpen: guide, announce: false)
            say("移動を中止しました")
        } else {
            say("移動を中止しました")
            refresh()
        }
    }

    /// Advance wall cursor when exiting read-only past replay so past-browsing duration
    /// is not replayed as absence catch-up, while preserving any unfinished real absence
    /// (`returnThrough != nil` while `cursor < returnThrough`).
    func excludeReplayBrowseTimeFromWallClock(at now: Date = Date()) {
        guard !testing, !readonly, let cursor = archive.lastWall else { return }
        if let opened = returnThrough, cursor < opened { return }
        archive.lastWall = max(cursor, Int(now.timeIntervalSince1970 * 10))
    }

    /// Unified return-to-present path restoring exact live camera, tracking, selection,
    /// speed, pause state, and sub-tick / status remaining time.
    func returnToPresent(keepJournalOpen: Bool = false, keepGuideOpen: Bool = false, announce: Bool = true, at now: Date = Date()) {
        finishExcursion()
        guard replay != nil || pendingMoment != nil || activeMoment != nil || momentReturn != nil else { return }
        stopTalk()
        viewpointTour.stop(keepResume: false)
        pendingMoment?.job.cancel()
        pendingMoment = nil
        pendingLineagePostAction = nil
        renderer.compareLineage = nil
        activeMoment = nil
        replay = nil
        showWaterBudget = false
        if !keepGuideOpen {
            guide = false
        }
        census = false
        genealogy = nil
        if !keepJournalOpen {
            journal = false
        }
        if let saved = momentReturn {
            momentReturn = nil
            showTalk = false
            watchTalk = false
            saved.apply(to: self, announceReturn: announce)
        } else if let context = conversationReturn {
            conversationReturn = nil
            speed = 0
            frozen = false
            carry = 0
            previous = world
            renderer.resetWeatherBlend()
            context.apply(self)
            if announce { say("現在に戻りました") }
        } else {
            speed = 0
            frozen = false
            carry = 0
            previous = world
            renderer.resetWeatherBlend()
            if announce { say("現在に戻りました") }
        }
        // In interactive non-test play without pending absence catch-up, advance wall cursor
        // so returning from a paused past inspection does not fast-forward the live village.
        excludeReplayBrowseTimeFromWallClock(at: now)
        resize()
        refresh()
    }

    /// Jump to a journal entry using either the current camera or the chosen registered viewpoint.
    /// Never infers a location or resident from the event title.
    @discardableResult
    func jumpToJournalEntry(_ entry: JournalEntry) -> Bool {
        let cameraMode: MomentReplayCamera
        if let id = journalCameraBookmarkID,
           viewpoints.bookmarks.contains(where: { $0.id == id }) {
            cameraMode = .bookmark(id: id)
        } else {
            journalCameraBookmarkID = nil
            cameraMode = .keepCurrent
        }
        let request = MomentReplayRequest(
            tick: entry.tick,
            label: "\(entry.stampLabel)　\(entry.title)",
            origin: .journal(eventNumber: entry.number),
            camera: cameraMode,
            keepJournalOpen: true
        )
        return replayMoment(request)
    }

    /// Apply a camera framing mode during moment replay without altering `momentReturn`.
    func applyMomentCamera(_ mode: MomentReplayCamera) {
        switch mode {
        case .keepCurrent:
            break
        case .bookmark(let id):
            if let index = viewpoints.bookmarks.firstIndex(where: { $0.id == id }),
               let hit = viewpoints.recall(at: index, in: world) {
                transitionCamera(to: Camera(hit.pose))
            } else {
                journalCameraBookmarkID = nil
            }
        case .custom(let pose):
            if let clean = pose.sanitized(for: world) {
                transitionCamera(to: Camera(clean))
            }
        }
    }

    /// Detach live scene tracking while keeping the viewer's current camera angle intact.
    private func detachTrackingForMomentReplay() {
        cameraTransition = nil
        if follow != nil, let view = renderer.portraitView {
            renderer.camera = view
        }
        follow = nil
        followSpringRadius = nil
        portraitMode = false
        renderer.clearPortrait()
        wildlifeID = nil
        inspectedLot = nil
        watchFerry = false
        watchBird = false
        observedSparrow = nil
        watchTalk = false
        closeLook = nil
        renderer.underground.mode = 0
    }

    /// Clear all journal / moment-replay transient state when switching worlds.
    func resetJournalSessionForWorldChange() {
        pendingMoment?.job.cancel()
        pendingMoment = nil
        activeMoment = nil
        momentReturn = nil
        journalHeadline = nil
        journalFilter.reset()
        journalSelectedEvent = nil
        journalCameraBookmarkID = nil
        journalPanel.resetForWorldChange()
        resetLineageSessionForWorldChange()
    }
}
