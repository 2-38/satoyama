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
            precondition(!self.top.frame.intersects(self.info.frame))
            for v in [self.top,self.controls,self.info] {
                precondition(self.bounds.contains(v.frame))
            }
            for b in self.buttons.values {
                let p=self.hud.convert(NSPoint(x:b.bounds.midX,y:b.bounds.midY),from:b)
                if self.hud.hitTest(p) !== b {print("miss",b.tag,p);fflush(stdout);fatalError()}
            }
            precondition(self.hud.hitTest(NSPoint(x:40,y:self.info.frame.midY)) != nil)
            precondition(self.hud.hitTest(NSPoint(x:340,y:250)) == nil)
            self.buttons[6]?.performClick(nil);precondition(self.frozen)
            self.buttons[6]?.performClick(nil);precondition(!self.frozen)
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
        DispatchQueue.main.asyncAfter(deadline:.now()+10){[self] in
            check("compact")
        }
        DispatchQueue.main.asyncAfter(deadline:.now()+11){[self] in
            command(23);precondition(!chart.isHidden)
            command(23);command(22);precondition(!log.isHidden)
        }
        DispatchQueue.main.asyncAfter(deadline:.now()+12){[self] in
            command(22);command(9)
        }
        DispatchQueue.main.asyncAfter(deadline:.now()+13){[self] in
            for _ in 0..<1180 {archive.forward()}
            previous=world;captureOwnWindow("panels",movie:true)
        }
        for (time,id) in [(14,23),(16,23),(17,22),(18,6),(19,6),(20,22),(21,9)] {
            DispatchQueue.main.asyncAfter(deadline:.now()+Double(time)){[self] in buttons[id]?.performClick(nil)}
        }
        DispatchQueue.main.asyncAfter(deadline:.now()+26){NSApp.terminate(nil)
        }
    }

    func captureOwnWindow(_ name:String,movie:Bool=false){
        guard testing,let number=window?.windowNumber else {return}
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
