import Foundation
import Metal
import simd

@main
struct VillageChecks {
    struct Failure: Error, CustomStringConvertible {
        let description: String
        init(_ value: String) { description = value }
    }
    static func expect(_ result: @autoclosure () throws -> Bool, _ message: String,
                       line: UInt = #line) throws {
        guard try result() else { throw Failure("\(line) \(message)") }
    }

    static func bytes<T: Encodable>(_ item: T) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        return try encoder.encode(item)
    }

    static func replay(_ head: Archive) throws {
        var source = head
        source.snapshots = []
        let result = source.past(head.world.tick)
        try expect(bytes(result.world) == bytes(head.world), "replay differs at \(head.world.tick)")
    }

    static func run(_ land: MobileLand, in shelf: VillageShelf, at now: Date) throws {
        let new = land.start(seed: 81, afternoon: true, now: now)
        try expect(new.validClock && new.dynamics == 13 && new.world.clockLabel == "13:00", "new village")
        try expect(new.world.setting.terrain == (land == .hiroshima ? 1 : 2), "terrain")
        let (slot, head) = try shelf.insert(new)
        let game = VillageSession(head, slot: slot, in: shelf)
        let file = game.store.url
        let preview = try Data(contentsOf: file)
        try expect(shelf.list().cards.filter { $0.id == slot }.count == 1, "one card")
        try expect(Data(contentsOf: file) == preview, "listing wrote the village")
        game.enter(at: now.addingTimeInterval(90))
        try expect(!game.canAct && game.give(.meal, at: .zero) == nil, "gift while resuming")
        try expect(game.catchUp(maximum: 320) == 320, "short resume")
        try game.flush(at: now.addingTimeInterval(120))
        try expect(try shelf.open(slot).lastWall == CivilOrigin.instant(now) + 320, "lost a partial absence")
        try expect(game.catchUp() == 580 && game.through == nil, "resume remainder")
        try expect(game.world.season?.elapsed == 900, "elapsed time")
        for rate in Season.rates {
            game.play(rate)
            let before = game.world.season!.elapsed
            _ = game.advance(seconds: 1.0, budget: 10)
            let step = Season.span(at: rate)
            try expect(game.world.season!.elapsed - before == rate * 10 / step * step, "rate \(rate)")
            try expect(game.live.validClock, "invalid clock")
        }
        let beforeGift = game.world.food
        let openCount = game.live.commands.count
        try expect(game.give(.meal, at: P(stream(8), 8)) == nil &&
                   game.give(.meal, at: .zero) == nil && game.live.commands.count == openCount, "meal in river")
        try expect(game.give(.meal, at: P(5.9, -8)) != nil && game.world.food > beforeGift, "meal")
        try expect(game.give(.water, at: P(5.3, 10)) != nil, "water")
        let count = game.live.commands.count
        try expect(game.give(.water, at: P(.nan, 0)) == nil && game.live.commands.count == count, "NaN")
        game.pause()
        let paused = game.world.tick
        _ = game.advance(seconds: 10)
        try expect(game.world.tick == paused, "advance during pause")

        for stop in [VillageSession.Stop.arrival, .firstHome, .tomorrow, .month, .year] {
            if stop.reached(in: game.world) { continue }
            let start = game.world.season!.elapsed
            game.fastForward(stop)
            for _ in 0..<500 where game.goal != nil { _ = game.advance(seconds: 1.0, budget: 0.3) }
            try expect(game.paused && game.goal == nil, "did not stop at \(stop)")
            if stop == .arrival || stop == .firstHome {
                try expect(stop.reached(in: game.world), "missed \(stop)")
            } else {
                try expect(game.world.season!.elapsed == start + stop.interval(in: game.world), "date drift")
            }
            try expect(game.live.validClock, "invalid head after \(stop)")
            if stop == .firstHome { try testLens(game.world) }
        }
        try expect(game.world.population > 0 && !game.live.history.isEmpty, "no villagers or history")
        try testSights(game.world)
        if CommandLine.arguments.contains("--render") {
            try autoreleasepool { try render(game.live, land: land) }
        }
        try expect(game.world.waterBudgetReport().entries.count == 7, "water meter")

        let saveAt = now.addingTimeInterval(120)
        try expect(game.autosave(at: saveAt), "asynchronous save")
        try expect(game.give(.meal, at: P(4.6, 8)) != nil, "second meal")
        try game.finishSave(wait: true)
        try game.flush(at: saveAt)
        let actual = try shelf.open(slot)
        try expect(bytes(actual.world) == bytes(game.world), "disk differs")
        try replay(actual)
        let exported = try VillageTransfer.data(for: actual, now: saveAt)
        let rebuilt = try VillageTransfer.rebuild(exported, now: saveAt)
        try expect(rebuilt.id != actual.id && bytes(rebuilt.world) == bytes(actual.world), "transfer world")
        try expect(bytes(rebuilt.history) == bytes(actual.history), "transfer history")
        try expect(rebuilt.lastWall == CivilOrigin.instant(saveAt), "absence cursor")
        try expect(bytes(rebuilt.commands) == bytes(actual.commands), "transfer actions")
        print("MOBILE_TRANSFER_OK", land, actual.world.tick, exported.count, "bytes")
        let old = game.live.history.first!.tick
        let unchanged = try bytes(game.live)
        let saved = try Data(contentsOf: file)
        try expect(game.review(tick: old), "replay request")
        game.pollReview(wait: true)
        try expect(game.world.tick == old && game.past != nil, "jump")
        try expect(game.give(.meal, at: .zero) == nil && !game.canAct, "wrote to past")
        try expect(!game.review(tick: 0), "nested review")
        _ = game.advance(seconds: 1.0)
        try expect(bytes(game.live) == unchanged && Data(contentsOf: file) == saved, "live change")
        try game.flush(at: saveAt)
        try expect(bytes(shelf.open(slot).world) == bytes(actual.world), "past saved")
        game.returnToPresent(at: saveAt)
        try expect(bytes(game.world) == bytes(actual.world), "present not restored")
        try expect(game.review(tick: 1), "second jump")
        game.returnToPresent(at: saveAt)
        try expect(game.past == nil && game.jump == nil, "cancelled jump arrived")

        var newer = try shelf.open(slot)
        try game.store.save(&newer)
        let after = try Data(contentsOf: file)
        do {
            try game.flush(at: saveAt)
            throw Failure("overwrote another save")
        } catch StoreError.conflict { }
        try expect(Data(contentsOf: file) == after, "conflict damaged disk")
        print("MOBILE_WORLD_OK", land.name, "v13 day", actual.world.day, "ticks", actual.world.tick,
              "population", actual.world.population, "entries", actual.history.count, "events", actual.commands.count)
    }

    static func testLens(_ world: World) throws {
        for size in [P(375, 667), P(402, 874), P(1194, 834), P(834, 1194)] {
            let aspect = size.x / size.y
            var lens = TouchLens.river(aspect: aspect)
            let camera = lens.resolved(in: world)
            let map = TouchProjection(camera, size: size)
            try expect(distance(map.screen(camera.center)!, size * 0.5) < 0.002, "tap center")
            let q = P(3.7, -2)
            let tap = map.screen(V(q.x, floorY(q), q.y))!
            let result = map.terrain(tap, in: world, buildings: false)
            try expect(result.map { distance($0.ground, q) < 0.02 } == true, "ground pick")
            try expect(map.terrain(P(-2, 31), in: world, buildings: false) == nil, "off screen")
            lens.orbit(P(30, -10))
            try expect(lens.camera.pitch < camera.pitch && lens.camera.yaw < camera.yaw, "orbit")
            lens.magnify(2)
            try expect(lens.camera.radius < camera.radius, "pinch")
            lens.pan(P(4, 23), height: size.y)
            try expect(distance(lens.camera.center, camera.center) > 0.2, "move")
            for i in world.lots.indices {
                guard let visit = HouseLayout(world, i) else { continue }
                let home = HouseVisit(lot: i, floor: visit.bestFloor(world))
                let house = world.site(i)
                var overhead = Camera(center: pos(house), yaw: 0, pitch: 1.45, radius: 40)
                overhead.center.y = 1.1
                let close = TouchProjection(overhead, size: size)
                try expect(close.terrain(size * 0.5, in: world, buildings: true)?.home == i, "roof pick")
                try expect(lens.focus(on: .home(home), in: world, aspect: aspect), "visit")
                try expect(lens.room == home && lens.follow(in: world, aspect: aspect), "room lost")
                if let index = world.people.firstIndex(where: { $0.species == 0 }),
                   let id = world.people[index].identity {
                    var walk = world
                    walk.people[index].passage = nil
                    try expect(lens.focus(on: .resident(id), in: walk, aspect: aspect), "visitor focus")
                    lens.orbit(P(12, 2))
                    let street = lens.camera
                    walk.people[index].passage = Doorway(lot: i, step: Doorway.frames, arrived: world.season?.elapsed)
                    try expect(lens.follow(in: walk, aspect: aspect) && lens.room?.lot == i &&
                               lens.subject == .resident(id), "lost visitor indoors")
                    lens.orbit(P(19, 3))
                    walk.people[index].passage = nil
                    try expect(lens.follow(in: walk, aspect: aspect) && lens.room == nil &&
                               lens.subject == .resident(id) && lens.camera.yaw == street.yaw, "lost visitor on exit")
                }
                break
            }
            if let resident = world.people.first(where: { $0.species == 0 })?.identity {
                try expect(lens.focus(on: .resident(resident), in: world, aspect: aspect), "resident focus")
            }
            if let animal = world.ecology.animals.first(where: \.canObserve) {
                try expect(lens.focus(on: .animal(animal.id), in: world, aspect: aspect), "animal focus")
                let before = lens.camera.center
                lens.pan(P(0.8, 0.4), height: size.y)
                try expect(lens.subject == .animal(animal.id) && lens.camera.center == before, "pinch drift")
                guard let pending = lens.framing else { throw Failure("angle request") }
                let target = lens.camera
                lens.orbit(P(28, -17))
                let chosen = lens.camera
                lens.accept(target, for: pending)
                try expect(lens.camera.yaw == chosen.yaw && lens.camera.pitch == chosen.pitch, "stale angle after drag")
                _ = lens.focus(on: .animal(animal.id), in: world, aspect: aspect)
                try expect(lens.framing != pending, "old angle accepted after reselection")
                if let current = lens.framing {
                    lens.accept(chosen, for: current)
                    try expect(lens.camera.yaw == chosen.yaw && lens.framing == nil, "angle not applied")
                }
            }
            try expect(!lens.focus(on: .resident(-1), in: world, aspect: aspect), "missing resident")
        }
        print("TOUCH_CAMERA_OK portrait, landscape, compact, iPad")
    }

    // These synthetic camera samples never enter the archive. Year-long
    // simulated play and the real checkpoint/replay comparison run separately.
    static func testSights(_ source: World) throws {
        var world = source
        world.era = 4
        let aspects: [Float] = [0.40, 402 / 874, 375 / 667, 820 / 1180, 1, 1194 / 834, 874 / 402]
        var planes = 0, trains = 0
        var widest: Float = 0
        for day in [305, 311, 355, 3650] {
            world.season?.elapsed = day * Season.day
            guard let design = Airliners.design(world) else { throw Failure("missing flight") }
            let shape = Airliners.silhouette(design, level: 2)
            for aspect in aspects {
                var air = SightCamera(.plane)
                for index in 0...1 {
                    air.select(index, in: world)
                    for step in 0..<18 {
                        world.tick = step * design.period / 18
                        guard let flight = Airliners.flight(world),
                              let camera = air.resolve(world, aspect: aspect) else { throw Failure("missing view") }
                        let matrix = camera.vp(aspect) * look(camera.eye, camera.center)
                        var edge: Float = 0, top: Float = 0
                        for point in shape {
                            let clip = matrix * F(flight.world(point.p.xyz), 1)
                            guard clip.w > 0 else { throw Failure("airframe behind lens") }
                            edge = max(edge, abs(clip.x / clip.w))
                            top = max(top, abs(clip.y / clip.w))
                        }
                        try expect(edge < 0.96 && top < 0.67, "airframe cropped \(design) \(aspect) \(edge) \(top)")
                        widest = max(widest, edge)
                        planes += 1
                    }
                }
            }
        }
        var intersections = 0
        for day in [258, 273, 298, 312, 355, 730, 3650] {
            world.season?.elapsed = day * Season.day
            let station = StationAudit(world)
            for aspect in aspects {
                var train = SightCamera(.train)
                for tick in stride(from: 0, through: 1200, by: 2) {
                    world.tick = tick
                    guard let view = train.resolve(world, aspect: aspect, elapsed: 0.2) else { throw Failure("train") }
                    try expect(view.eye.z <= 52.461 && view.eye.z >= Railway.track && abs(view.eye.x) < 47, "station wall")
                    if let point = station.obstruction(view) {
                        if intersections < 8 { print("STATION_BLOCK", day, tick, aspect, view.eye, view.center, point) }
                        intersections += 1
                    }
                    if aspect < 0.86, let run = Railway.run(world, 1), run.stopped {
                        let front = V(run.x + run.direction * run.line.half, Railway.top + 2, Railway.track)
                        let clip = view.vp(aspect) * look(view.eye, view.center) * F(front, 1)
                        try expect(clip.w > 0 && abs(clip.x) < 0.88 * clip.w, "cropped cab")
                    }
                    trains += 1
                }
            }
        }
        try expect(intersections == 0, "station obscured in \(intersections) of \(trains) views")
        var nearest: Float = 100
        for aspect in aspects {
            for camera in [TouchLens.river(aspect: aspect).camera, TouchLens.bay(aspect: aspect).camera] {
                let ray = normalize(camera.center - camera.eye)
                // Both directions, from the jetty to the station and back.
                for frame in 0..<2880 {
                    let flight = AirShuttle(Float(frame) / 20, coast: true, night: 0)
                    let offset = flight.center - camera.eye
                    let along = max(0, min(camera.radius, dot(offset, ray)))
                    nearest = min(nearest, length(offset - ray * along))
                }
            }
        }
        try expect(nearest > 9, "shuttle crossed the village overview")
        print("MOBILE_SHUTTLE_CLEAR", nearest)
        var river = SightCamera(.river)
        river.select(1, in: world)
        try expect((river.resolve(world, aspect: 0.5)?.eye.y ?? 1) < 0, "river view")
        var trip = SightCamera(.orbit)
        world.season?.elapsed = 3650 * Season.day - 1
        try expect(trip.resolve(world, aspect: 1) == nil, "early space travel")
        world.season?.elapsed = 3650 * Season.day
        trip.travel()
        _ = trip.resolve(world, aspect: 0.459, elapsed: 1)
        try expect(trip.seconds == 0.1, "unbounded travel after suspension")
        trip.travel()
        for _ in 0..<3 { trip.skip() }
        for view in 0...2 {
            trip.select(view, in: world)
            let t = trip.seconds
            _ = trip.resolve(world, aspect: 1.4, elapsed: 1)
            try expect(trip.seconds == t && (trip.voyage?.altitude ?? 0) > 350_000, "paused orbit")
        }
        print("MOBILE_SIGHTS_OK airframes", planes, "widest", widest, "train", trains, "obstructions", intersections, "river orbit")
    }

    // Exercise the non-simulator mobile texture layout, shaders and geometry
    // on a Mac GPU. No window or drawable is required.
    static func render(_ archive: Archive, land: MobileLand) throws {
        guard let device = MTLCreateSystemDefaultDevice() else { throw Failure("Metal unavailable") }
        let renderer = try Renderer(device)
        renderer.depthOfField = false
        renderer.showLandscape = true
        renderer.region(archive.region, archive.origin)
        let world = archive.world
        for (width, height, orbit) in [(832, 1536, false), (1440, 1008, false), (768, 1344, true)] {
            try autoreleasepool {
                var scene = world
                let aspect = Float(width) / Float(height)
                var lens = TouchLens.river(aspect: aspect)
                if orbit {
                    scene.era = 4
                    scene.season?.elapsed = 3650 * Season.day
                    var trip = SightCamera(.orbit)
                    for _ in 0..<3 { trip.skip() }
                    _ = trip.resolve(scene, aspect: aspect, region: archive.region)
                    renderer.voyage = trip.voyage
                    try expect(renderer.voyage != nil, "missing spaceflight")
                } else if width > height {
                    guard let lot = world.lots.indices.first(where: { HouseLayout(world, $0) != nil }),
                          let plan = HouseLayout(world, lot) else { throw Failure("no house") }
                    let room = HouseVisit(lot: lot, floor: plan.bestFloor(world))
                    try expect(lens.focus(on: .home(room), in: world, aspect: aspect), "no room")
                }
                renderer.visiting = lens.room
                renderer.camera = lens.resolved(in: world)
                let image = renderer.texture(width, height, .bgra8Unorm)
                let command = renderer.draw(scene, image)
                let stride = width * 4
                guard let buffer = device.makeBuffer(length: stride * height, options: .storageModeShared),
                      let blit = command.makeBlitCommandEncoder() else { throw Failure("readback allocation") }
                blit.copy(from: image, sourceSlice: 0, sourceLevel: 0, sourceOrigin: .init(),
                          sourceSize: MTLSize(width: width, height: height, depth: 1), to: buffer,
                          destinationOffset: 0, destinationBytesPerRow: stride, destinationBytesPerImage: stride * height)
                blit.endEncoding()
                command.commit()
                command.waitUntilCompleted()
                if let error = command.error { throw error }
                if orbit {
                    let atlas = Atlas.shared.texture
                    try expect(atlas?.width == 5400 && atlas?.height == 2700, "orbital relief too large")
                }
                let pixels = buffer.contents().assumingMemoryBound(to: UInt8.self)
                var bins = Set<Int>()
                for i in Swift.stride(from: 0, to: stride * height, by: 4 * 37) {
                    bins.insert((Int(pixels[i]) + 2 * Int(pixels[i+1]) + Int(pixels[i+2])) / 4)
                }
                try expect(command.status == .completed && bins.count > 25, "empty frame")
                print("MOBILE_METAL_OK", land, width, height, "levels", bins.count,
                      "Metal resources MiB", device.currentAllocatedSize / (1024 * 1024))
            }
        }
    }

    static func transferChecks(_ shelf: VillageShelf, now: Date) throws {
        var archive = MobileLand.hiroshima.start(seed: 91, afternoon: false, now: now)
        archive.advanceCalendar(Season.pulse)
        try expect(archive.inject(1, P(6, 2)) != nil, "test gift")
        let playback = try VillageTransfer.data(for: archive)
        let (one, _) = try shelf.insert(try VillageTransfer.rebuild(playback))
        let first = try Data(contentsOf: shelf.store(for: one).url)
        let (two, clone) = try shelf.insert(try VillageTransfer.rebuild(playback))
        try expect(one != two && clone.id != shelf.open(one).id && Data(contentsOf: shelf.store(for: one).url) == first,
                   "copy overwrote original")
        func reject(_ data: Data) throws {
            do { _ = try VillageTransfer.rebuild(data); throw Failure("invalid copy accepted") }
            catch is VillageTransfer.Problem {}
        }
        try reject(Data("not a village".utf8))
        let mutations: [(inout Archive) -> Void] = [
            { $0.dynamics = 12 }, { $0.world.water += 1 }, { $0.world.tick = Int.max },
            { $0.commands.removeFirst() }, { $0.commands[1].tick = -1 },
            { $0.commands.append(Event(tick: 0, kind: 1, p: .zero)) },
            { $0.commands.append(Event(tick: 1, kind: 13, p: .zero, span: -1)) },
            { $0.commands.append(Event(tick: 2, kind: 1, p: .zero)) },
            { $0.commands.append(Event(tick: 1, kind: 10, p: .zero)) },
            { $0.commands.append(Event(tick: 1, kind: 1, p: P(.infinity, 3))) }
        ]
        for edit in mutations {
            var other = archive
            edit(&other)
            try reject(PropertyListEncoder().encode(other))
        }
        try expect(Data(contentsOf: shelf.store(for: one).url) == first, "mutation damaged a file")
        print("MOBILE_COPY_CHECKS_OK", mutations.count + 1, "rejections, duplicate kept separate")
    }

    static func main() {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        do {
            let shelf = VillageShelf(root: folder)
            let now = Date(timeIntervalSince1970: 1_797_220_800)
            try transferChecks(VillageShelf(root: folder.appendingPathComponent("copies")), now: now)
            try syncChecks(in: folder.appendingPathComponent("sync"), at: now)
            for land in MobileLand.allCases { try run(land, in: shelf, at: now) }
            let bad = shelf.store(for: UUID()).url
            try Data("damaged".utf8).write(to: bad)
            let list = try shelf.list()
            try expect(list.cards.count == 2 && list.unavailable == 1, "unreadable slot")
            try expect(Data(contentsOf: bad) == Data("damaged".utf8), "modified an unreadable slot")
            print("MOBILE_CHECKS_OK")
        } catch {
            try? FileManager.default.removeItem(at: folder)
            print("MOBILE_CHECKS_FAILED", error)
            exit(1)
        }
    }
}
