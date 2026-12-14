import AppKit
import ScreenSaver
import MetalKit

// Load a built module like a host does. Nothing is ordered onto the desktop.
// Use the built-in scene or a test UUID. Never load the player's shared record.
@main @MainActor
struct DrawableCheck {
    private final class Sample: @unchecked Sendable {
        var sizes=[CGSize]()
        var stopped=true
    }
    static func main() {
        var args=CommandLine.arguments.dropFirst()
        guard let path=args.popFirst(),
              let bundle=Bundle(url:URL(fileURLWithPath:path)),
              bundle.bundleIdentifier=="run.kan.satoyama.scenery" else {
            Study.fail("expected a Satoyama.saver bundle")
        }
        let cadence=args.first=="--cadence"
        if cadence {args.removeFirst()}
        var suite="size"
        if !args.isEmpty {
            guard args.popFirst()=="--fixture",let input=args.popFirst(),
                  let id=UUID(uuidString:input),args.isEmpty else {
                Study.fail("expected [--cadence] [--fixture UUID]")
            }
            suite=id.uuidString
        }
        Study.require(setenv("SATO_SAVER_TEST",suite,1)==0 && setenv("SATO_TEST_SIGNAL","1",1)==0)
        unsetenv("SATO_TEST_TOUR")
        unsetenv("SATO_TEST_SLOW")
        let app=NSApplication.shared
        Study.require(app.setActivationPolicy(.accessory),"hidden host unavailable")
        guard let type=bundle.principalClass as? ScreenSaverView.Type else {
            Study.fail("module not loadable")
        }
        let window=NSWindow(contentRect:NSRect(x:0,y:0,width:640,height:360),
                            styleMask:.borderless,backing:.buffered,defer:false)
        window.isReleasedWhenClosed=false
        let container=Study.value(window.contentView)
        let saver=Study.value(type.init(frame:container.bounds,isPreview:false))
        container.addSubview(saver)
        let probe=Sample(),center=NotificationCenter.default
        let token=center.addObserver(forName:Notification.Name("run.kan.satoyama.testDrawable"),
                                     object:saver,queue:nil){ event in
            guard let texture=event.userInfo?["texture"] as? MTLTexture else {return}
            probe.sizes.append(CGSize(width:texture.width,height:texture.height))
        }
        let stop=center.addObserver(forName:Notification.Name("run.kan.satoyama.stopFailure"),
                                    object:nil,queue:nil){ _ in probe.stopped=false }
        defer {center.removeObserver(token);center.removeObserver(stop)}
        // Use the actual backing scale to exercise resizing in one view.
        // Never change display settings, load the player's save or lock the screen.
        for pair in [(1920,1080),(3840,2160),(2160,3840),(5120,2880),(960,540)] {
            autoreleasepool {
                let expected=CGSize(width:pair.0,height:pair.1)
                saver.setFrameSize(saver.convertFromBacking(NSRect(origin:.zero,size:expected)).size)
                saver.layoutSubtreeIfNeeded()
                Study.require(saver.convertToBacking(saver.bounds).size==expected,"incorrect backing")
                Study.require(!window.isVisible)
                if !saver.isAnimating {saver.startAnimation()}
                let surface=Study.value(saver.subviews.compactMap{$0 as? MTKView}.first,"missing Metal view")
                let count=probe.sizes.count
                for _ in 0..<6 where probe.sizes.count==count {
                    saver.animateOneFrame()
                    RunLoop.current.run(until:Date(timeIntervalSinceNow:0.08))
                }
                print("backing",expected,"requested",surface.drawableSize,"texture",probe.sizes.last ?? .zero)
                fflush(stdout)
                Study.require(!window.isVisible && surface.drawableSize==expected,"unexpected drawing surface")
                Study.require(probe.sizes.count>count && probe.sizes.last==expected,"no matching drawable")
            }
        }
        saver.stopAnimation()
        let end=probe.sizes.count
        saver.animateOneFrame()
        Study.require(!saver.isAnimating && saver.subviews.isEmpty && probe.stopped && end==probe.sizes.count)
        print("hidden module, rotation, resize and stop OK")
        // A host thumbnail may itself be larger than the old preview cap.
        let preview=Study.value(type.init(frame:container.bounds,isPreview:true))
        container.addSubview(preview)
        let small=Sample()
        let thumbnail=center.addObserver(forName:Notification.Name("run.kan.satoyama.testDrawable"),
                                         object:preview,queue:nil){ event in
            guard let texture=event.userInfo?["texture"] as? MTLTexture else {return}
            small.sizes.append(CGSize(width:texture.width,height:texture.height))
        }
        defer {center.removeObserver(thumbnail)}
        for size in [CGSize(width:560,height:320),CGSize(width:1280,height:720)] {
            preview.setFrameSize(preview.convertFromBacking(NSRect(origin:.zero,size:size)).size)
            preview.layoutSubtreeIfNeeded()
            let count=small.sizes.count
            if !preview.isAnimating {preview.startAnimation()}
            for _ in 0..<5 where small.sizes.count==count {
                preview.animateOneFrame()
                RunLoop.current.run(until:Date(timeIntervalSinceNow:0.11))
            }
            Study.require(!window.isVisible && small.sizes.count>count && small.sizes.last==size)
            print("thumbnail",size,"interval",preview.animationTimeInterval)
        }
        Study.require(abs(preview.animationTimeInterval-0.1)<0.0001)
        preview.stopAnimation()
        preview.removeFromSuperview()
        Study.require(probe.stopped && preview.subviews.isEmpty && !preview.isAnimating)
        Study.require(abs(saver.animationTimeInterval-0.05)<0.0001)
        guard cadence else {return}
        // Let ScreenSaverView fire its own timer, including the first camera
        // change. Do not force draws or infer presentation from completion.
        for expected in [CGSize(width:3840,height:2160),CGSize(width:5120,height:2880)] {
            saver.setFrameSize(saver.convertFromBacking(NSRect(origin:.zero,size:expected)).size)
            saver.layoutSubtreeIfNeeded()
            probe.sizes.removeAll()
            Study.require(saver.convertToBacking(saver.bounds).size==expected && !window.isVisible)
            saver.startAnimation()
            let until=CACurrentMediaTime()+15
            while CACurrentMediaTime()<until {
                autoreleasepool {
                    RunLoop.current.run(until:Date(timeIntervalSinceNow:0.025))
                }
            }
            saver.stopAnimation()
            let observed=probe.sizes.count
            Study.require(probe.stopped && !saver.isAnimating && saver.subviews.isEmpty && !window.isVisible)
            Study.require(observed>1 && probe.sizes.allSatisfy{$0==expected},"timer did not submit expected textures")
            RunLoop.current.run(until:Date(timeIntervalSinceNow:0.15))
            Study.require(observed==probe.sizes.count,"drew after stop")
            print("timer",expected,"observed",observed,"hidden and stopped")
        }
    }
}
