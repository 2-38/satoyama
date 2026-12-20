import MetalKit
import simd

// A sightseeing trip through a possible future, measured in viewing
// seconds. No mission state, passenger list or camera is written to a
// village. Pausing a history entry need not unpause the village to ride.
struct SpaceVoyage {
    let time:Float
    let mode:Int                  // 0 tracking, 1 cabin, 2 alongside
    let cabin:Bool
    let altitude:Float            // m above the fictional floating port
    let camera:Camera
    let sun:V
    let earth:M
    let window:M
    let turn:Float
    let motor:Float
    let plume:Float
    let panels:Float
    let separation:Float
    let origin:P
    let rotation:Float

    // Seconds from ignition on a cinematic clock. Once the ship reaches
    // orbit, elapsed viewing time follows one continuous 90-minute circuit.
    static let circuit:Float=5400,rotationPeriod:Float=23.9*3600
    static let stops:[(Float,String)]=[
        (0,"最初へ"),(5,"離陸"),(22,"分離"),(50,"周回"),
        (680,"夕暮れ"),(1995,"夜の地球"),(3100,"夜明け"),(5450,"一周")
    ]
    static func next(_ time:Float)->(Float,String) {stops.first{$0.0>time} ?? stops[0]}
    static func previous(_ time:Float)->Float {stops.last{$0.0<time-0.25}?.0 ?? 0}
    var coordinates:P {
        let surface=earth.columns.1.xyz
        return P(asin(max(-1,min(1,surface.y))),atan2(surface.z,surface.x))*360/tau
    }

    // Tangents join the compressed ascent without a jump in velocity.
    // Orbital height and time scale are separated from these cinema cues.
    static func height(_ seconds:Float)->Float {
        let keys:[V]=[V(5,0,0),V(12,140,57),V(17,3800,2270),V(24,58000,13300),
                      V(35,241000,17800),V(45,385000,5800),V(50,400000,0)]
        if seconds<=keys[0].x {return 0}
        for (a,b) in zip(keys,keys.dropFirst()) where seconds<b.x {
            let dt=b.x-a.x,q=(seconds-a.x)/dt
            let y=1-q
            return a.y + (b.y-a.y)*q*q*(3-2*q)+q*y*dt*(y*a.z-q*b.z)
        }
        return 400000
    }
    static func transform(_ p:V,_ x:V=east,_ y:V=up,_ z:V=south)->M {
        M(columns:(F(x,0),F(y,0),F(z,0),F(p,1)))
    }
    static func swung(_ m:M,_ v:V)->V {(m*F(v,0)).xyz}

    init(_ world:World,_ region:Region?,_ index:Int,seconds:Float,
         aspect a:Float,angle yaw:Float=0,tilt:Float=0,scale:Float=1,reduced:Bool=false) {
        let t=max(0,seconds)
        time=t;mode=index
        cabin=index==1
        let latitude=Float(region?.lat ?? world.setting.latitude)
        let longitude=Float(region?.lon ?? 135)
        origin=P(latitude,longitude)
        let lat=latitude*tau/360,lon=longitude*tau/360
        // An eastbound great circle. At insertion the region chosen on
        // the map lies beneath the visitor, and the ship then travels
        // along a 90-minute orbit. Coordinates use the bundled relief grid.
        let radial=V(cos(lon)*cos(lat),sin(lat),sin(lon)*cos(lat))
        let tangent=V(-sin(lon),0,cos(lon))
        let north=cross(tangent,radial)
        let course=tangent*cos(0.31)+north*sin(0.31)
        let crossTrack = -cross(course,radial)
        let x=min(1,max(0,(t-5)/45))
        let dt:Float=t>=50 ? t-50:45*(x*x*x*(1-0.5*x)-0.5)
        let phase=dt*tau/Self.circuit
        let localUp=radial*cos(phase)+course*sin(phase)
        let along=course*cos(phase)-radial*sin(phase)
        let localZ=crossTrack
        // The sky is inertial. The relief grid rotates under the vehicle,
        // leaving the next ground track about 22.6° to the west.
        let spin=dt*tau/Self.rotationPeriod
        rotation=spin
        func surface(_ v:V)->V {
            V(v.x*cos(spin)+v.z*sin(spin),v.y,v.z*cos(spin)-v.x*sin(spin))
        }
        earth=Self.transform(.zero,surface(along),surface(localUp),surface(localZ))
        let sunlight=normalize(radial*0.67-course*0.71+localZ*0.36)
        sun=V(dot(sunlight,along),dot(sunlight,localUp),dot(sunlight,localZ))
        altitude=Self.height(t)
        turn=1.5707963*smooth(14,48,t)
        panels=smooth(47,54,t)
        let j=max(0,t-22)
        separation=j*(1.8+j*1.2)
        let drop=1-smooth(21.16,21.87,t)
        let relight=smooth(23.06,23.76,t)*(1-smooth(44.5,46.5,t))
        motor=smooth(3.35,4.85,t)*drop+relight
        plume=22*drop+8*relight
        let coast=smooth(44,61,t)
        let lookDown=0.037+0.35*smooth(7,33,t)+0.078*coast
        window=Self.transform(.zero,east,V(0,cos(lookDown),-sin(lookDown)),V(0,sin(lookDown),cos(lookDown)))
        let arc=smooth(0,19,t)
        let unfold=smooth(21,34,t)
        let rise=smooth(7.5,19,t)
        let drift=reduced ? 0:0.18*sin(t*0.062)+coast*0.6*sin((t-56)*0.027)
        if cabin {
            let bob:Float=reduced ? 0:sin(t*1.12)*0.007
            let depth=1.17*scale
            let eye=V(0.16*sin(yaw*2),bob+sin(tilt)*0.12,depth)
            let d=normalize(V(sin(yaw),sin(tilt),-cos(yaw)))
            camera=Camera.watch(from:eye,to:eye+d*1.35)
        } else {
            let y=V(sin(turn),cos(turn),0)
            let center=y*(-5.6+11.9*unfold)
            let close=index==2
            let phase1:Float=close ? 0.86:-0.62
            let azimuth=phase1 + (close ? -0.04:0.9)*arc + coast*(close ? -0.46:0.68)
            let pitch:Float=(close ? 0.36:0.09)+rise*(close ? 0.65:0.47)-coast*(close ? 0.43:0.19)
            let distance:Float=close ? 36+12*rise-26*unfold:67+15*rise-48*unfold+9*coast
            let margin=max(1,min(1.75,0.91/max(0.32,a)))
            let low=max(-1,-(altitude+32+center.y)/(distance*margin*scale))
            let floorPitch=max(-1.4,asin(low))
            camera=Camera(center:center,yaw:azimuth+drift+yaw,pitch:min(1.54,max(floorPitch,pitch+tilt)),radius:distance*margin*scale)
        }
    }
    var stage:String {
        if time<5 {return "発射台"}
        if time<22 {return "上昇"}
        if time<25 {return "分離"}
        if time<50 {return "軌道へ"}
        if abs(sun.y)<0.12 {return sun.x<0 ? "夕暮れ":"夜明け"}
        if sun.y < -0.33 {return "地球の夜"}
        return "地球周回"
    }
    var deck:M {Self.transform(V(0,-altitude-34,0))}
    var ship:M {
        let axis=V(sin(turn),cos(turn),0)
        return Self.transform(.zero,V(axis.y,-axis.x,0),axis)
    }
    var booster:M {
        let bend=min(Float(0.57),max(Float(0),time-22)*0.038)
        let t=turn-bend
        let axis=ship.columns.1.xyz
        return Self.transform(-axis*separation,V(cos(t),-sin(t),0),V(sin(t),cos(t),0))
    }
}

// Values shared with Voyage.msl. Units in the local drawing frame are
// metres; the atmospheric calculation uses kilometres to retain precision.
private struct FlightUniforms {
    var vp,light,earth,window:M
    var eye,right,top,sight,sun,sequence,flame,axis,screen:F
}

final class OrbitalRenderer {
    private let device:MTLDevice
    private let solids,sky,post,shade:MTLRenderPipelineState
    private let samples:Int
    private var edges:(color:MTLTexture,depth:MTLTexture)?
    private let shadow:MTLTexture
    private var launch:Batch?,ferry:Batch?,window:Batch?,booster:Batch?,panel:Batch?
    private let always,write:MTLDepthStencilState
    init(_ d:MTLDevice,_ lib:MTLLibrary) throws {
        device=d
        let count=d.supportsFamily(.apple7) && d.supportsTextureSampleCount(4) ? 4:1
        samples=count
        func make(_ vertex:String,_ fragment:String?,_ display:Bool=false)throws->MTLRenderPipelineState {
            let p=MTLRenderPipelineDescriptor()
            p.vertexFunction=lib.makeFunction(name:vertex)
            if let fragment {
                p.fragmentFunction=lib.makeFunction(name:fragment)
                p.colorAttachments[0].pixelFormat=display ? .bgra8Unorm:.rgba16Float
            }
            if !display {p.depthAttachmentPixelFormat = .depth32Float}
            if !display && fragment != nil {p.rasterSampleCount=count}
            return try d.makeRenderPipelineState(descriptor:p)
        }
        solids=try make("travelVS","travelFS")
        shade=try make("voyageDepth",nil)
        sky=try make("screenVS","windowFS")
        post=try make("screenVS","travelPost",true)
        let test=MTLDepthStencilDescriptor()
        test.isDepthWriteEnabled=true;test.depthCompareFunction = .less
        guard let w=d.makeDepthStencilState(descriptor:test) else {throw CocoaError(.coderValueNotFound)}
        write=w
        test.isDepthWriteEnabled=false;test.depthCompareFunction = .equal
        guard let a=d.makeDepthStencilState(descriptor:test) else {throw CocoaError(.coderValueNotFound)}
        always=a
        let spec=MTLTextureDescriptor.texture2DDescriptor(pixelFormat:.depth32Float,width:2048,height:2048,mipmapped:false)
        spec.storageMode = .private;spec.usage=[.renderTarget,.shaderRead]
        guard let t=d.makeTexture(descriptor:spec) else {throw CocoaError(.coderValueNotFound)}
        shadow=t
    }
    func draw(_ frame:SpaceVoyage,_ output:MTLTexture,_ rgba:MTLTexture,_ depth:MTLTexture,
              _ queue:MTLCommandQueue,_ matrix:inout M)->MTLCommandBuffer {
        let camera=frame.camera
        let view=look(camera.eye,camera.center)
        let forward=normalize(camera.center-camera.eye),right=normalize(cross(forward,up))
        let top=cross(right,forward)
        let front:Float=frame.cabin ? 0.014:0.31,far:Float=5100
        let ratio=Float(output.width)/Float(output.height)
        let f:Float=frame.cabin ? min(1.51,ratio*1.45):2.14,z = -far/(far-front)
        let proj=M(diagonal:F(f/ratio,f,z,0))+M(columns:(.zero,.zero,F(0,0,0,-1),F(0,0,z*front,0)))
        matrix=proj*view
        let sun=frame.cabin ? SpaceVoyage.swung(frame.window.transpose,frame.sun):frame.sun
        let bound:Float=frame.cabin ? 2.7:65-48*smooth(22,30,frame.time)
        let center=frame.cabin ? V.zero:camera.center
        let sunProj=M(diagonal:F(1/bound,1/bound,-1/(3*bound),1))
        let key=sunProj*look(center+sun*bound*1.5,center)
        let axis=frame.ship.columns.1.xyz
        let base:Float=frame.time<22 ? -26.35:-1.32
        let engine=axis*base
        var uniforms=FlightUniforms(vp:matrix,light:key,earth:frame.earth,window:frame.window,
            eye:F(camera.eye,frame.altitude),right:F(right,ratio/f),top:F(top,1/f),
            sight:F(forward,front),sun:F(frame.sun,frame.cabin ? 1:0),
            sequence:F(frame.time,frame.panels,frame.motor,frame.turn),
            flame:F(engine,frame.plume),axis:F(axis,bound),
            screen:F(Float(output.width),Float(output.height),far,frame.rotation))
        let length=MemoryLayout<FlightUniforms>.stride
        var objects=[(Batch,M)]()
        func submit(_ batch:inout Batch?,_ pose:M,_ body:(Mesh)->Void) {
            if batch==nil {
                let m=Mesh()
                body(m)
                batch=Batch(m,device,template:true)
            }
            if let batch {objects.append((batch,pose))}
        }
        if frame.cabin {
            submit(&window,matrix_identity_float4x4){$0.observationCupola()}
        } else {
            if frame.altitude<4100 {
                submit(&launch,frame.deck){$0.floatingPort()}
            }
            if frame.separation<1800 {
                submit(&booster,frame.booster){$0.liftStage()}
            }
            submit(&ferry,frame.ship){$0.orbitalFerry()}
            if frame.panels>0 {
                // The two arrays extend in opposite directions along
                // guide rails; no geometry passes through the hull.
                for side:Float in [-1,1] {
                    let slide:Float=frame.panels
                    var tr=SpaceVoyage.transform(.zero,east*side,up,south*slide*side)
                    tr.columns.3=F(0,2.95,side*2.33,1)
                    submit(&panel,frame.ship*tr){$0.solarWing()}
                }
            }
        }
        let relief=Atlas.shared.global(device,queue:queue)
        let cmd=queue.makeCommandBuffer()!
        func opaque(_ e:MTLRenderCommandEncoder) {
            e.setVertexBytes(&uniforms,length:length,index:1)
            for (batch,transform) in objects {
                var model=transform
                e.setVertexBytes(&model,length:MemoryLayout<M>.stride,index:2)
                batch.draw(e)
            }
        }
        let shadowPass=MTLRenderPassDescriptor()
        shadowPass.depthAttachment.texture=shadow
        shadowPass.depthAttachment.loadAction = .clear
        shadowPass.depthAttachment.storeAction = .store
        let s=cmd.makeRenderCommandEncoder(descriptor:shadowPass)!
        s.setRenderPipelineState(shade)
        s.setDepthStencilState(write)
        s.setDepthBias(0.001,slopeScale:1.1,clamp:0.006)
        opaque(s);s.endEncoding()
        let pass=MTLRenderPassDescriptor()
        let image=pass.colorAttachments[0]!
        image.texture=rgba;image.loadAction = .dontCare;image.storeAction = .store
        pass.depthAttachment.texture=depth
        pass.depthAttachment.loadAction = .clear;pass.depthAttachment.storeAction = .store
        if samples>1 {
            // Apple tile memory only. Resolve colour and the nearest depth
            // together so an edge never admits an exhaust plume behind a fin.
            if edges?.color.width != output.width || edges?.color.height != output.height {
                func attachment(_ type:MTLPixelFormat)->MTLTexture {
                    let desc=MTLTextureDescriptor.texture2DDescriptor(pixelFormat:type,
                        width:output.width,height:output.height,mipmapped:false)
                    desc.textureType = .type2DMultisample
                    desc.sampleCount=samples
                    desc.storageMode = .memoryless
                    desc.usage = .renderTarget
                    return device.makeTexture(descriptor:desc)!
                }
                edges=(attachment(.rgba16Float),attachment(.depth32Float))
            }
            image.texture=edges?.color
            image.resolveTexture=rgba
            image.storeAction = .multisampleResolve
            pass.depthAttachment.texture=edges?.depth
            pass.depthAttachment.resolveTexture=depth
            pass.depthAttachment.storeAction = .multisampleResolve
            pass.depthAttachment.depthResolveFilter = .min
        }
        let e=cmd.makeRenderCommandEncoder(descriptor:pass)!
        e.setFragmentBytes(&uniforms,length:length,index:1)
        e.setRenderPipelineState(solids)
        e.setDepthStencilState(write)
        e.setFragmentTexture(shadow,index:0)
        opaque(e)
        e.setRenderPipelineState(sky)
        e.setDepthStencilState(always)
        e.setFragmentTexture(relief,index:0)
        e.drawPrimitives(type:.triangle,vertexStart:0,vertexCount:3)
        e.endEncoding()
        let conversion=MTLRenderPassDescriptor()
        let target=conversion.colorAttachments[0]!
        target.texture=output;target.loadAction = .dontCare;target.storeAction = .store
        let p=cmd.makeRenderCommandEncoder(descriptor:conversion)!
        p.setRenderPipelineState(post)
        p.setFragmentBytes(&uniforms,length:length,index:1)
        p.setFragmentTexture(rgba,index:0);p.setFragmentTexture(depth,index:1)
        p.drawPrimitives(type:.triangle,vertexStart:0,vertexCount:3)
        p.endEncoding()
        return cmd
    }
}
