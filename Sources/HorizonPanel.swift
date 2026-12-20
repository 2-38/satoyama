import AppKit

// The local calendar and the historical reference dates are deliberately
// kept in different columns. A late-developing village can skip a period.
enum TownLens:Int,CaseIterable {
    var moves:Bool {self != .street}
    case railway=347, aircraft, street, drone, shuttle=354, spacecraft=351
    var title:String {
        switch self {
        case .railway:return "鉄道"
        case .aircraft:return "飛行機"
        case .street:return "街頭カメラ"
        case .drone:return "ドローン"
        case .shuttle:return "空の便"
        case .spacecraft:return "宇宙旅行"
        }
    }
    var icon:String {
        switch self {
        case .railway:return "tram"
        case .aircraft:return "airplane"
        case .street:return "video"
        case .drone:return "scope"
        case .shuttle:return "airplane.departure"
        case .spacecraft:return "globe.asia.australia"
        }
    }
    var gate:Horizons.Chapter {
        switch self {
        case .railway:return .steam
        case .aircraft:return .propeller
        case .street:return .street
        case .drone:return .drone
        case .shuttle:return .shuttle
        case .spacecraft:return .orbit
        }
    }
    var action:String {
        switch self {
        case .railway:return "駅と列車を見る"
        case .aircraft:return "空の便を追う"
        case .street:return "街頭の映像を見る"
        case .drone:return "上空から見渡す"
        case .shuttle:return "空の連絡便に乗る"
        case .spacecraft:return "宇宙船に乗る"
        }
    }
}

extension Horizons.Chapter {
    var icon:String {
        switch self {
        case .steam,.electric,.express:return "tram"
        case .war:return "moon.stars"
        case .recovery:return "hammer"
        case .propeller,.jet:return "airplane"
        case .desktop:return "desktopcomputer"
        case .notebook:return "laptopcomputer"
        case .street:return "video"
        case .phone:return "iphone"
        case .drone:return "scope"
        case .urban:return "building.2"
        case .stationPower:return "sun.max"
        case .shuttle:return "airplane.departure"
        case .orbit:return "globe.asia.australia"
        }
    }
    var subject:TownLens? {
        switch self {
        case .steam,.electric,.express,.war,.recovery:return .railway
        case .propeller,.jet:return .aircraft
        case .street:return .street
        case .drone:return .drone
        case .stationPower:return .railway
        case .shuttle:return .shuttle
        case .orbit:return .spacecraft
        default:return nil
        }
    }
    var description:String {
        switch self {
        case .steam:return "石炭を燃やし、蒸気で動輪を回す列車が遠くの町と村を結びます。"
        case .electric:return "架線から電気を受け取る電車が、蒸気機関車に代わって駅へ入ります。"
        case .war:return "戦争で旅客列車が運休し、夜は窓を覆います。家で過ごした人の記憶を N で見られます。"
        case .recovery:return "戦争が終わり、旅客列車が再び走り出します。窓に明かりが戻る夜を覚えている人もいます。"
        case .propeller:return "プロペラを回す旅客機が定期便を再開し、山を越えて飛んでいきます。"
        case .jet:return "ジェット機の翼の上から、眼下の村と遠くの山並みを見渡せます。"
        case .express:return "高速列車が遠くの町を結びます。通過する列車を間近で追えます。"
        case .desktop:return "家庭にもパソコンが置かれ始めます。厚いブラウン管と独立したキーボードが目印です。"
        case .notebook:return "画面とキーボードを折り畳めるようになり、家でも好きな場所で使えます。"
        case .street:return "橋や通りの固定カメラから、今この村を歩く人や行き交う車を眺められます。"
        case .phone:return "家で一息ついたとき、手のひらの小さな画面を指でなぞる人がいます。"
        case .drone:return "カメラを載せた無人機から、橋や集落を上空から見渡せます。"
        case .urban:return "家の中から空の便まで、暮らしをいろいろな距離から観察できます。"
        case .stationPower:return "ホームの屋根で日差しを受け、駅で使う電気を作ります。時刻や季節、雨で受け取る光が変わります。"
        case .shuttle:return "電動の小型機が駅と渡し場を結びます。内陸では村を周遊します。Tab で機内の窓から外を眺められます。"
        case .orbit:return "村が始まって10年。ロケットで地上を離れ、船窓から青い地球を眺める架空の旅です。"
        }
    }
}

extension Game {
    var canOpenHorizons:Bool {
        canGoOut && world.season != nil && !hasActiveTextInput && !isMainGameWindowBlocked
    }
    func toggleHorizons() {
        if showHorizons {closeDetails();refresh();return}
        guard canOpenHorizons else {say("時代の変化は自然の村で見られます");return}
        if hudHidden {command(15)}
        finishExcursion()
        closeDetails();summaryOpen=false;tool=0;renderer.preview = .zero
        updateToolCursor()
        showHorizons=true
        horizonPanel.reset()
        refresh()
    }
    func driveCalendar(to chapter:Horizons.Chapter) {
        guard replay==nil,creation==nil,jump==nil,world.season != nil,
              !readonly,!hasUnappliedAbsence,world.horizons.days<chapter.rawValue else {return}
        chooseSpeed(Season.rates.count-1)
        targetEra=chapter
        calendarOrigin=archive.world.season?.elapsed
        frozen=false
        until=0
        refresh()
    }
    func stopCalendar(arrived:Bool) {
        guard let destination=targetEra else {return}
        targetEra=nil
        frozen=true
        chooseSpeed(0)
        previous=world;carry=0
        let ready=world.horizons.reached(destination)
        say(arrived ? (ready ? destination.title+"の時代　空白キーで再開":"目標の日に到達　産業の発達を待っています"):
                "早送りを止めました　空白キーで再開",5)
    }
    // Once J has trimmed the announcement, the actual village at the
    // calendar threshold remains addressable. This is not a claim that
    // the industry (or even the settlement) existed on that particular day.
    func eraTick(_ chapter:Horizons.Chapter)->Int? {
        let day=chapter.rawValue
        guard world.horizons.eligible,world.horizons.days>=day,
              let clock=SeasonTimeline(archive.world,archive.commands) else {return nil}
        let tick=clock.frame(at:day*Season.day)
        guard tick<=journalHorizonTick,clock.day(tick)==day+1,
              JournalCatalog.replayability(forTick:tick,in:archive,timeline:clock).isReplayable else {return nil}
        return tick
    }
    func visitEra(_ record:News) {
        guard let n=archive.history.first(where:{$0.number==record.number && $0.title==record.title}),
              n.tick<=journalHorizonTick,pendingMoment==nil else {return}
        if targetEra != nil {stopCalendar(arrived:false)}
        let request=MomentReplayRequest(tick:n.tick,label:n.title,origin:.journal(eventNumber:n.number),
                                        camera:.keepCurrent,keepJournalOpen:false)
        _=replayMoment(request)
    }
}

private final class EraDocument:NSView {
    override var isFlipped:Bool {true}
}

private final class EraButton:NSButton {
    var selected=false,passed=false
    var scale:CGFloat=1
    var point=Horizons.Chapter.steam
    var recorded=false
    private let mark=NSImageView()
    private let name=NSTextField(labelWithString:"")
    private let date=NSTextField(labelWithString:"")
    private let trailing=NSTextField(labelWithString:"")
    init(_ chapter:Horizons.Chapter) {
        super.init(frame:.zero)
        point=chapter;tag=point.rawValue
        title="";isBordered=false
        mark.image=NSImage(systemSymbolName:point.icon,accessibilityDescription:nil)
        mark.imageScaling = .scaleProportionallyUpOrDown
        addSubview(mark)
        name.stringValue=point.title;date.stringValue=point.period
        date.alignment = .right;trailing.alignment = .center
        for text in [name,date,trailing] {
            text.lineBreakMode = .byTruncatingTail
            text.setAccessibilityElement(false)
            addSubview(text)
        }
    }
    required init?(coder:NSCoder){fatalError()}
    override func hitTest(_ point:NSPoint)->NSView? {super.hitTest(point)==nil ? nil:self}
    override func draw(_ dirtyRect:NSRect) {
        let rect=bounds.insetBy(dx:1,dy:1)
        let bg=NSBezierPath(roundedRect:rect,xRadius:9*scale,yRadius:9*scale)
        if selected || isHighlighted {
            NSColor.systemTeal.withAlphaComponent(isHighlighted ? 0.43:0.25).setFill()
            bg.fill()
            NSColor.systemTeal.withAlphaComponent(0.64).setStroke()
            bg.lineWidth=1;bg.stroke()
        }
    }
    func place(_ rect:NSRect,_ k:CGFloat,_ now:Horizons,_ current:Horizons.Chapter,_ entry:News?) {
        frame=rect;scale=k
        selected=point==current
        passed=now.reached(point);recorded=entry != nil
        let active=now.chapter==point
        let tone:NSColor=selected || active ? .systemTeal:passed ? .labelColor:.secondaryLabelColor
        mark.contentTintColor=tone
        name.textColor=passed || selected ? .labelColor:.secondaryLabelColor
        date.textColor = .secondaryLabelColor
        trailing.textColor = tone
        name.font = .systemFont(ofSize:13*k,weight:selected ? .bold:.medium)
        date.font = .monospacedDigitSystemFont(ofSize:11*k,weight:.regular)
        trailing.font = .systemFont(ofSize:11*k,weight:.semibold)
        trailing.stringValue=active ? "今":recorded ? "↶":passed ? "·":"○"
        let right=bounds.width
        let y=bounds.midY
        mark.frame=NSRect(x:11*k,y:y-8*k,width:16*k,height:16*k)
        name.frame=NSRect(x:36*k,y:y-9*k,width:right-186*k,height:18*k)
        date.frame=NSRect(x:right-151*k,y:y-8*k,width:111*k,height:16*k)
        trailing.frame=NSRect(x:right-36*k,y:y-8*k,width:32*k,height:16*k)
        let state=active ? "現在":recorded ? "記録あり":passed ? "到達済み":"これから"
        setAccessibilityLabel(point.title+"、"+point.period+"、"+state)
        toolTip=point.description
        needsDisplay=true
    }
}

final class HorizonPanel:NSView {
    private weak var game:Game?
    private var pinned:Horizons.Chapter?
    private var reveal=true
    private var last:Horizons.Chapter?
    private var stamp=""
    private let title=NSTextField(labelWithString:"時代と交通")
    private let info=NSTextField(labelWithString:"")
    private let caption=NSTextField(labelWithString:"")
    private let period=NSTextField(labelWithString:"")
    private var panelSize=NSSize.zero
    let routes=TownLens.allCases.map{_ in NSButton()}
    let scroll=NSScrollView()
    private let doc=EraDocument()
    private let rows=Horizons.Chapter.allCases.map(EraButton.init)
    private let line=NSTextField(labelWithString:"")
    private let detail=NSTextField(wrappingLabelWithString:"")
    private let note=NSTextField(labelWithString:"")
    let primary=NSButton()
    let secondary=NSButton()
    let pace=NSButton()
    let progress=NSProgressIndicator()
    let usage=NSButton()
    let back=NSButton()
    override var isFlipped:Bool {true}
    override func mouseDown(with event:NSEvent) {}
    override func mouseDragged(with event:NSEvent) {}
    override func mouseUp(with event:NSEvent) {}
    override func scrollWheel(with event:NSEvent) {scroll.scrollWheel(with:event)}
    func prepare(_ game:Game) {
        self.game=game
        for field in [title,info,caption,period,line,detail,note] {
            addSubview(field)
            field.isSelectable=false
            field.drawsBackground=false
            field.textColor = .labelColor
            if field !== detail {field.lineBreakMode = .byTruncatingTail}
        }
        detail.maximumNumberOfLines=3
        info.textColor = .secondaryLabelColor
        note.textColor = .secondaryLabelColor
        caption.textColor = .secondaryLabelColor
        period.textColor = .secondaryLabelColor
        period.alignment = .right
        scroll.drawsBackground=false;scroll.hasVerticalScroller=true
        scroll.autohidesScrollers=true;scroll.borderType = .noBorder
        scroll.documentView=doc
        scroll.setAccessibilityLabel("暮らしと交通の年表")
        addSubview(scroll)
        for row in rows {
            doc.addSubview(row)
            row.target=self;row.action=#selector(selectEra(_:))
        }
        addSubview(progress)
        progress.style = .bar
        progress.isIndeterminate=false
        progress.controlSize = .small
        progress.maxValue=1
        progress.setAccessibilityLabel("目標日までの進み具合")
        for b in routes+[primary,secondary,back,usage,pace] {
            b.target=self;b.bezelStyle = .rounded;b.controlSize = .regular
            b.setButtonType(.momentaryPushIn)
            addSubview(b)
        }
        for (b,mode) in zip(routes,TownLens.allCases) {
            b.tag=mode.rawValue;b.action=#selector(watch(_:))
            b.image=NSImage(systemSymbolName:mode.icon,accessibilityDescription:mode.action)
            b.imagePosition = .imageAbove;b.imageScaling = .scaleProportionallyDown
            b.isBordered=false;b.title=mode.title
            b.setAccessibilityLabel(mode.action)
        }
        usage.action=#selector(watchUse(_:))
        pace.action=#selector(changePace(_:))
        primary.action=#selector(activate(_:));secondary.action=#selector(rewind(_:))
        back.action=#selector(toLive(_:));back.title="現在へ"
    }

    func reset() {pinned=nil;last=nil;reveal=true;stamp=""}
    @objc func selectEra(_ sender:NSButton) {
        guard let chapter=Horizons.Chapter(rawValue:sender.tag) else {return}
        pinned=chapter;stamp="";reveal=true
        game?.refresh()
    }
    @objc func watch(_ sender:NSButton) {
        guard let g=game,let lens=TownLens(rawValue:sender.tag) else {return}
        if g.world.horizons.reached(lens.gate) {g.command(sender.tag)}
        else {
            // Show where the trip begins without advancing the village.
            pinned=lens.gate;stamp="";reveal=true;g.refresh()
        }
    }
    @objc func changePace(_ sender:NSButton) {
        guard let g=game,g.targetEra != nil,g.lastUseSearch==nil,g.replay==nil,g.jump==nil,
              !g.readonly,!g.frozen,g.showHorizons else {return}
        g.expressCalendar.toggle()
        g.carry=0;g.previous=g.world
        stamp="";g.refresh()
    }
    @objc func toLive(_ sender:NSButton) {
        guard let g=game,g.replay != nil else {return}
        g.returnToPresent();if !g.showHorizons {g.toggleHorizons()} else {g.refresh()}
    }
    private func news(_ g:Game,_ selected:Horizons.Chapter)->News? {
        g.archive.history.first{$0.category==1 && $0.title==selected.announcement && $0.tick<=g.journalHorizonTick}
    }
    @objc func rewind(_ sender:NSButton) {
        guard let g=game,let era=last,g.pendingMoment==nil,g.jump==nil,g.targetEra==nil else {return}
        pinned=nil;reveal=true;stamp=""
        if let entry=news(g,era) {g.visitEra(entry)}
        else if let tick=g.eraTick(era) {
            let label="\(era.rawValue+1)日目の村"
            _=g.replayMoment(MomentReplayRequest(tick:tick,label:label,origin:.moment(label:label),
                                                   camera:.keepCurrent,keepJournalOpen:false))
        }
    }
    @objc func watchUse(_ sender:NSButton) {
        if let g=game,let era=last,era.subject == .railway,
           g.world.horizons.reached(era),g.canGoOut,g.targetEra==nil,!g.world.horizons.wartime {
            g.showTown(.railway,1)
            g.toggleRailWindow()
        } else if last == .street {game?.findMonitor()}
        else if let era=last {game?.seekUse(era)}
    }
    @objc func activate(_ sender:NSButton) {
        guard let g=game,let selected=last else {return}
        if g.targetEra != nil {
            g.stopCalendar(arrived:false)
            stamp="";g.refresh()
        } else if g.world.horizons.days<selected.rawValue {
            g.driveCalendar(to:selected)
        } else if g.world.horizons.reached(selected) {
            if selected == .stationPower {g.showTown(.railway,4)}
            else if let subject=selected.subject {g.command(subject.rawValue)}
            else if selected == .phone {g.findPhone()}
            else if selected.objectName != nil {g.homeObject(selected)}
            else {g.enterRoom()}
        }
    }
    func update(_ g:Game,_ available:NSRect,_ scale:CGFloat) {
        let now=g.world.horizons
        let k=max(0.75,min(scale,available.width/382,available.height/388))
        let w=min(available.width,395*k),h=min(available.height,783*k)
        frame=NSRect(x:available.maxX-w,y:available.maxY-h,width:w,height:h)
        if frame.size != panelSize {panelSize=frame.size;reveal=true}
        let focus=pinned ?? now.chapter ?? .steam
        let entry=news(g,focus)
        let live=g.replay==nil
        let ready=g.jump==nil && g.pendingMoment==nil
        let old=last
        last=focus
        let key="\(w) \(h) \(k) \(focus.rawValue) \(now.days) \(now.industry) \(live) \(ready) \(g.archive.serial) \(entry?.tick ?? -1) \(g.targetEra?.rawValue ?? -1) \(g.expressCalendar) \(g.calendarOrigin ?? -1) \(g.hasUnappliedAbsence) \(g.readonly) \(g.replay?.world.tick ?? -1)"
        if key==stamp {return};stamp=key
        let destination=entry?.tick ?? g.eraTick(focus)
        let small=h<500*k
        let top:CGFloat=small ? 45:95
        let pad=18*k,bw=w-2*pad,second:CGFloat=106*k
        func label(_ l:NSTextField,_ y:CGFloat,_ size:CGFloat,_ weight:NSFont.Weight,_ value:String,_ height:CGFloat=21) {
            l.frame=NSRect(x:pad,y:y*k,width:bw,height:height*k)
            l.font = .systemFont(ofSize:size*k,weight:weight)
            l.stringValue=value
        }
        label(title,12,17,.semibold,"時代と交通",26)
        title.frame.size.width=142*k
        label(info,15,12,.medium,(live ? "":"過去　")+"\(now.days+1)日目")
        info.frame.origin.x=155*k;info.frame.size.width=max(1,w-292*k)
        back.isHidden=live
        back.frame=NSRect(x:w-121*k,y:9*k,width:80*k,height:28*k)
        let itemWidth=bw/CGFloat(routes.count)
        for (i,lens) in TownLens.allCases.enumerated() {
            let b=routes[i]
            b.isHidden=small
            let reached=now.reached(lens.gate)
            b.isEnabled=ready
            b.contentTintColor=reached ? .systemTeal:.secondaryLabelColor
            b.setAccessibilityLabel(reached ? lens.action:lens.title+"が始まる時代を年表に表示")
            b.font = .systemFont(ofSize:11*k,weight:.medium)
            b.frame=NSRect(x:pad+CGFloat(i)*itemWidth,y:41*k,width:itemWidth,height:44*k)
            b.toolTip=reached ? lens.action:"年表で見る　産業が発達した村の\(lens.gate.rawValue+1)日目以降"
        }
        label(caption,top,11,.medium,"村の変化",18)
        label(period,top,11,.medium,"参考にした時代",18)
        period.frame.size.width=bw-34*k
        let rowHeight:CGFloat=33*k
        let footer=h-160*k
        let room=max(2,floor((footer-(top+32)*k)/rowHeight))
        let rowH=min(37*k,(footer-(top+32)*k)/room)
        if rowH<=0 {return}
        scroll.frame=NSRect(x:pad-6*k,y:(top+21)*k,width:bw+12*k,height:room*rowH)
        doc.frame=NSRect(x:0,y:0,width:scroll.contentSize.width,height:rowH*CGFloat(rows.count))
        for (i,r) in rows.enumerated() {
            let item=news(g,r.point)
            r.place(NSRect(x:0,y:rowH*CGFloat(i),width:doc.frame.width,height:rowH),k,now,focus,item)
        }
        if reveal || (old != focus && pinned==nil) {
            if let index=rows.firstIndex(where:{$0.point==focus}) {
                let first=max(0,min(CGFloat(index)-floor(room*0.5),CGFloat(rows.count)-room))
                scroll.contentView.scroll(to:NSPoint(x:0,y:first*rowH))
                scroll.reflectScrolledClipView(scroll.contentView)
            }
            reveal=false
        }
        let y=footer/k
        label(line,y,15,.semibold,focus.title+"　"+focus.period,23)
        label(detail,y+25,13,.regular,focus.description,56)
        var message=""
        progress.isHidden=true
        pace.isHidden=true
        if let target=g.targetEra {
            primary.title="早送りを止める"
            if let origin=g.calendarOrigin,let elapsed=g.world.season?.elapsed,g.lastUseSearch==nil {
                let end=target.rawValue*Season.day
                let days=max(0,end-elapsed+Season.day-1)/Season.day
                let fraction=Double(max(0,elapsed-origin))/Double(max(1,end-origin))
                message="\(target.rawValue+1)日目で停止　あと\(days)日　\(min(100,Int(fraction*100)))%"
                progress.isHidden=false
                progress.frame=NSRect(x:pad,y:footer+96*k,width:bw,height:9*k)
                progress.doubleValue=min(1,fraction)
                progress.setAccessibilityHelp(message)
                pace.isHidden=(end-origin)<7*Season.day
                pace.isEnabled=ready && live && !g.readonly
                pace.title=g.expressCalendar ? "1週/秒に戻す":"さらに速く"
                pace.toolTip=g.expressCalendar ? "1秒で1週間進める速度に戻します":"一刻ずつ計算しながら、処理できる速さで村の時間を進めます"
            } else {message="家で使っている人を探しています　最長1日で停止"}
            primary.isEnabled=ready && live
        } else if now.days<focus.rawValue {
            primary.title="\(focus.rawValue+1)日目まで早送り"
            message = !live ? "早送りは現在に戻ってから使えます":g.readonly ? "読み取り専用の村です":g.hasUnappliedAbsence ? "留守の間のできごとを反映しています":
                focus.rawValue-now.days>7 ? "今の村が進みます　開始後に「さらに速く」を選べます":"今の村で時間が進みます　目標日に一時停止"
            primary.isEnabled=ready && live && !g.readonly && !g.hasUnappliedAbsence
        } else if !now.industry {
            primary.title="産業の発達を待っています";primary.isEnabled=false
            message="人口12人、畑2面以上が工業化の目安です"
        } else {
            primary.title=focus == .phone ? "スマホで村の今を見る":focus == .stationPower ? "発電するホームの屋根を見る":focus.subject?.action ?? focus.objectName.map{"今の"+$0+"を見る"} ?? "家の中を見る"
            primary.isEnabled=ready && (focus.subject != nil || g.canVisitRoom)
            message=entry?.day.map{"\($0)日目のできごと　記録から当時へ"} ?? "今の風景で観察できます"
        }
        if g.targetEra==nil,entry==nil,destination != nil {
            message="\(focus.rawValue+1)日目の村を再生　実際の普及時期は村ごとに異なります"
        }
        label(note,y+(progress.isHidden ? 82:75),11.5,.medium,message)
        let monitor=focus == .street && now.streetCamera
        let find=live && !g.readonly && !g.hasUnappliedAbsence && focus.handheld(now) != nil
        let window=focus.subject == .railway && focus != .stationPower && focus != .war &&
            now.reached(focus) && !now.wartime && g.canGoOut
        usage.isHidden = !(ready && g.targetEra==nil && (window || (g.canVisitRoom && (monitor || find))))
        note.isHidden = !usage.isHidden
        if !usage.isHidden {
            usage.title=window ? "列車の中から見る":monitor ? "家のパソコンで見る":"使う人を探して早送り（最長1日）"
            usage.toolTip=window ? "Tab で反対の窓、Return でホームに戻ります。列車がいない間は駅の全景に切り替わります":
                monitor ? "村の机に移り、Tab で街頭カメラを切り替えます":
                "今の村を最長1日進めて、家で使っている人が見つかったら一時停止します"
            usage.font = .systemFont(ofSize:12.5*k,weight:.medium)
            usage.frame=NSRect(x:pad-3*k,y:footer+74*k,width:bw+6*k,height:31*k)
        }
        secondary.title=entry==nil ? "その日へ":"当時へ"
        secondary.toolTip=entry?.title ?? "時代の目安となる日を、この村の記録から再生します"
        secondary.isHidden=destination==nil || g.targetEra != nil
        secondary.isEnabled=ready && destination != nil && destination != g.replay?.world.tick
        primary.frame=NSRect(x:pad-4*k,y:footer+108*k,width:bw+8*k-(secondary.isHidden && pace.isHidden ? 0:second+6*k),height:38*k)
        secondary.frame=NSRect(x:w-pad-second+4*k,y:footer+108*k,width:second-6*k,height:38*k)
        pace.frame=secondary.frame
        for b in [secondary,primary,pace] {b.font = .systemFont(ofSize:13*k,weight:.medium)}
    }
}
