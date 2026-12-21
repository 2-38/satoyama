import simd
import Foundation
// Mesh owns the storage for the entire synchronous call. Each stripe
// receives a disjoint slice and may only rewrite its own vertices. No
// pointer or mutable reference to the mesh escapes the call.
private struct FacePoints: @unchecked Sendable {
    let points:UnsafeMutableBufferPointer<Vertex>
    let range:Range<Int>
    @inline(__always) func shape(_ change:@Sendable (Int,Vertex)->Vertex) {
        let count=range.count
        let chunks=count>16000 ? min(6,count/7600):1
        @Sendable func part(_ j:Int) {
            let a=range.lowerBound+count*j/chunks
            let b=range.lowerBound+count*(j+1)/chunks
            for k in a..<b {points[k]=change(k,points[k])}
        }
        if chunks==1 {part(0)}
        else {DispatchQueue.concurrentPerform(iterations:chunks,execute:part)}
    }
}


// Keep only array storage, never the previous pose or a link to its world.
// Each pool belongs to one renderer and is touched only before and after
// the synchronous draw. Close and distant meshes have very different sizes.
struct ActorBuffers {
    private var bins=[[(vertices:[Vertex],indices:[UInt32])]](repeating:[],count:2)
    private var held=0
    private func cost(_ mesh:Mesh)->Int {
        mesh.v.capacity*MemoryLayout<Vertex>.stride+mesh.i.capacity*MemoryLayout<UInt32>.stride
    }
    mutating func take(_ mesh:Mesh,_ near:Bool) {
        guard let old=bins[near ? 1:0].popLast() else {return}
        mesh.v=old.vertices;mesh.i=old.indices
        held-=cost(mesh)
    }
    mutating func recover(_ mesh:Mesh,_ near:Bool) {
        let space=cost(mesh)
        if held+space<=48*1024*1024 {
            held+=space
            mesh.i.removeAll(keepingCapacity:true)
            mesh.v.removeAll(keepingCapacity:true)
            bins[near ? 1:0].append((mesh.v,mesh.i))
        }
        mesh.v=[];mesh.i=[]
    }
}

// Resolve movement and the exchange of objects on the render thread.
// Workers can read only immutable pose inputs. Each owns a distinct mesh
// and, for a pet, a private copy of its own spring and contact history.
// Only the render thread sees the ordered results after the join.
private struct ActorDraw: @unchecked Sendable {
    let sheet:Mesh
    let near:Bool
    let pet:QuadMotionCache.Key?
    let build:@Sendable (Mesh)->Void
    static func render(_ cast:[ActorDraw]) {
        DispatchQueue.concurrentPerform(iterations:cast.count) {j in
            let actor=cast[j]
            actor.build(actor.sheet)
        }
    }
}

private extension Mesh {
    // Preserve both draw order and every attachment to the animated buffers.
    // A zero guide start is a sentinel for patches without a lash fan.
    func attach(_ m:Mesh) {
        let vertex=v.count,index=i.count
        v.append(contentsOf:m.v)
        i.append(contentsOf:m.i)
        let delta=UInt32(vertex)
        i.withUnsafeMutableBufferPointer {indices in
            for k in index..<indices.count {indices[k] &+= delta}
        }
        parts.append(contentsOf:m.parts)
        footprints.append(contentsOf:m.footprints)
        if !m.displayLights.isEmpty {displayLights.append(contentsOf:m.displayLights)}
        lapCenters.append(contentsOf:m.lapCenters)
        for p in m.pelts {
            pelts.append(Pelt(start:p.start+index,faces:p.faces,root:p.root,direction:p.direction,kind:p.kind))
        }
        for p in m.patches {
            let range=(p.range.lowerBound+index)..<(p.range.upperBound+index)
            let roots=p.guideStart==0 ? p.roots:(p.roots.lowerBound+vertex)..<(p.roots.upperBound+vertex)
            patches.append(Relief(range:range,center:p.center,width:p.width,
                    guideStart:p.guideStart==0 ? 0:p.guideStart+vertex,guideCount:p.guideCount,
                    roots:roots,kind:p.kind,scale:p.scale,whiskers:p.whiskers,cilia:p.cilia,colour:p.colour))
        }
        if m.measuringFace {faceCenter=m.faceCenter;faceLean=m.faceLean;faceBrim=m.faceBrim}
        #if DETAIL_STUDY
        contactMarks.append(contentsOf:m.contactMarks)
        #endif
        if let fine=m.gauze {
            if let gauze {gauze.attach(fine)} else {gauze=fine}
        }
    }
}

extension Mesh {
    // As with street scenes, pose inputs are immutable on the workers.
    // Bedding deforms against its own sleeper. Join in the original order
    // so equal-depth fibres and the skin and eyelash ranges never change.
    func occupants(_ count:Int,parallel:Bool,_ draw:@escaping @Sendable (Mesh,Int)->Void) {
        guard parallel,count>1,poseHistory != nil,handTrace==nil else {
            for j in 0..<count {draw(self,j)}
            return
        }
        var cast=[ActorDraw]()
        for j in 0..<count {
            let sheet=Mesh(instanced:instanced,strands:strands)
            sheet.fineRoots=fineRoots;sheet.paving=paving
            poseHistory?.buffers.take(sheet,true)
            cast.append(ActorDraw(sheet:sheet,near:true,pet:nil,build:{draw($0,j)}))
        }
        ActorDraw.render(cast)
        for actor in cast {
            attach(actor.sheet)
            poseHistory?.buffers.recover(actor.sheet,true)
        }
    }
    // A heading can point at the full well for several seconds while the
    // walker only advances a few millimetres. Match the stride to progress
    // through the crowd, leaving the archive's intention and speed intact.
    private func footRoom(_ w:World,_ a:Person,_ index:Int,_ t:Float,_ mobile:Bool)->(P,Float) {
        #if DETAIL_STUDY
        if priorFooting {return (a.p,1)}
        #endif
        var stride=a.pace
        let actor=a.identity ?? index
        if let history=poseHistory {
            if let h=history.strides[actor] {
                let dt=t-h.time
                if dt==0 && h.point==a.p {stride=h.speed}
                else if dt>0 && dt<0.26 {
                    let actual=max(0,dot(a.p-h.point,P(sin(a.heading),cos(a.heading)))/dt)
                    stride=h.speed+(min(a.pace,actual)-h.speed)*(1-exp(-dt*17))
                }
            }
            history.strides[actor]=(t,a.p,stride)
        }
        guard mobile,a.pace>0.01,a.atCup==nil else {return (a.p,1)}
        var step=P.zero,shorten:Float=1
        for pet in w.people where pet.species != 0 && pet.passage==nil {
            let delta=a.p-pet.p
            guard length_squared(delta)<1.10 else {continue}
            // Broadest part of the head above the moving knee. At a
            // bottleneck keep the shins clear of both muzzle and ears.
            let s=pet.animalScale(w.petTime)
            let front=P(sin(pet.heading),cos(pet.heading))
            let q=delta-front*(pet.species==1 ? 0.445:0.379)*s
            let d=length(q),limit:Float=0.254+0.158*s
            let margin=d-limit
            shorten=min(shorten,0.122+0.878*smooth(0.008,0.344,margin))
            if margin<0 && d>0.001 {
                step+=q*(-margin/d)
            }
        }
        let speed=max(0,min(1,stride/max(0.09,a.pace)))
        let width=shorten*(1-(1-speed)*smooth(1,0.63,shorten))
        let offset=step*min(1,0.143/max(0.001,length(step)))*smooth(0.02,0.59,a.pace)
        var p=a.p
        if length_squared(offset)>0.000001 && Walkway.clear(a.p) {
            let next=Walkway.project(a.p+offset,w.era)
            if distance_squared(next,a.p)<=0.144*0.144 && Walkway.visible(a.p,next) {
                p=next
            }
        }
        return (p,width)
    }

    func human(_ a:Person,_ j:Int,_ modern:Bool,_ t:Float,_ detail:Bool,_ member:Resident?=nil,_ tick:Int=0,_ handoff:V?=nil,_ desired:ConversationPose=ConversationPose(),_ fraction:Float=1,_ cupDock:V?=nil,_ working:Bool?=nil,_ service:ServicePose?=nil,_ readiness:Float=1,seated:Bool=false,space:Float=1,aside:Float=0,levelGround:Bool=false,stair:Threshold?=nil,dip:Float=0,entry:DoorMotion?=nil,domestic:DomesticPose?=nil) {
        let turn=desired.performed(t,j)
        let first=v.count,firstPart=parts.count
        var hands=[(Int,Range<Int>)]()
        var tracing=[(Float,V,Float,Range<Int>)]()
        let firstBolt=bolts.count,firstPatch=patches.count
        let complexion=Complexion(member?.inherited)
        let skin=rgb(0xc78e70)*complexion.tint, hair=rgb(0x241b17)

        let linen=rgb(0xebe2c8)
        let age=member?.age(tick) ?? 30
        let clothes=Outfit(j,age,modern,working ?? (a.assignment != nil))
        let youth=1-smooth(0,16,Float(age))
        let identity=Float(j)*4.71
        let female=member?.female ?? (j%3==1)
        let renderedSize=member?.stature(tick) ?? (female ? 0.899:0.965)
        let headProfile=member.map{HeadProfile($0,tick,youth,renderedSize)}
        let eyes=EyeMotion(t,j,turn,service,headProfile?.upperLid ?? .zero,shut:domestic?.shut ?? 0)
        let amp=sat(a.pace*1.25)*space, g=a.gait
        let bob=0.013*sin(t*3+Float(j))*0.24+(0.016*cos(g*2-0.26)-0.017)*amp
        // A new intent may already be present on the first frame out of
        // a conversation. Do not act it out while still across the street.
        let arrived = !turn.engaged && distance(a.p,a.goal)<0.30
        let work=a.intent=="普請" && a.pace<0.1 && arrived
        let atSource=a.pace<0.08 && (a.atCup != nil || arrived)
        // A still scene can advance its ambient clock by more than a
        // tick. Only a person assigned to a basin has a reach or a sip.
        let hold=a.atCup.map{max(0,Float($0.hold)+fraction-1)} ?? 0
        let release=a.atCup?.leaving.map{Float($0)+fraction} ?? 0
        let approach=smooth(0,6,hold)
        let gradual=a.atCup?.cupReturn==true
        let returnDown=smooth(0,gradual ? 11:4,release)
        let closeHand=smooth(5,7.5,hold)*(1-smooth(gradual ? 11.4:4,gradual ? 14:5,release))
        let take=approach*(1-smooth(gradual ? 12:4,gradual ? 20:6,release))
        let raiseCup=smooth(8,16,hold)*(1-returnDown)
        let crouch=max(dip,approach*(1-raiseCup)*(1-smooth(gradual ? 13:4,gradual ? 23:6,release)))
        // Keep the cuff clear of the water when reaching down. Blend back
        // to a supported wrist below the bowl as it comes to the mouth.
        let swingClearance=sin(take*Float.pi)*crouch
        let liftOverRim=0.074*swingClearance+0.044*crouch*(1-closeHand)
        let palm=V(0.068,-0.033,-0.018)+V(0.011,0.072+0.37*youth,-0.016)*crouch
        let sipAmount=smooth(14,16,hold)*(1-smooth(0,gradual ? 4:1.6,release))
        let swirl=0.94+0.06*sin(4*t)
        let tilt=a.atCup==nil ? 0.5+0.5*sin(3*t):sipAmount*swirl
        let seatHeight:Float=j%3==1 ? 0.538:0.511
        let y=(seated ? seatHeight:0.913)+(seated ? bob*0.34:bob)-0.572*crouch, shift=sin(g)*0.03*amp
        let rest=(1-amp)*(1-crouch)
        let restPose=V(shift+0.017*sin(identity+0.27*t)*rest+0.013*sin(identity+t*1.3)*(1-amp),y,0)
        let weight=aside/max(0.91,renderedSize)
        let body=domestic==nil ? restPose+V(right.z*weight,0,forward.z*weight):V(0,0.913,0)
        var soles = [V]()
        let lean=simd_float3x3(simd_quatf(angle:1.16*crouch,axis:east))
        for s:Float in [-1,1] {
            let phase=g+(s<0 ? .pi:0), x=0.088*s
            let swing=sin(phase)*amp
            if let domestic {
                domestic.leg(self,s,clothes,detail)
            } else {
                let pivot=turn.pivot.map{s<0 ? $0.left:$0.right} ?? .zero
                let step=ShoeStep(base,right,forward,paving,modern,renderedSize,youth,pivot,s,g,amp,seated,levelGround,stair)
                let ankle=step.ankle
                let hip=body+east*x
                let axis=normalize(hip-ankle)
                let bend=sqrt(max(0.002,0.417*0.417-length_squared(hip-ankle)*0.25))
                // Leave room for the hand between the knees on the way down.
                // Rotate the pole in the plane normal to the two-link span.
                let frontKnee=normalize(cross(east,axis))
                let sideKnee=normalize(cross(axis,frontKnee))
                let open=s*crouch*0.516
                let knee=(ankle+hip)*0.5+(frontKnee*cos(open)+sideKnee*sin(open))*bend
                sleeve(hip,knee,ankle,clothes,detail,true,s)
                if instanced {
                    fit(modern ? .leatherBoot:.tabi,step.sole,step.lateral*s,step.normal,step.forward,V(repeating:1),
                        size:0.271,bounds:0.227)
                } else {
                    oval(step.sole+step.normal*0.052+step.forward*0.044,V(0.062,0.054,0.136),modern ? hair:linen,9)
                    oval(step.sole+step.normal*0.020+step.forward*0.049,V(0.069,0.022,0.143),bark,2)
                }
                if detail {soles.append(rotate(step.sole+step.forward*0.049))}
            }
            let active=turn.engaged && s>0 ? turn.gesture:0
            let breath:Float=domestic?.breath ?? (0.003*cos(2.1*t+identity)+0.006*active)
            let shoulder=body+lean*V(s*0.194,0.493+breath,-swing*0.030+0.014*active)
            // The mesh is widened above the legs and shortened below
            // the waist in early childhood. Work in the final proportions.
            let widen=1+youth*0.084,shorten=youth*0.155
            func shaped(_ q:V)->V {
                V(q.x*widen,q.y-min(q.y,0.9)*shorten,q.z*widen)
            }
            func unshaped(_ q:V)->V {
                V(q.x/widen,min(q.y/(1-shorten),q.y+0.9*shorten),q.z/widen)
            }
            let motion=ArmMotion(s,swing,amp,youth,identity,t,work,turn)
            // The feet stay on the curb. When a mirror draws level,
            // reduce only the part of the swing toward the roadway.
            func clearDoor(_ d:V)->V {
                guard aside != 0,!work else {return d}
                let reach = -copysign(1,aside)*forward.z*d.z
                let factor=smooth(0.02,0.394,reach)*abs(aside)/MotorPose.clearance
                let z=d.z*(1-0.52*factor)
                return V(d.x,copysign(sqrt(max(0,1-d.x*d.x-z*z)),d.y),z)
            }
            let joint=shaped(shoulder)+clearDoor(motion.upper)*0.296
            var elbow=unshaped(joint)
            var wrist=unshaped(joint+clearDoor(motion.forearm)*0.268)
            let relaxed=wrist
            var vessel:V?
            if atSource && (a.intent=="ごはん" || a.intent=="水飲み") && s>0 {
                wrist=shoulder+V(-0.13,0.04+0.085*sin(t*3),0.17)
                if a.intent=="水飲み" {
                    let size=member?.stature(tick) ?? 1
                    let rim=a.atCup?.height ?? 0.075
                    let dockLocation=cupDock ?? (base+forward*0.46+up*(rim+0.022))
                    let point=(dockLocation-base)/size
                    let dock=V(dot(point,right),point.y,dot(point,forward))/V(1+youth*0.084,1-youth*0.155,1+youth*0.084)
                    // Aim the near, rounded edge at the lower lip.
                    // Both are still in the same unscaled body frame.
                    var lip=V(body.x,y+0.645-youth*0.029,0.164)
                    if a.atCup != nil,let headProfile {
                        let chin=headProfile.drinkingPoint(female,age,youth,eyes.restYaw)
                        let axis=normalize(V(0,1,-0.70*tilt))
                        let edge=axis*0.04451-cross(east,axis)*0.05089
                        lip=body+chin-edge+south*0.00055
                    }
                    let amount:Float=a.atCup==nil ? 1:raiseCup
                    let held:Float=a.atCup==nil ? 1:take
                    let transit=amount*(1-amount)
                    var center=dock*(1-amount)+lip*amount+V(0.225,-0.33,0.40)*transit
                    if a.atCup==nil {center+=V(0,-0.26,0.143)*(1-tilt)}
                    let gripPoint=center+palm
                    let hanging=shoulder+V(0.068,-0.52,0.096)
                    wrist=hanging*(1-held)+gripPoint*held+up*liftOverRim
                    if a.atCup==nil || (a.atCup?.hold ?? 0)>0 {vessel=center}
                }
            }
            let portion=(s>0 && !turn.engaged && a.atCup==nil) ? service:nil
            var plate:V?
            let relative=ServicePose.scale/(member?.stature(tick) ?? 1)
            if let portion {
                let localGoal:V
                if let handoff,portion.phase==3 || portion.phase==4 {
                    let d=(handoff-base)/(member?.stature(tick) ?? 1)
                    localGoal=V(dot(d,right),d.y,dot(d,forward))
                } else {
                    localGoal=ServicePose.carrying
                }
                let reach:Float=portion.phase==8 ? smooth(0,5,portion.elapsed)*(1-smooth(5,12,portion.elapsed)):0
                let position=localGoal+V(-0.04,-0.106,0.119)*reach
                let anchor=portion.offset(relative)
                let desired=position+anchor
                let take=portion.taking
                let target=shaped(wrist+(desired-wrist)*take)
                let natural=shaped(elbow)-shaped(shoulder)
                let arm=armPose(shaped(shoulder),target,s,natural: natural,blend:take)
                elbow=unshaped(arm.elbow);wrist=unshaped(arm.wrist)
                if portion.showDish {
                    let center=wrist-anchor
                    plate=center
                    servingDish(center,portion,relative)
                }
            }
            if a.atCup != nil {
                if s<0 {wrist+=V(-0.08,0.24,0.18)*crouch}
                let arm=armPose(shaped(shoulder),shaped(wrist),s)
                elbow=unshaped(arm.elbow);wrist=unshaped(arm.wrist)
                if let center=vessel {
                    // Keep the cup at the water surface until the fingers close.
                    // Let go only after the cup has touched down again.
                    let attached=smooth(0,0.025,raiseCup)
                    let cup=center*(1-attached)+(wrist-palm)*attached
                    teaCup(cup,tilt,smooth(5,8,hold)*(1-smooth(16,29,hold)))
                    vessel=cup
                }
            } else if atSource && s>0 && (a.intent=="水飲み" || a.intent=="ごはん") {
                let target=shaped(relaxed+(wrist-relaxed)*readiness)
                let arm=armPose(shaped(shoulder),target,s,natural:motion.upper*0.296,blend:readiness)
                elbow=unshaped(arm.elbow);wrist=unshaped(arm.wrist)
                if vessel != nil {
                    let cup=wrist+V(-0.068,0.033,0.018)
                    teaCup(cup,tilt,0.9)
                    vessel=cup
                }
            }
            if seated {
                let target=V(0.128*s,0.634+breath,0.242+0.012*s)
                let joint=armPose(shoulder,target,s)
                elbow=joint.elbow;wrist=joint.wrist
            }
            let reach=entry?.reach ?? 0
            let extend=smooth(0,0.53,reach),close=smooth(0.77,1,reach)
            var contact=V.zero,pullBend:Float=0
            if let entry,reach>0 {
                let rail=entry.rail(s)
                let level=base.y+renderedSize*(shaped(shoulder).y-0.181)
                contact=rail+up*min(0.37,max(-0.37,level-rail.y))
                let offset=(contact-base)/renderedSize
                let center=V(dot(offset,right),offset.y,dot(offset,forward))
                // Fit the two hand meshes to a fixed 26 mm pull after
                // the child's wider proportions and stature are applied.
                let radius=0.0133/(renderedSize*widen)
                let slack=max(-0.0015,min(0.008,radius-(female ? 0.0152:0.0131)))
                let side=(female ? 0.0226:0.0240)+0.78*slack
                let length=(female ? 0.0719:0.0764)+1.1*slack
                pullBend=female ? 2.30-100*slack:1.82-62*slack
                // Approach from beside the rail with the thumb already
                // opposed. Release to the side before lowering the arm.
                let clear:Float=female ? 0.089:0.10
                let open:Float=female ? 0.082:0.093
                let back:Float=female ? 0.184:0.203
                let free=back+(open-back)*smooth(0.53,0.77,reach)
                let arc=V(s*(clear+(side-clear)*close),0,-(free+(length-free)*close))
                let target=center+arc*widen
                let rest=shaped(wrist)
                let arm=armPose(shaped(shoulder),rest+(target-rest)*extend,s,
                                natural:motion.upper*0.296,blend:extend)
                elbow=unshaped(arm.elbow);wrist=unshaped(arm.wrist)
            }
            let floorArm=domestic?.arm(s,shoulder,elbow,wrist)
            if let floorArm {elbow=floorArm.elbow;wrist=floorArm.wrist}
            handTrace?(s,shoulder,elbow,wrist,plate ?? vessel,portion?.tilt ?? tilt,body)
            let hand=normalize(wrist-elbow)
            let holdsCup=s>0 && (vessel != nil || portion?.meal==false)
            // Roll the cuff back from the heel of the hand. The skin
            // continues 34 mm into the sleeve on the same forearm axis.
            var cuff=holdsCup && detail ? wrist-hand*0.016:wrist
            if let item=domestic?.device {
                cuff-=hand*((detail ? 0.021:0.013)*item.hand(s).weight)
            }
            let sleeveStart=v.count
            sleeve(shoulder,elbow,cuff,clothes,detail,false,s,holdsCup,carrySeam:domestic != nil)
            if let domestic {domestic.device?.cuff(self,sleeveStart,domestic,s)}
            if detail,holdsCup,let center=plate ?? vessel {
                let angle=portion?.tilt ?? tilt
                let scale:Float=portion==nil ? 1:relative
                curbSleeve(sleeveStart,center,angle,scale)
            }
            let name=(member?.female ?? (j%3==1)) ? "femaleHand":"maleHand"
            let carry=portion != nil
            let finger=v.count,fingerStart=i.count
            if detail,let floorArm {
                relaxedHand(name,wrist,floorArm.fingers,s,floorArm.bend,false,
                            normal:floorArm.palm,flex:domestic?.device?.flex(s))
            } else if detail && atSource && a.intent=="水飲み" && s>0 {
                grip(name,wrist,tilt,a.atCup==nil ? 1:closeHand,arm:hand,vessel:vessel,rim:crouch)
            } else if detail,let portion,!portion.meal {
                let ready=normalize(V(-0.42,0.13,0.94))
                let reach=normalize(hand+(ready-hand)*portion.taking)
                grip(name,wrist,portion.tilt,portion.grip,reach,relative)
            } else if detail {
                let curl:Float=carry ? 0.25:0.71+0.085*sin(identity+t*2+s)-0.33*motion.spread
                let support=normalize(V(-0.198,0.04,0.98))
                let palm:V=seated ? normalize(V(-0.18*s,-0.151,0.95)):carry ? normalize(hand+(support-hand)*(portion?.taking ?? 0)):hand
                if reach>0 {
                    let toward=south
                    let press=smooth(0,0.49,reach)
                    let pressing=normalize(palm+(toward-palm)*press)
                    let open:Float=female ? 1.45:1.14
                    let curlAtEnd=close*close*close
                    let grip=open+(pullBend-open)*(curlAtEnd*curlAtEnd)
                    relaxedHand(name,wrist,pressing,s,curl+(grip-curl)*press,false,motion.spread*(1-press),opposition:press)
                } else {
                    relaxedHand(name,wrist,palm,s,curl,carry,motion.spread)
                }
            }
            else if let floorArm,let device=domestic?.device {
                device.compact(self,floorArm,s,skin)
            }
            else if let floorArm {
                let axis=floorArm.fingers
                sweep([(wrist,0.026,0.027),(wrist+axis*0.052,0.031,0.038),
                       (wrist+axis*0.125,0.023,0.032),(wrist+axis*0.148,0.005,0.011)],skin,9,8,transport:floorArm.palm)
            }
            else { oval(wrist+hand*0.068,V(0.034,0.082,0.052),skin) }
            if detail {seatWrist(finger,wrist,hand)}
            if let domestic {domestic.device?.seat(self,finger,domestic,s)}
            if reach>0,detail {
                // The last millimetres of pad compression are in world
                // units even on a small hand. Correct in the pre-growth
                // mesh, before the uniform scale and the childhood widening.
                let scale=renderedSize*widen
                let axis=base+(contact-base)/scale
                let radius=0.01315/scale
                for k in finger..<v.count {
                    let p=v[k].p.xyz
                    let ray=V(p.x-axis.x,0,p.z-axis.z)
                    let r2=length_squared(ray)
                    if r2<radius*radius,r2>1e-10 {
                        v[k].p+=F(ray*(radius/sqrt(r2)-1),0)
                    }
                }
                if doorTrace != nil {tracing.append((s,contact,reach,finger..<v.count))}
            }
            if strands && detail && v.count>finger && abs(v[finger].n.w-118)<0.1 {
                hands.append((finger,fingerStart..<i.count))
            }
        }
        let old=base,torso=v.count,torsoParts=parts.count
        base+=rotate(body)
        jacket(clothes,detail,sin(g)*amp,crouch,domestic?.breath ?? (0.002*sin(t*1.84+identity)))
        let facial=v.count, skinStart=i.count
        let articulation=turn.articulated(age)
        // Use the persistent figure number even in a compacted lineage.
        // Both distances and both passes must pick the same layout.
        let part=age<4 ? "Down":((j+(j>>2)) & 2)==0 ? "Spring":"Comb"
        let years=member.map{Float(max(0,tick-$0.born))/Float(yearTicks)} ?? 30
        let firstCoat=1-smooth(-0.12,2.8,years)
        let (hatBase,corneas)=portrait(female,detail,t+identity,domestic==nil && !modern && !female && age>20,youth,articulation,eyes,(j & 2) != 0,part,member?.inherited,age,firstCoat)
        let speechRoot=instanced && detail ? mouthAxes(female,eyes.restYaw):nil
        if let member,let headProfile {
            let genes=member.inherited
            let ageSignal=Float(age)+13*(genes[2]-0.5)-9*(genes[4]-0.5)
            let grey=smooth(39,94,ageSignal)*(0.69+0.29*genes[0])
            let filament=fineRoots && detail && strands && age>=4
            let loose=age>=4 && !(female && part=="Spring")
            let temple:Float=female ? 0.48+0.44*genes[1]:0.76+0.21*genes[1]
            let maturity=smooth(32,83,Float(age))
            let facialGrowth=FacialGrowth(female,age)
            let ageBand=Float(min(age,110))*0.25
            let early=1-smooth(0,7.5,years)
            let lens=V(0,0.72,0.087)
            let gap=(genes[0]-0.5)*0.0046
            let brow=(genes[1]-0.5)*0.008
            let nose=(genes[2]-0.5)*(0.0084-0.0049*youth)-0.0022*youth
            let cheek=(genes[3]-0.5)*0.086-0.016*youth
            let jaw=(genes[4]-0.5)*0.109+(female ? 0.027:0.016)+0.022*youth
            let blink=eyes.blink
            let neutral=detail ? Surface.get(female ? "female":"male").vertices:[]
            let smile=1.5*eyes.smile(articulation)-0.42*turn.concern
            let speaks=a.intent=="頼む" || a.intent=="返事"
            let speech:Float=turn.engaged ? turn.jaw*0.012:speaks ? abs(sin(t*12))*0.007:0
            let nod:Float=turn.engaged ? 0:a.intent=="聞く" ? 0.11*sin(t*5.2):0
            let rotation=simd_float3x3(simd_quatf(angle:turn.yaw,axis:up)*simd_quatf(angle:-turn.pitch,axis:east))
            // Position, chroma and orientation all belong to the same
            // vertex. Transform them together and write it back just once.
            let swept=maturity*0.011+(genes[1]-0.5)*0.0074
            let side:Float=(j & 2)==0 ? 1:-1
            let crest=0.0013*sin(t*2.2+identity)+0.009*(genes[2]-0.5)
            let fringe=0.014*(genes[2]-0.5)+0.004*maturity
            let windX=0.0023*sin(2.43*t+identity)+0.00083*cos(4.36*t+identity)
            let windZ=0.0014*cos(1.86*t+identity)
            let ageing=0.37*smooth(34,62,ageSignal)*(1-grey)
            let dye=V(1.28,1.137,1.062)+V(0.76,0.54,0.38)*(genes[3]-0.5)
            let right=self.right,forward=self.forward,base=self.base
            @inline(__always) @Sendable func smooth4(_ start:F,_ end:F,_ x:F)->F {
                let t=simd_clamp((x-start)/(end-start),.zero,F(repeating:1))
                return t*t*(3-2*t)
            }
            let comb:Float=age<4 ? 0:0.004*youth+0.005*genes[1]
            let ends=0.002*(genes[4]-0.36)
            @inline(__always) @Sendable func rotate(_ q:V)->V {right*q.x+up*q.y+forward*q.z}
            @inline(__always) @Sendable func reshape(_ k:Int,_ source:Vertex)->Vertex {
                var vertex=source
                let q=vertex.p.xyz-base
                var p=V(dot(q,right),q.y,dot(q,forward))-lens
                if vertex.n.w==20 {
                    // Keep the pigment of lips, lids and brows attached to
                    // the same point on the skin as expressions move it.
                    let rest=k-facial<neutral.count ? neutral[k-facial].p.xyz:p
                    // The head spans less than 25 cm. Carry the age as a
                    // whole U tile, split back out before rasterisation.
                    vertex.p.w=rest.x+ageBand;vertex.c.w=rest.y
                    // Align the two neutral lip seams to a common pigment
                    // chart in the mouth area. The actual pose is unchanged.
                    if rest.z>0 && rest.y < -0.049 {
                        let stamp=(1-smooth(0.019,0.037,abs(rest.x)))*(1-smooth(0.009,0.023,abs(rest.y+0.0725)))
                        vertex.c.w+=(female ? -0.00396:0.00427)*stamp
                        // Remove the old diffuse stripe on both sides of
                        // the mouth. Keep the artist's cavity occlusion
                        // and any shadow introduced by articulation.
                        if k-facial<neutral.count && abs(rest.x)<0.033 {
                            let dye=neutral[k-facial].c.xyz
                            let bottom=abs(vertex.c.w+0.0725)
                            let field=(1-smooth(0.012,0.018,bottom))*(1-smooth(0.022,0.032,abs(rest.x)))
                            let exposed=smooth(0.373,0.655,dye.x)*smooth(0.003,0.016,rest.z)
                            let clean=V(0.816,0.592,0.467)
                            let ratio=clean/simd_max(dye,V(repeating:0.17))
                            let clear=1+0.552*field*exposed*(ratio-1)
                            vertex.c *= F(clear,1)
                        }
                    }
                    vertex.n.w=31+max(-0.23,min(0.12,rest.z))
                    // Fade the dark pigment from the old, narrower socket.
                    // Leave the tear duct and the rim in their own colours.
                    if abs(rest.y)<0.021 && rest.z > 0.003 && abs(rest.x)<0.029 {
                        let side=smooth(0.004,0.013,abs(rest.x))*(1-smooth(0.018,0.029,abs(rest.x)))
                        let blend=side*smooth(-0.010,0.001,rest.y)*(1-smooth(0.010,0.018,rest.y))
                        let contrast=1-smooth(0.636,0.812,vertex.c.x)
                        let shade=V(0.786,0.564,0.461)-vertex.c.xyz
                        let layer=blend*contrast*smooth(0.003,0.011,rest.z)
                        vertex.c+=F(shade*(layer*0.91),0)
                    }
                    if rest.y>0.004 && rest.y<0.030 && rest.z > -0.008 {
                        // Replace the low painted shadow on the original model. All
                        // new fibres and pigment travel on the same brow. Run this
                        // before lifting the lid rim so the outer sub-brow cannot
                        // be lifted twice into a bright patch.
                        let u=abs(rest.x)
                        let reach=smooth(0.003,0.012,u)*(1-smooth(0.051,0.063,u))
                        let crest=smooth(0.004,0.009,rest.y)*(1-smooth(0.021,0.030,rest.y))
                        // Correct the old brow first. Preserve the moving
                        // occlusion at the fold of the upper lid.
                        var original=vertex.c.xyz
                        if k-facial<neutral.count {
                            let diff=neutral[k-facial].c.xyz-original
                            original+=diff*smooth(0.019,0.028,u)
                        }
                        let intensity=1-smooth(0.642,0.825,original.x)
                        let tone=V(0.799,0.581,0.461)
                        let ratio=tone/simd_max(original,V(repeating:0.069))
                        let dye=reach*crest*smooth(-0.008,0.006,rest.z)*intensity
                        vertex.c*=F(1+(ratio-1)*dye*(0.846+0.112*early),1)
                    }
                    // Lift the baked dark orbit/eyeliner stain along the lid
                    // margins and both canthi so the flesh rim reads softly.
                    if abs(rest.y)<0.016 && rest.z > -0.002 && abs(rest.x)>0.015 && abs(rest.x)<0.056 {
                        let lum=vertex.c.x*0.3+vertex.c.y*0.59+vertex.c.z*0.11
                        if lum<0.65 {
                            let ux=abs(rest.x)
                            let bandX=smooth(0.015,0.022,ux)*(1-smooth(0.048,0.056,ux))
                            let bandY=smooth(-0.016,-0.006,rest.y)*(1-smooth(0.007,0.016,rest.y))
                            let bandZ=smooth(-0.002,0.005,rest.z)
                            let dark=1-smooth(0.36,0.65,lum)
                            let cornerBoost:Float=1+0.36*max(smooth(0.036,0.044,ux),1-smooth(0.021,0.026,ux))
                            let lidSkin=V(0.808,0.586,0.476)
                            let lift=min(1,bandX*bandY*bandZ*dark*(0.72+0.24*youth)*cornerBoost)
                            vertex.c+=F((lidSkin-vertex.c.xyz)*lift,0)
                        }
                    }
                    // Lift painted dark pigment from the visible columella,
                    // subnasale and outer nostril sill while keeping the
                    // recessed interior of both nostrils genuinely dark.
                    if abs(rest.x)<0.021 && rest.y > -0.059 && rest.y < -0.036 && rest.z > 0.012 && vertex.c.x<0.78 {
                        let ux=abs(rest.x)
                        let rn=k-facial<neutral.count ? neutral[k-facial].n.xyz:V(0,0,1)
                        let col=1-smooth(0.0040,0.0058,ux)
                        let exposed=smooth(0.45,0.65,vertex.c.x)
                        let sillFront=smooth(-0.52,-0.10,rn.y)*smooth(0.25,0.72,rn.z)*exposed
                        let outside=max(col*smooth(-0.96,-0.55,rn.y)*smooth(0.36,0.58,vertex.c.x),sillFront)
                        let sill=smooth(-0.059,-0.050,rest.y)*(1-smooth(-0.043,-0.036,rest.y))
                        let span=1-smooth(0.014,0.021,ux)
                        let dark=1-smooth(0.56,0.78,vertex.c.x)
                        let warmSkin=V(0.808,0.582,0.468)
                        let lift=min(1,outside*sill*span*smooth(0.012,0.020,rest.z)*dark*(0.58+0.34*youth))
                        vertex.c+=F((warmSkin-vertex.c.xyz)*lift,0)
                    }
                    // The fine crest has no opaque cap. Leave a soft
                    // pigment under the guides, also at subpixel sizes.
                    if age<4 && vertex.c.x<0.73 {
                        let crown=max(smooth(0.023,0.041,rest.y),smooth(0.033,0.075,-rest.z))
                        let dark=1-smooth(0.53,0.73,vertex.c.x)
                        let tint=V(0.738,0.517,0.401)
                        vertex.c+=F((tint-vertex.c.xyz)*(crown*dark*(0.083+0.792*firstCoat)),0)
                    }
                    // The original forehead has a low painted hairline.
                    // Bring back skin beneath the individual roots. Keep a
                    // soft falloff at the temples, clear of eyes and brows.
                    if age>=4 && rest.y>0.019 && rest.z > -0.054 && vertex.c.x<0.818 {
                        let side=smooth(0.031,0.064,abs(rest.x))
                        let fore=smooth(0.032-0.012*side,0.047-0.014*side,rest.y)
                        let tone=V(0.826,0.607,0.482)-side*V(0.033,0.037,0.028)
                        let reach=smooth(-0.054,-0.019,rest.z)*(1-smooth(0.078,0.094,rest.y))
                        let dye=1-smooth(0.651,0.818,vertex.c.x)
                        vertex.c+=F((tone-vertex.c.xyz)*(fore*reach*dye),0)
                    }
                    // The old head's painted hair extends below the new
                    // strands behind the ears. Fade it into the nape.
                    if rest.z < -0.061 && rest.y < 0.023 && vertex.c.x < 0.762 {
                        let hair=(1-smooth(0.666,0.762,vertex.c.x))*smooth(0.061,0.080,-rest.z)
                        let blend=hair*(1-smooth(-0.005,0.023,rest.y))
                        let nape=V(0.741,0.533,0.409)
                        vertex.c=F(vertex.c.xyz*(1-blend)+nape*blend,vertex.c.w)
                    }
                    vertex.c *= F(complexion.tint,1)
                } else if vertex.n.w==21 {
                    vertex.p.w=p.x;vertex.c.w=p.y
                }
                // Move teeth, skin, eyelashes and hair in the same facial
                // coordinate system. Skin tangents follow the deformed
                // cheek. The corneal axes already encode the lid margin.
                let skin=vertex.n.w>30.5 && vertex.n.w<31.5
                if let sample=facialGrowth?.sample(p,skin) {
                    p+=sample.offset
                    if skin {
                        let n=vertex.n.xyz
                        vertex.n=F(rotate(sample.transform(V(dot(n,right),n.y,dot(n,forward)))),vertex.n.w)
                    }
                }
                let a=abs(p.x),front=smooth(-0.067,0,p.z)
                let y=p.y
                // Jaw and cheek envelopes end below the cap. A talking
                // figure at walking distance still raises the brows.
                if (y<0.055 && p.z > -0.13) || (!detail && speech>0) {
                    // Evaluate independent cubic envelopes in sets of
                    // four. The cheek uses the newly projected nose.
                    let around=smooth4(F(0.01,0.044,0.012,0),F(0.024,0.068,0.033,0.015),
                                       F(a,a,abs(y),abs(y-0.019)))
                    let scale=smooth4(F(0.003,0,0.001,0.048),F(0.02,0.036,0.075,0.1),
                                      F(a,abs(y+0.033),abs(y+0.034),-y))
                    let eyes=around.x*(1-around.y)*front
                    let s:Float=p.x>0 ? 1:-1
                    p.x+=s*gap*eyes*(1-around.z)
                    p.y+=(brow+(detail ? 0:turn.brow))*eyes*(1-around.w)
                    p.z+=nose*front*(1-scale.x)*(1-scale.y)
                    p.x*=1+smooth(-0.13,-0.015,p.z)*cheek*(1-scale.z)+jaw*scale.w*smooth(-0.120,-0.035,p.z)
                    if age>32 && front>0 {
                        let mid=front*smooth(0.005,0.021,a)*(1-smooth(0.044,0.074,a))
                        let sag=mid*(1-smooth(0.007,0.047,abs(y+0.049)))
                        p.y-=0.0013*sag*maturity
                        p.z-=0.0017*mid*(1-smooth(0.006,0.038,abs(y+0.034)))*maturity
                        p.x+=0.0014*s*sag*maturity*smooth(0.032,0.079,-y)
                        p.y-=0.0017*maturity*eyes*(1-smooth(0.001,0.012,abs(y-0.014)))
                    }
                    let lids=eyes*(1-smooth(0.004,0.018,abs(y)))
                    p.y*=1+0.081*youth*lids
                    if !detail {
                        p.y*=1-0.91*blink*lids
                        p.y+=front*smooth(0,0.022,a)*(1-smooth(0.022,0.049,a))*(1-smooth(0.004,0.026,abs(y+0.068)))*smile*0.003
                        p.y-=speech*smooth(0.06,0.077,-y)*front
                        p.x*=1-turn.jaw*0.08*front*(1-smooth(0.016,0.045,a))*(1-smooth(0.006,0.021,abs(y+0.067)))
                        p.y+=speech*eyes*smooth(0,0.021,y)*0.37
                    }
                }
                p.y-=nod*(p.z+0.074)
                p.z-=0.0039*youth*front*smooth(0.05,0.1,-y)
                if vertex.n.w==38 {
                    let crown=smooth(0.028,0.119,y)
                    let windswept=smooth(-0.041,0.013,p.z)*(1-smooth(0.065,0.115,y))
                    let low=smooth(0.007,-0.058,y)
                    let sideburn=smooth(0.048,0.079,a)*low
                    let tip=vertex.c.w
                    let fall:Float=tip > -0.074 && tip < -0.020 ? (tip+0.072)/0.049:
                        tip > -0.105 && tip < -0.075 ? (tip+0.104)/0.026:0
                    let release=Surface.coil(vertex) ? 0:fall*fall
                    // The cap, its rounded locks and all guide points share
                    // this velocity field. Let the tips lag behind the roots.
                    let veil=smooth(0.028,0.055,y)*comb*(1-smooth(0.059,0.12,y))
                    p.y-=veil
                    let breeze=windX*(1+0.53*sin(39*p.x+23*y+t*0.63))+windZ*(0.41-p.x*5.7)
                    let offset=(age<4 ? 0.27:1)*breeze*(1.3*sideburn+0.76*windswept+0.47*crown)*release
                    p.x+=(age<4 ? 0.32:1)*(crown*crest+windswept*release*side*fringe)+offset
                    p.y+=release*(windswept*swept-0.0016*sideburn)+0.31*offset
                    p.z+=0.47*offset+ends*windswept*release
                    if loose && fall>0.14 && p.y > -0.009 && p.y<0.069 &&
                       p.z > -0.048 && abs(p.x)<0.070 {
                        // Clearance for the solid fringe and its seven
                        // guide points, after the wind. The smooth front
                        // envelope is fitted in each neutral head's frame.
                        let x=p.x/0.060,u=(max(0.006,p.y)-0.012)/0.045
                        let k=x*x
                        let forehead,wing,slope:Float
                        if female {
                            forehead=20.156+u*(6.789+u*(-11.811+1.121*u))
                            wing = -1.218+u*(-17.832+3.339*u)
                            slope = -25.877-0.990*u
                        } else {
                            forehead=22.653+u*(17.189+u*(-23.507+1.183*u))
                            wing=2.544+u*(-37.58+15.788*u)
                            slope = -30.751+8.518*u
                        }
                        // The temple is rounder than the central forehead fit.
                        // Leave room for the loose ends above the outer brow.
                        let temple=smooth(0.041,0.056,abs(p.x))*smooth(0.029,0.008,p.y)
                        let offset=(forehead+k*(wing+k*slope)+4.88+temple*2.1)*0.001-p.z
                        if offset > -0.002 {
                            let falloff=smooth(0.069,0.049,p.y)*smooth(-0.009,0.005,p.y)
                            let edge=smooth(0.070,0.058,abs(p.x))*smooth(-0.048,-0.022,p.z)
                            let plus=offset+0.002
                            p.z+=falloff*edge*smooth(0.14,0.49,fall)*(offset<0.002 ? plus*plus*125:offset)
                        }
                    }
                    // Different rates at the temples and above the forehead.
                    // Use the position at rest so the pattern cannot move
                    // independently when the head turns.
                    let high=smooth(0.025,0.071,y)*smooth(-0.105,-0.016,dot(q,forward)-lens.z)
                    let band=smooth(0.041,0.072,a)*smooth(0.044,-0.022,y)
                    let field=temple*(0.16+0.83*band)+(1-temple)*high
                    let silver=sat(grey+ageing*field)
                    vertex.c*=F(dye,1)
                    if age<4 {
                        vertex.c+=F(0.026,0.019,0.016,0)*firstCoat
                    }
                    if filament && tip > -0.125 && tip < -0.075 {
                        // Only guides, excluded from the indexed surface.
                        // Preserve the sign island for the gathered locks.
                        vertex.p.w=vertex.p.w < -0.287 ? -1-silver:1+silver
                    } else {
                        vertex.c+=F(0.291,0.343,0.369,0)*silver
                    }
                }
                let guide=vertex.n.xyz
                let axis=skin || vertex.n.w==38 || vertex.n.w==30 || vertex.n.w==21
                if let corrected=headProfile.fit(&p,axis ? V(dot(guide,right),guide.y,dot(guide,forward)):nil) {
                    // The lower eyelid clearance is encoded in the
                    // radius of the corneal normal, including at a blink.
                    let gain=vertex.n.w==30 ? length(guide):1
                    vertex.n=F(rotate(corrected)*gain,vertex.n.w)
                }
                if vertex.n.w==21 {
                    vertex.c+=F(0.11,0.103,0.096,0)*grey
                    if early>0 && p.y>0.006 {
                        vertex.c+=F(0.258,0.18,0.148,0)*early
                    }
                }
                if turn.engaged || turn.looking || turn.pitch != 0 {
                    let pivot=V(0,-0.081,-0.066)
                    let turned=rotation*(p-pivot)+pivot
                    // Delay the hanging locks slightly. The jaw turns
                    // as one. Fit the neck once the whole head is posed.
                    let drag:Float=vertex.n.w==38 ? 0.1743*smooth(0.052,0.114,-y):0
                    p+=(turned-p)*(1-drag)
                    if vertex.n.w==30 {
                        let axis=vertex.c.xyz
                        vertex.c=F(rotate(rotation*V(dot(axis,right),axis.y,dot(axis,forward))),vertex.c.w)
                    }
                    let n=vertex.n.xyz
                    vertex.n=F(rotate(rotation*V(dot(n,right),n.y,dot(n,forward))),vertex.n.w)
                }
                if vertex.n.w==21 {vertex.n.w=32}
                vertex.p=F(base+rotate(p+lens),vertex.p.w)
                return vertex
            }
            v.withUnsafeMutableBufferPointer { vertices in
                #if DETAIL_STUDY
                if serialFace {
                    for k in facial..<vertices.count {vertices[k]=reshape(k,vertices[k])}
                    return
                }
                #endif
                FacePoints(points:vertices,range:facial..<vertices.count).shape(reshape)
            }
        } else if detail {
            let neutral=Surface.get(female ? "female":"male").vertices
            for (index,skin) in neutral.enumerated() {
                let rest=skin.p.xyz,k=facial+index
                v[k].p.w=rest.x+Float(age)*0.25;v[k].c.w=rest.y
                v[k].n.w=31+max(-0.23,min(0.12,rest.z))
            }
        }
        if detail {lashes(facial,female,youth)}
        let neckStart=i.count
        neckline(facial,female,detail,member != nil || detail,youth,age,turn.yaw,turn.pitch,complexion.tint)
        if crouch>0 {
            for k in torso..<v.count {
                let d=v[k].p.xyz-base,n=v[k].n.xyz
                v[k].p=F(base+rotate(lean*V(dot(d,right),d.y,dot(d,forward))),v[k].p.w)
                v[k].n=F(rotate(lean*V(dot(n,right),n.y,dot(n,forward))),v[k].n.w)
                if v[k].n.w==30 {
                    let axis=v[k].c.xyz
                    v[k].c=F(rotate(lean*V(dot(axis,right),axis.y,dot(axis,forward))),v[k].c.w)
                }
            }
        }
        base=old
        if youth>0 {
            for k in first..<v.count {
                var q=v[k].p.xyz-base
                let h=q.y
                q.x*=1+0.084*youth;q.z*=1+0.084*youth
                q.y-=min(h,0.9)*youth*0.155
                v[k].p=F(base+q,v[k].p.w)
            }
        }
        rescale(first,V(repeating:renderedSize))
        domestic?.followBreath(self,torso..<facial)
        for (s,p,k,range) in tracing {doorTrace?(s,p,k,v[range])}
        locateIrises(corneas,detail,eyes,age)
        if detail {
            let count=Surface.get(female ? "female":"male").vertices.count
            brows(facial,facial+count,female,age,member?.inherited[3] ?? 0.5)
        }
        dressFittings(firstPart,torsoParts,old+rotate(body),lean,youth,renderedSize)
        for (finger,range) in hands {
            let center=(v[finger+372].p.xyz+v[finger+756].p.xyz+v[finger+878].p.xyz+v[finger+1625].p.xyz)*0.25
            patches.append(Relief(range:range,center:center,width:0.177*renderedSize,
                                  guideStart:0,guideCount:0,roots:0..<0,kind:118,colour:complexion.patch))
        }
        if detail && strands {
            settleFabric(firstBolt,bolts.count,renderedSize)
            if hands.count>0 {
                patches[firstPatch...].sort{$0.range.lowerBound<$1.range.lowerBound}
            }
        } else if bolts.count>firstBolt {
            bolts.removeSubrange(firstBolt...)
        }
        if detail,instanced,let hatBase {mountKasa(hatBase)}
        if let speechRoot {mountMouth(speechRoot,female,articulation,youth,age)}
        if detail && (strands || measuringFace) {
            let key=female ? "female":"male", head=Surface.get(key)
            let comb=Surface.get(key+part), lashes=Surface.get(key+"Lids")
            let skinEnd=skinStart+head.indices.count
            let scalp=skinEnd+lashes.indices.count
            let eye=corneas
            let diameter=0.22*(headProfile?.apparent ?? renderedSize)
            let roots=fineRoots ? comb.hairGuides:0
            let eyeLine=(v[eye].p.xyz+v[eye+Eyelid.vertices].p.xyz)*0.5
            // Follow the socket so cameras never pulse with a blink.
            let poles=eyeLine+normalize(v[eye].c.xyz)*(eyes.retraction*diameter/0.22)
            if measuringFace {
                // Actual corneal poles after yaw, nod, inherited spacing,
                // kneeling, and the nonuniform scaling of young children.
                let axis=normalize(v[eye].c.xyz)
                faceCenter=poles-diameter*(axis*0.39+up*0.093)
                faceLean=crouch;faceBrim=hatBase != nil
            }
            let focus=poles-forward*diameter*0.285
            if strands {
                let row=cilia(facial,facial+head.vertices.count,eye,female,eyes.lids,member?.inherited,age,youth)
                let beard=female ? 0:smooth(16,27,Float(age))*(0.28+0.72*(member?.inherited[2] ?? 0))
                patches.append(Relief(range:skinStart..<skinEnd,center:focus,width:diameter,
                                      guideStart:facial+head.vertices.count,
                                      guideCount:lashes.vertices.count==5928 ? lashes.indices.count:0,
                                      roots:(eye-14*roots)..<eye,whiskers:beard,cilia:row,colour:complexion.patch))
                // Both eyes follow the brow and the face. Keep the pupil
                // coordinates and signed clearances as independent fields.
                let limbus=scalp+comb.indices.count-36*roots
                let extent=Eyelid.rings*Eyelid.sectors*12
                patches.append(Relief(range:limbus..<limbus+extent,center:poles,width:diameter*0.54,
                                      guideStart:0,guideCount:0,roots:0..<0,kind:30,scale:diameter/0.22))
                // Matching focus and diameter keep the tessellation
                // factor equal across the shared row below the jaw.
                patches.append(Relief(range:neckStart..<i.count,center:focus,width:diameter,
                                      guideStart:0,guideCount:0,roots:0..<0,colour:complexion.patch))
                // Full-length, coverage-filtered strands replace the
                // short opaque fibres over the whole head. Keep the
                // short coat only as a fallback for an older pipeline.
                if roots==0 {
                    pelts.append(Pelt(start:scalp,faces:comb.indices.count/3,root:F(focus,diameter*2.45),
                                      direction:F(forward,0),kind:5))
                }
            }
        }
        if detail && !seated && domestic==nil {
            let feet=soles.map { delta in base+delta*renderedSize*(1+0.084*youth) }
            footprints.append(Footprint(center:base,direction:forward,size:renderedSize,paws:feet,owner:j))
        }
    }
    static func passing(_ world:World,_ fraction:Float)->V? {
        guard let c=world.council,
              c.phase==3 || c.phase==4 && world.tick-c.at<24,
              let from=world.people.first(where:{$0.identity==c.meeting.helper}),
              let to=world.people.first(where:{$0.identity==c.meeting.receiver}) else {return nil}
        let elapsed=Float(world.tick-c.at)+fraction
        let x=world.footing(from.p),y=world.footing(to.p)
        let carrier=world.resident(from)?.stature(world.familyTime) ?? 1
        let size=world.resident(to)?.stature(world.familyTime) ?? 1
        let origin=ServicePose.localHold(from,world)
        let shared=(x+y)*0.5+up*(1.225*min(carrier,size))
        if c.phase==3 {
            // The giver advances from a carrying pose and allows the
            // receiver to make contact before either person lets go.
            let out=smooth(0,9,elapsed)
            return origin+(shared-origin)*out
        }
        let meal=c.meeting.meal==true
        let d=dir(to.heading)
        let lift=smooth(3,10.5,elapsed)
        let lower=smooth(16,22,elapsed)
        let taste=y+(up*(meal ? 1.446:1.558)+d*(meal ? 0.205:0.164))*size
        let drink=shared+(taste-shared)*lift+up*(0.022*lift*(1-lift))
        return drink+(ServicePose.localHold(to,world)-drink)*lower
    }
    // A contiguous slice keeps wings, droplet paths and coats in their
    // original draw order. The parent is never accessible to the workers.
    private func poseWildlife(_ w:World,_ eye:V,_ t:Float) {
        let animals=w.ecology.animals
        func mammalKey(_ a:Critter)->QuadMotionCache.Key? {
            switch a.species {
            case .hare,.fox:return .init(species:a.species == .hare ? 4:3,identity:a.id)
            default:return nil
            }
        }
        func independent(_ poses:PoseHistory)->Bool {
            #if DETAIL_STUDY
            if serialCast {return false}
            #endif
            var keys=Set<QuadMotionCache.Key>(),waders=Set<Int>()
            for a in animals {
                if let k=mammalKey(a),!keys.insert(k).inserted {return false}
                if a.species == .heron,!waders.insert(a.id).inserted {return false}
            }
            return poses.mammals.states.count+keys.count<=256 && poses.birds.canAdd(waders.count)
        }
        guard animals.count>=8,let poses=poseHistory,independent(poses) else {
            fauna(w,eye,t)
            return
        }
        let width=max(1,(animals.count+15)/16)
        var draws=[ActorDraw]()
        for start in stride(from:0,to:animals.count,by:width) {
            let slice=start..<min(start+width,animals.count)
            let m=Mesh(instanced:instanced,strands:strands)
            m.plumageView=plumageView
            m.paving=paving
            m.fineRoots=fineRoots
            let near=animals[slice].contains {distance_squared(P(eye.x,eye.z),$0.p)<30.25}
            poses.buffers.take(m,near)
            let local=PoseHistory()
            for a in animals[slice] {
                if let k=mammalKey(a) {local.mammals.states[k]=poses.mammals.states[k]}
                if a.species == .heron {local.birds.take(a.id,from:poses.birds)}
            }
            m.poseHistory=local
            draws.append(ActorDraw(sheet:m,near:near,pet:nil) { sheet in
                sheet.fauna(w,eye,t,slice)
            })
        }
        ActorDraw.render(draws)
        for (j,draw) in draws.enumerated() {
            let m=draw.sheet
            attach(m)
            if let local=m.poseHistory {
                for (k,v) in local.mammals.states {poses.mammals.states[k]=v}
                for a in animals[(j*width)..<min((j+1)*width,animals.count)] where a.species == .heron {
                    poses.birds.take(a.id,from:local.birds)
                }
            }
            poses.buffers.recover(m,draw.near)
        }
        pose()
    }

    func life(_ input:World,_ fraction:Float,_ eye:V,_ glance:Glance?=nil,_ picture:Scenery?=nil,_ motion:DeliveryMotion?=nil) {
        let world=motion?.sample(input,fraction) ?? input
        if paving==nil {paving=Paving.Layout(world).map(Paving.Plan.init)}
        let time=world.seconds+(fraction-1)*0.1
        #if DETAIL_STUDY
        lifeClock?.actor()
        #endif
        poseWildlife(world,eye,time)
        sparrowNests(world,eye,time)
        #if DETAIL_STUDY
        lifeClock?.actor("wildlife")
        #endif
        regional(world,time,fraction)
        #if DETAIL_STUDY
        lifeClock?.actor("regional")
        #endif
        let exchange=picture?.passing ?? Self.passing(world,fraction)
        if let history=poseHistory,history.strides.count>max(world.people.count*2,128) {
            history.strides=history.strides.filter{time >= $0.value.time && time-$0.value.time<=0.26}
        }
        var occupied=Set<Int>()
        // The solver may purge stale entries at 256. Use the sequential
        // path around a purge or if a replay contains a duplicate key.
        func independent()->Bool {
            guard let history=poseHistory,handTrace==nil,world.people.count>=4 else {return false}
            #if DETAIL_STUDY
            if serialCast {return false}
            #endif
            var keys=Set<QuadMotionCache.Key>()
            for (j,a) in world.people.enumerated() where a.species != 0 {
                if !keys.insert(key(a,j)).inserted {return false}
            }
            return history.mammals.states.count+keys.count<=256
        }
        func key(_ a:Person,_ j:Int)->QuadMotionCache.Key {
            .init(species:a.species==1 ? 1:2,identity:a.pet?.id ?? j)
        }
        func mark(_ j:Int,_ first:Int,_ from:Int) {
            guard let focus=inspectIndex,focus != j else {return}
            occluders.append((j,first..<v.count))
            #if DETAIL_STUDY
            passers.append(from..<i.count)
            #endif
        }
        let threaded=independent()
        var cast=[ActorDraw](),indices=[Int]()
        let era=world.era>=3,tick=world.familyTime
        for (j,person) in world.people.enumerated() where person.passage?.inside != true {
            let entry=person.passage.map{DoorMotion(person,$0,world,picture==nil ? fraction:1,paving)}
            var drawn=person
            if let entry {
                drawn.p=P(entry.point.x,entry.point.z)
                drawn.heading=entry.heading;drawn.gait=entry.phase;drawn.pace=entry.pace
            }
            let a=drawn
            pose(entry?.point ?? world.footing(a.p,paving),a.heading)
            // At portrait distance spend the fine skin, cloth and hair
            // only on the focused subject. Other people still cast shadows.
            let close=inspectIndex==j || (!closePortrait && distance(base,eye)<7)
            let draw:@Sendable (Mesh)->Void
            let pet:QuadMotionCache.Key?
            if a.species==0 {
                var dock:V?
                if let station=a.atCup,station.hold>0,a.pace<0.08,a.intent=="水飲み",
                   let index=world.gifts.firstIndex(where:{$0.rim==true && ($0.name==station.key || (station.key.isEmpty && distance(a.p,$0.p)<0.55))}) {
                    dock=world.footing(world.gifts[index].p,paving)+up*0.097
                    occupied.insert(index)
                }
                let figure=picture?.figure(j)
                #if DETAIL_STUDY
                let turn=DetailCheck.portraitPose ?? figure?.facialPose ?? ConversationPose(world,a,fraction,glance)
                #else
                let turn=figure?.facialPose ?? ConversationPose(world,a,fraction,glance)
                #endif
                if let pivot=turn.pivot {pose(base,a.heading+pivot.yaw)}
                let serve:ServicePose?
                if let figure {
                    serve=figure.service ?? ServicePose(legacy:a.intent,point:exchange)
                } else {serve=ServicePose(world,a,fraction)}
                let mobile=entry==nil && figure==nil && !turn.engaged && serve==nil && a.crossing==nil
                let (point,space)=footRoom(world,a,j,time,mobile)
                let giveRoom=mobile && world.era==4 ? MotorPose.room(a,time,paving):0
                if point != a.p {base=world.footing(point,paving)}
                let id=figure?.serial ?? a.identity ?? j,member=world.resident(a)
                let portion:Float=figure==nil ? fraction:1,working=figure?.working
                let ready=motion?.readiness(a.identity ?? j) ?? 1,cup=dock
                draw={m in
                    m.human(a,id,era,time,close,member,tick,exchange,turn,portion,cup,working,serve,ready,space:space,aside:giveRoom,stair:entry?.threshold,dip:entry?.lean ?? 0,entry:entry)
                }
                pet=nil
            } else {
                pet=key(a,j)
                draw={$0.companion(a,j,world,fraction,close)}
            }
            if threaded {
                let sheet=Mesh(instanced:instanced,strands:strands)
                sheet.fineRoots=fineRoots;sheet.paving=paving
                sheet.base=base;sheet.right=right;sheet.forward=forward
                sheet.measuringFace=inspectIndex==j
                #if DETAIL_STUDY
                sheet.serialFace=serialFace
                #endif
                poseHistory?.buffers.take(sheet,close)
                if let pet {
                    let history=PoseHistory()
                    history.mammals.states[pet]=poseHistory?.mammals.states[pet]
                    sheet.poseHistory=history
                }
                indices.append(j)
                cast.append(ActorDraw(sheet:sheet,near:close,pet:pet,build:draw))
            } else {
                let first=v.count,from=i.count
                measuringFace=inspectIndex==j
                draw(self)
                mark(j,first,from)
            }
        }
        if threaded {
            #if DETAIL_STUDY
            lifeClock?.actor("resolve")
            #endif
            ActorDraw.render(cast)
            #if DETAIL_STUDY
            lifeClock?.actor("actors")
            #endif
            for (j,actor) in cast.enumerated() {
                let first=v.count,from=i.count
                let sheet=actor.sheet
                attach(sheet)
                mark(indices[j],first,from)
                if let pet=actor.pet {
                    poseHistory?.mammals.states[pet]=sheet.poseHistory?.mammals.states[pet]
                }
                poseHistory?.buffers.recover(sheet,actor.near)
            }
        }
        #if DETAIL_STUDY
        lifeClock?.actor(threaded ? "join":"solo")
        #endif
        measuringFace=false
        pose()
        for sx:Float in [-1,1] where world.hasBridge {
            for sz:Float in [-1,1] {
                let spring=V(Shimizu.bank.x*sx,0.59,Shimizu.bank.y*sz)
                if instanced {fountain(spring,sx,sz);continue}
                box(spring+up*0.19,V(0.66,0.38,0.68),stone,24)
                box(spring+up*0.386,V(0.54,0.011,0.57),rgb(0x47a0ab),7)
                let foot=spring-east*sx*0.26
                rod(foot,foot+up*0.86,0.049,0.042,rgb(0x868745),2,10)
                rod(foot+up*0.73,spring+up*0.64,0.042,0.036,rgb(0xb0a875),2,10)
                rod(spring+up*0.64,spring+up*0.39,0.009,0.006,rgb(0x8ac1cc),7,5)
            }
        }
        for (index,g) in world.gifts.enumerated() {
            let o=world.footing(g.p,paving)
            if g.rim==true {
                let guest = world.people.first { a in
                    guard let key=a.atCup?.key else {return false}
                    return g.name==key || (key.isEmpty && distance(g.p,a.p)<0.58)
                }
                if guest?.species==0 && !occupied.contains(index) {
                    teaCup(o+up*0.097,0,0)
                }
                waterBasin(o,guest,world.petTime,fraction,distance(eye,o)<5)
                continue
            }
            rod(o,o+up*0.093,0.21,0.26,bark,2,20)
            rod(o+up*0.093,o+up*0.1,0.217,0.217,g.kind==1 ? rgb(0xf8d988):rgb(0x46b6ed),0,20)
            if g.kind==1 { for i in 0..<9 { oval(o+up*0.124+dir(Float(i)*2.4)*0.12,V(0.057,0.053,0.057),rgb(0xf6bd67)) } }
        }
        #if DETAIL_STUDY
        lifeClock?.actor("gifts")
        #endif
    }
}

extension Mesh {
    // The rendering probe and the world take precisely the same path from
    // a simulation tick to the articulated head, muzzle and paws.
    func companion(_ a: Person, _ j: Int, _ world: World, _ fraction: Float, _ close: Bool) {
        let time=world.seconds+(fraction-1)*0.1
        let eating:Float=a.intent=="ごはん" || a.intent=="水飲み" ? 1:0
        var water=a.atCup?.height
        if world.era>=3, let visit=a.atCup,
           let gift=world.gifts.first(where:{$0.rim==true && $0.name==visit.key}) {
            water=world.footing(gift.p,paving).y+0.075-base.y
        }
        let motion = a.drinkingMotion(fraction)
        mammal(a.species==1 ? "dog":"cat",a.animalScale(world.petTime),a.gait,a.pace,
               a.atCup==nil ? eating:motion.dip,time,close,water,lap:motion.lap,lapPhase:motion.phase,paved:world.era>=3,
               daylight:smooth(5.5,8,world.hour)*smooth(19.2,16,world.hour)*(world.rain ? 0.56 : 1),
               identity:a.pet?.id ?? j,genes:a.pet?.genes)
    }
}
