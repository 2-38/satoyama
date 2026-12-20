import Foundation
import simd

extension Horizons.Chapter {
    var objectName:String? {
        switch self {
        case .desktop,.notebook:return "パソコン"
        case .phone:return "スマホ"
        default:return nil
        }
    }
    func handheld(_ now:Horizons)->DomesticActivity? {
        guard now.reached(self) else {return nil}
        if self == .phone {return .smartphone}
        if self == .notebook && now.streetCamera {return .notebook}
        return nil
    }
}

struct HomeObservation {
    let place:HouseVisit
    let lens:Camera
    let label:String
    let actor:Int?
    let object:DomesticActivity

    // Strong preference for the people actually using the object. A
    // momentary hand transition cannot start an automatic close-up.
    static func present(_ w:World,_ object:DomesticActivity)->HomeObservation? {
        guard let elapsed=w.season?.elapsed else {return nil}
        let era=w.horizons
        for i in w.people.indices {
            let p=w.people[i]
            guard p.species==0,let step=p.passage,step.inside,let resident=w.resident(p),
                  let (schedule,minute)=w.night(resident),minute<schedule.bed,
                  era.indoorActivity(p,at:elapsed,goal:resident.life?.goal)==object,
                  let floor=HouseLayout(w,step.lot)?.floor(for:i) else {continue}
            let place=HouseVisit(lot:step.lot,floor:floor)
            if let plan=RoomPlan(w,place),let seat=plan.mats.first(where:{$0.index==i}),
               let item=plan.observing(w,seat,close:false),item.object==object {return item}
        }
        return nil
    }
    static func tabletop(_ w:World,_ chapter:Horizons.Chapter)->HomeObservation? {
        var alternative:HomeObservation?
        for j in w.lots.indices {
            guard let layout=HouseLayout(w,j) else {continue}
            for f in 0..<layout.levels {
                let place=HouseVisit(lot:j,floor:f)
                guard let room=RoomPlan(w,place),let desk=room.computer else {continue}
                if chapter == .phone && !desk.phone {continue}
                var title:String
                switch desk.model {
                case .crt:title="ブラウン管のパソコン"
                case .portable:title="初期のノートパソコン"
                case .notebook:title="ノートパソコン"
                }
                if chapter == .phone {title="充電中のスマホ"}
                let shot=HomeObservation(place:place,lens:desk.lens(room.shell,chapter),
                                         label:title,actor:nil,object:.idle)
                if desk.on {return shot}
                if alternative==nil {alternative=shot}
            }
        }
        return alternative
    }
}

extension RoomPlan {
    func observing(_ w:World,_ seat:RoomMat,close:Bool,fraction:Float=1)->HomeObservation? {
        guard let action=RoomActivity(self,w,seat,fraction),action.interest>0.96,
              let who=w.resident(w.people[seat.index]) else {return nil}
        let pose=DomesticPose(w,seat.index,fraction,action.settled,action.resting,
                              activity:action.choice,intensity:action.interest)
        guard let active=pose.device else {return nil}
        let heading=seat.yaw+shell.angle
        let step:Float=shell.old || shell.stairs && shell.upper ? 0.010:0.001
        let anchor=shell.map(seat.point)+up*(step+pose.pad)
        let aim=close ? active.canvas.p:V(0,0.577,0.224)
        let z=dir(heading),x=cross(up,z)
        let center=anchor+(z*aim.z+x*aim.x+up*aim.y)*pose.size
        let phone=action.choice == .smartphone
        let laptop=action.choice == .notebook
        let yaw:Float=(close ? (laptop ? 2.687:2.635):2.411)*pose.handed
        let pitch:Float=close ? (laptop ? 0.477:0.723):0.566
        let distance:Float=close ? (phone ? 0.249:laptop ? 0.473:0.391):1.055
        let lens=Camera(center:center,yaw:heading+yaw,pitch:pitch,radius:distance*pose.size)
        let doing:String
        switch action.choice {
        case .smartphone:doing="スマホ"
        case .notebook:doing="ノートパソコン"
        case .book:doing="読書"
        case .letter:doing="手紙"
        case .idle:return nil
        }
        return HomeObservation(place:shell.visit,lens:lens,label:who.name+"　"+doing,
                               actor:seat.index,object:action.choice)
    }
}

extension Game {
    func lookAtHomeObject(_ point:HomeObservation) {
        if effectiveRate>4 {chooseSpeed(0)}
        beginExcursion(.home(point.place),point.lens)
        say(point.label+(point.actor==nil ? "　E 外へ":"　クリックで手元へ　E 外へ"),4)
    }

    func homeObject(_ chapter:Horizons.Chapter) {
        guard canVisitRoom,world.horizons.reached(chapter) else {return}
        if let kind=chapter.handheld(world.horizons),let user=HomeObservation.present(world,kind) {
            lookAtHomeObject(user)
        } else if let station=HomeObservation.tabletop(world,chapter) {
            lookAtHomeObject(station)
        } else {
            enterRoom()
            say("今は使っている人も、机を置く余裕のある住まいもありません",5)
        }
    }

    func seekUse(_ chapter:Horizons.Chapter) {
        guard !readonly,!hasUnappliedAbsence,replay==nil,canVisitRoom,targetEra==nil,
              let time=world.season,let kind=chapter.handheld(world.horizons) else {return}
        chooseSpeed(Season.rates.count-2)
        targetEra=chapter
        lastUseSearch=time.elapsed+Season.day
        frozen=false;until=0
        if let item=HomeObservation.present(world,kind) {
            stopCalendar(arrived:true)
            lookAtHomeObject(item)
        }
        refresh()
    }
    @discardableResult
    func checkedHomeUse(_ chapter:Horizons.Chapter,_ limit:Int)->Bool {
        guard let date=world.season else {stopCalendar(arrived:false);return true}
        if let kind=chapter.handheld(world.horizons),let active=HomeObservation.present(world,kind) {
            stopCalendar(arrived:true)
            lookAtHomeObject(active)
            return true
        }
        if date.elapsed>=limit {
            stopCalendar(arrived:false)
            say("1日進めましたが使うところは見つかりませんでした　空白キーで再開",5)
            return true
        }
        return false
    }
}
