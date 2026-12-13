import MetalKit
import UserNotifications

let panorama=overview

final class Game:MTKView,MTKViewDelegate {
    var visitor=false
    var stillUI=false
    var watchPanel:WatchingPanel?,hover:WatchHover?
    var agentSocket:AgentSocket?
    var agentMode=0
    let agentModes=["切","観察のみ","観察と世話","全操作（破壊を含む）"]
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
    private var followLift:Float=0
    var speed=0,frozen=false,hudHidden=false,tool=0,follow:Int?
    let rates:[Double]=[1,4,16,48,120]
    var previous=World()
    var last=0.0, carry=0.0, savedAt=0.0, drainedAt=0.0, hudAt=0.0, timer=0.0
    var status="",until=0.0, journal=false, stats=false, measured=0.0
    var frames=0, dragged=false
    var cursor=NSPoint.zero
    let sceneryFeed=SceneryFeed()
    var readonly=false, testing=false
    var plates=[(NSView,NSGlassEffectView)]()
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
            if !readonly {sceneryFeed.publish(archive)}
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
        let ratio=min(scale,watchPanel==nil ? 2:960/max(1,bounds.width),3840/max(bounds.width,1),2160/max(bounds.height,1))
        drawableSize=CGSize(width:Int(bounds.width*ratio),height:Int(bounds.height*ratio))
        let scaleUI=max(1,min(1.42,(bounds.width/1240*10).rounded()/10))
        if guiScale != scaleUI || (bounds.width<1020) != (info.font?.pointSize==11) {
            guiScale=scaleUI
            let font=NSFont.monospacedDigitSystemFont(ofSize:13*guiScale,weight:.medium)
            info.font=NSFont.monospacedDigitSystemFont(ofSize:bounds.width<1020 ? 11:13*guiScale,weight:.medium)
            note.font=font
            for (j,b) in buttons {
                b.font=NSFont.systemFont(ofSize:13*guiScale,weight:.medium)
                widths[j]?.constant=(j==28 ? 102:j==21 ? 104:j>10 ? 32:j==8 ? 80:j==6 ? 48:57)*guiScale
                heights[j]?.constant=32*guiScale
            }
        }
        hud.frame=bounds
        let k=max(0.5,min(1.24,(bounds.height-220)/470))
        chart.frame=NSRect(x:bounds.width-420*k-18,y:bounds.height-470*k-92,width:420*k,height:470*k)
        chart.bounds=NSRect(x:0,y:0,width:420,height:470)
        info.frame=NSRect(x:20,y:bounds.height-20-44*guiScale,width:min(450*guiScale,bounds.width-top.fittingSize.width-52),height:44*guiScale)
        top.frame=NSRect(x:bounds.width-top.fittingSize.width-18,y:bounds.height-20-44*guiScale,width:top.fittingSize.width,height:44*guiScale)
        let w=controls.fittingSize.width
        controls.frame=NSRect(x:(bounds.width-w)*0.5,y:18,width:w,height:42*guiScale)
        note.frame=NSRect(x:(bounds.width-630*guiScale)*0.5,y:(replay==nil ? 70:110)*guiScale,width:630*guiScale,height:26*guiScale)
        scrub.frame=NSRect(x:bounds.width*0.2,y:70*guiScale,width:bounds.width*0.6,height:27*guiScale)
        log.frame=NSRect(x:bounds.width-372,y:bounds.height-425,width:350,height:330)
        alignGlass()
    }
    func alignGlass(){
        for (view,plate) in plates {
            if view===log && !log.isHidden {
                let height=min(bounds.height-200,max(72,log.cell!.cellSize(forBounds:NSRect(x:0,y:0,width:350,height:2000)).height+18))
                let frame=NSRect(x:bounds.width-372,y:bounds.height-95-height,width:350,height:height)
                if log.frame != frame {log.frame=frame}
            }
            plate.isHidden=view.isHidden
            if plate.frame != view.frame {plate.frame=view.frame}
        }
    }
    func panel(_ view:NSView) {
        let plate=NSGlassEffectView()
        plate.appearance=NSAppearance(named:.darkAqua)
        plate.cornerRadius=view===note ? 13:20
        plate.tintColor=NSColor.black.withAlphaComponent(view===log || view===chart ? 0.62:0.43)
        let shade=NSView()
        shade.wantsLayer=true
        shade.layer?.backgroundColor=NSColor.black.withAlphaComponent(view===log ? 0.38:0.23).cgColor
        shade.layer?.cornerRadius=plate.cornerRadius
        plate.contentView=shade
        hud.addSubview(plate)
        hud.addSubview(view)
        plates.append((view,plate))
    }
    func buildHUD(){
        addSubview(hud)
        reduceMotion=NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        hud.appearance=NSAppearance(named:.darkAqua)
        chart.game=self;panel(chart);chart.isHidden=true
        for label in [info,note,log] {
            panel(label);label.font=NSFont.monospacedDigitSystemFont(ofSize:13,weight:.medium)
            label.textColor = .labelColor;label.alignment = .center
        }
        for bar in [controls,top] {
            panel(bar);bar.orientation = .horizontal;bar.alignment = .centerY;bar.spacing=2
            bar.edgeInsets=NSEdgeInsets(top:4,left:9,bottom:4,right:9)
        }
        for (j,title) in ["鑑賞","ごはん","水","解体","隕石","天候","一時停止","×1","過去再生","全景","橋のそば","履歴","通知","音","保存","隠す H","世界"].enumerated(){
            let b=NSButton(title:title,target:self,action:#selector(choose(_:)))
            b.isBordered=false;b.font=NSFont.systemFont(ofSize:13,weight:.medium); b.contentTintColor = .white
            b.tag=j;b.toolTip=title;buttons[j]=b
            widths[j]=b.widthAnchor.constraint(equalToConstant:56);widths[j]?.isActive=true
            heights[j]=b.heightAnchor.constraint(equalToConstant:32);heights[j]?.isActive=true
            (j<11 ? controls:top).addArrangedSubview(b)
        }
        for j in [4,5,8] {controls.setCustomSpacing(13,after:buttons[j]!)}
        let toggle=NSButton(title:talkTitle,target:self,action:#selector(choose(_:)))
        toggle.tag=21;toggle.isBordered=false;toggle.contentTintColor = .white
        toggle.toolTip="端末内限定　C 入切　A 会話　D 追跡　農村から相談を始めます"
        buttons[21]=toggle
        widths[21]=toggle.widthAnchor.constraint(equalToConstant:94);widths[21]?.isActive=true
        heights[21]=toggle.heightAnchor.constraint(equalToConstant:32);heights[21]?.isActive=true
        top.addArrangedSubview(toggle)
        for (id,icon) in [6:"pause.fill",9:"mountain.2",10:"camera.macro",11:"clock.arrow.circlepath",12:"bell",13:"speaker.wave.2",14:"square.and.arrow.down",15:"eye.slash",16:"globe.asia.australia"] {
            buttons[id]?.imagePosition = .imageOnly
            buttons[id]?.image=NSImage(systemSymbolName:icon,accessibilityDescription:buttons[id]?.title)
            buttons[id]?.toolTip=buttons[id]?.title
            buttons[id]?.title=""
            buttons[id]?.imagePosition = .imageOnly
        }
        for (id,icon,title) in [(22,"book","生き物図鑑 Y"),(23,"person.2","家系 K"),(24,"slider.horizontal.3","操作と設定")] {
            let b=NSButton(image:NSImage(systemSymbolName:icon,accessibilityDescription:title)!,target:self,action:#selector(choose(_:)))
            b.tag=id;b.toolTip=title;b.isBordered=false;b.contentTintColor = .white
            buttons[id]=b
            widths[id]=b.widthAnchor.constraint(equalToConstant:34);widths[id]?.isActive=true
            heights[id]=b.heightAnchor.constraint(equalToConstant:32);heights[id]?.isActive=true
            top.addArrangedSubview(b)
        }
        let access=NSButton(title:"AI連携 切",target:self,action:#selector(choose(_:)))
        access.tag=28;access.isBordered=false;access.contentTintColor = .white
        access.toolTip="外部エージェントへの許可と停止　住民の会話とは別の設定"
        buttons[28]=access
        widths[28]=access.widthAnchor.constraint(equalToConstant:102);widths[28]?.isActive=true
        heights[28]=access.heightAnchor.constraint(equalToConstant:32);heights[28]?.isActive=true
        top.addArrangedSubview(access)
        scrub.target=self;scrub.action=#selector(seek);scrub.isContinuous=true
        panel(scrub)
        guiScale=0;refresh();resize()
    }
    @objc func menuCommand(_ sender:NSMenuItem){command(sender.tag)}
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
        case 22: watchTalk=false;showTalk=false;guide.toggle();genealogy=nil;census=false;journal=false
        case 23: showTalk=false;guide=false;familyToggle()
        case 24:
            let menu=NSMenu()
            for (id,title) in [(35,"小窓に切替　⌘⇧P"),(25,"地球儀で新規作成　N"),(26,"相談を表示　A"),(17,"地下断面　U"),(18,"洞窟　I"),(19,"生態　B"),(20,"動物を追跡　V"),(27,"視差を軽減"),(37,"スクリーンセーバーに自動反映"),(38,"自動反映を止めて内蔵の景色に戻す")] {
                let item=menu.addItem(withTitle:title,action:#selector(menuCommand(_:)),keyEquivalent:"")
                item.target=self;item.tag=id
                if id==37 || id==38 {item.state=(id==37)==sceneryFeed.enabled ? .on:.off;item.isEnabled = !testing && !readonly && replay==nil}
                if id==27 {item.state=reduceMotion ? .on:.off}
            }
            menu.popUp(positioning:nil,at:.zero,in:buttons[24])
        case 28:
            let menu=NSMenu()
            for (index,label) in agentModes.enumerated() {
                let item=menu.addItem(withTitle:"外部AI　"+label,action:#selector(menuCommand(_:)),keyEquivalent:"")
                item.target=self;item.tag=30+index;item.state=index==agentMode ? .on:.off
            }
            menu.addItem(.separator())
            let copy=menu.addItem(withTitle:"MCP 起動コマンドをコピー",action:#selector(menuCommand(_:)),keyEquivalent:"")
            copy.tag=29;copy.target=self
            menu.popUp(positioning:nil,at:.zero,in:buttons[28])
        case 29:
            let path=Bundle.main.bundleURL.appendingPathComponent("Contents/Helpers/satoyama").path
            let escaped=path.replacingOccurrences(of:"'",with:"'\\''")
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString("'"+escaped+"' mcp",forType:.string)
            say("起動コマンドをコピーしました")
        case 37,38:
            guard !testing,replay==nil else {return}
            guard !readonly else {return}
            if sceneryFeed.set(j==37,archive) {
                say(j==37 ? "この世界の景色を自動反映します":"自動反映を止めて内蔵の景色に戻しました")
            } else {say("景色を共有できませんでした")}
        case 35:togglePanel()
        case 30...33:localAccess(j-30)
        case 25:presentAtlas()
        case 26:watchTalk=false;showTalk.toggle();tool=0;renderer.preview = .zero;genealogy=nil;guide=false;journal=false;census=false
        case 27:reduceMotion.toggle()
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
        if hudHidden || watchPanel != nil { return }
        defer {alignGlass()}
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
        buttons[7]?.title="×\(Int(rates[speed]))"
        buttons[8]?.title=replay==nil ? "過去再生":"現在へ"
        for (id,symbol,title) in [(6,frozen ? "play.fill":"pause.fill",frozen ? "再開":"一時停止"),(13,sound.muted ? "speaker.slash":"speaker.wave.2",sound.muted ? "消音":"音あり")] where buttons[id]?.toolTip != title {
            buttons[id]?.toolTip=title
            buttons[id]?.image=NSImage(systemSymbolName:symbol,accessibilityDescription:title)
            buttons[id]?.imagePosition = .imageOnly
        }
        for j in 0...4 {
            guard let b=buttons[j] else {continue}
            b.wantsLayer=true;b.layer?.cornerRadius=13*guiScale
            b.layer?.backgroundColor=(j==tool ? NSColor.black.withAlphaComponent(0.65):NSColor.clear).cgColor
            b.contentTintColor = .white
            b.setAccessibilityValue(j==tool ? "選択中":"未選択")
        }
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
        if let j=follow,w.people.indices.contains(j),let key=w.people[j].actorKey,
           let e=w.sips?.last(where:{$0.actor==key && $0.selected==true && w.tick-$0.tick<72}) {
            msg+="　給水を飲んだ "+String(Int(e.before*100))+"→"+String(Int(e.after*100))+"%"
        }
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
        do { try store.save(&archive); sceneryFeed.publish(archive,flush:true); if explicit { say("保存しました") } }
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
            if let j=follow,previous.people.indices.contains(j),let key=previous.people[j].actorKey {
                follow=world.people.firstIndex{$0.actorKey==key}
            }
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
        if creation==nil && !stillUI {advance(dt);consider(now)}
        if replay==nil && !testing && creation==nil {
            if !readonly {sceneryFeed.publish(archive)}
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
        if let j=follow,w.people.indices.contains(j),renderer.underground.mode==0 {
            // Look ahead along a neighbour's gait so we can rise gently
            // before they cross between the camera and the tracked animal.
            var observed=orbit
            let a=w.people[j]
            var lift:Float=0
            if orbit.radius<7 && !watchTalk {
                let low=pos(a.p)+up*(a.species==0 && a.atCup==nil ? 1.1:0.22)
                let eye=orbit.eye,axis=eye-low
                let ray=P(axis.x,axis.z)
                for k in w.people.indices where k != j {
                    let b=w.people[k]
                    for dt:Float in [0,0.24] {
                        let p=b.p+P(sin(b.heading),cos(b.heading))*b.pace*dt
                        let along=dot(p-a.p,ray)/max(0.0001,length_squared(ray))
                        if along<0.08 || along>1.14 {continue}
                        let gap=distance(p,a.p+ray*along)
                        let high=floorY(p)+(b.species==0 ? 1.87:0.65)
                        if high>low.y+axis.y*along {
                            lift=max(lift,(1-smooth(0.23,0.65,gap))*max(0,1.04-orbit.pitch))
                        }
                    }
                }
            }
            followLift+=(lift-followLift)*min(1,Float(dt)*(lift>followLift ? 7:2))
            observed.pitch=min(1.46,orbit.pitch+followLift)
            renderer.camera=observed.unobstructed(w)
        } else {followLift=0}
        let cmd=renderer.draw(w,drawable.texture)
        renderer.camera=orbit
        cmd.addCompletedHandler{ [gate] _ in gate.signal() }
        measurements?.sample(cmd,drawable)
        cmd.present(drawable);cmd.commit();frames+=1
    }
}
