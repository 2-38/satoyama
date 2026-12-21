import Foundation
import MetalKit
import simd

// The coarse 20 cm grid remains authoritative at the perimeter, in
// reflections and in distant views. Subdivision only replaces a rectangle
// in that same index buffer, leaving all props and parcels in place.
struct SoilGrid {
    let vertex,index:Int
    let coast:Bool
    static let radius=180
    static let side=2*radius
    static let pitch:Float=0.2
}
struct SoilWindow {
    let first:Int,limit:Int,width:Int
    var stride:Int {SoilGrid.side*6}
    // A draw range can start or end partway through a terrain row.
    // Suppress only indices already covered by the post-tessellation pass.
    func remaining(_ range:Range<Int>,_ issue:(Range<Int>)->Void) {
        let end=range.upperBound
        if range.lowerBound>=limit || end<=first {issue(range);return}
        var j=range.lowerBound
        var row=first+max(0,(j-first)/stride)*stride
        while row<limit && row<end {
            if row>j {issue(j..<row)}
            j=max(j,row+width)
            if j>=end {return}
            row+=stride
        }
        if j<end {issue(j..<end)}
    }
}

final class Topsoil {
    let ridges:[MTLTexture]
    private let pipeline,atCave,shadow:MTLRenderPipelineState?
    #if DETAIL_STUDY
    var disabled=false,all=false,flat=false
    var inspect=false
    var summary=(patches:0,original:0,estimated:0,maximum:0)
    #endif
    init(_ device:MTLDevice,_ lib:MTLLibrary,_ assets:URL) throws {
        let loader=MTKTextureLoader(device:device)
        ridges=try ["forest_ground_04","grass_path_2","stony_dirt_path"].map { name in
            let path=assets.appendingPathComponent(name+"_disp_2k.jpg")
            #if MOBILE
            return try loader.newTexture(cgImage:SurfaceBank.image(path,size:768),options:[.SRGB:false,.generateMipmaps:true])
            #else
            return try loader.newTexture(URL:path,options:[.SRGB:false,.generateMipmaps:true])
            #endif
        }
        #if targetEnvironment(simulator)
        // Simulator has no hardware tessellator. Keep the continuous original grid.
        pipeline=nil;atCave=nil;shadow=nil
        #else
        let desc=MTLRenderPipelineDescriptor()
        let constants=MTLFunctionConstantValues()
        var figures=false
        constants.setConstantValue(&figures,type:.bool,index:0)
        // Only the small number of cells overlapping the cave need to discard.
        var kind:Int32=1
        constants.setConstantValue(&kind,type:.int,index:1)
        desc.vertexFunction=lib.makeFunction(name:"soilVS")
        desc.fragmentFunction=try lib.makeFunction(name:"sceneFS",constantValues:constants)
        desc.colorAttachments[0].pixelFormat = .rgba16Float
        desc.depthAttachmentPixelFormat = .depth32Float
        desc.tessellationPartitionMode = .fractionalOdd
        desc.tessellationFactorFormat = .half
        desc.tessellationControlPointIndexType = .none
        desc.tessellationFactorStepFunction = .perPatch
        desc.isTessellationFactorScaleEnabled=false
        desc.tessellationOutputWindingOrder = .clockwise
        // Metal requires an even ceiling for fractional partitioning.
        // Individual patch edges below use odd segments up to 63.
        desc.maxTessellationFactor=64
        pipeline=try device.makeRenderPipelineState(descriptor:desc)
        // soilVS emits only material 1. Reuse the clipped soil
        // specialization for the cave as well as the flat grid.
        kind = -3
        constants.setConstantValue(&kind,type:.int,index:1)
        desc.fragmentFunction=try lib.makeFunction(name:"sceneFS",constantValues:constants)
        atCave=try device.makeRenderPipelineState(descriptor:desc)
        // A hollow below the old grid used to fall into the shadow of
        // the surface that preceded it. Cast from the same relief instead.
        desc.fragmentFunction=nil
        desc.colorAttachments[0].pixelFormat = .invalid
        shadow=try device.makeRenderPipelineState(descriptor:desc)
        #endif
    }

    // Both sides of each edge evaluate the exact same integer half-cell.
    // Fractional odd spacing brings the outer ring back to the original
    // four corners. The footprint of a single grain sets the upper limit.
    func encode(_ encoder:MTLRenderCommandEncoder,_ batch:Batch,_ u:inout Uniforms,_ view:ViewCone,
                _ mask:MTLTexture,caster:NearSun?=nil,keep:Bool=false)->SoilWindow? {
        #if DETAIL_STUDY
        summary=(0,0,0,0)
        if disabled {return nil}
        let cull = caster != nil ? !keep:!all
        #else
        let cull=true
        #endif
        guard let pipeline,let atCave,let shadow,let grid=batch.groundGrid,u.cave.x==0 else {return nil}
        // The near sun pass runs before the mirrors. Uniforms may still
        // describe a reflected eye here, while the displacement mip and
        // tessellation factors must both match the primary camera.
        let eye=view.eye
        let d=SoilGrid.pitch,half=SoilGrid.radius
        let radius=8
        guard abs(eye.x)<45,abs(eye.z)<45,abs(eye.y-0.56)<Float(radius) else {return nil}
        let margin=radius*5+2
        let x=Int(floor(eye.x/d))+half,z=Int(floor(eye.z/d))+half
        let x0=max(1,x-margin),x1=min(2*half-1,x+margin+1)
        let z0=max(1,z-margin),z1=min(2*half-1,z+margin+1)
        let nx=x1-x0,nz=z1-z0
        guard nx>0,nz>0 else {return nil}
        let word=MemoryLayout<UInt16>.stride
        guard let factors=encoder.device.makeBuffer(length:nx*nz*6*word,options:.storageModeShared) else {return nil}
        let data=factors.contents().bindMemory(to:UInt16.self,capacity:nx*nz*6)
        let stride=2*half+1
        let coarse=batch.verts.contents().bindMemory(to:Vertex.self,capacity:batch.verts.length/MemoryLayout<Vertex>.stride)
        let texels=view.scale*d/17.5
        let pitch:Float=0.5*d
        let datum:Float=grid.coast ? 0.56*(1-smooth(30.7,32.75,-eye.z)):0.56
        let above=(eye.y-datum)*(eye.y-datum)
        func factor(_ x:Int,_ z:Int)->Float {
            if abs(x)==2*(half-1) || abs(z)==2*(half-1) {return 1}
            let a=Float(x)*pitch-eye.x,b=Float(z)*pitch-eye.z
            let distance=sqrt(a*a+b*b+above)
            let level=min(63,texels/max(0.24,distance))
            return 1+max(0,level-1)*(1-smooth(4.8,7.64,distance))
        }
        for row in 0..<nz {
            let origin=grid.vertex+(z0+row)*stride+x0
            let h=2*(z0+row-half)
            for col in 0..<nx {
                let j=(col+row*nx)*6
                let v=origin+col
                let diagonal=coarse[v+stride+1].p.xyz-coarse[v].p.xyz
                let centerY=coarse[v].p.y+0.5*diagonal.y
                let span=max(abs(coarse[v+1].p.y-centerY),abs(coarse[v+stride].p.y-centerY))
                let r=0.17+max(span,abs(diagonal.y)*0.5)
                let delta=coarse[v].p.xyz+0.5*diagonal-eye
                let visible:Bool
                if let caster {
                    // Preserve casting land outside the camera frustum,
                    // including the full possible displacement of a patch.
                    visible=caster.sees(eye+delta,r+0.026)
                } else {visible=view.sees(delta,dot(delta,view.direction),r)}
                if cull && !visible {
                    for i in 0..<6 {data[j+i]=0}
                    continue
                }
                let w=2*(x0+col-half)
                let left=factor(w,h+1),right=factor(w+2,h+1)
                let top=factor(w+1,h),bottom=factor(w+1,h+2)
                let inner=max(max(left,right),max(top,bottom))
                data[j]=Float16(left).bitPattern
                data[j+1]=Float16(top).bitPattern
                data[j+2]=Float16(right).bitPattern
                data[j+3]=Float16(bottom).bitPattern
                data[j+4]=Float16(inner).bitPattern
                data[j+5]=data[j+4]
                #if DETAIL_STUDY
                if inspect {
                    func odd(_ offset:Int)->Int {Int(ceil(Float(Float16(bitPattern:data[j+offset]))))|1}
                    let n=odd(4)
                    let edges=odd(0)+odd(1)+odd(2)+odd(3)
                    summary.patches+=1;summary.original+=2
                    summary.estimated+=2*(n-1)*(n-1)+edges-2
                    summary.maximum=max(summary.maximum,n)
                }
                #endif
            }
        }
        var sizes=SIMD4<UInt32>(UInt32(grid.vertex+x0+z0*stride),UInt32(nx),UInt32(stride),grid.coast ? 1:0)
        #if DETAIL_STUDY
        if flat {sizes.w |= 2}
        #endif
        let nearCave=x1>=half+148 && x0<=half+162 && z1>=half+28 && z0<=half+42
        if caster != nil {sizes.w |= 4}
        encoder.setRenderPipelineState(caster != nil ? shadow:nearCave ? atCave:pipeline)
        encoder.setVertexBuffer(batch.verts,offset:0,index:0)
        var surface=u
        surface.eye=F(eye,1)
        encoder.setVertexBytes(&surface,length:MemoryLayout<Uniforms>.stride,index:1)
        encoder.setVertexBytes(&sizes,length:MemoryLayout<SIMD4<UInt32>>.stride,index:3)
        encoder.setVertexTextures(ridges,range:0..<3)
        encoder.setVertexTexture(mask,index:3)
        encoder.setTessellationFactorBuffer(factors,offset:0,instanceStride:0)
        encoder.drawPatches(numberOfPatchControlPoints:4,patchStart:0,patchCount:nx*nz,
                            patchIndexBuffer:nil,patchIndexBufferOffset:0,instanceCount:1,baseInstance:0)
        let first=grid.index+6*(x0+z0*SoilGrid.side)
        return SoilWindow(first:first,limit:first+6*SoilGrid.side*nz,width:nx*6)
    }
}
