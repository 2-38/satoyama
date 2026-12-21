import AppKit
import UniformTypeIdentifiers

/// Embedded only in the system save panel. No additional overlay in the game.
final class MovieOptions: NSView {
    let period = NSPopUpButton(), duration = NSPopUpButton(), angle = NSPopUpButton()
    let sound = NSButton(checkboxWithTitle: "川や雨などの環境音を入れる", target: nil, action: nil)
    private let interval = NSTextField(wrappingLabelWithString: "")
    private let summary = NSTextField(wrappingLabelWithString: "")
    private let symbol = NSImageView()
    private let stack = NSStackView()
    private let earliest, last: Int
    let calendar:SeasonTimeline?

    init(earliest: Int, last: Int, audio: Bool, closeUp: Bool,calendar:SeasonTimeline?=nil) {
        self.calendar=calendar
        self.earliest = earliest
        self.last = last
        super.init(frame: NSRect(x: 0, y: 0, width: 390, height: 196))
        func populate(_ control: NSPopUpButton, _ title: String, _ items: [(Int, String)]) {
            control.setAccessibilityLabel(title)
            control.target = self
            control.action = #selector(update)
            for (tag, name) in items {
                control.addItem(withTitle: name)
                control.lastItem?.tag = tag
            }
        }
        var days = [1, 3, 7].filter { n in
            if let calendar {return n*Season.day<calendar.elapsed(at:last)-calendar.elapsed(at:earliest)}
            return n * MovieTimeline.day < last - earliest
        }
        days.append(0)
        populate(period, "期間", days.map { ($0, $0 == 0 ? "再生できる期間すべて" : "直近の\($0)日") })
        populate(duration, "動画の長さ", [10, 30, 60].map { ($0, "最長\($0)秒") })
        populate(angle, "視点", [(0, "今の視点で固定"), (2, "集落を見渡す"), (1, "全景で固定")])
        if closeUp { angle.selectItem(withTag: 2) }
        sound.state = audio ? .on : .off
        symbol.contentTintColor = .secondaryLabelColor
        symbol.setAccessibilityElement(false)
        interval.font = .monospacedDigitSystemFont(ofSize: NSFont.systemFontSize, weight: .medium)
        summary.font = .systemFont(ofSize: NSFont.smallSystemFontSize + 1)
        summary.textColor = .inspectorCaption
        for label in [interval, summary] {
            label.preferredMaxLayoutWidth = 354
            label.alignment = .center
        }
        let grid = NSGridView(views: [
            [NSTextField(labelWithString: "映す期間"), period],
            [NSTextField(labelWithString: "動画の長さ"), duration],
            [NSTextField(labelWithString: "視点"), angle],
            [NSGridCell.emptyContentView, sound]
        ])
        grid.rowAlignment = .firstBaseline
        grid.column(at: 0).xPlacement = .trailing
        grid.column(at: 1).xPlacement = .fill
        grid.rowSpacing = 10
        grid.columnSpacing = 14
        // Keep the form centered independently of a longer date range below.
        let formWidth = grid.widthAnchor.constraint(equalToConstant: ceil(grid.fittingSize.width))
        formWidth.priority = NSLayoutConstraint.Priority(749)
        formWidth.isActive = true
        let mode = NSStackView(views: [symbol, summary])
        mode.alignment = .centerY
        mode.spacing = 6
        for element in [grid, interval, mode] { stack.addArrangedSubview(element) }
        stack.orientation = .vertical
        stack.alignment = .centerX
        stack.spacing = 4
        stack.setCustomSpacing(16, after: grid)
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)
        NSLayoutConstraint.activate([
            interval.widthAnchor.constraint(equalToConstant: 354),
            stack.centerXAnchor.constraint(equalTo: centerXAnchor),
            stack.centerYAnchor.constraint(equalTo: centerYAnchor)
        ])
        update()
    }
    required init?(coder: NSCoder) { fatalError() }

    // NSSavePanel observes its accessory's frame. Measure again in the panel
    // because it can supply different control metrics from the initial view.
    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if window != nil { fitOptions() }
    }

    private func fitOptions() {
        let height = ceil(stack.fittingSize.height) + 24
        if height != frame.height { setFrameSize(NSSize(width: frame.width, height: height)) }
    }

    var timeline: MovieTimeline? {
        MovieTimeline(earliest: earliest, through: last, days: period.selectedTag(), seconds: duration.selectedTag(),calendar:calendar)
    }

    @objc func update() {
        guard let t = timeline else { return }
        let length = Double(t.frames) / Double(MovieTimeline.rate)
        let first = calendar?.stamp(t.first) ?? MovieTimeline.stamp(t.first)
        let last = calendar?.stamp(t.last) ?? MovieTimeline.stamp(t.last)
        let seconds = String(format: "%.1f秒", length)
        interval.stringValue = "\(first) → \(last)　\(seconds)"
        interval.setAccessibilityLabel("\(first)から\(last)まで、\(seconds)")
        let album = t.album != nil
        symbol.image = NSImage(systemSymbolName: album ? "photo.stack" : "film", accessibilityDescription: nil)
        summary.stringValue = album ? "期間が長いため、正午の景色をつないで映します" : "選んだ期間を続けて映します"
        fitOptions()
    }
}

@MainActor final class MoviePanel: NSObject {
    enum Phase {
        case preparing, writing, cancelling, done, destinationChanged, failed
    }

    let window = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 454, height: 170),
                         styleMask: [.titled, .closable], backing: .buffered, defer: false)
    private let symbol = NSImageView()
    private let heading = NSTextField(labelWithString: "")
    private let stack = NSStackView()
    let filename = NSTextField(labelWithString: "")
    let percentLabel = NSTextField(labelWithString: "")
    let hint = NSTextField(wrappingLabelWithString: "")
    let bar = NSProgressIndicator(), action = NSButton()
    private var phase = Phase.preparing
    private(set) var job: MovieJob?
    private var result: URL?
    private var afterStopping: (() -> Void)?

    /// Let the worker clean its replacement directory before the process exits.
    func stopForQuit(_ ready: @escaping () -> Void) {
        guard let job else { ready(); return }
        afterStopping = ready
        job.cancel()
    }

    private func ended() {
        job = nil
        let ready = afterStopping
        afterStopping = nil
        ready?()
    }

    func setProgress(_ percent: Int) {
        percentLabel.stringValue = "\(percent)%"
        NSAnimationContext.runAnimationGroup { group in
            group.duration = 0
            group.allowsImplicitAnimation = false
            bar.doubleValue = Double(percent)
        }
    }

    override init() {
        super.init()
        window.title = "タイムラプス"
        window.hidesOnDeactivate = false
        window.isReleasedWhenClosed = false
        window.tabbingMode = .disallowed
        let view = window.contentView!
        symbol.symbolConfiguration = NSImage.SymbolConfiguration(pointSize: 18, weight: .medium)
        symbol.setAccessibilityElement(false)
        heading.font = .systemFont(ofSize: 15, weight: .semibold)
        filename.lineBreakMode = .byTruncatingMiddle
        filename.textColor = .inspectorCaption
        filename.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        percentLabel.font = .monospacedDigitSystemFont(ofSize: NSFont.systemFontSize, weight: .medium)
        percentLabel.alignment = .right
        percentLabel.setAccessibilityElement(false)
        hint.preferredMaxLayoutWidth = 406
        bar.style = .bar
        bar.isIndeterminate = false
        bar.minValue = 0
        bar.maxValue = 100
        bar.setAccessibilityLabel("動画の書き出し")
        action.target = self
        action.action = #selector(pressed)
        let title = NSStackView(views: [symbol, heading, NSView(), percentLabel])
        title.alignment = .centerY
        let buttons = NSStackView(views: [NSView(), action])
        action.setContentHuggingPriority(.required, for: .horizontal)
        stack.translatesAutoresizingMaskIntoConstraints = false
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 12
        for element in [title, filename, bar, hint, buttons] { stack.addArrangedSubview(element) }
        stack.setCustomSpacing(6, after: title)
        view.addSubview(stack)
        for element in stack.arrangedSubviews {
            element.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true
        }
        NSLayoutConstraint.activate([
            stack.widthAnchor.constraint(equalToConstant: 406),
            stack.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 24),
            stack.topAnchor.constraint(equalTo: view.topAnchor, constant: 22)
        ])
        window.initialFirstResponder = action
        window.center()
    }

    func present(_ next: Phase, file: String? = nil, solid: Bool = false) {
        phase = next
        if let file {
            filename.stringValue = file
            filename.toolTip = file
            filename.setAccessibilityLabel("ファイル名　" + file)
        }
        let icon: String
        let failed = next == .destinationChanged || next == .failed
        let complete = next == .done
        switch next {
        case .preparing:  icon = "film"; heading.stringValue = "書き出しを準備しています"
        case .writing:    icon = "film"; heading.stringValue = "動画を書き出しています"
        case .cancelling: icon = "stop.circle"; heading.stringValue = "書き出しを中止しています"
        case .done:       icon = "checkmark.circle"; heading.stringValue = "書き出しました"
        case .destinationChanged, .failed:
            icon = "exclamationmark.triangle"
            heading.stringValue = "動画を保存できませんでした"
            hint.stringValue = next == .destinationChanged
                ? "同名のファイルに変更があったため、保存を中止しました。"
                : "保存先と空き容量を確認してください。"
        }
        symbol.image = NSImage(systemSymbolName: icon, accessibilityDescription: nil)
        symbol.contentTintColor = failed ? .systemOrange : .controlAccentColor
        hint.isHidden = !failed
        bar.isHidden = failed
        percentLabel.isHidden = failed
        action.isEnabled = next != .cancelling
        action.title = complete ? "Finderで表示" : failed ? "閉じる" : "中止"
        action.keyEquivalent = complete ? "\r" : "\u{1b}"
        action.keyEquivalentModifierMask = []
        action.bezelStyle = complete && !solid ? .glass : .push
        action.tintProminence = complete ? .primary : .automatic
        action.setAccessibilityLabel(action.title)
        let top = NSPoint(x: window.frame.minX, y: window.frame.maxY)
        window.setContentSize(NSSize(width: 454, height: ceil(stack.fittingSize.height) + 44))
        window.setFrameTopLeftPoint(top)
    }

    @objc private func pressed() {
        if let job {
            if job.cancel() {
                present(.cancelling)
            }
        } else {
            if let url = result { NSWorkspace.shared.activateFileViewerSelecting([url]) }
            window.orderOut(nil)
        }
    }

    // Quitting can run a nested modal loop. Retain both modes and keep
    // every interaction with the controls on AppKit's main actor.
    nonisolated private static func finishOnMain(_ finish: @MainActor @Sendable @escaping () -> Void) {
        RunLoop.main.perform(inModes: [.default, .modalPanel]) {
            MainActor.assumeIsolated { finish() }
        }
    }

    func start(_ request: MovieRequest, to target: MovieDestination) {
        guard job == nil else { return }
        result = nil
        let writer = MovieJob()
        job = writer
        setProgress(0)
        let name = target.url.lastPathComponent
        present(.preparing, file: name)
        window.makeKeyAndOrderFront(nil)
        ReplayWorker.run("movie", quality: .utility) { [weak self] in
            do {
                try writer.write(request, to: target) { percent in
                    DispatchQueue.main.async { [weak self] in
                        guard let self, self.job === writer, !writer.isCancelled else { return }
                        self.setProgress(percent)
                        if self.phase != .writing { self.present(.writing) }
                    }
                }
                MoviePanel.finishOnMain { [weak self] in
                    guard let self else { return }
                    defer { self.ended() }
                    self.result = target.url
                    self.setProgress(100)
                    self.present(.done, solid: NSWorkspace.shared.accessibilityDisplayShouldReduceTransparency
                                 || NSWorkspace.shared.accessibilityDisplayShouldIncreaseContrast)
                }
            } catch {
                MoviePanel.finishOnMain { [weak self] in
                    guard let self else { return }
                    defer { self.ended() }
                    if writer.isCancelled {
                        self.window.orderOut(nil)
                    } else {
                        let changed = (error as? CocoaError)?.code == .fileWriteFileExists
                        self.present(changed ? .destinationChanged : .failed)
                        self.window.orderFront(nil)
                    }
                }
            }
        }
    }
}

extension Game {
    private func movieSavePanel(_ accessory: MovieOptions, through t: Int) -> NSSavePanel {
        let panel = NSSavePanel()
        panel.title = "タイムラプスを書き出す"
        panel.message = "この画面を開いた時点までの景色を保存します。\nMP4・1920 × 1080・毎秒30フレーム"
        panel.prompt = "書き出す"
        panel.nameFieldStringValue = "里山 " + (accessory.calendar?.stamp(t) ?? MovieTimeline.stamp(t)).replacingOccurrences(of: ":", with: ".") + ".mp4"
        panel.allowedContentTypes = [.mpeg4Movie]
        panel.canCreateDirectories = true
        panel.accessoryView = accessory
        return panel
    }

    func exportMovie() {
        if moviePanel.job != nil { moviePanel.window.makeKeyAndOrderFront(nil); return }
        guard let window, creation == nil, watchPanel == nil,
              world.tick > (archive.migration?.world.tick ?? 0) else { return }
        let snapshot = archive, endpoint = world
        let current = lastView ?? renderer.camera, full = defaultCamera, section = renderer.underground
        let focal = renderer.lastMagnification
        let water = renderer.showWater
        let options = MovieOptions(earliest: archive.migration?.world.tick ?? 0, last: endpoint.tick,
                                   audio: !sound.muted, closeUp: follow != nil || watchTalk || watchBird || watchFerry || wildlifeID != nil,
                                   calendar:SeasonTimeline(endpoint,snapshot.commands))
        let deliver: (URL) -> Void = { [weak self] url in
            guard let self, let t = options.timeline else { return }
            let angle = options.angle.selectedTag()
            // Reserve space above the oldest houses for the later skyline.
            let village = Camera(center: V(1, 10, 0), yaw: -0.23, pitch: 0.72, radius: 90)
            var movie = MovieRequest(archive: snapshot, endpoint: endpoint, timeline: t,
                                     camera: angle == 2 ? village : angle == 1 ? full : current,
                                     underground: angle == 0 ? section : Subsurface(),
                                     showWater: angle == 0 && water, sound: options.sound.state == .on)
            if angle == 0 && focal > 1 { movie.magnification = focal }
            do { self.moviePanel.start(movie, to: try MovieDestination(url)) }
            catch { self.say("動画を保存できません。保存先を確認してください") }
        }
        if testing && CommandLine.arguments.contains("--movie-panel") {
            chooseStudyMovie(options, deliver)
            return
        }
        let panel = movieSavePanel(options, through: endpoint.tick)
        panel.beginSheetModal(for: window) { [weak self, weak window] answer in
            if let self, let window { window.makeFirstResponder(self) }
            if answer == .OK, let url = panel.url { deliver(url) }
        }
    }
}
