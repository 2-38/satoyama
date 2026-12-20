import Foundation
import simd

// Values sent to the renderer and the saver. No list of occupants, sleep
// schedules, elapsed times or links between a figure and a household.
extension World {
    var windowLight:[UInt8]? {householdLights(transmission:windowTransmission)}
    // A blackout cloth suppresses light reaching the road. Inside the
    // occupants can read by a dim lamp even while the sash is covered.
    var roomLight:[UInt8]? {householdLights(transmission:blackout ? 0.36:1)}
    private func householdLights(transmission:Float)->[UInt8]? {
        guard socialStart != nil,let s=season,let line=lineage else {return nil}
        var brightest=[Float](repeating:0,count:lots.count)
        var total=brightest,count=brightest
        for p in people {
            guard let id=p.identity,line.members.indices.contains(id) else {continue}
            let m=line.members[id],i=m.home
            guard m.alive,lots.indices.contains(i),lots[i].use.beds>0,let n=night(m) else {continue}
            let minute=Float(n.minute),bed=Float(n.schedule.bed),rise=Float(n.schedule.wake)
            // The evening fades at each participant's own bedtime, and
            // a late arrival briefly lights the entry. An empty building
            // does not have a full set of glowing rooms.
            let awake=max(1-smooth(bed-12,bed+9,minute),smooth(rise-10,rise+12,minute))
            let d=distance(p.p,entrance(i))
            var light=awake*(0.16+0.84*(1-smooth(2.3,10,d)))
            if let trip=p.passage,trip.lot==i {
                let age=Float(max(0,s.elapsed-(trip.arrived ?? s.elapsed)))/600
                light=max(awake,1-smooth(3,19,age))
            }
            if p.flee>tick {light*=0.2}
            count[i]+=1;total[i]+=light;brightest[i]=max(brightest[i],light)
        }
        return lots.indices.map{ j in
            guard count[j]>0 else {return UInt8(0)}
            let group=total[j]/count[j],large=lots[j].use != .home
            let on=large ? 0.82*group+0.18*brightest[j]:0.25*group+0.75*brightest[j]
            return UInt8((255*sat(on)*transmission).rounded())
        }
    }
}

// Fixed geometry and moving doors share a coordinate frame with the
// animation and the shoe contacts. Local +z points towards the street.
extension Threshold {
    var sill:V {V(front.x,height,front.y)}
    func depth(_ p:V)->Float {dot(P(p.x,p.z)-front,outward)}
    func groundHeight(_ z:Float,_ base:Float,_ easing:Float)->Float {
        let top=height
        let middle=0.56+(height-0.56)*0.54
        let first=smooth(lowerStep+easing,lowerStep-easing,z)
        let second=smooth(platform+easing,platform-easing,z)
        return base+(middle-base)*first+(top-middle)*second
    }
}

extension World {
    func entranceView(_ p:Person)->Camera? {
        guard let e=p.passage,builtDoor(e.lot) else {return nil}
        let door=threshold(at:e.lot)
        let outward=V(door.outward.x,0,door.outward.y)
        // Show the actual door, not the reserved spot on the pavement.
        // Remain outside, at the same side of the street as the entrance.
        return Camera(center:door.sill+up*0.91+outward*0.52,yaw:door.angle+0.26,
                      pitch:0.13,radius:4.75)
    }
}

extension Threshold {
    // Leave the 13 mm inner grip in the opening, with a 10 mm gap
    // between its outer radius and the jamb at the end of the run.
    var travel:Float {halfWidth-0.087}
    // The two recessed pulls run along the leading edges of the leaves.
    // Use the *same* points for the brass and the hand constraint.
    func pull(_ side:Float,_ open:Float,_ outside:Bool)->V {
        V(side*(0.064+open*travel),0.885,outside ? 0.277:0.072)
    }
    func global(_ local:V)->V {
        sill+V(across.x*local.x+outward.x*local.z,local.y,
               across.y*local.x+outward.y*local.z)
    }
}

struct DoorMotion {
    let threshold:Threshold
    let point:V
    let heading,pace,phase,lean,open,reach:Float
    let leaving:Bool
    func rail(_ side:Float)->V {
        threshold.global(threshold.pull(leaving ? side:-side,open,!leaving))
    }

    init(_ p:Person,_ e:Doorway,_ w:World,_ fraction:Float,_ paving:Paving.Plan?) {
        let door=w.threshold(at:e.lot)
        threshold=door;leaving=e.leaving
        let f=Float(e.step)+(e.leaving ? 1:-1)*(1-sat(fraction))
        // The same path is reversible. Waking up or a warning can
        // change direction while still on the steps.
        let t=sat(f/Float(Doorway.frames))
        let m:Float=e.leaving ? -1:1
        let size=w.resident(p)?.stature(w.familyTime) ?? 1
        let rate:Float=p.species==0 ? 5.24/max(0.27,size):p.species==1 ? 13.2:17
        let along=door.outward,across=door.across
        let delta=p.p-door.front
        let x=dot(delta,across),z=dot(delta,along)
        let manual=p.species==0 && w.lots[e.lot].use == .home
        let arm=manual ? max(0.51,min(1.05,size)):1
        let outer:Float=0.277+0.38*arm
        let inner:Float=0.072-0.42*arm
        let stroke:Float=manual ? min(1,0.466*arm/door.travel):1
        func path(_ s:Float)->P {
            // Line up with the landing before the last riser.
            let along=smooth(0,0.365,s)
            let cross=smooth(0,0.289,s)
            let pass=smooth(0.548,0.685,s)
            let back=smooth(0.862,1,s)
            let depth=z+(outer-z)*along+(inner-outer)*pass+(-0.92-inner)*back
            return P(x*(1-cross),depth)
        }
        let a=path(t),b=path(t-0.004),c=path(t+0.004)
        let travel=(c-b)*(10/(Float(Doorway.frames)*0.008))*m
        let q=door.front+across*a.x+along*a.y
        let road=w.footing(q,paving)
        point=V(q.x,door.groundHeight(a.y,road.y,0.235),q.y)
        let d=across*travel.x+along*travel.y
        let face=door.angle+(e.leaving ? 0:Float.pi)
        let yaw=length_squared(d)>0.0001 ? atan2(d.x,d.y):face
        let relative=yaw-face
        let approach=face+atan2(sin(relative),cos(relative))*(1-smooth(0.215,0.30,t))
        let start=e.leaving ? door.angle:p.heading
        let difference=approach-start
        heading=start+atan2(sin(difference),cos(difference))*smooth(0,0.137,t)
        pace=length(d)
        let meters=distance(P(x,z),P(0,outer))
        let leg=meters-distance(a,P(0,outer))
        let travelled=t<0.365 ? leg:meters+outer-a.y
        phase=p.gait+rate*(e.leaving ? meters+outer+0.92-travelled:travelled)
        lean=(0.042+0.11*smooth(2.07,1.8,door.clearHeight))*smooth(1.16,0.34,a.y)
        if manual {
            // Hold while the panels slide. Release before passing
            // between them. Let the return spring close behind us.
            open=stroke*smooth(0.365,0.493,t)*(1-smooth(0.743,0.863,t))
            reach=e.leaving ? smooth(0.670,0.743,t)*(1-smooth(0.863,0.962,t))
                            : smooth(0.258,0.365,t)*(1-smooth(0.493,0.564,t))
        } else {
            reach=0
            open=(p.species==0 ? 1:0.65)*smooth(0.291,0.453,t)*(1-smooth(0.773,0.924,t))
        }
    }
}

extension Mesh {
    // Cut the opening once per parcel build. Clip triangles in local
    // coordinates and interpolate normals/colour, leaving the original
    // panels, balcony and weathering untouched on either side of the door.
    private func recess(_ gate:Threshold) {
        let x=gate.across,z=gate.outward
        let half=gate.halfWidth+0.016
        let low=gate.sill-up*0.008
        let height=gate.clearHeight+0.036
        let lower=V(-half,0,-1.41),upper=V(half,height,1.1)
        func local(_ v:Vertex)->V {
            let delta=v.p.xyz-low
            let p=P(delta.x,delta.z)
            return V(dot(p,x),delta.y,dot(p,z))
        }
        let pts=v.map(local)
        var output=[UInt32]()
        output.reserveCapacity(i.count+512)
        typealias Corner=(vertex:Vertex,point:V)
        func addPoly(_ poly:[Corner]){
            guard poly.count>=3 else {return}
            let start=UInt32(v.count)
            v.append(contentsOf:poly.map(\.vertex))
            for j in 2..<poly.count {
                let end=start+UInt32(j)
                output.append(start);output.append(end-1);output.append(end)
            }
        }
        for first in stride(from:0,to:i.count,by:3) {
            let a=Int(i[first]),b=Int(i[first+1]),c=Int(i[first+2])
            let lo=simd_min(pts[a],simd_min(pts[b],pts[c]))
            let hi=simd_max(pts[a],simd_max(pts[b],pts[c]))
            if hi.x<=lower.x || lo.x>=upper.x || hi.y<=lower.y || lo.y>=upper.y ||
               hi.z<=lower.z || lo.z>=upper.z {
                output.append(i[first]);output.append(i[first+1]);output.append(i[first+2]);continue
            }
            var inside:[Corner]=[(v[a],pts[a]),(v[b],pts[b]),(v[c],pts[c])]
            for n in 0..<6 {
                let axis=n/2,positive=n%2==0
                let bound=positive ? lower[axis]:upper[axis]
                if positive ? lo[axis]>=bound:hi[axis]<=bound {continue}
                guard var last=inside.last else {break}
                var outer=[Corner](),next=[Corner]()
                for item in inside {
                    let l=last.point[axis]-bound,r=item.point[axis]-bound
                    let p=positive ? l>=0:l<=0, q=positive ? r>=0:r<=0
                    if p != q {
                        let k=l/(l-r),j=last.vertex,h=item.vertex
                        var normal=j.n+(h.n-j.n)*k
                        normal.w=j.n.w
                        let vertex=Vertex(p:j.p+(h.p-j.p)*k,n:normal,c:j.c+(h.c-j.c)*k)
                        let part:Corner=(vertex,last.point+(item.point-last.point)*k)
                        next.append(part);outer.append(part)
                    }
                    if q {next.append(item)} else {outer.append(item)}
                    last=item
                }
                addPoly(outer)
                inside=next
            }
        }
        i=output
    }

    func entranceHall(_ door:Threshold,_ traditional:Bool,openBack:Bool=false) {
        recess(door)
        pose(door.sill,door.angle)
        defer {pose()}
        let w=door.halfWidth,h=door.clearHeight
        let frame=traditional ? rgb(0x593d2a):rgb(0x45423b)
        let metal:Float=traditional ? 2:63
        let floor=traditional ? rgb(0x765035):rgb(0x777570)
        let depth=door.platform
        let wall=traditional ? rgb(0x5f4a35):rgb(0x565047)
        let finish:Float=traditional ? 2:64
        // A shallow genkan, with a step up to the inside living area.
        // For a continuous stairwell, leave the back open. The false
        // ceiling of the exterior-only genkan would cover two treads.
        if !openBack {
            box(V(0,h*0.5,-1.39),V(w*2+0.15,h+0.12,0.077),wall*0.43,finish)
            box(V(0,h,-0.65),V(w*2+0.12,0.052,1.53),wall*0.53,finish)
            for sign:Float in [-1,1] {
                box(V(sign*(w+0.03),h*0.5,-0.646),V(0.065,h,1.55),wall*(sign<0 ? 0.8:0.66),finish)
                box(V(sign*(w+0.046),h*0.5,0.071),V(0.088,h+0.091,0.101),frame,metal)
            }
            box(V(0,h+0.021,0.125),V(2*w+0.15,0.098,0.183),frame,metal)
            for side:Float in [-1,1] {
                box(V(side*0.177,1.31,-1.341),V(0.327,0.584,0.015),rgb(0x8e7550),5)
                for k in -2...2 {
                    box(V(side*0.177+Float(k)*0.055,1.31,-1.323),V(0.013,0.586,0.018),frame,metal)
                }
            }
        }
        let run:Float=openBack ? 0.67:1.42
        box(V(0,-0.05,(depth-run)*0.5),V(2*w+0.09,0.10,depth+run),floor,finish)
        box(V(0,0.009,0.138),V(2*w+0.12,0.018,0.146),frame,metal)
        let rise=door.height-0.56
        let tread=door.lowerStep-depth
        if tread>0 {
            box(V(0,-rise*0.744,depth+tread*0.5),V(2*w+0.164,rise*0.57,tread),floor*0.82,finish)
        }
    }

    // Two thin, independently sliding leaves. The mesh, its normals and
    // its cast shadow move together in the same coordinate system.
    func slidingDoor(_ door:Threshold,_ opening:Float,_ wood:Bool,_ glazed:Bool,_ apartment:Bool) {
        pose(door.sill,door.angle)
        defer {pose()}
        let w=door.halfWidth,h=door.clearHeight-0.062
        let trim=wood ? rgb(0x4d3220):rgb(0x353832)
        let face=wood ? rgb(0x885c37):rgb(0x685f51)
        let m:Float=wood ? 2:63
        for side:Float in [-1,1] {
            let x=side*(w*0.5+opening*door.travel)
            let center=V(x,0.023+h*0.5,0.159)
            let size=V(w-0.004,h,0.041)
            box(center,size,glazed ? (apartment ? rgb(0x334b50):rgb(0x8c8a76)):face,
                glazed ? 28:m)
            for edge:Float in [-1,1] {
                box(center+V((w*0.5-0.019)*edge,0,0.031),V(0.034,h,0.041),trim,m)
                box(center+V(0,(h*0.5-0.038)*edge,0.031),V(w,0.077,0.045),trim,m)
            }
            if !apartment {
                for k in -2...2 {
                    box(center+V(Float(k)*w*0.146,0,0.038),V(0.016,h-0.095,0.032),trim,m)
                }
                for y:Float in [-0.618,0.48] {
                    box(center+V(0,y,0.036),V(w,0.042,0.033),trim,m)
                }
            } else {
                box(center+V(0,0.04,0.035),V(w,0.043,0.04),rgb(0x9f955d),7)
            }
            for outside in [true,false] {
                let lock=door.pull(side,opening,outside)
                let length:Float=outside ? -0.075:0.072
                rod(lock-up*0.464,lock+up*0.464,0.013,0.013,rgb(0xb7a277),63,10)
                for v:Float in [-1,1] {
                    let o=lock+up*(v*0.452)
                    rod(o,o+south*length,0.012,0.012,trim,63,9)
                }
            }
        }
    }
}
