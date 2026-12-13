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
do {
    let renderer=try Renderer(MTLCreateSystemDefaultDevice()!)
    try capture(renderer,World(),"first.png")
} catch { print(error); exit(1) }
