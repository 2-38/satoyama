import MetalKit

func carriageStudy(_ r:Renderer)throws {
    let args=CommandLine.arguments
    let out=args.firstIndex(of:"--out").flatMap{args.dropFirst($0+1).first}.map{URL(fileURLWithPath:$0)}
    if let out {try FileManager.default.createDirectory(at:out,withIntermediateDirectories:true)}
    let small=args.contains("--small"),north=args.contains("--north")
    var a=civicVillage(north)
    let night=args.contains("--night")
    let g=Study.observationGame(r,a)
    var clips=[(Archive,Int)]()
    func seek(_ day:Int,_ next:(Railway.Run)->Bool) {
        let later=args.contains("--late")
        let time=night ? 8*36000:(later && day>260 ? (day>305 ? 121800:84000):0)
        let delta=day*Season.day+time-Study.value(a.world.season).elapsed
        if delta>0 {a.advanceCalendar(delta)}
        for _ in 0..<1600 {
            if let service=Railway.run(a.world,1),next(service) {return}
            a.forward()
        }
        Study.fail("no window on day \(day+1)")
    }
    let encoder=JSONEncoder();encoder.outputFormatting = .sortedKeys
    func take(_ key:String)throws {
        let exterior=r.camera
        let w=g.world
        try Study.frame(g,1280,720)
        let lens=Study.value(g.lastView)
        if let out {
            r.camera=lens;r.airborne=true;r.fraction=1
            defer {r.camera=exterior;r.airborne=false}
            try capture(r,w,out.appendingPathComponent(key+".png").path,small ? 1536:3840,small ? 864:2160)
        }
    }
    for day in [258,272,298,302,313] {
        seek(day){t in t.line.closed || t.direction==1 && !t.pass && t.stopped && (8.5...8.8).contains(t.dwell)}
        let frozen=a
        g.install(a);g.frozen=true
        let before=try encoder.encode(g.archive)
        let shared=Scenery(g.world,g.archive.region).encoded()
        let camera=r.camera.viewpointPose
        Study.press(g,"z")
        let panel=g.horizonPanel,doc=Study.value(panel.scroll.documentView)
        Study.require(g.showHorizons)
        Study.value(doc.subviews.compactMap{$0 as? NSButton}.first{$0.tag==day}).performClick(nil)
        Study.require(panel.usage.isHidden == (day==298))
        if day==298 {
            g.showTown(.railway,1)
            Study.press(g,"\r",code:36)
        } else {
            Study.require(!panel.usage.frame.intersects(panel.primary.frame))
            Study.require(!panel.usage.frame.intersects(panel.secondary.frame))
            Study.require(panel.usage.isEnabled && panel.usage.title.contains("列車"))
            panel.usage.performClick(nil)
            Study.require(!g.showHorizons)
        }
        if day==298 {
            Study.require(g.excursion != nil && g.excursion?.trainSeat==nil)
            g.back();continue
        }
        if args.contains("--clearance") {CarriageCheck.audit(g.world)}
        Study.require(g.excursion?.trainSeat?.platform==false)
        try take("\(day)-village")
        Study.press(g,"\t",code:48)
        Study.require(g.excursion?.trainSeat?.platform==true)
        try take("\(day)-platform")
        let prior=Study.value(g.lastView).eye
        Study.require(g.moveExcursion(yaw:0.18,zoom:1.35))
        try take("\(day)-closer")
        Study.require(distance(prior,Study.value(g.lastView).eye)>0.1)
        Study.press(g,"\r",code:36)
        Study.require(g.excursion?.trainSeat==nil && g.excursion?.destination == .town(.railway,1))
        g.back()
        let after=try encoder.encode(g.archive)
        Study.require(g.excursion==nil && before==after && camera==r.camera.viewpointPose)
        Study.require(Scenery(g.world,g.archive.region).encoded()==shared)
        if day != 302 {
            clips.append((frozen,day==313 ? 422:525))
        }
        for direction:Float in [1,-1] {
            seek(day){t in t.direction==direction && !t.pass && abs(t.x+1)<0.62}
            g.install(a);g.frozen=true;g.showTown(.railway)
            Study.press(g,"\r",code:36)
            let suffix=direction==1 ? "east":"west"
            try take("\(day)-\(suffix)")
            Study.press(g,"\t",shift:true,code:48)
            try take("\(day)-\(suffix)-far")
            g.back()
        }
        seek(day){!$0.active}
        g.install(a);g.frozen=true;g.showTown(.railway);g.toggleRailWindow()
        try Study.frame(g)
        let off=Study.value(g.excursion?.trainSeat)
        Study.require(!off.riding(Study.value(Railway.run(g.world,1))))
        for _ in 0..<300 {
            g.archive.forward()
            if off.riding(Study.value(Railway.run(g.world,1))) {break}
        }
        try Study.frame(g)
        Study.require(g.excursion?.trainSeat?.blend==0 && r.outgoing != nil && r.saver == .zero)
        try Study.frame(g)
        Study.require((0.03...0.5).contains(g.excursion?.trainSeat?.blend ?? 0))
        if day==258 {
            for _ in 0..<12 {try Study.frame(g)}
            Study.require(g.excursion?.trainSeat?.blend==1 && r.outgoing==nil)
        } else if day==272 {
            g.crossCarriage()
            Study.require(r.outgoing==nil && g.excursion?.trainSeat?.blend==1)
        }
        g.back()
        Study.require(r.outgoing==nil && !r.captureTransition && r.saver == .zero)
        g.replay=g.archive.past(frozen.world.tick)
        g.showTown(.railway)
        g.toggleRailWindow()
        let j=Study.value(Railway.run(g.world,1))
        Study.require(j.stopped && j.direction==1)
        Study.require(g.excursion?.trainSeat?.riding(j)==true)
        g.back();g.replay=nil
        print("CARRIAGE_OK",day,"reading, crossing, both windows, replay")
    }
    if let out,args.contains("--capture") {
        let duration=clips.reduce(0){$0+$1.1}
        var index=0,start=0
        try watchMovie(g,to:out.appendingPathComponent("window.mp4"),width:small ? 1920:3840,
                       height:small ? 1080:2160,frames:duration) { frame in
            if frame==start+clips[index].1 {
                start=frame;index+=1
            }
            let (snapshot,_)=clips[index]
            if frame==start {
                g.install(snapshot);g.frozen=false;g.chooseSpeed(0);g.until=0
                g.showTown(.railway,0)
                g.toggleRailWindow()
            }
            let local=frame-start
            if local==[80,61,0][index] || local==[255,201,152][index] {g.crossCarriage()}
            g.advance(1/30)
            if frame%3==0 {g.refresh()}
            let f=Float(g.carry)
            return (g.world.interpolated(from:g.previous,f),f)
        }
    }
    print("CARRIAGES_OK",north,night)
}

private struct CarriageCheck {
    // Keep both real sides of the glass; walk the sightline through the
    // actual cabin solids, the traveller mesh and then a single pane.
    let stock,people:Mesh
    let run:Railway.Run
    init(_ train:Railway.Run,_ w:World) {
        stock=Mesh()
        people=Mesh()
        run=train
        stock.railwayStock(train,w)
        people.railwayPassengers(train,w)
    }
    func rays(_ seat:RailWindow)->(Int,Int,Float) {
        let glass=Study.value(stock.gauze)
        let bay=seat.seat(run),through=run.world(bay.glass)
        func near(_ mesh:Mesh,_ pane:Bool=false)->[SightTriangle] {
            var faces=[SightTriangle]()
            let idx=mesh.i,v=mesh.v
            for i in stride(from:0,to:idx.count,by:3) {
                let a=v[Int(idx[i])]
                let mat=Int(a.n.w)
                if pane && mat != 335 {continue}
                let p=a.p.xyz,q=v[Int(idx[i+1])].p.xyz,r=v[Int(idx[i+2])].p.xyz
                let lo=simd_min(p,simd_min(q,r)),hi=simd_max(p,simd_max(q,r))
                if hi.x<through.x-0.75 || lo.x>through.x+0.75 ||
                    hi.y<through.y-0.67 || lo.y>through.y+0.68 ||
                    hi.z<through.z-0.89 || lo.z>through.z+0.89 {continue}
                faces.append(SightTriangle(p:p,d:q-p,e:r-p,district:mat))
            }
            return faces
        }
        let shell=near(stock),occupants=near(people),lights=near(glass,true)
        var count=0,miss=0
        var clearance=Float.infinity
        for zoom:Float in [0.82,1,1.42] {
            for u in -2...2 {
                let pan=Float(u)*0.212
                for v in -2...2 {
                    let tilt=Float(v)*(v>0 ? 0.179:0.149)
                    let c=seat.lens(run,reduced:false,angle:pan,tilt:tilt,zoom:zoom)
                    let eye=c.eye,d=normalize(c.center-c.eye)
                    let hit=d*((through.z-eye.z)/d.z+0.013)
                    let wall=shell.first{$0.cuts(eye,hit)}
                    let person=occupants.first{$0.cuts(eye,hit)}
                    let window=lights.contains{$0.cuts(eye,hit)}
                    if wall != nil || person != nil || !window {
                        if miss<2 {
                            print("PANE_BLOCKED",run.line.kind,run.direction,seat.title,run.x,zoom,u,v,
                                  wall?.district ?? -1,person?.district ?? -1,window)
                        }
                        miss+=1
                    }
                    if u==0 && v==0 {
                        for a in shell+occupants {
                            let p=a.p-eye,b=p+a.d,c=p+a.e
                            let lo=simd_min(p,simd_min(b,c)),hi=simd_max(p,simd_max(b,c))
                            clearance=min(clearance,length(simd_max(.zero,simd_max(lo,-hi))))
                        }
                    }
                    count+=1
                }
            }
        }
        return (count,miss,clearance)
    }

    static func audit(_ w:World) {
        let line=Railway.Line(w.horizons)
        var rays=0,hits=0,clearance=Float.infinity
        var tested=0,waiting=0,nearest=Float.infinity
        for heading:Float in [-1,1] {
            for fast in [false,true] where !fast || line.express {
                let service=Railway.Service(line,heading,fast)
                for i in 0..<Int(service.duration*30) {
                    let t=Float(i)/30
                    let run=Railway.Run(service,t,Double(t))
                    let people=Railway.travellers(run)
                    for opposite in [false,true] {
                        let seat=RailWindow(platform:opposite)
                        let camera=seat.lens(run,reduced:false)
                        if seat.riding(run) {
                            Study.require(abs(camera.eye.x)<Railway.mouth-2.64)
                            let a=seat.seat(run).local
                            let l=run.world(a)
                            Study.require(distance(camera.eye,l)<0.109)
                            for person in people {
                                let q=person.foot-camera.eye
                                if q.y < -2.02 || q.y > -0.84 {continue}
                                nearest=min(nearest,length(P(q.x,q.z)))
                            }
                            tested+=1
                        } else {
                            // Do not expose the tunnel cap, reversed or
                            // inactive actors while waiting for a service.
                            Study.require(camera.eye.y>24)
                            waiting+=1
                        }
                    }
                }
                let times=fast ? [service.running*0.5]:
                    [service.inbound.time+1.8,service.inbound.time+7.4,
                     (heading>0 ? service.running-service.outbound.time*0.54:service.inbound.time*0.54)]
                for t in times {
                    autoreleasepool {
                        let run=Railway.Run(service,t,Double(t))
                        let check=CarriageCheck(run,w)
                        for peer in [false,true] {
                            let seat=RailWindow(platform:peer)
                            Study.require(seat.riding(run))
                            let (n,bad,d)=check.rays(seat)
                            rays+=n;hits+=bad;clearance=min(clearance,d)
                        }
                    }
                }
            }
        }
        print("CARRIAGE_RAYS",line.kind,"recovery",line.recovery,"rays",rays,"hits",hits,
              "eye",clearance,"passenger",nearest,"frames",tested,"outside",waiting)
        Study.require(tested>0 && waiting>0 && rays>=900)
        Study.require(hits==0 && clearance>=0.145 && nearest>0.69,"passenger or fitting crosses the lens")
    }
}
