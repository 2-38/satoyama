import AppKit

/// The view only receives values. Building a pane does not read or alter a model,
/// a shared scene, the local service, or a user's defaults.
struct SettingsValues {
    var muted = false, motion = false, systemMotion = false, solid = false, pan = true, invert = false
    var feed = false, access = 0
    var replay = false, creation = false, readonly = false
    var chat = false, model = ResidentModel.gemma, ready = false, installed = false
    var partial = 0, busy = false, verifying = false, repairing = false
    var fraction = 0.0, message = "", talking = false, prefixReady = false
    var editable: Bool { !replay && !creation && !readonly }
}

enum SettingsPane: Int, CaseIterable {
    case controls, residents, saver, external

    var title: String {
        switch self {
        case .controls: return "表示と操作"
        case .residents: return "住民の会話"
        case .saver: return "スクリーンセーバー"
        case .external: return "外部AI"
        }
    }

    var symbol: String {
        switch self {
        case .controls: return "slider.horizontal.3"
        case .residents: return "bubble.left.and.bubble.right"
        case .saver: return "display"
        case .external: return "terminal"
        }
    }

    var id: NSToolbarItem.Identifier { .init("Satoyama.Settings.\(rawValue)") }
}

final class SettingsWindow: NSWindow {
    var selectPane: ((SettingsPane) -> Void)?

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        if event.modifierFlags.intersection([.command, .shift, .control, .option]) == .command,
           let key = event.charactersIgnoringModifiers, let index = Int(key),
           let pane = SettingsPane(rawValue: index - 1) {
            selectPane?(pane)
            return true
        }
        return super.performKeyEquivalent(with: event)
    }

    override func cancelOperation(_ sender: Any?) {
        performClose(sender)
    }
}

class SettingsPanel: NSObject, NSToolbarDelegate {
    private static let width: CGFloat = 492
    private static let margin: CGFloat = 24
    let window = SettingsWindow(contentRect: NSRect(x: 0, y: 0, width: 540, height: 350),
                                styleMask: [.titled, .closable], backing: .buffered, defer: false)
    let toolbar = NSToolbar(identifier: "Satoyama.Settings")
    let conversation = NSSwitch(), mute = NSSwitch(), motion = NSSwitch(), feed = NSSwitch()
    let invertZoom = NSSwitch(), trackpadScroll = NSPopUpButton()
    let access = NSPopUpButton(), models = NSPopUpButton()
    let inspectSaver = NSButton(), notifications = NSButton(), copyCommand = NSButton()
    let transferBar = NSProgressIndicator(), verifyBar = NSProgressIndicator()
    let action = NSButton(), remove = NSButton()
    let status = NSTextField(wrappingLabelWithString: "")
    let detail = NSTextField(wrappingLabelWithString: "")
    private let motionHint = NSTextField(wrappingLabelWithString: "")
    private let feedHint = NSTextField(wrappingLabelWithString: "")
    private let accessWarning = "「全操作」では建物の解体や隕石の落下も許可します。"
    private var pages = [SettingsPane: NSStackView]()
    private var shortcuts = [SettingsPane: [NSControl]]()
    private(set) var pane = SettingsPane.controls
    var didApply: ((NSControl) -> Void)?

    init(agentModes: [String]) {
        super.init()
        window.isReleasedWhenClosed = false
        window.tabbingMode = .disallowed
        window.toolbarStyle = .preference
        toolbar.allowsUserCustomization = false
        toolbar.allowsDisplayModeCustomization = false
        toolbar.displayMode = .iconAndLabel
        toolbar.delegate = self
        window.toolbar = toolbar
        window.selectPane = { [weak self] in self?.select($0) }
        configureControls(agentModes)
        makePages()
        update(SettingsValues())
        select(.controls)
        window.center()
    }

    func toolbarDefaultItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
        SettingsPane.allCases.map(\.id)
    }

    func toolbarAllowedItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
        toolbarDefaultItemIdentifiers(toolbar)
    }

    func toolbarSelectableItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
        toolbarDefaultItemIdentifiers(toolbar)
    }

    func toolbar(_ toolbar: NSToolbar, itemForItemIdentifier id: NSToolbarItem.Identifier,
                 willBeInsertedIntoToolbar flag: Bool) -> NSToolbarItem? {
        guard let page = SettingsPane.allCases.first(where: { $0.id == id }) else { return nil }
        let item = NSToolbarItem(itemIdentifier: id)
        item.label = page.title
        item.toolTip = "\(page.title)（⌘\(page.rawValue + 1)）"
        item.image = NSImage(systemSymbolName: page.symbol, accessibilityDescription: page.title)
        item.target = self
        item.action = #selector(changedPane(_:))
        return item
    }

    @objc private func changedPane(_ item: NSToolbarItem) {
        if let page = SettingsPane.allCases.first(where: { $0.id == item.itemIdentifier }) { select(page) }
    }

    func select(_ page: SettingsPane) {
        guard let stack = pages[page], let host = window.contentView else { return }
        pages[pane]?.removeFromSuperview()
        pane = page
        toolbar.selectedItemIdentifier = page.id
        window.title = page.title
        host.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: host.leadingAnchor, constant: Self.margin),
            stack.topAnchor.constraint(equalTo: host.topAnchor, constant: Self.margin)
        ])
        fitPage()
        window.initialFirstResponder = shortcuts[page]?.first(where: { $0.isEnabled && !$0.isHidden })
        window.recalculateKeyViewLoop()
        if window.isKeyWindow, let first = window.initialFirstResponder { window.makeFirstResponder(first) }
    }

    /// Keep the title bar still as panes or transfer states change. No animation
    /// is needed, including when Reduce Motion is enabled at the system level.
    private func fitPage() {
        guard let stack = pages[pane], stack.superview != nil else { return }
        let size = NSSize(width: Self.width + 2 * Self.margin,
                          height: ceil(stack.fittingSize.height) + 2 * Self.margin)
        if window.contentView?.frame.size != size {
            let topLeft = NSPoint(x: window.frame.minX, y: window.frame.maxY)
            window.setContentSize(size)
            window.setFrameTopLeftPoint(topLeft)
        }
    }

    private func configureControls(_ modes: [String]) {
        func connect(_ control: NSControl, _ title: String, _ command: Int = 0) {
            control.tag = command
            control.target = self
            control.action = #selector(apply(_:))
            control.setAccessibilityLabel(title)
        }
        func button(_ control: NSButton, _ title: String, _ symbol: String?, _ command: Int = 0) {
            connect(control, title, command)
            control.title = title
            control.bezelStyle = .push
            if let symbol {
                control.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)
                control.imagePosition = .imageLeading
            }
        }
        connect(mute, "消音", 13)
        connect(motion, "視差を軽減", 27)
        connect(invertZoom, "ズーム方向を反転")
        connect(trackpadScroll, "トラックパッドの2本指スクロール")
        trackpadScroll.addItems(withTitles: ["パン（平行移動）", "ズーム"])
        button(notifications, "通知の種類…", "bell", 12)
        connect(conversation, "農村からこのMacで住民が相談", 21)
        connect(models, "住民の会話モデル")
        models.addItems(withTitles: ResidentModel.allCases.map { $0.title + "  " + $0.size })
        for bar in [transferBar, verifyBar] {
            bar.isIndeterminate = false
            bar.minValue = 0
            bar.maxValue = 1
            bar.style = .bar
        }
        transferBar.setAccessibilityLabel("会話モデルの取得")
        verifyBar.setAccessibilityLabel("会話モデルの照合")
        button(action, "再試行", nil)
        button(remove, "モデルを削除", "trash")
        remove.hasDestructiveAction = true
        remove.setAccessibilityHelp("選択中のモデルと取得途中のファイルをこのMacから削除します。")
        connect(feed, "スクリーンセーバーに景色を自動反映", 37)
        button(inspectSaver, "プレビュー…", "play.fill")
        inspectSaver.setAccessibilityLabel("スクリーンセーバーをプレビュー")
        inspectSaver.toolTip = "Macの設定を変えずに、表示される景色を別のウインドウで確認します"
        connect(access, "外部AIの操作権限")
        access.setAccessibilityHelp(accessWarning)
        access.addItems(withTitles: modes)
        button(copyCommand, "MCP起動コマンドをコピー", "doc.on.doc", 29)
        shortcuts = [
            .controls: [mute, notifications, motion, trackpadScroll, invertZoom],
            .residents: [conversation, models, action, remove],
            .saver: [feed, inspectSaver],
            .external: [access, copyCommand]
        ]
    }

    private func makePages() {
        func heading(_ title: String) -> NSTextField {
            let label = NSTextField(labelWithString: title)
            label.font = .systemFont(ofSize: NSFont.systemFontSize, weight: .semibold)
            return label
        }
        func caption(_ title: String, in label: NSTextField = NSTextField(wrappingLabelWithString: "")) -> NSTextField {
            label.stringValue = title
            label.textColor = .inspectorCaption
            label.font = .systemFont(ofSize: NSFont.smallSystemFontSize + 1)
            label.preferredMaxLayoutWidth = Self.width
            return label
        }
        func row(_ name: String, _ control: NSControl) -> NSStackView {
            let label = NSTextField(labelWithString: name)
            let row = NSStackView(views: [label, NSView(), control])
            row.spacing = 8
            row.alignment = .centerY
            control.setContentHuggingPriority(.required, for: .horizontal)
            control.setContentCompressionResistancePriority(.required, for: .horizontal)
            return row
        }
        func divider() -> NSBox {
            let line = NSBox()
            line.boxType = .separator
            line.heightAnchor.constraint(equalToConstant: 1).isActive = true
            return line
        }
        func page(_ pane: SettingsPane, _ views: [NSView]) {
            let stack = NSStackView()
            stack.translatesAutoresizingMaskIntoConstraints = false
            stack.orientation = .vertical
            stack.alignment = .leading
            stack.spacing = 12
            stack.widthAnchor.constraint(equalToConstant: Self.width).isActive = true
            for view in views {
                stack.addArrangedSubview(view)
                view.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true
                if view is NSBox { stack.setCustomSpacing(18, after: view) }
            }
            pages[pane] = stack
        }

        page(.controls, [
            heading("音と通知"),
            row("消音", mute),
            row("Macへの通知", notifications),
            divider(),
            heading("カメラとトラックパッド"),
            row("視差を軽減", motion),
            caption("", in: motionHint),
            row("2本指スクロール", trackpadScroll),
            row("ズーム方向を反転", invertZoom),
            caption("ピンチで拡大縮小、2本指のひねりで回転、矢印キーで移動できます。")
        ])

        let buttons = NSStackView(views: [remove, NSView(), action])
        buttons.alignment = .centerY
        status.preferredMaxLayoutWidth = Self.width
        status.font = .monospacedDigitSystemFont(ofSize: NSFont.systemFontSize, weight: .medium)
        page(.residents, [
            row("このMacで住民が相談", conversation),
            caption("農村になると住民同士で相談します。オフのときやモデルの取得中も日課は続きます。"),
            divider(),
            row("会話モデル", models),
            caption("", in: detail),
            status, transferBar, verifyBar, buttons
        ])

        page(.saver, [
            row("今の景色を自動反映", feed),
            caption("", in: feedHint),
            divider(),
            row("別のウインドウで確認", inspectSaver),
            caption("プレビューを開いても、Macのスクリーンセーバー設定は変わりません。")
        ])

        page(.external, [
            row("操作権限", access),
            caption("このMacのCLIとMCPに許可する操作です。里山の起動時は毎回「切」に戻ります。"),
            caption(accessWarning),
            divider(),
            row("MCPで接続", copyCommand)
        ])
    }

    @objc func apply(_ sender: NSControl) {
        guard sender.isEnabled, !sender.isHidden,
              let page = shortcuts.first(where: { $0.value.contains(sender) })?.key else { return }
        if page != pane { select(page) }
        didApply?(sender)
    }

    func update(_ state: SettingsValues) {
        inspectSaver.bezelStyle = state.solid ? .push : .glass
        copyCommand.bezelStyle = state.solid ? .push : .glass
        mute.state = state.muted ? .on : .off
        motion.state = state.motion ? .on : .off
        motion.isEnabled = !state.systemMotion
        motionHint.stringValue = state.systemMotion ? "Macの設定で視差効果を減らしています。"
            : "視点の移動を抑えます。スクリーンセーバーにも反映します。"
        motion.setAccessibilityHelp(motionHint.stringValue)
        trackpadScroll.selectItem(at: state.pan ? 0 : 1)
        invertZoom.state = state.invert ? .on : .off
        feed.state = state.feed ? .on : .off
        feed.isEnabled = state.editable
        feedHint.stringValue = state.replay ? "過去再生中は共有する景色を変更できません。"
            : state.creation ? "新しい世界を作っている間は共有する景色を変更できません。"
            : state.readonly ? "世界を読み込めないため共有する景色を変更できません。"
            : "オフにすると共有した景色を削除し、内蔵の景色に戻ります。"
        feed.setAccessibilityHelp(feedHint.stringValue)
        access.selectItem(at: state.access)

        conversation.state = state.chat ? .on : .off
        conversation.isEnabled = state.editable
        models.selectItem(at: state.model.rawValue)
        models.isEnabled = state.editable
        showModel(state)
        fitPage()
    }

    private func showModel(_ state: SettingsValues) {
        let choice = state.model
        let left = max(0, choice.bytes - Int64(state.partial))
        let remaining = left < 10_000_000 ? "10 MB未満" : String(format: "%.2f GB", Double(left)/1e9)
        transferBar.isHidden = !state.busy || state.verifying
        verifyBar.isHidden = !state.busy || !state.verifying
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0
            context.allowsImplicitAnimation = false
            (state.verifying ? verifyBar : transferBar).doubleValue = state.fraction
        }

        if state.ready { detail.stringValue = "このMacだけで推論します。会話を切ってもモデルは残ります。" }
        else if state.busy && state.verifying { detail.stringValue = "モデルの内容を確認しています。" }
        else if state.repairing && !state.busy { detail.stringValue = "新しいファイルを照合してから、古いファイルを置き換えます。" }
        else if state.partial > 0 { detail.stringValue = choice.source + (left == 0 ? " · 照合待ち" : " · 残り " + remaining) }
        else if state.installed && !state.repairing { detail.stringValue = "保存済み · " + choice.source }
        else { detail.stringValue = (state.repairing ? "再取得先　" : "初回に自動取得　") + choice.source }
        models.setAccessibilityHelp(detail.stringValue)

        if state.replay { status.stringValue = "過去再生中は停止" }
        else if state.creation { status.stringValue = "新しい世界を作っている間は会話を停止しています" }
        else if state.readonly { status.stringValue = "世界を読み込めないため会話を停止しています" }
        else if state.busy {
            status.stringValue = state.message + String(format: "   %.2f / %@", state.fraction * Double(choice.bytes) / 1e9, choice.size)
        } else if state.talking { status.stringValue = state.prefixReady ? "端末内で相談中" : "このMacで会話の準備中" }
        else if !state.message.isEmpty { status.stringValue = state.message }
        else if state.partial > 0 { status.stringValue = "取得を中断しました。次回は続きから取得します。" }
        else { status.stringValue = state.chat ? "準備中" : "会話は切です" }

        action.isHidden = state.ready
        action.title = state.busy ? (state.verifying ? "確認を中止" : "取得を中断")
            : state.chat ? (state.repairing ? "再取得" : "再試行") : state.partial > 0 ? "取得を再開" : "会話を入れる"
        action.isEnabled = state.editable && !state.ready
        action.bezelStyle = state.busy || state.solid ? .push : .glass
        action.tintProminence = state.busy ? .automatic : .primary
        remove.isEnabled = state.editable && !state.busy && (state.installed || state.partial > 0)
        remove.title = state.chat ? "会話を切りモデルを削除" : "モデルを削除"
        remove.isHidden = state.busy
        action.setAccessibilityLabel(action.title)
        remove.setAccessibilityLabel(remove.title)
    }
}

final class Preferences: SettingsPanel {
    unowned let game: Game
    var preview: SaverPreview?

    init(_ game: Game) {
        self.game = game
        super.init(agentModes: game.agentModes)
        didApply = { [weak self] in self?.commit($0) }
    }

    private func commit(_ sender: NSControl) {
        if sender === models { game.chooseModel(ResidentModel.allCases[models.indexOfSelectedItem]) }
        else if sender === trackpadScroll {
            game.trackpadScrollPans = trackpadScroll.indexOfSelectedItem == 0
            if !game.testing { UserDefaults.standard.set(game.trackpadScrollPans, forKey: "satoyama-trackpad-pan") }
        } else if sender === invertZoom {
            game.invertZoom = invertZoom.state == .on
            if !game.testing { UserDefaults.standard.set(game.invertZoom, forKey: "satoyama-invert-zoom") }
        } else if sender === remove {
            // A background state change must never delete a different selection.
            if !game.readonly && game.residentChoice.rawValue == models.indexOfSelectedItem { game.removeModel() }
        }
        else if sender === action {
            if game.probeTask != nil || !game.useTalk { game.toggleTalk() }
            else { game.retryModel() }
        } else if sender === access { game.command(30 + access.indexOfSelectedItem) }
        else if sender === inspectSaver { previewSaver() }
        else if sender === feed { game.command(feed.state == .on ? 37 : 38) }
        else { game.command(sender.tag) }
        sync()
    }

    func sync() {
        let choice = game.residentChoice
        let installed = FileManager.default.fileExists(atPath: choice.file(game.modelFolder).path)
        update(SettingsValues(
            muted: game.sound.muted, motion: game.reduceMotion, systemMotion: game.systemReducesMotion,
            solid: NSWorkspace.shared.accessibilityDisplayShouldReduceTransparency || NSWorkspace.shared.accessibilityDisplayShouldIncreaseContrast,
            pan: game.trackpadScrollPans, invert: game.invertZoom,
            feed: game.sceneryFeed.enabled, access: game.agentMode,
            replay: game.replay != nil, creation: game.creation != nil, readonly: game.readonly,
            chat: game.useTalk, model: choice, ready: game.modelReady, installed: installed,
            partial: game.partialBytes, busy: game.probeTask != nil, verifying: game.verifying,
            repairing: game.modelRecovery.damaged || game.modelRecovery.repairing,
            fraction: game.modelFraction, message: game.modelStatus, talking: game.talkTask != nil,
            prefixReady: game.prefixReady))
    }

    func show() {
        sync()
        window.makeKeyAndOrderFront(nil)
    }
}
