import AppKit
import UniformTypeIdentifiers

/// Embedded only in the system save panel. No additional overlay in the game.
final class MovieOptions: NSView {
    let period = NSPopUpButton(), duration = NSPopUpButton(), angle = NSPopUpButton()
    let sound = NSButton(checkboxWithTitle: "川や雨などの環境音を入れる", target: nil, action: nil)
    private let summary = NSTextField(labelWithString: "")
    private let earliest, last: Int
    let calendar:SeasonTimeline?

    init(earliest: Int, last: Int, audio: Bool, closeUp: Bool,calendar:SeasonTimeline?=nil) {
        self.calendar=calendar
        self.earliest = earliest
        self.last = last
        super.init(frame: NSRect(x: 0, y: 0, width: 380, height: 180))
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
        summary.textColor = .secondaryLabelColor
        summary.font = .monospacedDigitSystemFont(ofSize: 12, weight: .regular)
        summary.maximumNumberOfLines = 2
        summary.alignment = .center
        let grid = NSGridView(views: [
            [NSTextField(labelWithString: "期間"), period],
            [NSTextField(labelWithString: "長さ"), duration],
            [NSTextField(labelWithString: "視点"), angle],
            [NSGridCell.emptyContentView, sound]
        ])
        grid.rowAlignment = .firstBaseline
        grid.column(at: 0).xPlacement = .trailing
        grid.column(at: 1).xPlacement = .fill
        grid.rowSpacing = 8
        grid.columnSpacing = 12
        let stack = NSStackView(views: [grid, summary])
        stack.orientation = .vertical
        stack.alignment = .centerX
        stack.spacing = 12
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)
        NSLayoutConstraint.activate([
            grid.widthAnchor.constraint(equalToConstant: 320),
            summary.widthAnchor.constraint(equalToConstant: 376),
            summary.heightAnchor.constraint(equalToConstant: 36),
            stack.centerXAnchor.constraint(equalTo: centerXAnchor),
            stack.centerYAnchor.constraint(equalTo: centerYAnchor)
        ])
        update()
        setFrameSize(NSSize(width: 390, height: ceil(stack.fittingSize.height) + 22))
    }
    required init?(coder: NSCoder) { fatalError() }

    var timeline: MovieTimeline? {
        MovieTimeline(earliest: earliest, through: last, days: period.selectedTag(), seconds: duration.selectedTag(),calendar:calendar)
    }

    @objc func update() {
        guard let t = timeline else { return }
        let length = Double(t.frames) / Double(MovieTimeline.rate)
        let interval = (calendar?.stamp(t.first) ?? MovieTimeline.stamp(t.first)) + " → " + (calendar?.stamp(t.last) ?? MovieTimeline.stamp(t.last))
        let style = t.album == nil ? "選んだ期間を続けて映します" : "期間が長いため、正午の景色をつないで映します"
        summary.stringValue = interval + String(format: "　%.1f秒", length) + "\n" + style
    }
}

@MainActor final class MoviePanel: NSObject {
    let window = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 420, height: 152),
                         styleMask: [.titled, .closable], backing: .buffered, defer: false)
    private let label = NSTextField(labelWithString: "")
    let bar = NSProgressIndicator(), action = NSButton()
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

    private func setProgress(_ percent: Int) {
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
        window.center()
        let view = window.contentView!
        label.frame = NSRect(x: 20, y: 103, width: 380, height: 24)
        label.lineBreakMode = .byTruncatingMiddle
        bar.style = .bar
        bar.isIndeterminate = false
        bar.frame = NSRect(x: 20, y: 76, width: 380, height: 16)
        bar.setAccessibilityLabel("動画の書き出し")
        action.target = self
        action.action = #selector(pressed)
        action.bezelStyle = .rounded
        for element in [label, bar, action] { view.addSubview(element) }
    }

    private func show(_ message: String, _ button: String) {
        label.stringValue = message
        action.title = button
        action.sizeToFit()
        action.setFrameOrigin(NSPoint(x: 400 - action.frame.width, y: 18))
        action.isEnabled = true
    }

    @objc private func pressed() {
        if let job {
            if job.cancel() {
                label.stringValue = "書き出しを中止しています…"
                action.isEnabled = false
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
        show("「\(name)」を準備しています…", "中止")
        window.makeKeyAndOrderFront(nil)
        ReplayWorker.run("movie", quality: .utility) { [weak self] in
            do {
                try writer.write(request, to: target) { percent in
                    DispatchQueue.main.async { [weak self] in
                        guard let self, self.job === writer, !writer.isCancelled else { return }
                        self.setProgress(percent)
                        self.label.stringValue = "「\(name)」を書き出しています…"
                    }
                }
                MoviePanel.finishOnMain { [weak self] in
                    guard let self else { return }
                    defer { self.ended() }
                    self.result = target.url
                    self.setProgress(100)
                    self.show("「\(name)」を書き出しました", "Finderで表示")
                }
            } catch {
                MoviePanel.finishOnMain { [weak self] in
                    guard let self else { return }
                    defer { self.ended() }
                    if writer.isCancelled {
                        self.window.orderOut(nil)
                    } else {
                        let changed = (error as? CocoaError)?.code == .fileWriteFileExists
                        self.show(changed ? "同名のファイルに変更があったため、保存を中止しました"
                                  : "保存できませんでした。保存先と空き容量を確認してください", "閉じる")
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
