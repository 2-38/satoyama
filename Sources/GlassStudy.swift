import ScreenCaptureKit
import AVFoundation
import MetalKit

extension Game:SCRecordingOutputDelegate {
    func glassStudy(){
        let m=Measurements()
        measurements=m
        func check(_ name:String){
            self.layoutSubtreeIfNeeded()
            self.refresh()
            self.hud.layoutSubtreeIfNeeded()
            print(name,self.bounds,self.drawableSize,self.info.frame,self.top.frame)
            Study.require(self.top.isHidden || self.info.isHidden || !self.top.frame.intersects(self.info.frame))
            for v in [self.top,self.controls,self.info] {
                Study.require(self.bounds.contains(v.frame))
            }
            for b in self.buttons.values where !b.isHiddenOrHasHiddenAncestor {
                let p=self.hud.convert(NSPoint(x:b.bounds.midX,y:b.bounds.midY),from:b)
                if self.hud.hitTest(p) !== b {print("miss",b.tag,p);fflush(stdout);Study.fail()}
            }
            Study.require(self.hud.hitTest(NSPoint(x:40,y:self.info.frame.midY)) == nil)
            Study.require(self.hud.hitTest(NSPoint(x:340,y:250)) == nil)
            self.buttons[6]?.performClick(nil);Study.require(self.frozen)
            self.buttons[6]?.performClick(nil);Study.require(!self.frozen)
            self.still(name+"-cache")
            self.captureOwnWindow(name)
            fflush(stdout)
        }
        DispatchQueue.main.asyncAfter(deadline:.now()+6){[self] in
            measurements=nil;m.summarize("glass");check("wide")
        }
        DispatchQueue.main.asyncAfter(deadline:.now()+8){[self] in
            for _ in 0..<1160 {archive.forward()}
            previous=world
            window?.setContentSize(NSSize(width:900,height:540))
        }
        DispatchQueue.main.asyncAfter(deadline:.now()+10){
            check("compact")
        }
        DispatchQueue.main.asyncAfter(deadline:.now()+11){[self] in
            command(23);Study.require(!chart.isHidden)
            command(23);command(22);Study.require(!lineagePanel.isHidden)
        }
        DispatchQueue.main.asyncAfter(deadline:.now()+12){[self] in
            command(22);command(9)
        }
        DispatchQueue.main.asyncAfter(deadline:.now()+13){[self] in
            for _ in 0..<1180 {archive.forward()}
            previous=world;captureOwnWindow("panels",movie:true)
        }
        for (time,id) in [(14,23),(16,23),(17,22),(18,6),(19,6),(20,22),(21,9)] {
            DispatchQueue.main.asyncAfter(deadline:.now()+Double(time)){[self] in command(id)}
        }
        DispatchQueue.main.asyncAfter(deadline:.now()+26){NSApp.terminate(nil)
        }
    }

    func captureOwnWindow(_ name:String,movie:Bool=false,subject:NSWindow?=nil){
        guard testing,let number=(subject ?? window)?.windowNumber else {return}
        Task { @MainActor in
            do {
                let available=try await SCShareableContent.currentProcess
                guard let own=available.windows.first(where: {Int($0.windowID)==number && $0.owningApplication?.processID==getpid()}) else {print("no own window");return}
                let config=SCStreamConfiguration()
                config.width=Int(own.frame.width)*2;config.height=Int(own.frame.height)*2
                config.showsCursor=false;config.ignoreShadowsSingleWindow=true
                if movie {
                    let options=SCRecordingOutputConfiguration()
                    options.outputURL=URL(fileURLWithPath:name+".mp4")
                    options.videoCodecType = .h264;options.outputFileType = .mp4
                    config.capturesAudio=false;config.captureMicrophone=false
                    config.minimumFrameInterval=CMTime(value:1,timescale:30)
                    let stream=SCStream(filter:SCContentFilter(desktopIndependentWindow:own),configuration:config,delegate:nil)
                    let output=SCRecordingOutput(configuration:options,delegate:self)
                    try stream.addRecordingOutput(output)
                    try await stream.startCapture()
                    try await Task.sleep(for:.seconds(10))
                    try await stream.stopCapture()
                    print("recorded",output.recordedFileSize)
                    return
                }
                let image=try await SCScreenshotManager.captureImage(contentFilter:SCContentFilter(desktopIndependentWindow:own),configuration:config)
                let png=NSBitmapImageRep(cgImage:image)
                try png.representation(using:.png,properties:[:])?.write(to:URL(fileURLWithPath:name+"-window.png"))
                print("own window",name)
            } catch {print("own window unavailable",error)}
        }
    }
}

extension Game {
    // Dedicated UI comparison. Hold the simulation at the same tick without
    // changing which transport icon the running game normally displays.
    func interfaceStudy(){
        guard testing else {return}
        stillUI=true
        for _ in 0..<488 {archive.forward()}
        previous=world
        let snapshot=archive
        print("study",archive.origin,world.tick,world.era,world.hour)
        func at(_ seconds:Double,_ body:@escaping ()->Void){
            DispatchQueue.main.asyncAfter(deadline:.now()+seconds,execute:body)
        }
        func picture(_ t:Double,_ name:String,_ prepare:@escaping ()->Void){
            at(t){[self] in
                prepare();layoutSubtreeIfNeeded();refresh()
                print(name,world.tick,bounds,renderer.camera)
                for b in buttons.values where !b.isHiddenOrHasHiddenAncestor {
                    let p=hud.convert(NSPoint(x:b.bounds.midX,y:b.bounds.midY),from:b)
                    print("button",b.tag,b.title,b.frame,Study.value(b.font,"missing control font").pointSize,hud.hitTest(p) === b)
                }
                fflush(stdout)
            }
            at(t+0.45){[self] in captureOwnWindow(name)}
        }
        picture(1,"01-watch"){}
        picture(2.5,"02-water"){[self] in command(2)}
        picture(4,"03-time"){[self] in command(0);command(7);command(6);until=0}
        picture(5.5,"04-past"){[self] in
            for _ in 0..<488 {archive.forward()}
            command(8);scrub.doubleValue=488;seek()
        }
        picture(7,"05-guide"){[self] in
            command(8);archive=snapshot;previous=world;until=0;command(22)
        }
        picture(8.5,"06-family"){[self] in command(22);command(23);follow=nil;renderer.camera=defaultCamera}
        picture(10,"07-options"){[self] in command(23);command(9);until=0}
        picture(11.5,"08-compact"){[self] in window?.setContentSize(NSSize(width:900,height:560))}
        picture(13,"09-compact-water"){[self] in command(2)}
        picture(14.5,"10-compact-detail"){[self] in command(0);until=0;command(22)}
        at(16){[self] in command(22);stillUI=false;captureOwnWindow("11-interface",movie:true)}
        for (delay,id) in [(17,2),(18,0),(19,7),(20,6),(21,22),(23,22),(24,8),(25,8)] {
            at(Double(delay)){[self] in command(id)}
        }
        at(27){[self] in command(24)}
        at(28){[self] in captureOwnWindow("12-settings",subject:preferences.window)}
        picture(29,"13-compact-clean"){[self] in
            preferences.window.close();stillUI=true;archive=snapshot;previous=world
            command(9);command(15)
        }
        picture(30.5,"14-watch-clean"){[self] in window?.setContentSize(NSSize(width:1920,height:1080))}
        picture(32,"15-statistics"){[self] in command(15);until=0;command(40)}
        picture(33.5,"16-family-compact"){[self] in
            window?.setContentSize(NSSize(width:900,height:560))
            for n in 0..<150000 {
                archive.world.step()
                if n%120==0,let members=world.lineage?.members,
                   members.contains(where:{$0.generation>=4}) {break}
            }
            previous=world
            if let m=world.lineage?.members.last(where:{!$0.parents.isEmpty && !$0.children.isEmpty}){
                summaryOpen=false;selectFamily(Selection(group:0,id:m.id));follow=nil;renderer.camera=defaultCamera
            }
        }
        at(36){[self] in
            print("generation",genealogy?.id ?? -1,world.tick)
            command(41);archive=snapshot;previous=world;command(9);until=0
            command(2);command(22);Study.require(tool==0 && guide)
            back();Study.require(!guide && replay==nil)
            command(8);command(4);Study.require(tool==0 && Study.value(buttons[1],"missing food button").isHidden)
            back();Study.require(replay==nil)
            command(4);back();Study.require(tool==0)
            applyMaterial(solidTest:true,contrastTest:true);command(22)
        }
        at(37){[self] in captureOwnWindow("17-solid")}
        at(38){[self] in
            command(41);updateMaterial();command(10)
            preferences.window.appearance=NSAppearance(named:.darkAqua)
            command(24)
        }
        at(39){[self] in captureOwnWindow("18-dark",subject:preferences.window)}
        at(40){[self] in preferences.window.close();command(22)}
        at(41){[self] in captureOwnWindow("19-bridge")}
        at(43){NSApp.terminate(nil)}
    }
}
