import Foundation
import simd

// Horizontal distance in the direction of travel and height in metres
// relative to a walker's anchor. This is transient drawing state.
struct StairSupport {
    let left,right:P
}

// All positions used by the pose solver are in the bedding frame. +z runs
// from the pillow to the feet. A person's solver uses their unscaled metres,
// y = 0 at the top of the pad. The room owns the anchor and the approach.
struct DomesticPose {
    let species,id,home,age:Int
    let modern:Bool
    let size,youth,time,settled,rest,shut,breath,inhale,handed:Float
    let seat:V
    let frame:simd_float3x3
    let roll,hipTurn,shift,glance,fidget,gait,pace:Float
    let span:P
    let pad:Float
    let kneesIn:Float
    private(set) var device:IndoorDevice?
    private let stairs:StairSupport?

    static func footprint(_ w:World,_ index:Int) -> P {
        let a=w.people[index]
        if a.species==0 {
            let scale=w.resident(a)?.stature(w.familyTime) ?? 0.965
            let adult=sat((scale-0.336)/0.638)
            return P(0.51,0.93)+adult*P(0.38,1.09)
        }
        let cat=a.species==2
        let coat=CompanionCoat(cat:cat,genes:a.pet?.genes)
        let grown=sat(a.animalScale(w.petTime)*coat.size/(cat ? 0.5992:0.7704))
        return (cat ? P(0.55,0.75):P(0.65,0.96))*P(0.55+0.45*grown,0.28+0.72*grown)
    }

    static func support(_ w:World,_ index:Int) -> Float {
        let a=w.people[index]
        if a.species != 0 {return 0.019+0.021*a.animalScale(w.petTime)}
        return 0.036+0.026*(w.resident(a)?.stature(w.familyTime) ?? 0.965)
    }

    // One offset in each long interval, never the same phase for a whole
    // family. Time in bed and time asleep are not assumed to be identical.
    static func change(_ id:Int,_ index:Int) -> Double {
        let rhythm=FaceRhythm(id,91)
        let phase=Double(rhythm.value(-3))
        let middle=0.15+0.70*Double(rhythm.value(23*index+7))
        return 2250*(Double(index)-phase+middle)
    }
    static func turning(_ id:Int,_ seconds:Double,_ delay:Float=0) -> Float {
        let rhythm=FaceRhythm(id,91)
        let j=Int(floor(seconds/2250+Double(rhythm.value(-3))))
        let t=Float(seconds-change(id,j))-delay
        func position(_ n:Int)->Float {
            guard n&1==0 else {return 0}
            let side:Float=rhythm.value(23*n+8)>0.5 ? 1:-1
            return side*(0.91+0.21*rhythm.value(23*n+9))
        }
        let before=position(j-1),after=position(j)
        let duration:Float=1.03+0.65*rhythm.value(j*23+10)
        return before+(after-before)*smooth(-duration,duration,t)
    }

    init(_ w:World,_ index:Int,_ fraction:Float,_ settled:Float,_ resting:Float,
         _ walking:Float=0,_ speed:Float=0,activity:DomesticActivity = .idle,intensity:Float=1,
         stairs:StairSupport?=nil) {
        self.stairs=stairs
        let a=w.people[index],resident=w.resident(a)
        let j=a.identity ?? a.pet?.id ?? index
        let years=resident?.age(w.familyTime) ?? 30
        let young:Float=1-smooth(0,16,Float(years))
        let human=a.species==0
        let small=human && years<1
        let height:Float=resident?.stature(w.familyTime) ?? (j%3==1 ? 0.899:0.965)
        let habit=FaceRhythm(j,500+a.species)
        let sub=sat(fraction)-1
        let seconds=(Double(w.tick)+Double(sub))*0.1
        let now=w.seconds+sub*0.1
        let side:Float=habit.value(8)<0.5 ? -1:1
        let s=sat(settled),r=sat(resting)*smooth(0.45,1,s)
        let lying=small ? smooth(0.58,1,s):r
        let activity=human && years>=IndoorDevice.minimumAge(activity) ? activity:DomesticActivity.idle
        let amount=activity == .idle ? 0:sat(intensity)*smooth(0.715,1,s)*smooth(0.189,0,r)
        let progress=IndoorDevice.progress(amount)
        let retrieve=IndoorDevice.collect(progress)
        let behind=activity == .notebook || activity == .book
        self.kneesIn=smooth(0.052,0.714,progress)*(activity == .notebook ? 1:0.855)
        let effort=sat(speed*1.25)
        let idle=habit.pulse(now*0.55,4)
        let adjust=habit.pulse(now*0.443,9)
        let sitting=smooth(0.66,1,s)*smooth(0.32,0,lying)
        let rate:Float=human ? 13.4+3.7*habit.value(0):
            (a.species==2 ? 18.2:11.6)+3.2*habit.value(0)
        let phase=seconds*Double(rate)*Double(tau)/60+Double(habit.value(1)*tau)
        let wave=Float(sin(phase+0.16*sin(seconds*0.43)+0.065*sin(seconds*1.12)))
        let chest=0.5+0.5*wave
        let turn=small ? 0:Self.turning(j,seconds)
        let pelvis=small ? 0:Self.turning(j,seconds,0.19)
        let turnIn=smooth(0.74,1,lying)
        let lean=sin(.pi*smooth(0.05,1,s))
        let brace=sin(.pi*smooth(0.15,0.94,lying))
        let braced=side*brace*0.135
        let twist=turn*turnIn+braced+side*(0.059+0.081*adjust)*sitting
        let tilt=pow(sin(twist),2)
        let down=smooth(0.245,0.885,lying)
        let pitch:Float=0.435*lean+0.103*s+0.175*brace-0.041*adjust*sitting+(stairs==nil ? 0:0.108*effort)
        let incline:Float=small ? -1.491:-1.536+0.056*young+0.081*tilt
        var y=0.913-0.1395*young+(0.017*cos(walking*2-0.26)-0.018)*effort
        y+=(0.145-y)*smooth(0.09,0.87,s)
        y+=(0.011+0.042*tilt-(small ? 0.017:0))*down
        let x=0.024*sin(walking)*effort+side*(0.021*brace+0.011*adjust*sitting)
        let z:Float = -0.129*lean-0.165*s*(1-smooth(0.18,0.78,lying))
        // Move the weight onto the other hip while the wider object
        // passes beside the waist, then centre it above the knees.
        let transfer=smooth(0.234,0.383,progress)*smooth(0.617,0.483,progress)
        if let stairs {
            let reach=0.827*(1-0.155*young)
            for foot in [stairs.left,stairs.right] {
                let along=foot.x/height
                let bound=sqrt(max(0.005,reach*reach-along*along-x*x))
                y=min(y,bound+0.084+foot.y/height)
            }
        }
        self.seat=V(behind ? x-side*0.034*transfer:x,y,z)
        if amount>0 {
            let turn=twist*(1-progress)+side*retrieve*(behind ? 0.635:0.196)
            let reach=retrieve*(behind ? 0.263:0.081)
            let lean=pitch+(activity == .notebook ? 0.139:0.112)*progress+(behind ? -0.384:0.042)*retrieve
            self.frame=QuadSolver.rotX(lean)*QuadSolver.rotZ(-reach*side)*QuadSolver.rotY(turn)
        } else {
            self.frame=QuadSolver.rotX(pitch+(incline-pitch)*down)*QuadSolver.rotY(twist)
        }
        self.roll=twist
        self.hipTurn=pelvis*turnIn+0.53*braced
        self.shift=abs(turn-pelvis)
        self.glance=idle
        self.fidget=adjust
        self.breath=0.00145*chest
        self.inhale=chest
        self.settled=s
        self.rest=lying
        self.shut=smooth(0.815,0.976,r)
        self.handed=side
        self.time=now
        self.id=j
        self.home=resident?.home ?? a.passage?.lot ?? 0
        self.species=a.species
        self.age=years
        self.size=human ? height:a.animalScale(w.petTime)
        self.modern=w.era>=3
        self.youth=young
        self.span=Self.footprint(w,index)
        self.pad=Self.support(w,index)
        self.gait=walking
        self.pace=speed
        self.device=nil
        if amount>0 {
            self.device=IndoorDevice(self,activity,progress,seconds,resident?.female ?? (j%3==1))
        }
    }

    var baby:Bool {species==0 && age<1}
    var wide:Float {1+0.084*youth}
    var hip:V {up*(0.913-0.1395*youth)}
    var reach:Float {1-youth*0.155}
    var opened:Float {smooth(0.145,0.96,rest)}
    var hem:Float {
        let folded=span.y*0.331
        return folded+(-0.427*size-folded)*opened
    }
    // The abdominal panel moves more than the upper chest. The jacket
    // and its buttons share one displacement; trouser legs and cuffs do not.
    @inline(__always) func garment(_ p:V)->V {
        let h=p.y/size
        guard p.z>0,h>0,h<0.552 else {return p}
        let front=smooth(0.036,0.115,p.z/size)
        let lower=smooth(0,0.16,h)*smooth(0.43,0.214,h)
        let travel=0.00535*lower+0.0014*smooth(0.25,0.36,h)*smooth(0.55,0.414,h)
        return p+south*(front*travel*inhale*size)
    }
    func followBreath(_ m:Mesh,_ range:Range<Int>) {
        let waist=hip*size
        for i in range {
            let p=m.v[i].p
            m.v[i].p=F(waist+garment(p.xyz-waist),p.w)
        }
    }

    var face:ConversationPose {
        var f=ConversationPose()
        let watch=settled*(1-smooth(0.32,0.98,rest))
        let reaching=sin(.pi*rest)
        let turn=handed*(0.05+0.35*glance)
        let bias:Float=baby ? 0:handed*0.139*(1-abs(sin(roll)))
        f.looking=true
        f.yaw=turn*(1-rest)+bias*rest+roll*0.104
        f.pitch = -0.064-0.177*watch-0.216*reaching+0.019*glance*(1-rest)
        f.gaze=P(0.00158*turn,-0.00179*watch)
        f.targetDistance=1.9-1.34*watch
        device?.look(&f,self)
        return f
    }

    // The ordinary wardrobe applies the growth adjustment once, after
    // dressing. Invert that adjustment when feeding the posed joints back.
    func local(_ p:V)->V {
        let q=frame.transpose*(p-seat)+hip
        return V(q.x/wide,min(q.y/reach,q.y+0.1395*youth),q.z/wide)
    }
    func bed(_ p:V)->V {
        let q=V(p.x*wide,p.y-min(0.9,p.y)*0.155*youth,p.z*wide)
        return seat+frame*(q-hip)
    }

    private struct Leg {
        let root,knee,ankle:V
        let sole:simd_float3x3
    }
    func knee(_ side:Float)->V {lower(side).knee}
    private func lower(_ side:Float)->Leg {
        let s=settled,r=rest
        if let stairs {
            let root=seat+east*(side*0.088*wide)
            let contact=(side<0 ? stairs.left:stairs.right)/size
            let ankle=V(side*0.088*wide,contact.y+0.084,contact.x)
            let normal=normalize(cross(east,root-ankle))
            let bend=sqrt(max(0.0012,0.417*0.417*reach*reach-length_squared(root-ankle)*0.25))
            return Leg(root:root,knee:(root+ankle)*0.5+normal*bend,ankle:ankle,sole:matrix_identity_float3x3)
        }
        let step=ShoeStep(.zero,east,south,nil,modern,size,youth,.zero,side,gait,sat(pace*1.25),false,true)
        let push=smooth(0.58,0.97,s)
        let stretch=smooth(0.098,0.755,r)
        let turn=sin(hipTurn),curl=abs(turn)
        let tuck:Float=baby ? 0.31:0.18*curl+0.067*shift
        let loose:Float=0.409-0.071*side*handed
        let heel=(loose+(0.545-loose)*kneesIn)*reach
        let long:Float=(0.805-0.013*handed*side-tuck)*reach
        let yaw=side*(0.039+0.195*push)
        let flex:Float=baby ? 0.742:1.29-0.097*side*handed
        let pitch=atan2(-step.forward.y,step.forward.z)-flex*stretch
        let sole=QuadSolver.rotZ(-hipTurn)*QuadSolver.rotY(yaw)*QuadSolver.rotX(pitch)
        let airborne=sin(.pi*sat((step.phase-ShoeStep.leave)/(1-ShoeStep.leave)))
        let lift=max(0,airborne)*sat(pace*1.25)*(0.015+0.054*pow(cos(.pi*(step.phase-0.649)/0.317),2))
        let flexion=baby ? FaceRhythm(id).pulse(time*0.69,side<0 ? 7:8):0
        let fold:Float=baby ? 0.005+(1-0.82*shut)*0.154*flexion:0.034*shift
        let floor=heelHeight(sole,side)+lift+fold*stretch
        let hipX=0.088*side*wide
        let root=seat+V(hipX*cos(hipTurn),-hipX*sin(hipTurn),0)
        let x:Float=side*(0.088+0.032*push*(1-kneesIn))-turn*0.092
        let ankle=V(x,floor,step.ankle.z*wide+heel*push+(long-heel)*stretch)
        let direction=normalize(root-ankle)
        let front=normalize(cross(east,direction)),lateral=cross(direction,front)
        let spread:Float=side*push*(baby ? 0.584:(0.177+0.102*side*handed*(1-stretch))*(1-kneesIn))+hipTurn*0.866
        let bend=sqrt(max(0.0012,0.417*0.417*reach*reach-length_squared(root-ankle)*0.25))
        let knee=(root+ankle)*0.5+(front*cos(spread)+lateral*sin(spread))*bend
        return Leg(root:root,knee:knee,ankle:ankle,sole:sole)
    }

    // Sock cross sections are (heel to toe, half-width, bottom, top).
    // The support function uses the very same ellipses as the mesh.
    private static let last=[F(-0.065,0.003,-0.047,-0.038),F(-0.061,0.020,-0.068,-0.018),
                             F(-0.049,0.034,-0.081,0.026),F(-0.024,0.042,-0.084,0.045),
                             F(0,0.044,-0.084,0.046),F(0.032,0.043,-0.079,0.031),
                             F(0.069,0.046,-0.080,0.004),F(0.105,0.052,-0.084,-0.007),
                             F(0.132,0.053,-0.083,-0.015),F(0.154,0.043,-0.080,-0.019),
                             F(0.170,0.027,-0.076,-0.026),F(0.179,0.003,-0.054,-0.046)]
    private func heelHeight(_ rotation:simd_float3x3,_ side:Float)->Float {
        let axis=rotation.transpose*up
        var height:Float=0
        for c in Self.last {
            let shift=0.014*side*smooth(0.113,0.183,c.x)
            let offset=axis.z*c.x+axis.y*(c.z+c.w)*0.5-axis.x*shift
            height=max(height,length(P(axis.x*c.y,axis.y*(c.w-c.z)*0.5))-offset)
        }
        return height
    }
    func leg(_ mesh:Mesh,_ side:Float,_ suit:Outfit,_ detail:Bool) {
        let leg=lower(side)
        if side<0 {
            // The seat of the trousers spans both thighs. Sitting on the
            // waist seam alone leaves a gap between body and bedding.
            let pivot=seat+V(0,-0.014,-0.008)
            let loops=detail ? 14:8,columns=detail ? 24:12
            let first=mesh.start
            for j in 0...loops {
                let v=Float(j)/Float(loops)
                let angle=(v-0.5)*3.097
                for k in 0..<columns {
                    let a=tau*Float(k)/Float(columns)
                    let n=dir(a)*cos(angle)+up*sin(angle)
                    let p=pivot+n*V(0.177*wide,0.135,0.14*wide)
                    let shade=0.932+0.044*n.y
                    mesh.add(local(p),frame.transpose*n,suit.trousers*shade,33.04,a*0.163,angle*0.135)
                    let l=first+UInt32(j*columns+k)
                    let r=k==columns-1 ? l-UInt32(columns-1):l+1
                    if j>0 {mesh.face(l-UInt32(columns),r-UInt32(columns),r,l)}
                }
            }
        }
        let bottom=local(leg.ankle)
        let shin=normalize(leg.knee-leg.ankle)
        let cuffDistance:Float=baby ? 0.031:0.074
        let hem=local(leg.ankle+shin*cuffDistance)
        mesh.sleeve(local(leg.root),local(leg.knee),hem,suit,detail,true,side,carrySeam:true)
        let palette=modern ? [0x586579,0x70635b,0x646e75,0x826760]:[0x677073,0x726756,0x605951,0x646975]
        let color=rgb(palette[id&3])
        let n=detail ? 24:8
        // Continue the knit past the shortened trouser hem. Keep the
        // cuff on the shin as the heel slides forward and the toes lift.
        let z=normalize(cross(east,shin)),x=cross(shin,z)
        for j in 0...6 {
            let t=Float(j)/6
            let center=leg.ankle+shin*(t*(cuffDistance+0.047)-0.025)
            let band:Float=j==4 || j==2 ? 0.911:1
            for i in 0..<n {
                let phase=tau*Float(i)/Float(n)
                let radial=x*cos(phase)+z*sin(phase)
                let width:Float=0.041+0.006*t+0.00074*cos(phase*12)
                mesh.add(local(center+radial*width),frame.transpose*radial,color*band,33.04,phase*0.044,t*0.124)
                if j==0 {continue}
                let a=mesh.start-1,b=i==n-1 ? a-UInt32(n-1):a+1
                mesh.face(a-UInt32(n),a,b,b-UInt32(n))
            }
        }
        for (j,c) in Self.last.enumerated() {
            let behind=Self.last[max(j-1,0)],next=Self.last[min(j+1,Self.last.count-1)]
            let contrast:Float=(j<3 || j>8) ? 0.802:1
            let h=0.5*(c.w-c.z)
            for i in 0..<n {
                let angle=tau*Float(i)/Float(n),x=cos(angle),y=sin(angle)
                let shift=0.014*side*smooth(0.113,0.183,c.x)
                let p=V(x*c.y-shift,0.5*(c.z+c.w)+h*y,c.x)
                let dx=V(-sin(angle)*c.y,cos(angle)*h,0)
                let d=next-behind
                let dz=V(x*d.y,0.5*(d.z+d.w)+0.5*(d.w-d.z)*y,d.x)
                let normal=frame.transpose*(leg.sole*normalize(cross(dx,dz)))
                let at=local(leg.ankle+leg.sole*p)
                mesh.add(at,normal,color*contrast,33.04,angle*0.046,c.x)
                if j>0 {
                    let u=mesh.start-1,v=i==n-1 ? u-UInt32(n-1):u+1
                    mesh.face(u-UInt32(n),v-UInt32(n),v,u)
                }
            }
        }
        mesh.oval(bottom,V(0.044,0.059,0.047),color,9,n)
    }

    struct Arm {
        let elbow,wrist,fingers,palm:V
        let bend:Float
    }
    func arm(_ side:Float,_ shoulder:V,_ elbow:V,_ wrist:V)->Arm {
        let s=settled,r=rest,lead=side==handed
        let from=bed(shoulder),standing=bed(wrist)
        if baby {
            let raised=smooth(0.173,0.649,s)
            let drift=0.021*FaceRhythm(id).pulse(time*0.53,side<0 ? 7:8)
            let towards=frame*V(0.199*side,-0.21+drift,0.049-0.154*rest)
            let elbow=from+normalize((bed(elbow)-from)*(1-raised)+towards*raised)*0.296
            let bend=frame*V(-0.087*side,0.244,0.117-0.123*rest)
            let wrist=elbow+normalize((standing-elbow)*(1-raised)+bend*raised)*0.268
            let fingers=normalize(frame.transpose*(wrist-elbow))
            return Arm(elbow:local(elbow),wrist:local(wrist),fingers:fingers,
                       palm:normalize(V(-side,0,1.2*raised)),bend:0.747+drift*6)
        }
        let settle=smooth(0.038,0.52,s)
        let sit=smooth(0.54,0.97,s)
        let knee=lower(side).knee
        let balance=from+V(0.043*side,-0.371,0.361)
        let thumb=0.021*fidget-0.017*glance
        let inner=V(-0.022*side,0.101,-0.092+thumb)
        let outer=V(0.067*side,0.078,-0.031-thumb)
        let thigh=knee+(lead ? inner:outer)
        var target=standing+(balance-standing)*settle
        target+=(thigh-target)*sit
        let brace=smooth(0.014,0.356,r)
        if lead {
            // Shift the palm from the knee, around the outside of the hip,
            // then take the weight on that hand before the other one moves.
            let support=V(0.278*side,0.051,-0.201)
            let arc=sin(brace*Float.pi)
            target+=(support-target)*brace+V(0.096*side,0.05,0.033)*arc
        } else {
            let edge=hem/size
            let reach=smooth(0.04,0.335,r)
            let shoe=lower(side).ankle
            let fraction=sat((edge-0.128-knee.z)/max(0.111,shoe.z-knee.z))
            let depth=knee.y+0.124+(shoe.y-knee.y-0.04)*fraction
            let grip=0.018*smooth(0.222,0.379,r)*smooth(0.665,0.542,r)
            let fold=V(0.151*side,max(0.215,depth),edge-0.124+grip)
            target+=(fold-target)*reach
        }
        let loose=bed(elbow)-from
        let drop=V(0.223*side,-0.94,-0.427)*0.29
        var pole=loose+(drop-loose)*settle
        if lead {pole+=(V(side*0.058,-0.023,-0.232)-pole)*brace}
        let object=device?.hand(side)
        if let object {
            target+=(object.wrist-target)*object.weight
            target+=object.arc*sin(.pi*object.weight)
            pole+=(object.pole-pole)*object.weight
        }
        let ik=QuadSolver.solve2BoneIK(root:from,target:target,l1:0.296,l2:0.268,pole:pole)

        // As the shoulders turn, the lower arm folds forward along the
        // mattress. The upper arm can come across the chest. Interpolate
        // *directions* here so both bone lengths survive the transfer.
        let rollSide=sin(roll)*side
        let under=smooth(0,0.835,rollSide),over=smooth(0,0.835,-rollSide)
        var elbowGoal=V(0.267*side,lead ? 0.127:0.103,-0.226)
        elbowGoal+=(V(0.327*side,0.102,-0.282)-elbowGoal)*under
        elbowGoal+=(V(0.071*side,0.406,-0.218)-elbowGoal)*over
        var wristGoal=lead ? V(side*0.137,0.342,-0.148):V(side*0.265,0.088,0.04)
        wristGoal+=(V(0.265*side,0.092,-0.018)-wristGoal)*under
        wristGoal+=(V(-0.189*side,0.307,-0.219)-wristGoal)*over
        let release=smooth(lead ? 0.487:0.598,lead ? 0.811:0.83,r)
        let straight=normalize(elbowGoal-from)
        let upper=normalize((ik.mid-from)*(1-release)+straight*(0.296*release))
        let joint=from+0.296*upper
        var forearm=normalize(wristGoal-joint)
        if lead {
            let rise=0.0045*inhale*(1-under)*(1-over)/0.268
            let y=min(0.979,forearm.y+rise)
            let scale=sqrt((1-y*y)/max(0.0001,1-forearm.y*forearm.y))
            forearm=V(forearm.x*scale,y,forearm.z*scale)
        }
        let along=normalize((ik.end-ik.mid)*(1-release)+forearm*(0.268*release))
        let end=joint+along*0.268
        let contact=lead ? smooth(0.102,0.315,r)*smooth(0.764,0.55,r):0
        var fingers=along
        let drape=sit*smooth(lead ? 0.196:0.688,lead ? 0.015:0.485,r)
        let fingersOnKnee=normalize(lead ? V(0.082*side,-0.134,0.98):V(-0.111*side,-0.416,0.91))
        fingers+=(fingersOnKnee-fingers)*drape
        if !lead {
            let lift=smooth(0.196,0.342,r)*smooth(0.644,0.521,r)
            let extended=normalize(V(-0.062*side,-0.213,0.983))
            fingers+=(extended-fingers)*lift
        }
        let support=normalize(V(0.236*side,-0.103,-0.898))
        fingers+=(support-fingers)*contact
        if lead {
            let palmDown=normalize(V(-side,-0.012,0.15))
            fingers+=(palmDown-fingers)*(release*(1-under)*(1-over))
        }
        var palm=V(-side*(1-0.873*settle+(lead ? 0:0.53)*drape),-settle,0)
        var curve=0.68-(lead ? 0.346:0.231)*drape-0.55*contact-0.259*r+0.138*thumb
        if let object {
            let draped=IndoorDevice.Hand(target,fingers,palm,curve,1,side)
            let moving=draped.blended(object,object.weight)
            fingers=moving.toward
            palm=moving.palm
            curve=moving.curl
        }
        return Arm(elbow:local(joint),wrist:local(end),
                   fingers:normalize(frame.transpose*fingers),palm:frame.transpose*palm,bend:max(0.04,curve))
    }
}


extension Mesh {
    // Unoccupied and occupied bedding share exactly the same dimensions.
    // The walker API takes the position of the soles, not the room floor.
    func householdBedding(_ w:World,_ index:Int,at anchor:V,facing yaw:Float,detail:Bool) {
        let old=(base,right,forward)
        defer {(base,right,forward)=old}
        let pose=DomesticPose(w,index,1,0,0)
        self.pose(anchor,yaw)
        Bedding(pose,detail).draw(self)
    }
    func householdWalker(_ w:World,_ index:Int,_ fraction:Float,at point:V,facing yaw:Float,
                         gait:Float,pace:Float,detail:Bool,stairs:StairSupport?=nil) {
        let d=DomesticPose(w,index,fraction,0,0,gait,pace,stairs:stairs)
        indoorFigure(w,index,d,point,yaw,detail,nil)
    }
    func householdMember(_ w:World,_ index:Int,_ fraction:Float,at anchor:V,facing yaw:Float,
                         resting:Float,detail:Bool,settled:Float=1,
                         activity:DomesticActivity = .idle,intensity:Float=1) {
        let d=DomesticPose(w,index,fraction,settled,resting,activity:activity,intensity:intensity)
        assembleHousehold(w,index,d,anchor,yaw,detail,Bedding(d,detail))
    }
    func assembleHousehold(_ w:World,_ index:Int,_ d:DomesticPose,_ anchor:V,
                           _ yaw:Float,_ detail:Bool,_ bed:Bedding) {
        indoorFigure(w,index,d,anchor+up*d.pad,yaw,detail,bed)
        let old=(base,right,forward)
        defer {(base,right,forward)=old}
        pose(anchor,yaw)
        bed.draw(self)
    }
    #if DETAIL_STUDY
    func uncovered(_ w:World,_ index:Int,_ d:DomesticPose,_ point:V,_ yaw:Float,_ detail:Bool) {
        indoorFigure(w,index,d,point,yaw,detail,nil)
    }
    #endif
    private func indoorFigure(_ w:World,_ index:Int,_ d:DomesticPose,_ point:V,
                              _ yaw:Float,_ detail:Bool,_ bedding:Bedding?) {
        let old=(base,right,forward)
        defer {(base,right,forward)=old}
        var actor=w.people[index]
        actor.gait=d.gait;actor.pace=d.pace
        if d.species != 0 {
            pose(point,yaw)
            d.pet(self,actor,detail)
            return
        }
        actor.atCup=nil
        actor.intent=""
        actor.assignment=nil
        let start=v.count,fittings=parts.count,pile=pelts.count,relief=patches.count
        // Assemble in the usual vertical face frame. Pigment coordinates,
        // the attachment of the lashes and the arch of the teeth all depend
        // on the same local vertical. Place them in the room together.
        pose()
        human(actor,d.id,d.modern,d.time,detail,w.resident(actor),w.familyTime,
              nil,d.face,1,nil,false,levelGround:true,domestic:d)
        pose(point,yaw)
        let room=simd_float3x3(columns:(right,up,forward))
        let orientation=room*d.frame
        let sleeper=rgb([0xc4c8b3,0xb6cbd0,0xd6baa2,0xd1beaf][d.id&3])
        let waist=d.hip*d.size,seat=d.seat*d.size
        @inline(__always) func axis(_ q:F)->F {F(orientation*q.xyz,q.w)}
        v.withUnsafeMutableBufferPointer { points in
            for i in start..<points.count {
                let v=points[i],material=v.n.w
                let cloth=material>=33 && material<33.5
                let q=v.p.xyz-waist
                var local=seat+d.frame*q
                if cloth && local.y<0 && abs(q.y)<0.233 && abs(q.x)<0.253 && abs(q.z)<0.254 {
                    // The loose coat hem folds against the sitting surface.
                    local.y = -0.0035*tanh(-local.y/0.0035)
                }
                if material==33,let item=d.device,let deck=item.base,item.phase>0.591 {
                    // Yield at the trouser knees under the flat base. The
                    // computer keeps its shape and touches both legs.
                    let gap=deck.local(local/d.size)
                    let x=smooth(0.012,0,abs(gap.x)-deck.w*0.5)
                    let z=smooth(0.012,0,abs(gap.y)-deck.h*0.5)
                    let force=x*z*smooth(0.591,0.661,item.phase)
                    local-=deck.n*(max(0,gap.z+deck.t*0.5+0.000075)*force*d.size)
                }
                if let bedding {bedding.sample(local,material)}
                points[i].p=F(point+room*local,v.p.w)
                points[i].n=axis(v.n)
                if material==30 {points[i].c=axis(v.c)}
                if let item=d.device,abs(material-31)<0.08 || (cloth && q.y>0) {
                    let to=item.canvas.p-local/d.size
                    let range=length_squared(to)
                    if item.lit>0 && range>0.00016 && range<0.49 {
                        // Skin and cloth have a pigment colour. The hand
                        // and iris channels carry coordinates instead.
                        let ray=to/sqrt(range)
                        let source=sat(-dot(ray,item.canvas.n))
                        let receive=sat(dot(d.frame*v.n.xyz,ray))
                        let gain=item.lit*source*receive*smooth(0.49,0.042,range)
                        points[i].c+=F(0.012,0.038,0.057,0)*gain
                    }
                }
                if d.baby && (cloth || material==9) {
                    // A continuous dye across the sleeves, body and feet.
                    let row=0.5+0.5*cos(77*q.y)
                    let tint=sleeper*(0.674+0.082*row)+v.c.xyz*0.339
                    points[i].c=F(tint,v.c.w)
                }
            }
        }
        d.device?.draw(self,d,detail)
        let origin=point+room*seat-orientation*waist
        for k in fittings..<parts.count {
            let part=parts[k]
            var t=part.transform
            t.anchor=F(point+room*seat+orientation*d.garment(t.anchor.xyz-waist),t.anchor.w)
            t.x=axis(t.x);t.y=axis(t.y);t.z=axis(t.z)
            parts[k]=Fitting(shape:part.shape,transform:t,size:part.size,radius:part.radius)
        }
        for k in pile..<pelts.count {
            let p=pelts[k]
            let root=F(origin+orientation*p.root.xyz,p.root.w)
            pelts[k]=Pelt(start:p.start,faces:p.faces,root:root,direction:axis(p.direction),kind:p.kind)
        }
        for k in relief..<patches.count {
            let r=patches[k]
            patches[k]=Relief(range:r.range,center:origin+orientation*r.center,width:r.width,
                              guideStart:r.guideStart,guideCount:r.guideCount,roots:r.roots,
                              kind:r.kind,scale:r.scale,whiskers:r.whiskers,cilia:r.cilia,colour:r.colour)
        }
    }
}


extension DomesticPose {
    // Fold the existing animal, including its pads, tail and ear pivots.
    // Keep the standing solver on the approach; the room has a flat floor
    // and must not inherit the hill that happens to be under the building.
    fileprivate func pet(_ mesh:Mesh,_ a:Person,_ detail:Bool) {
        let cat=species==2,kind=cat ? "cat":"dog"
        let name=kind+(detail ? "Near":"Far")
        let surface=Surface.get(name)
        let genes=a.pet?.genes
        guard let rig=QuadRig.get(name),rig.skin.count==surface.vertices.count else {
            mesh.mammal(kind,size,gait,pace,0,time,detail,daylight:0.25,identity:id,genes:genes)
            return
        }
        let coat=CompanionCoat(cat:cat,genes:genes)
        let skull=CompanionSkull(cat,size)
        var pose=QuadSolver.solve(kind:kind,rig:rig,bodySize:size,size:size*coat.size,
                                  gait:gait,pace:pace,eat:0,t:time,waterHeight:nil,paved:false,
                                  paving:nil,base:mesh.base,right:mesh.right,forward:mesh.forward,
                                  identity:id,skull:skull,coat:coat,flat:true)
        if settled>0 {curl(&pose,rig,skull,cat)}
        mesh.mammalRigged(kind,rig,surface,size,gait,pace,0,time,detail,nil,lap:0,
                          lapPhase:nil,paved:false,daylight:0.25,identity:id,genes:genes,
                          domestic:(pose,shut))
    }

    private func curl(_ q:inout QuadPose,_ rig:QuadRig,_ skull:CompanionSkull,_ cat:Bool) {
        let bones=rig.bones,s=settled,r=rest
        let lie=smooth(0.04,0.76,s)
        let crouch=smooth(0.205,0.95,s)
        let down=smooth(0.12,0.902,r)
        let curve=handed*(0.145*crouch+(cat ? 1.082:0.54)*down)
        let first=q
        func aim(_ j:Int,_ pivot:V,_ rotation:simd_float3x3) {
            q.pos[j]=pivot
            q.rot[j]=rotation
            q.tip[j]=pivot+rotation*(bones[j].tail-bones[j].head)
        }
        func axis(_ j:Int,_ pivot:V,_ end:V,_ lateral:V) {
            aim(j,pivot,QuadSolver.boneRotation(bones[j].dir,end-pivot,east,lateral))
        }
        func turn(_ j:Int,_ a:simd_float3x3,_ u:Float)->simd_float3x3 {
            simd_float3x3(simd_slerp(simd_quatf(first.rot[j]),simd_quatf(a),u))
        }
        let fold=down*(cat ? 0.001:0.004)
        let hip=V(curve*0.041,(cat ? 0.149:0.159)-fold,-0.242)
        let pelvis=first.pos[0]+(hip-first.pos[0])*lie
        let breathing=(cat ? 0.0047:0.0062)*inhale
        let chest:Float=(cat ? 0.178:0.205)+breathing-(cat ? 0.012:0.007)*down
        let rib=first.pos[2].y+(chest-first.pos[2].y)*crouch
        let rise=min(0.91,max(-0.91,(rib-pelvis.y)/(bones[0].length+bones[1].length)))
        let climb=asin(rise)
        let progress=smooth(0,0.15,s)
        for j in 0...4 {
            let base=j==0 ? pelvis:q.tip[j-1]
            let yaw=curve*[-0.71,-0.086,0.467,0.81,1.14][j]
            let upAngle:Float
            switch j {
            case 0: upAngle=climb-0.081*down
            case 1: upAngle=climb+0.081*down*bones[0].length/bones[1].length
            case 2: upAngle=0.316-0.131*down
            case 3: upAngle=0.607-(cat ? 0.869:0.907)*down
            default: upAngle=0.591-(cat ? 0.954:0.988)*down
            }
            let bind=asin(bones[j].dir.y)
            let lean=QuadSolver.rotY(yaw)*QuadSolver.rotX(bind-upAngle)
            aim(j,base,turn(j,lean,j<2 ? progress:crouch))
        }
        let yaw=curve*1.482+handed*glance*0.356*(1-down)
        let pitch:Float=0.125+0.076*glance*(1-down)
        let tilt=QuadSolver.rotY(yaw)*QuadSolver.rotX(pitch)*QuadSolver.rotZ(-0.174*curve)
        aim(5,q.tip[4],turn(5,tilt,crouch))
        q.headPos=q.pos[5];q.headRot=q.rot[5]
        for j in 6...7 {
            let root=skull.local(bones[j].head-bones[5].head)
            let ear=QuadSolver.rotZ((j==6 ? -0.27:0.27)*down)
            let ready=q.headRot*QuadSolver.rotX(-0.24*down)*ear
            aim(j,q.headPos+q.headRot*root,turn(j,ready,crouch))
        }

        for side:Float in [1,-1] {
            let slot=side>0 ? 0:1
            let j=side>0 ? 8:12
            let lateral=QuadSolver.rotY(0.237*curve)*east
            let at=q.pos[2]+q.rot[2]*(bones[j].head-bones[2].head)
            let protract=QuadSolver.rotY(0.23*curve)*QuadSolver.rotX(-0.112)
            aim(j,at,turn(j,protract,crouch))
            let paw=j+3
            let wrist=V(side*(cat ? 0.091:0.110)+0.061*curve,0,cat ? 0.301:0.354)
            let toes=wrist+V(-curve*0.023,rig.sole(slot,-0.287),0.103-abs(curve)*0.078)
            let toe=first.tip[paw]+(toes-first.tip[paw])*crouch
            let planted=turn(paw,QuadSolver.rotY(0.134*curve-0.105*side)*QuadSolver.rotX(-0.287),crouch)
            let target=toe-planted*(bones[paw].tail-bones[paw].head)
            // The elbow outside the bend has further to travel. Let it
            // slide outward as the rib cage comes to rest between the paws.
            let opening=max(0,-side*curve)*(cat ? 0.093:0.468)
            let pole=V(side*(0.271+opening)*crouch,-0.062,-1)
            let ik=QuadSolver.solve2BoneIK(root:q.tip[j],target:target,l1:bones[j+1].length,
                                          l2:bones[j+2].length,pole:pole)
            axis(j+1,q.tip[j],ik.mid,lateral)
            axis(j+2,ik.mid,ik.end,lateral)
            aim(paw,ik.end,planted)

            let k=side>0 ? 16:20
            let root=q.pos[0]+q.rot[0]*(bones[k].head-bones[0].head)
            let forward=QuadSolver.rotY(-0.45*curve+0.067*side)
            let d=forward*east
            let reach=V(side*(cat ? 0.117:0.14)+0.01*curve,rig.sole(slot+2,0),-0.071)
            let hind=first.tip[k+3]+(reach-first.tip[k+3])*lie
            let pad=turn(k+3,forward,lie)
            let ankle=hind-pad*(bones[k+3].tail-bones[k+3].head)
            let metatarsal=turn(k+2,forward*QuadSolver.rotX(-1.305),lie)
            let hock=ankle-metatarsal*(bones[k+2].tail-bones[k+2].head)
            let along=forward*V(0.34*side*lie,0,1)
            let leg=QuadSolver.solve2BoneIK(root:root,target:hock,l1:bones[k].length,
                                           l2:bones[k+1].length,pole:along)
            axis(k,root,leg.mid,d)
            axis(k+1,leg.mid,leg.end,d)
            aim(k+2,leg.end,metatarsal)
            aim(k+3,q.tip[k+2],pad)
        }

        // The same four tail lengths follow the outside of the haunch,
        // with the last two links arriving slightly after the first.
        var base=q.pos[0]+q.rot[0]*(bones[24].head-bones[0].head)
        for j in 24...27 {
            let k=j-24
            let weight=smooth(0.076+Float(k)*0.071,0.725+Float(k)*0.091,s)
            let loose:Float=[2.325,1.508,0.375,-0.196][k]
            let close:Float=cat ? [2.10,1.143,0.089,-0.173][k]:[2.235,1.302,0.306,-0.182][k]
            let angle=loose+(close-loose)*down
            let sweep=angle+0.065*sin(1.44*time+Float(k))*(1-down)
            let tangent=dir(handed*sweep)
            let drop:Float=[-0.608,-0.51,-0.13,0.084][k]+(k<2 ? fold*3.74:0)
            let pivot=QuadSolver.boneRotation(bones[j].dir,tangent+up*drop,east,cross(up,tangent))
            aim(j,base,turn(j,pivot,weight))
            base=q.tip[j]
        }
        for j in bones.indices {
            let p=bones[j].head
            let root=(j==6 || j==7) ? bones[5].head+skull.local(p-bones[5].head):p
            q.off[j]=q.pos[j]-q.rot[j]*root
        }
    }
}
