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
        bar.wantsLayer=true;bar.layer?.cornerRadius=18
        bar.layer?.backgroundColor=NSColor.black.withAlphaComponent(0.68).cgColor
        addSubview(plate)
        for (id,symbol,title) in [(9,"mountain.2","全景"),(20,"pawprint","動物を追跡"),(6,"pause.fill","一時停止・再開"),(35,"arrow.up.left.and.arrow.down.right","本画面へ"),(36,"xmark","里山を終了")] {
            let b=NSButton(image:NSImage(systemSymbolName:symbol,accessibilityDescription:title)!,target:self,action:#selector(action(_:)))
            b.isBordered=false;b.tag=id;b.toolTip=title
            b.contentTintColor = .white
            if id>=35 {
                b.title=id==35 ? "戻す":"終了"
                b.imagePosition = .imageLeading
            }
            b.widthAnchor.constraint(equalToConstant:id>=35 ? 68:30).isActive=true
            b.heightAnchor.constraint(equalToConstant:30).isActive=true
            bar.addArrangedSubview(b)
        }
        plate.isHidden=true
        addTrackingArea(NSTrackingArea(rect:.zero,options:[.activeAlways,.inVisibleRect,.mouseEnteredAndExited],owner:self,userInfo:nil))
    }
    required init(coder:NSCoder){fatalError()}
    override func layout(){super.layout();plate.frame=NSRect(x:bounds.width-285,y:bounds.height-50,width:273,height:38)}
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
