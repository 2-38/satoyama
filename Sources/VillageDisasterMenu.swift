import AppKit

extension DisasterKind {
    var menuTag: Int { 350 + rawValue }

    static func menuTool(_ tag: Int) -> Self? {
        allCases.first { $0.menuTag == tag }
    }

    var menuSymbol: String {
        switch self {
        case .explosion: "burst"
        case .meteor, .heavyMeteor, .giantMeteor: "sparkles"
        case .tsunami: "water.waves"
        }
    }

    var targetingHint: String {
        switch self {
        case .explosion: "爆発させる場所をクリック"
        case .meteor, .heavyMeteor, .giantMeteor: title+"の落下地点をクリック"
        case .tsunami: "沖から来る波を向ける場所をクリック"
        }
    }
}

extension Game {
    var armedDisaster: DisasterKind? { DisasterKind.menuTool(tool) }

    var canUseDisasterTools: Bool {
        creation == nil && watchPanel == nil && replay == nil && jump == nil && pendingMoment == nil &&
        renderer.underground.mode == 0 && !readonly && !hasUnappliedAbsence &&
        !preferences.window.isKeyWindow && !hasActiveTextInput && window?.attachedSheet == nil
    }

    func populateDisasterMenu(_ menu: NSMenu) {
        func addTool(_ kind: DisasterKind, to menu: NSMenu, label: String? = nil) {
            let coastalOnly = kind == .tsunami && !world.setting.coastline
            let title = label ?? (coastalOnly ? kind.actionTitle + "（海のある村で使えます）" : kind.actionTitle)
            let item = menu.addItem(withTitle: title, action: #selector(menuCommand(_:)), keyEquivalent: "")
            item.tag = kind.menuTag
            item.target = self
            item.image = VillageControl.symbol(kind.menuSymbol)
            item.isEnabled = validateMenuItem(item)
        }
        addTool(.explosion, to: menu)
        let title = "隕石を落とす"
        let sizes = NSMenu(title: title)
        let meteor = menu.addItem(withTitle: title, action: nil, keyEquivalent: "")
        meteor.image = VillageControl.symbol("sparkles")
        meteor.submenu = sizes
        addTool(.meteor, to: sizes, label: "標準")
        addTool(.heavyMeteor, to: sizes, label: "大型")
        addTool(.giantMeteor, to: sizes, label: "特大")
        addTool(.tsunami, to: menu)
    }

    func armDisaster(_ kind: DisasterKind) {
        guard canUseDisasterTools, kind != .tsunami || world.setting.coastline else { return }
        if hudHidden { command(15) }
        let next = armedDisaster == kind ? 0 : kind.menuTag
        resetForTarget()
        cameraTransition = nil
        tool = next
        updateToolCursor()
        refresh()
    }

    func confirmDisaster(_ kind: DisasterKind, at point: P) {
        guard canUseDisasterTools, let window, world.canTriggerDisaster(kind, at: point) else {
            say("集落の中を選んでください")
            return
        }
        let village = archive.id
        renderer.preview = F(V(point.x, world.impactFloor(point), point.y), kind.previewRadius)
        let alert = NSAlert()
        alert.messageText = kind.actionTitle + "？"
        alert.informativeText = kind == .heavyMeteor || kind == .giantMeteor
            ? "着弾で建物が壊れ、クレーターが残ります。確定すると等速で進みます。"
            : "村が被害を受ける場合があります。実行すると等速で進み、被害や復旧も村の記録に残ります。"
        let cancel = alert.addButton(withTitle: "キャンセル")
        cancel.keyEquivalent = "\r"
        let run = alert.addButton(withTitle: "起こす")
        run.keyEquivalent = ""
        alert.beginSheetModal(for: window) { [weak self] response in
            guard let self, self.archive.id == village, self.armedDisaster == kind else { return }
            if response == .alertSecondButtonReturn {
                _ = self.runDisaster(kind, at: point)
            } else {
                self.renderer.preview = .zero
                self.refresh()
            }
        }
    }

    @discardableResult
    func runDisaster(_ kind: DisasterKind, at point: P) -> Bool {
        // The sheet may still be attached while AppKit calls its completion.
        guard creation == nil, watchPanel == nil, replay == nil, jump == nil, pendingMoment == nil,
              !readonly, !hasUnappliedAbsence,
              renderer.underground.mode == 0, archive.triggerDisaster(kind, at: point) else { return false }
        tool = 0
        renderer.preview = .zero
        updateToolCursor()
        chooseSpeed(0)
        frozen = false
        refresh()
        return true
    }
}
