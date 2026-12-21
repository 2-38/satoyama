import AppKit

extension NSColor {
    // Secondary text can be very faint over the glass when the window
    // resigns key. Resolve the foreground and background after an appearance
    // change, without rebuilding the inspector or its scroll document.
    static let inspectorCaption = NSColor(name: nil) { appearance in
        let highContrast: [NSAppearance.Name] = [.accessibilityHighContrastAqua, .accessibilityHighContrastDarkAqua]
        if let match = appearance.bestMatch(from: highContrast + [.aqua, .darkAqua]),
           highContrast.contains(match) { return .labelColor }
        var ink = NSColor.secondaryLabelColor
        appearance.performAsCurrentDrawingAppearance {
            guard let foreground = NSColor.labelColor.usingColorSpace(.sRGB),
                  let background = NSColor.windowBackgroundColor.usingColorSpace(.sRGB) else { return }
            ink = foreground.withAlphaComponent(1).blended(withFraction: 0.38,
                                                          of: background.withAlphaComponent(1)) ?? ink
        }
        return ink
    }
}

// AppKit can still draw a hidden glass backdrop and its grouped controls in
// a bitmap of a window-backed view. Keep the content and its scroll state,
// but attach only the active glass surfaces to the HUD. Hiding a whole view
// also removes its controls from hit testing and keyboard navigation.
func setGlassVisible(_ visible: Bool, _ view: NSView, in host: NSView, before next: NSView? = nil) {
    let hidden = !visible
    if view.isHidden != hidden { view.isHidden = hidden }
    if visible {
        guard view.superview !== host else { return }
        if let next, next.superview === host {
            host.addSubview(view, positioned: .below, relativeTo: next)
        } else {
            host.addSubview(view)
        }
    } else if view.superview === host {
        view.removeFromSuperview()
    }
}

/// The Metal surface extends behind the controls. Let AppKit choose and
/// adapt the glass, including foreground vibrancy. A bitmap used in the
/// windowless studies has no WindowServer backdrop, so studies can exercise
/// the same opaque path as Reduce Transparency.
final class GlassIsland: NSGlassEffectView {
    final class Content: NSView {
        var opaqueMaterial = false { didSet { if oldValue != opaqueMaterial { needsDisplay = true } } }
        var strongEdges = false { didSet { if oldValue != strongEdges { needsDisplay = true } } }
        var radius: CGFloat = 0 { didSet { if oldValue != radius { needsDisplay = true } } }
        override var cornerConfiguration: NSViewCornerConfiguration? { .corners(radius: .fixed(radius)) }
        override func viewDidChangeEffectiveAppearance() {
            super.viewDidChangeEffectiveAppearance()
            needsDisplay = true
        }
        override func draw(_ dirtyRect: NSRect) {
            guard opaqueMaterial || strongEdges else { return }
            let inset: CGFloat = strongEdges ? 0.75 : 0
            let r = max(0, radius - inset)
            let shape = NSBezierPath(roundedRect: bounds.insetBy(dx: inset, dy: inset), xRadius: r, yRadius: r)
            if opaqueMaterial {
                NSColor.windowBackgroundColor.withAlphaComponent(1).setFill()
                shape.fill()
            }
            if strongEdges {
                NSColor.labelColor.withAlphaComponent(0.58).setStroke()
                shape.lineWidth = 1.5
                shape.stroke()
            }
        }
    }

    let body = Content()
    let interactive: Bool

    init(interactive: Bool = false) {
        self.interactive = interactive
        super.init(frame: .zero)
        style = .regular
        body.autoresizesSubviews = false
        contentView = body
        effectIsInteractive = interactive
        setAccessibilityElement(false)
    }
    required init?(coder: NSCoder) { fatalError() }

    func material(opaque: Bool, contrast: Bool, reducedMotion: Bool) {
        body.opaqueMaterial = opaque
        body.strongEdges = contrast
        effectIsInteractive = interactive && !reducedMotion && !opaque
    }

    /// Inspectors and the camera use the same reference coordinates. Scroll
    /// offsets stay local to each document; no scaling of the content view.
    func fit(_ rect: NSRect, radius: CGFloat, inCanvas: Bool = false) {
        if frame != rect { frame = rect }
        // Layout the AppKit content holder immediately after resizing. The
        // first input event can arrive before a display pass (e.g. a shortcut
        // followed by a click on the newly revealed close button).
        if needsLayout { layoutSubtreeIfNeeded() }
        let r = min(radius, min(rect.width, rect.height) * 0.5)
        if cornerRadius != r {
            cornerRadius = r
            body.radius = r
            body.invalidateCornerConfiguration()
        }
        let origin = inCanvas ? rect.origin : .zero
        if body.frame != bounds { body.frame = bounds }
        if body.bounds.origin != origin { body.setBoundsOrigin(origin) }
    }
}

/// One sampling group for the related controls at the bottom edge. Keep
/// gaps between unrelated actions, even during resizing and fast travel.
final class ControlShelf: NSGlassEffectContainerView {
    let rail = NSView()
    let leading = GlassIsland(interactive: true)
    let middle = GlassIsland(interactive: true)
    let trailing = GlassIsland(interactive: true)
    var groups: [GlassIsland] { [leading, middle, trailing] }

    override init(frame: NSRect) {
        super.init(frame: frame)
        spacing = 0
        rail.autoresizesSubviews = false
        contentView = rail
        for island in groups { rail.addSubview(island) }
    }
    required init?(coder: NSCoder) { fatalError() }

    func position(center: CGFloat, bottom: CGFloat, height: CGFloat, gap: CGFloat,
                  widths: [CGFloat]) {
        let width = widths.filter { $0 > 0 }.reduce(0) { $0 + gap + $1 } - gap
        let rect = NSRect(x: (center - width / 2).rounded(), y: bottom, width: width, height: height)
        if frame != rect { frame = rect }
        if rail.frame != bounds { rail.frame = bounds }
        var left: CGFloat = 0
        for (island, w) in zip(groups, widths) {
            setGlassVisible(w > 0, island, in: rail, before: island === middle ? trailing : nil)
            if w > 0 {
                island.fit(NSRect(x: left, y: 0, width: w, height: height), radius: height / 2)
                left += w + gap
            }
        }
    }

    override func hitTest(_ point: NSPoint) -> NSView? {
        guard !isHidden, frame.contains(point) else { return nil }
        let p = convert(point, from: superview)
        guard groups.contains(where: { !$0.isHidden && $0.frame.contains(p) }) else { return nil }
        return super.hitTest(point)
    }
}

enum VillageControl {
    static func symbol(_ name: String, _ label: String? = nil) -> NSImage? {
        NSImage(systemSymbolName: name, accessibilityDescription: label)
    }
    static func prepare(_ b: NSButton, label: String, icon: String = "", title: String = "") {
        b.title = title
        b.toolTip = label
        b.setAccessibilityLabel(label)
        b.bezelStyle = .flexiblePush
        b.borderShape = .capsule
        b.isBordered = false
        b.showsBorderOnlyWhileMouseInside = false
        b.imageHugsTitle = true
        b.imageScaling = .scaleProportionallyDown
        b.contentTintColor = .labelColor
        if !icon.isEmpty {
            b.image = symbol(icon)
            b.imagePosition = title.isEmpty ? .imageOnly : .imageLeading
        }
        b.focusRingType = .default
    }
    static func selection(_ b: NSButton?, _ selected: Bool) {
        // Keep keyboard focus and AppKit's hover animation intact on a clock tick.
        guard let b, (b.state == .on) != selected || b.isBordered != selected ||
              (b.accessibilityValue() as? String) != (selected ? "選択中" : "未選択") else { return }
        if (b.state == .on) != selected {
            let icons = [1:"takeoutbag.and.cup.and.straw",2:"drop",40:"chart.bar",343:"person.2",11:"book.closed",352:"tram",913:"mountain.2"]
            if let icon = icons[b.tag] { b.image = symbol(icon + (selected ? ".fill":"")) ?? symbol(icon) }
        }
        b.state = selected ? .on : .off
        b.isBordered = selected
        b.bezelColor = selected ? .controlAccentColor : nil
        b.tintProminence = selected ? .secondary : .automatic
        b.contentTintColor = .labelColor
        b.setAccessibilityValue(selected ? "選択中" : "未選択")
    }
    static func primary(_ b: NSButton) {
        b.isBordered = true
        b.bezelStyle = .flexiblePush
        b.borderShape = .capsule
        b.showsBorderOnlyWhileMouseInside = false
        b.contentTintColor = nil
        b.bezelColor = .controlAccentColor
        b.tintProminence = .primary
        b.imageHugsTitle = true
    }
    static func size(_ b: NSButton, _ k: CGFloat, _ pt: CGFloat = 13) {
        let font: NSFont = b.tag == 40 || b.tag == 7
            ? .monospacedDigitSystemFont(ofSize: pt * k, weight: .medium)
            : .systemFont(ofSize: pt * k, weight: .medium)
        guard b.font != font || b.symbolConfiguration == nil else { return }
        b.font = font
        b.symbolConfiguration = NSImage.SymbolConfiguration(pointSize: pt * k, weight: .medium)
    }
}

final class VillageSummary: NSView {
    private let heading = NSTextField(labelWithString: "")
    private let details = NSTextField(labelWithString: "")
    private let caption = NSTextField(wrappingLabelWithString: "")
    private let badge = NSImageView()
    private let columns = (0..<5).map { _ in (NSTextField(labelWithString: ""), NSTextField(labelWithString: "")) }
    private let divider = NSBox()
    private var badgeSymbol = ""
    private var key = ""
    override var isFlipped: Bool { true }

    override init(frame: NSRect) {
        super.init(frame: frame)
        addSubview(badge)
        addSubview(heading)
        addSubview(details)
        addSubview(caption)
        divider.boxType = .separator
        addSubview(divider)
        badge.imageScaling = .scaleProportionallyUpOrDown
        badge.contentTintColor = .controlAccentColor
        details.textColor = .inspectorCaption
        caption.textColor = .inspectorCaption
        caption.maximumNumberOfLines = 3
        for (value, name) in columns {
            name.textColor = .inspectorCaption
            addSubview(value)
            addSubview(name)
        }
        setAccessibilityRole(.group)
    }
    required init?(coder: NSCoder) { fatalError() }

    private func label(_ view: NSTextField, _ string: String, x: CGFloat, y: CGFloat,
                       w: CGFloat, h: CGFloat, font: NSFont) {
        view.frame = NSRect(x:x, y:y, width:w, height:h)
        view.font = font
        if view.stringValue != string { view.stringValue = string }
        view.toolTip = string
    }
    func update(_ g: Game, left: CGFloat, top: CGFloat, k: CGFloat) {
        let w = g.world
        let globe = g.creation
        let title: String, subtitle: String, symbol: String
        var readings = [(String, String)]()
        var note = ""
        if let location = globe {
            title = g.regionPreview?.name ?? "選択地域"
            symbol = "globe.asia.australia.fill"
            subtitle = String(format: "%.5f°,  %.5f°   ·   幅 %.1f km", location.lat, location.lon, location.width)
            note = "シード \(location.seed)   ·   " + g.regionMessage
        } else {
            title = (g.replay == nil ? "" : "過去の") + w.settlement
            let weather = g.effectiveRate >= 86_400 && !g.frozen ? "昼景" : w.rain ? "雨" : "晴れ"
            symbol = w.isWilderness ? "leaf.fill" : "house.and.flag.fill"
            subtitle = "\(w.day)日目   \(w.clockLabel)   ·   \(weather)"
            if w.isWilderness {
                note = "野生動物 \(w.ecology.animals.count)匹。まだ住民はいません。"
            } else {
                readings = [("人口", "\(w.population)人"), ("定員", "\(w.housing)人"),
                            ("食料", "\(Int(w.food))"), ("水", "\(Int(w.water))"), ("技術", "\(Int(w.tech))")]
            }
        }
        let width = ceil((globe == nil ? 374 : 323) * k)
        let stamp = "\(width)|\(k)|\(title)|\(subtitle)|\(symbol)|\(note)|\(readings)"
        if stamp != key {
            key = stamp
            let edge = 18 * k, span = width - 2 * edge
            if badgeSymbol != symbol {
                badge.image = VillageControl.symbol(symbol)
                badgeSymbol = symbol
            }
            badge.frame = NSRect(x: edge, y: 14*k, width: 21*k, height: 21*k)
            label(heading,title,x:edge+29*k,y:12*k,w:span-52*k,h:25*k,font:.systemFont(ofSize:17*k,weight:.semibold))
            label(details,subtitle,x:edge,y:41*k,w:span,h:20*k,font:.monospacedDigitSystemFont(ofSize:13*k,weight:.medium))
            caption.isHidden = note.isEmpty
            divider.isHidden = readings.isEmpty
            for (i, fields) in columns.enumerated() {
                let (value, name) = fields
                value.isHidden = !readings.indices.contains(i)
                name.isHidden = value.isHidden
                if value.isHidden { continue }
                let column = span / CGFloat(readings.count)
                let x = edge + CGFloat(i) * column
                label(name,readings[i].0,x:x,y:77*k,w:column,h:18*k,font:.systemFont(ofSize:12*k))
                label(value,readings[i].1,x:x,y:97*k,w:column,h:24*k,font:.monospacedDigitSystemFont(ofSize:16*k,weight:.semibold))
                value.setAccessibilityLabel(readings[i].0+" "+readings[i].1)
                name.setAccessibilityElement(false)
            }
            var bottom: CGFloat = 129*k
            if !readings.isEmpty {
                divider.frame = NSRect(x:edge,y:68*k,width:span,height:1)
            } else {
                caption.font = .systemFont(ofSize:12*k)
                caption.stringValue = note
                caption.toolTip = note
                let needed = ceil(caption.cell?.cellSize(forBounds:NSRect(x:0,y:0,width:span,height:180*k)).height ?? 0)
                let height = min(57*k, max(needed+2,17*k))
                caption.frame = NSRect(x:edge,y:65*k,width:span,height:height)
                bottom = caption.frame.maxY + 15*k
            }
            frame.size = NSSize(width:width,height:ceil(bottom + (globe == nil ? 45*k : 0)))
            setAccessibilityLabel(title)
        }
        setFrameOrigin(NSPoint(x:left,y:top-frame.height))
    }
}
