import AppKit

extension Game {
    var hasActiveTextInput: Bool {
        func isTextResponder(_ responder: NSResponder?) -> Bool {
            if responder is NSText { return true }
            if let client = responder as? NSTextInputClient, client.hasMarkedText() { return true }
            return false
        }
        return isTextResponder(NSApp.keyWindow?.firstResponder) || isTextResponder(window?.firstResponder)
    }

    var isMainGameWindowBlocked: Bool {
        if let key = NSApp.keyWindow, key !== window { return true }
        if preferences.window.isKeyWindow { return true }
        if preferences.preview?.window.isKeyWindow == true { return true }
        if activeMovie?.window.isKeyWindow == true { return true }
        return false
    }

    /// Strict guard for viewpoint undo/redo (⌘Z / ⇧⌘Z):
    /// blocks during text/IME editing, other windows, PiP, globe, past replay, or readonly.
    var canPerformViewpointUndoRedo: Bool {
        !hasActiveTextInput &&
        !isMainGameWindowBlocked &&
        creation == nil &&
        watchPanel == nil &&
        replay == nil &&
        !readonly
    }

    /// Guard for main-app viewpoint touring (surface live world only).
    var canUseViewpointTour: Bool {
        !hasActiveTextInput &&
        !isMainGameWindowBlocked &&
        creation == nil &&
        watchPanel == nil &&
        replay == nil &&
        renderer.underground.mode == 0
    }

    /// Guard for explicitly sharing this world's tour viewpoints with the screensaver.
    var canConfigureSaverTourSharing: Bool {
        !hasActiveTextInput &&
        !isMainGameWindowBlocked &&
        creation == nil &&
        watchPanel == nil &&
        replay == nil &&
        !readonly &&
        !viewpoints.tourIDs.isEmpty
    }

    /// Sync only local numeric viewpoints for the current world into SceneryFeed.
    /// Never publishes while readonly, in replay, or in globe creation; never leaks across worlds.
    func syncSceneryViewpoints(flush: Bool = false) {
        if readonly || replay != nil || creation != nil || !viewpoints.shareTourWithSaver || viewpoints.tourIDs.isEmpty {
            sceneryFeed.clearViewpoints()
        } else {
            let poses = viewpoints.tourPoses(in: archive.world)
            sceneryFeed.setViewpoints(poses, for: archive.id)
        }
        if flush && !readonly && replay == nil && creation == nil && (!testing || sceneryFeed.isolated) {
            sceneryFeed.publish(archive, flush: true)
        }
    }

    /// Persist a candidate viewpoint snapshot BEFORE mutating live memory.
    /// Rolls back completely on write failure so UI, undo stack, and disk stay consistent.
    @discardableResult
    func commitViewpointSnapshot(
        _ candidate: ViewpointSnapshot,
        undoKind: ViewpointEditKind? = nil,
        tourSelectionChanged: Bool = false,
        flushScenery: Bool = true
    ) -> Bool {
        guard !readonly, replay == nil else { return false }
        let before = viewpoints.snapshot
        let clean = candidate.sanitized()
        guard viewpointStore.save(clean, for: archive) else {
            return false
        }
        viewpoints.applySnapshot(clean)
        reconcileJournalBookmarkSelection()
        if tourSelectionChanged {
            viewpointEdits.markTourSelectionChanged()
        }
        if let undoKind {
            viewpointEdits.record(kind: undoKind, before: before, after: clean)
        }
        if viewpointTour.reconcile(with: viewpoints.tourIDs) {
            say("巡回対象の視点が変わったため巡回を停止しました")
        }
        syncSavedViewpointsMenu()
        syncSceneryViewpoints(flush: flushScenery)
        return true
    }

    @objc func undo(_ sender: Any?) {
        guard canPerformViewpointUndoRedo, let entry = viewpointEdits.nextUndo else { return }
        let target = entry.resolvedUndoTarget(
            from: viewpoints.snapshot,
            currentTourGeneration: viewpointEdits.tourSelectionGeneration
        )
        guard viewpointStore.save(target, for: archive) else {
            say("取り消しを保存できなかったため元の状態を保ちました", 4)
            return
        }
        _ = viewpointEdits.commitUndo()
        viewpoints.applySnapshot(target)
        reconcileJournalBookmarkSelection()
        _ = viewpointTour.reconcile(with: viewpoints.tourIDs)
        syncSavedViewpointsMenu()
        syncSceneryViewpoints(flush: true)
        say(entry.kind.undoneNotice)
        refresh()
    }

    @objc func redo(_ sender: Any?) {
        guard canPerformViewpointUndoRedo, let entry = viewpointEdits.nextRedo else { return }
        let target = entry.resolvedRedoTarget(
            from: viewpoints.snapshot,
            currentTourGeneration: viewpointEdits.tourSelectionGeneration
        )
        guard viewpointStore.save(target, for: archive) else {
            say("やり直しを保存できなかったため元の状態を保ちました", 4)
            return
        }
        _ = viewpointEdits.commitRedo()
        viewpoints.applySnapshot(target)
        reconcileJournalBookmarkSelection()
        _ = viewpointTour.reconcile(with: viewpoints.tourIDs)
        syncSavedViewpointsMenu()
        syncSceneryViewpoints(flush: true)
        say(entry.kind.redoneNotice)
        refresh()
    }

    /// Keep Journal camera bookmark selection strictly bound by UUID; if the selected
    /// bookmark is deleted or undone out of existence, fall back to "今の視点のまま" (nil)
    /// and never silently switch to a different bookmark.
    func reconcileJournalBookmarkSelection() {
        if let bmID = journalCameraBookmarkID,
           !viewpoints.bookmarks.contains(where: { $0.id == bmID }) {
            journalCameraBookmarkID = nil
        }
    }

    /// Validates Edit -> Undo / Redo and Observe -> Viewpoint Tour menu items (tags 300...339).
    /// Returns nil for unrelated menu items so `validateMenuItem` can continue normally.
    func validateViewpointEditMenuItem(_ item: NSMenuItem) -> Bool? {
        if item.action == #selector(Game.undo(_:)) {
            item.state = .off
            if canPerformViewpointUndoRedo, let entry = viewpointEdits.nextUndo {
                item.title = entry.kind.undoMenuTitle
                return true
            }
            item.title = "取り消す"
            return false
        }
        if item.action == #selector(Game.redo(_:)) {
            item.state = .off
            if canPerformViewpointUndoRedo, let entry = viewpointEdits.nextRedo {
                item.title = entry.kind.redoMenuTitle
                return true
            }
            item.title = "やり直す"
            return false
        }

        let id = item.tag
        guard (300...339).contains(id) else { return nil }
        if isMainGameWindowBlocked || hasActiveTextInput {
            item.state = .off
            return false
        }
        switch id {
        case 300:
            item.state = viewpointTour.isRunning ? .on : .off
            if viewpointTour.isRunning {
                return true
            }
            return canUseViewpointTour && !viewpoints.tourIDs.isEmpty
        case 301:
            item.state = .off
            return canUseViewpointTour && viewpointTour.canResume(in: viewpoints.tourIDs)
        case 302:
            item.state = .off
            return creation == nil && watchPanel == nil && replay == nil && viewpointTour.preTourPose != nil
        case 310..<(310 + ViewpointBook.maxBookmarks):
            let idx = id - 310
            guard viewpoints.bookmarks.indices.contains(idx) else {
                item.state = .off
                return false
            }
            let bm = viewpoints.bookmarks[idx]
            let selected = viewpoints.tourOrder(of: bm.id) != nil
            item.state = selected ? .on : .off
            if readonly || creation != nil || watchPanel != nil || replay != nil { return false }
            return selected || viewpoints.tourIDs.count < SceneryTourSchedule.maxStops
        case 325:
            item.state = .off
            return !readonly && creation == nil && watchPanel == nil && replay == nil && !viewpoints.tourIDs.isEmpty
        case 326:
            item.state = viewpoints.shareTourWithSaver ? .on : .off
            return canConfigureSaverTourSharing
        default:
            item.state = .off
            return false
        }
    }

    func handleViewpointTourCommand(_ tag: Int) -> Bool {
        switch tag {
        case 300:
            if viewpointTour.isRunning {
                stopViewpointTour(keepResume: true)
            } else {
                startViewpointTour(resume: false)
            }
            return true
        case 301:
            startViewpointTour(resume: true)
            return true
        case 302:
            returnFromViewpointTour()
            return true
        case 310..<(310 + ViewpointBook.maxBookmarks):
            toggleTourStop(at: tag - 310)
            return true
        case 325:
            clearTourSelection()
            return true
        case 326:
            toggleShareTourWithSaver()
            return true
        default:
            return false
        }
    }

    func toggleTourStop(at index: Int) {
        guard !hasActiveTextInput, !isMainGameWindowBlocked,
              creation == nil, watchPanel == nil, replay == nil, !readonly else { return }
        guard viewpoints.bookmarks.indices.contains(index) else { return }
        let name = viewpoints.bookmarks[index].name
        var candidate = viewpoints
        switch candidate.toggleTourStop(at: index) {
        case .added(let order):
            if commitViewpointSnapshot(candidate.snapshot, undoKind: nil, tourSelectionChanged: true, flushScenery: true) {
                say("巡回 \(order + 1)番目に「\(name)」を選びました")
            } else {
                say("巡回の選択を保存できませんでした")
            }
        case .removed:
            if commitViewpointSnapshot(candidate.snapshot, undoKind: nil, tourSelectionChanged: true, flushScenery: true) {
                say("巡回から「\(name)」を外しました")
            } else {
                say("巡回の選択を保存できませんでした")
            }
        case .full(let limit):
            say("巡回に選べる視点は最大\(limit)地点です")
        case .missing:
            break
        }
    }

    func clearTourSelection() {
        guard !hasActiveTextInput, !isMainGameWindowBlocked,
              creation == nil, watchPanel == nil, replay == nil, !readonly,
              !viewpoints.tourIDs.isEmpty else { return }
        var candidate = viewpoints
        candidate.clearTourSelection()
        if commitViewpointSnapshot(candidate.snapshot, undoKind: nil, tourSelectionChanged: true, flushScenery: true) {
            say("巡回の選択を解除しました")
        } else {
            say("巡回の解除を保存できませんでした")
        }
    }

    func toggleShareTourWithSaver() {
        guard canConfigureSaverTourSharing else {
            if viewpoints.tourIDs.isEmpty {
                say("先に巡回する視点を1〜3地点選んでください")
            }
            return
        }
        var candidate = viewpoints
        let next = candidate.setShareTourWithSaver(!viewpoints.shareTourWithSaver)
        if commitViewpointSnapshot(candidate.snapshot, undoKind: nil, flushScenery: true) {
            if next {
                if sceneryFeed.enabled {
                    say("この世界の巡回視点をスクリーンセーバーに共有します（\(viewpoints.tourIDs.count)地点）", 4)
                } else {
                    say("この世界の巡回視点共有をオンにしました（「設定…」の自動反映がオンのときに反映されます）", 5)
                }
            } else {
                say("この世界の巡回視点のセーバー共有をオフにしました")
            }
        } else {
            say("セーバー共有の設定を保存できませんでした")
        }
    }

    /// Resolve a registered bookmark stop for main-app touring:
    /// uses exact pose if clear, shifts to a nearby clear angle around the same target
    /// if foreground trees/buildings obstruct the lens (without altering stored pose),
    /// and falls back safely to standard framing if no clear view exists.
    func resolveTourCamera(for stopID: UUID) -> (camera: Camera, label: String, usedAlternative: Bool, usedFallback: Bool)? {
        guard let bm = viewpoints.bookmarks.first(where: { $0.id == stopID }) else { return nil }
        if let clean = bm.pose.sanitized(for: world) {
            let roots = world.season != nil ? renderer.groveRoots : []
            if let resolved = ViewpointOcclusion.resolveTourPose(
                clean.tourPose,
                in: world,
                extraRoots: roots,
                minRadius: 0.24
            ) {
                return (Camera(ViewpointPose(resolved.pose)), bm.name, resolved.adjusted, false)
            }
        }
        return (defaultCamera, bm.name, false, true)
    }

    func clearTourVisualTransition() {
        viewpointTour.clearDissolve()
        renderer.captureTransition = false
        if renderer.saver.x < 0 {
            renderer.saver = .zero
            renderer.outgoing = nil
        }
    }

    /// Synchronize main-app tour dissolve state with `Renderer` right before drawing.
    /// Clears `renderer.saver` and `outgoing` immediately when tour stops or finishes
    /// so no afterimage or dimming ever leaks into normal gameplay.
    func syncTourDissolve(at now: Double) {
        guard viewpointTour.isRunning, creation == nil, watchPanel == nil, replay == nil, renderer.underground.mode == 0 else {
            if renderer.saver.x < 0 || renderer.captureTransition {
                clearTourVisualTransition()
            }
            return
        }
        if let progress = viewpointTour.dissolveProgress(at: now) {
            if progress >= 1.0 {
                viewpointTour.clearDissolve()
                renderer.saver = F(-1, 0, 1, 0)
            } else {
                renderer.saver = F(-1, 0, progress, 0)
            }
        } else {
            renderer.saver = F(-1, 0, 1, 0)
        }
    }

    func applyTourStopCamera(_ stopID: UUID, at now: Double, allowFlightInTesting: Bool = false) {
        guard let resolved = resolveTourCamera(for: stopID) else {
            stopViewpointTour(keepResume: false, silent: true)
            return
        }
        let fromPose = activeSurfaceCamera.viewpointPose.tourPose
        let toPose = resolved.camera.viewpointPose.tourPose
        let roots = world.season != nil ? renderer.groveRoots : []
        let pathMode = ViewpointOcclusion.evaluateTourTransition(from: fromPose, to: toPose, in: world, extraRoots: roots)

        cameraTransition = nil
        renderer.underground.mode = 0
        renderer.resetWeatherBlend()
        // Detach tracking without cancelling the tour we are actively advancing.
        releaseFollow()
        wildlifeID = nil
        inspectedLot = nil
        watchFerry = false
        watchBird = false
        watchTalk = false
        genealogy = nil
        renderer.compareLineage = nil
        observedSparrow = nil
        viewpointTour.markResolution(alternative: resolved.usedAlternative, fallback: resolved.usedFallback)
        let wantDissolve = reduceMotion || pathMode == .dissolve
        viewpointTour.markTransitionMode(wantDissolve ? .dissolve : .smoothFlight)

        let animate = allowFlightInTesting || (!testing && !stillUI && watchPanel == nil)
        if !animate {
            viewpointTour.clearDissolve()
            renderer.captureTransition = false
            renderer.camera = resolved.camera
        } else if wantDissolve {
            renderer.camera = resolved.camera
            if viewpointTour.hasRenderedFrame {
                renderer.captureTransition = true
                let dur = reduceMotion ? ViewpointTourSession.dissolveDurationReduced : ViewpointTourSession.dissolveDurationNormal
                viewpointTour.beginDissolve(at: now, duration: dur)
            } else {
                viewpointTour.clearDissolve()
                renderer.captureTransition = false
            }
        } else {
            viewpointTour.clearDissolve()
            renderer.captureTransition = false
            cameraTransition = CameraTransition(
                from: renderer.camera,
                to: resolved.camera,
                start: now,
                duration: ViewpointTourSession.normalTransitionSeconds
            )
        }
        if resolved.usedFallback {
            say("「\(resolved.label)」は視界が遮られているため標準構図を表示しています", 4)
        } else if resolved.usedAlternative {
            say("「\(resolved.label)」は手前の遮蔽を避けて近くの角度から表示しています", 4)
        }
    }

    func startViewpointTour(resume: Bool, now: Double = CACurrentMediaTime(), allowFlightInTesting: Bool = false) {
        guard canUseViewpointTour else {
            if renderer.underground.mode != 0 {
                say("地上の画面で登録視点の巡回を行えます")
            } else if replay != nil {
                say("過去再生中は登録視点の巡回を行えません")
            }
            return
        }
        guard !viewpoints.tourIDs.isEmpty else {
            say("巡回する視点を1〜3地点選んでください")
            return
        }
        let currentPose = currentViewpointPose()
        if !resume && currentPose != nil {
            recordViewpointBeforeJump()
        }
        guard let stopID = viewpointTour.begin(
            tourIDs: viewpoints.tourIDs,
            resume: resume,
            preTourPose: currentPose?.tourPose,
            now: now
        ) else { return }
        applyTourStopCamera(stopID, at: now, allowFlightInTesting: allowFlightInTesting)
        if !viewpointTour.lastUsedFallback && !viewpointTour.lastUsedAlternative {
            let name = viewpoints.bookmarks.first(where: { $0.id == stopID })?.name ?? ""
            let n = viewpointTour.activeOrderIndex + 1
            let total = viewpoints.tourIDs.count
            say(resume ? "巡回を再開しました（\(n)/\(total)　\(name)）" : "巡回を開始しました（\(n)/\(total)　\(name)）")
        }
        syncSavedViewpointsMenu()
        refresh()
    }

    func stopViewpointTour(keepResume: Bool = true, silent: Bool = false) {
        let wasRunning = viewpointTour.isRunning
        viewpointTour.stop(keepResume: keepResume)
        clearTourVisualTransition()
        if wasRunning {
            cameraTransition = nil
            if !silent { say("登録視点の巡回を停止しました") }
            syncSavedViewpointsMenu()
            refresh()
        }
    }

    func returnFromViewpointTour() {
        guard creation == nil, watchPanel == nil, replay == nil,
              let pose = viewpointTour.preTourPose else { return }
        viewpointTour.stop(keepResume: true)
        clearTourVisualTransition()
        viewpointTour.clearPreTourPose()
        if let clean = ViewpointPose(pose).sanitized(for: world),
           ViewpointOcclusion.isClear(clean.tourPose, in: world, minRadius: 0.05) {
            applyRestoredViewpoint(clean)
            say("巡回前の視点に戻りました")
        } else {
            applyRestoredViewpoint(defaultCamera.viewpointPose)
            say("巡回前の視点が塞がれているため標準構図に戻りました")
        }
        syncSavedViewpointsMenu()
        refresh()
    }

    func advanceViewpointTour(now: Double, holdOverride: Double? = nil, allowFlightInTesting: Bool = false) {
        guard viewpointTour.isRunning else {
            if renderer.saver.x < 0 || renderer.captureTransition {
                clearTourVisualTransition()
            }
            return
        }
        guard creation == nil, watchPanel == nil, replay == nil, renderer.underground.mode == 0 else {
            stopViewpointTour(keepResume: true, silent: true)
            return
        }
        guard !viewpoints.tourIDs.isEmpty else {
            stopViewpointTour(keepResume: false, silent: true)
            return
        }
        if let nextID = viewpointTour.step(now: now, tourIDs: viewpoints.tourIDs, reduceMotion: reduceMotion, holdOverride: holdOverride) {
            applyTourStopCamera(nextID, at: now, allowFlightInTesting: allowFlightInTesting)
            refresh()
        }
    }

    /// Advance main-app tour stop clock, active camera flight interpolation, and dissolve blend
    /// for a single frame timestamp. Shared by live `Game.draw(in:)` and headless studies.
    func stepViewpointTourFrame(at now: Double, holdOverride: Double? = nil, allowFlightInTesting: Bool = false) {
        advanceViewpointTour(now: now, holdOverride: holdOverride, allowFlightInTesting: allowFlightInTesting)
        if let tr = cameraTransition {
            let u = sat(Float((now - tr.start) / max(0.001, tr.duration)))
            let pose = ViewpointTourSession.interpolatedPose(
                from: tr.from.viewpointPose.tourPose,
                to: tr.to.viewpointPose.tourPose,
                progress: u
            )
            renderer.camera = Camera(center: pose.center, yaw: pose.yaw, pitch: pose.pitch, radius: pose.radius)
            if u >= 1 { cameraTransition = nil }
        }
        syncTourDissolve(at: now)
    }

    var viewpointTourStatusLine: String? {
        guard viewpointTour.isRunning, let id = viewpointTour.activeStopID else { return nil }
        let total = max(1, viewpoints.tourIDs.count)
        let n = min(total, viewpointTour.activeOrderIndex + 1)
        let name = viewpoints.bookmarks.first(where: { $0.id == id })?.name ?? "視点"
        if viewpointTour.lastUsedFallback {
            return "巡回中（\(n)/\(total)）　\(name)（標準構図で表示）　Esc 停止"
        }
        if viewpointTour.lastUsedAlternative {
            return "巡回中（\(n)/\(total)）　\(name)（視界調整）　Esc 停止"
        }
        return "巡回中（\(n)/\(total)）　\(name)　Esc 停止"
    }

    func populateViewpointTourMenu(_ menu: NSMenu) {
        menu.removeAllItems()
        let list = viewpoints.bookmarks
        if list.isEmpty {
            menu.addItem(withTitle: "登録した視点がありません", action: nil, keyEquivalent: "")
            menu.addItem(withTitle: "「この視点を登録（⌘D）」で視点を追加してください", action: nil, keyEquivalent: "")
            return
        }

        if viewpointTour.isRunning {
            let stopItem = menu.addItem(withTitle: "巡回を停止", action: #selector(menuCommand(_:)), keyEquivalent: "")
            stopItem.target = self
            stopItem.tag = 300
            stopItem.state = .on
        } else {
            if let resumeIdx = viewpointTour.resumeIndex(in: viewpoints.tourIDs) {
                let resumeItem = menu.addItem(
                    withTitle: "巡回を再開（地点 \(resumeIdx + 1) から）",
                    action: #selector(menuCommand(_:)),
                    keyEquivalent: ""
                )
                resumeItem.target = self
                resumeItem.tag = 301
            }
            let startTitle = viewpointTour.canResume(in: viewpoints.tourIDs) ? "巡回を最初から開始" : "巡回を開始"
            let startItem = menu.addItem(withTitle: startTitle, action: #selector(menuCommand(_:)), keyEquivalent: "")
            startItem.target = self
            startItem.tag = 300
        }

        if viewpointTour.preTourPose != nil {
            let retItem = menu.addItem(withTitle: "巡回前の視点へ復帰", action: #selector(menuCommand(_:)), keyEquivalent: "")
            retItem.target = self
            retItem.tag = 302
        }

        menu.addItem(.separator())
        menu.addItem(withTitle: "巡回する地点（順に1〜\(SceneryTourSchedule.maxStops)地点）", action: nil, keyEquivalent: "")

        for (idx, bm) in list.enumerated() {
            let order = viewpoints.tourOrder(of: bm.id)
            let title = order.map { "\($0 + 1). \(bm.name)" } ?? bm.name
            let item = menu.addItem(withTitle: title, action: #selector(menuCommand(_:)), keyEquivalent: "")
            item.target = self
            item.tag = 310 + idx
            item.state = order != nil ? .on : .off
        }

        if !viewpoints.tourIDs.isEmpty {
            let clearItem = menu.addItem(withTitle: "巡回の選択を解除", action: #selector(menuCommand(_:)), keyEquivalent: "")
            clearItem.target = self
            clearItem.tag = 325
        }

        menu.addItem(.separator())
        let shareItem = menu.addItem(
            withTitle: "この世界の巡回視点をセーバーに共有",
            action: #selector(menuCommand(_:)),
            keyEquivalent: ""
        )
        shareItem.target = self
        shareItem.tag = 326
        shareItem.state = viewpoints.shareTourWithSaver ? .on : .off

        if viewpoints.shareTourWithSaver && !sceneryFeed.enabled {
            menu.addItem(withTitle: "※「設定…」の自動反映がオフのため共有待機中", action: nil, keyEquivalent: "")
        }
    }
}
