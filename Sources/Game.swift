import MetalKit
import UserNotifications

let panorama=overview

struct CameraTransition {
    var from,to:Camera
    var start,duration:Double
}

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
    var wildlifeID:Int?,inspectedLot:Int?,census=false
    // Any input, checkpoint or world switch invalidates speculative progress,
    // including edits made at the very same tick. The two internal writes are
    // confined to the main thread below (wall clock and accepted snapshot).
    private var calendarWrite=false
    private var ahead:CalendarRun?
    var archive:Archive {
        didSet {if !calendarWrite {ahead=nil}}
    }
    var replay:Playback? {
        didSet {jump?.cancel();jump=nil}
    }
    var jump:ReplayJump?
    var lastView: Camera?
    var viewpoints=ViewpointBook()
    var viewpointEdits=ViewpointEditStack()
    var viewpointTour=ViewpointTourSession()
    var viewpointStore=ViewpointStore(directory:nil)
    weak var savedViewpointsMenu:NSMenu?
    weak var viewpointTourMenu:NSMenu?
    var activeMovie: MoviePanel?
    var moviePanel: MoviePanel {
        if let activeMovie { return activeMovie }
        let panel = MoviePanel()
        activeMovie = panel
        return panel
    }
    var world:World { replay?.world ?? archive.world }
    var excursion:Excursion?
    var portraitMode=false
    var closeLook:(kind:CloseLook,site:Int,base:Camera)?
    var watchingSite:CloseLook? {closeLook?.kind}
    var closestSite:Float? {
        guard let look=closeLook else {return nil}
        return look.kind.field?.minimumFocus(look.site) ?? 0.048
    }
    // Keep a low shot below the horizon when the first drag is
    // horizontal. On zoom-out limit the vertical drop to the original
    // one, instead of carrying the eye underneath the terrain.
    var sitePitchFloor:Float? {
        guard let view=closeLook?.base else {return nil}
        let pitch=min(0.06,view.pitch)
        let radius=renderer.camera.radius
        if pitch>=0 || radius<=view.radius {return pitch}
        return asin(sin(pitch)*(view.radius/radius))
    }
    var inspectingSite:Bool {closeLook != nil}
    var cameraTransition:CameraTransition?
    var lastManualOrbitAt:Double = -100
    var followSpringRadius:Float?
    var mouseIsDown=false,wasWindowKeyOnMouseDown=true
    var rightDragMoved=false,rightCursor=NSPoint.zero
    var heldCameraKeys=Set<UInt16>()
    var trackpadScrollPans=true
    var invertZoom=false
    var skippedBusyFrames=0
    var closeLookCache:(id:UUID,tick:Int,era:Int,rain:Bool,coast:Bool,month:Int,lotsKey:Int,items:[CloseLook:[Camera]])?
    var slotCache=[URL:(Date,Int,String)]()
    func transitionCamera(to target:Camera,duration:Double=0.38) {
        if testing || reduceMotion || stillUI || watchPanel != nil || duration<=0 {
            cameraTransition=nil
            renderer.camera=target
            return
        }
        cameraTransition=CameraTransition(from:renderer.camera,to:target,start:CACurrentMediaTime(),duration:duration)
    }
    func detachCameraTracking(keepDetails:Bool=true) {
        viewpointTour.stop(keepResume:true)
        clearTourVisualTransition()
        cameraTransition=nil
        releaseFollow()
        wildlifeID=nil;inspectedLot=nil;watchFerry=false;watchBird=false;watchTalk=false
        if !keepDetails {closeDetails()}
    }
    func releaseFollow() {
        finishExcursion()
        closeLook=nil
        if follow != nil,let view=renderer.portraitView {renderer.camera=view}
        follow=nil;followSpringRadius=nil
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
        targetEra=nil
        if rates[index]>4,excursion?.town?.moves==true || excursion?.shoal != nil {
            finishExcursion()
            say("早送りの間は村を見渡す視点に戻ります")
        }
        if speed != index {
            if index>1 && talkTask != nil {stopTalk()}
            speed=index;carry=0;previous=world
        }
        if index>=Self.watchRates.count {say(Season.speedLabel(effectiveRate)+"　F で等速に戻る",4)}
    }
    var previous=World()
    var last=0.0, carry=0.0, savedAt=0.0, drainedAt=0.0, hudAt=0.0, soundAt=0.0, timer=0.0
    var status="",until=0.0, journal=false, stats=false, measured=0.0
    var frames=0, dragged=false
    var cursor=NSPoint.zero
    let sceneryFeed:SceneryFeed
    var readonly=false, testing=false
    var plates=[(NSView,NSGlassEffectView)]()
    let chart=FamilyChart()
    let hud=Overlay(), info=NSTextField(labelWithString:""), note=NSTextField(labelWithString:"")
    let conversationPanel=ConversationPanel()
    let journalPanel=JournalPanel()
    let lineagePanel=LineagePanel()
    let lifePanel=LifePanel()
    var showLife=false
    var journalFilter=JournalFilter()
    var journalSelectedEvent:Int?
    var journalCameraBookmarkID:UUID?
    var journalHeadline:JournalHeadline?
    let horizonPanel=HorizonPanel()
    var showHorizons=false
    var lastUseSearch:Int?
    var calendarOrigin:Int?
    var expressCalendar=false {
        didSet {if !expressCalendar {ahead=nil}}
    }
    var targetEra:Horizons.Chapter? {
        didSet {
            if targetEra != oldValue {expressCalendar=false}
            if targetEra==nil {lastUseSearch=nil;calendarOrigin=nil}
        }
    }
    let waterBudgetPanel=WaterBudgetPanel()
    var showWaterBudget=false, waterworksViewIndex = -1
    var selectedLineageID:Int?
    var selectedLineageArchiveID:UUID?
    var pendingLineagePostAction:PendingLineageAction?
    var returnThrough:Int?
    var conversationReturn:ConversationReturn?
    var momentReturn:MomentReturnState?
    var activeMoment:MomentReplaySession?
    var pendingMoment:PendingMomentJump?
    var autoTalkEnd:Double?
    let log=NSTextField(wrappingLabelWithString:""), logScroll=PassiveScrollView(), controls=NSView(), top=NSView(), globeBar=NSView()
    let scrub=NSSlider(value:0,minValue:0,maxValue:1,target:nil,action:nil)
    var buttons=[Int:NSButton](), globeButtons=[Int:NSButton](), summaryOpen=false
    private var lastToolStyle = -1
    private var lastToolScale:CGFloat=0
    private var lastChartKey = -1,lastChartID:Int?
    private var lastLayoutKey=""
    lazy var preferences=Preferences(self)
    lazy var handbook=Handbook()
    var guiScale:CGFloat=0
    var measurements:Measurements?
    let gate=DispatchSemaphore(value:3)
    init(_ gpu:Renderer,_ test:Bool){
        renderer=gpu; testing=test
        gpu.showLandscape=test || !UserDefaults.standard.bool(forKey:"satoyama-wooden-base")
        sceneryFeed=SceneryFeed(inMemory:test)
        residentChoice=test ? ResidentModel.study : ResidentModel(rawValue:UserDefaults.standard.integer(forKey:"resident-choice")) ?? .gemma
        useTalk = !test && (UserDefaults.standard.object(forKey:"satoyama-local-chat") as? Bool ?? true)
        trackpadScrollPans = test ? true:(UserDefaults.standard.object(forKey:"satoyama-trackpad-pan") as? Bool ?? true)
        invertZoom = !test && UserDefaults.standard.bool(forKey:"satoyama-invert-zoom")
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
                if away>0 {journalHeadline=JournalHeadline.resolve(in:archive,elapsed:away)}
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
            viewpointStore=ViewpointStore(directory:ViewpointStore.folder(beside:store.url))
            reloadViewpoints()
        }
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
    private final class FlippedDocView:NSView {
        override var isFlipped:Bool {true}
    }
    private let logDoc=FlippedDocView()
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
        for id in [1,2,0,8,900,352] { buttons[id]?.isHidden=true }
        place(40,(past ? 161:152)+(world.day>=1000 ? 13:0),8);place(6,38);place(7,effectiveRate>=3600 ? 78:55,8)
        if past {
            scrub.frame=NSRect(x:x,y:9*k,width:190*k,height:28*k);x+=200*k
            place(8,90)
        } else if tool>=3 {place(0,142)}
        else if renderer.underground.mode==0 {
            place(8,36,4)
            place(900,74,6)
            if world.season != nil && !world.setting.volcano && bounds.width>722*k {place(352,72,6)}
            place(1,79);place(2,64)
            if tool==1 || tool==2 {place(0,68)}
        }
        else {place(0,104)}
        x+=7*k
        controls.frame=NSRect(x:(bounds.width-x)/2,y:16,width:x,height:46*k)
        // Globe creation bar (native Glass controls)
        var gx:CGFloat=9*k
        for (id,w,gap) in [(911,74,4),(912,74,6),(913,86,6),(914,72,8),(915,134,6),(916,64,2)] as [(Int,CGFloat,CGFloat)] {
            guard let b=globeButtons[id] else {continue}
            b.font=font
            b.frame=NSRect(x:gx,y:6*k,width:w*k,height:34*k)
            gx+=(w+gap)*k
        }
        gx+=7*k
        globeBar.frame=NSRect(x:(bounds.width-gx)/2,y:16,width:gx,height:46*k)
        top.frame=NSRect(x:18,y:bounds.height-18-40*k,width:185*k,height:40*k)
        buttons[28]?.frame=top.bounds;buttons[28]?.font=font
        info.frame=NSRect(x:18,y:top.isHidden ? bounds.height-18-56*k:top.frame.minY-66*k,width:425*k,height:56*k)
        buttons[901]?.isHidden = info.isHidden || creation != nil
        buttons[901]?.frame=NSRect(x:info.frame.maxX-34,y:info.frame.maxY-34,width:28,height:28)
        buttons[340]?.isHidden = info.isHidden || creation != nil
        buttons[340]?.font=font
        buttons[340]?.frame=NSRect(x:info.frame.maxX+8,y:info.frame.minY+10*k,width:88*k,height:36*k)
        let activeBarMaxY = !globeBar.isHidden ? globeBar.frame.maxY:(!controls.isHidden ? controls.frame.maxY:16)
        let nWidth=min(bounds.width-36,max(180*k,note.intrinsicContentSize.width+36*k))
        note.frame=NSRect(x:(bounds.width-nWidth)/2,y:activeBarMaxY+9,width:nWidth,height:29*k)
        let barHeight=note.isHidden ? activeBarMaxY:note.frame.maxY
        let ch=chart.contentHeight
        let scale=min(k,(bounds.height-barHeight-34)/ch)
        chart.frame=NSRect(x:bounds.width-420*scale-18,y:bounds.height-ch*scale-18,width:420*scale,height:ch*scale)
        chart.bounds=NSRect(x:0,y:0,width:420,height:ch)
        logScroll.isHidden=log.isHidden
        if !log.isHidden {
            let w:CGFloat=368
            let contentW=w-18
            let needed=ceil(log.cell!.cellSize(forBounds:NSRect(x:0,y:0,width:contentW,height:4000)).height)+24
            let visibleH=min(max(90,bounds.height-barHeight-34),max(90,needed))
            logScroll.frame=NSRect(x:bounds.width-w-18,y:bounds.height-18-visibleH,width:w,height:visibleH)
            let docH=max(visibleH,needed)
            logDoc.frame=NSRect(x:0,y:0,width:w,height:docH)
            log.frame=NSRect(x:9,y:0,width:contentW,height:docH)
        }
        if !conversationPanel.isHidden {
            let space=NSRect(x:18,y:barHeight+16,width:max(1,bounds.width-36),height:max(1,bounds.height-barHeight-34))
            conversationPanel.update(self,space,min(k,1.2))
        }
        if !journalPanel.isHidden {
            let space=NSRect(x:18,y:barHeight+16,width:max(1,bounds.width-36),height:max(1,bounds.height-barHeight-34))
            journalPanel.update(self,available:space,scale:min(k,1.15))
        }
        if !horizonPanel.isHidden {
            let space=NSRect(x:18,y:barHeight+16,width:max(1,bounds.width-36),height:max(1,bounds.height-barHeight-34))
            horizonPanel.update(self,space,min(k,1.15))
        }
        if !waterBudgetPanel.isHidden {
            let space=NSRect(x:18,y:barHeight+16,width:max(1,bounds.width-36),height:max(1,bounds.height-barHeight-34))
            waterBudgetPanel.update(self,space,min(k,1.2))
        }
        if !lineagePanel.isHidden {
            let space=NSRect(x:18,y:barHeight+16,width:max(1,bounds.width-36),height:max(1,bounds.height-barHeight-34))
            lineagePanel.update(self,available:space,scale:min(k,1.15))
        }
        if !lifePanel.isHidden {
            let space=NSRect(x:18,y:barHeight+16,width:max(1,bounds.width-36),height:max(1,bounds.height-barHeight-34))
            lifePanel.update(self,available:space,scale:min(k,1.15))
        }
        let details:[NSView]=[journalPanel,lineagePanel,lifePanel,horizonPanel,waterBudgetPanel,conversationPanel,chart,logScroll]
        if let detail=details.first(where:{!$0.isHidden})?.frame {
            buttons[41]?.isHidden=false
            buttons[41]?.frame=NSRect(x:detail.maxX-37,y:detail.maxY-37,width:32,height:32)
        } else {buttons[41]?.isHidden=true}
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
    func panel(_ view:NSView,passthrough:Bool=false) {
        let plate=NSGlassEffectView()
        plate.cornerRadius=view===note ? 14:21
        let fill=NSView();fill.wantsLayer=true;plate.contentView=fill
        hud.addSubview(plate);hud.addSubview(view)
        plates.append((view,plate))
        if passthrough {
            hud.passthroughViews.append(plate)
            hud.passthroughViews.append(view)
        }
    }
    func buildHUD(){
        addSubview(hud)
        localReduction=sceneryFeed.reduceTravel
        hud.appearance=NSAppearance(named:.darkAqua)
        chart.game=self;panel(chart);chart.isHidden=true
        for label in [info,note] {
            panel(label,passthrough:true);label.font=NSFont.systemFont(ofSize:13,weight:.medium)
            label.textColor = .labelColor;label.alignment = .center
        }
        log.font=NSFont.systemFont(ofSize:13,weight:.medium)
        log.textColor = .labelColor;log.alignment = .center
        logScroll.drawsBackground=false;logScroll.borderType = .noBorder
        logScroll.hasVerticalScroller=true;logScroll.autohidesScrollers=true
        logDoc.addSubview(log)
        logScroll.documentView=logDoc
        panel(logScroll);logScroll.isHidden=true;log.isHidden=true
        hud.scrollContainers.append(logScroll)
        conversationPanel.prepare(self);panel(conversationPanel);conversationPanel.isHidden=true
        journalPanel.prepare(self);panel(journalPanel);journalPanel.isHidden=true
        hud.interactiveContainers.append(journalPanel)
        horizonPanel.prepare(self);panel(horizonPanel);horizonPanel.isHidden=true
        hud.scrollContainers.append(horizonPanel.scroll)
        hud.interactiveContainers.append(horizonPanel)
        waterBudgetPanel.prepare(self);panel(waterBudgetPanel);waterBudgetPanel.isHidden=true
        hud.scrollContainers.append(waterBudgetPanel.scroll)
        hud.interactiveContainers.append(waterBudgetPanel)
        lineagePanel.prepare(self);panel(lineagePanel);lineagePanel.isHidden=true
        hud.interactiveContainers.append(lineagePanel)
        lifePanel.prepare(self);panel(lifePanel);lifePanel.isHidden=true
        hud.interactiveContainers.append(lifePanel)
        panel(top);panel(controls)
        panel(globeBar);globeBar.isHidden=true
        func add(_ id:Int,_ label:String,_ icon:String="",_ title:String="",speedPopup:Bool=false){
            let b:NSButton
            if speedPopup {
                let sb=SpeedButton(title:title,target:self,action:#selector(choose(_:)))
                sb.onRightClick={ [weak self] btn in self?.showSpeedPopup(btn) }
                b=sb
            } else {
                b=NSButton(title:title,target:self,action:#selector(choose(_:)))
            }
            b.isBordered=false;b.tag=id;b.toolTip=label;b.setAccessibilityLabel(label)
            b.contentTintColor = .white
            if !icon.isEmpty {
                b.image=NSImage(systemSymbolName:icon,accessibilityDescription:label)
                b.imagePosition=title.isEmpty ? .imageOnly:.imageLeading
            }
            (id==41 || id==901 || id==340 ? hud:id==28 ? top:controls).addSubview(b)
            buttons[id]=b
        }
        add(40,"世界の統計","chart.bar","時刻")
        add(6,"一時停止","pause.fill");add(7,"進行速度","","×1",speedPopup:true)
        add(8,"過去を再生（T）","clock.arrow.circlepath","")
        add(900,"観察・視点を切り替える","binoculars"," 観察")
        add(352,"時代と交通を開く　Z","clock.arrow.circlepath"," 時代")
        add(1,"食べ物を置く","takeoutbag.and.cup.and.straw"," 食事")
        add(2,"水を置く","drop"," 水")
        add(0,"操作を解除","xmark"," 解除")
        add(28,"外部AI連携を停止","stop.circle"," 外部AIを停止")
        add(41,"詳細を閉じる","xmark.circle.fill")
        add(901,"統計を閉じる","xmark.circle.fill")
        add(340,"7日間の水収支を開く","drop.fill"," 水収支")
        if let wb=buttons[340] {panel(wb)}
        for (id,label,icon,title) in [(911,"広島湾を選ぶ","","広島湾"),(912,"函館湾を選ぶ","","函館湾"),(913,"火山の有無を切り替える","mountain.2"," 火山無"),(914,"座標と範囲を入力","mappin.and.ellipse"," 座標…"),(915,"この場所で新しい世界を作成","checkmark.circle.fill"," この場所で作成"),(916,"元の世界に戻る","xmark"," 戻る")] {
            let b=NSButton(title:title,target:self,action:#selector(choose(_:)))
            b.isBordered=false;b.tag=id;b.toolTip=label;b.setAccessibilityLabel(label)
            b.contentTintColor = .white
            if !icon.isEmpty {
                b.image=NSImage(systemSymbolName:icon,accessibilityDescription:label)
                b.imagePosition = .imageLeading
            }
            if id==915 {
                b.wantsLayer=true;b.layer?.cornerRadius=13
                b.layer?.backgroundColor=NSColor.systemBlue.withAlphaComponent(0.75).cgColor
            }
            globeBar.addSubview(b)
            globeButtons[id]=b
        }
        scrub.target=self;scrub.action=#selector(seek);scrub.isContinuous=true
        scrub.setAccessibilityLabel("過去の時点")
        controls.addSubview(scrub)
        NSWorkspace.shared.notificationCenter.addObserver(self,selector:#selector(updateMaterial(_:)),name:NSWorkspace.accessibilityDisplayOptionsDidChangeNotification,object:nil)
        updateMaterial();refresh();resize()
    }
    func showSpeedPopup(_ sender:NSButton) {
        let menu=NSMenu()
        for (idx,rate) in rates.enumerated() {
            let item=menu.addItem(withTitle:Season.speedLabel(Int(rate)),action:#selector(menuCommand(_:)),keyEquivalent:"")
            item.target=self;item.tag=60+idx;item.state=speed==idx ? .on:.off
        }
        menu.popUp(positioning:nil,at:NSPoint(x:0,y:sender.bounds.height+6),in:sender)
        window?.makeFirstResponder(self)
    }
    func showObservePopup(_ sender:NSButton) {
        let menu=NSMenu()
        func addItem(_ title:String,_ tag:Int,_ enabled:Bool=true,_ checked:Bool=false) {
            let i=menu.addItem(withTitle:title,action:#selector(menuCommand(_:)),keyEquivalent:"")
            i.target=self;i.tag=tag;i.isEnabled=enabled;i.state=checked ? .on:.off
        }
        addItem("前の視点へ戻る　⌘[",200,viewpoints.history.canGoBack)
        addItem("次の視点へ進む　⌘]",201,viewpoints.history.canGoForward)
        addItem("この視点を登録　⌘D",202,canRegisterViewpoint)
        let savedSub=NSMenu(title:"登録した視点")
        savedSub.delegate=self
        menu.addItem(withTitle:savedSub.title,action:nil,keyEquivalent:"").submenu=savedSub
        let tourSub=NSMenu(title:"登録視点の巡回")
        tourSub.delegate=self
        menu.addItem(withTitle:tourSub.title,action:nil,keyEquivalent:"").submenu=tourSub
        menu.addItem(.separator())
        addItem("全景　G",9)
        addItem(world.hasBridge ? "橋のそば　R":"川のそば　R",10)
        addItem("住民を追う　L",42,world.population>0,follow != nil && !portraitMode)
        addItem("住民の人生　N",343,canOpenLifePanel,showLife)
        addItem(portraitMode && follow != nil ? "次の住民や犬猫の顔を見る　⇧L":"住民や犬猫の顔を見る　⇧L",52,!world.people.isEmpty,portraitMode && follow != nil)
        addItem("野生動物を追う　V",20,true,wildlifeID != nil)
        addItem("野鳥を追う　O",43,!Watch.slots(world).isEmpty,watchBird)
        menu.addItem(.separator())
        for title in ["野生動物を選ぶ","野鳥を選ぶ","港を眺める","小さな景色"] {
            let sub=NSMenu(title:title)
            sub.delegate=self
            menu.addItem(withTitle:title,action:nil,keyEquivalent:"").submenu=sub
        }
        menu.addItem(.separator())
        addItem("家系図　K",23,true,genealogy != nil)
        addItem("できごと　J",11,true,journal)
        addItem("住民の相談　A",26,true,showTalk)
        addItem("図鑑　Y",22,true,guide)
        addItem("生態系　B",19,true,census)
        addItem("水収支（7日）",340,true,showWaterBudget)
        addItem("ため池・水路を見る",341,world.waterworksSpec.active,false)
        addItem("渓流と水中　⇧R",346,canGoOut,excursion?.river != nil)
        addItem("時代と交通　Z",352,canOpenHorizons,showHorizons)
        for lens in TownLens.allCases where world.horizons.reached(lens.gate) {
            addItem(lens.action,lens.rawValue,canGoOut,excursion?.town==lens)
        }
        addItem("住まいを見る",342,canObserveHomes,false)
        addItem(excursion?.home==nil ? "家の中を見る　E":"外に戻る　E",344,canVisitRoom,excursion?.home != nil)
        if canChangeStorey {addItem("階を移る　⇧E",345,true,false)}
        menu.popUp(positioning:nil,at:NSPoint(x:0,y:sender.bounds.height+6),in:sender)
        window?.makeFirstResponder(self)
    }
    func closeDetails(cancelLifeJump:Bool=true){
        // A calendar request can run for years. Closing its controls
        // (including Esc and switching panels) is always a stop as well.
        if showHorizons && targetEra != nil {stopCalendar(arrived:false)}
        if showLife {
            showLife=false
            lifePanel.dismiss(cancelJump:cancelLifeJump)
        }
        autoTalkEnd=nil
        guide=false;journal=false;census=false;genealogy=nil;showTalk=false;watchTalk=false;showWaterBudget=false;showHorizons=false
        renderer.compareLineage=nil
    }
    func back(){
        if creation != nil {finishCreation()}
        else if !log.isHidden || !chart.isHidden || !conversationPanel.isHidden || !journalPanel.isHidden || !lineagePanel.isHidden || !waterBudgetPanel.isHidden || showLife || showHorizons {
            if pendingMoment != nil {cancelMomentJump()}
            closeDetails()
        }
        else if let origin=excursion?.phoneOrigin {reopenPhone(origin)}
        else if excursion?.phone != nil {leavePhone()}
        else if excursion?.monitor != nil {monitorBack()}
        else if excursion != nil {finishExcursion()}
        else if viewpointTour.isRunning {stopViewpointTour(keepResume:true)}
        else if summaryOpen {summaryOpen=false}
        else if tool != 0 {command(0)}
        else if renderer.underground.mode != 0 {command(9)}
        else if follow != nil || wildlifeID != nil || inspectedLot != nil || watchBird || watchFerry || watchTalk || closeLook != nil {
            let wasVeryClose = closeLook != nil && renderer.camera.radius<0.8
            detachCameraTracking(keepDetails:true)
            if !testing && wasVeryClose {
                var pulled=renderer.camera
                pulled.radius=max(2.5,pulled.radius)
                pulled.pitch=max(0.18,pulled.pitch)
                transitionCamera(to:pulled)
            }
        }
        else if replay != nil {command(8)}
        else if hudHidden {command(15)}
        else if !testing {
            let home=defaultCamera
            if distance(renderer.camera.center,home.center)>1.5 || abs(renderer.camera.radius-home.radius)>5 {
                command(9)
            }
        }
        refresh()
    }
    func resetForTarget() {
        finishExcursion()
        viewpointTour.stop(keepResume:true)
        clearTourVisualTransition()
        closeDetails();summaryOpen=false
        tool=0;renderer.preview = .zero;updateToolCursor()
        renderer.underground.mode=0;renderer.clearPortrait();renderer.resetWeatherBlend();portraitMode=false
        wildlifeID=nil;inspectedLot=nil;genealogy=nil;showTalk=false;watchTalk=false;guide=false;watchBird=false;watchFerry=false
        closeLook=nil;follow=nil;followSpringRadius=nil
    }
    @objc func menuCommand(_ sender:NSMenuItem){command(sender.tag)}
    @objc func choose(_ sender:NSButton){ command(sender.tag==0 && renderer.underground.mode != 0 ? 9:sender.tag);window?.makeFirstResponder(self) }
    func command(_ j:Int){
        if j==346 {openRiver();return}
        if let lens=TownLens(rawValue:j) {showTown(lens);return}
        if j==352 {toggleHorizons();return}
        if j==353 {
            renderer.showLandscape.toggle()
            if !testing {UserDefaults.standard.set(!renderer.showLandscape,forKey:"satoyama-wooden-base")}
            refresh()
            return
        }
        if j==344 {
            if excursion?.home != nil {finishExcursion();refresh()} else {enterRoom()}
            return
        }
        if j==345 {nextRoom(storey:true);return}
        // N needs the identity under the room lens before it decides whether to leave.
        if j==343 {toggleLifePanel();return}
        if excursion != nil && !([5,6,7,12,13,14,15,24,27,28,35,45,900,901].contains(j) ||
            (60..<(60+Season.rates.count)).contains(j) || (200...339).contains(j)) {
            finishExcursion()
        }
        if renderer.underground.mode != 0 && (1...4).contains(j) {say("地上に戻ってから操作してください");return}
        let familyFromLife=j==23 && showLife ? lifePanel.visibleID:nil
        let preJumpPose=currentViewpointPose()
        if hudHidden && [1,2,3,4,8,11,16,19,22,23,26,40,340].contains(j) {command(15)}
        if j==8 && showLife && replay != nil {lifePanel.returnToLive(keepOpen:false);return}
        if [11,19,22,23,26,340].contains(j) {
            let open=(j==11 && journal)||(j==19 && census)||(j==22 && guide)||(j==23 && genealogy != nil)||(j==26 && showTalk)||(j==340 && showWaterBudget)
            closeDetails();summaryOpen=false;tool=0;renderer.preview = .zero
            if open {refresh();return}
        }
        if [0,1,2,3,4,8,9,10,17,18,20].contains(j) {closeDetails();summaryOpen=false}
        if [9,10,20].contains(j) {tool=0;renderer.preview = .zero}
        if j==9 || j==10 {renderer.underground.mode=0;renderer.clearPortrait();portraitMode=false}
        if j<=4 || [8,9,10,17,18,19,20].contains(j) {if j != 20 {wildlifeID=nil};inspectedLot=nil;genealogy=nil;showTalk=false;watchTalk=false;guide=false;watchBird=false;watchFerry=false}
        if j<=4 || [8,9,10,17,18,20,44].contains(j){closeLook=nil}
        switch j {
        case 0...4:
            if replay==nil { tool=tool==j ? 0:j;until=0;releaseFollow();renderer.preview = .zero;updateToolCursor() }
            if tool>0 { say(actions[tool]+"　場所をクリック　右クリック / Esc で解除") }
        case 5: if replay==nil { archive.inject(5,.zero) }
        case 46: exportMovie()
        case 47: trackConversation()
        case 48: reviewConversation()
        case 49: startNaturalHere()
        case 900:
            if let btn=buttons[900] {showObservePopup(btn)}
        case 901:
            summaryOpen=false
        case 911: planetKey("1")
        case 912: planetKey("2")
        case 913: planetKey("3")
        case 914: planetKey("e")
        case 915: beginWorld()
        case 916: finishCreation()
        case let key where CloseLook(rawValue:key) != nil:
            guard let entry=CloseLook(rawValue:j) else {return}
            let sites=cachedCloseLooks(entry)
            guard !sites.isEmpty else {say("今は見つかりません");return}
            var selected=0
            if let old=closeLook,old.kind==entry {
                if entry.follows {selected=(old.site+1)%sites.count}
                else if let at=sites.firstIndex(where:{distance_squared($0.center,old.base.center)<0.0001}) {
                    selected=(at+1)%sites.count
                }
            }
            let view=sites[selected]
            if let from=preJumpPose {viewpoints.history.recordBeforeJump(from:from,to:view.viewpointPose,in:world)}
            resetForTarget();until=0
            transitionCamera(to:view);closeLook=(entry,selected,view)
        case 50,51:
            guard world.setting.coastline && world.hasHarbour,
                  j==50 || !world.setting.volcano else {return}
            let target=j==50 ? Passage.camera(world,renderer.fraction):Passage.quay
            if let from=preJumpPose {viewpoints.history.recordBeforeJump(from:from,to:target.viewpointPose,in:world)}
            resetForTarget();until=0
            if j==50 {
                watchFerry=true
                transitionCamera(to:target)
            } else {transitionCamera(to:target)}
        case 6: if targetEra != nil {stopCalendar(arrived:false)} else {frozen.toggle()}
        case 7: chooseSpeed(speed>=Self.watchRates.count-1 ? 0:speed+1)
        case 8:
            if targetEra != nil {stopCalendar(arrived:false)}
            viewpointTour.stop(keepResume:true)
            clearTourVisualTransition()
            stopTalk()
            if replay==nil {
                save()
                let first=archive.snapshots.first?.world.tick ?? 0
                let start=archive.world.season != nil || first<=600 ? 0:first
                replay=archive.past(archive.migration?.world.tick ?? start)
                speed=2; follow=nil;tool=0;renderer.preview = .zero;updateToolCursor()
                until=0
                frozen=false;carry=0;previous=world;renderer.resetWeatherBlend()
                resize()
            } else {
                returnToPresent(keepJournalOpen:false,announce:true)
                return
            }
        case 9:
            viewpointTour.stop(keepResume:true)
            clearTourVisualTransition()
            let target=defaultCamera
            if let from=preJumpPose {viewpoints.history.recordBeforeJump(from:from,to:target.viewpointPose,in:world)}
            renderer.resetWeatherBlend();follow=nil;followSpringRadius=nil;transitionCamera(to:target)
        case 10:
            viewpointTour.stop(keepResume:true)
            clearTourVisualTransition()
            let target=Camera()
            if let from=preJumpPose {viewpoints.history.recordBeforeJump(from:from,to:target.viewpointPose,in:world)}
            renderer.resetWeatherBlend();follow=nil;followSpringRadius=nil;transitionCamera(to:target)
        case 11: journal.toggle()
        case 12: if !testing { notices.settings(preferences.notifications) }
        case 13: sound.muted.toggle()
        case 14: if replay==nil { save(true) } else { say("過去再生中は保存しません") }
        case 21:toggleTalk()
        case 22: watchTalk=false;showTalk=false;guide.toggle();genealogy=nil;census=false;journal=false;if guide {syncSelectedLineageOnOpen()}
        case 23:
            showTalk=false;guide=false
            if let id=familyFromLife {selectFamily(Selection(group:0,id:id))}
            else {familyToggle()}
        case 24:preferences.show()
        case 28:localAccess(0)
        case 40:summaryOpen.toggle();closeDetails()
        case 41:closeDetails()
        case 42:
            let residents=world.people.indices.filter{world.people[$0].species==0}
            guard !residents.isEmpty else {say("人がやってくる前です　V で野生動物を追えます");return}
            let nextIndex:Int
            if let f=follow,let at=residents.firstIndex(of:f) {
                nextIndex=residents[(at+1)%residents.count]
            } else {
                nextIndex=residents[0]
            }
            let target=world.entranceView(world.people[nextIndex]) ??
                Camera(center:pos(world.people[nextIndex].p)+up,yaw:1.25,pitch:0.25,radius:4)
            if let from=preJumpPose {viewpoints.history.recordBeforeJump(from:from,to:target.viewpointPose,in:world)}
            resetForTarget()
            follow=nextIndex
            transitionCamera(to:target)
        case 52:
            // Keep the current actor on the first press. Cycle people, dogs and
            // cats in turn thereafter so a village can't bury the pets.
            let w=world
            guard !w.people.isEmpty else {say("まだ住民や犬猫はいません　V で野生動物を追えます");return}
            let kinds=(0...2).map{species in w.people.indices.filter{w.people[$0].species==species && w.people[$0].passage==nil}}
            let order=(0..<(kinds.map(\.count).max() ?? 0)).flatMap{row in
                kinds.compactMap{ $0.indices.contains(row) ? $0[row]:nil }
            }
            guard !order.isEmpty else {say("今はみんな屋内です　L で家の様子を見られます");return}
            var k=0
            if let follow,let at=order.firstIndex(of:follow) {
                k=portraitMode ? (at+1)%order.count:at
            }
            let target=Camera.portrait(w,w.people[order[k]])
            if let from=preJumpPose {viewpoints.history.recordBeforeJump(from:from,to:target.viewpointPose,in:world)}
            resetForTarget();until=0
            follow=order[k];portraitMode=true;renderer.portraitLens.begin()
            transitionCamera(to:target)
        case 43,100...109:
            let slots=Watch.slots(world)
            if !slots.isEmpty && (j==43 || slots.contains(j-100)) {
                let next=watchBird ? ((slots.firstIndex(of:birdSlot) ?? -1)+1)%slots.count:0
                if let from=preJumpPose {viewpoints.history.recordBeforeJump(from:from,to:nil,in:world)}
                resetForTarget();until=0;watchBird=true;birdSlot=j==43 ? slots[next]:j-100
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
            if j==37 {syncSceneryViewpoints(flush:false)}
            if sceneryFeed.set(j==37,archive) {
                say(j==37 ? "この世界の景色を自動反映します":"自動反映を止めて内蔵の景色に戻しました")
            } else {say("景色を共有できませんでした")}
        case 35:togglePanel()
        case 30...33:localAccess(j-30);preferences.sync()
        case 25:presentAtlas()
        case 26:watchTalk=false;showTalk.toggle();tool=0;renderer.preview = .zero;updateToolCursor();genealogy=nil;guide=false;journal=false;census=false
        case 27:toggleMotion()
        case 16:slots(buttons[40]!)
        case 17,18:
            viewpointTour.stop(keepResume:true)
            clearTourVisualTransition()
            if let from=preJumpPose {viewpoints.history.recordBeforeJump(from:from,to:nil,in:world)}
            cameraTransition=nil;tool=0;follow=nil;wildlifeID=nil;inspectedLot=nil;renderer.preview = .zero;updateToolCursor()
            renderer.underground.mode=j-16;renderer.camera=renderer.underground.camera
        case 19:census.toggle()
        case 20,120...127:
            let kind=Species(rawValue:j-120)
            let animals=world.ecology.animals.filter{ $0.canObserve && (kind==nil || $0.species==kind) }
            if !animals.isEmpty {
                let next:Critter
                if let index=animals.firstIndex(where:{$0.id==wildlifeID}) {
                    next=animals[(index+1)%animals.count]
                } else if kind == .sparrow, let nested=SparrowNesting.preferredObserved(world) {
                    next=nested
                } else if kind != nil {
                    next=animals[renderer.wildlifeEntry(animals,world)]
                } else {next=animals[0]}
                let target=(next.species == .sparrow ? SparrowNesting.eaveCamera(world,next,FieldBird.sparrowCenter(world,next,world.seconds,next.size(world.wildTime)),after:nil,elapsed:0,reduced:reduceMotion):nil) ?? renderer.wildlifeLens(next,world)
                if let from=preJumpPose {viewpoints.history.recordBeforeJump(from:from,to:target.viewpointPose,in:world)}
                resetForTarget()
                wildlifeID=next.id
                transitionCamera(to:target)
            } else {say("いま観察できる個体はいません")}
        case 200:goBackViewpoint()
        case 201:goForwardViewpoint()
        case 202:registerCurrentViewpoint()
        case 210..<(210+ViewpointBook.maxBookmarks):recallViewpoint(at:j-210)
        case 230..<(230+ViewpointBook.maxBookmarks):overwriteViewpoint(at:j-230)
        case 250..<(250+ViewpointBook.maxBookmarks):renameViewpoint(at:j-250)
        case 270..<(270+ViewpointBook.maxBookmarks):removeViewpoint(at:j-270)
        case 290:removeAllViewpoints()
        case 300...339:_=handleViewpointTourCommand(j)
        case 340:showWaterBudget.toggle()
        case 341:observeWaterworks()
        case 342:observeNextHome()
        case 15: hudHidden.toggle();hud.isHidden=hudHidden;renderer.showScale = !hudHidden;tool=0;renderer.preview = .zero;updateToolCursor()
        default: break
        }
        refresh()
    }
    @objc func seek(){
        guard replay != nil else { return }
        if showLife {lifePanel.willScrub();releaseFollow()}
        pendingMoment?.job.cancel();pendingMoment=nil;activeMoment=nil
        pendingLineagePostAction=nil;renderer.compareLineage=nil
        renderer.resetWeatherBlend()
        let target=Int(scrub.doubleValue)
        if archive.world.season != nil && !testing {
            jump?.cancel()
            jump=ReplayJump(archive,target)
        } else {
            replay=archive.past(target);previous=world;carry=0
        }
        refresh()
        window?.makeFirstResponder(self)
    }
    func say(_ message:String,_ seconds:Double=3){ status=message; until=CACurrentMediaTime()+seconds }
    func refresh(){
        if hudHidden || watchPanel != nil { return }
        let w=world
        let chartHidden=creation != nil || genealogy?.group != 0
        chart.isHidden=chartHidden
        if !chartHidden {
            let ck=w.tick/10
            if ck != lastChartKey || genealogy?.id != lastChartID {
                chart.needsDisplay=true;lastChartKey=ck;lastChartID=genealogy?.id
            }
        }
        top.isHidden=agentMode==0;controls.isHidden=creation != nil
        globeBar.isHidden = creation==nil || creatingAt != nil
        info.isHidden=creation==nil && !summaryOpen
        if let g=creation {
            conversationPanel.isHidden=true
            journalPanel.isHidden=true
            waterBudgetPanel.isHidden=true
            horizonPanel.isHidden=true
            lineagePanel.isHidden=true
            lifePanel.isHidden=true
            log.isHidden=true;scrub.isHidden=true;note.isHidden=false
            info.stringValue=String(format:"%.5f°, %.5f°　幅 %.1f km　種 %llu\n%@",g.lat,g.lon,g.width,g.seed,regionMessage)
            globeButtons[913]?.title=volcanic ? " 火山有":" 火山無"
            note.stringValue=creatingAt != nil ? "世界を生成中　クリック / 空白キーでスキップ":"ドラッグで回転・クリックで選択　± 範囲　Z 寄る　↵ 作成　Esc 戻る"
            lastLayoutKey=""
            alignGlass()
            return
        }
        let stamp=w.clockLabel
        let view=(effectiveRate>=86_400 && !frozen ? "昼景":w.rain ? "雨":"晴")
        let numbers=w.isWilderness ? "野生動物 \(w.ecology.animals.count)匹　住民はまだいません":"人口 \(w.population)人　定員 \(w.housing)人　 食料 \(Int(w.food))　 水 \(Int(w.water))　 技術 \(Int(w.tech))"
        let infoText="\(replay==nil ? "現在":"過去")　〈\(w.settlement)〉　\(w.day)日目 \(stamp)　\(view)\n"+numbers
        if info.stringValue != infoText {info.stringValue=infoText}
        let when=jump.map{" … "+$0.date} ?? " \(replay==nil ? "":"過去 ")\(w.day)日目  \(stamp)"
        if buttons[40]?.title != when {
            buttons[40]?.title=when
            buttons[40]?.setAccessibilityLabel("世界の統計"+when)
        }
        let cancelLabel=tool>=3 ? actions[tool]+"を解除":(tool==1 || tool==2 ? "解除":"地上に戻る")
        if buttons[0]?.title != " "+cancelLabel {
            buttons[0]?.setAccessibilityLabel(cancelLabel)
            buttons[0]?.title=" "+cancelLabel
        }
        let aiTitle=" 外部AI "+["切","観察","世話","全操作"][agentMode]+" ・停止"
        if buttons[28]?.title != aiTitle {buttons[28]?.title=aiTitle}
        let speedLabel=expressCalendar ? "最速":Season.speedLabel(effectiveRate,short:true)
        if buttons[7]?.title != speedLabel {
            buttons[7]?.title=speedLabel
            buttons[7]?.setAccessibilityValue(expressCalendar ? "年表の目的の日まで最速で進む":Season.speedLabel(effectiveRate))
        }
        let speedTip=expressCalendar ? "計算できる速さで進む　クリックで等速・右クリックで速度選択":effectiveRate>=3600 ? Season.speedLabel(effectiveRate)+"　クリックで等速・右クリックで速度選択":"倍率を切り替える（F）・右クリックで速度一覧"
        if buttons[7]?.toolTip != speedTip {buttons[7]?.toolTip=speedTip}
        buttons[1]?.isEnabled=replay==nil;buttons[2]?.isEnabled=replay==nil
        let pastTitle=replay==nil ? "":" 現在へ"
        let pastTip=replay==nil ? "過去を再生（T）":"現在へ戻る（T）"
        if buttons[8]?.toolTip != pastTip {
            buttons[8]?.title=pastTitle
            buttons[8]?.toolTip=pastTip
            buttons[8]?.setAccessibilityLabel(pastTip)
            buttons[8]?.image=NSImage(systemSymbolName:replay==nil ? "clock.arrow.circlepath":"forward.end",accessibilityDescription:pastTip)
            buttons[8]?.imagePosition=replay==nil ? .imageOnly:.imageLeading
        }
        let pauseTitle=frozen ? "再開":"一時停止"
        if buttons[6]?.toolTip != pauseTitle {
            buttons[6]?.toolTip=pauseTitle
            buttons[6]?.setAccessibilityLabel(pauseTitle)
            buttons[6]?.image=NSImage(systemSymbolName:frozen ? "play.fill":"pause.fill",accessibilityDescription:pauseTitle)
            buttons[6]?.imagePosition = .imageOnly
        }
        if lastToolStyle != tool || lastToolScale != guiScale {
            lastToolStyle=tool;lastToolScale=guiScale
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
        }
        scrub.isHidden=replay==nil
        if replay != nil {
            scrub.minValue=Double(archive.migration?.world.tick ?? 0);scrub.maxValue=Double(max(archive.world.tick,1));scrub.doubleValue=Double(jump?.target ?? w.tick)
        }
        var nextLogHidden = true
        var nextLogText = ""
        if census {
            let regional=w.community.values.filter{$0>0.072}.count
            nextLogHidden=false
            let eco=w.ecology
            nextLogText="\n生き物　地域個体群 \(regional)種\n"+Species.allCases.map{ s in
                s.name+"　"+String(eco.animals.filter{$0.species==s}.count)
            }.joined(separator:"\n")+"\n出生 \(eco.count.births)　捕食 \(eco.count.caught)\n餓死 \(eco.count.starved)　老衰 \(eco.count.aged)\n草 \(Int(eco.grass))　水生餌 \(Int(eco.plankton))"
        }
        if let s=genealogy {nextLogHidden=s.group==0;nextLogText="\n"+s.text(w)}
        if autoTalkEnd != nil,let window {
            let cursor=hud.convert(window.mouseLocationOutsideOfEventStream,from:nil)
            fadeConversation(at:CACurrentMediaTime(),hover:conversationPanel.frame.contains(cursor))
        }
        conversationPanel.isHidden = !showTalk
        journalPanel.isHidden = !journal
        waterBudgetPanel.isHidden = !showWaterBudget
        horizonPanel.isHidden = !showHorizons
        lineagePanel.isHidden = !guide
        lifePanel.isHidden = !showLife
        validateActiveLineageComparison()
        if showTalk {
            nextLogHidden=true
            if let job=w.council, job.complete, w.tick-job.at>24 {watchTalk=false}
        }
        if showHorizons || showWaterBudget || journal || guide || showLife {nextLogHidden=true}
        log.isHidden=nextLogHidden
        var logChanged=false
        if !nextLogHidden && log.stringValue != nextLogText {
            log.stringValue=nextLogText
            logChanged=true
        }
        var msg=CACurrentMediaTime()<until ? status:""
        if let j=follow,w.people.indices.contains(j),
           !showLife || portraitMode || w.people[j].identity != lifePanel.visibleID {
            let a=w.people[j]
            let who=w.resident(a).map{"\($0.name) #\($0.id+1)"} ?? ((a.species==1 ? "犬":"猫")+" #"+String(a.pet?.id ?? 0))
            if let door=a.passage {
                let state=door.inside ? "家で休んでいる":(door.leaving ? "家を出るところ":"家に入るところ")
                msg="追跡　\(who)　\(state)　Esc 解除"
            } else if portraitMode {
                let modeLabel=renderer.portraitLens.isAutomatic ? "自動":"手動"
                msg="顔観察（\(modeLabel)）　\(who)　⇧L 次へ　Esc 解除"
            } else if let response=w.fieldWitness(a) {
                msg="追跡　\(who)　\(a.intent)　\(response)　Esc 解除"
            } else {
                msg="追跡　\(who)　\(a.intent)　空腹 \(Int(a.hunger*100))%　渇き \(Int(a.thirst*100))%　Esc 解除"
            }
        }
        if let id=wildlifeID,let a=w.ecology.animals.first(where:{$0.id==id}) {
            let parents=a.mother==0 ? "初代":"親 #\(a.mother)・#\(a.father)"
            msg="\(a.species.name) #\(id)　\(a.state)　生後 \((w.wildTime-a.born)/80)日　\(parents)　Esc 解除"
            if let response=w.fieldWitness(a) {
                msg="\(a.species.name) #\(id)　\(a.state)　\(response)　Esc 解除"
            }
        }
        if let tourLine=viewpointTourStatusLine,msg.isEmpty {
            msg=tourLine
        }
        if let look=closeLook,msg.isEmpty {
            msg="観察　\(look.kind.title)　Esc 解除"
        }
        if let lot=inspectedLot,msg.isEmpty {
            if let label=w.farmStatusLabel(lot) {msg=label}
            else if let label=w.housingLabel(lot) {msg=label+(w.builtDoor(lot) ? "　E 家の中":"")+"　Esc 解除"}
            else {inspectedLot=nil}
        }
        if let s=genealogy,s.group==0,follow==nil {msg="家系記録 #\(s.id+1)　追跡なし"}
        if renderer.underground.mode != 0 {msg=renderer.underground.label+"　W 浸透"}
        if let s=genealogy,s.group != 0,follow==nil,wildlifeID==nil,!watchBird {msg="家系記録 #\(s.id)　追跡なし"}
        if watchFerry && msg.isEmpty {
            let f=w.ferry
            let state=(55..<330).contains(f.phase) ? "対岸へ":(400..<675).contains(f.phase) ? "帰り道":"停泊中"
            msg="渡し船　"+state+"　乗客 "+String(f.passengers)+"人　積み荷 "+String(Int(f.cargo))+"　Esc 解除"
        }
        if watchBird && msg.isEmpty {
            if birdSlot==4,let a=w.ecology.animals.first(where:{$0.id==observedSparrow}) {
                let stage=SparrowNesting.stageLabel(w,a)
                let bay=w.community.north ? "函館湾":"広島湾"
                msg="\(bay) ・ スズメ #\(a.id)　\(stage)　\(a.state)"
                if genealogy==nil && !guide && !showTalk {msg+="　Tab 次の一羽　K 家系　O 次の鳥　Esc 解除"}
            } else if let why=w.fieldReaction(slot:birdSlot) {
                msg=Watch.title(w,birdSlot)+"　"+why+"　O 次の鳥　Esc 解除"
            } else {msg=Watch.title(w,birdSlot)+"　O 次の鳥　Esc 解除"}
        }
        if let view=outingCaption(w),until<=CACurrentMediaTime() {msg=view}
        if let target=targetEra,replay==nil {
            let purpose=lastUseSearch != nil ? "家で使う時に停止":"\(target.rawValue+1)日目で停止"
            msg=(expressCalendar ? "最速で早送り中　":"早送り中　")+purpose+"　空白キーか Esc で中止"
        }
        if stats { msg=String(format:"%.1f fps　%d × %d",measured,Int(drawableSize.width),Int(drawableSize.height)) }
        if readonly { msg="保存データの競合または読込エラー　上書きを停止しました" }
        if let j=follow,w.people.indices.contains(j),let key=w.people[j].actorKey,
           let e=w.sips?.last(where:{$0.actor==key && $0.selected==true && w.tick-$0.tick<72}) {
            msg+="　給水を飲んだ "+String(Int(e.before*100))+"→"+String(Int(e.after*100))+"%"
        }
        if tool==1 || tool==2 {msg=actions[tool]+"　場所をクリック　右クリック / Esc で解除"}
        if tool>=3 {msg=actions[tool]+"　範囲を確認してクリック　右クリック / Esc で解除"}
        if tool==0 && msg.hasSuffix("Esc で解除") {msg=""}
        let noteChanged = note.stringValue != msg || note.isHidden != msg.isEmpty
        if noteChanged {note.stringValue=msg;note.isHidden=msg.isEmpty}
        let layoutKey="\(bounds.width)x\(bounds.height)|\(tool)|\(replay != nil)|\(effectiveRate>=3600)|\(w.day>=1000)|\(agentMode>0)|\(info.isHidden)|\(chart.isHidden)|\(log.isHidden)|\(showTalk)|\(journal)|\(guide)|\(showWaterBudget)|\(showLife)|\(showHorizons)|\(renderer.compareLineage ?? -1)|\(renderer.underground.mode)|\(note.isHidden)|\(note.stringValue.count)"
        if layoutKey != lastLayoutKey || logChanged || noteChanged || showTalk || journal || guide || showWaterBudget || showLife || showHorizons {
            lastLayoutKey=layoutKey
            alignGlass()
        }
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
    // Called only on app termination (`applicationWillTerminate`).
    // Cancels any in-flight past jump and quietly closes read-only replay so
    // unsaved live progress in `archive` is persisted via `save()` while never
    // writing past replay state and preserving readonly/conflict/sharing guards.
    // Advances `archive.lastWall` identically to `returnToPresent` when no real
    // absence catch-up is pending, so past-browsing time is not replayed as absence.
    @discardableResult
    func saveForTermination(at now:Date=Date())->Bool {
        if replay != nil || pendingMoment != nil || activeMoment != nil || jump != nil {
            pendingMoment?.job.cancel()
            pendingMoment=nil
            pendingLineagePostAction=nil
            jump?.cancel()
            jump=nil
            activeMoment=nil
            momentReturn=nil
            conversationReturn=nil
            replay=nil
            previous=archive.world
            excludeReplayBrowseTimeFromWallClock(at:now)
        }
        return save()
    }
    // Called once per draw. Only a delivered state can be seen or saved.
    // Continuous rendering, menus and the pause key never wait on this worker.
    private func advanceExpress(_ destination:Horizons.Chapter) {
        guard let time=archive.world.season else {stopCalendar(arrived:false);return}
        let end=destination.rawValue*Season.day
        if time.elapsed>=end {stopCalendar(arrived:true);return}
        if ahead==nil {ahead=CalendarRun(archive,to:destination.rawValue)}
        guard let run=ahead,run.slot==archive.id,run.destination==end,
              var next=run.take(),let clock=next.world.season,
              clock.elapsed>time.elapsed,clock.elapsed<=end else {return}
        let actor=follow.flatMap {world.people.indices.contains($0) ? world.people[$0].actorKey:nil}
        next.lastWall=archive.lastWall
        calendarWrite=true
        archive=next
        calendarWrite=false
        if let actor {follow=world.people.firstIndex{$0.actorKey==actor}}
        previous=world;carry=0;glance=nil
        if clock.elapsed==end {stopCalendar(arrived:true)}
    }
    func advance(_ dt:Double){
        guard !frozen && jump==nil else { return }
        if let goal=targetEra,replay==nil {
            guard !readonly else {stopCalendar(arrived:false);return}
            if expressCalendar && lastUseSearch==nil {
                if dt>0 {advanceExpress(goal)}
                return
            }
        }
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
                if let goal=targetEra,let time=archive.world.season {
                    let remaining=(lastUseSearch ?? goal.rawValue*Season.day)-time.elapsed
                    if remaining>0 {archive.advanceCalendar(min(span,remaining),reset:false)}
                } else if span==1 {archive.forward()} else {archive.advanceCalendar(span,reset:false)}
                if archive.world.setting.sparrowVersion == nil { archive.upgradeSparrows() }
            }
            if let j=follow,previous.people.indices.contains(j),let key=previous.people[j].actorKey {
                follow=world.people.firstIndex{$0.actorKey==key}
            }
            if let destination=targetEra,replay==nil,world.horizons.days>=destination.rawValue {
                if let limit=lastUseSearch {
                    if checkedHomeUse(destination,limit) {break}
                } else {
                    stopCalendar(arrived:true)
                    break
                }
            }
        }
    }
    // During sleep or a covered window there may be no draws. Reuse the
    // on-disk catch-up path so this cannot magnify a long pause.
    private func liveFrame(_ dt:Double) {
        if replay != nil {
            if !stillUI {advance(dt)}
            return
        }
        guard !testing,!readonly,let cursor=archive.lastWall else {
            if creation==nil && !stillUI {advance(dt)}
            return
        }
        advanceClock(dt,now:Date().timeIntervalSince1970*10,cursor:cursor)
    }
    var hasUnappliedAbsence:Bool {
        guard let through=returnThrough,let last=archive.lastWall else {return false}
        return through>last
    }
    func advanceClock(_ dt:Double,now:Double,cursor:Int) {
        let held=frozen || creation != nil || replay != nil || stillUI
        if let date=returnThrough,cursor>=date {returnThrough=nil}
        let plan=LiveClock.plan(now,cursor,effectiveRate,paused:held,opened:returnThrough)
        if case let .catchUp(limit)=plan {
            if talkTask != nil {stopTalk()}
            let actor=follow.flatMap { world.people.indices.contains($0) ? world.people[$0].actorKey:nil }
            // A covered window may have missed the selected date. Pause at
            // that date even when no frame was drawn. Never trim an absence
            // that had already started before the player opened the village.
            var budget=limit
            let target=returnThrough==nil ? targetEra:nil
            if let target,let time=world.season {
                budget=min(budget,max(0,(lastUseSearch ?? target.rawValue*Season.day)-time.elapsed))
            }
            let elapsed=archive.resume(at:Int(now),limit:budget)
            follow=actor.flatMap { key in world.people.firstIndex{$0.actorKey==key} }
            previous=world;carry=0
            if elapsed>=600 {archive.lastRead=archive.serial;journalHeadline=JournalHeadline.resolve(in:archive,elapsed:elapsed);say(archive.returnMessage(elapsed),5)}
            if let target,let time=world.season {
                if let end=lastUseSearch {
                    if checkedHomeUse(target,end) {archive.lastWall=Int(now)}
                } else if time.elapsed>=target.rawValue*Season.day {
                    stopCalendar(arrived:true)
                    archive.lastWall=Int(now)
                }
            }
            return
        }
        calendarWrite=true
        archive.lastWall=max(cursor,Int(now))
        calendarWrite=false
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
        guard let old=closeLook,old.kind.follows else {return}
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
    func centerTrackedActor(_ w:World,_ dt:Double) {
        if let j=follow,w.people.indices.contains(j) {
            if let view=w.entranceView(w.people[j]) {
                renderer.camera=view
                return
            }
            let target=pos(w.people[j].p)+up*(w.resident(w.people[j])?.stature(w.familyTime) ?? 0.39)
            renderer.camera.center+=(target-renderer.camera.center)*min(1,Float(dt)*9)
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
        if pendingMoment != nil {
            _=pollMomentReplay(wait:false)
        } else if let seek=jump,let completed=seek.result(in:archive.id) {
            replay=completed;previous=world;carry=0;renderer.resetWeatherBlend()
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
        }
        if now-timer>=1 { measured=Double(frames)/(now-timer);timer=now;frames=0 }
        let t=Float(carry)
        let w=world.interpolated(from:previous,t)
        renderer.fraction=t
        if !heldCameraKeys.isEmpty && creation==nil && renderer.underground.mode==0 && dt>0 {
            let speed=Float(max(260,bounds.height*0.52))*Float(dt)
            var dx:Float=0,dy:Float=0
            if heldCameraKeys.contains(123) {dx+=speed}
            if heldCameraKeys.contains(124) {dx-=speed}
            if heldCameraKeys.contains(126) {dy+=speed}
            if heldCameraKeys.contains(125) {dy-=speed}
            if dx != 0 || dy != 0 {panCamera(dx:dx,dy:dy)}
        }
        stepViewpointTourFrame(at:now)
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
        centerTrackedActor(w,dt)
        if renderer.underground.mode != 0 {renderer.camera=renderer.underground.camera; if renderer.showWater && renderer.underground.mode==1 {renderer.camera.radius=27;renderer.camera.center.x=4}}
        if !testing && now-soundAt>(excursion?.town != nil ? 0.020:0.05) {
            soundAt=now
            let fade:Float=creation==nil ? 1:smooth(0.23,0.89,renderer.transition)
            let perspective=JourneySound(w,excursion,fraction:t,paused:frozen,rate:effectiveRate)
            sound.update(w,camera:excursion?.lens ?? renderer.camera,time:w.seconds+(t-1)*0.1,
                         fade:fade,paused:frozen || (creation != nil && creatingAt == nil),
                         steadyDaylight:renderer.steadyDaylight,
                         underground:renderer.underground.mode != 0,
                         trackedSparrow:watchBird && birdSlot==4 ? observedSparrow:wildlifeID,
                         trackedSlot:watchBird ? birdSlot:nil,travel:perspective)
        }
        // Never block AppKit's main thread when 3 GPU frames are already in flight during interactive play.
        if !testing && measurements==nil {
            guard gate.wait(timeout:.now()) == .success else { skippedBusyFrames+=1; return }
            guard let drawable=currentDrawable else { gate.signal(); return }
            renderLiveFrame(w,t,dt,now,drawable)
        } else {
            guard let drawable=currentDrawable else { return }
            gate.wait()
            renderLiveFrame(w,t,dt,now,drawable)
        }
    }
    // The interactive view and windowless studies use the same tracking and
    // occlusion correction. Only the interactive caller presents a drawable.
    func renderTrackedScene(_ w:World,_ t:Float,_ dt:Double,_ now:Double,_ texture:MTLTexture)->MTLCommandBuffer {
        let shot=excursionFrame(w,t,dt)
        let orbit=renderer.camera
        if let shot {
            followLift=0;followAngle=0;followSpringRadius=nil
            if let feed=shot.monitor,feed.enlarged {
                renderer.camera=feed.channel.camera
            } else {
                renderer.camera=shot.lens
                renderer.visiting=shot.home
                renderer.phone=shot.phone
                renderer.monitorChannel=shot.phone?.channel ?? shot.monitor?.channel
            }
            renderer.voyage=shot.trip
            renderer.airborne=shot.town == .drone || shot.town == .aircraft || shot.town == .railway || shot.town == .shuttle
        } else if let j=follow,w.people.indices.contains(j),renderer.underground.mode==0,
           let outside=w.entranceView(w.people[j]) {
            followLift=0;followAngle=0;followSpringRadius=nil
            renderer.camera=outside
        } else if let j=follow,w.people.indices.contains(j),renderer.underground.mode==0 {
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
                for k in w.people.indices where k != j && w.people[k].passage?.inside != true {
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
            let manualHold = (now - lastManualOrbitAt) < 3.5
            if wide>0 && orbit.radius<7 && a.species==0 && !watchTalk && !manualHold {
                // Find a shoulder-level view of the hands as well as the face.
                // Avoid pitching steeply above a cup when another resident passes.
                let inLife=showLife && a.identity==lifePanel.visibleID
                let scene=ConversationView(w,a,a,t,cachedPaving:renderer.currentPaving,singleTraffic:inLife)
                let limit:Float=reduceMotion ? 0.34:1.32
                var best=Float.infinity
                for angle:Float in [followAngle,0,0.35,-0.35,0.67,-0.67,1.02,-1.02,1.32,-1.32] where abs(angle)<=limit {
                    var candidate=orbit
                    candidate.yaw+=angle
                    let cost=scene.score(candidate.eye,traffic:inLife)+abs(angle)*0.44+abs(angle-followAngle)*0.36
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
            if wide<1 && !watchTalk {
                followSpringRadius=nil
                renderer.camera=observed
            } else {
                var clear=observed.unobstructed(w)
                if let prevR=followSpringRadius {
                    let rate:Float=clear.radius<prevR ? 18:5
                    clear.radius=prevR+(clear.radius-prevR)*min(1,Float(dt)*rate)
                }
                followSpringRadius=clear.radius
                renderer.camera=clear
            }
        } else {followLift=0;followAngle=0;followSpringRadius=nil}
        if let id=wildlifeID,renderer.underground.mode==0,
           let a=w.ecology.animals.first(where:{$0.id==id && $0.species == .fish}) {
            renderer.camera=orbit.channelLens(a.focus(w.seconds+(t-1)*0.1,in:w),slide:!reduceMotion)
        }
        renderer.glance = replay==nil && !frozen && useTalk && speed<=1 ? glance:nil
        renderer.portraitLens.elapsed=Float(dt)
        renderer.portraitLens.reduced=reduceMotion
        let weatherStep:Float=(!frozen && !testing && creation==nil && jump==nil && cameraTransition==nil) ? Float(dt):0
        // Retain the previous resolved, linear image until the train has
        // cleared a portal. Tours and other cameras never inherit this mix.
        let seat=shot?.trainSeat
        if let seat {
            renderer.saver=F(-1,0,smooth(0,1,seat.blend),0)
            renderer.captureTransition=seat.capture
            if seat.blend>=1 {renderer.outgoing=nil}
        }
        let cmd=renderer.draw(w,texture,portrait:watchTalk ? nil:follow,weatherFadeStep:weatherStep)
        if seat != nil {
            renderer.saver = .zero
            renderer.captureTransition=false
        }
        viewpointTour.markRenderedFrame()
        lastView = renderer.portraitView ?? renderer.camera
        renderer.visiting=nil
        renderer.monitorChannel=nil
        renderer.phone=nil
        renderer.voyage=nil
        renderer.airborne=false
        renderer.glance=nil
        renderer.camera=orbit
        return cmd
    }
    private func renderLiveFrame(_ w:World,_ t:Float,_ dt:Double,_ now:Double,_ drawable:CAMetalDrawable) {
        let cmd=renderTrackedScene(w,t,dt,now,drawable.texture)
        cmd.addCompletedHandler{ [gate] _ in gate.signal() }
        measurements?.sample(cmd,drawable)
        cmd.present(drawable);cmd.commit();frames+=1
    }
}
