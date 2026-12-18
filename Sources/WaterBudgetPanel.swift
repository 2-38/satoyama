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
            let alphaBoost: CGFloat = highContrast ? 0.14 : 0.0

            // Subtle translucent card container matching Satoyama dark glass aesthetic
            NSColor(white: 1.0, alpha: 0.055 + alphaBoost * 0.4).setFill()
            NSBezierPath(roundedRect: b, xRadius: 10, yRadius: 10).fill()
            NSColor(white: 1.0, alpha: 0.14 + alphaBoost).setStroke()
            let border = NSBezierPath(roundedRect: b.insetBy(dx: 0.5, dy: 0.5), xRadius: 10, yRadius: 10)
            border.lineWidth = 1.0
            border.stroke()

            let padX: CGFloat = 12
            let headerFont = NSFont.systemFont(ofSize: 10.5, weight: .medium)
            let legendFont = NSFont.systemFont(ofSize: 10.0, weight: .regular)
            let numFont = NSFont.monospacedDigitSystemFont(ofSize: 10.0, weight: .semibold)
            let dayFont = NSFont.monospacedDigitSystemFont(ofSize: 10.0, weight: .regular)
            let dayBoldFont = NSFont.monospacedDigitSystemFont(ofSize: 10.0, weight: .semibold)
            let softInk = NSColor.white.withAlphaComponent(highContrast ? 1.0 : 0.78)
            let brightInk = NSColor.white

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
            let axisLeft: CGFloat = padX + 22
            let plotRight: CGFloat = b.width - padX
            let plotW = max(40, plotRight - axisLeft)
            let plotTop: CGFloat = 38
            let plotBottom: CGFloat = 78
            let plotH = plotBottom - plotTop

            let peak = points.map(\.water).max() ?? 0
            let yMax: Float = min(180, max(60, ceil(peak / 30) * 30))

            // Top scale tick & sluice threshold (30) subtle reference line
            let capLabel = NSAttributedString(
                string: "\(Int(yMax))",
                attributes: [.font: NSFont.monospacedDigitSystemFont(ofSize: 9.0, weight: .regular),
                             .foregroundColor: NSColor.white.withAlphaComponent(highContrast ? 0.85 : 0.50)]
            )
            capLabel.draw(at: NSPoint(x: axisLeft - capLabel.size().width - 4, y: plotTop - 5))

            let ref30Y = plotBottom - CGFloat(30.0 / yMax) * plotH
            NSColor.white.withAlphaComponent(highContrast ? 0.34 : 0.16).setStroke()
            let refPath = NSBezierPath()
            refPath.lineWidth = 0.8
            refPath.setLineDash([3, 3], count: 2, phase: 0)
            refPath.move(to: NSPoint(x: axisLeft, y: ref30Y))
            refPath.line(to: NSPoint(x: plotRight, y: ref30Y))
            refPath.stroke()

            let refLabel = NSAttributedString(
                string: "30",
                attributes: [.font: NSFont.monospacedDigitSystemFont(ofSize: 9.0, weight: .regular),
                             .foregroundColor: NSColor.white.withAlphaComponent(highContrast ? 0.85 : 0.52)]
            )
            refLabel.draw(at: NSPoint(x: axisLeft - refLabel.size().width - 4, y: ref30Y - 5.5))

            // Baseline
            NSColor.white.withAlphaComponent(highContrast ? 0.50 : 0.28).setStroke()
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
                    fillCol = NSColor(calibratedRed: 0.24, green: 0.72, blue: 0.82, alpha: p.inProgress ? 0.55 : 0.88)
                    strokeCol = NSColor(calibratedRed: 0.62, green: 0.94, blue: 1.0, alpha: 0.95)
                } else {
                    fillCol = NSColor(calibratedRed: 0.54, green: 0.66, blue: 0.76, alpha: p.inProgress ? 0.45 : 0.74)
                    strokeCol = NSColor.white.withAlphaComponent(p.inProgress ? 0.85 : (highContrast ? 0.75 : 0.42))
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
                    attributes: [.font: numFont, .foregroundColor: p.pondReleased ? NSColor(calibratedRed: 0.78, green: 0.97, blue: 1.0, alpha: 1.0) : brightInk]
                )
                let valSize = valStr.size()
                let valY = max(21.5, rect.minY - valSize.height - (p.pondReleased ? 8.5 : 2.0))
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
                    NSColor(calibratedRed: 0.76, green: 0.97, blue: 1.0, alpha: 1.0).setFill()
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

    let title = NSTextField(labelWithString: "")
    let subtitle = NSTextField(labelWithString: "")
    let trendStrip = TrendStripView()
    let body = NSTextField(wrappingLabelWithString: "")
    let scroll = PassiveScrollView()
    private let doc = FlippedDocView()
    let divider = NSBox()
    let observePond = NSButton()
    let toggleRoutes = NSButton()
    private var lastDetail = ""
    private var lastStrong = false

    override var isFlipped: Bool { true }

    func prepare(_ game: Game) {
        title.font = .systemFont(ofSize: 16, weight: .semibold)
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
        addSubview(trendStrip)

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
        scroll.documentView = doc
        addSubview(scroll)

        divider.boxType = .separator
        addSubview(divider)

        for (tag, btn, label, icon, tip) in [
            (341, observePond, "ため池・水路を見る", "water.waves", "ため池の水面・量水標・水路へ視点を移動"),
            (44, toggleRoutes, "水の経路 (W)", "drop.triangle", "地下浸透と水の流れを表示切替")
        ] {
            btn.tag = tag
            btn.title = label
            btn.target = game
            btn.action = #selector(Game.choose(_:))
            btn.bezelStyle = .push
            btn.image = NSImage(systemSymbolName: icon, accessibilityDescription: label)
            btn.imagePosition = .imageLeading
            btn.controlSize = .regular
            btn.toolTip = tip
            btn.setAccessibilityLabel(label)
            addSubview(btn)
        }
        setAccessibilityLabel("水収支（7日）")
    }

    private func styledDetail(_ raw: String, strong: Bool) -> NSAttributedString {
        let out = NSMutableAttributedString()
        let lines = raw.components(separatedBy: "\n")
        let headFont = NSFont.monospacedDigitSystemFont(ofSize: 11.5, weight: .semibold)
        let subFont = NSFont.monospacedDigitSystemFont(ofSize: 11.0, weight: .regular)
        let summaryFont = NSFont.monospacedDigitSystemFont(ofSize: 11.5, weight: .medium)
        let sectionFont = NSFont.systemFont(ofSize: 11.0, weight: .semibold)
        let releaseFont = NSFont.monospacedDigitSystemFont(ofSize: 11.0, weight: .semibold)

        let fullWhite = NSColor.white
        let bodyWhite = NSColor.white.withAlphaComponent(strong ? 1.0 : 0.86)
        let metaWhite = NSColor.white.withAlphaComponent(strong ? 0.96 : 0.74)
        let releaseTint = NSColor(calibratedRed: 0.68, green: 0.95, blue: 1.0, alpha: 1.0)

        for (i, line) in lines.enumerated() {
            let text = (i < lines.count - 1) ? (line + "\n") : line
            let para = NSMutableParagraphStyle()
            para.lineBreakMode = .byWordWrapping
            let font: NSFont
            let color: NSColor
            if line.hasPrefix("■ ") {
                font = headFont
                color = fullWhite
                para.paragraphSpacingBefore = 7.0
                para.paragraphSpacing = 1.5
            } else if line.hasPrefix("直近") {
                font = sectionFont
                color = metaWhite
                para.paragraphSpacingBefore = 2.0
                para.paragraphSpacing = 2.0
            } else if line.hasPrefix("  ") {
                font = subFont
                color = bodyWhite
                para.lineSpacing = 1.2
                para.paragraphSpacing = 0.5
            } else if line.isEmpty {
                font = subFont
                color = metaWhite
                para.maximumLineHeight = 4.0
            } else {
                font = summaryFont
                color = fullWhite.withAlphaComponent(strong ? 1.0 : 0.94)
                para.lineSpacing = 1.5
            }
            let chunk = NSMutableAttributedString(string: text, attributes: [
                .font: font,
                .foregroundColor: color,
                .paragraphStyle: para
            ])
            // Gently highlight active pond-release amounts in the breakdown without altering raw text
            if let range = line.range(of: #"ため池放流 [0-9]+\.[0-9]+"#, options: .regularExpression),
               !line[range].hasSuffix(" 0.00") {
                let nsRange = NSRange(range, in: line)
                chunk.addAttributes([.foregroundColor: releaseTint, .font: releaseFont], range: nsRange)
            }
            out.append(chunk)
        }
        return out
    }

    func update(_ game: Game, _ available: NSRect, _ scale: CGFloat) {
        let w = game.world
        let past = game.replay != nil
        let report = w.waterBudgetReport(replay: past)

        let groupWidth: CGFloat = 500
        let inset: CGFloat = 16
        let span = groupWidth - inset * 2
        let strong = NSWorkspace.shared.accessibilityDisplayShouldIncreaseContrast
        let secondary = NSColor.white.withAlphaComponent(strong ? 1 : 0.84)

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

        if report.detail != lastDetail || strong != lastStrong {
            lastDetail = report.detail
            lastStrong = strong
            body.attributedStringValue = styledDetail(report.detail, strong: strong)
        }

        var y: CGFloat = 12
        title.frame = NSRect(x: inset, y: y, width: span - 34, height: 20)
        y += 22
        subtitle.frame = NSRect(x: inset, y: y, width: span, height: 17)
        y += 22

        if !trendStrip.isHidden {
            let stripH: CGFloat = 98
            trendStrip.frame = NSRect(x: inset, y: y, width: span, height: stripH)
            y += stripH + 10
        }

        let bodySize = body.cell!.cellSize(forBounds: NSRect(x: 0, y: 0, width: span - 12, height: 4000))
        let docH = ceil(bodySize.height) + 12
        let footerH: CGFloat = 52
        let minBodyH: CGFloat = trendStrip.isHidden ? 72 : 120
        let maxBodyH = max(minBodyH, available.height / max(0.2, scale) - y - footerH - 8)
        let scrollH = min(maxBodyH, max(minBodyH, docH))

        scroll.frame = NSRect(x: inset, y: y, width: span, height: scrollH)
        doc.frame = NSRect(x: 0, y: 0, width: span, height: max(scrollH, docH))
        body.frame = NSRect(x: 0, y: 0, width: span - 12, height: docH)
        y += scrollH + 8

        divider.frame = NSRect(x: inset, y: y, width: span, height: 1)
        y += 8

        let pondReady = w.waterworksSpec.active
        observePond.isEnabled = pondReady
        observePond.toolTip = pondReady
            ? "ため池の水面・量水標・水路を観察（押すごとに視点切替）"
            : "農村の時代からため池と水路が整備されます"
        toggleRoutes.title = game.renderer.showWater ? "水の経路を隠す (W)" : "水の経路 (W)"

        let w1 = min(220, ceil(observePond.fittingSize.width) + 10)
        let w2 = min(220, ceil(toggleRoutes.fittingSize.width) + 10)
        observePond.frame = NSRect(x: groupWidth - inset - w1, y: y, width: w1, height: 32)
        toggleRoutes.frame = NSRect(x: max(inset, observePond.frame.minX - 8 - w2), y: y, width: w2, height: 32)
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
