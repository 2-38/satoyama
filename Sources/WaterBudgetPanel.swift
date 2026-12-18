import AppKit

// Dedicated native glass panel displaying the real 7-day Japanese water budget,
// inflow/outflow breakdown, overflow/shortfall reconciliation, and pond/canal controls.
// Read-only with respect to World/Archive; safe in both live and replay modes.
final class WaterBudgetPanel: NSView {
    private final class FlippedDocView: NSView {
        override var isFlipped: Bool { true }
    }

    let title = NSTextField(labelWithString: "")
    let subtitle = NSTextField(labelWithString: "")
    let body = NSTextField(wrappingLabelWithString: "")
    let scroll = PassiveScrollView()
    private let doc = FlippedDocView()
    let divider = NSBox()
    let observePond = NSButton()
    let toggleRoutes = NSButton()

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

        body.font = .monospacedDigitSystemFont(ofSize: 12, weight: .regular)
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

    func update(_ game: Game, _ available: NSRect, _ scale: CGFloat) {
        let w = game.world
        let past = game.replay != nil
        let report = w.waterBudgetReport(replay: past)

        let groupWidth: CGFloat = 468
        let inset: CGFloat = 18
        let span = groupWidth - inset * 2
        let strong = NSWorkspace.shared.accessibilityDisplayShouldIncreaseContrast
        let secondary = NSColor.white.withAlphaComponent(strong ? 1 : 0.84)

        let titleText = past ? "水収支（過去再生）" : "水収支（7日）"
        if title.stringValue != titleText { title.stringValue = titleText }
        if subtitle.stringValue != report.headline { subtitle.stringValue = report.headline }
        subtitle.textColor = secondary
        if body.stringValue != report.detail { body.stringValue = report.detail }

        var y: CGFloat = 14
        title.frame = NSRect(x: inset, y: y, width: span - 34, height: 22)
        y += 24
        subtitle.frame = NSRect(x: inset, y: y, width: span, height: 18)
        y += 24

        let bodySize = body.cell!.cellSize(forBounds: NSRect(x: 0, y: 0, width: span - 10, height: 4000))
        let docH = ceil(bodySize.height) + 12
        let footerH: CGFloat = 56
        let maxBodyH = max(110, available.height / max(0.2, scale) - y - footerH - 8)
        let scrollH = min(maxBodyH, max(110, docH))

        scroll.frame = NSRect(x: inset, y: y, width: span, height: scrollH)
        doc.frame = NSRect(x: 0, y: 0, width: span, height: max(scrollH, docH))
        body.frame = NSRect(x: 0, y: 0, width: span - 10, height: docH)
        y += scrollH + 10

        divider.frame = NSRect(x: inset, y: y, width: span, height: 1)
        y += 10

        let pondReady = w.waterworksSpec.active
        observePond.isEnabled = pondReady
        observePond.toolTip = pondReady
            ? "ため池の水面・量水標・水路を観察（押すごとに視点切替）"
            : "農村の時代からため池と水路が整備されます"
        toggleRoutes.title = game.renderer.showWater ? "水の経路を隠す (W)" : "水の経路 (W)"

        let w1 = min(210, ceil(observePond.fittingSize.width) + 10)
        let w2 = min(195, ceil(toggleRoutes.fittingSize.width) + 10)
        observePond.frame = NSRect(x: groupWidth - inset - w1, y: y, width: w1, height: 32)
        toggleRoutes.frame = NSRect(x: observePond.frame.minX - 8 - w2, y: y, width: w2, height: 32)
        y += 42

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
