import AppKit

extension Game {
    // A private ScreenSaverDefaults module and a synthetic archive only.
    // Capture this process's own windows. Don't activate the system saver.
    func saverPreviewStudy(){
        Study.require(testing && sceneryFeed.isolated)
        stillUI=true
        let bay=Region.japan(false)
        archive=Archive(seed:81,setting:Setting(coastline:true,latitude:bay.lat,climate:bay.climate,terrain:1),region:bay)
        for _ in 0..<488 {archive.forward()}
        previous=world;renderer.region(bay,81)
        let p=preferences
        p.show()
        let id=archive.id
        let initial=world.tick
        func at(_ time:Double,_ action:@escaping ()->Void){
            DispatchQueue.main.asyncAfter(deadline:.now()+time,execute:action)
        }
        func inspect(_ tick:Int?,_ stage:String) {
            let panel=Study.value(p.preview,"missing saver preview")
            let sample=panel.view.previewSample
            print(stage,"scene",sample.tick ?? -1,"shot",sample.shot,"frames",sample.frames,"reduced",sample.reduced,panel.window.subtitle)
            fflush(stdout)
            Study.require(sample.tick==tick && !sample.paused && sample.frames>0)
        }
        let pass:()->Void={ [self] in
            Study.require(archive.id==id && archive.world.tick==initial+132)
            Study.require(p.preview==nil && talkTask==nil && probeTask==nil)
            sceneryFeed.setTravel(false)
            Study.require(sceneryFeed.set(false,archive))
            sceneryFeed.clearTestPreferences()
            print("preview lifecycle OK",archive.world.tick)
            NSApp.terminate(nil)
        }
        at(0.6){ [self] in
            Study.require(p.feed.frame.maxX<p.inspectSaver.frame.minX)
            let point=p.inspectSaver.frame
            Study.require(p.window.contentView?.hitTest(NSPoint(x:point.midX,y:point.midY))===p.inspectSaver)
            Study.require(p.feed.intrinsicContentSize.width<p.feed.frame.width)
            Study.require(p.inspectSaver.intrinsicContentSize.width<p.inspectSaver.frame.width)
            captureOwnWindow("preferences",subject:p.window)
        }
        at(1.2) {p.inspectSaver.performClick(nil)}
        at(3.8) { [self] in
            inspect(initial,"opened")
            let first=Study.value(p.preview,"missing saver preview")
            p.inspectSaver.performClick(nil)
            Study.require(p.preview===first)
            captureOwnWindow("preview",subject:first.window)
        }
        at(5.0) { [self] in
            for _ in 0..<132 {archive.forward()}
            previous=world;sceneryFeed.publish(archive,flush:true)
        }
        at(8.0) { [self] in
            inspect(initial+132,"refreshed")
            captureOwnWindow("tour",movie:true,subject:Study.value(p.preview,"missing saver preview").window)
        }
        at(16.8) {
            inspect(initial+132,"next")
            Study.require(Study.value(p.preview,"missing saver preview").view.previewSample.shot==1)
        }
        at(18.45){ [self] in
            if !reduceMotion {p.motion.performClick(nil)}
            Study.require(reduceMotion && (systemReducesMotion || sceneryFeed.reduceTravel))
            // A paused village must still publish a motion preference.
            sceneryFeed.publish(archive)
            p.window.appearance=NSAppearance(named:.darkAqua)
            captureOwnWindow("dark",subject:p.window)
        }
        at(19.0){
            Study.value(p.preview,"missing saver preview").window.setContentSize(NSSize(width:440,height:580))
        }
        at(20.0){ [self] in
            Study.require(sceneryFeed.previewRecord().data != nil && Study.value(p.preview,"missing saver preview").view.previewSample.reduced)
            inspect(initial+132,"reduced while paused")
            captureOwnWindow("portrait",subject:Study.value(p.preview,"missing saver preview").window)
        }
        at(20.9){p.feed.performClick(nil)}
        at(23.7){ [self] in
            inspect(nil,"disabled")
            Study.require(!sceneryFeed.enabled && sceneryFeed.previewRecord().data==nil && Study.value(p.preview,"missing saver preview").view.previewSample.reduced)
            captureOwnWindow("builtin",subject:Study.value(p.preview,"missing saver preview").window)
        }
        at(24.5){
            let panel=Study.value(p.preview,"missing saver preview")
            panel.window.cancelOperation(nil)
            Study.require(p.preview==nil && panel.view.previewSample.paused && panel.view.subviews.isEmpty)
            let frames=panel.view.previewSample.frames
            panel.view.animateOneFrame()
            Study.require(panel.view.previewSample.frames==frames)
            p.feed.performClick(nil)
        }
        at(25.0){ [self] in
            Study.require(sceneryFeed.enabled)
            command(8)
            Study.require(replay != nil)
            p.sync()
            Study.require(!p.feed.isEnabled && p.inspectSaver.isEnabled)
            p.inspectSaver.performClick(nil)
        }
        at(28.0){ [self] in
            inspect(initial+132,"replay")
            let panel=Study.value(p.preview,"missing saver preview")
            Study.require(panel.view.previewSample.reduced)
            panel.window.miniaturize(nil)
            Study.require(archive.world.tick==initial+132)
        }
        at(29.8) {
            let panel=Study.value(p.preview,"missing saver preview")
            print("minimized",panel.window.isMiniaturized,"paused",panel.view.previewSample.paused)
            Study.require(panel.window.isMiniaturized && panel.view.previewSample.paused)
            p.inspectSaver.performClick(nil)
        }
        at(32.7) { [self] in
            inspect(initial+132,"restored")
            let panel=Study.value(p.preview,"missing saver preview")
            panel.window.performClose(nil)
            Study.require(panel.view.previewSample.paused)
            command(8)
            p.window.close()
            pass()
        }
    }
}
