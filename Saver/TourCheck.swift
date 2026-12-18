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

    private static func checkResolution() {
        func expect(_ w:Int,_ h:Int,_ x:Int,_ y:Int) {
            Study.require(SceneryResolution.drawable(CGSize(width:w,height:h)) == CGSize(width:x,height:y),
                          "unexpected saver drawable at \(w) × \(h)")
        }
        for (w,h) in [(560,320),(1280,720),(1920,1080),(3456,2234),(3840,2160),(4096,2160),(5120,2880),(5120,1440)] {
            expect(w,h,w,h)
            expect(h,w,h,w)
        }
        expect(7680,4320,5120,2880)
        expect(4320,7680,2880,5120)
        expect(3840,3840,2880,2880)
        Study.require(SceneryResolution.drawable(.zero)==nil)
        Study.require(SceneryResolution.drawable(CGSize(width:CGFloat.infinity,height:2160))==nil)
    }

    static func measure() throws {
        checkResolution()
        var args=Array(CommandLine.arguments.dropFirst())
        var seed:UInt64=81
        if let i=args.firstIndex(of:"--seed") {
            Study.require(i+1<args.count,"missing --seed value")
            seed=Study.value(UInt64(args[i+1]),"unsigned seed")
            args.removeSubrange(i...i+1)
        }
        let flags=Set(["--north","--portrait","--reduce","--night","--brief","--stills","--natural","--settled","--year","--views","--4k","--5k","--timing","--shared-views","--obstructed-views","--cycle-probe"])
        Study.require(args.allSatisfy { flags.contains($0) }, "unknown option")
        let storeStills=args.contains("--stills")
        if storeStills {
            Study.require(!FileManager.default.fileExists(atPath:"stills"), "start in a folder without stills")
            try FileManager.default.createDirectory(atPath:"stills",withIntermediateDirectories:false)
        }
        let portrait=args.contains("--portrait"), north=args.contains("--north")
        let reduced=portrait || args.contains("--reduce")
        let large=args.contains("--5k"),uhd=args.contains("--4k")
        Study.require(!(large && uhd),"select one resolution")
        let width=large ? 5120:uhd ? 3840:1920,height=large ? 2880:uhd ? 2160:1080
        // Retain the legacy 607 × 1080 comparison unless a new size is requested.
        let backing=portrait ? (large || uhd ? CGSize(width:height,height:width):CGSize(width:607,height:1080)):
            CGSize(width:width,height:height)
        let size=Study.value(SceneryResolution.drawable(backing))
        let w=Int(size.width),h=Int(size.height)
        let views=args.contains("--views"),timing=args.contains("--timing"),cycleProbe=args.contains("--cycle-probe")
        Study.require(!timing || (!views && !cycleProbe && !args.contains("--brief")),"timing runs the full route")
        let frames=views ? 35:cycleProbe ? 144*4:args.contains("--brief") ? 40:timing ? 18*40-1:216*20
        print("drawable",w,h)
        var gpu=[Double](),wall=[Double]()
        let tick=args.contains("--night") ? 1_180:488
        let assets=Study.value(satoyamaBundle.resourceURL).appendingPathComponent("Assets")
        for name in ["Scene.msl","Current.msl","Instances.msl","Groom.msl","Soil.msl","Pools.msl","Meadow.msl","Underground.msl","policy.json","HiroshimaSpecies.json","HakodateSpecies.json"] {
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
        var world=World(seed:seed,setting:setting)
        if args.contains("--year") || args.contains("--settled") {
            world.season?.span=Season.pulse
            for _ in 0..<((args.contains("--year") ? 382:70)*80) {world.step()}
            world.season?.span=1
        }
        for _ in 0..<tick {world.step()}
        let sharedViews=args.contains("--shared-views")
        let obstructedViews=args.contains("--obstructed-views")
        Study.require(!(sharedViews && obstructedViews),"select one custom viewpoint mode")
        var scenery=Scenery(world,region)
        if sharedViews {
            scenery.viewpoints=[
                TourPose(center:V(0,1.2,-0.8),yaw:0.0,pitch:0.36,radius:8.8),
                TourPose(center:V(8.0,1.35,4.0),yaw:2.96,pitch:0.48,radius:5.25),
                TourPose(center:V(-11.04,1.658,-48.73),yaw:0.583,pitch:0.219,radius:9.53)
            ]
        } else if obstructedViews {
            // Mix: (0) target buried inside an existing building -> standard fallback 0,
            //      (1) foliage-buried farm V(8,1.2,5) yaw=-0.42 pitch=0.44 r=11.5 -> near-target clear alternative,
            //      (2) NaN invalid pose -> standard fallback 1.
            let builtLot=world.lots.indices.first{[.home,.shop,.mill,.flat,.tower].contains(world.lots[$0].use)} ?? 0
            let lotPos=world.site(builtLot)
            scenery.viewpoints=[
                TourPose(center:V(lotPos.x,2.0,lotPos.y),yaw:0.0,pitch:0.12,radius:2.2),
                TourPose(center:V(8.0,1.2,5.0),yaw:-0.42,pitch:0.44,radius:11.5),
                TourPose(center:V(.nan,1,0),yaw:0,pitch:0.3,radius:10)
            ]
        }
        let data=Study.value(scenery.encoded(),"missing fixture")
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
              "reduced",reduced,"bytes",data.count,"views",record.viewpoints?.count ?? 0)
        let desc=MTLTextureDescriptor.texture2DDescriptor(pixelFormat:.bgra8Unorm,
                                                           width:w,height:h,mipmapped:false)
        desc.storageMode = .private
        desc.usage = [.renderTarget,.shaderRead]
        let out=Study.value(device.makeTexture(descriptor:desc))
        let images=storeStills ? CIContext(mtlDevice:device):nil
        // Independent of camera selection. Sample the actual moving car
        // bounds at render time and count clips along each near sightline.
        let road=Paving.Layout(preview).map(Paving.Plan.init)
        let active=(0..<14).filter{preview.era==4 && road?.permitsCar($0) != false}
        var nearFrames=0,inside=0,blocked=0
        // Include the boundary at the end to measure the last hold exactly.
        for i in 0...frames {
            // Yield between submissions. Logical sample times are fixed, so the
            // test can run at low priority without measuring desktop cadence.
            if i>0 {Thread.sleep(forTimeInterval:0.020)}
            autoreleasepool {
                let time=views ? Double(i)*6:cycleProbe ? Double(i)*0.25:timing ? Double(i)*0.3:Double(i)/20
                let start=ProcessInfo.processInfo.systemUptime
                let cmd=Study.value(scene.encode(renderer,out,seconds:time))
                let c=renderer.camera
                if c.radius<14 && !active.isEmpty {
                    nearFrames+=1
                    let t=preview.seconds+(renderer.fraction-1)*0.1
                    for lane in active {
                        let car=Car(lane,t)
                        let origin=c.eye-V(car.p.x,1.36,car.p.y)
                        if abs(origin.z)>c.radius+0.83 || abs(origin.x)>c.radius+1.72 {continue}
                        for step in 0...64 {
                            let q=origin+(c.center-c.eye)*(Float(step)/64)
                            if abs(q.x)<1.72 && abs(q.y)<0.765 && abs(q.z)<0.83 {
                                if step==0 {inside+=1}
                                blocked+=1
                                break
                            }
                        }
                    }
                }
                if !views && !timing {pixels.encode(out,on:cmd,at:time)}
                cmd.commit()
                cmd.waitUntilCompleted()
                Study.require(cmd.status == .completed, "GPU command failed")
                if timing {
                    wall.append(1000*(ProcessInfo.processInfo.systemUptime-start))
                    gpu.append(1000*(cmd.gpuEndTime-cmd.gpuStartTime))
                }
                let stride=views ? 2:cycleProbe ? 48:timing ? 40:240
                if let images, i%stride==stride/2 || (frames==40 && i==20) {
                    let space=Study.value(CGColorSpace(name:CGColorSpace.sRGB))
                    let image=Study.value(CIImage(mtlTexture:out, options:[.colorSpace:space])).oriented(.downMirrored)
                    let url=URL(fileURLWithPath:"stills/shot-\(i/stride).png")
                    Study.run {try images.writePNGRepresentation(of:image,to:url,format:.RGBA8,colorSpace:space)}
                }
                if i%240==0 {print("sample seconds",time);fflush(stdout)}
            }
        }
        if !active.isEmpty {
            print("cars",active.count,"near frames",nearFrames,"lens inside",inside,"sightline hits",blocked)
            Study.require(inside==0 && blocked==0,"camera crossed a car")
        }
        if timing {
            for (label,samples) in [("gpu-ms",gpu),("encode+complete-ms",wall)] {
                let ordered=samples.sorted(),n=ordered.count-1
                print(label,"n",n+1,"p50",ordered[n/2],"p95",ordered[n*95/100],
                      "p99",ordered[n*99/100],"over-50ms",ordered.filter{$0>50}.count)
            }
        } else if !views {pixels.report(samples:frames+1)}
    }
}
