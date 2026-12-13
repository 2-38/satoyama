import MetalKit
import simd
func look(_ eye:V,_ target:V)->M {
    let z=normalize(eye-target), x=normalize(cross(up,z)), y=cross(z,x)
    return M(rows:[F(x,-dot(x,eye)),F(y,-dot(y,eye)),F(z,-dot(z,eye)),F(0,0,0,1)])
}
struct Camera {
    var center=V(2.9,1.45,-2.7)
    var yaw:Float = -0.32, pitch:Float=0.32, radius:Float=11.8
    var eye:V { center+(dir(yaw)*cos(pitch)+up*sin(pitch))*radius }
    func vp(_ aspect:Float)->M {
        let f:Float=2.14, z:Float = -250/(250-0.075)
        return M(diagonal:F(f/aspect,f,z,0))+M(columns:(.zero,.zero,F(0,0,0,-1),F(0,0,z*0.075,0)))
    }
}
struct Uniforms {
    var vp,light,mirror,inv:M
    var eye,sun,time,screen,blast,preview:F
}
struct Batch {
    let verts,indices:MTLBuffer
    let count:Int
    init(_ mesh:Mesh,_ device:MTLDevice){
        count=mesh.i.count
        verts=device.makeBuffer(bytes:mesh.v,length:mesh.v.count*MemoryLayout<Vertex>.stride)!
        indices=device.makeBuffer(bytes:mesh.i,length:count*4)!
    }
    func draw(_ encoder:MTLRenderCommandEncoder){
        encoder.setVertexBuffer(verts,offset:0,index:0)
        encoder.drawIndexedPrimitives(type:.triangle,indexCount:count,indexType:.uint32,indexBuffer:indices,indexBufferOffset:0)
    }
}
class Renderer {
    let device:MTLDevice, queue:MTLCommandQueue
    let leaves,needles:MTLTexture
    let scene,shadow,sky,post:MTLRenderPipelineState
    let less:MTLDepthStencilState
    var worldBatch,river:Batch
    var road:(Int,Batch)?
    var tiles=[Int:(Int,Batch)]()
    var maps=[MTLTexture]()
    var color,depth,ref,refDepth,shade:MTLTexture!
    var camera=overview
    var preview=F.zero, blast=F.zero
    var fraction:Float=1
    var matrix=matrix_identity_float4x4
    init(_ d:MTLDevice) throws {
        device=d; queue=d.makeCommandQueue()!
        let url=Bundle.main.resourceURL!.appendingPathComponent("Assets")
        let lib=try d.makeLibrary(source:String(contentsOf:url.appendingPathComponent("Scene.msl"),encoding:.utf8),options:nil)
        func pipeline(_ vertex:String,_ frag:String?,_ format:MTLPixelFormat = .rgba16Float) throws ->MTLRenderPipelineState {
            let p=MTLRenderPipelineDescriptor()
            p.vertexFunction=lib.makeFunction(name:vertex)!
            if let frag { p.fragmentFunction=lib.makeFunction(name:frag)!; p.colorAttachments[0].pixelFormat=format }
            if frag != "postFS" { p.depthAttachmentPixelFormat = .depth32Float }
            return try d.makeRenderPipelineState(descriptor:p)
        }
        scene=try pipeline("sceneVS","sceneFS")
        shadow=try pipeline("depthVS","depthFS",.invalid)
        sky=try pipeline("screenVS","skyFS")
        post=try pipeline("screenVS","postFS",.bgra8Unorm)
        let state=MTLDepthStencilDescriptor()
        state.depthCompareFunction = .less; state.isDepthWriteEnabled=true
        less=d.makeDepthStencilState(descriptor:state)!
        let load=MTKTextureLoader(device:d)
        leaves=try leafTexture(load);needles=try cedarTexture(load)
        for name in ["forest_ground_04","wood_table_001","rocky_terrain_02","grass_path_2"] {
            for type in ["diff","nor_gl","arm"] {
                let path=url.appendingPathComponent(name+"_"+type+"_1k.jpg")
                maps.append(try load.newTexture(URL:path,options:[.SRGB:false,.generateMipmaps:true]))
            }
        }
        let m=Mesh(); m.terrain(); m.nature()
        worldBatch=Batch(m,d)
        let water=Mesh()
        water.quad(V(-4,0,-34),V(-4,0,34),V(4,0,34),V(4,0,-34),up,8)
        river=Batch(water,d)
        shade=texture(4096,4096,.depth32Float)
    }
    func texture(_ w:Int,_ h:Int,_ format:MTLPixelFormat)->MTLTexture {
        let desc=MTLTextureDescriptor.texture2DDescriptor(pixelFormat:format,width:w,height:h,mipmapped:false)
        desc.storageMode = .private; desc.usage=[.renderTarget,.shaderRead]
        return device.makeTexture(descriptor:desc)!
    }
    func draw(_ world:World,_ output:MTLTexture)->MTLCommandBuffer {
        let w=output.width,h=output.height
        if color?.width != w || color?.height != h {
            color=texture(w,h,.rgba16Float); depth=texture(w,h,.depth32Float)
            ref=texture(w/2,h/2,.rgba16Float); refDepth=texture(w/2,h/2,.depth32Float)
        }
        var batches=[worldBatch]
        for j in world.lots.indices {
            let lot=world.lots[j]
            if tiles[j]?.0 != lot.key {
                let mesh=Mesh(); mesh.plot(j,lot)
                tiles[j]=(lot.key,Batch(mesh,device))
            }
            batches.append(tiles[j]!.1)
        }
        if road?.0 != world.era && world.era>0 {
            let roads=Mesh(); roads.streets(world.era)
            road=(world.era,Batch(roads,device))
        }
        if let road,world.era>0 { batches.append(road.1) }
        let dynamic=Mesh()
        blast=dynamic.effects(world,fraction,camera.eye)
        dynamic.life(world,fraction,camera.eye)
        if !dynamic.i.isEmpty { batches.append(Batch(dynamic,device)) }
        let a=(world.hour-6)*tau/24, altitude=sin(a)
        let sun=normalize(V(-cos(a),max(0.11,altitude),0.48))
        let light=M(diagonal:F(1/39,1/39,-1/150,1))*look(sun*72,.zero)
        let proj=camera.vp(Float(w)/Float(h)), vp=proj*look(camera.eye,camera.center)
        let mirror=vp*M(diagonal:F(1,-1,1,1))
        matrix=vp
        var u=Uniforms(vp:mirror,light:light,mirror:mirror,inv:mirror.inverse,eye:F(camera.eye*V(1,-1,1),-1),
                       sun:F(sun,smooth(-0.16,0.22,altitude)),time:F(world.seconds+(fraction-1)*0.1,world.rain ? 1:0,altitude,world.hour),
                       screen:F(Float(w),Float(h),camera.radius,Float(world.era)),blast:blast,preview:preview)
        let cmd=queue.makeCommandBuffer()!
        func encoder(_ target:MTLTexture?,_ z:MTLTexture?)->MTLRenderCommandEncoder {
            let p=MTLRenderPassDescriptor()
            if let target {
                p.colorAttachments[0].texture=target
                p.colorAttachments[0].loadAction = .dontCare; p.colorAttachments[0].storeAction = .store
            }
            if let z {
                p.depthAttachment.texture=z; p.depthAttachment.loadAction = .clear; p.depthAttachment.storeAction = .store
            }
            let e=cmd.makeRenderCommandEncoder(descriptor:p)!
            e.setVertexBytes(&u,length:MemoryLayout<Uniforms>.stride,index:1)
            e.setFragmentBytes(&u,length:MemoryLayout<Uniforms>.stride,index:1)
            return e
        }
        let s=encoder(nil,shade)
        s.setRenderPipelineState(shadow); s.setDepthStencilState(less)
        s.setFragmentTexture(leaves,index:14);s.setFragmentTexture(needles,index:15)
        s.setDepthBias(0.00001,slopeScale:1.5,clamp:0.001)
        for batch in batches { batch.draw(s) }
        s.endEncoding()
        for main in [false,true] {
            if main { u.vp=vp; u.inv=vp.inverse; u.eye=F(camera.eye,1) }
            let e=encoder(main ? color:ref,main ? depth:refDepth)
            e.setRenderPipelineState(sky)
            e.drawPrimitives(type:.triangle,vertexStart:0,vertexCount:3)
            e.setDepthStencilState(less); e.setRenderPipelineState(scene)
            e.setFragmentTexture(leaves,index:14);e.setFragmentTexture(needles,index:15)
            e.setFragmentTexture(shade,index:0)
            e.setFragmentTextures(maps,range:1..<13)
            e.setFragmentTexture(main ? ref:maps[0],index:13)
            for batch in batches { batch.draw(e) }
            if main { river.draw(e) }
            e.endEncoding()
        }
        let e=encoder(output,nil)
        e.setRenderPipelineState(post)
        e.setFragmentTexture(color,index:0); e.setFragmentTexture(depth,index:1)
        e.drawPrimitives(type:.triangle,vertexStart:0,vertexCount:3)
        e.endEncoding()
        return cmd
    }
}
