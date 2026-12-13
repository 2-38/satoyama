import simd
import Foundation

// Garment cut in metres, local to the skeleton before age rescaling.
// Material 33 carries cloth coordinates instead of plant wind/occlusion.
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
                    v[k].n=F(normalize(n)*(dot(n,reference)>0 ? 1:-1),33)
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
        let n=detail ? 18:10
        let count=detail ? 22:10
        let begin=start
        var transverse=east
        for i in 0...count {
            let t=Float(i)/Float(count)
            let bend=smooth(0.36,0.64,t)
            let at=joint+(upper*(1-bend)+lower*bend)*(2*t-1)
            let axial=normalize(normalize(upper)*(1-bend)+normalize(lower)*bend)
            transverse=normalize(transverse-axial*dot(transverse,axial))
            let radial=cross(transverse,axial)
            let cuff=smooth(0.84,0.94,t)
            let cap=1-smooth(0,0.125,t)
            var radius:Float=leg ? 0.095-0.027*t:0.084-0.026*t
            if leg {radius+=0.009*sin(t*tau)-0.013*cuff}
            else {radius+=0.011*sin(t*3.14)-0.010*cuff}
            if !outfit.modern {radius+=0.013*smooth(0.5,0.8,t)*(1-cuff)}
            if !leg {
                radius*=0.2+0.8*sqrt(max(0,1-cap*cap))
                if outfit.modern {radius*=0.89}
            }
            let pinch=exp(-pow((t-0.51)*6,2))
            let col=leg ? outfit.trousers:outfit.coat
            for j in 0...n {
                let a=Float(j)*tau/Float(n)
                let direction=cos(a)*transverse+sin(a)*radial
                let compression=max(0,dot(direction,normalize(lower)-normalize(upper)))
                let gather=0.0015+0.007*pinch*(0.28+flex+compression)+0.005*exp(-pow(12*(t-0.82),2))
                let fold=gather*sin(49*t+side*2.2*cos(a)+outfit.phase)+0.003*cos(6*a+3*t)
                let fall:Float=leg ? 0.007:0.012
                var p=at+direction*(radius+fold)
                p.y-=fall*(1-cuff)*(1-cap)*(1-direction.y)
                if !leg {p.y+=cap*0.057;p.x-=cap*side*0.039}
                let shade:Float=1-0.18*compression*pinch-0.10*cap+fold*5
                let fabric=(!leg && cuff>0.75) ? outfit.trim:col
                add(p,direction,fabric*shade,33,a*0.078,t*(leg ? 0.83:0.55))
            }
        }
        cotton(begin,n,count+1)
        let axis=normalize(lower)
        let radius:Float=leg ? 0.056:0.049
        rod(end-axis*0.013,end+axis*0.002,radius+0.004,radius,leg ? outfit.trousers:outfit.trim,9,n)
    }
    func jacket(_ suit:Outfit,_ detail:Bool,_ swing:Float,_ crouch:Float,_ breath:Float) {
        let n=detail ? 38:16
        let rows=detail ? 26:12
        let hem:Float=suit.modern ? -0.044:suit.child ? -0.092:-0.132
        func cut(_ a:Float,_ y:Float,_ ease:Float=0)->V {
            let shoulder=smooth(0.31,0.503,y),neck=smooth(0.491,0.577,y)
            let lap=(1-smooth(hem,0.116,y))*(suit.modern ? 0.72:1)
            let chest=smooth(0.10,0.34,y)
            let fold=0.005*sin(12*a+4*y+suit.phase)+0.004*cos(7*a-6*y)
            let crease=sin(y*65+2*cos(3*a)+suit.phase)*0.006*exp(-pow((y-0.21)*9,2))
            let tension=0.0038*sin(65*y+7*cos(3*a)+suit.phase)*exp(-pow((y-0.31)*7,2))
            let pleat=(fold+crease+tension)*(1-neck)
            let w:Float=0.170+0.034*shoulder-0.131*neck+0.063*lap
            let z:Float=0.122+0.018*chest-0.021*shoulder-0.044*neck+0.062*lap
            let x=sin(a),front=cos(a)
            let drape=lap*(0.014*sin(a*3+suit.phase)+0.021*swing*x)
            let depth=front*(z+ease+pleat)*(1+0.22*x*x)
            let step=0.038*lap*swing*x
            return V(x*(w+ease+pleat),y+drape+neck*breath-0.022*neck*front,depth+step+0.014*lap+crouch*lap*0.065)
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
                    let h=bottom+(top-bottom)*u+0.006*sin(2*a+suit.phase)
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
                let a=startAngle+(finish-startAngle)*u
                for j in 0...4 {
                    let f=Float(j)/4
                    let angle=s*(a+(f-0.5)*width)
                    let p=cut(angle,h,offset+sin(f*3.14)*0.005)
                    let c=j==0 ? dye*0.50:j==4 ? dye*1.14:dye
                    add(p,dir(angle),c,33,f*0.046,h)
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
                        let h=0.293+Float(i)*0.016
                        for j in 0...8 {
                            let angle = -0.73+Float(j)*0.065
                            add(cut(angle,h,0.012),dir(angle),suit.coat*(i>6 ? 0.75:0.95),33,angle*0.18,h)
                        }
                    }
                    cotton(k,8,9,south)
                }
                let drop:Float=suit.collar==0 ? 0.482:0.505
                let opening:Float=suit.collar==2 ? 0.40:0.29
                for side:Float in [-1,1] {lapel(side,drop,0.88,opening,0.52,0.012,suit.trim)}
            } else if suit.collar==1 {
                lapel(1,0.44,0,0,0.097,0.009,suit.trim)
                if detail {oval(cut(0,0.475,0.018),V(0.006,0.006,0.003),suit.belt,7,8)}
            }
        } else {
            band(hem+0.003,hem+0.019,0.006,suit.trim)
            band(0.552,0.58,0.004,suit.trim)
            lapel(1,0.388,0.77,-0.03,0.31,0.009,suit.trim)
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
    func grip(_ name:String,_ wrist:V,_ sip:Float,_ closed:Float){
        let source=Surface.get(name),k=start
        let axis=normalize(V(0,1,-0.70*sip))
        let along=cross(east,axis)
        let cup=wrist+V(-0.068,0.033,0.018)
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
            let curled=cup+outward*thickness+axis*level
            let start=wrist+V(-q.x,q.y,-q.z)
            let n=vertex.n.xyz
            let normal=normalize((-n.x*outward-n.y*tangent-n.z*axis)*closed+V(-n.x,n.y,-n.z)*(1-closed))
            add(start*(1-wrap)+curled*wrap,normal,vertex.c.xyz,vertex.n.w)
        }
        for i in source.indices {self.i.append(k+i)}
    }
}

// Local hand assets use -Y along the fingers, +X towards the palm and
// -Z on the thumb side. Rotate distal joints first about the crease lines.
// Flexion and reach are artistic parameters, independent of simulation state.
extension Mesh {
    func relaxedHand(_ name:String,_ wrist:V,_ forearm:V,_ sign:Float,_ bend:Float,_ supporting:Bool){
        let mesh=Surface.get(name),begin=start
        let tangent=normalize(cross(forearm,east))
        let across=cross(tangent,forearm)
        let palm=supporting ? tangent:-across*sign
        let lateral=supporting ? across*sign:-tangent
        let basis=simd_float3x3(columns:(palm,-forearm,lateral))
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
            p.x-=thumb*0.009
            add(wrist+basis*p,basis*n,vertex.c.xyz,vertex.n.w)
        }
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
                quad(low+p*l.1,low+q*l.1,high+q*h.1,high+p*h.1,j==3 ? rgb(0x345676):glaze,7)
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
    func armPose(_ shoulder:V,_ target:V,_ sign:Float)->(elbow:V,wrist:V) {
        let span=target-shoulder
        let radius=length(span)
        let direction=radius>0.0001 ? span/radius:-up
        let d=max(0.052,min(radius,0.558))
        let pole=V(0.14*sign,-0.28,-0.19)
        let perp=pole-direction*dot(pole,direction)
        let bend=length_squared(perp)>0.0001 ? normalize(perp):normalize(cross(direction,east))
        let upper:Float=0.296,lower:Float=0.268
        let along=(upper*upper-lower*lower+d*d)/(2*d)
        let away=sqrt(max(0,upper*upper-along*along))
        return (shoulder+direction*along+bend*away,shoulder+direction*d)
    }
}
