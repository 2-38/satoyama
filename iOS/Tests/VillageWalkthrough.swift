#if MOBILE_STUDY && targetEnvironment(simulator)
import Foundation
import simd
import QuartzCore
import UIKit
import AVFAudio

/// Test-only driver. Uses the regular model, camera input handlers, SwiftUI
/// hierarchy and Metal drawable. The host captures the *simulator display*.
/// A fresh study-only bundle is used, never a player's container.
@MainActor
enum VillageWalkthrough {
    static let directory = URL.temporaryDirectory.appendingPathComponent("study")
    static var stamp = 0.0
    static var frames = 0
    static let args = ProcessInfo.processInfo.arguments
    static var running = false

    static func frameCompleted(_ time: Double) { stamp = time; frames += 1 }

    struct Fault: Error, CustomStringConvertible {
        let description: String
        init(_ message: String) { description = message }
    }

    static func check(_ condition: @autoclosure () throws -> Bool, _ reason: String) throws {
        guard try condition() else { throw Fault(reason) }
    }

    static func log(_ line: String) {
        print(line)
        fflush(stdout)
    }

    static func wait(_ description: String, timeout: Double = 90, until done: () -> Bool) async throws {
        let start = CACurrentMediaTime()
        while !done() {
            if CACurrentMediaTime() - start > timeout { throw Fault("timeout " + description) }
            try await Task.sleep(for: .milliseconds(40))
        }
    }

    static func signal(_ key: String) throws {
        try key.write(to: directory.appendingPathComponent("shot"), atomically: true, encoding: .utf8)
    }

    static func shot(_ key: String, _ game: MobileGame, redraw: Bool = true) async throws {
        if redraw {
            let last = stamp
            game.zoom(1)
            if game.session != nil && game.sheet == nil {
                try await wait("draw " + key) { stamp > last }
            }
        }
        try await Task.sleep(for: .milliseconds(550))
        try check(game.problem == nil && game.graphicsError == nil, "graphics or storage error " + key)
        log("MOBILE_FRAME \(key) day \(game.world.day) tick \(game.world.tick) people \(game.world.population) painted \(frames)")
        if args.contains("--screens") {
            try signal(key)
            try await wait("capture " + key) {
                !FileManager.default.fileExists(atPath: directory.appendingPathComponent("shot").path)
            }
        }
    }

    static func fingerprint(_ item: World) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        return try encoder.encode(item)
    }

    static func run(_ game: MobileGame) async {
        guard !running, args.contains("--walkthrough"),
              Bundle.main.bundleIdentifier == "run.kan.satoyama.ios-study" else { return }
        running = true
        do {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            try await play(game)
            log("MOBILE_WALKTHROUGH_OK")
            try signal("SUCCESS")
        } catch {
            log("MOBILE_WALKTHROUGH_FAILED \(error)")
            try? signal("FAILURE")
        }
    }

    private static func audioCheck(_ game: MobileGame) throws {
        let clips = BirdClipLibrary.load()
        try check(clips.slices.count == 10, "bird samples")
        let sound = Soundscape()
        let engine = sound.mobileEngine
        guard let format = AVAudioFormat(standardFormatWithSampleRate: BirdClipLibrary.sampleRate, channels: 2),
              let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 2048) else {
            throw Fault("offline audio format")
        }
        try engine.enableManualRenderingMode(.offline, format: format, maximumFrameCount: buffer.frameCapacity)
        defer { engine.stop(); engine.disableManualRenderingMode() }
        sound.start(with: clips)
        try check(engine.isRunning && engine.isInManualRenderingMode, "manual audio")
        sound.update(game.world, camera: game.lens.camera, time: game.world.seconds)
        func peak() throws -> Float {
            var peak: Float = 0
            for _ in 0..<24 {
                let status = try engine.renderOffline(buffer.frameCapacity, to: buffer)
                guard status == .success, let data = buffer.floatChannelData else { throw Fault("render audio") }
                for sample in 0..<Int(buffer.frameLength) {
                    for channel in 0...1 {
                        let level = abs(data[channel][sample])
                        guard level.isFinite && level <= 1 else { throw Fault("audio range") }
                        peak = max(peak, level)
                    }
                }
            }
            return peak
        }
        let audible = try peak()
        sound.muted = true
        _ = try peak()
        let silent = try peak()
        try check(audible > 0.0001 && silent < 0.00001, "audio on/off \(audible) \(silent)")
        log("MOBILE_AUDIO_OK stereo 48 kHz clips \(clips.slices.count) peak \(audible) muted \(silent)")
    }

    // Verify that empty SwiftUI space really reaches the underlying UIView.
    // This is independent of the calls below that drive the model.
    private static func checkCanvas(_ game: MobileGame) throws {
        guard let window = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene })
            .flatMap(\.windows).first(where: \.isKeyWindow) else { throw Fault("no key window") }
        let middle = CGPoint(x: window.bounds.midX, y: window.bounds.midY)
        let target = window.hitTest(middle, with: nil)
        guard let canvas = target as? VillageCanvas, let handlers = canvas.gestureRecognizers else {
            throw Fault("covered playfield \(String(describing: target.map { type(of: $0) }))")
        }
        try check(handlers.contains(where: { $0 is UITapGestureRecognizer }) &&
                  handlers.contains(where: { $0 is UIPinchGestureRecognizer }) &&
                  handlers.compactMap({ $0 as? UIPanGestureRecognizer }).count == 2, "missing input")
        try check(distance(game.size, canvas.viewport) < 1, "viewport mismatch")
        log("MOBILE_HIT_OK \(canvas.viewport) tap orbit move pinch")
    }

    // Invoke the same scene-phase handlers that iOS calls when switching
    // away. Keep the system clock and other apps untouched.
    private static func backgroundCheck(_ game: MobileGame) async throws {
        guard let session = game.session, let elapsed = session.live.world.season?.elapsed else {
            throw Fault("no live village")
        }
        let before = try fingerprint(session.live.world)
        game.review(0)
        try await wait("review before sleep") { session.past != nil }
        let now = Date()
        game.active(.inactive, at: now)
        game.active(.background, at: now)
        let disk = try game.shelf.open(session.slot)
        try check(fingerprint(disk.world) == before && game.world.tick == 0, "background saved history")
        let saved = try Data(contentsOf: session.store.url)
        game.active(.background, at: now.addingTimeInterval(1))
        try check(Data(contentsOf: session.store.url) == saved, "duplicate background write")
        let resume = now.addingTimeInterval(40)
        game.active(.active, at: resume)
        try await wait("apply absence") { session.through == nil }
        try check(game.world.tick == 0 && game.reviewing, "lost historical view")
        game.present()
        try check(game.world.season?.elapsed == elapsed + 400, "incorrect absence interval")
        game.active(.active, at: resume)
        try check(session.through == nil && game.world.season?.elapsed == elapsed + 400, "double resume")
        game.save(quiet: true, at: resume)
        try check(fingerprint(game.shelf.open(session.slot).world) == fingerprint(game.world), "resumed save")
        log("MOBILE_BACKGROUND_OK past preserved, present saved, 40s applied once")
    }

    private static func sights(_ game: MobileGame) async throws {
        let before = try fingerprint(game.world)
        let outside = game.lens.camera.eye
        let all = VillageSight.allCases
        var count = 0
        for (offset, sight) in all.enumerated() {
            guard sight.available(in: game.world) else { continue }
            game.focus(.sight(sight))
            try check(game.lens.subject == .sight(sight), "unavailable sight \(sight)")
            for index in sight.views(in: game.world).indices {
                game.selectSight(index)
                let number = 30 + 6 * offset + index
                try await shot("\(number)-" + String(describing: sight), game)
                try check(game.lens.sightCamera?.index == index, "lost sight \(sight) \(index)")
                if sight == .river && index == 1 {
                    try check(game.lens.camera.eye.y < 0, "dry underwater camera")
                }
                if sight == .orbit && index == 0 {
                    game.toggleJourney()
                    try await wait("ignition") { (game.lens.sightCamera?.seconds ?? 0) > 0.3 }
                    game.toggleJourney()
                    game.nextStage()
                    game.nextStage()
                    game.nextStage()
                    try await shot("70-earth", game)
                    try check(game.lens.sightCamera?.voyage?.altitude ?? 0 > 350_000, "orbit altitude")
                }
                count += 1
            }
            game.disengage()
            try check(game.lens.camera.eye == outside && game.lens.sightCamera == nil, "return from \(sight)")
        }
        try check(fingerprint(game.world) == before, "sight changed the village")
        log("MOBILE_SIGHTS_OK day \(game.world.day) \(count) views, unchanged village")
    }

    private static func syncCheck(_ game: MobileGame) async throws {
        if game.session != nil { game.leave() }
        try check(game.session == nil, "did not return to the shelf for sync")
        guard let index = args.firstIndex(of: "--shared"), args.indices.contains(index + 1),
              args[index + 1].range(of: "^shared-[a-f0-9]{32}$", options: .regularExpression) != nil else {
            throw Fault("missing shared directory")
        }
        let folder = directory.appendingPathComponent(args[index + 1], isDirectory: true)
        await game.connectSyncFolder(folder)
        let sync = try VillageSync.configured()
        guard let incoming = game.sharedVillages.entries.first, game.sharedVillages.entries.count == 1 else {
            throw Fault("missing Mac checkpoint")
        }
        let mac = try sync.receive(incoming.revision)
        game.show(.library)
        try await shot("71-shared", game, redraw: false)
        await game.openShared(incoming)
        try check(game.archive.id == mac.id && game.session?.paused == true &&
                  fingerprint(game.world) == fingerprint(mac.world), "shared village identity or state")
        try await wait("shared village frame") { game.showingScene }
        try await shot("72-synced", game)
        game.advance(to: .tomorrow)
        try await wait("one shared day") { game.session?.goal == nil }
        try check(game.world.day == mac.world.day + 1, "shared village calendar")
        let onPhone = try fingerprint(game.world)
        await game.handOff()
        try check(game.session == nil && game.problem == nil, "handoff did not return to shelf")
        guard let sent = game.sharedVillages.entries.first, game.sharedVillages.entries.count == 1 else {
            throw Fault("missing phone checkpoint")
        }
        let restored = try sync.receive(sent.revision)
        try check(sent.revision.parent == incoming.id && mac.id == restored.id &&
                  fingerprint(restored.world) == onPhone, "sent state or ancestry")
        try await shot("73-published", game, redraw: false)
        log("MOBILE_SYNC_OK same village \(mac.world.day) to \(restored.world.day)")
    }

    private static func disasterCheck(_ game: MobileGame, _ session: VillageSession) async throws {
        session.pause()
        game.homeView()
        let before = session.live.commands.count
        game.prepareDisaster(.giantMeteor)
        game.aimDisasterAtCenter()
        try check(game.disasterTarget != nil, "no disaster target at camera center")
        game.cancelDisaster()
        game.confirmDisaster()
        try check(session.live.commands.count == before, "cancelling wrote a disaster")

        let giantSite = P(12, 6)
        var crater: (point: P, originalHeight: Float)?
        for (index, kind) in DisasterKind.allCases.enumerated() {
            let frame = 74 + 3 * index
            let name = String(describing: kind).lowercased()
            game.prepareDisaster(kind)
            let count = session.live.commands.count
            game.confirmDisaster()
            try check(session.live.commands.count == count, "disaster without a target")
            let tap: P
            if kind == .giantMeteor {
                let map = TouchProjection(game.lens.resolved(in: game.world), size: game.size)
                guard let projected = map.screen(V(giantSite.x, game.world.impactFloor(giantSite), giantSite.y)) else {
                    throw Fault("giant meteor site is outside the camera")
                }
                tap = projected
            } else {
                tap = game.size * 0.5
            }
            game.tap(tap)
            guard let target = game.disasterTarget else { throw Fault("map tap did not select \(kind)") }
            if kind == .giantMeteor {
                try check(distance(target, giantSite) < 0.05, "giant meteor tap selected a different site")
                crater = (target, game.world.impactGround(target))
            }
            try check(game.disasterMark != nil && session.live.commands.count == count, "target preview triggered \(kind)")
            try await shot("\(frame)-\(name)target", game)
            try checkCanvas(game)
            let tick = game.world.tick
            game.confirmDisaster()
            try check(game.disaster == nil && game.disasterTarget == nil &&
                      !session.paused && session.rate == 1, "disaster did not return to real time")
            try check(session.live.commands.last?.kind == kind.rawValue &&
                      game.world.activeSandboxDisaster?.p == target, "incorrect disaster command")
            let opening = kind == .explosion ? 3 : kind.isMeteor ? 8 : 32
            try await wait("disaster opening \(kind)") { game.world.tick >= tick + opening }
            session.pause()
            try await shot("\(frame + 1)-\(name)start", game)
            game.play(1)
            let impact = kind == .explosion ? 28 :
                kind.isMeteor ? DisasterKind.meteorImpactTick + 3 : DisasterKind.waveArrivalTick
            try await wait("disaster stage \(kind)") { game.world.tick >= tick + impact }
            session.pause()
            try await shot("\(frame + 2)-\(name)impact", game)
        }

        game.save(quiet: true)
        let saved = try fingerprint(session.world)
        let disk = try game.shelf.open(session.slot)
        try check(disk.format == Archive.meteorFormat && fingerprint(disk.world) == saved, "disasters lost on save")
        guard let crater else { throw Fault("no giant meteor test site") }
        let point = crater.point
        let height = disk.world.impactGround(point)
        try check(height < crater.originalHeight, "giant meteor did not leave a depression on disk")
        let camera = Camera(center: V(point.x, 0, point.y), yaw: 0, pitch: 1.15, radius: 32)
        let map = TouchProjection(camera, size: game.size)
        let floor = disk.world.impactFloor(point)
        guard let screen = map.screen(V(point.x, floor, point.y)),
              let hit = map.terrain(screen, in: disk.world, buildings: false) else {
            throw Fault("tap did not reach the saved crater floor")
        }
        try check(distance(hit.ground, point) < 0.02, "crater tap did not use the new terrain height")
        game.prepareDisaster(.meteor)
        game.aimDisasterAtCenter()
        game.review(0)
        try check(game.disaster == nil && game.disasterTarget == nil, "entered replay with pending disaster")
        try await wait("disaster replay guard") { session.past != nil }
        game.prepareDisaster(.meteor)
        game.aimDisasterAtCenter()
        game.confirmDisaster()
        try check(game.disaster == nil && fingerprint(session.live.world) == saved, "replay changed live disaster state")
        game.present()
        log("MOBILE_DISASTERS_OK target, confirm, cancel, crater picking, save and replay")
    }

    private static func play(_ game: MobileGame) async throws {
        let initial = CACurrentMediaTime()
        try await wait("first frame", timeout: 150) { game.showingScene || game.graphicsError != nil }
        log("MOBILE_FIRST_FRAME \(CACurrentMediaTime() - initial) seconds, \(game.size)")
        if args.contains("--landscape") {
            guard let scene = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene })
                .first(where: { $0.activationState == .foregroundActive }) else { throw Fault("no scene") }
            scene.requestGeometryUpdate(.iOS(interfaceOrientations: .landscapeRight))
            try await wait("rotate", timeout: 15) { game.size.x > game.size.y && game.showingScene }
            try await Task.sleep(for: .milliseconds(650))
            log("MOBILE_LANDSCAPE \(game.size)")
        }
        if args.contains("--reopen") {
            guard let card = game.shelfList.cards.first else { throw Fault("missing village") }
            await game.open(card.id)
            try await wait("relaunch") { game.showingScene && game.ready }
            game.session?.pause()
            try check(game.world.day >= card.day && game.archive.validClock, "relaunch")
            if args.contains("--shared") {
                let entries = try VillageSync.configured().listing().entries
                try check(entries.count == 1 && entries.first?.revision.village == game.archive.id,
                          "folder or synchronized village lost on relaunch")
                log("MOBILE_SYNC_REOPEN_OK")
            }
            try await shot("19-reopened", game)
            try await backgroundCheck(game)
            return
        }
        try await shot("01-bay", game, redraw: false)
        game.choose(.hakodate)
        try await wait("north") { game.showingScene }
        try await shot("02-hakodate", game, redraw: false)
        if !args.contains("--north") {
            game.choose(.hiroshima)
            try await wait("south") { game.showingScene }
        }
        game.start()
        guard let session = game.session else { throw Fault("new village") }
        try await wait("mounted") { game.showingScene && game.ready }
        try await shot("03-start", game)
        try checkCanvas(game)
        if args.contains("--disasters") {
            try await disasterCheck(game, session)
            return
        }
        if args.contains("--audio") { try audioCheck(game) }
        let radius = game.lens.camera.radius
        let yaw = game.lens.camera.yaw
        for _ in 0..<20 {
            game.drag(P(2.1, 0.23), move: false)
            game.zoom(1.025)
            game.drag(P(0.37, 0.12), move: true)
            try await Task.sleep(for: .milliseconds(50))
        }
        try check(game.lens.camera.radius < radius && game.lens.camera.yaw < yaw, "orbit/zoom")
        try await shot("04-closer", game)
        game.homeView()
        let prior = frames, start = CACurrentMediaTime()
        game.advance(to: .arrival)
        try await wait("first visitor") { session.goal == nil }
        try check(session.paused && !session.world.isWilderness, "no visitors")
        log("MOBILE_ARRIVAL \(frames-prior) frames, \(CACurrentMediaTime()-start) seconds")
        try await shot("05-camp", game)
        game.homeView()
        for kind in VillageSession.Gift.allCases {
            game.prepare(kind)
            let before = session.live.commands.count
            let vp = TouchProjection(game.lens.resolved(in: game.world), size: game.size)
            for location in [P(5, -6), P(-5.5, -5), P(6, 2), P(-4, 4)] where game.gift != nil {
                if let point = vp.screen(V(location.x, floorY(location), location.y)) {
                    game.tap(point)
                }
            }
            try check(game.gift == nil && session.live.commands.count == before+1 &&
                      session.live.commands.last?.kind == kind.rawValue, "tap gift \(kind)")
        }
        try await shot("06-care", game)
        game.show(.clock)
        try await shot("07-speed", game, redraw: false)
        game.advance(to: .firstHome)
        try await wait("first house") { session.goal == nil }
        try check(session.paused && game.world.season?.settled != nil, "no settlement")
        try await shot("08-settled", game)
        game.show(.observe)
        try await shot("09-people", game, redraw: false)
        guard let id = game.world.people.first(where: { $0.species == 0 })?.identity else {
            throw Fault("no resident")
        }
        game.focus(.resident(id))
        try await shot("10-resident", game)
        game.drag(P(0.5, 1.2), move: true)
        game.zoom(1.05)
        try check(game.lens.subject == .resident(id), "lost resident while zooming")
        game.lifeID = id
        game.show(.life)
        try await shot("11-life", game, redraw: false)
        game.homeView()
        guard let layout = game.world.lots.indices.compactMap({ HouseLayout(game.world, $0) }).first else {
            throw Fault("no room")
        }
        let lot = layout.lot
        let site = game.world.site(lot)
        let projection = TouchProjection(game.lens.resolved(in: game.world), size: game.size)
        if let point = projection.screen(pos(site) + 2.7 * up),
           point.x > 0, point.x < game.size.x, point.y > 0, point.y < game.size.y {
            game.tap(point)
            log("MOBILE_ROOF \(lot) selected \(game.lens.room?.lot ?? -1)")
        }
        if game.lens.room == nil {
            game.focus(.home(HouseVisit(lot: lot, floor: layout.bestFloor(game.world))))
        }
        try check(game.lens.room?.lot == lot, "wrong floor")
        try await shot("12-interior", game)
        game.disengage()
        if let animal = game.world.ecology.animals.first(where: { $0.species == .hare && $0.canObserve })
            ?? game.world.ecology.animals.first(where: \.canObserve) {
            game.focus(.animal(animal.id))
            try await wait("focus wildlife") { game.lens.framing == nil }
            try await shot("13-wildlife", game)
        }
        game.homeView()
        let startDay = game.world.day
        game.advance(to: args.contains("--year") ? .year : .month)
        try await wait("calendar", timeout: 320) { session.goal == nil }
        try check(session.paused && game.world.day == startDay + (args.contains("--year") ? 365 : 30),
                  "wrong stopping day")
        try await shot("14-grown", game)
        if args.contains("--sights") && !args.contains("--desktop") { try await sights(game) }
        game.show(.water)
        try await shot("15-reserves", game, redraw: false)
        game.sheet = nil
        try await Task.sleep(for: .milliseconds(520))
        game.show(.journal)
        try await shot("16-history", game, redraw: false)
        let saved = try fingerprint(game.world)
        let eye = game.lens.camera.eye
        game.review(0)
        try await wait("review") { session.past != nil }
        try check(game.world.tick == 0 && !game.ready, "wrong memory")
        try await shot("17-past", game)
        game.present()
        try check(try fingerprint(game.world) == saved && eye == game.lens.camera.eye, "live changed")
        game.save()
        let disk = try game.shelf.open(session.slot)
        try check(try fingerprint(disk.world) == saved && disk.validClock, "save/load")
        try FileManager.default.copyItem(at: session.store.url, to: directory.appendingPathComponent("village.plist"))
        game.leave()
        try await wait("shelf") { game.session == nil && game.shelfList.cards.contains(where: { $0.id == session.slot }) }
        game.show(.library)
        try await shot("18-shelf", game, redraw: false)
        if args.contains("--transfer") {
            guard let data = await game.exportCopy(session.slot) else { throw Fault("export copy") }
            let url = directory.appendingPathComponent("export.plist")
            try data.write(to: url, options: .atomic)
            let original = try Data(contentsOf: session.store.url)
            await game.takeCopy(from: url)
            try check(game.session?.paused == true && game.session?.slot != session.slot, "copy not paused")
            try check(game.archive.id != session.live.id && fingerprint(game.world) == saved, "copy differs")
            try check(Data(contentsOf: session.store.url) == original, "original changed")
            try await wait("import picture") { game.showingScene }
            try await shot("20-copy", game)
            log("MOBILE_IMPORT_OK new id, original intact")
        }
        if args.contains("--desktop") {
            if game.session != nil {
                game.leave()
                try await wait("return to shelf") { game.session == nil }
            }
            let url = directory.appendingPathComponent("desktop.plist")
            let source = try Data(contentsOf: url)
            let expected = try Store(url: url).load()
            await game.takeCopy(from: url)
            try check(game.session?.paused == true && game.archive.id != expected.id, "desktop copy")
            try check(fingerprint(game.world) == fingerprint(expected.world), "desktop replay mismatch")
            try check(Data(contentsOf: url) == source, "desktop input modified")
            try await wait("desktop picture") { game.showingScene }
            try await shot("21-desktop", game)
            if args.contains("--sights") { try await sights(game) }
            game.advance(to: .tomorrow)
            try await wait("next day") { game.session?.goal == nil }
            game.save()
            try check(game.world.day == expected.world.day + 1, "day after import")
            try await shot("22-tomorrow", game)
            log("MOBILE_DESKTOP_OK \(game.regionName) day \(expected.world.day) to \(game.world.day)")
        }
        if args.contains("--shared") { try await syncCheck(game) }
    }
}
#endif
