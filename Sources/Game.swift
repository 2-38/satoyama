import MetalKit
import UserNotifications

let panorama=overview

final class Game:MTKView,MTKViewDelegate {
    let renderer:Renderer
    let notices=Notices(), sound=Soundscape()
    var pending:Checkpoint?
    var store:Store
    var creation:Globe?,regionPreview:Region?,creatingAt:Double?
    var requestID=UUID(),regionMessage="",volcanic=false,reduceMotion=false
    var modelReady=false,nextProbe=0.0,probeTask:URLSessionTask?
    var useTalk=false,showTalk=false,watchTalk=false,scriptedConsultation=false
    var talkID=UUID(),talkTask:TalkHandle?,nextTalk=0.0
    var guidePage=0
    var guide=false {didSet {if !guide {renderer.compareLineage=nil}}}
    var genealogy:Selection?, watchBird=false
    var wildlifeID:Int?,census=false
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
    let chart=FamilyChart()
    let hud=Overlay(), info=NSTextField(labelWithString:""), note=NSTextField(labelWithString:"")
    let log=NSTextField(wrappingLabelWithString:""), controls=NSStackView(), top=NSStackView()
    let scrub=NSSlider(value:0,minValue:0,maxValue:1,target:nil,action:nil)
    var buttons=[Int:NSButton](), widths=[Int:NSLayoutConstraint](), heights=[Int:NSLayoutConstraint]()
    var guiScale:CGFloat=0
    var measurements:Measurements?
    let gate=DispatchSemaphore(value:3)
    init(_ gpu:Renderer,_ test:Bool){
        renderer=gpu; testing=test
        useTalk = !test && (UserDefaults.standard.object(forKey:"satoyama-local-chat") as? Bool ?? true)
        let folder=FileManager.default.urls(for:.applicationSupportDirectory,in:.userDomainMask)[0].appendingPathComponent("Satoyama")
        store=Store(url:folder.appendingPathComponent(UserDefaults.standard.string(forKey:"currentSlot") ?? "world.plist"))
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
        renderer.region(archive.region,archive.origin);renderer.camera=defaultCamera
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
                widths[j]?.constant=(j==21 ? 94:j==6 || j==8 || j==10 ? 78:56)*guiScale
                heights[j]?.constant=32*guiScale
            }
        }
        hud.frame=bounds
        let k=max(0.5,min(1.24,(bounds.height-220)/470))
        chart.frame=NSRect(x:bounds.width-420*k-18,y:bounds.height-470*k-92,width:420*k,height:470*k)
        chart.bounds=NSRect(x:0,y:0,width:420,height:470)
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
        chart.game=self;panel(chart);chart.isHidden=true
        for label in [info,note,log] {
            panel(label);label.font=NSFont.monospacedDigitSystemFont(ofSize:13,weight:.medium)
            label.textColor = .white;label.alignment = .center
        }
        for bar in [controls,top] {
            panel(bar);bar.orientation = .horizontal;bar.alignment = .centerY;bar.spacing=2
            bar.edgeInsets=NSEdgeInsets(top:4,left:9,bottom:4,right:9)
        }
        for (j,title) in ["鑑賞","ごはん","水","解体","隕石","天候","一時停止","×1","過去再生","全景","橋のそば","履歴","通知","音","保存","隠す H","世界"].enumerated(){
            let b=NSButton(title:title,target:self,action:#selector(choose(_:)))
            b.isBordered=false;b.font=NSFont.systemFont(ofSize:13,weight:.medium); b.contentTintColor = .white
            b.tag=j;buttons[j]=b
            widths[j]=b.widthAnchor.constraint(equalToConstant:56);widths[j]?.isActive=true
            heights[j]=b.heightAnchor.constraint(equalToConstant:32);heights[j]?.isActive=true
            (j<11 ? controls:top).addArrangedSubview(b)
        }
        let toggle=NSButton(title:talkTitle,target:self,action:#selector(choose(_:)))
        toggle.tag=21;toggle.isBordered=false;toggle.contentTintColor = .white
        toggle.toolTip="端末内限定　C 入切　A 会話　D 追跡　農村から相談を始めます"
        buttons[21]=toggle
        widths[21]=toggle.widthAnchor.constraint(equalToConstant:94);widths[21]?.isActive=true
        heights[21]=toggle.heightAnchor.constraint(equalToConstant:32);heights[21]?.isActive=true
        top.addArrangedSubview(toggle)
        scrub.target=self;scrub.action=#selector(seek);scrub.isContinuous=true
        hud.addSubview(scrub)
        guiScale=0;refresh();resize()
    }
    @objc func choose(_ sender:NSButton){ command(sender.tag);window?.makeFirstResponder(self) }
    func command(_ j:Int){
        if renderer.underground.mode != 0 && (1...4).contains(j) {say("地上に戻ってから操作してください");return}
        if j==9 || j==10 {renderer.underground.mode=0}
        if j<=4 || [8,9,10,11,17,18,19,20].contains(j) {if j != 20 {wildlifeID=nil};genealogy=nil;showTalk=false;watchTalk=false;guide=false;watchBird=false}
        switch j {
        case 0...4:
            if replay==nil { tool=j;follow=nil;renderer.preview = .zero }
            if tool>0 { say(actions[tool]+"　場所をクリック　Esc で解除") }
        case 5: if replay==nil { archive.inject(5,.zero) }
        case 6: frozen.toggle()
        case 7: speed=(speed+1)%rates.count
        case 8:
            stopTalk()
            if replay==nil {
                save();replay=archive.past(archive.migration?.world.tick ?? ((archive.snapshots.first?.world.tick ?? 0) <= 600 ? 0:archive.snapshots.first!.world.tick)); speed=2; follow=nil;tool=0;renderer.preview = .zero
                say("過去を再生中　現在の世界は停止しています")
            } else { replay=nil;speed=0;say("現在に戻りました") }
            frozen=false;carry=0;previous=world;resize()
        case 9: follow=nil; renderer.camera=defaultCamera
        case 10: follow=nil;renderer.camera=Camera()
        case 11: journal.toggle()
        case 12: if !testing { notices.settings(buttons[12]!) }
        case 13: sound.muted.toggle()
        case 14: if replay==nil { save(true) } else { say("過去再生中は保存しません") }
        case 21:toggleTalk()
        case 16:slots(buttons[16]!)
        case 17,18:
            tool=0;follow=nil;wildlifeID=nil;renderer.preview = .zero
            renderer.underground.mode=j-16;renderer.camera=renderer.underground.camera
        case 19:census.toggle()
        case 20:
            let animals=world.ecology.animals
            if !animals.isEmpty {
                let index=animals.firstIndex{$0.id==wildlifeID} ?? -1
                wildlifeID=animals[(index+1)%animals.count].id;follow=nil;renderer.camera.radius=4
            }
        case 15: hudHidden.toggle();hud.isHidden=hudHidden;renderer.showScale = !hudHidden;tool=0;renderer.preview = .zero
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
        chart.isHidden=creation != nil || genealogy?.group != 0;chart.needsDisplay=true
        top.isHidden=creation != nil;controls.isHidden=creation != nil
        if let g=creation {
            log.isHidden=true;scrub.isHidden=true;note.isHidden=false
            info.stringValue=String(format:"%.5f°, %.5f°　幅 %.1f km　種 %llu\n%@",g.lat,g.lon,g.width,g.seed,regionMessage)
            note.stringValue=creatingAt != nil ? "世界を生成中　空白キーでスキップ":"1 広島　2 函館　3 火山"+(volcanic ? "有":"無")+"　4 軽減"+(reduceMotion ? "有":"無")+"　E 座標　Z 寄る　± 範囲　↵ 作成　Esc 戻る"
            return
        }
        let stamp=String(format:"%02d:%02d",Int(w.hour),Int(w.hour*60)%60)
        info.stringValue="\(replay==nil ? "現在":"過去")　時代 〈\(eras[w.era])〉　\(w.day)日目 \(stamp)　\(w.rain ? "雨":"晴")\n人口 \(w.population)人　定員 \(w.housing)人　 食料 \(Int(w.food))　 水 \(Int(w.water))　 技術 \(Int(w.tech))"
        buttons[21]?.title=talkTitle;buttons[21]?.isEnabled=replay==nil
        buttons[6]?.title=frozen ? "再開":"一時停止"
        buttons[7]?.title="×\(Int(rates[speed]))"
        buttons[8]?.title=replay==nil ? "過去再生":"現在へ"
        buttons[13]?.title=sound.muted ? "消音":"音あり"
        for j in 0...4 { buttons[j]?.contentTintColor=j==tool ? .systemYellow:.white }
        scrub.isHidden=replay==nil
        scrub.minValue=Double(archive.migration?.world.tick ?? 0);scrub.maxValue=Double(max(archive.world.tick,1));scrub.doubleValue=Double(w.tick)
        log.isHidden = !journal
        log.stringValue="\nできごと\n\n"+archive.history.filter{$0.tick<=w.tick}.suffix(12).reversed().map{ e in
            "\((e.tick+800)/2400+1)日目　"+e.title
        }.joined(separator:"\n")
        if census {
            let regional=w.community.values.filter{$0>0.072}.count
            log.isHidden=false
            let eco=w.ecology
            log.stringValue="\n生き物　地域個体群 \(regional)種\n"+Species.allCases.map{ s in
                s.name+"　"+String(eco.animals.filter{$0.species==s}.count)
            }.joined(separator:"\n")+"\n出生 \(eco.count.births)　捕食 \(eco.count.caught)\n餓死 \(eco.count.starved)　老衰 \(eco.count.aged)\n草 \(Int(eco.grass))　水生餌 \(Int(eco.plankton))"
        }
        if let s=genealogy {log.isHidden=s.group==0;log.stringValue="\n"+s.text(w)}
        if guide {log.isHidden=false;log.stringValue=fieldGuide(w)}
        if showTalk {log.isHidden=false;log.stringValue=conversation(w)}
        var msg=CACurrentMediaTime()<until ? status:""
        if let j=follow,j<w.people.count {
            let a=w.people[j]
            let who=w.resident(a).map{"\($0.name) #\($0.id+1)"} ?? ((a.species==1 ? "犬":"猫")+" #"+String(a.pet?.id ?? 0))
            msg="追跡　\(who)　\(a.intent)　空腹 \(Int(a.hunger*100))%　渇き \(Int(a.thirst*100))%"
        }
        if let id=wildlifeID,let a=w.ecology.animals.first(where:{$0.id==id}) {
            msg="\(a.species.name) #\(id)　\(a.state)　生後 \((w.tick-a.born)/80)日　親 \(a.mother)・\(a.father)"
        }
        if let s=genealogy,s.group==0,follow==nil {msg="家系記録 #\(s.id+1)　追跡なし"}
        if renderer.underground.mode != 0 {msg=renderer.underground.label+"　W 浸透"}
        if watchBird {msg=Watch.title(w)}
        if stats { msg=String(format:"%.1f fps　%d × %d",measured,Int(drawableSize.width),Int(drawableSize.height)) }
        if readonly { msg="保存データの競合または読込エラー　上書きを停止しました" }
        note.stringValue=msg;note.isHidden=msg.isEmpty
    }
    func finishCheckpoint(_ wait:Bool){
        guard let pending else {return}
        do { if try pending.finish(&archive,wait) {self.pending=nil} }
        catch {self.pending=nil;readonly=true;say("他の保存があるため上書きを停止しました",20)}
    }
    func save(_ explicit:Bool=false) {
        finishCheckpoint(true)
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
        if let g=creation,let start=creatingAt {
            renderer.descend(g,Float(now-start))
            if now-start>=10 {finishCreation()}
        }
        if creation==nil {advance(dt);consider(now)}
        if replay==nil && !testing && creation==nil {
            if now-drainedAt>6 {
                let news=archive.drain(notices.categories)
                if let e=news.last { say((news.count>1 ? "\(news.count)件　":"")+e.title) }
                notices.send(news,archive.id);drainedAt=now
            }
            finishCheckpoint(false)
            if now-savedAt>20 && pending==nil && !readonly {
                pending=Checkpoint(archive,store);savedAt=now
            }
        }
        if now-hudAt>0.15 {
            refresh();hudAt=now
            if !testing { sound.update(world,renderer.camera.center,creation==nil ? 1:smooth(0.23,0.89,renderer.transition)) }
        }
        if now-timer>=1 { measured=Double(frames)/(now-timer);timer=now;frames=0 }
        let t=Float(carry)
        let w=world.interpolated(from:previous,t)
        renderer.fraction=t
        if let s=genealogy,s.group != 2 {follow=w.people.firstIndex{s.group==1 ? $0.pet?.id==s.id:$0.identity==s.id}}
        if watchTalk {renderer.camera=followConversation(w,renderer.camera,Float(dt))}
        if watchBird {renderer.camera=Watch.view(w,w.seconds+(t-1)*0.1)}
        if let id=wildlifeID,let a=w.ecology.animals.first(where:{$0.id==id}) {
            if a.species == .butterfly {renderer.camera.center=a.focus(w.seconds+(t-1)*0.1)}
            renderer.camera.center+=(a.focus(w.seconds+(t-1)*0.1)-renderer.camera.center)*min(1,Float(dt)*8)
        }
        if let j=follow,j<w.people.count {
            let target=pos(w.people[j].p)+up*(w.resident(w.people[j])?.stature(w.tick) ?? 0.39)
            renderer.camera.center+=(target-renderer.camera.center)*min(1,Float(dt)*9)
        }
        if renderer.underground.mode != 0 {renderer.camera=renderer.underground.camera; if renderer.showWater && renderer.underground.mode==1 {renderer.camera.radius=27;renderer.camera.center.x=4}}
        guard let drawable=currentDrawable else { return }
        gate.wait()
        let orbit=renderer.camera
        if follow != nil {renderer.camera=orbit.unobstructed(w)}
        let cmd=renderer.draw(w,drawable.texture)
        renderer.camera=orbit
        cmd.addCompletedHandler{ [gate] _ in gate.signal() }
        measurements?.sample(cmd,drawable)
        cmd.present(drawable);cmd.commit();frames+=1
    }
}
