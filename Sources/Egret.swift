import Foundation
import simd

// Body axis +Z. The two breast curves, keel, wing coverts and long
// scapulars use metres in an adult's local coordinates. The cached
// assemblies are immutable. The neck, leg joints and toes pose per bird.
private enum Egret {
    static let cover=mantle(2),middle=mantle(1),distant=mantle(0)
    static let face=head(2),side=head(1),dot=head(0)
    static func mantle(_ level:Int)->Mesh {
        let m=Mesh()
        let sides=[12,28,52][level],rows=[10,23,43][level]
        func contour(_ t:Float,_ a:Float)->V {
            let bottom:Float=sin(a)<0 ? 1.08:0.92
            let f=sqrt(max(0.00004,1-t*t))*(1+0.23*t)
            return V(0.102*cos(a)*f,0.483-0.023*t+0.126*bottom*sin(a)*f,0.239*t-0.012)
        }
        for row in 0...rows {
            let t=Float(row)*2/Float(rows)-1
            for j in 0..<sides {
                let a=Float(j)*tau/Float(sides)
                let p=contour(t,a),left=contour(t,a-0.01),right=contour(t,a+0.01)
                let along=contour(min(1,t+0.01),a)-contour(max(-1,t-0.01),a)
                let n=normalize(cross(right-left,along))
                let k=m.start
                let shade=0.79+0.18*smooth(0.326,0.51,p.y)
                m.add(p,n,rgb(0xe5ecec)*shade,35,p.z*1000,p.y*1000)
                if row>0 {
                    let next=k+1-UInt32(j==sides-1 ? sides:0)
                    m.face(k-UInt32(sides),next-UInt32(sides),next,k)
                }
            }
        }
        var rng=RNG(seed:3115)
        let white=rgb(0xe6ebeb)
        let primaries=[4,7,12][level]
        // Vane laterality and curvature come from the normal of the
        // supporting surface. Each tip remains free of the row below it.
        for s:Float in [-1,1] {
            for j in 0..<primaries {
                let u=Float(j)/Float(primaries-1)
                let a=V(s*(0.064+0.041*u),0.45+0.061*u,0.003-0.12*u)
                let b=V(s*(0.014+0.042*u),0.422+0.078*u,-0.291-0.087*u)
                m.vane(a,b,V(s*0.91,0.33,0),0.021,0.018,white*rng.r(0.79,0.91),level,rng.r())
            }
            let layers=[1,3,7][level],coverts=[6,12,21][level]
            for row in 0..<layers {
                let v=Float(row)/Float(layers)
                for j in 0..<coverts {
                    let u=(Float(j)+0.42*Float(row%2)+rng.r(-0.21,0.21))/Float(coverts)
                    let a=(s>0 ? 0:Float.pi)+s*(-0.83+2.45*u)
                    let start=0.643-1.40*v+0.089*sin(7*u+v)+rng.r(-0.042,0.042)
                    let n=normalize(V(cos(a),sin(a),start*0.24))
                    var root=contour(start,a)
                    root+=n*(0.002+0.005*v)
                    var tip=contour(max(-0.975,start-rng.r(0.48,0.61)),a+0.061*s)
                    tip.z=min(root.z-rng.r(0.12,0.144),tip.z)
                    tip.y-=0.02*(1-u)+rng.r(0,0.009)
                    tip+=n*(0.006+0.012*v)
                    let reach:Float=[0.046,0.025,0.0172][level]*rng.r(0.84,1.17)
                    let tint=white*rng.r(0.924,1.00)*(0.907+0.092*u)
                    m.vane(root,tip,n,reach,0.008,tint,level,rng.r())
                }
            }
            let feathers=[3,7,16][level]
            for j in 0..<feathers {
                let u=Float(j)/Float(feathers)
                let a=V(s*(0.016+0.076*u),0.573-0.046*u,0.096-0.07*u)
                let b=V(s*(0.02+0.073*u),0.542-0.108*u,-0.301+0.082*u+rng.r(-0.025,0.033))
                let n=normalize(V(s*u,1-u,0))
                m.vane(a,b,n,level==2 ? 0.0135:0.022,0.051-0.036*u,white*rng.r(0.953,1.02),level,rng.r())
            }
        }
        if level>0 {
            let count=level==2 ? 25:9
            for j in 0..<count {
                let u=2*Float(j)/Float(count-1)-1
                let p=V(u*0.048,0.543,0.212-0.018*abs(u))
                let b=V(u*0.076,0.322+0.039*abs(u)+rng.r(-0.024,0.037),0.185-0.058*abs(u))
                m.vane(p,b,V(u*0.48,0,1),rng.r(0.004,0.009),0.026,white*rng.r(0.9,1.03),level,rng.r())
            }
        }
        return m
    }
    static func head(_ level:Int)->Mesh {
        let m=Mesh(),white=rgb(0xecf0ed)
        let ring=[10,18,32][level]
        m.oval(.zero,V(0.043,0.052,0.071),white,9,ring)
        m.oval(V(0,0.005,0.041),V(0.035,0.029,0.051),white*0.941,9,ring)
        for j in m.v.indices {
            let p=m.v[j].p
            m.v[j].n.w=35
            m.v[j].p.w=p.z*1000+abs(p.x)*140
            m.v[j].c.w=p.y*1000
        }
        let count=[6,12,24][level]
        for s:Float in [-1,1] {
            let n=normalize(V(s,0.1,0.24))
            let socket=V(s*0.037,0.005,0.037)
            let gold=rgb(0xd9bb51)
            let lore=rgb(0xb8b65d)
            // Featherless skin between the eye and the bill follows the
            // tapered cheek, recessed a little behind the orbit.
            let a=socket+V(-s*0.0061,0,0.005)
            let b=V(s*0.019,-0.004,0.089)
            let rows=level==2 ? 13:5
            for row in 0...rows {
                let u=Float(row)/Float(rows)
                let o=a+(b-a)*u+east*(s*(0.0015+0.0031*sin(.pi*u)))
                for j in 0...8 {
                    let f=Float(j)/4-1
                    let h=0.0145-0.0081*u
                    let p=o+up*(h*f)+east*(s*(0.0036-0.0041*f*f))
                    let k=m.start
                    let direction=normalize(V(s,f*0.54,0.23+u*0.31))
                    m.add(p,direction,lore*(0.94+0.072*f-0.13*u),22)
                    if row>0 && j>0 {m.face(k-10,k-9,k,k-1)}
                }
            }
            if level>0 {
                m.birdEye(socket+n*0.00052,n,up,0.0098,gold,rgb(0x877438))
                m.rod(V(s*0.038,-0.008,0.046),V(s*0.016,-0.010,0.101),0.0019,0.001,rgb(0x796331),9,7)
                m.oval(V(s*0.014,0.003,0.102),V(0.0014,0.002,0.008),rgb(0x603e20),22,10)
            } else {m.oval(socket,V(repeating:0.0103),rgb(0x342f13),22,9)}
        }
        // Paired mandibles. The upper blade overlaps the lower at the base.
        for upper in [false,true] {
            let top=upper ? rgb(0xe29e23):rgb(0xeeb841)
            let rows=level==2 ? 19:8
            for i in 0...rows {
                let t=Float(i)/Float(rows)
                let w=pow(1.014-t,0.79)
                for j in 0..<count {
                    let a=Float(j)*tau/Float(count)
                    let r:Float=upper ? 0.019:0.013
                    let y=upper ? max(-0.06,sin(a)):min(0.06,sin(a))
                    let p=V(cos(a)*0.026*w,-0.009-0.004*t+((upper ? 0.001:-0.001)+r*y)*w,0.042+0.216*t)
                    let n=normalize(V(cos(a),sin(a),0.103))
                    let k=m.start
                    let color=top*(0.78+0.24*w)*(abs(y)<0.08 ? 0.42:1)
                    m.add(p,n,color,22)
                    if i>0 {
                        let e=k+1-UInt32(j==count-1 ? count:0),d=UInt32(count)
                        m.face(k-d,e-d,e,k)
                    }
                }
            }
        }
        if level>0 {
            for j in -5...5 {
                let x=Float(j)/5
                m.vane(V(x*0.019,0.041,0),V(x*0.027,0.002-x*0.004,-0.099+0.026*abs(x)),up,
                       0.0073,0.012,white,level,abs(x))
            }
        }
        return m
    }
}
extension Mesh {
    // Blended annuli close the socket against the skin. A shared polar
    // coordinate drives the iris and the reflection on the cornea.
    func birdEye(_ c:V,_ forward:V,_ vertical:V,_ radius:Float,_ iris:V,_ lid:V) {
        let out=normalize(forward)
        let side=normalize(cross(vertical,out))
        let top=cross(out,side)
        let profile:[P]=[P(0,0.571),P(0.22,0.56),P(0.49,0.521),P(0.72,0.441),P(0.86,0.369),
                         P(0.967,0.262),P(1,0.22),P(1.014,0.294),P(1.064,0.326),P(1.137,0.32),
                         P(1.24,0.236),P(1.35,0.12),P(1.45,-0.29),P(1.52,-0.86)]
        let sides=44
        for j in profile.indices {
            let r=profile[j]
            let d=profile[min(profile.count-1,j+1)]-profile[max(0,j-1)]
            for k in 0..<sides {
                let angle=Float(k)*tau/Float(sides)
                let x=cos(angle),y=sin(angle)
                let v=side*x+top*(y*0.974)
                let p=c+radius*(r.x*v+r.y*out)
                let n=normalize(out*d.x-v*d.y)
                let i=start
                let shade=j<7 ? iris:lid*(0.76+0.22*y)
                add(p,n,shade,55,x*r.x,y*r.x)
                if j>0 {
                    let next=i+1-UInt32(k==sides-1 ? sides:0),w=UInt32(sides)
                    face(i-w,i,next,next-w)
                }
            }
        }
    }
    // Curved rachis and asymmetric vane. q.x is signed across the shaft,
    // q.y along it. The material adds smaller barbs in this local frame.
    func vane(_ a:V,_ b:V,_ normal:V,_ halfWidth:Float,_ bow:Float,_ color:V,_ level:Int,_ variation:Float) {
        let n=normalize(normal)
        let axis=normalize(b-a)
        let side=cross(axis,n)
        if length_squared(side)<0.00001 {return}
        let across=normalize(side)
        let spines=[3,7,15][level],sides=[2,4,8][level]
        let step=UInt32(sides+1)
        for row in 0...spines {
            let u=Float(row)/Float(spines)
            let radius=halfWidth*(0.33+0.67*sin(u*2.41))*(1-0.975*smooth(0.75+0.141*variation,1,u))
            let core=a+(b-a)*u+n*(bow*4*u*(1-u))+across*(radius*(variation-0.5)*u)
            for j in 0...sides {
                let x=Float(j)*2/Float(sides)-1
                let w=radius*x*(x<0 ? 0.78:1.08)
                let split=0.104*sin(variation*157+u*36)*pow(abs(x),7)
                let p=core+across*(w*(1+split))-axis*abs(w)*0.49-n*(0.197*radius*x*x)
                let k=start, tint=color*(0.79+0.21*smooth(0,0.58,u))
                let normal=normalize(n+across*(x*0.24)+axis*((8*u-4)*bow/length(b-a)))
                add(p,normal,tint,36,x,u)
                if row>0 && j>0 {face(k-1-step,k-1,k,k-step)}
            }
        }
    }
    func attach(_ m:Mesh,_ position:V,_ size:Float,_ basis:simd_float3x3=matrix_identity_float3x3) {
        let from=start
        v.reserveCapacity(v.count+m.v.count)
        i.reserveCapacity(i.count+m.i.count)
        for a in m.v {
            add(position+basis*a.p.xyz*size,basis*a.n.xyz,a.c.xyz,a.n.w,a.p.w,a.c.w)
        }
        for index in m.i {i.append(index+from)}
    }
    func heron(_ a:Critter,_ k:Float,_ t:Float,_ range:Float,_ tick:Int) {
        let close=range<3.4*k
        let mid=range<10*k
        let white=rgb(0xe4ebec), plume=rgb(0xd7e0dc), shade=rgb(0xc8d2ce), legs=rgb(0x393831)
        let pulse=sin(t*2.4+Float(a.id))

        // Smooth spring-damped hunting/coiling/strike/swallow state from AvianSkeleton.
        let distGoal=distance(a.p,a.goal)
        let motion=(poseHistory?.birds ?? AvianMotion()).heronMotion(
            id:a.id,state:a.state,target:a.target,nextTick:a.next,
            distanceToGoal:distGoal,pace:a.pace,t:t,tick:tick
        )
        let coil=motion.coil, strike=motion.strike, wingOpen=motion.wing, swallow=motion.swallow
        let resting=a.state=="休息"

        // Stealthy asymmetric wading gait (66% stance / 34% swing with toe curl).
        let walkAmp=smooth(0.05,0.45,a.pace)*(1-strike*0.85)*(resting ? 0:1)
        let leftGait=avianStealthGait(phase:a.phase,amp:walkAmp,stride:0.22*k,liftHeight:0.089*k)
        let rightGait=avianStealthGait(phase:a.phase + .pi,amp:walkAmp,stride:0.22*k,liftHeight:0.089*k)

        // Lateral weight shift, hunting crouch & lunge pitch driven around Egret mantle pivot (y=0.483).
        let weightShift=(rightGait.stance-leftGait.stance)*0.014*k*walkAmp
        let strideBounce=(leftGait.lift+rightGait.lift)*0.068
        let crouch=coil*0.036*k+strike*0.072*k+(resting ? 0.018*k:0)
        let bodyPitch:Float=0.14*coil+0.32*strike+0.03*sin(a.phase*2)*walkAmp
        let bodyRot=simd_float3x3(simd_quatf(angle:bodyPitch,axis:east))
        let pivot=V(0,0.483,0)*k
        let bodyShift=V(weightShift,pulse*0.0023*k+strideBounce-crouch,strike*0.052*k-coil*0.016*k)
        let bodyOrigin=pivot+bodyShift-bodyRot*pivot
        func bodyPt(_ local:V)->V { pivot+bodyShift+bodyRot*(local*k) }

        // 1. Cached Egret feathered mantle (body contour, primaries, layered coverts, scapular plumes).
        attach(close ? Egret.cover:mid ? Egret.middle:Egret.distant,bodyOrigin,k,bodyRot)

        // 2. 3-segment wading legs solved with exact analytical 2-bone IK + tarsus scales + 4 toes.
        let legSpec=AvianLegSpec(
            femur:0.088*k,
            tibiotarsus:0.236*k,
            tarsometatarsus:0.226*k,
            toeInner:0.068*k,
            toeMiddle:0.096*k,
            toeOuter:0.070*k,
            hallux:0.049*k,
            toeSpread:0.44,
            tuckStyle:.trailBack
        )
        let segments=close ? 13:7
        var toes=[V]()
        for sign:Float in [-1,1] {
            let g=sign<0 ? leftGait:rightGait
            let hip=bodyPt(V(0.046*sign,-0.071,0.020))
            let restLift:Float=(resting && sign>0) ? 0.11*k:0
            let footTarget=V(0.042*sign*k+weightShift*0.12,
                             0.007*k+g.lift+restLift,
                             g.footZ+0.018*sign*k-(resting && sign>0 ? 0.03*k:0))
            let femurPitch:Float=0.58+0.16*coil+0.20*strike-0.14*(g.footZ/max(0.05,0.22*k))
            let leg=legSpec.solve(
                side:sign,hip:hip,footTarget:footTarget,
                tuck:0,toeCurl:max(g.toeCurl,resting && sign>0 ? 0.75:0),
                gripCurl:0,femurAngle:femurPitch,clawScale:mid ? 0.21:0
            )
            // Feathered upper thigh -> tibiotarsus -> ankle joint -> scaled tarsometatarsus.
            rod(leg.hip,leg.knee,0.028*k,0.017*k,white*0.87,9,segments)
            rod(leg.knee,leg.ankle,0.014*k,0.008*k,legs*1.13,9,segments)
            rod(leg.ankle,leg.foot,0.0077*k,0.006*k,legs,9,segments)
            oval(leg.ankle,V(0.009,0.014,0.012)*k,legs,9,close ? 15:7)
            if mid {
                if close {
                    let tarsus=leg.ankle-leg.foot
                    for j in 1...27 {
                        let u=Float(j)/29
                        let q=leg.foot+tarsus*u
                        let r=(0.006+0.002*u)*k
                        rod(q,q+tarsus*0.009,r,r*1.07,legs*1.21,9,10)
                    }
                }
                for toe in leg.toes {
                    rod(leg.foot,toe.mid,0.0048*k,0.0036*k,legs,9,segments)
                    rod(toe.mid,toe.tip,0.0038*k,0.0021*k,legs*1.17,9,segments)
                    if let claw=toe.claw {
                        rod(toe.tip,claw,0.0027*k,0.00021*k,legs*0.65,9,segments)
                    }
                }
            }
            toes.append(base+rotate(leg.foot))
        }
        if mid {footprints.append(Footprint(center:base,direction:forward,size:k*0.52,paws:toes))}

        // 3. Counterbalance wing flare during hunting spear strike or brisk escape.
        if wingOpen>0.04 {
            let wingSpec=AvianWingSpec(
                halfSpan:0.64*k,innerChord:0.165*k,wristChord:0.135*k,
                humerusFrac:0.31,forearmFrac:0.34,sweepBack:0.12*k,elbowBack:0.05*k
            )
            let flapPhase=t*9.5+Float(a.id)*1.3
            let beat=0.28+0.26*sin(flapPhase)
            let vel=cos(flapPhase)*0.65
            for side:Float in [-1,1] {
                let shoulder=bodyPt(V(side*0.092,0.042,0.068))
                let foldElbow=bodyPt(V(side*0.114,-0.006,-0.082))
                let foldWrist=bodyPt(V(side*0.108,0.024,0.086))
                let foldTip=bodyPt(V(side*0.044,-0.026,-0.285))
                let wPose=wingSpec.solve(
                    side:side,shoulder:shoulder,open:wingOpen,beat:beat,upstrokeVel:vel,
                    glide:0.25,bank:0,dihedral:0.24,anhedral:0.06,diveSweep:0,
                    foldElbow:foldElbow,foldWrist:foldWrist,foldTip:foldTip
                )
                drawAvianWing(
                    wPose,side:side,upperColor:white,lowerColor:shade,trailingColor:white*1.02,
                    primaryColor:plume,thickness:0.017*k,primaryCount:close ? 6:4,
                    primarySpanStart:0.56,material:35,detail:close
                )
            }
        }

        // 4. Multi-segment S-curve cervical spine + walking hold-and-thrust head-bob + Egret cornea head.
        let bobU=avianFract(a.phase/Float.pi)
        let headBobZ:Float = bobU<0.62
            ? (0.5-bobU/0.62)*0.044*k*walkAmp
            : (-0.5+smooth(0.62,1.0,bobU))*0.044*k*walkAmp
        let bend=0.045*sin(t*1.37+Float(a.id))
        let idleScan=(1-strike)*(1-coil*0.8)*0.23*sin(t*1.264+Float(a.id))

        let headRest=V(weightShift*0.4,0.911*k+pulse*0.0023*k+strideBounce,0.237*k+0.024*pulse*k+headBobZ)
        let headCoiled=V(weightShift*0.3,0.745*k,0.165*k)
        let headStruck=V(weightShift*0.2,0.245*k,0.470*k)
        let preStrike=avianMix(headRest,headCoiled,coil)
        let headPos=avianMix(preStrike,headStruck,strike)+V(0,0.042*swallow*k,-0.02*swallow*k)
        let headPitch:Float=0.179+bend+0.20*coil+0.921*strike-0.36*swallow+(resting ? 0.14:0)
        let headBasis=simd_float3x3(simd_quatf(angle:idleScan,axis:up)*simd_quatf(angle:headPitch,axis:east))
        let root=headPos+headBasis*V(0,-0.012,-0.028)*k
        let neckBase=bodyPt(V(0,-0.017,0.114))

        let neckSpec=AvianNeckSpec(
            segments:close ? 14:mid ? 9:5,
            baseRadiusX:0.085*k,baseRadiusY:0.092*k,
            midRadiusX:0.036*k,midRadiusY:0.040*k,
            topRadiusX:0.034*k,topRadiusY:0.038*k
        )
        let neck=neckSpec.solve(
            base:neckBase,headTarget:root,
            coil:coil+(resting ? 0.30:0),strike:strike,
            sDepth:0.125*k,sHeight:0.46,
            headYaw:idleScan,headPitch:headPitch,headRoll:0,
            lateralSway:sin(idleScan)*0.020*k
        )
        let first=v.count
        sweep(neck.rings,white,35,close ? 28:mid ? 16:9)
        for j in first..<v.count {
            let d=v[j].p.xyz-base
            v[j].p.w=(dot(d,forward)+0.47*abs(dot(d,right)))*1000/k
            v[j].c.w=d.y*1000/k
        }
        attach(close ? Egret.face:mid ? Egret.side:Egret.dot,headPos,k,headBasis)
    }
}
