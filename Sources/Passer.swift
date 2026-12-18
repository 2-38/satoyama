import Foundation
import simd

// Passer montanus. In bird coordinates +z points toward the beak, y is up.
// Cross sections of the breast, nape and crown share vertices, including when
// the neck turns. The reference profile below is in millimetres. It is an
// artistic reconstruction, not a scan. Bill and wing limits use BirdForm.
private struct SparrowCoat {
    struct Point {
        let p, n: V
        let adult, young: V
        let neck: Float
    }
    var points = [Point]()
    var triangles = [UInt32]()
    static let near = SparrowCoat(64, 3)
    static let far = SparrowCoat(16, 1)

    // Height, half-width, back and front along the body axis. The lower
    // feathers wrap over the thighs. The face sits slightly ahead of the bib.
    static let profile: [F] = [
        F(-21.6,0.20,0.1,0.5), F(-20.8,5.8,-8,10),
        F(-18.1,11.6,-15,19), F(-13.5,15.6,-21.4,26.8),
        F(-7.5,18.6,-27.1,32.1), F(-1,19.9,-30.8,36.1),
        F(4,19.7,-29.4,38.7), F(8,18.9,-23,40.1),
        F(12,17.8,-15,41), F(15.3,17.1,-6,42.4),
        F(18,16.6,3.3,44.5), F(20.4,16,10,46),
        F(23,15.6,13.6,46.6), F(26,15.1,15.2,46.5),
        F(29,13.9,16.5,45.3), F(32,12.1,18.4,42.9),
        F(34.7,9,21.2,39.8), F(36.6,5.2,25.4,35.9),
        F(37.4,0.2,30.3,30.7)
    ]

    // A single colour field follows the surface. The black mark on the
    // cheek and the strip between eye and bill stay separate on a turn.
    static func paint(_ p:V, _ juvenile:Bool) -> V {
        let x=abs(p.x), y=p.y, z=p.z
        let rust=rgb(juvenile ? 0x98785d:0x835239)
        let brown=rgb(0x876045), ink=rgb(juvenile ? 0x4a3932:0x211c1a)
        let cream=rgb(juvenile ? 0xd2c7af:0xf3e8d7)
        let buff=rgb(0xb19b82)
        func blend(_ a:V,_ b:V,_ u:Float) -> V { a+(b-a)*u }
        let fibre=sin(x*2.31+z*0.45+sin(y*0.61))*cos(y*2.63-z*0.21)
        let n=y+0.43*fibre
        var c=blend(rgb(0xd5ccbb),buff,smooth(4,19,x)*0.92)
        if z < 20 {
            let back=smooth(-4,8,n-0.22*z)*(1-smooth(3,13,z))
            let streak=abs(sin(x*0.63-z*0.085+0.22*fibre))
            let shade=blend(rgb(0x4f3928),brown,smooth(0.1,0.66,streak))
            c=blend(c,shade,back)
        }
        let collar=smooth(5,11,n)*smooth(3,22,z)
        c=blend(c,cream,collar)
        let crown=smooth(13,16,n)*(1-smooth(19,32,z))
        let hood=smooth(19.8,23.3,n-0.085*(z-32))
        c=blend(c,rust,max(crown,hood))
        let eyeBand=smooth(32,38,z)*(1-smooth(1.1,3.6,abs(n-23.1+0.18*(z-39))))
        let bib=smooth(38,42.7,z+0.065*(n-12))*(1-smooth(20.3,24,n))
        let under=(1-smooth(5.4,8.7,x))*smooth(30,37,z)*smooth(0,8,n)*(1-smooth(17.5,21,n))
        c=blend(c,ink,max(under,max(eyeBand,bib)))
        let dz=(z-29.1)*0.207, dy=(n-16.3+0.097*(z-29))*0.297
        let spot=(dz*dz+dy*dy)*(juvenile ? 1.65:1)
        let cheek=(1-smooth(0.64,1.45,spot))*smooth(7,13,x)
        c=blend(c,ink,cheek*(juvenile ? 0.69:1))
        if juvenile {c=blend(c,buff,0.10)}
        return c*(1+0.037*fibre)
    }

    init(_ sides:Int, _ steps:Int) {
        let rows=Self.profile
        let rings=(rows.count-1)*steps+1
        var surface=[V]()
        for row in 0..<rings {
            let k=min(rows.count-2,row/steps)
            let u=Float(row-k*steps)/Float(steps)
            let a=rows[max(0,k-1)],b=rows[k],c=rows[k+1],d=rows[min(rows.count-1,k+2)]
            let tangent=(c-a)*0.5
            let offset=c-b
            let end=(d-b)*0.5
            let profile=b+tangent*u+(offset*3-tangent*2-end)*(u*u)+(tangent+end-offset*2)*(u*u*u)
            for j in 0..<sides {
                let angle=tau*Float(j)/Float(sides)
                let z=profile.z+(profile.w-profile.z)*(cos(angle)*0.5+0.5)
                surface.append(V(profile.y*sin(angle),profile.x,z))
            }
        }
        for row in 0..<rings {
            for j in 0..<sides {
                let index=row*sides+j
                let left=row*sides+(j+sides-1)%sides
                let right=row*sides+(j+1)%sides
                let below=max(row-1,0)*sides+j, above=min(rings-1,row+1)*sides+j
                let p=surface[index]
                let n=normalize(cross(surface[right]-surface[left],surface[above]-surface[below]))
                let w=smooth(-3,17,p.y*0.74+p.z*0.34)
                points.append(Point(p:p*0.001,n:n,adult:Self.paint(p,false),young:Self.paint(p,true),neck:w))
                if row<rings-1 {
                    let l=UInt32(index), h=UInt32(right), k=UInt32(sides)
                    triangles += [l,h,h+k,l,h+k,l+k]
                }
            }
        }
    }
}

extension Mesh {
    /// Bird coordinates stay local until the final size and bank transform.
    /// Only the reference mesh is cached. The head, wings and legs still
    /// follow the individual whose simulation is being drawn.
    func treeSparrow(_ t:Float,_ lift:Float,_ flying:Bool,_ peck:Bool,_ flight:SparrowFlight?,
                     age:Float=1, phase:Float=0, near:Bool=true, size:Float=1, pace:Float=0, groundHop:Bool=false,
                     nestRole:Int=0, nestlingAge:Float=1, gape:Float=0, feedLean:Float=0, carryPhase:Float=0) {
        if nestRole == SparrowNestRole.nestling.rawValue && nestlingAge < 0.70 {
            sparrowNestling(t, age: nestlingAge, gape: gape, phase: phase, near: near, size: size)
            return
        }
        let bird=FieldBird.sparrow
        let f=bird.form
        let open=flight?.spread ?? (flying ? 1:0)
        let height=flight?.height ?? (flying ? 1:0)
        let onEave = [SparrowNestRole.nestling.rawValue, SparrowNestRole.weaveNest.rawValue,
                      SparrowNestRole.incubate.rawValue, SparrowNestRole.feedChick.rawValue,
                      SparrowNestRole.guardPerch.rawValue].contains(nestRole)
        let incubating = nestRole == SparrowNestRole.incubate.rawValue
        let cupNestling = nestRole == SparrowNestRole.nestling.rawValue
        let tuck=smooth(0.01,0.29,height)*smooth(0.25,1,open)
        let roost = !onEave && height>1.95 && open<0.1

        // Two-footed ground hopping and landing cushion (active in live/world rendering;
        // disabled during static/feeding reference geometry tests where groundHop == false && pace == 0).
        let gk = (groundHop || pace > 0.02 || (flight != nil && abs(flight!.vertical) > 0.05))
            ? (flight ?? SparrowFlight(height: height, spread: open))
                .groundKinematics(pace: pace, foraging: groundHop && peck && !flying, time: t, phase: phase)
            : (hopLift: Float(0), hopForward: Float(0), crouch: Float(0), pitch: Float(0), legTuck: Float(0), landingReach: Float(0))
        let hopLift = gk.hopLift
        let hopForward = gk.hopForward
        let totalCrouch = gk.crouch
        let hopPitch = gk.pitch
        let hopLegTuck = gk.legTuck
        let landingReach = gk.landingReach
        let hopping = smooth(0.001, 0.008, hopLift + hopLegTuck * 0.02 + totalCrouch * 0.01)
        let isFeedingParent = nestRole == SparrowNestRole.feedChick.rawValue
        let deliver: Float = isFeedingParent
            ? smooth(0.34, 0.56, carryPhase) * (1 - smooth(0.62, 0.84, carryPhase))
            : 0
        let feedAimLock: Float = max(sat(feedLean) * 0.85, max(deliver * 0.96, cupNestling ? sat(gape) * 0.92 : 0))
        let bobDamp: Float = 1 - max(deliver * 0.88, cupNestling ? sat(gape) * 0.78 : 0)
        let dip:Float=peck ? pow(max(0,sin(11.4*t+phase)),4)*(1-open)*(1-hopping):0
        let look=sin(2.7*t+phase)+0.48*sin(4.8*t+phase*0.38)
        let turn=tanh(look*1.62)*(1-open)*(1-dip)*(1-feedAimLock)*(roost ? 0.46:0.31)
        let nod=sin(4.2*t+phase)*0.055*(1-open)*bobDamp+open*0.082+feedLean*0.01-(cupNestling ? gape*0.24:0)
        let pitch=simd_quatf(angle:nod,axis:east)
        let swivel=simd_quatf(angle:turn,axis:up)
        let neck=simd_float3x3(swivel*pitch)
        let anchor=V(0,0.015,0.024)
        let shift=V(0,-0.0075*open,0)
        func tip(_ p:V)->V { anchor+neck*(p-anchor)+shift }

        let from=v.count
        let coat=near ? SparrowCoat.near:SparrowCoat.far
        let maturity=smooth(0,0.92,age)
        let k=start
        for q in coat.points {
            let n=q.n+(neck*q.n-q.n)*q.neck
            let p=q.p+(tip(q.p)-q.p)*q.neck
            add(p,normalize(n),q.young+(q.adult-q.young)*maturity,35,(q.p.z+abs(q.p.x)*0.35)*1000,q.p.y*1000)
        }
        i.reserveCapacity(i.count+coat.triangles.count)
        let downStart=i.count
        for index in coat.triangles {i.append(k+index)}
        if near {pelt(downStart,"sparrow",0.147*size)}

        let billLength=((f.naresMM ?? 0)*0.58+f.culmenMM*0.42)*0.001
        let tail=f.tailMM*0.001
        let trunk=f.lengthMM*0.001-tail-billLength
        let forehead=trunk*0.62
        let back=rgb(0x876044)
        let skin=rgb(0xba7b60)
        let black=rgb(0x141313)
        let warm=rgb(0x563529)
        let depth=f.billDepthMM*0.0005,width=f.billWidthMM*0.0005
        let point=forehead+billLength
        // Upper and lower mandibles meet at the gape. The tapered ridge
        // projects beyond the mask rather than ending inside it.
        let root=point-f.culmenMM*0.001-0.0026
        let parts:[Float]=[0,0.22,0.56,0.87,1]
        let top:[Float]=[0.91,1.14,0.74,0.26,0.04]
        let bottom:[Float]=[0.87,0.86,0.60,0.25,0.035]
        let chord:[Float]=[1.02,1.0,0.63,0.28,0.032]
        let segments=near ? 32:8
        let billGape: Float = nestRole == SparrowNestRole.feedChick.rawValue ? min(gape, 0.20) : gape
        let startBill=start
        for row in parts.indices {
            let u=parts[row]
            let y:Float=0.0207-0.00155*u
            let z=root+(point-root)*u
            for j in 0..<segments {
                let a=tau*Float(j)/Float(segments)
                let slope:Float=sin(a)
                let h=slope>0 ? top[row]:bottom[row]
                let jawLift:Float = billGape > 0.01 ? (slope > 0 ? 1 : -1) * billGape * (point - root) * u * (slope > 0 ? (cupNestling ? 0.32 : 0.22) : (cupNestling ? 0.38 : 0.26)) : 0
                let p=V(width*cos(a)*chord[row],y+depth*h*slope+jawLift,z)
                let n=normalize(V(cos(a),slope,0.14+u*0.16))
                var ink=slope > 0 ? rgb(0x3c3635):rgb(0x211c1b)
                if abs(slope)<0.05 {ink=black}
                if row<2 {ink+=(rgb(0xc78b49)-ink)*pow(1-maturity,2)}
                add(tip(p),neck*n,ink,0)
                if row>0 {
                    let splitsGape = billGape > 0.05 && (j == 0 || j == segments - 1 || j == segments / 2 - 1 || j == segments / 2)
                    if !splitsGape {
                        let index=startBill+UInt32((row-1)*segments)
                        let r=index+UInt32(j),h=index+UInt32((j+1)%segments)
                        face(r,h,h+UInt32(segments),r+UInt32(segments))
                    }
                }
            }
        }
        // Bright yellow gape flanges (黄色い口角) on late nestlings and fresh fledglings.
        if age < 0.16 && (onEave || nestRole == SparrowNestRole.fledging.rawValue || nestRole == SparrowNestRole.fledgling.rawValue) {
            let yellow = rgb(0xf5d43a)
            for s: Float in [-1, 1] {
                let corner = tip(V(s * width * 1.06, 0.0202, root + 0.0012))
                let lipU = tip(V(s * width * 0.78, 0.0204 + (cupNestling ? gape * 0.0018 : 0), root + (point - root) * 0.48))
                let lipL = tip(V(s * width * 0.78, 0.0198 - (cupNestling ? gape * 0.0022 : 0), root + (point - root) * 0.48))
                oval(corner, V(0.00145, 0.00150, 0.00185), yellow, 0, near ? 12 : 6)
                rod(corner, lipU, 0.00105, 0.00042, yellow, 0, near ? 8 : 5)
                rod(corner, lipL, 0.00105, 0.00042, yellow, 0, near ? 8 : 5)
            }
            if gape > 0.12 {
                oval(tip(V(0, 0.0200, root + 0.0024)), V(width * 0.85, depth * 0.95 * gape, 0.0030), rgb(0xc94a44), 0, near ? 10 : 6)
            }
        }
        // Carried nest material (straw) or chick food (green larva) pinched inside articulated beak.
        let carry: SparrowCarryKind =
            (nestRole == SparrowNestRole.carryStraw.rawValue || (nestRole == SparrowNestRole.weaveNest.rawValue && carryPhase < 0.72)) ? .straw :
            (nestRole == SparrowNestRole.carryFood.rawValue || (nestRole == SparrowNestRole.feedChick.rawValue && carryPhase < 0.62)) ? .larva : .none
        if carry != .none {
            let carryPinch = carry == .larva
                ? V(0, 0.0196 + 0.0004 * deliver, point - 0.0034 + 0.0025 * deliver)
                : V(0, 0.0196, point - 0.0034)
            sparrowBillCarry(kind: carry, pinch: carryPinch, tip: tip, neck: neck, t: t, phase: phase, near: near)
        }

        for sign:Float in [-1,1] {
            let side=east*sign
            let normal=normalize(V(sign,0.14,0.37))
            let socket=V(sign*0.01395,0.02415,0.03685)
            let eye=tip(socket)
            let out=neck*normal
            if near {
                birdEye(eye-out*0.00013,out,neck*up,0.00223,rgb(0x694329),warm)
            } else {oval(eye,V(repeating:0.0026),black,0,6)}
            let h=trunk*0.239
            let shoulder=side*h*0.68+up*h*0.46+south*trunk*0.21
            let base=V(sign*0.0048,0.00045,-trunk*0.38)
            // Overlap at the midline, spread outwards for stability in flight.
            let count=near ? 6:4
            for j in 0..<count {
                let u=Float(j)/Float(count-1)
                let root=base+side*(u-0.55)*0.008
                let flare=sign*u*(0.005+open*0.017)
                let tip=root+V(flare,0.0016-0.0027*u,-tail+u*0.002)
                let w=side*((near ? 0.0028:0.0047)*(1+1.15*open))
                let c=back*(0.52+0.062*Float(j%3))
                vane(root,tip,w,up,up*0.00091,c,rgb(0x926644),0.18,near)
            }
            sparrowWing(shoulder,side,h,trunk,(f.spanMM ?? 230)*0.0005,open,lift,back,near)
        }

        // Feeding, ground-hop launch/arc, and landing cushion hinge & translate the trunk
        // while keeping planted toes locked on the ground via analytical 2-bone leg IK.
        let feedReach: Float = (0.0012 + max(0, 1.03 - size) * 0.042) * deliver
        let feedLift: Float = (0.0004 + max(0, 1.02 - size) * 0.032) * deliver
        let bodyAngle:Float=0.971*dip+hopPitch+0.02*feedLean-(incubating ? 0.08:0)-(cupNestling ? 0.04:0)
        let bodyY:Float = -0.0066*dip - 0.0068*totalCrouch + hopLift + 0.0045*feedLean + feedLift - (incubating ? 0.015:0) - (cupNestling ? 0.017:0)
        let shiftBody = V(0, bodyY, hopForward + 0.006*feedLean + feedReach + (cupNestling ? (-0.029 + 0.0065*gape):0))
        let pivot=simd_float3x3(simd_quatf(angle:bodyAngle,axis:east))
        if abs(bodyAngle)>1e-4 || length_squared(shiftBody)>1e-10 {
            for j in from..<v.count {
                let q=v[j].p.xyz-base, n=v[j].n.xyz
                let p=pivot*V(dot(q,right),q.y,dot(q,forward))+shiftBody
                let u=pivot*V(dot(n,right),n.y,dot(n,forward))
                v[j].p=F(base+rotate(p),v[j].p.w)
                v[j].n=F(rotate(u),v[j].n.w)
            }
        }
        let effectiveTuck = (incubating || cupNestling) ? 1 : max(0, tuck - landingReach * 0.55)
        if effectiveTuck>=0.996 {return}

        // 3-Segment Avian Legs (hip -> femur -> knee -> tibiotarsus -> ankle -> tarsometatarsus -> 4 toes)
        // solved with exact bone-length-preserving analytical 2-bone IK.
        let legSpec=AvianLegSpec(
            femur:0.0115,
            tibiotarsus:0.0195,
            tarsometatarsus:f.tarsusMM*0.001,
            toeInner:0.0093,
            toeMiddle:0.0124,
            toeOuter:0.0093,
            hallux:0.0076,
            toeSpread:0.48,
            tuckStyle:.tuckUnder
        )
        for sign:Float in [-1,1] {
            let x=0.0083*sign
            let slope=roost ? x*right.z*(base.z<0 ? 0.1474:-0.1474):0
            let hopFootLift = hopLift + hopLegTuck * 0.011
            let footY = -bird.height + 0.00035 + slope + effectiveTuck*0.027 + hopFootLift - landingReach*0.008
            let footZ = 0.002*sign + hopForward - 0.021*effectiveTuck - hopLegTuck*0.007 + landingReach*0.010
            let footTarget=V(x, footY, footZ)
            let hip=pivot*V(x*0.83,-0.0103,0.003)+shiftBody
            let femurPitch:Float = 0.54 + 0.36*dip + 0.42*totalCrouch - 0.20*landingReach
            let leg=legSpec.solve(
                side:sign, hip:hip, footTarget:footTarget,
                tuck:effectiveTuck,
                toeCurl:hopLegTuck*0.75,
                gripCurl:roost ? 0.85 : 0,
                femurAngle:femurPitch,
                clawScale:near ? 0.16 : 0
            )
            drawAvianLeg(
                leg,
                hipRadius:0.0024, kneeRadius:0.0020, ankleRadius:0.00126,
                footRadius:0.00093, toeRadius:0.00080,
                legColor:skin, toeColor:skin, clawColor:rgb(0x68422c),
                thighColor:near ? rgb(0xb6a592) : nil,
                thighSize:near ? V(0.0045,0.0072,0.0053) : nil,
                material:0, segments:near ? 11 : 6
            )
            if near {
                for j in 1...14 {
                    let p=leg.foot+(leg.ankle-leg.foot)*(Float(j)/15)
                    let r=0.00097+Float(j)*0.000022
                    rod(p,p+(leg.ankle-leg.foot)*0.016,r,r*1.043,skin*1.1,0,11)
                }
            }
        }
    }
}
