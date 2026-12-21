import AppKit

// Dedicated native glass panel displaying the real 7-day Japanese water budget:
// - Compact chronological village-water trend strip (oldest -> newest, up to 7 days)
//   marking pond-release days with both color and shape (diamond) and in-progress/partial days.
// - Styled scrollable 7-day inflow/outflow breakdown preserving WaterLedger's exact text.
// Read-only with respect to World/Archive/WaterLedger; safe in live, replay, classic, and narrow layouts.
final class WaterBudgetPanel: NSView {
    private final class FlippedDocView: NSView {
        override var isFlipped: Bool { true }
    }

    struct TrendPoint: Equatable {
        var day: Int
        var water: Float
        var pondReleased: Bool
        var inProgress: Bool
        var partial: Bool
    }

    final class TrendStripView: NSView {
        var points: [TrendPoint] = [] {
            didSet {
                if oldValue != points {
                    updateAccessibility()
                    needsDisplay = true
                }
            }
        }
        var highContrast = false {
            didSet { if oldValue != highContrast { needsDisplay = true } }
        }
        private(set) var accessibilitySummary = ""

        override var isFlipped: Bool { true }
        override func isAccessibilityElement() -> Bool { true }
        override func accessibilityRole() -> NSAccessibility.Role? { .group }

        private func updateAccessibility() {
            guard !points.isEmpty else {
                accessibilitySummary = "村の備蓄推移の実測データなし"
                setAccessibilityLabel(accessibilitySummary)
                return
            }
            let items = points.map { p -> String in
                var tags: [String] = []
                if p.inProgress { tags.append("集計中") }
                else if p.partial { tags.append("途中") }
                if p.pondReleased { tags.append("ため池放流") }
                let val = String(format: "%.1f", abs(p.water) < 0.05 ? 0 : p.water)
                if tags.isEmpty { return "\(p.day)日目 \(val)" }
                return "\(p.day)日目 \(val)（\(tags.joined(separator: "・"))）"
            }
            accessibilitySummary = "直近\(points.count)日間の村の備蓄推移（古い順）。\(items.joined(separator: "、"))。"
            setAccessibilityLabel(accessibilitySummary)
        }

        override func draw(_ dirtyRect: NSRect) {
            guard !points.isEmpty else { return }
            let b = bounds
            let padX: CGFloat = 2
            let headerFont = NSFont.systemFont(ofSize: 12, weight: .semibold)
            let legendFont = NSFont.systemFont(ofSize: 11, weight: .regular)
            let numFont = NSFont.monospacedDigitSystemFont(ofSize: 12, weight: .semibold)
            let daySize: CGFloat = points.contains { $0.day > 9999 } ? 10 : 11
            let dayFont = NSFont.monospacedDigitSystemFont(ofSize: daySize, weight: .regular)
            let dayBoldFont = NSFont.monospacedDigitSystemFont(ofSize: daySize, weight: .semibold)
            let softInk = highContrast ? NSColor.labelColor : NSColor.inspectorCaption
            let brightInk = NSColor.labelColor

            // Top row: unit label (left) + shape-based legend (right)
            let titleStr = NSAttributedString(
                string: "村の備蓄（古い順）",
                attributes: [.font: headerFont, .foregroundColor: softInk]
            )
            titleStr.draw(at: NSPoint(x: padX, y: 6))

            let hasPartial = points.contains { $0.partial }
            let legendText = hasPartial ? "◆ 池放流  ┆ 集計中  · 途中" : "◆ 池放流  ┆ 集計中"
            let legendStr = NSAttributedString(
                string: legendText,
                attributes: [.font: legendFont, .foregroundColor: softInk]
            )
            legendStr.draw(at: NSPoint(x: b.width - padX - legendStr.size().width, y: 6.5))

            // Plot geometry
            let axisLeft: CGFloat = padX + 26
            let plotRight: CGFloat = b.width - padX
            let plotW = max(40, plotRight - axisLeft)
            let plotTop: CGFloat = 50
            let plotBottom: CGFloat = 102
            let plotH = plotBottom - plotTop

            let peak = points.map(\.water).max() ?? 0
            let yMax: Float = min(180, max(60, ceil(peak / 30) * 30))

            // Top scale tick & sluice threshold (30) subtle reference line
            let capLabel = NSAttributedString(
                string: "\(Int(yMax))",
                attributes: [.font: NSFont.monospacedDigitSystemFont(ofSize: 10.5, weight: .regular),
                             .foregroundColor: softInk]
            )
            capLabel.draw(at: NSPoint(x: axisLeft - capLabel.size().width - 4, y: plotTop - 5))

            let ref30Y = plotBottom - CGFloat(30.0 / yMax) * plotH
            NSColor.labelColor.withAlphaComponent(highContrast ? 0.34 : 0.16).setStroke()
            let refPath = NSBezierPath()
            refPath.lineWidth = 0.8
            refPath.setLineDash([3, 3], count: 2, phase: 0)
            refPath.move(to: NSPoint(x: axisLeft, y: ref30Y))
            refPath.line(to: NSPoint(x: plotRight, y: ref30Y))
            refPath.stroke()

            let refLabel = NSAttributedString(
                string: "30",
                attributes: [.font: NSFont.monospacedDigitSystemFont(ofSize: 10.5, weight: .regular),
                             .foregroundColor: softInk]
            )
            refLabel.draw(at: NSPoint(x: axisLeft - refLabel.size().width - 4, y: ref30Y - 5.5))

            // Baseline
            NSColor.labelColor.withAlphaComponent(highContrast ? 0.50 : 0.28).setStroke()
            let basePath = NSBezierPath()
            basePath.lineWidth = 1.0
            basePath.move(to: NSPoint(x: axisLeft, y: plotBottom))
            basePath.line(to: NSPoint(x: plotRight, y: plotBottom))
            basePath.stroke()

            // Bars (1 to 7 days cleanly spaced; narrow count stays comfortably centered)
            let n = points.count
            let slotW = plotW / CGFloat(max(n, 1))
            let barW = min(32.0, max(16.0, slotW * 0.54))

            for (idx, p) in points.enumerated() {
                let cx = axisLeft + slotW * (CGFloat(idx) + 0.5)
                let clamped = max(0, min(yMax, p.water))
                let barH = max(2.0, CGFloat(clamped / yMax) * plotH)
                let rect = NSRect(x: cx - barW * 0.5, y: plotBottom - barH, width: barW, height: barH)

                let fillCol: NSColor
                let strokeCol: NSColor
                if p.pondReleased {
                    fillCol = NSColor.controlAccentColor.withAlphaComponent(p.inProgress ? 0.50 : 0.90)
                    strokeCol = highContrast ? .labelColor : .controlAccentColor
                } else {
                    fillCol = NSColor.systemGray.withAlphaComponent(p.inProgress ? 0.25 : 0.60)
                    strokeCol = p.inProgress || highContrast ? .labelColor : .secondaryLabelColor
                }

                let barPath = NSBezierPath(roundedRect: rect, xRadius: 3.0, yRadius: 3.0)
                fillCol.setFill()
                barPath.fill()

                strokeCol.setStroke()
                barPath.lineWidth = p.pondReleased ? 1.3 : 1.0
                if p.inProgress {
                    barPath.setLineDash([3.0, 2.0], count: 2, phase: 0)
                } else if p.partial {
                    barPath.setLineDash([1.5, 2.0], count: 2, phase: 0)
                }
                barPath.stroke()

                // Value label above bar (never overlaps header)
                let valStr = NSAttributedString(
                    string: String(format: "%.1f", abs(p.water) < 0.05 ? 0 : p.water),
                    attributes: [.font: numFont, .foregroundColor: brightInk]
                )
                let valSize = valStr.size()
                let valY = max(24, rect.minY - valSize.height - (p.pondReleased ? 8.5 : 2.0))
                valStr.draw(at: NSPoint(x: cx - valSize.width * 0.5, y: valY))

                // Non-color shape marker (crisp filled diamond) directly above pond-release bars
                if p.pondReleased {
                    let dy = min(rect.minY - 4.5, valY + valSize.height + 3.5)
                    let r: CGFloat = 3.2
                    let diamond = NSBezierPath()
                    diamond.move(to: NSPoint(x: cx, y: dy - r))
                    diamond.line(to: NSPoint(x: cx + r, y: dy))
                    diamond.line(to: NSPoint(x: cx, y: dy + r))
                    diamond.line(to: NSPoint(x: cx - r, y: dy))
                    diamond.close()
                    brightInk.setFill()
                    diamond.fill()
                }

                // Day label below baseline (explicit day number + status suffix)
                let suffix = p.inProgress ? "·中" : (p.partial ? "·途" : "")
                let dayText = "\(p.day)日\(suffix)"
                let dayAttr = NSAttributedString(
                    string: dayText,
                    attributes: [.font: (p.inProgress || p.pondReleased) ? dayBoldFont : dayFont,
                                 .foregroundColor: (p.inProgress || p.pondReleased) ? brightInk : softInk]
                )
                let ds = dayAttr.size()
                dayAttr.draw(at: NSPoint(x: cx - ds.width * 0.5, y: plotBottom + 4))
            }
        }
    }

    /// Keep every day's totals aligned. The full measured breakdown is an
    /// expansion of the selected row, inside the same scroll view.
    final class DailyRow: NSButton {
        private let indicator = NSImageView()
        private let totals = (0..<5).map { _ in NSTextField(labelWithString:"") }
        private let rule = NSBox()
        private(set) var expanded=false
        private static let headings=["日付", "入った量", "出た量", "増減", "備蓄"]

        override init(frame:NSRect) {
            super.init(frame:frame)
            title=""
            isBordered=false
            rule.boxType = .separator
            addSubview(rule)
            addSubview(indicator)
            indicator.setAccessibilityElement(false)
            indicator.contentTintColor = .secondaryLabelColor
            for (index,label) in totals.enumerated() {
                label.alignment=index==0 ? .left:.right
                label.setAccessibilityElement(false)
                addSubview(label)
            }
        }
        required init?(coder:NSCoder){ fatalError() }

        override func hitTest(_ point:NSPoint) -> NSView? {super.hitTest(point)==nil ? nil:self}
        func present(_ rect:NSRect,record:WaterDayRecord?,today:Int,expanded:Bool) {
            func quantity(_ amount:Float,signed:Bool=false) -> String {
                abs(amount)<0.005 ? "0.00":String(format:signed ? "%+.2f":"%.2f",amount)
            }
            frame=rect
            self.expanded=expanded
            let values:[String]
            if let r=record {
                tag=r.day
                let state=r.day==today ? "・集計中" : r.partial ? "・途中":""
                values=["\(r.day)日目"+state,quantity(r.totalIn),quantity(r.totalOut),
                        quantity(r.actualDelta,signed:true),String(format:"%.1f",abs(r.endWater)<0.05 ? 0:r.endWater)]
                let action=expanded ? "内訳を閉じる":"内訳を表示"
                let label=zip(DailyRow.headings,values).map{$0+" "+$1}.joined(separator:"、")
                setAccessibilityLabel(label)
                setAccessibilityValue(expanded ? "展開中":"折りたたみ")
                setAccessibilityHelp(action)
                toolTip="\(tag)日目の"+action
                indicator.image=VillageControl.symbol(expanded ? "chevron.down":"chevron.forward")
                indicator.frame=NSRect(x:0,y:bounds.midY-6,width:11,height:12)
            } else {
                values=DailyRow.headings
                isEnabled=false
                setAccessibilityElement(false)
            }
            rule.frame=NSRect(x:0,y:bounds.maxY-1,width:rect.width,height:1)
            indicator.isHidden=record==nil
            let column=(bounds.width-144)/4
            for i in totals.indices {
                let label=totals[i]
                let body=record != nil
                label.stringValue=values[i]
                label.font = .monospacedDigitSystemFont(ofSize:body ? 13:12,weight:expanded || i==4 ? .semibold:.regular)
                label.textColor=body ? .labelColor:.inspectorCaption
                label.frame=NSRect(x:i==0 ? 17 : 144+CGFloat(i-1)*column,y:bounds.midY-10,
                                   width:i==0 ? 125:column,height:20)
            }
        }
    }

    /// A single VoiceOver value retains the precision and order of the text
    /// report. Visual columns use the same measurements, without parsing prose.
    final class DayBreakdown: NSView {
        let incoming = NSTextField(wrappingLabelWithString: "")
        let outgoing = NSTextField(wrappingLabelWithString: "")
        private let notes = NSTextField(wrappingLabelWithString: "")
        private let separator = NSBox()
        private var lastDetail = ""
        override var isFlipped: Bool { true }

        override init(frame: NSRect) {
            super.init(frame:frame)
            setAccessibilityElement(true)
            setAccessibilityRole(.staticText)
            for label in [incoming, outgoing, notes] {
                label.font = .monospacedDigitSystemFont(ofSize:13, weight:.regular)
                label.setAccessibilityElement(false)
                addSubview(label)
            }
            separator.boxType = .separator
            addSubview(separator)
        }
        required init?(coder:NSCoder) { fatalError() }

        func present(_ entry: WaterBudgetReport.Entry, at p: NSPoint, width: CGFloat) {
            if lastDetail == entry.detail && frame.width == width {
                if frame.origin != p { setFrameOrigin(p) }
                return
            }
            lastDetail = entry.detail
            setAccessibilityLabel("\(entry.record.day)日目の内訳")
            setAccessibilityValue(entry.detail)

            let gap: CGFloat = 34
            let column = floor((width-gap)/2)
            func fill(_ label: NSTextField, _ title: String, _ rows: [WaterBudgetReport.Amount], x: CGFloat) {
                let style = NSMutableParagraphStyle()
                style.tabStops = [NSTextTab(textAlignment:.right, location:column-6)]
                style.minimumLineHeight = 20
                style.lineBreakMode = .byWordWrapping
                let all = ([title] + rows.map { $0.label + "\t" + $0.value }).joined(separator:"\n")
                let text = NSMutableAttributedString(string:all, attributes:[
                    .paragraphStyle:style, .foregroundColor:NSColor.labelColor,
                    .font:NSFont.monospacedDigitSystemFont(ofSize:13,weight:.regular)
                ])
                text.addAttributes([.font:NSFont.systemFont(ofSize:12,weight:.semibold),
                                    .foregroundColor:NSColor.inspectorCaption],range:NSRange(location:0,length:title.utf16.count))
                label.attributedStringValue = text
                label.frame = NSRect(x:x,y:8,width:column,height:WaterBudgetPanel.measuredHeight(label,column))
            }
            fill(incoming, "入った量", entry.incoming, x:0)
            fill(outgoing, "出た量", entry.outgoing, x:column+gap)
            let bottom = max(incoming.frame.maxY,outgoing.frame.maxY)
            separator.frame = NSRect(x:column+gap/2,y:8,width:1,height:bottom-12)
            notes.stringValue = ([entry.balance] + entry.notes).joined(separator:"\n")
            notes.textColor = .inspectorCaption
            notes.frame = NSRect(x:0,y:bottom+4,width:width,height:WaterBudgetPanel.measuredHeight(notes,width))
            frame = NSRect(origin:p,size:NSSize(width:width,height:notes.frame.maxY+6))
        }
    }

    private weak var game:Game?
    private let headings=DailyRow(frame:.zero)
    let days=(0..<7).map{_ in DailyRow(frame:.zero)}
    let breakdown=DayBreakdown(frame:.zero)
    private var expandedDay:Int?
    private var showRow=false
    private var activeWorld:UUID?
    private var lastPast=false
    let title = NSTextField(labelWithString: "")
    let subtitle = NSTextField(labelWithString: "")
    let trendStrip = TrendStripView()
    let body = NSTextField(wrappingLabelWithString: "")
    let scroll = PassiveScrollView()
    private let doc = FlippedDocView()
    let divider = NSBox()
    let scrollHint = NSTextField(labelWithString:"上下にスクロール")
    let observePond = NSButton()
    let toggleRoutes = NSButton()
    private var lastDetail = ""
    private var lastStrong = false

    override var isFlipped: Bool { true }

    func prepare(_ game: Game) {
        self.game=game
        title.font = .systemFont(ofSize: 18, weight: .semibold)
        title.textColor = .labelColor
        title.alignment = .left
        title.isSelectable = false
        addSubview(title)

        subtitle.font = .monospacedDigitSystemFont(ofSize: 13, weight: .medium)
        subtitle.textColor = .labelColor
        subtitle.alignment = .left
        subtitle.isSelectable = false
        addSubview(subtitle)

        trendStrip.isHidden = true
        doc.addSubview(trendStrip)

        body.font = .monospacedDigitSystemFont(ofSize: 11.5, weight: .regular)
        body.textColor = .labelColor
        body.alignment = .left
        body.isSelectable = false
        body.lineBreakMode = .byWordWrapping
        body.maximumNumberOfLines = 0

        scroll.drawsBackground = false
        scroll.borderType = .noBorder
        scroll.hasVerticalScroller = true
        scroll.autohidesScrollers = true
        doc.addSubview(body)
        doc.addSubview(headings)
        doc.addSubview(breakdown)
        for row in days {
            row.target=self
            row.action=#selector(showDetails(_:))
            doc.addSubview(row)
        }
        scroll.documentView = doc
        addSubview(scroll)

        divider.boxType = .separator
        addSubview(divider)
        scrollHint.font = .systemFont(ofSize:12)
        scrollHint.textColor = .inspectorCaption
        addSubview(scrollHint)

        for (tag, btn, label, icon, tip) in [
            (341, observePond, "ため池・水路を見る", "water.waves", "ため池の水面・量水標・水路へ視点を移動"),
            (44, toggleRoutes, "水の経路 (W)", "arrow.triangle.branch", "地下浸透と水の流れを表示切替")
        ] {
            btn.tag = tag
            btn.title = label
            btn.target = game
            btn.action = #selector(Game.choose(_:))
            btn.bezelStyle = .flexiblePush
            btn.borderShape = .capsule
            btn.imageHugsTitle = true
            if btn === observePond { VillageControl.primary(btn) }
            btn.image = NSImage(systemSymbolName: icon, accessibilityDescription: label)
            btn.imagePosition = .imageLeading
            btn.controlSize = .regular
            btn.toolTip = tip
            btn.setAccessibilityLabel(label)
            addSubview(btn)
        }
        setAccessibilityLabel("水収支（7日）")
    }

    @objc private func showDetails(_ row:DailyRow) {
        expandedDay=expandedDay==row.tag ? nil:row.tag
        showRow=true
        game?.refresh()
    }

    private static func measuredHeight(_ text:NSTextField,_ width:CGFloat) -> CGFloat {
        ceil(text.cell!.cellSize(forBounds:NSRect(x:0,y:0,width:width,height:4000)).height)+4
    }

    private func styledSummary(_ raw: String, strong: Bool) -> NSAttributedString {
        let result = NSMutableAttributedString(string:raw, attributes:[
            .font:NSFont.monospacedDigitSystemFont(ofSize:13,weight:.medium),
            .foregroundColor:NSColor.labelColor
        ])
        if let range = raw.range(of:"\n\n",options:.backwards) {
            result.addAttributes([.font:NSFont.systemFont(ofSize:12,weight:.semibold),
                                  .foregroundColor:strong ? NSColor.labelColor:NSColor.inspectorCaption],
                                 range:NSRange(range.upperBound..<raw.endIndex,in:raw))
        }
        return result
    }

    func update(_ game: Game, _ available: NSRect, _ scale: CGFloat) {
        let w = game.world
        let past = game.replay != nil
        let report = w.waterBudgetReport(replay: past)

        let groupWidth: CGFloat = 500
        let inset: CGFloat = 20
        let span = groupWidth - inset * 2
        let strong = NSWorkspace.shared.accessibilityDisplayShouldIncreaseContrast
        let secondary = strong ? NSColor.labelColor : NSColor.inspectorCaption

        let titleText = past ? "水収支（過去再生）" : "水収支（7日）"
        if title.stringValue != titleText { title.stringValue = titleText }
        if subtitle.stringValue != report.headline { subtitle.stringValue = report.headline }
        subtitle.textColor = secondary

        // Build chronological (oldest -> newest, max 7 days) village water trend from real ledger records only
        var trendPoints: [TrendPoint] = []
        if report.hasMeasurements, let ledger = w.waterLedger {
            let chronological = Array(ledger.recentDays(limit: 7).reversed())
            trendPoints = chronological.map { r in
                TrendPoint(
                    day: r.day,
                    water: r.endWater,
                    pondReleased: r.pondReleaseIn > 0.005,
                    inProgress: r.day == w.day,
                    partial: r.partial && r.day != w.day
                )
            }
        }
        trendStrip.highContrast = strong
        trendStrip.points = trendPoints
        trendStrip.isHidden = trendPoints.isEmpty

        if activeWorld != game.archive.id || lastPast != past {
            expandedDay=nil
            activeWorld=game.archive.id
            lastPast=past
            scroll.contentView.scroll(to:.zero)
        }
        if let expandedDay,!report.entries.contains(where:{$0.record.day==expandedDay}) {self.expandedDay=nil}
        if report.summary != lastDetail || strong != lastStrong {
            lastDetail = report.summary
            lastStrong = strong
            body.attributedStringValue = styledSummary(report.summary, strong: strong)
        }

        var y: CGFloat = 12
        title.frame = NSRect(x: inset, y: y, width: span - 34, height: 25)
        y += 27
        subtitle.frame = NSRect(x: inset, y: y, width: span, height: 20)
        y += 24

        // Let the chart scroll with the measurements. Even at minimum height
        // the selected day can then be read without hiding the window controls.
        let contentWidth=span-14
        if !trendStrip.isHidden {
            trendStrip.frame=NSRect(x:0,y:0,width:contentWidth,height:124)
        }
        body.frame=NSRect(x:0,y:trendStrip.isHidden ? 0 : trendStrip.frame.maxY+8,
                          width:contentWidth,height:Self.measuredHeight(body,contentWidth))
        var docH=body.frame.maxY+7
        var revealRect=NSRect.zero
        headings.isHidden=report.entries.isEmpty
        breakdown.isHidden=expandedDay==nil
        if !headings.isHidden {
            headings.present(NSRect(x:0,y:docH,width:contentWidth,height:28),record:nil,today:w.day,expanded:false)
            docH+=28
        }
        for (index,row) in days.enumerated() {
            row.isHidden = !report.entries.indices.contains(index)
            guard !row.isHidden else {continue}
            let entry=report.entries[index]
            let expanded=expandedDay==entry.record.day
            row.present(NSRect(x:0,y:docH,width:contentWidth,height:36),record:entry.record,today:w.day,expanded:expanded)
            docH+=36
            if expanded {
                breakdown.present(entry,at:NSPoint(x:16,y:docH),width:contentWidth-16)
                docH=breakdown.frame.maxY+8
                revealRect=row.frame.union(breakdown.frame)
            }
        }
        let footerH:CGFloat=56
        let maxBodyH=max(80,available.height/max(0.2,scale)-y-footerH)
        let limit=min(maxBodyH,max(68,docH))
        let edge=days.last { !$0.isHidden && $0.frame.maxY<=limit }?.frame.maxY
        let scrollH=breakdown.isHidden && docH>limit ? edge ?? limit : limit
        scroll.frame=NSRect(x:inset,y:y,width:span,height:scrollH)
        doc.frame=NSRect(x:0,y:0,width:scroll.contentSize.width,height:max(scrollH,docH))
        if showRow && !revealRect.isEmpty {
            revealRect.size.height=min(revealRect.height,scrollH)
            doc.scrollToVisible(revealRect)
        }
        showRow=false
        y += scrollH + 8

        divider.frame = NSRect(x: inset, y: y, width: span, height: 1)
        y += 8

        let pondReady = w.waterworksSpec.active
        observePond.isEnabled = pondReady
        observePond.toolTip = pondReady
            ? "ため池の水面・量水標・水路を観察（押すごとに視点切替）"
            : "農村の時代からため池と水路が整備されます"
        toggleRoutes.title = game.renderer.showWater ? "水の経路を隠す (W)" : "水の経路 (W)"

        toggleRoutes.setAccessibilityLabel(toggleRoutes.title)
        let w1 = min(220, ceil(observePond.fittingSize.width) + 10)
        let w2 = min(220, ceil(toggleRoutes.fittingSize.width) + 10)
        observePond.frame = NSRect(x: groupWidth - inset - w1, y: y, width: w1, height: 32)
        toggleRoutes.frame = NSRect(x: max(inset, observePond.frame.minX - 8 - w2), y: y, width: w2, height: 32)
        let hintWidth=toggleRoutes.frame.minX-inset-8
        scrollHint.isHidden=docH<=scrollH || hintWidth<scrollHint.fittingSize.width
        scrollHint.frame=NSRect(x:inset,y:y+7,width:max(0,hintWidth),height:18)
        y += 40

        let k = max(0.1, min(scale, available.width / groupWidth, available.height / y))
        let content = NSSize(width: groupWidth * k, height: y * k)
        frame = NSRect(x: available.maxX - content.width, y: available.maxY - content.height,
                       width: content.width, height: content.height)
        bounds = NSRect(x: 0, y: 0, width: groupWidth, height: y)
    }
}

extension Game {
    // Jump smoothly to observe the pond water surface, gauge post, spillway, and canal.
    func observeWaterworks() {
        guard world.waterworksSpec.active else {
            say("ため池と水路は農村の時代から整備されます")
            return
        }
        let views = Waterworks.Site.observeCameras
        let next = (waterworksViewIndex + 1) % views.count
        waterworksViewIndex = next
        let target = views[next]
        recordViewpointBeforeJump(to: target)
        detachCameraTracking(keepDetails: true)
        renderer.underground.mode = 0
        transitionCamera(to: target)
        let fillPct = Int((world.pondFillRatio * 100).rounded())
        say("\(world.waterworksSpec.stage.label)　貯水 \(fillPct)%　Esc 解除", 5)
    }
}
