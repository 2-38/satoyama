import Foundation
import simd
import Metal

// A patch points back into the animated index buffer, never into another
// frame's vertices. UVs/barycentrics stay fixed as the bones move.
struct Pelt {
    let start,faces:Int
    let root:F
    let direction:F
    let kind:Int
}
extension Mesh {
    func pelt(_ first:Int,_ type:String,_ size:Float,_ tail:Bool=false) {
        guard strands,i.count>first else {return}
        let kind=type=="dog" ? 0:type=="cat" ? 1:type=="fox" ? 2:type=="hare" ? 3:4
        pelts.append(Pelt(start:first,faces:(i.count-first)/3,root:F(base,size),
                          direction:F(forward,tail ? 1:0),kind:kind))
    }
}
final class Groom {
    let pipeline:MTLRenderPipelineState
    let scratch:MTLBuffer
    #if DETAIL_STUDY
    var measure=false
    #endif
    init(_ device:MTLDevice,_ library:MTLLibrary) throws {
        let desc=MTLMeshRenderPipelineDescriptor()
        desc.meshFunction=library.makeFunction(name:"coatMS")
        desc.fragmentFunction=library.makeFunction(name:"coatFS")
        desc.colorAttachments[0].pixelFormat = .rgba16Float
        desc.depthAttachmentPixelFormat = .depth32Float
        desc.maxTotalThreadsPerMeshThreadgroup=16
        guard let b=device.makeBuffer(length:256,options:.storageModeShared) else {throw CocoaError(.coderValueNotFound)}
        scratch=b
        pipeline=try device.makeRenderPipelineState(descriptor:desc,options:[]).0
    }
    func encode(_ e:MTLRenderCommandEncoder,_ batches:[Batch],_ u:inout Uniforms,_ view:ViewCone) {
        var bound=false
        var meter:Float=0
        #if DETAIL_STUDY
        if measure {
            meter=1
            memset(scratch.contents(),0,256)
        }
        #endif
        for batch in batches where !batch.pelts.isEmpty {
            for patch in batch.pelts {
                let size=patch.root.w
                let v=patch.root.xyz+up*size*0.38-view.eye
                let radius=size*1.16
                let z=dot(v,view.direction)
                if !view.sees(v,z,radius) {continue}
                let span=view.scale*size/max(0.1,length(v)-radius)
                if span<278 {continue}
                if !bound {
                    e.setRenderPipelineState(pipeline)
                    e.setMeshBytes(&u,length:MemoryLayout<Uniforms>.stride,index:1)
                    e.setMeshBuffer(scratch,offset:0,index:4)
                    bound=true
                }
                e.setMeshBuffer(batch.verts,offset:0,index:0)
                e.setMeshBuffer(batch.indices,offset:patch.start*4,index:2)
                let layers=span<910 ? 1:span<1610 ? 2:3
                let data=[patch.root,patch.direction,F(Float(patch.kind),meter,0,0)]
                data.withUnsafeBytes{b in e.setMeshBytes(b.baseAddress!,length:b.count,index:3)}
                e.drawMeshThreadgroups(MTLSize(width:patch.faces,height:layers,depth:1),
                    threadsPerObjectThreadgroup:MTLSize(width:1,height:1,depth:1),
                    threadsPerMeshThreadgroup:MTLSize(width:16,height:1,depth:1))
            }
        }
    }
}
