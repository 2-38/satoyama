import AVFoundation
import Metal

/// A private point-in-time copy. Keep the checkpoint before the first
/// frame only. Older saves cannot be simulated before their migration.
struct MovieRequest: Codable {
    var archive: Archive
    let timeline: MovieTimeline
    let camera: Camera
    var magnification: Float?
    let underground: Subsurface
    let showWater: Bool
    let sound: Bool

    init(archive: Archive, endpoint: World, timeline: MovieTimeline, camera: Camera, underground: Subsurface,
         showWater: Bool, sound: Bool) {
        precondition(endpoint.tick == timeline.last)
        self.archive = archive
        // An old-world replay can end before the streets were upgraded.
        // Keep the settings at the cursor when discarding later commands.
        self.archive.world = endpoint
        self.timeline = timeline
        self.camera = camera
        self.underground = underground
        self.showWater = showWater
        self.sound = sound
        let base = archive.migration?.world.tick ?? 0
        let snap = archive.snapshots.last { (base...timeline.first).contains($0.world.tick) }
        self.archive.snapshots = snap.map { [$0] } ?? []
        self.archive.history = []
        self.archive.agentRequests = nil
        self.archive.commands = Array(archive.commands.prefix { $0.tick <= timeline.last })
    }
}

/// The helper runs without NSApplication. The simulation, saved game, model,
/// screen saver feed, audio device and notification settings are never opened.
enum MovieRender {
    static let file = "Village.mp4"

    static func run() -> Never {
        let owner = getppid()
        Task { @MainActor in
            do {
                let data = FileHandle.standardInput.readDataToEndOfFile()
                let job = try PropertyListDecoder().decode(MovieRequest.self, from: data)
                let url = URL(fileURLWithPath: file)
                guard owner > 1, !FileManager.default.fileExists(atPath: url.path) else {
                    throw MovieFailure.settings
                }
                try await render(job, to: url, owner: owner)
                exit(0)
            } catch {
                print("movie failed", (error as NSError).domain, (error as NSError).code)
                fflush(stdout)
                exit(1)
            }
        }
        dispatchMain()
    }

    @MainActor static func render(_ job: MovieRequest, to url: URL, owner: pid_t) async throws {
        let t = job.timeline, rate = MovieTimeline.rate
        guard t.first >= (job.archive.migration?.world.tick ?? 0),
              t.last <= job.archive.world.tick, t.last > t.first, t.last < Int.max / 2,
              (2...60 * rate).contains(t.frames), let device = MTLCreateSystemDefaultDevice() else {
            throw MovieFailure.timeline
        }
        let renderer = try Renderer(device)
        renderer.region(job.archive.region, job.archive.origin)
        renderer.camera = job.camera
        renderer.fixedMagnification = min(3.64, max(1, job.magnification ?? 1))
        renderer.underground = job.underground
        renderer.showScale = false
        renderer.showWater = job.showWater
        let writer = try FilmWriter(device: device, url: url, width: 1920, height: 1080,
                                    rate: rate, sound: job.sound)
        var finished = false
        defer { if !finished { writer.cancel() } }
        var player = job.archive.past(t.first)
        var previous = player.world
        let album = try t.album.map { try MovieAlbumPass($0, job, renderer, player, owner) }
        // AVFoundation can hold one input until the other track is further
        // ahead. The sound generator follows a second lightweight playback
        // cursor. It can advance independently, without retaining video frames.
        let audioStart = player
        let audio = Task { @MainActor in
            guard job.sound else { return }
            var cursor = audioStart
            var ambience = Ambience()
            let chunk = 48_000 / rate
            var samples = [Float](repeating: 0, count: chunk)
            do {
                for frame in 0..<t.frames {
                    try Task.checkCancellation()
                    if album == nil { cursor.seek(t.at(frame).tick, job.archive.commands) }
                    let (level, coast) = album?.sound(frame) ?? Soundscape.mix(cursor.world, job.camera.center)
                    for i in samples.indices {
                        let j = frame * chunk + i
                        let fade = min(1, Float(min(j, t.frames * chunk - j - 1)) / 12_000)
                        samples[i] = tanh(ambience.sample(level, coast) * 2.5) * fade
                    }
                    try await writer.appendPCM(samples, at: Int64(frame * chunk))
                }
                writer.finishSound()
            } catch {
                writer.cancel()
                throw error
            }
        }
        defer { audio.cancel() }
        var updated = -1
        for frame in 0..<t.frames {
            guard getppid() == owner else { throw MovieFailure.interrupted }
            let picture = try writer.surface()
            let command: MTLCommandBuffer
            if let album {
                command = try await album.mix(frame, into: picture.texture, renderer)
            } else {
                let sample = t.at(frame)
                if player.world.tick < sample.tick {
                    player.seek(sample.tick - 1, job.archive.commands)
                    previous = player.world
                    player.seek(sample.tick, job.archive.commands)
                }
                guard player.world.tick == sample.tick else { throw MovieFailure.timeline }
                command = autoreleasepool {
                    let w = sample.fraction == 1 ? player.world : player.world.interpolated(from: previous, sample.fraction)
                    renderer.fraction = sample.fraction
                    return renderer.draw(w, picture.texture)
                }
            }
            command.commit()
            await command.completed()
            guard command.status == .completed else { throw MovieFailure.command }
            try await writer.append(picture, at: CMTime(value: Int64(frame), timescale: Int32(rate)))
            let percent = (frame + 1) * 99 / t.frames
            if updated < percent {
                print("progress", percent)
                fflush(stdout)
                updated = percent
            }
        }
        guard album != nil || player.world.tick == t.last else { throw MovieFailure.timeline }
        writer.finishFrames()
        try await audio.value
        try await writer.finish(at: CMTime(value: Int64(t.frames), timescale: Int32(rate)))
        finished = true
        print("movie", t.first, t.last, t.frames)
        fflush(stdout)
    }
}
