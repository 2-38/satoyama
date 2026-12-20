import MetalKit

// Draw the real game controls over the real scene into memory, without
// opening a window or reading the owner's desktop. Used by visual studies.
func watchMovie(_ game:Game,to url:URL,width:Int=3840,height:Int=2160,frames:Int,
                finished:()->Bool = {false},frameAt:(Int)throws->(World,Float))throws {
    Study.require(game.testing && game.window==nil && frames>0)
    let rate=30,dt=1/30.0,r=game.renderer
    let space = Study.value(CGColorSpace(name: CGColorSpace.sRGB))
    let context = CIContext(mtlDevice: r.device, options: [.cacheIntermediates: false])
    let bounds = CGRect(x: 0, y: 0, width: CGFloat(width), height: CGFloat(height))
    let desc = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm, width: width,
                                                        height: height, mipmapped: false)
    desc.usage = [.renderTarget, .shaderRead]
    let texture = Study.value(r.device.makeTexture(descriptor: desc))
    let track = CommandLine.arguments.contains("--sound") ? try JourneyTrack(in:url.deletingLastPathComponent()):nil
    let encoder = Process(), pipe = Pipe()
    encoder.executableURL = URL(fileURLWithPath: "/opt/homebrew/bin/ffmpeg")
    encoder.arguments = ["-loglevel", "error", "-y", "-f", "rawvideo", "-pix_fmt", "bgra",
                         "-s", "\(width)x\(height)", "-r", String(rate), "-i", "-", "-an",
                         "-vf", "scale=out_color_matrix=bt709,format=yuv420p", "-c:v", "h264_videotoolbox",
                         "-b:v", width>2400 ? "42M":"16M", "-color_primaries", "bt709", "-color_trc", "bt709",
                         "-colorspace", "bt709", "-movflags", "+faststart", url.path]
    encoder.standardInput = pipe
    let input = pipe.fileHandleForWriting
    Study.require(fcntl(input.fileDescriptor, F_SETNOSIGPIPE, 1) != -1, "cannot protect movie pipe")
    try encoder.run()
    defer {
        try? input.close()
        if encoder.isRunning { encoder.waitUntilExit() }
    }
    var pixels = Data(count: width * height * 4)
    let start = CACurrentMediaTime()
    for i in 0..<frames {
        if i>0 && finished() {break}
        try autoreleasepool {
            let (w,fraction)=try frameAt(i)
            r.fraction = fraction
            game.centerTrackedActor(w, dt)
            let command = game.renderTrackedScene(w, fraction, dt, start + Double(i) * dt, texture)
            command.commit()
            command.waitUntilCompleted()
            Study.require(command.status == .completed, "observation movie frame failed")
            let scene = Study.value(CIImage(mtlTexture: texture, options: [.colorSpace: space])).oriented(.downMirrored)
            let hud = game.hud
            hud.layoutSubtreeIfNeeded()
            let image = Study.value(hud.bitmapImageRepForCachingDisplay(in: hud.bounds))
            hud.cacheDisplay(in: hud.bounds, to: image)
            let overlay = CIImage(cgImage: Study.value(image.cgImage)).transformed(by:
                CGAffineTransform(scaleX: CGFloat(width) / CGFloat(image.pixelsWide),
                                  y: CGFloat(height) / CGFloat(image.pixelsHigh)))
            // The bitmap destination writes top-down rows. Only the source
            // Metal texture needs correcting for the CIImage coordinate system.
            let frame = hud.isHidden ? scene:overlay.composited(over: scene)
            pixels.withUnsafeMutableBytes { bytes in
                context.render(frame, toBitmap: bytes.baseAddress!, rowBytes: width * 4,
                               bounds: bounds, format: .BGRA8, colorSpace: space)
            }
            try input.write(contentsOf: pixels)
            try track?.record(game,w,fraction)
        }
    }
    try input.close()
    encoder.waitUntilExit()
    Study.require(encoder.terminationStatus==0)
    try track?.mux(url)
}

extension Study {
    static func observationGame(_ r:Renderer,_ a:Archive)->Game {
        let app=NSApplication.shared
        let main=NSMenu(),item=NSMenuItem()
        item.submenu=NSMenu(title:"里山");main.addItem(item)
        app.mainMenu=main
        let g=Game(r,true)
        g.isPaused=true;g.frame=NSRect(x:0,y:0,width:1440,height:810)
        g.resize();g.installMenus()
        g.install(a);g.until=0
        g.applyMaterial(solidTest:true)
        g.refresh()
        require(g.window==nil && g.testing)
        return g
    }
    static func press(_ game:Game,_ ch:String,shift:Bool=false,code:UInt16=0) {
        let event=value(NSEvent.keyEvent(with:.keyDown,location:.zero,modifierFlags:shift ? .shift:[],
                timestamp:0,windowNumber:0,context:nil,characters:ch,charactersIgnoringModifiers:ch,
                isARepeat:false,keyCode:code))
        game.keyDown(with:event)
    }
    static func frame(_ game:Game,_ width:Int=1024,_ height:Int=576)throws {
        let r=game.renderer
        let desc=MTLTextureDescriptor.texture2DDescriptor(pixelFormat:.bgra8Unorm,width:width,height:height,mipmapped:false)
        desc.usage=[.renderTarget,.shaderRead]
        let target=value(r.device.makeTexture(descriptor:desc))
        let fraction:Float=1
        r.fraction=fraction
        let cmd=game.renderTrackedScene(game.world,fraction,1/30,CACurrentMediaTime(),target)
        cmd.commit();cmd.waitUntilCompleted()
        if let error=cmd.error {throw error}
        require(cmd.status == .completed && game.window==nil)
    }
}
