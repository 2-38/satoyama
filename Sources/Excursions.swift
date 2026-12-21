import AppKit
import simd

// A borrowed lens. The garden camera never moves while the player looks
// through a cut, instrument or window. Temporary geometry belongs to this
// draw only, including when a screen saver is listening to the live world.
struct Excursion {
    enum Destination:Equatable {
        case home(HouseVisit)
        case river(RiverView)
        case town(TownLens,Int)
    }
    let destination:Destination
    var lens:Camera
    var age:Float=0
    var manual=false
    var shoal:ShoalWatch?
    var trainSeat:RailWindow?
    var trip:SpaceVoyage?
    var monitor:MonitorVisit?
    var phone:VillagePhone?
    var letterActor:Int?
    var reading:ReadingView?
    // Local to this one view. Never infer a resident from a bed or an actor
    // index after a birth, a departure or a change of floor.
    var roomSelection:Int?
    var roomPerson:Int? {reading?.person ?? roomSelection}
    func visibleResident(_ w:World)->Int? {
        guard monitor==nil,phone==nil,let place=home,let id=roomPerson,
              let plan=RoomPlan(w,place),plan.mats.contains(where:{mat in
                  let p=w.people[mat.index]
                  return p.species==0 && p.identity==id && p.passage?.inside==true
              }) else {return nil}
        return id
    }
    var phoneOrigin:VillagePhone.Origin?
    var holdingTrip=false
    var angle:Float=0,tilt:Float=0,magnification:Float=1
    var river:RiverView? {
        if case let .river(mode)=destination {return mode}
        return nil
    }
    var town:TownLens? {
        if case let .town(kind,_)=destination {return kind}
        return nil
    }
    var home:HouseVisit? {
        if case let .home(place)=destination {return place}
        return nil
    }
}

extension Game {
    var canGoOut:Bool {
        creation==nil && jump==nil && pendingMoment==nil && watchPanel==nil &&
        !preferences.window.isKeyWindow && !world.setting.volcano
    }
    var canVisitRoom:Bool {
        guard canGoOut,world.season != nil else {return false}
        let w=world
        return w.lots.indices.contains(where:w.builtDoor)
    }
    var canChangeStorey:Bool {
        guard let place=excursion?.home,let shell=RoomShell(world,place) else {return false}
        return shell.levels>1
    }
    var frameAspect:Float {
        max(0.43,Float(max(1,bounds.width)/max(1,bounds.height)))
    }

    func finishExcursion() {
        guard excursion != nil else {return}
        renderer.endMonitor()
        if excursion?.trainSeat != nil {renderer.outgoing=nil}
        excursion=nil
        lastView=nil
        heldCameraKeys.removeAll()
        renderer.clearPortrait()
        renderer.resetWeatherBlend()
        until=0
    }

    func beginExcursion(_ destination:Excursion.Destination,_ lens:Camera) {
        if targetEra != nil {stopCalendar(arrived:false)}
        let old=activeSurfaceCamera
        resetForTarget()
        renderer.camera=old
        until=0
        lastView=nil
        heldCameraKeys.removeAll()
        excursion=Excursion(destination:destination,lens:lens)
        refresh()
    }

    func enterRoom(_ site:Int?=nil,level:Int?=nil) {
        guard canVisitRoom else {say("完成した住まいがある時に家の中を見られます");return}
        let w=world
        var subject=follow
        if showLife,let id=lifePanel.visibleID {subject=w.people.firstIndex{$0.identity==id}}
        var lot=site ?? inspectedLot
        if let index=subject,w.people.indices.contains(index),site==nil {
            let person=w.people[index]
            lot=person.passage?.lot ?? w.householder(person)?.home
        }
        if let index=lot,!w.builtDoor(index) {
            if site != nil {say("この住まいには今は入れません");return}
            lot=nil
        }
        // Keep Tab order independent of who just crossed a door.
        if lot==nil {
            let occupied=w.people.compactMap{$0.passage}.first{$0.inside && w.builtDoor($0.lot)}
            lot=occupied?.lot ?? w.lots.indices.filter{w.builtDoor($0)}.min {
                let c=renderer.camera.center,p=P(c.x,c.z)
                return distance_squared(w.site($0),p)<distance_squared(w.site($1),p)
            }
        }
        guard let j=lot,let h=HouseLayout(w,j) else {return}
        let place=HouseVisit(lot:j,floor:level ?? h.bestFloor(w,for:subject))
        guard let shell=RoomShell(w,place) else {return}
        beginExcursion(.home(place),shell.view(aspect:frameAspect))
    }

    func nextRoom(backwards:Bool=false,storey:Bool=false) {
        guard let place=excursion?.home,let layout=HouseLayout(world,place.lot) else {
            enterRoom();return
        }
        let step=backwards ? -1:1
        if storey {
            if layout.levels<=1 {say("平屋です　Tab で別の家へ");return}
            enterRoom(place.lot,level:(place.floor+layout.levels+step)%layout.levels)
        } else {
            let w=world
            let sites=w.lots.indices.filter(w.builtDoor)
            guard let i=sites.firstIndex(of:place.lot) else {return}
            enterRoom(sites[(i+sites.count+step)%sites.count])
        }
    }

    func outingCaption(_ w:World)->String? {
        guard let view=excursion else {return nil}
        switch view.destination {
        case .river(let mode):
            let name=mode == .surface ? "水面":mode == .underwater ? "水中":"瀬"
            let prefix=replay==nil ? "":"過去　"
            if let title=view.shoal?.label(w) {return prefix+title}
            return prefix+"渓流　"+name+"　Tab 視点　↵ 小魚を追う　Esc 戻る"
        case let .town(lens,index):
            return townCaption(lens,index,w)
        case .home(let place):
            if let phone=view.phone {return phoneCaption(phone)}
            if let feed=view.monitor {return monitorCaption(feed,w)}
            if let watch=view.reading {
                let title=view.letterActor==nil ? "家の中":"過去の便り"
                let hint=view.letterActor==nil ? (showLife ? "　N 閉じる":"　N 人生　E 外へ"):"　T 現在へ"
                return title+"　"+watch.angle.label+"　⇧↵ "+watch.angle.next.label+"へ"+hint
            }
            if view.letterActor != nil {return "過去の便り　クリックで手元へ　E 外へ　T 現在へ"}
            if view.roomSelection != nil {return showLife ? "家の中　N 閉じる　Tab 次の人":"家の中　N この人の人生　E 外へ"}
            guard let room=RoomShell(w,place),let layout=HouseLayout(w,place.lot) else {return nil}
            let here=layout.guests.filter{layout.floor(for:$0)==place.floor}
            let people=here.filter{w.people[$0].species==0}.count
            let pets=here.count-people
            let state=room.lobby ? "":here.isEmpty ? "　留守":"　在宅 \(people)人"+(pets>0 ? "・\(pets)匹":"")
            let tip=room.levels>1 ? "　⇧E 階":""
            let station=w.horizons.streetCamera && RoomPlan(w,place)?.computer?.model == .notebook
            let controls=station ? (bounds.width<1040 ? "　↵ 街頭カメラ":"　↵ 街頭カメラ　Tab 隣家"):(bounds.width<980 ? "":"　Tab 隣家")
            return "区画 \(place.lot+1)　"+room.title(w)+state+tip+controls+"　E 外へ"
        }
    }

    func excursionFrame(_ w:World,_ fraction:Float,_ dt:Double)->Excursion? {
        guard var view=excursion else {return nil}
        if creation != nil || renderer.underground.mode != 0 || follow != nil || wildlifeID != nil || watchBird || watchFerry || watchTalk || viewpointTour.isRunning {
            finishExcursion();return nil
        }
        switch view.destination {
        case .river(let mode):
            if let lens=view.shoal {
                if let a=lens.subject(w) {view.lens=lens.camera(a,w,fraction,view)}
                else {
                    view=Excursion(destination:.river(mode),lens:mode.camera(in:w))
                    say("追っていた魚が離れたので、渓流に戻りました")
                }
            }
        case let .town(lens,index):
            if lens == .spacecraft && w.horizons.spaceTravel {
                let frame=sightseeing(w,index,view)
                view.lens=frame.camera
                view.trip=frame
            } else if lens == .railway,var seat=view.trainSeat,let run=Railway.run(w,fraction) {
                if run.line.closed {
                    renderer.outgoing=nil
                    view.trainSeat=nil
                    view.lens=Railway.camera(run)
                    say("旅客列車が運休したので駅に戻りました")
                } else {
                    seat.step(run,dt)
                    view.trainSeat=seat
                    view.lens=seat.lens(run,reduced:reduceMotion,angle:view.angle,
                                        tilt:view.tilt,zoom:view.magnification)
                }
            } else if lens == .railway && index==0,
                      let camera=Railway.view(w,fraction,after:view.lens,elapsed:Float(dt),reduced:reduceMotion) {
                view.lens=camera
            } else if let c=townCamera(lens,index,w,fraction,view) {view.lens=c}
            else {finishExcursion();say("この時点で見られる場所に戻りました");return nil}
        case .home(let place):
            guard RoomShell(w,place) != nil else {
                finishExcursion();say("この住まいに入れなくなったため外に戻りました");return nil
            }
            if let watch=view.reading,view.phone==nil,view.monitor==nil,
               let plan=RoomPlan(w,place),watch.seat(w,plan,fraction)==nil {
                view.reading=nil
                view.lens=plan.shell.view(aspect:frameAspect)
            }
            if view.roomSelection != nil,view.phone==nil,view.monitor==nil,
               view.visibleResident(w)==nil {view.roomSelection=nil}
            if var phone=view.phone {
                guard RoomPlan(w,place)?.computer?.phone==true else {
                    finishExcursion();say("この時点の家にはスマホがありません");return nil
                }
                phone.reconcile(w)
                view.phone=phone
            }
            if let feed=view.monitor {
                if !Lookout.stations(w).contains(feed.channel) || RoomPlan(w,place)?.computer?.model != .notebook {
                    renderer.endMonitor()
                    view.monitor=nil
                    view.lens=feed.returnLens
                    say("この時点の家ではカメラを見られません")
                }
            }
        }
        if !view.holdingTrip {view.age+=Float(max(0,min(0.1,dt)))}
        excursion=view
        // Compose for the clear part of the room while reading a memory.
        // Keep the actual eye and the full-width camera in the model, so
        // resizing, hiding the panel and seeking cannot accumulate a pan.
        if showLife,!hudHidden,view.monitor==nil,view.phone==nil,
           view.letterActor != nil || view.roomPerson != nil {
            let ratio=Float(lifePanel.frame.width/max(1,bounds.width))
            let turn=min(0.31,ratio*frameAspect*(view.lens.radius<0.4 ? 0.28:0.43))
            let c=view.lens,eye=c.eye
            let offset=normalize((eye-c.center)/c.radius-dir(c.yaw+Float.pi/2)*turn)
            view.lens.center=eye-c.radius*offset
            view.lens.yaw=atan2(offset.x,offset.z)
            view.lens.pitch=asin(max(-1,min(1,offset.y)))
        }
        return view
    }

    // All room controls operate in the building's basis. Never call the
    // outdoor terrain clamp when looking around on an upper floor.
    @discardableResult
    func moveExcursion(yaw:Float=0,pitch:Float=0,zoom:Float=1,pan:P = .zero)->Bool {
        guard var view=excursion else {return false}
        if view.monitor?.enlarged==true {return true}
        var c=view.lens
        switch view.destination {
        case let .town(kind,index):
            if kind == .spacecraft {
                let cabin=index==1
                view.angle+=yaw+pan.x*0.003
                if cabin {view.angle=max(-0.61,min(0.61,view.angle))}
                let limit:Float=cabin ? 0.34:1.09
                view.tilt=max(-limit,min(limit,view.tilt+pitch+pan.y*0.003))
                view.magnification=max(cabin ? 0.44:0.56,min(cabin ? 1.38:3,view.magnification*zoom))
                c=sightseeing(world,index,view).camera
            } else if kind == .railway,let seat=view.trainSeat,let run=Railway.run(world,renderer.fraction) {
                view.angle=max(-0.424,min(0.424,view.angle+yaw+pan.x*0.003))
                view.tilt=max(-0.298,min(0.358,view.tilt+pitch+pan.y*0.003))
                view.magnification=max(0.82,min(1.42,view.magnification*zoom))
                c=seat.lens(run,reduced:reduceMotion,angle:view.angle,tilt:view.tilt,zoom:view.magnification)
            } else if kind == .shuttle && (index==0 || index==1) {
                let inside=index==1
                let yawLimit:Float=inside ? 1.13:1.26
                view.angle=max(-yawLimit,min(yawLimit,view.angle+yaw+pan.x*0.003))
                view.tilt=max(-0.39,min(0.65,view.tilt+pitch+pan.y*0.003))
                view.magnification=max(0.73,min(1.90,view.magnification*zoom))
                if let next=townCamera(kind,index,world,renderer.fraction,view) {c=next}
            } else if kind == .drone && index>0 {
                view.angle+=yaw+pan.x*0.003
                view.tilt=max(-0.9,min(0.84,view.tilt+pitch+pan.y*0.003))
                view.magnification=max(0.73,min(5,view.magnification*zoom))
                if let next=townCamera(kind,index,world,renderer.fraction,view) {c=next}
            } else {return true}
        case .river(let mode):
            if let lens=view.shoal,let a=lens.subject(world) {
                view.angle=max(-1.29,min(1.29,view.angle+1.05*lens.side+yaw+pan.x*0.003))-1.05*lens.side
                view.tilt=max(-0.4,min(0.55,view.tilt+pitch+pan.y*0.003))
                view.magnification=max(0.54,min(2.1,view.magnification*zoom))
                view.lens=lens.camera(a,world,renderer.fraction,view)
                view.manual=true;excursion=view
                return true
            }
            let base=mode.camera(in:world)
            let eye=base.eye
            view.angle+=yaw+pan.x*0.003
            view.tilt=max(-0.61,min(0.59,view.tilt+pitch+pan.y*0.003))
            c.yaw=base.yaw+view.angle
            c.pitch=base.pitch+view.tilt
            view.magnification=max(0.62,min(2.35,view.magnification*zoom))
            // Dolly forward only within the channel's unobstructed core.
            let step:Float=0.28*(1-view.magnification)
            c.center += eye-c.eye-normalize(c.eye-c.center)*step
        case .home(let place):
            guard let s=RoomShell(world,place) else {finishExcursion();return true}
            c.yaw+=yaw
            c.pitch=min(1.53,max(-0.30,c.pitch+pitch))
            c.radius=max(0.151,min(s.view(aspect:frameAspect).radius*1.36,c.radius*zoom))
            let size=2*c.radius/(2.14*max(1,Float(bounds.height)))
            let normal=dir(c.yaw)
            let delta=pan.x*cross(up,normal)+pan.y*(normal*sin(c.pitch)-up*cos(c.pitch))
            var p=s.local(c.center-size*delta)
            p=simd_clamp(p,V(0.24-s.width,0.18,0.24-s.depth),V(s.width-0.24,s.height-0.19,s.depth-0.24))
            c.center=s.map(p)
            c.pitch=max(c.pitch,asin(max(-1,(0.14-p.y)/c.radius)))
        }
        view.manual=true;view.lens=c;excursion=view
        return true
    }

    func roomClick(_ e:NSEvent) {
        guard var view=excursion,let at=view.home,let room=RoomPlan(world,at) else {return}
        if view.monitor?.enlarged==true {
            if e.clickCount==1 {toggleMonitor()}
            return
        }
        let (o,d)=ray(e)
        if view.phone != nil {
            if let desk=room.computer,desk.phone,e.clickCount==1,
               let hit=DeskScreen(phone:desk,room.shell).point(o,d) {phoneTouch(hit)}
            return
        }
        if let desk=room.computer,desk.model == .notebook,DeskScreen(desk,room.shell).hit(o,d) {
            if e.clickCount==1 {toggleMonitor()}
            return
        }
        if view.monitor != nil {
            if e.clickCount==1 {monitorBack()}
            return
        }
        var score=Float.infinity
        var focus:V?
        var target:RoomMat?
        if let desk=room.computer {
            for chapter in (desk.phone ? [Horizons.Chapter.phone,.desktop]:[.desktop]) {
                let lens=desk.lens(room.shell,chapter)
                let along=dot(lens.center-o,d)
                let width:Float=chapter == .phone ? 0.106:0.263
                if along>0 && length(lens.center-o-d*along)<width {
                    if chapter == .phone {pickPhone(lens);return}
                    view.reading=nil;view.roomSelection=nil;view.lens=lens;view.manual=true;excursion=view;refresh()
                    return
                }
            }
        }
        for mat in room.mats where world.people[mat.index].passage?.inside==true {
            let bed=room.shell.map(mat.point)
            let person=world.people[mat.index]
            let pose=RoomActivity(room,world,mat,renderer.fraction)
            let normal=dir(room.shell.angle+mat.yaw)
            let laid=(pose?.resting ?? 0)>0.5
            let point=pose?.arriving==true ? pose?.position ?? bed:bed
            let h:Float=person.species != 0 ? 0.19:laid ? 0.28:0.73
            let subject=point+up*h-(laid && person.species==0 ? normal*0.42:V.zero)
            let along=dot(subject-o,d)
            let cost=length(subject-o-along*d)
            if along>0 && cost<0.68 && cost<score {focus=subject;score=cost;target=mat}
        }
        if let chosen=target,let detail=room.observing(world,chosen,close:true,fraction:renderer.fraction) {
            if let watch=view.reading,watch.angle != .shoulder,
               watch.person==world.people[chosen.index].identity,watch.object==detail.object {
                changeReadingView()
                return
            }
            view.read(detail,in:world)
        } else if let focus,let target {
            view.reading=nil
            let picked=world.people[target.index]
            view.roomSelection=picked.species==0 ? picked.identity:nil
            view.lens=Camera(center:focus,yaw:view.lens.yaw,pitch:0.40,radius:2.70)
        } else if e.clickCount>=2 {
            view.reading=nil;view.roomSelection=nil
            view.lens=room.shell.view(aspect:frameAspect)
        } else {return}
        view.manual=true
        excursion=view
        if showLife,view.letterActor==nil,let id=view.visibleResident(world),lifePanel.visibleID != id {
            lifePanel.selectClicked(id)
        }
        refresh()
    }
}

extension Game {
    func openRiver(_ amount:Int=1) {
        guard canGoOut else {return}
        if let prior=excursion?.river,excursion?.shoal != nil {
            beginExcursion(.river(prior),prior.camera(in:world))
            return
        }
        let modes=RiverView.allCases
        let index=excursion?.river.map{($0.rawValue+modes.count+amount)%modes.count} ?? 0
        let mode=modes[index]
        beginExcursion(.river(mode),mode.camera(in:world))
    }
    func nextExcursion(backwards:Bool=false) {
        guard let trip=excursion else {return}
        let step=backwards ? -1:1
        switch trip.destination {
        case .home:
            if trip.phone != nil {stepPhone(step)}
            else if trip.monitor != nil {nextChannel(step)}
            else {nextRoom(backwards:backwards)}
        case .river:
            if trip.shoal != nil {watchShoal(step)} else {openRiver(step)}
        case .town(let mode,let index):
            if trip.trainSeat != nil {crossCarriage();return}
            let n=townScenes(mode)
            if n>0 {showTown(mode,(index+n+step)%n)}
        }
    }
    func townScenes(_ mode:TownLens)->Int {
        switch mode {
        case .street:return Lookout.stations(world).count
        case .drone:return 3
        case .aircraft:return 2
        case .railway:return world.horizons.solarStation ? 5:4
        case .shuttle:return 3
        case .spacecraft:return 3
        }
    }
    func showTown(_ mode:TownLens,_ index:Int=0) {
        guard canGoOut,world.horizons.reached(mode.gate) else {
            say(mode.title+"は産業が発達し、\(mode.gate.rawValue+1)日目以降に見られます")
            return
        }
        if targetEra != nil {stopCalendar(arrived:false)}
        if mode.moves && effectiveRate>4 {chooseSpeed(0)}
        guard let lens=townCamera(mode,index,world,renderer.fraction,nil) else {return}
        let riding=excursion?.town == .spacecraft && mode == .spacecraft
        let elapsed=riding ? excursion?.age ?? 0:0
        let holding=riding ? excursion?.holdingTrip ?? false:reduceMotion
        let origin=excursion?.town==mode ? excursion?.phoneOrigin:nil
        beginExcursion(.town(mode,index),lens)
        excursion?.phoneOrigin=origin
        if mode == .spacecraft {
            excursion?.age=elapsed
            excursion?.holdingTrip=holding
            refresh()
        }
    }
    func townCaption(_ mode:TownLens,_ index:Int,_ w:World)->String {
        let tag=replay != nil ? "過去":frozen ? "一時停止":"現在"
        let page="　Tab 切替　Esc 戻る"
        switch mode {
        case .street:
            let stations=Lookout.stations(w)
            guard stations.indices.contains(index) else {return ""}
            return "街頭カメラ \(index+1)　"+stations[index].title+"　"+tag+" "+w.clockLabel+page
        case .drone:return mode.title+"　"+["機載カメラ","追跡","機体"][index]+page
        case .aircraft:
            let aircraft:String
            switch Airliners.design(w) {
            case .propeller:aircraft="双発プロペラ旅客機"
            case .fourJet:aircraft="四発ジェット旅客機"
            case .twinJet:aircraft="双発ジェット旅客機"
            case .blended:aircraft="未来の旅客機"
            case nil:return ""
            }
            return aircraft+(index==0 ? "　並走":"　遠景")+page
        case .railway:
            if let seat=excursion?.trainSeat,let r=Railway.run(w,renderer.fraction),!r.line.closed {
                let first=seat.riding(r) ? r.line.designation+"　車窓": "次の車窓を待つ"
                let pause=frozen ? "　空白で再開":""
                return first+"　"+seat.title+pause+"　Tab 反対側　↵ 車外　Esc 戻る"
            }
            if index==4 {
                let light=StationPower.sunlight(w)
                let title=light<0.005 ? "日没・発電休止":"受ける日差しの目安 "+String(Int((100*light).rounded()))+"%"
                return "山あい駅　"+title+"　"+w.clockLabel+page
            }
            let status=Railway.status(w) ?? mode.title
            let seat=w.horizons.wartime ? "":"　↵ 車窓"
            return ["追跡","ホーム","鉄橋","全景"][index]+"　"+status+seat+page
        case .shuttle:
            let flight=AirShuttle(w,renderer.fraction)
            let hint=frozen ? "　空白で再開":""
            return "空の便　"+["追跡","機内","全景"][index]+"　"+flight.status+hint+page
        case .spacecraft:
            let title=["船外","船窓","並走"][index]
            let t=excursion?.age ?? 0
            let h=SpaceVoyage.height(t)
            let height=h>=1000 ? String(Int(h/1000))+" km":String(Int(h))+" m"
            let action=excursion?.holdingTrip==true ? "P 再生":"P 停止"
            let step=SpaceVoyage.next(t).1
            let stage=excursion?.trip?.stage ?? "発射台"
            return title+"　"+stage+"　"+height+"　"+action+"　↵ "+step+page
        }
    }
    func townCamera(_ mode:TownLens,_ index:Int,_ w:World,_ f:Float,_ options:Excursion?)->Camera? {
        guard w.horizons.reached(mode.gate) else {return nil}
        switch mode {
        case .street:
            let cameras=Lookout.stations(w)
            return cameras.indices.contains(index) ? cameras[index].camera:nil
        case .drone:
            guard (0..<3).contains(index) else {return nil}
            return SurveyFlight(w,f).chase(index,offset:options?.angle ?? 0,
                                         pitch:options?.tilt ?? 0,zoom:options?.magnification ?? 1)
        case .shuttle:
            guard (0...2).contains(index) else {return nil}
            return AirShuttle(w,f).camera(index,aspect:frameAspect,angle:options?.angle ?? 0,
                                         tilt:options?.tilt ?? 0,zoom:options?.magnification ?? 1,reduced:reduceMotion)
        case .spacecraft:
            guard (0...2).contains(index) else {return nil}
            return sightseeing(w,index,options).camera
        case .aircraft:
            guard index==0 || index==1 else {return nil}
            return Airliners.camera(in:w,close:index==0,fraction:f)
        case .railway:
            switch index {
            case 0:return Railway.view(w,f,reduced:reduceMotion)
            case 1:return Camera(center:V(-23.3,6.903,47.001),yaw:-0.37,pitch:0.31,radius:5.72)
            case 2:return Camera(center:V(7,5.82,Railway.track),yaw:-0.947,pitch:-0.046,radius:11.84)
            case 3:return Camera(center:V(-6.06,4.08,45.5),yaw:0.32,pitch:0.585,radius:65.34)
            case 4:return w.horizons.solarStation ? StationPower.view:nil
            default:return nil
            }
        }
    }
}
extension Game {
    func sightseeing(_ w:World,_ index:Int,_ view:Excursion?)->SpaceVoyage {
        SpaceVoyage(w,archive.region,index,seconds:view?.age ?? 0,aspect:frameAspect,
                    angle:view?.angle ?? 0,tilt:view?.tilt ?? 0,
                    scale:view?.magnification ?? 1,reduced:reduceMotion)
    }
    func advanceTrip(backwards:Bool) {
        guard var view=excursion,view.town == .spacecraft else {return}
        let t=view.age
        view.age=backwards ? SpaceVoyage.previous(t):SpaceVoyage.next(t).0
        view.angle=0;view.tilt=0;view.magnification=1
        excursion=view
    }
}
