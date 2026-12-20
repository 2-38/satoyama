import MetalKit

// Compare the base and full landscape at identical model time, weather,
// optics and light. A separate pass probes the four corners of the board.
func landscapeStudy(_ r:Renderer)throws {
    let args=CommandLine.arguments
    let out=args.firstIndex(of:"--out").flatMap{args.dropFirst($0+1).first}.map{URL(fileURLWithPath:$0)}
    let northern=args.contains("--north"),inland=args.contains("--inland")
    let small=args.contains("--small")
    if let out {try FileManager.default.createDirectory(at:out,withIntermediateDirectories:true)}
    var archive=inland ? Archive.natural(seed:81,at:Date(timeIntervalSince1970:1_797_224_400),
                                zone:TimeZone(secondsFromGMT:32400)!):civicVillage(northern)
    r.region(archive.region,archive.origin)
    let original=r.camera,airborne=r.airborne,landscape=r.showLandscape
    defer {r.airborne=airborne;r.showLandscape=landscape;r.camera=original;r.studySunHour=nil}
    r.airborne=false
    let defaultCamera=inland ? overview:coastalView
    var compositions:[(String,Camera)]=[
        ("00-overview",defaultCamera),
        ("01-north",Camera(center:V(0,3,1),yaw:3.09,pitch:0.783,radius:136)),
        ("02-side",Camera(center:V(0,1,13),yaw:1.46,pitch:0.41,radius:91)),
        ("03-city",Camera(center:V(1,1,-2),yaw:0.282,pitch:0.354,radius:41)),
        ("04-station",Camera(center:V(11,2.47,34.2),yaw:-1.445,pitch:0.575,radius:62.2)),
        ("05-coast",Camera(center:V(-23.4,2.25,-34.57),yaw:0.19,pitch:0.64,radius:79.4)),
        ("06-above",Camera(center:V(0,0,0),yaw:0,pitch:1.545,radius:144)),
        ("07-road",Camera(center:V(3,1.43,0),yaw:-1.544,pitch:0.029,radius:9.46)),
        ("08-hill",Camera(center:V(32,4,24),yaw:1.03,pitch:0.329,radius:29.8))]
    if args.contains("--brief") {compositions=Array(compositions.prefix(1))}
    if args.contains("--timing") {
        archive.advanceCalendar(365*Season.day+147)
        try landscapeTiming(r,archive,compositions,width:small ? 1920:3840,height:small ? 1080:2160)
        return
    }
    for day in [0,365] {
        if day>0 {archive.advanceCalendar(day*Season.day+147)}
        if day==0 && args.contains("--year") {continue}
        let w=archive.world
        Study.require(r.northernShore == northern)
        landscapeSeams(w,coast:!inland,north:northern)
        if day>0 && args.contains("--seasons") {
            // Same saved land, camera and clock for four material probes.
            // Month-dependent shading follows the local copy.
            r.showLandscape=true
            let before=r.steadyDaylight
            r.steadyDaylight=true
            r.camera=Camera.watch(from:V(35,36,-7),to:V(58,0,6))
            var copy=w
            for month in [5,7,9,12] {
                copy.season?.month=month-1
                if let out {
                    let name=out.appendingPathComponent("fields-\(month).png").path
                    try capture(r,copy,name,small ? 1536:3840,small ? 864:2160)
                }
            }
            r.steadyDaylight=before
            Study.require(w.month==archive.world.month)
        }
        for extended in [false,true] {
            r.showLandscape=extended
            if !extended && args.contains("--open") {continue}
            for (name,lens) in compositions {
                r.camera=lens
                if let out {
                    let key="\(day)-"+name+(extended ? "-land":"-wood")
                    let file=out.appendingPathComponent(key+".png").path
                    try capture(r,w,file,small ? 1280:3840,small ? 720:2160)
                }
            }
        }
    }
    print("LANDSCAPE_OK",northern,inland)
}

private func landscapeTiming(_ r:Renderer,_ a:Archive,_ poses:[(String,Camera)],width:Int,height:Int)throws {
    let frame=r.texture(width,height,.bgra8Unorm)
    let w=a.world
    var views=poses.enumerated().filter{[0,1,2,3,4].contains($0.offset)}.map(\.element)
    views.append(("lookout",Lookout.bridge.camera))
    if let home=HomeObservation.tabletop(w,.notebook) {views.append(("room",home.lens))}
    views.append(("river",RiverView.surface.camera(in:w)))
    defer {r.visiting=nil;r.showLandscape=false}
    for (name,pose) in views {
        r.camera=pose
        if name=="room" {r.visiting=HomeObservation.tabletop(w,.notebook)?.place} else {r.visiting=nil}
        for full in [false,true,true,false] {
            r.showLandscape=full
            var costs=[Double](),gpus=[Double]()
            var warm=0.0
            for i in 0..<19 {
                try autoreleasepool {
                    let start=CACurrentMediaTime()
                    let cmd=r.draw(w,frame)
                    let submit=(CACurrentMediaTime()-start)*1000
                    cmd.commit()
                    cmd.waitUntilCompleted()
                    if let error=cmd.error {throw error}
                    if i==0 {warm=submit}
                    if i>=4 {
                        costs.append(submit)
                        gpus.append((cmd.gpuEndTime-cmd.gpuStartTime)*1000)
                    }
                }
            }
            costs.sort()
            gpus.sort()
            print("VIEW_TIME",name,width,full ? "land":"wood",String(format:"cold %.2f cpu %.2f %.2f GPU %.2f %.2f alloc %.1f",warm,costs[7],costs[13],gpus[7],gpus[13],Double(r.device.currentAllocatedSize)/1048576))
            fflush(stdout)
        }
    }
}

private func landscapeSeams(_ w:World,coast:Bool,north:Bool) {
    let hills=Hinterland(w,coastal:coast,north:north)
    if w.isWilderness {Study.require(Hinterland.cultivation(w)==0)}
    let mesh=Mesh()
    hills.build(mesh)
    var points=Set<P>(),fitted=0,edgeError:Float=0
    for a in mesh.v {
        Study.require(a.n.w==332 && length(a.n.xyz).isFinite && length(a.p.xyz).isFinite)
        let p=P(a.p.x,a.p.z)
        if abs(p.x)==36 && abs(p.y)<=36 || abs(p.y)==36 && abs(p.x)<=36 {
            points.insert(p)
            let expected=coast ? beach(p):ground(p)
            edgeError=max(edgeError,abs(a.p.y-expected))
        }
        if hills.rail && ((p.y==36 && abs(p.x)>=36 || p.y==58) && abs(p.x)<=72 ||
            abs(p.x)==72 && p.y>=36 && p.y<=58) {
            edgeError=max(edgeError,abs(a.p.y-Railway.elevation(p)))
            fitted+=1
        }
    }
    let span=Float(SoilGrid.radius)*SoilGrid.pitch
    for j in -SoilGrid.radius...SoilGrid.radius {
        let a=Float(j)*SoilGrid.pitch
        for p in [P(-span,a),P(span,a),P(a,-span),P(a,span)] {
            if p.y == -span && coast || p.y==span && hills.rail {continue}
            Study.require(points.contains(p),"Missing perimeter \(p)")
        }
    }
    Study.require(!hills.rail || fitted>600)
    Study.require(edgeError<0.00001,"Unmatched ground seam \(edgeError)")
    Study.require(mesh.i.allSatisfy{$0<mesh.v.count})
    var shade=Hinterland.Shelter()
    for tree in mesh.parts {
        let t=tree.transform
        shade.plant(P(t.anchor.x,t.anchor.z),crown:length(t.x.xyz))
        let p=P(tree.transform.anchor.x,tree.transform.anchor.z)
        Study.require(hills.baseLevel(p).1>=1.54 && hills.rise(p)>=0.62)
    }
    var sheltered=0
    for tree in mesh.parts {
        let t=tree.transform
        let p=P(t.anchor.x,t.anchor.z)
        Study.require(shade.light(p)<0.084,"field through a trunk")
    }
    for a in mesh.v {
        Study.require((0...1).contains(a.c.w))
        let expected=shade.light(P(a.p.x,a.p.z))
        Study.require(abs(expected-a.c.w)<0.00001)
        if a.c.w<0.31 {sheltered+=1}
    }
    Study.require(sheltered>100)
    print("WOODLAND_GAPS",sheltered,"vertices")
    print("SEAMS_OK",coast,hills.rail,"seams",points.count,"rail",fitted,"max",edgeError,"trees",mesh.parts.count)
}
