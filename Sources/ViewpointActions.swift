import AppKit

extension Camera {
    var viewpointPose: ViewpointPose {
        ViewpointPose(center: center, yaw: yaw, pitch: pitch, radius: radius)
    }
    init(_ pose: ViewpointPose) {
        self.init(center: pose.center, yaw: pose.yaw, pitch: pose.pitch, radius: pose.radius)
    }
}

extension Game {
    var activeSurfaceCamera: Camera {
        if let tr = cameraTransition { return tr.to }
        if follow != nil, let view = renderer.portraitView { return view }
        return renderer.camera
    }

    func currentViewpointPose() -> ViewpointPose? {
        guard excursion == nil, creation == nil, renderer.underground.mode == 0 else { return nil }
        return activeSurfaceCamera.viewpointPose.sanitized(for: world)
    }

    var isEditingText: Bool {
        hasActiveTextInput
    }

    var canRegisterViewpoint: Bool {
        !isEditingText && !isMainGameWindowBlocked && creation == nil && watchPanel == nil && replay == nil && renderer.underground.mode == 0 &&
        !readonly && !viewpoints.isFull && currentViewpointPose() != nil
    }

    func reloadViewpoints() {
        viewpoints.history.clear()
        viewpointEdits.clear()
        viewpointTour.reset()
        clearTourVisualTransition()
        viewpoints.applySnapshot(viewpointStore.loadState(for: archive))
        reconcileJournalBookmarkSelection()
        syncSavedViewpointsMenu()
        syncSceneryViewpoints(flush: true)
    }

    @discardableResult
    func persistViewpoints() -> Bool {
        guard !readonly else { return false }
        return viewpointStore.save(viewpoints.snapshot, for: archive)
    }

    func syncSavedViewpointsMenu() {
        if let menu = savedViewpointsMenu {
            populateSavedViewpointsMenu(menu, includeShortcuts: true)
        }
        if let tourMenu = viewpointTourMenu {
            populateViewpointTourMenu(tourMenu)
        }
    }

    func recordViewpointBeforeJump(to destination: Camera? = nil) {
        guard creation == nil, renderer.underground.mode == 0 else { return }
        guard let from = currentViewpointPose() else { return }
        viewpoints.history.recordBeforeJump(from: from, to: destination?.viewpointPose, in: world)
    }

    func applyRestoredViewpoint(_ pose: ViewpointPose) {
        guard let clean = pose.sanitized(for: world) else { return }
        cameraTransition = nil
        renderer.underground.mode = 0
        renderer.resetWeatherBlend()
        detachCameraTracking(keepDetails: true)
        genealogy = nil
        renderer.compareLineage = nil
        observedSparrow = nil
        transitionCamera(to: Camera(clean))
    }

    func goBackViewpoint() {
        guard !isEditingText, creation == nil, watchPanel == nil else { return }
        let current = currentViewpointPose()
        guard let target = viewpoints.history.stepBack(from: current, in: world) else {
            say("戻れる視点はありません")
            return
        }
        applyRestoredViewpoint(target)
        say("前の視点に戻りました")
    }

    func goForwardViewpoint() {
        guard !isEditingText, creation == nil, watchPanel == nil else { return }
        let current = currentViewpointPose()
        guard let target = viewpoints.history.stepForward(from: current, in: world) else {
            say("進める視点はありません")
            return
        }
        applyRestoredViewpoint(target)
        say("次の視点に進みました")
    }

    func registerCurrentViewpoint(name: String? = nil) {
        guard !isEditingText, !isMainGameWindowBlocked, creation == nil, watchPanel == nil else { return }
        guard replay == nil else {
            say("過去再生中は視点を登録できません")
            return
        }
        guard renderer.underground.mode == 0 else {
            say("地上の視点だけ登録できます")
            return
        }
        guard !readonly else {
            say("読み込み専用のため視点を保存できません")
            return
        }
        guard let pose = currentViewpointPose() else {
            say("この視点は登録できません")
            return
        }
        let eaveHint: String? = ViewpointOcclusion.eaveNestLot(for: pose.tourPose, in: world) != nil ? "軒下のスズメの巣" : nil
        let hint: String? = watchingSite?.title ?? (watchFerry ? "渡し船のあたり" : eaveHint)
        var candidate = viewpoints
        switch candidate.register(pose, name: name, hint: hint, in: world) {
        case .added(let index, let bookmark):
            let saved = commitViewpointSnapshot(candidate.snapshot, undoKind: .register, flushScenery: false)
            let key = index < 9 ? "（⌘\(index + 1)）" : ""
            say(saved ? "視点を登録しました「\(bookmark.name)」\(key)" : "視点を保存できなかったため登録を取り消しました")
        case .duplicate(let index, let bookmark):
            let key = index < 9 ? "（⌘\(index + 1)）" : ""
            say("「\(bookmark.name)」\(key)はすでに登録済みです")
        case .full(let limit):
            say("登録できる視点は最大\(limit)件です。不要な視点を削除するか上書きしてください", 5)
        case .invalidPose:
            say("この視点は登録できません")
        }
    }

    func recallViewpoint(at index: Int) {
        guard !isEditingText, !isMainGameWindowBlocked, creation == nil, watchPanel == nil else { return }
        guard let hit = viewpoints.recall(at: index, in: world) else { return }
        recordViewpointBeforeJump(to: Camera(hit.pose))
        applyRestoredViewpoint(hit.pose)
        say("視点「\(hit.bookmark.name)」へ移動しました")
    }

    func overwriteViewpoint(at index: Int, confirmed: Bool = false) {
        guard !isEditingText, !isMainGameWindowBlocked, creation == nil, watchPanel == nil, replay == nil, renderer.underground.mode == 0, !readonly else { return }
        guard viewpoints.bookmarks.indices.contains(index), let pose = currentViewpointPose() else { return }
        let existing = viewpoints.bookmarks[index]
        if !confirmed && !testing {
            let alert = NSAlert()
            alert.messageText = "「\(existing.name)」を今の視点で上書きしますか？"
            alert.informativeText = "以前のカメラ位置は置き換わります。"
            alert.addButton(withTitle: "上書き")
            alert.addButton(withTitle: "キャンセル")
            let answer = alert.runModal()
            window?.makeFirstResponder(self)
            guard answer == .alertFirstButtonReturn else { return }
        }
        var candidate = viewpoints
        guard let updated = candidate.update(at: index, pose: pose, in: world) else { return }
        let affectsShared = viewpoints.shareTourWithSaver && viewpoints.tourIDs.contains(updated.id)
        let saved = commitViewpointSnapshot(candidate.snapshot, undoKind: .overwrite, flushScenery: affectsShared)
        say(saved ? "「\(updated.name)」を今の視点で上書きしました" : "上書きした視点を保存できなかったため元に戻しました")
    }

    func renameViewpoint(at index: Int, to explicitName: String? = nil) {
        guard !isEditingText, !isMainGameWindowBlocked, creation == nil, watchPanel == nil, replay == nil, !readonly, viewpoints.bookmarks.indices.contains(index) else { return }
        let existing = viewpoints.bookmarks[index]
        let chosen: String
        if let explicitName {
            chosen = explicitName
        } else if !testing {
            let alert = NSAlert()
            alert.messageText = "視点の名前を変更"
            alert.informativeText = "最大\(ViewpointBookmark.maxNameLength)文字まで設定できます。"
            let field = NSTextField(string: existing.name)
            field.frame = NSRect(x: 0, y: 0, width: 260, height: 26)
            field.setAccessibilityLabel("視点の名前")
            alert.accessoryView = field
            alert.addButton(withTitle: "変更")
            alert.addButton(withTitle: "キャンセル")
            let answer = alert.runModal()
            window?.makeFirstResponder(self)
            guard answer == .alertFirstButtonReturn else { return }
            chosen = field.stringValue
        } else {
            return
        }
        var candidate = viewpoints
        guard let renamed = candidate.rename(at: index, to: chosen) else {
            say("名前を入力してください")
            return
        }
        if renamed.name == existing.name {
            say("視点の名前は変わっていません")
            return
        }
        let saved = commitViewpointSnapshot(candidate.snapshot, undoKind: .rename, flushScenery: false)
        say(saved ? "視点の名前を「\(renamed.name)」に変更しました" : "変更した名前を保存できなかったため元に戻しました")
    }

    func removeViewpoint(at index: Int, confirmed: Bool = false) {
        guard !isEditingText, !isMainGameWindowBlocked, creation == nil, watchPanel == nil, replay == nil, !readonly, viewpoints.bookmarks.indices.contains(index) else { return }
        let existing = viewpoints.bookmarks[index]
        if !confirmed && !testing {
            let alert = NSAlert()
            alert.alertStyle = .warning
            alert.messageText = "「\(existing.name)」を削除しますか？"
            alert.informativeText = "この世界から視点の登録を取り消します。世界の記録は変わりません。"
            let del = alert.addButton(withTitle: "削除")
            del.hasDestructiveAction = true
            alert.addButton(withTitle: "キャンセル")
            let answer = alert.runModal()
            window?.makeFirstResponder(self)
            guard answer == .alertFirstButtonReturn else { return }
        }
        let wasShared = viewpoints.shareTourWithSaver && viewpoints.tourIDs.contains(existing.id)
        var candidate = viewpoints
        guard let removed = candidate.remove(at: index) else { return }
        let saved = commitViewpointSnapshot(candidate.snapshot, undoKind: .remove, flushScenery: wasShared)
        say(saved ? "視点「\(removed.name)」を削除しました" : "削除を保存できなかったため元に戻しました")
    }

    func removeAllViewpoints(confirmed: Bool = false) {
        guard !isEditingText, !isMainGameWindowBlocked, creation == nil, watchPanel == nil, replay == nil, !readonly, !viewpoints.bookmarks.isEmpty else { return }
        let count = viewpoints.bookmarks.count
        if !confirmed && !testing {
            let alert = NSAlert()
            alert.alertStyle = .warning
            alert.messageText = "登録した視点（\(count)件）をすべて削除しますか？"
            alert.informativeText = "この世界の視点の登録のみ削除します。世界の記録は変わりません。"
            let del = alert.addButton(withTitle: "すべて削除")
            del.hasDestructiveAction = true
            alert.addButton(withTitle: "キャンセル")
            let answer = alert.runModal()
            window?.makeFirstResponder(self)
            guard answer == .alertFirstButtonReturn else { return }
        }
        let wasShared = viewpoints.shareTourWithSaver
        var candidate = viewpoints
        candidate.removeAll()
        let saved = commitViewpointSnapshot(candidate.snapshot, undoKind: .removeAll, flushScenery: wasShared)
        say(saved ? "登録した視点をすべて削除しました" : "削除を保存できなかったため元に戻しました")
    }

    func populateSavedViewpointsMenu(_ menu: NSMenu, includeShortcuts: Bool) {
        menu.removeAllItems()
        let list = viewpoints.bookmarks
        if list.isEmpty {
            menu.addItem(withTitle: "登録した視点はありません", action: nil, keyEquivalent: "")
            menu.addItem(withTitle: "「この視点を登録（⌘D）」で今の視点を残せます", action: nil, keyEquivalent: "")
            return
        }
        let active = currentViewpointPose().flatMap { viewpoints.activeIndex(for: $0, in: world) }
        for (idx, bm) in list.enumerated() {
            let key = (includeShortcuts && idx < 9) ? String(idx + 1) : ""
            let title = (!includeShortcuts && idx < 9) ? "\(bm.name)　⌘\(idx + 1)" : bm.name
            let item = menu.addItem(withTitle: title, action: #selector(menuCommand(_:)), keyEquivalent: key)
            if !key.isEmpty { item.keyEquivalentModifierMask = [.command] }
            item.target = self
            item.tag = 210 + idx
            item.state = (active == idx) ? .on : .off
        }
        menu.addItem(.separator())

        let overwriteMenu = NSMenu(title: "今の視点で上書き…")
        for (idx, bm) in list.enumerated() {
            let item = overwriteMenu.addItem(withTitle: "\(bm.name)…", action: #selector(menuCommand(_:)), keyEquivalent: "")
            item.target = self
            item.tag = 230 + idx
        }
        menu.addItem(withTitle: overwriteMenu.title, action: nil, keyEquivalent: "").submenu = overwriteMenu

        let renameMenu = NSMenu(title: "名前を変更…")
        for (idx, bm) in list.enumerated() {
            let item = renameMenu.addItem(withTitle: "\(bm.name)…", action: #selector(menuCommand(_:)), keyEquivalent: "")
            item.target = self
            item.tag = 250 + idx
        }
        menu.addItem(withTitle: renameMenu.title, action: nil, keyEquivalent: "").submenu = renameMenu

        let removeMenu = NSMenu(title: "登録を削除")
        for (idx, bm) in list.enumerated() {
            let item = removeMenu.addItem(withTitle: "\(bm.name)…", action: #selector(menuCommand(_:)), keyEquivalent: "")
            item.target = self
            item.tag = 270 + idx
        }
        removeMenu.addItem(.separator())
        let removeAll = removeMenu.addItem(withTitle: "すべて削除…", action: #selector(menuCommand(_:)), keyEquivalent: "")
        removeAll.target = self
        removeAll.tag = 290
        menu.addItem(withTitle: removeMenu.title, action: nil, keyEquivalent: "").submenu = removeMenu

        if viewpoints.isFull {
            menu.addItem(.separator())
            menu.addItem(withTitle: "登録上限に達しています（\(ViewpointBook.maxBookmarks)件）", action: nil, keyEquivalent: "")
        }
    }
}
