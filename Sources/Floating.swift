import MetalKit

final class WatchingPanel:NSPanel {
    override var canBecomeKey:Bool {false}
    override var canBecomeMain:Bool {false}
    override func constrainFrameRect(_ frameRect:NSRect,to screen:NSScreen?)->NSRect {
        let visible=(screen ?? NSScreen.main)?.visibleFrame ?? frameRect
        return Self.fit(frameRect,visible)
    }
    static func fit(_ frame:NSRect,_ visible:NSRect)->NSRect {
        let width=min(frame.width,visible.width),height=min(frame.height,visible.height)
        return NSRect(x:min(max(frame.minX,visible.minX),visible.maxX-width),
                      y:min(max(frame.minY,visible.minY),visible.maxY-height),width:width,height:height)
    }
    @objc func rescue(){
        if let s=screen ?? NSScreen.main {setFrame(Self.fit(frame,s.visibleFrame),display:true)}
    }
}
final class WatchHover:NSView {
    let plate=NSGlassEffectView()
    weak var game:Game?
    init(_ game:Game) {
        self.game=game
        super.init(frame:game.bounds)
        autoresizingMask=[.width,.height]
        let bar=NSStackView()
        bar.orientation = .horizontal
        bar.edgeInsets=NSEdgeInsets(top:4,left:7,bottom:4,right:7)
        plate.contentView=bar;plate.appearance=NSAppearance(named:.darkAqua);plate.cornerRadius=18
        plate.tintColor=NSColor.black.withAlphaComponent(0.5)
        addSubview(plate)
        for (id,symbol,title) in [(9,"mountain.2","全景"),(20,"pawprint","動物を追跡"),(6,"pause.fill","一時停止・再開"),(35,"arrow.up.left.and.arrow.down.right","本画面へ"),(36,"xmark","里山を終了")] {
            let b=NSButton(image:NSImage(systemSymbolName:symbol,accessibilityDescription:title)!,target:self,action:#selector(action(_:)))
            b.isBordered=false;b.tag=id;b.toolTip=title
            b.widthAnchor.constraint(equalToConstant:30).isActive=true
            b.heightAnchor.constraint(equalToConstant:30).isActive=true
            bar.addArrangedSubview(b)
        }
        plate.isHidden=true
        addTrackingArea(NSTrackingArea(rect:.zero,options:[.activeAlways,.inVisibleRect,.mouseEnteredAndExited],owner:self,userInfo:nil))
    }
    required init(coder:NSCoder){fatalError()}
    override func layout(){super.layout();plate.frame=NSRect(x:bounds.width-206,y:bounds.height-50,width:194,height:38)}
    override func mouseEntered(with event:NSEvent){plate.isHidden=false}
    override func mouseExited(with event:NSEvent){plate.isHidden=true}
    override func acceptsFirstMouse(for event:NSEvent?)->Bool {true}
    override func mouseDown(with event:NSEvent){ window?.performDrag(with:event) }
    override func mouseUp(with event:NSEvent){}
    override func scrollWheel(with event:NSEvent){}
    override func rightMouseDragged(with event:NSEvent){}
    @objc func action(_ sender:NSButton){
        guard let game else {return}
        if sender.tag==36 {NSApp.terminate(nil);return}
        game.command(sender.tag)
        if sender.tag==6 {sender.image=NSImage(systemSymbolName:game.frozen ? "play.fill":"pause.fill",accessibilityDescription:"一時停止・再開")}
    }
}
extension Game {
    func togglePanel(){
        guard let app=NSApp.delegate as? Application,let main=app.window,creation==nil else {return}
        if let panel=watchPanel {
            if !testing {UserDefaults.standard.set(NSStringFromRect(panel.frame),forKey:"watchFrame")}
            hover?.removeFromSuperview();hover=nil
            NotificationCenter.default.removeObserver(panel,name:NSApplication.didChangeScreenParametersNotification,object:nil)
            panel.orderOut(nil);panel.contentView=nil;watchPanel=nil
            preferredFramesPerSecond=60;hud.isHidden=hudHidden
            main.contentView=self;main.makeKeyAndOrderFront(nil);main.makeFirstResponder(self)
            resize();refresh()
            return
        }
        guard let screen=main.screen ?? NSScreen.main else {return}
        let visible=screen.visibleFrame
        var box=NSRect(x:visible.maxX-500,y:visible.minY+20,width:480,height:270)
        if !testing,let stored=UserDefaults.standard.string(forKey:"watchFrame") {
            let saved=NSRectFromString(stored)
            if saved.width>=300 && saved.height>=166 {box=saved}
        }
        let display=NSScreen.screens.first{$0.visibleFrame.contains(NSPoint(x:box.midX,y:box.midY))} ?? screen
        let panel=WatchingPanel(contentRect:WatchingPanel.fit(box,display.visibleFrame),styleMask:[.borderless,.resizable,.nonactivatingPanel],backing:.buffered,defer:false)
        panel.level = .floating;panel.hidesOnDeactivate=false;panel.isReleasedWhenClosed=false
        panel.collectionBehavior=[.canJoinAllSpaces,.fullScreenAuxiliary,.ignoresCycle]
        panel.minSize=NSSize(width:320,height:180);panel.maxSize=NSSize(width:960,height:540)
        panel.contentAspectRatio=NSSize(width:16,height:9)
        panel.isOpaque=false;panel.backgroundColor = .clear
        watchPanel=panel;tool=0;renderer.preview = .zero
        hud.isHidden=true;preferredFramesPerSecond=24
        main.orderOut(nil);main.contentView=nil
        panel.contentView=self
        hover=WatchHover(self);addSubview(hover!)
        panel.orderFrontRegardless();resize()
        NotificationCenter.default.addObserver(panel,selector:#selector(WatchingPanel.rescue),name:NSApplication.didChangeScreenParametersNotification,object:nil)
    }
    func panelStudy(){
        let id=archive.id,begin=world.tick
        let stats=Measurements()
        localAccess(2)
        togglePanel()
        precondition(watchPanel?.canBecomeKey==false && window===watchPanel)
        precondition(WatchingPanel.fit(NSRect(x:30000,y:-30000,width:480,height:270),NSRect(x:0,y:0,width:800,height:600)).origin==NSPoint(x:320,y:0))
        command(10);measurements=stats
        print("panel ready",drawableSize);fflush(stdout)
        DispatchQueue.main.asyncAfter(deadline:.now()+1){[self] in captureOwnWindow("panel",movie:true)}
        DispatchQueue.main.asyncAfter(deadline:.now()+3){[self] in hover?.plate.isHidden=false}
        DispatchQueue.main.asyncAfter(deadline:.now()+7){[self] in hover?.plate.isHidden=true}
        DispatchQueue.main.asyncAfter(deadline:.now()+12){[self] in
            measurements=nil;stats.summarize("panel")
            let ticks=world.tick-begin
            print("panel ticks",ticks,"requests",archive.agentRequests ?? [])
            precondition(ticks>65 && ticks<150 && archive.id==id)
            watchPanel?.setContentSize(NSSize(width:640,height:360))
            togglePanel()
            precondition(watchPanel==nil && archive.id==id && world.tick-begin==ticks)
            print("restored",drawableSize)
            fflush(stdout)
        }
        DispatchQueue.main.asyncAfter(deadline:.now()+14){NSApp.terminate(nil)}
    }
}
