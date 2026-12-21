import ImageIO
import MetalKit

/// The mobile shader samples 21 tiled surfaces via a single array argument.
/// The road, bank and height passes also use ordinary 2D views of these slices.
/// Decode one source at a time, without expanding 4K originals to GPU textures.
enum SurfaceBank {
    static func image(_ file: URL, size: Int) throws -> CGImage {
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceThumbnailMaxPixelSize: size,
            kCGImageSourceShouldCacheImmediately: true
        ]
        guard let source = CGImageSourceCreateWithURL(file as CFURL, nil),
              let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else {
            throw CocoaError(.fileReadCorruptFile)
        }
        return image
    }

    static func load(_ paths: [URL], _ queue: MTLCommandQueue) throws -> (MTLTexture, [MTLTexture]) {
        let side = 768
        let desc = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .rgba8Unorm,
                                                           width: side, height: side, mipmapped: true)
        desc.textureType = .type2DArray
        desc.arrayLength = paths.count
        desc.storageMode = .shared
        desc.usage = .shaderRead
        let stride = side * 4
        guard let bank = queue.device.makeTexture(descriptor: desc),
              let rgb = CGColorSpace(name: CGColorSpace.sRGB),
              let buffer = CGContext(data: nil, width: side, height: side, bitsPerComponent: 8,
                                     bytesPerRow: stride, space: rgb,
                                     bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue),
              let bytes = buffer.data else { throw CocoaError(.coderValueNotFound) }
        buffer.interpolationQuality = .high
        buffer.setBlendMode(.copy)
        let views = try paths.enumerated().map { index, url in
            try autoreleasepool { () throws -> MTLTexture in
                let source = try image(url, size: side)
                buffer.draw(source, in: CGRect(x: 0, y: 0, width: side, height: side))
                bank.replace(region: MTLRegionMake2D(0, 0, side, side), mipmapLevel: 0, slice: index,
                             withBytes: bytes, bytesPerRow: stride, bytesPerImage: stride * side)
                guard let view = bank.makeTextureView(pixelFormat: bank.pixelFormat, textureType: .type2D,
                                                      levels: 0..<bank.mipmapLevelCount,
                                                      slices: index..<(index + 1)) else {
                    throw CocoaError(.featureUnsupported)
                }
                return view
            }
        }
        guard let command = queue.makeCommandBuffer(),
              let blit = command.makeBlitCommandEncoder() else { throw CocoaError(.coderValueNotFound) }
        blit.generateMipmaps(for: bank)
        blit.endEncoding()
        command.commit()
        command.waitUntilCompleted()
        if let error = command.error { throw error }
        return (bank, views)
    }
}
