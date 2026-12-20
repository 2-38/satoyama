import MetalKit

// Offscreen proof that the pixels at the four *projected* corners belong
// to the selected channel, rather than to the ordinary painted desktop.
func monitorStudy(_ r:Renderer)throws {
    let args=CommandLine.arguments
    let out=args.firstIndex(of:"--out").flatMap{args.dropFirst($0+1).first}.map{URL(fileURLWithPath:$0)}
    let north=args.contains("--north"),small=args.contains("--small")
    if let out {try FileManager.default.createDirectory(at:out,withIntermediateDirectories:true)}
    let w=small ? 1536:3840,h=small ? 864:2160
    let space=Study.value(CGColorSpace(name:CGColorSpace.sRGB))
    let context=CIContext(mtlDevice:r.device,options:[.cacheIntermediates:false])
    let inland=args.contains("--inland")
    var initial=inland ? Archive.natural(seed:81,at:Date(timeIntervalSince1970:1_797_224_400),
                                 zone:TimeZone(secondsFromGMT:32400)!):civicVillage(north)
    initial.advanceCalendar(335*Season.day)
    let terminal=args.contains("--terminal")
    let g=Study.observationGame(r,initial)
    g.frozen=true
    g.findMonitor()
    Study.require(g.excursion==nil && r.monitorTexture==nil)
    if terminal {
        if let i=args.firstIndex(of:"--shuttle-source"),let path=args.dropFirst(i+1).first {
            let a=try PropertyListDecoder().decode(Archive.self,from:Data(contentsOf:URL(fileURLWithPath:path)))
            Study.require(a.validClock && a.origin==initial.origin && a.world.setting.terrain==initial.world.setting.terrain)
            Study.require(a.world.season?.elapsed==5*Season.year)
            initial=a
        } else {initial.advanceCalendar(1490*Season.day)}
        let now=AirShuttle.clock(initial.world,1)
        let delay=(4.72-now+144).truncatingRemainder(dividingBy:144)
        for _ in 0..<Int((delay*10).rounded()) {initial.forward()}
        Study.require(AirShuttle(initial.world,1).doors==1)
    } else {initial.advanceCalendar(30*Season.day+147)}
    g.install(initial);g.frozen=true
    let outside=r.camera.viewpointPose
    let archive=JSONEncoder()
    archive.outputFormatting = .sortedKeys
    let saved=try archive.encode(g.archive),shared=try archive.encode(Scenery(g.world,g.archive.region))
    func choosePost() {
        let panel=g.horizonPanel
        if !g.showHorizons {Study.press(g,"z")}
        let doc=Study.value(panel.scroll.documentView)
        let buttons=doc.subviews.compactMap{$0 as? NSButton}
        let index=Horizons.Chapter.street.rawValue
        Study.value(buttons.first{$0.tag==index}).performClick(nil)
        Study.require(!panel.usage.isHidden && panel.usage.title.contains("パソコン"))
        panel.usage.performClick(nil)
        Study.require(g.excursion?.monitor?.channel == .bridge && !g.showHorizons)
    }
    choosePost()
    let place=Study.value(g.excursion?.home)
    let room=Study.value(RoomPlan(g.world,place)),desk=Study.value(room.computer)
    let display=DeskScreen(desk,room.shell)
    let desc=MTLTextureDescriptor.texture2DDescriptor(pixelFormat:.bgra8Unorm,width:w,height:h,mipmapped:false)
    desc.storageMode = .shared;desc.usage=[.renderTarget,.shaderRead]
    let image=Study.value(r.device.makeTexture(descriptor:desc))
    func take(_ name:String)throws {
        let cmd=g.renderTrackedScene(g.world,1,1/30,CACurrentMediaTime(),image)
        cmd.commit();cmd.waitUntilCompleted()
        if let error=cmd.error {throw error}
        Study.require(g.window==nil && r.monitorChannel==nil && r.visiting==nil && !g.canRegisterViewpoint)
        if let out {
            let photo=Study.value(CIImage(mtlTexture:image,options:[.colorSpace:space])).oriented(.downMirrored)
            try context.writePNGRepresentation(of:photo,to:out.appendingPathComponent(name+".png"),
                                               format:.RGBA8,colorSpace:space)
        }
    }
    func parity(_ post:Lookout)throws {try confirmFeed(g,image,display,post)}
    func click() {
        let p=r.matrix*F(display.center,1)
        let local=NSPoint(x:g.bounds.midX*CGFloat(1+p.x/p.w),y:g.bounds.midY*CGFloat(1+p.y/p.w))
        let event=Study.value(NSEvent.mouseEvent(with:.leftMouseUp,location:g.convert(local,to:nil),
             modifierFlags:[],timestamp:1,windowNumber:0,context:nil,eventNumber:1,clickCount:1,pressure:1))
        g.mouseUp(with:event)
    }
    let posts=Lookout.stations(g.world)
    Study.require(posts.count==(inland ? 2:3)+(terminal ? 1:0))
    if terminal {Study.require(posts.last == .terminal)}
    for (j,post) in posts.enumerated() {
        Study.require(g.excursion?.monitor?.channel==post)
        try take("desk-\(j)")
        try parity(post)
        try Study.frame(g)
        Study.require(r.monitorFrames==j+1,"rendered a paused frame twice")
        click()
        Study.require(g.excursion?.monitor?.enlarged==true)
        try take("full-\(j)")
        Study.require(g.lastView?.viewpointPose==post.camera.viewpointPose)
        Study.press(g,"\r",code:36)
        Study.press(g,"\t",code:48)
    }
    Study.require(g.excursion?.monitor?.channel == .bridge)
    Study.press(g,"\t",shift:true,code:48)
    Study.require(g.excursion?.monitor?.channel==posts.last)
    g.back()
    Study.require(g.excursion?.home==place && r.monitorTexture==nil)
    try take("ordinary")
    click()
    Study.require(g.excursion?.monitor?.channel == .bridge)
    try Study.frame(g)
    g.back();g.back()
    Study.require(g.excursion==nil && r.camera.viewpointPose==outside && r.monitorTexture==nil)
    g.replay=g.archive.past(g.world.tick)
    choosePost()
    try Study.frame(g)
    Study.require(g.outingCaption(g.world)?.contains("過去")==true)
    g.back();g.back()
    g.replay=nil
    let after=try archive.encode(g.archive),scene=try archive.encode(Scenery(g.world,g.archive.region))
    Study.require(saved==after && shared==scene && r.monitorTexture==nil)
    g.install(initial);g.chooseSpeed(0);g.frozen=false
    g.enterRoom(place.lot,level:place.floor)
    Study.press(g,"\r",code:36)
    try Study.frame(g)
    if terminal {
        Study.press(g,"\t",shift:true,code:48)
        try Study.frame(g)
        Study.require(g.excursion?.monitor?.channel == .terminal)
    }
    let start=try screenPixels(r,Study.value(r.monitorTexture))
    for _ in 0..<60 {g.advance(1/30)}
    try Study.frame(g)
    let end=try screenPixels(r,Study.value(r.monitorTexture))
    let changed=zip(start,end).lazy.filter{abs(Int($0.0)-Int($0.1))>3}.count
    print("SCREEN_MOVES",north,changed)
    Study.require(r.monitorFrames==(terminal ? 3:2) && changed>100)
    g.install(initial)
    Study.require(g.excursion==nil && r.monitorTexture==nil)
    if let out,args.contains("--capture") {
        g.chooseSpeed(0);g.frozen=false;g.enterRoom(place.lot,level:place.floor)
        try watchMovie(g,to:out.appendingPathComponent("monitor.mp4"),width:small ? 1920:3840,
                height:small ? 1080:2160,frames:900) {i in
            switch i {
            case 66,186,385,707:Study.press(g,"\r",code:36)
            case 302,535:Study.press(g,"\t",code:48)
            case 812:Study.press(g,"",code:53)
            case 844:Study.press(g,"e")
            default:break
            }
            g.advance(1/30)
            if i%3==0 {g.refresh()}
            let f=Float(g.carry)
            return (g.world.interpolated(from:g.previous,f),f)
        }
    }
    print("MONITOR_OK",north,place,"paused, replay, live, return")
}

private func screenPixels(_ r:Renderer,_ texture:MTLTexture)throws->[UInt8] {
    let width=texture.width,height=texture.height,stride=4*width
    let b=Study.value(r.device.makeBuffer(length:stride*height,options:.storageModeShared))
    let cmd=Study.value(r.queue.makeCommandBuffer())
    let blit=Study.value(cmd.makeBlitCommandEncoder())
    blit.copy(from:texture,sourceSlice:0,sourceLevel:0,sourceOrigin:MTLOrigin(),
              sourceSize:MTLSize(width:width,height:height,depth:1),to:b,destinationOffset:0,
              destinationBytesPerRow:stride,destinationBytesPerImage:stride*height)
    blit.endEncoding()
    cmd.commit();cmd.waitUntilCompleted()
    if let error=cmd.error {throw error}
    return Array(UnsafeBufferPointer(start:b.contents().assumingMemoryBound(to:UInt8.self),count:b.length))
}

// Both physical screens show the same village texture. Sample in screen
// coordinates after projecting the receiving panel, including any insets.
func confirmFeed(_ g:Game,_ image:MTLTexture,_ display:DeskScreen,_ post:Lookout,
                 phone:Bool=false)throws {
    let r=g.renderer,w=image.width,h=image.height
    let smallImage=Study.value(r.monitorTexture)
    let a=try screenPixels(r,smallImage),b=try screenPixels(r,image)
    let cols=smallImage.width,rows=smallImage.height
    let inverse=r.matrix.inverse
    func projected(_ x:Int,_ y:Int)->Double {
        // A texel of a distant phone covers several pixels in the
        // original view. Intersect the *actual* receiving pixel centre
        // with the LCD plane and sample in the same space as Metal.
        let nx=2*(Float(x)+0.5)/Float(w)-1,ny=1-2*(Float(y)+0.5)/Float(h)
        let far=inverse*F(nx,ny,0.5,1)
        let direction=normalize(far.xyz/far.w-r.opticalEye)
        let off=display.normal*0.00004
        let uv=Study.value(display.point(r.opticalEye-off,direction))*VillagePhone.size
        let rect=VillagePhone.movie
        let col=(uv.x-Float(rect.minX))/Float(rect.width)*Float(cols)-0.5
        let row=(uv.y-Float(rect.minY))/Float(rect.height)*Float(rows)-0.5
        let x0=Int(floor(col)),y0=Int(floor(row))
        Study.require(x0>=0 && y0>=0 && x0+1<cols && y0+1<rows)
        let k=Double(col-Float(x0)),m=Double(row-Float(y0))
        func horizontal(_ j:Int)->Double {
            let i=4*(j*cols+x0)+1
            return Double(a[i])*(1-k)+Double(a[i+4])*k
        }
        return horizontal(y0)*(1-m)+horizontal(y0+1)*m
    }
    var n=0.0,s=0.0,t=0.0,x2=0.0,y2=0.0,xy=0.0
    for j in 1..<36 {
        let v=Float(j)/36
        for i in 1..<64 {
            let u=Float(i)/64
            let rect=VillagePhone.movie
            let aU=phone ? (Float(rect.minX)+u*Float(rect.width))/VillagePhone.size.x:u
            let aV=phone ? (Float(rect.minY)+v*Float(rect.height))/VillagePhone.size.y:(0.013+0.925*v)
            let target=display.center+(2*aU-1)*display.x+(1-2*aV)*display.y
            let p=r.matrix*F(target,1)
            let x=Int((1+p.x/p.w)*0.5*Float(w))
            let y=Int((1-p.y/p.w)*0.5*Float(h))
            Study.require(x>=0 && x<w && y>=0 && y<h)
            let q=4*(Int(v*Float(rows))*cols+Int(u*Float(cols)))+1
            let f=4*(y*w+x)+1
            let l=phone ? projected(x,y):Double(a[q]),m=Double(b[f])
            n+=1;s+=l;t+=m;x2+=l*l;y2+=m*m;xy+=l*m
        }
    }
    if !phone {
        // Index through the active list, not an enum value. The station
        // is the fourth channel in a bay, but the third one inland.
        let available=Lookout.stations(g.world)
        var lights=[Int]()
        for index in available.indices {
            let u:Float=0.5+0.04*(Float(index)-0.5*Float(available.count-1))
            let q=display.center+(2*u-1)*display.x+(1-2*0.968)*display.y
            let p=r.matrix*F(q,1)
            let x=Int((1+p.x/p.w)*0.5*Float(w)),y=Int((1-p.y/p.w)*0.5*Float(h))
            Study.require(x>1 && x<w-2 && y>1 && y<h-2)
            var bright=0
            for j in -1...1 {
                for i in -1...1 {
                    let base=4*((y+j)*w+x+i)
                    bright=max(bright,Int(b[base+1])-Int(b[base+2]))
                }
            }
            lights.append(bright)
        }
        print("SCREEN_INDICATOR",post.title,lights)
        Study.require(lights.firstIndex(of:lights.max() ?? 0)==available.firstIndex(of:post))
    }
    let rho=(n*xy-s*t)/sqrt(max(0.001,(n*x2-s*s)*(n*y2-t*t)))
    print(phone ? "PHONE_MATCH":"SCREEN_MATCH",post.title,"projected pixels",Int(n),"correlation",rho)
    Study.require(rho>0.80,"projected street view does not match \(rho)")
}
