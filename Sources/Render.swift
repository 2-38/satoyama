import MetalKit
import simd
func look(_ eye:V,_ target:V)->M {
    let z=normalize(eye-target), x=normalize(cross(up,z)), y=cross(z,x)
    return M(rows:[F(x,-dot(x,eye)),F(y,-dot(y,eye)),F(z,-dot(z,eye)),F(0,0,0,1)])
}
struct Camera: Codable {
    var center=V(2.9,1.45,-2.7)
    var yaw:Float = -0.32, pitch:Float=0.32, radius:Float=11.8
    var eye:V { center+(dir(yaw)*cos(pitch)+up*sin(pitch))*radius }
    func vp(_ aspect:Float,clearance:Float=0,magnification:Float=1)->M {
        let river=radius<1.9 && abs(eye.y)<0.28 && abs(eye.x-stream(eye.z))<1.94
        let front:Float=river ? min(0.022,0.0018+abs(eye.y)*0.29):max(0.004,min(0.075,0.3125*radius))
        let shift=(magnification-1)*PortraitLens.plane(radius)
        let near=max(clearance,front,radius*0.001)+shift
        let f:Float=2.14*magnification,z:Float = -13000/(13000-near)
        return M(diagonal:F(f/aspect,f,z,0))+M(columns:(.zero,.zero,F(0,0,0,-1),F(0,0,z*near,0)))
    }
}
struct Uniforms {
    var vp,light,mirror,inv:M
    var eye,sun,time,screen,blast,preview,globe,stage,cave,moisture,drip,air,saver,lens:F
    var lights=SIMD4<UInt32>(repeating:0x3fff)
    var wash=F.zero
    var spot=matrix_identity_float4x4,penumbra=F.zero
    var cars=M(diagonal:.zero)
    var dive=F.zero,pane=F.zero,sunGrid=F.zero
    var optics=F(1,0,0,0)
    var porch=M(diagonal:.zero),outward=M(diagonal:.zero)
    var field=F.zero
    var wState=F.zero,wSun=F.zero,wTop=F.zero,wBot=F.zero,wTopSun=F.zero,wAux=F.zero
    // Matches room[9] in U. A negative value leaves the pre-v13 lights
    // and all commercial buildings alone. Includes instanced interiors.
    var room=(F(repeating:-1),F(repeating:-1),F(repeating:-1),
              F(repeating:-1),F(repeating:-1),F(repeating:-1),
              F(repeating:-1),F(repeating:-1),F(repeating:-1))
    // Only the foreground visit supplies a non-zero sectionOrigin.w.
    var sectionOrigin=F.zero,sectionWall=F.zero,sectionLamp=F.zero
    var sectionFinish=F.zero,sectionCase=F.zero
    var sectionBed=(F.zero,F.zero,F.zero,F.zero,F.zero,F.zero,F.zero,F.zero,F.zero,F.zero,F.zero,F.zero)
    var survey=F.zero
    var rail=F.zero
    var fluid=F.zero
}
// Collect the lanterns actually hanging under the eaves, including a
// cottage's random yaw. The batches are rebuilt at completion or damage.
// Placing the fifth just outside the falloff keeps the fourth from
// popping when the camera passes between two streets.
struct Lanterns {
    var nearby=[(Float,Placement)]()
    mutating func collect(_ parts:Parts,_ target:V) {
        for (start,count,shape) in parts.spans where shape == .light {
            for item in parts.items[start..<(start+count)] {
                let place=item.transform
                let d=distance(place.anchor.xyz,target)
                if d<14 {nearby.append((d,place))}
            }
        }
    }
    mutating func exposure(_ radius:Float)->(M,M) {
        var lamps=M(diagonal:.zero),directions=M(diagonal:.zero)
        nearby.sort{$0.0<$1.0}
        let cutoff=min(nearby.count>4 ? nearby[4].0:14,14)
        let close=1-smooth(7.5,14,radius)
        for (j,pair) in nearby.prefix(4).enumerated() {
            let (d,source)=pair
            let axis=source.z.xyz
            let fade=(1-smooth(cutoff-1.85,cutoff,d))*close
            let area=length(source.x.xyz)*length(source.y.xyz)
            lamps[j]=F(source.anchor.xyz,fade*sqrt(area))
            directions[j]=F(normalize(axis),source.tint.y)
        }
        return (lamps,directions)
    }
}
struct Batch {
    var verts:MTLBuffer
    let indices:MTLBuffer
    let count:Int
    let figures:Bool
    var parcels:[DrawRange]
    let masked:Bool
    var parts:Parts?
    let pelts:[Pelt]
    let patches:[Relief]
    let groundGrid:SoilGrid?
    let dioramaBox:Range<Int>?
    var field:F?=nil
    var hills=false
    init(_ mesh:Mesh,_ device:MTLDevice, dynamic:Bool=false,template:Bool=false,
         reusedVerts:MTLBuffer?=nil,reusedIndices:MTLBuffer?=nil){
        parcels=dynamic || template ? []:DrawRange.make(mesh)
        masked=dynamic && mesh.v.contains{DrawRange.masked($0.n.w)}
        pelts=mesh.pelts;patches=mesh.patches;groundGrid=mesh.groundGrid
        dioramaBox=mesh.dioramaBox
        parts=mesh.parts.isEmpty ? nil:Parts(mesh.parts,device)
        count=mesh.i.count
        // Dynamic geometry changes on every frame. Check any other batch
        // just once so static props can opt into a detailed material too.
        figures=dynamic || mesh.v.contains{$0.n.w>=29.5}
        if count==0 {
            verts=reusedVerts ?? device.makeBuffer(length:MemoryLayout<Vertex>.stride,options:[])!
            indices=reusedIndices ?? verts
            return
        }
        if let reusedVerts,let reusedIndices {
            verts=reusedVerts;indices=reusedIndices
        } else {
            verts=device.makeBuffer(bytes:mesh.v,length:mesh.v.count*MemoryLayout<Vertex>.stride)!
            indices=device.makeBuffer(bytes:mesh.i,length:count*4)!
        }
    }
    func cast(_ e:MTLRenderCommandEncoder,_ frame:NearSun,_ all:Bool,_ relief:SoilWindow?=nil) {
        func coarse(_ range:Range<Int>) {
            if let relief {relief.remaining(range) {draw(e,$0)}}
            else {draw(e,range)}
        }
        if parcels.isEmpty || all {coarse(0..<count);return}
        var first=0,last=0
        for part in parcels {
            let mid=(part.high+part.low)*0.5
            if !frame.sees(mid,0.5*length(part.high-part.low)){continue}
            if last != part.start {
                if last>first {coarse(first..<last)}
                first=part.start
            }
            last=part.end
        }
        if last>first {coarse(first..<last)}
    }
    func draw(_ encoder:MTLRenderCommandEncoder,_ range:Range<Int>?=nil){
        let subset=range ?? 0..<count
        guard !subset.isEmpty else {return}
        encoder.setVertexBuffer(verts,offset:0,index:0)
        encoder.drawIndexedPrimitives(type:.triangle,indexCount:subset.count,indexType:.uint32,indexBuffer:indices,indexBufferOffset:subset.lowerBound*4)
    }
}
class Renderer {
    #if DETAIL_STUDY || !SAVER
    var stageClock:StageClock?
    #endif
    #if DETAIL_STUDY
    var isolate:Mesh?
    var rasterPhase=P.zero
    var farShadowsOnly=false,allCasters=false
    var currentWindow:F?
    var currentPane=F.zero
    var broadPass=false,alwaysClip=false,wholeScene=false
    #endif
    let device:MTLDevice, queue:MTLCommandQueue
    let leaves,needles,airVolume,flatVolume,dermis,undertone,ocular:MTLTexture
    let soil,soilClip,coastPipe,coastClip,mountainPipe,mountainClip,hillPipe:MTLRenderPipelineState
    let scene,figures,opaque,actors,shadow,sky,skyReflect,post,planet,section,separate,aperture:MTLRenderPipelineState
    let less,readDepth,backgroundDepth:MTLDepthStencilState
    private let particles,spray:MTLRenderPipelineState
    var worldBatch:Batch
    let fittings:DetailLibrary
    let groom:Groom?
    let topsoil:Topsoil
    let meadow:Meadow?
    private var poses=PoseHistory()
    private var animalWorld:UInt64?
    private var previousTick:Int?
    let patches:SunPatches
    let water:WaterSheet, currents,gauze,awns,dewdrop,fin,windshield:MTLRenderPipelineState
    let fluid:FluidSolver
    var sculptPreviewMode:Int=0
    var fluidSubsteps:Int=6
    private let pool:RainPool,film,splash:MTLRenderPipelineState
    #if DETAIL_STUDY
    var hidePools=false,hideLivePool=false,poolSites=[F](),poolRings=[F]()
    #endif
    var road:(Int,Batch)?
    private var paving:Paving.Plan?
    var currentPaving:Paving.Plan? {paving}
    private var grading:Grading?
    private var impactLand:ImpactLand?
    private var impactRoad:(craters:[ImpactCrater],batch:Batch)?
    private let meteorDebris=MeteorDebrisCache()
    private func updatePaving(_ world:World) {
        let next=Paving.Layout(world)
        guard next != paving?.layout else {return}
        let old=paving
        paving=next.map(Paving.Plan.init)
        road=nil
        impactRoad=nil
        for j in world.lots.indices where world.lots[j].key==0 && tiles[j] != nil {
            if (paving?.nearby(j) ?? []) != (old?.nearby(j) ?? []) {tiles[j]=nil}
        }
    }
    private var footpaths:Footpaths?
    private var roadside:Roadside?
    var currentGarden:Parts? {roadside?.batch.parts}
    func standingWater(_ w:World)->[V] {
        RainPool.pools(w,nil,footpaths).filter{$0.y>0.535}.map{$0.xyz}
    }
    private var footpathMask:MTLTexture?
    private func updateFootpaths(_ world:World) {
        let layout=Footpaths.Layout(world)
        guard layout != footpaths?.layout else {return}
        let old=footpaths
        footpaths=layout.map{Footpaths(world,$0)}
        for j in world.lots.indices where world.lots[j].key==0 && tiles[j] != nil {
            if footpaths?.changed(j,from:old) ?? old?.changed(j,from:nil) ?? false {
                tiles[j]=nil
            }
        }
        footpathMask=nil
        guard let footpaths else {return}
        // Publish a new immutable texture. A previous Metal frame may
        // still be sampling the prior layout on either reflection pass.
        let n=Footpaths.edge
        let desc=MTLTextureDescriptor.texture2DDescriptor(pixelFormat:.r8Unorm,width:n,height:n,mipmapped:false)
        desc.storageMode = .shared
        desc.usage = .shaderRead
        guard let mask=device.makeTexture(descriptor:desc) else {return}
        footpaths.distanceField.withUnsafeBytes { bytes in
            mask.replace(region:MTLRegionMake2D(0,0,n,n),mipmapLevel:0,
                         withBytes:bytes.baseAddress!,bytesPerRow:n)
        }
        footpathMask=mask
    }
    // Looking down from an aircraft is different from backing away to
    // inspect the wooden model. Aerial views always include the horizon.
    static func summerFactor(_ world: World) -> Float {
        let local = (world.month + (world.setting.latitude < 0 ? 6 : 0)) % 12
        switch local {
        case 6, 7: return 1.0
        case 5: return 0.84
        case 8: return 0.58
        case 4: return 0.36
        case 3: return 0.14
        default: return 0.0
        }
    }

    var airborne=false,showLandscape=false
    #if !SAVER
    var visiting:HouseVisit?
    var voyage:SpaceVoyage?
    private let orbital:OrbitalRenderer
    private let monitorPipe,joineryPipe:MTLRenderPipelineState
    // The offscreen comparison can replay the general program and
    // sequential actor assembly without touching a game preference.
    var directJoinery=true
    var monitorChannel:Lookout?
    var phone:VillagePhone?
    private var phoneDisplay=PhoneDisplay()
    private(set) var handsetNotes=HandsetNotes()
    private var outdoor:Renderer?
    private var received:(post:Lookout,tick:Int)?
    private(set) var monitorTexture:MTLTexture?
    private(set) var monitorFrames=0
    var displaySpill=true
    private var openRoom:(RoomCut,Batch,[DisplayLight])?
    #endif
    private var distantFields:(Hinterland,Batch)?
    var tiles=[Int:(Int,Batch)]()
    private var tileSculptKeys=[Int:Int]()
    private var parcelRoots=[Int:[P]]()
    private var perimeter=[P](),coastalPerimeter=[P]()
    var homeViewRoots:[P] {groveRoots + (coast==nil ? perimeter:coastalPerimeter)}
    private(set) var lastBeetleTrunk:Placement?
    var groveRoots:[P] {
        Mesh.riverMaples.map{$0.0} + (0..<36).flatMap{parcelRoots[$0] ?? []}
    }
    // Current geometry, including the shrub layer between trunks. Called
    // when choosing a shot only. Use the same placement basis as piecePoint.
    func wildlifeCover(_ w:World,_ mid:V,_ range:Float)->[F] {
        var objects=[F]()
        func collect(_ list:Parts?) {
            guard let list else {return}
            for chunk in list.chunks where distance(mid,chunk.center)<chunk.radius+range {
                for i in chunk.start..<chunk.end {
                    let item=list.items[i],p=item.transform.anchor.xyz
                    guard distance(p,mid)<item.radius+range else {continue}
                    let center:V,r:Float
                    switch item.shape {
                    case .pebble:center=p;r=item.radius*0.81
                    case .sward,.oat:
                        guard item.size>0.144 else {continue}
                        center=p+item.transform.y.xyz*0.54
                        r=item.size*0.38
                    case .limb,.bough,.sugi,.spray:
                        let step=item.transform.z.xyz
                        center=p+step*0.5
                        r=length(step)*(item.shape == .limb ? 0.36:0.53)
                    default:continue
                    }
                    if distance(center,mid)<r+range {objects.append(F(center,r))}
                }
            }
        }
        for j in w.lots.indices where distance_squared(w.site(j),P(mid.x,mid.z))<169 {
            collect(tiles[j]?.1.parts)
        }
        if w.setting.volcano {collect(volcano?.parts)}
        else if !w.hasBridge {collect(woodlandFloor?.parts)}
        else {collect((coast==nil ? worldBatch:(coastalGround ?? worldBatch)).parts)}
        return objects
    }
    var maps=[MTLTexture]()
    #if MOBILE
    private let surfaceBank:MTLTexture
    #endif
    // Paired with DETAIL_SLOT in Scene.msl.
    private func detailSlot(_ slot:Int)->Int {
        #if MOBILE
        return slot-20
        #else
        return slot
        #endif
    }
    var color,depth,ref,refDepth,shade:MTLTexture!
    private var waterMirror,waterDepth,solarDepth,bedImage:MTLTexture?
    #if targetEnvironment(simulator)
    private var behindImage:MTLTexture?
    #endif
    private struct WeatherBlendKey:Equatable {
        let seed:UInt64,era:Int,volcano:Bool,coastline:Bool,wilderness:Bool,underground:Int,globe:Bool
    }
    static let rainFadeDuration:Float=1.6
    private var rainLinear:Float = -1
    private var weatherKey:WeatherBlendKey?
    private var weatherLastTick = -1
    func resetWeatherBlend() {
        rainLinear = -1
        weatherKey = nil
        weatherLastTick = -1
    }
    #if DETAIL_STUDY
    var noRefraction=false
    #endif
    var saver=F.zero, captureTransition=false
    var outgoing:MTLTexture?
    private var farColor,farBlur,silk:MTLTexture?
    private let portraitPass:MTLRenderPipelineState?
    private var resolvedSaver=false
    var depthOfField=true
    var camera=overview
    var caption=""
    var reportHUD:MTLTexture?
    var compareLineage:Int?
    var showWater=false
    var legend:(Int,MTLTexture)?
    var showScale=true
    var underground=Subsurface()
    var globe:Globe?
    var glance:Glance?
    var transition:Float=0
    var tile:MTLTexture?
    var volcanicView=false
    var emptyGroves=Set<Int>()
    var forests=[Int:Batch](), details=[Int:Batch]()
    private var detailOrder=[Int]()
    private var dynamicSlot=0
    private var actorVerts:[MTLBuffer?]=[nil,nil,nil],actorIndices:[MTLBuffer?]=[nil,nil,nil]
    private var gauzeVerts:[MTLBuffer?]=[nil,nil,nil],gauzeIndices:[MTLBuffer?]=[nil,nil,nil]
    private func uploadMesh(_ mesh:Mesh,_ vertPool:inout [MTLBuffer?],_ idxPool:inout [MTLBuffer?])->(MTLBuffer,MTLBuffer) {
        let slot=dynamicSlot
        let vBytes=max(MemoryLayout<Vertex>.stride,mesh.v.count*MemoryLayout<Vertex>.stride)
        let iBytes=max(4,mesh.i.count*4)
        if vertPool[slot]==nil || vertPool[slot]!.length<vBytes {
            vertPool[slot]=device.makeBuffer(length:Int(Double(vBytes)*1.35)+4096,options:.storageModeShared)
        }
        if idxPool[slot]==nil || idxPool[slot]!.length<iBytes {
            idxPool[slot]=device.makeBuffer(length:Int(Double(iBytes)*1.35)+1024,options:.storageModeShared)
        }
        let vb=vertPool[slot]!,ib=idxPool[slot]!
        if !mesh.v.isEmpty {
            mesh.v.withUnsafeBytes { if let src=$0.baseAddress { memcpy(vb.contents(),src,vBytes) } }
        }
        if !mesh.i.isEmpty {
            mesh.i.withUnsafeBytes { if let src=$0.baseAddress { memcpy(ib.contents(),src,iBytes) } }
        }
        return (vb,ib)
    }
    var outposts=[Int:(Int,Batch)]()
    private var port:Batch?,woodlandFloor:Batch?,waterworksBatch:(Int,Batch)?
    private var station:(Int,Batch)?
    private var bareCoast=false,trailState=0
    // Metal copies these two arrays into the command's own buffers. Keep
    // only their capacity for the next pose, never the world or its mesh.
    private var points=[Vertex](),order=[UInt32]()
    private var layoutSeed:UInt64?
    private var layoutTerrain=0
    func basin(_ batches:inout [Batch],_ world:World) {
        let stage=(world.hasBridge ? 1:0)+(world.hasTrails ? 2:0)
        if trailState != stage {volcano=nil;trailState=stage}
        if volcano==nil {
            let m=Mesh(instanced:true)
            m.mountain(trails:world.hasTrails)
            m.terrain(true)
            m.nature(true,true,unbuilt:!world.hasBridge)
            if world.hasHarbour {m.pier(true)}
            volcano=Batch(m,device)
        }
        batches.append(volcano!)
        for z in -6..<6 {
            for x in -6..<6 {
                let key=(z+6)*12+x+6
                if emptyGroves.contains(key) {continue}
                let center=V(Float(x)*250+125,50,Float(z)*250+125)
                let d=distance(camera.eye,center)
                if d>300 && dot(normalize(center-camera.eye),normalize(camera.center-camera.eye)) < 0.59-208/d {continue}
                if forests[key]==nil {
                    let trees=Mesh(instanced:true);trees.grove(x,z,false)
                    if !trees.i.isEmpty || !trees.parts.isEmpty {forests[key]=Batch(trees,device)} else { emptyGroves.insert(key) }
                }
                if let group=forests[key] { batches.append(group) }
            }
        }
    }
    #if DETAIL_STUDY
    private(set) var mirrorPercent:Float=100
    private(set) var closeMirror=F.zero
    #endif
    private(set) var waterPatches=(river:0,sea:0)
    private var seafloor:MTLTexture?
    var baySpan:Float=72,bayCenter:Float = -66
    var coastalGround,coast,volcano:Batch?
    fileprivate(set) var northernShore=false
    func region(_ r:Region?,_ seed:UInt64) {
        #if !SAVER
        endMonitor()
        #endif
        distantFields=nil
        impactLand=nil
        fluid.reset()
        resetWeatherBlend()
        animalWorld=nil
        coast=nil;tile=nil;seafloor=nil;northernShore=false
        guard let r else {return}
        tile=Atlas.shared.tile(r,device)
        if coastalGround==nil {
            let m=Mesh(instanced:true)
            m.terrain(true)
            m.nature(true){self.coastalPerimeter.append($0)}
            coastalGround=Batch(m,device)
        }
        let relief=BayRelief(r)
        northernShore=relief.kelp==true
        baySpan=relief.span;bayCenter=relief.centerZ
        let land=Mesh(instanced:true)
        let profile=land.coastline(relief,seed)
        land.wrack(seed)
        seafloor=profile.bed(device)
        coast=Batch(land,device)
    }
    var preview=F.zero, blast=F.zero
    var studySunHour:Float?
    var steadyDaylight=false
    // Rendering hints belong to the display snapshot only, never a game save.
    private let deliveryMotion=DeliveryMotion()
    var picture:Scenery?
    var fraction:Float=1
    var matrix=matrix_identity_float4x4
    static func daylight(_ device:MTLDevice)throws ->MTLTexture {
        let size=96*72*64*8
        guard let url=satoyamaBundle.url(forResource:"Daylight",withExtension:"rgba16f",subdirectory:"Assets"),
              let data=try? Data(contentsOf:url),data.count==size else {throw CocoaError(.fileReadCorruptFile)}
        let d=MTLTextureDescriptor()
        d.textureType = .type3D;d.pixelFormat = .rgba16Float;d.storageMode = .shared
        d.width=96;d.height=72;d.depth=64;d.usage = .shaderRead
        guard let volume=device.makeTexture(descriptor:d) else {throw CocoaError(.fileReadUnknown)}
        data.withUnsafeBytes{volume.replace(region:MTLRegionMake3D(0,0,0,96,72,64),mipmapLevel:0,slice:0,withBytes:$0.baseAddress!,bytesPerRow:768,bytesPerImage:55296)}
        return volume
    }
    init(_ d:MTLDevice) throws {
        guard let commands=d.makeCommandQueue() else {throw CocoaError(.coderValueNotFound)}
        device=d; queue=commands
        guard let url=satoyamaBundle.resourceURL?.appendingPathComponent("Assets") else {
            throw CocoaError(.fileNoSuchFile)
        }
        let meshShading=d.supportsFamily(.apple7) && d.supportsFamily(.metal3)
        var modules=["Scene.msl","Current.msl","Fluid.msl","Instances.msl","Underground.msl","Soil.msl","Pools.msl"]+(meshShading ? ["Groom.msl","Meadow.msl"]:[])
        #if !SAVER
        modules+=["Voyage.msl","Monitor.msl"]
        #endif
        let source=try modules.map{try String(contentsOf:url.appendingPathComponent($0),encoding:.utf8)}.joined(separator:"\n")
        #if MOBILE
        let options=MTLCompileOptions()
        #if targetEnvironment(simulator)
        options.preprocessorMacros=["SATOYAMA_MOBILE":NSNumber(value:1),"SATOYAMA_SIMULATOR":NSNumber(value:1)]
        options.optimizationLevel = .size
        #else
        options.preprocessorMacros=["SATOYAMA_MOBILE":NSNumber(value:1)]
        #endif
        let lib=try d.makeLibrary(source:source,options:options)
        #else
        let lib=try d.makeLibrary(source:source,options:nil)
        #endif
        #if !SAVER
        orbital=try OrbitalRenderer(d,lib)
        #endif
        func function(_ name:String) throws -> MTLFunction {
            guard let function=lib.makeFunction(name:name) else {
                throw NSError(domain:"Satoyama.Render",code:1,
                              userInfo:[NSLocalizedDescriptionKey:"Missing Metal function \(name)"])
            }
            return function
        }
        func pipeline(_ vertex:String,_ frag:String?,_ format:MTLPixelFormat = .rgba16Float,
                      characters:Bool=false,kind:Int32=0,reflectSky:Bool=false) throws ->MTLRenderPipelineState {
            let p=MTLRenderPipelineDescriptor()
            p.vertexFunction=try function(vertex)
            if let frag {
                if frag=="sceneFS" {
                    let values=MTLFunctionConstantValues()
                    var animated=characters
                    values.setConstantValue(&animated,type:.bool,index:0)
                    var surface=kind
                    values.setConstantValue(&surface,type:.int,index:1)
                    p.fragmentFunction=try lib.makeFunction(name:frag,constantValues:values)
                } else if frag=="skyFS" {
                    let values=MTLFunctionConstantValues()
                    var refl=reflectSky
                    values.setConstantValue(&refl,type:.bool,index:2)
                    p.fragmentFunction=try lib.makeFunction(name:frag,constantValues:values)
                } else {
                    p.fragmentFunction=try function(frag)
                }
                p.colorAttachments[0].pixelFormat=format
            }
            if frag=="portraitFS" {
                p.colorAttachments[1].pixelFormat = .bgra8Unorm
            } else if frag=="planetFS" {
                p.colorAttachments[0].isBlendingEnabled=true
                p.colorAttachments[0].sourceRGBBlendFactor = .sourceAlpha
                p.colorAttachments[0].destinationRGBBlendFactor = .oneMinusSourceAlpha
            }
            if frag != "portraitFS" && frag != "postFS" && frag != "planetFS" && frag != "separateFS" && frag != "apertureFS" { p.depthAttachmentPixelFormat = .depth32Float }
            do {return try d.makeRenderPipelineState(descriptor:p)}
            catch {
                fputs("Metal pipeline failed \(vertex)/\(frag ?? "-"), material \(kind), figures \(characters)\n",stderr)
                throw error
            }
        }
        #if !SAVER
        monitorPipe=try pipeline("monitorVS","monitorFS")
        joineryPipe=try pipeline("sceneVS","joineryFS")
        #endif
        topsoil=try Topsoil(d,lib,url)
        #if DETAIL_STUDY
        groom=meshShading ? try Groom(d,lib):nil
        meadow=meshShading ? try Meadow(d,lib):nil
        #else
        groom=meshShading ? try? Groom(d,lib):nil
        meadow=meshShading ? try? Meadow(d,lib):nil
        #endif
        fittings=try DetailLibrary(d,pipeline("instanceVS","sceneFS"),pipeline("instanceDepthVS","depthFS",.invalid),
                                   pipeline("instanceVS","sceneFS",kind:-1),pipeline("instanceVS","sceneFS",kind:86),
                                   pipeline("instanceVS","sceneFS",kind:-2),pipeline("instanceVS","sceneFS",kind:-4),
                                   pipeline("instanceVS","sceneFS",kind:-5),pipeline("instanceVS","sceneFS",kind:-6),
                                   pipeline("instanceVS","sceneFS",kind:181),pipeline("instanceVS","sceneFS",kind:-12),
                                   pipeline("instanceVS","sceneFS",kind:-7),pipeline("instanceVS","sceneFS",kind:-8),
                                   pipeline("instanceVS","sceneFS",kind:50),pipeline("instanceVS","sceneFS",kind:-11),
                                   pipeline("instanceVS","sceneFS",kind:-9),pipeline("instanceVS","sceneFS",kind:-10),
                                   pipeline("instanceVS","sceneFS",kind:-13),pipeline("instanceVS","sceneFS",kind:-14))
        patches=try SunPatches(d,lib)
        currents=try pipeline("streamVS","streamFS")
        pool=try RainPool(d)
        film=try pipeline("poolVS","poolFS")
        splash=try pipeline("splashVS","splashFS")
        gauze=try pipeline("gauzeVS","gauzeFS")
        awns=try pipeline("awnVS","awnFS")
        fin=try pipeline("instanceVS","membraneFS")
        windshield=try pipeline("instanceVS","windscreenFS")
        dewdrop=try pipeline("instanceVS","dropFS")
        scene=try pipeline("sceneVS","sceneFS")
        figures=try pipeline("sceneVS","sceneFS",characters:true)
        hillPipe=try pipeline("sceneVS","sceneFS",kind:332)
        soil=try pipeline("sceneVS","sceneFS",kind:1)
        soilClip=try pipeline("sceneVS","sceneFS",kind:-3)
        coastPipe=try pipeline("sceneVS","sceneFS",kind:-13)
        coastClip=try pipeline("sceneVS","sceneFS",kind:-14)
        mountainPipe=try pipeline("sceneVS","sceneFS",kind:27)
        mountainClip=try pipeline("sceneVS","sceneFS",kind:-15)
        opaque=try pipeline("sceneVS","sceneFS",kind:-1)
        actors=try pipeline("sceneVS","sceneFS",characters:true,kind:-1)
        shadow=try pipeline("depthVS","depthFS",.invalid)
        sky=try pipeline("screenVS","skyFS")
        skyReflect=try pipeline("screenVS","skyFS",reflectSky:true)
        section=try pipeline("screenVS","caveFS")
        planet=try pipeline("screenVS","planetFS",.bgra8Unorm)
        post=try pipeline("screenVS","postFS",.bgra8Unorm)
        #if targetEnvironment(simulator)
        portraitPass=nil
        #elseif DETAIL_STUDY
        portraitPass=try pipeline("screenVS","portraitFS")
        #else
        portraitPass=try? pipeline("screenVS","portraitFS")
        #endif
        separate=try pipeline("screenVS","separateFS")
        aperture=try pipeline("screenVS","apertureFS")
        let state=MTLDepthStencilDescriptor()
        state.depthCompareFunction = .less; state.isDepthWriteEnabled=true
        guard let depthState=d.makeDepthStencilState(descriptor:state) else {throw CocoaError(.coderValueNotFound)}
        less=depthState
        state.isDepthWriteEnabled=false
        guard let test=d.makeDepthStencilState(descriptor:state) else {throw CocoaError(.coderValueNotFound)}
        readDepth=test
        state.depthCompareFunction = .equal
        guard let bgState=d.makeDepthStencilState(descriptor:state) else {throw CocoaError(.coderValueNotFound)}
        backgroundDepth=bgState
        particles=try pipeline("planktonVS","planktonFS")
        spray=try pipeline("sprayVS","sprayFS")
        let load=MTKTextureLoader(device:d)
        dermis=try load.newTexture(URL:url.appendingPathComponent("dermis.png"),
                                   options:[.SRGB:false,.origin:MTKTextureLoader.Origin.topLeft,.generateMipmaps:true])
        undertone=try load.newTexture(URL:url.appendingPathComponent("pigment.png"),
                                      options:[.SRGB:false,.origin:MTKTextureLoader.Origin.topLeft,.generateMipmaps:true])
        ocular=try load.newTexture(URL:url.appendingPathComponent("ocular.png"),
                                   options:[.SRGB:false,.origin:MTKTextureLoader.Origin.topLeft,.generateMipmaps:true])
        airVolume=try Self.daylight(d)
        flatVolume=try Self.windowLight(d)
        leaves=try leafTexture(load);needles=try cedarTexture(load)
        var materials=[URL]()
        for name in ["forest_ground_04","wood_table_001","rocky_terrain_02","grass_path_2","bark_brown_02","mossy_rock","weathered_brown_planks","stony_dirt_path","asphalt_02"] {
            for type in ["diff","nor_gl","arm"] {
                let fine=name=="stony_dirt_path"
                let soil=fine || name=="asphalt_02" || name=="forest_ground_04" || name=="grass_path_2"
                let resolution=fine && type != "arm" ? "4k":soil ? "2k":"1k"
                let path=url.appendingPathComponent(name+"_"+type+"_"+resolution+".jpg")
                materials.append(path)
            }
        }
        materials.append(url.appendingPathComponent("asphalt_02_disp_2k.jpg"))
        #if MOBILE
        (surfaceBank,maps)=try SurfaceBank.load(materials,commands)
        #else
        maps=try materials.map {try load.newTexture(URL:$0,options:[.SRGB:false,.generateMipmaps:true])}
        #endif
        var border=[P]()
        let m=Mesh(instanced:true); m.terrain(); m.nature{border.append($0)}
        perimeter=border
        worldBatch=Batch(m,d)
        water=try WaterSheet(d,m.riffles,lib,currents)
        fluid=try FluidSolver(d,lib)
        #if MOBILE
        shade=texture(2048,2048,.depth32Float)
        #else
        shade=texture(4096,4096,.depth32Float)
        #endif
    }
    #if !SAVER
    // A second optical centre needs its own depth, pose interpolation, mesh
    // rings, and camera caches. Share the library, uploaded landscape and
    // immutable pipelines. Both passes are encoded serially on one queue.
    private init(monitoring r:Renderer) {
        device=r.device;queue=r.queue
        leaves=r.leaves;needles=r.needles;airVolume=r.airVolume;flatVolume=r.flatVolume
        dermis=r.dermis;undertone=r.undertone;ocular=r.ocular
        soil=r.soil;soilClip=r.soilClip;coastPipe=r.coastPipe;coastClip=r.coastClip
        mountainPipe=r.mountainPipe;mountainClip=r.mountainClip;hillPipe=r.hillPipe
        scene=r.scene;figures=r.figures;opaque=r.opaque;actors=r.actors;shadow=r.shadow
        sky=r.sky;skyReflect=r.skyReflect;post=r.post;planet=r.planet;section=r.section
        separate=r.separate;aperture=r.aperture;portraitPass=r.portraitPass
        less=r.less;readDepth=r.readDepth;backgroundDepth=r.backgroundDepth
        particles=r.particles;spray=r.spray
        worldBatch=r.worldBatch;fittings=r.fittings;groom=r.groom;topsoil=r.topsoil
        meadow=r.meadow;patches=r.patches;water=r.water;fluid=r.fluid;currents=r.currents;gauze=r.gauze
        awns=r.awns;dewdrop=r.dewdrop;fin=r.fin;windshield=r.windshield
        pool=r.pool;film=r.film;splash=r.splash;orbital=r.orbital;monitorPipe=r.monitorPipe;joineryPipe=r.joineryPipe
        coast=r.coast;coastalGround=r.coastalGround;perimeter=r.perimeter;northernShore=r.northernShore
        coastalPerimeter=r.coastalPerimeter;seafloor=r.seafloor;tile=r.tile
        baySpan=r.baySpan;bayCenter=r.bayCenter;maps=r.maps
        #if MOBILE
        surfaceBank=r.surfaceBank
        #endif
        woodlandFloor=r.woodlandFloor;port=r.port;station=r.station;waterworksBatch=r.waterworksBatch
        tiles=r.tiles;parcelRoots=r.parcelRoots;forests=r.forests
        shade=texture(2048,2048,.depth32Float)
        depthOfField=false
        showLandscape=r.showLandscape
        distantFields=r.distantFields
    }
    func endMonitor() {
        monitorChannel=nil;received=nil;monitorTexture=nil;outdoor=nil;monitorFrames=0
        phone=nil;phoneDisplay=PhoneDisplay();handsetNotes=HandsetNotes()
    }

    // At most one image per simulated tick (10 Hz at 1x). A paused image
    // can be inspected from any desk angle without another outdoor draw.
    private func receive(_ world:World,_ room:RoomPlan?)->DeskScreen? {
        guard phone != nil || monitorChannel != nil,
              let room,let desk=room.computer,desk.model == .notebook else {return nil}
        let screen=phone != nil ? DeskScreen(phone:desk,room.shell):DeskScreen(desk,room.shell)
        guard dot(camera.eye-screen.center,screen.normal)>0.007 else {return nil}
        if let phone {
            guard desk.phone,phoneDisplay.load(device,phone,world,fraction) else {return nil}
            if phone.channel==nil {return screen}
        }
        guard let post=monitorChannel,Lookout.stations(world).contains(post) else {return nil}
        if outdoor==nil {
            outdoor=Renderer(monitoring:self)
            monitorTexture=texture(960,540,.bgra8Unorm)
        }
        guard let r=outdoor,let frame=monitorTexture else {return nil}
        if received?.post != post || received?.tick != world.tick {
            r.showLandscape=showLandscape
            r.camera=post.camera
            r.fraction=fraction
            r.studySunHour=studySunHour
            r.steadyDaylight=steadyDaylight
            // Only the closed, exterior world enters this pass. No HUD,
            // inspection state, secondary feed or saved recording.
            let command=r.draw(world,frame)
            command.label="Street view"
            command.commit()
            received=(post,world.tick)
            monitorFrames+=1
        }
        return screen
    }

    private func display(_ panel:DeskScreen,_ e:MTLRenderCommandEncoder,_ world:World) {
        let p=panel.center,x=panel.x,y=panel.y
        let facing=max(0,min(1,dot(normalize(camera.eye-p),panel.normal)))
        if let phone,let surface=phoneDisplay.image {
            pixels(e,surface,p,x,y,F(0,0,facing,1))
            guard phone.channel != nil,let frame=monitorTexture else {return}
            let rect=VillagePhone.movie,size=VillagePhone.size
            let dx=Float(rect.midX)*2/size.x-1,dy=1-Float(rect.midY)*2/size.y
            let window=p+x*dx+y*dy+panel.normal*0.00004
            let w=Float(rect.width)/size.x,h=Float(rect.height)/size.y
            pixels(e,frame,window,x*w,y*h,F(0,0,facing,2))
            return
        }
        guard let frame=monitorTexture,let post=monitorChannel else {return}
        let posts=Lookout.stations(world)
        guard let active=posts.firstIndex(of:post) else {return}
        pixels(e,frame,p,x,y,F(Float(active),Float(posts.count),facing,0))
    }

    private func pixels(_ e:MTLRenderCommandEncoder,_ frame:MTLTexture,_ p:V,_ x:V,_ y:V,_ indicator:F) {
        var corners=M(matrix*F(p-x-y,1),matrix*F(p+x-y,1),matrix*F(p-x+y,1),matrix*F(p+x+y,1))
        var light=indicator
        e.setDepthStencilState(less)
        e.setRenderPipelineState(monitorPipe)
        e.setVertexBytes(&corners,length:MemoryLayout<M>.stride,index:0)
        e.setFragmentTexture(frame,index:0)
        e.setFragmentBytes(&light,length:MemoryLayout<F>.stride,index:0)
        e.drawPrimitives(type:.triangleStrip,vertexStart:0,vertexCount:4)
    }
    #endif

    func texture(_ w:Int,_ h:Int,_ format:MTLPixelFormat)->MTLTexture {
        let desc=MTLTextureDescriptor.texture2DDescriptor(pixelFormat:format,width:w,height:h,mipmapped:false)
        desc.storageMode = .private; desc.usage=[.renderTarget,.shaderRead]
        return device.makeTexture(descriptor:desc)!
    }
    let portraitLens=PortraitLens()
    private(set) var portraitView:Camera?
    private(set) var opticalEye=V.zero
    // Unproject on the near plane. With a long lens the part between
    // the virtual eye and the player's orbit lies behind the photographer.
    func portraitRay(_ p:P)->(V,V) {
        let q=matrix.inverse*F(p.x,p.y,0,1)
        let start=q.xyz/q.w
        return (start,normalize(start-opticalEye))
    }
    private(set) var lastMagnification:Float=1
    var fixedMagnification:Float=1
    func clearPortrait() {portraitView=nil;portraitLens.end()}
    func draw(_ world:World,_ output:MTLTexture,portrait:Int?=nil,weatherFadeStep:Float=0)->MTLCommandBuffer {
        let savedView=camera
        dynamicSlot=(dynamicSlot+1)%3
        portraitView=nil
        var focal=fixedMagnification
        defer {if compareLineage != nil || portraitView != nil || focal != 1 {camera=savedView}}
        let w=output.width,h=output.height
        if color?.width != w || color?.height != h {
            outgoing=nil;captureTransition=false;farColor=nil;farBlur=nil;silk=nil;resolvedSaver=false
            color=texture(w,h,.rgba16Float); depth=texture(w,h,.depth32Float)
            ref=texture(w/2,h/2,.rgba16Float); refDepth=texture(w/2,h/2,.depth32Float)
        }
        #if !SAVER
        if let voyage,world.horizons.spaceTravel {
            opticalEye=voyage.camera.eye
            return orbital.draw(voyage,output,color,depth,queue,&matrix)
        }
        #endif
        var batches=[coast==nil ? worldBatch:(coastalGround ?? worldBatch)]
        let craters=world.impactCraters ?? []
        if world.setting.volcano {
            batches.removeAll()
            basin(&batches,world)
            for k in Trail.hubs.indices where world.hasTrails {
                let stage=world.districts?[k].key ?? 0
                let range=distance(camera.eye,Cone.point(Trail.hubs[k]))
                let near=range<110 || ((outposts[k]?.0 ?? 0)>50 && range<140)
                let key=stage+(near ? 100:0)
                if outposts[k]?.0 != key {
                    let mesh=Mesh();mesh.hamlet(k,stage,near)
                    outposts[k]=(key,Batch(mesh,device))
                }
                batches.append(outposts[k]!.1)
            }
        } else {
            if !world.hasBridge {
                let coastal = coast != nil
                if woodlandFloor==nil || coastal != bareCoast {
                    bareCoast=coastal
                    let m=Mesh(instanced:true)
                    m.terrain(coastal);m.nature(coastal,unbuilt:true)
                    woodlandFloor=Batch(m,device)
                }
                batches=[woodlandFloor!]
            }
            if let coast {
                batches.append(coast)
                if world.hasHarbour {
                    if port==nil {let m=Mesh(instanced:true);m.pier(false);port=Batch(m,device)}
                    batches.append(port!)
                }
            }
        }
        let identity:UInt64?=world.season==nil ? nil:world.setting.seed
        if layoutSeed != identity || layoutTerrain != world.setting.terrain {
            tiles.removeAll();parcelRoots.removeAll();layoutSeed=identity;layoutTerrain=world.setting.terrain
        }
        updateFootpaths(world)
        if let key=Roadside.Key(world,footpaths) {
            if roadside?.key != key {roadside=Roadside(world,footpaths,key,device)}
            if let roadside {batches.append(roadside.batch)}
        } else {roadside=nil}
        updatePaving(world)
        let line=Mesh.railwayStaticKey(world)
        if line>0 && compareLineage==nil && underground.mode==0 && globe==nil {
            if station?.0 != line {
                let rail=Mesh(instanced:true)
                rail.railwayStatic(world)
                station=(line,Batch(rail,device))
            }
            if let station {batches.append(station.1)}
        } else if line==0 {station=nil}
        let lights=picture?.windowLight ?? world.windowLight
        #if !SAVER
        let interior=picture==nil && compareLineage==nil && underground.mode==0 && globe==nil ?
            visiting.flatMap{RoomPlan(world,$0)}:nil
        let screen=receive(world,interior)
        let letters=handsetNotes.screens(device,world,interior,camera.eye,fraction)
        if interior==nil {openRoom=nil}
        #endif
        let extended=(airborne || (showLandscape && world.season != nil)) && !world.setting.volcano &&
            underground.mode==0 && compareLineage==nil && globe==nil
        if extended {
            let key=Hinterland(world,coastal:coast != nil,north:northernShore)
            if distantFields?.0 != key {
                let slopes=Mesh(instanced:true)
                key.build(slopes)
                var terrain=Batch(slopes,device)
                terrain.hills=true
                distantFields=(key,terrain)
            }
            if let distantFields {batches.append(distantFields.1)}
        } else if !showLandscape {distantFields=nil}
        var entries=[Int]()
        for j in world.lots.indices {
            if world.craterBlocksLot(j) {
                tiles[j]=nil
                parcelRoots[j]=nil
                continue
            }
            #if !SAVER
            if let room=interior,room.home.lot==j {
                let view=RoomCut(room,camera.eye)
                if openRoom?.0 != view {
                    let slice=Mesh(instanced:true)
                    Joinery(m:slice,cut:view).shell(world)
                    var batch=Batch(slice,device)
                    batch.parcels=view.classified(slice,batch.parcels)
                    openRoom=(view,batch,slice.displayLights)
                }
                if let openRoom {batches.append(openRoom.1)}
                if room.shell.upper || (view.walls & 1)==0 {entries.append(j)}
                continue
            }
            #endif
            let lot=world.lots[j]
            let tent=world.season?.camp==j && world.season?.settled==nil
            let vine=Pergola.view(world,j)
            let key:Int
            if lot.key==0 {
                key=tent ? -1:world.season != nil ? -2:0
            } else {
                let days=world.season == nil ? 0:max(0,min(63,lot.work))
                let parcel=(lot.key*64+days)*6+vine.rawValue
                // Roof choice survives era changes. Keep the scaffolding and
                // intermediate exterior in sync on a reverse seek as well.
                let project=lot.renewal
                let stage=((project?.target.rawValue ?? 0)*16+(project?.days ?? 0))*16+(project?.remaining ?? 0)
                key=(parcel*5+(lot.homeStyle?.rawValue ?? 0))*1280+stage
            }
            let entry=lights != nil && world.builtDoor(j)
            if entry {entries.append(j)}
            let sculptKey = (world.season != nil && lot.key == 0 && world.hasTerrainSculpt)
                ? world.woodlandSculptKey(for: j) : 0
            let tileKey=entry ? key+1_000_000_000_000:key
            if tiles[j]?.0 != tileKey || tileSculptKeys[j] != sculptKey {
                let mesh=Mesh(instanced:true)
                parcelRoots[j]=nil
                if key == -1 {
                    mesh.camp(world.site(j))
                } else if world.season != nil && lot.key==0 {
                    parcelRoots[j]=mesh.woodland(j,world,footpaths,paving)
                } else if world.season != nil {
                    mesh.accessibleEntry=entry
                    mesh.build(j,world)
                } else {mesh.plot(j,lot,world.site(j),vine)}
                if entry {
                    let wood=lot.use == .home && [.thatch,.tile].contains(world.visibleHomeStyle(at:j))
                    mesh.entranceHall(world.threshold(at:j),wood)
                }
                tiles[j]=(tileKey,Batch(mesh,device))
                tileSculptKeys[j]=sculptKey
            }
            var batch=tiles[j]!.1
            batch.field=world.farmVisualState(j)
            batches.append(batch)
        }
        let fixedStreets=world.season == nil ? world.era>0:world.era>=3
        if fixedStreets && road?.0 != world.era {
            let roads=Mesh(instanced:true); roads.streets(world.era,paving)
            road=(world.era,Batch(roads,device))
            impactRoad=nil
        }
        if let road,fixedStreets {
            if craters.isEmpty {batches.append(road.1)}
            else {
                if impactRoad?.craters != craters {
                    let roads=Mesh(instanced:true)
                    roads.streets(world.era,paving,craters:craters)
                    impactRoad=(craters,Batch(roads,device))
                }
                if let impactRoad {batches.append(impactRoad.batch)}
            }
        }
        let wwKey=Mesh.waterworksStaticKey(world)
        if wwKey>0 {
            if waterworksBatch?.0 != wwKey {
                let ww=Mesh(instanced:true); ww.waterworksStatic(world)
                waterworksBatch=(wwKey,Batch(ww,device))
            }
            if let waterworksBatch { batches.append(waterworksBatch.1) }
        } else { waterworksBatch=nil }
        let urban=fixedStreets && world.era>=3
        if urban,let slot=batches.firstIndex(where:{$0.groundGrid != nil}) {
            if grading?.source !== batches[slot].verts || grading?.layout != paving?.layout {
                grading=Grading(batches[slot],paving,device)
            }
            if let grading {
                batches[slot].verts=grading.modified
                batches[slot].parcels=grading.parcels
            }
        } else {grading=nil}
        let sculptRev = world.terrainSculpt?.revision ?? 0
        let sculptTiles = world.terrainSculpt?.tiles ?? []
        if world.hasDeformedTerrain,let slot=batches.firstIndex(where:{$0.groundGrid != nil}) {
            if impactLand?.source !== batches[slot].verts || impactLand?.craters != craters
                || impactLand?.sculptRevision != sculptRev || impactLand?.sculptTiles != sculptTiles {
                impactLand=ImpactLand(batches[slot],world,craters,device)
            }
            if let impactLand {batches[slot]=impactLand.batch}
        } else {impactLand=nil}
        let dynamic=Mesh(instanced:true,strands:groom != nil)
        swap(&dynamic.v,&points);swap(&dynamic.i,&order)
        defer {
            if dynamic.v.capacity*MemoryLayout<Vertex>.stride+dynamic.i.capacity*4<=100*1024*1024 {
                dynamic.v.removeAll(keepingCapacity:true)
                dynamic.i.removeAll(keepingCapacity:true)
                swap(&dynamic.v,&points);swap(&dynamic.i,&order)
            }
        }
        #if DETAIL_STUDY || !SAVER
        stageClock?.lap("land")
        #endif
        dynamic.fineRoots=groom?.brows != nil && groom?.portrait != nil
        if let portrait,world.people.indices.contains(portrait),world.people[portrait].passage==nil,camera.radius<1.88,
           compareLineage==nil,underground.mode==0 {
            dynamic.inspectIndex=portrait
            dynamic.closePortrait=camera.radius<1.24
        }
        if animalWorld != world.setting.seed || world.tick < (previousTick ?? world.tick) {
            poses=PoseHistory()
            animalWorld=world.setting.seed
        }
        previousTick=world.tick
        dynamic.poseHistory=poses
        dynamic.plumageView=ViewCone(camera,w,h,.zero)
        dynamic.paving=paving
        blast=dynamic.effects(world,fraction,camera.eye,meteorDebris)
        #if DETAIL_STUDY || !SAVER
        stageClock?.lap("fx")
        #endif
        #if DETAIL_STUDY
        dynamic.lifeClock=stageClock
        #endif
        if !entries.isEmpty {
            var openings=[Int:Float]()
            for p in world.people {
                if let e=p.passage,!e.inside,world.builtDoor(e.lot) {
                    openings[e.lot]=DoorMotion(p,e,world,picture==nil ? fraction:1,paving).open
                }
            }
            for j in entries {
                let multi=world.lots[j].use != .home
                let style=world.visibleHomeStyle(at:j)
                dynamic.slidingDoor(world.threshold(at:j),openings[j] ?? 0,
                    !multi && (style == .thatch || style == .tile),multi || style != .thatch,multi)
            }
        }
        dynamic.life(world,fraction,camera.eye,glance,picture,picture==nil ? deliveryMotion:nil)
        #if !SAVER
        stageClock?.lap("outside")
        interior?.drawResidents(dynamic,world,fraction,camera.eye,parallel:directJoinery)
        stageClock?.lap("home")
        #endif
        if let center=dynamic.faceCenter,let index=dynamic.inspectIndex {
            // Keep the operator's zoom and viewing direction. At close range
            // the face is a more useful pivot than the standing hip, even
            // when the observed person crouches over a cup.
            let amount=smooth(1.88,0.74,camera.radius)
            camera.center+=amount*(center-camera.center)
            let moment=world.seconds+(fraction-1)*0.1
            camera=portraitLens.view(camera,world,index,dynamic,moment)
            portraitView=camera
            focal=portraitLens.available(camera,world,index,dynamic,moment)
        }
        if world.setting.coastline {dynamic.marine(world,world.seconds+(fraction-1)*0.1)}
        if world.waterworksSpec.active {dynamic.waterworksWater(world)}
        let sweptStart=dynamic.gauze?.i.count ?? 0
        if compareLineage==nil && underground.mode==0 && globe==nil {
            Airliners.draw(dynamic,world,camera,fraction)
            dynamic.railway(world,fraction)
            if world.horizons.airShuttle {AirShuttle(world,fraction).draw(dynamic,camera)}
            if world.horizons.solarStation {StationPower.meter(dynamic,world,camera.eye)}
            dynamic.streetEquipment(world,camera.eye,fraction)
        }
        let sweptEnd=dynamic.gauze?.i.count ?? 0
        #if DETAIL_STUDY
        stageClock?.actor("marine")
        #endif
        #if DETAIL_STUDY || !SAVER
        stageClock?.lap("pose")
        #endif
        #if DETAIL_STUDY
        if isolate != nil {batches.removeAll()}
        let actorsMesh=isolate ?? dynamic
        #else
        let actorsMesh=dynamic
        #endif
        lastBeetleTrunk = nil
        if compareLineage == nil, let trunk = SummerBeetle.findMapleTrunk(in: batches.first?.parts) {
            lastBeetleTrunk = trunk
            SummerBeetle.place(actorsMesh, world, trunk, world.seconds + (fraction - 1) * 0.1)
        }
        if !actorsMesh.i.isEmpty || !actorsMesh.parts.isEmpty {
            let (vb,ib)=uploadMesh(actorsMesh,&actorVerts,&actorIndices)
            batches.append(Batch(actorsMesh,device,dynamic:true,reusedVerts:vb,reusedIndices:ib))
        }
        #if DETAIL_STUDY || !SAVER
        stageClock?.lap("upload")
        #endif
        if let id=compareLineage {
            let plate=Mesh(instanced:true)
            if plate.specimens(world,id) {
                batches=[Batch(plate,device)]
                camera=Camera(center:V(0,1,0),yaw:0,pitch:1.55,radius:0.156)
            }
        }
        let orbit=camera,apparentRadius=camera.radius
        if focal>1 {camera.radius += (focal-1)*PortraitLens.plane(apparentRadius)}
        lastMagnification=focal
        let a=((studySunHour ?? (steadyDaylight ? 13:world.hour))-6)*tau/24, altitude=sin(a)+((picture?.sunlight ?? world.daylight)-12)*0.068
        let sun=normalize(V(-cos(a),max(0.11,altitude),0.48))
        var focus=world.setting.volcano && length(camera.center)>40 ? floor(camera.center/8)*8:V.zero
        var reach:Float=39
        if coast != nil && !world.setting.volcano {
            // The bay extends 48 metres beyond the river. Move the map
            // south with the lens. Keep it stationary on the village.
            let survey=smooth(39,118,camera.radius)
            let towardsBay=smooth(3,32,-camera.center.z)
            focus=(camera.center*towardsBay)*(1-survey)+V(0,0,-24)*survey
            reach+=33*survey
        }
        var light=coast==nil ?
            M(diagonal:F(1/39,1/39,-1/150,1))*look(focus+sun*72,focus):
            M(diagonal:F(1/reach,1/reach,-1/180,1))*look(focus+sun*84,focus)
        if coast != nil {
            light.columns.3.x=(light.columns.3.x*2048).rounded()/2048
            light.columns.3.y=(light.columns.3.y*2048).rounded()/2048
        }
        let clearance=dynamic.inspectIndex.map{portraitLens.clearance(world.people[$0],apparentRadius)} ?? 0
        #if DETAIL_STUDY
        var proj=orbit.vp(Float(w)/Float(h),clearance:clearance,magnification:focal)
        proj.columns.2.x -= 2*rasterPhase.x/Float(w)
        proj.columns.2.y += 2*rasterPhase.y/Float(h)
        #else
        let proj=orbit.vp(Float(w)/Float(h),clearance:clearance,magnification:focal)
        #endif
        var shake=V.zero
        if let quake=world.hazards.last(where:{$0.kind==6}) {
            let age=Float(world.tick-quake.tick)*0.1+fraction*0.1
            shake=V(sin(age*47),cos(age*39),sin(age*56))*quake.intensity*exp(-age*0.78)*0.137
        }
        let vp=proj*look(camera.eye+shake,camera.center+shake)
        let mirror=vp*M(diagonal:F(1,-1,1,1))
        matrix=vp
        opticalEye=camera.eye+shake
        let weather=world.atmosphere ?? Atmosphere()
        let closeup = depthOfField && underground.mode==0 && compareLineage==nil &&
                      !showWater && globe==nil && transition==0 && apparentRadius<4.8
        let radius=apparentRadius
        let lensSize:Float = closeup ? min(0.014,0.006/max(0.25,radius))*Float(h) : 0
        let power=smooth(4.8,1.95,radius)*smooth(1.1,3.3,lensSize)
        let lens = F(lensSize,power,camera.radius+min(0.24,0.065+0.061*radius),world.season==nil ? 0:footpathMask != nil ? 3:world.hasPaths ? 2:1)
        var contacts=[F.zero]
        if compareLineage==nil && camera.radius<10 && !dynamic.footprints.isEmpty {
            let eye=camera.eye
            let close=dynamic.footprints.sorted{distance_squared(eye,$0.center)<distance_squared(eye,$1.center)}
            for item in close.prefix(6) {
                let opacity=smooth(7,3.2,distance(eye,item.center))*smooth(10,6,radius)
                if opacity>0 {item.write(&contacts,opacity);contacts[0].x+=1}
            }
        }
        #if !SAVER
        if let plan=interior,displaySpill {
            // Contacts begin with the number of feet and their variable
            // length records. Store the light start index, then the count.
            var lamps=openRoom?.2 ?? []
            if let desk=plan.computer,desk.model == .notebook,
               monitorChannel != nil,phone==nil,!desk.on {
                let screen=DeskScreen(desk,plan.shell)
                lamps.append(DisplayLight(center:screen.center,x:screen.x,y:screen.y,
                                          emission:V(0.403,0.504,0.536)))
            }
            lamps.append(contentsOf:dynamic.displayLights)
            if !lamps.isEmpty {
                contacts[0].y=Float(contacts.count)
                for patch in lamps.prefix(16) {
                    patch.write(to:&contacts)
                    contacts[0].z+=1
                }
                assert(contacts.count*MemoryLayout<F>.stride<4096)
            }
        }
        #endif
        let rainTarget:Float=world.rain ? 1:0
        let currentWeatherKey=WeatherBlendKey(seed:world.setting.seed,era:world.era,volcano:world.setting.volcano,
            coastline:world.setting.coastline,wilderness:world.isWilderness,underground:underground.mode,globe:globe != nil)
        let continuousWeather=weatherFadeStep>0 && weatherFadeStep.isFinite &&
            rainLinear>=0 && weatherKey==currentWeatherKey &&
            world.tick>=weatherLastTick &&
            compareLineage==nil && transition==0 && !captureTransition
        if continuousWeather {
            let step=min(1,weatherFadeStep/Self.rainFadeDuration)
            if rainTarget>rainLinear {rainLinear=min(rainTarget,rainLinear+step)}
            else if rainTarget<rainLinear {rainLinear=max(rainTarget,rainLinear-step)}
        } else {
            rainLinear=rainTarget
        }
        weatherKey=currentWeatherKey
        weatherLastTick=world.tick
        let rain:Float=rainLinear<=0 ? 0:(rainLinear>=1 ? 1:smooth(0,1,rainLinear))
        var u=Uniforms(vp:mirror,light:light,mirror:mirror,inv:mirror.inverse,eye:F(camera.eye*V(1,-1,1),-1),
                       sun:F(sun,smooth(-0.16,0.22,altitude)),time:F(world.seconds+(fraction-1)*0.1,rain,altitude,world.hour),
                       screen:F(Float(w),Float(h),apparentRadius,Float(world.era)),blast:blast,preview:preview,globe:F(Float(globe?.lat ?? 0),Float(globe?.lon ?? 0),Float(globe?.zoom ?? 1),Float(globe?.width ?? 16)),stage:F(transition,world.setting.volcano ? 1:0,world.tide,coast==nil ? 0:1),cave:F(Float(underground.mode),underground.cut,Float(world.reservoir.flux),reportHUD != nil || !caption.isEmpty ? 2:showScale ? 1:0),
                       moisture:F(world.reservoir.wetTop,world.reservoir.wetMid,world.reservoir.wetDeep,Float(world.reservoir.fast)),
                       drip:F(world.reservoir.drops,showWater ? 1:0,Float(world.tick%10)*0.1+fraction*0.1,Float(world.reservoir.slow)),
                       air:F(Float(weather.cloud),Float(weather.evaporation),Float(weather.wind),Float(weather.high)),saver:saver,lens:lens)
        u.optics.x=focal
        do {
            let wAlt=max(-1,min(1,altitude))
            let wSunVis=smooth(-0.03,0.16,wAlt)
            let wLowSun=(1-smooth(0.04,0.52,max(0,wAlt)))*smooth(-0.15,0.04,wAlt)
            let wTwilight=smooth(-0.19,-0.02,wAlt)*(1-smooth(0,0.22,wAlt))
            let wCloudMass=smooth(0.05,4.9,Float(weather.cloud))
            let wOvercast=sat(max(wCloudMass,rain*0.94))
            let wWetAir=(1-rain)*sat(smooth(0.55,0.96,world.reservoir.wetTop)*(0.55+0.45*smooth(0.04,0.16,Float(weather.evaporation))))
            let wDirectClear=(1-0.60*wCloudMass*wCloudMass)*(1-0.85*rain)*wSunVis
            u.survey.x=extended ? 1:0
            u.survey.z=extended ? Hinterland.cultivation(world):0
            u.survey.w=Float(world.month)
            let wVista:Float=underground.mode>0 ? 0:u.survey.x==1 ? 1:
                (world.setting.volcano ? (1-smooth(420,1100,apparentRadius)):
                 (1-smooth(52,94,apparentRadius))*(1-smooth(38,66,abs(camera.eye.y))))
            let warmSun=V(1.60,0.74,0.34)+(V(1.10,0.84,0.68)-V(1.60,0.74,0.34))*(wOvercast*0.72)
            let wLight=V(1.23,1.08,0.84)+(warmSun-V(1.23,1.08,0.84))*wLowSun
            let lowMix=wLowSun*(1-wOvercast*0.75)
            let duskMix=wTwilight*(1-wSunVis)*0.78
            let coverMix=smooth(0.15,1,wOvercast)
            let cloudTop=V(0.43,0.47,0.52)+(V(0.28,0.33,0.39)-V(0.43,0.47,0.52))*rain
            func topAt(_ sunSide:Float)->V {
                let clearTop=V(0.53,0.61,0.73)
                let lowTop=V(0.33,0.43,0.66)+(V(0.56,0.44,0.38)-V(0.33,0.43,0.66))*(sunSide*0.55)
                var top=clearTop+(lowTop-clearTop)*lowMix
                let duskTop=V(0.19,0.27,0.46)+(V(0.42,0.31,0.33)-V(0.19,0.27,0.46))*(sunSide*0.35)
                top+=(duskTop-top)*duskMix
                top+=(cloudTop-top)*(coverMix*0.82)
                top+=(top*V(0.96,1.01,1.06)-top)*(wWetAir*0.35)
                return top
            }
            let wTop0=topAt(0),wTop1=topAt(1)
            var wBot=V(0.21,0.202,0.18)+(V(0.22,0.185,0.155)-V(0.21,0.202,0.18))*lowMix
            let cloudBot=V(0.17,0.175,0.17)+(V(0.12,0.135,0.145)-V(0.17,0.175,0.17))*rain
            wBot+=(cloudBot-wBot)*(coverMix*0.75)
            let sunXZ=normalize(P(sun.x+1e-5,sun.z))
            let dappleStrength:Float=(underground.mode>0 || showWater) ? 0:wCloudMass*wVista*(1-0.65*rain)
            let skyAngle=asin(wAlt)/Float.pi
            let skyBelow=skyAngle<0
            let skyF=sat(abs(skyAngle)*(skyBelow ? 15:2))
            let skyB:Float=skyBelow ? 0.25:0.10
            let skyT=2*skyF/(skyB+sqrt(skyB*skyB+4*(1-skyB)*skyF))
            let skyLutZ=(16+(skyBelow ? -16:47)*skyT+0.5)/64
            u.wState=F(wOvercast,wDirectClear,wWetAir,wVista)
            u.wSun=F(wLight,1.13*wDirectClear)
            u.wTop=F(wTop0,0.72+0.08*wOvercast-0.10*rain)
            u.wBot=F(wBot,0.08*(1-wOvercast))
            u.wTopSun=F(wTop1-wTop0,wLowSun)
            u.wAux=F(sunXZ.x,sunXZ.y,dappleStrength,skyLutZ)
        }
        // The saver receives only the public light level. The inside
        // camera still uses the shaded household lamp independently.
        if lights != nil {
            u.survey.y=world.blackout ? 1:world.horizons.recovery ? 0.52:0
        }
        if u.sun.w<1 && radius<14 && u.survey.y<1 {
            var paper=Lanterns()
            for batch in batches {
                if let parts=batch.parts {paper.collect(parts,camera.center)}
            }
            (u.porch,u.outward)=paper.exposure(radius)
        }
        let bayDive=coast != nil && camera.eye.z < -34 && camera.eye.z > -84 &&
            abs(camera.eye.x)<36 && camera.eye.y<world.tide
        let channelDive=camera.eye.y<0 && abs(camera.eye.x-stream(camera.eye.z))<1.95 && abs(camera.eye.z)<34
        if (bayDive || channelDive) && underground.mode==0 && !world.setting.volcano {
            // Leave room for reflection rays deflected at the edge of
            // the frame. Expand the culling volume by the same factor.
            u.dive=F(bayDive ? 2:1,1.65,0,0)
            if bayDive {u.eye.y+=world.tide*2}
            let angle=1/u.dive.y
            u.vp=M(diagonal:F(angle,angle,1,1))*mirror
            u.mirror=u.vp;u.inv=u.vp.inverse
        }
        #if DETAIL_STUDY
        if water.ripples.flat {u.dive.z=1}
        #endif
        let distanceToStream=abs(camera.center.x-stream(camera.center.z))
        if u.dive.x==0 && underground.mode==0 && compareLineage==nil &&
            !world.setting.volcano && globe==nil && transition==0 {
            let focus=(1-smooth(1.78,2.57,distanceToStream))*(1-smooth(0.33,0.84,abs(camera.center.y)))
            let elevation=smooth(0.013,0.052,camera.eye.y+shake.y)*(1-smooth(26,29,abs(camera.center.z)))
            u.dive.w=focus*elevation*(1-smooth(1.15,2.79,camera.radius))
        }
        #if DETAIL_STUDY
        if noRefraction {u.dive.w=0}
        #endif
        // Negative Z selects the beach, positive Z the flat study. The
        // river's W projection is zero over the tidal length of the bay.
        if u.dive.z==0 && u.dive.x==0 && coast != nil && !world.setting.volcano &&
            underground.mode==0 && compareLineage==nil && globe==nil && transition==0 {
            let q=camera.center
            let area=smooth(30.2,32,-q.z)*(1-smooth(36,38,-q.z))
            let range=(1-smooth(1.49,3.68,camera.radius))*smooth(0.03,0.24,camera.eye.y-world.tide)
            u.dive.z = -area*range
            #if DETAIL_STUDY
            if noRefraction {u.dive.z=0}
            #endif
        }
        // Retain the HDR scene for the whole near drinking stroke. Avoid
        // creating a new 4K texture every time the column pinches off.
        #if targetEnvironment(simulator)
        // streamFS reads this image in place of tile memory even at a distance.
        let throughLap=true
        if behindImage?.width != w || behindImage?.height != h {
            behindImage=texture(w,h,.rgba16Float)
        }
        #else
        let throughLap=dynamic.lapCenters.contains{distance_squared($0,camera.eye)<1.44}
        #endif
        let wantsFluid = underground.mode == 0 && compareLineage == nil && globe == nil
            && world.terrainSculpt != nil && !world.setting.volcano
        if u.dive.w>0 || u.dive.z<0 || throughLap || (wantsFluid && u.dive.x == 0) {
            if bedImage?.width != w || bedImage?.height != h {
                bedImage=texture(w,h,.rgba16Float)
            }
        } else {bedImage=nil}
        if let levels=lights,levels.count==36,world.lots.count==36 {
            func group(_ i:Int)->F {
                var r=F(repeating:-1)
                for k in 0...3 where world.builtDoor(i+k) {r[k]=Float(levels[i+k])/255}
                return r
            }
            u.room=(group(0),group(4),group(8),group(12),group(16),group(20),group(24),group(28),group(32))
        }
        #if !SAVER
        if let cut=openRoom?.0 {interior?.light(&u,cut,world.roomLight)}
        #endif
        if let train=Railway.run(world,fraction) {u.rail=train.light}
        if let paving {u.lights=paving.lights}
        if u.survey.y>=1 {u.lights = .zero}
        if world.era==4 && compareLineage==nil {
            for i in 0..<14 where paving?.permitsCar(i) != false {
                u.cars[i/4,i%4]=MotorPose(i,u.time.x).p.x
            }
        }
        let cmd=queue.makeCommandBuffer()!
        let fluidActive = wantsFluid && fluid.update(cmd, world, substeps: fluidSubsteps)
        let summer = Self.summerFactor(world)
        let motesStrength: Float = (underground.mode == 0 && compareLineage == nil && globe == nil
            && !world.setting.volcano && u.dive.x == 0 && !world.rain && summer > 0.15 && u.sun.w > 0.25)
            ? summer * (1 - smooth(12, 28, apparentRadius)) * smooth(0.25, 0.7, u.sun.w) : 0
        u.fluid = F(fluidActive ? 1 : 0, summer, motesStrength, Float(sculptPreviewMode))
        if let p=patches.pass(device,camera.eye,&u) {
            #if DETAIL_STUDY || !SAVER
            stageClock?.mark("sunpatch",p)
            #endif
            if let pass=cmd.makeRenderCommandEncoder(descriptor:p) {
                patches.draw(pass,&u,water.rapids);pass.endEncoding()
            } else {u.sunGrid = .zero}
        }
        // A saver dissolve must start with the same light and hair as
        // the previous frame. Exchange the finished linear frames instead
        // of copying the opaque scene before lens and hair composition.
        if captureTransition && resolvedSaver {
            swap(&silk,&outgoing)
            captureTransition=false
        }
        resolvedSaver=false
        if captureTransition,let color,let copy=cmd.makeBlitCommandEncoder() {
            if outgoing==nil {outgoing=texture(w,h,.rgba16Float)}
            copy.copy(from:color,to:outgoing!)
            copy.endEncoding()
            captureTransition=false
        }
        if outgoing==nil {u.saver.z=1}
        if saver.x<=0 && world.season != nil && !world.hasBridge {u.saver.w=1}
        var overlay=false
        func encoder(_ target:MTLTexture?,_ z:MTLTexture?,resume:Bool=false,clear:MTLClearColor?=nil)->MTLRenderCommandEncoder {
            let p=MTLRenderPassDescriptor()
            if let target {
                let veil=(overlay || resolvedSaver) && target === output
                let screen=p.colorAttachments[veil ? 1:0]!
                screen.texture=target
                if let clear,!resume {
                    screen.loadAction = .clear
                    screen.clearColor=clear
                } else {
                    screen.loadAction = resume ? .load:.dontCare
                }
                screen.storeAction = .store
                if veil {
                    let layer=p.colorAttachments[0]!
                    layer.texture=silk
                    layer.loadAction = .clear
                    layer.clearColor=MTLClearColor(red:0,green:0,blue:0,alpha:0)
                    layer.storeAction = resolvedSaver ? .store:.dontCare
                }
            }
            if let z {
                p.depthAttachment.texture=z; p.depthAttachment.loadAction = resume ? .load:.clear; p.depthAttachment.storeAction = .store
            }
            #if DETAIL_STUDY || !SAVER
            if let clock=stageClock {
                let name:String
                switch target {
                case nil:name=z === solarDepth ? "detail":"shadow"
                case let q where q === ref:name="reflection"
                case let q where q === waterMirror:name="basin"
                case let q where q === color:name=resume ? "water":"main"
                case let q where q === farColor:name="split"
                case let q where q === farBlur:name="blur"
                default:name="display"
                }
                clock.mark(name,p)
            }
            #endif
            let e=cmd.makeRenderCommandEncoder(descriptor:p)!
            e.setVertexBytes(&u,length:MemoryLayout<Uniforms>.stride,index:1)
            e.setFragmentBytes(&u,length:MemoryLayout<Uniforms>.stride,index:1)
            e.setVertexTexture(maps[27],index:8)
            return e
        }
        let lensView=ViewCone(camera,w,h,shake,refraction:u.dive.w,magnification:focal)
        let reflected=u.dive.x>0 ? ViewCone(camera,w,h,shake,extra:u.dive.y,magnification:focal):lensView
        // One extra plane only when the water actually occupies a significant
        // area, above its rim. A second bowl at another height uses the sky.
        if underground.mode==0 && compareLineage==nil {
            var peak:Float=119
            for part in dynamic.parts where part.shape == .basinWater || part.shape == .springWater {
                let broad=part.shape == .springWater
                let point=part.transform.anchor.xyz,d=point-lensView.eye
                let z=dot(d,lensView.direction)
                if d.y >= -0.012 || !lensView.sees(d,z,broad ? 0.247:0.163) {continue}
                let size=(broad ? 0.248:0.316)*lensView.scale/max(0.12,z)
                if size>peak {
                    peak=size
                    u.wash=F(point,smooth(119,248,size)*smooth(0.012,0.082,-d.y))
                }
            }
        }
        // Share the extra planar pass with the basin. When a basin fills
        // the view it wins and puddles fall back to the overcast sky.
        var pools=underground.mode==0 && compareLineage==nil ?
            RainPool.pools(world,lensView,footpaths,rain:rain):[]
        #if DETAIL_STUDY
        if hidePools {pools=[]}
        poolSites=pools
        let poolMirror = !hideLivePool
        #else
        let poolMirror=true
        #endif
        let pressure=poses.pressure.sample(u.time.x,dynamic.footprints,pools)
        #if DETAIL_STUDY
        poolRings=pressure
        #endif
        if poolMirror,u.wash.w==0,let site=pools.min(by:{distance_squared($0.xyz,lensView.eye)<distance_squared($1.xyz,lensView.eye)}) {
            let distance=length(site.xyz-lensView.eye)
            let size=lensView.scale*0.54/max(0.033,distance)
            u.wash=F(site.xyz,site.w*smooth(90,216,size))
        }
        if urban && rain>0.001 && u.wash.w==0 && underground.mode==0 && compareLineage==nil {
            u.wash=RoadBed.mirror(lensView,paving)
            u.wash.w*=rain
        }
        let outerApron = !world.setting.volcano && underground.mode==0 &&
            (extended || (1-smooth(52,94,apparentRadius))*(1-smooth(38,66,abs(camera.eye.y)))>=0.55)
        let roomLight=SectionSight(u,camera.eye)
        fittings.prepare(batches,lensView,shelf:coast==nil ? nil:world.tide,urban:urban,plan:paving,outerShore:outerApron,section:roomLight)
        if u.wash.w<=0 && underground.mode==0 && compareLineage==nil && u.dive.x==0 && camera.radius<14 {
            u.pane=fittings.windowPlane(lensView)
            u.pane.y*=1-smooth(9,14,camera.radius)
        }
        #if DETAIL_STUDY
        currentPane=u.pane
        #endif
        if u.wash.w>0 || u.pane.y>0 {
            if waterMirror?.width != w/3 || waterMirror?.height != h/3 {
                waterMirror=texture(max(1,w/3),max(1,h/3),.rgba16Float)
                waterDepth=texture(max(1,w/3),max(1,h/3),.depth32Float)
            }
        } else if waterMirror != nil {
            waterMirror=nil;waterDepth=nil
        }
        #if DETAIL_STUDY || !SAVER
        stageClock?.lap("placement")
        #endif
        let s=encoder(nil,shade)
        s.setRenderPipelineState(shadow); s.setDepthStencilState(less)
        s.setFragmentTexture(leaves,index:23);s.setFragmentTexture(needles,index:24)
        s.setDepthBias(0.00001,slopeScale:1.5,clamp:0.001)
        var shadowField=F.zero
        for batch in batches {
            let next=batch.field ?? .zero
            if next != shadowField {
                u.field=next;shadowField=next
                s.setVertexBytes(&u,length:MemoryLayout<Uniforms>.stride,index:1)
            }
            batch.draw(s)
        }
        if shadowField != .zero {
            u.field = .zero
            s.setVertexBytes(&u,length:MemoryLayout<Uniforms>.stride,index:1)
        }
        fittings.encode(s,primary:false,depth:true,shadowCenter:focus,shadowReach:reach)
        s.endEncoding()
        #if DETAIL_STUDY || !SAVER
        stageClock?.lap("shadow")
        #endif
        var outdoor=underground.mode==0 && compareLineage==nil
        #if DETAIL_STUDY
        outdoor=outdoor && !farShadowsOnly
        currentWindow=nil
        let all=allCasters
        #else
        let all=false
        #endif
        if outdoor,let frame=NearSun(camera,sun,u.sun.w,rain) {
            if solarDepth==nil {solarDepth=texture(NearSun.span,NearSun.span,.depth32Float)}
            u.spot=frame.transform;u.penumbra=frame.settings
            u.light=frame.transform
            let local=encoder(nil,solarDepth)
            local.setRenderPipelineState(shadow)
            local.setDepthStencilState(less)
            local.setFragmentTexture(leaves,index:23);local.setFragmentTexture(needles,index:24)
            local.setDepthBias(0.000002,slopeScale:1.05,clamp:0.00031)
            var nearField=F.zero
            for batch in batches {
                let next=batch.field ?? .zero
                if next != nearField {
                    u.field=next;nearField=next
                    local.setVertexBytes(&u,length:MemoryLayout<Uniforms>.stride,index:1)
                }
                var relief:SoilWindow?
                if batch.groundGrid != nil {
                    relief=topsoil.encode(local,batch,&u,lensView,footpathMask ?? maps[0],caster:frame,keep:all)
                    if relief != nil {local.setRenderPipelineState(shadow)}
                }
                batch.cast(local,frame,all,relief)
            }
            if nearField != .zero {
                u.field = .zero
                local.setVertexBytes(&u,length:MemoryLayout<Uniforms>.stride,index:1)
            }
            u.light=light
            fittings.cast(local,frame,all,lensView)
            if let meadow,let batch=batches.first(where:{$0.groundGrid != nil}) {
                var beam=u
                beam.eye=F(lensView.eye,1)
                beam.vp=frame.transform
                meadow.draw(local,batch,world,paving,&beam,topsoil.ridges,footpathMask ?? maps[0],contacts,shadow:true)
            }
            local.endEncoding()
            #if DETAIL_STUDY
            currentWindow=frame.settings
            #endif
            #if DETAIL_STUDY || !SAVER
            stageClock?.lap("detail")
            #endif
        }
        let dryBanks=outdoor && !fluidActive && clearance<=0.076 && camera.radius<30 && u.dive.w==0 &&
            batches.first?.groundGrid != nil
        let window=u.dive.x>0 ? MTLScissorRect(x:0,y:0,width:ref.width,height:ref.height):
            WaterSheet.mirrorWindow(vp,lensView,world.setting.volcano,coast != nil,world.tide,
                                            ref.width,ref.height,bankOcclusion:dryBanks)
        #if DETAIL_STUDY
        mirrorPercent=window.map{Float($0.width*$0.height)*100/Float(ref.width*ref.height)} ?? 0
        #endif
        var washArea:MTLScissorRect?
        if let image=waterMirror {
            washArea=fittings.closeMirrorWindow(vp,u,image.width,image.height)
        }
        #if DETAIL_STUDY
        if WaterSheet.fullMirror {washArea=nil}
        closeMirror=F(u.wash.y,u.wash.w,u.pane.y,0)
        if let a=washArea,let image=waterMirror {
            closeMirror.w=Float(a.width*a.height)*100/Float(image.width*image.height)
        }
        #endif
        for pass in 0...2 {
            if pass==0 && window==nil {continue}
            let main=pass==2,basin=pass==1
            let pane=basin && u.pane.y>0
            let panel=WindowPlane(axis:V(u.pane.x,0,u.pane.z),offset:u.pane.w)
            if pane {
                let reflection=panel.reflection
                u.vp=vp*reflection
                u.inv=u.vp.inverse
                u.eye=reflection*F(lensView.eye,1)
                u.eye.w = -3
            } else if basin {
                if u.wash.w<=0 {continue}
                u.vp.columns.3-=u.vp.columns.1*(2*u.wash.y)
                u.inv=u.vp.inverse
                u.eye.y+=2*u.wash.y;u.eye.w = -2
            }
            if main {u.vp=vp;u.inv=vp.inverse;u.eye=F(camera.eye+shake,1)}
            let cone=pass==0 ? reflected:lensView
            let diveClear=pass==0 && u.dive.x>0
            let clearCol:MTLClearColor?=diveClear ? {
                let g=Double(0.076+u.sun.w)
                if u.dive.x==1 {return MTLClearColor(red:0.003*g,green:0.102*g,blue:0.128*g,alpha:1)}
                return MTLClearColor(red:0.059*g,green:0.188*g,blue:0.162*g,alpha:1)
            }():nil
            var e=encoder(main ? color:basin ? waterMirror:ref,main ? depth:basin ? waterDepth:refDepth,clear:clearCol)
            let crop=pass==0 ? window:basin ? washArea:nil
            if let crop {e.setScissorRect(crop)}
            e.setFragmentTexture(airVolume,index:28)
            e.setFragmentTexture(flatVolume,index:detailSlot(36))
            e.setFragmentTexture(patches.atlas ?? maps[0],index:detailSlot(37))
            e.setFragmentTexture(dermis,index:detailSlot(38))
            e.setFragmentTexture(undertone,index:detailSlot(39))
            e.setFragmentTexture(ocular,index:detailSlot(40))
            e.setFragmentTexture(fluidActive ? fluid.infoTex : fluid.fallbackInfo, index: detailSlot(35))
            e.setDepthStencilState(less); e.setRenderPipelineState(scene)
            contacts.withUnsafeBytes { bytes in
                e.setFragmentBytes(bytes.baseAddress!,length:bytes.count,index:2)
            }
            e.setFragmentTexture(leaves,index:23);e.setFragmentTexture(needles,index:24)
            e.setFragmentTexture(shade,index:0)
            e.setFragmentTexture(solarDepth ?? shade,index:detailSlot(31))
            #if MOBILE
            e.setFragmentTexture(surfaceBank,index:1)
            #else
            e.setFragmentTextures(Array(maps.prefix(21)),range:1..<22)
            #endif
            e.setFragmentTextures(Array(maps[21..<24]),range:25..<28)
            e.setFragmentTextures(Array(maps[24..<27]),range:detailSlot(32)..<detailSlot(35))
            e.setFragmentTexture(footpathMask ?? maps[0],index:29)
            e.setFragmentTexture(main && window != nil ? ref:maps[0],index:22)
            e.setFragmentTexture(main ? waterMirror ?? maps[0]:maps[0],index:30)
            if main {groom?.startFrame()}
            let plane:Float?=main ? nil:basin ? u.wash.y:0
            let tide:Float=main || basin || (u.stage.w==0 && u.stage.y==0) ? 0:u.stage.z
            #if DETAIL_STUDY
            let full=broadPass
            let keepAll=wholeScene
            #else
            let full=false
            let keepAll=false
            #endif
            var current=scene
            var valley=false
            func setShader(_ people:Bool,_ clip:Bool,_ surface:SurfaceKind = .general) {
                #if DETAIL_STUDY
                let masked=clip || u.cave.x==1 || alwaysClip
                #else
                let masked=clip || u.cave.x==1
                #endif
                let state:MTLRenderPipelineState
                if valley {
                    if current !== hillPipe {e.setRenderPipelineState(hillPipe);current=hillPipe}
                    return
                }
                switch surface {
                case .soil:state=masked ? soilClip:soil
                case .coast:state=masked ? coastClip:coastPipe
                case .mountain:state=masked ? mountainClip:mountainPipe
                case .general,.millwork:
                    #if !SAVER
                    if surface == .millwork && directJoinery && main && u.sectionOrigin.w>0 &&
                       u.cave.x==0 && u.dive.x==0 && u.dive.w==0 {
                        if current !== joineryPipe {e.setRenderPipelineState(joineryPipe);current=joineryPipe}
                        return
                    }
                    #endif
                    // The unclipped specialization omits the interior BRDF.
                    // Even a fully visible room and the family inside it must
                    // use the same lighting as a partly clipped parcel.
                    let complete=masked || (main && surface == .millwork)
                    state=people ? (complete ? figures:actors):(complete ? scene:opaque)
                }
                if current !== state {e.setRenderPipelineState(state);current=state}
            }
            var activeField=F.zero
            for batch in batches where batch.count>0 {
                valley=batch.hills
                let nextField=batch.field ?? .zero
                if nextField != activeField {
                    u.field=nextField;activeField=nextField
                    e.setVertexBytes(&u,length:MemoryLayout<Uniforms>.stride,index:1)
                    e.setFragmentBytes(&u,length:MemoryLayout<Uniforms>.stride,index:1)
                }
                var window:SoilWindow?
                if main,batch.groundGrid != nil {
                    #if DETAIL_STUDY
                    topsoil.all=wholeScene
                    #endif
                    window=topsoil.encode(e,batch,&u,lensView,footpathMask ?? maps[0])
                    if window != nil {
                        e.setRenderPipelineState(current)
                    }
                }
                func ordinary(_ range:Range<Int>) {
                    if let window {window.remaining(range){batch.draw(e,$0)}}
                    else {batch.draw(e,range)}
                }
                if batch.parcels.isEmpty || full {
                    setShader(batch.figures,full || !main || batch.masked || roomLight != nil)
                    if main,!batch.patches.isEmpty,let groom {
                        e.setMeshTexture(dermis,index:0)
                        groom.faces(e,batch,&u,lensView,current)
                    } else if window != nil {ordinary(0..<batch.count)} else {batch.draw(e)}
                    continue
                }
                var first=0,last=0,masked=false,surface:SurfaceKind = .general
                func issue() {
                    if last>first {
                        setShader(batch.figures,masked,surface)
                        ordinary(first..<last)
                    }
                }
                for part in batch.parcels {
                    let clip:Bool
                    if pane {
                        let relation=panel.relation(part.low,part.high)
                        let mid=(part.low+part.high)*0.5
                        let delta=mid-u.eye.xyz
                        let dirs=delta-panel.axis*(2*dot(delta,panel.axis))
                        let d=dot(dirs,cone.direction)
                        let size=length(part.high-part.low)*0.5+0.005
                        #if DETAIL_STUDY
                        let verify=wholeScene || WaterSheet.fullMirror
                        #else
                        let verify=false
                        #endif
                        if !verify && (relation<0 || !cone.sees(dirs,d,size)) {continue}
                        clip=verify || part.masked || relation<=0
                    } else {
                        if !keepAll && !part.visible(cone,plane,tide) {continue}
                        if !main && !keepAll {
                            if basin {
                                if part.high.y<u.wash.y-0.002 {continue}
                            } else if u.dive.x>0 {
                                let wiltMargin:Float=batch.field != nil ? 0.25:0
                                if part.low.y-wiltMargin>max(tide,0)+0.005 {continue}
                            } else {
                                if part.high.y<min(tide,0)-0.015 {continue}
                            }
                        }
                        let planeClip:Bool
                        if main {
                            planeClip=false
                        } else if basin {
                            planeClip=part.basin || part.low.y<u.wash.y+0.002
                        } else if u.dive.x>0 {
                            planeClip=part.high.y>min(tide,0)-0.002
                        } else {
                            planeClip=part.low.y<max(tide,0)+0.002
                        }
                        #if !SAVER
                        let local=main && part.surface == .general &&
                            roomLight.map{!directJoinery || $0.lights(part.low,part.high)}==true
                        #else
                        let local=false
                        #endif
                        clip=part.masked || planeClip || local
                    }
                    if part.start != last || masked != clip || surface != part.surface {
                        issue();first=part.start;masked=clip;surface=part.surface
                    }
                    last=part.end
                }
                issue()
            }
            if activeField != .zero {
                u.field = .zero
                e.setVertexBytes(&u,length:MemoryLayout<Uniforms>.stride,index:1)
                e.setFragmentBytes(&u,length:MemoryLayout<Uniforms>.stride,index:1)
            }
            #if DETAIL_STUDY
            let trimInstances = !main && !wholeScene && !WaterSheet.fullMirror && !alwaysClip
            #else
            let trimInstances = !main
            #endif
            let lens=trimInstances ? MirrorLens(u,tide,crop,
                                                basin ? max(1,w/3):ref.width,basin ? max(1,h/3):ref.height):nil
            var cut=u.cave.x==1
            #if !SAVER
            if !directJoinery && main && roomLight != nil {cut=true}
            #endif
            fittings.encode(e,primary:main,cut:cut,dive:!main && u.dive.x>0,reflection:lens)
            if !diveClear {
                e.setDepthStencilState(backgroundDepth)
                e.setRenderPipelineState(main ? sky:skyReflect)
                e.drawPrimitives(type:.triangle,vertexStart:0,vertexCount:3)
                if main {e.setDepthStencilState(less)}
            }
            if main {
                #if targetEnvironment(simulator)
                func preserveBackground() {
                    guard let behindImage else { return }
                    e.endEncoding()
                    let copy=cmd.makeBlitCommandEncoder()!
                    copy.copy(from:color,to:behindImage)
                    copy.endEncoding()
                    e=encoder(color,depth,resume:true)
                    e.setDepthStencilState(less)
                    e.setFragmentTexture(behindImage,index:10)
                    e.setFragmentTexture(shade,index:0)
                    e.setFragmentTexture(solarDepth ?? shade,index:detailSlot(31))
                    e.setFragmentTexture(footpathMask ?? maps[0],index:29)
                    e.setFragmentTexture(waterMirror ?? maps[0],index:30)
                    e.setFragmentTexture(bedImage ?? maps[0],index:detailSlot(35))
                }
                preserveBackground()
                #endif
                fittings.glaze(e,fin,fins:true)
                if !pools.isEmpty {
                    e.setRenderPipelineState(film)
                    e.setVertexBytes(&u,length:MemoryLayout<Uniforms>.stride,index:1)
                    pool.draw(e,pools,pressure)
                    if pressure.count>1 {pool.splash(e,splash,pools,pressure)}
                }
                if urban && world.era==4 && rain>0.001 && u.cave.x==0 && compareLineage==nil {
                    pool.spray(e,splash,u.time.x,lensView,paving)
                }
                if compareLineage==nil,let meadow,let batch=batches.first(where:{$0.groundGrid != nil}) {
                    meadow.draw(e,batch,world,paving,&u,topsoil.ridges,footpathMask ?? maps[0],contacts)
                }
                groom?.encode(e,batches,&u,lensView)
                // Keep the colour and depth tests of the opaque scene. Only
                // close water, including a pet's sip, needs adjacent pixels.
                if let bedImage {
                    e.endEncoding()
                    let copy=cmd.makeBlitCommandEncoder()!
                    copy.copy(from:color,to:bedImage)
                    copy.endEncoding()
                    e=encoder(color,depth,resume:true)
                    e.setDepthStencilState(less)
                    e.setFragmentTexture(shade,index:0)
                    e.setFragmentTexture(solarDepth ?? shade,index:detailSlot(31))
                    e.setFragmentTexture(window != nil ? ref:maps[0],index:22)
                }
                e.setFragmentTexture(bedImage ?? maps[0],index:detailSlot(35))
                #if targetEnvironment(simulator)
                e.setFragmentTexture(bedImage,index:10)
                #endif
                e.setRenderPipelineState(currents)
                waterPatches=water.draw(e,world,camera,coast != nil,u.time.x,seafloor,lensView)
                if fluidActive && u.dive.x == 0 {
                    fluid.draw(e, lensView, readDepth, less)
                }
                if u.fluid.z > 0.01 && u.dive.x == 0 && underground.mode == 0 && globe == nil {
                    fluid.drawSunMotes(e, readDepth, less)
                }
                if !world.setting.volcano && underground.mode==0 && u.dive.x<=1 &&
                    length_squared(lensView.eye-V(0,0,-11.2))<13*13 {
                    // Depth-test against rocks and the deformed surface. Keep
                    // the opaque depth for depth of field and later wildlife.
                    e.setDepthStencilState(readDepth)
                    water.bubbles(e,spray)
                    e.setDepthStencilState(less)
                }
                #if targetEnvironment(simulator)
                preserveBackground()
                #endif
                // The river used this slot for its flow field. Windows on
                // early workshops can be present before a bridge is built.
                e.setFragmentTexture(waterMirror ?? maps[0],index:30)
                fittings.glaze(e,windshield)
                fittings.bristles(e,awns)
                fittings.scatterRain(e,dewdrop,lensView,u.cave.x==0 ? rain:0)
                if let a=actorsMesh.gauze,compareLineage==nil,!a.i.isEmpty {
                    e.setRenderPipelineState(gauze)
                    // Water and all opaque subjects are present in the HDR
                    // attachment. Resolve wings and whiskers in one batch.
                    let (gvb,gib)=uploadMesh(a,&gauzeVerts,&gauzeIndices)
                    let translucent=Batch(a,device,template:true,reusedVerts:gvb,reusedIndices:gib)
                    if dynamic === actorsMesh && sweptEnd>sweptStart {
                        // Only test depth for vapour, glazing and the moving
                        // rotor disc. Neither the wake nor a plume of smoke
                        // should replace the depth of the scene behind it.
                        translucent.draw(e,0..<sweptStart)
                        e.setDepthStencilState(readDepth)
                        translucent.draw(e,sweptStart..<sweptEnd)
                        e.setDepthStencilState(less)
                        translucent.draw(e,sweptEnd..<translucent.count)
                    } else {translucent.draw(e)}
                }
                #if !SAVER
                if let screen {display(screen,e,world)}
                for (panel,tile) in letters {
                    let facing=sat(dot(normalize(camera.eye-panel.center),panel.normal))
                    pixels(e,tile,panel.center,panel.x,panel.y,F(0,0,facing,1))
                }
                #endif
                let layers=power>0 && portraitPass != nil && globe==nil && u.dive.x<=0
                if saver.x != 0 && portraitPass != nil && globe==nil {
                    if silk?.storageMode != .private {silk=texture(w,h,.rgba16Float)}
                    resolvedSaver=true
                } else if layers && silk?.storageMode != .memoryless &&
                    batches.contains(where:{$0.patches.contains(where:{$0.guideCount>0})}) {
                    let spec=MTLTextureDescriptor.texture2DDescriptor(pixelFormat:.rgba16Float,width:w,height:h,mipmapped:false)
                    spec.storageMode = .memoryless
                    spec.usage = .renderTarget
                    silk=device.makeTexture(descriptor:spec)
                }
                overlay=groom?.lashes(e,batches,&u,lensView,separate:layers && silk != nil) ?? false
                if u.dive.x>0 {
                    // Occlude particles with the scene. Preserve depth
                    // for the lens blur so a speck cannot punch a hole
                    // in the silhouette of a fish.
                    var cycle=(Float(world.tick%5120)+fraction-1)/5120
                    e.setVertexBytes(&cycle,length:MemoryLayout<Float>.stride,index:2)
                    e.setRenderPipelineState(particles)
                    e.setDepthStencilState(readDepth)
                    e.setVertexBytes(&u,length:MemoryLayout<Uniforms>.stride,index:1)
                    e.drawPrimitives(type:.triangleStrip,vertexStart:0,vertexCount:4,instanceCount:32*16*32)
                }
                if underground.mode != 0 {
                    e.setDepthStencilState(nil)
                    e.setRenderPipelineState(section)
                    e.setFragmentTexture(maps[6],index:0)
                    e.drawPrimitives(type:.triangle,vertexStart:0,vertexCount:3)
                }
            }
            e.endEncoding()
            #if DETAIL_STUDY || !SAVER
            stageClock?.lap(main ? "primary":basin ? "basin":"mirror")
            #endif
        }
        if power>0 {
            let ax=max(1,(w+3)/4),ay=max(1,(h+3)/4)
            if farColor==nil || farBlur==nil {
                farColor=texture(ax,ay,.rgba16Float); farBlur=texture(ax,ay,.rgba16Float)
            }
            // Downsample only the out-of-focus surface. Premultiplied
            // coverage keeps a sharp whisker from leaking into a bright sky.
            let split=encoder(farColor,nil)
            split.setRenderPipelineState(separate)
            split.setFragmentTexture(color,index:0);split.setFragmentTexture(depth,index:1)
            split.drawPrimitives(type:.triangle,vertexStart:0,vertexCount:3)
            split.endEncoding()
            let blur=encoder(farBlur,nil)
            blur.setRenderPipelineState(aperture)
            blur.setFragmentTexture(farColor,index:0)
            blur.drawPrimitives(type:.triangle,vertexStart:0,vertexCount:3)
            blur.endEncoding()
        }
        let e=encoder(output,nil)
        if overlay {
            e.setFragmentTexture(shade,index:0)
            e.setFragmentTexture(depth,index:1)
            e.setFragmentTexture(solarDepth ?? shade,index:detailSlot(31))
            groom?.lashes(e,batches,&u,lensView,separate:true,foreground:true)
        }
        e.setFragmentTexture(power>0 ? farBlur:maps[0],index:4)
        e.setRenderPipelineState((overlay || resolvedSaver) ? portraitPass!:post)
        e.setFragmentTexture(outgoing ?? maps[0],index:3)
        e.setFragmentTexture(color,index:0); e.setFragmentTexture(depth,index:1)
        e.setFragmentTexture(reportHUD ?? ((underground.mode==1 && showScale || !caption.isEmpty) ? scaleOverlay(w,h,world):maps[0]),index:2)
        e.drawPrimitives(type:.triangle,vertexStart:0,vertexCount:3)
        if let globe,transition<0.54 {
            e.setRenderPipelineState(planet)
            var bay=P(baySpan,bayCenter)
            e.setFragmentBytes(&bay,length:MemoryLayout<P>.stride,index:2)
            e.setFragmentTexture(depth,index:3)
            e.setFragmentTexture(Atlas.shared.global(device,queue:queue),index:0)
            e.setFragmentTexture(tile ?? maps[0],index:1)
            e.setFragmentTexture(Atlas.shared.surroundings(globe,device) ?? maps[0],index:2)
            e.drawPrimitives(type:.triangle,vertexStart:0,vertexCount:3)
        }
        e.endEncoding()
        return cmd
    }
}

extension Camera {
    static func portrait(_ w:World,_ a:Person)->Camera {
        let ageScale=w.resident(a)?.stature(w.familyTime) ?? 0.97
        let petScale=a.animalScale(w.petTime)
        let d:Float=a.species==0 ? 0.66*(0.54+0.46*ageScale):max(0.26,petScale*(a.species==1 ? 0.578:0.609))
        let h:Float=a.species==0 ? ageScale*1.555:petScale*(a.species==1 ? 0.596:0.497)
        return Camera(center:w.footing(a.p)+up*h,yaw:a.heading+(a.species==0 ? 0.245:0.34),
                      pitch:a.species==0 ? 0.06:0.11,radius:d)
    }
    // Keep the free camera above the local ground unless intentionally diving underwater.
    func aboveGround(_ w:World,underwater:Bool=false,margin:Float=0.18)->Camera {
        if underwater {return self}
        var out=self
        let e=out.eye
        let p=P(e.x,e.z)
        let minY:Float=w.setting.volcano && w.impactDisplacement(p)==0 ? Cone.height(p)+0.45:w.impactFloor(p)+margin
        if e.y<minY && out.radius>0.05 {
            let needed=asin(max(-0.98,min(0.98,(minY-out.center.y)/out.radius)))
            if needed.isFinite {
                out.pitch=max(out.pitch,min(1.51,needed))
            }
        }
        return out
    }
    // Shorten the actual boom along the viewer's ray without violently
    // snapping yaw by 26-180 degrees when passing eaves or corners.
    func unobstructed(_ w:World)->Camera {
        guard radius<14, abs(center.x)<35,abs(center.z)<35 else {return self}
        var out=self
        let ray=(eye-center)/max(0.0001,radius)
        var best=radius
        // Check building footprints using exact ray-AABB slab intersection.
        for j in w.lots.indices {
            let lot=w.lots[j]
            let house=HomeEnvelope(w,j)
            guard house != nil || [.home,.shop,.mill,.flat,.tower].contains(lot.use) else {continue}
            let q=w.site(j)
            if length(P(center.x,center.z)-q)>best+6 {continue}
            if let house {
                if let hit=house.firstHit(from:center,to:center+ray*best),hit>0.18 {
                    best=min(best,max(0.24,hit-0.16))
                }
                continue
            }
            let halfX:Float=w.lots[j].use == .tower || w.lots[j].use == .flat ? 4.02:3.83
            let halfZ:Float=w.lots[j].use == .tower || w.lots[j].use == .flat ? 3.92:3.72
            var lo:Float=0, hi=best
            for (d,p,h) in [(ray.x,center.x-q.x,halfX),(ray.z,center.z-q.y,halfZ)] {
                let inv:Float=abs(d)<0.00001 ? 100000:1/d
                let x=(-h-p)*inv,y=(h-p)*inv
                lo=max(lo,min(x,y));hi=min(hi,max(x,y))
            }
            let roof:Float=w.lots[j].use == .tower ? 39:w.lots[j].use == .flat ? 15.5:6.8
            if lo<hi && lo>0.18 && center.y+ray.y*lo<roof {
                // Allow looking underneath eaves at low street height when outside the core wall.
                let hitY=center.y+ray.y*lo
                let inEave=(w.lots[j].use == .home || w.lots[j].use == .shop || w.lots[j].use == .mill) && hitY<2.65
                if !inEave || lo>0.35 {
                    best=min(best,max(0.24,lo-0.16))
                }
            }
        }
        // Check ground clearance along the shortened ray via binary refinement.
        let steps=12
        for i in 1...steps {
            let r=best*(Float(i)/Float(steps))
            let p=center+ray*r
            if p.y<w.impactFloor(P(p.x,p.z))+0.14 {
                var lo=best*(Float(i-1)/Float(steps)),hi=r
                for _ in 0..<6 {
                    let mid=(lo+hi)*0.5,q=center+ray*mid
                    if q.y<w.impactFloor(P(q.x,q.z))+0.14 {hi=mid} else {lo=mid}
                }
                best=min(best,max(0.24,lo-0.04))
                break
            }
        }
        out.radius=best
        return out
    }
}
