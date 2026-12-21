import AppKit

/// Deferred post-arrival action executed once an async `.lineage` `ReplayJump` settles.
struct PendingLineageAction: Equatable {
    enum Kind: Equatable {
        case inspectDivergence
        case compareButterfly
        case observeFish
    }

    let archiveID: UUID
    let branchID: Int
    let kind: Kind
}

/// Reuse native text fields so live population counts stay readable to VoiceOver.
/// This document scrolls independently of the branch picker and replay actions.
private final class LineageFacts: NSView {
    override var isFlipped: Bool { true }
    private var labels: [NSTextField] = []
    private var separators: [NSBox] = []
    private var used = 0
    private var lines = 0
    private var y: CGFloat = 0
    private let width: CGFloat = 348

    func begin() {
        used = 0
        lines = 0
        y = 8
    }

    @discardableResult private func text(_ value: String, _ rect: NSRect, size: CGFloat = 13,
                                         weight: NSFont.Weight = .regular, secondary: Bool = false,
                                         align: NSTextAlignment = .left) -> NSTextField {
        if used == labels.count {
            let field = NSTextField(wrappingLabelWithString: "")
            addSubview(field)
            labels.append(field)
        }
        let field = labels[used]
        used += 1
        field.isHidden = false
        if field.stringValue != value { field.stringValue = value }
        let font = NSFont.monospacedDigitSystemFont(ofSize: size, weight: weight)
        if field.font != font { field.font = font }
        field.alignment = align
        field.textColor = secondary ? .inspectorCaption : .labelColor
        field.frame = rect
        return field
    }

    func divider() {
        if lines == separators.count {
            let box = NSBox()
            box.boxType = .separator
            addSubview(box)
            separators.append(box)
        }
        let separator = separators[lines]
        lines += 1
        separator.isHidden = false
        separator.frame = NSRect(x: 0, y: y + 5, width: width, height: 1)
        y += 15
    }

    func line(_ key: String, _ value: String) {
        text(key, NSRect(x: 0, y: y, width: 137, height: 20), size: 12, secondary: true)
        text(value, NSRect(x: 138, y: y - 1, width: width - 138, height: 21), weight: .medium, align: .right)
        y += 23
    }

    func paragraph(_ value: String, secondary: Bool = false, heading: Bool = false) {
        let field = text(value, NSRect(x: 0, y: y, width: width, height: 22), size: secondary ? 12 : 13,
                         weight: heading ? .semibold : .regular, secondary: secondary)
        let h = field.cell!.cellSize(forBounds: NSRect(x: 0, y: 0, width: width, height: 500))
        field.frame.size.height = max(18, ceil(h.height) + 2)
        y += field.frame.height + 3
    }

    func measures(_ items: [(String, String)], prominent: Bool) {
        let w = width / CGFloat(items.count)
        let h: CGFloat = prominent ? 33 : 24
        for (index, item) in items.enumerated() {
            let x = CGFloat(index) * w
            text(item.0, NSRect(x: x, y: y, width: w, height: 18), size: 12, secondary: true, align: .center)
            text(item.1, NSRect(x: x, y: y + 19, width: w, height: h),
                 size: prominent ? 23 : 15, weight: .medium, align: .center)
        }
        y += 23 + h
    }

    func finish() -> CGFloat {
        for field in labels.dropFirst(used) { field.isHidden = true }
        for box in separators.dropFirst(lines) { box.isHidden = true }
        return y + 5
    }
}


/// Native Liquid Glass interactive Phylogeny / Evolution (`Y`) panel.
/// Supports browsing lineages (`Q`), jumping to exact divergence moments via `Game.replayMoment(.lineage)`,
/// comparing real adult butterfly specimens (`X` / `Mesh.specimens`) even after extinction,
/// routing fish lineages cleanly to underwater observation, and returning accurately to present (`T`).
final class LineagePanel: NSView {
    override var isFlipped: Bool { true }
    weak var game: Game?

    private let icon = NSImageView()
    private let titleLabel = NSTextField(labelWithString: "系統樹")
    private let pageLabel = NSTextField(labelWithString: "")
    let prevBranchButton = NSButton()
    let nextBranchButton = NSButton()
    let returnButton = NSButton()
    private let status = NSTextField(labelWithString: "")
    let cancelJumpButton = NSButton()

    private let name = NSTextField(labelWithString: "")
    private let category = NSTextField(labelWithString: "")
    let trackButton = NSButton()
    let renameButton = NSButton()
    let scroll = NSScrollView()
    private let facts = LineageFacts()
    private let headerDivider = NSBox()
    private let footerDivider = NSBox()

    let compareButton = NSButton()
    let divergenceButton = NSButton()
    let divergenceCompareButton = NSButton()
    private let specimenLeft = NSTextField(labelWithString: "")
    private let specimenRight = NSTextField(labelWithString: "")
    private let hint = NSTextField(labelWithString: "")

    private(set) var currentSummary: LineageMomentSummary?
    private var lastRenderKey = ""
    private var readingBranch: Int?
    private var readingPast = false

    func prepare(_ game: Game) {
        self.game = game
        setAccessibilityLabel("系統樹と進化の記録")
        icon.image = NSImage(systemSymbolName: "arrow.triangle.branch", accessibilityDescription: nil)
        icon.symbolConfiguration = .init(pointSize: 17, weight: .medium)
        icon.contentTintColor = .secondaryLabelColor
        icon.setAccessibilityElement(false)
        addSubview(icon)
        titleLabel.font = .systemFont(ofSize: 17, weight: .semibold)
        name.font = .systemFont(ofSize: 15, weight: .semibold)
        category.font = .monospacedDigitSystemFont(ofSize: 11.5, weight: .regular)
        status.font = .monospacedDigitSystemFont(ofSize: 12, weight: .medium)
        pageLabel.font = .monospacedDigitSystemFont(ofSize: 12, weight: .regular)
        pageLabel.alignment = .center
        hint.font = .systemFont(ofSize: 11.5)
        for field in [category, pageLabel, hint] { field.textColor = .inspectorCaption }
        for field in [specimenLeft, specimenRight] {
            field.font = .monospacedDigitSystemFont(ofSize: 12, weight: .medium)
            field.alignment = .center
            field.lineBreakMode = .byTruncatingMiddle
        }
        for field in [titleLabel, pageLabel, name, category, status, hint, specimenLeft, specimenRight] {
            addSubview(field)
        }
        for box in [headerDivider, footerDivider] {
            box.boxType = .separator
            addSubview(box)
        }
        configure(prevBranchButton, #selector(pressedPrevBranch), "", "chevron.left", "前の系統（⇧Q）")
        configure(nextBranchButton, #selector(pressedNextBranch), "", "chevron.right", "次の系統（Q）")
        configure(returnButton, #selector(pressedReturnToPresent), "現在へ", "forward.end.fill", "現在へ戻る（T）")
        configure(cancelJumpButton, #selector(pressedCancelJump), "中止", nil, "過去への移動を中止")
        configure(compareButton, #selector(pressedCompare), "同寸比較", "square.split.2x1", "標本を同寸で比較（X）")
        configure(divergenceButton, #selector(pressedDivergence), "分岐当時へ", nil, "分岐当時へ移動（E）")
        configure(divergenceCompareButton, #selector(pressedDivergenceCompare), "分岐当時に比較", "clock.arrow.circlepath", "分岐当時に比較（⇧X）")
        configure(trackButton, #selector(pressedTrack), "追跡", "scope", "個体を追跡（D）")
        configure(renameButton, #selector(pressedRename), "命名", "pencil", "名前をつける（Return）")
        for button in [prevBranchButton, nextBranchButton, trackButton, renameButton] {
            button.isBordered = false
            button.contentTintColor = .labelColor
        }
        returnButton.controlSize = .regular
        scroll.drawsBackground = false
        scroll.borderType = .noBorder
        scroll.hasVerticalScroller = true
        scroll.autohidesScrollers = true
        scroll.documentView = facts
        scroll.setAccessibilityLabel("系統の詳細")
        addSubview(scroll)
    }

    private func configure(_ button: NSButton, _ action: Selector, _ title: String, _ symbol: String?, _ tip: String) {
        button.bezelStyle = .rounded
        button.controlSize = .small
        button.imagePosition = title.isEmpty ? .imageOnly : .imageLeading
        button.imageHugsTitle = true
        button.title = title
        if let symbol { button.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil) }
        button.toolTip = tip
        button.setAccessibilityLabel(tip)
        button.target = self
        button.action = action
        addSubview(button)
    }

    func resetForWorldChange() {
        currentSummary = nil
        lastRenderKey = ""
        readingBranch = nil
        readingPast = false
        scroll.contentView.scroll(to: .zero)
    }


    func update(_ game: Game, available: NSRect, scale: CGFloat) {
        self.game = game

        let branches = game.visibleLineageBranches()
        let selected = game.selectedLineageBranch()
        let inPast = game.replay != nil || game.pendingMoment != nil
        let isLoading = game.pendingMoment != nil
        let comparingID = game.renderer.compareLineage ?? -1
        let horizon = game.journalHorizonTick
        let w = game.world

        let renderKey = [
            game.archive.id.uuidString,
            "\(w.tick)",
            "\(game.archive.world.tick)",
            "\(horizon)",
            "\(branches.map { "\($0.id):\($0.name):\($0.population):\($0.extinct ?? -1)" }.joined(separator: ","))",
            "\(selected?.id ?? -1)",
            "\(comparingID)",
            "\(inPast)",
            "\(isLoading)",
            "\(game.pendingMoment?.job.date ?? "")",
            "\(game.activeMoment?.tick ?? -1)",
            "\(game.wildlifeID ?? -1)",
            "\(w.ecology.animals.count)",
            "\(w.ecology.divergence?.observedGeneration ?? 0):\(w.ecology.divergence?.streak ?? 0)",
            "\(available):\(scale)"
        ].joined(separator: "|")

        if renderKey == lastRenderKey {
            return
        }
        lastRenderKey = renderKey

        let summary: LineageMomentSummary? = selected.flatMap { b in
            LineageCatalog.summary(
                for: b.id,
                in: game.archive,
                displayedWorld: w,
                horizonTick: horizon,
                isReplay: game.replay != nil
            )
        }
        self.currentSummary = summary

        let comparing = summary.map {
            $0.species != .fish && $0.comparison.isReady && game.renderer.compareLineage == $0.branchID
        } ?? false
        let hasBranch = summary != nil && !comparing
        let width: CGFloat = comparing ? 620 : 396
        let panelW = width - 32
        let returning = inPast ? 98 : 0
        let linked = branches.count > 1

        // The header stays fixed while the body scrolls. Leave 48 pt for the shared close button.
        titleLabel.stringValue = comparing ? "同寸比較" : "系統樹"
        icon.frame = NSRect(x: 16, y: 12, width: 21, height: 22)
        titleLabel.frame = NSRect(x: 44, y: 11, width: 76, height: 24)
        returnButton.isHidden = !inPast
        returnButton.frame = NSRect(x: width - 140, y: 10, width: 92, height: 26)
        pageLabel.isHidden = !linked
        prevBranchButton.isHidden = !linked
        nextBranchButton.isHidden = !linked
        if linked, let selected, let index = branches.firstIndex(where: { $0.id == selected.id }) {
            pageLabel.stringValue = "\(index + 1) / \(branches.count)"
            let end = width - 48 - CGFloat(returning) - (comparing ? 115 : 0)
            prevBranchButton.frame = NSRect(x: end - 108, y: 9, width: 30, height: 28)
            pageLabel.frame = NSRect(x: end - 78, y: 15, width: 48, height: 18)
            nextBranchButton.frame = NSRect(x: end - 30, y: 9, width: 30, height: 28)
        }

        specimenLeft.isHidden = !comparing
        specimenRight.isHidden = !comparing
        for field in [name, category, trackButton, renameButton, divergenceButton] as [NSView] {
            field.isHidden = !hasBranch
        }
        footerDivider.isHidden = comparing
        scroll.isHidden = comparing
        cancelJumpButton.isHidden = !isLoading || comparing
        compareButton.isHidden = true
        divergenceCompareButton.isHidden = true
        status.isHidden = !inPast && !comparing
        if comparing, let summary {
            showComparison(summary, available: available, scale: scale, hasPager: linked)
            return
        }

        var y: CGFloat = 45
        if inPast {
            if let jump = game.pendingMoment {
                status.stringValue = "過去へ移動中…　\(jump.job.date.isEmpty ? jump.request.label : jump.job.date)"
                cancelJumpButton.frame = NSRect(x: width - 72, y: y - 3, width: 56, height: 24)
            } else {
                let when = summary?.isAtDivergenceMoment == true ? "分岐当時" : "過去"
                status.stringValue = "\(when)を表示中　\(w.day)日目 \(w.clockLabel)　編集不可"
            }
            status.toolTip = status.stringValue
            status.frame = NSRect(x: 16, y: y, width: panelW - (isLoading ? 65 : 0), height: 20)
            y += 26
        }

        let savedTop = readingBranch == summary?.branchID && readingPast == inPast
            ? scroll.contentView.bounds.minY : 0
        readingBranch = summary?.branchID
        readingPast = inPast
        facts.begin()
        if let summary {
            configureBranch(summary, y: y, inPast: inPast, loading: isLoading)
            y += 48
            describeBranch(summary)
        } else {
            describePopulation(w)
        }
        let contentHeight = facts.finish()
        headerDivider.frame = NSRect(x: 16, y: y, width: panelW, height: 1)
        y += 3

        let footerHeight: CGFloat = summary == nil ? 35 : 70
        let maxHeight = available.height / max(0.5, scale) - y - footerHeight - 2
        let scrollHeight = min(contentHeight, max(72, maxHeight))
        scroll.frame = NSRect(x: 21, y: y, width: width - 28, height: scrollHeight)
        facts.frame = NSRect(x: 0, y: 0, width: scroll.contentSize.width, height: contentHeight)
        let top = max(0, min(savedTop, contentHeight - scrollHeight))
        if abs(scroll.contentView.bounds.minY - top) > 0.5 {
            scroll.contentView.scroll(to: NSPoint(x: 0, y: top))
            scroll.reflectScrolledClipView(scroll.contentView)
        }

        y += scrollHeight + 2
        footerDivider.frame = NSRect(x: 16, y: y, width: panelW, height: 1)
        if let summary {
            layoutActions(summary, y: y + 8, loading: isLoading)
            y += 35
        }
        let pager = linked ? "Q 次の系統　" : ""
        let back = inPast ? "T 現在へ　" : ""
        let key = summary == nil ? "" : (inPast ? "D 追跡　" : "D 追跡　↵ 命名　")
        hint.stringValue = pager + key + back + "Y / Esc 閉じる"
        hint.frame = NSRect(x: 16, y: y + 7, width: panelW, height: 17)
        applyFittedFrame(panelW: width, totalH: y + 35, available: available, scale: scale)
    }

    private func describePopulation(_ world: World) {
        guard let d = world.ecology.divergence else {
            facts.paragraph("観察中")
            return
        }
        var east = 0
        var west = 0
        for insect in world.ecology.animals where insect.species == .butterfly && insect.branch == nil {
            if insect.p.x < 0 { west += 1 } else { east += 1 }
        }
        facts.line("共通祖先", "里の蝶　\(east + west)匹")
        facts.measures([("西岸", "\(west)匹"), ("東岸", "\(east)匹")], prominent: true)
        facts.divider()
        facts.line("両岸の行き来", world.wildTime < d.crossingAt ? "川で隔離" : "両岸を往来")
        facts.line("両岸の成体", "第\(d.observedGeneration)世代")
        facts.line("複数形質の差が続く期間", "\(d.streak)世代")
        facts.divider()
        facts.paragraph("まだ分岐した系統はありません", secondary: true)
    }

    private func configureBranch(_ s: LineageMomentSummary, y: CGFloat, inPast: Bool, loading: Bool) {
        let fish = s.species == .fish
        let b = s.referenceBranch
        name.stringValue = b.name
        name.toolTip = b.name
        name.frame = NSRect(x: 16, y: y, width: 206, height: 23)
        category.stringValue = "\(s.species.name)・架空種　#\(b.id)"
        category.frame = NSRect(x: 16, y: y + 23, width: 206, height: 18)
        trackButton.frame = NSRect(x: 220, y: y + 5, width: 88, height: 28)
        renameButton.frame = NSRect(x: 308, y: y + 5, width: 72, height: 28)
        trackButton.title = fish ? "水中観察" : "追跡"
        trackButton.image = NSImage(systemSymbolName: fish ? "eye" : "scope", accessibilityDescription: nil)
        trackButton.isEnabled = s.observableTrackTargetID != nil && !loading
        trackButton.toolTip = trackButton.isEnabled
            ? "表示中の時点にいる新系統の個体を追跡します（D）"
            : "表示中の時点には観察できる新系統の個体がいません"
        trackButton.setAccessibilityLabel(trackButton.title + "（D）")
        renameButton.isEnabled = !inPast
        renameButton.toolTip = inPast ? "現在へ戻ってから命名できます" : "名前をつけます（Return）"
    }

    private func unavailable(_ s: LineageMomentSummary) -> String {
        s.comparison.unavailableReason(inPast: s.isReplay, canReplayDivergence: s.availability.isReplayable,
                                       divergenceStamp: s.divergenceStamp, liveExtinctDay: s.liveExtinctDay)
            ?? "比較できる成体がそろっていません"
    }

    private func describeBranch(_ s: LineageMomentSummary) {
        let b = s.referenceBranch
        let fish = s.species == .fish
        if s.hasNameChangedSinceDisplayed, let shown = s.displayedBranch {
            facts.paragraph("当時の名前　\(shown.name)")
        }
        if let parent = s.parentName, let id = s.parentID {
            facts.paragraph("親系統　\(parent)　#\(id)")
        }
        let left = s.parentName == nil ? "共通祖先" : "親系統"
        let descendant: String
        if s.displayedBranch == nil {
            descendant = "分岐前"
        } else if s.displayedExtinctDay != nil {
            descendant = "絶滅"
        } else {
            descendant = "\(s.displayedPopulation)匹"
        }
        facts.measures([(left, "\(s.displayedAncestorTotal)匹"), ("新系統", descendant)], prominent: true)
        facts.line("成体の数", "\(left) \(s.displayedAncestorAdults)匹　新系統 \(s.displayedDescendantAdults)匹")
        if let day = s.displayedExtinctDay {
            facts.line("新系統の記録", "\(day)日目に絶滅")
        }
        if s.isReplay && s.isLiveHorizon {
            let now = s.liveExtinctDay.map { "\($0)日目に絶滅" } ?? "生存 \(s.livePopulation)匹"
            facts.line("現在（\(s.liveDay)日目）", now)
        }
        facts.divider()
        facts.line("分岐", "\(s.divergenceStamp)　第\(b.generation)世代　\(b.region)")
        let delta = b.differences
        facts.paragraph("分岐時の形質差", heading: true)
        facts.measures([("色素", String(format: "%+.2f", delta.x)),
                        ("斑紋", String(format: "%+.2f", delta.y)),
                        ("探索", String(format: "%+.2f", delta.z))], prominent: false)
        facts.line("求愛受容率の比", "\(Int(b.acceptance * 100))%")
        facts.line(fish ? "水中餌の累計" : "花蜜の累計", "\(Int(b.nectar))")
        facts.divider()
        if fish {
            facts.paragraph("水中観察", heading: true)
            facts.paragraph("小魚は川の中で観察できます。成体の標本比較は蝶が対象です。", secondary: true)
        } else if case .ready(_, let ancestor, let descendant, _, _, _, _) = s.comparison {
            facts.paragraph("成体の同寸比較　\(s.displayedDay)日目 \(s.displayedClock)", heading: true)
            facts.paragraph("左に\(left) #\(ancestor.id)、右に新系統 #\(descendant.id) を、遺伝情報を変えずに同じ倍率と光で表示します。", secondary: true)
        } else {
            facts.paragraph("成体の同寸比較", heading: true)
            facts.paragraph(unavailable(s), secondary: true)
        }
        if !s.availability.isReplayable, let explanation = s.availability.explanation {
            facts.paragraph(explanation, secondary: true)
        }
        if s.newsEvicted && s.availability.isReplayable {
            facts.paragraph("できごとの一覧（200件）から外れた分岐も、系統の記録から再現できます。", secondary: true)
        }
    }

    private func layoutActions(_ s: LineageMomentSummary, y: CGFloat, loading: Bool) {
        let fish = s.species == .fish
        let jump = !s.isAtDivergenceMoment && s.availability.isReplayable
        divergenceButton.isEnabled = jump && !loading
        divergenceButton.image = NSImage(systemSymbolName: fish ? "water.waves" : "clock.arrow.circlepath",
                                         accessibilityDescription: nil)
        if s.isAtDivergenceMoment {
            divergenceButton.title = fish ? "分岐日の水中を表示中" : "分岐当時を表示中"
            divergenceButton.toolTip = "分岐当時（\(s.divergenceStamp)）を表示しています"
        } else if jump {
            divergenceButton.title = fish ? "分岐日の水中へ（E）" : "分岐へ（E）"
            divergenceButton.toolTip = "\(s.divergenceStamp)へ移動して分岐当時を観察します（E）"
        } else {
            divergenceButton.title = "分岐日は再生不可"
            divergenceButton.toolTip = s.availability.explanation
        }
        divergenceButton.setAccessibilityLabel(divergenceButton.title)
        let width: CGFloat = fish ? 364 : jump ? 111 : 178
        divergenceButton.frame = NSRect(x: 16, y: y, width: width, height: 25)
        guard !fish else { return }
        compareButton.isHidden = false
        compareButton.isEnabled = s.comparison.isReady && !loading
        compareButton.title = "同寸比較（X）"
        compareButton.setAccessibilityLabel(compareButton.title)
        compareButton.toolTip = s.comparison.isReady ? "表示中の成体を同じ倍率と光で比較します（X）" : unavailable(s)
        compareButton.frame = NSRect(x: 24 + width, y: y, width: jump ? 111 : 178, height: 25)
        if jump {
            divergenceCompareButton.isHidden = false
            divergenceCompareButton.isEnabled = !loading
            divergenceCompareButton.title = "分岐時に比較（⇧X）"
            divergenceCompareButton.toolTip = "\(s.divergenceStamp)へ移動し、当時の成体を比較します（⇧X）"
            divergenceCompareButton.frame = NSRect(x: 254, y: y, width: 126, height: 25)
        }
    }

    /// Keep the two names over the same sides as the actual, unmodified specimens.
    private func showComparison(_ s: LineageMomentSummary, available: NSRect, scale: CGFloat, hasPager: Bool) {
        guard case .ready(_, let ancestor, let descendant, let leftN, let rightN, _, _) = s.comparison else { return }
        let width: CGFloat = 620
        let past = !returnButton.isHidden
        let when = s.isAtDivergenceMoment ? "分岐当時" : s.isReplay ? "過去" : "現在"
        status.stringValue = "\(when)　\(s.displayedDay)日目 \(s.displayedClock)"
        status.frame = NSRect(x: 125, y: 14, width: hasPager && past ? 125 : 198, height: 19)
        status.toolTip = status.stringValue
        compareButton.isHidden = false
        compareButton.isEnabled = true
        compareButton.title = "比較を閉じる"
        compareButton.toolTip = "標本比較を閉じて系統樹へ戻ります（X）"
        compareButton.setAccessibilityLabel(compareButton.title)
        compareButton.frame = NSRect(x: width - 158 - (past ? 98 : 0), y: 10, width: 110, height: 26)
        headerDivider.frame = NSRect(x: 16, y: 43, width: width - 32, height: 1)
        specimenLeft.stringValue = "左　\(s.parentName ?? "祖先群") #\(ancestor.id)　成体\(leftN)匹中"
        specimenRight.stringValue = "右　\(s.referenceBranch.name) #\(descendant.id)　成体\(rightN)匹中"
        specimenLeft.toolTip = specimenLeft.stringValue
        specimenRight.toolTip = specimenRight.stringValue
        specimenLeft.frame = NSRect(x: 12, y: 50, width: 294, height: 20)
        specimenRight.frame = NSRect(x: 314, y: 50, width: 294, height: 20)
        var context = "同じ倍率と光で比較"
        if s.isReplay && s.isLiveHorizon, let day = s.liveExtinctDay {
            context += "　新系統は\(day)日目に絶滅"
        } else if s.hasNameChangedSinceDisplayed, let shown = s.displayedBranch {
            context += "　当時の名前 \(shown.name)"
        }
        hint.stringValue = context + "　　X 比較を閉じる　" + (past ? "T 現在へ" : "E 分岐へ") + "　Esc 閉じる"
        hint.frame = NSRect(x: 16, y: 73, width: width - 32, height: 18)
        applyFittedFrame(panelW: width, totalH: 99, available: available, scale: scale)
        frame.origin.x = available.midX - frame.width / 2
    }


    private func applyFittedFrame(panelW: CGFloat, totalH: CGFloat, available: NSRect, scale: CGFloat) {
        let k = max(0.1, min(scale, available.width / panelW, available.height / totalH))
        let content = NSSize(width: panelW * k, height: totalH * k)
        frame = NSRect(
            x: available.maxX - content.width,
            y: available.maxY - content.height,
            width: content.width,
            height: content.height
        )
        bounds = NSRect(x: 0, y: 0, width: panelW, height: totalH)
    }

    // MARK: - Control Actions

    @objc private func pressedPrevBranch() {
        guard let game else { return }
        game.stepLineageSelection(delta: -1)
        game.window?.makeFirstResponder(game)
    }

    @objc private func pressedNextBranch() {
        guard let game else { return }
        game.stepLineageSelection(delta: 1)
        game.window?.makeFirstResponder(game)
    }

    @objc private func pressedReturnToPresent() {
        guard let game else { return }
        game.returnToPresentFromLineage()
        game.window?.makeFirstResponder(game)
    }

    @objc private func pressedCancelJump() {
        guard let game else { return }
        game.cancelMomentJump()
        game.window?.makeFirstResponder(game)
    }

    @objc private func pressedCompare() {
        guard let game else { return }
        game.toggleLineageComparison()
        game.window?.makeFirstResponder(game)
    }

    @objc private func pressedDivergence() {
        guard let game else { return }
        game.jumpToSelectedLineageDivergence(autoCompare: false)
        game.window?.makeFirstResponder(game)
    }

    @objc private func pressedDivergenceCompare() {
        guard let game else { return }
        game.jumpToSelectedLineageDivergence(autoCompare: true)
        game.window?.makeFirstResponder(game)
    }

    @objc private func pressedTrack() {
        guard let game else { return }
        game.trackSelectedLineageAnimal()
        game.window?.makeFirstResponder(game)
    }

    @objc private func pressedRename() {
        guard let game else { return }
        game.registerName()
        game.window?.makeFirstResponder(game)
    }
}

// MARK: - Game Lineage Replay & Selection Orchestration

extension Game {
    func visibleLineageBranches() -> [Branch] {
        LineageCatalog.visibleBranches(
            in: archive,
            displayedWorld: world,
            horizonTick: journalHorizonTick,
            isReplay: replay != nil
        )
    }

    func selectedLineageBranch() -> Branch? {
        if selectedLineageArchiveID != archive.id {
            selectedLineageID = nil
            selectedLineageArchiveID = archive.id
        }
        let entries = visibleLineageBranches()
        guard !entries.isEmpty else {
            selectedLineageID = nil
            return nil
        }
        if let id = selectedLineageID, let idx = entries.firstIndex(where: { $0.id == id }) {
            guidePage = idx
            return entries[idx]
        }
        let idx = ((guidePage % entries.count) + entries.count) % entries.count
        let chosen = entries[idx]
        selectedLineageID = chosen.id
        selectedLineageArchiveID = archive.id
        guidePage = idx
        return chosen
    }

    func selectLineage(branchID: Int) {
        selectedLineageArchiveID = archive.id
        selectedLineageID = branchID
        let entries = visibleLineageBranches()
        if let idx = entries.firstIndex(where: { $0.id == branchID }) {
            guidePage = idx
        }
        if let comparing = renderer.compareLineage, comparing != branchID {
            renderer.compareLineage = nil
        }
    }

    func stepLineageSelection(delta: Int) {
        let entries = visibleLineageBranches()
        guard !entries.isEmpty else { return }
        let currentIdx = selectedLineageBranch().flatMap { cur in
            entries.firstIndex(where: { $0.id == cur.id })
        } ?? 0
        let nextIdx = ((currentIdx + delta) % entries.count + entries.count) % entries.count
        selectLineage(branchID: entries[nextIdx].id)
        renderer.compareLineage = nil
        refresh()
    }

    func currentLineageSummary() -> LineageMomentSummary? {
        guard let branch = selectedLineageBranch() else { return nil }
        return LineageCatalog.summary(
            for: branch.id,
            in: archive,
            displayedWorld: world,
            horizonTick: journalHorizonTick,
            isReplay: replay != nil
        )
    }

    /// Resolve a unique branch when currently settled on a category-7 event replayed from `J`.
    /// Strictly returns `nil` when ambiguous (e.g., same title & same tick) or unrelated.
    func resolvedBranchForActiveJournalMoment() -> Branch? {
        guard replay != nil,
              pendingMoment == nil,
              let active = activeMoment,
              active.archiveID == archive.id,
              case .journal(let eventNum) = active.origin,
              let news = archive.history.first(where: { $0.number == eventNum && $0.category == 7 })
        else {
            return nil
        }
        return LineageCatalog.uniqueBranch(
            for: news,
            in: archive,
            horizonTick: journalHorizonTick,
            displayedWorld: world,
            isReplay: true
        )
    }

    /// Sync selection when opening `Y`: if settled on an unambiguous J speciation moment, select that branch.
    func syncSelectedLineageOnOpen() {
        if let active = activeMoment, active.archiveID == archive.id {
            if let branchID = active.origin.lineageBranchID {
                selectLineage(branchID: branchID)
                return
            }
            if let branch = resolvedBranchForActiveJournalMoment() {
                selectLineage(branchID: branch.id)
                return
            }
        }
        _ = selectedLineageBranch()
    }

    /// Seamless handoff from `J` (できごと) to `Y` (系統樹) when a category-7 event unambiguously identifies a branch.
    @discardableResult
    func openLineageFromJournal(branchID: Int, autoCompare: Bool = true) -> Bool {
        guard visibleLineageBranches().contains(where: { $0.id == branchID }) else { return false }
        journal = false
        guide = true
        selectLineage(branchID: branchID)
        if let summary = currentLineageSummary() {
            if summary.species == .fish {
                renderer.compareLineage = nil
                if let fish = LineageCatalog.observableAnimal(in: world, branchID: branchID, species: .fish) {
                    let target = renderer.wildlifeLens(fish, world)
                    releaseFollow()
                    watchFerry = false
                    watchBird = false
                    inspectedLot = nil
                    wildlifeID = fish.id
                    transitionCamera(to: target)
                }
            } else if autoCompare && summary.comparison.isReady {
                renderer.compareLineage = branchID
            } else {
                renderer.compareLineage = nil
            }
        }
        refresh()
        return true
    }

    /// Jump to the selected branch's exact divergence moment using J's shared `replayMoment(.lineage(branchID:))`.
    @discardableResult
    func jumpToSelectedLineageDivergence(autoCompare: Bool) -> Bool {
        guard guide, let summary = currentLineageSummary() else { return false }
        guard case .exact(let tick, _, _) = summary.availability else {
            if let explanation = summary.availability.explanation {
                say(explanation, 5)
            }
            refresh()
            return false
        }

        let actionKind: PendingLineageAction.Kind
        if summary.species == .fish {
            actionKind = .observeFish
        } else if autoCompare {
            actionKind = .compareButterfly
        } else {
            actionKind = .inspectDivergence
        }

        pendingLineagePostAction = PendingLineageAction(
            archiveID: archive.id,
            branchID: summary.branchID,
            kind: actionKind
        )
        renderer.compareLineage = nil
        until = 0

        let request = MomentReplayRequest(
            tick: tick,
            label: "\(summary.divergenceStamp)　\(summary.referenceBranch.name)（分岐当時）",
            origin: .lineage(branchID: summary.branchID),
            camera: .keepCurrent,
            keepJournalOpen: false
        )
        let started = replayMoment(request)
        if !started {
            pendingLineagePostAction = nil
        }
        return started
    }

    /// Called by `MomentReplay` right after a moment settles (both async `pollMomentReplay` and fast-path).
    func finishLineageMomentArrival(for request: MomentReplayRequest) {
        guard case .lineage(let branchID) = request.origin else {
            pendingLineagePostAction = nil
            renderer.compareLineage = nil
            return
        }
        selectLineage(branchID: branchID)

        guard let action = pendingLineagePostAction,
              action.archiveID == archive.id,
              action.branchID == branchID
        else {
            renderer.compareLineage = nil
            return
        }
        pendingLineagePostAction = nil

        switch action.kind {
        case .inspectDivergence:
            renderer.compareLineage = nil
            until = 0
        case .compareButterfly:
            let status = LineageComparison.evaluate(in: world, branchID: branchID)
            if status.isReady {
                renderer.compareLineage = branchID
                until = 0
            } else {
                renderer.compareLineage = nil
                if let reason = status.unavailableReason(
                    inPast: true,
                    canReplayDivergence: false,
                    divergenceStamp: nil,
                    liveExtinctDay: nil
                ) {
                    say(reason, 5)
                }
            }
        case .observeFish:
            renderer.compareLineage = nil
            if let fish = LineageCatalog.observableAnimal(in: world, branchID: branchID, species: .fish) {
                let target = renderer.wildlifeLens(fish, world)
                wildlifeID = fish.id
                transitionCamera(to: target)
            } else {
                say("分岐時点に観察できる小魚個体が見つかりませんでした", 5)
            }
        }
    }

    /// Toggle `Mesh.specimens` comparison for the currently selected butterfly lineage in `world`.
    @discardableResult
    func toggleLineageComparison() -> Bool {
        guard guide, let summary = currentLineageSummary() else { return false }
        if renderer.compareLineage == summary.branchID {
            renderer.compareLineage = nil
            refresh()
            return true
        }
        if summary.species == .fish {
            renderer.compareLineage = nil
            say("小魚の系統は蝶の標本比較の対象外です。E キーで分岐日の水中観察ができます。", 5)
            refresh()
            return false
        }
        if summary.comparison.isReady {
            viewpointTour.stop(keepResume: true)
            renderer.compareLineage = summary.branchID
            until = 0
            refresh()
            return true
        }
        renderer.compareLineage = nil
        if let reason = summary.comparison.unavailableReason(
            inPast: replay != nil,
            canReplayDivergence: summary.availability.isReplayable,
            divergenceStamp: summary.divergenceStamp,
            liveExtinctDay: summary.liveExtinctDay
        ) {
            say(reason, 5)
        }
        refresh()
        return false
    }

    /// Track an observable real animal of the selected lineage in the currently displayed world (`D`).
    @discardableResult
    func trackSelectedLineageAnimal() -> Bool {
        guard guide, let summary = currentLineageSummary() else { return false }
        guard let a = LineageCatalog.observableAnimal(in: world, branchID: summary.branchID, species: summary.species) else {
            if replay == nil && summary.availability.isReplayable {
                say("現在この系統の個体はいません。E キーで分岐当時（\(summary.divergenceStamp)）へ戻れます。", 5)
            } else {
                say("表示中の時点にはこの系統の観察できる個体がいません", 4)
            }
            refresh()
            return false
        }
        let target = renderer.wildlifeLens(a, world)
        recordViewpointBeforeJump(to: target)
        viewpointTour.stop(keepResume: true)
        renderer.compareLineage = nil
        releaseFollow()
        watchFerry = false
        watchBird = false
        inspectedLot = nil
        wildlifeID = a.id
        transitionCamera(to: target)
        refresh()
        return true
    }

    /// Return to present from `LineagePanel`'s "現在へ" button while keeping `Y` open on the same branch.
    func returnToPresentFromLineage() {
        pendingLineagePostAction = nil
        renderer.compareLineage = nil
        returnToPresent(keepJournalOpen: false, keepGuideOpen: true, announce: true)
        refresh()
    }

    /// Keep `renderer.compareLineage` valid if the displayed world changes (e.g. death during live play or scrub).
    func validateActiveLineageComparison() {
        guard let id = renderer.compareLineage else { return }
        if !guide || !LineageComparison.evaluate(in: world, branchID: id).isReady {
            renderer.compareLineage = nil
        }
    }

    /// Reset all world-scoped transient lineage state when switching worlds.
    func resetLineageSessionForWorldChange() {
        selectedLineageID = nil
        selectedLineageArchiveID = nil
        guidePage = 0
        pendingLineagePostAction = nil
        renderer.compareLineage = nil
        lineagePanel.resetForWorldChange()
    }

    /// Handle keyboard commands while `Y` (系統樹) is open (called after `NSText` IME guard in `Input.swift`).
    func handleLineageKeyDown(_ event: NSEvent) -> Bool {
        guard guide, creation == nil else { return false }
        let key = event.charactersIgnoringModifiers?.lowercased() ?? ""
        switch key {
        case "q":
            stepLineageSelection(delta: event.modifierFlags.contains(.shift) ? -1 : 1)
            return true
        case "e":
            if !event.isARepeat { _ = jumpToSelectedLineageDivergence(autoCompare: false) }
            return true
        case "x":
            if event.modifierFlags.contains(.shift) {
                if let summary = currentLineageSummary(), summary.species == .fish {
                    _ = toggleLineageComparison()
                } else {
                    _ = jumpToSelectedLineageDivergence(autoCompare: true)
                }
            } else {
                _ = toggleLineageComparison()
            }
            return true
        case "d":
            if showTalk { return false }
            _ = trackSelectedLineageAnimal()
            return true
        case "\r":
            registerName()
            return true
        default:
            if event.keyCode == 36 || event.keyCode == 76 {
                registerName()
                return true
            }
            return false
        }
    }
}
