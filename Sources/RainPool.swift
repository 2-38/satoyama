import Foundation
import Metal
import simd

// Small basins on the unpaved grade. Locate true local low points of
// ground(x,z); the wetness model only determines how high they fill.
// Depth against the same scanned gravel makes the shoreline, including
// individual stones. No additional weather or water is written to a save.
struct RainPool {
    let indices,bead:MTLBuffer
    static let width=64,depth=108
    static let count=width*depth*6
    init(_ device:MTLDevice) throws {
        var i:[UInt16]=[]
        i.reserveCapacity(Self.count)
        let stride=UInt16(Self.width+1)
        for z in 0..<Self.depth {
            for x in 0..<Self.width {
                let a=UInt16(x)+stride*UInt16(z),b=a+stride
                i.append(contentsOf:[a,b,b+1,a,b+1,a+1])
            }
        }
        guard let buffer=device.makeBuffer(bytes:i,length:i.count*MemoryLayout<UInt16>.stride)
            else {throw CocoaError(.coderValueNotFound)}
        indices=buffer
        var sphere=[UInt16]()
        for z in 0..<8 {
            for x in 0..<12 {
                let a=UInt16(x+z*13),b=a+13
                sphere.append(contentsOf:[a,b,b+1,a,b+1,a+1])
            }
        }
        guard let mesh=device.makeBuffer(bytes:sphere,length:sphere.count*2) else {throw CocoaError(.coderValueNotFound)}
        bead=mesh
    }
    static func pools(_ world:World,_ view:ViewCone?,_ paths:Footpaths?,rain:Float?=nil)->[F] {
        let eye=view?.eye ?? up
        guard !world.setting.volcano,world.era<3,world.season==nil || paths != nil,
              abs(eye.x)<44,abs(eye.z)<44,eye.y>0.534,eye.y<12 else {return []}
        let top=world.reservoir.wetTop
        let saturation=smooth(0.804,0.997,top)
        let runoff=smooth(0.003,0.345,Float(world.reservoir.fast))
        let rainfall=rain ?? (world.rain ? 1:0)
        let level:Float=0.53285+0.00375*rainfall+0.00434*saturation+0.00168*runoff
        if level<=0.5332 {return []}
        let n=Footpaths.edge
        func occupied(_ q:P)->Bool {
            if let paths {
                let x=Int((q.x/72+0.5)*Float(n)),z=Int((q.y/72+0.5)*Float(n))
                // An additional 80 cm guard covers small partial puddles
                // that terminate just beyond the end of a worn footpath.
                for r in stride(from:z-6,through:z+6,by:3) {
                    for c in stride(from:x-4,through:x+4,by:2) where paths.distanceField[c+n*r]>87 {return true}
                }
                return false
            }
            let ax=abs(q.x),az=abs(q.y)
            let furthest:Float=world.era==0 ? 12:21
            let end=10*Float(min(2,world.era))
            let row=min(round(az*0.1)*10,end)
            if ax<furthest+0.6 && abs(az-row)<1.88 {return true}
            if world.era<1 || az>end+1 {return false}
            return abs(ax-4)<1 || abs(ax-12.5)<1.35 || (world.era==2 && abs(ax-21.5)<1.35)
        }
        var sites=[F]()
        for j in -10...10 {
            let z=Float(j)*Float.pi/1.1
            if view != nil && abs(z-eye.z)>12 {continue}
            for k in -18...19 where (k+j) & 1 == 0 {
                let x=Float.pi*(Float(k)*0.5-0.25),q=P(x,z)
                if (view != nil && abs(x-eye.x)>12) || abs(x)<3.54 || bank(q)<2.93 {continue}
                let delta=V(x,level,z)-eye
                let range=length(delta)
                if let view,range>12 || !view.sees(delta,dot(delta,view.direction),1.15) {continue}
                if !occupied(q) {continue}
                let fade=view==nil ? 1:1-smooth(7.5,12,range)
                let h=level-0.0011*(0.5+0.5*sin(x*2.733+z*3.142))
                if h<=0.5332 {continue}
                sites.append(F(x,h,z,fade))
            }
        }
        return sites
    }
    // Recreate the short trail from the car's pose at each splash.
    // The age of a bead comes from simulation time, including rewind.
    static func spray(_ time:Float,_ view:ViewCone,_ plan:Paving.Plan?)->[F] {
        guard time>=0 && view.eye.y<7 && abs(view.eye.z)<34 && abs(view.eye.x)<37 else {return []}
        var hits=[F]()
        let span:Float=0.046
        for j in 0..<14 where plan?.permitsCar(j) != false {
            let recent=MotorPose(j,time)
            let check=V(recent.p.x,0.68,recent.p.y)-view.eye
            if length_squared(check)>100 || !view.sees(check,dot(check,view.direction),3.37) {continue}
            let geometry=MotorPose.axles(recent.model)
            let facing:Float=j%2==0 ? -1:1
            for axle in [geometry.x,geometry.y] {
                for side:Float in [-1,1] {
                    let spin=Float(j)*0.011+side*0.007+axle*0.002
                    let last=floor((time+spin)/span)*span-spin
                    for sample in 0..<6 {
                        let birth=last-span*Float(sample)
                        if birth<0 {continue}
                        let then=MotorPose(j,birth)
                        let force=smooth(0.72,4.83,abs(then.speed))
                        if force<0.035 {continue}
                        let direction=facing*(then.speed<0 ? -1:1)
                        let x=then.p.x+facing*axle-direction*0.056
                        let z=then.p.y+side*(recent.model==0 ? 0.644:0.646)
                        let delta=V(x,0.61,z)-view.eye
                        let cameraRange=length(delta)
                        if cameraRange>7.3 || !view.sees(delta,dot(delta,view.direction),0.519) {continue}
                        let intensity=force*smooth(7.3,3.27,cameraRange)
                        if intensity<0.02 {continue}
                        hits.append(F(x,z,max(0,time-birth),intensity))
                        hits.append(F(RoadBed.plane,side,direction,abs(then.speed)))
                    }
                }
            }
        }
        return hits
    }
    func spray(_ e:MTLRenderCommandEncoder,_ state:MTLRenderPipelineState,_ time:Float,_ lens:ViewCone,_ plan:Paving.Plan?) {
        let trail=Self.spray(time,lens,plan)
        if trail.isEmpty {return}
        e.setRenderPipelineState(state)
        trail.withUnsafeBytes { bytes in
            for start in stride(from:0,to:bytes.count,by:2048) {
                let n=min(2048,bytes.count-start)
                e.setVertexBytes(bytes.baseAddress!.advanced(by:start),length:n,index:0)
                e.drawIndexedPrimitives(type:.triangle,indexCount:12*8*6,indexType:.uint16,indexBuffer:bead,
                                        indexBufferOffset:0,instanceCount:(n/32)*13)
            }
        }
    }
    func splash(_ e:MTLRenderCommandEncoder,_ state:MTLRenderPipelineState,_ sites:[F],_ rings:[F]) {
        var bursts=[F]()
        for hit in rings.dropFirst() where hit.z<0.269 && hit.w>=0.185 {
            func r2(_ q:F)->Float {length_squared(P(q.x-hit.x,q.z-hit.y))}
            guard let here=sites.min(by:{r2($0)<r2($1)}),r2(here)<0.94 else {continue}
            bursts.append(hit)
            bursts.append(F(here.y,0,0,0))
        }
        if bursts.isEmpty {return}
        e.setRenderPipelineState(state)
        bursts.withUnsafeBytes {e.setVertexBytes($0.baseAddress!,length:$0.count,index:0)}
        e.drawIndexedPrimitives(type:.triangle,indexCount:12*8*6,indexType:.uint16,indexBuffer:bead,
                                indexBufferOffset:0,instanceCount:(bursts.count/2)*13)
    }
    func draw(_ e:MTLRenderCommandEncoder,_ sites:[F],_ rings:[F]) {
        rings.withUnsafeBytes {bytes in
            e.setVertexBytes(bytes.baseAddress!,length:bytes.count,index:2)
            e.setFragmentBytes(bytes.baseAddress!,length:bytes.count,index:3)
        }
        // At most 256 packed centres per setVertexBytes call.
        for j in stride(from:0,to:sites.count,by:256) {
            let n=min(256,sites.count-j)
            sites.withUnsafeBufferPointer {list in
                e.setVertexBytes(list.baseAddress!+j,length:n*MemoryLayout<F>.stride,index:0)
            }
            e.drawIndexedPrimitives(type:.triangle,indexCount:Self.count,indexType:.uint16,indexBuffer:indices,
                                    indexBufferOffset:0,instanceCount:n)
        }
    }
}

struct PressureWaves {
    private struct Sole:Hashable {
        let tag:Int,count:Int,leg:Int
    }
    private var soles=[Sole:V]()
    private var time:Float?
    // Positions stay on the ground after the paw has lifted. Packed
    // impacts contain horizontal location, time since landing and scale.
    private var strikes=[F]()
    mutating func sample(_ t:Float,_ footprints:[Footprint],_ pools:[F])->[F] {
        let dt=t-(time ?? t)
        defer {time=t}
        if pools.isEmpty || dt<0 || dt>0.161 {
            strikes.removeAll(keepingCapacity:true)
            soles.removeAll(keepingCapacity:true)
        }
        if pools.isEmpty {return [.zero]}
        if dt>0 || soles.isEmpty {
            var next=[Sole:V]()
            for k in strikes.indices {strikes[k].z+=dt}
            strikes.removeAll{$0.z>=0.47}
            for animal in footprints {
                let count=animal.paws.count
                for (leg,q) in animal.paws.enumerated() {
                    let id=Sole(tag:animal.owner,count:count,leg:leg)
                    next[id]=q
                    guard let prev=soles[id],prev.y>q.y+0.00025,
                          distance_squared(prev,q)<0.0529 else {continue}
                    for pool in pools {
                        let surface=pool.y
                        guard prev.y>surface,q.y<=surface else {continue}
                        let portion=(surface-q.y)/(prev.y-q.y)
                        let p=q+(prev-q)*portion
                        let diff=P(p.x-pool.x,p.z-pool.z)
                        guard length_squared(diff)<0.94,ground(P(p.x,p.z))<surface+0.0005 else {continue}
                        let energy=smooth(0.09,0.50,(prev.y-q.y)/dt)
                        let pressure=(count==4 ? 0.539:1)*min(1,max(0.28,animal.size))*(0.48+0.66*energy)
                        strikes.append(F(p.x,p.z,portion*dt,pressure))
                        break
                    }
                }
            }
            soles=next
            if strikes.count>8 {strikes.removeFirst(strikes.count-8)}
        }
        return [F(Float(strikes.count),0,0,0)]+strikes
    }
}
