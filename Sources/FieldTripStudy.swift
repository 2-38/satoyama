import MetalKit

// One natural world from the globe to the orbit gate. Keep the game's
// controls on screen. Only the intervals between recorded frames are edited.
func fieldTripStudy(_ r:Renderer)throws {
    let args=CommandLine.arguments
    let north=args.contains("--north")
    let g=Study.observationGame(r,Archive())
    let panel=g.horizonPanel
    let stops=args.contains("--stops")
    let changes=FieldStops(stops ? [.electric,.war,.recovery,.propeller,.jet,.express,.desktop,.notebook,.street,.phone]:[])
    let future=FieldStops(stops ? [.urban,.stationPower,.shuttle]:[])
    let frameLimit=stops ? 14500:6100
    let dest=args.firstIndex(of:"--out").flatMap{args.dropFirst($0+1).first}.map{URL(fileURLWithPath:$0)}
    if let dest {try FileManager.default.createDirectory(at:dest,withIntermediateDirectories:true)}
    let firstDate=Date(timeIntervalSince1970:1_797_224_400)
    let original=civicVillage(north)
    var scene=0,origin=0,done=false
    var transcript="frame\tday\ttick\tpopulation\tnote\n"
    var press = -100
    let space=" "
    let dt=1.0/30
    func sample(_ i:Int)throws->(World,Float) {
        let j=i-origin
        func log(_ name:String,_ sender:NSView?=nil) {
            let w=g.world
            var line="\(i)\t\(w.day)\t\(w.tick)\t\(w.population)\t"+name
            if let sender {
                let rect=g.hud.convert(sender.bounds,from:sender)
                let x=rect.midX/g.hud.bounds.width
                let y=g.hud.isFlipped ? rect.midY/g.hud.bounds.height:1-rect.midY/g.hud.bounds.height
                line+=String(format:"\t%.5f\t%.5f",x,y)
            }
            print("FIELD",line)
            fflush(stdout)
            transcript+=line+"\n"
            press=i
        }
        func next(){scene+=1;origin=i+1}
        func click(_ button:NSButton,_ name:String) {
            Study.require(button.isEnabled && !button.isHidden,"inactive control "+name)
            log(name,button)
            button.performClick(nil)
        }
        func now()->Int {g.world.season?.elapsed ?? 0}
        func mark(_ t:Int)->Bool {j==t}
        if scene==5 && !changes.finished || scene==8 && !future.finished {
            (scene==5 ? changes:future).step(g,log)
            origin=i+1
            if press==i || i%4==0 {g.refresh()}
            r.steadyDaylight = !g.frozen && g.effectiveRate>=86400
            return (g.world,1)
        }
        switch scene {
        case 0:
            if mark(0) {g.command(25);log("地球儀を開く")}
            if mark(30) {click(Study.value(g.globeButtons[north ? 911:912]),"湾を見比べる")}
            if mark(72) {click(Study.value(g.globeButtons[north ? 912:911]),north ? "函館湾":"広島湾")}
            if mark(124) {
                log("この場所で作成",Study.value(g.globeButtons[915]))
                g.beginWorld(at:firstDate,zone:Study.value(TimeZone(secondsFromGMT:32400)))
                Study.require(g.archive.origin==original.origin && g.world.setting.terrain==original.world.setting.terrain &&
                              g.world.tick==0 && g.world.season?.elapsed==0 && g.archive.validClock)
                next()
            }
        case 1:
            if let atlas=g.creation,j<300 {r.descend(atlas,Float(j)/30)}
            else {
                if g.creation != nil {g.finishCreation()}
                log("1日目");next()
            }
        case 2:
            if mark(38) {Study.press(g,"z");log("Z　時代と交通")}
            if mark(85) {click(Study.value(panel.routes.first),"鉄道の時代を選ぶ")}
            if mark(121) {
                click(panel.primary,"259日目まで早送り")
                Study.require(g.targetEra == .steam)
                next()
            }
        case 3:
            for _ in 0..<3 where g.targetEra != nil {g.advance(dt)}
            if g.targetEra==nil {
                Study.require(g.world.horizons.rail == .steam && g.frozen)
                log("蒸気機関車の時代");next()
            }
        case 4:
            if mark(34) {
                click(panel.primary,"駅と列車を見る")
                Study.require(g.excursion?.town == .railway)
                Study.press(g,space)
                Study.require(!g.frozen)
            }
            if mark(107) {Study.press(g,"\t",code:48);log("Tab　ホーム")}
            if mark(191) {
                Study.press(g,space)
                Study.press(g,"z")
                Study.require(g.showHorizons && g.frozen)
                log("Z　年表に戻る");next()
            }
            if !g.frozen {g.advance(dt)}
        case 5:
            if mark(22) {click(panel.routes[3],"ドローンの時代を選ぶ")}
            if mark(50) {click(panel.primary,"347日目まで早送り")}
            if j>=50 {
                for _ in 0..<2 where g.targetEra != nil {g.advance(dt)}
                if g.targetEra==nil {
                    Study.require(g.world.horizons.days==346 && g.frozen)
                    log("ドローンの時代");next()
                }
            }
        case 6:
            if mark(18) {click(panel.primary,"上空から見渡す");Study.press(g,space)}
            if stops && (mark(109) || mark(200)) {
                Study.press(g,"\t",code:48)
                Study.require(g.excursion?.destination == .town(.drone,mark(109) ? 1:2))
                log(mark(109) ? "Tab　ドローンを追う":"Tab　機体のそばへ")
            }
            if mark(stops ? 280:86) {
                Study.press(g,"\u{1b}",code:53)
                Study.require(g.excursion==nil && !g.frozen)
                g.chooseSpeed(Season.rates.count-1);log("1週間／秒");next()
            }
            if !g.frozen {g.advance(dt)}
        case 7:
            g.advance(dt)
            if now()>=Season.year {
                Study.press(g,space)
                Study.require(g.frozen && g.world.horizons.days==365)
                log("満1年");next()
            }
        case 8:
            if mark(45) && !g.showHorizons {Study.press(g,"z");log("Z　時代と交通")}
            if mark(76) {click(Study.value(panel.routes.last),"宇宙旅行を選ぶ")}
            if mark(129) {
                click(panel.primary,"3651日目まで早送り")
                Study.require(g.targetEra == .orbit)
            }
            if j>=129 {g.advance(dt)}
            if mark(182) {
                click(panel.pace,"さらに速く")
                Study.require(g.expressCalendar)
                next()
            }
        case 9:
            let before=now()
            let start=CACurrentMediaTime()
            // Condense the long wait. Every frame is an actual state delivered
            // to Game, never a partially restored checkpoint or future fixture.
            repeat {
                g.advance(dt)
                if g.targetEra==nil || now()-before>=3*Season.day {break}
                Study.require(CACurrentMediaTime()-start<20,"calendar worker stopped")
                usleep(2_000)
            } while true
            let year=now()/Season.year
            if before/Season.year != year {log("満\(year)年")}
            if g.targetEra==nil {
                Study.require(g.archive.validClock && g.frozen && g.world.horizons.spaceTravel &&
                              now()==3650*Season.day && !g.expressCalendar)
                next()
            }
        case 10:
            if mark(41) {
                click(panel.primary,"宇宙船に乗る")
                Study.require(g.excursion?.town == .spacecraft)
                if g.excursion?.holdingTrip==true {Study.press(g,"p")}
            }
            if mark(41+27*30) {Study.press(g,"\t",code:48);log("Tab　船窓")}
            if mark(41+33*30) {Study.press(g,"\t",code:48);log("Tab　並走")}
            if stops {
                let points=[(39,"周回"),(45,"夕暮れ"),(51,"夜の地球"),(57,"夜明け")]
                if let (_,title)=points.first(where:{mark(41+$0.0*30)}) {
                    let time=Study.value(g.excursion).age
                    let goal=SpaceVoyage.next(time)
                    Study.press(g,"\r",code:36)
                    Study.require(goal.1==title && g.excursion?.age==goal.0)
                    log("Return　"+title)
                }
            }
            if mark(41+(stops ? 63:39)*30) {
                Study.press(g,"\u{1b}",code:53)
                Study.require(g.excursion==nil && now()==3650*Season.day)
                log("Esc　村に戻る");next()
            }
        default:
            if j>47 {done=true}
        }
        if press==i || i%4==0 {g.refresh()}
        r.steadyDaylight = !g.frozen && g.effectiveRate>=86400
        return (g.world,1)
    }
    if args.contains("--capture"),let dest {
        let small=args.contains("--small")
        try watchMovie(g,to:dest.appendingPathComponent("field-trip.mp4"),width:small ? 1920:3840,
                       height:small ? 1080:2160,frames:frameLimit,finished:{done},frameAt:sample)
    } else {
        for i in 0..<frameLimit {
            try autoreleasepool {
                _=try sample(i)
                _=g.excursionFrame(g.world,1,dt)
                if press==i {try Study.frame(g)}
            }
            if done {break}
        }
    }
    Study.require(done && g.world.horizons.spaceTravel && g.window==nil && g.testing)
    if let dest {try transcript.write(to:dest.appendingPathComponent("timeline.tsv"),atomically:true,encoding:.utf8)}
    print("FIELD_TRIP_OK",g.world.tick,g.world.day)
}

// Extended trip. Every stop opens a real row and uses its enabled buttons.
// Waiting for express advance is the only wall-clock dependent part.
private final class FieldStops {
    typealias Era = Horizons.Chapter
    let stops:[Era]
    var index=0, age=0
    private var evening:(room:HouseVisit,clock:String)?
    enum Phase {case selecting, travelling, visiting, seeking, reading}
    var phase=Phase.selecting
    var finished:Bool {index==stops.count}
    init(_ stops:[Era]) {self.stops=stops}

    func step(_ g:Game,_ log:(String,NSView?)->Void) {
        let era=stops[index],panel=g.horizonPanel,dt=1/30.0
        let f=age
        age+=1
        func move(_ to:Phase) {phase=to;age=0}
        func key(_ ch:String,_ code:UInt16,_ name:String,shift:Bool=false) {
            log(name,nil);Study.press(g,ch,shift:shift,code:code)
        }
        func click(_ button:NSButton) {
            Study.require(!button.isHidden && button.isEnabled,era.title+"　"+button.title)
            log(button.title,button)
            button.performClick(nil)
        }
        func entry()->NSButton {
            let doc=Study.value(panel.scroll.documentView)
            return Study.value(doc.subviews.compactMap{$0 as? NSButton}.first{$0.tag==era.rawValue})
        }
        func leave() {
            if !g.frozen {Study.press(g," ")}
            if !g.showHorizons {key("z",6,"Z　年表へ")}
            Study.require(g.showHorizons && g.frozen && g.targetEra==nil && g.excursion==nil)
            index+=1;move(.selecting)
        }
        func elapsed()->Int {Study.value(g.world.season).elapsed}
        switch phase {
        case .selecting:
            if era == .urban {
                // Hold a clear view of the first anniversary, then take the
                // route button for today's aircraft without changing the date.
                if f==0 {Study.require(g.frozen && g.world.horizons.days==365)}
                if f==111 {key("z",6,"Z　今の街")}
                if f==158 {
                    let b=Study.value(panel.routes.first{$0.tag==TownLens.aircraft.rawValue})
                    click(b)
                    Study.require(g.excursion?.town == .aircraft)
                    Study.press(g," ")
                }
                if f==263 {
                    key("\t",48,"Tab　双発機を遠くから眺める")
                    Study.require(g.excursion?.destination == .town(.aircraft,1))
                }
                if f==355 {leave()}
                if !g.frozen {g.advance(dt)}
                return
            }
            if f==0 && !g.showHorizons {key("z",6,"Z　時代と交通")}
            Study.require(g.showHorizons && g.targetEra==nil && g.frozen)
            if f==12 {let b=entry();b.scrollToVisible(b.bounds)}
            if f==28 {
                let b=entry()
                log(era.title,b);b.performClick(nil)
            }
            if f==61 {
                click(panel.primary)
                Study.require(g.targetEra==era)
                move(.travelling)
            }
        case .travelling:
            if era.rawValue>=730 && f==29 {click(panel.pace)}
            let before=elapsed()
            if g.expressCalendar {
                let start=CACurrentMediaTime()
                repeat {
                    g.advance(dt)
                    if g.targetEra==nil || elapsed()-before>=5*Season.day {break}
                    Study.require(CACurrentMediaTime()-start<20,"calendar worker stopped")
                    usleep(2_000)
                } while true
            } else {g.advance(dt)}
            let year=elapsed()/Season.year
            if before/Season.year != year {log("満\(year)年",nil)}
            if g.targetEra==nil {
                Study.require(g.frozen && elapsed()==era.rawValue*Season.day && g.world.horizons.reached(era))
                log(era.title+"　\(era.rawValue+1)日目",nil)
                move(.visiting)
            }
        case .visiting:
            if f==26 {
                click(era == .street ? panel.usage:panel.primary)
                Study.require(g.excursion != nil && !g.showHorizons)
                if era.subject?.moves==true && era != .stationPower {Study.press(g," ")}
            }
            if f<26 {return}
            switch era {
            case .electric,.express:
                Study.require(g.excursion?.town == .railway)
                if f==104 {key("\r",36,"Return　客車に乗る");Study.require(g.excursion?.trainSeat != nil)}
                if f==196 {key("\t",48,"Tab　反対の窓")}
                if f==275 {key("\r",36,"Return　駅へ");Study.require(g.excursion?.trainSeat==nil)}
                if f==322 {leave()}
            case .war,.recovery:
                let dark=era == .war
                Study.require(dark ? g.world.horizons.wartime:g.world.horizons.recovery)
                if f==61 {key("\t",48,dark ? "Tab　運休中のホーム":"Tab　運転を再開した駅")}
                if f==129 {
                    key("\u{1b}",53,"Esc　村へ")
                    g.chooseSpeed(Season.rates.count-2)
                    if g.frozen {Study.press(g," ")}
                }
                if !g.frozen && elapsed()>=era.rawValue*Season.day+7*Season.hour {
                    Study.press(g," ");g.chooseSpeed(0);log(dark ? "灯りを覆う夜":"明かりが戻った夜",nil)
                }
                if f==194 {
                    key("e",14,"E　家の中へ")
                    let room=Study.value(g.excursion?.home)
                    let plan=Study.value(RoomPlan(g.world,room))
                    Study.require(g.frozen && g.world.hour>=21 && g.world.blackout==dark && plan.blackout==dark)
                    if dark {evening=(room,g.world.clockLabel)}
                    else {
                        Study.require(evening?.room==room && evening?.clock==g.world.clockLabel,
                                      "the two evenings must show the same floor at the same time")
                    }
                    print("FIELD_HOME",era.title,g.world.clockLabel,plan.blackout,room)
                }
                if f==280 {leave()}
            case .propeller,.jet:
                Study.require(g.excursion?.town == .aircraft)
                if f==127 {key("\t",48,"Tab　遠くから眺める")}
                if f==192 {leave()}
            case .desktop:
                Study.require(g.excursion?.home != nil)
                if f==118 {leave()}
            case .notebook:
                Study.require(g.excursion?.home != nil)
                if f==110 {leave()}
            case .street:
                Study.require(g.excursion?.monitor != nil)
                if f==120 {key("\r",36,"Return　橋の映像を拡大")}
                if f==194 {key("\t",48,"Tab　大通りへ")}
                if f==262 {key("\r",36,"Return　机の画面に戻る")}
                if f==316 {leave()}
            case .phone:
                if f==26 {Study.require(g.excursion?.phone?.page == .rail)}
                if f==106 {key("\t",48,"Tab　スマホから街頭へ")}
                if f==171 {key("\u{f703}",124,"→　場所を替える")}
                if f==239 {key("z",6,"Z　時代と交通")}
                if f==260 {
                    let b=entry()
                    log("スマートフォンの行を選ぶ",b);b.performClick(nil)
                }
                if f==293 {
                    click(panel.usage)
                    move(.seeking)
                    return
                }
            case .stationPower:
                Study.require(g.excursion?.destination == .town(.railway,4))
                if f==129 {leave()}
            case .shuttle:
                Study.require(g.excursion?.town == .shuttle)
                if f==180 {key("\t",48,"Tab　機内から")}
                if f==320 {key("\t",48,"Tab　駅と海岸を見渡す")}
                if f==415 {leave()}
            default:Study.require(false,"no stop for "+era.title)
            }
            if !g.frozen {g.advance(dt)}
        case .seeking:
            if g.targetEra != nil {g.advance(dt)}
            if g.targetEra==nil {
                Study.require(g.frozen && elapsed()<(era.rawValue+2)*Season.day)
                if g.excursion?.reading != nil {
                    log("スマホを使う人",nil);move(.reading)
                } else {log("この日は使う人がいません",nil);leave()}
            }
        case .reading:
            if f==72 {
                key("\r",36,"⇧Return　手元",shift:true)
                Study.require(g.excursion?.reading?.angle == .hands)
            }
            if f==143 {
                key("\r",36,"⇧Return　表情",shift:true)
                Study.require(g.excursion?.reading?.angle == .face)
            }
            if f==223 {
                let id=Study.value(g.excursion?.reading?.person)
                key("n",45,"N　この人の人生")
                Study.require(g.showLife && g.lifePanel.visibleID==id && g.excursion?.reading?.person==id)
            }
            if f==350 {key("n",45,"N　部屋に戻る")}
            if f==375 {leave()}
        }
    }
}
