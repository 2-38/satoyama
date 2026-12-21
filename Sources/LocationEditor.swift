import AppKit

/// Edit a copy. Moving between fields, a validation error, and dismissing
/// the popover must never move the globe or start a terrain download.
final class LocationEditor: NSViewController, NSTextFieldDelegate {
    private let original: Globe
    private let commit: (Globe?) -> Void
    private let names = ["緯度", "経度", "横幅", "シード"]
    private let examples = ["−90 〜 90°","−180 〜 180°","3 〜 2,800 km","0 以上の整数"]
    let fields = (0..<4).map { _ in NSTextField() }
    let explanation = NSTextField(wrappingLabelWithString: "")
    let apply = NSButton()
    let cancel = NSButton()

    init(_ location: Globe, commit: @escaping (Globe?) -> Void) {
        self.original = location
        self.commit = commit
        super.init(nibName:nil,bundle:nil)
    }
    required init?(coder: NSCoder) { fatalError() }

    override func loadView() {
        let body = NSView(frame:NSRect(x:0,y:0,width:366,height:312))
        let title = NSTextField(labelWithString:"地球儀で場所を指定")
        title.font = .systemFont(ofSize:17,weight:.semibold)
        title.frame = NSRect(x:18,y:268,width:330,height:24)
        body.addSubview(title)
        let values = [String(original.lat),String(original.lon),String(original.width),String(original.seed)]
        for (index,field) in fields.enumerated() {
            let y = CGFloat(224-index*38)
            let label = NSTextField(labelWithString:names[index])
            label.frame = NSRect(x:12,y:y+3,width:60,height:20)
            label.alignment = .right
            body.addSubview(label)
            field.stringValue = values[index]
            field.font = .monospacedDigitSystemFont(ofSize:13,weight:.regular)
            field.frame = NSRect(x:82,y:y,width:168,height:27)
            field.setAccessibilityLabel(names[index])
            field.setAccessibilityHelp(examples[index])
            field.delegate = self
            field.nextKeyView = index==3 ? apply : fields[index+1]
            field.target = self
            field.action = #selector(submit)
            body.addSubview(field)
            let range = NSTextField(labelWithString:examples[index])
            range.font = .systemFont(ofSize:12)
            range.textColor = .inspectorCaption
            range.frame = NSRect(x:258,y:y+3,width:104,height:20)
            body.addSubview(range)
        }
        explanation.font = .systemFont(ofSize:12)
        explanation.frame = NSRect(x:18,y:56,width:330,height:44)
        explanation.maximumNumberOfLines = 2
        body.addSubview(explanation)
        for (button,label,x) in [(cancel,"キャンセル",126),(apply,"場所を選択",238)] {
            button.frame = NSRect(x:x,y:16,width:108,height:32)
            button.title = label
            button.target = self
            button.bezelStyle = .flexiblePush
            button.borderShape = .capsule
            body.addSubview(button)
        }
        cancel.action = #selector(discard)
        cancel.keyEquivalent = "\u{1b}"
        cancel.nextKeyView = fields[0]
        VillageControl.primary(apply)
        apply.action = #selector(submit)
        apply.keyEquivalent = "\r"
        apply.nextKeyView = cancel
        view = body
        preferredContentSize = body.frame.size
        update()
    }
    override func viewDidAppear() {
        super.viewDidAppear()
        view.window?.makeFirstResponder(fields[0])
        fields[0].selectText(nil)
    }
    private func normalized(_ text: String) -> String {
        let halfWidth = text.applyingTransform(.fullwidthToHalfwidth,reverse:false) ?? text
        return halfWidth.trimmingCharacters(in:.whitespacesAndNewlines)
            .replacingOccurrences(of:"−",with:"-")
    }
    func controlTextDidChange(_ notification: Notification) {
        // Keep the comma-separated format accepted by prior versions.
        if let field = notification.object as? NSTextField,field === fields[0] {
            let parts = normalized(field.stringValue).split(separator:",",omittingEmptySubsequences:false)
            if parts.count == 4 {
                for (part,entry) in zip(parts,fields) { entry.stringValue = normalized(String(part)) }
            }
        }
        update()
    }

    @discardableResult
    func update() -> Globe? {
        for (field,example) in zip(fields,examples) { field.setAccessibilityHelp(example) }
        func error(_ index: Int, _ message: String) -> Globe? {
            explanation.textColor = .systemRed
            explanation.stringValue = message
            fields[index].setAccessibilityHelp(message)
            apply.isEnabled = false
            return nil
        }
        let a = fields.map{ normalized($0.stringValue) }
        guard let latitude=Double(a[0]), (-90...90).contains(latitude) else {
            return error(0,"緯度を −90° から 90° の間で入力してください。")
        }
        guard let longitude=Double(a[1]), (-180...180).contains(longitude) else {
            return error(1,"経度を −180° から 180° の間で入力してください。")
        }
        guard let width=Double(a[2]), (3...2800).contains(width) else {
            return error(2,"横幅を 3 km から 2,800 km の間で入力してください。")
        }
        guard let seed=UInt64(a[3]) else {
            return error(3,"シードは 0 から 18446744073709551615 までの整数です。")
        }
        var chosen=original
        chosen.center(latitude,longitude)
        chosen.width=width
        chosen.seed=seed
        explanation.textColor = .inspectorCaption
        explanation.stringValue = "緯度の欄には、緯度・経度・横幅・シードをカンマで区切ってまとめて貼り付けられます。"
        apply.isEnabled = true
        return chosen
    }

    @objc private func submit() {
        if let location=update() {commit(location)}
    }
    @objc private func discard() {commit(nil)}
}

extension Game {
    func presentLocation(_ location:Globe) {
        guard !testing, let anchor=globeButtons[914], anchor.window != nil,
              !anchor.isHiddenOrHasHiddenAncestor, creatingAt==nil else {return}
        if let active=locationPicker,active.isShown { active.performClose(nil);return }
        let chooser=NSPopover()
        chooser.behavior = .transient
        chooser.animates = !reduceMotion
        chooser.contentViewController = LocationEditor(location) { [weak self,weak chooser] chosen in
            guard let self,let chooser,self.locationPicker === chooser else {return}
            chooser.performClose(nil)
            self.locationPicker=nil
            self.window?.makeFirstResponder(self)
            if let chosen,self.creation != nil,self.creatingAt == nil {
                self.creation=chosen
                self.updateAtlas()
            }
        }
        locationPicker=chooser
        chooser.show(relativeTo:anchor.bounds,of:anchor,preferredEdge:.maxY)
    }
}
