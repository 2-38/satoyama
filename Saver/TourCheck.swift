import Foundation
import Metal
import CoreImage

// Command line only. This build has no ScreenSaverView or application delegate.
class SaverSurface: NSObject {
    let bounds: CGRect
    init(width: Int, height: Int) {
        bounds=CGRect(x:0,y:0,width:width,height:height)
        super.init()
    }
}

@main struct TourCheck {
    static func main() {
        Thread.current.qualityOfService = .utility
        Study.run { try measure() }
    }

    static func measure() throws {
        let args=CommandLine.arguments.dropFirst()
        let flags=Set(["--north","--portrait","--reduce","--night","--brief","--stills","--natural","--settled","--year","--views"])
        Study.require(args.allSatisfy { flags.contains($0) }, "unknown option")
        let storeStills=args.contains("--stills")
        if storeStills {
            Study.require(!FileManager.default.fileExists(atPath:"stills"), "start in a folder without stills")
            try FileManager.default.createDirectory(atPath:"stills",withIntermediateDirectories:false)
        }
        let portrait=args.contains("--portrait"), north=args.contains("--north")
        let reduced=portrait || args.contains("--reduce")
        let w=portrait ? 607:1920, h=1080
        let views=args.contains("--views")
        let frames=views ? 35:args.contains("--brief") ? 40:216*20
        let tick=args.contains("--night") ? 1_180:488
        let assets=Study.value(satoyamaBundle.resourceURL).appendingPathComponent("Assets")
        for name in ["Scene.msl","Underground.msl","policy.json","HiroshimaSpecies.json","HakodateSpecies.json"] {
            Study.require(FileManager.default.isReadableFile(atPath:assets.appendingPathComponent(name).path),
                          "missing asset \(name)")
        }
        let device=Study.value(MTLCreateSystemDefaultDevice(),"Metal required")
        let pixels=try PixelProbe(device)
        let scene=SatoyamaSaver(width:portrait ? 540:960,height:portrait ? 960:540)
        let renderer=try Renderer(device)
        renderer.showScale=false
        let region=Region.japan(north)
        var setting=Setting()
        setting.coastline=true
        setting.terrain=north ? 2:1
        setting.latitude=region.lat
        setting.climate=region.climate
        let calendar=args.contains("--natural") || args.contains("--settled") || args.contains("--year")
        if calendar {
            let date=Date(timeIntervalSince1970:1_797_224_400+(args.contains("--night") ? 7*3600:0))
            setting.origin=CivilOrigin(date,TimeZone(secondsFromGMT:32400)!)
        }
        var world=World(seed:81,setting:setting)
        if args.contains("--year") || args.contains("--settled") {
            world.season?.span=Season.pulse
            for _ in 0..<((args.contains("--year") ? 382:70)*80) {world.step()}
            world.season?.span=1
        }
        for _ in 0..<tick {world.step()}
        let data=Study.value(Scenery(world,region).encoded(),"missing fixture")
        let record=try PropertyListDecoder().decode(Scenery.self,from:data)
        let preview=Study.value(record.scene(),"scenery restore")
        Study.require(preview.clockLabel==world.clockLabel && preview.day==world.day)
        Study.require(preview.hasBridge==world.hasBridge && preview.isWilderness==world.isWilderness)
        Study.require(preview.season?.camp==world.season?.camp && preview.population==world.population)
        Study.require(preview.lots.map{$0.key}==world.lots.map{$0.key})
        if calendar {Study.require(record.setting?.origin?.midnight==0)}
        if args.contains("--natural") {Study.require(world.isWilderness && world.people.isEmpty)}
        print("calendar",world.clockLabel,world.day,world.settlement,world.population,world.lots.map{$0.key})
        Study.require(scene.load(data,reduced:reduced,renderer:renderer),"invalid scenery")
        print("fixture",north ? "north":"south",tick,world.people.count,world.ecology.animals.count,
              "reduced",reduced,"bytes",data.count)
        let desc=MTLTextureDescriptor.texture2DDescriptor(pixelFormat:.bgra8Unorm,
                                                           width:w,height:h,mipmapped:false)
        desc.storageMode = .private
        desc.usage = [.renderTarget,.shaderRead]
        let out=Study.value(device.makeTexture(descriptor:desc))
        let images=storeStills ? CIContext(mtlDevice:device):nil
        // Include the boundary at the end to measure the last hold exactly.
        for i in 0...frames {
            // Yield between submissions. Logical sample times are fixed, so the
            // test can run at low priority without measuring desktop cadence.
            if i>0 {Thread.sleep(forTimeInterval:0.020)}
            autoreleasepool {
                let time=views ? Double(i)*6:Double(i)/20
                let cmd=Study.value(scene.encode(renderer,out,seconds:time))
                if !views {pixels.encode(out,on:cmd,at:time)}
                cmd.commit()
                cmd.waitUntilCompleted()
                Study.require(cmd.status == .completed, "GPU command failed")
                if let images, views ? i%2==1:(i%240==120 || (frames==40 && i==20)) {
                    let space=Study.value(CGColorSpace(name:CGColorSpace.sRGB))
                    let image=Study.value(CIImage(mtlTexture:out, options:[.colorSpace:space])).oriented(.downMirrored)
                    let url=URL(fileURLWithPath:"stills/shot-\(views ? i/2:i/240).png")
                    Study.run {try images.writePNGRepresentation(of:image,to:url,format:.RGBA8,colorSpace:space)}
                }
                if i%240==0 {print("sample seconds",time);fflush(stdout)}
            }
        }
        if !views {pixels.report(samples:frames+1)}
    }
}
