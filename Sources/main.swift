import MetalKit

final class Application:NSObject,NSApplicationDelegate,NSWindowDelegate {
    var window:NSWindow!
    var game:Game!
    func applicationDidFinishLaunching(_ notification:Notification) {
        do {
            let bench=CommandLine.arguments.contains("--benchmark")
            let test=bench || CommandLine.arguments.contains("--smoke")
            guard let device=MTLCreateSystemDefaultDevice() else {
                if test {Study.fail("Metal required")}
                NSLog("Metal unavailable")
                NSApp.terminate(nil)
                return
            }
            let renderer=try Renderer(device)
            game=Game(renderer,test)
            window=NSWindow(contentRect:game.frame,styleMask:[.titled,.closable,.miniaturizable,.resizable,.fullSizeContentView],backing:.buffered,defer:false)
            if bench { window.setContentSize(NSSize(width:1920,height:1080)) }
            window.title="里山"
            window.minSize=NSSize(width:900,height:560)
            window.contentView=game;window.delegate=self;game.installMenus()
            game.installVillageToolbar(in:window)
            window.isReleasedWhenClosed=false
            window.center()
            if !test { window.setFrameAutosaveName("Satoyama") }
            window.makeKeyAndOrderFront(nil);window.makeFirstResponder(game)
            if !test { NSApp.activate(ignoringOtherApps:true) }
            if bench { game.benchmark() } else if test {
                DispatchQueue.main.asyncAfter(deadline:.now()+3) { [self] in
                    print("live",game.measured,game.drawableSize,game.world.tick)
                    game.command(9);game.speed=4
                }
                DispatchQueue.main.asyncAfter(deadline:.now()+10) { [self] in
                    print("accelerated",game.measured,game.world.era,game.world.tick)
                    game.command(8)
                }
                DispatchQueue.main.asyncAfter(deadline:.now()+12) { [self] in
                    print("past",game.world.tick,game.archive.world.tick)
                    game.command(8);NSApp.terminate(nil)
                }
            }
        } catch {
            if CommandLine.arguments.contains("--benchmark") || CommandLine.arguments.contains("--smoke") {
                Study.fail(String(describing:error))
            }
            NSLog("%@",String(describing:error));NSApp.terminate(nil)
        }
    }
    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        guard let panel = game?.activeMovie, panel.job != nil else { return .terminateNow }
        panel.stopForQuit { sender.reply(toApplicationShouldTerminate: true) }
        return .terminateLater
    }
    func applicationWillTerminate(_ notification:Notification) {
        if let game { game.stopTalk();if let panel=game.watchPanel,!game.testing {UserDefaults.standard.set(NSStringFromRect(panel.frame),forKey:"watchFrame")};game.saveForTermination() }
    }
    func applicationShouldTerminateAfterLastWindowClosed(_ sender:NSApplication)->Bool {game?.watchPanel==nil}
    func windowDidBecomeKey(_ notification:Notification) {
        if let win=notification.object as? NSWindow,win===window,let game {
            win.makeFirstResponder(game)
        }
    }
    func windowDidEndSheet(_ notification:Notification) {
        if let win=notification.object as? NSWindow,win===window,let game {
            win.makeFirstResponder(game)
        }
    }
}
switch Study.launch(Array(CommandLine.arguments.dropFirst())) {
case .movieFrames:
    MovieRender.run()
case .fixture(let id, let action):
    var setting=Setting()
    let bay=action=="south" || action=="north" || action=="views"
    let coast=action=="shore" || bay
    let region=coast ? Region.japan(action=="north"):nil
    if let region {
        setting.coastline=true;setting.terrain=action=="north" ? 2:1
        if bay {setting.latitude=region.lat;setting.climate=region.climate}
    }
    var a=Archive(seed:81,setting:setting,region:region)
    let feed=SceneryFeed(test:id)
    if action=="clear" {
        feed.setTravel(false)
        Study.require(feed.set(false,a))
        let restarted=SceneryFeed(test:id)
        Study.require(!restarted.enabled && !restarted.reduceTravel)
        restarted.publish(a,flush:true)
        Study.require(Scenery.preferences(id)?.data(forKey:Scenery.key)==nil)
    } else if action=="reduce" || action=="restore" || action=="unshare" {
        if action=="unshare" {Study.require(feed.set(false,a))}
        else {feed.setTravel(action=="reduce")}
        let restarted=SceneryFeed(test:id)
        let record=Scenery.readShared(id)
        Study.require(restarted.reduceTravel==feed.reduceTravel && record.reduced==restarted.reduceTravel)
        if action=="unshare" {Study.require(!restarted.enabled && record.data==nil)}
        print("fixture",action,"picture",record.data != nil,"reduced",record.reduced)
    } else {
        let steps=bay ? 488:action=="city" ? 9600:coast ? 1180:action=="walk" ? 240:2400
        for _ in 0..<steps {a.forward()}
        if action=="walk" {
            let start=ProcessInfo.processInfo.systemUptime
            for i in 0...420 {
                let delay=start+Double(i)*0.1-ProcessInfo.processInfo.systemUptime
                if delay>0 {Thread.sleep(forTimeInterval:delay)}
                a.forward()
                if i==124 {a.inject(1,P(3.9,0))}
                if i==315 {a.inject(3,lotCenter(0))}
                feed.publish(a)
                let f=a.world.people[0]
                print("source",ProcessInfo.processInfo.systemUptime,a.world.tick,f.p.x,f.p.y,f.gait)
                fflush(stdout)
            }
        }
        if action=="empty" {
            a.world.people.removeAll{$0.species>0}
            a.world.ecology.animals=[]
        }
        if action=="damage" {
            a.inject(1,P(3.9,0),request:"private-test-token")
            a.inject(3,lotCenter(0))
        }
        if action=="views" {
            let sharedStops:[TourPose]=[
                TourPose(center:V(0,1.2,-0.8),yaw:0.0,pitch:0.36,radius:8.8),
                TourPose(center:V(8.0,1.35,4.0),yaw:2.96,pitch:0.48,radius:5.25),
                TourPose(center:V(-11.04,1.658,-48.73),yaw:0.583,pitch:0.219,radius:9.53)
            ]
            feed.setViewpoints(sharedStops,for:a.id)
        }
        if !feed.enabled {Study.require(feed.set(true,a))}
        feed.publish(a,flush:true)
        let data=Study.value(Scenery.preferences(id)?.data(forKey:Scenery.key), "missing scenery fixture")
        Study.require(data.range(of:Data("private-test-token".utf8))==nil)
        let picture=Study.run { try PropertyListDecoder().decode(Scenery.self,from:data) }
        if action=="views" {Study.require(picture.viewpoints?.count==3,"missing shared viewpoints in fixture")}
        else {Study.require(picture.viewpoints==nil,"viewpoints must default to nil unless explicitly shared")}
        let restored=Study.value(picture.scene(), "invalid scenery fixture")
        Study.require(restored.people.map{$0.p}==a.world.people.map{$0.p})
        Study.require(restored.ecology.animals.map{$0.p}==a.world.ecology.animals.map{$0.p})
        Study.require(picture.region?.heights==a.region?.heights && restored.tick==a.world.tick)
        Study.require(restored.lots.map{$0.key}==a.world.lots.map{$0.key})
        print("fixture",restored.era,restored.tick,restored.gifts.count,data.count)
    }
    if action=="clear" {
        feed.clearTestPreferences()
    }
case .report(let mode):
    let device=Study.value(MTLCreateSystemDefaultDevice(), "Metal required")
    Study.run { try report(Renderer(device),mode) }
case .application:
    let app=NSApplication.shared
    let delegate=Application()
    app.delegate=delegate
    app.setActivationPolicy(.regular)
    let menu=NSMenu(), main=NSMenu()
    let root=NSMenuItem();menu.addItem(root);root.submenu=main
    main.addItem(withTitle:"里山を終了",action:#selector(NSApplication.terminate(_:)),keyEquivalent:"q")
    app.mainMenu=menu
    app.run()
}
