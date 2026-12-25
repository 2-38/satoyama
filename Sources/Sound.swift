import AVFoundation
import simd

enum BirdCallSpecies: Int, CaseIterable {
    case sparrow = 0
    case whiteEye = 1
    case whiteWagtail = 2
    case kingfisher = 3
    case swallow = 4

    var clipNames: [String] {
        switch self {
        case .sparrow: return ["sparrow_01", "sparrow_02"]
        case .whiteEye: return ["white_eye_01", "white_eye_02"]
        case .whiteWagtail: return ["white_wagtail_01", "white_wagtail_02"]
        case .kingfisher: return ["kingfisher_01", "kingfisher_02"]
        case .swallow: return ["swallow_01", "swallow_02"]
        }
    }

    var baseGain: Float {
        switch self {
        case .sparrow: return 0.62
        case .whiteEye: return 0.65
        case .whiteWagtail: return 0.62
        case .kingfisher: return 0.60
        case .swallow: return 0.62
        }
    }

    var intervalRange: ClosedRange<Float> {
        switch self {
        case .sparrow: return 4.0...8.5
        case .whiteEye: return 6.0...12.0
        case .whiteWagtail: return 6.8...13.5
        case .kingfisher: return 8.5...16.5
        case .swallow: return 5.2...10.5
        }
    }

    var initialDelayRange: ClosedRange<Float> {
        switch self {
        case .sparrow: return 0.6...1.6
        case .whiteEye: return 1.8...3.6
        case .whiteWagtail: return 2.4...4.6
        case .kingfisher: return 3.0...5.6
        case .swallow: return 1.2...2.6
        }
    }
}

struct BirdEmitter {
    var id: Int = 0
    var species: BirdCallSpecies = .sparrow
    var position: V = .zero
    var active: Bool = true
    var tracked: Bool = false
}

struct BirdClipSlice {
    let offset: Int
    let count: Int
}

struct BirdClipLibrary {
    static let sampleRate: Double = 48_000
    let samples: [Float]
    let speciesRanges: [(start: Int, count: Int)]
    let slices: [BirdClipSlice]
    var isLoaded: Bool { !slices.isEmpty }

    static func load(bundle: Bundle = satoyamaBundle) -> BirdClipLibrary {
        var flat: [Float] = []
        var slices: [BirdClipSlice] = []
        var ranges: [(start: Int, count: Int)] = []
        ranges.reserveCapacity(BirdCallSpecies.allCases.count)

        for species in BirdCallSpecies.allCases {
            let startIdx = slices.count
            for name in species.clipNames {
                guard let url = clipURL(name: name, bundle: bundle),
                      var pcm = decodeMono48k(url: url),
                      pcm.count >= 2 else { continue }
                normalizeClip(&pcm)
                let offset = flat.count
                flat.append(contentsOf: pcm)
                slices.append(BirdClipSlice(offset: offset, count: pcm.count))
            }
            ranges.append((start: startIdx, count: slices.count - startIdx))
        }
        return BirdClipLibrary(samples: flat, speciesRanges: ranges, slices: slices)
    }

    private static func clipURL(name: String, bundle: Bundle) -> URL? {
        if let u = bundle.url(forResource: name, withExtension: "m4a", subdirectory: "Assets/Audio") {
            return u
        }
        if let u = bundle.resourceURL?.appendingPathComponent("Assets/Audio/\(name).m4a"),
           FileManager.default.fileExists(atPath: u.path) {
            return u
        }
        let local = URL(fileURLWithPath: "Assets/Audio/\(name).m4a")
        return FileManager.default.fileExists(atPath: local.path) ? local : nil
    }

    private static func decodeMono48k(url: URL) -> [Float]? {
        guard let file = try? AVAudioFile(forReading: url) else { return nil }
        let srcFormat = file.processingFormat
        let totalFrames = AVAudioFrameCount(max(0, file.length))
        guard totalFrames > 0 else { return nil }

        guard let dstFormat = AVAudioFormat(commonFormat: .pcmFormatFloat32,
                                            sampleRate: sampleRate,
                                            channels: 1,
                                            interleaved: false) else { return nil }

        if srcFormat.sampleRate == sampleRate &&
            srcFormat.channelCount == 1 &&
            srcFormat.commonFormat == .pcmFormatFloat32 &&
            !srcFormat.isInterleaved {
            guard let buf = AVAudioPCMBuffer(pcmFormat: srcFormat, frameCapacity: totalFrames) else { return nil }
            do { try file.read(into: buf) } catch { return nil }
            let count = Int(buf.frameLength)
            guard count > 0, let data = buf.floatChannelData?[0] else { return nil }
            return Array(UnsafeBufferPointer(start: data, count: count))
        }

        guard let srcBuf = AVAudioPCMBuffer(pcmFormat: srcFormat, frameCapacity: totalFrames) else { return nil }
        do { try file.read(into: srcBuf) } catch { return nil }
        guard srcBuf.frameLength > 0, let converter = AVAudioConverter(from: srcFormat, to: dstFormat) else { return nil }

        let ratio = sampleRate / max(1, srcFormat.sampleRate)
        let outCap = AVAudioFrameCount(ceil(Double(srcBuf.frameLength) * ratio)) + 1024
        guard let outBuf = AVAudioPCMBuffer(pcmFormat: dstFormat, frameCapacity: outCap) else { return nil }

        var supplied = false
        var err: NSError?
        converter.convert(to: outBuf, error: &err) { _, outStatus in
            if supplied {
                outStatus.pointee = .endOfStream
                return nil
            }
            supplied = true
            outStatus.pointee = .haveData
            return srcBuf
        }
        if err != nil { return nil }
        let count = Int(outBuf.frameLength)
        guard count > 0, let data = outBuf.floatChannelData?[0] else { return nil }
        return Array(UnsafeBufferPointer(start: data, count: count))
    }

    private static func normalizeClip(_ pcm: inout [Float]) {
        var peak: Float = 0
        for s in pcm {
            let a = abs(s)
            if a > peak { peak = a }
        }
        guard peak > 1e-6 else { return }
        let threshold = peak * 0.05
        var sumSq: Double = 0
        var activeCount = 0
        for s in pcm where abs(s) >= threshold {
            let d = Double(s)
            sumSq += d * d
            activeCount += 1
        }
        let activeRMS = activeCount > 0 ? Float(sqrt(sumSq / Double(activeCount))) : peak * 0.25
        let targetActiveRMS: Float = 0.145
        let peakCap: Float = 0.88
        let maxGain: Float = 4.5
        let gain = min(targetActiveRMS / max(1e-5, activeRMS), peakCap / peak, maxGain)
        guard abs(gain - 1.0) > 0.001 else { return }
        for i in pcm.indices {
            pcm[i] *= gain
        }
    }
}

private struct BirdVoice {
    var active = false
    var species: BirdCallSpecies = .sparrow
    var sliceOffset: Int = 0
    var sliceCount: Int = 0
    var emitterID: Int = 0
    var lastPosition: V = .zero
    var sampleIndex: Double = 0
    var pitchRate: Double = 1
    var randomGain: Float = 1
    var smoothGainL: Float = 0
    var smoothGainR: Float = 0
    var smoothAlpha: Float = 0.7
    var lpState: Float = 0
}

private struct BirdSceneState {
    static let maxEmitters = 24
    var listenerPos: V = .zero
    var listenerRight: V = east
    var hour: Float = 12
    var rain: Bool = false
    var paused: Bool = false
    var steadyDaylight: Bool = false
    var underground: Bool = false
    var birdGain: Float = 1
    var trackedSpecies: Int = -1
    var trackedVersion: UInt32 = 0
    var sceneVersion: UInt32 = 0
    var emitterCount: Int = 0
    var emitters: [BirdEmitter] = Array(repeating: BirdEmitter(), count: maxEmitters)
}

final class Soundscape {
    private let engine = AVAudioEngine()
    private var source: AVAudioSourceNode?
    private let lock = NSLock()
    private var levels = SIMD4<Float>(0.2, 0, 1, 0)
    private var coast: Float = 0
    private var scene = BirdSceneState()
    private var forestCue = SummerForestCue()
    private var ride = JourneySound()
    private var updateScratch = Array(repeating: BirdEmitter(), count: BirdSceneState.maxEmitters)
    private var lastFade: Float = 1
    private var lastTrackedKey: Int = -1
    private var lastSceneKey: UInt64 = 0
    private var hasSceneKey: Bool = false

    var muted = false {
        didSet {
            lock.lock()
            if muted {
                levels = .zero
                coast = 0
                scene.birdGain = 0
                forestCue = SummerForestCue()
                ride = JourneySound()
            } else {
                scene.birdGain = lastFade
            }
            lock.unlock()
        }
    }

    static func mix(_ world: World, _ p: V) -> (F, Float) {
        let near = 1 / (1 + abs(p.x - stream(p.z)) * 0.19)
        let day: Float = world.hour > 5 && world.hour < 19 ? 1 : 0
        var boom: Float = 0
        var coast: Float = world.setting.coastline ? 1 : 0
        for event in world.effects {
            let age = world.tick - event.tick
            switch event.kind {
            case 4, DisasterKind.meteor.rawValue, DisasterKind.heavyMeteor.rawValue, DisasterKind.giantMeteor.rawValue:
                let impact = age - DisasterKind.meteorImpactTick
                if impact >= 0 {
                    let strong = event.kind == DisasterKind.giantMeteor.rawValue
                    let large = strong || event.kind == DisasterKind.heavyMeteor.rawValue
                    let peak: Float = strong ? 1.23 : large ? 1.12 : 1
                    boom = max(boom, peak * exp(-Float(impact) * (large ? 0.10 : 0.16)))
                }
            case DisasterKind.explosion.rawValue:
                if age >= 0 { boom = max(boom, exp(-Float(age) * 0.20)) }
            case DisasterKind.tsunami.rawValue:
                if (0..<DisasterKind.tsunami.activeTicks).contains(age) {
                    let front = DisasterKind.waveFront(at: event.p, age: Float(age))
                    let nearWave = 1 / (1 + abs(front - p.z) * 0.15 + abs(event.p.x - p.x) * 0.09)
                    coast = max(coast, 1 + nearWave * (1 - smooth(80, 125, Float(age))))
                }
            default: break
            }
        }
        return (F(near, world.rain ? 1 : 0, day, boom), coast)
    }

    static func cameraRight(_ camera: Camera) -> V {
        // Matches look(eye, center): x = normalize(cross(up, eye - center))
        V(cos(camera.yaw), 0, -sin(camera.yaw))
    }

    static func listenerPosition(_ camera: Camera) -> V {
        // Exact camera eye up close; gently compress diorama overview radius along the view ray
        // so birds across the village keep clear loudness and stereo separation at initial views.
        let delta = camera.eye - camera.center
        let r = length(delta)
        guard r > 0.001 else { return camera.eye }
        let effR: Float = r <= 12 ? r : 12 + 12 * log(1 + (r - 12) / 12)
        return camera.center + (delta / r) * effR
    }

    static func activityFactor(hour: Float, rain: Bool, steadyDaylight: Bool) -> Float {
        if steadyDaylight {
            return rain ? 0.35 : 0.72
        }
        if hour < 5.0 || hour >= 19.2 { return 0 }
        let diurnal: Float
        if hour < 5.8 {
            diurnal = smooth(5.0, 5.8, hour) * 1.35
        } else if hour < 10.5 {
            diurnal = 1.35
        } else if hour < 11.8 {
            diurnal = 1.35 - 0.35 * smooth(10.5, 11.8, hour)
        } else if hour < 16.5 {
            diurnal = 1.0
        } else if hour < 18.2 {
            diurnal = 1.0 - 0.55 * smooth(16.5, 18.2, hour)
        } else {
            diurnal = 0.45 * (1 - smooth(18.2, 19.2, hour))
        }
        return diurnal * (rain ? 0.35 : 1.0)
    }

    static func spatialParams(sourcePos: V, listenerPos: V, listenerRight: V,
                              underground: Bool) -> (gainL: Float, gainR: Float, lpAlpha: Float) {
        let delta = sourcePos - listenerPos
        let dist = length(delta)
        let refDist: Float = 10.0
        var atten = 1.0 / (1.0 + pow(max(0, dist - 1.0) / refDist, 0.78) * 0.75)
        atten *= (1 - smooth(95, 155, dist))

        let panRaw: Float = dist > 0.05 ? max(-1, min(1, dot(delta / dist, listenerRight))) : 0
        let panWidth: Float = smooth(0.05, 0.9, dist) * 0.88
        let pan = panRaw * panWidth
        let angle = (pan * 0.5 + 0.5) * (Float.pi * 0.5)
        let panL = cos(angle)
        let panR = sin(angle)

        var cutoff = 12_500 * exp(-max(0, dist - 4.0) * 0.022) + 5_500
        if underground {
            atten *= 0.14
            cutoff = 1_100
        }
        let omega = tau * min(16_000, max(900, cutoff))
        let alpha = min(1, omega / (omega + Float(BirdClipLibrary.sampleRate)))
        return (atten * panL, atten * panR, alpha)
    }

    static func collectEmitters(_ world: World, time t: Float, listenerPos: V,
                                trackedSparrow: Int?, trackedSlot: Int?,
                                into buffer: inout [BirdEmitter]) -> Int {
        var count = 0
        let maxCount = buffer.count
        let slots = Watch.slots(world)
        let night = world.hour < 5.0 || world.hour >= 19.2

        // Regional resident / seasonal birds actually present in this world & time of day.
        if !world.community.north && slots.contains(0) && count < maxCount {
            buffer[count] = BirdEmitter(
                id: 0,
                species: .kingfisher,
                position: Watch.focus(world, t),
                active: !night,
                tracked: trackedSlot == 0
            )
            count += 1
        }
        if slots.contains(FieldBird.whiteEye.rawValue) && count < maxCount {
            buffer[count] = BirdEmitter(
                id: FieldBird.whiteEye.rawValue,
                species: .whiteEye,
                position: FieldBird.whiteEye.location(world, t).0,
                active: !night,
                tracked: trackedSlot == FieldBird.whiteEye.rawValue
            )
            count += 1
        }
        if slots.contains(FieldBird.whiteWagtail.rawValue) && count < maxCount {
            buffer[count] = BirdEmitter(
                id: FieldBird.whiteWagtail.rawValue,
                species: .whiteWagtail,
                position: FieldBird.whiteWagtail.location(world, t).0,
                active: !night,
                tracked: trackedSlot == FieldBird.whiteWagtail.rawValue
            )
            count += 1
        }
        if slots.contains(FieldBird.swallow.rawValue) && count < maxCount {
            buffer[count] = BirdEmitter(
                id: FieldBird.swallow.rawValue,
                species: .swallow,
                position: FieldBird.swallow.location(world, t).0,
                active: !night,
                tracked: trackedSlot == FieldBird.swallow.rawValue
            )
            count += 1
        }

        // Real individual sparrows from ecology.animals (present in all worlds including mountain village).
        let remaining = maxCount - count
        if remaining > 0 {
            let observedID = trackedSlot == FieldBird.sparrow.rawValue ? FieldBird.observed(world)?.id : nil
            var sparrows: [(Critter, V, Float, Bool)] = []
            sparrows.reserveCapacity(16)
            for a in world.ecology.animals where a.species == .sparrow {
                let awake = !night && (a.state != "休息" || (world.hour >= 5.2 && world.hour <= 18.6))
                guard awake else { continue }
                let center = FieldBird.sparrowCenter(world, a, t, a.size(world.wildTime))
                let isTracked = (trackedSparrow == a.id) || (observedID == a.id)
                let distSq = distance_squared(center, listenerPos)
                sparrows.append((a, center, distSq, isTracked))
            }
            if sparrows.count > remaining {
                sparrows.sort { lhs, rhs in
                    if lhs.3 != rhs.3 { return lhs.3 }
                    return lhs.2 < rhs.2
                }
            }
            for item in sparrows.prefix(remaining) {
                buffer[count] = BirdEmitter(
                    id: 1000 + item.0.id,
                    species: .sparrow,
                    position: item.1,
                    active: true,
                    tracked: item.3
                )
                count += 1
            }
        }
        return count
    }

    func update(_ world: World, _ p: V, _ fade: Float = 1) {
        let cam = Camera(center: p)
        update(world, camera: cam, time: world.seconds, fade: fade,
               paused: false, steadyDaylight: false, underground: false,
               trackedSparrow: nil, trackedSlot: nil)
    }

    func update(_ world: World, camera: Camera, time: Float, fade: Float = 1,
                paused: Bool = false, steadyDaylight: Bool = false, underground: Bool = false,
                trackedSparrow: Int? = nil, trackedSlot: Int? = nil,
                travel: JourneySound = JourneySound()) {
        let parameters = Self.mix(world, camera.center)
        let zoomScale: Float = 1.0 / (1.0 + max(0, camera.radius - 16.0) * 0.0028)
        var adjustedLevels = parameters.0
        adjustedLevels.x *= zoomScale
        let listenerPos = Self.listenerPosition(camera)
        let right = Self.cameraRight(camera)

        let emitterCount = Self.collectEmitters(world, time: time, listenerPos: listenerPos,
                                                trackedSparrow: trackedSparrow, trackedSlot: trackedSlot,
                                                into: &updateScratch)

        let trackedSpecies: Int
        if let slot = trackedSlot {
            switch slot {
            case 0 where !world.community.north: trackedSpecies = BirdCallSpecies.kingfisher.rawValue
            case FieldBird.sparrow.rawValue: trackedSpecies = BirdCallSpecies.sparrow.rawValue
            case FieldBird.whiteEye.rawValue: trackedSpecies = BirdCallSpecies.whiteEye.rawValue
            case FieldBird.swallow.rawValue: trackedSpecies = BirdCallSpecies.swallow.rawValue
            case FieldBird.whiteWagtail.rawValue: trackedSpecies = BirdCallSpecies.whiteWagtail.rawValue
            default: trackedSpecies = -1
            }
        } else if let sid = trackedSparrow, world.ecology.animals.contains(where: { $0.id == sid && $0.species == .sparrow }) {
            trackedSpecies = BirdCallSpecies.sparrow.rawValue
        } else {
            trackedSpecies = -1
        }
        let trackedKey = (trackedSlot ?? -1) * 100_000 + (trackedSparrow ?? -1)
        let sceneKey = (world.setting.seed &* 31) ^ UInt64(max(0, world.setting.terrain) * 4 + (world.setting.coastline ? 1 : 0) + (world.community.north ? 2 : 0))

        let forest = SummerForestCue.make(
            world,
            listenerPos: listenerPos,
            listenerRight: right,
            fade: fade * travel.outside,
            paused: paused,
            underground: underground
        )

        lock.lock()
        lastFade = fade * travel.outside
        ride = travel
        ride.placement *= muted ? 0 : fade
        levels = muted ? .zero : adjustedLevels * lastFade
        coast = muted ? 0 : parameters.1 * lastFade
        forestCue = muted ? SummerForestCue() : forest
        scene.listenerPos = listenerPos
        scene.listenerRight = right
        scene.hour = world.hour
        scene.rain = world.rain
        scene.paused = paused
        scene.steadyDaylight = steadyDaylight
        scene.underground = underground
        scene.birdGain = muted ? 0 : lastFade
        scene.trackedSpecies = trackedSpecies
        if trackedKey != lastTrackedKey {
            lastTrackedKey = trackedKey
            if trackedSpecies >= 0 {
                scene.trackedVersion &+= 1
            }
        }
        if !hasSceneKey || sceneKey != lastSceneKey {
            hasSceneKey = true
            lastSceneKey = sceneKey
            scene.sceneVersion &+= 1
        }
        scene.emitterCount = emitterCount
        for i in 0..<emitterCount {
            scene.emitters[i] = updateScratch[i]
        }
        lock.unlock()
    }

    func start() {
        start(with: BirdClipLibrary.load())
    }

    #if MOBILE
    var mobileEngine: AVAudioEngine { engine }
    #endif

    func start(with library: BirdClipLibrary) {
        let hasRealBirds = library.isLoaded
        let format = AVAudioFormat(standardFormatWithSampleRate: BirdClipLibrary.sampleRate, channels: 2)!

        var synthL = Ambience(rng: RNG(seed: 81))
        var synthR = Ambience(rng: RNG(seed: 9173))
        var forestSynth = SpatialStreamForestSynth(seed: 0x5A70_2026)
        var localForest = SummerForestCue()
        var ocean: Float = 0
        var level = SIMD4<Float>.zero

        var localScene = BirdSceneState()
        var transit = JourneyMixer(), vehicle = JourneySound()
        var voices = Array(repeating: BirdVoice(), count: 3)
        var rng = RNG(seed: 0x5A70_B1AD)
        var nextCall = BirdCallSpecies.allCases.map { rng.r($0.initialDelayRange.lowerBound, $0.initialDelayRange.upperBound) }
        var lastClip = Array(repeating: -1, count: BirdCallSpecies.allCases.count)
        var seenTrackedVersion: UInt32 = 0
        var seenSceneVersion: UInt32 = 0
        var lastPresentMask: UInt8 = 0
        var wasAudible = false
        var smoothMasterBird: Float = 0
        var smoothLegacyCreek: Float = 1.0

        let dt: Float = 1.0 / Float(BirdClipLibrary.sampleRate)
        let gainSlew: Float = 1.0 - exp(-dt / 0.035)
        let alphaSlew: Float = 1.0 - exp(-dt / 0.045)
        let masterSlew: Float = 1.0 - exp(-dt / 0.055)

        let node = AVAudioSourceNode(format: format) { [weak self] _, _, frames, list in
            guard let self else { return noErr }
            if self.lock.try() {
                level = self.levels
                vehicle = self.ride
                ocean = self.coast
                localForest = self.forestCue
                localScene.listenerPos = self.scene.listenerPos
                localScene.listenerRight = self.scene.listenerRight
                localScene.hour = self.scene.hour
                localScene.rain = self.scene.rain
                localScene.paused = self.scene.paused
                localScene.steadyDaylight = self.scene.steadyDaylight
                localScene.underground = self.scene.underground
                localScene.birdGain = self.scene.birdGain
                localScene.trackedSpecies = self.scene.trackedSpecies
                localScene.trackedVersion = self.scene.trackedVersion
                localScene.sceneVersion = self.scene.sceneVersion
                let n = min(self.scene.emitterCount, BirdSceneState.maxEmitters)
                localScene.emitterCount = n
                for i in 0..<n {
                    localScene.emitters[i] = self.scene.emitters[i]
                }
                self.lock.unlock()
            }

            // Gently nudge a newly focused bird species so the player hears it soon after zooming in.
            if localScene.trackedVersion != seenTrackedVersion {
                seenTrackedVersion = localScene.trackedVersion
                let s = localScene.trackedSpecies
                if s >= 0 && s < nextCall.count {
                    nextCall[s] = min(nextCall[s], rng.r(0.45, 1.35))
                }
            }

            // On location/world switch, schedule fresh calls within a few seconds.
            if localScene.sceneVersion != seenSceneVersion {
                seenSceneVersion = localScene.sceneVersion
                for sIdx in 0..<BirdCallSpecies.allCases.count {
                    let delay = BirdCallSpecies(rawValue: sIdx)!.initialDelayRange
                    nextCall[sIdx] = min(nextCall[sIdx], rng.r(delay.lowerBound, delay.upperBound))
                }
            }

            let frameCount = Int(frames)
            let blockSeconds = Float(frameCount) * dt
            let activity = Self.activityFactor(hour: localScene.hour,
                                               rain: localScene.rain,
                                               steadyDaylight: localScene.steadyDaylight)
            let weatherGain: Float = localScene.rain ? 0.78 : 1.0
            let targetMasterBird: Float = (localScene.paused || !hasRealBirds) ? 0 : (localScene.birdGain * weatherGain)

            if hasRealBirds {
                for vIdx in 0..<3 where voices[vIdx].active {
                    let targetID = voices[vIdx].emitterID
                    for eIdx in 0..<localScene.emitterCount {
                        if localScene.emitters[eIdx].id == targetID {
                            voices[vIdx].lastPosition = localScene.emitters[eIdx].position
                            break
                        }
                    }
                }

                let isAudible = !localScene.paused && localScene.birdGain > 0.05 && activity > 0.01 && localScene.emitterCount > 0
                if isAudible {
                    var presentMask: UInt8 = 0
                    for eIdx in 0..<localScene.emitterCount {
                        let e = localScene.emitters[eIdx]
                        guard e.active else { continue }
                        if distance(e.position, localScene.listenerPos) <= 150 {
                            presentMask |= UInt8(1 << e.species.rawValue)
                        }
                    }
                    let newlyAvailable = !wasAudible ? presentMask : (presentMask & ~lastPresentMask)
                    if newlyAvailable != 0 {
                        for sIdx in 0..<BirdCallSpecies.allCases.count where (newlyAvailable & UInt8(1 << sIdx)) != 0 {
                            let delay = BirdCallSpecies(rawValue: sIdx)!.initialDelayRange
                            nextCall[sIdx] = min(nextCall[sIdx], rng.r(delay.lowerBound, delay.upperBound))
                        }
                    }
                    lastPresentMask = presentMask
                    wasAudible = true

                    for sIdx in 0..<BirdCallSpecies.allCases.count {
                        let range = library.speciesRanges[sIdx]
                        guard range.count > 0 else { continue }
                        nextCall[sIdx] -= blockSeconds * activity
                        if nextCall[sIdx] > 0 { continue }

                        let species = BirdCallSpecies(rawValue: sIdx)!
                        let interval = species.intervalRange

                        var activeCount = 0
                        var speciesBusy = false
                        var freeSlot = -1
                        for vIdx in 0..<3 {
                            if voices[vIdx].active {
                                activeCount += 1
                                if voices[vIdx].species.rawValue == sIdx { speciesBusy = true }
                            } else if freeSlot < 0 {
                                freeSlot = vIdx
                            }
                        }
                        if speciesBusy || freeSlot < 0 || activeCount >= 3 {
                            nextCall[sIdx] = rng.r(0.9, 2.2)
                            continue
                        }

                        var totalWeight: Float = 0
                        for eIdx in 0..<localScene.emitterCount {
                            let e = localScene.emitters[eIdx]
                            guard e.active && e.species.rawValue == sIdx else { continue }
                            let d = distance(e.position, localScene.listenerPos)
                            if d > 150 { continue }
                            totalWeight += (e.tracked ? 3.2 : 1.0) / (1.0 + d * 0.08)
                        }

                        guard totalWeight > 0 else {
                            nextCall[sIdx] = rng.r(0.8, 1.8)
                            continue
                        }

                        var pick = rng.r(0, totalWeight)
                        var chosenIndex = -1
                        for eIdx in 0..<localScene.emitterCount {
                            let e = localScene.emitters[eIdx]
                            guard e.active && e.species.rawValue == sIdx else { continue }
                            let d = distance(e.position, localScene.listenerPos)
                            if d > 150 { continue }
                            pick -= (e.tracked ? 3.2 : 1.0) / (1.0 + d * 0.08)
                            chosenIndex = eIdx
                            if pick <= 0 { break }
                        }

                        if chosenIndex >= 0 {
                            let chosen = localScene.emitters[chosenIndex]
                            var localClip = Int(rng.r(0, Float(range.count))) % range.count
                            if range.count > 1 && localClip == lastClip[sIdx] && rng.r() < 0.72 {
                                localClip = (localClip + 1) % range.count
                            }
                            lastClip[sIdx] = localClip
                            let slice = library.slices[range.start + localClip]

                            let sp = Self.spatialParams(sourcePos: chosen.position,
                                                        listenerPos: localScene.listenerPos,
                                                        listenerRight: localScene.listenerRight,
                                                        underground: localScene.underground)
                            let rg = species.baseGain * rng.r(0.86, 1.08)

                            voices[freeSlot].active = true
                            voices[freeSlot].species = species
                            voices[freeSlot].sliceOffset = slice.offset
                            voices[freeSlot].sliceCount = slice.count
                            voices[freeSlot].emitterID = chosen.id
                            voices[freeSlot].lastPosition = chosen.position
                            voices[freeSlot].sampleIndex = 0
                            voices[freeSlot].pitchRate = Double(rng.r(0.965, 1.035))
                            voices[freeSlot].randomGain = rg
                            voices[freeSlot].smoothGainL = sp.gainL * rg
                            voices[freeSlot].smoothGainR = sp.gainR * rg
                            voices[freeSlot].smoothAlpha = sp.lpAlpha
                            voices[freeSlot].lpState = 0

                            var nextInterval = rng.r(interval.lowerBound, interval.upperBound)
                            if chosen.tracked { nextInterval *= 0.72 }
                            nextCall[sIdx] = nextInterval
                        } else {
                            nextCall[sIdx] = rng.r(interval.lowerBound, interval.upperBound)
                        }
                    }
                } else {
                    wasAudible = false
                    lastPresentMask = 0
                }
            }

            var targetL0: Float = 0, targetR0: Float = 0, targetA0: Float = 1
            var targetL1: Float = 0, targetR1: Float = 0, targetA1: Float = 1
            var targetL2: Float = 0, targetR2: Float = 0, targetA2: Float = 1
            if voices[0].active {
                let sp = Self.spatialParams(sourcePos: voices[0].lastPosition,
                                            listenerPos: localScene.listenerPos,
                                            listenerRight: localScene.listenerRight,
                                            underground: localScene.underground)
                targetL0 = sp.gainL * voices[0].randomGain
                targetR0 = sp.gainR * voices[0].randomGain
                targetA0 = sp.lpAlpha
            }
            if voices[1].active {
                let sp = Self.spatialParams(sourcePos: voices[1].lastPosition,
                                            listenerPos: localScene.listenerPos,
                                            listenerRight: localScene.listenerRight,
                                            underground: localScene.underground)
                targetL1 = sp.gainL * voices[1].randomGain
                targetR1 = sp.gainR * voices[1].randomGain
                targetA1 = sp.lpAlpha
            }
            if voices[2].active {
                let sp = Self.spatialParams(sourcePos: voices[2].lastPosition,
                                            listenerPos: localScene.listenerPos,
                                            listenerRight: localScene.listenerRight,
                                            underground: localScene.underground)
                targetL2 = sp.gainL * voices[2].randomGain
                targetR2 = sp.gainR * voices[2].randomGain
                targetA2 = sp.lpAlpha
            }

            let buffers = UnsafeMutableAudioBufferListPointer(list)
            let stereo = buffers.count >= 2
            let outL = buffers[0].mData!.assumingMemoryBound(to: Float.self)
            let outR = stereo ? buffers[1].mData!.assumingMemoryBound(to: Float.self) : outL

            library.samples.withUnsafeBufferPointer { pcmBuf in
                let pcmBase = pcmBuf.baseAddress
                let targetLegacyCreek: Float = localForest.gain > 0.01 ? 0.18 : 1.0
                for j in 0..<frameCount {
                    smoothLegacyCreek += (targetLegacyCreek - smoothLegacyCreek) * gainSlew
                    let rawL = synthL.sample(level, ocean, !hasRealBirds, smoothLegacyCreek)
                    let rawR = synthR.sample(level, ocean, !hasRealBirds, smoothLegacyCreek)
                    let forest = forestSynth.sample(localForest)
                    let travel = transit.sample(vehicle)
                    var mixL = rawL * 0.84 + rawR * 0.16 + forest.x + travel.x
                    var mixR = rawR * 0.84 + rawL * 0.16 + forest.y + travel.y

                    smoothMasterBird += (targetMasterBird - smoothMasterBird) * masterSlew

                    if smoothMasterBird > 0.0002, let pcmBase {
                        var birdL: Float = 0
                        var birdR: Float = 0
                        for vIdx in 0..<3 where voices[vIdx].active {
                            let pos = voices[vIdx].sampleIndex
                            let i0 = Int(pos)
                            let count = voices[vIdx].sliceCount
                            if i0 + 1 >= count {
                                voices[vIdx].active = false
                                continue
                            }
                            let base = voices[vIdx].sliceOffset
                            let s0 = pcmBase[base + i0]
                            let s1 = pcmBase[base + i0 + 1]
                            let sample = s0 + (s1 - s0) * Float(pos - Double(i0))
                            voices[vIdx].sampleIndex = pos + voices[vIdx].pitchRate

                            let tL = vIdx == 0 ? targetL0 : (vIdx == 1 ? targetL1 : targetL2)
                            let tR = vIdx == 0 ? targetR0 : (vIdx == 1 ? targetR1 : targetR2)
                            let tA = vIdx == 0 ? targetA0 : (vIdx == 1 ? targetA1 : targetA2)
                            voices[vIdx].smoothGainL += (tL - voices[vIdx].smoothGainL) * gainSlew
                            voices[vIdx].smoothGainR += (tR - voices[vIdx].smoothGainR) * gainSlew
                            voices[vIdx].smoothAlpha += (tA - voices[vIdx].smoothAlpha) * alphaSlew

                            let filtered = voices[vIdx].lpState + (sample - voices[vIdx].lpState) * voices[vIdx].smoothAlpha
                            voices[vIdx].lpState = filtered

                            birdL += filtered * voices[vIdx].smoothGainL
                            birdR += filtered * voices[vIdx].smoothGainR
                        }
                        mixL += birdL * smoothMasterBird
                        mixR += birdR * smoothMasterBird
                    } else if targetMasterBird == 0 {
                        // Once smoothly faded to silence on pause/mute, clear voices so resuming never restarts mid-syllable.
                        for vIdx in 0..<3 where voices[vIdx].active {
                            voices[vIdx].active = false
                        }
                    }

                    if stereo {
                        outL[j] = abs(mixL) > 0.85 ? tanh(mixL) : mixL
                        outR[j] = abs(mixR) > 0.85 ? tanh(mixR) : mixR
                    } else {
                        let mono = (mixL + mixR) * 0.5
                        outL[j] = abs(mono) > 0.85 ? tanh(mono) : mono
                    }
                }
            }
            return noErr
        }

        source = node
        engine.attach(node)
        do {
            #if os(iOS)
            if #available(iOS 27.0, *) {
                try engine.connectNode(node, to: engine.mainMixerNode, format: format)
            } else {
                engine.connect(node, to: engine.mainMixerNode, format: format)
            }
            #else
            try engine.connectNode(node, to: engine.mainMixerNode, format: format)
            #endif
            try engine.start()
        } catch {
            NSLog("Audio unavailable %@", error.localizedDescription)
        }
    }
}
