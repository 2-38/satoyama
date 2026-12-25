import AppKit
import simd

/// Compact Liquid Glass floating brush palette shown while sculpting terrain.
final class SculptPalette: NSView {
    private weak var game: Game?
    private var modeButtons: [SculptMode: NSButton] = [:]
    private let radiusLabel = NSTextField(labelWithString: "")
    private let radiusSlider = NSSlider(value: 1.8, minValue: Double(SculptOp.minRadius), maxValue: Double(SculptOp.maxRadius), target: nil, action: nil)
    private let strengthLabel = NSTextField(labelWithString: "")
    private let strengthSlider = NSSlider(value: 0.75, minValue: Double(SculptOp.minStrength), maxValue: Double(SculptOp.maxStrength), target: nil, action: nil)
    private let closeButton = NSButton(title: "", target: nil, action: nil)

    func prepare(_ game: Game) {
        self.game = game
        autoresizesSubviews = false
        for mode in SculptMode.allCases {
            let b = NSButton(title: mode.title, target: self, action: #selector(pickMode(_:)))
            VillageControl.prepare(b, label: mode.title, icon: mode.symbol, title: mode.title)
            b.tag = mode.menuTag
            addSubview(b)
            modeButtons[mode] = b
        }
        radiusLabel.font = .monospacedDigitSystemFont(ofSize: 12, weight: .medium)
        radiusLabel.textColor = .labelColor
        addSubview(radiusLabel)

        radiusSlider.target = self
        radiusSlider.action = #selector(sliderChanged(_:))
        radiusSlider.isContinuous = true
        radiusSlider.setAccessibilityLabel("ブラシ径")
        addSubview(radiusSlider)

        strengthLabel.font = .monospacedDigitSystemFont(ofSize: 12, weight: .medium)
        strengthLabel.textColor = .labelColor
        addSubview(strengthLabel)

        strengthSlider.target = self
        strengthSlider.action = #selector(sliderChanged(_:))
        strengthSlider.isContinuous = true
        strengthSlider.setAccessibilityLabel("ブラシ強さ")
        addSubview(strengthSlider)

        VillageControl.prepare(closeButton, label: "地形編集を終了（Esc）", icon: "xmark", title: "")
        closeButton.target = self
        closeButton.action = #selector(finishSculpt(_:))
        addSubview(closeButton)
    }

    func sync(mode: SculptMode?, radius: Float, strength: Float) {
        for (m, b) in modeButtons {
            VillageControl.selection(b, m == mode)
            b.image = VillageControl.symbol(m.symbol)
        }
        radiusSlider.doubleValue = Double(radius)
        strengthSlider.doubleValue = Double(strength)
        radiusLabel.stringValue = String(format: "径 %.1fm", radius)
        strengthLabel.stringValue = String(format: "強 %d%%", Int((strength * 100).rounded()))
    }

    func layoutBar(centerX: CGFloat, bottom: CGFloat, maxWidth: CGFloat, scale k: CGFloat) {
        let h = ceil(44 * k)
        let pad = ceil(8 * k)
        let btnH = ceil(32 * k)
        let btnY = floor((h - btnH) * 0.5)
        var x = pad
        for mode in SculptMode.allCases {
            guard let b = modeButtons[mode] else { continue }
            VillageControl.size(b, k, 12.5)
            b.imagePosition = .imageLeading
            let w = ceil((mode == .smooth ? 76 : 64) * k)
            b.frame = NSRect(x: x, y: btnY, width: w, height: btnH)
            x += w + 3
        }
        x += ceil(6 * k)
        let compact = maxWidth < ceil(560 * k)
        let labelW = ceil(54 * k)
        let sliderW = ceil((compact ? 62 : 84) * k)

        radiusLabel.font = .monospacedDigitSystemFont(ofSize: 11.5 * k, weight: .medium)
        radiusLabel.frame = NSRect(x: x, y: floor((h - 18 * k) * 0.5), width: labelW, height: ceil(18 * k))
        x += labelW + 2
        radiusSlider.frame = NSRect(x: x, y: floor((h - 22 * k) * 0.5), width: sliderW, height: ceil(22 * k))
        x += sliderW + ceil(8 * k)

        strengthLabel.font = .monospacedDigitSystemFont(ofSize: 11.5 * k, weight: .medium)
        strengthLabel.frame = NSRect(x: x, y: floor((h - 18 * k) * 0.5), width: labelW, height: ceil(18 * k))
        x += labelW + 2
        strengthSlider.frame = NSRect(x: x, y: floor((h - 22 * k) * 0.5), width: sliderW, height: ceil(22 * k))
        x += sliderW + ceil(6 * k)

        VillageControl.size(closeButton, k, 12)
        let closeW = ceil(32 * k)
        closeButton.frame = NSRect(x: x, y: btnY, width: closeW, height: btnH)
        let totalW = x + closeW + pad
        frame = NSRect(x: (centerX - totalW * 0.5).rounded(), y: bottom, width: totalW, height: h)
    }

    @objc private func pickMode(_ sender: NSButton) {
        guard let mode = SculptMode.menuTool(sender.tag) else { return }
        game?.armSculpt(mode, toggle: false)
    }

    @objc private func sliderChanged(_ sender: NSSlider) {
        guard let game else { return }
        game.sculptRadius = Float(radiusSlider.doubleValue)
        game.sculptStrength = Float(strengthSlider.doubleValue)
        if game.renderer.preview.w > 0, game.armedSculpt != nil {
            game.renderer.preview.w = game.sculptRadius
        }
        sync(mode: game.armedSculpt, radius: game.sculptRadius, strength: game.sculptStrength)
    }

    @objc private func finishSculpt(_ sender: NSButton) {
        game?.command(0)
    }
}

extension Game {
    var armedSculpt: SculptMode? { SculptMode.menuTool(tool) }

    var canUseSculptTools: Bool {
        canUseDisasterTools && !world.setting.volcano
    }

    func populateSculptMenu(_ menu: NSMenu) {
        for (idx, mode) in SculptMode.allCases.enumerated() {
            let key = "\(6 + idx)"
            let item = menu.addItem(withTitle: "\(mode.title)　\(key)", action: #selector(menuCommand(_:)), keyEquivalent: "")
            item.tag = mode.menuTag
            item.target = self
            item.image = VillageControl.symbol(mode.symbol)
            item.isEnabled = validateMenuItem(item)
        }
    }

    func armSculpt(_ mode: SculptMode, toggle: Bool = true) {
        guard canUseSculptTools else { return }
        if hudHidden { command(15) }
        let next = (toggle && armedSculpt == mode) ? 0 : mode.menuTag
        resetForTarget()
        cameraTransition = nil
        tool = next
        lastSculptPoint = nil
        renderer.sculptPreviewMode = armedSculpt?.rawValue ?? 0
        if let active = armedSculpt {
            say("\(active.title)　\(active.hint)", 4)
        }
        updateToolCursor()
        refresh()
    }

    @discardableResult
    func applySculptStroke(from a: P, to b: P) -> P? {
        guard let mode = armedSculpt, canUseSculptTools else { return nil }
        let segments = SculptOp.segments(mode: mode, from: a, to: b, radius: sculptRadius, strength: sculptStrength)
        var reached: P?
        var hitLimit = false
        for seg in segments {
            guard archive.sculptTerrain(seg) else {
                if !archive.canRecordActions(1) { hitLimit = true }
                break
            }
            reached = seg.to
        }
        if hitLimit {
            say("一時停止中の操作上限に達しました。再生して少し進めると続けられます", 4)
        }
        guard let end = reached else { return nil }
        renderer.preview = F(V(end.x, world.impactFloor(end), end.y), sculptRadius)
        renderer.sculptPreviewMode = mode.rawValue
        return end
    }
}
