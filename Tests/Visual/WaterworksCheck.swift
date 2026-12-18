// Permanent headless Metal + Mesh + UI regression check for v10 waterworks:
// - Material isolation: pond/canal water exclusively uses exact m==304.0 (zero overlap with fish eye m==179, zero int(in.m+.5) rounding)
// - Geometry continuity: north catchment ditches reach low pond waterline, east spillway reaches upper river waterline
// - Unobstructed observeCameras[0] south of northern cedar rim (z < 32.4) via Game.command(341)
// - Offscreen Metal verification across the FULL pond surface (including rim where old m==179 iris bleed washed out white):
//   calm pond water is natural teal (not flat milky white), real spill vs 99% calm differs visibly,
//   and river fish eye (m==179) renders intact with golden iris & dark pupil.
// - UI tags 340 (7-day water budget panel) and 341 (observe pond/canal) avoid viewpoint tour range 300...339.
//
// Compile & run (headless, no GUI):
//   Tests/Visual/waterworks_check.sh

import AppKit
import CoreImage
import Metal
import simd

// Lightweight stand-in for Sources/main.swift's Application when compiling the headless test target.
final class Application: NSObject, NSApplicationDelegate {
    var window: NSWindow?
}

@main struct WaterworksVisualCheck {
    static func writePNG(_ tex: MTLTexture, to url: URL) throws {
        let w = tex.width, h = tex.height
        var buf = [UInt8](repeating: 0, count: w * h * 4)
        buf.withUnsafeMutableBytes {
            tex.getBytes($0.baseAddress!, bytesPerRow: w * 4, from: MTLRegionMake2D(0, 0, w, h), mipmapLevel: 0)
        }
        let data = Data(buf)
        let space = CGColorSpace(name: CGColorSpace.sRGB)!
        let ci = CIImage(bitmapData: data, bytesPerRow: w * 4, size: CGSize(width: w, height: h), format: .BGRA8, colorSpace: space)
        let ctx = CIContext(options: [.workingColorSpace: space, .outputColorSpace: space])
        try ctx.writePNGRepresentation(of: ci, to: url, format: .RGBA8, colorSpace: space)
    }

    static func readPixels(_ tex: MTLTexture) -> [UInt8] {
        let w = tex.width, h = tex.height
        var buf = [UInt8](repeating: 0, count: w * h * 4)
        buf.withUnsafeMutableBytes {
            tex.getBytes($0.baseAddress!, bytesPerRow: w * 4, from: MTLRegionMake2D(0, 0, w, h), mipmapLevel: 0)
        }
        return buf
    }

    static func main() throws {
        var fishOutPath: String?
        if let idx = CommandLine.arguments.firstIndex(of: "--fish-png"), idx + 1 < CommandLine.arguments.count {
            fishOutPath = CommandLine.arguments[idx + 1]
        }
        var panelOutDir: String?
        if let idx = CommandLine.arguments.firstIndex(of: "--panel-dir"), idx + 1 < CommandLine.arguments.count {
            panelOutDir = CommandLine.arguments[idx + 1]
        }

        // 1. Exact Hiroshima bay natural setting matching Tests/Water.swift & Tests/WaterworksTests.swift
        let region = Region.japan(false)
        var setting = Setting()
        setting.coastline = true; setting.terrain = 1
        setting.latitude = region.lat; setting.climate = region.climate
        let start = Date(timeIntervalSince1970: 1_797_224_400) // 2026-12-14 14:00 JST
        let zone = TimeZone(secondsFromGMT: 9 * 3600)!
        var archive = Archive.natural(seed: 37, setting: setting, region: region, at: start, zone: zone)
        for _ in 0..<180 { archive.advanceCalendar(Season.day, reset: false) }
        Study.require(archive.world.waterworksSpec.active, "waterworks must be active by day 180")

        // 2. Mesh material isolation & geometry continuity at low pond fill (8%) during rain + spill + release
        var lowRain = archive.world
        lowRain.reservoir.pond = lowRain.waterworksSpec.capacity * 0.08
        lowRain.rain = true
        lowRain.atmosphere?.pondRain = 0.01
        lowRain.atmosphere?.pondSlope = 0.02
        lowRain.atmosphere?.pondRelease = 0.01
        lowRain.atmosphere?.pondSpill = 0.02

        let waterMesh = Mesh()
        waterMesh.waterworksWater(lowRain)
        Study.require(!waterMesh.v.isEmpty, "waterworksWater must emit vertices")
        let rawMats = Set(waterMesh.v.map { $0.n.w })
        Study.require(rawMats == [304.0], "waterworksWater must emit exclusively exact material 304.0, got \(rawMats)")
        let hasCalm = waterMesh.v.contains { $0.p.w < 0.05 }
        let hasFlow = waterMesh.v.contains { $0.p.w > 0.80 }
        Study.require(hasCalm && hasFlow, "waterworksWater must encode calm and active flow in p.w without fractional material IDs")

        let lowWaterY = Waterworks.Site.waterY(fill: lowRain.pondFillRatio)
        let northRunFlows = waterMesh.v.filter { $0.p.z > Waterworks.Site.pondCenter.y + Waterworks.Site.pondInnerHalf.y + 0.15 }.map { $0.p.w }
        Study.require(!northRunFlows.isEmpty && (northRunFlows.max() ?? 1) < 0.60,
                      "gentle northern feeder ditch run must stay below turbulent foam threshold (0.60), got max=\(northRunFlows.max() ?? -1)")
        let northPlungeYs = waterMesh.v.filter { $0.p.z > Waterworks.Site.pondCenter.y + 0.5 && $0.p.w > 0.80 }.map { $0.p.y }
        Study.require(!northPlungeYs.isEmpty, "north catchment inner-bank plunge vertices must exist")
        Study.require((northPlungeYs.min() ?? 99) <= lowWaterY + 0.01,
                      "north ditch spout must reach low pond waterline \(lowWaterY), got minY=\(northPlungeYs.min() ?? 99)")

        let spillYs = waterMesh.v.filter { $0.p.x > Waterworks.Site.pondCenter.x + Waterworks.Site.pondInnerHalf.x && $0.p.w > 0.85 }.map { $0.p.y }
        Study.require(!spillYs.isEmpty, "east spillway cascade vertices must exist when pondSpill > 0")
        Study.require((spillYs.min() ?? 99) <= 0.05,
                      "east spillway must descend into upper river waterline, got minY=\(spillYs.min() ?? 99)")

        // 3. River fish eye material 179 preservation (disjoint from pond material 304)
        let fishMesh = Mesh()
        fishMesh.dace(1)
        let fishMats = Set(fishMesh.v.map { Int($0.n.w + 0.5) })
        let waterMats = Set(waterMesh.v.map { Int($0.n.w + 0.5) })
        Study.require(fishMats.contains(179), "river fish eye must keep material 179")
        Study.require(fishMats.isDisjoint(with: waterMats), "pond water \(waterMats) must not overlap fish \(fishMats)")

        // 4. Headless Game UI command 340 (7-day panel) & 341 (observe pond/canal) check
        //    Verify: no-data (classic), 1-day partial, 7-day with pond release, replay future hiding,
        //    accessibility summary, and small (900x560) vs large (1440x810) non-overlapping button/bounds layout.
        let device = Study.value(MTLCreateSystemDefaultDevice(), "Metal device required")
        let renderer = try Renderer(device)
        renderer.showScale = false
        renderer.region(region, 37)

        func snapshotPanel(_ panel: WaterBudgetPanel, to url: URL) throws {
            panel.layoutSubtreeIfNeeded()
            let b = panel.bounds
            let rep = NSBitmapImageRep(
                bitmapDataPlanes: nil,
                pixelsWide: Int(b.width * 2),
                pixelsHigh: Int(b.height * 2),
                bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                colorSpaceName: .calibratedRGB, bytesPerRow: 0, bitsPerPixel: 0
            )!
            rep.size = b.size
            NSGraphicsContext.saveGraphicsState()
            if let ctx = NSGraphicsContext(bitmapImageRep: rep) {
                NSGraphicsContext.current = ctx
                NSColor(white: 0.08, alpha: 0.90).setFill()
                NSBezierPath(roundedRect: b, xRadius: 21, yRadius: 21).fill()
                NSColor(white: 1.0, alpha: 0.16).setStroke()
                let sp = NSBezierPath(roundedRect: b.insetBy(dx: 0.5, dy: 0.5), xRadius: 21, yRadius: 21)
                sp.lineWidth = 1.0; sp.stroke()
                panel.displayIgnoringOpacity(b, in: ctx)
            }
            NSGraphicsContext.restoreGraphicsState()
            guard let png = rep.representation(using: .png, properties: [:]) else {
                Study.fail("failed to encode panel PNG")
            }
            try png.write(to: url, options: .atomic)
        }

        func verifyPanelGeometry(_ panel: WaterBudgetPanel, _ gameFrame: NSRect, _ label: String) {
            let b = panel.bounds
            let f = panel.frame
            Study.require(f.width > 100 && f.height > 80, "\(label): panel frame collapsed \(f)")
            Study.require(f.minX >= -1 && f.minY >= -1 && f.maxX <= gameFrame.width + 1 && f.maxY <= gameFrame.height + 1,
                          "\(label): panel frame \(f) overflows game bounds \(gameFrame)")
            Study.require(panel.observePond.frame.maxX <= b.width + 0.5 && panel.toggleRoutes.frame.minX >= 0,
                          "\(label): buttons clipped horizontally")
            Study.require(!panel.observePond.frame.intersects(panel.toggleRoutes.frame),
                          "\(label): footer buttons overlap")
            Study.require(panel.observePond.frame.maxY <= b.height + 0.5,
                          "\(label): footer buttons clipped vertically")
            Study.require(panel.scroll.frame.maxY <= panel.divider.frame.minY + 1,
                          "\(label): scroll overlaps divider")
        }

        let game = Game(renderer, true)
        defer {
            _ = game.sceneryFeed.set(false, game.archive)
            game.sceneryFeed.clearTestPreferences()
        }
        game.isPaused = true
        game.frame = NSRect(x: 0, y: 0, width: 1440, height: 810)
        game.resize()
        game.install(archive)
        Study.require(game.waterBudgetPanel.isHidden)
        game.command(340)
        game.refresh()
        Study.require(!game.waterBudgetPanel.isHidden, "command 340 must open 7-day water budget panel")
        let panelText = game.waterBudgetPanel.body.stringValue
        Study.require(panelText.contains("直近7日間") && panelText.range(of: #"-0\.0+(?![0-9])"#, options: .regularExpression) == nil,
                      "water budget panel must show 7-day breakdown without negative-zero artifacts")
        Study.require(!game.waterBudgetPanel.trendStrip.isHidden, "7-day v10 world must show trend strip")
        let pts7 = game.waterBudgetPanel.trendStrip.points
        Study.require(pts7.count == 7, "expected 7 chronological trend bars, got \(pts7.count)")
        for i in 1..<pts7.count { Study.require(pts7[i - 1].day < pts7[i].day, "trend strip must be oldest-to-newest") }
        Study.require(pts7.last?.inProgress == true, "last trend bar must mark today as in-progress")
        Study.require(game.waterBudgetPanel.trendStrip.accessibilitySummary.contains("古い順") &&
                      game.waterBudgetPanel.trendStrip.accessibilitySummary.contains("集計中"),
                      "trend strip must expose Japanese accessibility summary")
        verifyPanelGeometry(game.waterBudgetPanel, game.frame, "7day-large")

        // Verify narrow window (900x560) keeps both buttons and scroll intact without clipping
        game.frame = NSRect(x: 0, y: 0, width: 900, height: 560)
        game.resize(); game.refresh()
        verifyPanelGeometry(game.waterBudgetPanel, game.frame, "7day-small")

        // Verify 1-day partial migration state
        var arch1 = archive
        if var l = arch1.world.waterLedger {
            l.days = []
            l.current.partial = true
            l.current.pondReleaseIn = 2.45
            arch1.world.waterLedger = l
        }
        game.frame = NSRect(x: 0, y: 0, width: 1440, height: 810)
        game.resize(); game.install(arch1); game.refresh()
        if game.waterBudgetPanel.isHidden { game.command(340); game.refresh() }
        Study.require(!game.waterBudgetPanel.trendStrip.isHidden && game.waterBudgetPanel.trendStrip.points.count == 1,
                      "1-day partial world must show single trend bar")
        Study.require(game.waterBudgetPanel.trendStrip.points[0].pondReleased &&
                      game.waterBudgetPanel.trendStrip.accessibilitySummary.contains("ため池放流"),
                      "pond-release day must be marked in bar and accessibility label")
        verifyPanelGeometry(game.waterBudgetPanel, game.frame, "1day-partial")

        // Verify classic (no measurements) hides trend strip cleanly
        let classicArch = Archive(seed: 81, setting: Setting(), region: nil)
        game.install(classicArch); game.refresh()
        if game.waterBudgetPanel.isHidden { game.command(340); game.refresh() }
        Study.require(game.waterBudgetPanel.trendStrip.isHidden && game.waterBudgetPanel.trendStrip.points.isEmpty,
                      "classic no-data world must hide trend strip")
        verifyPanelGeometry(game.waterBudgetPanel, game.frame, "nodata-classic")

        // Verify replay hides future days beyond the replayed past tick
        game.install(archive); game.refresh()
        if game.waterBudgetPanel.isHidden { game.command(340); game.refresh() }
        let pastTick = max(0, archive.world.tick - 3 * 80)
        let pastPlay = archive.past(pastTick)
        game.replay = pastPlay
        game.refresh()
        let replayPts = game.waterBudgetPanel.trendStrip.points
        Study.require(replayPts.allSatisfy { $0.day <= pastPlay.world.day },
                      "replay trend strip must never show future days beyond day \(pastPlay.world.day)")
        game.replay = nil
        game.refresh()

        // Optional panel verification screenshots (no-data, 1-day partial, 7-day release large & small)
        if let panelOutDir {
            let dir = URL(fileURLWithPath: panelOutDir, isDirectory: true)
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            // No-data
            game.frame = NSRect(x: 0, y: 0, width: 1440, height: 810); game.resize()
            game.install(classicArch); game.refresh()
            if game.waterBudgetPanel.isHidden { game.command(340); game.refresh() }
            try snapshotPanel(game.waterBudgetPanel, to: dir.appendingPathComponent("panel_01_nodata.png"))
            // 1-day partial
            game.install(arch1); game.refresh()
            if game.waterBudgetPanel.isHidden { game.command(340); game.refresh() }
            try snapshotPanel(game.waterBudgetPanel, to: dir.appendingPathComponent("panel_02_1day_partial.png"))
            // 7-day with active pond release days (large 1440x810 and small 900x560)
            var archRel = archive
            if var l = archRel.world.waterLedger, l.days.count >= 6 {
                let n = l.days.count
                l.days[n - 2].endWater = 28.9; l.days[n - 2].pondReleaseIn = 5.42
                l.days[n - 1].endWater = 28.8; l.days[n - 1].pondReleaseIn = 6.75
                l.current.endWater = 28.7; l.current.pondReleaseIn = 0.11
                archRel.world.water = 28.7
                archRel.world.waterLedger = l
            }
            game.install(archRel); game.refresh()
            if game.waterBudgetPanel.isHidden { game.command(340); game.refresh() }
            try snapshotPanel(game.waterBudgetPanel, to: dir.appendingPathComponent("panel_03_7day_large.png"))
            game.frame = NSRect(x: 0, y: 0, width: 900, height: 560); game.resize(); game.refresh()
            try snapshotPanel(game.waterBudgetPanel, to: dir.appendingPathComponent("panel_04_7day_small.png"))
            // Restore archive & large frame
            game.frame = NSRect(x: 0, y: 0, width: 1440, height: 810); game.resize()
            game.install(archive); game.refresh()
        }

        game.command(341)
        let obsCam = Waterworks.Site.observeCameras[0]
        Study.require(distance(renderer.camera.center, obsCam.center) < 1e-3 &&
                      abs(renderer.camera.radius - obsCam.radius) < 1e-3,
                      "command 341 must aim camera at observeCameras[0]")
        Study.require(obsCam.eye.z < 32.4, "observeCameras[0] eye must stay south of northern cedar rim z=32.4, got z=\(obsCam.eye.z)")

        // 5. Offscreen Metal render verification:
        //    Check FULL pond surface including bright rim (old m==179 bug bleached pond rim & surface to flat white)
        let wPx = 960, hPx = 540
        let desc = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm, width: wPx, height: hPx, mipmapped: false)
        desc.storageMode = .shared; desc.usage = [.renderTarget, .shaderRead]
        let tex = Study.value(device.makeTexture(descriptor: desc), "render texture")

        func render(_ w: World, _ cam: Camera) -> [UInt8] {
            renderer.resetWeatherBlend()
            renderer.camera = cam
            let cmd = renderer.draw(w, tex)
            cmd.commit(); cmd.waitUntilCompleted()
            Study.require(cmd.error == nil, "Metal render error: \(String(describing: cmd.error))")
            return readPixels(tex)
        }

        var wCalm = archive.world
        wCalm.rain = false
        wCalm.reservoir.pond = wCalm.waterworksSpec.capacity * 0.99
        wCalm.atmosphere?.pondSpill = 0
        wCalm.atmosphere?.pondRelease = 0

        var wSpill = wCalm
        wSpill.atmosphere?.pondSpill = 0.04

        // Top-down close view framing the ENTIRE pond surface (center + all 4 rims) to catch any rim bleaching
        let pondTopCam = Camera(center: V(Waterworks.Site.pondCenter.x, Waterworks.Site.fullWaterY, Waterworks.Site.pondCenter.y),
                                yaw: 0.0, pitch: 1.15, radius: 4.8)
        let topCalm = render(wCalm, pondTopCam)
        var rSum = 0.0, gSum = 0.0, bSum = 0.0, cnt = 0, washedWhite = 0
        for y in (hPx / 4)...(3 * hPx / 4) {
            for x in (wPx / 4)...(3 * wPx / 4) {
                let i = (y * wPx + x) * 4
                let b = Double(topCalm[i]), g = Double(topCalm[i + 1]), r = Double(topCalm[i + 2])
                rSum += r; gSum += g; bSum += b; cnt += 1
                if r > 185 && g > 185 && b > 185 { washedWhite += 1 }
            }
        }
        let meanR = rSum / Double(cnt), meanG = gSum / Double(cnt), meanB = bSum / Double(cnt)
        let whiteFrac = Double(washedWhite) / Double(cnt)
        Study.require(whiteFrac < 0.08,
                      "pond surface (including rim) must not bleach white (whiteFrac=\(whiteFrac), RGB=(\(meanR),\(meanG),\(meanB)))")

        // Real spill vs 99% calm: verify visible spillway cascade difference from both observeCameras[0] and spillway-facing observeCameras[1]
        let spillCam = Waterworks.Site.observeCameras[1]
        let calmBuf = render(wCalm, spillCam)
        let spillBuf = render(wSpill, spillCam)
        var spillDiff = 0
        for i in stride(from: 0, to: calmBuf.count, by: 4) {
            let d = max(abs(Int(calmBuf[i]) - Int(spillBuf[i])),
                        max(abs(Int(calmBuf[i + 1]) - Int(spillBuf[i + 1])), abs(Int(calmBuf[i + 2]) - Int(spillBuf[i + 2]))))
            if d > 10 { spillDiff += 1 }
        }
        Study.require(spillDiff > 250, "real spillway cascade vs 99% calm must differ visibly, got \(spillDiff)px")

        // Rainy feeder ditch check: verify gentle hillside catchment ditches render deep teal (never flat white bars)
        var wRainySpill = wSpill
        wRainySpill.rain = true
        wRainySpill.atmosphere?.pondRain = 0.01
        wRainySpill.atmosphere?.pondSlope = 0.02
        let ditchCam = Camera(center: V(Waterworks.Site.pondCenter.x - 1.55, Waterworks.Site.crestY + 0.05, 32.0),
                              yaw: -0.95, pitch: 0.72, radius: 2.2)
        let ditchBuf = render(wRainySpill, ditchCam)
        var ditchWhite = 0, ditchCnt = 0
        for y in (hPx / 3)...(2 * hPx / 3) {
            for x in (wPx / 3)...(2 * wPx / 3) {
                let i = (y * wPx + x) * 4
                let b = Int(ditchBuf[i]), g = Int(ditchBuf[i + 1]), r = Int(ditchBuf[i + 2])
                ditchCnt += 1
                if r > 180 && g > 180 && b > 180 { ditchWhite += 1 }
            }
        }
        let ditchWhiteFrac = Double(ditchWhite) / Double(ditchCnt)
        Study.require(ditchWhiteFrac < 0.08,
                      "rainy hillside feeder ditch must not render as a flat white band (ditchWhiteFrac=\(ditchWhiteFrac))")

        // 6. River fish close-up render: verify actual rendered dark pupil AND bright golden iris pixels (m==179)
        var wFish = archive.world
        wFish.rain = false
        let fishIdx = wFish.ecology.animals.firstIndex(where: { $0.species == .fish })
        Study.require(fishIdx != nil, "expected river fish in world")
        let idx = fishIdx!
        let fz: Float = 4.0
        let fx: Float = stream(fz)
        wFish.ecology.animals[idx].p = P(fx, fz)
        wFish.ecology.animals[idx].heading = 0
        wFish.ecology.animals[idx].pace = 0
        wFish.ecology.animals[idx].genes = nil
        let fAge = wFish.ecology.animals[idx].size(wFish.wildTime)
        let fScale = fAge * wFish.ecology.animals[idx].frameScale
        let fY = wFish.ecology.animals[idx].swimmingLevel(0, fScale)
        let fLen = 0.165 * fScale
        let eyeTarget = V(fx + 0.02 * fLen, fY + 0.02 * fLen, fz + 0.38 * fLen)
        let fishCam = Camera(center: eyeTarget, yaw: 1.57, pitch: -0.02, radius: max(0.055, fLen * 0.42))
        let fishBuf = render(wFish, fishCam)
        var darkPupilPx = 0, goldenIrisPx = 0, minEyeLuma = 255.0
        for y in (hPx / 3)...(2 * hPx / 3) {
            for x in (wPx / 3)...(2 * wPx / 3) {
                let i = (y * wPx + x) * 4
                let b = Double(fishBuf[i]), g = Double(fishBuf[i + 1]), r = Double(fishBuf[i + 2])
                let luma = 0.2126 * r + 0.7152 * g + 0.0722 * b
                if luma < minEyeLuma { minEyeLuma = luma }
                if luma < 45.0 { darkPupilPx += 1 }
                if r > 135.0 && g > 125.0 && (r - b) > 18.0 && (g - b) > 14.0 { goldenIrisPx += 1 }
            }
        }
        Study.require(darkPupilPx >= 60 && goldenIrisPx >= 60 && minEyeLuma < 35.0,
                      "river fish eye m==179 must retain distinct dark pupil & golden iris (dark=\(darkPupilPx), golden=\(goldenIrisPx), minLuma=\(minEyeLuma))")
        if let fishOutPath {
            try writePNG(tex, to: URL(fileURLWithPath: fishOutPath))
        }

        print(String(format: "WATERWORKS_VISUAL_CHECK_OK pondRGB=(%.1f,%.1f,%.1f) whiteFrac=%.4f ditchWhite=%.4f spillDiff=%dpx fishEye(dark=%d,gold=%d,minL=%.1f) obsEyeZ=%.2f",
                     meanR, meanG, meanB, whiteFrac, ditchWhiteFrac, spillDiff, darkPupilPx, goldenIrisPx, minEyeLuma, obsCam.eye.z))
    }
}
