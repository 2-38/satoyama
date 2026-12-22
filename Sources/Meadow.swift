import Foundation
import Metal
import simd

// A 20 cm cell has at most 32 plant centres. The object stage removes
// empty cells, then shares one measured root between the leaves of a plant.
// Neither camera motion nor the age of a parcel changes the seeds.
final class Meadow {
    private let blades,cast:MTLRenderPipelineState
    let meter:MTLBuffer
    #if DETAIL_STUDY
    var disabled=false,inspect=false,untouched=false
    #endif
    init(_ d:MTLDevice,_ library:MTLLibrary) throws {
        let desc=MTLMeshRenderPipelineDescriptor()
        desc.objectFunction=library.makeFunction(name:"seedOS")
        desc.meshFunction=library.makeFunction(name:"grassMS")
        desc.fragmentFunction=library.makeFunction(name:"grassFS")
        desc.colorAttachments[0].pixelFormat = .rgba16Float
        desc.depthAttachmentPixelFormat = .depth32Float
        desc.maxTotalThreadsPerObjectThreadgroup=32
        desc.maxTotalThreadsPerMeshThreadgroup=16
        desc.maxTotalThreadgroupsPerMeshGrid=32
        // 32 records, each with three float4 and a uint4.
        desc.payloadMemoryLength=32*64
        guard let buffer=d.makeBuffer(length:8*4,options:.storageModeShared) else {throw CocoaError(.coderValueNotFound)}
        meter=buffer
        blades=try d.makeRenderPipelineState(descriptor:desc,options:[]).0
        desc.fragmentFunction=nil
        desc.colorAttachments[0].pixelFormat = .invalid
        cast=try d.makeRenderPipelineState(descriptor:desc,options:[]).0
    }

    // Remove grass at the current footprints of the plots and roads.
    // Keep dirt paths in the shader, where we have their subcell margins.
    static func buildings(_ w:World,_ plan:Paving.Plan?,_ eye:V)->[F] {
        var sites=[F.zero]
        func reserve(_ p:P,_ hw:Float,_ hd:Float) {
            if abs(p.x-eye.x)>hw+7 || abs(p.y-eye.z)>hd+7 {return}
            sites.append(F(p.x,p.y,hw,hd))
        }
        if w.hasBridge {reserve(.zero,3.39,1.25)}
        if w.era>=3 {
            for s in plan?.parts ?? Paving.slabs where !s.stripe {
                reserve(P(s.center.x,s.center.z),s.size.x*0.5,s.size.z*0.5)
            }
        }
        for j in w.lots.indices {
            let lot=w.lots[j]
            if lot.key != 0 {
                let farm=(lot.work>0 ? lot.plan:lot.use) == .farm
                reserve(w.site(j),farm ? 3.74:3.39,farm ? 3.56:2.92)
            } else if w.season?.camp==j && w.season?.settled==nil {
                reserve(w.site(j),1.68,1.61)
            }
        }
        for crater in w.impactCraters ?? [] {
            let radius = crater.radius * 0.96
            if abs(crater.center.x-eye.x)<=radius+7, abs(crater.center.y-eye.z)<=radius+7 {
                sites.append(F(crater.center.x,crater.center.y,radius,-1))
            }
        }
        sites[0].x=Float(sites.count-1)
        return sites
    }

    func draw(_ e:MTLRenderCommandEncoder,_ batch:Batch,_ w:World,_ plan:Paving.Plan?,
              _ u:inout Uniforms,_ ridges:[MTLTexture],_ mask:MTLTexture,_ contacts:[F],shadow:Bool=false) {
        #if DETAIL_STUDY
        if disabled {return}
        #endif
        guard let soil=batch.groundGrid,u.cave.x==0,u.dive.x==0,
              abs(u.eye.y-0.56)<7.8,abs(u.eye.x)<43,abs(u.eye.z)<43 else {return}
        let d=SoilGrid.pitch,r=SoilGrid.radius,side=2*r+1
        let i=Int(floor(u.eye.x/d))+r,j=Int(floor(u.eye.z/d))+r
        let x=max(1,i-34),z=max(1,j-34)
        let width=min(2*r-1,i+35)-x,height=min(2*r-1,j+35)-z
        guard width>0,height>0 else {return}
        var range=SIMD4<UInt32>(UInt32(soil.vertex+x+z*side),UInt32(width),UInt32(side),soil.coast ? 1:0)
        var sites=Self.buildings(w,plan,u.eye.xyz)
        #if DETAIL_STUDY
        sites[0].y=inspect && !shadow ? 1:0
        sites[0].z=untouched ? 1:0
        #endif
        sites[0].w=shadow ? 1:0
        e.setRenderPipelineState(shadow ? cast:blades)
        e.setObjectBuffer(batch.verts,offset:0,index:0)
        e.setObjectBytes(&u,length:MemoryLayout<Uniforms>.stride,index:1)
        e.setObjectBytes(&range,length:MemoryLayout<SIMD4<UInt32>>.stride,index:2)
        sites.withUnsafeBytes{e.setObjectBytes($0.baseAddress!,length:$0.count,index:3)}
        contacts.withUnsafeBytes{e.setObjectBytes($0.baseAddress!,length:$0.count,index:4)}
        e.setObjectBuffer(meter,offset:0,index:5)
        for (j,ridge) in ridges.enumerated() {e.setObjectTexture(ridge,index:j)}
        e.setObjectTexture(mask,index:3)
        e.setMeshBytes(&u,length:MemoryLayout<Uniforms>.stride,index:1)
        e.drawMeshThreadgroups(MTLSize(width:width*height,height:3,depth:1),
                               threadsPerObjectThreadgroup:MTLSize(width:32,height:1,depth:1),
                               threadsPerMeshThreadgroup:MTLSize(width:16,height:1,depth:1))
    }
}
