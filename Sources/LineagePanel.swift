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

/// Native Liquid Glass interactive Phylogeny / Evolution (`Y`) panel.
/// Supports browsing lineages (`Q`), jumping to exact divergence moments via `Game.replayMoment(.lineage)`,
/// comparing real adult butterfly specimens (`X` / `Mesh.specimens`) even after extinction,
/// routing fish lineages cleanly to underwater observation, and returning accurately to present (`T`).
final class LineagePanel: NSView {
    private final class FlippedBoxView: NSView {
        override var isFlipped: Bool { true }
    }

    weak var game: Game?

    let titleLabel = NSTextField(labelWithString: "系統樹")
    let pageLabel = NSTextField(labelWithString: "")
    let prevBranchButton = NSButton()
    let nextBranchButton = NSButton()
    let returnButton = NSButton()
    let headerDivider = NSBox()

    let statusBanner: NSView = FlippedBoxView()
    let statusLabel = NSTextField(wrappingLabelWithString: "")
    let cancelJumpButton = NSButton()

    let preDivergenceLabel = NSTextField(wrappingLabelWithString: "")

    let treeCard: NSView = FlippedBoxView()
    let speciesBadge = NSTextField(labelWithString: "")
    let branchTitleLabel = NSTextField(wrappingLabelWithString: "")
    let treeBodyLabel = NSTextField(wrappingLabelWithString: "")

    let compareCard: NSView = FlippedBoxView()
    let compareHeaderLabel = NSTextField(labelWithString: "")
    let compareDetailLabel = NSTextField(wrappingLabelWithString: "")

    let compareButton = NSButton()
    let divergenceButton = NSButton()
    let divergenceCompareButton = NSButton()
    let trackButton = NSButton()
    let renameButton = NSButton()

    let footerDivider = NSBox()
    let noticeLabel = NSTextField(wrappingLabelWithString: "")
    let hintLabel = NSTextField(labelWithString: "")

    private(set) var currentSummary: LineageMomentSummary?
    private var lastRenderKey = ""

    override var isFlipped: Bool { true }

    func prepare(_ game: Game) {
        self.game = game

        titleLabel.font = .systemFont(ofSize: 16, weight: .semibold)
        titleLabel.textColor = .labelColor
        titleLabel.isSelectable = false
        addSubview(titleLabel)

        pageLabel.font = .monospacedDigitSystemFont(ofSize: 12, weight: .medium)
        pageLabel.textColor = NSColor.white.withAlphaComponent(0.76)
        pageLabel.isSelectable = false
        addSubview(pageLabel)

        configurePillButton(prevBranchButton, title: "前", action: #selector(pressedPrevBranch), label: "前の系統へ", tip: "前の系統へ切り替える（⇧Q）")
        configurePillButton(nextBranchButton, title: "次 Q", action: #selector(pressedNextBranch), label: "次の系統へ", tip: "次の系統へ切り替える（Q）")
        addSubview(prevBranchButton)
        addSubview(nextBranchButton)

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

        statusBanner.wantsLayer = true
        statusBanner.layer?.cornerRadius = 10
        statusLabel.font = .monospacedDigitSystemFont(ofSize: 12, weight: .medium)
        statusLabel.textColor = .labelColor
        statusLabel.maximumNumberOfLines = 3
        statusLabel.lineBreakMode = .byWordWrapping
        statusLabel.isSelectable = false
        cancelJumpButton.title = "中止"
        cancelJumpButton.bezelStyle = .rounded
        cancelJumpButton.controlSize = .small
        cancelJumpButton.target = self
        cancelJumpButton.action = #selector(pressedCancelJump)
        cancelJumpButton.setAccessibilityLabel("分岐当時への移動を中止")
        cancelJumpButton.toolTip = "進行中の過去移動を中止します"
        statusBanner.addSubview(statusLabel)
        statusBanner.addSubview(cancelJumpButton)
        addSubview(statusBanner)

        preDivergenceLabel.font = .monospacedDigitSystemFont(ofSize: 13, weight: .medium)
        preDivergenceLabel.textColor = .labelColor
        preDivergenceLabel.lineBreakMode = .byWordWrapping
        preDivergenceLabel.maximumNumberOfLines = 0
        preDivergenceLabel.isSelectable = false
        addSubview(preDivergenceLabel)

        treeCard.wantsLayer = true
        treeCard.layer?.cornerRadius = 11
        speciesBadge.font = .systemFont(ofSize: 11, weight: .semibold)
        speciesBadge.alignment = .center
        speciesBadge.wantsLayer = true
        speciesBadge.layer?.cornerRadius = 6
        speciesBadge.isSelectable = false
        branchTitleLabel.font = .systemFont(ofSize: 14.5, weight: .semibold)
        branchTitleLabel.textColor = .labelColor
        branchTitleLabel.lineBreakMode = .byWordWrapping
        branchTitleLabel.maximumNumberOfLines = 2
        branchTitleLabel.isSelectable = false
        treeBodyLabel.font = .monospacedDigitSystemFont(ofSize: 12.5, weight: .regular)
        treeBodyLabel.textColor = NSColor.white.withAlphaComponent(0.90)
        treeBodyLabel.lineBreakMode = .byWordWrapping
        treeBodyLabel.maximumNumberOfLines = 0
        treeBodyLabel.isSelectable = false
        treeCard.addSubview(speciesBadge)
        treeCard.addSubview(branchTitleLabel)
        treeCard.addSubview(treeBodyLabel)
        addSubview(treeCard)

        compareCard.wantsLayer = true
        compareCard.layer?.cornerRadius = 11
        compareHeaderLabel.font = .systemFont(ofSize: 12, weight: .semibold)
        compareHeaderLabel.textColor = .labelColor
        compareHeaderLabel.isSelectable = false
        compareDetailLabel.font = .monospacedDigitSystemFont(ofSize: 12, weight: .regular)
        compareDetailLabel.textColor = NSColor.white.withAlphaComponent(0.86)
        compareDetailLabel.lineBreakMode = .byWordWrapping
        compareDetailLabel.maximumNumberOfLines = 0
        compareDetailLabel.isSelectable = false
        compareCard.addSubview(compareHeaderLabel)
        compareCard.addSubview(compareDetailLabel)
        addSubview(compareCard)

        configureActionButton(compareButton, action: #selector(pressedCompare))
        configureActionButton(divergenceButton, action: #selector(pressedDivergence))
        configureActionButton(divergenceCompareButton, action: #selector(pressedDivergenceCompare))
        configureActionButton(trackButton, action: #selector(pressedTrack))
        configureActionButton(renameButton, action: #selector(pressedRename))
        for btn in [compareButton, divergenceButton, divergenceCompareButton, trackButton, renameButton] {
            addSubview(btn)
        }

        noticeLabel.font = .systemFont(ofSize: 11.5)
        noticeLabel.textColor = NSColor.white.withAlphaComponent(0.76)
        noticeLabel.lineBreakMode = .byWordWrapping
        noticeLabel.maximumNumberOfLines = 2
        noticeLabel.isSelectable = false
        addSubview(noticeLabel)

        hintLabel.font = .systemFont(ofSize: 11)
        hintLabel.textColor = NSColor.white.withAlphaComponent(0.68)
        hintLabel.lineBreakMode = .byTruncatingTail
        hintLabel.isSelectable = false
        addSubview(hintLabel)

        setAccessibilityLabel("系統樹と進化の記録")
    }

    private func configurePillButton(_ btn: NSButton, title: String, action: Selector, label: String, tip: String) {
        btn.title = title
        btn.isBordered = false
        btn.wantsLayer = true
        btn.layer?.cornerRadius = 8
        btn.font = .systemFont(ofSize: 11.5, weight: .medium)
        btn.contentTintColor = .white
        btn.target = self
        btn.action = action
        btn.setAccessibilityLabel(label)
        btn.toolTip = tip
    }

    private func configureActionButton(_ btn: NSButton, action: Selector) {
        btn.isBordered = false
        btn.wantsLayer = true
        btn.layer?.cornerRadius = 9
        btn.font = .systemFont(ofSize: 12.5, weight: .semibold)
        btn.contentTintColor = .white
        btn.imagePosition = .imageLeading
        btn.imageHugsTitle = true
        btn.target = self
        btn.action = action
    }

    private func styleButton(_ btn: NSButton, accent: Bool, active: Bool, highContrast: Bool) {
        let enabled = btn.isEnabled
        if !enabled {
            btn.layer?.backgroundColor = NSColor.white.withAlphaComponent(highContrast ? 0.08 : 0.045).cgColor
            btn.layer?.borderColor = NSColor.white.withAlphaComponent(highContrast ? 0.24 : 0.10).cgColor
            btn.layer?.borderWidth = 0.75
            btn.contentTintColor = NSColor.white.withAlphaComponent(highContrast ? 0.56 : 0.38)
        } else if active {
            btn.layer?.backgroundColor = NSColor.systemCyan.withAlphaComponent(highContrast ? 0.48 : 0.34).cgColor
            btn.layer?.borderColor = NSColor.systemCyan.withAlphaComponent(highContrast ? 0.96 : 0.76).cgColor
            btn.layer?.borderWidth = highContrast ? 1.4 : 1.0
            btn.contentTintColor = .white
        } else if accent {
            btn.layer?.backgroundColor = NSColor.systemBlue.withAlphaComponent(highContrast ? 0.88 : 0.72).cgColor
            btn.layer?.borderColor = NSColor.white.withAlphaComponent(highContrast ? 0.85 : 0.28).cgColor
            btn.layer?.borderWidth = highContrast ? 1.2 : 0.6
            btn.contentTintColor = .white
        } else {
            btn.layer?.backgroundColor = NSColor.white.withAlphaComponent(highContrast ? 0.20 : 0.12).cgColor
            btn.layer?.borderColor = NSColor.white.withAlphaComponent(highContrast ? 0.55 : 0.22).cgColor
            btn.layer?.borderWidth = highContrast ? 1.0 : 0.7
            btn.contentTintColor = .white
        }
    }

    func resetForWorldChange() {
        currentSummary = nil
        lastRenderKey = ""
    }

    func update(_ game: Game, available: NSRect, scale: CGFloat) {
        self.game = game

        let branches = game.visibleLineageBranches()
        let selected = game.selectedLineageBranch()
        let inPast = game.replay != nil || game.pendingMoment != nil
        let isLoading = game.pendingMoment != nil
        let highContrast = NSWorkspace.shared.accessibilityDisplayShouldIncreaseContrast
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
            "\(highContrast)",
            "\(Int(available.width))x\(Int(available.height)):\(Int(scale * 100))"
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

        let panelW: CGFloat = 396
        let inset: CGFloat = 15
        let span = panelW - inset * 2
        var y: CGFloat = 14

        // 1. Header row (leaving 38pt on right for Game's shared close button `buttons[41]`)
        titleLabel.frame = NSRect(x: inset, y: y, width: 64, height: 22)

        let showPager = !branches.isEmpty
        pageLabel.isHidden = !showPager
        prevBranchButton.isHidden = branches.count <= 1
        nextBranchButton.isHidden = branches.count <= 1
        if let selected, let idx = branches.firstIndex(where: { $0.id == selected.id }) {
            pageLabel.stringValue = "\(idx + 1) / \(branches.count)"
            pageLabel.textColor = NSColor.white.withAlphaComponent(highContrast ? 0.94 : 0.76)
            pageLabel.frame = NSRect(x: inset + 64, y: y + 3, width: 42, height: 18)
            if branches.count > 1 {
                styleButton(prevBranchButton, accent: false, active: false, highContrast: highContrast)
                styleButton(nextBranchButton, accent: false, active: false, highContrast: highContrast)
                prevBranchButton.frame = NSRect(x: inset + 108, y: y, width: 32, height: 22)
                nextBranchButton.frame = NSRect(x: inset + 144, y: y, width: 46, height: 22)
            }
        }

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

        // 2. Past / loading status strip
        statusBanner.isHidden = !inPast
        if inPast {
            cancelJumpButton.isHidden = !isLoading
            let text: String
            if let pending = game.pendingMoment {
                text = "過去へ移動中…  \(pending.job.date.isEmpty ? pending.request.label : pending.job.date)"
            } else if let s = summary, s.isAtDivergenceMoment {
                var line = "分岐当時を表示中　\(s.displayedDay)日目 \(s.displayedClock)（過去・静止中）"
                if s.isLiveHorizon {
                    if let extDay = s.liveExtinctDay {
                        line += "\n現在（\(s.liveDay)日目）：\(extDay)日目に絶滅　／　当時：生存中"
                    } else {
                        line += "\n現在（\(s.liveDay)日目）：生存 \(s.livePopulation)匹　／　当時：生存 \(s.displayedPopulation)匹"
                    }
                }
                text = line
            } else {
                text = "過去を表示中　\(w.day)日目 \(w.clockLabel)（過去・編集不可）"
            }
            statusLabel.stringValue = text
            let cancelW: CGFloat = isLoading ? 56 : 0
            let labelW = span - 20 - (isLoading ? cancelW + 8 : 0)
            let h = min(54, max(18, ceil(statusLabel.cell!.cellSize(forBounds: NSRect(x: 0, y: 0, width: labelW, height: 72)).height) + 2))
            let bannerH = max(32, h + 14)
            statusBanner.frame = NSRect(x: inset, y: y, width: span, height: bannerH)
            statusBanner.layer?.backgroundColor = NSColor.systemBlue.withAlphaComponent(highContrast ? 0.34 : 0.22).cgColor
            statusBanner.layer?.borderColor = NSColor.systemCyan.withAlphaComponent(highContrast ? 0.85 : 0.45).cgColor
            statusBanner.layer?.borderWidth = highContrast ? 1.2 : 0.8
            statusLabel.frame = NSRect(x: 10, y: (bannerH - h) * 0.5, width: labelW, height: h)
            if isLoading {
                cancelJumpButton.frame = NSRect(x: span - 10 - cancelW, y: (bannerH - 22) * 0.5, width: cancelW, height: 22)
            }
            y += bannerH + 8
        }

        // 3. Pre-divergence view (no branches visible yet)
        guard let summary else {
            preDivergenceLabel.isHidden = false
            treeCard.isHidden = true
            compareCard.isHidden = true
            compareButton.isHidden = true
            divergenceButton.isHidden = true
            divergenceCompareButton.isHidden = true
            trackButton.isHidden = true
            renameButton.isHidden = true
            noticeLabel.isHidden = true

            let preText = game.preDivergenceGuideText(w)
            preDivergenceLabel.stringValue = preText
            let preH = ceil(preDivergenceLabel.cell!.cellSize(forBounds: NSRect(x: 0, y: 0, width: span, height: 400)).height) + 4
            preDivergenceLabel.frame = NSRect(x: inset, y: y, width: span, height: preH)
            y += preH + 10

            footerDivider.frame = NSRect(x: inset, y: y, width: span, height: 1)
            y += 7
            hintLabel.stringValue = inPast ? "T 現在へ戻る　Y / Esc 閉じる" : "Y / Esc 閉じる"
            hintLabel.textColor = NSColor.white.withAlphaComponent(highContrast ? 0.88 : 0.66)
            hintLabel.frame = NSRect(x: inset, y: y, width: span, height: 15)
            y += 22

            applyFittedFrame(panelW: panelW, totalH: y, available: available, scale: scale)
            return
        }

        // Compact top-bar comparison mode so BOTH butterflies stay 100% unobstructed on screen!
        let isFish = summary.species == .fish
        let isComparingThis = !isFish && game.renderer.compareLineage == summary.branchID && summary.comparison.isReady
        if isComparingThis, case .ready(_, let ancestor, let descendant, let aAdults, let dAdults, _, _) = summary.comparison {
            let barW: CGFloat = min(620, max(480, available.width / max(0.5, scale)))
            let barSpan = barW - inset * 2
            let b = summary.referenceBranch

            preDivergenceLabel.isHidden = true
            statusBanner.isHidden = true
            treeCard.isHidden = true
            compareCard.isHidden = true
            divergenceButton.isHidden = true
            divergenceCompareButton.isHidden = true
            trackButton.isHidden = true
            renameButton.isHidden = true
            noticeLabel.isHidden = true
            footerDivider.isHidden = true
            headerDivider.isHidden = false
            pageLabel.isHidden = branches.count <= 1
            prevBranchButton.isHidden = branches.count <= 1
            nextBranchButton.isHidden = branches.count <= 1

            var cy: CGFloat = 11
            let momentLabel = summary.isAtDivergenceMoment
                ? "分岐当時 \(summary.displayedDay)日目 \(summary.displayedClock)・過去"
                : (summary.isReplay ? "\(summary.displayedDay)日目 \(summary.displayedClock)・過去" : "\(summary.liveDay)日目 \(summary.displayedClock)・現在")
            titleLabel.stringValue = "同寸比較（\(momentLabel)）"
            titleLabel.font = .systemFont(ofSize: 14, weight: .semibold)

            // Right-aligned action buttons in row 1 (leaving 40pt on right for shared close button `buttons[41]`)
            var rightX = barW - 44
            returnButton.isHidden = !inPast
            if inPast {
                returnButton.layer?.backgroundColor = NSColor.systemBlue.withAlphaComponent(highContrast ? 0.92 : 0.78).cgColor
                returnButton.layer?.borderColor = NSColor.white.withAlphaComponent(highContrast ? 0.85 : 0.25).cgColor
                returnButton.layer?.borderWidth = highContrast ? 1.2 : 0.5
                let retW: CGFloat = 82
                rightX -= retW
                returnButton.frame = NSRect(x: rightX, y: cy - 2, width: retW, height: 24)
                rightX -= 6
            }
            compareButton.isHidden = false
            compareButton.title = "比較を閉じる（X）"
            compareButton.isEnabled = true
            compareButton.image = NSImage(systemSymbolName: "square.split.2x1", accessibilityDescription: nil)
            compareButton.setAccessibilityLabel("標本比較を閉じる")
            compareButton.toolTip = "標本比較を閉じて系統樹と世界の表示へ戻ります（X）"
            styleButton(compareButton, accent: false, active: true, highContrast: highContrast)
            let closeCompW: CGFloat = 136
            rightX -= closeCompW
            compareButton.frame = NSRect(x: rightX, y: cy - 2, width: closeCompW, height: 24)

            if branches.count > 1, let idx = branches.firstIndex(where: { $0.id == b.id }) {
                let nextW: CGFloat = 44
                let prevW: CGFloat = 30
                rightX -= 8 + nextW
                nextBranchButton.frame = NSRect(x: rightX, y: cy - 1, width: nextW, height: 22)
                rightX -= 4 + prevW
                prevBranchButton.frame = NSRect(x: rightX, y: cy - 1, width: prevW, height: 22)
                styleButton(prevBranchButton, accent: false, active: false, highContrast: highContrast)
                styleButton(nextBranchButton, accent: false, active: false, highContrast: highContrast)
                pageLabel.stringValue = "\(idx + 1)/\(branches.count)"
                let pgW: CGFloat = 32
                rightX -= 4 + pgW
                pageLabel.frame = NSRect(x: rightX, y: cy + 2, width: pgW, height: 18)
            }
            titleLabel.frame = NSRect(x: inset, y: cy, width: max(120, rightX - inset - 8), height: 20)
            cy += 26

            headerDivider.frame = NSRect(x: inset, y: cy, width: barSpan, height: 1)
            cy += 6

            let ancestorLabel = summary.parentName ?? "祖先群"
            var specimenLine = "左 \(ancestorLabel) #\(ancestor.id)（成体\(aAdults)匹中）　／　右 \(b.name) #\(descendant.id)（成体\(dAdults)匹中）"
            if summary.isReplay && summary.isLiveHorizon, let liveExt = summary.liveExtinctDay {
                specimenLine += "　｜　現在：\(liveExt)日目に絶滅"
            } else if summary.hasNameChangedSinceDisplayed, let shown = summary.displayedBranch {
                specimenLine += "　｜　当時：\(shown.name)"
            }
            compareDetailLabel.isHidden = false
            compareDetailLabel.stringValue = specimenLine
            // Reuse hintLabel & a lightweight direct placement inside LineagePanel via noticeLabel for specimen info
            noticeLabel.isHidden = false
            noticeLabel.stringValue = specimenLine
            noticeLabel.textColor = .labelColor
            let specH = ceil(noticeLabel.cell!.cellSize(forBounds: NSRect(x: 0, y: 0, width: barSpan, height: 40)).height) + 1
            noticeLabel.frame = NSRect(x: inset, y: cy, width: barSpan, height: specH)
            cy += specH + 3

            hintLabel.stringValue = inPast
                ? "同寸・同じ光（実個体の遺伝情報のまま）　X 比較を閉じる　T 現在へ　Esc 閉じる"
                : "同寸・同じ光（実個体の遺伝情報のまま）　X 比較を閉じる　E 分岐当時へ　Esc 閉じる"
            hintLabel.textColor = NSColor.white.withAlphaComponent(highContrast ? 0.88 : 0.68)
            hintLabel.frame = NSRect(x: inset, y: cy, width: barSpan, height: 15)
            cy += 22

            let k = max(0.1, min(scale, available.width / barW, available.height / cy))
            let content = NSSize(width: barW * k, height: cy * k)
            frame = NSRect(
                x: available.midX - content.width * 0.5,
                y: available.maxY - content.height,
                width: content.width,
                height: content.height
            )
            bounds = NSRect(x: 0, y: 0, width: barW, height: cy)
            return
        }

        titleLabel.stringValue = "系統樹"
        titleLabel.font = .systemFont(ofSize: 16, weight: .semibold)
        footerDivider.isHidden = false
        preDivergenceLabel.isHidden = true
        treeCard.isHidden = false
        compareCard.isHidden = false

        // 4. Phylogenetic tree & lineage metadata card
        speciesBadge.stringValue = isFish ? "小魚・架空種" : "蝶・架空種"
        speciesBadge.textColor = .white
        speciesBadge.layer?.backgroundColor = (isFish
            ? NSColor.systemTeal.withAlphaComponent(highContrast ? 0.72 : 0.52)
            : NSColor.systemOrange.withAlphaComponent(highContrast ? 0.72 : 0.52)).cgColor

        let b = summary.referenceBranch
        var titleLine = "\(b.name)　#\(b.id)"
        if summary.hasNameChangedSinceDisplayed, let shown = summary.displayedBranch {
            titleLine += "（当時：\(shown.name)）"
        }
        branchTitleLabel.stringValue = titleLine

        let timeContext = summary.isReplay ? "表示時点（\(summary.displayedDay)日目 \(summary.displayedClock)）" : "現在（\(summary.liveDay)日目 \(summary.displayedClock)）"
        var lines = [String]()
        lines.append("共通祖先　\(summary.species.name)　\(summary.isReplay ? "当時" : "現存") \(summary.displayedAncestorTotal)匹（成体 \(summary.displayedAncestorAdults)匹）")
        if let parentName = summary.parentName, let parentID = summary.parentID {
            lines.append("└ 親系統　\(parentName)　#\(parentID)")
        }
        lines.append("分岐した日：\(summary.divergenceStamp)　第\(b.generation)世代　\(b.region)")

        // Clear distinction between displayed-moment state and live state (especially extinction)
        if summary.isReplay {
            if summary.displayedBranch == nil {
                lines.append("当時の状態：分岐前（未発生）")
            } else if let dispExt = summary.displayedExtinctDay {
                lines.append("当時の状態：\(dispExt)日目に絶滅（当時 0匹）")
            } else {
                lines.append("当時の状態：生存 \(summary.displayedPopulation)匹（成体 \(summary.displayedDescendantAdults)匹）")
            }
            if summary.isLiveHorizon {
                if let liveExt = summary.liveExtinctDay {
                    lines.append("現在の記録：\(liveExt)日目に絶滅（現在 0匹）")
                } else {
                    lines.append("現在の記録：生存 \(summary.livePopulation)匹")
                }
            }
        } else {
            if let liveExt = summary.liveExtinctDay {
                lines.append("現在の状態：\(liveExt)日目に絶滅（現在 0匹）")
            } else {
                lines.append("現在の状態：現存 \(summary.displayedPopulation)匹（成体 \(summary.displayedDescendantAdults)匹）")
            }
        }

        let d0 = b.differences
        lines.append(String(format: "分岐時の形質差　色素 %+.2f　斑紋 %+.2f　探索 %+.2f", d0.x, d0.y, d0.z))
        lines.append("求愛受容率の比 \(Int(b.acceptance * 100))%　／　\(isFish ? "水中餌" : "花蜜")累計 \(Int(b.nectar))")
        treeBodyLabel.stringValue = lines.joined(separator: "\n")

        let cardPad: CGFloat = 10
        let innerW = span - cardPad * 2
        let badgeW: CGFloat = 80
        speciesBadge.frame = NSRect(x: cardPad, y: cardPad, width: badgeW, height: 18)
        let titleX = cardPad + badgeW + 8
        let titleW = span - titleX - cardPad
        let titleH = min(38, max(20, ceil(branchTitleLabel.cell!.cellSize(forBounds: NSRect(x: 0, y: 0, width: titleW, height: 48)).height) + 1))
        branchTitleLabel.frame = NSRect(x: titleX, y: cardPad - 1, width: titleW, height: titleH)
        let bodyY = cardPad + max(20, titleH) + 6
        let bodyH = ceil(treeBodyLabel.cell!.cellSize(forBounds: NSRect(x: 0, y: 0, width: innerW, height: 320)).height) + 2
        treeBodyLabel.frame = NSRect(x: cardPad, y: bodyY, width: innerW, height: bodyH)
        let treeCardH = bodyY + bodyH + cardPad
        treeCard.frame = NSRect(x: inset, y: y, width: span, height: treeCardH)
        treeCard.layer?.backgroundColor = NSColor.white.withAlphaComponent(highContrast ? 0.11 : 0.06).cgColor
        treeCard.layer?.borderColor = NSColor.white.withAlphaComponent(highContrast ? 0.30 : 0.12).cgColor
        treeCard.layer?.borderWidth = highContrast ? 1.0 : 0.6
        y += treeCardH + 8

        // 5. Comparison / Underwater observation card
        if isFish {
            compareHeaderLabel.stringValue = "小魚の分岐観察（水中）"
            compareHeaderLabel.textColor = .systemTeal
            var fishLines = [String]()
            fishLines.append("小魚の系統は蝶の標本比較（X）の対象外です。")
            if summary.isAtDivergenceMoment {
                fishLines.append("分岐当日（\(summary.displayedDay)日目 \(summary.displayedClock)）：祖先群 \(summary.displayedAncestorTotal)匹 ／ 新系統 \(summary.displayedPopulation)匹")
            } else {
                fishLines.append("\(timeContext)：祖先群 \(summary.displayedAncestorTotal)匹 ／ 新系統 \(summary.displayedPopulation)匹")
                if summary.availability.isReplayable {
                    fishLines.append("「分岐日の水中へ（E）」で\(summary.divergenceStamp)の川の中を観察できます。")
                } else if let exp = summary.availability.explanation {
                    fishLines.append(exp)
                }
            }
            compareDetailLabel.stringValue = fishLines.joined(separator: "\n")
            compareCard.layer?.backgroundColor = NSColor.systemTeal.withAlphaComponent(highContrast ? 0.18 : 0.10).cgColor
            compareCard.layer?.borderColor = NSColor.systemTeal.withAlphaComponent(highContrast ? 0.62 : 0.32).cgColor
            compareCard.layer?.borderWidth = 0.9
        } else {
            let ancestorLabel = summary.parentName ?? "祖先群"
            let momentTag = summary.isAtDivergenceMoment ? "分岐当時の実個体" : (summary.isReplay ? "過去の実個体" : "現在の実個体")
            switch summary.comparison {
            case .ready(_, let ancestor, let descendant, let aAdults, let dAdults, _, _):
                compareHeaderLabel.stringValue = isComparingThis
                    ? "同寸・同光 標本比較中（\(momentTag)）"
                    : "同寸・同光 標本比較（\(momentTag)）"
                compareHeaderLabel.textColor = isComparingThis ? .systemCyan : .labelColor
                let detail = [
                    "時点：\(summary.displayedDay)日目 \(summary.displayedClock)（\(summary.isReplay ? "過去" : "現在")）",
                    "左 \(ancestorLabel) #\(ancestor.id)（成体\(aAdults)匹中） ／ 右 \(b.name) #\(descendant.id)（成体\(dAdults)匹中）",
                    "実在成体の遺伝情報を変更せず同倍率・同じ光で表示します"
                ].joined(separator: "\n")
                compareDetailLabel.stringValue = detail
                if isComparingThis {
                    compareCard.layer?.backgroundColor = NSColor.systemBlue.withAlphaComponent(highContrast ? 0.34 : 0.22).cgColor
                    compareCard.layer?.borderColor = NSColor.systemCyan.withAlphaComponent(highContrast ? 0.92 : 0.65).cgColor
                    compareCard.layer?.borderWidth = highContrast ? 1.4 : 1.0
                } else {
                    compareCard.layer?.backgroundColor = NSColor.white.withAlphaComponent(highContrast ? 0.10 : 0.055).cgColor
                    compareCard.layer?.borderColor = NSColor.white.withAlphaComponent(highContrast ? 0.32 : 0.12).cgColor
                    compareCard.layer?.borderWidth = highContrast ? 1.0 : 0.6
                }
            default:
                compareHeaderLabel.stringValue = "標本比較は現在利用できません"
                compareHeaderLabel.textColor = .systemOrange
                var reason = summary.comparison.unavailableReason(
                    inPast: summary.isReplay,
                    canReplayDivergence: summary.availability.isReplayable,
                    divergenceStamp: summary.divergenceStamp,
                    liveExtinctDay: summary.liveExtinctDay
                ) ?? "比較対象が揃っていません。"
                if !summary.availability.isReplayable, let availReason = summary.availability.explanation {
                    reason += "\n" + availReason
                }
                compareDetailLabel.stringValue = reason
                compareCard.layer?.backgroundColor = NSColor.systemOrange.withAlphaComponent(highContrast ? 0.20 : 0.11).cgColor
                compareCard.layer?.borderColor = NSColor.systemOrange.withAlphaComponent(highContrast ? 0.72 : 0.38).cgColor
                compareCard.layer?.borderWidth = 0.9
            }
        }

        compareHeaderLabel.frame = NSRect(x: cardPad, y: cardPad, width: innerW, height: 16)
        let compH = ceil(compareDetailLabel.cell!.cellSize(forBounds: NSRect(x: 0, y: 0, width: innerW, height: 200)).height) + 2
        compareDetailLabel.frame = NSRect(x: cardPad, y: cardPad + 20, width: innerW, height: compH)
        let compCardH = cardPad + 20 + compH + cardPad
        compareCard.frame = NSRect(x: inset, y: y, width: span, height: compCardH)
        y += compCardH + 8

        // 6. Action buttons
        let gap: CGFloat = 8
        let halfW = floor((span - gap) * 0.5)
        let btnH: CGFloat = 28

        if isFish {
            compareButton.isHidden = true
            divergenceCompareButton.isHidden = true
            divergenceButton.isHidden = false

            if summary.isAtDivergenceMoment {
                divergenceButton.title = "分岐日の水中を表示中"
                divergenceButton.isEnabled = false
                divergenceButton.toolTip = "分岐当日の時点を表示しています"
            } else if summary.availability.isReplayable {
                divergenceButton.title = "分岐日の水中へ（E）"
                divergenceButton.isEnabled = !isLoading
                divergenceButton.toolTip = "\(summary.divergenceStamp)へ戻り、分岐した小魚を水中で観察します（E）"
            } else {
                divergenceButton.title = "分岐日は再生不可"
                divergenceButton.isEnabled = false
                divergenceButton.toolTip = summary.availability.explanation ?? "分岐時点を再生できません"
            }
            divergenceButton.image = NSImage(systemSymbolName: "water.waves", accessibilityDescription: nil)
            divergenceButton.setAccessibilityLabel(divergenceButton.title)
            styleButton(divergenceButton, accent: divergenceButton.isEnabled, active: false, highContrast: highContrast)
            divergenceButton.frame = NSRect(x: inset, y: y, width: span, height: btnH)
            y += btnH + 7
        } else {
            compareButton.isHidden = false
            divergenceButton.isHidden = false

            if isComparingThis {
                compareButton.title = "比較を閉じる（X）"
                compareButton.isEnabled = true
                compareButton.toolTip = "標本比較を終了して世界の表示へ戻ります（X）"
            } else if summary.comparison.isReady {
                compareButton.title = summary.isAtDivergenceMoment
                    ? "分岐時の成体を比較（X）"
                    : (summary.isReplay ? "この時点を比較（X）" : "現在の成体を比較（X）")
                compareButton.isEnabled = !isLoading
                compareButton.toolTip = "表示中の実在成体を同寸・同じ光で並べます（X）"
            } else {
                compareButton.title = "同寸比較（X）"
                compareButton.isEnabled = false
                compareButton.toolTip = summary.comparison.unavailableReason(
                    inPast: summary.isReplay,
                    canReplayDivergence: summary.availability.isReplayable,
                    divergenceStamp: summary.divergenceStamp,
                    liveExtinctDay: summary.liveExtinctDay
                )
            }
            compareButton.image = NSImage(systemSymbolName: "square.split.2x1", accessibilityDescription: nil)
            compareButton.setAccessibilityLabel(compareButton.title)
            styleButton(compareButton, accent: summary.isAtDivergenceMoment && summary.comparison.isReady && !isComparingThis, active: isComparingThis, highContrast: highContrast)

            if summary.isAtDivergenceMoment {
                divergenceButton.title = "分岐当時を表示中"
                divergenceButton.isEnabled = false
                divergenceButton.toolTip = "現在この系統の分岐当時（\(summary.divergenceStamp)）を表示しています"
            } else if summary.availability.isReplayable {
                divergenceButton.title = "分岐当時へ（E）"
                divergenceButton.isEnabled = !isLoading
                divergenceButton.toolTip = "\(summary.divergenceStamp)へ戻り、当時の蝶や環境を観察します（E）"
            } else {
                divergenceButton.title = "分岐当時は再生不可"
                divergenceButton.isEnabled = false
                divergenceButton.toolTip = summary.availability.explanation ?? "分岐時点を再生できません"
            }
            divergenceButton.image = NSImage(systemSymbolName: "clock.arrow.circlepath", accessibilityDescription: nil)
            divergenceButton.setAccessibilityLabel(divergenceButton.title)
            styleButton(divergenceButton, accent: false, active: false, highContrast: highContrast)

            compareButton.frame = NSRect(x: inset, y: y, width: halfW, height: btnH)
            divergenceButton.frame = NSRect(x: inset + halfW + gap, y: y, width: span - halfW - gap, height: btnH)
            y += btnH + 7

            // Dedicated one-click "分岐当時で比較" button whenever not yet at the divergence moment and replayable.
            let showOneClick = !summary.isAtDivergenceMoment && summary.availability.isReplayable
            divergenceCompareButton.isHidden = !showOneClick
            if showOneClick {
                divergenceCompareButton.title = "分岐当時（\(summary.divergenceStamp)）で比較（⇧X）"
                divergenceCompareButton.isEnabled = !isLoading
                divergenceCompareButton.image = NSImage(systemSymbolName: "sparkles.rectangle.stack", accessibilityDescription: nil)
                divergenceCompareButton.setAccessibilityLabel("分岐当時へ移動して同寸比較")
                divergenceCompareButton.toolTip = "\(summary.divergenceStamp)へ戻り、当時の両群の実在成体を並べて比較します（⇧X）"
                styleButton(divergenceCompareButton, accent: !summary.comparison.isReady, active: false, highContrast: highContrast)
                divergenceCompareButton.frame = NSRect(x: inset, y: y, width: span, height: btnH)
                y += btnH + 7
            }
        }

        // Secondary row: Track (D) + Rename (Return, strictly disabled in past!)
        trackButton.isHidden = false
        renameButton.isHidden = false

        let canTrack = summary.observableTrackTargetID != nil && !isLoading
        trackButton.title = isFish ? "水中観察（D）" : "個体を追跡（D）"
        trackButton.isEnabled = canTrack
        trackButton.image = NSImage(systemSymbolName: isFish ? "eye" : "scope", accessibilityDescription: nil)
        trackButton.setAccessibilityLabel(trackButton.title)
        trackButton.toolTip = canTrack
            ? "表示中の時点にいる新系統の個体を追跡します（D）"
            : "表示中の時点には観察できる新系統の個体がいません"
        styleButton(trackButton, accent: false, active: false, highContrast: highContrast)

        let canRename = !inPast
        renameButton.title = inPast ? "過去再生中は命名不可" : "名前をつける（↵）"
        renameButton.isEnabled = canRename
        renameButton.image = NSImage(systemSymbolName: "pencil", accessibilityDescription: nil)
        renameButton.setAccessibilityLabel(renameButton.title)
        renameButton.toolTip = inPast
            ? "過去再生中は系統の名前を変更できません。現在へ戻ってから命名してください。"
            : "この系統に名前をつけます（Return）"
        styleButton(renameButton, accent: false, active: false, highContrast: highContrast)

        trackButton.frame = NSRect(x: inset, y: y, width: halfW, height: btnH)
        renameButton.frame = NSRect(x: inset + halfW + gap, y: y, width: span - halfW - gap, height: btnH)
        y += btnH + 9

        // 7. Footer notices & shortcut hint
        var notices = [String]()
        if summary.newsEvicted && summary.availability.isReplayable {
            notices.append("できごと履歴（200件）から押し出された分岐でも、系統の記録から再現できます")
        }
        if !summary.availability.isReplayable, let exp = summary.availability.explanation, isFish {
            notices.append(exp)
        }
        let noticeText = notices.joined(separator: " / ")
        noticeLabel.isHidden = noticeText.isEmpty

        footerDivider.frame = NSRect(x: inset, y: y, width: span, height: 1)
        y += 7
        if !noticeText.isEmpty {
            noticeLabel.stringValue = noticeText
            noticeLabel.textColor = NSColor.white.withAlphaComponent(highContrast ? 0.92 : 0.74)
            let nh = ceil(noticeLabel.cell!.cellSize(forBounds: NSRect(x: 0, y: 0, width: span, height: 50)).height) + 2
            noticeLabel.frame = NSRect(x: inset, y: y, width: span, height: nh)
            y += nh + 4
        }

        if isFish {
            hintLabel.stringValue = inPast
                ? "Q 次の系統　E 分岐日の水中へ　D 水中観察　T 現在へ　Esc 閉じる"
                : "Q 次の系統　E 分岐日の水中へ　D 水中観察　↵ 命名　Esc 閉じる"
        } else {
            hintLabel.stringValue = inPast
                ? "Q 次の系統　E 分岐当時へ　X 比較　D 追跡　T 現在へ　Esc 閉じる"
                : "Q 次の系統　E 分岐当時へ　X 比較　D 追跡　↵ 命名　Esc 閉じる"
        }
        hintLabel.textColor = NSColor.white.withAlphaComponent(highContrast ? 0.88 : 0.66)
        hintLabel.frame = NSRect(x: inset, y: y, width: span, height: 15)
        y += 22

        applyFittedFrame(panelW: panelW, totalH: y, available: available, scale: scale)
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

    /// Pre-divergence text shared between `LineagePanel` and `fieldGuide(_:)`.
    func preDivergenceGuideText(_ w: World) -> String {
        guard let d = w.ecology.divergence else { return "観察中" }
        let n = w.ecology.animals.filter { $0.species == .butterfly && $0.branch == nil }.count
        let status = w.tick < d.crossingAt ? "川で隔離" : "両岸を往来"
        let west = w.ecology.animals.filter { $0.species == .butterfly && $0.p.x < 0 }.count
        return [
            "蝶の系統樹　　\(status)",
            "",
            "共通祖先　里の蝶　現在 \(n) 匹",
            "西岸　\(west) 匹　　東岸　\(n - west) 匹",
            "",
            "両岸の成体 第\(d.observedGeneration)世代",
            "複数形質の差が続いた世代　\(d.streak)",
            "",
            "まだ分岐した系統はありません"
        ].joined(separator: "\n")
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
