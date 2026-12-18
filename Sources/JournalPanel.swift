import AppKit

/// Interactive row button representing a single `JournalEntry`, keyed strictly by `News.number`.
final class JournalRowButton: NSButton {
    private(set) var eventNumber: Int = -1
    private(set) var entry: JournalEntry?
    private let metaLabel = NSTextField(labelWithString: "")
    private let badgeLabel = NSTextField(labelWithString: "")
    private let titleLabel = NSTextField(wrappingLabelWithString: "")

    override var isFlipped: Bool { true }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        isBordered = false
        title = ""
        wantsLayer = true
        layer?.cornerRadius = 10

        metaLabel.font = .monospacedDigitSystemFont(ofSize: 11.5, weight: .medium)
        metaLabel.lineBreakMode = .byTruncatingTail
        metaLabel.maximumNumberOfLines = 1
        metaLabel.isSelectable = false

        badgeLabel.font = .systemFont(ofSize: 10.5, weight: .semibold)
        badgeLabel.alignment = .right
        badgeLabel.lineBreakMode = .byTruncatingTail
        badgeLabel.maximumNumberOfLines = 1
        badgeLabel.isSelectable = false

        titleLabel.font = .systemFont(ofSize: 13.5, weight: .medium)
        titleLabel.lineBreakMode = .byWordWrapping
        titleLabel.maximumNumberOfLines = 2
        titleLabel.isSelectable = false

        for label in [metaLabel, badgeLabel, titleLabel] {
            addSubview(label)
        }
    }

    required init?(coder: NSCoder) { fatalError() }

    // Ensure clicks anywhere on the row hit this button directly rather than child labels.
    override func hitTest(_ point: NSPoint) -> NSView? {
        guard !isHidden, bounds.contains(point) else { return nil }
        return self
    }

    func configure(
        entry: JournalEntry,
        selected: Bool,
        replaying: Bool,
        loading: Bool,
        highContrast: Bool,
        width: CGFloat
    ) -> CGFloat {
        self.entry = entry
        self.eventNumber = entry.number

        let replayable = entry.replayability.isReplayable
        let primaryAlpha: CGFloat = replayable ? 1.0 : (highContrast ? 0.80 : 0.60)
        let secondaryAlpha: CGFloat = replayable ? (highContrast ? 0.94 : 0.76) : (highContrast ? 0.72 : 0.50)

        metaLabel.textColor = NSColor.white.withAlphaComponent(secondaryAlpha)
        titleLabel.textColor = NSColor.white.withAlphaComponent(primaryAlpha)

        var meta = "\(entry.stampLabel)　\(entry.categoryName)"
        if entry.sameTickCount > 1 {
            meta += "・同時刻\(entry.sameTickCount)件"
        }
        metaLabel.stringValue = meta
        titleLabel.stringValue = entry.title

        var badges = [String]()
        if loading {
            badges.append("移動中…")
        } else if replaying {
            badges.append("表示中")
        }
        if entry.isReturnHeadline {
            badges.append("見出し")
        } else if entry.isMilestone {
            badges.append("節目")
        }
        if let unreplayable = entry.replayability.badgeText {
            badges.append(unreplayable)
        }
        let badgeText = badges.joined(separator: "・")
        badgeLabel.stringValue = badgeText
        badgeLabel.isHidden = badgeText.isEmpty
        if loading || replaying {
            badgeLabel.textColor = NSColor.systemCyan
        } else if entry.isReturnHeadline {
            badgeLabel.textColor = NSColor.systemYellow
        } else if !replayable {
            badgeLabel.textColor = NSColor.systemOrange
        } else {
            badgeLabel.textColor = NSColor.white.withAlphaComponent(highContrast ? 0.92 : 0.74)
        }

        let insetX: CGFloat = 10
        let insetY: CGFloat = 7
        let innerW = max(120, width - insetX * 2)
        let badgeW: CGFloat = badgeLabel.isHidden ? 0 : min(124, ceil(badgeLabel.intrinsicContentSize.width) + 4)
        let metaW = max(60, innerW - (badgeW > 0 ? badgeW + 6 : 0))

        metaLabel.frame = NSRect(x: insetX, y: insetY, width: metaW, height: 15)
        if !badgeLabel.isHidden {
            badgeLabel.frame = NSRect(x: width - insetX - badgeW, y: insetY, width: badgeW, height: 15)
        }

        let titleSize = titleLabel.cell!.cellSize(forBounds: NSRect(x: 0, y: 0, width: innerW, height: 48))
        let titleH = min(38, max(18, ceil(titleSize.height) + 1))
        titleLabel.frame = NSRect(x: insetX, y: insetY + 18, width: innerW, height: titleH)

        let totalH = insetY + 18 + titleH + insetY

        // Native Liquid Glass tonal highlight states.
        if loading || replaying {
            layer?.backgroundColor = NSColor.systemBlue.withAlphaComponent(highContrast ? 0.44 : 0.30).cgColor
            layer?.borderColor = NSColor.systemCyan.withAlphaComponent(highContrast ? 0.95 : 0.72).cgColor
            layer?.borderWidth = highContrast ? 1.5 : 1.0
        } else if selected {
            layer?.backgroundColor = NSColor.white.withAlphaComponent(highContrast ? 0.24 : 0.16).cgColor
            layer?.borderColor = NSColor.white.withAlphaComponent(highContrast ? 0.85 : 0.46).cgColor
            layer?.borderWidth = highContrast ? 1.5 : 1.0
        } else if entry.isReturnHeadline {
            layer?.backgroundColor = NSColor.systemYellow.withAlphaComponent(highContrast ? 0.16 : 0.10).cgColor
            layer?.borderColor = NSColor.systemYellow.withAlphaComponent(highContrast ? 0.55 : 0.32).cgColor
            layer?.borderWidth = 1.0
        } else {
            layer?.backgroundColor = NSColor.white.withAlphaComponent(highContrast ? 0.08 : 0.045).cgColor
            layer?.borderColor = NSColor.white.withAlphaComponent(highContrast ? 0.20 : 0.08).cgColor
            layer?.borderWidth = highContrast ? 0.75 : 0.5
        }

        var accessibility = "\(entry.stampLabel) \(entry.categoryName) \(entry.title)"
        if entry.sameTickCount > 1 { accessibility += " 同時刻\(entry.sameTickCount)件" }
        if !badgeText.isEmpty { accessibility += " \(badgeText)" }
        setAccessibilityLabel(accessibility)
        setAccessibilityValue(loading ? "移動中" : replaying ? "表示中" : selected ? "選択中" : "")
        let help = entry.replayability.explanation ?? "クリックまたはReturnキーでこの時点の村を静止再生します"
        setAccessibilityHelp(help)
        toolTip = help

        return totalH
    }
}

/// Native Liquid Glass interactive Journal (`J`) panel supporting full retained history (up to 200 items),
/// date & kind filtering, IME-safe day/text query, registered viewpoint selection, keyboard navigation,
/// headline milestone highlight, and immediate return to present.
final class JournalPanel: NSView, NSTextFieldDelegate {
    private final class FlippedDocView: NSView {
        override var isFlipped: Bool { true }
    }

    weak var game: Game?

    let titleLabel = NSTextField(labelWithString: "できごと")
    let countLabel = NSTextField(labelWithString: "")
    let returnButton = NSButton()
    let headerDivider = NSBox()

    let statusBanner: NSView = FlippedDocView()
    let statusLabel = NSTextField(wrappingLabelWithString: "")
    let cancelJumpButton = NSButton()
    let lineageActionButton = NSButton()
    private var statusLineageBranchID: Int?

    let headlineBanner: NSView = FlippedDocView()
    let headlineTagLabel = NSTextField(labelWithString: "")
    let headlineTitleLabel = NSTextField(wrappingLabelWithString: "")
    let headlineActionButton = NSButton()

    let scopeButtons: [NSButton] = JournalScope.allCases.map { _ in NSButton() }
    let kindPopup = NSPopUpButton()
    let datePopup = NSPopUpButton()
    let queryField = NSTextField()
    let clearFilterButton = NSButton()
    let cameraPopup = NSPopUpButton()

    let listScroll = NSScrollView()
    private let listDoc = FlippedDocView()
    private var rowPool = [JournalRowButton]()
    private(set) var visibleRowButtons = [JournalRowButton]()

    let emptyLabel = NSTextField(wrappingLabelWithString: "条件に合うできごとはありません")
    let emptyResetButton = NSButton()

    let footerDivider = NSBox()
    let noticeLabel = NSTextField(wrappingLabelWithString: "")
    let hintLabel = NSTextField(labelWithString: "↑↓ 選択　↵ この時へ　T 現在へ　Esc 閉じる")

    private(set) var catalog: JournalCatalog?
    private var datePopupItems = [JournalDateFilter]()
    private var cameraPopupIDs = [UUID?]()
    private var lastCatalogKey = ""
    private var lastRenderKey = ""
    private var lastRowKey = ""
    private var lastKindPopupKey = ""
    private var lastDatePopupKey = ""
    private var lastCameraPopupKey = ""
    private(set) var rowRebuildCount = 0
    private(set) var popupRebuildCount = 0
    private var suppressQuerySync = false

    override var isFlipped: Bool { true }

    override var isHidden: Bool {
        didSet {
            if isHidden, let win = window, win.firstResponder is NSText {
                win.makeFirstResponder(game)
            }
        }
    }

    func prepare(_ game: Game) {
        self.game = game

        titleLabel.font = .systemFont(ofSize: 16, weight: .semibold)
        titleLabel.textColor = .labelColor
        titleLabel.isSelectable = false
        addSubview(titleLabel)

        countLabel.font = .monospacedDigitSystemFont(ofSize: 12.5, weight: .medium)
        countLabel.textColor = NSColor.white.withAlphaComponent(0.76)
        countLabel.isSelectable = false
        addSubview(countLabel)

        returnButton.title = "現在へ"
        returnButton.isBordered = false
        returnButton.wantsLayer = true
        returnButton.layer?.cornerRadius = 12
        returnButton.contentTintColor = .white
        returnButton.font = .systemFont(ofSize: 12.5, weight: .semibold)
        returnButton.image = NSImage(systemSymbolName: "forward.end.fill", accessibilityDescription: "現在へ戻る")
        returnButton.imagePosition = .imageLeading
        returnButton.imageHugsTitle = true
        returnButton.target = self
        returnButton.action = #selector(pressedReturnToPresent)
        returnButton.setAccessibilityLabel("現在へ戻る")
        returnButton.toolTip = "過去再生を終了し、元の現在へ戻ります（T）"
        addSubview(returnButton)

        for div in [headerDivider, footerDivider] {
            div.boxType = .separator
            addSubview(div)
        }

        // Active replay / loading status strip
        statusBanner.wantsLayer = true
        statusBanner.layer?.cornerRadius = 10
        statusLabel.font = .monospacedDigitSystemFont(ofSize: 12, weight: .medium)
        statusLabel.textColor = .labelColor
        statusLabel.maximumNumberOfLines = 2
        statusLabel.lineBreakMode = .byWordWrapping
        statusLabel.isSelectable = false
        cancelJumpButton.title = "中止"
        cancelJumpButton.bezelStyle = .rounded
        cancelJumpButton.controlSize = .small
        cancelJumpButton.target = self
        cancelJumpButton.action = #selector(pressedCancelJump)
        cancelJumpButton.setAccessibilityLabel("過去への移動を中止")
        cancelJumpButton.toolTip = "進行中の移動を中止します"
        lineageActionButton.title = "系統樹で比較"
        lineageActionButton.bezelStyle = .rounded
        lineageActionButton.controlSize = .small
        lineageActionButton.target = self
        lineageActionButton.action = #selector(pressedOpenLineageFromJournal)
        lineageActionButton.setAccessibilityLabel("系統樹で分岐当時を確認")
        lineageActionButton.toolTip = "この分岐に対応する系統を系統樹（Y）で開きます"
        statusBanner.addSubview(statusLabel)
        statusBanner.addSubview(cancelJumpButton)
        statusBanner.addSubview(lineageActionButton)
        addSubview(statusBanner)

        // Return headline milestone highlight card
        headlineBanner.wantsLayer = true
        headlineBanner.layer?.cornerRadius = 10
        headlineTagLabel.font = .systemFont(ofSize: 11, weight: .semibold)
        headlineTagLabel.textColor = .systemYellow
        headlineTagLabel.isSelectable = false
        headlineTitleLabel.font = .systemFont(ofSize: 13, weight: .semibold)
        headlineTitleLabel.textColor = .labelColor
        headlineTitleLabel.maximumNumberOfLines = 2
        headlineTitleLabel.lineBreakMode = .byWordWrapping
        headlineTitleLabel.isSelectable = false
        headlineActionButton.bezelStyle = .rounded
        headlineActionButton.controlSize = .small
        headlineActionButton.target = self
        headlineActionButton.action = #selector(pressedHeadlineJump)
        headlineActionButton.setAccessibilityLabel("見出しの節目へ移動")
        headlineBanner.addSubview(headlineTagLabel)
        headlineBanner.addSubview(headlineTitleLabel)
        headlineBanner.addSubview(headlineActionButton)
        addSubview(headlineBanner)

        // Scope buttons
        for (idx, scope) in JournalScope.allCases.enumerated() {
            let btn = scopeButtons[idx]
            btn.tag = scope.rawValue
            btn.title = scope.title
            btn.isBordered = false
            btn.wantsLayer = true
            btn.layer?.cornerRadius = 9
            btn.font = .systemFont(ofSize: 12.5, weight: .medium)
            btn.contentTintColor = .white
            btn.target = self
            btn.action = #selector(selectedScope(_:))
            btn.setAccessibilityLabel("表示範囲 \(scope.title)")
            addSubview(btn)
        }

        // Kind & date popups
        kindPopup.controlSize = .small
        kindPopup.font = .systemFont(ofSize: 12)
        kindPopup.target = self
        kindPopup.action = #selector(selectedKind(_:))
        kindPopup.setAccessibilityLabel("できごとの種類で絞り込み")
        kindPopup.toolTip = "種類で絞り込む"
        addSubview(kindPopup)

        datePopup.controlSize = .small
        datePopup.font = .systemFont(ofSize: 12)
        datePopup.target = self
        datePopup.action = #selector(selectedDate(_:))
        datePopup.setAccessibilityLabel("時期で絞り込み")
        datePopup.toolTip = "期間・年目で絞り込む"
        addSubview(datePopup)

        // Day / keyword query field (IME-safe)
        queryField.controlSize = .small
        queryField.font = .systemFont(ofSize: 12)
        queryField.placeholderString = "日(例:17, 10-50)・語句"
        queryField.isEditable = true
        queryField.isSelectable = true
        queryField.bezelStyle = .roundedBezel
        queryField.focusRingType = .default
        queryField.delegate = self
        queryField.setAccessibilityLabel("日付や語句で絞り込み")
        queryField.toolTip = "「17」「10-50」「ビル」などで絞り込み（変換中はショートカット無効）"
        addSubview(queryField)

        clearFilterButton.title = "解除"
        clearFilterButton.bezelStyle = .rounded
        clearFilterButton.controlSize = .small
        clearFilterButton.target = self
        clearFilterButton.action = #selector(pressedClearFilters)
        clearFilterButton.setAccessibilityLabel("絞り込みを解除")
        clearFilterButton.toolTip = "すべての絞り込みを解除"
        addSubview(clearFilterButton)

        // Viewpoint framing selector (current camera or registered viewpoints)
        cameraPopup.controlSize = .small
        cameraPopup.font = .systemFont(ofSize: 12)
        cameraPopup.target = self
        cameraPopup.action = #selector(selectedCamera(_:))
        cameraPopup.setAccessibilityLabel("再生時の視点")
        cameraPopup.toolTip = "再生するときのカメラ（今の視点のまま、または登録した視点）"
        addSubview(cameraPopup)

        // Scrollable event list
        listScroll.drawsBackground = false
        listScroll.borderType = .noBorder
        listScroll.hasVerticalScroller = true
        listScroll.autohidesScrollers = true
        listScroll.documentView = listDoc
        addSubview(listScroll)

        emptyLabel.font = .systemFont(ofSize: 13)
        emptyLabel.textColor = NSColor.white.withAlphaComponent(0.74)
        emptyLabel.alignment = .center
        emptyLabel.isSelectable = false
        emptyResetButton.title = "絞り込みを解除"
        emptyResetButton.bezelStyle = .rounded
        emptyResetButton.controlSize = .small
        emptyResetButton.target = self
        emptyResetButton.action = #selector(pressedClearFilters)
        emptyResetButton.setAccessibilityLabel("絞り込みを解除してすべて表示")
        addSubview(emptyLabel)
        addSubview(emptyResetButton)

        noticeLabel.font = .systemFont(ofSize: 11.5)
        noticeLabel.textColor = NSColor.white.withAlphaComponent(0.76)
        noticeLabel.maximumNumberOfLines = 2
        noticeLabel.lineBreakMode = .byWordWrapping
        noticeLabel.isSelectable = false
        addSubview(noticeLabel)

        hintLabel.font = .systemFont(ofSize: 11)
        hintLabel.textColor = NSColor.white.withAlphaComponent(0.68)
        hintLabel.lineBreakMode = .byTruncatingTail
        hintLabel.isSelectable = false
        addSubview(hintLabel)

        setAccessibilityLabel("できごとの一覧")
    }

    func resetForWorldChange() {
        suppressQuerySync = true
        queryField.stringValue = ""
        suppressQuerySync = false
        lastCatalogKey = ""
        lastRenderKey = ""
        lastRowKey = ""
        lastKindPopupKey = ""
        lastDatePopupKey = ""
        lastCameraPopupKey = ""
        catalog = nil
        scrollListToTop()
    }

    private func scrollListToTop() {
        listScroll.contentView.scroll(to: .zero)
        listScroll.reflectScrolledClipView(listScroll.contentView)
    }

    func rowButton(forEventNumber number: Int) -> JournalRowButton? {
        visibleRowButtons.first { $0.eventNumber == number }
    }

    private func computeStatusText(_ game: Game, _ cat: JournalCatalog) -> String {
        if let pending = game.pendingMoment {
            return "過去へ移動中…  \(pending.job.date.isEmpty ? pending.request.label : pending.job.date)"
        }
        if let active = game.activeMoment {
            let sameTick = game.archive.history.filter { $0.tick == active.tick && $0.tick <= cat.horizonTick }.count
            let suffix = sameTick > 1 ? "（同時刻\(sameTick)件）" : ""
            return "過去を静止中　\(active.label)\(suffix)"
        }
        return "過去を表示中　\(game.world.day)日目 \(game.world.clockLabel)（この時点まで表示）"
    }

    func update(_ game: Game, available: NSRect, scale: CGFloat) {
        self.game = game

        // Resolve bookmark selection strictly by stable UUID; fall back to current camera only if deleted.
        if let bmID = game.journalCameraBookmarkID,
           !game.viewpoints.bookmarks.contains(where: { $0.id == bmID }) {
            game.journalCameraBookmarkID = nil
        }

        let inPast = game.replay != nil || game.pendingMoment != nil
        let horizon = game.journalHorizonTick
        let atLiveHorizon = horizon >= game.archive.world.tick
        let needsDayKey: Bool = {
            switch game.journalFilter.date {
            case .last7Days, .last30Days, .last365Days: return true
            case .all, .year: return false
            }
        }()
        let lastVisibleNum: Int = atLiveHorizon
            ? (game.archive.history.last?.number ?? 0)
            : (game.archive.history.last(where: { $0.tick <= horizon })?.number ?? 0)
        let firstVisibleNum = game.archive.history.first?.number ?? 0
        let dayKey = needsDayKey ? (atLiveHorizon ? game.archive.world.day : game.world.day) : 0
        let catalogKey = [
            game.archive.id.uuidString,
            "\(atLiveHorizon ? game.archive.serial : 0)",
            "\(firstVisibleNum)",
            "\(lastVisibleNum)",
            "\(atLiveHorizon)",
            "\(game.archive.migration?.world.tick ?? -1)",
            "\(dayKey)",
            "\(game.journalFilter.scope.rawValue)",
            "\(game.journalFilter.category ?? -1)",
            "\(game.journalFilter.date)",
            game.journalFilter.query,
            "\(game.journalHeadline?.title ?? ""):\(game.journalHeadline?.eventNumber ?? -1)"
        ].joined(separator: "|")

        let cat: JournalCatalog
        if catalogKey == lastCatalogKey, let existing = self.catalog {
            cat = existing
        } else {
            cat = game.currentJournalCatalog()
            self.catalog = cat
            lastCatalogKey = catalogKey
        }

        // Keep selection pointing at a valid entry by News.number.
        if let selected = game.journalSelectedEvent,
           !cat.entries.contains(where: { $0.number == selected }) {
            game.journalSelectedEvent = cat.entries.first?.number
        } else if game.journalSelectedEvent == nil {
            if let activeNum = game.activeMoment?.origin.journalEventNumber,
               cat.entries.contains(where: { $0.number == activeNum }) {
                game.journalSelectedEvent = activeNum
            } else {
                game.journalSelectedEvent = cat.entries.first?.number
            }
        }

        let highContrast = NSWorkspace.shared.accessibilityDisplayShouldIncreaseContrast
        let bookmarkKey = game.viewpoints.bookmarks.map { "\($0.id.uuidString):\($0.name)" }.joined(separator: "|")
        let pendingNumber = game.pendingMoment?.request.origin.journalEventNumber ?? -1
        let activeNumber = game.activeMoment?.origin.journalEventNumber ?? -1
        let activeLabel = game.activeMoment?.label ?? ""
        let pendingLabel = game.pendingMoment?.job.date ?? ""
        let resolvedLineage = game.resolvedBranchForActiveJournalMoment()
        let resolvedLineageID = resolvedLineage?.id ?? -1
        let renderKey = [
            catalogKey,
            "\(game.journalSelectedEvent ?? -1)",
            "\(activeNumber):\(activeLabel)",
            "\(pendingNumber):\(pendingLabel)",
            "\(resolvedLineageID)",
            "\(inPast)",
            "\(game.journalCameraBookmarkID?.uuidString ?? "")",
            bookmarkKey,
            "\(highContrast)",
            "\(Int(available.width))x\(Int(available.height)):\(Int(scale * 100))"
        ].joined(separator: "|")

        if renderKey == lastRenderKey {
            // Fast path: during live or T playback when list/layout did not change,
            // only refresh the 1-line replay status clock if in T scrubbing mode.
            if inPast && game.activeMoment == nil && game.pendingMoment == nil {
                let liveStatus = computeStatusText(game, cat)
                if statusLabel.stringValue != liveStatus {
                    statusLabel.stringValue = liveStatus
                }
            }
            return
        }
        lastRenderKey = renderKey

        let savedScrollOrigin = listScroll.contentView.bounds.origin

        let panelW: CGFloat = 396
        let inset: CGFloat = 15
        let span = panelW - inset * 2
        var y: CGFloat = 14

        // 1. Header row (leaving 38pt on right for Game's shared close button `buttons[41]`)
        titleLabel.frame = NSRect(x: inset, y: y, width: 84, height: 22)
        let countText: String
        if cat.entries.count == cat.totalVisibleCount {
            countText = "\(cat.totalVisibleCount)件"
        } else {
            countText = "\(cat.entries.count) / \(cat.totalVisibleCount)件"
        }
        countLabel.stringValue = countText
        countLabel.textColor = NSColor.white.withAlphaComponent(highContrast ? 0.94 : 0.76)
        countLabel.frame = NSRect(x: inset + 84, y: y + 3, width: 92, height: 18)

        returnButton.isHidden = !inPast
        if inPast {
            returnButton.layer?.backgroundColor = NSColor.systemBlue.withAlphaComponent(highContrast ? 0.92 : 0.78).cgColor
            returnButton.layer?.borderColor = NSColor.white.withAlphaComponent(highContrast ? 0.85 : 0.25).cgColor
            returnButton.layer?.borderWidth = highContrast ? 1.2 : 0.5
            let retW: CGFloat = 86
            returnButton.frame = NSRect(x: panelW - 44 - retW, y: y - 2, width: retW, height: 26)
        }
        y += 30

        headerDivider.frame = NSRect(x: inset, y: y, width: span, height: 1)
        y += 9

        // 2. Active replay / loading status strip
        statusBanner.isHidden = !inPast
        if inPast {
            let isLoading = game.pendingMoment != nil
            cancelJumpButton.isHidden = !isLoading
            let linkedBranch = isLoading ? nil : resolvedLineage
            statusLineageBranchID = linkedBranch?.id
            lineageActionButton.isHidden = linkedBranch == nil
            if let linked = linkedBranch {
                let isFish = (linked.kind ?? .butterfly) == .fish
                let ready = !isFish && LineageComparison.evaluate(in: game.world, branchID: linked.id).isReady
                lineageActionButton.title = isFish ? "水中観察（Y）" : (ready ? "系統樹で比較（Y）" : "系統樹（Y）")
                lineageActionButton.toolTip = isFish
                    ? "小魚「\(linked.name)」を系統樹（Y）で開き、分岐日の水中を観察します"
                    : "蝶「\(linked.name)」を系統樹（Y）で開きます"
            }
            let text = computeStatusText(game, cat)
            statusLabel.stringValue = text
            let actionW: CGFloat = isLoading ? 56 : (linkedBranch != nil ? 114 : 0)
            let labelW = span - 20 - (actionW > 0 ? actionW + 8 : 0)
            let h = min(36, max(18, ceil(statusLabel.cell!.cellSize(forBounds: NSRect(x: 0, y: 0, width: labelW, height: 48)).height) + 1))
            let bannerH = max(32, h + 14)
            statusBanner.frame = NSRect(x: inset, y: y, width: span, height: bannerH)
            statusBanner.layer?.backgroundColor = NSColor.systemBlue.withAlphaComponent(highContrast ? 0.34 : 0.22).cgColor
            statusBanner.layer?.borderColor = NSColor.systemCyan.withAlphaComponent(highContrast ? 0.85 : 0.45).cgColor
            statusBanner.layer?.borderWidth = highContrast ? 1.2 : 0.8
            statusLabel.frame = NSRect(x: 10, y: (bannerH - h) * 0.5, width: labelW, height: h)
            if isLoading {
                cancelJumpButton.frame = NSRect(x: span - 10 - actionW, y: (bannerH - 22) * 0.5, width: actionW, height: 22)
            } else if linkedBranch != nil {
                lineageActionButton.frame = NSRect(x: span - 10 - actionW, y: (bannerH - 22) * 0.5, width: actionW, height: 22)
            }
            y += bannerH + 8
        } else {
            statusLineageBranchID = nil
        }

        // 3. Return headline milestone highlight card
        if let hl = cat.visibleHeadline {
            headlineBanner.isHidden = false
            headlineTagLabel.stringValue = "見出しの節目（\(hl.gapLabel)）"
            let dayPrefix = hl.day.map { "\($0)日目　" } ?? ""
            headlineTitleLabel.stringValue = dayPrefix + hl.title

            let actionTitle: String
            let actionEnabled: Bool
            switch hl {
            case .recorded(_, _, _, _, _, let replayability):
                if replayability.isReplayable {
                    actionTitle = "この時へ"
                    actionEnabled = true
                } else {
                    actionTitle = "再生不可"
                    actionEnabled = false
                }
            case .evicted:
                actionTitle = "一覧外"
                actionEnabled = false
            }
            headlineActionButton.title = actionTitle
            headlineActionButton.isEnabled = actionEnabled

            let btnW: CGFloat = 76
            let textW = span - 20 - btnW - 8
            let titleH = min(36, max(18, ceil(headlineTitleLabel.cell!.cellSize(forBounds: NSRect(x: 0, y: 0, width: textW, height: 48)).height) + 1))
            let bannerH = 8 + 14 + 3 + titleH + 8
            headlineBanner.frame = NSRect(x: inset, y: y, width: span, height: bannerH)
            headlineBanner.layer?.backgroundColor = NSColor.systemYellow.withAlphaComponent(highContrast ? 0.22 : 0.13).cgColor
            headlineBanner.layer?.borderColor = NSColor.systemYellow.withAlphaComponent(highContrast ? 0.72 : 0.40).cgColor
            headlineBanner.layer?.borderWidth = highContrast ? 1.2 : 0.8
            headlineTagLabel.frame = NSRect(x: 10, y: 7, width: textW, height: 14)
            headlineTitleLabel.frame = NSRect(x: 10, y: 24, width: textW, height: titleH)
            headlineActionButton.frame = NSRect(x: span - 10 - btnW, y: (bannerH - 22) * 0.5, width: btnW, height: 22)
            y += bannerH + 8
        } else {
            headlineBanner.isHidden = true
        }

        // 4. Scope pills
        let scopeGap: CGFloat = 6
        let scopeW = floor((span - scopeGap * 2) / 3)
        for (idx, scope) in JournalScope.allCases.enumerated() {
            let btn = scopeButtons[idx]
            let active = game.journalFilter.scope == scope
            let suffix: String
            switch scope {
            case .all: suffix = "(\(cat.totalVisibleCount))"
            case .milestones: suffix = "(\(cat.milestoneVisibleCount))"
            case .recent12: suffix = ""
            }
            btn.title = suffix.isEmpty ? scope.title : "\(scope.title) \(suffix)"
            btn.font = .systemFont(ofSize: 12, weight: active ? .semibold : .regular)
            btn.layer?.backgroundColor = (active
                ? NSColor.white.withAlphaComponent(highContrast ? 0.30 : 0.20)
                : NSColor.white.withAlphaComponent(highContrast ? 0.10 : 0.06)).cgColor
            btn.layer?.borderColor = (active
                ? NSColor.white.withAlphaComponent(highContrast ? 0.88 : 0.50)
                : NSColor.white.withAlphaComponent(highContrast ? 0.25 : 0.10)).cgColor
            btn.layer?.borderWidth = active ? (highContrast ? 1.4 : 1.0) : 0.6
            btn.setAccessibilityValue(active ? "選択中" : "未選択")
            btn.frame = NSRect(x: inset + CGFloat(idx) * (scopeW + scopeGap), y: y, width: scopeW, height: 26)
        }
        y += 32

        // 5. Category + Period popups (rebuilt only when their own items/selection change)
        rebuildKindPopup(cat: cat, selectedCategory: game.journalFilter.category)
        rebuildDatePopup(cat: cat, selectedDate: game.journalFilter.date)
        let popupGap: CGFloat = 8
        let halfW = floor((span - popupGap) * 0.5)
        kindPopup.frame = NSRect(x: inset, y: y, width: halfW, height: 24)
        datePopup.frame = NSRect(x: inset + halfW + popupGap, y: y, width: span - halfW - popupGap, height: 24)
        y += 30

        // 6. Query field + Camera viewpoint popup (never disturb active editor / IME!)
        if !suppressQuerySync && queryField.currentEditor() == nil && queryField.stringValue != game.journalFilter.query {
            suppressQuerySync = true
            queryField.stringValue = game.journalFilter.query
            suppressQuerySync = false
        }
        rebuildCameraPopup(game: game)
        let showClear = !game.journalFilter.isDefault
        clearFilterButton.isHidden = !showClear
        let clearW: CGFloat = showClear ? 46 : 0
        let clearGap: CGFloat = showClear ? 5 : 0
        let cameraW: CGFloat = 152
        let queryW = max(100, span - cameraW - 8 - clearW - clearGap)
        queryField.frame = NSRect(x: inset, y: y, width: queryW, height: 24)
        if showClear {
            clearFilterButton.frame = NSRect(x: inset + queryW + clearGap, y: y + 1, width: clearW, height: 22)
        }
        cameraPopup.frame = NSRect(x: inset + span - cameraW, y: y, width: cameraW, height: 24)
        y += 32

        // 7. Compute footer height first so scroll view fits strictly within available bounds
        var notices = [String]()
        if cat.evictedCount > 0 {
            notices.append("古い\(cat.evictedCount)件は履歴上限（200件）により一覧外です")
        } else if cat.hasEarlierEvicted {
            notices.append("さらに古い記録は履歴上限（200件）により一覧外です")
        }
        if let mDay = cat.migrationBoundaryDay,
           cat.entries.contains(where: { !$0.replayability.isReplayable }) {
            notices.append("旧版移行前（\(mDay)日目以前）は再生不可です")
        }
        let noticeText = notices.joined(separator: " / ")
        noticeLabel.isHidden = noticeText.isEmpty
        var footerH: CGFloat = 10 + 16 + 10 // divider + hint + bottom pad
        var noticeH: CGFloat = 0
        if !noticeText.isEmpty {
            noticeLabel.stringValue = noticeText
            noticeLabel.textColor = NSColor.white.withAlphaComponent(highContrast ? 0.92 : 0.74)
            noticeH = ceil(noticeLabel.cell!.cellSize(forBounds: NSRect(x: 0, y: 0, width: span, height: 60)).height) + 2
            footerH += noticeH + 4
        }

        // Compute row heights (only rebuild rows when row content/selection/style actually changed)
        let listW = span
        let rowContentW = listW - 14 // leave room for overlay scroller
        let rowKey = [
            catalogKey,
            "\(game.journalSelectedEvent ?? -1)",
            "\(activeNumber)",
            "\(pendingNumber)",
            "\(inPast)",
            "\(highContrast)"
        ].joined(separator: "|")

        var docY: CGFloat
        if rowKey == lastRowKey {
            docY = visibleRowButtons.last.map { $0.frame.maxY + 6 } ?? 2
        } else {
            lastRowKey = rowKey
            rowRebuildCount += 1
            docY = 2
            let rowGap: CGFloat = 6

            if cat.entries.isEmpty {
                for r in rowPool { r.isHidden = true }
                visibleRowButtons = []
            } else {
                while rowPool.count < cat.entries.count {
                    let row = JournalRowButton(frame: .zero)
                    row.target = self
                    row.action = #selector(pressedRow(_:))
                    listDoc.addSubview(row)
                    rowPool.append(row)
                }
                var activeRows = [JournalRowButton]()
                activeRows.reserveCapacity(cat.entries.count)
                for (i, entry) in cat.entries.enumerated() {
                    let row = rowPool[i]
                    row.isHidden = false
                    let isSelected = game.journalSelectedEvent == entry.number
                    let isLoading = pendingNumber == entry.number
                    let isReplaying = !isLoading && activeNumber == entry.number && game.replay != nil
                    let h = row.configure(
                        entry: entry,
                        selected: isSelected,
                        replaying: isReplaying,
                        loading: isLoading,
                        highContrast: highContrast,
                        width: rowContentW
                    )
                    row.frame = NSRect(x: 0, y: docY, width: rowContentW, height: h)
                    docY += h + rowGap
                    activeRows.append(row)
                }
                for i in cat.entries.count..<rowPool.count {
                    rowPool[i].isHidden = true
                }
                visibleRowButtons = activeRows
            }
        }

        let desiredListH: CGFloat = cat.entries.isEmpty ? 92 : min(390, max(120, docY + 4))
        let maxContentH = max(280, available.height / max(0.5, scale))
        let availableListH = max(92, maxContentH - y - footerH)
        let listH = min(desiredListH, availableListH)

        listScroll.isHidden = cat.entries.isEmpty
        emptyLabel.isHidden = !cat.entries.isEmpty
        emptyResetButton.isHidden = !cat.entries.isEmpty || game.journalFilter.isDefault

        if cat.entries.isEmpty {
            emptyLabel.frame = NSRect(x: inset, y: y + 18, width: span, height: 22)
            if !emptyResetButton.isHidden {
                emptyResetButton.frame = NSRect(x: inset + (span - 132) * 0.5, y: y + 48, width: 132, height: 24)
            }
        } else {
            let docH = max(listH, docY + 4)
            listScroll.frame = NSRect(x: inset, y: y, width: listW, height: listH)
            if listDoc.frame.size != NSSize(width: listW, height: docH) {
                listDoc.frame = NSRect(x: 0, y: 0, width: listW, height: docH)
            }
            let maxScrollY = max(0, docH - listH)
            let clampedY = max(0, min(savedScrollOrigin.y, maxScrollY))
            if abs(listScroll.contentView.bounds.origin.y - clampedY) > 0.5 {
                listScroll.contentView.scroll(to: NSPoint(x: 0, y: clampedY))
                listScroll.reflectScrolledClipView(listScroll.contentView)
            }
        }

        y += listH + 8

        // 8. Footer
        footerDivider.frame = NSRect(x: inset, y: y, width: span, height: 1)
        y += 7
        if !noticeLabel.isHidden {
            noticeLabel.frame = NSRect(x: inset, y: y, width: span, height: noticeH)
            y += noticeH + 4
        }
        hintLabel.textColor = NSColor.white.withAlphaComponent(highContrast ? 0.88 : 0.66)
        hintLabel.frame = NSRect(x: inset, y: y, width: span, height: 15)
        y += 22

        let k = max(0.1, min(scale, available.width / panelW, available.height / y))
        let content = NSSize(width: panelW * k, height: y * k)
        frame = NSRect(
            x: available.maxX - content.width,
            y: available.maxY - content.height,
            width: content.width,
            height: content.height
        )
        bounds = NSRect(x: 0, y: 0, width: panelW, height: y)
    }

    private func rebuildKindPopup(cat: JournalCatalog, selectedCategory: Int?) {
        let countsPart = JournalCatalog.categoryNames.indices.map { "\($0):\(cat.categoryCounts[$0] ?? 0)" }.joined(separator: ",")
        let key = "\(countsPart)|\(selectedCategory ?? -1)"
        if key == lastKindPopupKey { return }
        lastKindPopupKey = key
        popupRebuildCount += 1

        kindPopup.removeAllItems()
        kindPopup.addItem(withTitle: "すべての種類")
        kindPopup.lastItem?.tag = -1
        for idx in JournalCatalog.categoryNames.indices {
            let count = cat.categoryCounts[idx] ?? 0
            if count == 0 && selectedCategory != idx { continue }
            let name = JournalCatalog.categoryNames[idx]
            kindPopup.addItem(withTitle: "\(name)（\(count)）")
            kindPopup.lastItem?.tag = idx
        }
        let targetTag = selectedCategory ?? -1
        if !kindPopup.selectItem(withTag: targetTag) {
            kindPopup.selectItem(at: 0)
        }
    }

    private func rebuildDatePopup(cat: JournalCatalog, selectedDate: JournalDateFilter) {
        var items: [JournalDateFilter] = [.all, .last7Days, .last30Days]
        if cat.horizonDay > 30 {
            items.append(.last365Days)
        }
        for y in cat.availableYears {
            items.append(.year(y))
        }
        if !items.contains(selectedDate) {
            items.append(selectedDate)
        }
        let key = items.map(\.title).joined(separator: ",") + "|\(selectedDate.title)"
        if key == lastDatePopupKey { return }
        lastDatePopupKey = key
        popupRebuildCount += 1

        datePopup.removeAllItems()
        datePopupItems = items
        for (idx, item) in items.enumerated() {
            datePopup.addItem(withTitle: item.title)
            datePopup.lastItem?.tag = idx
        }
        if let selIdx = items.firstIndex(of: selectedDate) {
            datePopup.selectItem(at: selIdx)
        } else {
            datePopup.selectItem(at: 0)
        }
    }

    private func rebuildCameraPopup(game: Game) {
        let bmKey = game.viewpoints.bookmarks.map { "\($0.id.uuidString):\($0.name)" }.joined(separator: ",")
        let key = "\(bmKey)|\(game.journalCameraBookmarkID?.uuidString ?? "")"
        if key == lastCameraPopupKey { return }
        lastCameraPopupKey = key
        popupRebuildCount += 1

        cameraPopup.removeAllItems()
        cameraPopupIDs = [nil]
        cameraPopup.addItem(withTitle: "今の視点のまま")
        cameraPopup.lastItem?.tag = 0
        if game.viewpoints.bookmarks.isEmpty {
            cameraPopup.menu?.addItem(.separator())
            let hint = NSMenuItem(title: "登録視点なし（⌘Dで登録）", action: nil, keyEquivalent: "")
            hint.isEnabled = false
            hint.tag = -2
            cameraPopup.menu?.addItem(hint)
        } else {
            cameraPopup.menu?.addItem(.separator())
            for (idx, bm) in game.viewpoints.bookmarks.enumerated() {
                cameraPopupIDs.append(bm.id)
                cameraPopup.addItem(withTitle: "視点\(idx + 1)：\(bm.name)")
                cameraPopup.lastItem?.tag = cameraPopupIDs.count - 1
            }
        }
        let selectedTag = game.journalCameraBookmarkID.flatMap { id in
            cameraPopupIDs.firstIndex(where: { $0 == id })
        } ?? 0
        if !cameraPopup.selectItem(withTag: selectedTag) {
            cameraPopup.selectItem(at: 0)
        }
    }

    func scrollSelectedRowIntoView(_ eventNumber: Int) {
        guard let row = rowButton(forEventNumber: eventNumber) else { return }
        listDoc.scrollToVisible(row.frame.insetBy(dx: 0, dy: -8))
    }

    // MARK: - Control Actions

    @objc private func pressedReturnToPresent() {
        guard let game else { return }
        game.returnToPresent(keepJournalOpen: true)
        game.window?.makeFirstResponder(game)
    }

    @objc private func pressedCancelJump() {
        guard let game else { return }
        game.cancelMomentJump()
        game.window?.makeFirstResponder(game)
    }

    @objc private func pressedOpenLineageFromJournal() {
        guard let game, let branchID = statusLineageBranchID else { return }
        game.openLineageFromJournal(branchID: branchID, autoCompare: true)
        game.window?.makeFirstResponder(game)
    }

    @objc private func pressedHeadlineJump() {
        guard let game, let hl = catalog?.visibleHeadline else { return }
        guard case .recorded(let eventNum, _, _, _, _, _) = hl else { return }
        // Look up the event from the full unfiltered horizon so the headline jump works even while filtered.
        let full = JournalCatalog.build(
            archive: game.archive,
            horizonTick: game.journalHorizonTick,
            filter: JournalFilter(),
            headline: game.journalHeadline
        )
        if let entry = full.entries.first(where: { $0.number == eventNum }) {
            game.journalSelectedEvent = entry.number
            game.jumpToJournalEntry(entry)
        }
        game.window?.makeFirstResponder(game)
    }

    @objc private func selectedScope(_ sender: NSButton) {
        guard let game, let scope = JournalScope(rawValue: sender.tag) else { return }
        game.journalFilter.scope = scope
        lastRenderKey = ""
        scrollListToTop()
        game.refresh()
        game.window?.makeFirstResponder(game)
    }

    @objc private func selectedKind(_ sender: NSPopUpButton) {
        guard let game else { return }
        let tag = sender.selectedTag()
        game.journalFilter.category = tag >= 0 ? tag : nil
        lastRenderKey = ""
        scrollListToTop()
        game.refresh()
        game.window?.makeFirstResponder(game)
    }

    @objc private func selectedDate(_ sender: NSPopUpButton) {
        guard let game else { return }
        let idx = sender.selectedTag()
        if datePopupItems.indices.contains(idx) {
            game.journalFilter.date = datePopupItems[idx]
        }
        lastRenderKey = ""
        scrollListToTop()
        game.refresh()
        game.window?.makeFirstResponder(game)
    }

    @objc private func selectedCamera(_ sender: NSPopUpButton) {
        guard let game else { return }
        let tag = sender.selectedTag()
        if cameraPopupIDs.indices.contains(tag), let id = cameraPopupIDs[tag] {
            game.journalCameraBookmarkID = id
            if game.replay != nil {
                game.applyMomentCamera(.bookmark(id: id))
            }
        } else {
            game.journalCameraBookmarkID = nil
        }
        lastRenderKey = ""
        game.refresh()
        game.window?.makeFirstResponder(game)
    }

    @objc private func pressedClearFilters() {
        guard let game else { return }
        game.journalFilter.reset()
        suppressQuerySync = true
        queryField.stringValue = ""
        suppressQuerySync = false
        lastRenderKey = ""
        scrollListToTop()
        game.refresh()
        game.window?.makeFirstResponder(game)
    }

    @objc private func pressedRow(_ sender: JournalRowButton) {
        guard let game, let entry = sender.entry else { return }
        game.journalSelectedEvent = entry.number
        game.jumpToJournalEntry(entry)
        game.window?.makeFirstResponder(game)
    }

    // MARK: - NSTextFieldDelegate (Full IME composition safety)

    func controlTextDidChange(_ obj: Notification) {
        guard !suppressQuerySync, let game else { return }
        if let editor = obj.userInfo?["NSFieldEditor"] as? NSTextView, editor.hasMarkedText() {
            return
        }
        game.journalFilter.query = queryField.stringValue
        lastRenderKey = ""
        game.refresh()
    }

    func control(_ control: NSControl, textView: NSTextView, doCommandBy commandSelector: Selector) -> Bool {
        // Never intercept keys while Japanese IME has active marked text!
        if textView.hasMarkedText() {
            return false
        }
        guard let game else { return false }
        if commandSelector == #selector(NSResponder.cancelOperation(_:)) {
            if !queryField.stringValue.isEmpty {
                suppressQuerySync = true
                queryField.stringValue = ""
                suppressQuerySync = false
                game.journalFilter.query = ""
                lastRenderKey = ""
                game.refresh()
            }
            game.window?.makeFirstResponder(game)
            return true
        }
        if commandSelector == #selector(NSResponder.insertNewline(_:)) {
            game.journalFilter.query = queryField.stringValue
            lastRenderKey = ""
            game.refresh()
            game.window?.makeFirstResponder(game)
            game.activateSelectedJournalEntry()
            return true
        }
        if commandSelector == #selector(NSResponder.moveDown(_:)) {
            game.moveJournalSelection(delta: 1)
            return true
        }
        if commandSelector == #selector(NSResponder.moveUp(_:)) {
            game.moveJournalSelection(delta: -1)
            return true
        }
        return false
    }
}

// MARK: - Keyboard Navigation Helpers on Game

extension Game {
    func moveJournalSelection(delta: Int) {
        let cat = currentJournalCatalog()
        guard !cat.entries.isEmpty else { return }
        let nextIdx: Int
        if let current = journalSelectedEvent,
           let idx = cat.entries.firstIndex(where: { $0.number == current }) {
            nextIdx = max(0, min(cat.entries.count - 1, idx + delta))
        } else {
            nextIdx = delta >= 0 ? 0 : cat.entries.count - 1
        }
        let chosen = cat.entries[nextIdx].number
        journalSelectedEvent = chosen
        refresh()
        journalPanel.scrollSelectedRowIntoView(chosen)
    }

    @discardableResult
    func activateSelectedJournalEntry() -> Bool {
        let cat = currentJournalCatalog()
        guard !cat.entries.isEmpty else { return false }
        let target = journalSelectedEvent.flatMap { num in
            cat.entries.first(where: { $0.number == num })
        } ?? cat.entries[0]
        journalSelectedEvent = target.number
        return jumpToJournalEntry(target)
    }

    /// Handle keyboard navigation when the Journal panel is open and text editing is not active.
    /// Returns `true` when the key was handled by the Journal panel.
    func handleJournalKeyDown(_ event: NSEvent) -> Bool {
        guard journal, !journalPanel.isHidden, creation == nil else { return false }
        if event.keyCode == 126 { // Up arrow
            moveJournalSelection(delta: -1)
            return true
        }
        if event.keyCode == 125 { // Down arrow
            moveJournalSelection(delta: 1)
            return true
        }
        let key = event.charactersIgnoringModifiers?.lowercased() ?? ""
        if key == "\r" || event.keyCode == 36 || event.keyCode == 76 {
            activateSelectedJournalEntry()
            return true
        }
        if key == "/" {
            window?.makeFirstResponder(journalPanel.queryField)
            return true
        }
        return false
    }
}
