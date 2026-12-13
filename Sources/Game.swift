import MetalKit
import UserNotifications

let panorama=Camera(center:V(0,4,0),yaw:-0.18,pitch:0.93,radius:78)

final class Game:MTKView,MTKViewDelegate {
    let renderer:Renderer
    let notices=Notices(), sound=Soundscape()
    let store:Store
    var archive:Archive
    var replay:Playback?
    var world:World { replay?.world ?? archive.world }
    var speed=0,frozen=false,hudHidden=false,tool=0,follow:Int?
    let rates:[Double]=[1,4,16,48,120]
    var previous=World()
    var last=0.0, carry=0.0, savedAt=0.0, drainedAt=0.0, hudAt=0.0, timer=0.0
    var status="",until=0.0, journal=false, stats=false, measured=0.0
    var frames=0, dragged=false
    var cursor=NSPoint.zero
    var readonly=false, testing=false
    let hud=Overlay(), info=NSTextField(labelWithString:""), note=NSTextField(labelWithString:"")
    let log=NSTextField(wrappingLabelWithString:""), controls=NSStackView(), top=NSStackView()
    let scrub=NSSlider(value:0,minValue:0,maxValue:1,target:nil,action:nil)
    var buttons=[Int:NSButton](), widths=[Int:NSLayoutConstraint](), heights=[Int:NSLayoutConstraint]()
    var guiScale:CGFloat=0
    var measurements:Measurements?
    let gate=DispatchSemaphore(value:3)
    init(_ gpu:Renderer,_ test:Bool){
        renderer=gpu; testing=test
        let folder=FileManager.default.urls(for:.applicationSupportDirectory,in:.userDomainMask)[0].appendingPathComponent("Satoyama")
        store=Store(url:folder.appendingPathComponent("world.plist"))
        archive=Archive()
        if !test && FileManager.default.fileExists(atPath:store.url.path) {
            do { archive=try store.load() } catch { readonly=true }
        }
        previous=archive.world
        super.init(frame:NSRect(x:0,y:0,width:1440,height:810),device:gpu.device)
        wantsLayer=true
        preferredFramesPerSecond=60
        colorPixelFormat = .bgra8Unorm
        autoResizeDrawable=false
        delegate=self
        buildHUD()
        if !test {
            sound.start()
            if readonly { say("保存を読み込めません。上書きを停止しました",60) }
            else if archive.generation>0 {
                let recent=archive.history.suffix(2).map{$0.title}.joined(separator:" ・ ")
                say("前回の続き　"+recent,7)
            } else { say("ドラッグで旋回　右ドラッグで移動　スクロールで拡大　個体をクリックで追跡",9) }
        }
    }
    required init(coder:NSCoder){ fatalError() }
    override var acceptsFirstResponder:Bool { true }
    override func viewDidMoveToWindow(){ super.viewDidMoveToWindow();window?.acceptsMouseMovedEvents=true;resize() }
    override func layout(){ super.layout();resize() }
    func resize(){
        let scale=window?.backingScaleFactor ?? 2
        let ratio=min(scale,3840/max(bounds.width,1),2160/max(bounds.height,1))
        drawableSize=CGSize(width:Int(bounds.width*ratio),height:Int(bounds.height*ratio))
        let scaleUI=max(1,min(1.42,(bounds.width/1240*10).rounded()/10))
        if guiScale != scaleUI {
            guiScale=scaleUI
            let font=NSFont.monospacedDigitSystemFont(ofSize:13*guiScale,weight:.medium)
            for label in [info,note] { label.font=font }
            for (j,b) in buttons {
                b.font=NSFont.systemFont(ofSize:13*guiScale,weight:.medium)
                widths[j]?.constant=(j==6 || j==8 || j==10 ? 78:56)*guiScale
                heights[j]?.constant=32*guiScale
            }
        }
        hud.frame=bounds
        info.frame=NSRect(x:20,y:bounds.height-20-44*guiScale,width:450*guiScale,height:44*guiScale)
        top.frame=NSRect(x:bounds.width-top.fittingSize.width-18,y:bounds.height-20-44*guiScale,width:top.fittingSize.width,height:44*guiScale)
        let w=controls.fittingSize.width
        controls.frame=NSRect(x:(bounds.width-w)*0.5,y:18,width:w,height:42*guiScale)
        note.frame=NSRect(x:(bounds.width-630*guiScale)*0.5,y:(replay==nil ? 70:110)*guiScale,width:630*guiScale,height:26*guiScale)
        scrub.frame=NSRect(x:bounds.width*0.2,y:70*guiScale,width:bounds.width*0.6,height:27*guiScale)
        log.frame=NSRect(x:bounds.width-372,y:bounds.height-410,width:350,height:330)
    }
    func panel(_ view:NSView) {
        view.wantsLayer=true;view.layer?.backgroundColor=NSColor(calibratedWhite:0.045,alpha:0.75).cgColor
        view.layer?.cornerRadius=10
        hud.addSubview(view)
    }
    func buildHUD(){
        addSubview(hud)
        for label in [info,note,log] {
            panel(label);label.font=NSFont.monospacedDigitSystemFont(ofSize:13,weight:.medium)
            label.textColor = .white;label.alignment = .center
        }
        for bar in [controls,top] {
            panel(bar);bar.orientation = .horizontal;bar.alignment = .centerY;bar.spacing=2
            bar.edgeInsets=NSEdgeInsets(top:4,left:9,bottom:4,right:9)
        }
        for (j,title) in ["鑑賞","ごはん","水","解体","隕石","天候","一時停止","×1","過去再生","全景","初期視点","履歴","通知","音","保存","隠す H"].enumerated(){
            let b=NSButton(title:title,target:self,action:#selector(choose(_:)))
            b.isBordered=false;b.font=NSFont.systemFont(ofSize:13,weight:.medium); b.contentTintColor = .white
            b.tag=j;buttons[j]=b
            widths[j]=b.widthAnchor.constraint(equalToConstant:56);widths[j]?.isActive=true
            heights[j]=b.heightAnchor.constraint(equalToConstant:32);heights[j]?.isActive=true
            (j<11 ? controls:top).addArrangedSubview(b)
        }
        scrub.target=self;scrub.action=#selector(seek);scrub.isContinuous=true
        hud.addSubview(scrub)
        guiScale=0;refresh();resize()
    }
    @objc func choose(_ sender:NSButton){ command(sender.tag);window?.makeFirstResponder(self) }
    func command(_ j:Int){
        switch j {
        case 0...4:
            if replay==nil { tool=j;follow=nil;renderer.preview = .zero }
            if tool>0 { say(actions[tool]+"　場所をクリック　Esc で解除") }
        case 5: if replay==nil { archive.inject(5,.zero) }
        case 6: frozen.toggle()
        case 7: speed=(speed+1)%rates.count
        case 8:
            if replay==nil {
                replay=archive.past(0); speed=2; follow=nil;tool=0;renderer.preview = .zero
                say("過去を再生中　現在の世界は停止しています")
            } else { replay=nil;speed=0;say("現在に戻りました") }
            frozen=false;carry=0;previous=world;resize()
        case 9: follow=nil; renderer.camera=panorama
        case 10: follow=nil;renderer.camera=Camera()
        case 11: journal.toggle()
        case 12: if !testing { notices.settings(buttons[12]!) }
        case 13: sound.muted.toggle()
        case 14: if replay==nil { save(true) } else { say("過去再生中は保存しません") }
        case 15: hudHidden.toggle();hud.isHidden=hudHidden;tool=0;renderer.preview = .zero
        default: break
        }
        refresh()
    }
    @objc func seek(){
        guard replay != nil else { return }
        replay=archive.past(Int(scrub.doubleValue));previous=world;carry=0
        refresh()
    }
    func say(_ message:String,_ seconds:Double=3){ status=message; until=CACurrentMediaTime()+seconds }
    func refresh(){
        if hudHidden { return }
        let w=world
        let stamp=String(format:"%02d:%02d",Int(w.hour),Int(w.hour*60)%60)
        info.stringValue="\(replay==nil ? "現在":"過去")　時代 〈\(eras[w.era])〉　\(w.day)日目 \(stamp)　\(w.rain ? "雨":"晴")\n人口 \(w.population)人　定員 \(w.housing)人　 食料 \(Int(w.food))　 水 \(Int(w.water))　 技術 \(Int(w.tech))"
        buttons[6]?.title=frozen ? "再開":"一時停止"
        buttons[7]?.title="×\(Int(rates[speed]))"
        buttons[8]?.title=replay==nil ? "過去再生":"現在へ"
        buttons[13]?.title=sound.muted ? "消音":"音あり"
        for j in 0...4 { buttons[j]?.contentTintColor=j==tool ? .systemYellow:.white }
        scrub.isHidden=replay==nil
        scrub.maxValue=Double(max(archive.world.tick,1));scrub.doubleValue=Double(w.tick)
        log.isHidden = !journal
        log.stringValue="\nできごと\n\n"+archive.history.filter{$0.tick<=w.tick}.suffix(12).reversed().map{ e in
            "\((e.tick+800)/2400+1)日目　"+e.title
        }.joined(separator:"\n")
        var msg=CACurrentMediaTime()<until ? status:""
        if let j=follow,j<w.people.count {
            let a=w.people[j]
            msg="\(["住人","犬","猫"][a.species]) \(j+1)　\(a.intent)　空腹 \(Int(a.hunger*100))%　渇き \(Int(a.thirst*100))%"
        }
        if stats { msg=String(format:"%.1f fps　%d × %d",measured,Int(drawableSize.width),Int(drawableSize.height)) }
        if readonly { msg="保存データの競合または読込エラー　上書きを停止しました" }
        note.stringValue=msg;note.isHidden=msg.isEmpty
    }
    func save(_ explicit:Bool=false) {
        guard !testing,!readonly,replay==nil else { return }
        do { try store.save(&archive); if explicit { say("保存しました") } }
        catch { readonly=true; refresh() }
    }
    func advance(_ dt:Double){
        guard !frozen else { return }
        carry+=dt*10*rates[speed]
        let steps=Int(carry);carry-=Double(steps)
        for _ in 0..<steps {
            previous=world
            if replay != nil {
                if previous.tick>=archive.world.tick { frozen=true;break }
                replay!.seek(previous.tick+1,archive.commands)
            } else { archive.forward() }
        }
    }
    func mtkView(_ view:MTKView,drawableSizeWillChange size:CGSize){}
    func draw(in view:MTKView){
        let now=CACurrentMediaTime()
        let dt=last==0 ? 0:min(0.15,now-last);last=now
        advance(dt)
        if replay==nil && !testing {
            if now-drainedAt>6 {
                let news=archive.drain(notices.categories)
                if let e=news.last { say((news.count>1 ? "\(news.count)件　":"")+e.title) }
                notices.send(news,archive.id);drainedAt=now
            }
            if now-savedAt>20 { save();savedAt=now }
        }
        if now-hudAt>0.15 {
            refresh();hudAt=now
            if !testing { sound.update(world,renderer.camera.center) }
        }
        if now-timer>=1 { measured=Double(frames)/(now-timer);timer=now;frames=0 }
        let t=Float(carry)
        let w=world.interpolated(from:previous,t)
        renderer.fraction=t
        if let j=follow,j<w.people.count {
            let target=pos(w.people[j].p)+up*(w.people[j].species==0 ? 0.95:0.39)
            renderer.camera.center+=(target-renderer.camera.center)*min(1,Float(dt)*9)
        }
        guard let drawable=currentDrawable else { return }
        gate.wait()
        let cmd=renderer.draw(w,drawable.texture)
        cmd.addCompletedHandler{ [gate] _ in gate.signal() }
        measurements?.sample(cmd,drawable)
        cmd.present(drawable);cmd.commit();frames+=1
    }
}
