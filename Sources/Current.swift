import Foundation
import Metal
import simd

// Each mesh patch shares its boundary with the next, including the line
// where the river exits into a tidal bay. Static topology, animated heights.
struct WaterSheet {
    #if DETAIL_STUDY
    static var wholeSheet=false,fullMirror=false
    #endif
    let indices:MTLBuffer
    let rapids:MTLTexture
    let all:MTLBuffer
    let edge=16
    let count:Int
    func patches(volcano:Bool,bay:Bool)->(river:Int,sea:Int) {
        (8*(volcano || bay ? 65:68),volcano ? 96*20:bay ? 72*53:0)
    }

    init(_ device:MTLDevice,_ stones:[F]) throws {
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
        let w=256,h=1024
        var field=[UInt8](repeating:0,count:w*h*2)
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
                    let o=2*(y*w+x)
                    field[o]=max(field[o],UInt8(255*sat(rim*energy)))
                    field[o+1]=max(field[o+1],UInt8(255*sat(energy*wake*smooth(0,-0.22,flow)*smooth(-1,0,flow))))
                }
            }
        }
        let desc=MTLTextureDescriptor.texture2DDescriptor(pixelFormat:.rg8Unorm,width:w,height:h,mipmapped:false)
        desc.storageMode = .shared;desc.usage = .shaderRead
        guard let map=device.makeTexture(descriptor:desc) else {throw CocoaError(.coderValueNotFound)}
        field.withUnsafeBytes {map.replace(region:MTLRegionMake2D(0,0,w,h),mipmapLevel:0,withBytes:$0.baseAddress!,bytesPerRow:w*2)}
        rapids=map
    }

    // Only streamFS reads the planar reflection. Project a conservative
    // envelope of the wave surface through the actual (shaken) camera.
    // Clip tests use the wave crest. The sampling rectangle uses the
    // corresponding mean water level with the full normal-dependent shift.
    static func mirrorWindow(_ vp:M,_ view:ViewCone,_ volcano:Bool,_ bay:Bool,
                             _ tide:Float,_ width:Int,_ height:Int)->MTLScissorRect? {
        let full=MTLScissorRect(x:0,y:0,width:width,height:height)
        #if DETAIL_STUDY
        if wholeSheet || fullMirror {return full}
        #endif
        // Volcano coast cells extend nonlinearly to the horizon.
        if volcano || (abs(view.eye.y)<0.281 && abs(view.eye.x-stream(view.eye.z))<1.96) {return full}
        let (cx,cy,cz,_)=vp.columns
        let gain=length(P(cx.x,cz.x))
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
                let crest=wide+rise
                let first=stepX*(0.5-Float(nx)*0.5)
                let origin=vp*F(first,0,localZ,1)
                for i in 0..<nx {
                    let q=origin+forward*Float(i)
                    let furthest=q.w+crest.w+0.002
                    if furthest<=0 || abs(q.x)>furthest+crest.x || abs(q.y)>furthest+crest.y {continue}
                    let ray=q+cy*stage
                    let nearest=ray.w-bound.w
                    if nearest<0.004 {left = .zero;right=unit;return}
                    let hi=P(ray.x+bound.x,-ray.y+bound.y)
                    let lo=P(ray.x-bound.x,-ray.y-bound.y)
                    let far=ray.w+bound.w
                    let localX=first+Float(i)*stepX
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
        band(4,34,2,2,34)
        if bay && (left != .zero || right != unit) {band(18,14,4,4,-31)}
        if left.x>right.x || left.y>right.y {return nil}
        // Include one full 8x8 boundary group around every bilinear tap.
        let x=max(0,(Int(left.x*Float(width)) & ~7)-8)
        let y=max(0,(Int(left.y*Float(height)) & ~7)-8)
        let x1=min(width,(Int(right.x*Float(width)) & ~7)+16)
        let y1=min(height,(Int(right.y*Float(height)) & ~7)+16)
        return MTLScissorRect(x:x,y:y,width:x1-x,height:y1-y)
    }

    // The entire bay, including the distant side of a close-up, uses
    // the same 6.25 cm grid as the river. Reject only whole metre cells
    // outside the colour frustum. Reflections do not render the water.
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
        let places=world.ecology.animals.filter{$0.species == .fish && distance_squared(camera.eye,V($0.p.x,0,$0.p.y))<64}
        let wakes=places.prefix(8).map{F($0.p.x,$0.p.y,$0.heading,$0.pace)}
        var packet=[F(0,0,Float(wakes.count),volcano ? 1:0)]
        packet+=wakes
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
        func surface(_ sea:Bool,_ patches:Int)->Int {
            guard patches>0 else {return 0}
            var instances=patches
            if !sea || !volcano {
                let ids=selected(view,sea,patches)
                if ids.isEmpty {return 0}
                if ids.count<=2048 {
                    ids.withUnsafeBytes {encoder.setVertexBytes($0.baseAddress!,length:$0.count,index:0)}
                    instances=ids.count
                } else if ids.count<patches,let subset=indices.device.makeBuffer(bytes:ids,length:ids.count*2) {
                    encoder.setVertexBuffer(subset,offset:0,index:0)
                    instances=ids.count
                } else {encoder.setVertexBuffer(all,offset:0,index:0)}
            } else {encoder.setVertexBuffer(all,offset:0,index:0)}
            packet[0].x=sea ? 1:0
            packet.withUnsafeBytes {b in
                encoder.setVertexBytes(b.baseAddress!,length:b.count,index:2)
                encoder.setFragmentBytes(b.baseAddress!,length:b.count,index:3)
            }
            encoder.drawIndexedPrimitives(type:.triangle,indexCount:count,indexType:.uint16,indexBuffer:indices,indexBufferOffset:0,instanceCount:instances)
            return instances
        }
        let areas=patches(volcano:volcano,bay:bay)
        return (surface(false,areas.river),surface(true,areas.sea))
    }
}
