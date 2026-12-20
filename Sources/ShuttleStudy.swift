import MetalKit

private func auditShuttlePath(_ village:World) {
    let hubs=AirShuttle.hubs,blade=AirShuttle.propRadius
    var clearance=Float.infinity,platform=Float.infinity
    for i in hubs.indices {
        for j in 0..<i {clearance=min(clearance,distance(hubs[i],hubs[j])-2*blade)}
        platform=min(platform,AirShuttle.radius-length(P(hubs[i].x,hubs[i].z))-blade)
    }
    Study.require(clearance>0.14 && platform>0.31)
    let clear=StationPower.incidence(hour:12,daylight:12,rain:false)
    let wet=StationPower.incidence(hour:12,daylight:12,rain:true)
    Study.require(clear>0.95 && wet<clear/3 && wet>0)
    Study.require(StationPower.incidence(hour:23,daylight:15,rain:false)==0)
    print("SHUTTLE_DECK clearance",clearance,"margin",platform,"power",clear,wet)
    for coast in [true,false] {
        let end=coast ? AirShuttle.harbour:AirShuttle.overlook
        var v=AirShuttle(0,coast:coast,night:0)
        var speed:Float=0,angle:Float=0,drone=Float.infinity,plane=Float.infinity
        var low=Float.infinity,edge=Float.infinity,floor=Float.infinity,glass=Float.infinity,hud=Float.infinity
        var probe=village
        probe.setting.coastline=coast
        let start=probe.tick
        for i in 0...8640 {
            let second=Float(i)/60
            let f=AirShuttle(second,coast:coast,night:0)
            Study.require(f.thrust==0 || f.doors==0)
            Study.require(abs(simd_determinant(f.orientation)-1)<0.0001)
            Study.require(abs(dot(f.nose,f.axis))<0.0001 && f.base.y.isFinite && f.velocity.y.isFinite)
            speed=max(speed,f.speed)
            angle=max(angle,distance(v.nose,f.nose))
            Study.require(distance(v.base,f.base)<0.12 && distance(v.axis,f.axis)<0.009)
            if i==0 || i==4320 || i==8640 {
                Study.require(distance(f.base,i==4320 ? end:AirShuttle.station)<0.0001)
                let hovering=i==4320 && !coast
                Study.require(f.doors==(hovering ? 0:1) && f.thrust==(hovering ? 1:0))
            }
            if i>0 && f.thrust==0 && v.thrust==0 {
                Study.require(abs(sin(f.spin-v.spin))<0.003)
            }
            if abs(f.base.z)<29 {
                low=min(low,f.base.y)
            }
            if i%6==0 {
                probe.tick=start+i/6
                let shared=AirShuttle(probe,1)
                let uav=SurveyFlight(probe,1)
                drone=min(drone,distance(uav.position,shared.center))
                let jet=Study.value(Airliners.flight(probe))
                plane=min(plane,distance(jet.center,shared.center))
                let camera=f.camera(1,aspect:16/9)
                let point=simd_transpose(f.orientation)*(camera.eye-f.base)
                Study.require(abs(point.x)<0.01 && point.z > -1.17 && point.z < -0.842 && point.y<1.64)
                for aspect:Float in [16/9,16/10] {
                    let lens=f.camera(1,aspect:aspect)
                    let clip=lens.vp(aspect)*look(lens.eye,lens.center)
                    for side:Float in [-1,1] {
                        let dial=AirShuttle.Dial(f,side)
                        for j in 0..<24 {
                            let angle=tau*Float(j)/24
                            let ray=dial.x*cos(angle)+dial.y*sin(angle)
                            let p=dial.pivot+dial.n*0.012+ray*0.104
                            let rim=clip*F(p,1)
                            edge=min(edge,1-abs(rim.x)/rim.w)
                            floor=min(floor,1-abs(rim.y)/rim.w)
                            hud=min(hud,max(abs(rim.x)/rim.w-0.95/aspect,0.814+rim.y/rim.w))
                            if i==0 {
                                glass=min(glass,f.glassMargin(p),
                                          f.glassMargin(dial.pivot-dial.n*0.026+ray*0.107),
                                          f.glassMargin(dial.foot+ray*0.032))
                            }
                        }
                    }
                }
            }
            v=f
        }
        // Both gauges must clear the curved glass and remain visible over
        // both legs at the standard and 16:10 window proportions.
        Study.require(glass>0.04 && edge>0.025 && floor>0.04 && hud>0.02)
        print("SHUTTLE_DIALS",coast,"case",glass,"edge",edge,"low",floor,"overlays",hud)
        print("SHUTTLE_PATH coast",coast,"max speed",speed,"yaw step",angle,"low",low,"drone",drone,"plane",plane)
        Study.require(speed<7.2 && angle<0.011 && low>36 && drone>3.8 && plane>13)
    }
}

// All village shots, including the accelerated route to the opening day,
// use the ordinary simulation. Optional views advance a copy until the
// indicated time in the vehicle's round trip. Never edit the replay.
func shuttleStudy(_ r:Renderer)throws {
    let args=CommandLine.arguments
    let small=args.contains("--small"),north=args.contains("--north")
    let out=args.firstIndex(of:"--out").flatMap{args.dropFirst($0+1).first}.map{URL(fileURLWithPath:$0)}
    if let out {try FileManager.default.createDirectory(at:out,withIntermediateDirectories:true)}
    let inland=args.contains("--inland")
    var a=inland ? Archive.natural(seed:81,at:Date(timeIntervalSince1970:1_797_224_400),
                              zone:TimeZone(secondsFromGMT:32400)!):civicVillage(north)
    let g=Study.observationGame(r,a)
    let panel=g.horizonPanel
    let encoder=JSONEncoder()
    encoder.outputFormatting = .sortedKeys
    let opcode=TownLens.shuttle.rawValue
    func press(_ era:Horizons.Chapter) {
        if !g.showHorizons {Study.press(g,"z")}
        let doc=Study.value(panel.scroll.documentView)
        Study.value(doc.subviews.compactMap{$0 as? NSButton}.first{$0.tag==era.rawValue}).performClick(nil)
        panel.primary.performClick(nil)
    }
    func photo(_ name:String,_ w:World,_ lens:Camera)throws {
        guard let out else {return}
        let original=r.camera,prior=r.airborne,f=r.fraction
        defer {r.camera=original;r.airborne=prior;r.fraction=f}
        r.camera=lens;r.fraction=1;r.airborne=true
        try capture(r,w,out.appendingPathComponent(name+".png").path,small ? 1536:3840,small ? 864:2160)
    }
    func still(_ name:String)throws {
        let origin=r.camera.viewpointPose
        try Study.frame(g)
        let c=Study.value(g.lastView)
        Study.require(!r.airborne && r.camera.viewpointPose==origin && g.currentViewpointPose()==nil)
        Study.require(g.window==nil && !g.canRegisterViewpoint && c.eye.y.isFinite)
        try photo(name,g.world,c)
    }
    if let i=args.firstIndex(of:"--shuttle-source"),let path=args.dropFirst(i+1).first {
        let prior=try PropertyListDecoder().decode(Archive.self,from:Data(contentsOf:URL(fileURLWithPath:path)))
        Study.require(prior.origin==a.origin && prior.world.setting.terrain==a.world.setting.terrain)
        Study.require(prior.validClock && prior.world.season?.elapsed==1825*Season.day)
        a=prior
    } else {
        for stage:Horizons.Chapter in [.stationPower,.shuttle] {
            let day=stage.rawValue
            a.advanceCalendar(day*Season.day-1-Study.value(a.world.season).elapsed)
            g.install(a);g.until=0
            let prior=Mesh.railwayStaticKey(a.world)
            g.command(opcode)
            Study.require(!g.world.horizons.airShuttle && g.excursion==nil)
            Study.require(!Lookout.stations(g.world).contains(.terminal))
            press(stage)
            Study.require(g.targetEra==stage)
            g.advance(1/30)
            Study.require(g.frozen && g.targetEra==nil && g.world.season?.elapsed==day*Season.day)
            Study.require(g.world.tick==a.world.tick+1 && g.world.horizons.reached(stage))
            Study.require(Mesh.railwayStaticKey(g.world) != prior)
            let picture=Study.value(Scenery(g.world,g.archive.region).scene())
            Study.require(Mesh.railwayStaticKey(g.world)==Mesh.railwayStaticKey(picture))
            print("SHUTTLE_OPENING",day,g.world.tick,g.world.clockLabel,StationPower.sunlight(g.world))
            a=g.archive
            if stage == .stationPower {
                press(stage)
                Study.require(g.excursion?.destination == .town(.railway,4))
                try still("01-station-solar")
                g.back()
            }
        }
        if let out,args.contains("--write-fixture") {
            try PropertyListEncoder().encode(a).write(to:out.appendingPathComponent("shuttle.plist"),options:.atomic)
        }
    }
    auditShuttlePath(a.world)
    if args.contains("--clearance") {Airspace(a.world).check(a.world)}
    func move(_ copy:inout Archive,_ phase:Float) {
        let current=AirShuttle.clock(copy.world,1)
        let gap=(phase-current+144).truncatingRemainder(dividingBy:144)
        for _ in 0..<Int((gap*10).rounded()) {copy.forward()}
        let diff=abs(AirShuttle.clock(copy.world,1)-phase)
        Study.require(min(diff,144-diff)<0.064)
    }
    move(&a,0.9)
    g.install(a);g.frozen=true
    let before=try encoder.encode(g.archive)
    let outside=r.camera.viewpointPose
    let scenery=Scenery(g.world,g.archive.region)
    let encoded=Study.value(scenery.encoded())
    let scene=Study.value(scenery.scene())
    let craft=AirShuttle(g.world,1),remote=AirShuttle(scene,1)
    Study.require(scene.horizons.airShuttle && craft.center==remote.center && craft.doors==remote.doors)
    Study.require(craft.doors==1 && Lookout.stations(g.world).last == .terminal)
    Study.press(g,"z")
    let button=Study.value(panel.routes.first{$0.tag==opcode})
    Study.require(button.isEnabled && panel.bounds.contains(button.frame))
    button.performClick(nil)
    for (j,name) in ["02-boarding","03-windscreen","04-overview"].enumerated() {
        Study.require(g.excursion?.destination == .town(.shuttle,j))
        try still(name)
        let x=Study.value(g.excursion?.lens).eye
        g.moveExcursion(yaw:0.13,pitch:0.07,zoom:1.16)
        if j==1 {Study.require(distance(x,Study.value(g.excursion?.lens).eye)>0.01)}
        Study.press(g,"\t",code:48)
    }
    Study.require(g.excursion?.destination == .town(.shuttle,0))
    g.back()
    Study.require(g.excursion==nil && outside==r.camera.viewpointPose)
    let post=Lookout.stations(g.world).count-1
    g.showTown(.street,post)
    Study.require(g.excursion?.lens.viewpointPose==Lookout.terminal.camera.viewpointPose)
    try still("05-station-camera")
    g.back()
    let after=try encoder.encode(g.archive)
    Study.require(before==after && encoded==Scenery(g.world,g.archive.region).encoded())
    print("SHUTTLE_ACTIONS_OK",g.world.tick,post,"lenses 3, immutability, scene parity")
    if let out,!args.contains("--brief") {
        var sample=a
        for (t,name): (Float,String) in [(10.7,"06-lock"),(20,"07-rise"),(33,"08-village"),(40.1,"09-high"),
                                           (52,"10-bay"),(64,"11-descent"),(73.5,"12-dock"),(110,"13-return")] {
            move(&sample,t)
            let w=sample.world,f=AirShuttle(w,1)
            print("SHUTTLE_FLIGHT",name,w.tick,f.base,f.speed,f.thrust,f.doors,w.clockLabel)
            try photo(name,w,f.camera(0,aspect:16/9))
            if t>=20 {try photo(name+"-seat",w,f.camera(1,aspect:16/9))}
        }
        sample.advanceCalendar(7*Season.hour)
        move(&sample,3.6)
        let last=AirShuttle(sample.world,1)
        Study.require(StationPower.sunlight(sample.world)==0)
        try photo("14-evening",sample.world,last.camera(0,aspect:16/9))
        try photo("15-no-sun",sample.world,StationPower.view)
        try photo("16-station-camera",sample.world,Lookout.terminal.camera)
        if args.contains("--capture") {
            g.install(a);g.frozen=false;g.until=0;g.chooseSpeed(0)
            try watchMovie(g,to:out.appendingPathComponent("shuttle.mp4"),width:small ? 1920:3840,
                           height:small ? 1080:2160,frames:81*30) { i in
                switch i {
                case 0:g.showTown(.street,post)
                case 93,465,1230,1815:g.showTown(.shuttle)
                case 754,1589,2157:g.showTown(.shuttle,1)
                case 353:g.showTown(.street,post)
                case 2327:g.showTown(.shuttle)
                default:break
                }
                g.advance(1/30)
                if i%4==0 {g.refresh()}
                let t=Float(g.carry)
                return (g.world.interpolated(from:g.previous,t),t)
            }
        }
    }
    print("SHUTTLE_OK",north,g.world.tick)
}

// Use the same open segment test inside a carriage and out in the valley.
struct SightTriangle {
    let p,d,e:V
    let district:Int
    func cuts(_ origin:V,_ ray:V)->Bool {
        let h=cross(ray,e),s=dot(d,h)
        if abs(s)<1e-8 {return false}
        let f=1/s,t=origin-p
        let u=dot(t,h)*f
        if u<0 || u>1 {return false}
        let q=cross(t,d),v=f*dot(ray,q)
        if v<0 || v+u>1 {return false}
        let time=f*dot(e,q)
        return time>0.0001 && time<0.9999
    }
}

private struct Airspace {
    private typealias Face=SightTriangle
    private var cells=[Int:[Face]]()
    private static func tile(_ x:Float)->Int {Int(floor(x/4))}
    private static func key(_ x:Int,_ z:Int)->Int {x+z*2048}
    private mutating func keep(_ mesh:Mesh,_ source:Int) {
        let idx=mesh.i,v=mesh.v
        for i in stride(from:0,to:idx.count,by:3) {
            let p=v[Int(idx[i])].p.xyz,q=v[Int(idx[i+1])].p.xyz,r=v[Int(idx[i+2])].p.xyz
            let lo=simd_min(p,simd_min(q,r)),hi=simd_max(p,simd_max(q,r))
            if hi.y<1.32 || lo.x>47 || hi.x < -33 {continue}
            let tri=Face(p:p,d:q-p,e:r-p,district:source)
            for x in Self.tile(lo.x)...Self.tile(hi.x) {
                for z in Self.tile(lo.z)...Self.tile(hi.z) {cells[Self.key(x,z),default:[]].append(tri)}
            }
        }
    }
    init(_ w:World) {
        for j in w.lots.indices where w.lots[j].key != 0 {
            let m=Mesh()
            m.build(j,w)
            keep(m,j)
        }
        let m=Mesh()
        m.railwayStatic(w)
        Lookout.terminal.fixture(m,eye:Lookout.terminal.mount,hasPost:true)
        keep(m,-1)
    }
    private func obstruction(_ p:V,_ q:V)->Int? {
        let lo=simd_min(p,q),hi=simd_max(p,q)
        for x in Self.tile(lo.x)...Self.tile(hi.x) {
            for z in Self.tile(lo.z)...Self.tile(hi.z) {
                if let faces=cells[Self.key(x,z)] {
                    for f in faces where f.cuts(p,q-p) {return f.district}
                }
            }
        }
        return nil
    }
    func check(_ w:World) {
        var views=0,rays=0,blocked=0,airframe=0
        for i in 0...1440 {
            let f=AirShuttle(Float(i)/10,coast:w.setting.coastline,night:0)
            for aspect:Float in [16/9,1,9/16,9/21] {
                let c=f.camera(0,aspect:aspect)
                views+=1
                if let hit=obstruction(c.eye,f.center) {
                    if blocked<2 {print("SHUTTLE_OBSCURED",i,aspect,c.eye,f.center,hit)}
                    blocked+=1
                }
            }
            // Neither the roof nor the pylons may cross a spinning blade.
            if f.base.y<35 {
                for pt in AirShuttle.hubs {
                    let hub=f.world(pt)
                    for j in 0..<12 {
                        let a=Float(j)*Float.pi/12
                        let radius=(f.right*cos(a)-f.nose*sin(a))*AirShuttle.propRadius
                        if let hit=obstruction(hub-radius,hub+radius) {
                            if airframe<2 {print("SHUTTLE_CLIP",i,hub,hit)}
                            airframe+=1
                        }
                        rays+=1
                    }
                }
            }
        }
        print("SHUTTLE_LINES",views,blocked,"rotor",rays,airframe)
        Study.require(airframe==0 && blocked==0)
    }
}
