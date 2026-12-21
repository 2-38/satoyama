import Foundation
import simd

// A visit borrows the live or replayed village. Neither the cut plane nor a
// resident's room assignment is part of Archive, Camera or Scenery.
struct HouseVisit: Equatable {
    let lot:Int
    var floor:Int
}

struct RoomShell:Equatable {
    let visit:HouseVisit
    let kind:Use
    let style:HomeStyle?
    let levels:Int
    let center:V
    let angle:Float
    let width,depth,height:Float // usable half extents, ceiling from the floor
    let gate,gateHalf,gateHeight,step,landing:Float
    let seed:UInt64
    var tiled:Bool {style == .tile}
    var old:Bool {tiled || style == .thatch}
    var apartments:Bool {kind != .home}
    var lobby:Bool {apartments && visit.floor==0}
    var stairs:Bool {style == .twoStorey}
    var upper:Bool {visit.floor>0}
    var axis:V {dir(angle)}
    var across:V {cross(up,axis)}
    var hand:Float {gate<0 ? -1:1}

    init?(_ world:World,_ place:HouseVisit) {
        let j=place.lot
        guard world.season != nil,world.builtDoor(j),!world.setting.volcano else {return nil}
        let door=world.threshold(at:j),site=world.site(j),use=world.lots[j].use
        let roof=use == .home ? world.visibleHomeStyle(at:j):nil
        let floors=use == .home ? (roof == .twoStorey ? 2:1):use.floors(at:j)
        guard (0..<floors).contains(place.floor) else {return nil}
        visit=place;levels=floors;kind=use;style=roof
        seed=world.setting.seed &+ UInt64(j*127+place.floor*389)
        angle=door.angle
        gate=dot(door.front-site,door.across)
        gateHeight=door.clearHeight;gateHalf=door.halfWidth
        step=door.lowerStep;landing=door.platform
        // The cottage jamb spans a quarter bay. Deriving the span from
        // the same threshold avoids drawing a second, slightly different RNG.
        let y=V(site.x,door.height,site.y)
        let d=dot(door.front-site,door.outward)
        if roof == .thatch {
            width=abs(gate)*4-0.077
            depth=d-0.073;height=door.clearHeight+0.10
            center=y
        } else if roof == .tile {
            width=2.928;depth=d-0.073;height=2.39;center=y
        } else if use == .home {
            if place.floor==0 {
                width=2.865;depth=d-0.073;height=2.417;center=y
            } else {
                let offset:Float=gate<0 ? 0.55:-0.55
                center=y+cross(up,dir(door.angle))*offset-dir(door.angle)*0.29+up*2.70
                width=2.275;depth=1.577;height=2.51
            }
        } else {
            width=3.078;depth=d-0.073;height=2.50
            center=y+up*Float(place.floor)*2.85
        }
    }

    func map(_ q:V)->V {center+q.x*across+q.y*up+q.z*axis}
    func local(_ p:V)->V {
        let v=p-center
        return V(dot(v,across),v.y,dot(v,axis))
    }
    var entry:V {V(gate,0,depth+0.073-0.92)}
    // At the head of the stairs or just outside the lift.
    var landingPoint:V {
        apartments ? V(-2.42,0,depth-1.1):HouseStair(self).head
    }
    func title(_ world:World)->String {
        let house=style?.label ?? (kind == .flat ? "集合住宅":"高層住宅")
        let level=levels==1 ? "":lobby ? " 1階 玄関":" \(visit.floor+1)階"
        let works=world.lots[visit.lot].renewal == nil ? "":"（建て替え中）"
        return "\(house)\(level)\(works)"
    }

    // Four bits, from the street round the side of the house. A wall is
    // opened only when looking in from outside its own plane. Near the
    // floor the viewer can actually sit inside with all four walls up.
    func cut(_ eye:V)->Int {
        let q=local(eye)
        var mask=0
        let over=smooth(height-0.14,height+2.80,q.y)
        if q.z>depth*(0.95-over*0.68) {mask|=1}
        if q.x>width*(0.95-over*0.68) {mask|=2}
        if -q.z>depth*(0.95-over*0.68) {mask|=4}
        if -q.x>width*(0.95-over*0.68) {mask|=8}
        if q.y>height-0.32 || mask != 0 {mask|=16}
        return mask
    }
    func view(aspect:Float,angle:Float?=nil,tilt:Float=0.78)->Camera {
        let yaw=angle ?? (stairs ? hand*0.532:0.28)
        let target=center+up*0.63
        var r:Float=0
        let sight=axis*cos(yaw)+across*sin(yaw)
        let z=sight*cos(tilt)+up*sin(tilt),x=cross(up,sight),y=cross(z,x)
        for side:Float in [-1,1] {
            for end:Float in [-1,1] {
                for high:Float in [-0.025,height] {
                    let p=map(V(side*width,high,end*depth))-target
                    let near=dot(p,z)
                    let horizontal=abs(dot(p,x))*2.14/max(0.43,aspect)*1.07
                    let vertical=dot(p,y)*2.14
                    let verticalBound=vertical>=0 ? vertical*1.12:-vertical*1.19
                    r=max(r,near+max(horizontal,verticalBound))
                }
            }
        }
        return Camera(center:target,yaw:self.angle+yaw,pitch:tilt,radius:r)
    }
}

// The entrance and the recorded home decide who belongs to the address.
// Only people actually across the threshold are visible. Never place a
// duplicate indoors while someone is at work, in the street or fleeing.
struct HouseLayout {
    let lot,levels:Int
    let addresses:[Int:Int] // world.people offset -> storey
    let occupants:[Int]
    let guests:[Int]
    var firstLivedIn:Int {levels==1 ? 0:1}
    func floor(for person:Int)->Int? {addresses[person]}

    init?(_ w:World,_ j:Int) {
        guard let shell=RoomShell(w,HouseVisit(lot:j,floor:0)) else {return nil}
        lot=j;levels=shell.levels
        let base=shell.levels==1 ? 0:1
        let home=w.people.indices.filter{ i in
            let p=w.people[i]
            if let step=p.passage {return step.lot==j}
            return w.householder(p)?.home==j
        }
        let people=home.filter{w.people[$0].species==0}.sorted {
            let a=w.resident(w.people[$0]),b=w.resident(w.people[$1])
            return (a?.household ?? -1,a?.id ?? $0)<(b?.household ?? -1,b?.id ?? $1)
        }
        let pets=home.filter{w.people[$0].species != 0}.sorted {
            (w.people[$0].pet?.id ?? $0)<(w.people[$1].pet?.id ?? $1)
        }
        occupants=people+pets
        guests=occupants.filter{w.people[$0].passage?.inside==true}
        let count=shell.levels-base
        var number=[Int:Int](),hosts=[Int:Int]()
        var free=Array(repeating:shell.apartments ? 5:4,count:count)
        var next=0
        // Try to fit a household together before sharing the next level.
        // Physical floor choices derive solely from this frame, including
        // in a replay before a move, death or completed building.
        let byFamily=Dictionary(grouping:people){w.resident(w.people[$0])?.household ?? -1}
        for key in byFamily.keys.sorted() {
            guard let group=byFamily[key] else {continue}
            let order=(0..<count).map{(next+$0)%count}
            var f=order.first{free[$0]>=group.count} ?? order.max{free[$0]<free[$1]} ?? 0
            for a in group {
                if free[f]<=0 {f=order.max{free[$0]<free[$1]} ?? f}
                let room=shell.stairs && free[f]<=0 ? 0:base+f
                number[a]=room;free[f]-=1
                if let id=w.people[a].identity {hosts[id]=room}
            }
            next=(f+1)%count
        }
        // Leave the stair landing clear in a busy household. Beyond
        // four futons the common room is used for sleeping too. Keep
        // a pet with its keeper whenever the bedroom can hold both.
        var shared=max(0,5-people.count)
        for a in pets {
            var level=w.people[a].pet?.keeper.flatMap{hosts[$0]} ?? base
            if shell.stairs && level>0 {
                if shared>0 {shared-=1} else {level=0}
            }
            number[a]=level
        }
        addresses=number
    }

    func bestFloor(_ w:World,for id:Int?=nil)->Int {
        if let i=id,let f=addresses[i] {return f}
        let priority=guests.first(where:{w.people[$0].species==0}) ?? guests.first
        return priority.flatMap{addresses[$0]} ?? (levels>1 && w.lots[lot].use == .home ? 0:firstLivedIn)
    }
}

struct RoomMat {
    let index:Int
    let point:V
    let size:P
    let yaw:Float
    var half:P {size*0.5}
    func covers(_ pos:P,pad:Float)->Bool {
        let q=abs(pos-P(point.x,point.z))
        return q.x<half.x+pad && q.y<half.y+pad
    }
}

// Local metres are measured from the floor, with the street at +z.
// Keep the middle of the genkan passable. Move spare cushions against
// the wall instead of laying a futon over the low table.
struct RoomPlan {
    let shell:RoomShell
    let home:HouseLayout
    let mats:[RoomMat]
    let overflow:[Int]
    let traffic:[Int]
    let blackout:Bool
    let tea:Bool
    let furnitureSide:Float
    let computer:HomeDesk?
    var entry:V {shell.upper ? shell.landingPoint:shell.entry}

    init?(_ w:World,_ place:HouseVisit) {
        guard let s=RoomShell(w,place),let layout=HouseLayout(w,place.lot) else {return nil}
        shell=s;home=layout
        blackout=w.blackout
        let floor=place.floor
        let side:Float=s.upper && s.apartments ? 1:-s.hand
        furnitureSide=side
        let people=layout.occupants.filter{layout.floor(for:$0)==floor}
        // Keep the bedding before the sleeper arrives at it, with a
        // reserved lane at the foot of the row. A dog or cat may nap in
        // daylight. Absent people must not occupy a second location.
        let present=people.filter{w.people[$0].passage?.lot==place.lot}
        let sleepers=present.filter{w.people[$0].species==0}
        let companions=present.filter{w.people[$0].species != 0}
        traffic=(floor==0 && layout.levels>1 || s.stairs) ? layout.guests:[]
        let width=s.width,depth=s.depth
        var places=[RoomMat](),unplaced=[Int]()
        let station=HomeDesk(w,s,layout,side)
        let shelf:Float=station != nil ? 0.85:s.apartments ? 0.63:width>=2.65 ? 0.61:0.096
        // Assign columns in household order, not arrival order. One more
        // person coming home must not slide everyone else out of bed.
        let assigned=people.filter{w.people[$0].species==0}
        let upstairs=s.stairs && s.upper
        let pitch:Float=upstairs ? 0.921:0.935
        let total=Float(assigned.count)*pitch
        let span=min(total,2*width-0.128)
        let center:Float = upstairs ? -s.hand*0.394:-side*0.5*min(max(0,2*width-span-0.16),shelf)
        func fits(_ o:V,_ size:P,_ pad:Float=0.016)->Bool {
            if s.stairs && !HouseStair(s).clear(o,size) {return false}
            guard width-abs(o.x)>=size.x/2+0.035,depth-abs(o.z)>=size.y/2+0.035 else {return false}
            return !places.contains{a in
                abs(a.point.x-o.x)<(a.size.x+size.x)*0.5+pad &&
                abs(a.point.z-o.z)<(a.size.y+size.y)*0.5+pad
            }
        }
        for (slot,j) in assigned.enumerated() where sleepers.contains(j) {
            let x=center-span/2+(Float(slot)+0.5)*pitch
            let z:Float = upstairs ? depth-1.124:-depth+1.124
            let p=V(x,0,z)
            let size=DomesticPose.footprint(w,j)
            if fits(p,size) {places.append(RoomMat(index:j,point:p,size:size,yaw:upstairs ? .pi:0))}
            else {unplaced.append(j)}
        }
        // In a crowded home extra occupants may have to unfold a mat
        // across the foot of the row. Reserve the original gate as long
        // as there is a clear place in a side bay.
        let doorPoint=s.upper ? s.landingPoint:s.entry
        let door=P(doorPoint.x,doorPoint.z)
        func spare(_ i:Int,clear:Bool=false)->RoomMat? {
            let original=DomesticPose.footprint(w,i)
            var best:RoomMat?,cost=Float.infinity
            for turned in [false,true] {
                let size=turned ? P(original.y,original.x):original
                var xs=[width-size.x/2-0.085,-width+size.x/2+0.085]
                var zs=[depth-size.y/2-0.079,-depth+size.y/2+0.076]
                if s.stairs {
                    let flight=HouseStair(s)
                    xs.append(flight.well.x-s.hand*(HouseStair.clearance/2+size.x/2+0.018))
                    zs.append(contentsOf:[flight.back-size.y/2-0.06,flight.front+size.y/2+0.06])
                }
                for p in places {
                    let gap=(size+p.size)/2+P(repeating:0.034)
                    xs.append(contentsOf:[p.point.x-gap.x,p.point.x+gap.x])
                    zs.append(contentsOf:[p.point.z-gap.y,p.point.z+gap.y])
                }
                if clear {
                    let gap=size*0.5+P(repeating:0.226)
                    xs.append(contentsOf:[door.x-gap.x,door.x+gap.x])
                    zs.append(contentsOf:[door.y-gap.y,door.y+gap.y])
                }
                for x in xs {
                    for z in zs {
                        let p=V(x,0,z)
                        guard fits(p,size) else {continue}
                        let rect=max(abs(P(x,z)-door)-size/2,P.zero)
                        let m=RoomMat(index:i,point:p,size:size,yaw:turned ? (x>0 ? -.pi/2:.pi/2):0)
                        if clear && m.covers(door,pad:0.21) {continue}
                        let lane=abs(z-door.y)<size.y/2+0.28
                        let bench=side*x+size.x/2>width-(station != nil ? 0.84:0.51) && z-size.y/2<0.62
                        let hutch=z+size.y/2>depth-0.48 && side*x+size.x/2>width-1.52
                        var t:Float=(bench || hutch ? 7:0)+(lane ? 3:0)
                        t+=length(rect)<0.34 ? 30:0
                        t+=0.23*z+0.16*side*x-(turned ? 0:0.071)
                        if t<cost {cost=t;best=m}
                    }
                }
            }
            return best
        }
        var waiting=[Int]()
        let fixed=places
        let extras=unplaced+companions
        for i in extras {
            if let m=spare(i) {places.append(m)} else {waiting.append(i)}
        }
        // In a small thatched room a large dog may be last home. Make
        // room on the far side of the genkan before using its threshold.
        if !waiting.isEmpty || places.contains(where:{$0.covers(door,pad:0.21)}) {
            var best=places
            var missed=waiting
            let large=companions.sorted {
                let a=DomesticPose.footprint(w,$0),b=DomesticPose.footprint(w,$1)
                if a==b {return $0<$1}
                return a.x*a.y>b.x*b.y
            }
            for order in [large,Array(large.reversed()),companions] {
                places=fixed
                var left=[Int]()
                for j in unplaced+order {
                    if let m=spare(j,clear:true) {places.append(m)} else {left.append(j)}
                }
                if left.count<=missed.count {
                    best=places;missed=left
                    if left.isEmpty {break}
                }
            }
            places=best;waiting=missed
        }
        // Stow furniture before claiming space needed by a resident. A
        // two-storey house keeps the large common desk downstairs.
        computer=station.flatMap {desk in
            places.contains{desk.overlaps($0)} ? nil:desk
        }
        mats=places;overflow=waiting
        tea = !s.lobby && sleepers.isEmpty &&
            !places.contains{$0.covers(P(0,-0.41),pad:0.90)}
    }
    func free(_ q:P,_ size:P,_ gap:Float=0.033)->Bool {
        !mats.contains{a in
            abs(a.point.x-q.x)<(a.size.x+size.x)*0.5+gap &&
            abs(a.point.z-q.y)<(a.size.y+size.y)*0.5+gap
        }
    }
}

struct RoomActivity {
    let mat:RoomMat
    let position:V
    let yaw,gait,pace,settled,resting:Float
    let arriving:Bool
    let choice:DomesticActivity
    let interest:Float

    // DoorMotion ends exactly 92 cm behind the jamb. The elapsed time
    // measures simulation time, not time spent with this view open.
    static func time(_ a:Person,_ w:World,_ fraction:Float)->Float {
        guard let elapsed=w.season?.elapsed,let arrived=a.passage?.indoorsSince else {return 1000}
        return max(0,(Float(elapsed-arrived)+sat(fraction)-1)/10)
    }
    static func leave(_ a:Person,_ w:World,_ fraction:Float)->Float {
        guard a.species==0,let m=w.resident(a),let (schedule,minute)=w.night(m),
              let t=w.localTenths else {return 1000}
        let due=(schedule.wake-minute)*600-t%600
        if due>300 {return 1000}
        // When schedules coincide, pathOutside serves the household in
        // people order. Show those still in bed waiting their turn, including
        // the part of the queue already crossing the threshold outside.
        guard let lot=a.passage?.lot else {return 1000}
        var wait=max(0,due),ahead=0
        for p in w.people where p.passage?.lot==lot {
            if p.identity==a.identity {break}
            guard let door=p.passage else {continue}
            if !door.inside {
                wait=max(wait,door.leaving ? door.step:Doorway.frames-door.step)
            } else if let other=w.resident(p),let n=w.night(other),n.schedule.wake==schedule.wake {
                ahead+=1
            }
        }
        return (Float(wait+ahead*(Doorway.frames-1))+1-sat(fraction))/10
    }
    static func corridorTime(_ floor:Int)->Float {floor==0 ? 0:Float(floor)*3.7+3.4}
    init?(_ plan:RoomPlan,_ w:World,_ seat:RoomMat,_ fraction:Float) {
        let p=w.people[seat.index]
        guard p.passage?.inside==true else {return nil}
        let elapsed=Self.time(p,w,fraction),before=Self.leave(p,w,fraction)
        let section=plan.shell
        let start=plan.entry
        let transit=Self.corridorTime(section.visit.floor)
        let age=min(elapsed,before)-transit
        guard age>=0 else {return nil}
        let stride:Float=p.species==0 ? 0.90:1.05
        let a=V(seat.point.x,0,start.z),d=distance(start,a),e=distance(a,seat.point)
        let crossing=d/stride,walking=e/stride
        let finish:Float=crossing+walking+0.80
        let reverse=before<elapsed
        let t=max(0,age-0.38)
        let step:Float=t<crossing ? t*stride:d
        let leg:Float=clampStep(t-crossing-0.23,walking)*stride
        let x=step/max(0.0001,d),z=leg/max(0.0001,e)
        let q=start+(a-start)*x+(seat.point-a)*z
        let onboard=smooth(0.36,0,distance(seat.point,q))
        let offset=DomesticPose.support(w,seat.index)*onboard
        position=section.map(q+up*offset)
        let wallAngle:Float=seat.point.z>start.z ? 0:.pi
        let sideAngle:Float=d<0.08 ? wallAngle:(a.x<start.x ? -.pi/2:.pi/2)
        func turn(_ a:Float,_ b:Float,_ f:Float)->Float {a+atan2(sin(b-a),cos(b-a))*f}
        let entryAngle:Float=section.upper && !section.stairs ? sideAngle:.pi
        var facing=turn(entryAngle,sideAngle,smooth(0,0.38,age))
        facing=turn(facing,wallAngle,smooth(crossing-0.08,crossing+0.35,t))
        if reverse {facing += .pi}
        facing=turn(facing,seat.yaw,smooth(finish-0.60,finish,t))
        yaw=section.angle+facing
        let phase:Float=p.species==0 ? 5.26:p.species==1 ? 13:16
        gait=p.gait+(reverse ? d+e-step-leg:step+leg)*phase
        let advance=max(smooth(-0.12,0.1,t)*(1-smooth(crossing-0.13,crossing+0.04,t)),
                        smooth(crossing+0.1,crossing+0.31,t)*(1-smooth(finish-0.70,finish-0.41,t)))
        pace=advance*0.84
        settled=smooth(finish,finish+1.52,t)
        var repose:Float=1
        var action=DomesticActivity.idle,reading:Float=0
        if p.species==0,let m=w.resident(p),let (clock,minute)=w.night(m),let local=w.localTenths {
            let onset=Float((minute-clock.bed)*600+local%600)/10
            repose=smooth(-0.05,2.8,onset)
            if let now=w.season?.elapsed,onset<0,t>finish+1.52 {
                let era=w.horizons
                let wanted=era.indoorActivity(p,at:now,goal:m.life?.goal)
                if wanted != .idle,m.age(w.familyTime)>=IndoorDevice.minimumAge(wanted) {
                    action=wanted
                    reading=smooth(finish+1.52,finish+3.02,t)*smooth(-0.05,-1.55,onset)
                    reading*=era.activityWeight(at:now,fraction:fraction)
                }
            }
        }
        interest=reading;choice=reading>0 ? action:.idle
        resting=repose*smooth(finish+2.23,finish+5.32,t)
        arriving=t<finish
        mat=seat
    }
}

private func clampStep(_ x:Float,_ limit:Float)->Float {min(limit,max(0,x))}

extension RoomPlan {
    func drawResidents(_ m:Mesh,_ w:World,_ f:Float,_ eye:V,parallel:Bool=true) {
        let present=mats.filter{w.people[$0.index].passage?.inside==true}
        m.occupants(present.count,parallel:parallel) {m,k in
            let seat=present[k]
            let facing=seat.yaw+shell.angle
            let anchor=shell.map(seat.point)+up*(shell.old || shell.stairs && shell.upper ? 0.010:0.001)
            let detailed=distance(eye,anchor)<8.25
            if let a=RoomActivity(self,w,seat,f) {
                if a.arriving {
                    m.householdBedding(w,seat.index,at:anchor,facing:facing,detail:detailed)
                    let shift=anchor-shell.map(seat.point)
                    m.householdWalker(w,seat.index,f,at:a.position+shift,facing:a.yaw,
                                      gait:a.gait,pace:a.pace,detail:detailed)
                } else {
                    m.householdMember(w,seat.index,f,at:anchor,facing:facing,
                                      resting:a.resting,detail:detailed,settled:a.settled,
                                      activity:a.choice,intensity:a.interest)
                }
            } else {
                m.householdBedding(w,seat.index,at:anchor,facing:facing,detail:detailed)
            }
        }
        for j in traffic {
            let person=w.people[j]
            guard let to=home.addresses[j],to>0 else {continue}
            let t=RoomActivity.time(person,w,f)
            let wake=RoomActivity.leave(person,w,f)
            let remaining=min(t,wake)
            guard remaining < RoomActivity.corridorTime(to) else {continue}
            if shell.stairs {
                let pose=HouseStair(shell).motion(remaining,leaving:t>wake)
                if shell.upper && pose.center.y < -2.02 {continue}
                let at=shell.map(pose.center),angle=shell.angle+(t>wake ? 0:.pi)
                m.householdWalker(w,j,f,at:at,facing:angle,gait:pose.gait,pace:pose.pace,
                                  detail:distance(eye,at)<7,stairs:pose.feet)
                continue
            }
            let a=shell.entry,b=V(-1.75,0,-shell.depth+1.03)
            let trip=distance(a,b)/1.03
            if remaining>0.45+trip {continue}
            let phase=sat((remaining-0.2)/trip)
            let xz=b-a
            let at=a+xz*phase
            let turn:Float=atan2(xz.x,xz.z)
            let angle=shell.angle+turn+(t>wake ? .pi:0)
            let step=length(at-a)*(t>wake ? -5.26:5.26)
            m.householdWalker(w,j,f,at:shell.map(at),facing:angle,gait:person.gait+step,
                              pace:0.84,detail:distance(eye,shell.map(at))<7)
        }
        m.pose()
    }
    func light(_ u:inout Uniforms,_ cut:RoomCut,_ levels:[UInt8]?) {
        let glow=levels.map{$0.indices.contains(home.lot) ? Float($0[home.lot])/255:0} ?? 0
        u.sectionOrigin=F(shell.center,shell.width)
        u.sectionWall=F(shell.axis.x,shell.axis.z,shell.depth,shell.height)
        u.sectionLamp=F(cut.lamp,glow)
        u.sectionFinish=F(shell.old ? 1:0,cut.tea ? 1:0,cut.side,Float(mats.count))
        u.sectionCase=F(cut.computer != nil ? 2:cut.bookcase ? 1:0,cut.pantry ? 1:0,cut.cupboard ? 1:0,shell.lobby ? 1:0)
        func rectangle(_ j:Int)->F {
            guard j<mats.count else {return .zero}
            let a=mats[j]
            return F(a.point.x,a.point.z,a.half.x,a.half.y)
        }
        u.sectionBed=(rectangle(0),rectangle(1),rectangle(2),rectangle(3),rectangle(4),rectangle(5),
                      rectangle(6),rectangle(7),rectangle(8),rectangle(9),rectangle(10),rectangle(11))
    }
}

// Project against the same parcel silhouette for mouse and touch picking.
extension World {
    func roofHeight(_ j:Int,_ p:P)->Float? {
        let c=self.site(j), a=abs(p-c)
        if a.x>4 || a.y>4 {return nil}
        if let house=HomeEnvelope(self,j) {
            guard a.x<=house.halfX,a.y<=house.halfZ else {return nil}
            let local=c.y>0 ? c-p:p-c
            return self.detachedRoofHeight(at:j,local:local).map{$0+0.56}
        }
        if a.x>3.37 || a.y>3.08 { return nil }
        let lot=self.lots[j]
        if lot.work>0 && (lot.plan == .flat || lot.plan == .tower) {
            let floors=lot.plan.floors(at:j)
            let built=min(floors,Int(self.constructed(lot,j)*Float(floors+1)))
            return 0.56+Float(built)*2.85+1.05
        }
        switch lot.use {
        case .home,.shop:return 5.2-a.y*0.55
        case .mill:return 6.3
        case .flat:return 9.2
        case .tower:return Float(lot.use.floors(at:j))*2.85+0.56
        case .farm:return 1.1
        case .vacant:return lot.work>0 ? 3.5:0.56
        }
    }
}
