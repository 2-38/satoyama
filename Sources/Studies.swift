import MetalKit
private func studySpan(_ positions: [Float]) -> Float {
    guard let low=positions.min(), let high=positions.max() else {Study.fail("empty geometry")}
    return high-low
}

func studies(_ r:Renderer,_ mode:String)throws ->Bool {
    if mode=="homecoming" {try replayReturn(r);return true}
    if mode=="daytalk" {try responseStudy();return true}
    if mode=="scenery-audit" {try inspectScenery(r);return true}
    if ["recall","choices","dialogue","council","meal","decline","natural","stroll","postpone","record","late","again"].contains(mode) {try ResidentEngine.shared.loadStudy()}
    if mode=="portraits" || mode=="light" {try familyReport(r,true);return true}
    if mode=="late" {try lateAppointment(r);return true}
    if mode=="streets" {try streetComparison(r);return true}
    if mode=="reroute" {try replayAppointment(r);return true}
    if mode=="again" {try laterInvitation(r);return true}
    if ["encounter","fourth","schedule","turns","opening","later"].contains(mode) {try encounter(r,mode);return true}
    if mode=="coverage" {coverageStudy();return true}
    if mode=="recall" {try recallStudy();return true}
    if mode=="choices" {try choiceStudy();return true}
    if mode=="dialogue" {try dialogueStudy();return true}
    if mode=="resident-failures" {try failureStudy(r);return true}
    if mode=="offline" {missingService(r);return true}
    if ["council","meal","decline","natural","stroll","postpone"].contains(mode) {try consultation(r,mode);return true}
    if mode=="speciation" {try branchFilm(r);return true}
    if mode=="startup" || mode=="dawn" {try firstConversations(r,mode);return true}
    if mode=="relatives" {try familyReport(r);return true}
    if mode=="record" || mode=="relaunch" {try memoryStudy(r,mode=="record");return true}
    if mode=="arrival" {try arrivals(r);return true}
    if mode=="network" {try networkReport(r);return true}
    if mode=="small" || mode=="large" {try rangeReport(r,mode=="large");return true}
    if mode=="scale" || mode=="dimensions" {try scaleStudy(r,mode=="scale");return true}
    if mode=="plumage" {try sparrowForms(r);return true}
    if mode=="sparrows" {try sparrowStudy(r);return true}
    if mode=="nesting" {try sparrowNestStudy(r);return true}
    if mode=="faces-live" {
        _=NSApplication.shared
        let g=Game(r,true);g.isPaused=true;g.agentMode=3
        let enc=JSONEncoder();enc.outputFormatting = .sortedKeys
        let item=NSMenuItem(title:"",action:#selector(Game.menuCommand(_:)),keyEquivalent:"")
        item.tag=52
        g.archive=Archive.natural(seed:81)
        Study.require(!g.validateMenuItem(item))
        g.menuCommand(item)
        Study.require(g.follow==nil && !g.portraitMode)
        g.archive=Archive(seed:81)
        for _ in 0..<488 {g.archive.forward()}
        r.fraction=1
        let before=try enc.encode(g.world)
        let key=Study.value(NSEvent.keyEvent(with:.keyDown,location:.zero,modifierFlags:.shift,timestamp:0,
                windowNumber:0,context:nil,characters:"L",charactersIgnoringModifiers:"l",isARepeat:false,keyCode:37))
        let total=g.world.people.count
        var telephotos=0
        Study.require(total>3 && g.validateMenuItem(item))
        g.command(42)
        let first=Study.value(g.follow)
        var seen=Set<Int>()
        for turn in 0...total {
            if turn%2==0 {g.keyDown(with:key)} else {g.menuCommand(item)}
            let i=Study.value(g.follow),a=g.world.people[i]
            Study.require(g.portraitMode && g.validateMenuItem(item))
            if turn==0 || turn==total {Study.require(i==first)}
            if turn==total {break}
            Study.require(seen.insert(i).inserted)
            if turn<3 {Study.require(a.species==turn)}
            let pose=r.camera
            try capture(r,g.world,"face-\(turn).png",turn<3 ? 3840:960,turn<3 ? 2160:540,portrait:i)
            let view=Study.value(r.portraitView)
            Study.require(pose.center==r.camera.center && pose.eye==r.camera.eye)
            let height=view.center.y-g.world.footing(a.p).y
            print("face",turn,i,a.species,"height",height,"radius",view.radius,"yaw",view.yaw,"pitch",view.pitch)
            Study.require(height>0 && height<2 && view.radius>0.18)
            let focal=r.lastMagnification
            if focal>1 {
                telephotos+=1
                Study.require(a.species==0 && focal<=3.641)
                for p:P in [.zero,P(0.8,0.6),P(-0.8,-0.6)] {
                    let (origin,direction)=r.portraitRay(p)
                    let inFront=dot(origin-view.eye,normalize(view.center-view.eye))
                    Study.require(abs(inFront-0.075)<0.0002)
                    let q=r.matrix*F(origin+0.48*direction,1)
                    Study.require(length(P(q.x,q.y)/q.w-p)<0.0002)
                }
            }
            if a.species != 0 {Study.require(focal==1)}
            Study.require(r.portraitLens.isAutomatic)
            let drag=Study.value(NSEvent.mouseEvent(with:.leftMouseDragged,location:NSPoint(x:9,y:8),
                modifierFlags:[],timestamp:1,windowNumber:0,context:nil,eventNumber:2,clickCount:1,pressure:1))
            g.mouseDragged(with:drag)
            Study.require(!r.portraitLens.isAutomatic && g.follow==i && r.camera.radius==view.radius)
            Study.require(r.portraitLens.magnification(view.radius,a)+0.0001>=focal)
            Study.require(abs(r.camera.yaw-view.yaw)<0.001 && abs(r.camera.pitch-view.pitch)<0.001)
        }
        g.back()
        Study.require(g.follow==nil && !g.portraitMode)
        g.command(17);g.menuCommand(item)
        Study.require(r.underground.mode==0 && g.follow==first)
        g.command(9)
        Study.require(!g.portraitMode)
        let saved=try enc.encode(g.world)
        let loaded=try PropertyListDecoder().decode(Archive.self,from:PropertyListEncoder().encode(g.archive))
        let again=try enc.encode(loaded.past(loaded.world.tick).world)
        Study.require(saved==before && saved==again)
        print("portrait menu, key, camera, escape, save and replay OK",total,"telephoto",telephotos)
        if CommandLine.arguments.contains("--film") {
            let origin=g.archive
            for turn in [2,4,-1] {
                g.command(9);g.archive=origin
                if turn<0 {
                    let a=Study.value(g.world.people.first{$0.identity==2})
                    _=g.archive.inject(2,a.p,request:"sample",recipient:"person:2")
                    g.follow=Study.value(g.world.people.firstIndex{$0.identity==2})
                    g.menuCommand(item)
                } else {for _ in 0...turn {g.menuCommand(item)}}
                let j=Study.value(g.follow),key=Study.value(g.world.people[j].actorKey)
                var previous=g.world,last=r.camera,drift:Float=0
                try movie(r,"portrait-\(turn<0 ? "water":String(turn))",turn<0 ? 171:120,portrait:j) { frame in
                    if frame%3==0 {previous=g.world;g.archive.forward()}
                    let f=Float(frame%3)/3
                    let w=g.world.interpolated(from:previous,f)
                    Study.require(w.people.indices.contains(j) && w.people[j].actorKey==key)
                    r.portraitLens.elapsed=1/30
                    r.fraction=f
                    if let v=r.portraitView {
                        if frame%10==2 {print("orbit",turn,frame,j,w.tick,v.yaw,v.radius,v.pitch,r.portraitLens.isAutomatic)}
                        if frame>1 {drift=max(drift,length(dir(v.yaw)-dir(last.yaw)))}
                        last=v
                    }
                    return w
                }
                print("turn per frame",turn,drift)
                Study.require(drift<0.077 && (turn != 4 || drift>0))
            }
        }
        return true
    }
    if mode=="close-looks" {
        _=NSApplication.shared
        let g=Game(r,true);g.isPaused=true
        let menu=NSMenu(title:"小さな景色")
        let mammals=NSMenu(title:"野生動物を選ぶ")
        let enc=JSONEncoder();enc.outputFormatting = .sortedKeys
        var inspected=Set<Int>()
        for seasonal in ["wild","path","city","shore","north","cottage","summer"] {
            let terrain=seasonal=="summer" ? "shore":seasonal
            g.command(9)
            g.archive=terrain=="wild" ? Archive.natural(seed:81,setting:Setting(),region:nil):Archive(seed:81)
            let marine=terrain=="shore" || terrain=="north"
            if marine {
                let north=terrain=="north"
                let bay=Region.japan(north)
                let place=Setting(coastline:true,latitude:bay.lat,climate:bay.climate,terrain:north ? 2:1)
                g.archive=Archive.natural(seed:81,setting:place,region:bay,at:Date(timeIntervalSince1970:1783416600),
                                          zone:Study.value(TimeZone(secondsFromGMT:0)))
                if seasonal=="shore" {g.archive.world.season?.month=3}
                r.region(bay,81)
            }
            if terrain=="cottage" {
                r.region(nil,81)
                g.archive=Archive.natural(seed:81,at:Date(timeIntervalSince1970:1797224400),zone:Study.value(TimeZone(secondsFromGMT:32400)))
                g.archive.world.season?.camp=0
                g.archive.world.season?.settled=35
                g.archive.world.lots[0]=Lot(use:.home)
            }
            if terrain=="path" {g.archive.world.rain=true}
            if terrain=="city" {
                g.archive.world.era=4
                g.archive.world.lots[4]=Lot(use:.tower)
                g.archive.world.lots[1]=Lot(use:.flat)
            }
            let before=try enc.encode(g.archive)
            try capture(r,g.world,seasonal+"-start.png",640,360)
            g.menuNeedsUpdate(menu)
            g.menuNeedsUpdate(mammals)
            let choices=(menu.items+mammals.items).filter{CloseLook(rawValue:$0.tag) != nil}
            let wildlife=Set(mammals.items.map(\.tag))
            for choice in choices {
                let kind=Study.value(CloseLook(rawValue:choice.tag))
                Study.require(wildlife.contains(choice.tag)==kind.visitor)
            }
            Study.require(choices.contains{$0.tag==CloseLook.bellis.rawValue} == (terrain=="north"))
            Study.require(choices.contains{$0.tag==CloseLook.ringless.rawValue} == (seasonal=="summer"))
            Study.require(choices.contains{$0.tag==CloseLook.naruto.rawValue} == (terrain=="shore"))
            Study.require(choices.contains{$0.tag==CloseLook.murasoi.rawValue} == (terrain=="north"))
            Study.require(choices.contains{$0.tag==CloseLook.chigodara.rawValue} == (terrain=="north"))
            Study.require(choices.contains{$0.tag==CloseLook.iris.rawValue} == (seasonal=="shore"))
            Study.require(choices.contains{$0.tag==CloseLook.tigerLily.rawValue} == (terrain=="north"))
            Study.require(choices.contains{$0.tag==CloseLook.doe.rawValue} == (terrain=="shore"))
            for visitor in [CloseLook.pondFrog,.wrinkledFrog] {
                Study.require(choices.contains{$0.tag==visitor.rawValue} == (terrain=="shore"))
            }
            print("choices",terrain,choices.map{$0.tag})
            Study.require(choices.contains{$0.tag==CloseLook.tidal.rawValue} == marine)
            Study.require(choices.contains{$0.tag==CloseLook.darner.rawValue} == (terrain=="shore"))
            Study.require(choices.contains{$0.tag==CloseLook.damsel.rawValue} == (terrain=="north"))
            Study.require(choices.contains{$0.tag==CloseLook.maackii.rawValue} == (terrain=="shore"))
            Study.require(choices.contains{$0.tag==CloseLook.xuthus.rawValue} == (terrain=="north"))
            Study.require(choices.contains{$0.tag==CloseLook.ezoSnail.rawValue} == (terrain=="north"))
            Study.require(choices.contains{$0.tag==CloseLook.winkle.rawValue} == (terrain=="shore"))
            Study.require(choices.contains{$0.tag==CloseLook.akate.rawValue} == (terrain=="shore"))
            Study.require(choices.contains{$0.tag==CloseLook.waveHand.rawValue} == (terrain=="shore"))
            Study.require(choices.contains{$0.tag==CloseLook.bubble.rawValue} == (terrain=="shore"))
            Study.require(choices.contains{$0.tag==CloseLook.stripedSnake.rawValue} == (terrain=="shore"))
            Study.require(choices.contains{$0.tag==CloseLook.skink.rawValue} == (terrain=="shore"))
            Study.require(choices.contains{$0.tag==CloseLook.grassLizard.rawValue} == (terrain=="north"))
            Study.require(choices.contains{$0.tag==CloseLook.reeves.rawValue} == (terrain=="north"))
            Study.require(choices.contains{$0.tag==CloseLook.slider.rawValue} == (terrain=="north"))
            if terrain=="cottage" {
                Study.require(choices.contains{$0.tag==CloseLook.thatch.rawValue})
            }
            for i in choices {
                let id=i.tag
                Study.require(g.validateMenuItem(i))
                let subject=Study.value(CloseLook(rawValue:id))
                let sites=r.closeLooks(g.world,subject)
                g.command(9)
                for k in 0..<min(subject == .tidal ? 5:3,sites.count) {
                    g.menuCommand(i)
                    Study.require(g.inspectingSite && r.camera.center==sites[k].center)
                    if subject.follows {Study.require(Study.value(g.closestSite)<=r.camera.radius)}
                    // A local AppKit drag, never posted to the user's screen.
                    let event=Study.value(NSEvent.mouseEvent(with:.leftMouseDragged,location:NSPoint(x:2,y:1),
                        modifierFlags:[],timestamp:1,windowNumber:0,context:nil,eventNumber:2,clickCount:1,pressure:1))
                    let before=r.camera
                    g.mouseDragged(with:event)
                    Study.require(g.inspectingSite && r.camera.center==before.center)
                    Study.require(abs(r.camera.pitch-before.pitch)<0.0001)
                    if before.pitch<0 {
                        r.camera.radius*=4
                        g.mouseDragged(with:event)
                        Study.require(abs(r.camera.eye.y-before.eye.y)<0.0001)
                        r.camera=before
                    }
                    if !inspected.contains(id) || (subject == .maple && terrain=="path") {
                        let label=terrain+"-"+String(id)+"-"+String(k)+".png"
                        try capture(r,g.world,label,1536,864)
                    }
                }
                if subject.follows {
                    let yaw=r.camera.yaw+0.234,pitch=r.camera.pitch+0.081,range=r.camera.radius*1.24
                    r.camera.yaw=yaw;r.camera.pitch=pitch;r.camera.radius=range
                    var later=g.world;later.tick+=93
                    g.centerVisitor(later)
                    let last=Study.value(r.closeLooks(later,subject).last)
                    Study.require(distance(last.center,r.camera.center)<0.0001)
                    Study.require(r.camera.pitch==pitch && r.camera.radius==range)
                    Study.require(distance(dir(r.camera.yaw),dir(last.yaw+0.234))<0.0001)
                    g.back();Study.require(!g.inspectingSite)
                    g.menuCommand(i);r.camera.center+=east
                    let shifted=r.camera.center;g.centerVisitor(later)
                    Study.require(!g.inspectingSite && r.camera.center==shifted)
                    g.menuCommand(i)
                    later.community.values=later.community.values.map{_ in 0}
                    g.centerVisitor(later)
                    Study.require(!g.inspectingSite && r.camera.radius>=2)
                }
                inspected.insert(id)
                g.command(9)
                Study.require(!g.inspectingSite)
            }
            let after=try enc.encode(g.archive)
            Study.require(after==before)
        }
        print("close looks",inspected.sorted())
        Study.require(inspected.count==CloseLook.allCases.count)
        return true
    }
    if mode=="harbours" {
        _=NSApplication.shared
        let g=Game(r,true);g.isPaused=true
        let enc=JSONEncoder();enc.outputFormatting = .sortedKeys
        let menu=NSMenu(title:"港を眺める")
        g.archive=Archive(seed:81)
        g.menuNeedsUpdate(menu)
        Study.require(!menu.items.contains{$0.tag==50})
        for north in [false,true] {
            let region=Region.japan(north)
            let bay=north ? "north":"south"
            let setting=Setting(coastline:true,latitude:region.lat,climate:region.climate,terrain:north ? 2:1)
            g.archive=Archive.natural(seed:81,setting:setting,region:region)
            g.menuNeedsUpdate(menu)
            Study.require(!menu.items.contains{$0.tag==50})
            g.command(50)
            Study.require(!g.watchFerry)
            g.archive=Archive(seed:81,setting:setting,region:region)
            r.region(region,81);r.fraction=1
            g.menuNeedsUpdate(menu)
            Study.require(menu.items.map{$0.tag}==[50,51])
            let ship=Study.value(menu.item(withTag:50)),quay=Study.value(menu.item(withTag:51))
            g.command(43)
            g.menuCommand(ship)
            Study.require(g.validateMenuItem(ship) && ship.state == .on && !g.watchBird && g.watchFerry)
            for _ in 0..<780 {
                g.archive.forward()
                let phase=g.world.ferry.phase
                g.centerFerry(g.world,1)
                if [45,192,368,512,712].contains(phase) {
                    print("voyage",bay,g.world.tick,g.world.era,phase,g.world.ferry.passengers)
                    try capture(r,g.world,bay+"-crossing-"+String(g.world.tick)+".png",1600,900)
                }
            }
            let initial=try enc.encode(g.world)
            r.camera.yaw=0.73;r.camera.radius=4.33
            g.centerFerry(g.world,0.6)
            Study.require(r.camera.yaw==0.73 && r.camera.radius==4.33)
            g.back()
            Study.require(!g.watchFerry)
            g.menuCommand(ship);g.command(43)
            Study.require(g.watchBird && !g.watchFerry)
            g.menuCommand(ship);g.menuCommand(quay)
            Study.require(!g.watchFerry && !g.watchBird && r.camera.center==Passage.quay.center)
            try capture(r,g.world,bay+"-quay.png",1600,900)
            g.command(9)
            let encoded=try PropertyListEncoder().encode(g.archive)
            let loaded=try PropertyListDecoder().decode(Archive.self,from:encoded)
            let saved=try enc.encode(g.world),replay=try enc.encode(loaded.past(loaded.world.tick).world)
            Study.require(saved==initial && saved==replay)
            print("menu save replay OK",bay,g.world.tick)
        }
        return true
    }
    if mode=="lenses" {
        _=NSApplication.shared
        let g=Game(r,true);g.isPaused=true;g.agentMode=3
        let enc=JSONEncoder();enc.outputFormatting = .sortedKeys
        g.archive=Archive(seed:81)
        let initial=try enc.encode(g.world)
        r.fraction=1
        try capture(r,g.world,"lens-start.png",960,540)
        let menu=NSMenu(title:"野生動物を選ぶ")
        g.menuNeedsUpdate(menu)
        Study.require(menu.items.map{$0.tag}==Species.allCases.map{120+$0.rawValue})
        for kind in Species.allCases {
            let item=Study.value(menu.item(withTag:120+kind.rawValue))
            let group=g.world.ecology.animals.filter{$0.species==kind}
            Study.require(g.validateMenuItem(item) && !group.isEmpty)
            g.command(17)
            let start=r.wildlifeEntry(group,g.world)
            for offset in 0...group.count {
                let a=group[(start+offset)%group.count]
                g.menuCommand(item)
                Study.require(r.underground.mode==0 && g.validateMenuItem(item) && item.state == .on)
                Study.require(g.wildlifeID==a.id && distance(r.camera.center,a.focus(g.world.seconds,in:g.world))<0.00001)
                Study.require(r.camera.radius>=a.closestLens && r.camera.radius.isFinite)
            }
            g.command(10)
            Study.require(g.wildlifeID==nil)
            let a=group[start], key="wild:"+String(a.id)
            let cmd:Object=["op":"follow","target":key,"world":g.archive.id.uuidString,"request":"observe-"+String(a.id)]
            let response=g.agentRequest(cmd)
            Study.require(response["ok"] as? Bool==true && g.wildlifeID==a.id)
            r.fraction=1;r.caption=""
            let name="lens-"+String(kind.rawValue)
            print(name,kind.name,a.id,group.count,r.camera.radius)
            try capture(r,g.world,name+".png")
            g.command(10)
        }
        let after=try enc.encode(g.world)
        Study.require(initial==after)
        for i in g.archive.world.ecology.animals.indices {g.archive.world.ecology.animals[i].state="休息"}
        g.archive.world.ecology.animals.removeAll{$0.species == .fox}
        g.menuNeedsUpdate(menu)
        for kind in Species.allCases {
            let item=Study.value(menu.item(withTag:120+kind.rawValue))
            let hidden=kind == .bat || kind == .firefly || kind == .fox
            Study.require(g.validateMenuItem(item) != hidden)
            if hidden {
                g.menuCommand(item);Study.require(g.wildlifeID==nil)
                if let a=g.world.ecology.animals.first(where:{$0.species==kind}) {
                    let cmd:Object=["op":"follow","target":"wild:"+String(a.id),"world":g.archive.id.uuidString,"request":"asleep-"+String(a.id)]
                    let response=g.agentRequest(cmd)
                    Study.require(response["ok"] as? Bool==false && g.wildlifeID==nil)
                }
            }
        }
        var setting=Setting()
        setting.origin=CivilOrigin(Date(timeIntervalSince1970:1797224400),TimeZone(secondsFromGMT:32400)!)
        for seed:UInt64 in [81,13,37] {
            g.archive=Archive(seed:seed,setting:setting)
            try capture(r,g.world,"natural-"+String(seed)+".png",960,540)
            for kind in Species.allCases {
                if !g.world.ecology.animals.contains(where:{$0.species==kind && $0.canObserve}) {continue}
                g.command(120+kind.rawValue)
                let name="natural-"+String(seed)+"-"+String(kind.rawValue)
                print(name,"selected",g.wildlifeID ?? -1)
                try capture(r,g.world,name+".png",1280,720)
                g.command(10)
            }
        }
        print("wildlife menu and follow: eight species, full cycle, hidden targets, unchanged world")
        return true
    }
    if mode=="avian" {
        _=NSApplication.shared
        let g=Game(r,true);g.isPaused=true
        let enc=JSONEncoder();enc.outputFormatting = .sortedKeys
        for north in [false,true] {
            let m=Mesh()
            m.riverBird(north,0,true)
            let key=Watch.scientific(north,0)
            let x=m.v.map{$0.p.x},z=m.v.map{$0.p.z}
            let length=studySpan(z)*1000,span=studySpan(x)*1000
            print("spread mm",key,length,span)
            let form=Study.value(BirdForm.table[key],"no bird dimensions")
            Study.require(abs(length-form.lengthMM)<1 && abs(span-Study.value(form.spanMM,"no wingspan"))<1)
        }
        for b in FieldBird.allCases {
            let m=Mesh()
            m.plumage(b,0,0,true)
            let x=m.v.map{$0.p.x},z=m.v.map{$0.p.z}
            let length=studySpan(z)*1000,span=studySpan(x)*1000
            let test=World(seed:81,setting:Setting(coastline:true,terrain:b == .tit ? 2:1))
            let (point,angle)=b.location(test,0)
            let camera=b.camera(test,0)
            let vp=camera.vp(16.0/9)*look(camera.eye,camera.center)
            let placement=Mesh()
            placement.pose(point,angle)
            placement.plumage(b,0,0,b == .swallow)
            var lo=P(repeating:1),hi=P(repeating:-1)
            for vertex in placement.v {
                let q=vp*F(vertex.p.xyz,1)
                Study.require(q.w>0)
                let projected=P(q.x,q.y)/q.w
                lo=simd_min(lo,projected);hi=simd_max(hi,projected)
            }
            let frac=(hi-lo)/2
            print("framing width height",b.name,frac.x,frac.y)
            Study.require(lo.x > -1 && lo.y > -1 && hi.x<1 && hi.y<1)
            let posed=Mesh()
            posed.plumage(b,0,0,b == .swallow)
            let y=posed.v.map{$0.p.y}, high=Study.value(y.max(),"empty geometry"),low=Study.value(y.min(),"empty geometry")
            let clearance=b.height+low
            print("spread mm",b.name,length,span,"height mm",(high-low)*1000)
            fflush(stdout)
            if b != .duck && b != .swallow {print("foot mm",clearance*1000)}
            Study.require(high-low < b.form.lengthMM*0.001)
            if b != .duck && b != .swallow {Study.require(abs(clearance)<0.001)}
            Study.require(abs(length-b.form.lengthMM)<1 && abs(span-Study.value(b.form.spanMM,"no wingspan"))<1)
        }
        for north in [false,true] {
            let region=Region.japan(north)
            let bay=north ? "north":"south"
            let setting=Setting(coastline:true,latitude:region.lat,climate:region.climate,terrain:north ? 2:1)
            g.archive=Archive(seed:81,setting:setting,region:region)
            r.region(region,81)
            g.watchBird=false
            let slots=Watch.slots(g.world)
            print(bay,slots)
            let menu=NSMenu()
            g.menuNeedsUpdate(menu)
            Study.require(menu.items.map{$0.tag-100}==slots)
            let initial=try enc.encode(g.world)
            for slot in slots+[0] {
                g.command(43);Study.require(g.watchBird && g.birdSlot==slot)
                print("O",slot,Watch.title(g.world,slot))
            }
            for item in menu.items.reversed() {
                g.menuCommand(item)
                Study.require(g.birdSlot==item.tag-100 && g.validateMenuItem(item) && item.state == .on)
            }
            let unchanged=try enc.encode(g.world)
            Study.require(unchanged==initial)
            for slot in slots {
                let w=g.world
                r.fraction=1;r.caption=Watch.title(w,slot)
                r.camera=Watch.view(w,w.seconds,slot)
                try capture(r,w,bay+"-"+String(slot)+".png")
            }
            let sequence=slots.filter{$0==0 || $0>=3}
            var sparrowID:Int?
            try movie(r,bay+"-watch",sequence.count*90) { i in
                if i%3==0 {g.previous=g.world;g.archive.forward()}
                let slot=sequence[i/90]
                r.fraction=Float(i%3)/3
                let w=g.world.interpolated(from:g.previous,r.fraction)
                r.caption=Watch.title(w,slot)
                if slot==4 && sparrowID==nil {sparrowID=FieldBird.observed(w)?.id;print("sparrow",sparrowID ?? -1)}
                let individual=slot==4 ? w.ecology.animals.first{$0.id==sparrowID}:nil
                r.camera=Watch.view(w,w.seconds+(r.fraction-1)*0.1,slot,individual,
                                    after:r.camera,elapsed:1.0/30)
                if slot==0 || slot>4 {r.camera.radius=0.52}
                return w
            }
            let encoded=try PropertyListEncoder().encode(g.archive)
            let loaded=try PropertyListDecoder().decode(Archive.self,from:encoded)
            let saved=try enc.encode(g.world),restored=try enc.encode(loaded.world),replay=try enc.encode(loaded.past(loaded.world.tick).world)
            Study.require(saved==restored && saved==replay)
            print("save replay OK",bay,g.world.tick)
        }
        return true
    }
    if mode=="gulls" {
        Study.require(Watch.slots(World(setting:Setting(coastline:true))).isEmpty)
        for kind in 1...2 {
            let m=Mesh()
            m.gull(kind,0,0,0)
            let x=m.v.map{$0.p.x},z=m.v.map{$0.p.z}
            let length=studySpan(z),span=studySpan(x)
            print("gull metres",kind,length,span)
            Study.require(abs(length-(kind==1 ? 0.47:0.61))<0.001)
            Study.require(abs(span-(kind==1 ? 1.20:1.35))<0.001)
        }
        for north in [false,true] {
            let region=Region.japan(north)
            var w=World(seed:81,setting:Setting(coastline:true,latitude:region.lat,climate:region.climate,terrain:north ? 2:1))
            r.region(region,81)
            Study.require(Watch.slots(w).filter{$0<3} == (north ? [0,1,2]:[0,1]))
            let slot=north ? 2:1
            r.caption=Watch.title(w,slot)
            try movie(r,north ? "slaty":"blacktail",210){i in
                if i%3==0 {w.step()}
                r.fraction=Float(i%3)/3
                r.camera=Watch.view(w,w.seconds+(r.fraction-1)*0.1,slot)
                return w
            }
        }
        return true
    }
    if mode=="watch" {
        var w=World()
        try movie(r,"watch",420){i in
            if i%210==0 {
                let north=i>=210
                let region=Region.japan(north)
                w=World(setting:Setting(coastline:true,latitude:region.lat,climate:region.climate,terrain:north ? 2:1))
                r.region(region,81)
                r.caption=Watch.title(w)
            }
            if i%3==0 {w.step()}
            r.fraction=Float(i%3)/3
            r.camera=Watch.view(w,w.seconds+(r.fraction-1)*0.1)
            return w
        }
        return true
    }
    if mode=="quality" {
        var w=World()
        for _ in 0..<16 {w.step()}
        for (name,c) in [("full",overview),("settlement",Camera()),("residents",Camera(center:V(7,1.37,-0.17),yaw:0.026,pitch:0.167,radius:4.21)),("river",Camera(center:V(-0.61,0.68,-5.5),yaw:0.03,pitch:0.12,radius:3.58))] {
            r.camera=c
            try capture(r,w,name+".png")
        }
        for _ in 16..<7610 {w.step()}
        r.camera=Camera(center:V(0,4,0),yaw:-0.25,pitch:0.81,radius:78)
        try capture(r,w,"towers.png")
        r.underground=Subsurface(mode:2,progress:0.57)
        r.camera=r.underground.camera
        try capture(r,w,"tunnel.png")
        r.underground.mode=0
        w=World()
        var prev=w
        try movie(r,"quality",300){i in
            r.camera=Camera(center:V(4.7,1.45,-1.2),yaw:-0.95+Float(i)*0.0042,pitch:0.22,radius:8.45)
            if i%3==0 {prev=w;w.step()}
            r.fraction=Float(i%3)/3
            return w.interpolated(from:prev,r.fraction)
        }
        return true
    }
    if mode=="cycle" {
        var w=World()
        r.underground=Subsurface(mode:1,cut:2,depth:1)
        r.camera=Camera(center:V(4,-0.3,2),yaw:0,pitch:0.01,radius:27);r.showWater=true
        try movie(r,"cycle",480){i in
            for _ in 0..<4 {w.step()}
            return w
        }
        let air=Study.value(w.atmosphere,"missing water cycle")
        print("sea",air.fromSea,"returned",air.returned)
        return true
    }
    if mode=="rain" {
        var w=World()
        r.underground=Subsurface(mode:1,cut:2,depth:4.5)
        r.camera=Camera(center:V(4,-3.65,2),yaw:0,pitch:0.01,radius:14.8);r.showWater=true
        try movie(r,"rain",660){i in
            if i%330==0 {w=World();w.reservoir=Reservoir(soil:i==0 ? 0:3.95,slow:0)}
            w.rain=i%330<225
            w.tick+=1
            if w.tick%10==0 {w.reservoir.step(w.rain ? 0.29:0)}
            return w
        }
        return true
    }
    if mode=="biomes" {
        var w=World()
        try movie(r,"biomes",480){i in
            let j=i%240
            if j==0 {
                let north=i>=240
                let region=Region.japan(north)
                w=World(setting:Setting(coastline:true,latitude:region.lat,climate:region.climate,terrain:north ? 2:1))
                r.region(region,81)
            }
            if j<120 {r.camera=Camera(center:V(-8,1.73,31),yaw:3.14,pitch:0.3,radius:5)}
            else {r.camera=Camera(center:V(5.38+Float(j-120)*0.028,0.87,1.7),yaw:3.14,pitch:0.37,radius:1.47)}
            if i%3==0 {w.step()}
            return w
        }
        return true
    }
    if mode=="family" {
        var w=World(), hunt:World?,birth:World?,baby:Critter?
        for seed:UInt64 in 1...45 {
            w=World(seed:seed,setting:Setting(volcano:true))
            var ring=[World]()
            for _ in 0..<10400 {
                ring.append(w)
                if ring.count>32 { ring.removeFirst() }
                w.step()
                if w.hour<6.15 || w.hour>17.25 {continue}
                if birth==nil,let a=w.ecology.animals.first(where:{$0.species == .hare && $0.mother>0 && w.tick-$0.born<1250 && $0.p.y<34.2}) {
                    birth=w;baby=a
                }
                if hunt==nil && w.ecology.killTick==w.tick && (w.ecology.lastKill?.y ?? 0)>30 && (w.ecology.lastKill?.y ?? 0)<34.5 {
                    hunt=ring[0]
                }
                if birth != nil && hunt != nil {break}
            }
            if birth != nil && hunt != nil {break}
        }
        guard let birth,let hunt,let baby else {print("no sample",birth?.tick ?? -1,hunt?.tick ?? -1);return true}
        var future=hunt
        for _ in 0..<32 {future.step()}
        let victim=Study.value(future.ecology.lastKill,"no completed hunt")
        print("birth",birth.tick,baby.p,baby.id,baby.mother,"hunt",hunt.tick,victim)
        w=birth
        var previous=w
        try movie(r,"family",420){i in
            if i==210 {w=hunt}
            if i%3==0 {previous=w;w.step()}
            r.fraction=Float(i%3)/3
            let view=w.interpolated(from:previous,r.fraction)
            let young=view.ecology.animals.first{$0.id==baby.id}?.p ?? baby.p
            let o=i<210 ? young:victim
            r.camera=Camera(center:pos(o)+up*0.21,yaw:0.08,pitch:0.69,radius:i<210 ? 2.17:3.16)
            return view
        }
        return true
    }
    return false
}

func sparrowStudy(_ r:Renderer) throws {
    let region=Region.japan(false)
    let setting=Setting(coastline:true,latitude:region.lat,climate:region.climate,terrain:1)
    let make={Archive(seed:81,setting:setting,region:region)}
    var a=make()
    r.region(region,81)
    print("initial ID",FieldBird.observed(a.world)?.id ?? -1)
    var samples="tick,id,x,y,z,terrain,pace,goal,state,open\n"
    for _ in 0...1800 {
        let w=a.world
        for b in w.ecology.animals where b.species == .sparrow {
            let p=FieldBird.sparrowCenter(w,b,w.seconds,b.size(w.wildTime))
            samples+="\(w.tick),\(b.id),\(p.x),\(p.y),\(p.z),\(pos(b.p).y),\(b.pace),\(distance(b.goal,b.p)),\(b.state),\(Walkway.clear(b.p))\n"
        }
        a.forward()
    }
    try samples.write(toFile:"sample.csv",atomically:true,encoding:.utf8)
    // Force a full reconstruction, not a jump to the latest checkpoint.
    a.snapshots=[]
    let latest=try JSONEncoder().encode(a)
    let decoded=try JSONDecoder().decode(Archive.self,from:latest)
    let enc=JSONEncoder()
    enc.outputFormatting = .sortedKeys
    let same=try enc.encode(a.world)==enc.encode(decoded.past(a.world.tick).world)
    print("playback",same)
    Study.require(same)
    // Same individual, same initial village, both parts at normal speed.
    a=make()
    let id=36
    var prev=a.world
    try movie(r,"takeoff",540){ i in
        if i%3==0 {prev=a.world;a.forward()}
        r.fraction=Float(i%3)/3
        let w=a.world.interpolated(from:prev,r.fraction)
        let bird=w.ecology.animals.first{$0.id==id}
        r.camera=Watch.view(w,w.seconds+(r.fraction-1)*0.1,4,bird,after:r.camera,elapsed:1.0/30)
        return w
    }
    while a.world.tick<1030 { a.forward() }
    let slots = Watch.slots(a.world)
    print("slots at sunset",slots)
    Study.require(slots.contains(4))
    try movie(r,"dusk",660){ i in
        if i%3==0 {prev=a.world;a.forward()}
        r.fraction=Float(i%3)/3
        let w=a.world.interpolated(from:prev,r.fraction)
        let bird=w.ecology.animals.first{$0.id==id}
        r.camera=Watch.view(w,w.seconds+(r.fraction-1)*0.1,4,bird,after:i==0 ? nil : r.camera,elapsed:1.0/30)
        if i%78==0,let b=bird {print("roost",i,b.p,b.perch ?? -1,b.flight?.height ?? -1,Watch.slots(w))}
        return w
    }
    let w=a.world
    for b in w.ecology.animals where b.perch != nil && b.flight?.spread == 0 {
        r.camera=Watch.view(w,w.seconds,4,b)
        try capture(r,w,"rest-\(b.id).png",960,540)
    }
}
