// Resolve the actual bundle via Launch Services. No window, Dock item, or
// registration override. Run in a new directory so no file is overwritten.
import AppKit

@main struct IconStudy {
    static func main() {
        Study.require(CommandLine.arguments.count == 2, "expected path to Satoyama.app")
        let path = URL(fileURLWithPath: CommandLine.arguments[1]).standardizedFileURL
        let bundle = Study.value(Bundle(url: path), "unreadable bundle")
        Study.require(bundle.bundleIdentifier == "run.kan.satoyama" ||
                      bundle.bundleIdentifier == "run.kan.satoyama.play", "unexpected application ID")
        for key in ["CFBundleIconFile", "CFBundleIconName"] {
            Study.require(bundle.infoDictionary?[key] as? String == "Satoyama", "missing " + key)
        }
        let file = Study.value(bundle.url(forResource: "Satoyama", withExtension: "icns"))
        let source = Study.value(CGImageSourceCreateWithURL(file as CFURL, nil), "missing ICNS")
        Study.require(CGImageSourceGetCount(source) > 0, "empty ICNS")
        Study.require(bundle.url(forResource:"Assets", withExtension:"car") != nil, "missing asset catalog")
        let icon = NSWorkspace.shared.icon(forFile: path.path)
        for side in [16, 32, 64, 128, 256, 512] {
            let rep = Study.value(NSBitmapImageRep(bitmapDataPlanes: nil,
                pixelsWide: side, pixelsHigh: side, bitsPerSample: 8, samplesPerPixel: 4,
                hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0))
            NSGraphicsContext.saveGraphicsState()
            NSGraphicsContext.current = Study.value(NSGraphicsContext(bitmapImageRep: rep))
            icon.draw(in: NSRect(x: 0, y: 0, width: side, height: side))
            NSGraphicsContext.restoreGraphicsState()
            let pixels = Study.value(rep.bitmapData)
            var opaque = 0, lo = 255, hi = 0
            for y in 0..<side {
                for x in 0..<side {
                    let p = pixels.advanced(by: rep.bytesPerRow * y + 4*x)
                    if p[3] > 192 {
                        opaque += 1
                        let value = (54 * Int(p[0]) + 183 * Int(p[1]) + 19 * Int(p[2])) >> 8
                        hi = max(hi,value)
                        lo = min(lo,value)
                    }
                }
            }
            Study.require(opaque > side*side/3 && opaque < side*side && hi-lo > 40, "unresolved image")
            let image = Study.value(rep.representation(using:.png, properties:[:]))
            let out = URL(fileURLWithPath:"workspace-\(side).png")
            Study.run { try image.write(to:out,options:.withoutOverwriting) }
            print(side,"opaque",opaque,"luma",lo,hi)
        }
    }
}
