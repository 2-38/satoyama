import Foundation
import Metal
import simd

// Each mesh patch shares its boundary with the next, including the line
// where the river exits into a tidal bay. Static topology, animated heights.
struct WaterSheet {
    let indices:MTLBuffer
    let rapids:MTLTexture
    let edge=16
    let count:Int
    func patches(volcano:Bool,bay:Bool)->(river:Int,sea:Int) {
        (8*(volcano || bay ? 65:68),volcano ? 96*20:bay ? 72*12:0)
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

    func draw(_ encoder:MTLRenderCommandEncoder,_ world:World,_ camera:Camera,_ bay:Bool,_ t:Float) {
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
        func surface(_ sea:Bool,_ patches:Int) {
            packet[0].x=sea ? 1:0
            packet.withUnsafeBytes {b in
                encoder.setVertexBytes(b.baseAddress!,length:b.count,index:2)
                encoder.setFragmentBytes(b.baseAddress!,length:b.count,index:3)
            }
            encoder.drawIndexedPrimitives(type:.triangle,indexCount:count,indexType:.uint16,indexBuffer:indices,indexBufferOffset:0,instanceCount:patches)
        }
        let areas=patches(volcano:volcano,bay:bay)
        surface(false,areas.river)
        if areas.sea>0 {surface(true,areas.sea)}
    }
}
