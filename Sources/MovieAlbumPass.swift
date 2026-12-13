import Metal

/// Only created in the export helper. A pair of Metal textures is enough for
/// the entire album. Blend displayed colours so the change in brightness
/// follows the same gradual curve from black to white and in reverse.
@MainActor
final class MovieAlbumPass {
    private let book: MovieAlbum
    private let scenes: [(F, Float)]
    private let worlds: [World]
    private let images: [MTLTexture]
    private let pipeline: MTLRenderPipelineState
    private var loaded = [-1, -1]

    init(_ book: MovieAlbum, _ job: MovieRequest, _ renderer: Renderer, _ start: Playback,
         _ owner: pid_t) throws {
        self.book = book
        let lib = try renderer.device.makeLibrary(source: Self.shader, options: nil)
        let desc = MTLRenderPipelineDescriptor()
        desc.vertexFunction = lib.makeFunction(name: "card")
        desc.fragmentFunction = lib.makeFunction(name: "dissolve")
        desc.colorAttachments[0].pixelFormat = .bgra8Unorm
        pipeline = try renderer.device.makeRenderPipelineState(descriptor: desc)
        images = (0..<2).map { _ in renderer.texture(1920, 1080, .bgra8Unorm) }
        var cursor = start
        var states = [World]()
        for tick in book.ticks {
            while cursor.world.tick < tick {
                guard getppid() == owner else { throw MovieFailure.interrupted }
                cursor.seek(min(tick, cursor.world.tick + MovieTimeline.day), job.archive.commands)
                // Let the parent distinguish long histories from a stalled encoder.
                print("replayed", cursor.world.tick)
                fflush(stdout)
            }
            guard cursor.world.tick == tick else { throw MovieFailure.timeline }
            states.append(cursor.world)
        }
        worlds = states
        scenes = states.map { Soundscape.mix($0, job.camera.center) }
    }

    func sound(_ frame: Int) -> (F, Float) {
        let (i, v) = book.dissolve(frame)
        let a = scenes[i], b = scenes[i + 1]
        return (a.0 + (b.0 - a.0) * v, a.1 + (b.1 - a.1) * v)
    }

    func mix(_ frame: Int, into output: MTLTexture, _ renderer: Renderer) async throws -> MTLCommandBuffer {
        let (i, v) = book.dissolve(frame)
        for index in i...i+1 where loaded[index % 2] != index {
            let image = images[index % 2]
            renderer.fraction = 1
            let command = autoreleasepool { renderer.draw(worlds[index], image) }
            command.commit()
            await command.completed()
            guard command.status == .completed else { throw MovieFailure.command }
            loaded[index % 2] = index
        }
        return try autoreleasepool {
            let pass = MTLRenderPassDescriptor()
            pass.colorAttachments[0].texture = output
            pass.colorAttachments[0].loadAction = .dontCare
            pass.colorAttachments[0].storeAction = .store
            guard let command = renderer.queue.makeCommandBuffer(),
                  let encoder = command.makeRenderCommandEncoder(descriptor: pass) else { throw MovieFailure.command }
            var value = v
            encoder.setRenderPipelineState(pipeline)
            encoder.setFragmentTexture(images[i % 2], index: 0)
            encoder.setFragmentTexture(images[(i + 1) % 2], index: 1)
            encoder.setFragmentBytes(&value, length: MemoryLayout<Float>.size, index: 0)
            encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
            encoder.endEncoding()
            return command
        }
    }

    private static let shader = """
        #include <metal_stdlib>
        using namespace metal;
        vertex float4 card(uint id [[vertex_id]]) {
            return float4(id == 1 ? 3.f : -1.f, id == 2 ? 3.f : -1.f, 0.f, 1.f);
        }
        fragment float4 dissolve(float4 pixel [[position]],
                                 texture2d<float, access::read> a [[texture(0)]],
                                 texture2d<float, access::read> b [[texture(1)]],
                                 constant float& amount [[buffer(0)]]) {
            uint2 p = uint2(pixel.xy);
            return mix(a.read(p), b.read(p), amount);
        }
        """
}
