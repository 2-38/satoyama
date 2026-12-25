import simd
import Foundation

// Keep the visible road, its white lines and the surface used by figures
// in one place. Simulation and archive coordinates remain in metres above
// terrain. A paving layer must not move a bird perched on a branch.
enum Paving {
    struct Slab: Equatable {
        let center, size:V
        var stripe=false
        func overlaps(_ p:P,_ radius:P = .zero)->Bool {
            abs(p.x-center.x)<=size.x*0.5+radius.x && abs(p.y-center.z)<=size.z*0.5+radius.y
        }
    }
    static let reach:Float=30
    static let rows=3
    static let slabs:[Slab]={
        var out=[Slab]()
        for s:Float in [-1,1] {
            for row in -rows...rows {
                let z=Float(row)*10
                let start:Float=row==0 ? 3.27:4
                out.append(Slab(center:V(s*(reach+start)*0.5,0.564,z),size:V(reach-start,0.066,3.16)))
                for side:Float in [-1,1] {
                    out.append(Slab(center:V(s*17,0.601,z+side*1.31),size:V(25.8,0.012,0.042),stripe:true))
                }
            }
            for j in 0...2 {
                let x:Float=j==0 ? 4:Float(j)*9+3.5
                out.append(Slab(center:V(x*s,0.549,0),size:V(j==0 ? 0.93:1.64,0.079,Float(rows)*20)))
            }
        }
        return out
    }()

    static let lampPositions:[Float]=[5,13,22,29]
    static func lane(_ s:Float,_ row:Int)->Int {(row+rows)*2+(s>0 ? 1:0)}

    // The distance reached by a crew, measured along existing footpaths
    // from each bridge abutment. Until its turn, a lane stays a dirt trail.
    // No path or random state is stored in a save.
    struct Layout:Equatable {
        var end=SIMD16<UInt8>.zero
        // North and south, left and right banks respectively.
        var spine=SIMD4<UInt8>.zero
        init?(_ w:World) {
            guard let season=w.season,w.era>=3 else {return nil}
            let age=max(0,season.days-258)
            let distance=w.era>=4 ? 80:min(80,2+age*3/4)
            // The only through traffic modelled by Walkway is on row zero.
            // Extend to its turnaround over the weeks before cars arrive.
            let main=w.era>=4 ? 30:min(30,max(6,age-65))
            end[6]=UInt8(main)
            end[7]=UInt8(main)
            if w.hasHarbour && w.setting.coastline {end[1]=6}
            for j in w.lots.indices where w.lots[j].key != 0 {
                let door=w.entrance(j)
                let i=lane(door.x,Int(Walkway.row(door)/10))
                // Leave a short turnaround past the last doorway, even on
                // a row with a single farm. Retain the next stand of trees.
                let limit=min(30,Int(ceil(abs(door.x)+2.7)))
                end[i]=max(end[i],UInt8(limit))
            }
            for i in 0..<14 where end[i]>0 {
                let z=(i/2-3)*10
                let k=(z<0 ? 0:2)+i%2
                spine[k]=max(spine[k],UInt8(min(abs(z),distance)))
                let run=min(Int(end[i]),4+distance-abs(z))
                end[i]=run>4 ? UInt8(run):0
            }
        }
    }

    struct Plan {
        let layout:Layout
        var parts=[Slab]()
        var lights=SIMD4<UInt32>.zero
        init(_ pattern:Layout) {
            layout=pattern
            for i in 0..<14 {
                let bank:Float=i%2==0 ? -1:1
                let z=Float(i/2-3)*10
                let reach=Float(pattern.end[i])
                let start:Float=z==0 ? 3.27:4
                guard reach>start else {continue}
                parts.append(Slab(center:V(bank*(reach+start)*0.5,0.564,z),size:V(reach-start,0.066,3.16)))
                if reach>=8 {
                    for side:Float in [-1,1] {
                        parts.append(Slab(center:V(bank*(reach+4)*0.5,0.601,z+side*1.31),
                                          size:V(reach-4.2,0.012,0.042),stripe:true))
                    }
                }
                for k in lampPositions.indices where lampPositions[k]<reach {
                    lights[k] |= 1 << UInt32(i)
                }
                // Short transverse links need two occupied frontages.
                if i<12 {
                    for x:Float in [12.5,21.5] where min(reach,Float(pattern.end[i+2]))>x+1 {
                        parts.append(Slab(center:V(x*bank,0.549,z+5),size:V(1.64,0.079,10)))
                    }
                }
            }
            for s in 0...1 {
                let a=Float(pattern.spine[s]),b=Float(pattern.spine[s+2])
                if a+b>0 {
                    parts.append(Slab(center:V(s==0 ? -4:4,0.549,(b-a)*0.5),size:V(0.93,0.079,a+b)))
                }
            }
        }
        func permitsCar(_ i:Int)->Bool {layout.end[i]>=28}
        func lit(_ i:Int,_ k:Int)->Bool {lights[k] & (1 << UInt32(i)) != 0}
        func removesPlant(_ p:P,_ r:Float)->Bool {
            for slab in parts where !slab.stripe && slab.overlaps(p,P(repeating:r+0.08)) {return true}
            let i=lane(p.x,Int(Walkway.row(p)/10))
            if (0..<14).contains(i) && abs(abs(p.y-Walkway.row(p))-Walkway.lampOffset)<r+0.16 {
                for k in lampPositions.indices where lit(i,k) && abs(abs(p.x)-lampPositions[k])<r+0.16 {return true}
            }
            return false
        }
        // Only regenerate a vacant lot if construction reaches that lot.
        func nearby(_ j:Int)->[Slab] {
            let c=lotCenter(j)
            return parts.filter{!$0.stripe && $0.overlaps(c,P(5.6,6.2))}
        }
    }
    // The road foundation grades the surrounding 56 cm. Use the same
    // distance profile in the immutable terrain copy and at each foot.
    static func formation(_ y:Float,_ edge:Float)->Float {
        if edge>=0.56 {return y}
        let grade=max(0.526,min(y,0.544))
        return grade+(y-grade)*smooth(0.208,0.56,edge)
    }
    static func height(_ p:P,_ paved:Bool,_ plan:Plan?=nil)->Float {
        let ground=floorY(p)
        if !paved || abs(p.x)<2.70 || abs(p.x)>reach+0.56 || abs(p.y)>32.15 {return ground}
        var surface:Float=0,margin:Float=0.56
        for part in plan?.parts ?? slabs {
            let dx=abs(p.x-part.center.x)-part.size.x*0.5
            let dz=abs(p.y-part.center.z)-part.size.z*0.5
            let edge=max(dx,dz)
            if edge<=0 {surface=max(surface,part.center.y+part.size.y*0.5)}
            if !part.stripe {margin=min(margin,edge)}
        }
        if surface>0 {return max(surface,bridge(p) ? ground:0)}
        return bridge(p) ? ground:formation(ground,margin)
    }
}

extension World {
    func footing(_ p:P,_ plan:Paving.Plan?=nil)->V {
        if !hasBridge && bridge(p) {return V(p.x,impactGround(p),p.y)}
        let paving=plan ?? Paving.Layout(self).map(Paving.Plan.init)
        let crater=impactDisplacement(p)
        if crater != 0 {return V(p.x,impactFloor(p),p.y)}
        let sculpt=sculptDisplacement(p)
        if sculpt != 0 {
            if bridge(p) && hasBridge && !impactBridgeDestroyed {
                return V(p.x,Paving.height(p,era>=3,paving),p.y)
            }
            if era>=3 && abs(p.x)>=2.70 && abs(p.x)<=Paving.reach+0.56 && abs(p.y)<=32.15 {
                var surface:Float=0
                for part in paving?.parts ?? Paving.slabs {
                    let dx=abs(p.x-part.center.x)-part.size.x*0.5
                    let dz=abs(p.y-part.center.z)-part.size.z*0.5
                    if max(dx,dz)<=0 {surface=max(surface,part.center.y+part.size.y*0.5)}
                }
                if surface>0 {return V(p.x,max(surface,impactFloor(p)),p.y)}
            }
            return V(p.x,impactFloor(p),p.y)
        }
        return V(p.x,Paving.height(p,era>=3,paving),p.y)
    }
}
