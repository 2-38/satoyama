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
        let kind=type=="dog" ? 0:type=="cat" ? 1:type=="fox" ? 2:type=="hare" ? 3:type=="bat" ? 8:type=="down" ? 9:type=="sika" ? 10:4
        pelts.append(Pelt(start:first,faces:(i.count-first)/3,root:F(base,size),
                          direction:F(forward,tail ? 1:0),kind:kind))
    }
}
// Keep the broad colour in vertex RGB at every distance. Only the
// offset of the fine skin pattern travels with the relief draw. A face
// and its neck get one chart, independent of camera, pose and age.
struct Complexion {
    let tint:V
    let key:Float
    var patch:F {F(tint,key)}
    init(_ source:Inheritance?) {
        guard let g=source else {tint=V(repeating:1);key=0;return}
        let light=max(-0.264,min(0.132,-0.025-0.213*(g[3]-0.5)-0.18*(g[1]-0.5)))
        let rose=0.073*(g[0]-0.5)+0.047*(g[2]-0.5)
        let gold=0.093*(g[4]-0.5)
        let ground=V(0.973,0.971,0.988)+V(0.89,1,1.14)*light
        tint=ground+V(0.52,-0.53,-0.32)*rose+V(0.23,0.14,-1)*gold
        // Same two copies in either order. Don't consume the world
        // generator or mix in the three behavioural loci.
        var state:UInt32=0x811C9DC5
        for i in 0..<5 {
            let a=g.genes[2*i].bitPattern,b=g.genes[2*i+1].bitPattern
            state=(state ^ min(a,b)) &* 0x01000193
            state=(state ^ max(a,b)) &* 0x01000193
        }
        key=Float((state ^ (state>>16)) & 1023)
    }
}
// A closed surface uses a common step on both sides of every edge.
// The position buffer already includes age, expression and head pose.
struct Relief {
    let range:Range<Int>
    let center:V
    let width:Float
    let guideStart,guideCount:Int
    let roots:Range<Int>
    var kind:Int=31
    var scale:Float=1
    var whiskers:Float=0
    var cilia:Range<Int>=0..<0
    var colour:F=F(1,1,1,0)
}
final class Groom {
    static let counters=72 // Packing at 60, sika at 64, facial down at 68.
    let pipeline,locksPipeline:MTLRenderPipelineState
    let portrait:MTLRenderPipelineState?
    let cornea:MTLRenderPipelineState?
    let hands:MTLRenderPipelineState?
    let fabric:MTLRenderPipelineState?
    let brows:MTLRenderPipelineState?
    private let strands:MTLRenderPipelineState?
    let peaches:MTLRenderPipelineState?
    let overSkin:MTLDepthStencilState
    let scratch:MTLBuffer
    #if DETAIL_STUDY
    var measure=false
    var replaced=0
    var ribbonCount=0
    #endif
    init(_ device:MTLDevice,_ library:MTLLibrary) throws {
        var desc=MTLMeshRenderPipelineDescriptor()
        desc.objectFunction=library.makeFunction(name:"combOS")
        // Rounded up to a multiple of 16 from 32 prefix sums and two offsets.
        desc.payloadMemoryLength=144
        desc.maxTotalThreadsPerObjectThreadgroup=32
        desc.maxTotalThreadgroupsPerMeshGrid=32
        desc.meshFunction=library.makeFunction(name:"coatMS")
        desc.fragmentFunction=library.makeFunction(name:"coatFS")
        desc.colorAttachments[0].pixelFormat = .rgba16Float
        desc.depthAttachmentPixelFormat = .depth32Float
        desc.maxTotalThreadsPerMeshThreadgroup=16
        guard let b=device.makeBuffer(length:Self.counters*4,options:.storageModeShared) else {throw CocoaError(.coderValueNotFound)}
        scratch=b
        pipeline=try device.makeRenderPipelineState(descriptor:desc,options:[]).0
        desc.meshFunction=library.makeFunction(name:"locksMS")
        locksPipeline=try device.makeRenderPipelineState(descriptor:desc,options:[]).0
        // The object and mesh scans each run in a single SIMD group.
        guard pipeline.objectThreadExecutionWidth>=32,pipeline.meshThreadExecutionWidth>=16,
              locksPipeline.objectThreadExecutionWidth>=32,locksPipeline.meshThreadExecutionWidth>=16 else {
            throw CocoaError(.featureUnsupported)
        }
        desc=MTLMeshRenderPipelineDescriptor()
        desc.colorAttachments[0].pixelFormat = .rgba16Float
        desc.depthAttachmentPixelFormat = .depth32Float
        let constants=MTLFunctionConstantValues()
        var figures=true
        constants.setConstantValue(&figures,type:.bool,index:0)
        var kind:Int32=31
        constants.setConstantValue(&kind,type:.int,index:1)
        desc.maxTotalThreadsPerMeshThreadgroup=32
        desc.meshFunction=library.makeFunction(name:"portraitMS")
        desc.fragmentFunction=try? library.makeFunction(name:"sceneFS",constantValues:constants)
        if desc.meshFunction != nil,desc.fragmentFunction != nil {
            #if DETAIL_STUDY
            portrait=try device.makeRenderPipelineState(descriptor:desc,options:[]).0
            #else
            portrait=try? device.makeRenderPipelineState(descriptor:desc,options:[]).0
            #endif
        } else {portrait=nil}
        kind=30
        constants.setConstantValue(&kind,type:.int,index:1)
        desc.fragmentFunction=try? library.makeFunction(name:"sceneFS",constantValues:constants)
        if desc.meshFunction != nil,desc.fragmentFunction != nil {
            #if DETAIL_STUDY
            cornea=try device.makeRenderPipelineState(descriptor:desc,options:[]).0
            #else
            cornea=try? device.makeRenderPipelineState(descriptor:desc,options:[]).0
            #endif
        } else {cornea=nil}
        kind=118
        constants.setConstantValue(&kind,type:.int,index:1)
        desc.fragmentFunction=try? library.makeFunction(name:"sceneFS",constantValues:constants)
        if desc.meshFunction != nil,desc.fragmentFunction != nil {
            #if DETAIL_STUDY
            hands=try device.makeRenderPipelineState(descriptor:desc,options:[]).0
            #else
            hands=try? device.makeRenderPipelineState(descriptor:desc,options:[]).0
            #endif
        } else {hands=nil}
        kind=33
        constants.setConstantValue(&kind,type:.int,index:1)
        desc.fragmentFunction=try? library.makeFunction(name:"sceneFS",constantValues:constants)
        if desc.meshFunction != nil,desc.fragmentFunction != nil {
            #if DETAIL_STUDY
            fabric=try device.makeRenderPipelineState(descriptor:desc,options:[]).0
            #else
            fabric=try? device.makeRenderPipelineState(descriptor:desc,options:[]).0
            #endif
        } else {fabric=nil}
        let depth=MTLDepthStencilDescriptor()
        depth.depthCompareFunction = .less
        depth.isDepthWriteEnabled=false
        guard let state=device.makeDepthStencilState(descriptor:depth) else {throw CocoaError(.coderValueNotFound)}
        overSkin=state
        // Preserve the HDR surface tag for the downstream lens filter.
        // Every ribbon blends in the same order as the source guides.
        let ink=desc.colorAttachments[0]!
        ink.isBlendingEnabled=true
        ink.sourceRGBBlendFactor = .sourceAlpha
        ink.destinationRGBBlendFactor = .oneMinusSourceAlpha
        ink.writeMask = [.red,.green,.blue]
        desc.fragmentFunction=library.makeFunction(name:"ribbonFS")
        desc.maxTotalThreadsPerMeshThreadgroup=16
        desc.meshFunction=library.makeFunction(name:"lashMS")
        if desc.meshFunction != nil,desc.fragmentFunction != nil {
            #if DETAIL_STUDY
            brows=try device.makeRenderPipelineState(descriptor:desc,options:[]).0
            #else
            brows=try? device.makeRenderPipelineState(descriptor:desc,options:[]).0
            #endif
        } else {brows=nil}
        // The far scene has no knowledge of fine hair. Near portraits
        // keep a premultiplied layer for compositing after the lens.
        // Preserve HDR values and linear-light alpha at subpixel widths.
        desc.depthAttachmentPixelFormat = .invalid
        desc.fragmentFunction=library.makeFunction(name:"fringeFS")
        desc.colorAttachments[1].pixelFormat = .bgra8Unorm
        desc.colorAttachments[1].writeMask = []
        ink.writeMask = .all
        ink.sourceAlphaBlendFactor = .one
        ink.destinationAlphaBlendFactor = .oneMinusSourceAlpha
        if brows != nil,desc.fragmentFunction != nil {
            #if DETAIL_STUDY
            strands=try device.makeRenderPipelineState(descriptor:desc,options:[]).0
            #else
            strands=try? device.makeRenderPipelineState(descriptor:desc,options:[]).0
            #endif
        } else {strands=nil}
        desc.depthAttachmentPixelFormat = .depth32Float
        desc.colorAttachments[1].pixelFormat = .invalid
        ink.writeMask = [.red,.green,.blue]
        desc.meshFunction=library.makeFunction(name:"peachMS")
        desc.fragmentFunction=library.makeFunction(name:"peachFS")
        if desc.meshFunction != nil,desc.fragmentFunction != nil {
            #if DETAIL_STUDY
            let layers=try device.makeRenderPipelineState(descriptor:desc,options:[]).0
            #else
            let layers=try? device.makeRenderPipelineState(descriptor:desc,options:[]).0
            #endif
            peaches=layers
        } else {peaches=nil}
    }
    var recording:Float {
        #if DETAIL_STUDY
        return measure ? 1:0
        #else
        return 0
        #endif
    }
    func startFrame() {
        #if DETAIL_STUDY
        replaced=0
        ribbonCount=0
        if measure {memset(scratch.contents(),0,Self.counters*4)}
        #endif
    }
    func faces(_ e:MTLRenderCommandEncoder,_ batch:Batch,_ u:inout Uniforms,_ view:ViewCone,_ usual:MTLRenderPipelineState) {
        guard u.cave.x != 1,let portrait else {batch.draw(e);return}
        var index=0
        for patch in batch.patches {
            let delta=patch.center-view.eye
            guard view.sees(delta,dot(delta,view.direction),patch.width) else {continue}
            let span=patch.width*view.scale/max(0.068,length(delta)-patch.width*0.27)
            if span<168 {continue}
            let fingers=patch.kind==118,cloth=patch.kind==33,eye=patch.kind==30
            guard let program=cloth ? fabric:fingers ? hands:eye ? cornea:portrait else {continue}
            let resolution=cloth ? 0.55*patch.scale*view.scale/max(0.14,length(delta)-0.24*patch.width):span
            if resolution < (cloth ? 281:168) {continue}
            var steps=min(15,max(2,Int(resolution/(cloth ? 106:fingers ? 63:73))))
            var slices=1
            if patch.kind==31 && span>1640 {
                // The head and throat share a ring. Use the same lattice
                // across both draws, including the shorter edges.
                // Each group still fits 136 vertices and 225 triangles.
                let factor=span>3010 ? 3:2
                steps=15*factor
                slices=factor*factor
            }
            batch.draw(e,index..<patch.range.lowerBound)
            e.setRenderPipelineState(program)
            e.setMeshBuffer(batch.verts,offset:0,index:0)
            e.setMeshBytes(&u,length:MemoryLayout<Uniforms>.stride,index:1)
            e.setMeshBuffer(batch.indices,offset:patch.range.lowerBound*4,index:2)
            let tag=cloth ? 4+patch.scale:fingers ? -patch.width/0.177:eye ? -4-patch.scale:patch.width/0.22
            let blend=cloth ? smooth(281,636,resolution):smooth(168,442,span)
            let neck=patch.kind==31 && patch.guideStart==0
            var data=F(Float(steps),blend,tag,neck ? 2*recording:recording)
            e.setMeshBytes(&data,length:MemoryLayout<F>.stride,index:3)
            e.setMeshBuffer(scratch,offset:0,index:4)
            var colour=patch.colour
            e.setMeshBytes(&colour,length:MemoryLayout<F>.stride,index:5)
            e.drawMeshThreadgroups(MTLSize(width:patch.range.count/3,height:slices,depth:1),
                threadsPerObjectThreadgroup:MTLSize(width:1,height:1,depth:1),
                threadsPerMeshThreadgroup:MTLSize(width:32,height:1,depth:1))
            index=patch.range.upperBound
            // Both CC0 eyelid assets use 263 brow and 231 lash guides.
            // A future asset with another topology keeps its base mesh.
            if span>306,patch.guideCount==8892*3,brows != nil { index+=patch.guideCount }
            #if DETAIL_STUDY
            replaced+=(index-patch.range.lowerBound)/3
            #endif
            e.setRenderPipelineState(usual)
        }
        batch.draw(e,index..<batch.count)
    }
    // Resolve subpixel fibres after the cornea, any opaque occluders,
    // and the water behind them. Do not let a nearly transparent fragment
    // block its neighbours or set the lens' circle of confusion.
    @discardableResult
    func lashes(_ e:MTLRenderCommandEncoder,_ batches:[Batch],_ u:inout Uniforms,_ view:ViewCone,
                separate:Bool,foreground:Bool=false)->Bool {
        guard u.cave.x != 1,portrait != nil,let brows=foreground ? strands:brows else {return false}
        var deferred=false
        var bound=false
        for batch in batches where !batch.patches.isEmpty {
            for patch in batch.patches where patch.guideCount==8892*3 {
                let delta=patch.center-view.eye
                let span=patch.width*view.scale/max(0.068,length(delta)-patch.width*0.27)
                guard span>306,view.sees(delta,dot(delta,view.direction),patch.width) else {continue}
                if !bound {
                    if !foreground {e.setDepthStencilState(overSkin)}
                    e.setRenderPipelineState(brows)
                    e.setMeshBytes(&u,length:MemoryLayout<Uniforms>.stride,index:1)
                    e.setMeshBuffer(scratch,offset:0,index:4)
                    bound=true
                }
                if !foreground,span>584,let peaches,peaches.meshThreadExecutionWidth>=16 {
                    e.setRenderPipelineState(peaches)
                    e.setMeshBuffer(batch.verts,offset:0,index:0)
                    e.setMeshBuffer(batch.indices,offset:patch.range.lowerBound*4,index:2)
                    var growth=F(patch.width/0.22,span,patch.whiskers,recording)
                    e.setMeshBytes(&growth,length:MemoryLayout<F>.stride,index:3)
                    e.drawMeshThreadgroups(MTLSize(width:patch.range.count/3,height:1,depth:1),
                        threadsPerObjectThreadgroup:MTLSize(width:1,height:1,depth:1),
                        threadsPerMeshThreadgroup:MTLSize(width:16,height:1,depth:1))
                    e.setRenderPipelineState(brows)
                }
                // Distant heads belong with the scenery. Split only
                // focused fibres, leaving the peach fuzz on the skin.
                let sharp=separate && u.lens.y>0 && u.dive.x<=0 && strands != nil &&
                    dot(delta,view.direction)<u.lens.z+0.046
                if sharp != foreground {
                    if sharp {deferred=true}
                    continue
                }
                e.setMeshBuffer(batch.verts,offset:patch.guideStart*MemoryLayout<Vertex>.stride,index:0)
                let relative=patch.roots.lowerBound-patch.guideStart
                let bundles=patch.roots.count/14
                let hairs=min(27,max(2,Int(span/85)))
                // Send the exact fan-out used by this dispatch. The shader
                // must not recover an array index by rounding projected size.
                var strand=F(patch.width/0.22,span,Float(relative),recording>0 ? Float(hairs):-Float(hairs))
                e.setMeshBytes(&strand,length:MemoryLayout<F>.stride,index:3)
                // A close-up may need 86,340 groups. One wide draw
                // lost the entire fan (including the lashes) on M4 Max.
                // Split the draw without changing order, roots or seeds.
                // The lid row uses cubic guides with a distinct root
                // on the animated skin for every eyelash.
                let count=patch.cilia.count/4
                var row=SIMD2<UInt32>(UInt32(patch.cilia.lowerBound),UInt32(count))
                e.setMeshBytes(&row,length:MemoryLayout<SIMD2<UInt32>>.stride,index:6)
                let total=4*263+count+bundles*hairs
                #if DETAIL_STUDY
                ribbonCount+=total
                #endif
                let spanLimit=32768
                for start in stride(from:0,to:total,by:spanLimit) {
                    var offset=UInt32(start)
                    e.setMeshBytes(&offset,length:4,index:5)
                    e.drawMeshThreadgroups(MTLSize(width:min(spanLimit,total-start),height:1,depth:1),
                        threadsPerObjectThreadgroup:MTLSize(width:1,height:1,depth:1),
                        threadsPerMeshThreadgroup:MTLSize(width:16,height:1,depth:1))
                }
            }
        }
        return deferred
    }
    func encode(_ e:MTLRenderCommandEncoder,_ batches:[Batch],_ u:inout Uniforms,_ view:ViewCone) {
        var bound=false
        let meter=recording
        for batch in batches where !batch.pelts.isEmpty {
            for patch in batch.pelts {
                let size=patch.root.w
                let locks=patch.kind==5
                let v=patch.root.xyz+up*size*(locks ? 0:0.38)-view.eye
                let radius=size*1.16
                let z=dot(v,view.direction)
                if !view.sees(v,z,radius) {continue}
                let span=view.scale*size/max(0.1,length(v)-radius)
                if span<278 {continue}
                if !bound {
                    e.setMeshBytes(&u,length:MemoryLayout<Uniforms>.stride,index:1)
                    e.setMeshBuffer(scratch,offset:0,index:4)
                    bound=true
                }
                e.setRenderPipelineState(locks ? locksPipeline:pipeline)
                e.setMeshBuffer(batch.verts,offset:0,index:0)
                e.setMeshBuffer(batch.indices,offset:patch.start*4,index:2)
                let layers=locks ? (span<751 ? 1:span<1090 ? 2:3):(span<910 ? 1:span<1610 ? 2:3)
                let data=[patch.root,patch.direction,F(Float(patch.kind),meter,Float(patch.faces),0)]
                e.setObjectBuffer(batch.verts,offset:0,index:0)
                e.setObjectBuffer(scratch,offset:0,index:4)
                e.setObjectBytes(&u,length:MemoryLayout<Uniforms>.stride,index:1)
                e.setObjectBuffer(batch.indices,offset:patch.start*4,index:2)
                data.withUnsafeBytes{b in e.setObjectBytes(b.baseAddress!,length:b.count,index:3)}
                data.withUnsafeBytes{b in e.setMeshBytes(b.baseAddress!,length:b.count,index:3)}
                e.drawMeshThreadgroups(MTLSize(width:(patch.faces+31)/32,height:layers,depth:1),
                    threadsPerObjectThreadgroup:MTLSize(width:32,height:1,depth:1),
                    threadsPerMeshThreadgroup:MTLSize(width:16,height:1,depth:1))
            }
        }
    }
}
