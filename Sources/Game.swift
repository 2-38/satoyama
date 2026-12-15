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
    var requestID=UUID(),regionMessage="",volcanic=false
    private(set) var systemReducesMotion=false
    private var localReduction=false
    var reduceMotion:Bool {
        get {systemReducesMotion || localReduction}
        set {localReduction=newValue}
    }
    func toggleMotion(){
        guard !systemReducesMotion else {say("Macの設定で視差効果を減らしています");return}
        localReduction.toggle()
        sceneryFeed.setTravel(localReduction)
    }
    var prefixReady=false,modelReady=false,nextProbe=0.0,probeTask:Task<Void,Never>?
    var studyFreeBytes:Int64?
    var modelRecovery=ModelRecovery()
    var residentChoice:ResidentModel = .gemma
    var modelStatus="",modelFraction=0.0,verifying=false,resuming=false
    var useTalk=false,showTalk=false,watchTalk=false,scriptedConsultation=false
    var glance:Glance?
    var talkID=UUID(),talkTask:TalkHandle?,nextTalk=0.0
    var talkRecovery=TalkRecovery()
    var guidePage=0
    var guide=false {didSet {if !guide {renderer.compareLineage=nil}}}
    var watchFerry=false
    var genealogy:Selection?, watchBird=false, birdSlot=0, observedSparrow:Int?
    var wildlifeID:Int?,census=false
    var archive:Archive
    var replay:Playback? {
        didSet {jump?.cancel();jump=nil}
    }
    var jump:ReplayJump?
    var lastView: Camera?
    var activeMovie: MoviePanel?
    var moviePanel: MoviePanel {
        if let activeMovie { return activeMovie }
        let panel = MoviePanel()
        activeMovie = panel
        return panel
    }
    var world:World { replay?.world ?? archive.world }
    private(set) var portraitMode=false
    private var closeLook:(kind:CloseLook,site:Int,base:Camera)?
    var watchingSite:CloseLook? {closeLook?.kind}
    var closestSite:Float? {
        guard let look=closeLook else {return nil}
        if look.kind.turtle != nil {return look.site==1 ? 0.056:0.159}
        if look.kind.lizard != nil {return (look.site==1 ? 0.0135:0.051)*(look.kind.lizard?.size ?? 1)}
        if look.kind.snake != nil {return look.site==1 ? 0.045:0.127}
        if look.kind.crab != nil {return (look.site==1 ? 0.029:0.046)*(look.kind.crab?.size ?? 1)}
        if look.kind.snail != nil {return (look.kind.snail?.marine==true ? 0.012:0.022)}
        if look.kind.papilio != nil {return (look.site==1 ? 0.029:0.085)*(look.kind.papilio?.scale ?? 1)}
        if let bug=look.kind.insect {
            return bug == .darner ? (look.site==1 ? 0.024:0.063):(look.site==1 ? 0.011:0.019)
        }
        if look.kind == .doe {return look.site==0 ? 0.318:0.141}
        return 0.048
    }
    var inspectingSite:Bool {closeLook != nil}
    func releaseFollow() {
        if watchingSite?.visitor==true {closeLook=nil}
        if follow != nil,let view=renderer.portraitView {renderer.camera=view}
        follow=nil
    }
    private var followLift:Float=0,followAngle:Float=0
    var speed=0,frozen=false,hudHidden=false,tool=0
    var follow:Int? {
        didSet {
            if follow==nil && oldValue != nil {renderer.clearPortrait();portraitMode=false}
        }
    }
    static let watchRates:[Double]=[1,4,16,48,120]
    static let allRates=Season.rates.map(Double.init)
    var rates:[Double] {archive.world.season != nil && replay==nil ? Self.allRates:Self.watchRates}
    var effectiveRate:Int {Int(rates.indices.contains(speed) ? rates[speed]:1)}
    func chooseSpeed(_ index:Int){
        guard rates.indices.contains(index) else {return}
        if speed != index {
            if index>1 && talkTask != nil {stopTalk()}
            speed=index;carry=0;previous=world
        }
        if index>=Self.watchRates.count {say(Season.speedLabel(effectiveRate)+"　F で等速に戻る",4)}
    }
    var previous=World()
    var last=0.0, carry=0.0, savedAt=0.0, drainedAt=0.0, hudAt=0.0, timer=0.0
    var status="",until=0.0, journal=false, stats=false, measured=0.0
    var frames=0, dragged=false
    var cursor=NSPoint.zero
    let sceneryFeed:SceneryFeed
    var readonly=false, testing=false
    var plates=[(NSView,NSGlassEffectView)]()
    let chart=FamilyChart()
    let hud=Overlay(), info=NSTextField(labelWithString:""), note=NSTextField(labelWithString:"")
    let conversationPanel=ConversationPanel()
    var returnThrough:Int?
    var conversationReturn:ConversationReturn?
    var autoTalkEnd:Double?
    let log=NSTextField(wrappingLabelWithString:""), controls=NSView(), top=NSView()
    let scrub=NSSlider(value:0,minValue:0,maxValue:1,target:nil,action:nil)
    var buttons=[Int:NSButton](), summaryOpen=false
    lazy var preferences=Preferences(self)
    lazy var handbook=Handbook()
    var guiScale:CGFloat=0
    var measurements:Measurements?
    let gate=DispatchSemaphore(value:3)
    init(_ gpu:Renderer,_ test:Bool){
        renderer=gpu; testing=test
        sceneryFeed=SceneryFeed(test:test ? UUID():nil)
        residentChoice=test ? ResidentModel.study : ResidentModel(rawValue:UserDefaults.standard.integer(forKey:"resident-choice")) ?? .gemma
        useTalk = !test && (UserDefaults.standard.object(forKey:"satoyama-local-chat") as? Bool ?? true)
        let folder=FileManager.default.urls(for:.applicationSupportDirectory,in:.userDomainMask)[0].appendingPathComponent(Channel.saveFolder)
        store=Store(url:folder.appendingPathComponent(UserDefaults.standard.string(forKey:"currentSlot") ?? "world.plist"))
        archive=Archive()
        var away=0,keptCity=false
        if !test {
            let preferences=UserDefaults.standard
            let offer = !preferences.bool(forKey:"nature-introduced-v1")
            let seed=UInt64.random(in:1...99_999_999)
            do {
                let opened=Date()
                let open=try store.openWorld(seed:seed,offerNature:offer,at:opened)
                returnThrough=CivilOrigin.instant(opened)
                archive=open.archive;store=open.store;away=open.elapsed;keptCity=open.keptCity
                preferences.set(store.url.lastPathComponent,forKey:"currentSlot")
                preferences.set(true,forKey:"nature-introduced-v1")
            } catch {archive=Archive.natural(seed:seed);readonly=true}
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
            else if keptCity { say("自然から始まる新しい世界　前の街は ⌘O で開けます　時間メニューで早送り",12) }
            else if archive.generation>1 || away>0 || archive.world.season==nil {
                say(archive.returnMessage(away),7)
            } else { say("野生の大地　V で動物を追う　時間メニューで早送り",9) }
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
        guiScale=max(1,min(1.32,(bounds.width/1240*10).rounded()/10))
        hud.frame=bounds
        alignGlass()
    }
    func alignGlass(){
        let k=guiScale, past=replay != nil
        let size=13*k
        let font=NSFont.monospacedDigitSystemFont(ofSize:size,weight:.medium)
        info.font=font;note.font=font
        var x:CGFloat=9*k
        func place(_ id:Int,_ width:CGFloat,_ gap:CGFloat=2) {
            guard let b=buttons[id] else{return}
            b.isHidden=false;b.font=font
            b.frame=NSRect(x:x,y:6*k,width:width*k,height:34*k)
            x+=(width+gap)*k
        }
        for id in [1,2,0,8] { buttons[id]?.isHidden=true }
        place(40,(past ? 161:152)+(world.day>=1000 ? 13:0),8);place(6,38);place(7,effectiveRate>=3600 ? 78:55,10)
        if past {
            scrub.frame=NSRect(x:x,y:9*k,width:190*k,height:28*k);x+=200*k
            place(8,90)
        } else if tool>=3 {place(0,142)}
        else if renderer.underground.mode==0 {place(1,79);place(2,64)}
        else {place(0,104)}
        x+=7*k
        controls.frame=NSRect(x:(bounds.width-x)/2,y:16,width:x,height:46*k)
        top.frame=NSRect(x:18,y:bounds.height-18-40*k,width:185*k,height:40*k)
        buttons[28]?.frame=top.bounds;buttons[28]?.font=font
        info.frame=NSRect(x:18,y:top.isHidden ? bounds.height-18-56*k:top.frame.minY-66*k,width:425*k,height:56*k)
        let nWidth=min(bounds.width-36,max(180*k,note.intrinsicContentSize.width+36*k))
        note.frame=NSRect(x:(bounds.width-nWidth)/2,y:controls.frame.maxY+9,width:nWidth,height:29*k)
        let barHeight=note.isHidden ? controls.frame.maxY:note.frame.maxY
        let ch=chart.contentHeight
        let scale=min(k,(bounds.height-barHeight-34)/ch)
        chart.frame=NSRect(x:bounds.width-420*scale-18,y:bounds.height-ch*scale-18,width:420*scale,height:ch*scale)
        chart.bounds=NSRect(x:0,y:0,width:420,height:ch)
        if !log.isHidden {
            let w:CGFloat=368
            let height=min(bounds.height-barHeight-34,max(90,log.cell!.cellSize(forBounds:NSRect(x:0,y:0,width:w,height:2000)).height+24))
            log.frame=NSRect(x:bounds.width-w-18,y:bounds.height-18-height,width:w,height:height)
        }
        if !conversationPanel.isHidden {
            let space=NSRect(x:18,y:barHeight+16,width:max(1,bounds.width-36),height:max(1,bounds.height-barHeight-34))
            conversationPanel.update(self,space,min(k,1.2))
        }
        let detail=conversationPanel.isHidden ? (chart.isHidden ? log.frame:chart.frame):conversationPanel.frame
        buttons[41]?.isHidden=chart.isHidden && log.isHidden && conversationPanel.isHidden
        buttons[41]?.frame=NSRect(x:detail.maxX-37,y:detail.maxY-37,width:32,height:32)
        for (view,plate) in plates {
            plate.isHidden=view.isHidden
            if plate.frame != view.frame {plate.frame=view.frame}
        }
    }
    @objc func updateMaterial(_ notification:Notification?=nil){
        systemReducesMotion=NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        applyMaterial()
        if notification != nil {preferences.sync()}
    }
    func applyMaterial(solidTest:Bool=false,contrastTest:Bool=false){
        let ws=NSWorkspace.shared
        let solid=solidTest || ws.accessibilityDisplayShouldReduceTransparency
        let contrast=contrastTest || ws.accessibilityDisplayShouldIncreaseContrast
        for (_,plate) in plates {
            plate.tintColor=NSColor.black.withAlphaComponent(contrast ? 0.78:0.41)
            plate.contentView?.layer?.backgroundColor=(solid ? NSColor(white:0.12,alpha:1):NSColor.black.withAlphaComponent(contrast ? 0.66:0.40)).cgColor
            plate.contentView?.layer?.cornerRadius=plate.cornerRadius
        }
    }
    func panel(_ view:NSView) {
        let plate=NSGlassEffectView()
        plate.cornerRadius=view===note ? 14:21
        let fill=NSView();fill.wantsLayer=true;plate.contentView=fill
        hud.addSubview(plate);hud.addSubview(view)
        plates.append((view,plate))
    }
    func buildHUD(){
        addSubview(hud)
        localReduction=sceneryFeed.reduceTravel
        hud.appearance=NSAppearance(named:.darkAqua)
        chart.game=self;panel(chart);chart.isHidden=true
        for label in [info,note,log] {
            panel(label);label.font=NSFont.systemFont(ofSize:13,weight:.medium)
            label.textColor = .labelColor;label.alignment = .center
        }
        conversationPanel.prepare(self);panel(conversationPanel);conversationPanel.isHidden=true
        panel(top);panel(controls)
        func add(_ id:Int,_ label:String,_ icon:String="",_ title:String=""){
            let b=NSButton(title:title,target:self,action:#selector(choose(_:)))
            b.isBordered=false;b.tag=id;b.toolTip=label;b.setAccessibilityLabel(label)
            b.contentTintColor = .white
            if !icon.isEmpty {
                b.image=NSImage(systemSymbolName:icon,accessibilityDescription:label)
                b.imagePosition=title.isEmpty ? .imageOnly:.imageLeading
            }
            (id==41 ? hud:id==28 ? top:controls).addSubview(b)
            buttons[id]=b
        }
        add(40,"世界の統計","chart.bar","時刻")
        add(6,"一時停止","pause.fill");add(7,"進行速度","","×1")
        add(1,"食べ物を置く","takeoutbag.and.cup.and.straw"," 食事")
        add(2,"水を置く","drop"," 水")
        add(0,"操作を解除","xmark"," 解除")
        add(8,"現在へ戻る","forward.end"," 現在へ")
        add(28,"外部AI連携を停止","stop.circle"," 外部AIを停止")
        add(41,"詳細を閉じる","xmark.circle.fill")
        scrub.target=self;scrub.action=#selector(seek);scrub.isContinuous=true
        scrub.setAccessibilityLabel("過去の時点")
        controls.addSubview(scrub)
        NSWorkspace.shared.notificationCenter.addObserver(self,selector:#selector(updateMaterial(_:)),name:NSWorkspace.accessibilityDisplayOptionsDidChangeNotification,object:nil)
        updateMaterial();refresh();resize()
    }
    func closeDetails(){
        autoTalkEnd=nil
        guide=false;journal=false;census=false;genealogy=nil;showTalk=false;watchTalk=false
        renderer.compareLineage=nil
    }
    func back(){
        if creation != nil {finishCreation()}
        else if !log.isHidden || !chart.isHidden || !conversationPanel.isHidden {closeDetails()}
        else if summaryOpen {summaryOpen=false}
        else if tool != 0 {command(0)}
        else if renderer.underground.mode != 0 {command(9)}
        else if follow != nil || wildlifeID != nil || watchBird || watchFerry || watchingSite?.visitor==true {releaseFollow();wildlifeID=nil;watchBird=false;watchFerry=false}
        else if replay != nil {command(8)}
        else if hudHidden {command(15)}
        refresh()
    }
    @objc func menuCommand(_ sender:NSMenuItem){command(sender.tag)}
    @objc func choose(_ sender:NSButton){ command(sender.tag==0 && renderer.underground.mode != 0 ? 9:sender.tag);window?.makeFirstResponder(self) }
    func command(_ j:Int){
        if renderer.underground.mode != 0 && (1...4).contains(j) {say("地上に戻ってから操作してください");return}
        if hudHidden && [1,2,3,4,8,11,16,19,22,23,26,40].contains(j) {command(15)}
        if [11,19,22,23,26].contains(j) {
            let open=(j==11 && journal)||(j==19 && census)||(j==22 && guide)||(j==23 && genealogy != nil)||(j==26 && showTalk)
            closeDetails();summaryOpen=false;tool=0;renderer.preview = .zero
            if open {refresh();return}
        }
        if [0,1,2,3,4,8,9,10,17,18,20].contains(j) {closeDetails();summaryOpen=false}
        if [9,10,20].contains(j) {tool=0;renderer.preview = .zero}
        if j==9 || j==10 {renderer.underground.mode=0;renderer.clearPortrait();portraitMode=false}
        if j<=4 || [8,9,10,11,17,18,19,20].contains(j) {if j != 20 {wildlifeID=nil};genealogy=nil;showTalk=false;watchTalk=false;guide=false;watchBird=false;watchFerry=false}
        if j<=4 || [8,9,10,17,18,20,44].contains(j){closeLook=nil}
        switch j {
        case 0...4:
            if replay==nil { tool=tool==j ? 0:j;until=0;releaseFollow();renderer.preview = .zero }
            if tool>0 { say(actions[tool]+"　場所をクリック　Esc で解除") }
        case 5: if replay==nil { archive.inject(5,.zero) }
        case 46: exportMovie()
        case 47: trackConversation()
        case 48: reviewConversation()
        case 49: startNaturalHere()
        case let key where CloseLook(rawValue:key) != nil:
            guard let entry=CloseLook(rawValue:j) else {return}
            let sites=renderer.closeLooks(world,entry)
            guard !sites.isEmpty else {say("今は見つかりません");return}
            var selected=0
            if let old=closeLook,old.kind==entry {
                if entry.visitor {selected=(old.site+1)%sites.count}
                else if let at=sites.firstIndex(where:{distance_squared($0.center,old.base.center)<0.0001}) {
                    selected=(at+1)%sites.count
                }
            }
            let view=sites[selected]
            command(10);until=0
            renderer.camera=view;closeLook=(entry,selected,view)
        case 50,51:
            guard world.setting.coastline && world.hasHarbour,
                  j==50 || !world.setting.volcano else {return}
            command(10);until=0
            if j==50 {
                watchFerry=true
                renderer.camera=Passage.camera(world,renderer.fraction)
            } else {renderer.camera=Passage.quay}
        case 6: frozen.toggle()
        case 7: chooseSpeed(speed>=Self.watchRates.count-1 ? 0:speed+1)
        case 8:
            stopTalk()
            if replay==nil {
                save()
                let first=archive.snapshots.first?.world.tick ?? 0
                let start=archive.world.season != nil || first<=600 ? 0:first
                replay=archive.past(archive.migration?.world.tick ?? start)
                speed=2; follow=nil;tool=0;renderer.preview = .zero
                until=0
            } else { replay=nil;speed=0;say("現在に戻りました") }
            frozen=false;carry=0;previous=world
            if replay==nil,let context=conversationReturn {
                context.apply(self)
                conversationReturn=nil
            }
            resize()
        case 9: follow=nil; renderer.camera=defaultCamera
        case 10: follow=nil;renderer.camera=Camera()
        case 11: journal.toggle()
        case 12: if !testing { notices.settings(preferences.notifications) }
        case 13: sound.muted.toggle()
        case 14: if replay==nil { save(true) } else { say("過去再生中は保存しません") }
        case 21:toggleTalk()
        case 22: watchTalk=false;showTalk=false;guide.toggle();genealogy=nil;census=false;journal=false
        case 23: showTalk=false;guide=false;familyToggle()
        case 24:preferences.show()
        case 28:localAccess(0)
        case 40:summaryOpen.toggle();closeDetails()
        case 41:closeDetails()
        case 42:
            guard world.population>0 else {say("人がやってくる前です　V で野生動物を追えます");return}
            command(10)
            if let j=world.people.firstIndex(where:{$0.species==0}) {
                follow=j
                renderer.camera=Camera(center:pos(world.people[j].p)+up,yaw:1.25,pitch:0.25,radius:4)
            }
        case 52:
            // Keep the current actor on the first press. Cycle people, dogs and
            // cats in turn thereafter so a village can't bury the pets.
            let w=world
            guard !w.people.isEmpty else {say("まだ住民や犬猫はいません　V で野生動物を追えます");return}
            let kinds=(0...2).map{species in w.people.indices.filter{w.people[$0].species==species}}
            let order=(0..<(kinds.map(\.count).max() ?? 0)).flatMap{row in
                kinds.compactMap{ $0.indices.contains(row) ? $0[row]:nil }
            }
            guard !order.isEmpty else {return}
            var k=0
            if let follow,let at=order.firstIndex(of:follow) {
                k=portraitMode ? (at+1)%order.count:at
            }
            command(10);until=0
            follow=order[k];portraitMode=true;renderer.portraitLens.begin()
            renderer.camera=Camera.portrait(w,w.people[order[k]])
        case 43,100...109:
            let slots=Watch.slots(world)
            if !slots.isEmpty && (j==43 || slots.contains(j-100)) {
                let next=watchBird ? ((slots.firstIndex(of:birdSlot) ?? -1)+1)%slots.count:0
                command(10);until=0;watchBird=true;birdSlot=j==43 ? slots[next]:j-100
                observedSparrow=birdSlot==4 ? FieldBird.observed(world)?.id:nil
            }
        case 44:renderer.showWater.toggle()
        case 45:stats.toggle()
        case 60...67:chooseSpeed(j-60)
        case 29:
            let path=Bundle.main.bundleURL.appendingPathComponent("Contents/Helpers/satoyama").path
            let escaped=path.replacingOccurrences(of:"'",with:"'\\''")
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString("'"+escaped+"' mcp",forType:.string)
            say("起動コマンドをコピーしました")
        case 37,38:
            guard (!testing || sceneryFeed.isolated),replay==nil else {return}
            guard !readonly else {return}
            if sceneryFeed.set(j==37,archive) {
                say(j==37 ? "この世界の景色を自動反映します":"自動反映を止めて内蔵の景色に戻しました")
            } else {say("景色を共有できませんでした")}
        case 35:togglePanel()
        case 30...33:localAccess(j-30);preferences.sync()
        case 25:presentAtlas()
        case 26:watchTalk=false;showTalk.toggle();tool=0;renderer.preview = .zero;genealogy=nil;guide=false;journal=false;census=false
        case 27:toggleMotion()
        case 16:slots(buttons[40]!)
        case 17,18:
            tool=0;follow=nil;wildlifeID=nil;renderer.preview = .zero
            renderer.underground.mode=j-16;renderer.camera=renderer.underground.camera
        case 19:census.toggle()
        case 20,120...127:
            let kind=Species(rawValue:j-120)
            let animals=world.ecology.animals.filter{ $0.canObserve && (kind==nil || $0.species==kind) }
            if !animals.isEmpty {
                let next:Critter
                if let index=animals.firstIndex(where:{$0.id==wildlifeID}) {
                    next=animals[(index+1)%animals.count]
                } else if kind != nil {
                    next=animals[renderer.wildlifeEntry(animals,world)]
                } else {next=animals[0]}
                command(10)
                wildlifeID=next.id
                renderer.camera=renderer.wildlifeLens(next,world)
            } else {say("いま観察できる個体はいません")}
        case 15: hudHidden.toggle();hud.isHidden=hudHidden;renderer.showScale = !hudHidden;tool=0;renderer.preview = .zero
        default: break
        }
        refresh()
    }
    @objc func seek(){
        guard replay != nil else { return }
        let target=Int(scrub.doubleValue)
        if archive.world.season != nil && !testing {
            jump?.cancel()
            jump=ReplayJump(archive,target)
        } else {
            replay=archive.past(target);previous=world;carry=0
        }
        refresh()
    }
    func say(_ message:String,_ seconds:Double=3){ status=message; until=CACurrentMediaTime()+seconds }
    func refresh(){
        if hudHidden || watchPanel != nil { return }
        defer {alignGlass()}
        let w=world
        chart.isHidden=creation != nil || genealogy?.group != 0;chart.needsDisplay=true
        top.isHidden=agentMode==0;controls.isHidden=creation != nil
        info.isHidden=creation==nil && !summaryOpen
        if let g=creation {
            conversationPanel.isHidden=true
            log.isHidden=true;scrub.isHidden=true;note.isHidden=false
            info.stringValue=String(format:"%.5f°, %.5f°　幅 %.1f km　種 %llu\n%@",g.lat,g.lon,g.width,g.seed,regionMessage)
            note.stringValue=creatingAt != nil ? "世界を生成中　空白キーでスキップ":"1 広島　2 函館　3 火山"+(volcanic ? "有":"無")+"　4 軽減"+(reduceMotion ? "有":"無")+"　E 座標　Z 寄る　± 範囲　↵ 作成　Esc 戻る"
            return
        }
        let stamp=w.clockLabel
        let view=(effectiveRate>=86_400 && !frozen ? "昼景":w.rain ? "雨":"晴")
        let numbers=w.isWilderness ? "野生動物 \(w.ecology.animals.count)匹　住民はまだいません":"人口 \(w.population)人　定員 \(w.housing)人　 食料 \(Int(w.food))　 水 \(Int(w.water))　 技術 \(Int(w.tech))"
        info.stringValue="\(replay==nil ? "現在":"過去")　〈\(w.settlement)〉　\(w.day)日目 \(stamp)　\(view)\n"+numbers
        let when=jump.map{" … "+$0.date} ?? " \(replay==nil ? "":"過去 ")\(w.day)日目  \(stamp)"
        buttons[40]?.title=when
        buttons[40]?.setAccessibilityLabel("世界の統計"+when)
        buttons[0]?.setAccessibilityLabel(tool>=3 ? actions[tool]+"を解除":"地上に戻る")
        buttons[0]?.title=tool>=3 ? " "+actions[tool]+"を解除":" 地上に戻る"
        buttons[28]?.title=" 外部AI "+["切","観察","世話","全操作"][agentMode]+" ・停止"
        buttons[6]?.setAccessibilityLabel(frozen ? "再開":"一時停止")
        buttons[7]?.setAccessibilityValue(Season.speedLabel(effectiveRate))
        let speedTip=effectiveRate>=3600 ? Season.speedLabel(effectiveRate)+"　クリックで等速に戻る":"倍率を切り替える（F）　早送りは「時間」メニュー"
        if buttons[7]?.toolTip != speedTip {buttons[7]?.toolTip=speedTip}
        buttons[1]?.isEnabled=replay==nil;buttons[2]?.isEnabled=replay==nil
        buttons[7]?.title=Season.speedLabel(effectiveRate,short:true)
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
            if j==1 || j==2 {
                b.image=NSImage(systemSymbolName:j==tool ? "checkmark.circle.fill":j==1 ? "takeoutbag.and.cup.and.straw":"drop",accessibilityDescription:b.toolTip)
            }
            b.contentTintColor = .white
            b.setAccessibilityValue(j==tool ? "選択中":"未選択")
        }
        scrub.isHidden=replay==nil
        scrub.minValue=Double(archive.migration?.world.tick ?? 0);scrub.maxValue=Double(max(archive.world.tick,1));scrub.doubleValue=Double(jump?.target ?? w.tick)
        log.isHidden = !journal
        log.stringValue="\nできごと\n\n"+archive.history.filter{$0.tick<=w.tick}.suffix(12).reversed().map{ e in
            "\(e.day ?? ((e.tick+800)/2400+1))日目　"+e.title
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
        if autoTalkEnd != nil,let window {
            let cursor=hud.convert(window.mouseLocationOutsideOfEventStream,from:nil)
            fadeConversation(at:CACurrentMediaTime(),hover:conversationPanel.frame.contains(cursor))
        }
        conversationPanel.isHidden = !showTalk
        if showTalk {
            log.isHidden=true
            if let job=w.council, job.complete, w.tick-job.at>24 {watchTalk=false}
        }
        var msg=CACurrentMediaTime()<until ? status:""
        if let j=follow,j<w.people.count {
            let a=w.people[j]
            let who=w.resident(a).map{"\($0.name) #\($0.id+1)"} ?? ((a.species==1 ? "犬":"猫")+" #"+String(a.pet?.id ?? 0))
            msg="追跡　\(who)　\(a.intent)　空腹 \(Int(a.hunger*100))%　渇き \(Int(a.thirst*100))%"
        }
        if let id=wildlifeID,let a=w.ecology.animals.first(where:{$0.id==id}) {
            let parents=a.mother==0 ? "初代":"親 #\(a.mother)・#\(a.father)"
            msg="\(a.species.name) #\(id)　\(a.state)　生後 \((w.wildTime-a.born)/80)日　\(parents)"
        }
        if let s=genealogy,s.group==0,follow==nil {msg="家系記録 #\(s.id+1)　追跡なし"}
        if renderer.underground.mode != 0 {msg=renderer.underground.label+"　W 浸透"}
        if let s=genealogy,s.group != 0,follow==nil,wildlifeID==nil,!watchBird {msg="家系記録 #\(s.id)　追跡なし"}
        if watchFerry && msg.isEmpty {
            let f=w.ferry
            let state=(55..<330).contains(f.phase) ? "対岸へ":(400..<675).contains(f.phase) ? "帰り道":"停泊中"
            msg="渡し船　"+state+"　乗客 "+String(f.passengers)+"人　積み荷 "+String(Int(f.cargo))
        }
        if watchBird && msg.isEmpty {
            if birdSlot==4,let a=w.ecology.animals.first(where:{$0.id==observedSparrow}) {
                let stage=w.wildTime-a.born<Species.sparrow.maturity ? "幼鳥":"成鳥"
                let bay=w.community.north ? "函館湾":"広島湾"
                msg="\(bay) ・ スズメ #\(a.id)　\(stage)　\(a.state)"
                if genealogy==nil && !guide && !showTalk {msg+="　Tab 次の一羽　K 家系　O 次の鳥"}
            } else {msg=Watch.title(w,birdSlot)+"　O 次の鳥"}
        }
        if stats { msg=String(format:"%.1f fps　%d × %d",measured,Int(drawableSize.width),Int(drawableSize.height)) }
        if readonly { msg="保存データの競合または読込エラー　上書きを停止しました" }
        if let j=follow,w.people.indices.contains(j),let key=w.people[j].actorKey,
           let e=w.sips?.last(where:{$0.actor==key && $0.selected==true && w.tick-$0.tick<72}) {
            msg+="　給水を飲んだ "+String(Int(e.before*100))+"→"+String(Int(e.after*100))+"%"
        }
        if tool>=3 {msg=actions[tool]+"　範囲を確認してクリック　Esc で解除"}
        if tool==0 && msg.hasSuffix("Esc で解除") {msg=""}
        note.stringValue=msg;note.isHidden=msg.isEmpty
    }
    func finishCheckpoint(_ wait:Bool){
        guard let pending else {return}
        do { if try pending.finish(&archive,wait) {self.pending=nil} }
        catch {self.pending=nil;readonly=true;say("他の保存があるため上書きを停止しました",20)}
    }
    @discardableResult
    func save(_ explicit:Bool=false)->Bool {
        finishCheckpoint(true)
        guard !testing,!readonly,replay==nil else {return testing}
        do {
            try store.save(&archive)
            sceneryFeed.publish(archive,flush:true)
            if explicit {say("保存しました")}
            return true
        } catch {readonly=true;say("保存できませんでした。世界の切り替えを止めました",10);refresh();return false}
    }
    func advance(_ dt:Double){
        guard !frozen && jump==nil else { return }
        let rate=effectiveRate
        let span=replay==nil && world.season != nil ? Season.span(at:rate):1
        carry+=dt*10*Double(rate)/Double(span)
        let steps=Int(carry);carry-=Double(steps)
        performSteps(steps,span)
    }
    private func performSteps(_ steps:Int,_ span:Int) {
        guard steps>0 else {return}
        if replay==nil && span==1 {archive.setInterval(1)}
        for _ in 0..<steps {
            previous=world
            if replay != nil {
                if previous.tick>=archive.world.tick { frozen=true;break }
                replay!.seek(previous.tick+1,archive.commands)
            } else {
                if let g=glance, !g.clear(world) || !useTalk || speed>1 ||
                    talkTask==nil || (archive.commands.last?.tick ?? -1)>=g.start {glance=nil}
                if span==1 {archive.forward()} else {archive.advanceCalendar(span,reset:false)}
                if archive.world.setting.sparrowVersion == nil { archive.upgradeSparrows() }
            }
            if let j=follow,previous.people.indices.contains(j),let key=previous.people[j].actorKey {
                follow=world.people.firstIndex{$0.actorKey==key}
            }
        }
    }
    // During sleep or a covered window there may be no draws. Reuse the
    // on-disk catch-up path so this cannot magnify a long pause.
    private func liveFrame(_ dt:Double) {
        guard !testing,!readonly,let cursor=archive.lastWall else {
            if creation==nil && !stillUI {advance(dt)}
            return
        }
        let now=Date().timeIntervalSince1970*10
        let held=frozen || creation != nil || replay != nil || stillUI
        if let date=returnThrough,cursor>=date {returnThrough=nil}
        let plan=LiveClock.plan(now,cursor,effectiveRate,paused:held,opened:returnThrough)
        if case let .catchUp(limit)=plan {
            if talkTask != nil {stopTalk()}
            let actor=follow.flatMap { world.people.indices.contains($0) ? world.people[$0].actorKey:nil }
            let elapsed=archive.resume(at:Int(now),limit:limit)
            follow=actor.flatMap { key in world.people.firstIndex{$0.actorKey==key} }
            previous=world;carry=0
            if elapsed>=600 {archive.lastRead=archive.serial;say(archive.returnMessage(elapsed),5)}
            return
        }
        archive.lastWall=max(cursor,Int(now))
        switch plan {
        case .paused: if replay != nil && !stillUI {advance(dt)}
        case let .real(steps,fraction):
            performSteps(steps,1)
            carry=fraction
        case .speed: advance(dt)
        case .catchUp: break
        }
    }
    func centerVisitor(_ w:World) {
        guard let old=closeLook,old.kind.visitor else {return}
        // Orbit and scroll change the present view, but should not detach
        // it. A pan or another command takes over without moving it back.
        guard follow==nil,wildlifeID==nil,!watchFerry,!watchBird,!watchTalk,creation==nil,
              renderer.underground.mode==0,renderer.camera.center==old.base.center else {
            closeLook=nil;return
        }
        let sites=renderer.closeLooks(w,old.kind)
        guard sites.indices.contains(old.site) else {
            closeLook=nil;renderer.camera.radius=max(2,renderer.camera.radius)
            say(old.kind.title+"が視界から離れました");return
        }
        let view=sites[old.site]
        let change=view.yaw-old.base.yaw
        renderer.camera.center=view.center
        renderer.camera.yaw+=atan2(sin(change),cos(change))
        closeLook=(old.kind,old.site,view)
    }
    func centerFerry(_ w:World,_ fraction:Float) {
        guard w.setting.coastline && w.hasHarbour else {
            watchFerry=false;renderer.camera=defaultCamera;return
        }
        // An orbit or zoom belongs to the viewer. Translate the lens
        // with the vessel without dragging the horizon round at a turn.
        renderer.camera.center=Passage.camera(w,fraction).center
    }
    func mtkView(_ view:MTKView,drawableSizeWillChange size:CGSize){}
    func draw(in view:MTKView){
        let now=CACurrentMediaTime()
        let dt=last==0 ? 0:min(0.15,now-last);last=now
        if let g=creation,let start=creatingAt {
            renderer.descend(g,Float(now-start))
            if now-start>=10 {finishCreation()}
        }
        if let seek=jump,let completed=seek.result(in:archive.id) {
            replay=completed;previous=world;carry=0
            if seek.conversation && showTalk {
                speed=0;frozen=false;watchTalk=true;autoTalkEnd=nil
                if let focus=observeDelivery(world) {renderer.camera=focus}
            }
            refresh()
        }
        liveFrame(dt)
        renderer.steadyDaylight = !frozen && effectiveRate>=86_400
        if creation==nil && !stillUI {consider(now)}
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
        centerVisitor(w)
        if watchFerry {centerFerry(w,t)}
        if watchTalk {renderer.camera=followConversation(w,renderer.camera,Float(dt))}
        if watchBird {
            let individual=observedSparrow.flatMap{id in w.ecology.animals.first{$0.id==id && $0.species == .sparrow}}
            if Watch.slots(w).contains(birdSlot) && (birdSlot != 4 || individual != nil) {
                renderer.camera=Watch.view(w,w.seconds+(t-1)*0.1,birdSlot,individual,
                                           after:renderer.camera,elapsed:Float(dt),reduced:reduceMotion)
            }
            else {watchBird=false;say("野鳥が視界から離れました")}
        }
        if let id=wildlifeID {
            if let a=w.ecology.animals.first(where:{$0.id==id}),a.canObserve {
                let location=a.focus(w.seconds+(t-1)*0.1,in:w)
                if a.tracksInFlight || renderer.camera.radius<0.58 {renderer.camera.center=location}
                else {renderer.camera.center+=(location-renderer.camera.center)*min(1,Float(dt)*8)}
            } else {
                wildlifeID=nil
                renderer.camera.radius=max(2,renderer.camera.radius)
                say("追跡していた生き物が視界から離れました")
            }
        }
        if let j=follow,j<w.people.count {
            let target=pos(w.people[j].p)+up*(w.resident(w.people[j])?.stature(w.familyTime) ?? 0.39)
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
            let wide=smooth(0.74,1.88,orbit.radius)
            if wide>0 && orbit.radius<7 && !watchTalk {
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
            var offset:Float=0
            if wide>0 && orbit.radius<7 && a.species==0 && !watchTalk {
                // Find a shoulder-level view of the hands as well as the face.
                // Avoid pitching steeply above a cup when another resident passes.
                let scene=ConversationView(w,a,a)
                let limit:Float=reduceMotion ? 0.34:1.32
                var best=Float.infinity
                for angle:Float in [followAngle,0,0.35,-0.35,0.67,-0.67,1.02,-1.02,1.32,-1.32] where abs(angle)<=limit {
                    var candidate=orbit
                    candidate.yaw+=angle
                    let cost=scene.score(candidate.eye)+abs(angle)*0.44+abs(angle-followAngle)*0.36
                    if cost>=best || distance(candidate.unobstructed(w).eye,candidate.eye)>0.01 {continue}
                    best=cost;offset=angle
                }
                lift=min(lift,max(0,0.46-orbit.pitch))
            }
            let step=min(0.05,Float(dt))*(reduceMotion ? 0.36:1.06)
            followAngle+=min(step,max(-step,(offset-followAngle)*Float(dt)*4))
            observed.yaw+=wide*followAngle
            followLift+=min(step,max(-step,(lift-followLift)*Float(dt)*3))
            observed.pitch=min(1.46,orbit.pitch+wide*followLift)
            renderer.camera=wide<1 && !watchTalk ? observed:observed.unobstructed(w)
        } else {followLift=0;followAngle=0}
        if let id=wildlifeID,renderer.underground.mode==0,
           let a=w.ecology.animals.first(where:{$0.id==id && $0.species == .fish}) {
            renderer.camera=orbit.channelLens(a.focus(w.seconds+(t-1)*0.1,in:w),slide:!reduceMotion)
        }
        renderer.glance = replay==nil && !frozen && useTalk && speed<=1 ? glance:nil
        renderer.portraitLens.elapsed=Float(dt)
        renderer.portraitLens.reduced=reduceMotion
        let cmd=renderer.draw(w,drawable.texture,portrait:watchTalk ? nil:follow)
        lastView = renderer.portraitView ?? renderer.camera
        renderer.glance=nil
        renderer.camera=orbit
        cmd.addCompletedHandler{ [gate] _ in gate.signal() }
        measurements?.sample(cmd,drawable)
        cmd.present(drawable);cmd.commit();frames+=1
    }
}
