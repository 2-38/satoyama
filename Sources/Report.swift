import MetalKit
func capture(_ renderer:Renderer,_ world:World,_ name:String,_ width:Int=1920,_ height:Int=1080) throws {
    let desc=MTLTextureDescriptor.texture2DDescriptor(pixelFormat:.bgra8Unorm,width:width,height:height,mipmapped:false)
    desc.storageMode = .shared; desc.usage=[.renderTarget,.shaderRead]
    let out=renderer.device.makeTexture(descriptor:desc)!
    let cmd=renderer.draw(world,out)
    cmd.commit(); cmd.waitUntilCompleted()
    if let error=cmd.error { throw error }
    let image=CIImage(mtlTexture:out,options:[.colorSpace:CGColorSpace(name:CGColorSpace.sRGB)!])!.oriented(.downMirrored)
    let ctx=CIContext(mtlDevice:renderer.device)
    try ctx.writePNGRepresentation(of:image,to:URL(fileURLWithPath:name),format:.RGBA8,colorSpace:CGColorSpace(name:CGColorSpace.sRGB)!)
    print(name,(cmd.gpuEndTime-cmd.gpuStartTime)*1000)
}

func movie(_ renderer:Renderer,_ name:String,_ frames:Int,_ frame:(Int)->World) throws {
    let w=1600,h=900
    let desc=MTLTextureDescriptor.texture2DDescriptor(pixelFormat:.bgra8Unorm,width:w,height:h,mipmapped:false)
    desc.storageMode = .shared; desc.usage=[.renderTarget,.shaderRead]
    let out=renderer.device.makeTexture(descriptor:desc)!
    let pipe=Pipe(), process=Process()
    process.executableURL=URL(fileURLWithPath:"/opt/homebrew/bin/ffmpeg")
    process.arguments=["-loglevel","error","-y","-f","rawvideo","-pix_fmt","bgra","-s","1600x900","-r","30","-i","-","-c:v","h264_videotoolbox","-b:v","12M","-pix_fmt","yuv420p","-movflags","+faststart",name+".mp4"]
    process.standardInput=pipe
    try process.run()
    var data=Data(count:w*h*4)
    for j in 0..<frames {
        try autoreleasepool {
            let cmd=renderer.draw(frame(j),out)
            cmd.commit();cmd.waitUntilCompleted()
            if let error=cmd.error { throw error }
            data.withUnsafeMutableBytes { b in out.getBytes(b.baseAddress!,bytesPerRow:w*4,from:MTLRegionMake2D(0,0,w,h),mipmapLevel:0) }
            try pipe.fileHandleForWriting.write(contentsOf:data)
        }
    }
    try pipe.fileHandleForWriting.close()
    process.waitUntilExit()
    precondition(process.terminationStatus==0)
}
func report(_ renderer:Renderer,_ mode:String) throws {
    var a=Archive()
    var prev=a.world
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
