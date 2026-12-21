import MetalKit

// Echo representative uniforms through the actual shared Metal declaration.
// A reordered Swift tuple could otherwise light the wrong house while every
// mesh and the saved list of lamps still pass their numerical checks.
private func checkRoomFields(_ r:Renderer)throws {
    let url=Study.value(satoyamaBundle.url(forResource:"Scene",withExtension:"msl",subdirectory:"Assets"))
    let source=try String(contentsOf:url,encoding:.utf8)
    let stop=Study.value(source.range(of:"};",range:Study.value(source.range(of:"struct U {")).upperBound..<source.endIndex))
    let shader=String(source[..<stop.upperBound])+"""

    kernel void roomFields(constant U &u [[buffer(0)]], device float4 *out [[buffer(1)]]) {
        out[0]=u.wAux;out[1]=u.room[0];out[2]=u.room[8];
        out[3]=u.sectionOrigin;out[4]=u.sectionWall;out[5]=u.sectionLamp;
        out[6]=u.sectionFinish;out[7]=u.sectionCase;
        out[8]=u.sectionBed[0];out[9]=u.sectionBed[11];out[10]=u.survey;out[11]=u.rail;
    }
    """
    let lib=try r.device.makeLibrary(source:shader,options:nil)
    let p=try r.device.makeComputePipelineState(function:Study.value(lib.makeFunction(name:"roomFields")))
    let slots=[
        MemoryLayout<Uniforms>.offset(of:\.wAux),
        MemoryLayout<Uniforms>.offset(of:\.room),
        MemoryLayout<Uniforms>.offset(of:\.room).map{$0+8*16},
        MemoryLayout<Uniforms>.offset(of:\.sectionOrigin),
        MemoryLayout<Uniforms>.offset(of:\.sectionWall),
        MemoryLayout<Uniforms>.offset(of:\.sectionLamp),
        MemoryLayout<Uniforms>.offset(of:\.sectionFinish),
        MemoryLayout<Uniforms>.offset(of:\.sectionCase),
        MemoryLayout<Uniforms>.offset(of:\.sectionBed),
        MemoryLayout<Uniforms>.offset(of:\.sectionBed).map{$0+11*16},
        MemoryLayout<Uniforms>.offset(of:\.survey),
        MemoryLayout<Uniforms>.offset(of:\.rail)
    ]
    let length=MemoryLayout<Uniforms>.stride
    let buffer=Study.value(r.device.makeBuffer(length:length,options:.storageModeShared))
    let values=buffer.contents().bindMemory(to:Float.self,capacity:length/4)
    for k in 0..<(length/4) {values[k]=Float(k+1)}
    let result=Study.value(r.device.makeBuffer(length:slots.count*16,options:.storageModeShared))
    let cmd=Study.value(r.queue.makeCommandBuffer())
    let e=Study.value(cmd.makeComputeCommandEncoder())
    e.setComputePipelineState(p)
    e.setBuffer(buffer,offset:0,index:0);e.setBuffer(result,offset:0,index:1)
    let one=MTLSize(width:1,height:1,depth:1)
    e.dispatchThreadgroups(one,threadsPerThreadgroup:one)
    e.endEncoding();cmd.commit();cmd.waitUntilCompleted()
    Study.require(cmd.status == .completed)
    let actual=result.contents().bindMemory(to:Float.self,capacity:slots.count*4)
    for (k,offset) in slots.enumerated() {
        let base=Study.value(offset)/4
        for j in 0...3 {Study.require(values[base+j]==actual[k*4+j],"room field \(k) component \(j)")}
    }
    print("ROOM_UNIFORMS_OK",slots.count,length)
}

// The same copy of a natural world is used for both sides of the cut.
// Deliberate changes of style, lighting and camera never go into a save.
func roomStudy(_ r:Renderer)throws {
    try checkRoomFields(r)
    let args=CommandLine.arguments
    if args.contains("--survey") {roomCensus(args.contains("--many"));return}
    let out=args.firstIndex(of:"--out").flatMap{args.dropFirst($0+1).first}.map{URL(fileURLWithPath:$0)}
    if let out {try FileManager.default.createDirectory(at:out,withIntermediateDirectories:true)}
    let bay=Region.japan(true)
    var setting=Setting()
    setting.coastline=true;setting.terrain=2;setting.latitude=bay.lat;setting.climate=bay.climate
    setting.altitude=Float(bay.heights.reduce(0){$0+max($1,0)})/Float(bay.heights.count)
    var live=Archive.natural(seed:81,setting:setting,region:bay,
            at:Date(timeIntervalSince1970:1_797_224_400),zone:TimeZone(secondsFromGMT:32400)!)
    live.setInterval(Season.pulse)
    for _ in 0..<2841 {live.forward()}
    if let region=live.region {r.region(region,live.origin)}
    let camera=r.camera,old=r.fraction
    defer {r.camera=camera;r.fraction=old;r.visiting=nil;r.studySunHour=nil}
    let lot=7
    let sample=live
    let night=live.world
    let home=Study.value(HouseLayout(night,lot))
    print("house",night.day,night.hour,lot,home.guests.count,"present")
    Study.require(!home.guests.isEmpty)
    let small=args.contains("--small")
    if args.contains("--timing") {try benchmarkRooms(r,night,lot,small);return}
    if args.contains("--climb"),let out {try roomArrival(r,out,small,stairs:true);return}
    let aspect:Float=16/9
    func still(_ w:World,_ name:String,_ floor:Int=0,_ custom:Camera?=nil,_ outside:Bool=false)throws {
        let place=HouseVisit(lot:lot,floor:floor)
        let plan=Study.value(RoomPlan(w,place))
        let shell=plan.shell
        r.camera=custom ?? shell.view(aspect:aspect)
        r.visiting=outside ? nil:place
        r.fraction=1
        let cut=RoomCut(plan,r.camera.eye)
        print(name,"size",shell.width,shell.depth,"mats",plan.mats.count,"others",plan.overflow.count,"wall",cut.walls)
        guard let out else {return}
        try capture(r,w,out.appendingPathComponent(name+".png").path,small ? 1536:3840,small ? 864:2160)
    }
    let liveShell=Study.value(RoomShell(night,HouseVisit(lot:lot,floor:0)))
    var outside=liveShell.view(aspect:aspect,angle:0.02,tilt:0.43)
    outside.radius=13.2;outside.center=liveShell.center+up*1.96
    try still(night,"01-entrance",0,outside,true)
    try still(night,"02-house")
    let person=Camera(center:liveShell.map(V(0,0.58,-0.87)),yaw:liveShell.angle+0.069,pitch:0.508,radius:2.14)
    try still(night,"03-near",0,person)
    if args.contains("--single") {return}

    live.advanceCalendar(11*Season.hour)
    let daylight=live.world
    print("daytime",daylight.day,daylight.hour,lot)
    try still(daylight,"04-day")
    try still(daylight,"05-window",0,Camera(center:liveShell.map(V(-0.24,0.96,-0.69)),yaw:liveShell.angle+0.82,pitch:0.29,radius:2.31))
    if args.contains("--stairs-only") {verifyStairs(daylight);return}
    for (j,style) in [HomeStyle.thatch,.tile,.modern,.twoStorey,.tile,.tile].enumerated() {
        var source=daylight
        source.lots[lot].renewal=nil
        source.lots[lot].use=j==4 ? .flat:j==5 ? .tower:.home
        source.lots[lot].homeStyle=j<4 ? style:nil
        let h=Study.value(HouseLayout(source,lot))
        r.studySunHour=j==1 ? 16.35:9.16
        try still(source,"style-\(j)-ground")
        if h.levels>1 {try still(source,"style-\(j)-upper",min(h.levels-1,2))}
        r.studySunHour=nil
    }
    verifyStairs(daylight)
    try roomControls(r,sample,lot,out,small)
    if args.contains("--capture"),let out {try roomArrival(r,out,small)}
    print("ROOM_STUDY_OK")
}

private func roomControls(_ r:Renderer,_ a:Archive,_ lot:Int,_ out:URL?,_ small:Bool)throws {
    let g=Study.observationGame(r,a)
    let encoder=JSONEncoder()
    encoder.outputFormatting = [.sortedKeys]
    let before=try encoder.encode(g.archive)
    let picture=try encoder.encode(Scenery(g.world,g.archive.region))
    let outside=r.camera.viewpointPose
    g.inspectedLot=lot
    Study.press(g,"e")
    Study.require(g.excursion?.home?.lot==lot && !g.canRegisterViewpoint)
    try Study.frame(g)
    let first=Study.value(g.lastView)
    Study.require(first.viewpointPose != outside && r.visiting==nil && r.camera.viewpointPose==outside)
    // Click the sleeping occupant in the actual game projection. Verify
    // that N resolves an identity, not the first resident or a bed index.
    let place=Study.value(g.excursion?.home)
    let plan=Study.value(RoomPlan(g.world,place))
    let roster=g.world.people.compactMap{$0.species==0 ? $0.identity:nil}
    var clicked=Set<Int>()
    for mat in plan.mats {
        let p=g.world.people[mat.index]
        guard p.species==0,let id=p.identity,p.passage?.inside==true else {continue}
        let pose=RoomActivity(plan,g.world,mat,1)
        let lay=(pose?.resting ?? 0)>0.5
        let bed=plan.shell.map(mat.point)
        let pivot=pose?.arriving==true ? pose?.position ?? bed:bed
        let head=pivot+up*(lay ? 0.28:0.73)-(lay ? dir(plan.shell.angle+mat.yaw)*0.42:V.zero)
        let clip=r.matrix*F(head,1)
        guard clip.w>0,max(abs(clip.x),abs(clip.y))<clip.w else {continue}
        let pt=NSPoint(x:g.bounds.midX*CGFloat(1+clip.x/clip.w),y:g.bounds.midY*CGFloat(1+clip.y/clip.w))
        let mouse=Study.value(NSEvent.mouseEvent(with:.leftMouseUp,location:g.convert(pt,to:nil),
            modifierFlags:[],timestamp:1,windowNumber:0,context:nil,eventNumber:1,clickCount:1,pressure:1))
        g.mouseUp(with:mouse)
        Study.require(g.excursion?.visibleResident(g.world)==id,"picked the wrong resident")
        let picked=Study.value(g.excursion)
        Study.press(g,"n")
        try Study.frame(g)
        Study.require(g.showLife && g.lifePanel.visibleID==id && g.excursion?.home==place &&
                      g.excursion?.lens.viewpointPose==picked.lens.viewpointPose && !g.canRegisterViewpoint)
        var absent=g.world
        absent.people[mat.index].passage=nil
        Study.require(picked.visibleResident(absent)==nil,"a vacant bed kept its previous identity")
        g.back()
        Study.require(!g.showLife && g.excursion?.visibleResident(g.world)==id)
        g.enterRoom(lot,level:place.floor)
        try Study.frame(g)
        Study.require(g.excursion?.roomPerson==nil)
        clicked.insert(id)
    }
    print("ROOM_LIFE",place,"n",clicked.count,"notFirst",clicked.subtracting(roster.prefix(1)).count)
    Study.require(!clicked.subtracting(roster.prefix(1)).isEmpty)
    g.zoomGarden(0.74);g.panCamera(dx:14,dy:1);g.moveExcursion(yaw:0.34,pitch:0.13)
    try Study.frame(g,576,1024)
    Study.require(g.lastView?.viewpointPose != first.viewpointPose && r.camera.viewpointPose==outside)
    Study.press(g,"\t",code:48);Study.press(g,"\t",shift:true,code:48)
    Study.require(g.excursion?.home?.lot==lot)
    Study.press(g,"",code:53)
    Study.require(g.excursion==nil && r.visiting==nil && r.camera.viewpointPose==outside)
    let after=try encoder.encode(g.archive)
    let republished=try encoder.encode(Scenery(g.world,g.archive.region))
    Study.require(before==after && picture==republished)
    let shared=Study.value(Scenery(g.world,g.archive.region).scene())
    Study.require(shared.people.count==g.world.people.filter{$0.passage?.inside != true}.count)

    var taller=a
    taller.world.lots[lot].use = .flat;taller.world.lots[lot].homeStyle=nil
    g.install(taller);g.enterRoom(lot,level:0)
    let levels=Study.value(HouseLayout(g.world,lot)).levels
    for n in 1...levels {
        Study.press(g,"e",shift:true)
        Study.require(g.excursion?.home?.floor==n%levels)
        try Study.frame(g)
    }
    g.archive.world.lots[lot].damage=1
    try Study.frame(g)
    Study.require(g.excursion==nil && r.visiting==nil)
    g.install(a);g.enterRoom(lot)
    g.command(1)
    Study.require(g.excursion==nil && g.tool==1)
    g.command(0);g.enterRoom(lot)
    g.install(taller)
    Study.require(g.excursion==nil)
    g.install(a)
    g.replay=g.archive.past(a.world.tick)
    g.enterRoom(lot);Study.require(g.excursion?.home?.lot==lot)
    try Study.frame(g)
    g.command(344);Study.require(g.excursion==nil && g.replay != nil)
    let unedited=try encoder.encode(g.archive)
    Study.require(unedited==before)
    print("ROOM_CONTROLS_OK",levels,"floors, live and replay unchanged")
}

// Use a natural approach recorded on the same main simulation. Continue at
// 1x after the jamb, long enough to see the walk inward and the first rest.
private func roomArrival(_ r:Renderer,_ out:URL,_ small:Bool,stairs:Bool=false)throws {
    let bay=Region.japan(false)
    var s=Setting()
    s.coastline=true;s.terrain=1;s.latitude=bay.lat;s.climate=bay.climate
    s.altitude=Float(bay.heights.reduce(0){$0+max($1,0)})/Float(bay.heights.count)
    var village=Archive.natural(seed:81,setting:s,region:bay,
            at:Date(timeIntervalSince1970:1_797_224_400),zone:TimeZone(secondsFromGMT:32400)!)
    village.advanceCalendar((stairs ? 180:48)*Season.day)
    var start:Archive?,who=0,site=0,crossed=0
    search:for _ in 0..<(80*(stairs ? 430:90)) {
        village.advanceCalendar(Season.pulse)
        let w=village.world
        guard w.hour>=18,w.hour<24,!w.rain,!w.activeHazard else {continue}
        for p in w.people where p.intent=="帰宅" && p.crossing==nil && p.detour==nil {
            guard let m=w.resident(p),w.builtDoor(m.home),m.age(w.familyTime)>=18,
                  distance(p.p,w.nightDestination(m,m.home))<3.8 else {continue}
            if stairs && (w.lots[m.home].use != .home || w.visibleHomeStyle(at:m.home) != .twoStorey) {continue}
            var probe=village
            for step in 1...(60+Doorway.frames) {
                probe.forward()
                guard let a=probe.world.people.first(where:{$0.identity==m.id}) else {break}
                if let t=a.passage,t.inside {
                    start=village;who=m.id;site=t.lot;crossed=step
                    break search
                }
            }
        }
    }
    let g=Study.observationGame(r,Study.value(start,"no resident returned home"))
    let person=Study.value(g.world.people.firstIndex{$0.identity==who})
    if stairs {
        print("STAIR_GUEST",who,site,g.world.day,g.world.hour,crossed)
        fflush(stdout)
        var test=g.archive,observed=0,alreadyHome=0
        for i in 0...360 {
            let w=test.world
            let layout=Study.value(HouseLayout(w,site))
            var travelers=[Float]()
            for j in layout.guests where layout.floor(for:j)==1 {
                let p=w.people[j]
                let age=RoomActivity.time(p,w,1)
                if i==0 && age>=900 {alreadyHome+=1}
                if age<RoomActivity.corridorTime(1) {travelers.append(age)}
            }
            for age in travelers {
                observed+=1
                Study.require(travelers.filter{abs($0-age)<3}.count==1,"concurrent stair traffic")
            }
            test.forward()
        }
        Study.require(observed>=60 && alreadyHome>0)
        print("STAIR_TRANSFER_OK",observed,"moving samples,",alreadyHome,"settled on fast calendar")
        if CommandLine.arguments.contains("--seek") {return}
    }
    g.follow=person;g.frozen=false
    let place=HouseVisit(lot:site,floor:Study.value(HouseLayout(g.world,site)).bestFloor(g.world,for:person))
    let door=HouseVisit(lot:site,floor:0)
    let shell=Study.value(RoomShell(g.world,door))
    if stairs {Study.require(place.floor==1 && shell.stairs)}
    r.camera=Camera(center:shell.map(V(shell.gate,0.83,shell.depth)),yaw:shell.angle+0.24,pitch:0.29,radius:4.82)
    let cutFrame=max(6,crossed*3-6)
    let frames=crossed*3+(stairs ? 516:450)
    var seen=0
    let path=out.appendingPathComponent(stairs ? "stairs.mp4":"return.mp4")
    try watchMovie(g,to:path,width:small ? 1600:3840,height:small ? 900:2160,frames:frames) { i in
        if i==cutFrame {
            g.inspectedLot=site
            Study.press(g,"e")
            Study.require(g.excursion?.home==place)
            if stairs {
                Study.press(g,"e",shift:true)
                Study.require(g.excursion?.home==door)
                g.excursion?.lens=Camera(center:shell.map(V(0.66*shell.hand,1.26,0)),
                    yaw:shell.angle+shell.hand*0.996,pitch:0.347,radius:5.62)
            }
        }
        if stairs && i==crossed*3+150 {
            Study.press(g,"e",shift:true)
            Study.require(g.excursion?.home==place)
        }
        g.advance(1/30)
        if i%4==0 {g.refresh()}
        let f=Float(g.carry)
        let w=g.world.interpolated(from:g.previous,f)
        if i>cutFrame,let plan=RoomPlan(w,place),let mat=plan.mats.first(where:{$0.index==person}),
           let state=RoomActivity(plan,w,mat,f) {
            seen+=1
            if i%30==0 {print("arrival",i,state.position,state.settled,state.resting);fflush(stdout)}
        }
        return (w,f)
    }
    Study.require(seen>250 && g.excursion?.home==place && g.world.people[person].passage?.inside==true)
    print("ROOM_ARRIVAL_OK",who,site,crossed,frames,seen)
}

// Run against occupied dwellings in the live simulation. Count every resident
// and companion only once even in a multi-storey home. Entry routes through
// shared space do not allocate a second sleeping place.
func roomCensus(_ many:Bool) {
    var occupied=0,guests=0,missing=0,stair=0,gate=0,duplicates=0,total=0
    var fails=Set<String>()
    var examples=[String:Int]()
    let seeds:[UInt64]=many ? [81,13,37,2,44,67,89,127]:[81]
    for north in [false,true] {
        for seed in seeds {
            var a=civicVillage(north,seed)
            a.setInterval(Season.pulse)
            for day in 1...(many ? 750:380) {
                for h in 0..<80 {
                    a.forward()
                    guard h==40 || h==0 || h==27 else {continue}
                    let w=a.world
                    for j in w.lots.indices where w.builtDoor(j) {
                        total+=1
                        let wanted=w.people.indices.filter {w.people[$0].passage?.lot==j && w.people[$0].passage?.inside==true}
                        if wanted.isEmpty {continue}
                        let home=Study.value(HouseLayout(w,j))
                        occupied+=1;guests+=wanted.count
                        let use=w.lots[j].use
                        let form=use == .home ? String(describing:w.visibleHomeStyle(at:j)):String(describing:use)
                        var beds=Set<Int>()
                        if form=="twoStorey" && wanted.count>=7 && fails.insert("crowded").inserted {
                            let residents=wanted.filter{w.people[$0].species==0}.count
                            let downstairs=wanted.filter{home.floor(for:$0)==0}.count
                            print("STAIR_FAMILY",north,seed,day,w.tick,j,"people",residents,
                                  "pets",wanted.count-residents,"down",downstairs,"up",wanted.count-downstairs)
                        }
                        for level in Set(wanted.compactMap{home.floor(for:$0)}).sorted() {
                            let plan=Study.value(RoomPlan(w,HouseVisit(lot:j,floor:level)))
                            let s=plan.shell
                            Study.require(!s.lobby)
                            if s.stairs {Study.require(!RoomCut(plan,s.center).pantry)}
                            for (k,mat) in plan.mats.enumerated() {
                                let p=P(mat.point.x,mat.point.z)
                                let h=mat.half
                                Study.require(abs(p.x)+h.x<s.width && abs(p.y)+h.y<s.depth)
                                if plan.computer?.overlaps(mat)==true {Study.fail("desk over bedding")}
                                for next in plan.mats.dropFirst(k+1) {
                                    let spacing=abs(p-P(next.point.x,next.point.z))-h-next.half
                                    Study.require(max(spacing.x,spacing.y)>0.014)
                                }
                                if !wanted.contains(mat.index) {continue}
                                if !beds.insert(mat.index).inserted {duplicates+=1}
                                if s.stairs && !HouseStair(s).clear(mat.point,mat.size) {stair+=1}
                                if mat.covers(P(plan.entry.x,plan.entry.z),pad:0.196) {
                                    gate+=1
                                    examples[form,default:0]+=1
                                    if fails.insert("gate-"+form).inserted {print("entry",form,north,seed,day,w.tick,j,level,p,h,plan.entry)}
                                }
                            }
                        }
                        let absent=Set(wanted).subtracting(beds)
                        if !absent.isEmpty {
                            missing+=absent.count
                            if fails.insert("miss-"+form).inserted {print("overflow",form,north,seed,day,w.tick,j,wanted,
                          absent.sorted(),wanted.map{(w.people[$0].species,home.floor(for:$0) ?? -1)})}
                        }
                    }
                }
            }
            print("survey",north,seed,total,occupied,guests,"missing",missing,"stairs",stair,"entry",gate,"duplicate",duplicates)
            fflush(stdout)
        }
    }
    print("occupied",occupied,"visits",guests,"missing",missing,"duplicates",duplicates,"stairs",stair,"doors",gate,examples)
    Study.require(guests>0 && duplicates==0 && stair==0 && missing==0 && gate==0,"lost, overlapping or obstructed beds")
}

// Ray-test the actual housing mesh through the upper opening as well as
// from the exposed lower room. A misplaced slab cannot pass this check
// simply by agreeing with a separate floor-plan approximation.
private func verifyStairs(_ world:World) {
    var sample=world,signs=Set<Int>(),hits=0
    var error:Float=0
    for j in world.lots.indices where world.builtDoor(j) {
        sample.lots[j].renewal=nil
        sample.lots[j].use = .home;sample.lots[j].homeStyle = .twoStorey
        let ground=Study.value(RoomPlan(sample,HouseVisit(lot:j,floor:0)))
        let lower=ground.shell
        if !signs.insert(Int(lower.hand)).inserted {continue}
        let upper=Study.value(RoomPlan(sample,HouseVisit(lot:j,floor:1)))
        let a=HouseStair(lower),b=HouseStair(upper.shell)
        let top=lower.map(a.top)
        Study.require(distance(top,upper.shell.map(upper.entry))<0.00001 && distance(lower.entry,a.entry)<0.00001)
        for plan in [ground,upper] {
            let shell=plan.shell
            let mesh=Mesh(instanced:true)
            let cut=RoomCut(plan,shell.view(aspect:1.78).eye)
            Joinery(m:mesh,cut:cut).shell(sample)
            let points=mesh.v.map{lower.local($0.p.xyz)}
            func hit(_ p:V)->Float {
                let q=P(p.x,p.z)
                var high:Float = -100
                for k in stride(from:0,to:mesh.i.count,by:3) {
                    let va=points[Int(mesh.i[k])],vb=points[Int(mesh.i[k+1])],vc=points[Int(mesh.i[k+2])]
                    let A=P(va.x,va.z),B=P(vb.x,vb.z),C=P(vc.x,vc.z)
                    let v=B-A,w=C-A,d=q-A
                    let det=v.x*w.y-w.x*v.y
                    if abs(det)<0.0000001 {continue}
                    let s=(d.x*w.y-w.x*d.y)/det,t=(v.x*d.y-d.x*v.y)/det
                    if s>=0 && t>=0 && s+t<=1 {
                        let y=va.y+(vb.y-va.y)*s+(vc.y-va.y)*t
                        if y>p.y+0.01 {print("STAIR_HIT",j,p,y,mesh.v[Int(mesh.i[k])].n.w,va,vb,vc)}
                        high=max(high,y)
                    }
                }
                return high
            }
            for k in 1...HouseStair.steps {
                for shift:Float in [-0.193,0.017,0.222] {
                    let o=a.edge(k)+east*shift-south*0.079
                    if k==HouseStair.steps && !shell.upper {continue}
                    let d=abs(hit(o)-o.y)
                    Study.require(d<0.001,"tread \(k), floor \(shell.visit.floor), \(d) m")
                    error=max(error,d)
                    hits+=1
                }
            }
        }
        for leaving in [false,true] {
            var prior=lower.entry
            for step in 0...1420 {
                let t=Float(step)/200
                let gait=a.motion(t,leaving:leaving)
                let under=b.motion(t,leaving:leaving)
                let gap=distance(lower.map(gait.center),upper.shell.map(under.center))
                Study.require(gap<0.00001 && distance(prior,gait.center)<0.02)
                error=max(error,gap)
                for sole in [gait.feet.left,gait.feet.right] {
                    let z=gait.center.z+(leaving ? sole.x:-sole.x)
                    let y=sole.y+gait.center.y
                    let extent:Float=leaving ? 0.066:0.175
                    for k in 1...HouseStair.steps {
                        let edge=a.edge(k)
                        if z-extent<=edge.z+HouseStair.nosing {
                            Study.require(y>=edge.y-0.001,"step \(k) \(t) \(y) \(z)")
                        }
                    }
                }
                prior=gait.center
            }
            Study.require(distance(prior,a.top)<0.00001)
        }
        if signs.count==2 {break}
    }
    Study.require(!signs.isEmpty && hits==75*signs.count)
    print("HOUSE_STAIR_OK",signs.sorted(),hits,"rays, max gap mm",error*1000)
}

// A/B/B/A the same village clock and lens. Compare complete 8-bit output,
// including sun shadows, glasses, dynamic characters and camera exposure.
private func benchmarkRooms(_ r:Renderer,_ w:World,_ lot:Int,_ small:Bool)throws {
    let width=small ? 1920:3840,height=width*9/16
    let d=MTLTextureDescriptor.texture2DDescriptor(pixelFormat:.bgra8Unorm,width:width,height:height,mipmapped:false)
    d.storageMode = .shared;d.usage=[.shaderRead,.renderTarget]
    let frame=Study.value(r.device.makeTexture(descriptor:d))
    var arch=civicVillage(false)
    arch.advanceCalendar(365*Season.day+147)
    let previous=r.showLandscape
    r.showLandscape=true
    defer {r.showLandscape=previous;r.directJoinery=true;r.visiting=nil}
    let place=HouseVisit(lot:lot,floor:0)
    let shell=Study.value(RoomShell(w,place))
    let stages=CommandLine.arguments.contains("--stages")
    let check=CommandLine.arguments.contains("--light-check")
    if stages {r.stageClock=try StageClock(r.device)}
    defer {r.stageClock=nil}
    var worst:Double=0,highest=0
    for name in ["night","day","close","upper","desk"] {
        var village=w
        var view=place
        r.studySunHour=name=="night" ? 2:11.78
        var look=shell.view(aspect:16.0/9.0)
        if name=="close" {
            look=Camera(center:shell.map(V(-0.24,0.96,-0.69)),yaw:shell.angle+0.82,pitch:0.29,radius:2.31)
        }
        if name=="upper" {
            village.lots[lot].use = .home;village.lots[lot].homeStyle = .twoStorey
            village.lots[lot].renewal=nil
            view.floor=1
            look=Study.value(RoomShell(village,view)).view(aspect:16.0/9.0)
        }
        if name=="desk" {
            r.region(arch.region,arch.origin)
            village=arch.world
            let table=Study.value(HomeObservation.tabletop(village,.notebook))
            view=table.place;look=table.lens;r.studySunHour=nil
        }
        r.camera=look;r.visiting=view
        var prior=[UInt8]()
        for direct in (stages ? [true]:check ? [false,true]:[false,true,true,false]) {
            r.directJoinery=direct
            var gpu=[Double](),cpu=[Double]()
            for i in 0..<(check ? 4:14) {
                try autoreleasepool {
                    if i>=3 {r.stageClock?.begin()}
                    let t=CACurrentMediaTime()
                    let cmd=r.draw(village,frame)
                    let submit=1000*(CACurrentMediaTime()-t)
                    cmd.commit()
                    cmd.waitUntilCompleted()
                    if let error=cmd.error {throw error}
                    if i>=3 {
                        try r.stageClock?.finish()
                        gpu.append(1000*(cmd.gpuEndTime-cmd.gpuStartTime))
                        cpu.append(submit)
                    }
                }
            }
            var data=[UInt8](repeating:0,count:width*height*4)
            data.withUnsafeMutableBytes{
                frame.getBytes($0.baseAddress!,bytesPerRow:width*4,from:MTLRegionMake2D(0,0,width,height),mipmapLevel:0)
            }
            var sum=0,peak=0,deltas=0
            if prior.isEmpty {prior=data}
            for i in data.indices {
                let delta=abs(Int(data[i])-Int(prior[i]))
                peak=max(delta,peak)
                if delta>1 {deltas+=1}
                sum+=delta
            }
            let mae=Double(sum)/Double(width*height*3)
            highest=max(highest,peak);worst=max(worst,mae)
            r.stageClock?.report(name)
            print("ROOM_AB",name,width,direct,"cpu",String(format:"%.2f",cpu.sorted()[cpu.count/2]),
                  "gpu",String(format:"%.2f",gpu.sorted()[gpu.count/2]),"max",peak,"over1",deltas,"mae",mae)
            fflush(stdout)
        }
    }
    Study.require(worst<0.0001 && highest<=2,"changed room lighting")
}
