import Foundation
import Metal
import simd

// The surface packet has a pose block followed by one equal-size optical
// block. Older replays carry neither depth nor swimming kinematics and keep
// their original drawing, including the former order of the eight wakes.
struct FishWake {
    let id:Int
    let pose,wave:F
    static let count=8

    init(_ a:Critter,_ w:World,_ t:Float,_ fade:Float=1) {
        id=a.id
        guard a.validSwimDepth != nil else {
            pose=F(a.p.x,a.p.y,a.heading,a.pace)
            wave = .zero
            return
        }
        let scale=a.fishScale(w.wildTime)
        let depth = -a.swimmingLevel(t,scale)
        let z=a.p.y
        let bend=0.312*cos(z*0.26)+0.176*cos(z*0.55)
        // Current coordinates in the shader travel at -0.37 along Z.
        // Use velocity through the stream rather than speed over the bed.
        let v=P(sin(a.heading),cos(a.heading))*a.pace+P(bend,1)*0.37
        let speed=length(v)
        let travel=v/max(0.0001,speed)
        // Long-wave solution of c² = g/k + (surface tension/density) k.
        // Only propagating waves contribute. The short-wave cutoff reflects
        // our near-water mesh resolution. The strength is an artistic scale.
        let sigma:Float=0.000073,g:Float=9.81
        let c=speed*0.88
        let c2=c*c
        let k=2*g/max(0.0001,c2+sqrt(max(0,c2*c2-4*g*sigma)))
        let weight=smooth(pow(4*g*sigma,0.25),0.56,c)*(1-smooth(81,122,k))
        let ramp=sat(fade)*weight*exp(-k*max(0.015,depth-0.011*scale))
        let amplitude=min(0.0046,0.0043*scale*ramp)
        // Same phase as the caudal tip in Instances.msl swim().
        let phase=5.78-(8.38*t+4.19*Float(a.id))
        pose=F(a.p.x,z,travel.x,travel.y)
        wave=F(depth,min(k,122),amplitude,sin(phase))
    }

    static func near(_ w:World,_ eye:V,_ t:Float)->[FishWake] {
        var nearby=[(Critter,Float)]()
        for a in w.ecology.animals where a.species == .fish {
            let r=distance_squared(eye,V(a.p.x,0,a.p.y))
            if r<64 {nearby.append((a,r))}
        }
        let depths=nearby.contains{$0.0.validSwimDepth != nil}
        if depths && nearby.count>count {
            // The fish immediately below a close lens can be last in the
            // population array. Fade the last wake on approach to the ninth.
            nearby.sort{$0.1 != $1.1 ? $0.1<$1.1:$0.0.id<$1.0.id}
        }
        let edge=nearby.count>count ? sqrt(nearby[count].1):8
        return nearby.prefix(count).map{a,r in
            FishWake(a,w,t,1-smooth(max(0,edge-0.32),max(0.001,edge),sqrt(r)))
        }
    }
}

// Each mesh patch shares its boundary with the next, including the line
// where the river exits into a tidal bay. Static topology, animated heights.
struct WaterSheet {
    #if DETAIL_STUDY
    static var wholeSheet=false,fullMirror=false,omitForControl=false
    #endif
    let ripples:Capillary
    let regular:MTLRenderPipelineState
    let indices:MTLBuffer
    static let flowWidth=256,flowHeight=1024
    let rapids:MTLTexture
    let spray:MTLBuffer
    let sprayCount:Int
    let all:MTLBuffer
    let edge=16
    let count:Int
    func patches(volcano:Bool,bay:Bool)->(river:Int,sea:Int) {
        (8*(volcano || bay ? 65:68),volcano ? 96*20:bay ? 72*53:0)
    }

    init(_ device:MTLDevice,_ stones:[F],_ library:MTLLibrary,_ regular:MTLRenderPipelineState) throws {
        ripples=try Capillary(device,library)
        self.regular=regular
        var ix=[UInt16]()
        for row in 0..<edge {
            for col in 0..<edge {
                let a=UInt16(row*(edge+1)+col),b=a+UInt16(edge+1)
                ix.append(contentsOf:[a,b,a+1,b,b+1,a+1])
            }
        }
        guard let topology=device.makeBuffer(bytes:ix,length:ix.count*2) else {throw CocoaError(.coderValueNotFound)}
        let sequence=(UInt16(0)..<UInt16(72*53)).map{$0}
        guard let order=device.makeBuffer(bytes:sequence,length:sequence.count*2) else {throw CocoaError(.coderValueNotFound)}
        all=order
        indices=topology
        count=ix.count
        // A stationary disturbance field in river metres. The lee of a
        // stone extends further downstream than the upstream capillary rim.
        let w=Self.flowWidth,h=Self.flowHeight
        var field=[UInt8](repeating:0,count:w*h*4)
        for stone in stones {
            let size=stone.w, height=stone.y+0.77*size
            if height < -0.043 {continue}
            let center=P(stone.x+4,stone.z+17)*32
            let radius=max(0.032,size*sqrt(max(0.03,1-pow(stone.y/(0.77*size),2))))
            let cx=Int(center.x),cy=Int(center.y)
            guard cx+16>=0,cx-16<w,cy+12>=0,cy-36<h else {continue}
            for y in max(0,cy-36)...min(h-1,cy+12) {
                for x in max(0,cx-16)...min(w-1,cx+16) {
                    let dx=(Float(x)+0.5-center.x)/32
                    let dz=(Float(y)+0.5-center.y)/32
                    let flow = min(0,dz)
                    let lateral=abs(dx-0.18*flow*cos(stone.z*0.26))
                    let radial=length(P(dx/1.24,dz))-radius
                    let rim=1-smooth(0.004,0.077,abs(radial))
                    let wake=1-smooth(0.01,0.12-0.1*flow,abs(lateral-1.12*radius+0.22*flow))
                    let energy=smooth(-0.043,0.058,height)
                    let o=4*(y*w+x)
                    field[o]=max(field[o],UInt8(255*sat(rim*energy)))
                    field[o+1]=max(field[o+1],UInt8(255*sat(energy*wake*smooth(0,-0.22,flow)*smooth(-1,0,flow))))
                }
            }
        }
        let points=Self.flowMap(&field)
        sprayCount=points.count
        guard let seeds=device.makeBuffer(bytes:points,length:points.count*MemoryLayout<F>.stride) else {
            throw CocoaError(.coderValueNotFound)
        }
        spray=seeds
        let desc=MTLTextureDescriptor.texture2DDescriptor(pixelFormat:.rgba8Unorm,width:w,height:h,mipmapped:false)
        desc.storageMode = .shared;desc.usage = .shaderRead
        guard let map=device.makeTexture(descriptor:desc) else {throw CocoaError(.coderValueNotFound)}
        field.withUnsafeBytes {map.replace(region:MTLRegionMake2D(0,0,w,h),mipmapLevel:0,withBytes:$0.baseAddress!,bytesPerRow:w*4)}
        rapids=map
    }


    // Two spare channels store the change of velocity at each station.
    // Start with potential flow around a cylinder, taper away from each
    // outcrop, then add a dissipating lee. Generate it only at setup.
    static func flowMap(_ field:inout [UInt8])->[F] {
        let w=Self.flowWidth,h=Self.flowHeight
        var deflection=[P](repeating:.zero,count:w*h)
        for b in StoneRun.ledges {
            let size=b.size,seat=b.seat
            let split=(0.025-seat.y)/(0.93*size.y)
            guard abs(split)<1.12 else {continue}
            let r=size.z*0.96*sqrt(max(0.19,1-split*split))
            let top=seat.y+0.93*size.y
            let pour=1-smooth(0.018,0.124,top)
            let radius=min(2.3,max(0.83,3*r))
            let center=P(seat.x+4,seat.z+17)*32
            let n=Int(ceil(radius*32)),cx=Int(center.x),cy=Int(center.y)
            let taper=smooth(-0.056,0.017,top)
            let bend=0.312*cos(0.26*seat.z)+0.176*cos(0.55*seat.z)
            let wakeLength=1.54+0.48*r-0.67*pour
            for y in max(0,cy-n-26)...min(h-1,cy+n) {
                let dz=(Float(y)+0.5-center.y)/32
                let d = -dz
                let trail=smooth(-0.05,0.18,d)*(1-smooth(0.25,wakeLength,d))
                for x in max(0,cx-n)...min(w-1,cx+n) {
                    let dx=(Float(x)+0.5-center.x)/32-dz*bend
                    let index=y*w+x
                    let r2=max(0.71*r*r,dx*dx+dz*dz),dist=sqrt(r2)
                    let mask=1-smooth(radius*0.49,radius,dist)
                    let scale=taper*mask*(1-0.58*pour)*r*r/(r2*r2)
                    deflection[index]+=P(2*dx*dz,dz*dz-dx*dx)*scale
                    let band=(1-smooth(0.018,0.117+0.14*r,abs(dist-r)))*mask
                    let edge=abs(abs(dx)-r*0.83-0.18*d)
                    let wake=(1-smooth(0,0.17+0.13*max(0,d)+0.19*r,edge))*trail
                    let boil=(1-smooth(0.17*r,r+0.247+0.15*max(0,d),abs(dx)))*trail
                    let jump=pour*(1-smooth(0.6*r,r+0.23,dist))
                    let rim=taper*max(band,jump)
                    let air=taper*min(1,0.71*band+0.85*wake+boil*(0.23+0.72*pour)+0.84*jump)
                    let j=index*4
                    field[j]=max(field[j],UInt8(255*sat(rim)))
                    field[j+1]=max(field[j+1],UInt8(255*sat(air)))
                }
            }
        }
        var rng=RNG(seed:0x51276),points=[F]()
        for i in 0..<(w*h) {
            let k=i*4
            let v=clamp(deflection[i],min:P(repeating:-0.91),max:P(repeating:0.91))
            field[k+2]=UInt8(128+round(v.x*127))
            field[k+3]=UInt8(128+round(v.y*127))
            let air=Float(field[k+1])/255
            if air<0.41 || rng.r()>air*0.45 {continue}
            let z=(Float(i/w)+rng.r())/32-17
            let x=(Float(i%w)+rng.r())/32-4
            if z > -16.52 && z < -6.25 && bank(P(x,z))<1.73 {
                points.append(F(x,z,air,rng.r()))
            }
        }
        return points
    }

    func bubbles(_ e:MTLRenderCommandEncoder,_ pipe:MTLRenderPipelineState) {
        e.setRenderPipelineState(pipe)
        e.setVertexTexture(rapids,index:0)
        e.setVertexBuffer(spray,offset:0,index:2)
        e.drawPrimitives(type:.triangleStrip,vertexStart:0,vertexCount:4,instanceCount:sprayCount)
    }

    // Only streamFS reads the planar reflection. Project a conservative
    // envelope of the wave surface through the actual (shaken) camera.
    // Clip tests use the wave crest. The sampling rectangle uses the
    // corresponding mean water level with the full normal-dependent shift.
    static func mirrorWindow(_ vp:M,_ view:ViewCone,_ volcano:Bool,_ bay:Bool,
                             _ tide:Float,_ width:Int,_ height:Int,bankOcclusion:Bool=false)->MTLScissorRect? {
        let full=MTLScissorRect(x:0,y:0,width:width,height:height)
        #if DETAIL_STUDY
        if wholeSheet || fullMirror {return full}
        #endif
        // Volcano coast cells extend nonlinearly to the horizon.
        if volcano || (abs(view.eye.y)<0.281 && abs(view.eye.x-stream(view.eye.z))<1.96) {return full}
        let (cx,cy,cz,_)=vp.columns
        let gain=length(P(cx.x,cz.x))
        // Between the two pond mouths only the freshwater wave packet
        // contributes. Its largest possible height is bounded by 23 mm
        // of current, eight fish (50 mm), four foot rings and the duck
        // (16 mm), and capillary waves (3 mm), even in a downpour.
        // The rapids lie at z < -6 m, clear of the duck and fish.
        // There the standing wave adds at most 79 mm to 26 mm.
        let top:Float=0.108
        let bankLine=bankOcclusion && view.eye.y>0.89 &&
            max(abs(view.eye.x),abs(view.eye.z))<25.1
        let fraction=bankLine ? (view.eye.y-0.462)/(view.eye.y-top):0
        let unit=P(repeating:1)
        var left=P(repeating:2),right=P(repeating:-1)
        func band(_ nx:Int,_ nz:Int,_ stepX:Float,_ stepZ:Float,_ z:Float) {
            let extent=P(stepX*0.5,stepZ*0.5)
            let wide=abs(cx)*extent.x+abs(cz)*extent.y
            let forward=cx*stepX
            let rise=abs(cy)*0.481
            for j in 0..<nz {
                let localZ=z-stepZ*(Float(j)+0.5)
                let tidal=bay && localZ-extent.y < -30
                let fringe=tidal && localZ+extent.y > -34
                let stage:Float=tidal ? (fringe ? tide*0.5:tide):0
                let room=fringe ? abs(tide)*0.5:0
                let bound=wide+abs(cy)*room
                // .48 m already covers waves, tide, wakes and the duck.
                let local=abs(localZ)+extent.y<25.6
                let crest=wide+(local ? abs(cy)*top:rise)
                // An entire ray bundle which is already under the turf
                // on dry land cannot reach the reflection. At y=462 mm
                // the lowest flat ground still covers the ray. Allow for
                // both endpoints of the 20 cm ground triangles, a 13 cm
                // bank oscillation and the maximum stream slope .488.
                let shield=bankLine && local
                let clipZ=view.eye.z+(localZ-view.eye.z)*fraction
                let bankX=shield ? stream(clipZ):0
                let limit:Float=2.93+(extent.x+0.489*extent.y)*fraction
                let first=stepX*(0.5-Float(nx)*0.5)
                let origin=vp*F(first,0,localZ,1)
                for i in 0..<nx {
                    let q=origin+forward*Float(i)
                    let furthest=q.w+crest.w+0.002
                    if furthest<=0 || abs(q.x)>furthest+crest.x || abs(q.y)>furthest+crest.y {continue}
                    let localX=first+Float(i)*stepX
                    if shield && abs(view.eye.x+(localX-view.eye.x)*fraction-bankX)>limit {continue}
                    let ray=q+cy*stage
                    let nearest=ray.w-bound.w
                    if nearest<0.004 {left = .zero;right=unit;return}
                    let hi=P(ray.x+bound.x,-ray.y+bound.y)
                    let lo=P(ray.x-bound.x,-ray.y-bound.y)
                    let far=ray.w+bound.w
                    let offset=abs(P(localX-view.eye.x,localZ-view.eye.z))
                    let depth=max(length(max(offset-extent,P.zero)),q.w-crest.w)
                    let shift=gain*(0.164-0.122*min(1,depth/17))+0.002
                    let low=0.5*min(lo/nearest,lo/far)+P(repeating:0.5-shift)
                    let high=0.5*max(hi/nearest,hi/far)+P(repeating:0.5+shift)
                    // Sampling clamps each edge, even when the mean plane is
                    // outside the frame but the moving surface is visible.
                    left=min(left,clamp(low,min:.zero,max:unit))
                    right=max(right,clamp(high,min:.zero,max:unit))
                    if left == .zero && right == unit {return}
                }
            }
        }
        if abs(view.eye.y)<=9 && abs(view.eye.x)<19 {
            band(16,136,0.5,0.5,34)
        } else {band(8,68,1,1,34)}
        if bay && (left != .zero || right != unit) {band(36,28,2,2,-31)}
        if left.x>right.x || left.y>right.y {return nil}
        // Include one full 8x8 boundary group around every bilinear tap.
        let x=max(0,(Int(left.x*Float(width)) & ~7)-8)
        let y=max(0,(Int(left.y*Float(height)) & ~7)-8)
        let x1=min(width,(Int(right.x*Float(width)) & ~7)+16)
        let y1=min(height,(Int(right.y*Float(height)) & ~7)+16)
        return MTLScissorRect(x:x,y:y,width:x1-x,height:y1-y)
    }

    // The fixed grid and the finer patches share the same visible
    // metre cells. Reflections do not render the water.
    func selected(_ view:ViewCone,_ sea:Bool,_ count:Int)->[UInt16] {
        #if DETAIL_STUDY
        if Self.wholeSheet {return (0..<count).map(UInt16.init)}
        #endif
        let nx=sea ? 72:8
        var visible=[UInt16]()
        visible.reserveCapacity(count)
        let corner=V(0.5-Float(nx)*0.5,0,sea ? -31.5:33.5)-view.eye
        for z in 0..<(count/nx) {
            let row=corner-V(0,0,Float(z))
            for x in 0..<nx {
                let d=row+V(Float(x),0,0)
                // Half-diagonal 0.707 m and up to 0.48 m of vertical play.
                if view.sees(d,dot(d,view.direction),0.86) {visible.append(UInt16(z*nx+x))}
            }
        }
        return visible
    }

    func draw(_ encoder:MTLRenderCommandEncoder,_ world:World,_ camera:Camera,_ bay:Bool,_ t:Float,
              _ bed:MTLTexture?,_ view:ViewCone)->(river:Int,sea:Int) {
        let volcano=world.setting.volcano
        let wakes=FishWake.near(world,camera.eye,t)
        var packet=[F(0,0,Float(wakes.count),volcano ? 1:0)]
        packet+=wakes.map(\.pose)
        packet+=wakes.map(\.wave)
        if Watch.slots(world).contains(FieldBird.duck.rawValue) {
            let (origin,heading)=FieldBird.duck.location(world,t)
            let delta=origin-camera.eye
            if length_squared(delta)<32*32 {
                // The two feet produce alternating pulses along the
                // actual swim path. Evaluate those past locations from
                // the game clock, including in a paused or rewound shot.
                let period=Float.pi/4.2
                let beat=floor(t/period)
                let axis=dir(heading)
                packet[0].y=4
                packet.append(F(origin.x,origin.z,axis.x,axis.z))
                for j in 0..<4 {
                    let stroke=beat-Float(j)
                    let stamp=stroke*period
                    let (p,yaw)=FieldBird.duck.location(world,stamp)
                    let side:Float=Int(stroke)%2==0 ? -1:1
                    let at=p+0.066*side*cross(up,dir(yaw))-dir(yaw)*0.086
                    let age=t-stamp
                    packet.append(F(at.x,at.z-0.091*age,age,side))
                }
            }
        }
        // Follow the same interpolated hull used by the geometry. Append
        // after the optional duck packet to keep both wakes independent.
        let ferry=world.setting.coastline && world.hasHarbour
        let leg=ferry ? Passage(world,t):nil
        if let leg,leg.speed>0 {
            let f=dir(leg.yaw)
            packet.append(F(leg.center.x,leg.center.z,f.x,f.z))
            packet.append(F(leg.speed,world.era>=3 ? 1:0,0,0))
            packet[0].w+=2
        }
        encoder.setVertexTexture(rapids,index:0)
        encoder.setFragmentTexture(rapids,index:30)
        encoder.setFragmentTexture(bed ?? rapids,index:29)
        var refine=abs(view.eye.y)<2.57 && (!volcano || view.eye.z > -27.4)
        if view.eye.z > -27.4 && abs(view.eye.x)>6.57 {refine=false}
        #if DETAIL_STUDY
        if Self.omitForControl {return (0,0)}
        ripples.stats=(0,0,0,0)
        if ripples.disabled {refine=false}
        #endif
        func surface(_ sea:Bool,_ patches:Int)->Int {
            guard patches>0 else {return 0}
            var instances=patches,high=0
            packet[0].x=sea ? 1:0
            packet.withUnsafeBytes {b in
                encoder.setVertexBytes(b.baseAddress!,length:b.count,index:2)
                encoder.setFragmentBytes(b.baseAddress!,length:b.count,index:3)
            }
            if !sea || !volcano {
                var ids=selected(view,sea,patches)
                if ids.isEmpty {return 0}
                if refine {
                    let zone=sea ? 1:0
                    let near=ids.filter{Capillary.close($0,view.eye,zone)}
                    if ripples.draw(encoder,near,sea,view) {
                        high=near.count
                        encoder.setRenderPipelineState(regular)
                        ids.removeAll{Capillary.close($0,view.eye,zone)}
                        if ids.isEmpty {return high}
                    }
                }
                if ids.count<=2048 {
                    ids.withUnsafeBytes {encoder.setVertexBytes($0.baseAddress!,length:$0.count,index:0)}
                    instances=ids.count
                } else if ids.count<patches,let subset=indices.device.makeBuffer(bytes:ids,length:ids.count*2) {
                    encoder.setVertexBuffer(subset,offset:0,index:0)
                    instances=ids.count
                } else if high>0 {
                    // Keep the two surfaces disjoint under memory pressure.
                    for i in stride(from:0,to:ids.count,by:2048) {
                        let page=ids[i..<min(i+2048,ids.count)]
                        page.withUnsafeBytes{encoder.setVertexBytes($0.baseAddress!,length:$0.count,index:0)}
                        encoder.drawIndexedPrimitives(type:.triangle,indexCount:count,indexType:.uint16,
                            indexBuffer:indices,indexBufferOffset:0,instanceCount:page.count)
                    }
                    return high+ids.count
                } else {encoder.setVertexBuffer(all,offset:0,index:0)}
            } else {encoder.setVertexBuffer(all,offset:0,index:0)}
            encoder.drawIndexedPrimitives(type:.triangle,indexCount:count,indexType:.uint16,indexBuffer:indices,indexBufferOffset:0,instanceCount:instances)
            return instances+high
        }
        let areas=patches(volcano:volcano,bay:bay)
        return (surface(false,areas.river),surface(true,areas.sea))
    }
}

// One patch for each original 62.5 mm square near the viewer. Pairs
// of half-grid coordinates identify shared edges across metre tiles.
// Factor 1 on the perimeter meets the ordinary river exactly. The
// height function stays the same on both sides and at all distances.
final class Capillary {
    private let pipeline:MTLRenderPipelineState?
    #if DETAIL_STUDY
    var stats=(tiles:0,patches:0,estimate:0,peak:0)
    var measure=false
    var disabled=false,flat=false
    #endif
    init(_ d:MTLDevice,_ library:MTLLibrary) throws {
        #if targetEnvironment(simulator)
        // WaterSheet will keep these cells in its ordinary indexed draw.
        pipeline=nil
        #else
        let desc=MTLRenderPipelineDescriptor()
        desc.vertexFunction=library.makeFunction(name:"rippleVS")
        desc.fragmentFunction=library.makeFunction(name:"streamFS")
        desc.colorAttachments[0].pixelFormat = .rgba16Float
        desc.depthAttachmentPixelFormat = .depth32Float
        desc.tessellationPartitionMode = .fractionalOdd
        desc.tessellationFactorFormat = .half
        desc.tessellationFactorStepFunction = .perPatch
        desc.tessellationControlPointIndexType = .none
        desc.tessellationOutputWindingOrder = .clockwise
        desc.isTessellationFactorScaleEnabled=false
        desc.maxTessellationFactor=32
        pipeline=try d.makeRenderPipelineState(descriptor:desc)
        #endif
    }

    static func close(_ id:UInt16,_ eye:V,_ sector:Int)->Bool {
        let n=sector==0 ? 8:72
        let x=Float(Int(id)%n-n/2)+0.5
        let z=Float((sector==0 ? 34:-31)-Int(id)/n)-0.5
        let d=V(x,0,z)-eye
        return length_squared(d)<3.46*3.46
    }

    static func demand(_ x:Int,_ z:Int,_ eye:V,_ scale:Float)->UInt16 {
        let a=Float(x)*(1/32 as Float)-eye.x,b=Float(z)*(1/32 as Float)-eye.z
        let distance=sqrt(a*a+b*b+eye.y*eye.y)
        let segments=min(31,scale/max(0.073,distance))
        var f=1+max(0,segments-1)*(1-smooth(1.19,2.57,distance))
        // The white edge silhouettes individual patches at grazing
        // angles. Fade the extra samples before the coarse perimeter.
        if z > -544 && z < -188 && eye.y>0 && eye.y<0.42 && distance<2.65 {
            let margin=Float(min(z+544,-188-z))*(1/32 as Float)
            let near=smooth(0,0.41,margin)*(1-smooth(1.79,2.65,distance))
            let low=smooth(0,0.075,eye.y)*(1-smooth(0.18,0.42,eye.y))
            f=max(f,1+near*low*(1.74*scale-1))
        }
        return Float16(f).bitPattern
    }

    // The arrays of tile IDs fit in a Metal page. Vertex buffer 0
    // contains only indices in the current sector, ordered as on land.
    func draw(_ encoder:MTLRenderCommandEncoder,_ ids:[UInt16],_ sea:Bool,_ view:ViewCone)->Bool {
        guard let pipeline else {return false}
        let count=ids.count*256
        guard count>0,let buffer=encoder.device.makeBuffer(length:count*12,options:.storageModeShared) else {return false}
        let data=buffer.contents().bindMemory(to:UInt16.self,capacity:6*count)
        let columns=sea ? 72:8
        let eye=view.eye
        let reach=min(1,view.scale/(2160*1.07))
        let gain:Float=2.84*max(0.52,reach)
        for (j,id) in ids.enumerated() {
            let x0=32*(Int(id)%columns-columns/2)
            let z0=32*((sea ? -31:34)-Int(id)/columns)
            for k in 0..<256 {
                let x=x0+2*(k%16),z=z0-2*(k/16)
                let dx=Float(x+1)/32-eye.x,dz=Float(z-1)/32-eye.z
                let offset=6*(j*256+k)
                #if DETAIL_STUDY
                let trim = !WaterSheet.wholeSheet
                #else
                let trim=true
                #endif
                let ray=V(dx,-eye.y,dz)
                if trim && !view.sees(ray,dot(ray,view.direction),sea || z < -928 ? 0.49:0.156) {
                    for i in 0..<6 {data[offset+i]=0}
                    continue
                }
                let a=Self.demand(x,z-1,eye,gain),b=Self.demand(x+1,z,eye,gain)
                let c=Self.demand(x+2,z-1,eye,gain),d=Self.demand(x+1,z-2,eye,gain)
                let inner=max(max(a,b),max(c,d))
                data[offset]=a;data[offset+1]=b
                data[offset+2]=c;data[offset+3]=d
                data[offset+4]=inner;data[offset+5]=inner
                #if DETAIL_STUDY
                if measure {
                    func odd(_ bits:UInt16)->Int {Int(ceil(Float(Float16(bitPattern:bits))))|1}
                    let n=odd(inner)
                    stats.patches+=1
                    stats.estimate+=2*(n-1)*(n-1)+odd(a)+odd(b)+odd(c)+odd(d)-2
                    stats.peak=max(stats.peak,n)
                }
                #endif
            }
        }
        #if DETAIL_STUDY
        stats.tiles+=ids.count
        #endif
        encoder.setRenderPipelineState(pipeline)
        ids.withUnsafeBytes{encoder.setVertexBytes($0.baseAddress!,length:$0.count,index:0)}
        encoder.setTessellationFactorBuffer(buffer,offset:0,instanceStride:0)
        encoder.drawPatches(numberOfPatchControlPoints:4,patchStart:0,patchCount:count,patchIndexBuffer:nil,
                            patchIndexBufferOffset:0,instanceCount:1,baseInstance:0)
        return true
    }
}


// Four receiving planes share one R16F surface. Each incident square is
// submitted as a pair of triangles. The fragment derivative gives the
// reciprocal projected area even where a fold reverses the winding.
final class SunPatches {
    #if DETAIL_STUDY
    private(set) var active=false
    #endif
    private(set) var atlas:MTLTexture?
    private var order:MTLBuffer?
    private let pipeline:MTLRenderPipelineState
    private let side=224
    private let texels=288

    init(_ d:MTLDevice,_ lib:MTLLibrary) throws {
        let p=MTLRenderPipelineDescriptor()
        p.vertexFunction=lib.makeFunction(name:"sunPatchVS")
        p.fragmentFunction=lib.makeFunction(name:"sunPatchFS")
        let out=p.colorAttachments[0]!
        out.pixelFormat = .r16Float
        out.isBlendingEnabled=true
        out.sourceRGBBlendFactor = .one
        out.destinationRGBBlendFactor = .one
        pipeline=try d.makeRenderPipelineState(descriptor:p)
    }
    func pass(_ d:MTLDevice,_ eye:V,_ u:inout Uniforms)->MTLRenderPassDescriptor? {
        #if DETAIL_STUDY
        active=false
        #endif
        guard u.dive.x>0,u.time.y<0.999,u.sun.w>0.01,u.dive.z<=0 else {return nil}
        if order==nil {
            let stride=UInt16(side+1)
            var indices=[UInt16]()
            indices.reserveCapacity(side*side*6)
            for y in 0..<side {
                for x in 0..<side {
                    let j=UInt16(x)+UInt16(y)*stride
                    indices.append(j);indices.append(j+1);indices.append(j+stride)
                    indices.append(j+1);indices.append(j+1+stride);indices.append(j+stride)
                }
            }
            order=d.makeBuffer(bytes:indices,length:indices.count*2)
        }
        if atlas==nil {
            let descriptor=MTLTextureDescriptor.texture2DDescriptor(pixelFormat:.r16Float,
                width:texels*2,height:texels*2,mipmapped:false)
            descriptor.storageMode = .private
            descriptor.usage=[.shaderRead,.renderTarget]
            atlas=d.makeTexture(descriptor:descriptor)
        }
        guard order != nil,let atlas else {return nil}
        // Snap the origin to complete source and destination texels.
        // A one-pixel camera move must not change the caustic pattern.
        u.sunGrid=F(round(eye.x*10)*0.1,round(eye.z*10)*0.1,Float(side),Float(texels))
        let p=MTLRenderPassDescriptor()
        p.colorAttachments[0].texture=atlas
        p.colorAttachments[0].loadAction = .clear
        p.colorAttachments[0].clearColor=MTLClearColorMake(0,0,0,0)
        p.colorAttachments[0].storeAction = .store
        return p
    }
    func draw(_ e:MTLRenderCommandEncoder,_ u:inout Uniforms,_ current:MTLTexture) {
        guard let order else {return}
        #if DETAIL_STUDY
        active=true
        #endif
        e.setRenderPipelineState(pipeline)
        e.setVertexBytes(&u,length:MemoryLayout<Uniforms>.stride,index:1)
        e.setVertexTexture(current,index:0)
        e.drawIndexedPrimitives(type:.triangle,indexCount:side*side*6,indexType:.uint16,
            indexBuffer:order,indexBufferOffset:0,instanceCount:4)
    }
}

// Named vantage points in the same reach. Neither drawing convention nor
// simulation depends on the presence of a bridge, fish, or a particular date.
enum RiverView:Int,CaseIterable {
    case surface,underwater,rapids
    func camera(in world:World)->Camera {
        guard !world.setting.volcano else {return Camera().aboveGround(world)}
        func sight(_ z0:Float,_ side:Float,_ height:Float,_ z1:Float,_ offset:Float,_ level:Float)->Camera {
            let eye=V(stream(z0)+side,height,z0),target=V(stream(z1)+offset,level,z1)
            let back=eye-target
            return Camera(center:target,yaw:atan2(back.x,back.z),pitch:asin(back.y/length(back)),radius:length(back))
        }
        switch self {
        case .surface:return sight(-11.46,0.23,0.14,-10.185,-0.09,0.041)
        case .underwater:return sight(-10.09,-0.21,-0.16,-11.2,0.33,-0.22)
        case .rapids:return sight(-8.31,0.57,0.48,-9.69,0,0.055)
        }
    }
}
