import AVFoundation
import CoreVideo
import Metal

/// One render target from AVFoundation's IOSurface pool. Call take() only
/// after the Metal command completes. The Core Video texture wrapper must
/// stay alive while the GPU is accessing the underlying image.
final class MovieSurface {
    let texture: MTLTexture
    private let backing: CVMetalTexture
    private var image: CVMutablePixelBuffer?

    init(pool: CVMutablePixelBuffer.Pool, cache: CVMetalTextureCache, width: Int, height: Int) throws {
        let pixel = try pool.makeMutablePixelBuffer()
        let options = [kCVMetalTextureUsage as String: MTLTextureUsage.renderTarget.rawValue] as CFDictionary
        var holder: CVMetalTexture?
        let status = pixel.withUnsafeBuffer { raw in
            CVMetalTextureCacheCreateTextureFromImage(nil, cache, raw, options, .bgra8Unorm,
                                                      width, height, 0, &holder)
        }
        guard status == kCVReturnSuccess, let holder,
              let texture = CVMetalTextureGetTexture(holder) else { throw MovieFailure.surface }
        self.texture = texture
        backing = holder
        image = consume pixel
    }

    func take() throws -> CVReadOnlyPixelBuffer {
        guard let pixel = image.take() else { throw MovieFailure.surface }
        return CVReadOnlyPixelBuffer(pixel)
    }
}

enum MovieFailure: Error {
    case settings, surface, command, encode, timeline, interrupted
}

/// Receives BGRA frames directly from Metal. The normal exporter serializes
/// submissions and awaits back pressure. Only the real-time test host uses
/// appendNow; it reports explicitly if the encoder cannot keep up.
final class FilmWriter {
    let width: Int
    let height: Int
    private let encoder: AVAssetWriter
    private let frames: AVAssetWriterInput.PixelBufferReceiver
    private let audio: AVAssetWriterInput.SampleBufferReceiver?
    private let format: CMAudioFormatDescription?
    private let cache: CVMetalTextureCache
    private let pool: CVMutablePixelBuffer.Pool

    init(device: MTLDevice, url: URL, width: Int, height: Int, rate: Int, sound: Bool = false) throws {
        guard width > 0, height > 0, width.isMultiple(of: 2), height.isMultiple(of: 2),
              rate > 0 else { throw MovieFailure.settings }
        self.width = width
        self.height = height
        var store: CVMetalTextureCache?
        guard CVMetalTextureCacheCreate(nil, nil, device, nil, &store) == kCVReturnSuccess,
              let store else { throw MovieFailure.surface }
        cache = store
        let settings: [String: Any] = [
            AVVideoCodecKey: AVVideoCodecType.h264,
            AVVideoWidthKey: width, AVVideoHeightKey: height,
            AVVideoCompressionPropertiesKey: [
                AVVideoAverageBitRateKey: rate == 30 ? 24_000_000 : 12_000_000,
                AVVideoExpectedSourceFrameRateKey: rate,
                AVVideoMaxKeyFrameIntervalKey: rate * 2,
                AVVideoProfileLevelKey: AVVideoProfileLevelH264HighAutoLevel
            ],
            AVVideoColorPropertiesKey: [
                AVVideoColorPrimariesKey: AVVideoColorPrimaries_ITU_R_709_2,
                AVVideoTransferFunctionKey: AVVideoTransferFunction_ITU_R_709_2,
                AVVideoYCbCrMatrixKey: AVVideoYCbCrMatrix_ITU_R_709_2
            ]
        ]
        let writer = try AVAssetWriter(url: url, fileType: .mp4)
        guard writer.canApply(outputSettings: settings, forMediaType: .video) else { throw MovieFailure.settings }
        let input = AVAssetWriterInput(mediaType: .video, outputSettings: settings)
        input.mediaTimeScale = 60_000
        guard writer.canAdd(input) else { throw MovieFailure.settings }
        writer.shouldOptimizeForNetworkUse = true
        writer.movieTimeScale = 60_000
        let attributes = CVPixelBufferCreationAttributes(
            pixelFormatType: CVPixelFormatType(rawValue: kCVPixelFormatType_32BGRA),
            size: CVImageSize(width: width, height: height), compatibility: [.metalTexture])
        let receiver = writer.inputPixelBufferReceiver(for: input, pixelBufferAttributes: attributes)
        if sound {
            let settings: [String: Any] = [
                AVFormatIDKey: kAudioFormatMPEG4AAC, AVSampleRateKey: 48_000,
                AVNumberOfChannelsKey: 1, AVEncoderBitRateKey: 96_000
            ]
            guard writer.canApply(outputSettings: settings, forMediaType: .audio),
                  let pcm = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: 48_000,
                                          channels: 1, interleaved: true) else { throw MovieFailure.settings }
            let track = AVAssetWriterInput(mediaType: .audio, outputSettings: settings,
                                           sourceFormatHint: pcm.formatDescription)
            guard writer.canAdd(track) else { throw MovieFailure.settings }
            format = pcm.formatDescription
            audio = writer.inputReceiver(for: track)
        } else {
            format = nil
            audio = nil
        }
        try writer.start()
        writer.startSession(atSourceTime: .zero)
        guard let pixels = receiver.pixelBufferPool else {
            writer.cancelWriting()
            throw MovieFailure.surface
        }
        encoder = writer
        frames = receiver
        pool = pixels
    }

    func surface() throws -> MovieSurface {
        try MovieSurface(pool: pool, cache: cache, width: width, height: height)
    }

    func append(_ frame: MovieSurface, at pts: CMTime) async throws {
        try await frames.append(frame.take(), with: pts)
    }

    func appendPCM(_ samples: [Float], at start: Int64) async throws {
        guard let audio, let format, !samples.isEmpty else { throw MovieFailure.settings }
        let data = samples.withUnsafeBytes { Data($0) }
        let pcm = CMReadySampleBuffer<CMReadOnlyDataBlockBuffer>(
            audioDataBuffer: CMReadOnlyDataBlockBuffer(data), formatDescription: format,
            sampleCount: samples.count, presentationTimeStamp: CMTime(value: start, timescale: 48_000))
        try await audio.append(CMReadySampleBuffer(pcm))
    }

    func appendNow(_ frame: MovieSurface, at pts: CMTime) throws -> Bool {
        try frames.appendImmediately(frame.take(), with: pts)
    }

    func finishSound() { audio?.finish() }
    func finishFrames() { frames.finish() }
    func finish(at end: CMTime) async throws {
        encoder.endSession(atSourceTime: end)
        await encoder.finishWriting()
        guard encoder.status == .completed else { throw encoder.error ?? MovieFailure.encode }
    }

    func cancel() {
        if encoder.status == .writing { encoder.cancelWriting() }
    }
}
