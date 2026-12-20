import simd
import Foundation

// Animate free hands with joint rotations. Both segments stay at their
// authored lengths as the arm follows the gait or emphasizes a phrase.
// Quantities here are local to an adult before final stature scaling.
struct ArmMotion {
    let spread:Float
    let forearm:V
    let upper:V
    init(_ side:Float,_ swing:Float,_ pace:Float,_ youth:Float,_ phase:Float,_ t:Float,
         _ work:Bool,_ turn:ConversationPose) {
        let emphasis=side>0 ? turn.gesture:0
        let relax=(1-pace)*(1-emphasis)*(0.5+0.5*sin(phase+0.79*t+2*side))
        let wave=sin(phase+side+t*1.8)*(1-pace)
        let shoulderBend = -0.056-0.10*relax+0.034*wave-0.415*swing
        let forward=shoulderBend+0.55*emphasis
        let upperOut=side*(0.129+0.066*youth+0.017*relax+0.037*emphasis)
        let upperPitch:Float=work ? 0.24+sin(t*6)*0.13:forward
        upper=V(sin(upperOut),-cos(upperPitch)*cos(upperOut),sin(upperPitch)*cos(upperOut))
        let lowerAngle=shoulderBend+0.36+0.305*relax+0.048*pace-0.094*swing
        let arc=lowerAngle+1.82*emphasis
        let pitch:Float=work ? 1.69+0.55*sin(t*6):arc
        let across=side*(0.032+0.02*youth-0.015*relax-0.54*emphasis)
        forearm=V(sin(across),-cos(pitch)*cos(across),sin(pitch)*cos(across))
        spread=emphasis
    }
}

// The cut is constant for each of the 47 cloth phases. Only compression,
// pull and the frame of the limb depend on the pose. Keep the
// phase-dependent waves in textile space so the mesh follows the elbow
// without recalculating the same trigonometric terms for every limb.
private struct Weft {
    let x,y,tension,ripple,furrow:Float
    private struct Key:Hashable {let phase,side:Float, detail:Bool}
    private static let lock=NSLock()
    private static var patterns=[Key:[Weft]]()
    static func pattern(_ phase:Float,_ side:Float,_ detail:Bool)->[Weft] {
        let key=Key(phase:phase,side:side,detail:detail)
        lock.lock();defer {lock.unlock()}
        if let cloth=patterns[key] {return cloth}
        let n=detail ? 28:10,count=detail ? 40:12
        var cloth=[Weft]()
        cloth.reserveCapacity((count+1)*(n+1))
        for i in 0...count {
            let t=Float(i)/Float(count)
            let pinch=exp(-pow((t-0.51)*6,2))
            for j in 0...n {
                let a=j==n ? 0:Float(j)*tau/Float(n)
                let bend=sin(43*t+3.65*cos(a+0.76*side)+phase)
                let ridge:Float=exp(-pow(75*(t-0.693)-4.6*sin(a+side)+0.53*side,2))
                let tension:Float=0.0049*ridge+0.00169*pinch*bend
                let ripple=sin(61*t+side*3.75*cos(a+0.6*side)+phase+0.318*sin(4*a+t)+0.89*bend)
                let drag:Float=0.0032*cos(5*a+4*t+phase)+0.0024*sin(3*a-7*t)
                let crease:Float=0.00165*cos(8*a-5*t+0.18*phase)
                let furrow:Float=(drag+crease)*(1-0.55*pinch)
                cloth.append(Weft(x:cos(a),y:sin(a),tension:tension,ripple:ripple,furrow:furrow))
            }
        }
        patterns[key]=cloth
        return cloth
    }
}

// Garment cut in metres, local to the skeleton before age rescaling.
// Cloth has its own coordinates. The fractional tag selects a seam pattern.
struct Outfit {
    let coat,trim,belt,trousers:V
    let modern,child,worker:Bool
    let collar:Int
    let phase:Float
    init(_ id:Int,_ age:Int,_ contemporary:Bool,_ assigned:Bool) {
        child=age<15;modern=contemporary
        worker=age>=16 && age<72 && (assigned || id%4 != 1)
        phase=Float(id%47)*1.71
        collar=(id+id/3)%3
        let dyes=[0x3e5365,0x965245,0xab8656,0x486860,0x60576a,0xaba288,0x5a6a7a,0x715348,0x53615b,0x784e53,0x4f6268,0x716a51]
        // Base dye belongs to the wearer. Era changes the cut and trim.
        let index=(id*17+id/4)%dyes.count
        let shade=rgb(dyes[index])
        coat=shade*(age>=60 ? 0.84:1.0)+V(repeating:child ? 0.08:0)
        trim=worker && !modern && id%3 != 0 ? rgb(0x354859):coat*0.74
        belt=rgb([0x684438,0x917149,0x40424a,0x5e4035][id%4])
        trousers=rgb([0x353942,0x424a49,0x414758,0x504940,0x353e48][id%5])
    }
}
extension Mesh {
    // Consecutive rings share a seam. Use the actual deformed surface for
    // normals so the inside of each fold responds to the sun and ambient sky.
    private func cotton(_ first:UInt32,_ segments:Int,_ rows:Int,_ outward:V?=nil) {
        let stride=segments+1
        let firstIndex=i.count
        for r in 0..<rows {
            let line=Int(first)+stride*r
            for j in 0...segments {
                let k=line+j
                let left=line+(j>0 ? j-1:outward==nil ? segments-1:0)
                let right=line+(j<segments ? j+1:outward==nil ? 1:j)
                let a=v[right].p.xyz-v[left].p.xyz
                let b=v[k+(r==rows-1 ? 0:stride)].p.xyz-v[k-(r==0 ? 0:stride)].p.xyz
                let n=cross(a,b)
                if length_squared(n)>1e-13 {
                    let reference=outward==nil || outward == .zero ? v[k].n.xyz:rotate(outward!)
                    v[k].n=F(normalize(n)*(dot(n,reference)>0 ? 1:-1),v[k].n.w)
                }
                if r>0 && j>0 {
                    let x=UInt32(k),s=UInt32(stride)
                    face(x-s-1,x-s,x,x-1)
                }
            }
        }
        if strands && rows*stride>=6 {
            bolts.append((firstIndex..<i.count,Int(first)..<(Int(first)+stride*rows)))
        }
    }
    func sleeve(_ root:V,_ joint:V,_ end:V,_ outfit:Outfit,_ detail:Bool,_ leg:Bool,_ side:Float,_ roll:Bool=false,carrySeam:Bool=false) {
        let cloth=Weft.pattern(outfit.phase,side,detail)
        let upper=joint-root,lower=end-joint
        let flex=sat((1-dot(normalize(upper),normalize(lower)))*0.72)
        let n=detail ? 28:10
        let count=detail ? 40:12
        let begin=start
        var transverse=abs(normalize(upper).x)>0.94 ? south:east
        for i in 0...count {
            let t=Float(i)/Float(count)
            let bend=smooth(0.36,0.64,t)
            let at=joint+(upper*(1-bend)+lower*bend)*(2*t-1)
            let axial=normalize(normalize(upper)*(1-bend)+normalize(lower)*bend)
            let sideward=transverse-axial*dot(transverse,axial)
            transverse=length_squared(sideward)>1e-8 ? normalize(sideward):normalize(cross(abs(axial.y)>0.94 ? east:up,axial))
            let radial=cross(transverse,axial)
            let cuff=smooth(0.84,0.94,t)
            let cap=1-smooth(0,leg ? 0.125:0.165,t)
            var radius:Float=leg ? 0.095-0.027*t:0.069-0.020*t
            if leg {
                radius+=0.009*sin(t*tau)-0.013*cuff
                // Tuck the trousers under the side of the jacket at the hip.
                radius*=0.81+0.19*smooth(0,0.165,t)
            }
            else {radius+=0.002*sin(t*3.14)-0.006*cuff+0.004*exp(-pow(7*(t-0.19),2))}
            if !outfit.modern && leg {radius+=0.010*smooth(0.34,0.70,t)*(1-cuff)}
            let gathers=exp(-pow(10*(t-0.835),2))
            if !leg {
                // A dropped seam at the shoulder, a fuller lower sleeve
                // for field work and a narrow return at the wrist.
                let fall=sin(2.24*t+0.125)
                let wide:Float=roll ? 0:outfit.modern ? 0.0045:0.0135
                radius+=wide*fall*(1-cuff)+0.005*gathers*(1-cuff)
                if roll {radius-=0.0086*smooth(0.65,0.84,t)*(1-cuff)}
                radius*=0.17+0.83*sqrt(max(0,1-cap*cap))
                if outfit.modern {radius*=0.882}
            }
            let pinch=exp(-pow((t-0.51)*6,2))
            let gravity=up-axial*axial.y
            let carry=length(gravity)
            let outer=normalize(lower)-normalize(upper)
            let col=leg ? outfit.trousers:outfit.coat
            for j in 0...n {
                let thread=cloth[i*(n+1)+j]
                let direction=thread.x*transverse+thread.y*radial
                let inside=dot(direction,outer)
                let compression=max(0,inside)
                // Slack collects at the elbow and cuff. The outside stays
                // taut as the inner sleeve buckles around a bent joint.
                let slack:Float=pinch*(0.18+flex*compression)
                let pinchZone:Float=0.00091+0.0081*slack
                let fold=(pinchZone+0.003*gathers)*thread.ripple
                let gather=(thread.tension+fold+thread.furrow)*(1-cap)*(1-0.96*cuff)
                var p=at+direction*(radius+gather)
                if leg {
                    p.y-=0.007*(1-cuff)*(1-cap)*(1-direction.y)
                } else {
                    let sag:Float=outfit.modern || roll ? 0.012:0.033
                    let weight:Float=(1-cap)*(1-cuff)*(0.36+0.64*t)
                    p-=gravity*weight*sag*(1-direction.y)
                    // The top of the sleeve is set into the shoulder seam.
                    // Taper it toward the neck and let the fabric fall away.
                    p.y+=cap*0.037-weight*(1-carry)*0.008
                    p.x-=cap*side*0.073
                }
                let inner:Float=leg ? 0:0.20*smooth(0.30,0.92,-side*direction.x)*(1-smooth(0.35,0.60,t))
                let shade:Float=1-inner-0.20*slack-0.04*cap+gather*8
                let fabric=(!leg && cuff>0.75) ? outfit.trim:col
                let u=j==n ? tau:Float(j)*tau/Float(n)
                add(p,direction,fabric*shade,leg ? 33:outfit.modern ? 33.125:33.155,u*0.072,t*(leg ? 0.83:0.56))
            }
        }
        cotton(begin,n,count+1)
        let axis=normalize(lower)
        let radius:Float=leg ? 0.056:(outfit.modern ? 0.038:roll ? 0.039:0.042)
        rod(end-axis*0.013,end+axis*0.002,radius+0.004,radius,leg ? outfit.trousers:outfit.trim,9,n,lateral:carrySeam ? transverse:nil)
    }
    func jacket(_ suit:Outfit,_ detail:Bool,_ swing:Float,_ crouch:Float,_ breath:Float) {
        let n=detail ? 54:16
        let rows=detail ? 42:12
        let hem:Float=suit.modern ? -0.044:suit.child ? -0.092:-0.132
        func cut(_ a:Float,_ y:Float,_ ease:Float=0)->V {
            let shoulder=smooth(0.30,0.488,y),neck=smooth(0.467,0.582,y)
            let lap=(1-smooth(hem,0.116,y))*(suit.modern ? 0.72:1)
            let chest=smooth(0.10,0.34,y)
            let fold=0.005*sin(12*a+4*y+suit.phase)+0.004*cos(7*a-6*y)
            let tuck=abs(sin(a))
            let slack=exp(-pow((y-0.204)*9,2))
            let crease=sin(y*64+2.4*cos(3*a)+suit.phase)*0.006*slack
            let bias=0.128*tuck+0.035*cos(3*a+suit.phase)+0.024*sin(a)*swing
            let ridge=exp(-pow((y-0.259-bias)*32,2))
            let valley=exp(-pow((y-0.235-bias)*36,2))
            let tension=(0.007*ridge-0.005*valley)*(0.46+tuck*0.54)
            let draw=sin(21*a-7*y+suit.phase)*0.0027*slack
            let free:Float=0.0031*sin(a*8+5*y+0.361*suit.phase)*lap
            let fall=0.0023*sin(a*5+6.81*y+suit.phase)*smooth(0.3,0.414,y)
            let pleat=(fold*(1-0.52*chest)+crease+tension+draw+free+fall)*(1-neck)
            let w:Float=0.183+0.026*shoulder-0.139*neck+0.032*lap
            let z:Float=0.122+0.012*chest-0.014*shoulder-0.047*neck+0.042*lap
            let x=sin(a),front=cos(a)
            let drape=lap*(0.014*sin(a*3+suit.phase)+0.021*swing*x)
            let depth=front*(z+ease+pleat)*(1+0.22*x*x)
            let step=0.038*lap*swing*x
            return V(x*(w+ease+pleat),y+drape+neck*(breath-0.017*front),depth+step+0.014*lap+crouch*lap*0.065)
        }
        let blouse=suit.modern && !suit.worker
        let weave:Float=suit.modern ? (blouse ? 33.069:33.04):33.093
        let begin=start
        for i in 0...rows {
            let y=hem+(0.576-hem)*Float(i)/Float(rows)
            for j in 0...n {
                let a=j==n ? 0:Float(j)*tau/Float(n)
                let underarm=pow(abs(sin(a)),6)*exp(-pow((y-0.38)*9,2))
                let shade=1-0.32*underarm-0.12*exp(-pow((y-0.154)*22,2))
                add(cut(a,y),dir(a),suit.coat*shade,weave,0.18*(j==n ? tau:a),y)
            }
        }
        cotton(begin,n,rows+1)
        // Stand collar or under-kimono. Follow the complete neck, then
        // turn in over the edge all the way to the skin at the opening.
        let base:Float=suit.modern ? 0.536:0.551
        let startBand=start
        let inner=suit.modern ? suit.coat*0.91:rgb(0xc3baa3)
        let width:Float=suit.modern ? 0.0052:0.0045
        let profile=[P(base-0.004,0),P(base,Float(width)),P(0.566,0.009),
                     P(0.58,0.008),P(0.583,0.006),P(0.583,0.003),P(0.581,-0.006),
                     P(0.567,-0.021),P(0.547,-0.045)]
        for (j,q) in profile.enumerated() {
            for k in 0...n {
                let a=k==n ? 0:Float(k)*tau/Float(n)
                let e=Float(min(j,6))/6
                let y=q.x+sin(a*3)*0.0013
                let point=cut(a,y,q.y)
                let shape=dir(a)*(1-2*e)+up*sin(.pi*e)
                let shade:Float=j>5 ? 0.61:j==4 ? 1.091:j==0 ? 0.61:1
                add(point,shape,inner*shade,33.04,0.18*(k==n ? tau:a),q.x)
            }
        }
        cotton(startBand,n,profile.count)

        func band(_ bottom:Float,_ top:Float,_ inset:Float,_ color:V,_ obi:Bool=false) {
            let k=start
            let layers=detail ? 12:6
            for row in 0...layers {
                let u=Float(row)/Float(layers)
                for j in 0...n {
                    let a=j==n ? 0:Float(j)*tau/Float(n)
                    let w=0.004*sin(2*a+suit.phase)+0.002*sin(a*3-suit.phase)
                    let h=bottom+(top-bottom)*u+w
                    let edge=pow(abs(u*2-1),6)
                    let wrinkle=sin(u*13+1.4*sin(a*3))*0.0019
                    let ease:Float=obi ? inset+wrinkle-0.005*edge:inset+0.003*sin(u*3.14)
                    let p=cut(a,h,ease)
                    let shade:Float=row==0 ? 0.59:row==layers ? 1.09:1
                    add(p,dir(a),color*shade,obi ? 33.402:33.04,0.18*(j==n ? tau:a),obi ? u*0.09:h)
                }
            }
            cotton(k,n,layers+1)
        }

        // Give the edges of each facing a radius and a tucked-under
        // return. Calls use centimetre-scale pattern coordinates in metres.
        func panel(_ rows:Int,_ cols:Int,_ fabric:V,_ tag:Float,_ size:P,
                   _ at:(Float,Float)->V) {
            let k=start
            for j in 0...rows {
                let t=Float(j)/Float(rows)
                for i in 0...cols {
                    let s=Float(i)/Float(cols)
                    let p=at(s,t)
                    let edge:Float=i==0 || i==cols ? 0.65:1
                    let shade:Float=j==0 ? 0.81:j==rows ? 0.98:1
                    let d=normalize(V(p.x,0,p.z))
                    add(p,d,fabric*(edge*shade),tag,s*size.x,t*size.y)
                }
            }
            cotton(k,cols,rows+1,.zero)
        }
        func button(_ point:V,_ along:V,_ norm:V,_ tint:V,_ size:Float=1) {
            let n=normalize(norm)
            let x=normalize(cross(along,n)),y=cross(n,x)
            if instanced {
                fit(.fastener,point,x*size,y*size,n*size,tint,size:0.013*size,bounds:0.009*size)
            } else {
                oval(point+n*0.002,V(0.006,0.006,0.003)*size,tint,7,8)
            }
        }
        if suit.modern {
            band(hem+0.002,hem+0.026,0.004,suit.trim)
            let stop:Float=suit.worker ? 0.004:0.396
            let buttons=suit.worker ? 6:2
            let depth:Float=0.484-stop
            let pitch=depth/Float(buttons-1)
            func tape(_ s:Float,_ y:Float)->V {
                let edge=abs(s*2-1)
                let h=0.00661-0.0053*pow(edge,8)+0.00116*sin(.pi*s)
                return cut((s-0.5)*(suit.worker ? 0.206:0.163),y,h)
            }
            panel(detail ? 42:14,detail ? 10:4,suit.worker ? suit.coat:suit.trim,
                  33.356,P(0.036,depth+0.087)) {s,t in
                tape(s,0.554-t*(depth+0.087))
            }
            if detail {
                let tint=suit.worker ? suit.belt*0.94:rgb(0xb29f7d)
                for j in 0..<buttons {
                    let h:Float=0.484-Float(j)*pitch
                    let p=tape(0.5,h)
                    let axis=tape(0.5,h+0.003)-tape(0.5,h-0.003)
                    let norm=cross(tape(0.68,h)-tape(0.32,h),axis)
                    button(p+normalize(norm)*0.00023,axis,norm,tint)
                }
            }
            if suit.worker {
                if detail {
                    // Gusset, hem and a flap. The darker inside surface is
                    // exposed when looking down behind the top of the pocket.
                    func pocket(_ s:Float,_ u:Float,_ room:Float=0)->V {
                        let a = -0.824+0.662*s
                        let z=sin(Float.pi*s)
                        let point=1-abs(2*s-1)
                        let y=0.277+u*0.131-0.015*point*(1-smooth(0,0.189,u))
                        let cup=smooth(0,0.19,u)
                        let relief:Float=0.007*z*cup+0.0017*sin(10*s+1.91*u)*z*cup
                        return cut(a,y,0.0022+relief+room)
                    }
                    panel(18,16,suit.coat*0.978,33.181,P(0.113,0.131)) {s,u in
                        pocket(s,u)
                    }
                    panel(5,16,suit.trim,33.218,P(0.113,0.016)) {s,u in
                        let tuck=sin(.pi*u)
                        return pocket(s,0.889+0.11*u,0.00083+0.0027*tuck)
                    }
                    panel(4,16,suit.trim*0.52,33.26,P(0.113,0.024)) {s,u in
                        pocket(s,0.998-0.19*u,0.00089-0.002*u)
                    }
                    func flap(_ s:Float,_ u:Float)->V {
                        let a = -0.83+0.668*s
                        let bite=1-abs(2*s-1)
                        let y=0.428-u*(0.035+0.017*bite)
                        let wrap=sin(Float.pi*s)*0.0081+0.0039
                        let flip=smooth(0,0.355,u)
                        let ease=0.0029+wrap*flip+0.002*sin(u*4)
                        return cut(a,y,ease)
                    }
                    panel(12,20,suit.coat*1.044,33.215,P(0.115,0.048),flap)
                    let axis=flap(0.5,0.58)-flap(0.5,0.74)
                    let norm=cross(flap(0.553,0.66)-flap(0.452,0.66),axis)
                    button(flap(0.5,0.66),axis,norm,suit.belt*0.92,0.885)
                }
                let drop:Float=suit.collar==0 ? 0.455:0.466
                let gap:Float=suit.collar==2 ? 0.317:0.133
                for sign:Float in [-1,1] {
                    // A single collar folds around the back. Both halves
                    // meet there, with the points turned down at the front.
                    panel(detail ? 14:6,detail ? 40:12,suit.coat*1.035,33.316,P(0.316,0.087)) {u,f in
                        let tuck=pow(max(0,cos(u*Float.pi*0.5)),6)
                        let front=gap+(Float.pi-gap)*u
                        let end=0.224+(Float.pi-0.224)*u
                        let a=sign*(front+(end-front)*f)
                        let tip:Float=drop+0.074*pow(max(0,sin(.pi*u*0.5)),0.713)
                        let y=0.58+(tip-0.58)*f+0.00095*cos(a*4.6)*sin(f * .pi)
                        let curl=0.0047*sin(f*3.1416)
                        let edge:Float=0.005+0.0032*f*tuck
                        let offset:Float=0.003+edge+curl+0.004*sin(f*6.28)*tuck
                        return cut(a,y,offset)
                    }
                }
            }
        } else {
            band(hem+0.003,hem+0.019,0.006,suit.trim)
            // Two full-width strips. Start behind the neck on each side;
            // the inner one turns under the outside flap on the chest.
            for sign:Float in [1,-1] {
                let outside=sign<0
                let end:Float=outside ? 0.111:0.351
                let startA:Float=outside ? 0.937:0.998
                let endA:Float=outside ? -1.02:-0.248
                let lift:Float=outside ? 0.0093:0.004
                func facing(_ w:Float,_ t:Float)->V {
                    let v=t+0.092*sin(.pi*t)*(1-t)
                    let mid=startA+(endA-startA)*v
                    let wrap=0.341+0.21*(1-smooth(0,0.235,t))
                    let underlap:Float=outside ? 1:1-0.83*smooth(0.671,1,t)
                    let a=sign*(mid+(w-0.5)*wrap*underlap)
                    let h=0.577+(end-0.577)*t
                    let border=abs(2*w-1)
                    let inward:Float=outside ? 0:0.009*smooth(0.80,1,t)
                    let rise:Float=0.0037*sin(w * .pi)-0.00396*pow(border,4)
                    return cut(a,h,lift+rise+0.003-inward)
                }
                panel(detail ? 40:13,detail ? 12:5,suit.trim,33.27,P(0.048,0.576-end),facing)
                if detail {
                    panel(38,4,suit.coat*1.32,33.261,P(0.007,0.576-end)) {s,t in
                        let p=facing(0.051+0.128*s,t)
                        let out=normalize(V(p.x,0,p.z))
                        return p+out*(0.0016+0.00144*sin(s*Float.pi))
                    }
                }
            }
            // Tied sash with a rounded doubled-over knot. Each strip is a
            // folded face rather than a sphere or a mark in the texture.
            band(0.073,suit.worker ? 0.151:0.177,0.024,suit.belt,true)
            band(0.096,0.111,0.029,suit.belt*1.17)
            if detail {
                let tied=cut(-1.056,0.105,0.029)
                let y=up,x=dir(-1.056 + .pi*0.5),z=dir(-1.056)
                for j:Float in [-1,1] {
                    func strip(_ u:Float,_ t:Float)->V {
                        let b=u-0.5
                        let a = -1.056+t*(j<0 ? -0.164:0.248)+b*0.13
                        let y=0.104-t*(j<0 ? 0.134:0.153)+0.0047*t*b
                        let relief:Float=0.037-0.018*t+0.011*sin(.pi*t)+0.008*b*b
                        return cut(a,y,relief)
                    }
                    panel(19,7,suit.belt,33.264,P(0.028,0.143),strip)
                    panel(17,12,suit.belt*1.045,33.25,P(0.043,0.092)) {u,t in
                        let arc=sin(t*Float.pi)
                        let lateral=j*(0.008+0.034*arc)
                        let h=0.022*j*arc+(u-0.5)*(0.028+0.016*arc)
                        let rise:Float=0.011-0.027*cos(t*Float.pi)*arc+0.0021*sin(6.283*u)
                        return tied+x*lateral+y*h+z*rise
                    }
                }
                panel(19,11,suit.belt*1.13,33.254,P(0.031,0.091)) {u,t in
                    let arc=Float.pi*(t-0.5)
                    let across=0.028*(u-0.5)+0.009*sin(arc)
                    let h=0.023*sin(arc)
                    let rise:Float=0.001+(0.033+0.0022*sin(u*6.283))*cos(arc)
                    return tied+x*across+y*h+z*rise
                }
            }
        }
    }
}

enum Crockery {
    static let outer=Piece.yunomi.shape(0)
    static func radius(_ h:Float)->Float {
        if h<0.030 {return 0.034+(h+0.045)*(0.014/0.075)}
        return h<0.036 ? 0.048+(h-0.030)/6:0.049+(h-0.036)*0.25
    }
}

extension Mesh {
    // Bend the existing hand along the cup wall. The thumb stays on the
    // near side of the rim, opposite the remaining fingers.
    func grip(_ name:String,_ wrist:V,_ sip:Float,_ closed:Float,_ reach:V?=nil,_ relative:Float=1,arm:V?=nil,vessel:V?=nil,rim:Float=0){
        let source=Surface.get(name),k=start
        let axis=normalize(V(0,1,-0.70*sip))
        let along=cross(east,axis)
        let cup=vessel ?? (wrist+V(-0.068,0.033,0.018)*relative)
        let radial=0.5227*east+0.8525*along
        let u=max(smooth(0,0.88,closed)*0.79,rim*0.95)
        let alongHand=reach ?? arm.map{normalize((1-u)*$0+u*radial)} ?? -up
        let side=normalize(cross(alongHand,abs(alongHand.x)>0.98 ? up:east))
        let open=simd_float3x3(columns:(-cross(side,alongHand),-alongHand,-side))
        let closedHand=Surface.get(name=="maleHand" ? "maleGrip":"femaleGrip")
        let toCup=simd_float3x3(columns:(east,axis,along))
        for (i,vertex) in source.vertices.enumerated() {
            let q=vertex.p.xyz*0.88
            let target=closedHand.vertices[i]
            let wrap=smooth(0,0.033,-q.y)*closed
            let curled=cup+(toCup*target.p.xyz)*relative
            let start=wrist+open*q
            let n=open*vertex.n.xyz
            let ax=toCup*target.n.xyz
            let blendNormal=n+(ax-n)*wrap
            let normal=length_squared(blendNormal)>1e-8 ? normalize(blendNormal):ax
            var tip=start+(curled-start)*wrap
            // Slide along the tangent while closing. The wrist follows its
            // own forearm and is sealed by seatWrist after this transform.
            let d=(tip-cup)/relative
            let h=dot(d,axis)
            if h > -0.045 && h<0.045 {
                let radial=d-axis*h,radius=length(radial)
                let blend=smooth(0,0.75,closed)*smooth(-0.045,-0.042,h)
                let clearance=Crockery.radius(h)+0.00032
                if radius>1e-6 && radius<clearance {
                    tip+=radial*((clearance-radius)/radius)*blend*relative
                }
            }
            add(tip,normal,vertex.c.xyz,vertex.n.w)
        }
        detailHand(k)
        for i in source.indices {self.i.append(k+i)}
    }
}

// Local hand assets use -Y along the fingers, +X towards the palm and
// -Z on the thumb side. Rotate distal joints first about the crease lines.
// Flexion and reach are artistic parameters, independent of simulation state.
extension Mesh {
    func relaxedHand(_ name:String,_ wrist:V,_ forearm:V,_ sign:Float,_ bend:Float,_ supporting:Bool,_ spread:Float=0,opposition:Float=0,normal:V?=nil,flex:IndoorDevice.Digits?=nil){
        let mesh=Surface.get(name),begin=start
        let tangent=normalize(cross(forearm,abs(forearm.x)>0.99 ? up:east))
        let across=cross(tangent,forearm)
        let palm=supporting ? tangent:-across*sign
        let lateral=supporting ? across*sign:-tangent
        var roll:Float=supporting ? (name=="maleHand" ? 0.50:0.45):0.58*sign*spread
        if let normal {
            roll=atan2(dot(forearm,cross(palm,normal)),dot(palm,normal))
        }
        let twist=simd_quatf(angle:roll,axis:forearm)
        let basis=simd_float3x3(columns:(twist.act(palm),-forearm,twist.act(lateral)))
        for vertex in mesh.vertices {
            var p=vertex.p.xyz*0.88,n=vertex.n.xyz
            let d = -p.y
            let little=smooth(-0.032,0.036,p.z)
            let thumb=smooth(0.008,0.030,p.x)*(1-smooth(-0.050,-0.018,p.z))
            let scale=(0.76+0.55*little)*bend*(1-thumb)
            func curl(_ pivot:Float,_ flex:Float){
                let weight=smooth(pivot-0.012,pivot+0.012,d)
                guard weight>0 else {return}
                let a=flex*weight,cs=cos(a),sn=sin(a)
                let x=p.x+0.008,y=p.y+pivot
                p.x=x*cs-y*sn-0.008;p.y=x*sn+y*cs-pivot
                let nx=n.x
                n.x=nx*cs-n.y*sn;n.y=nx*sn+n.y*cs
            }
            curl(0.151-little*0.022,0.20*scale)
            curl(0.129-little*0.018,0.53*scale)
            curl(0.088-little*0.009,0.33*scale)
            p.z+=thumb*0.018*smooth(0.02,0.10,d)
            p.z+=spread*(p.z-0.002)*0.21*smooth(0.08,0.176,d)
            p.x-=thumb*0.009
            if opposition>0 && thumb>0 {
                // Rotate the thumb back towards the heel of the hand
                // so it lies on the other side of the upright pull.
                let radians=0.65*opposition*thumb*smooth(0.030,0.068,d)
                let cs=cos(radians),sn=sin(radians)
                let x=p.x-0.008,y=p.y+0.040
                p.x=0.008+cs*x-sn*y;p.y = -0.040+sn*x+cs*y
                let nx=n.x
                n.x=cs*nx-sn*n.y;n.y=sn*nx+cs*n.y
            }
            if let flex {
                flex.bend(vertex.p.xyz*0.88,vertex.n.xyz,&p,&n)
            }
            add(wrist+basis*p,basis*n,vertex.c.xyz,vertex.n.w)
        }
        detailHand(begin)
        for index in mesh.indices {i.append(begin+index)}
    }

}

extension Mesh {
    // Two-link IK. The elbow pole points down and out, and the wrist stops
    // within arm reach even when a target moves between ticks.
    func armPose(_ shoulder:V,_ target:V,_ sign:Float,natural:V?=nil,blend:Float=1)->(elbow:V,wrist:V) {
        let span=target-shoulder
        let radius=length(span)
        let direction=radius>0.0001 ? span/radius:-up
        let d=max(0.052,min(radius,0.558))
        var pole=V(0.14*sign,-0.28,-0.19)
        if let natural {pole=natural+(pole-natural)*blend}
        let perp=pole-direction*dot(pole,direction)
        let bend=length_squared(perp)>0.0001 ? normalize(perp):normalize(cross(direction,abs(direction.x)>0.97 ? up:east))
        let upper:Float=0.296,lower:Float=0.268
        let along=(upper*upper-lower*lower+d*d)/(2*d)
        let away=sqrt(max(0,upper*upper-along*along))
        return (shoulder+direction*along+bend*away,shoulder+direction*d)
    }
}

// The two CC0 hand assets use the same nail loops and vertex order.
// Paint on the rest surface, before curl, spread, cup contact and age.
// The common reference keeps each crease attached even on the smaller hand.
private enum DigitMap {
    // The last three rings at the sleeve edge. The wrist has an open
    // boundary, twenty vertices on both meshes.
    static let loops=[Array(1413...1429)+[1585,1589,1623],
                      Array(1430...1446)+[1586,1590,1624],Array(1629...1648)]
    static let chart:[Vertex]={
        let sample=Surface.get("maleHand"),other=Surface.get("femaleHand")
        guard sample.vertices.count==1669,other.vertices.count==sample.vertices.count,
              sample.indices==other.indices else {return []}
        var mark=Array(repeating:P.zero,count:sample.vertices.count)
        func row(_ ids:[Int],_ height:Float,_ weight:Float) {
            for (j,id) in ids.enumerated() {
                let edge=j==0 || j==ids.count-1
                mark[id]=P(weight*(edge ? 0.89:1),height)
            }
        }
        for digit in 0...3 {
            let a=digit*192,k=digit*39
            row([a+177,a+170,a+174],0.011,0.58)
            row([k+925,k+926,k+924],0.235,1)
            row([a+176,a+180,a+175],0.524,1)
            row([a+172,a+181,a+173],0.804,1)
            row([k+1080,k+1082,k+1081],0.945,1)
            row([a+178,a+171,a+179],1,0.79)
        }
        row([872,868,875],0.07,0.67)
        row([873,878,874],0.455,1)
        row([871,879,870],0.738,1)
        row([877,869,876],0.919,1)
        row([862,782,850],1,0.63)
        var map=sample.vertices
        for j in map.indices {
            let p=sample.vertices[j].p.xyz,n=sample.vertices[j].n.xyz
            let thumb=smooth(0.019,0.043,p.x)*smooth(0.018,0.051,-p.z)
            let outer=n.x*(thumb-1)-n.z*thumb
            map[j].p.w = -p.y
            map[j].n.w=118+p.x
            map[j].c=F(mark[j].x,mark[j].y,outer,p.z)
        }
        return map
    }()
}
extension Mesh {
    // Only the skin carries these coordinates. The normals and positions are
    // always those returned by the arm pose and grasp solver.
    func seatWrist(_ first:Int,_ wrist:V,_ arm:V) {
        let origin=base+rotate(wrist),towardElbow = -rotate(arm)
        guard !DigitMap.chart.isEmpty,v.count-first==DigitMap.chart.count else {
            rod(wrist-arm*0.024,wrist+arm*0.017,0.029,0.023,rgb(0xc78e70),20,14)
            return
        }
        let rings=DigitMap.loops
        let centers=rings.map{ids in ids.reduce(V.zero){$0+v[first+$1].p.xyz}/Float(ids.count)}
        let back=normalize(centers[0]-centers[2])
        let arc=simd_quatf(from:back,to:towardElbow)
        for l in 0..<3 {
            let weight:Float=l==0 ? 1:l==1 ? 0.66:0.22
            let pose=simd_slerp(simd_quatf(angle:0,axis:up),arc,weight)
            let joint=origin+towardElbow*(l==0 ? 0.034:l==1 ? 0.017:0.005)
            let c=centers[l]+(joint-centers[l])*weight
            for k in rings[l] {
                let index=first+k
                let d=v[index].p.xyz-centers[l]
                let spread=pose.act(d-back*dot(back,d)*weight)
                let n=pose.act(v[index].n.xyz)
                let radial=normalize(spread)
                let axis=normalize(n*(1-weight)+radial*weight)
                let radius=length(spread)*(1-weight)+min(0.026,max(0.022,length(spread)*1.2))*weight
                v[index].p=F(c+radius*radial,v[index].p.w)
                v[index].n=F(axis,v[index].n.w)
            }
        }
    }
    private func detailHand(_ first:UInt32) {
        let map=DigitMap.chart,start=Int(first)
        guard !map.isEmpty,v.count-start==map.count else {return}
        for (offset,item) in map.enumerated() {
            let k=start+offset
            v[k].p.w=item.p.w;v[k].n.w=item.n.w;v[k].c=item.c
        }
    }
}

extension Mesh {
    // Bind adjacent cloth panels into one draw without consuming the
    // intervening hand/eye geometry. At this point wrists, the leaning
    // torso and youth proportions are already in the final world pose.
    func settleFabric(_ start:Int,_ stop:Int,_ size:Float) {
        guard stop>start else {return}
        var first=start
        while first<stop {
            var last=first+1
            while last<stop && bolts[last-1].i.upperBound==bolts[last].i.lowerBound {last+=1}
            var low=V(repeating:Float.greatestFiniteMagnitude),high = -low
            for k in first..<last {
                for vertex in v[bolts[k].v] {
                    let p=vertex.p.xyz
                    low=simd_min(low,p);high=simd_max(high,p)
                }
            }
            let range=bolts[first].i.lowerBound..<bolts[last-1].i.upperBound
            let center=0.5*(low+high)
            let width=max(0.008,length(high-low))
            patches.append(Relief(range:range,center:center,width:width,
                                  guideStart:0,guideCount:0,roots:0..<0,kind:33,scale:size))
            first=last
        }
        bolts.removeSubrange(start..<stop)
    }
}
