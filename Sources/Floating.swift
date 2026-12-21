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
    let plate=GlassIsland(interactive:true)
    let bar=NSStackView()
    weak var game:Game?
    private(set) var pauseButton:NSButton?
    init(_ game:Game) {
        self.game=game
        super.init(frame:game.bounds)
        autoresizingMask=[.width,.height]
        bar.orientation = .horizontal
        bar.spacing = 4
        bar.edgeInsets=NSEdgeInsets(top:5,left:8,bottom:5,right:8)
        bar.setAccessibilityLabel("小窓の操作")
        plate.body.addSubview(bar)
        applyMaterial()
        addSubview(plate)
        for (id,symbol,title) in [(9,"mountain.2","全景"),(42,"person.crop.circle","住民を追跡"),(20,"pawprint","動物を追跡"),(6,game.frozen ? "play.fill":"pause.fill","一時停止・再開"),(35,"arrow.up.left.and.arrow.down.right","本画面へ")] {
            let b=NSButton(title:"",target:self,action:#selector(action(_:)))
            b.tag=id
            VillageControl.prepare(b,label:title,icon:symbol,title:id==35 ? "戻す":"")
            VillageControl.size(b,1)
            if id==6 {pauseButton=b}
            b.widthAnchor.constraint(equalToConstant:id==35 ? 75:32).isActive=true
            b.heightAnchor.constraint(equalToConstant:32).isActive=true
            bar.addArrangedSubview(b)
        }
        plate.isHidden=true
        addTrackingArea(NSTrackingArea(rect:.zero,options:[.activeAlways,.inVisibleRect,.mouseEnteredAndExited],owner:self,userInfo:nil))
    }
    required init(coder:NSCoder){fatalError()}
    func syncState() {
        guard let game,let b=pauseButton else {return}
        let symbol=game.frozen ? "play.fill":"pause.fill"
        let title=game.frozen ? "再開":"一時停止"
        b.toolTip=title
        b.setAccessibilityLabel(title)
        b.image=NSImage(systemSymbolName:symbol,accessibilityDescription:title)
    }
    func applyMaterial(opaque:Bool=false,contrast:Bool=false){
        let ws=NSWorkspace.shared
        plate.material(opaque:opaque || ws.accessibilityDisplayShouldReduceTransparency,
                       contrast:contrast || ws.accessibilityDisplayShouldIncreaseContrast,
                       reducedMotion:game?.reduceMotion == true)
    }
    override func layout() {
        super.layout()
        let size=bar.fittingSize
        plate.fit(NSRect(x:bounds.maxX-size.width-12,y:bounds.maxY-size.height-12,
                         width:size.width,height:size.height),radius:size.height/2)
        bar.frame=plate.body.bounds
    }
    override func mouseEntered(with event:NSEvent){syncState();plate.isHidden=false}
    override func mouseExited(with event:NSEvent){plate.isHidden=true}
    override func acceptsFirstMouse(for event:NSEvent?)->Bool {true}
    override func mouseDown(with event:NSEvent){
        let p=convert(event.locationInWindow,from:nil)
        let edge:CGFloat=10
        if p.x<edge || p.x>bounds.width-edge || p.y<edge || p.y>bounds.height-edge {
            super.mouseDown(with:event)
            return
        }
        window?.performDrag(with:event)
    }
    override func mouseUp(with event:NSEvent){}
    override func scrollWheel(with event:NSEvent){
        guard let game else {return}
        let scale:Float=event.hasPreciseScrollingDeltas ? 0.008:0.085
        let damp:Float = !event.momentumPhase.isEmpty ? 0.35:1
        let sign:Float=game.invertZoom ? 1:-1
        game.zoomGarden(exp(sign*Float(event.scrollingDeltaY)*scale*damp))
    }
    override func magnify(with event:NSEvent) {
        game?.zoomGarden(exp(-Float(event.magnification)))
    }
    override func rightMouseDragged(with event:NSEvent){}
    @objc func action(_ sender:NSButton){
        guard let game else {return}
        game.command(sender.tag)
        syncState()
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
        viewpointTour.stop(keepResume:true)
        clearTourVisualTransition()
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
        let input=NSWindow(contentRect:NSRect(x:60,y:60,width:240,height:70),styleMask:[.titled],backing:.buffered,defer:false)
        let field=NSTextField(string:"小窓の試験")
        input.contentView=field;input.makeKeyAndOrderFront(nil);input.makeFirstResponder(field)
        let prior=input.firstResponder
        print("test editor key",input.isKeyWindow)
        localAccess(2)
        togglePanel()
        print("editor retained",input.isKeyWindow,input.firstResponder===prior)
        Study.require(input.firstResponder===prior && watchPanel?.isKeyWindow==false)
        Study.require(watchPanel?.canBecomeKey==false && window===watchPanel)
        Study.require(WatchingPanel.fit(NSRect(x:30000,y:-30000,width:480,height:270),NSRect(x:0,y:0,width:800,height:600)).origin==NSPoint(x:320,y:0))
        command(10);measurements=stats
        print("panel ready",drawableSize);fflush(stdout)
        DispatchQueue.main.asyncAfter(deadline:.now()+1){[self] in captureOwnWindow("panel",movie:true)}
        DispatchQueue.main.asyncAfter(deadline:.now()+3){[self] in hover?.plate.isHidden=false}
        DispatchQueue.main.asyncAfter(deadline:.now()+7){[self] in hover?.plate.isHidden=true}
        DispatchQueue.main.asyncAfter(deadline:.now()+12){[self] in
            measurements=nil;stats.summarize("panel")
            let ticks=world.tick-begin
            print("panel ticks",ticks,"requests",archive.agentRequests ?? [])
            Study.require(ticks>65 && ticks<150 && archive.id==id)
            print("after MCP",input.isKeyWindow,input.firstResponder===prior)
            Study.require(input.firstResponder===prior)
            input.orderOut(nil)
            watchPanel?.setContentSize(NSSize(width:640,height:360))
            print("resized",watchPanel!.frame)
            togglePanel()
            Study.require(watchPanel==nil && archive.id==id && world.tick-begin==ticks)
            print("restored",drawableSize)
            fflush(stdout)
        }
        DispatchQueue.main.asyncAfter(deadline:.now()+14){NSApp.terminate(nil)}
    }
    func visitorStudy(){
        guard testing else {return}
        visitor=true;frozen=true
        for _ in 0..<6000 {
            archive.forward()
            if world.people.contains(where:{$0.species != 0 && $0.thirst>0.60 && $0.actorKey != nil && abs($0.p.x)<25}) {break}
        }
        previous=world
        command(10)
        togglePanel()
        localAccess(3)
        Study.require(agentMode==3)
        buttons[28]?.title="試験用"
        print("visitor",archive.id.uuidString,world.tick,getpid(),Date());fflush(stdout)
        DispatchQueue.main.asyncAfter(deadline:.now()+600){[self] in
            localAccess(0);NSApp.terminate(nil)
        }
    }

}
