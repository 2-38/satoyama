import AppKit

/// Used by the dedicated --report movie study only. No player archive or
/// preferences. Output files must not already exist in the study directory.
func movieStudy(_ renderer: Renderer) throws {
    let root = URL(fileURLWithPath: FileManager.default.currentDirectoryPath, isDirectory: true)
    let proof = Data("existing movie in the study folder".utf8)
    var a = Archive(seed: 81)
    for tick in 0..<7_200 {
        if tick == 140 { a.inject(2, P(4, 1)) }
        if tick == 2412 { a.inject(5, .zero) }
        if tick == 3250 { a.inject(3, lotCenter(0)) }
        a.forward()
    }
    let encoder = JSONEncoder()
    encoder.outputFormatting = .sortedKeys
    let before = try encoder.encode(a)
    let t = MovieTimeline(earliest: 0, through: a.world.tick, days: 0, seconds: 10)!
    let movie = MovieRequest(archive: a, endpoint: a.world, timeline: t, camera: overview, underground: Subsurface(),
                             showWater: false, sound: true)
    let destination = root.appendingPathComponent("里山の三日間.mp4")
    try proof.write(to: destination, options: .withoutOverwriting)
    var progress = [Int]()
    let ticket = MovieJob()
    try ticket.write(movie, to: MovieDestination(destination)) {
        progress.append($0)
        if $0.isMultiple(of: 10) { print("export", $0); fflush(stdout) }
    }
    let after = try encoder.encode(a)
    precondition(progress == Array(0...99) && before == after && !ticket.cancel())
    renderer.camera = overview
    try capture(renderer, a.past(0).world, "first.png")
    try capture(renderer, a.world, "last.png")
    print("history intact", a.world.tick, "frames", t.frames, "delivery and weather", a.commands.count)
    fflush(stdout)

    // A replay cursor is a hard upper bound. No commands or frames leak from
    // the future. A 31-tick clip is shorter than ten seconds, with no audio.
    let cursor = 2410
    let early = MovieTimeline(earliest: cursor - 31, through: cursor, days: 0, seconds: 30)!
    let silent = MovieRequest(archive: a, endpoint: a.past(cursor).world, timeline: early, camera: Camera(), underground: Subsurface(),
                              showWater: false, sound: false)
    precondition(silent.archive.commands.count == 1)
    let url = root.appendingPathComponent("再生中.mp4")
    guard !FileManager.default.fileExists(atPath: url.path) else { throw MovieFailure.settings }
    try MovieJob().write(silent, to: MovieDestination(url)) { _ in }
    let previous = a.past(cursor).world
    let actual = silent.archive.past(cursor).world
    let check = try encoder.encode(previous) == encoder.encode(actual)
    precondition(check)
    renderer.camera = Camera()
    try capture(renderer, previous, "cursor.png")
    print("cursor", cursor, "frames", early.frames, "last state OK")

    var old = Archive(seed: 13)
    old.world.setting.streetVersion = nil
    for _ in 0..<79 { old.world.step() }
    let expected = old.world
    old.world.step()
    old.upgradeStreets()
    let legacy = MovieTimeline(earliest: 0, through: expected.tick, days: 0, seconds: 10)!
    let record = MovieRequest(archive: old, endpoint: old.past(expected.tick).world, timeline: legacy,
                              camera: Camera(), underground: Subsurface(), showWater: false, sound: false)
    let same = try encoder.encode(record.archive.past(expected.tick).world) == encoder.encode(expected)
    precondition(record.archive.commands.isEmpty && same)
    print("movie before street migration OK")

    let cancel = root.appendingPathComponent("cancel.mp4")
    try proof.write(to: cancel, options: .withoutOverwriting)
    let job = MovieJob()
    do {
        try job.write(movie, to: MovieDestination(cancel)) { if $0 >= 2 { job.cancel() } }
        preconditionFailure("cancel committed a result")
    } catch {
        let existing = try Data(contentsOf: cancel)
        precondition(job.isCancelled && existing == proof)
    }
    let conflict = root.appendingPathComponent("conflict.mp4")
    let target = try MovieDestination(conflict)
    try proof.write(to: conflict, options: .withoutOverwriting)
    do {
        try MovieJob().write(silent, to: target) { _ in }
        preconditionFailure("late file was replaced")
    } catch let error as CocoaError {
        let existing = try Data(contentsOf: conflict)
        precondition(error.code == .fileWriteFileExists && existing == proof)
    }
    let final = try encoder.encode(a)
    precondition(final == before)
    try FileManager.default.removeItem(at: cancel)
    try FileManager.default.removeItem(at: conflict)
    print("cancel preserves original, later file protected, no change to archive")
}

extension Game {
    /// Drive only this test game's controls, no keyboard injection. Only an
    /// empty, newly-created directory in the isolated study is accepted.
    func moviePanelStudy() {
        guard testing, let bar = NSApp.mainMenu, let window else { return }
        let t = bar.items.first { $0.title == "時間" }!.submenu!
        let index = t.indexOfItem(withTag: 46)
        precondition(index >= 0)
        frozen = true
        archive = Archive(seed: 81)
        let last = CommandLine.arguments.contains("--album-history") ? 155_000 : 7_200
        for _ in 0..<last { archive.forward() }
        renderer.region(nil, 81)
        previous = world
        renderer.camera = overview
        window.setContentSize(NSSize(width: 1040, height: 700))
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { [self] in
            precondition(validateMenuItem(t.items[index]))
            t.performActionForItem(at: index)
        }
        Task { @MainActor [self] in
            let start = ProcessInfo.processInfo.systemUptime
            var seen = false
            while ProcessInfo.processInfo.systemUptime - start < 50 {
                try? await Task.sleep(for: .milliseconds(220))
                if let panel = activeMovie {
                    if !seen && panel.job != nil && panel.bar.doubleValue > 20 {
                        if CommandLine.arguments.contains("--quit-in-movie") {
                            print("quit during movie", panel.bar.doubleValue)
                            fflush(stdout)
                            NSApp.terminate(nil)
                            return
                        }
                        seen = true
                        captureOwnWindow("writing", subject: panel.window)
                    } else if seen && panel.job == nil {
                        precondition(panel.bar.doubleValue == 100 && archive.world.tick > last)
                        print("movie from sheet", archive.world.tick, panel.action.title)
                        try? await Task.sleep(for: .milliseconds(450))
                        captureOwnWindow("finished", subject: panel.window)
                        try? await Task.sleep(for: .milliseconds(700))
                        NSApp.terminate(nil)
                        return
                    }
                }
            }
            print("movie test timed out")
            NSApp.terminate(nil)
        }
    }

    func chooseStudyMovie(_ panel: NSSavePanel, _ options: MovieOptions, _ deliver: @escaping (URL) -> Void) {
        precondition(testing)
        let root = URL(fileURLWithPath: FileManager.default.currentDirectoryPath, isDirectory: true)
        let output = root.appendingPathComponent("movie-study", isDirectory: true)
        try! FileManager.default.createDirectory(at: output, withIntermediateDirectories: false)
        panel.directoryURL = output
        panel.nameFieldStringValue = "里山の移り変わり.mp4"
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.4) { [self] in
            let directory = panel.directoryURL?.resolvingSymlinksInPath()
            guard directory == output.resolvingSymlinksInPath(),
                  panel.nameFieldStringValue == "里山の移り変わり.mp4" else {
                print("unexpected save panel location or name")
                panel.cancel(nil)
                NSApp.terminate(nil)
                return
            }
            options.period.selectItem(withTag: 0)
            options.angle.selectItem(withTag: 2)
            options.duration.selectItem(withTag: CommandLine.arguments.contains("--long-movie") ? 60 : 10)
            options.sound.state = .on
            options.update()
            precondition(options.timeline?.first == 0 && options.timeline?.last == world.tick)
            precondition((options.timeline?.album != nil) == CommandLine.arguments.contains("--album-history"))
            options.layoutSubtreeIfNeeded()
            if let image = options.bitmapImageRepForCachingDisplay(in: options.bounds) {
                options.cacheDisplay(in: options.bounds, to: image)
                try! image.representation(using: .png, properties: [:])?.write(
                    to: root.appendingPathComponent("options.png"), options: .withoutOverwriting)
            }
            print("authorized study folder, range", options.frame.size, options.duration.title, options.angle.title)
            fflush(stdout)
            frozen = false
            // A remote save panel may not expose an actionable default
            // button to its client. Do not drive the desktop in that case.
            if let button = panel.defaultButtonCell?.controlView as? NSButton, button.isEnabled,
               button.title == panel.prompt {
                print("using save button")
                button.performClick(nil)
            } else {
                print("remote save panel, verifying app completion separately")
                panel.cancel(nil)
                let file = output.appendingPathComponent("里山の移り変わり.mp4")
                precondition(!FileManager.default.fileExists(atPath: file.path))
                deliver(file)
            }
        }
    }
}

func longMovieStudy(_ renderer: Renderer) throws {
    var a = Archive(seed: 81)
    for _ in 0..<96_725 { a.forward() }
    let timeline = MovieTimeline(earliest: 0, through: a.world.tick, days: 0, seconds: 10)!
    let camera = Camera(center: V(1, 10, 0), yaw: -0.23, pitch: 0.72, radius: 90)
    let root = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
    let dest = root.appendingPathComponent("days.mp4")
    guard !FileManager.default.fileExists(atPath: dest.path) else { throw MovieFailure.settings }
    let movie = MovieRequest(archive: a, endpoint: a.world, timeline: timeline, camera: camera,
                             underground: Subsurface(), showWater: false, sound: true)
    let start = ProcessInfo.processInfo.systemUptime
    try MovieJob().write(movie, to: MovieDestination(dest)) { value in
        if value % 25 == 0 { print("album", value); fflush(stdout) }
    }
    print("end", a.world.tick, "seconds", ProcessInfo.processInfo.systemUptime - start)
    renderer.camera = camera
    try capture(renderer, a.past(0).world, "first.png")
    try capture(renderer, a.world, "last.png")
}
