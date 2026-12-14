import MetalKit
import Darwin

final class Measurements {
    let lock=NSLock()
    var gpu=[Double](), presented=[Double](), finished=[Double]()
    func sample(_ command:MTLCommandBuffer,_ drawable:CAMetalDrawable){
        command.addCompletedHandler { [self] cmd in
            lock.lock(); gpu.append((cmd.gpuEndTime-cmd.gpuStartTime)*1000);finished.append(cmd.gpuEndTime);lock.unlock()
        }
        drawable.addPresentedHandler { [self] d in
            let time=d.presentedTime
            if time>0 { lock.lock();presented.append(time);lock.unlock() }
        }
    }
    func summarize(_ label:String) {
        lock.lock();defer {lock.unlock()}
        let times=(presented.count>2 ? presented:finished).sorted()
        guard times.count>1,!gpu.isEmpty else {print(label,"insufficient data",gpu.count,times.count);return}
        let intervals=zip(times.dropFirst(),times).map{ ($0.0-$0.1)*1000 }.sorted()
        let fps=Double(times.count-1)/(times.last!-times.first!)
        func report(_ samples:[Double])->String {
            let sorted=samples.sorted()
            return [0.5,0.95,0.99].map{ String(format:"%.2f",sorted[Int(Double(sorted.count-1)*$0)]) }.joined(separator:"/")
        }
        print(label, presented.count>2 ? "presented":"completed",times.count,"fps",String(format:"%.2f",fps),"frame p50/95/99",report(intervals),"gpu",report(gpu),"rss MB",resident())
        fflush(stdout)
    }
}
func resident()->Int {
    var info=mach_task_basic_info()
    var count=mach_msg_type_number_t(MemoryLayout<mach_task_basic_info>.size/MemoryLayout<natural_t>.size)
    let status=withUnsafeMutablePointer(to:&info){ p in
        p.withMemoryRebound(to:integer_t.self,capacity:Int(count)){ q in
            task_info(mach_task_self_,task_flavor_t(MACH_TASK_BASIC_INFO),q,&count)
        }
    }
    return status==KERN_SUCCESS ? Int(info.resident_size/1048576):0
}

extension Game {
    // Record only this view. No desktop capture or screen-recording privileges.
    func still(_ name:String) {
        let size=drawableSize
        let device=Study.value(self.device,"Metal required")
        Study.require(size.width>=1 && size.height>=1 && size.width<=16_384 && size.height<=16_384,"invalid study frame")
        let desc=MTLTextureDescriptor.texture2DDescriptor(pixelFormat:.bgra8Unorm,width:Int(size.width),height:Int(size.height),mipmapped:false)
        desc.storageMode = .shared;desc.usage=[.renderTarget,.shaderRead]
        let output=Study.value(device.makeTexture(descriptor:desc),"missing study surface")
        let cmd=renderer.draw(world,output);cmd.commit();cmd.waitUntilCompleted()
        Study.require(cmd.status == .completed,"study frame failed to render")
        let space=Study.value(CGColorSpace(name:CGColorSpace.sRGB))
        let bg=Study.value(CIImage(mtlTexture:output,options:[.colorSpace:space])).oriented(.downMirrored)
        let context=CIContext(mtlDevice:device)
        hud.layoutSubtreeIfNeeded()
        let image=Study.value(hud.bitmapImageRepForCachingDisplay(in:hud.bounds),"HUD has no backing image")
        Study.require(image.pixelsWide>0 && image.pixelsHigh>0)
        hud.cacheDisplay(in:hud.bounds,to:image)
        let overlay=CIImage(cgImage:Study.value(image.cgImage)).transformed(by:CGAffineTransform(scaleX:size.width/CGFloat(image.pixelsWide),y:size.height/CGFloat(image.pixelsHigh)))
        let result=overlay.composited(over:bg)
        Study.run { try context.writePNGRepresentation(of:result,to:URL(fileURLWithPath:name+".png"),format:.RGBA8,colorSpace:space) }
    }
    func benchmark(){
        func after(_ t:Double,_ action:@escaping ()->Void){DispatchQueue.main.asyncAfter(deadline:.now()+t,execute:action)}
        func measure(_ name:String,_ duration:Double) {
            let m=Measurements()
            print(name,drawableSize,world.era,world.tick)
            measurements=m
            after(duration){ [self] in measurements=nil; m.summarize(name) }
        }
        if testing && CommandLine.arguments.contains("--saver-preview") {
            saverPreviewStudy()
            return
        }
        if testing && CommandLine.arguments.contains("--movie-panel") {
            moviePanelStudy()
            return
        }
        if testing && (CommandLine.arguments.contains("--reader") || CommandLine.arguments.contains("--conversation-bridge")) {
            readerStudy()
            return
        }
        if testing && CommandLine.arguments.contains("--handbook") {
            handbookStudy()
            return
        }
        if testing && CommandLine.arguments.contains("--avian") {
            let region=Region.japan(false)
            archive=Archive(seed:81,setting:Setting(coastline:true,latitude:region.lat,climate:region.climate,terrain:1),region:region)
            previous=world;renderer.region(region,81);speed=0
            command(103)
            after(1){measure("duck",7)}
            after(9){self.command(107)}
            after(10){measure("swallow",7)}
            after(18){self.command(104)}
            after(19){measure("sparrow",7)}
            after(27){NSApp.terminate(nil)}
            return
        }
        if testing && CommandLine.arguments.contains("--days") {
            let seed=Study.value(CommandLine.arguments.last.flatMap{UInt64($0)}, "missing seed")
            archive=Archive(seed:seed);previous=world;speed=1;useTalk=true;frozen=false
            print("days",seed,world.tick)
            measure("day",110)
            func check() {
                if world.tick<4800 || talkTask != nil {after(0.1,check);return}
                let codec=JSONEncoder();codec.outputFormatting = .sortedKeys
                var past=archive
                past.snapshots=[]
                let played=past.past(world.tick).world
                let matches=Study.run { try codec.encode(played) == codec.encode(world) }
                Study.require(matches)
                print("day-replay",world.tick,archive.commands.filter{$0.kind==10}.map{$0.tick},archive.history.filter{$0.category==8}.map{$0.title})
                stopTalk();useTalk=false
                NSApp.terminate(nil)
            }
            after(118,check)
            return
        }
        if testing && CommandLine.arguments.contains("--glance") {
            let fast=CommandLine.arguments.contains("--fast")
            archive=Archive(seed:13)
            for _ in 0..<(fast ? 325:406) {archive.forward()}
            previous=world;speed=fast ? 1:0;useTalk=true;frozen=false
            renderer.camera=Camera(center:pos(P(8,-1.24))+up*1.07,yaw:-0.12,pitch:0.16,radius:3.87)
            after(0.65){[self] in
                captureOwnWindow("street",movie:true)
                measure("street-4k",10)
            }
            after(12){[self] in
                let codec=JSONEncoder();codec.outputFormatting = .sortedKeys
                let played=archive.past(world.tick).world
                Study.require((try? codec.encode(played)) == (try? codec.encode(world)))
                print("street replay",world.tick,archive.commands.filter{$0.kind==10}.map{$0.tick})
                stopTalk();useTalk=false
                NSApp.terminate(nil)
            }
            return
        }
        if testing && CommandLine.arguments.contains("--bay") {
            after(1){[self] in
                presentAtlas()
                if CommandLine.arguments.contains("--north") {planetKey("2")}
            }
            after(2){[self] in captureOwnWindow("descent",movie:true)}
            after(2.4){[self] in
                measure("bay-4k",10)
                beginWorld()
            }
            after(13){[self] in
                print("landed",creation==nil,archive.origin,world.setting.terrain,world.tick)
                captureOwnWindow("landed")
            }
            after(15){NSApp.terminate(nil)}
            return
        }
        if CommandLine.arguments.contains("--resident") {residentStudy();return}
        if testing && CommandLine.arguments.contains("--cedars") {
            for _ in 0..<488 {archive.forward()}
            previous=world
            renderer.camera=Camera(center:pos(P(32.42,1.04))+up*3.75,yaw:-1.49,pitch:0.12,radius:11)
            after(1.5){measure("cedar-4k",8)}
            after(10){NSApp.terminate(nil)}
            return
        }
        if CommandLine.arguments.contains("--cloth") {
            frozen=true
            for _ in 0..<488 {archive.forward()}
            previous=world
            let p=Study.value(world.people.first{$0.identity==2},"missing resident").p
            renderer.camera=Camera(center:pos(p)+up,yaw:-1.57,pitch:0.23,radius:2.85)
            after(1.5){measure("cloth-4k",8)}
            after(10){NSApp.terminate(nil)}
            return
        }
        if CommandLine.arguments.contains("--agent-test") {agentStudy();return}
        if testing,CommandLine.arguments.contains("--rim") {
            frozen=true
            for _ in 0..<488 {archive.forward()}
            previous=world;command(10)
            let pet=CommandLine.arguments.contains("--dog") ? "pet:5":"pet:4"
            let target=CommandLine.arguments.contains("--person") ? "person:2":pet
            let close=CommandLine.arguments.contains("--close")
            if !close {togglePanel()}
            agentMode=3
            let id=archive.id.uuidString
            let aim=agentRequest(["op":"follow","target":target,"request":"track","world":id])
            Study.require(aim["ok"] as? Bool==true)
            if close {
                renderer.camera.radius=target=="person:2" ? 2.86:1.68
                renderer.camera.pitch=0.30
            }
            after(1.5){[self] in
                captureOwnWindow("rim",movie:true)
                let water=agentRequest(["op":"water","target":target,"request":"kan-pet-drink1","world":id])
                print("placement",water)
                Study.require(water["ok"] as? Bool==true)
            }
            after(2.12){[self] in frozen=false}
            after(12.7){[self] in
                frozen=true
                print("outcome",target,world.tick,world.sips ?? [])
                NSApp.terminate(nil)
            }
            return
        }
        if CommandLine.arguments.contains("--visitor") {visitorStudy();return}
        if CommandLine.arguments.contains("--panel") {panelStudy();return}
        if CommandLine.arguments.contains("--interface") {interfaceStudy();return}
        if CommandLine.arguments.contains("--glass") {glassStudy();return}
        if CommandLine.arguments.contains("--latency") {latencyStudy();return}
        if testing && CommandLine.arguments.contains("--first-four") {
            archive=Archive(seed:13);previous=world
            speed=1;useTalk=true;frozen=false
            measure("launch-4x",15)
            after(56){measure("village-4x",20)}
            after(78){[self] in
                let saved=archive.past(world.tick).world
                let codec=JSONEncoder();codec.outputFormatting = .sortedKeys
                let same=(try? codec.encode(saved)) == (try? codec.encode(world))
                print("4x",world.tick,world.era,archive.commands.filter{$0.kind==10}.map{$0.tick},same)
                stopTalk();useTalk=false
                NSApp.terminate(nil)
            }
            return
        }
        if CommandLine.arguments.contains("--talk") {
            for _ in 0..<2724 {archive.forward()}
            previous=archive.world
            renderer.camera=Camera(center:V(7,1.49,0),yaw:0,pitch:0.26,radius:6)
            after(1.5){[self] in
                useTalk=true;showTalk=true;watchTalk=true
                measure(residentChoice.title,14)
            }
            after(19){ [self] in
                print("local conversation",world.council?.description ?? "none",world.council?.receipt ?? "")
                stopTalk();useTalk=false;still("council-4k")
                NSApp.terminate(nil)
            }
            return
        }
        if CommandLine.arguments.contains("--range") {
            let region=Region.japan(false)
            let initial=Archive(seed:2,setting:Setting(coastline:true,volcano:true,terrain:1),region:region)
            install(initial)
            for _ in 0..<2970 {archive.forward()}
            after(2){ measure("basin",6) }
            after(8.5){ [self] in
                renderer.camera=Camera(center:V(-560,203,-16),yaw:1.12,pitch:0.412,radius:1010)
                measure("eruption",6)
            }
            after(15){ [self] in
                for _ in 0..<4400 {archive.forward()}
                renderer.camera=Camera(center:V(-80,17,5),yaw:1.54,pitch:0.18,radius:174)
                measure("mountain-city",6)
            }
            after(22){ [self] in
                command(9);speed=4
                measure("range-120x",45)
            }
            for i in 1...4 {after(22+Double(i*10)){ [self] in print("long",world.tick,resident(),world.era,world.population);fflush(stdout)}}
            after(68){NSApp.terminate(nil)}
            return
        }
        after(1.5){ [self] in still("hud"); measure("village",5) }
        after(7){ [self] in
            for _ in 0..<7600 { archive.forward() }
            command(9);say("街の灯り")
        }
        after(8){ measure("city",5) }
        after(13.6){ [self] in
            renderer.camera=Camera(center:V(6,3.8,-5),yaw:-0.49,pitch:0.46,radius:22)
            archive.inject(4,lotCenter(0))
            measure("impact",6)
        }
        after(20){ [self] in command(8); speed=3 }
        after(23){ [self] in still("past");command(8);speed=4;command(9) }
        after(24){ measure("accelerated",6) }
        after(31){ [self] in print("end",world.tick,world.era,resident());NSApp.terminate(nil) }
    }
}
