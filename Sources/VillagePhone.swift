import MetalKit

// All pages describe this instant of the village. A past visit can only
// offer the stations, vehicle and cameras that existed at the selected tick.
struct VillagePhone {
    enum Page:Int {
        case rail, street, air
        var title:String {
            switch self {
            case .rail:return "鉄道"
            case .street:return "街頭カメラ"
            case .air:return "空の便"
            }
        }
        var action:String {
            switch self {
            case .rail:return "車窓を見る"
            case .street:return "映像を広げる"
            case .air:return "機内から見る"
            }
        }
        #if !MOBILE
        var lens:TownLens {
            switch self {
            case .rail:return .railway
            case .street:return .street
            case .air:return .shuttle
            }
        }
        #endif
        static func pages(_ w:World)->[Page] {
            guard w.horizons.smartphone else {return []}
            return w.horizons.airShuttle ? [.rail,.street,.air]:[.rail,.street]
        }
    }
    var page=Page.rail
    var post=Lookout.bridge
    let prior:Camera?
    var channel:Lookout? {page == .street ? post:nil}
    mutating func reconcile(_ w:World) {
        if !Page.pages(w).contains(page) {page = .rail}
        if !Lookout.stations(w).contains(post) {post = .bridge}
    }
    struct Origin {
        var phone:VillagePhone
        let place:HouseVisit
    }
    // Coordinates in a 400 × 840 point display, with y measured from the
    // top bezel. Keep the image, the link and the hit area in one place.
    static let size=P(400,840)
    static let movie=CGRect(x:24,y:271,width:352,height:198)
    static let tabs=CGRect(x:20,y:156,width:360,height:54)
    static let action=CGRect(x:20,y:701,width:360,height:70)
    static let arrows=CGRect(x:20,y:565,width:360,height:68)

    // Use the actual accelerated legs and the timetable cycle. Skip
    // non-stops when finding the next stopping service. Times are relative
    // to the simulation at 1x, never to the player's clock or a public feed.
    struct Departure {
        let east:Bool,arrives:Float,leaves:Float
        init(_ now:Railway.Run) {
            var trip=now
            var dt:Float=0
            for _ in 0..<4 {
                if !trip.pass && trip.dwell<=trip.line.dwell {break}
                dt+=trip.service.duration-trip.time+0.0003
                trip=Railway.sample(now.line,now.clock+Double(dt))
            }
            east=trip.direction>0
            arrives=dt-trip.dwell
            leaves=arrives+trip.line.dwell
        }
    }
}

#if !MOBILE
extension Game {
    func findPhone() {
        guard canVisitRoom,world.horizons.smartphone else {return}
        guard let at=HomeObservation.tabletop(world,.phone) else {
            homeObject(.phone)
            return
        }
        if effectiveRate>4 && replay==nil {chooseSpeed(0)}
        beginExcursion(.home(at.place),at.lens)
        excursion?.phone=VillagePhone(prior:nil)
        refresh()
    }
    func pickPhone(_ lens:Camera) {
        guard var view=excursion,view.home != nil,view.phone==nil,view.monitor==nil else {return}
        if effectiveRate>4 && replay==nil {chooseSpeed(0)}
        view.phone=VillagePhone(prior:view.lens)
        view.lens=lens;view.manual=true
        excursion=view
        heldCameraKeys.removeAll();until=0
        refresh()
    }
    func leavePhone() {
        guard var view=excursion,let phone=view.phone else {return}
        guard let back=phone.prior else {finishExcursion();refresh();return}
        renderer.endMonitor()
        view.phone=nil;view.lens=back
        excursion=view
        refresh()
    }
    func phonePage(_ page:VillagePhone.Page) {
        guard let old=excursion?.phone,old.page != page,
              VillagePhone.Page.pages(world).contains(page) else {return}
        if old.channel != nil {renderer.endMonitor()}
        excursion?.phone?.page=page
        refresh()
    }
    func stepPhone(_ step:Int) {
        let pages=VillagePhone.Page.pages(world)
        guard let phone=excursion?.phone,let i=pages.firstIndex(of:phone.page) else {return}
        phonePage(pages[(i+pages.count+step)%pages.count])
    }
    func changePost(_ delta:Int) {
        let posts=Lookout.stations(world)
        guard let post=excursion?.phone?.channel,let i=posts.firstIndex(of:post) else {return}
        excursion?.phone?.post=posts[(i+posts.count+delta)%posts.count]
        refresh()
    }
    func fromPhone() {
        guard let place=excursion?.home,let phone=excursion?.phone,canGoOut,
              VillagePhone.Page.pages(world).contains(phone.page) else {return}
        switch phone.page {
        case .rail:showTown(.railway,1);toggleRailWindow()
        case .street:
            guard let i=Lookout.stations(world).firstIndex(of:phone.post) else {return}
            showTown(.street,i)
        case .air:showTown(.shuttle,1)
        }
        if excursion?.town==phone.page.lens {
            excursion?.phoneOrigin=VillagePhone.Origin(phone:phone,place:place)
            refresh()
        }
    }
    func reopenPhone(_ origin:VillagePhone.Origin) {
        guard canGoOut,let room=RoomPlan(world,origin.place),let desk=room.computer,desk.phone else {
            finishExcursion()
            say("家の様子が変わったので外に戻りました")
            return
        }
        var phone=origin.phone
        if case let .town(.street,i)=excursion?.destination {
            let posts=Lookout.stations(world)
            if posts.indices.contains(i) {phone.post=posts[i]}
        }
        phone.reconcile(world)
        beginExcursion(.home(origin.place),desk.lens(room.shell,.phone))
        excursion?.phone=phone
        refresh()
    }
    func phoneTouch(_ uv:P) {
        guard let phone=excursion?.phone else {return}
        let p=uv*VillagePhone.size,q=CGPoint(x:CGFloat(p.x),y:CGFloat(p.y))
        let tabs=VillagePhone.tabs
        if tabs.contains(q) {
            let pages=VillagePhone.Page.pages(world)
            let i=Int((q.x-tabs.minX)/tabs.width*CGFloat(pages.count))
            if pages.indices.contains(i) {phonePage(pages[i])}
        } else if VillagePhone.action.contains(q) || (phone.channel != nil && VillagePhone.movie.contains(q)) {
            fromPhone()
        } else if phone.channel != nil && VillagePhone.arrows.contains(q) {
            if q.x<124 || q.x>276 {changePost(q.x<200 ? -1:1)}
        }
    }

    func phoneCaption(_ phone:VillagePhone)->String {
        let when=replay != nil ? "過去の":frozen ? "停止中の":""
        let arrows=phone.channel != nil ? "　← → 切替":""
        let action=bounds.width>=840 ? "　↵ "+phone.page.action:"　↵ 開く"
        return when+"スマホ　"+phone.page.title+"　Tab ページ"+arrows+action+"　Esc 戻る"
    }
}
#endif
