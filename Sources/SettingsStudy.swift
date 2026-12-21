import AppKit

/// Exercise the actual views without launching the app, constructing a Game,
/// choosing files, touching a saver/model, or showing panels or menus.
func settingsLayoutStudy() throws {
    try MainActor.assumeIsolated {
        _ = NSApplication.shared
        let preferences = SettingsPanel(agentModes: ["切", "観察のみ", "観察と世話", "全操作（破壊を含む）"])
        let movie = MoviePanel()
        let window = preferences.window
        let root = ProcessInfo.processInfo.environment["SATOYAMA_SETTINGS_REPORT"].map {
            URL(fileURLWithPath: $0, isDirectory: true)
        }
        var checks = 0
        func check(_ name: String, _ window: NSWindow, record: Bool = true) throws {
            Study.require(!window.isVisible && !window.isKeyWindow)
            let content = Study.value(window.contentView)
            let frame = content.superview ?? content
            frame.layoutSubtreeIfNeeded()
            func measure(_ view: NSView) {
                guard !view.isHidden else { return }
                if let control = view as? NSControl {
                    let box = control.convert(control.bounds, to: content)
                    let fit = control.fittingSize
                    let title = (control as? NSTextField)?.stringValue ?? "\(type(of: control))"
                    Study.require(content.bounds.insetBy(dx: -2, dy: -2).contains(box) && min(box.width, box.height) > 0,
                                  "\(name) outside: \(title) \(box) / \(content.bounds)")
                    Study.require(control === movie.filename || (fit.width <= box.width + 2 && fit.height <= box.height + 2),
                                  "\(name) undersized: \(title) \(box) / \(fit)")
                    return
                }
                if view is NSProgressIndicator {
                    let box = view.convert(view.bounds, to: content)
                    Study.require(box.width >= 300 && box.height > 0 && content.bounds.contains(box), name)
                }
                for child in view.subviews { measure(child) }
            }
            measure(content)
            checks += 1
            if record, let root {
                print(name, content.bounds.size)
                let rep = Study.value(frame.bitmapImageRepForCachingDisplay(in: frame.bounds))
                frame.cacheDisplay(in: frame.bounds, to: rep)
                let data = Study.value(rep.representation(using: .png, properties: [:]))
                try data.write(to: root.appendingPathComponent(name + ".png"), options: .withoutOverwriting)
            }
            Study.require(!window.isVisible && !window.isKeyWindow)
        }

        var intent: NSControl?
        preferences.didApply = { intent = $0 }
        preferences.conversation.performClick(nil)
        Study.require(preferences.pane == .residents && intent === preferences.conversation)
        Study.require(preferences.toolbar.items.count == SettingsPane.allCases.count)
        preferences.update(SettingsValues(installed: true))
        let commands: [(SettingsPane, [NSControl])] = [
            (.controls, [preferences.mute, preferences.notifications, preferences.motion, preferences.trackpadScroll, preferences.invertZoom]),
            (.residents, [preferences.conversation, preferences.models, preferences.action, preferences.remove]),
            (.saver, [preferences.feed, preferences.inspectSaver]),
            (.external, [preferences.access, preferences.copyCommand])
        ]
        for (page, controls) in commands {
            let item = preferences.toolbar.items[page.rawValue]
            Study.require(item.image != nil && item.target === preferences)
            Study.require(NSApp.sendAction(Study.value(item.action), to: preferences, from: item))
            Study.require(preferences.pane == page)
            for control in controls {
                intent = nil
                Study.require(control.target === preferences && control.accessibilityLabel()?.isEmpty == false)
                Study.require(control.sendAction(control.action, to: preferences) && intent === control)
            }
        }
        let options = MovieOptions(earliest: 0, last: MovieTimeline.day * 365, audio: true, closeUp: true)
        let host = NSWindow(contentRect: options.bounds, styleMask: .borderless, backing: .buffered, defer: false)
        host.contentView = options
        Study.require(options.angle.selectedTag() == 2 && options.sound.state == .on)
        let appearances: [(String, NSAppearance.Name)] = [
            ("light", .aqua), ("dark", .darkAqua),
            ("contrast", .accessibilityHighContrastAqua), ("contrast-dark", .accessibilityHighContrastDarkAqua)
        ]
        for (style, theme) in appearances {
            let prefix = "reduce-transparency-" + style
            let appearance = Study.value(NSAppearance(named: theme))
            for item in [window, host, movie.window] { item.appearance = appearance }
            // A hidden window has no compositor backdrop. Measure the actual
            // glass buttons, then capture the opaque accessibility variant.
            preferences.update(SettingsValues(access: 3, chat: true, installed: true, repairing: true))
            Study.require(preferences.action.bezelStyle == .glass)
            for page in SettingsPane.allCases {
                preferences.select(page)
                try check("\(style)-glass-\(page)", window, record: false)
            }
            movie.setProgress(100)
            movie.present(.done, file: "里山.mp4")
            Study.require(movie.action.bezelStyle == .glass)
            try check("\(style)-glass-done", movie.window, record: false)
            preferences.update(SettingsValues(motion: true, solid: true, feed: true))
            Study.require(preferences.action.bezelStyle == .push && preferences.copyCommand.bezelStyle == .push)
            for page in SettingsPane.allCases {
                let number = String(page.rawValue + 1)
                let key = Study.value(NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: .command,
                    timestamp: 0, windowNumber: window.windowNumber, context: nil, characters: number,
                    charactersIgnoringModifiers: number, isARepeat: false, keyCode: UInt16(18 + page.rawValue)))
                Study.require(window.performKeyEquivalent(with: key) && preferences.pane == page)
                Study.require(window.title == page.title && preferences.toolbar.selectedItemIdentifier == page.id)
                try check("\(prefix)-\(page)", window)
            }
            preferences.select(.residents)
            var state = SettingsValues(solid: true, chat: true, partial: 1_400_000_000, busy: true, fraction: 0.27, message: "取得中 27%")
            preferences.update(state)
            Study.require(preferences.verifyBar.isHidden && !preferences.transferBar.isHidden)
            Study.require(preferences.remove.isHidden && !preferences.remove.isEnabled)
            try check("\(prefix)-transfer", window)
            state.verifying = true
            state.fraction = 0.98
            state.message = "SHA-256 照合中 98%"
            preferences.update(state)
            Study.require(!preferences.verifyBar.isHidden && preferences.transferBar.isHidden)
            Study.require(preferences.verifyBar.doubleValue == 0.98)
            try check("\(prefix)-verify", window)
            state = SettingsValues(solid: true, chat: true, model: .qwen, installed: true, repairing: true,
                                   message: WeightIssue.corrupt.localizedDescription)
            preferences.update(state)
            Study.require(preferences.action.title == "再取得" && preferences.remove.isEnabled)
            try check("\(prefix)-repair", window)
            state = SettingsValues(solid: true, chat: true, model: .qwen, ready: true, installed: true, talking: true, prefixReady: true)
            preferences.update(state)
            Study.require(preferences.action.isHidden && preferences.remove.hasDestructiveAction)
            try check("\(prefix)-ready", window)
            preferences.update(SettingsValues(solid: true, model: .qwen, partial: 4_999_999_999))
            Study.require(preferences.action.title == "取得を再開" && preferences.remove.isEnabled)
            try check("\(prefix)-interrupted", window)
            preferences.update(SettingsValues(solid: true, chat: true, installed: true,
                message: WeightIssue.changed.localizedDescription + "。" + WeightIssue.full.localizedDescription))
            try check("\(style)-long-message", window, record: false)

            for album in [false, true] {
                options.period.selectItem(withTag: album ? 0 : 1)
                options.update()
                Study.require((options.timeline?.album != nil) == album)
                try check(prefix + (album ? "-album" : "-options"), host)
            }
            let phases: [MoviePanel.Phase] = [.preparing, .writing, .cancelling, .done, .destinationChanged, .failed]
            for phase in phases {
                let name = phase == .writing ? String(repeating: "広島の川と移り変わる四季", count: 5) + ".mp4" : "里山 365日目 08.00.mp4"
                let value = phase == .done ? 100 : phase == .preparing ? 0 : 64
                movie.setProgress(value)
                movie.present(phase, file: name, solid: true)
                Study.require(movie.bar.doubleValue == Double(value) && movie.percentLabel.stringValue == "\(value)%")
                Study.require(movie.filename.toolTip == name && movie.action.isEnabled == (phase != .cancelling))
                Study.require(movie.action.keyEquivalent == (phase == .done ? "\r" : "\u{1b}"))
                Study.require(movie.action.keyEquivalentModifierMask.isEmpty)
                Study.require(movie.bar.isHidden == (phase == .failed || phase == .destinationChanged))
                Study.require(movie.bar.isHidden != movie.hint.isHidden)
                try check("\(prefix)-\(phase)", movie.window)
            }
        }

        for locked in [SettingsValues(replay: true, installed: true), SettingsValues(creation: true, installed: true),
                       SettingsValues(readonly: true, installed: true), SettingsValues(installed: true, busy: true)] {
            preferences.update(locked)
            intent = nil
            preferences.apply(preferences.remove)
            Study.require(intent == nil && !preferences.remove.isEnabled)
            Study.require(preferences.feed.isEnabled == locked.editable && preferences.models.isEnabled == locked.editable)
        }
        preferences.update(SettingsValues(motion: true, systemMotion: true, pan: false, invert: true))
        Study.require(!preferences.motion.isEnabled && preferences.trackpadScroll.indexOfSelectedItem == 1)
        Study.require(preferences.invertZoom.state == .on)
        for days in [1, 3, 7, 0] {
            options.period.selectItem(withTag: days)
            for seconds in [10, 30, 60] {
                options.duration.selectItem(withTag: seconds)
                for view in [0, 1, 2] {
                    options.angle.selectItem(withTag: view)
                    options.update()
                    let timeline = Study.value(options.timeline)
                    Study.require(timeline.frames == seconds * MovieTimeline.rate && options.angle.selectedTag() == view)
                    Study.require((timeline.album != nil) == (days == 0))
                }
            }
        }
        let short = MovieOptions(earliest: 140, last: 151, audio: false, closeUp: false)
        Study.require(short.period.numberOfItems == 1 && short.angle.selectedTag() == 0 && short.sound.state == .off)
        Study.require(short.timeline?.frames == 33)
        let clock = try JSONDecoder().decode(SeasonTimeline.self, from:
            Data(#"{"start":0,"segments":[{"frame":0,"elapsed":0,"span":1}]}"#.utf8))
        let old = MovieOptions(earliest: 0, last: Season.day * 3_650_000, audio: true, closeUp: false, calendar: clock)
        for (index, example) in [short, old].enumerated() {
            host.setContentSize(example.frame.size)
            host.contentView = example
            try check("alternative-\(index)", host, record: false)
        }
        Study.require(!NSApp.windows.contains(where: { $0.isVisible }))
        print("settings-layout passed", checks, "hidden layouts")
    }
}
