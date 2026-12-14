import AppKit

/// Offline help, sources and the exact license texts shipped with this build.
/// Keep it out of the game overlay, including when the world is in the small panel.
final class Handbook: NSObject, NSToolbarDelegate, NSTextViewDelegate {
    private let pages = [
        ("最初の散歩", "Playing.md"), ("暮らしと自然", "Playing.md"),
        ("素材とデータ", "CREDITS.md"), ("地形データの出典", "Terrain-attribution.md"),
        ("会話モデルの出典", "Assets/Residents.txt"), ("Apache 2.0", "Assets/Apache-2.0.txt"),
        ("Qwen の利用条件", "Assets/Qwen-registry-license.txt"),
        ("llama.cpp のライセンス", "llama-license.txt"),
        ("両湾の地形資料", "Assets/RegionalNotice.txt"),
        ("野鳥の寸法・鳴き声資料", "Assets/BirdCredits.txt")
    ]
    private let selectorID = NSToolbarItem.Identifier("section")
    private lazy var picker: NSPopUpButton = {
        let b = NSPopUpButton(frame: .zero, pullsDown: false)
        b.addItems(withTitles: pages.map { $0.0 })
        b.sizeToFit()
        b.setAccessibilityLabel("ヘルプの項目")
        b.target = self
        b.action = #selector(change(_:))
        return b
    }()
    private lazy var text = NSTextView()
    private(set) lazy var window: NSWindow = {
        let w = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 580, height: 540),
                         styleMask: [.titled, .closable, .miniaturizable, .resizable],
                         backing: .buffered, defer: false)
        w.title = "里山ヘルプ"
        w.titleVisibility = .hidden
        w.minSize = NSSize(width: 400, height: 300)
        w.isReleasedWhenClosed = false
        let bar = NSToolbar(identifier: "handbook")
        bar.delegate = self
        bar.displayMode = .iconOnly
        bar.centeredItemIdentifiers = [selectorID]
        w.toolbarStyle = .unified
        w.toolbar = bar
        let scroll = NSScrollView(frame: w.contentLayoutRect)
        scroll.autoresizingMask = [.width, .height]
        scroll.hasVerticalScroller = true
        scroll.hasHorizontalScroller = false
        text.frame = NSRect(origin: .zero, size: scroll.contentSize)
        text.minSize = NSSize(width: 0, height: scroll.contentSize.height)
        text.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)
        text.isVerticallyResizable = true
        text.isHorizontallyResizable = false
        text.autoresizingMask = [.width]
        text.textContainerInset = NSSize(width: 23, height: 21)
        text.textContainer?.widthTracksTextView = true
        text.isEditable = false
        text.isSelectable = true
        text.delegate = self
        scroll.documentView = text
        w.contentView = scroll
        w.center()
        return w
    }()

    func toolbarDefaultItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
        [.flexibleSpace, selectorID, .flexibleSpace]
    }
    func toolbarAllowedItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
        toolbarDefaultItemIdentifiers(toolbar)
    }
    func toolbar(_ toolbar: NSToolbar, itemForItemIdentifier id: NSToolbarItem.Identifier,
                 willBeInsertedIntoToolbar flag: Bool) -> NSToolbarItem? {
        guard id == selectorID else { return nil }
        let item = NSToolbarItem(itemIdentifier: id)
        item.view = picker
        item.label = "ヘルプの項目"
        return item
    }
    @objc func openPage(_ sender: NSMenuItem) { show(sender.tag) }
    @objc private func change(_ sender: NSPopUpButton) { show(sender.indexOfSelectedItem) }

    private func source(_ page: Int) -> String? {
        guard let path = Bundle.main.resourceURL?.appendingPathComponent(pages[page].1),
              let raw = try? String(contentsOf: path, encoding: .utf8) else { return nil }
        guard page <= 1 else { return raw }
        let chapters = raw.components(separatedBy: "\n# ")
        guard chapters.indices.contains(page) else { return nil }
        return (page == 0 ? "" : "# ") + chapters[page]
    }

    func show(_ page: Int) {
        guard pages.indices.contains(page) else { return }
        let w = window
        picker.selectItem(at: page)
        let content = source(page) ?? "この項目を読み込めませんでした。"
        let font = NSFont.systemFont(ofSize: 14)
        let body = NSMutableAttributedString()
        if page > 2 {
            // Show the complete verbatim notices. Long URLs wrap at the window edge.
            let p = NSMutableParagraphStyle()
            p.lineSpacing = 3
            body.append(NSAttributedString(string: content, attributes:
                [.font: font, .foregroundColor: NSColor.textColor, .paragraphStyle: p]))
        } else {
            for line in content.components(separatedBy: .newlines) where !line.isEmpty {
                let h1 = line.hasPrefix("# "), h2 = line.hasPrefix("##")
                var lineText = line
                if h1 || h2 { lineText = String(line.drop(while: { $0 == "#" || $0 == " " })) }
                if lineText.hasPrefix("- ") { lineText = "• " + lineText.dropFirst(2) }
                let part = NSMutableAttributedString(string: lineText + "\n")
                if page == 2, let rich = try? AttributedString(markdown: lineText,
                     options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace)) {
                    part.setAttributedString(NSAttributedString(rich))
                    part.append(NSAttributedString(string: "\n"))
                    part.enumerateAttribute(.link, in: NSRange(location: 0, length: part.length)) { value, range, _ in
                        guard let url = value as? URL else { return }
                        if url.scheme == "https" || url.scheme == "http" { return }
                        // Repository-relative links never open a file on the user's Mac.
                        part.removeAttribute(.link, range: range)
                        if let index = pages.firstIndex(where: { $0.1.hasSuffix(url.lastPathComponent) }),
                           !url.lastPathComponent.isEmpty {
                            part.addAttribute(.link, value: "page-\(index)", range: range)
                        }
                    }
                }
                let p = NSMutableParagraphStyle()
                p.lineSpacing = 4
                p.paragraphSpacing = h1 ? 14 : 8
                p.paragraphSpacingBefore = h2 ? 9 : 0
                let style: NSFont = h1 ? .systemFont(ofSize: 23, weight: .bold) :
                    h2 ? .systemFont(ofSize: 16, weight: .semibold) : font
                part.addAttributes([.font: style, .foregroundColor: NSColor.textColor, .paragraphStyle: p],
                                   range: NSRange(location: 0, length: part.length))
                body.append(part)
            }
        }
        text.setAccessibilityLabel(pages[page].0)
        text.textStorage?.setAttributedString(body)
        text.setSelectedRange(NSRange(location: 0, length: 0))
        text.scrollToBeginningOfDocument(nil)
        w.makeKeyAndOrderFront(nil)
        w.makeFirstResponder(text)
    }
    func textView(_ textView: NSTextView, clickedOnLink link: Any, at charIndex: Int) -> Bool {
        if let name = link as? String, name.hasPrefix("page-"), let index = Int(name.dropFirst(5)) {
            show(index)
            return true
        }
        return !["https", "http"].contains((link as? URL)?.scheme ?? "")
    }
}

extension Handbook {
    func verifyAllPages() {
        for page in pages.indices { show(page); verify(page) }
    }
    func verify(_ page: Int) {
        Study.require(page == picker.indexOfSelectedItem && window.isVisible)
        window.contentView?.layoutSubtreeIfNeeded()
        let raw = source(page)!
        if page > 2 { Study.require(text.string == raw) }
        else { Study.require(text.string.hasPrefix(pages[page].0)) }
        Study.require(!raw.isEmpty)
        print("page",page,raw.count,text.string.count,picker.window != nil,picker.isHiddenOrHasHiddenAncestor,picker.bounds.width)
    }
}
