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
                    let reference=outward.map{rotate($0)} ?? v[k].n.xyz
                    v[k].n=F(normalize(n)*(dot(n,reference)>0 ? 1:-1),v[k].n.w)
                }
                if r>0 && j>0 {
                    let x=UInt32(k),s=UInt32(stride)
                    face(x-s-1,x-s,x,x-1)
                }
            }
        }
    }
    func sleeve(_ root:V,_ joint:V,_ end:V,_ outfit:Outfit,_ detail:Bool,_ leg:Bool,_ side:Float) {
        let upper=joint-root,lower=end-joint
        let flex=sat((1-dot(normalize(upper),normalize(lower)))*0.72)
        let n=detail ? 20:10
        let count=detail ? 26:12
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
            var radius:Float=leg ? 0.095-0.027*t:0.074-0.025*t
            if leg {
                radius+=0.009*sin(t*tau)-0.013*cuff
                // Tuck the trousers under the side of the jacket at the hip.
                radius*=0.81+0.19*smooth(0,0.165,t)
            }
            else {radius+=0.002*sin(t*3.14)-0.006*cuff+0.008*exp(-pow(7*(t-0.19),2))}
            if !outfit.modern {radius+=0.010*smooth(0.34,0.70,t)*(1-cuff)}
            if !leg {
                radius*=0.2+0.8*sqrt(max(0,1-cap*cap))
                if outfit.modern {radius*=0.89}
            }
            let pinch=exp(-pow((t-0.51)*6,2))
            let gathers=exp(-pow(10*(t-0.835),2))
            let gravity=up-axial*axial.y
            let carry=length(gravity)
            let outer=normalize(lower)-normalize(upper)
            let col=leg ? outfit.trousers:outfit.coat
            for j in 0...n {
                let a=Float(j)*tau/Float(n)
                let direction=cos(a)*transverse+sin(a)*radial
                let inside=dot(direction,outer)
                let compression=max(0,inside)
                // Slack collects at the elbow and cuff. The outside stays
                // taut as the inner sleeve buckles around a bent joint.
                let slack:Float=pinch*(0.18+flex*compression)
                let ripple=sin(67*t+side*2.75*cos(a)+outfit.phase)
                let fold=(0.001+0.007*slack+0.004*gathers)*ripple
                let drape:Float=0.0032*cos(5*a+4*t+outfit.phase)+0.002*sin(3*a-7*t)
                let gather=fold+drape*(1-cap)*(1-cuff)*(1-0.55*pinch)
                var p=at+direction*(radius+gather)
                if leg {
                    p.y-=0.007*(1-cuff)*(1-cap)*(1-direction.y)
                } else {
                    let sag:Float=outfit.modern ? 0.012:0.033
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
                add(p,direction,fabric*shade,leg ? 33:33.125,a*0.072,t*(leg ? 0.83:0.56))
            }
        }
        cotton(begin,n,count+1)
        let axis=normalize(lower)
        let radius:Float=leg ? 0.056:(outfit.modern ? 0.038:0.042)
        rod(end-axis*0.013,end+axis*0.002,radius+0.004,radius,leg ? outfit.trousers:outfit.trim,9,n)
    }
    func jacket(_ suit:Outfit,_ detail:Bool,_ swing:Float,_ crouch:Float,_ breath:Float) {
        let n=detail ? 38:16
        let rows=detail ? 26:12
        let hem:Float=suit.modern ? -0.044:suit.child ? -0.092:-0.132
        func cut(_ a:Float,_ y:Float,_ ease:Float=0)->V {
            let shoulder=smooth(0.30,0.488,y),neck=smooth(0.467,0.582,y)
            let lap=(1-smooth(hem,0.116,y))*(suit.modern ? 0.72:1)
            let chest=smooth(0.10,0.34,y)
            let fold=0.005*sin(12*a+4*y+suit.phase)+0.004*cos(7*a-6*y)
            let tuck=abs(sin(a))
            let slack=exp(-pow((y-0.204)*9,2))
            let crease=sin(y*64+2.4*cos(3*a)+suit.phase)*0.006*slack
            let bias=0.12*tuck+0.035*cos(3*a+suit.phase)+0.024*sin(a)*swing
            let ridge=exp(-pow((y-0.259-bias)*32,2))
            let valley=exp(-pow((y-0.235-bias)*36,2))
            let tension=(0.007*ridge-0.005*valley)*(0.46+tuck*0.54)
            let pleat=(fold*(1-0.62*chest)+crease+tension)*(1-neck)
            let w:Float=0.157+0.046*shoulder-0.129*neck+0.053*lap
            let z:Float=0.108+0.022*chest-0.010*shoulder-0.047*neck+0.052*lap
            let x=sin(a),front=cos(a)
            let drape=lap*(0.014*sin(a*3+suit.phase)+0.021*swing*x)
            let depth=front*(z+ease+pleat)*(1+0.22*x*x)
            let step=0.038*lap*swing*x
            return V(x*(w+ease+pleat),y+drape+neck*(breath-0.017*front),depth+step+0.014*lap+crouch*lap*0.065)
        }
        let begin=start
        for i in 0...rows {
            let y=hem+(0.576-hem)*Float(i)/Float(rows)
            for j in 0...n {
                let a=Float(j)*tau/Float(n)
                let underarm=pow(abs(sin(a)),6)*exp(-pow((y-0.38)*9,2))
                let shade=1-0.29*underarm-0.14*exp(-pow((y-0.154)*22,2))
                add(cut(a,y),dir(a),suit.coat*shade,33,0.18*a,y)
            }
        }
        cotton(begin,n,rows+1)
        func band(_ bottom:Float,_ top:Float,_ inset:Float,_ color:V){
            let k=start
            for row in 0...4 {
                let u=Float(row)/4
                for j in 0...n {
                    let a=Float(j)*tau/Float(n)
                    let h=bottom+(top-bottom)*u+(top>0.5 ? 0.0015:0.006)*sin(2*a+suit.phase)
                    let p=cut(a,h,inset+0.003*sin(u*3.14))
                    add(p,dir(a),color*(row==0 ? 0.66:row==4 ? 1.11:1),33,a*0.18,h)
                }
            }
            cotton(k,n,5)
        }
        func lapel(_ s:Float,_ end:Float,_ startAngle:Float,_ finish:Float,_ width:Float,_ offset:Float,_ dye:V) {
            let k=start,m=detail ? 26:10
            for i in 0...m {
                let u=Float(i)/Float(m),h=0.576+(end-0.576)*u
                // Transfer more of the facing's width onto the chest, rather
                // than following a constant angle over the clavicle.
                let v:Float=end<0.4 ? u+0.095*sin(Float.pi*u)*(1-u):u
                let a=startAngle+(finish-startAngle)*v
                for j in 0...4 {
                    let f=Float(j)/4
                    let underlap:Float=end>0.3 && startAngle>0 ? 1-0.52*smooth(0.80,1,u):1
                    let angle=s*(a+(f-0.5)*width*underlap)
                    let p=cut(angle,h,offset+sin(f*3.14)*0.005)
                    let c=j==0 ? dye*0.50:j==4 ? dye*1.14:dye
                    add(p,dir(angle),c,33.25,f*0.046,h)
                }
            }
            cotton(k,4,m+1,south)
        }
        if suit.modern {
            band(suit.collar==1 ? 0.535:0.55,0.578,0.007,suit.trim)
            band(hem+0.004,hem+0.03,0.005,suit.trim)
            if suit.worker {
                lapel(1,hem+0.009,0,0,0.14,0.008,suit.coat)
                if detail {
                    let button=suit.collar==1 ? suit.belt*1.36:suit.trim
                    for j in 0...5 {
                        oval(cut(0,0.51-Float(j)*0.096,0.016),V(0.006,0.006,0.003),button,7,8)
                    }
                }
                if detail {
                    let k=start
                    for i in 0...8 {
                        let h=0.288+Float(i)*0.016
                        for j in 0...8 {
                            let angle = -0.73+Float(j)*0.065
                            let point=1-abs(Float(j-4))*0.25
                            let bottom=h-point*0.011*(1-smooth(0.29,0.31,h))
                            let fill=0.003+0.005*point
                            let lip:Float=i==7 ? 0.006:0
                            let edge:Float=i==8 ? 1.085:i==7 ? 0.85:i==0 ? 0.72:0.96
                            add(cut(angle,bottom,fill+lip),dir(angle),suit.coat*edge,33,angle*0.18,h)
                        }
                    }
                    cotton(k,8,9,south)
                }
                // Folded shirt points stand off the chest and turn over the
                // neck band. A pointed tip and the outer edge share the fold.
                let drop:Float=suit.collar==0 ? 0.464:0.478
                let opening:Float=suit.collar==2 ? 0.42:0.33
                for side:Float in [-1,1] {
                    let k=start,m=detail ? 12:6
                    for i in 0...5 {
                        let u=Float(i)/5
                        for j in 0...m {
                            let f=Float(j)/Float(m)
                            let a0=opening+(1.92-opening)*f
                            let a1=0.41+1.19*f
                            let angle=side*(a0+(a1-a0)*u)
                            let y1=drop+0.064*sqrt(f)
                            let h=0.578+(y1-0.578)*u
                            let turn=0.008*sin(3.14*u)+0.003*sin(3.14*f)
                            let clearance=0.013+turn+0.005*(1-f)*u
                            let color=suit.coat*(i==5 ? 0.88:j==0 ? 1.18:1.06)
                            add(cut(angle,h,clearance),dir(angle),color,33.25,0.046*u,f*0.17)
                        }
                    }
                    cotton(k,m,6,south)
                }
            } else if suit.collar==1 {
                lapel(1,0.44,0,0,0.097,0.009,suit.trim)
                if detail {oval(cut(0,0.475,0.018),V(0.006,0.006,0.003),suit.belt,7,8)}
            }
        } else {
            band(hem+0.003,hem+0.019,0.006,suit.trim)
            band(0.552,0.58,0.004,suit.trim)
            lapel(1,0.388,0.77,0.063,0.31,0.009,suit.trim)
            lapel(-1,0.111,0.77,-1.05,0.32,0.019,suit.trim)
            lapel(-1,0.126,0.91,-0.91,0.048,0.026,suit.coat*1.34)
            band(0.073,suit.worker ? 0.148:0.177,0.034,suit.belt)
            band(0.099,0.112,0.043,suit.belt*1.19)
            if detail {
                // The waist tie ends under the outside layer, off centre.
                let tied=cut(-1.08,0.106,0.043)
                oval(tied,V(0.022,0.021,0.029),suit.belt,9,10)
                for j in 0...1 {
                    let k=start
                    for i in 0...8 {
                        let u=Float(i)/8
                        for b in 0...3 {
                            let a = -1.08+u*(j==0 ? -0.09:0.25)+Float(b-1)*0.033
                            let y=0.108-u*(j==0 ? 0.134:0.157)
                            add(cut(a,y,0.046-0.018*u),dir(a),suit.belt*1.13,33,a*0.18,y)
                        }
                    }
                    cotton(k,3,9,south)
                }
            }
        }
    }
}

extension Mesh {
    // Bend the existing hand along the cup wall. The thumb stays on the
    // near side of the rim, opposite the remaining fingers.
    func grip(_ name:String,_ wrist:V,_ sip:Float,_ closed:Float,_ reach:V?=nil,_ relative:Float=1,arm:V?=nil){
        let source=Surface.get(name),k=start
        let axis=normalize(V(0,1,-0.70*sip))
        let along=cross(east,axis)
        let cup=wrist+V(-0.068,0.033,0.018)*relative
        let radial=0.5227*east+0.8525*along
        let u=smooth(0,0.88,closed)*0.79
        let alongHand=reach ?? arm.map{normalize((1-u)*$0+u*radial)} ?? -up
        let side=normalize(cross(alongHand,abs(alongHand.x)>0.98 ? up:east))
        let open=simd_float3x3(columns:(-cross(side,alongHand),-alongHand,-side))
        for vertex in source.vertices {
            let q=vertex.p.xyz*0.88
            let progress=max(0,-q.y)
            let thumb=smooth(0.012,0.034,q.x)*(1-smooth(-0.051,-0.021,q.z))
            let angle = -0.55+progress*(14.6-17.2*thumb)
            let outward=east*cos(angle)+along*sin(angle)
            let tangent=along*cos(angle)-east*sin(angle)
            let wrap=smooth(0,0.043,progress)*closed
            let level = -q.z*0.74-0.02*(1-wrap)
            let thickness:Float=0.061-min(q.x,0.016)*0.75-0.004*smooth(0.06,0.14,progress)
            let curled=cup+(outward*thickness+axis*level)*relative
            let start=wrist+open*q
            let n=vertex.n.xyz
            let normal=normalize((-n.x*outward-n.y*tangent-n.z*axis)*closed+open*n*(1-closed))
            var tip=start*(1-wrap)+curled*wrap
            if reach != nil {
                // Contact around the ceramic cup. Free fingers can still pass
                // beneath the base and above the rim during the approach.
                let d=(tip-cup)/relative
                let h=dot(d,axis)
                if h > -0.045 && h<0.045 {
                    let radial=d-axis*h,radius=length(radial)
                    let wall:Float=h<0.03 ? 0.034+(h+0.045)*(0.014/0.075):0.048+0.20*(h-0.030)
                    let blend=smooth(0,0.75,closed)*smooth(-0.045,-0.042,h)
                    if radius>1e-6 {tip+=radial*(max(0,wall-radius)/radius)*blend*relative}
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
    func relaxedHand(_ name:String,_ wrist:V,_ forearm:V,_ sign:Float,_ bend:Float,_ supporting:Bool,_ spread:Float=0){
        let mesh=Surface.get(name),begin=start
        let tangent=normalize(cross(forearm,abs(forearm.x)>0.99 ? up:east))
        let across=cross(tangent,forearm)
        let palm=supporting ? tangent:-across*sign
        let lateral=supporting ? across*sign:-tangent
        let roll:Float=supporting ? (name=="maleHand" ? 0.50:0.45):0.58*sign*spread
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
            add(wrist+basis*p,basis*n,vertex.c.xyz,vertex.n.w)
        }
        detailHand(begin)
        for index in mesh.indices {i.append(begin+index)}
    }

    func teaCup(_ center:V,_ sip:Float,_ fill:Float){
        let axis=normalize(V(0,1,-0.70*sip))
        let glaze=rgb(0xf1f1dc)
        let tangent=cross(east,axis)
        let rings:[(Float,Float)]=[(-0.045,0),(-0.045,0.034),(0.030,0.048),(0.036,0.049),(0.044,0.051),(0.045,0.046),(-0.039,0.031),(-0.039,0)]
        for j in 1..<rings.count {
            let l=rings[j-1],h=rings[j]
            for k in 0..<32 {
                let x=Float(k)*tau/32,z=Float(k+1)*tau/32
                let p=east*cos(x)+tangent*sin(x),q=east*cos(z)+tangent*sin(z)
                let low=center+axis*l.0,high=center+axis*h.0
                // At a pole the first two corners coincide. Use a triangle
                // fan with an explicit normal instead of normalizing zero.
                let color=j==3 ? rgb(0x345676):glaze
                let first=start
                if l.1==0 || h.1==0 {
                    let bottom=l.1==0
                    let mid=bottom ? low:high,normal=bottom ? -axis:axis
                    let radius=max(l.1,h.1)
                    add(mid,normal,color,7)
                    add(mid+(bottom ? p:q)*radius,normal,color,7)
                    add(mid+(bottom ? q:p)*radius,normal,color,7)
                    i += [first,first+1,first+2]
                } else {
                    let rise=h.0-l.0,run=h.1-l.1
                    let n=normalize(p*rise-axis*run),m=normalize(q*rise-axis*run)
                    add(low+p*l.1,n,color,7);add(high+p*h.1,n,color,7)
                    add(high+q*h.1,m,color,7);add(low+q*l.1,m,color,7)
                    face(first,first+1,first+2,first+3)
                }
            }
        }
        // Open top. The water surface remains horizontal within the angled rim.
        let h=0.039-(1-fill)*0.017-0.03*sip
        let water=center+axis*h
        if fill>0.01 {rod(water,water+up*0.002,0.043,0.043,rgb(0x76b7bf),7,32)}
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
