import MetalKit

func shoalStudy(_ r:Renderer)throws {
    let args=CommandLine.arguments
    let out=args.firstIndex(of:"--out").flatMap{args.dropFirst($0+1).first}.map{URL(fileURLWithPath:$0)}
    if let out {try FileManager.default.createDirectory(at:out,withIntermediateDirectories:true)}
    let north=args.contains("--north"),small=args.contains("--small")
    let day=args.firstIndex(of:"--day").flatMap{args.dropFirst($0+1).first}.flatMap{Int($0)} ?? 184
    var a=civicVillage(north)
    a.advanceCalendar(max(0,day-1)*Season.day)
    if args.contains("--audit") {checkShoal(a.world)}
    if args.contains("--sweep") {sweepShoal(north,args.contains("--many"))}
    let g=Study.observationGame(r,a)
    let encoder=JSONEncoder()
    encoder.outputFormatting = .sortedKeys
    let before=try encoder.encode(g.archive),scene=try encoder.encode(Scenery(g.world,a.region))
    let outside=r.camera.viewpointPose
    g.frozen=true
    Study.press(g,"r",shift:true)
    Study.require(g.excursion?.river == .surface)
    let school=ShoalWatch.fish(g.world)
    Study.require(!school.isEmpty)
    print("SHOAL",north,g.world.day,g.world.clockLabel,g.world.rain,school.count)
    func enter(){Study.press(g,"\r",code:36)}
    func tab(_ reverse:Bool=false){Study.press(g,"\t",shift:reverse,code:48)}
    func still(_ name:String)throws {
        try Study.frame(g)
        let lens=Study.value(g.excursion?.shoal)
        let camera=Study.value(g.lastView)
        let a=Study.value(lens.subject(g.world))
        let center=a.focus(g.world.seconds,in:g.world)
        Study.require(distance(center,camera.center)<0.0001)
        Study.require(lens.below ? camera.eye.y < -0.065:camera.eye.y>0.12)
        Study.require(!g.canRegisterViewpoint && g.currentViewpointPose()==nil && r.camera.viewpointPose==outside)
        print("SHOAL_WATCH",name,a.id,a.state,a.p,a.pace,a.validSwimDepth ?? -1,camera.eye)
        if let out {
            let saved=r.camera
            defer {r.camera=saved}
            r.camera=camera
            try capture(r,g.world,out.appendingPathComponent(name+".png").path,small ? 1536:3840,small ? 864:2160)
        }
    }
    enter()
    let first=Study.value(g.excursion?.shoal).id
    for i in 0..<min(4,school.count) {
        let id=Study.value(g.excursion?.shoal).id
        try still("above-\(i)")
        enter()
        Study.require(g.excursion?.shoal?.id==id)
        try still("below-\(i)")
        enter();tab()
    }
    for _ in 0..<min(4,school.count) {tab(true)}
    Study.require(g.excursion?.shoal?.id==first)
    Study.press(g,"r",shift:true)
    Study.require(g.excursion?.shoal==nil && g.excursion?.river == .surface)
    g.back()
    g.replay=g.archive.past(max(0,g.world.tick-2))
    let then=try encoder.encode(g.world)
    Study.press(g,"r",shift:true)
    tab();enter()
    try Study.frame(g)
    Study.require(g.excursion?.river == .underwater && g.excursion?.shoal?.below==true)
    Study.require(g.outingCaption(g.world)?.contains("過去")==true)
    let stayed=try encoder.encode(g.world)
    Study.require(stayed==then)
    // Losing the subject must neither pick an unrelated fish, nor pull
    // an older replay back into the present. No change to the real village.
    g.replay?.world.ecology.animals.removeAll{$0.species == .fish}
    try Study.frame(g)
    Study.require(g.replay != nil && g.excursion?.river == .underwater && g.excursion?.shoal==nil)
    enter()
    Study.require(g.excursion?.shoal==nil)
    g.back()
    g.replay=nil
    g.chooseSpeed(2)
    Study.press(g,"r",shift:true);enter()
    Study.require(g.excursion?.shoal != nil && g.effectiveRate==1)
    g.chooseSpeed(2)
    Study.require(g.excursion==nil && g.effectiveRate>4)
    g.chooseSpeed(0)
    let after=try encoder.encode(g.archive),latest=try encoder.encode(Scenery(g.world,a.region))
    Study.require(g.excursion==nil && before==after && scene==latest && r.camera.viewpointPose==outside)
    if args.contains("--capture"),let out {
        g.frozen=false
        Study.press(g,"r",shift:true)
        enter()
        try watchMovie(g,to:out.appendingPathComponent("shoal.mp4"),
                       width:small ? 1920:3840,height:small ? 1080:2160,frames:600) { i in
            if i==135 || i==310 || i==470 {enter()}
            if i==350 {tab()}
            g.advance(1/30)
            if i%4==0 {g.refresh()}
            Study.require(g.excursion?.shoal != nil)
            return (g.world.interpolated(from:g.previous,Float(g.carry)),Float(g.carry))
        }
        g.back()
    }
    print("SHOAL_OK")
}

private func checkShoal(_ w:World) {
    let fish=ShoalWatch.fish(w)
    let moment=w.wildTime,t=w.seconds
    let chosen=Study.value(ShoalWatch.choose(fish,time:moment))
    let lens=ShoalWatch(chosen,below:false)
    let view=Excursion(destination:.river(.surface),lens:Camera(),shoal:lens)
    var poses=0,unsafe=0,maxTurn:Float=0,minRadius:Float=10
    for side:Float in [-1,1] {
        var a=chosen
        a.p=RiverReach.station(-side*0.8,12,nil)
        for below in [false,true] {
            let eye=ShoalWatch(a,below:below)
            for j in 0...11 {
                for z:Float in [2.30,6,13,16,20,24.22,27.50,28] {
                    var last:V?
                    for n in -36...36 {
                        let x=Float(n)*1.16/36
                        a.p=RiverReach.station(x,z,nil)
                        var v=view
                        if j>0 {
                            v.angle=Float(j%3-1)*2
                            v.magnification=j%2==0 ? 0.54:2.1
                            v.tilt=j>6 ? -0.4:0.55
                        }
                        let c=eye.camera(a,w,1,v)
                        let p=P(c.eye.x,c.eye.z)
                        let axis=normalize(c.eye-c.center)
                        minRadius=min(minRadius,c.radius)
                        if let previous=last {maxTurn=max(maxTurn,acos(min(1,max(-1,dot(axis,previous)))))}
                        last=axis
                        poses+=1
                        let clear=c.radius>0.105 && abs(RiverReach.offset(p))<1.246 && c.eye.y>ground(p)+0.12
                        if !clear || !c.eye.x.isFinite || (below ? c.eye.y > -0.07:c.eye.y<0.12) {unsafe+=1}
                    }
                }
            }
        }
    }
    print("SHOAL_LENS",poses,"unsafe",unsafe,"closest",minRadius,"maxStepDegrees",maxTurn*360/tau)
    Study.require(unsafe==0 && maxTurn<tau/60)
    var batch=w
    var leader=chosen
    leader.p=RiverReach.station(0,20,nil)
    leader.heading=0;leader.pace=0.67;leader.swimDepth=0.044
    var far=leader
    far.swimDepth=0.111
    let near=FishWake(leader,w,t),deep=FishWake(far,w,t)
    Study.require(near.wave.z>deep.wave.z && deep.wave.z>0 && near.wave.z<=0.0046)
    Study.require(abs(near.wave.x+leader.focus(t,in:w).y)<0.00001)
    var drift=leader
    drift.heading=Float.pi
    drift.pace=0.37
    Study.require(FishWake(drift,w,t).wave.z==0)
    var old=leader
    old.swimDepth=nil
    let original=FishWake(old,w,t)
    Study.require(original.wave == .zero && original.pose.w==old.pace)
    batch.ecology.animals=(0..<13).map{j -> Critter in
        var b=leader
        b.id=j;b.p=RiverReach.station(-0.27,16+Float(j)*0.30,nil)
        return b
    }
    leader.id=14
    batch.ecology.animals.append(leader)
    let origin=leader.focus(t,in:w)
    let nearby=FishWake.near(batch,origin,t)
    Study.require(nearby.count==8 && nearby.first?.id==14)
    batch.ecology.animals.reverse()
    let reordered=FishWake.near(batch,origin,t)
    Study.require(nearby.map(\.id)==reordered.map(\.id) && nearby.map(\.wave)==reordered.map(\.wave))
    print("SHOAL_RIPPLE shallowMM",near.wave.z*1000,"deepMM",deep.wave.z*1000,"selected",nearby.map(\.id))
}

// Every fish becomes a possible subject. Measure with the running village,
// including escapes, interrupted holds and actual cohort changes.
private func sweepShoal(_ north:Bool,_ many:Bool) {
    let seeds:[UInt64]=many ? [81,2,13,37,123,246]:[81]
    var tests=0,selected=0,hits=0,close=0,buried=0
    var worst:Float=0,closest:Float=10,largest:Float=0
    for seed in seeds {
        var a=civicVillage(north,seed)
        for day in [30,120,184,290,366] {
            let date=Study.value(a.world.season).elapsed
            a.advanceCalendar((day-1)*Season.day-date)
            let fish=ShoalWatch.fish(a.world)
            let pick=ShoalWatch.choose(fish,time:a.world.wildTime)?.id
            let watchers=Dictionary(uniqueKeysWithValues:fish.map{($0.id,ShoalWatch($0,below:true))})
            var prior=[Int:Camera]()
            for _ in 0..<200 {
                let w=a.world
                let school=ShoalWatch.fish(w)
                for b in school {
                    guard let watch=watchers[b.id] else {continue}
                    let view=Excursion(destination:.river(.surface),lens:Camera(),shoal:watch)
                    let cam=watch.camera(b,w,1,view)
                    let eye=cam.eye
                    let target=normalize(cam.center-eye)
                    tests+=1
                    if let last=prior[b.id] {
                        let diff=acos(max(-1,min(1,dot(normalize(last.center-last.eye),target))))
                        worst=max(worst,diff)
                        largest=max(largest,distance(last.eye,eye))
                    }
                    prior[b.id]=cam
                    if eye.y<ground(P(eye.x,eye.z))+0.12 || abs(eye.x-stream(eye.z))>1.246 {buried+=1}
                    var near:Float=4,blocked=false
                    for c in school where c.id != b.id && distance_squared(c.p,b.p)<0.64 {
                        let o=c.focus(w.seconds,in:w)
                        let scale=c.fishScale(w.wildTime)
                        let forward=dir(c.heading)
                        let offset=eye-o
                        let d=dot(forward,offset)
                        let gap=length(offset-forward*min(0.062*scale,max(-0.065*scale,d)))
                        near=min(near,gap)
                        let along=dot(o-eye,target)
                        if along>0 && along<cam.radius && distance_squared(o,eye+along*target)<0.000256*scale*scale {
                            blocked=true
                        }
                    }
                    if blocked {hits+=1}
                    if near<0.023 {close+=1;if b.id==pick {selected+=1}}
                    closest=min(closest,near)
                }
                a.forward()
            }
        }
    }
    print("SHOAL_SWEEP",north,seeds.count,"views",tests,"bank",buried,"close",close,"selected",selected,"min",closest,"through",hits,"step",largest,"maxTurn",worst*360/tau)
    Study.require(buried==0 && close==0 && tests>200)
}
