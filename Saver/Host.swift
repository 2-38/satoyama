import AppKit
import ScreenSaver
import ScreenCaptureKit
import AVFoundation

// Loads the actual finished bundle in a clean process. No game logic
// is linked into this test host, and no other application's window is read.
@main final class Host:NSObject,NSApplicationDelegate,SCRecordingOutputDelegate {
    var w:NSWindow!
    var views=[ScreenSaverView]()
    var signal:SignalProbe?
    var clip:ClipProbe?
    static func main(){
        setenv("SATO_SAVER_TEST",CommandLine.arguments.count>2 ? CommandLine.arguments[2]:"1",1)
        let app=NSApplication.shared
        let delegate=Host()
        app.delegate=delegate;app.setActivationPolicy(.regular)
        withExtendedLifetime(delegate){app.run()}
    }
    func applicationDidFinishLaunching(_ notification:Notification){
        guard CommandLine.arguments.count>1,
              let bundle=Bundle(path:CommandLine.arguments[1]),
              let klass=bundle.principalClass as? ScreenSaverView.Type else {
            Study.fail("expected a loadable Satoyama.saver")
        }
        let long=CommandLine.arguments.contains("--long")
        let clipRequested=CommandLine.arguments.contains("--clip")
        let tour=CommandLine.arguments.contains("--tour")
        if tour {setenv("SATO_TEST_TOUR","1",1)}
        let portrait=CommandLine.arguments.contains("--portrait")
        let large=CommandLine.arguments.contains("--5k")
        let live=CommandLine.arguments.contains("--live") || portrait || large
        let quick=CommandLine.arguments.count>2 && !long && !live
        let duration=long ? (clipRequested ? 216:231):tour ? 30:live ? 55:quick ? 5:46
        if portrait {setenv("SATO_TEST_SLOW","1",1)}
        let rect=NSRect(x:90,y:90,width:large ? 2560:portrait ? 540:960,height:large ? 1440:portrait ? 960:540)
        w=NSWindow(contentRect:rect,styleMask:[.borderless],backing:.buffered,defer:false)
        let pixels=CommandLine.arguments.contains("--pixels")
        let direct=pixels || CommandLine.arguments.contains("--signal")
        if direct || clipRequested {setenv("SATO_TEST_SIGNAL","1",1)}
        let primary=Study.value(klass.init(frame:NSRect(origin:.zero,size:rect.size),isPreview:false))
        let miniature=Study.value(klass.init(frame:NSRect(x:0,y:0,width:long ? 490:280,height:long ? 320:160),isPreview:!long))
        let preview=NSWindow(contentRect:miniature.frame,styleMask:[.borderless],backing:.buffered,defer:false)
        preview.contentView=miniature;preview.makeKeyAndOrderFront(nil)
        w.contentView=primary;w.title="里山";w.makeKeyAndOrderFront(nil)
        views=[primary,miniature]
        for v in views {
            _=NotificationCenter.default.addObserver(forName:Notification.Name("run.kan.satoyama.stopFailure"),
                                                   object:v,queue:nil) { _ in
                Study.fail("saver kept drawing after stop")
            }
        }
        if clipRequested {clip=ClipProbe(primary,seconds:Double(duration))}
        if direct {signal=Study.run { try SignalProbe(primary,pixels:pixels) }}
        for v in views {v.startAnimation();Study.require(v.isAnimating)}
        print("backing",primary.convertToBacking(primary.bounds).size)
        print("started",Study.value(bundle.bundleIdentifier),primary.animationTimeInterval,miniature.animationTimeInterval)
        fflush(stdout)
        DispatchQueue.main.asyncAfter(deadline:.now()+Double(long ? duration-1:4)) {
            miniature.stopAnimation();preview.orderOut(nil);Study.require(miniature.subviews.isEmpty)
        }
        if long {
            for t in stride(from:5,through:226,by:20) {
                DispatchQueue.main.asyncAfter(deadline:.now()+Double(t)){
                    var info=mach_task_basic_info()
                    var n=mach_msg_type_number_t(MemoryLayout.size(ofValue:info)/4)
                    _=withUnsafeMutablePointer(to:&info){ptr in
                        ptr.withMemoryRebound(to:integer_t.self,capacity:Int(n)){task_info(mach_task_self_,task_flavor_t(MACH_TASK_BASIC_INFO),$0,&n)}
                    }
                    print("elapsed",t,"RSS MiB",info.resident_size/1048576);fflush(stdout)
                }
            }
        }
        Task {@MainActor in
            if direct || clipRequested {return}
            do {
                try await Task.sleep(for:.seconds(1))
                let available=try await SCShareableContent.currentProcess
                guard let own=available.windows.first(where:{Int($0.windowID)==w.windowNumber && $0.owningApplication?.processID==getpid()}) else {print("missing host window");fflush(stdout);return}
                print("recording own view",own.frame);fflush(stdout)
                let c=SCStreamConfiguration()
                c.width=long ? 640:large ? 1920:Int(own.frame.width)*2;c.height=long ? 360:large ? 1080:Int(own.frame.height)*2
                c.capturesAudio=false;c.captureMicrophone=false;c.showsCursor=false;c.ignoreShadowsSingleWindow=true
                c.minimumFrameInterval=CMTime(value:1,timescale:long ? 8:30)
                let options=SCRecordingOutputConfiguration()
                options.outputURL=URL(fileURLWithPath:"saver.mp4")
                options.outputFileType = .mp4;options.videoCodecType = .h264
                let stream=SCStream(filter:SCContentFilter(desktopIndependentWindow:own),configuration:c,delegate:nil)
                let output=SCRecordingOutput(configuration:options,delegate:self)
                try stream.addRecordingOutput(output)
                print("captureStart",CACurrentMediaTime());fflush(stdout)
                try await stream.startCapture()
                try await Task.sleep(for:.seconds(duration))
                try await stream.stopCapture()
                print("movie",output.recordedFileSize)
            } catch {print(error)}
        }
        Task {@MainActor in
            try? await Task.sleep(for:.seconds(duration+3))
            primary.stopAnimation()
            do { try await self.clip?.finish() } catch { print("clip failed",error);exit(1) }
            self.clip=nil
            Study.run { try self.signal?.finish() };self.signal=nil
            Study.require(!primary.isAnimating && primary.subviews.isEmpty)
            for i in 1...(quick ? 5:1) {
                autoreleasepool {
                    primary.startAnimation();primary.animateOneFrame();primary.stopAnimation()
                }
                var info=mach_task_basic_info()
                var n=mach_msg_type_number_t(MemoryLayout.size(ofValue:info)/4)
                _=withUnsafeMutablePointer(to:&info){ptr in
                    ptr.withMemoryRebound(to:integer_t.self,capacity:Int(n)){task_info(mach_task_self_,task_flavor_t(MACH_TASK_BASIC_INFO),$0,&n)}
                }
                print("cycle",i,"RSS MiB",info.resident_size/1048576);fflush(stdout)
            }
            Study.require(primary.subviews.isEmpty)
            print("stop and restart OK");fflush(stdout)
            NSApp.terminate(nil)
        }
    }
}
