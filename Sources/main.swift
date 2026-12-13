import MetalKit

final class Application:NSObject,NSApplicationDelegate,NSWindowDelegate {
    var window:NSWindow!
    var game:Game!
    func applicationDidFinishLaunching(_ notification:Notification) {
        do {
            let bench=CommandLine.arguments.contains("--benchmark")
            let test=bench || CommandLine.arguments.contains("--smoke")
            let renderer=try Renderer(MTLCreateSystemDefaultDevice()!)
            game=Game(renderer,test)
            window=NSWindow(contentRect:game.frame,styleMask:[.titled,.closable,.miniaturizable,.resizable],backing:.buffered,defer:false)
            if bench { window.setContentSize(NSSize(width:1920,height:1080)) }
            window.title="里山"
            window.minSize=NSSize(width:900,height:560)
            window.contentView=game;window.delegate=self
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
        } catch { NSLog("%@",String(describing:error));NSApp.terminate(nil) }
    }
    func applicationWillTerminate(_ notification:Notification) {
        if let game { if let panel=game.watchPanel,!game.testing {UserDefaults.standard.set(NSStringFromRect(panel.frame),forKey:"watchFrame")};game.save() }
    }
    func applicationShouldTerminateAfterLastWindowClosed(_ sender:NSApplication)->Bool {game?.watchPanel==nil}
}
if CommandLine.arguments.count==4,CommandLine.arguments[1]=="--saver-fixture",
   let id=UUID(uuidString:CommandLine.arguments[2]) {
    var w=World()
    for _ in 0..<2400 {w.step()}
    let fixture=CommandLine.arguments[3]=="write" ? Scenery(w):nil
    precondition(Scenery.share(fixture,test:id))
    print("fixture",fixture?.era ?? -1,fixture?.uses.count ?? 0)
} else if let i=CommandLine.arguments.firstIndex(of:"--report"),i+1<CommandLine.arguments.count {
    do { try report(Renderer(MTLCreateSystemDefaultDevice()!),CommandLine.arguments[i+1]) }
    catch { print(error);exit(1) }
} else {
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
