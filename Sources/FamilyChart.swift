import AppKit
import simd

/// The life sheet, transcript and family tree share a bounded portrait cache.
/// Hold only an identity here. A hidden scroll row never builds a face, and a
/// seek can't bring a resident's present-day appearance into an earlier frame.
final class ResidentPortrait: NSView {
    private weak var chart: FamilyChart?
    fileprivate private(set) var archive: UUID?
    fileprivate private(set) var identity: Int?
    private var age: Int?
    private var highlighted = false

    func show(_ game: Game, _ id: Int?, selected: Bool = false) {
        let resident = game.jump == nil ? game.world.lifeMember(id) : nil
        let years = resident?.age(game.world.familyTime)
        let changed = archive != game.archive.id || identity != resident?.id || age != years
        if changed || highlighted != selected || chart !== game.chart {
            chart = game.chart
            archive = game.archive.id
            identity = resident?.id
            age = years
            highlighted = selected
            needsDisplay = true
        }
        isHidden = resident == nil
    }

    override var isFlipped: Bool { true }
    override func hitTest(_ point: NSPoint) -> NSView? { nil }
    override func draw(_ rect: NSRect) {
        guard bounds.intersects(visibleRect), let chart, let game = chart.game, game.jump == nil,
              archive == game.archive.id, let person = game.world.lifeMember(identity) else { return }
        chart.drawFace(person, game.world.familyTime, in: bounds, selected: highlighted, owner: self)
    }
}

final class FamilyChart: NSControl {
    private let cache: NSCache<NSString, NSImage> = {
        let pictures = NSCache<NSString, NSImage>()
        pictures.countLimit = 144
        return pictures
    }()
    private struct Request {
        let key: String
        let identity: Int
        let views = NSHashTable<NSView>.weakObjects()
    }
    // All mutable state, including the waiting list, stays on the main
    // thread. The first entry owns the only outstanding CPU job.
    private var requests = [Request]()
    var pendingPortraits: Int { requests.count }
    // CLI captures have no later display pass. The layout study can also
    // run the deferred path in its own offscreen hierarchy.
    var defersPortraits = false
    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        defersPortraits = window != nil
    }

    weak var game: Game?
    private(set) var hit = [(NSRect, Int)]()
    private var relatives = [Relative]()
    override var isFlipped: Bool { true }

    private final class Relative: NSAccessibilityElement {
        weak var chart: FamilyChart?
        var identity = 0
        override func accessibilityPerformPress() -> Bool {
            guard let chart, !chart.isHiddenOrHasHiddenAncestor, let game = chart.game,
                  !game.hasActiveTextInput, !game.isMainGameWindowBlocked,
                  chart.hit.contains(where: { $0.1 == identity }) else { return false }
            return chart.choose(identity)
        }
    }

    private struct Layout {
        let first: Int
        let last: Int
        let compact: Bool
        let single: Bool
        var top: CGFloat { compact ? 42 : 48 }
        var row: CGFloat { compact ? 69 : 93 }
        var diameter: CGFloat { compact ? 26 : 40 }
        var foot: CGFloat { top + (single ? 86 : CGFloat(last - first + 1) * row) }
        var height: CGFloat { foot + (compact ? 88 : 112) }
        func y(_ level: Int) -> CGFloat { top + CGFloat(level - first) * row }
    }

    private var tree: Layout? {
        guard let game, let id = game.genealogy?.id, let family = game.world.lineage?.members,
              family.indices.contains(id) else { return nil }
        let m = family[id]
        let older = m.parents.contains { family.indices.contains($0) && !family[$0].parents.isEmpty }
        let first = m.parents.isEmpty ? 0 : (older ? -2 : -1)
        let last = m.children.isEmpty ? 0 : 1
        let single = first == last && m.unions.isEmpty
        return Layout(first: first, last: last, compact: game.bounds.height < 620 && last - first >= 2, single: single)
    }
    var contentHeight: CGFloat { tree?.height ?? 228 }

    @discardableResult
    private func choose(_ id: Int) -> Bool {
        guard let game, game.genealogy?.group == 0, game.world.lifeMember(id) != nil else { return false }
        game.selectFamily(Selection(group: 0, id: id))
        game.window?.makeFirstResponder(game)
        return true
    }

    override func mouseDown(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        if let id = hit.first(where: { $0.0.contains(point) })?.1 { choose(id) }
        else { game?.window?.makeFirstResponder(game) }
    }

    override func resetCursorRects() {
        super.resetCursorRects()
        for (rect, _) in hit { addCursorRect(rect, cursor: .pointingHand) }
    }

    override func draw(_ dirtyRect: NSRect) {
        guard let game, let id = game.genealogy?.id, let family = game.world.lineage?.members,
              let tree, family.indices.contains(id) else { return }
        let tick = game.world.familyTime, member = family[id]
        let oldFrames = hit.map(\.0)
        hit.removeAll(keepingCapacity: true)
        let strong = NSWorkspace.shared.accessibilityDisplayShouldIncreaseContrast
        let muted = strong ? NSColor.labelColor : .inspectorCaption
        let rule = strong ? NSColor.secondaryLabelColor : .separatorColor
        let accent = NSColor.controlAccentColor
        let width = bounds.width, center = width / 2

        func text(_ value: String, _ x: CGFloat, _ top: CGFloat, _ size: CGFloat,
                  _ color: NSColor = .labelColor, _ weight: NSFont.Weight = .regular,
                  maxWidth: CGFloat = 200, align: NSTextAlignment = .center) {
            let style = NSMutableParagraphStyle()
            style.alignment = align
            style.lineBreakMode = .byTruncatingTail
            let value = NSAttributedString(string: value, attributes: [
                .font: NSFont.systemFont(ofSize: size, weight: weight),
                .foregroundColor: color, .paragraphStyle: style
            ])
            let left = align == .left ? x : (align == .right ? x - maxWidth : x - maxWidth / 2)
            value.draw(in: NSRect(x: left, y: top, width: maxWidth, height: size + 7))
        }
        func stroke(_ path: [NSPoint], _ color: NSColor, _ thickness: CGFloat = 1) {
            color.setStroke()
            let line = NSBezierPath()
            line.lineWidth = thickness
            line.lineJoinStyle = .round
            line.lineCapStyle = .round
            line.move(to: path[0])
            for point in path.dropFirst() { line.line(to: point) }
            line.stroke()
        }
        func horizontal(_ x: CGFloat, _ end: CGFloat, _ y: CGFloat, _ color: NSColor, _ weight: CGFloat = 1) {
            stroke([NSPoint(x: x, y: y), NSPoint(x: end, y: y)], color, weight)
        }

        // The compact family tree keeps the portraits and the text at
        // reading size by taking space from the paths between generations.
        let diameter = tree.diameter
        let unit = width / 4 - 5
        let partner = member.partner ?? member.unions.last?.partner
        let primary = partner == nil ? center : center - 57
        func branch(_ from: CGFloat, _ to: CGFloat, _ generation: Int) {
            let bottom = tree.y(generation + 1)
            let joint = bottom - (tree.compact ? 6 : 10)
            stroke([NSPoint(x: from, y: bottom - (tree.compact ? 10 : 16)),
                    NSPoint(x: from, y: joint), NSPoint(x: to, y: joint),
                    NSPoint(x: to, y: bottom)], muted.withAlphaComponent(strong ? 0.94 : 0.56), 1.35)
        }
        func node(_ personID: Int, _ x: CGFloat, _ level: Int, _ relation: String) {
            guard family.indices.contains(personID) else { return }
            let person = family[personID]
            let selected = personID == id
            let top = tree.y(level)
            let bounds = tree.single ? NSRect(x: 16, y: top, width: width - 32, height: 78) :
                NSRect(x: x - unit / 2, y: top, width: unit, height: tree.row - 7)
            let age = person.age(tick)
            let status = person.alive ? "" : person.died != nil ? " 故人" : " 転出"
            let subtitle = "#\(personID + 1)  \(age)歳" + status
            let face = tree.single ? NSRect(x: 21, y: top + 3, width: 66, height: 66) :
                NSRect(x: x - diameter / 2, y: top, width: diameter, height: diameter)
            drawFace(person, tick, in: face, selected: selected)
            if tree.single {
                text(person.name, 102, top + 7, 21, .labelColor, .semibold, maxWidth: width - 126, align: .left)
                text(subtitle, 102, top + 40, 14, muted, maxWidth: width - 126, align: .left)
            } else {
                let base = top + diameter + (tree.compact ? 1 : 3)
                text(person.name, x, base, tree.compact ? 13 : 14, .labelColor,
                     selected ? .bold : .medium, maxWidth: unit - 1)
                text(subtitle, x, base + (tree.compact ? 16 : 18), 12.5, muted,
                     maxWidth: unit - 1)
            }
            if hit.count == relatives.count { relatives.append(Relative()) }
            let element = relatives[hit.count]
            element.chart = self
            element.identity = personID
            element.setAccessibilityParent(self)
            element.setAccessibilityRole(.button)
            element.setAccessibilityLabel("\(relation)　\(person.name)　\(subtitle)")
            element.setAccessibilitySelected(selected)
            element.setAccessibilityFrameInParentSpace(bounds)
            hit.append((bounds, personID))
        }

        text("家系図", 19, 12, 17, .labelColor, .semibold, maxWidth: 65, align: .left)
        text("第\(member.generation)世代", 85, 15, 13, muted, .medium, maxWidth: 116, align: .left)
        let years = game.world.season == nil ? "1日で2歳進む" : "365日で1歳進む"
        text(years, width - 51, 15, 13, muted, maxWidth: 167, align: .right)

        for (i, parent) in member.parents.prefix(2).enumerated() where family.indices.contains(parent) {
            let x = center + (i == 0 ? -unit : unit)
            for (j, grandparent) in family[parent].parents.prefix(2).enumerated() {
                let ancestor = x + (j == 0 ? -unit / 2 : unit / 2)
                branch(ancestor, x, -2)
                node(grandparent, ancestor, -2, "祖父母")
            }
            branch(x, primary, -1)
            node(parent, x, -1, "親")
        }
        node(id, primary, 0, "選択中")
        if let partner {
            let mid = tree.y(0) + diameter / 2
            let length = 53 - diameter / 2
            horizontal(center - length, center + length, mid, muted, 1.4)
            node(partner, center + 57, 0, member.partner == nil ? "かつての配偶者" : "配偶者")
        }
        for (j, child) in member.children.prefix(4).enumerated() {
            let x = center + unit * (CGFloat(j) - CGFloat(min(member.children.count, 4) - 1) / 2)
            branch(primary, x, 0)
            node(child, x, 1, "子")
        }

        let foot = tree.foot
        let now = member.personality, inherited = member.inherited.temperament
        horizontal(18, width - 18, foot, rule)
        let row = foot + (tree.compact ? 6 : 12)
        text("性格", 20, row, 14, .labelColor, .semibold, maxWidth: 94, align: .left)
        text("生来 → 現在", 20, row + 20, 13, muted, maxWidth: 94, align: .left)
        var traits = [String]()
        for (index, label) in ["好奇心", "社交性", "慎重さ"].enumerated() {
            let x = 153 + CGFloat(index) * 103
            let value = "\(Int(inherited[index] * 100)) → \(Int(now[index] * 100))"
            text(label, x, row, 13, muted, .medium, maxWidth: 94)
            text(value, x, row + 19, 14, .labelColor, .semibold, maxWidth: 96)
            let y = row + (tree.compact ? 42 : 45)
            let first = x - 36 + CGFloat(inherited[index]) * 72
            let last = x - 36 + CGFloat(now[index]) * 72
            horizontal(x - 36, x + 36, y, rule, 3)
            horizontal(first, last, y, accent, 3)
            accent.setFill()
            NSBezierPath(ovalIn: NSRect(x: last - 3, y: y - 3, width: 6, height: 6)).fill()
            traits.append(label + " " + value)
        }
        let caption = "世帯 \(member.household + 1)　\(member.origin)　子 \(member.children.count)人"
        let hint = "↩︎  親族を選ぶ"
        let footerY = tree.height - (tree.compact ? 29 : 36)
        text(caption, 19, footerY, 13, .labelColor, maxWidth: 264, align: .left)
        text(hint, width - 19, footerY, 13, muted, maxWidth: 118, align: .right)
        if relatives.count > hit.count { relatives.removeLast(relatives.count - hit.count) }
        setAccessibilityElement(true)
        setAccessibilityRole(.group)
        setAccessibilityLabel("家系図　第\(member.generation)世代　\(caption)")
        setAccessibilityHelp("生来から現在の性格　" + traits.joined(separator: "、") + "。Enterで親族を選ぶ")
        setAccessibilityChildren(relatives)
        if oldFrames != hit.map(\.0) { window?.invalidateCursorRects(for: self) }
    }
}

// Small orthographic portraits share the in-world pose mesh and trait morphs.
// Off-screen or deceased members need no active world actor or GPU command queue.
extension FamilyChart {
    fileprivate func drawFace(_ person: Resident, _ tick: Int, in rect: NSRect, selected: Bool, owner: NSView? = nil) {
        let circle = NSBezierPath(ovalIn: rect.insetBy(dx: 1.5, dy: 1.5))
        NSGraphicsContext.saveGraphicsState()
        circle.addClip()
        NSColor.quaternaryLabelColor.setFill()
        circle.fill()
        if let image = portrait(person, tick, owner ?? self) {
            image.draw(in: rect, from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
        } else {
            let symbol = NSImage(systemSymbolName: "person.fill", accessibilityDescription: nil)
            let mark = symbol?.withSymbolConfiguration(.init(paletteColors: [.secondaryLabelColor]))
            let size = rect.height * 0.58
            let box = NSRect(x: rect.midX - size / 2, y: rect.midY - size / 2, width: size, height: size)
            mark?.draw(in: box, from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
        }
        NSGraphicsContext.restoreGraphicsState()
        if selected {
            NSColor.controlAccentColor.setStroke()
            circle.lineWidth = 2.25
            circle.stroke()
        }
    }

    private func key(_ id: UUID, _ person: Resident, _ tick: Int) -> String {
        let age = person.age(tick)
        return "\(id)-\(person.id)-\(age < 18 ? age : 18 + (age - 18) / 4)"
    }

    private func portrait(_ person: Resident, _ tick: Int, _ owner: NSView) -> NSImage? {
        guard let game else { return nil }
        let id = key(game.archive.id, person, tick)
        if let image = cache.object(forKey: id as NSString) { return image }
        if !defersPortraits { return store(FamilyPortrait.rgba(person, tick), id) }
        if let request = requests.first(where: { $0.key == id }) {
            request.views.add(owner)
        } else {
            let request = Request(key: id, identity: person.id)
            request.views.add(owner)
            requests.append(request)
            // Complete the draw pass first. The chart's list of hit regions
            // and the scroll view's clip geometry are then up to date.
            if requests.count == 1 { DispatchQueue.main.async { [weak self] in self?.loadNext() } }
        }
        return nil
    }

    private func visible(_ owner: NSView, _ id: Int, _ archive: UUID) -> Bool {
        guard let game, owner.isDescendant(of: game.hud), !owner.isHiddenOrHasHiddenAncestor,
              owner.bounds.intersects(owner.visibleRect) else { return false }
        if let view = owner as? ResidentPortrait {
            return view.identity == id && view.archive == archive
        }
        return owner === self && hit.contains { $0.1 == id }
    }

    private func loadNext() {
        guard defersPortraits, let game else { requests.removeAll(); return }
        let archive = game.archive.id
        let tick = game.world.familyTime
        while let request = requests.first {
            let id = request.identity
            guard request.views.allObjects.contains(where: { visible($0, id, archive) }),
                  let person = game.world.lifeMember(id), request.key == key(archive, person, tick) else {
                requests.removeFirst()
                continue
            }
            // The actor and tick are immutable copies. rgba creates its
            // own mesh and returns bytes, without touching World or AppKit.
            let complete: @MainActor @Sendable ([UInt8]) -> Void = { [weak self] pixels in
                guard let self else { return }
                let finished = self.requests.removeFirst()
                if self.game?.archive.id == archive {
                    self.store(pixels, finished.key)
                    for view in finished.views.allObjects where self.visible(view, id, archive) {
                        view.needsDisplay = true
                    }
                }
                self.loadNext()
            }
            DispatchQueue.global(qos: .userInitiated).async {
                let pixels = FamilyPortrait.rgba(person, tick)
                DispatchQueue.main.async { complete(pixels) }
            }
            return
        }
    }

    @discardableResult
    private func store(_ pixels: [UInt8], _ key: String) -> NSImage {
        let n = FamilyPortrait.side
        let provider = CGDataProvider(data: Data(pixels) as CFData)!
        let cg = CGImage(width: n, height: n, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: 4 * n,
                         space: CGColorSpaceCreateDeviceRGB(),
                         bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.last.rawValue),
                         provider: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent)!
        let picture = NSImage(cgImage: cg, size: NSSize(width: n, height: n))
        cache.setObject(picture, forKey: key as NSString)
        return picture
    }
}
