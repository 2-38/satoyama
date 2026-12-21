import AVFAudio
import Foundation

/// The village is an ambient layer. Don't claim exclusive playback or run
/// an audio graph in the background. A failed route never blocks the game.
@MainActor
final class VillageAudio {
    private var listener: Soundscape?
    private var clips: BirdClipLibrary?
    private var loading = false
    private var running = false
    private var interrupted = false
    private var retryAfter = 0.0

    func update(world: World, camera: Camera, indoors: Bool, sight: SightCamera?, fraction: Float, now: Double) {
        // The study exercises the same graph offline, without touching a
        // hardware output, a microphone or a user's current audio session.
        #if MOBILE_STUDY && targetEnvironment(simulator)
        return
        #else
        guard !interrupted, now >= retryAfter else { return }
        guard let clips else {
            if !loading {
                loading = true
                ReplayWorker.run("mobile.birds", quality: .utility) { [weak self] in
                    let loaded = BirdClipLibrary.load()
                    DispatchQueue.main.async { [weak self] in
                        self?.clips = loaded
                        self?.loading = false
                    }
                }
            }
            return
        }
        if running, listener?.mobileEngine.isRunning != true { suspend() }
        if !running {
            let route = AVAudioSession.sharedInstance()
            do {
                try route.setCategory(.ambient, mode: .default)
                try route.setActive(true)
                if let listener {
                    try listener.mobileEngine.start()
                } else {
                    let audio = Soundscape()
                    audio.start(with: clips)
                    guard audio.mobileEngine.isRunning else { throw CocoaError(.featureUnsupported) }
                    listener = audio
                }
                running = true
            } catch {
                retryAfter = now + 8
                listener = nil
                try? route.setActive(false, options: .notifyOthersOnDeactivation)
                return
            }
        }
        var travel = sight?.sound(world, camera: camera, fraction: fraction) ?? JourneySound()
        if indoors { travel.outside = 0.37 }
        listener?.update(world, camera: camera, time: world.seconds, travel: travel)
        #endif
    }

    func suspend() {
        guard running else { return }
        listener?.mobileEngine.pause()
        running = false
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }

    func interruption(_ notification: Notification) {
        guard let raw = notification.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt,
              let kind = AVAudioSession.InterruptionType(rawValue: raw) else { return }
        interrupted = kind == .began
        if interrupted { suspend() }
    }

    func reset() {
        suspend()
        listener = nil
        interrupted = false
        retryAfter = 0
    }
}
