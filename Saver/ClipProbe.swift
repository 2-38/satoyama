import AppKit
import AVFoundation
import Metal
import ScreenSaver

/// QA only. No desktop or other windows. The saver owns the command buffer
/// and still presents it normally. The exported file uses its actual clock.
final class ClipProbe: NSObject, @unchecked Sendable {
    private var sink: FilmWriter?
    private var submitted = 0, encoded = 0
    private var lastPTS = CMTime.invalid
    private let limit: Double
    private let pending = DispatchGroup()
    private var failure: Error?
    private let notification = Notification.Name("run.kan.satoyama.testDrawable")

    init(_ primary: ScreenSaverView, seconds: Double) {
        limit = seconds
        super.init()
        NotificationCenter.default.addObserver(self, selector: #selector(frame(_:)),
                                                name: notification, object: primary)
    }

    @objc private func frame(_ notification: Notification) {
        dispatchPrecondition(condition: .onQueue(.main))
        guard failure == nil, let time = notification.userInfo?["clock"] as? Double,
              time < limit, let command = notification.userInfo?["buffer"] as? MTLCommandBuffer,
              let source = notification.userInfo?["texture"] as? MTLTexture else { return }
        do {
            // A portrait view can have a 607px backing width. Crop one edge
            // pixel for the 4:2:0 encoder rather than introducing black bars.
            let width = source.width & ~1, height = source.height & ~1
            if sink == nil {
                sink = try FilmWriter(device: source.device, url: URL(fileURLWithPath: "clip.mp4"),
                                      width: width, height: height, rate: 20)
            }
            guard let sink, sink.width == width, sink.height == height,
                  source.pixelFormat == .bgra8Unorm else { throw MovieFailure.settings }
            let output = try sink.surface()
            guard let blit = command.makeBlitCommandEncoder() else { throw MovieFailure.command }
            blit.copy(from: source, sourceSlice: 0, sourceLevel: 0, sourceOrigin: MTLOrigin(),
                      sourceSize: MTLSize(width: width, height: height, depth: 1),
                      to: output.texture, destinationSlice: 0, destinationLevel: 0, destinationOrigin: MTLOrigin())
            blit.endEncoding()
            let pts = CMTime(seconds: time, preferredTimescale: 60_000)
            submitted += 1
            pending.enter()
            command.addCompletedHandler { [self] completed in
                let okay = completed.status == .completed
                DispatchQueue.main.async { [self] in
                    defer { pending.leave() }
                    guard failure == nil else { return }
                    do {
                        guard okay else { throw MovieFailure.command }
                        guard !lastPTS.isValid || pts > lastPTS else { throw MovieFailure.timeline }
                        lastPTS = pts
                        if try sink.appendNow(output, at: pts) { encoded += 1 }
                    } catch { failure = error }
                }
            }
        } catch { failure = error }
    }

    @MainActor func finish() async throws {
        NotificationCenter.default.removeObserver(self)
        await withCheckedContinuation { ready in pending.notify(queue: .main) { ready.resume() } }
        if let error = failure { throw error }
        guard let sink, encoded > 0 else { throw MovieFailure.encode }
        sink.finishFrames()
        try await sink.finish(at: CMTime(seconds: limit, preferredTimescale: 60_000))
        print("clip", sink.width, sink.height, "seconds", limit, "encoded", encoded, "rejected", submitted-encoded)
    }
}
