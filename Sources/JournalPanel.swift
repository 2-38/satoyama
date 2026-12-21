import AppKit

/// The entire row is one action, including the text and icon.
final class JournalRowButton: NSButton {
    private(set) var eventNumber = -1
    private(set) var entry: JournalEntry?
    private let symbol = NSImageView()
    private let meta = NSTextField(labelWithString: "")
    private let badge = NSTextField(labelWithString: "")
    private let summary = NSTextField(wrappingLabelWithString: "")
    private var selected = false
    private var activity = ""

    override var isFlipped: Bool { true }

    override init(frame: NSRect) {
        super.init(frame: frame)
        isBordered = false
        title = ""
        symbol.symbolConfiguration = .init(pointSize: 15, weight: .medium)
        symbol.setAccessibilityElement(false)
        meta.font = .monospacedDigitSystemFont(ofSize: 11.5, weight: .regular)
        meta.textColor = .inspectorCaption
        badge.font = .systemFont(ofSize: 11, weight: .medium)
        badge.alignment = .right
        summary.font = .systemFont(ofSize: 13)
        summary.textColor = .labelColor
        summary.maximumNumberOfLines = 2
        for item in [meta, badge, summary] {
            item.lineBreakMode = .byTruncatingTail
            addSubview(item)
        }
        summary.lineBreakMode = .byWordWrapping
        addSubview(symbol)
    }

    required init?(coder: NSCoder) { fatalError() }

    override func hitTest(_ point: NSPoint) -> NSView? {
        // NSView receives a point in its superview's coordinates, including after a scroll.
        super.hitTest(point) == nil ? nil : self
    }

    override func draw(_ dirtyRect: NSRect) {
        if selected || isHighlighted {
            NSColor.unemphasizedSelectedContentBackgroundColor.setFill()
            NSBezierPath(roundedRect: bounds.insetBy(dx: 0, dy: 1), xRadius: 9, yRadius: 9).fill()
            NSColor.controlAccentColor.setFill()
            NSBezierPath(roundedRect: NSRect(x: 3, y: 11, width: 3, height: bounds.height - 22),
                         xRadius: 1.5, yRadius: 1.5).fill()
        } else {
            NSColor.separatorColor.setFill()
            NSRect(x: 38, y: bounds.maxY - 1, width: bounds.width - 46, height: 1).fill()
        }
        super.draw(dirtyRect)
    }

    func setSelected(_ value: Bool) {
        guard value != selected else { return }
        selected = value
        symbol.contentTintColor = value || !activity.isEmpty ? .controlAccentColor : .secondaryLabelColor
        setAccessibilityValue(activity.isEmpty && selected ? "選択中" : activity)
        needsDisplay = true
    }

    private func symbolName(_ e: JournalEntry, replaying: Bool, loading: Bool) -> String {
        if loading { return "hourglass" }
        if replaying { return "pause.circle.fill" }
        if !e.replayability.isReplayable { return "lock" }
        if e.isReturnHeadline { return "bookmark.fill" }
        switch e.category {
        case 0: return "person.2"
        case 1: return "house"
        case 2: return "exclamationmark.triangle"
        case 3: return "drop"
        case 4: return "hammer"
        case 5: return "heart"
        case 6: return "figure.child"
        case 7: return "leaf"
        case 8: return "bubble.left.and.bubble.right"
        default: return "clock"
        }
    }

    func configure(_ e: JournalEntry, replaying: Bool, loading: Bool, width: CGFloat) -> CGFloat {
        entry = e
        eventNumber = e.number
        activity = loading ? "移動中" : replaying ? "表示中" : ""
        let name = symbolName(e, replaying: replaying, loading: loading)
        symbol.image = NSImage(systemSymbolName: name, accessibilityDescription: nil)
        symbol.contentTintColor = selected || !activity.isEmpty ? .controlAccentColor : .secondaryLabelColor
        let same = e.sameTickCount > 1 ? "・同時刻\(e.sameTickCount)件" : ""
        meta.stringValue = "\(e.stampLabel)　\(e.categoryName)\(same)"
        let milestone = e.isReturnHeadline ? "見出し" : e.isMilestone ? "節目" : ""
        badge.stringValue = [activity, milestone, e.replayability.badgeText ?? ""]
            .filter { !$0.isEmpty }.joined(separator: "・")
        badge.textColor = activity.isEmpty ? .inspectorCaption : .labelColor
        summary.stringValue = e.title

        let start: CGFloat = 38
        let span = width - start - 9
        let badgeW = badge.stringValue.isEmpty ? 0 : ceil(badge.intrinsicContentSize.width) + 10
        meta.frame = NSRect(x: start, y: 7, width: span - badgeW - 3, height: 16)
        badge.frame = NSRect(x: start + span - badgeW, y: 7, width: badgeW, height: 16)
        let h = min(37, max(18, ceil(summary.cell!.cellSize(forBounds: NSRect(x: 0, y: 0, width: span, height: 40)).height) + 1))
        summary.frame = NSRect(x: start, y: 25, width: span, height: h)
        let total = 25 + h + 8
        symbol.frame = NSRect(x: 12, y: floor((total - 22) / 2), width: 21, height: 22)

        setAccessibilityLabel("\(meta.stringValue) \(e.title) \(badge.stringValue)")
        setAccessibilityValue(activity.isEmpty && selected ? "選択中" : activity)
        let help = e.replayability.explanation ?? "クリックまたはReturnキーでこの時点の村を静止再生します"
        setAccessibilityHelp(help)
        toolTip = "\(meta.stringValue)\n\(e.title)\n\(help)"
        return total
    }
}

/// Native Liquid Glass interactive Journal (`J`) panel supporting full retained history (up to 200 items),
/// date & kind filtering, IME-safe day/text query, registered viewpoint selection, keyboard navigation,
/// headline milestone highlight, and immediate return to present.
final class JournalPanel: NSView, NSSearchFieldDelegate {
    private final class FlippedDocView: NSView {
        override var isFlipped: Bool { true }
    }

    weak var game: Game?

    private let headingIcon = NSImageView()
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

    let scopeControl = NSSegmentedControl()
    let kindPopup = NSPopUpButton()
    let datePopup = NSPopUpButton()
    let queryField = NSSearchField()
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
    private weak var selectedRow: JournalRowButton?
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

        headingIcon.image = NSImage(systemSymbolName: "clock.arrow.circlepath", accessibilityDescription: nil)
        headingIcon.symbolConfiguration = .init(pointSize: 17, weight: .medium)
        headingIcon.contentTintColor = .secondaryLabelColor
        headingIcon.setAccessibilityElement(false)
        addSubview(headingIcon)
        titleLabel.font = .systemFont(ofSize: 17, weight: .semibold)
        titleLabel.textColor = .labelColor
        addSubview(titleLabel)

        countLabel.font = .monospacedDigitSystemFont(ofSize: 12.5, weight: .medium)
        countLabel.textColor = .inspectorCaption
        addSubview(countLabel)

        returnButton.title = "現在へ"
        returnButton.bezelStyle = .rounded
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
        statusLabel.font = .monospacedDigitSystemFont(ofSize: 12, weight: .medium)
        statusLabel.textColor = .labelColor
        statusLabel.maximumNumberOfLines = 2
        statusLabel.lineBreakMode = .byWordWrapping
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

        // Return headline milestone highlight
        headlineTagLabel.font = .systemFont(ofSize: 11, weight: .semibold)
        headlineTagLabel.textColor = .inspectorCaption
        headlineTitleLabel.font = .systemFont(ofSize: 13, weight: .semibold)
        headlineTitleLabel.textColor = .labelColor
        headlineTitleLabel.maximumNumberOfLines = 2
        headlineTitleLabel.lineBreakMode = .byWordWrapping
        headlineActionButton.bezelStyle = .rounded
        headlineActionButton.controlSize = .small
        headlineActionButton.target = self
        headlineActionButton.action = #selector(pressedHeadlineJump)
        headlineActionButton.setAccessibilityLabel("見出しの節目へ移動")
        headlineBanner.addSubview(headlineTagLabel)
        headlineBanner.addSubview(headlineTitleLabel)
        headlineBanner.addSubview(headlineActionButton)
        addSubview(headlineBanner)


        scopeControl.segmentCount = JournalScope.allCases.count
        scopeControl.trackingMode = .selectOne
        scopeControl.segmentDistribution = .fillEqually
        scopeControl.target = self
        scopeControl.action = #selector(selectedScope(_:))
        scopeControl.setAccessibilityLabel("表示範囲")
        addSubview(scopeControl)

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
        queryField.placeholderString = "日付・語句で検索"
        queryField.isEditable = true
        queryField.isSelectable = true
        queryField.sendsSearchStringImmediately = true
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
        listScroll.setAccessibilityLabel("できごと")
        addSubview(listScroll)

        emptyLabel.font = .systemFont(ofSize: 13)
        emptyLabel.textColor = .inspectorCaption
        emptyLabel.alignment = .center
        emptyResetButton.title = "絞り込みを解除"
        emptyResetButton.bezelStyle = .rounded
        emptyResetButton.controlSize = .small
        emptyResetButton.target = self
        emptyResetButton.action = #selector(pressedClearFilters)
        emptyResetButton.setAccessibilityLabel("絞り込みを解除してすべて表示")
        addSubview(emptyLabel)
        addSubview(emptyResetButton)

        noticeLabel.font = .systemFont(ofSize: 11.5)
        noticeLabel.textColor = .inspectorCaption
        noticeLabel.maximumNumberOfLines = 2
        noticeLabel.lineBreakMode = .byWordWrapping
        addSubview(noticeLabel)

        hintLabel.font = .systemFont(ofSize: 11)
        hintLabel.textColor = .inspectorCaption
        hintLabel.lineBreakMode = .byTruncatingTail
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

        let bookmarkKey = game.viewpoints.bookmarks.map { "\($0.id.uuidString):\($0.name)" }.joined(separator: "|")
        let pendingNumber = game.pendingMoment?.request.origin.journalEventNumber ?? -1
        let activeNumber = game.activeMoment?.origin.journalEventNumber ?? -1
        let activeLabel = game.activeMoment?.label ?? ""
        let pendingLabel = game.pendingMoment?.job.date ?? ""
        let resolvedLineage = game.resolvedBranchForActiveJournalMoment()
        let resolvedLineageID = resolvedLineage?.id ?? -1
        let renderKey = [
            catalogKey,
            "\(activeNumber):\(activeLabel)",
            "\(pendingNumber):\(pendingLabel)",
            "\(resolvedLineageID)",
            "\(inPast)",
            "\(game.journalCameraBookmarkID?.uuidString ?? "")",
            bookmarkKey,
            "\(available):\(scale)"
        ].joined(separator: "|")

        if renderKey == lastRenderKey {
            selectRow(game.journalSelectedEvent)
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
        let inset: CGFloat = 16
        let span = panelW - 2 * inset
        let maxHeight = available.height / max(0.5, scale)
        let compact = maxHeight < 450
        let spacing: CGFloat = compact ? 4 : 7

        // Keep the trailing 48 pt clear for the panel's shared close control.
        headingIcon.frame = NSRect(x: inset, y: 12, width: 21, height: 22)
        titleLabel.frame = NSRect(x: inset + 28, y: 11, width: 75, height: 24)
        countLabel.stringValue = cat.entries.count == cat.totalVisibleCount
            ? "\(cat.totalVisibleCount)件" : "\(cat.entries.count) / \(cat.totalVisibleCount)件"
        countLabel.frame = NSRect(x: inset + 106, y: 15, width: 82, height: 19)
        returnButton.isHidden = !inPast
        returnButton.frame = NSRect(x: panelW - 140, y: 10, width: 92, height: 26)
        var y: CGFloat = 44

        // Only the content of the two notices changes. Neither draws another surface.
        statusBanner.isHidden = !inPast
        statusLineageBranchID = nil
        if inPast {
            let loading = game.pendingMoment != nil
            cancelJumpButton.isHidden = !loading
            let linked = loading ? nil : resolvedLineage
            statusLineageBranchID = linked?.id
            lineageActionButton.isHidden = linked == nil
            if let linked {
                let fish = (linked.kind ?? .butterfly) == .fish
                let ready = !fish && LineageComparison.evaluate(in: game.world, branchID: linked.id).isReady
                lineageActionButton.title = fish ? "水中観察（Y）" : ready ? "系統樹で比較（Y）" : "系統樹（Y）"
                lineageActionButton.toolTip = fish
                    ? "小魚「\(linked.name)」を系統樹（Y）で開き、分岐日の水中を観察します"
                    : "蝶「\(linked.name)」を系統樹（Y）で開きます"
            }
            statusLabel.stringValue = computeStatusText(game, cat)
            let w: CGFloat = loading ? 56 : linked != nil ? 122 : 0
            let textW = span - w - (w > 0 ? 6 : 0)
            let h = textHeight(statusLabel, width: textW)
            let bh = max(26, h)
            statusBanner.frame = NSRect(x: inset, y: y, width: span, height: bh)
            statusLabel.frame = NSRect(x: 0, y: floor((bh - h) / 2), width: textW, height: h)
            let action = loading ? cancelJumpButton : lineageActionButton
            action.frame = NSRect(x: span - w, y: floor((bh - 24) / 2), width: w, height: 24)
            y += bh + spacing
        }

        headlineBanner.isHidden = cat.visibleHeadline == nil
        if let hl = cat.visibleHeadline {
            headlineTagLabel.stringValue = "見出しの節目　\(hl.gapLabel)"
            headlineTitleLabel.stringValue = (hl.day.map { "\($0)日目　" } ?? "") + hl.title
            switch hl {
            case .recorded(_, _, _, _, _, let replayability):
                headlineActionButton.title = replayability.isReplayable ? "この時へ" : "再生不可"
                headlineActionButton.isEnabled = replayability.isReplayable
            case .evicted:
                headlineActionButton.title = "一覧外"
                headlineActionButton.isEnabled = false
            }
            let textW = span - 87
            let h = textHeight(headlineTitleLabel, width: textW)
            let bh = h + 17
            headlineBanner.frame = NSRect(x: inset, y: y, width: span, height: bh)
            headlineTagLabel.frame = NSRect(x: 0, y: 0, width: textW, height: 16)
            headlineTitleLabel.frame = NSRect(x: 0, y: 17, width: textW, height: h)
            headlineActionButton.frame = NSRect(x: span - 80, y: floor((bh - 24) / 2), width: 80, height: 24)
            y += bh + spacing
        }

        for scope in JournalScope.allCases {
            let caption: String
            switch scope {
            case .all: caption = "\(scope.title)  \(cat.totalVisibleCount)"
            case .milestones: caption = "\(scope.title)  \(cat.milestoneVisibleCount)"
            case .recent12: caption = scope.title
            }
            scopeControl.setLabel(caption, forSegment: scope.rawValue)
        }
        scopeControl.selectedSegment = game.journalFilter.scope.rawValue
        scopeControl.frame = NSRect(x: inset, y: y, width: span, height: 26)
        y += 26 + spacing

        // Match the popup columns to the search field and viewpoint picker.
        rebuildKindPopup(cat: cat, selectedCategory: game.journalFilter.category)
        rebuildDatePopup(cat: cat, selectedDate: game.journalFilter.date)
        rebuildCameraPopup(game: game)
        let leftW: CGFloat = 197
        let rightX = inset + leftW + 8
        let rightW = span - leftW - 8
        kindPopup.frame = NSRect(x: inset, y: y, width: leftW, height: 24)
        datePopup.frame = NSRect(x: rightX, y: y, width: rightW, height: 24)
        y += 24 + spacing

        if !suppressQuerySync && queryField.currentEditor() == nil && queryField.stringValue != game.journalFilter.query {
            suppressQuerySync = true
            queryField.stringValue = game.journalFilter.query
            suppressQuerySync = false
        }
        let clear = !game.journalFilter.isDefault && !cat.entries.isEmpty
        clearFilterButton.isHidden = !clear
        queryField.frame = NSRect(x: inset, y: y, width: leftW, height: 24)
        clearFilterButton.frame = NSRect(x: 205, y: 11, width: 48, height: 24)
        cameraPopup.frame = NSRect(x: rightX, y: y, width: rightW, height: 24)
        y += 24 + spacing + 2
        headerDivider.frame = NSRect(x: inset, y: y, width: span, height: 1)
        y += 3

        var notices = [String]()
        if cat.evictedCount > 0 {
            notices.append("古い\(cat.evictedCount)件は履歴上限（200件）により一覧外です")
        } else if cat.hasEarlierEvicted {
            notices.append("さらに古い記録は履歴上限（200件）により一覧外です")
        }
        if let day = cat.migrationBoundaryDay, cat.entries.contains(where: { !$0.replayability.isReplayable }) {
            notices.append("旧版移行前（\(day)日目以前）は再生不可です")
        }
        noticeLabel.stringValue = notices.joined(separator: "\n")
        noticeLabel.isHidden = notices.isEmpty
        let noticeH = notices.isEmpty ? 0 : textHeight(noticeLabel, width: span) + 2
        let footerH = spacing + noticeH + 27

        // Selection changes update two rows, never reflow the whole history.
        let listW = panelW - 16
        let rowKey = "\(catalogKey)|\(activeNumber):\(pendingNumber):\(game.replay != nil)"
        if rowKey != lastRowKey {
            lastRowKey = rowKey
            rowRebuildCount += 1
            while rowPool.count < cat.entries.count {
                let row = JournalRowButton(frame: .zero)
                row.target = self
                row.action = #selector(pressedRow(_:))
                listDoc.addSubview(row)
                rowPool.append(row)
            }
            visibleRowButtons = Array(rowPool.prefix(cat.entries.count))
            var top: CGFloat = 0
            let rowW = listW - 16
            for (index, entry) in cat.entries.enumerated() {
                let row = visibleRowButtons[index]
                row.isHidden = false
                let loading = pendingNumber == entry.number
                let replaying = !loading && activeNumber == entry.number && game.replay != nil
                let h = row.configure(entry, replaying: replaying, loading: loading, width: rowW)
                row.frame = NSRect(x: 0, y: top, width: rowW, height: h)
                top += h
            }
            for row in rowPool.dropFirst(cat.entries.count) { row.isHidden = true }
        }
        selectRow(game.journalSelectedEvent)

        let docH = visibleRowButtons.last?.frame.maxY ?? 0
        let desiredH = cat.entries.isEmpty ? 94 : min(420, max(96, docH))
        let limit = min(desiredH, max(64, maxHeight - y - footerH))
        // On opening, finish at the last whole event before the keyboard
        // hints. Continuous scrolling remains pixel-precise.
        let edge = visibleRowButtons.prefix { $0.frame.maxY <= limit }.last?.frame.maxY
        let listH = docH > limit ? (edge ?? limit) : limit
        listScroll.isHidden = cat.entries.isEmpty
        emptyLabel.isHidden = !cat.entries.isEmpty
        emptyResetButton.isHidden = !cat.entries.isEmpty || game.journalFilter.isDefault
        if cat.entries.isEmpty {
            let mid = y + floor(listH / 2)
            emptyLabel.frame = NSRect(x: inset, y: mid - (emptyResetButton.isHidden ? 10 : 24), width: span, height: 20)
            emptyResetButton.frame = NSRect(x: (panelW - 140) / 2, y: mid + 2, width: 140, height: 24)
        } else {
            listScroll.frame = NSRect(x: 12, y: y, width: listW, height: listH)
            listDoc.frame = NSRect(x: 0, y: 0, width: listScroll.contentSize.width, height: max(listH, docH))
            let clamped = max(0, min(savedScrollOrigin.y, docH - listH))
            if abs(listScroll.contentView.bounds.origin.y - clamped) > 0.5 {
                listScroll.contentView.scroll(to: NSPoint(x: 0, y: clamped))
                listScroll.reflectScrolledClipView(listScroll.contentView)
            }
        }

        y += listH
        footerDivider.frame = NSRect(x: inset, y: y, width: span, height: 1)
        y += spacing
        noticeLabel.frame = NSRect(x: inset, y: y, width: span, height: noticeH)
        hintLabel.frame = NSRect(x: inset, y: y + noticeH, width: span, height: 16)
        y += noticeH + 27
        let k = max(0.1, min(scale, available.width / panelW, available.height / y))
        frame = NSRect(x: available.maxX - panelW * k, y: available.maxY - y * k, width: panelW * k, height: y * k)
        bounds = NSRect(x: 0, y: 0, width: panelW, height: y)
    }

    private func textHeight(_ label: NSTextField, width: CGFloat) -> CGFloat {
        let size = label.cell!.cellSize(forBounds: NSRect(x: 0, y: 0, width: width, height: 50))
        return min(38, max(17, ceil(size.height) + 1))
    }

    private func selectRow(_ eventNumber: Int?) {
        if selectedRow?.eventNumber == eventNumber && selectedRow?.isHidden != true { return }
        let row = eventNumber.flatMap { rowButton(forEventNumber: $0) }
        if row !== selectedRow {
            selectedRow?.setSelected(false)
            selectedRow = row
            row?.setSelected(true)
        }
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

    @objc private func selectedScope(_ sender: NSSegmentedControl) {
        guard let game, let scope = JournalScope(rawValue: sender.selectedSegment) else { return }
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
        let editor = (obj.userInfo?["NSFieldEditor"] as? NSTextView) ?? (queryField.currentEditor() as? NSTextView)
        if editor?.hasMarkedText() == true {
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
