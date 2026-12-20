import MetalKit

// One natural world from the globe to the orbit gate. Keep the game's
// controls on screen. Only the intervals between recorded frames are edited.
func fieldTripStudy(_ r:Renderer)throws {
    let args=CommandLine.arguments
    let north=args.contains("--north")
    let g=Study.observationGame(r,Archive())
    let panel=g.horizonPanel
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
            if mark(86) {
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
            if mark(45) {Study.press(g,"z");log("Z　時代と交通")}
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
            if mark(41+39*30) {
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
                       height:small ? 1080:2160,frames:6100,finished:{done},frameAt:sample)
    } else {
        for i in 0..<6100 {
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
