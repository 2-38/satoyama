import MetalKit
func capture(_ renderer:Renderer,_ world:World,_ name:String,_ width:Int=1920,_ height:Int=1080,portrait:Int?=nil) throws {
    let desc=MTLTextureDescriptor.texture2DDescriptor(pixelFormat:.bgra8Unorm,width:width,height:height,mipmapped:false)
    desc.storageMode = .shared; desc.usage=[.renderTarget,.shaderRead]
    let out=Study.value(renderer.device.makeTexture(descriptor:desc), "cannot allocate capture texture")
    let cmd=renderer.draw(world,out,portrait:portrait)
    cmd.commit(); cmd.waitUntilCompleted()
    if let error=cmd.error { throw error }
    let space=Study.value(CGColorSpace(name:CGColorSpace.sRGB))
    let image=Study.value(CIImage(mtlTexture:out,options:[.colorSpace:space])).oriented(.downMirrored)
    let ctx=CIContext(mtlDevice:renderer.device)
    try ctx.writePNGRepresentation(of:image,to:URL(fileURLWithPath:name),format:.RGBA8,colorSpace:space)
    print(name,(cmd.gpuEndTime-cmd.gpuStartTime)*1000)
}

func movie(_ renderer:Renderer,_ name:String,_ frames:Int,portrait:Int?=nil,_ frame:(Int)->World) throws {
    Study.validateFrames(frames)
    let w=1600,h=900
    let desc=MTLTextureDescriptor.texture2DDescriptor(pixelFormat:.bgra8Unorm,width:w,height:h,mipmapped:false)
    desc.storageMode = .shared; desc.usage=[.renderTarget,.shaderRead]
    let out=Study.value(renderer.device.makeTexture(descriptor:desc), "cannot allocate movie texture")
    let pipe=Pipe(), process=Process()
    process.executableURL=URL(fileURLWithPath:"/opt/homebrew/bin/ffmpeg")
    process.arguments=["-loglevel","error","-y","-f","rawvideo","-pix_fmt","bgra","-s","1600x900","-r","30","-i","-","-c:v","h264_videotoolbox","-b:v","12M","-pix_fmt","yuv420p","-movflags","+faststart",name+".mp4"]
    if name=="globe" || name=="north" {
        var synth=Ambience()
        var samples=[Float]()
        for i in 0..<(frames*1600) {
            let fade=smooth(0.23,0.89,(Float(i)/48000-2.5)/10)
            samples.append(synth.sample(F(0.8,0,1,0)*fade,fade))
        }
        let path=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try samples.withUnsafeBytes{try Data($0).write(to:path)}
        process.arguments!.insert(contentsOf:["-f","f32le","-ar","48000","-ac","1","-i",path.path,"-c:a","aac"],at:13)
        process.terminationHandler={ _ in try? FileManager.default.removeItem(at:path) }
    }
    process.standardInput=pipe
    try process.run()
    var data=Data(count:w*h*4)
    for j in 0..<frames {
        try autoreleasepool {
            let cmd=renderer.draw(frame(j),out,portrait:portrait)
            cmd.commit();cmd.waitUntilCompleted()
            if let error=cmd.error { throw error }
            data.withUnsafeMutableBytes { b in out.getBytes(b.baseAddress!,bytesPerRow:w*4,from:MTLRegionMake2D(0,0,w,h),mipmapLevel:0) }
            try pipe.fileHandleForWriting.write(contentsOf:data)
        }
    }
    try pipe.fileHandleForWriting.close()
    process.waitUntilExit()
    Study.require(process.terminationStatus==0)
}
func report(_ renderer:Renderer,_ mode:String) throws {
    if mode == "interface" { try interfaceStudy(renderer); return }
    if mode == "settings-layout" { try settingsLayoutStudy(); return }
    if mode == "usability" { try usabilityStudy(renderer); return }
    if mode == "viewpoints" { try viewpointStudy(renderer); return }
    if mode == "life-panel" { try lifePanelStudy(renderer); return }
    if mode == "street-talk" { try streetTalkStudy(renderer); return }
    if mode == "shoal" {try shoalStudy(renderer);return}
    if mode == "field-trip" {try fieldTripStudy(renderer);return}
    if mode == "decade" { try decadeStudy(renderer); return }
    if mode == "voyage" { try voyageStudy(renderer); return }
    if mode == "lookout" { try lookoutStudy(renderer); return }
    if mode == "home-tech" { try eveningStudy(renderer); return }
    if mode == "journey-sound" { journeySoundStudy(); return }
    if mode == "landscape" { try landscapeStudy(renderer); return }
    if mode == "disaster-sandbox" { try disasterStudy(renderer); return }
    if mode == "meteor-physics" { try meteorPhysicsStudy(renderer); return }
    if mode == "river-sculpt" { try riverSculptStudy(renderer); return }
    if mode == "summer-stream" { try summerStreamStudy(renderer); return }
    if mode == "letters" { try letterStudy(renderer); return }
    if mode == "phone" { try phoneStudy(renderer); return }
    if mode == "monitor" { try monitorStudy(renderer); return }
    if mode == "carriages" { try carriageStudy(renderer); return }
    if mode == "trains" { try trainStudy(renderer); return }
    if mode == "flights" { try airTravelStudy(renderer); return }
    if mode == "wartime" { try wartimeStudy(renderer); return }
    if mode == "shuttle" { try shuttleStudy(renderer); return }
    if mode == "horizons" { try horizonStudy(renderer); return }
    if mode == "inside" { try roomStudy(renderer); return }
    if mode == "daily-life" { try homecomingStudy(renderer); return }
    if mode == "life-portraits" { try lifePortraitStudy(renderer); return }
    if mode == "life-talk" { try lifeTalkStudy(); return }
    if mode == "journal" { try journalStudy(renderer); return }
    if mode == "viewpoints-tour" { try viewpointTourStudy(renderer); return }
    if mode == "observe-integrate" { try observeIntegrationStudy(renderer); return }
    if mode == "wings" { try lineageStudy(renderer); return }
    if mode == "integration" { try integrationStudy(renderer); return }
    if mode == "year" {try seasonStudy(renderer);return}
    if mode == "companions" { try companionStudy(renderer); return }
    if mode == "metrics" { quadrupedMetrics(); return }
    if mode == "greeting" { try greetingStudy(renderer); return }
    if mode == "faces" { try faceStudy(renderer); return }
    if mode == "exchange" { try exchangeStudy(renderer); return }
    if mode == "tailoring" { try tailoringStudy(renderer); return }
    if mode == "movie" { try movieStudy(renderer); return }
    if mode == "album" { try longMovieStudy(renderer); return }
    if mode=="check-bays" {
        _=NSApplication.shared
        let game=Game(renderer,true);game.isPaused=true
        let atlas=Atlas.shared
        let encoder=JSONEncoder();encoder.outputFormatting = .sortedKeys
        for g in [Globe(),Globe(lat:41.775,lon:140.681),Globe(lat:-36,lon:179.99),Globe(width:32)] {
            let r=g.terrain(atlas.data)
            let relief=BayRelief(r)
            let wide=r.name=="広島湾"
            Study.require(relief.span==(wide ? 32:72))
            for y in 0..<144 {
                for x in 0..<288 {
                    Study.require(relief.elevation[y*relief.columns+x+(wide ? 180:0)]==Float(r.heights[y*288+x]))
                }
            }
            let outside=g.preset==nil
            Study.require((atlas.surroundings(g,renderer.device)==nil)==outside)
            var first:Data?
            for flow in 0...2 {
                game.creation=g;game.regionPreview=r;game.reduceMotion=flow==2
                game.beginWorld()
                if flow==0 {renderer.descend(g,10);game.finishCreation()}
                if flow==1 {game.planetKey(" ")}
                Study.require(game.creation==nil && renderer.globe==nil)
                let landing=game.defaultCamera
                Study.require(renderer.camera.center==landing.center && renderer.camera.radius==landing.radius)
                game.command(2)
                Study.require(game.tool==2)
                game.command(0)
                let current=try encoder.encode(game.world)
                if let first {Study.require(first==current)} else {first=current}
                game.archive.inject(1,P(7,0))
                for _ in 0..<240 {game.archive.forward()}
                let restored=try encoder.encode(game.archive.past(game.world.tick).world)
                let live=try encoder.encode(game.world)
                Study.require(restored==live)
            }
            print("landing and replay",g.lat,g.lon,g.width,outside,"OK")
        }
        return
    }
    if mode=="matched-talk" {try restartConversations(renderer,matched:true);return}
    if mode=="restart-talk" {try restartConversations(renderer);return}
    if mode=="daylight" {
        var a=Archive()
        for _ in 0..<488 {a.forward()}
        let street=Camera(center:pos(P(3.6,0))+up*1.67,yaw:-1.34,pitch:0.018,radius:5.9)
        let forest=Camera(center:pos(P(32.42,1.04))+up*3.75,yaw:-1.49,pitch:0.12,radius:11)
        let r=Region.japan(false)
        for coast in [false,true] {
            if coast {
                renderer.region(r,81)
                a=Archive(setting:Setting(coastline:true,latitude:r.lat,climate:r.climate,terrain:1),region:r)
            }
            for (letter,t) in [("day",Float(12)),("evening",18.5),("rain",14),("night",23)] {
                renderer.studySunHour=t
                a.world.rain=letter=="rain"
                let views=coast ? [("sea",Camera(center:V(-1,1.46,-42),yaw:0.1,pitch:0.016,radius:10))]:[("bridge",street),("forest",forest),("table",overview)]
                for (name,camera) in views {
                    renderer.camera=camera
                    try capture(renderer,a.world,name+"-"+letter+".png")
                }
            }
            if coast {
                renderer.studySunHour=14
                try movie(renderer,"flock",180){i in
                    if i%3==0 {a.forward()}
                    renderer.fraction=Float(i%3)/3
                    return a.world
                }
            }
            if !coast {
                renderer.studySunHour=14
                renderer.camera=forest
                for level:Double in [0,2,5] {
                    var sky=a.world
                    sky.atmosphere=Atmosphere()
                    sky.atmosphere?.cloud=level
                    try capture(renderer,sky,"cloud-\(Int(level)).png")
                }
                try movie(renderer,"approach",210){i in
                    let u=smooth(0,1,Float(i)/209)
                    renderer.camera=Camera(center:overview.center*(1-u)+forest.center*u,yaw:overview.yaw*(1-u)+forest.yaw*u,pitch:overview.pitch*(1-u)+forest.pitch*u,radius:overview.radius*pow(forest.radius/overview.radius,u))
                    if i%3==0 {a.forward()}
                    renderer.fraction=Float(i%3)/3
                    return a.world
                }
            }
        }
        renderer.studySunHour=nil
        return
    }
    if mode=="cedars" {
        var a=Archive()
        for _ in 0..<488 {a.forward()}
        let crown=pos(P(32.42,1.04))+up*3.75
        for (name,r) in [("shoot",Float(2.82)),("trees",11),("forest",29)] {
            renderer.camera=Camera(center:crown,yaw:-1.49,pitch:0.12,radius:r)
            try capture(renderer,a.world,name+".png",3840,2160)
        }
        renderer.camera=Camera(center:pos(P(30,1)),yaw:-1.74,pitch:0.95,radius:9.5)
        try capture(renderer,a.world,"shadows.png",3840,2160)
        try movie(renderer,"cedars",180){i in
            let u=Float(i)/180
            renderer.camera=Camera(center:crown,yaw:-1.83+0.74*u,pitch:0.18-0.22*u,radius:2.82+9*(1-smooth(0,1,u)))
            if i%3==0 {a.forward()}
            renderer.fraction=Float(i%3)/3
            return a.world
        }
        return
    }
    if mode=="paths" {
        var a=Archive()
        for _ in 0..<488 {a.forward()}
        let home=Camera(center:pos(P(7,0))+up*0.53,yaw:-1.1,pitch:0.29,radius:4.45)
        let bridgeView=Camera(center:pos(P(3.6,0))+up*0.67,yaw:-1.34,pitch:0.19,radius:5.9)
        let sky=Camera(center:pos(P(5,0)),yaw:-0.25,pitch:1.17,radius:23)
        let farm=Camera(center:pos(P(8,5))+up*0.3,yaw:-0.8,pitch:0.42,radius:6)
        print("path study",a.world.tick,a.world.lots.prefix(4).map{$0.use})
        for (name,view) in [("bridge",bridgeView),("home",home),("sky",sky),("farm",farm),("rows",Camera(center:pos(P(8,4))+up*0.35,yaw:2.98,pitch:0.48,radius:5.25))] {
            renderer.camera=view
            try capture(renderer,a.world,name+".png",3840,2160)
        }
        renderer.camera=farm
        renderer.studySunHour=17.8
        try capture(renderer,a.world,"field-evening.png",3840,2160)
        renderer.studySunHour=nil
        var shower=a.world;shower.rain=true
        try capture(renderer,shower,"field-shower.png",3840,2160)
        try movie(renderer,"rows",180){i in
            let t=smooth(0,1,Float(i)/180)
            renderer.camera=Camera(center:pos(P(8,5))+up*0.64,yaw:2.93+0.67*t,pitch:0.13+t*1.25,radius:2.8+14*t*t)
            if i%3==0 {a.forward()}
            renderer.fraction=Float(i%3)/3
            return a.world
        }
        a=Archive()
        for _ in 0..<488 {a.forward()}
        renderer.fraction=1
        renderer.camera=home
        var wet=a.world;wet.rain=true
        try capture(renderer,wet,"rain.png",3840,2160)
        try movie(renderer,"path",180){i in
            let u=Float(i)/180
            renderer.camera=Camera(center:pos(P(3.6+4*u,0))+up*0.64,yaw:-1.34+0.67*u,pitch:0.19+0.22*u,radius:5.9-1.7*u)
            if i%3==0 {a.forward()}
            renderer.fraction=Float(i%3)/3
            return a.world
        }
        return
    }
    if mode=="cloth" || mode=="hands" {
        // Comparison rig: preserve an adult's actual animation, appearance,
        // clock and light. Move the subject to the open bridge for each take.
        var a=Archive()
        for _ in 0..<488 {a.forward()}
        let p=Study.value(a.world.people.first{$0.identity==2},"missing resident").p
        _=a.inject(2,p,request:"sample",recipient:"person:2")
        var previous=a.world
        func shot(_ i:Int)->World {
            if i%3==0 {previous=a.world;a.forward()}
            let u=Float(i%3)/3
            var w=a.world.interpolated(from:previous,u)
            var model=Study.value(w.people.first{$0.identity==2},"missing resident")
            model.p = mode=="hands" ? P(7,0):.zero;model.heading=0
            w.people=[model]
            if let cup=model.atCup {w.gifts=[Event(tick:cup.start,kind:2,p:model.p+P(0,0.46),name:cup.key,rim:true)]}
            else {w.gifts=[]}
            renderer.fraction=u
            renderer.camera=Camera(center:V(0,1.57,0),yaw:0.48+0.88*sin(Float(i)*0.022),pitch:0.08,radius:2.30)
            return w
        }
        var states=[World]()
        for i in 0..<216 {states.append(shot(i))}
        if mode=="hands" {
            handStudy(states);fflush(stdout)
            if CommandLine.arguments.contains("--wrists") {try wristStudy(renderer,states);return}
            let center=pos(P(7,0))+V(0,0.83,0.17)
            for (label,yaw) in [("profile",Float(1.57)),("angle",Float(0.48))] {
                renderer.camera=Camera(center:center,yaw:yaw,pitch:0.10,radius:3.15)
                try movie(renderer,label,183){i in
                    renderer.fraction=Float(i%3)/3
                    return states[i]
                }
            }
            return
        }
        var seen=Set<String>()
        for (i,w) in states.enumerated() where i%3==2 {
            let actor=w.people[0]
            let visit=actor.atCup
            let stage=visit?.leaving.map{"return"+String($0)} ?? "hold"+String(visit?.hold ?? -1)
            guard ["hold3","hold7","hold13","hold20","return4","hold-1"].contains(stage),seen.insert(stage).inserted else {continue}
            print("stage",stage,i,actor.intent)
            for (side,yaw) in [("front",Float(0.12)),("right",Float(1.38))] {
                renderer.fraction=0.67
                let h:Float=stage=="hold7" || stage=="return4" ? 0.93:stage=="hold20" ? 1.91:1.39
                renderer.camera=Camera(center:V(0.05,h,0.20),yaw:yaw,pitch:0.13,radius:1.46)
                try capture(renderer,w,side+"-"+stage+".png",1280,720)
            }
        }
        for i in [0,24,71,164] {
            renderer.fraction=Float(i%3)/3
            renderer.camera=Camera(center:V(0,1.61,0),yaw:i==24 ? 1.12:0.37,pitch:0.12,radius:2.24)
            try capture(renderer,states[i],"look-\(i).png",3840,2160)
        }
        renderer.camera=Camera(center:V(0,1.83,0),yaw:0.22,pitch:0.08,radius:1.21)
        for era in [0,4] {
            var w=states[2];w.era=era
            try capture(renderer,w,"torso-\(era).png")
        }
        var night=states[2]
        night.tick=1250
        try capture(renderer,night,"dusk.png")
        try movie(renderer,"cloth",states.count){i in
            renderer.fraction=Float(i%3)/3
            renderer.camera=Camera(center:V(0,1.57,0),yaw:0.48+0.88*sin(Float(i)*0.022),pitch:0.08,radius:2.30)
            return states[i]
        }
        return
    }
    if try studies(renderer,mode) {return}
    var a=Archive()
    var prev=a.world
    if ["globe","north","ferry","regions"].contains(mode) {
        for north in (mode=="regions" ? [false,true]:[mode=="north"]) {
            let r=Region.japan(north)
            let g=Globe(lat:r.lat,lon:r.lon,width:r.width)
            a=Archive(setting:Setting(coastline:true,latitude:r.lat,climate:r.climate,terrain:north ? 2:1),region:r)
            renderer.region(r,81)
            renderer.camera=coastalView
            if mode=="regions" {
                renderer.globe=g
                try capture(renderer,a.world,"globe"+(north ? "north":"south")+".png")
                renderer.descend(g,4.8)
                try capture(renderer,a.world,"terrain"+(north ? "north":"south")+".png")
                renderer.descend(g,10)
                try capture(renderer,a.world,"bay"+(north ? "north":"south")+".png")
            } else if mode=="ferry" {
                renderer.camera=Camera(center:V(-2,0,-42),yaw:-0.1,pitch:0.57,radius:19)
                try movie(renderer,"ferry",375){_ in a.forward();a.forward();return a.world}
            } else {
                try movie(renderer,mode,420){ i in
                    let t=Float(i)/30
                    var target=g
                    target.lon-=Double(1-smooth(0,2.5,t))*88
                    renderer.descend(target,max(0,t-2.5))
                    if i>375 && i%3==0 { a.forward() }
                    return a.world
                }
            }
        }
        return
    }
    if mode=="wild" {
        renderer.camera=Camera(center:V(-14,1.42,31),yaw:0.28,pitch:0.39,radius:8)
        try movie(renderer,"wild",450){ i in
            if i%3==0 {prev=a.world;a.forward()}
            let s:Species=i<210 ? .fox:.heron
            if let animal=a.world.ecology.animals.first(where:{$0.species==s}){
                renderer.camera.center=pos(animal.p)+up*0.4
                renderer.camera.radius=s == .fox ? 5.1:3.6
                renderer.camera.yaw=Float(i)*0.0021
            }
            renderer.fraction=Float(i%3)/3
            return a.world.interpolated(from:prev,renderer.fraction)
        }
        return
    }
    if mode=="disasters" {try disasters(renderer);return}
    if mode=="cave" {
        for j in 0..<4 {
            renderer.underground=Subsurface(mode:j==1 ? 2:1,cut:3,depth:[7,7,25,43][j],progress:0.57)
            renderer.camera=renderer.underground.camera
            try capture(renderer,a.world,"cave"+String(j)+".png")
        }
        try movie(renderer,"cave",540){i in
            let t=Float(i)/30
            var subsurface=Subsurface()
            if t>1 {subsurface.mode=1;subsurface.cut=16-14*smooth(1,4,t)}
            if t>4 && t<11 {subsurface.mode=2;subsurface.progress=0.07+smooth(4,11,t)*0.76}
            if t>=11 {subsurface.depth=7+40*smooth(11,17,t)}
            renderer.underground=subsurface
            renderer.camera=t<1 ? overview:subsurface.camera
            if i%3==0 {a.forward()}
            return a.world
        }
        return
    }
    if mode=="box" {
        try capture(renderer,a.world,"box.png")
        for _ in 0..<7610 { a.forward() }
        try capture(renderer,a.world,"boxcity.png")
        return
    }
    if mode=="orbit" {
        try movie(renderer,"orbit",330){ i in
            let u=smooth(0,1,Float(i)/330)
            let t=smooth(0.24,1,Float(i)/330)
            renderer.camera=Camera(center:overview.center*(1-t)+V(5.8,1.4,-0.32)*t,yaw:-0.51+u*1.21,pitch:0.78-t*0.58,radius:124*pow(0.047,t))
            if i%3==0 {prev=a.world;a.forward()}
            renderer.fraction=Float(i%3)/3
            return a.world.interpolated(from:prev,renderer.fraction)
        }
        return
    }
    if mode=="models" {
        for (j,label) in ["human","dog","cat"].enumerated(){
            let p=P(6.3,0.04)
            a.world.people=[Person(species:j,p:p,goal:p,heading:0)]
            for close in [false,true] {
                let center=close ? [V(0,1.64,0.04),V(0,0.61,0.35),V(0,0.36,0.22)][j]:[V(0,0.88,0),V(0,0.42,0),V(0,0.29,0)][j]
                let radius:Float=close ? [0.57,0.68,0.44][j]:[2.47,1.33,0.91][j]
                renderer.camera=Camera(center:pos(p)+center,yaw:close ? 0.48:0.98,pitch:0.096,radius:radius)
                try capture(renderer,a.world,label+(close ? "-face":"-body")+".png",1280,720)
            }
        }
        return
    }
    if mode=="city" || mode=="evolution" || mode=="meteor" {
        renderer.camera=overview
        if mode=="evolution" {
            try movie(renderer,"evolution",480){ i in
                for _ in 0..<16 { a.forward() }
                return a.world
            }
            return
        }
        for _ in 0..<7610 { a.forward() }
        if mode=="meteor" {
            renderer.camera=Camera(center:V(6,3.8,-5),yaw:-0.49,pitch:0.46,radius:22)
            try movie(renderer,"meteor",420){ i in
                if i==30 { a.inject(4,lotCenter(0)) }
                if i<180 {
                    if i%3==0 { prev=a.world;a.forward() }
                    renderer.fraction=Float(i%3)/3
                    return a.world.interpolated(from:prev,renderer.fraction)
                }
                for _ in 0..<3 { a.forward() }
                return a.world
            }
            return
        }
        try capture(renderer,a.world,"city.png")
        for _ in 0..<990 { a.forward() }
        try capture(renderer,a.world,"night.png")
        return
    }
    if mode=="walk" {
        renderer.camera=Camera(center:V(6,1.25,-0.15),yaw:-0.18,pitch:0.2,radius:5.7)
        try movie(renderer,"walk",300){ i in
            if i==84 { a.inject(1,P(6.35,0.16)) }
            if i%3==0 { prev=a.world;a.forward() }
            renderer.camera.yaw += 0.0016
            renderer.fraction=Float(i%3)/3
            return a.world.interpolated(from:prev,renderer.fraction)
        }
        return
    }
    for _ in 0..<46 { a.forward() }
    try capture(renderer,a.world,"village.png")
    renderer.camera=Camera(center:V(7,1.4,-0.3),yaw:0,pitch:0.19,radius:4.5)
    try capture(renderer,a.world,"people.png")
}

func disasters(_ r:Renderer) throws {
    let coast=Region.japan(false)
    r.region(coast,81)
    var before=[World]()
    for kind in [6,8] {
        var seed:UInt64=1
        while true {
            var gen=RNG(seed:seed ^ 1031)
            let a=gen.r()
            if kind==8 && a<0.25 {break}
            if kind==6 && a>=0.25 && a<0.59 && gen.r()<0.65 {
                _=gen.r();let shift=gen.r()<0.57
                if shift && gen.r(1.15,2.5)>1.7 {break}
            }
            seed+=1
        }
        var w=World(seed:seed,setting:Setting(coastline:true,volcano:true))
        for _ in 0..<2980 {w.step()}
        print("event",kind,"seed",seed)
        before.append(w)
    }
    var w=before[0]
    try movie(r,"disasters",630){ i in
        if i==390 {w=before[1]}
        let j=i>=390 ? i-390:i
        if j<110 { if j%3==0 {w.step()} }
        else {for _ in 0..<(j<305 && i<390 ? 1:7){w.step()} }
        if i<390 {r.camera=Camera(center:V(-6,1,-26),yaw:2.88,pitch:0.61,radius:46)}
        else {r.camera=mountainView}
        return w
    }

    w=before[1]
    try movie(r,"eruption",540){ i in
        r.camera=i<180 ? mountainView:Camera(center:V(-69,17,-20),yaw:1.18,pitch:0.24,radius:67)
        if i<180 {if i%3==0 {w.step()}} else { w.step() }
        return w
    }
}
