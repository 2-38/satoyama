import Foundation
import simd

// A 5 mm lattice about the eye centres. The same field deforms the low
// mesh, the close skin and every attachment, including the mouth axes.
// Coordinates in the data are in micrometres, displacements here in m.
struct FacialGrowth:Sendable {
    private static let row=21, plane=21*37, volume=21*37*26
    private static let field:[V]={
        guard let url=satoyamaBundle.url(forResource:"growth",withExtension:"bin",subdirectory:"Assets"),
              let data=try? Data(contentsOf:url),data.count==4*volume*6 else {return []}
        return data.withUnsafeBytes { bytes in
            func metres(_ offset:Int)->Float {
                Float(bytes.loadUnaligned(fromByteOffset:offset,as:Int16.self))*0.000001
            }
            return stride(from:0,to:data.count,by:6).map {i in V(metres(i),metres(i+2),metres(i+4))}
        }
    }()

    // Centred differences at shared corners give a continuous normal
    // field even as a highlighted cheek passes over a cell edge.
    private struct Slope {
        let x,y,z:V
        @inline(__always) static func blend(_ a:Slope,_ b:Slope,_ t:Float)->Slope {
            Slope(x:a.x+(b.x-a.x)*t,y:a.y+(b.y-a.y)*t,z:a.z+(b.z-a.z)*t)
        }
    }
    private static let slopes:[Slope]={
        field.indices.map {i in
            let x=i%row,y=i%plane/row,z=i%volume/plane
            func partial(_ step:Int,_ j:Int,_ maxIndex:Int)->V {
                if j==0 || j==maxIndex {return .zero}
                return (field[i+step]-field[i-step])*100
            }
            var across=partial(1,x,20)
            if x==0 {across.x=field[i+1].x*200}
            return Slope(x:across,y:partial(row,y,36),z:partial(plane,z,25))
        }
    }()
    let gain:Float
    private let start:Int
    init?(_ female:Bool,_ age:Int) {
        let child=age<18
        gain=child ? 1-smooth(4,18,Float(age)):smooth(30,84,Float(age))
        guard gain>0 && !Self.field.isEmpty else {return nil}
        start=Self.volume*((female ? 2:0)+(child ? 1:0))
    }

    struct Sample {
        let offset,dx,dy,dz:V
        @inline(__always) func transform(_ n:V)->V {
            let x=east+dx,y=up+dy,z=south+dz
            let q=cross(y,z)*n.x+cross(z,x)*n.y+cross(x,y)*n.z
            return length_squared(q)>1e-12 ? normalize(q):n
        }
    }

    @inline(__always) func sample(_ p:V,_ needNormal:Bool)->Sample? {
        let r=V(abs(p.x),p.y,p.z)*200+V(0,27,14)
        guard r.x<20,r.y>=0,r.y<36,r.z>=0,r.z<25 else {return nil}
        let x=Int(r.x),y=Int(r.y),z=Int(r.z)
        let k=start+z*Self.plane+y*Self.row+x
        let fx=r.x-Float(x),fy=r.y-Float(y),fz=r.z-Float(z)
        let side:Float=p.x<0 ? -1:1
        let amount=V(side,1,1)*gain
        let xy=Self.plane
        @inline(__always) func position(_ i:Int)->V {
            let a=Self.field[i],b=Self.field[i+Self.row]
            let low=a+(Self.field[i+1]-a)*fx
            let high=b+(Self.field[i+Self.row+1]-b)*fx
            return low+(high-low)*fy
        }
        let lo=position(k)
        let d=amount*(lo+(position(k+xy)-lo)*fz)
        if !needNormal {return Sample(offset:d,dx:.zero,dy:.zero,dz:.zero)}
        @inline(__always) func derivative(_ i:Int)->Slope {
            let low=Slope.blend(Self.slopes[i],Self.slopes[i+1],fx)
            let high=Slope.blend(Self.slopes[i+Self.row],Self.slopes[i+Self.row+1],fx)
            return Slope.blend(low,high,fy)
        }
        let m=Slope.blend(derivative(k),derivative(k+xy),fz)
        return Sample(offset:d,dx:m.x*amount*side,dy:m.y*amount,dz:m.z*amount)
    }
}

// Physical dimensions for the crown, lower face and orbits. The body
// grows on a separate curve: scaling the head a second time with an
// age multiplier made a five-year-old's skull larger than an adult's.
// All landmarks live in the neutral eye frame used by the growth field.
struct HeadProfile:Sendable {
    private let skull,cheeks,orbit,forehead,chin,front,back:Float
    private let widening,lift,advance,early,tender,suckling:Float
    let apparent:Float
    // This is a visual reading of the existing five facial loci. Give
    // each allele a broad and a curved response, then combine the pair
    // symmetrically. A child can inherit the shape of a lip without
    // also inheriting the whole jaw. No new draws in the family clock.
    private struct Features:Sendable {
        let height,angle,pad,point,bridge,alar,span,lip:Float
        let skew,edge,arc:Float
        let cant,width,raise,fold:Float
        init(_ genes:Inheritance) {
            func traits(_ index:Int)->V {
                let a=genes.genes[index*2]*2-1,b=genes.genes[index*2+1]*2-1
                func bend(_ v:Float)->V {
                    V(v,sin(v*4.65),cos(v*tau)-cos(v*Float.pi))
                }
                return (bend(a)+bend(b))*0.5
            }
            func limit(_ x:Float)->Float {min(1,max(-1,x))}
            let e=traits(0),b=traits(1),n=traits(2),c=traits(3),j=traits(4)
            height=limit(-0.66*b.x-0.43*c.x+0.45*j.z-0.23*e.y)
            angle=limit(0.68*j.x-0.55*b.y+0.27*c.z)
            pad=limit(0.63*c.x-0.69*j.y-0.33*b.z)
            point=limit(0.71*n.y+0.41*j.x+0.26*b.z)
            bridge=limit(0.48*n.x+0.78*e.y-0.24*c.z)
            alar=limit(0.43*e.x-0.71*b.y-0.28*n.z)
            span=limit(-0.61*c.y+0.54*j.x+0.32*e.z)
            lip=limit(-0.61*j.y+0.26*n.z-0.53*n.x)
            skew=limit(0.74*c.y-0.44*b.y+0.26*e.z)
            edge=limit(0.67*j.y+0.68*e.y-0.39*c.x)
            arc=limit(0.74*e.x-0.58*c.z+0.31*b.y)
            cant=limit(0.73*e.y-0.61*b.x+0.34*c.z)
            width=limit(0.76*b.y+0.49*j.x-0.4*n.y)
            raise=limit(0.59*e.z-0.35*c.y+0.45*b.x)
            fold=limit(0.82*e.x+0.57*j.y-0.32*n.z)
        }
    }
    private let style:Features
    private let tail:V
    let upperLid:P
    private let woman:Bool
    private let force,adult,perioral:Float
    init(_ member:Resident,_ tick:Int,_ youth:Float,_ size:Float) {
        let age=max(0,Float(tick-member.born)/Float(yearTicks))
        let f=member.female
        woman=f
        let traits=Features(member.inherited)
        style=traits
        force=0.35+0.65*smooth(0.5,15,age)
        early=1-smooth(0.35,8.7,age)
        suckling=1-smooth(-0.6,4.6,age)
        tender=1-smooth(5,17.5,age)
        let mature=smooth(35,78,age)
        adult=smooth(6,19,age)
        perioral=0.7*smooth(24,58,age)+0.3*smooth(42,81,age)
        let cant:Float=(f ? 0.00026:-0.00017)+0.00129*traits.cant-0.00037*mature
        let spanWidth:Float=(f ? 0.00037:0.00048)+0.00157*traits.width-0.00027*mature
        tail=V(spanWidth*force+0.00088*tender,cant*force,0.000163*traits.pad*force)
        let liftLid=(0.00123*traits.raise-0.00043*mature)*force
        upperLid=P(liftLid+0.00116*tender,traits.fold*force-0.47*tender)
        // Artist's guides in mm. Breadth excluding ears, back to nose,
        // brow line to vertex, and eye centres to chin. Vary the vault
        // with the family independently of jaw and cheek expression.
        let ages:[Float]=[0,1,3,6,10,14,18]
        let roof:[F]=[
            F(112,141,71,59),F(129,161,84,71),F(140,177,92,83),
            F(146,187,99,94),F(149,194,103,101),
            f ? F(152,202,106,108):F(155,206,108,111),
            f ? F(153,206,107,111):F(159,218,111,120)]
        let spans:[P]=[P(95,41),P(107,47),P(116,51),P(124,55.5),P(130,58.5),
                       f ? P(135,60):P(138,61),f ? P(138,62):P(144,64)]
        var k=0
        while k<ages.count-2 && age>ages[k+1] {k+=1}
        let t=sat((age-ages[k])/(ages[k+1]-ages[k]))
        let guide=roof[k]+(roof[k+1]-roof[k])*t
        let span=spans[k]+(spans[k+1]-spans[k])*t
        let width=guide.x*(1+0.066*(member.inherited[3]-0.5))
        let depth=guide.y*(1+0.041*(member.inherited[2]-0.5))
        widening=1+0.084*youth
        let horizontal=size*widening
        skull=width/((f ? 147.1:149.6)*horizontal)
        cheeks=span.x/((f ? 142:143)*horizontal)
        orbit=span.y/((f ? 63:63.4)*horizontal)
        forehead=guide.z/((f ? 105.5:110.7)*size)
        chin=guide.w*(1+0.063*traits.height*force)/((f ? 108.6:123.1)*size)
        // Back and front halves are scaled about the eye plane, not
        // about the chin. Keep some projection at the lips in profile.
        front=span.x/((f ? 136:144)*horizontal)
        back=(depth/horizontal-front*(f ? 35.4:37.1))/(f ? 160.9:182.2)
        // The head is proportionally much larger at birth. Keep the
        // chin above the collar, letting the vault grow behind the eyes.
        let depthToChin=chin*(f ? 0.1086:0.1231)
        lift=max(0.009*youth,min(0.085,depthToChin-0.125)*tender)
        advance=0.06225*max(0,back-1.16)*tender
        apparent=(guide.z+guide.w)/230
    }

    // Centre of the protruding part of the lower lip in a resting
    // expression. Transform it with the same nod, age field and chin
    // proportions as the face. Do not sample meshes at walking distance.
    func drinkingPoint(_ female:Bool,_ age:Int,_ youth:Float,_ t:Float)->V {
        let yaw=0.053*sin(t*1.4)
        let rest:V=female ? V(0,-0.074,0.02299):V(0,-0.0814,0.02614)
        var p=simd_quatf(angle:yaw,axis:up).act(rest)
        if let a=FacialGrowth(female,age)?.sample(p,false) {p+=a.offset}
        p.z-=0.0039*youth*smooth(0.05,0.1,-p.y)
        _=fit(&p,nil)
        // Allow room at the rim when the free edge has rolled in.
        let bevel:Float=0.000124+(female ? 0.00015*perioral:0)
        return p+V(0,0.72,0.087+bevel)
    }

    // Differentiable weights. Along with a scalar value carry its
    // gradient in the neutral frame. This keeps the normals consistent
    // through the round of the cheek, the temple and the neck seam.
    private struct Weight {
        var value:Float
        var gradient:V
        init(_ start:Float,_ end:Float,_ x:Float,_ axis:V) {
            let t=sat((x-start)/(end-start))
            value=t*t*(3-2*t)
            gradient=axis*((6*t*(1-t))/(end-start))
        }
        init(_ v:Float,_ d:V = .zero) {value=v;gradient=d}
        static func + (_ a:Self,_ b:Self)->Self {Self(a.value+b.value,a.gradient+b.gradient)}
        static func * (_ a:Self,_ b:Self)->Self {
            Self(a.value*b.value,a.gradient*b.value+b.gradient*a.value)
        }
        func mix(_ a:Self,_ b:Self)->Self {
            let d=b.value-a.value
            return Self(a.value+value*d,a.gradient+(b.gradient-a.gradient)*value+gradient*d)
        }
    }
    // Pack four cubic windows for the same vertex. In the brow band
    // we need all eight values and all eight slopes for each normal.
    private struct Envelope {
        let t,dt:V
        init(_ a:V,_ b:V,_ x:V) {
            let z=simd_clamp((x-a)/(b-a),V.zero,V(repeating:1))
            t=z*z*(3-2*z)
            dt=6*z*(1-z)/(b-a)
        }
    }
    func fit(_ p:inout V,_ surface:V?)->V? {
        // Above the expression masks we only need the two vault
        // scales and the transition across the back of the skull.
        if p.y>=0.055 || (p.y>=0.024 && p.z <= -0.084) {
            let x=Weight(p.x*skull,east*skull)
            let y=Weight(p.y*forehead+lift,up*forehead)
            let rear=Weight(-0.018,-0.112,p.z,south)
            let z=Weight(p.z,south)*rear.mix(Weight(front),Weight(back))
            return orient(&p,surface,x,y,z)
        }
        let s:Float=p.x<0 ? -1:1
        let a=Envelope(V(0.053,0.055,0.024),V(-0.027,0.017,-0.045),V(p.y,abs(p.y),p.y))
        let b=Envelope(V(0.073,-0.084,-0.018),V(0.038,-0.009,-0.112),V(abs(p.x),p.z,p.z))
        let side=Weight(b.t.x,east*(s*b.dt.x))
        let mask=Weight(b.t.y,south*b.dt.y)
        let cheek=mask*Weight(a.t.x,up*a.dt.x)
        let middle=side*mask*Weight(a.t.y,(p.y<0 ? -up:up)*a.dt.y)
        let jaw=Weight(a.t.z,up*a.dt.z)
        let rear=Weight(b.t.z,south*b.dt.z)
        let width=middle.mix(cheek.mix(Weight(skull),Weight(cheeks)),Weight(orbit))
        var x=Weight(p.x,east)*width
        var y=Weight(p.y,up)*jaw.mix(Weight(forehead),Weight(chin))+Weight(lift)
        var z=Weight(p.z,south)*rear.mix(Weight(front),Weight(back))
        if early>0 {
            // Keep the eyelid margins, nape and jaw hinge unaffected.
            // Young cheeks are full nearer the mouth. The bridge and
            // lower face acquire projection independently of the vault.
            let a=abs(p.x),right=east*s
            let forward=Weight(-0.058,0.006,p.z,south)
            let cheek=Weight(0.014,0.046,a,right)*Weight(0.080,0.061,a,right)
            let low=Weight(-0.014,-0.064,p.y,up)*Weight(-0.128,-0.061,p.y,up)
            let plump=cheek*forward*low
            let lips=Weight(0.049,0.023,a,right)*Weight(-0.037,-0.067,p.y,up)
            let width=lips*Weight(-0.116,-0.084,p.y,up)
            let root=Weight(-0.009,-0.035,p.y,up)*Weight(-0.062,-0.041,p.y,up)
            let flare=root*Weight(0.035,0.021,a,right)*Weight(0.001,0.015,p.z,south)
            let inner=Weight(0.022,0.006,a,right)
            let bridge=inner*Weight(0.017,-0.013,p.y,up)*Weight(-0.066,-0.041,p.y,up)
            let prominence=Weight(0.006,0.038,p.z,south)
            let soft=Weight(0.010,-0.059,p.y,up)*Weight(0.052,0.025,a,right)
            // A short nose still has a wing. Keep the corners of
            // the mouth apart as the jaw shortens in profile.
            let cheeks=plump*Weight(0.014)+width*forward*Weight(woman ? 0.087:0.065)
            x=x+x*Weight(early)*(cheeks+flare*Weight(0.093))
            let dome=bridge*Weight(0.019,0.037,p.z,south)
            let relief=bridge*prominence*Weight(-0.00216)+plump*Weight(0.00312)+dome*Weight(0.00214)
            let muzzle=lips*forward*Weight(-0.00147)
            z=z+Weight(early*front)*(relief+muzzle+soft*forward*Weight(-0.0023))
            // The infant buccal pad continues into the mandibular
            // border. Lower the maximum roundness gradually away from
            // the malar eminence. The eyelids and teeth move together
            // with the rest of their neighbourhood.
            if p.y < -0.009 && p.y > -0.129 && p.z > -0.081 {
                let top=Weight(-0.009,-0.046,p.y,up)*Weight(-0.088,-0.043,p.y,up)
                let low=Weight(-0.023,-0.085,p.y,up)*Weight(-0.129,-0.089,p.y,up)
                let side=Weight(0.011,0.045,a,right)*Weight(0.081,0.067,a,right)
                let roll=Weight(-0.012,-0.053,p.y,up)*Weight(-0.098,-0.061,p.y,up)
                let seat=Weight(-0.065,-0.020,p.z,south)*Weight(0.018,-0.017,p.z,south)
                let plane=Weight(-0.081,-0.017,p.z,south)
                let g=Weight(early)*plane
                let rim=Weight(0.064,0.031,a,right)*Weight(0.006,0.023,a,right)
                let length:Float=woman ? 0.067:0.076
                let mouth=Weight(-0.043,-length,p.y,up)*Weight(-0.112,-length,p.y,up)
                let middle=Weight(0.046,0.019,a,right)
                let frontMask=Weight(-0.036,0.017,p.z,south)
                let tuck=Weight((woman ? -0.00483:-0.00333)*front)
                let contour=Weight(0.031,0.056,a,right)
                let fill=roll*seat*contour
                let sidewall=fill*Weight((woman ? 0.00312:0.00047)*front)
                x=x+g*Weight(s)*side*(top*Weight(-0.00118*front)+low*tuck+sidewall)
                y=y+g*(side*low*Weight(-0.00143*chin)+middle*mouth*Weight(0.00165*chin)*frontMask)
                let malar=side*top*Weight(-0.00212)
                let pad=low*(side*Weight(0.00213)+rim*Weight(0.00341))
                z=z+g*Weight(front)*(malar+pad)
            }
        }
        if tender>0 && p.y<0.042 && p.z > -0.065 {
            // In childhood the distance across the eyes is already a
            // large fraction of the adult measure. Width at the mouth
            // and the projection of the nasal cartilage lag behind.
            let h=abs(p.x),axis=east*s
            let fore=Weight(-0.065,0.003,p.z,south)
            let gain=Weight(tender*front)
            let round=Weight(-0.012,-0.055,p.y,up)*Weight(-0.128,-0.078,p.y,up)
            let side=Weight(0.021,0.051,h,axis)*Weight(0.081,0.061,h,axis)
            let apples=Weight(0.009,0.031,h,axis)*Weight(0.066,0.042,h,axis)
            let lower=Weight(-0.045,-0.076,p.y,up)*Weight(-0.134,-0.087,p.y,up)
            let hollow=Weight(-0.018,-0.055,p.y,up)*Weight(-0.098,-0.06,p.y,up)
            let top=Weight(0.042,0.024,p.y,up)*Weight(0.004,0.017,p.y,up)
            let brow=Weight(0.082,0.048,h,axis)*top
            let cheek=Weight(0.00219+0.00164*early)
            let cheekSide=Weight(0.00203-0.00024*early)
            let hinge=Weight(0.022,0.053,h,axis)
            x=x+gain*fore*Weight(s)*(side*round*cheek+hinge*lower*cheekSide)
            let pads=round*side*Weight(0.00164)+hollow*apples*Weight(0.00123)
            z=z+gain*fore*(pads+lower*Weight(0.00119)+brow*Weight(-0.00103-0.00067*early))
            // Smooth the child outer upper-eyelid hood into the lateral
            // orbital rim: gently relax the lateral puff and fill the
            // temple transition without touching the lid margin.
            let lidPuffX=Weight(0.034,0.041,h,axis)*Weight(0.049,0.043,h,axis)
            let lidPuffY=Weight(0.0025,0.0075,p.y,up)*Weight(0.0185,0.012,p.y,up)
            let lidPuffZ=Weight(0.000,0.007,p.z,south)
            let rimFillX=Weight(0.0415,0.049,h,axis)*Weight(0.064,0.054,h,axis)
            let rimFillY=Weight(0.0005,0.0065,p.y,up)*Weight(0.0205,0.013,p.y,up)
            let rimFillZ=Weight(-0.018,0.001,p.z,south)
            z=z+gain*(lidPuffX*lidPuffY*lidPuffZ*Weight(woman ? -0.00145:-0.00130)
                      + rimFillX*rimFillY*rimFillZ*Weight(woman ? 0.00115:0.00100))
            // Fullness starts below the lower eyelid and peaks well
            // below the zygoma. Keep the softer roll into the mouth
            // independent of the inherited bony breadth.
            let upper=Weight(-0.006,-0.031,p.y,up)*Weight(-0.075,-0.041,p.y,up)
            let rim=Weight(0.007,0.022,h,axis)*Weight(0.071,0.030,h,axis)
            let volume=Weight(-0.019,-0.067,p.y,up)*Weight(-0.115,-0.073,p.y,up)
            let cheekPad=Weight(0.008,0.032,h,axis)*Weight(0.074,0.039,h,axis)
            let soft=gain*fore*Weight(1-0.63*suckling)
            let fill=Weight(woman ? 0.00174:0.00146)*cheekPad
            z=z+soft*(upper*rim*Weight(woman ? 0.00189:0.00184)+volume*fill)
            let rounding=volume*Weight(0.040,0.060,h,axis)*Weight(0.078,0.064,h,axis)
            x=x+soft*rounding*Weight(s*(woman ? -0.00035:-0.00065))
            let jawBack=Weight(-0.065,-0.022,p.z,south)*Weight(0.017,-0.004,p.z,south)
            let mass=Weight(-0.003,-0.037,p.y,up)*Weight(-0.096,-0.044,p.y,up)
            let returnToEar=Weight(0.023,0.061,h,axis)*Weight(0.077,0.064,h,axis)
            let lowerTurn=Weight(woman ? -0.047:-0.053,woman ? -0.079:-0.093,p.y,up)
            let under=Weight(-0.13,-0.106,p.y,up)*Weight(0.002,0.038,h,axis)
            let underSide=Weight(0.070,0.049,h,axis)
            let jawPad=under*lowerTurn*underSide
            let edge=Weight(-0.056,-0.021,p.z,south)
            let outer=Weight(0.021,0.051,h,axis)
            x=x+soft*edge*outer*lowerTurn*Weight(-0.135,-0.103,p.y,up)*Weight(s*(woman ? -0.00185:-0.00045))
            let roundOff=Weight(-0.060,-0.029,p.z,south)*Weight(0.024,0.003,p.z,south)
            x=x+Weight(tender*s)*jawBack*mass*returnToEar*Weight(woman ? 0.00025:-0.00115)
            y=y+Weight(tender*chin)*jawPad*roundOff*Weight(woman ? 0.00176:-0.00168)
            // Round the mandibular angle farther back than the dimple
            // while keeping the plump cheek pad in front of it.
            let taper=Weight(woman ? -0.039:-0.046,woman ? -0.079:-0.086,p.y,up)
            let corner=Weight(woman ? -0.108:-0.122,woman ? -0.089:-0.093,p.y,up)
            let ramus=Weight(0.022,0.049,h,axis)*Weight(0.082,0.066,h,axis)
            let edgeFace=Weight(-0.098,-0.061,p.z,south)*Weight(0.016,-0.022,p.z,south)
            let jawRim=taper*corner*ramus*edgeFace*Weight(tender*(1-0.51*suckling))
            x=x+jawRim*Weight(s*front*(woman ? -0.0026:-0.0024))
            y=y+jawRim*Weight(chin*(woman ? 0.0012:0.00095))
            // Ground pediatric bigonial-to-bizygomatic ratio in preschool norms
            // (~0.77-0.81): gently taper the lateral lower cheek and mandibular
            // border into a soft oval chin without narrowing the zygoma or mouth.
            let ovalY=Weight(woman ? -0.044:-0.050,woman ? -0.072:-0.080,p.y,up)
                * Weight(woman ? -0.116:-0.128,woman ? -0.094:-0.102,p.y,up)
            let ovalX=Weight(0.025,0.050,h,axis)*Weight(0.084,0.064,h,axis)
            let ovalZ=Weight(-0.082,-0.046,p.z,south)*Weight(0.028,-0.008,p.z,south)
            let jawOval=ovalY*ovalX*ovalZ*Weight(tender*(1-0.55*suckling))
            x=x+jawOval*Weight(s*front*(woman ? -0.00315:-0.00445))
            y=y+jawOval*Weight(chin*(woman ? 0.00105:0.00105))
            let flank=Weight(0.005,0.021,h,axis)*Weight(0.034,0.021,h,axis)
            let upperMouth=Weight(-0.031,-0.052,p.y,up)*Weight(-0.076,-0.056,p.y,up)
            z=z+soft*(flank*upperMouth*Weight(0.00069)+jawPad*Weight(0.00193))
            // Gently fill the baked adult alar groove, nasolabial track and
            // mouth-corner dimple on young cheeks using wide, smooth cushions
            // so the nose wing flows seamlessly into the plump buccal fat pad.
            let youngFace=Weight(tender*(1-0.88*suckling))*Weight(front)
            let alarY:Float=woman ? -0.042:-0.045
            let alarCushion=Weight(0.008,0.017,h,axis)*Weight(0.032,0.020,h,axis)
                * Weight(alarY+0.011,alarY-0.002,p.y,up)*Weight(alarY-0.022,alarY-0.007,p.y,up)
                * Weight(0.000,0.014,p.z,south)
            let mouthLine:Float=woman ? -0.0685:-0.0768
            let dimpleY=Weight(mouthLine+0.015,mouthLine+0.002,p.y,up)
                * Weight(mouthLine-0.015,mouthLine-0.002,p.y,up)
            let dimpleX=Weight(0.013,woman ? 0.023:0.025,h,axis)*Weight(0.038,woman ? 0.026:0.028,h,axis)
            let cornerFill=dimpleX*dimpleY*Weight(-0.006,0.012,p.z,south)
            let midY=Weight(alarY+0.005,alarY-0.012,p.y,up)*Weight(mouthLine-0.013,mouthLine+0.004,p.y,up)
            let midX=Weight(0.010,0.022,h,axis)*Weight(0.042,0.027,h,axis)
            let nasoBridge=midX*midY*Weight(-0.008,0.012,p.z,south)
            z=z+youngFace*(alarCushion*Weight(woman ? 0.00138:0.00112)+cornerFill*Weight(woman ? 0.00068:0.00056)+nasoBridge*Weight(woman ? 0.00125:0.00105))
            // Projection is measured from the brow to the chin. Carry
            // the upper lip and the fold beneath the nose forward with
            // the maxilla. The jaw lags behind the central profile.
            let ridge=Weight(-0.008,-0.037,p.y,up)
            let rimMask=Weight(woman ? -0.101:-0.113,woman ? -0.056:-0.061,p.y,up)
            let facial=Weight(0.059,0.010,h,axis)*Weight(-0.029,0.014,p.z,south)
            let arch=ridge*rimMask*facial
            let jut=Weight((woman ? 0.00206:0.00073)+0.00039*early)*Weight(1-0.87*suckling)
            z=z+gain*arch*jut
            let flat=Weight(woman ? -0.057:-0.063,woman ? -0.093:-0.104,p.y,up)
            let trim=Weight(-0.134,-0.095,p.y,up)
            z=z+soft*flat*facial*Weight(-0.00077)*trim
            let lowLip=Weight(woman ? -0.060:-0.067,woman ? -0.074:-0.083,p.y,up)
            let curl=Weight(woman ? -0.1:-0.109,woman ? -0.078:-0.088,p.y,up)
            z=z+soft*facial*lowLip*curl*Weight(woman ? 0.00146:0.00117)
            if p.z>0 && h<0.052 && p.y < 0.01 {
                let snout=Weight(0,0.017,p.z,south)
                let center=Weight(0.039,0.019,h,axis)
                let base=Weight(0.01,-0.032,p.y,up)*Weight(-0.069,-0.052,p.y,up)
                let nose=snout*base*center
                let tip=Weight(0.011,0.036,p.z,south)
                let bridge=Weight(0.015,0.006,h,axis)
                let lip:Float=woman ? 0.06854:0.07678
                let around=Weight(-0.043,-lip+0.005,p.y,up)*Weight(-0.112,-lip-0.006,p.y,up)
                let mouth=around*Weight(0.052,0.026,h,axis)*fore
                let ridge=Weight(-0.044,-0.026,p.y,up)
                // The lip span grows more slowly than the width through
                // the eyes. Ease out of the infant shape before moving
                // its corners inward. Carry the dental bed with the seal.
                let small=(0.215+1.203*early)*(1-suckling)
                let scale=small*(woman ? 0.117:0.092)
                let narrow:Float=(woman ? 0.171:0.121)-0.029*early+scale
                let breadth=Weight(p.x,east)*Weight(tender)*Weight(0,0.009,p.z,south)
                x=x+breadth*(nose*Weight(woman ? 0.107:0.005)+mouth*Weight(-narrow))
                let turn=Weight(0.024,0.037,p.z,south)
                y=y+gain*nose*(Weight(woman ? 0.00218:0.00141)+turn*Weight(-0.0023))
                let pull=Weight((woman ? -0.00145:-0.00043)-0.00073*early)
                let setback=tip*pull+ridge*bridge*Weight(-0.00291)
                z=z+gain*(nose*setback+mouth*snout*Weight(woman ? 0.00163:0.00073))
                // Give the short columella room above the philtrum.
                // Keep the tip rounded and blend the lateral crease
                // into the upper lip, without flattening the nostrils.
                let turnIn=Weight(tender*small)*Weight(p.x,east)
                x=x+turnIn*nose*Weight(woman ? -0.029:-0.051)
                let core=Weight(0.024,0.038,p.z,south)
                let cushion=Weight(0.035,0.019,h,axis)*Weight(0.005,0.017,p.z,south)
                let nasal=Weight(-0.018,-0.045,p.y,up)*Weight(-0.075,-0.055,p.y,up)
                let septum=Weight(small*chin*tender)*nasal*cushion
                y=y+septum*(Weight(woman ? 0.00386:0.00216)+core*Weight(-0.0026))
                // Round the young nasal base and soften the flat overhang
                // above the philtrum without collapsing the nostrils.
                let column=Weight(0.016,0.005,h,axis)
                let centre=column*Weight(-0.015,-0.031,p.y,up)*Weight(-0.061,-0.048,p.y,up)
                let under=Weight(-0.036,-0.050,p.y,up)*Weight(-0.070,-0.055,p.y,up)
                let surround=Weight(0.006,0.014,h,axis)*Weight(0.033,0.019,h,axis)
                let roll=Weight(0.035,0.016,p.z,south)*snout
                let bridgeLight=snout*Weight(-0.048,-0.014,p.y,up)*Weight(0.01,-0.003,p.y,up)
                let plumpAlar=roll*(nasal*surround+column*under*Weight(0.32))
                let young=Weight(tender*(1-0.95*suckling))
                let dome=plumpAlar*Weight(0.00172)+centre*core*Weight(-0.00076)
                z=z+young*Weight(front)*(dome+bridgeLight*column*Weight(-0.00084))
                let dip=Weight(-0.030,-0.045,p.y,up)*Weight(-0.065,-0.050,p.y,up)
                let septalEdge=dip*Weight(0.0104,0.0011,h,axis)
                let notch=dip*Weight(0.006,0.012,h,axis)*Weight(0.020,0.013,h,axis)
                let tipSeat=septalEdge*Weight(woman ? -0.00115:-0.00068)
                y=y+young*Weight(chin)*snout*(tipSeat+notch*Weight(0.00095))
                x=x+young*Weight(front)*centre*core*Weight(0.00065*s)*Weight(0.00001,0.007,h,axis)
                let gainSn=Weight(small*front*tender)*cushion
                let fill=Weight(-0.032,-0.059,p.y,up)*Weight(-0.089,-0.063,p.y,up)
                z=z+gainSn*(fill*Weight(0.00043)+core*nasal*Weight(woman ? 0.00007:0.00029))
            }
        }
        if p.y < -0.004 && p.z > -0.094 {
            // Rise of the zygoma, fullness either side of the mouth,
            // flare at the gonial angle, roll and projection of the chin.
            // These are continuous, in the same space as the cup anchor.
            let u=abs(p.x),lateral=east*s
            let gain=Weight(force)
            let side=Weight(0.010,0.037,u,lateral)
            let frontBand=Weight(-0.094,-0.040,p.z,south)
            let edge=Weight(0.001,-0.052,p.z,south)
            let taper=Weight(-0.139,-0.087,p.y,up)
            let angle=Weight(-0.029,-0.070,p.y,up)*frontBand*taper*side
            let curveIn=Weight(-0.049,-0.099,p.y,up)
            let curve=Weight(-0.008,-0.049,p.y,up)*Weight(-0.101,-0.058,p.y,up)
            let fullness=curve*Weight(-0.056,0.002,p.z,south)*side
            let malar=fullness*Weight(0.069,0.039,u,lateral)
            let tip=Weight(-0.082,-0.112,p.y,up)*Weight(-0.051,0.012,p.z,south)
            let round=tip*Weight(0.016,0.038,u,lateral)
            // Blend the jaw hinge into the lower cheek. A long face
            // tapers sooner, before reaching the chin.
            let flare=(woman ? 0.0013:0.00023)+0.00336*style.angle
            let inward=(woman ? 0.00235:0.0019)+0.00184*style.height
            let roll=(woman ? 0.00235:0.00127)+0.0032*style.pad
            let width=angle*(Weight(flare)+edge*Weight(0.0022*style.angle)+curveIn*Weight(-inward))
            let lower=round*Weight(0.00143*style.angle-0.0009*style.point)
            x=x+gain*Weight(s)*(width+lower+fullness*Weight(0.78*roll))
            y=y+gain*(angle*Weight(-0.00185*style.angle)+tip*Weight(-0.0029*style.point))
            z=z+gain*(malar*Weight(roll)+tip*Weight(0.0043*style.point))
            // Shape the curve from the outer corner of the eye to
            // the nasal wing separately from the longer arc to the
            // mouth. A single low pad leaves a hollow under the eye.
            if adult>0 && p.y > -0.104 && u>0.008 && u<0.088 && p.z > -0.077 {
                let growth=Weight(adult*(1-0.27*perioral))
                let infra=Weight(-0.004,-0.020,p.y,up)*Weight(-0.048,-0.020,p.y,up)
                let column=Weight(0.008,0.026,u,lateral)*Weight(0.068,0.027,u,lateral)
                let eye=infra*column*Weight(-0.037,0.011,p.z,south)
                let side=Weight(0.019,0.051,u,lateral)*Weight(0.088,0.064,u,lateral)
                let face=Weight(-0.077,-0.032,p.z,south)
                let bow=Weight(-0.008,-0.025,p.y,up)*Weight(-0.073,-0.032,p.y,up)
                let back=Weight(0.011,-0.025,p.z,south)
                let roll=Weight(-0.008,-0.043,p.y,up)*Weight(-0.093,-0.050,p.y,up)
                let slope=Weight(0.082,0.049,u,lateral)
                let arch=bow*side*face
                let relief=roll*face*Weight(0.020,0.047,u,lateral)*slope
                let shelf=Weight((woman ? 0.00422:0.00252)+style.pad*0.00047)
                let broad=Weight(woman ? 0.00114:0.00029)
                let lateralGain=Weight(woman ? 0.00213:0.00043)
                x=x+growth*arch*Weight(s)*lateralGain*(Weight(0.83)+back*Weight(0.17))
                let fillet=Weight(0.001,-0.014,p.z,south)*Weight(-0.064,-0.031,p.z,south)
                let convex=arch*fillet*Weight(woman ? 0.00193:0.00102)
                z=z+growth*(eye*shelf+relief*broad+convex)
            }
            // Keep the turns at the masseter and on either side of
            // the chin distinct. Slide the first up as the chin tapers.
            if adult>0 && p.y < -0.033 && p.y > -0.136 && u>0.002 && u<0.082 && p.z > -0.083 {
                let gain=Weight(adult)*Weight(-0.083,-0.030,p.z,south)
                let border=Weight(-0.033,-0.075,p.y,up)*Weight(-0.136,-0.108,p.y,up)
                let low=Weight(woman ? -0.065:-0.072,woman ? -0.093:-0.103,p.y,up)
                let buccal=Weight(0.034,0.055,u,lateral)*Weight(0.082,0.062,u,lateral)
                let medial=Weight(0.002,0.033,u,lateral)*Weight(0.064,0.034,u,lateral)
                let back=Weight(-0.086,-0.061,p.y,up)*Weight(-0.035,-0.063,p.y,up)
                let shape=gain*border
                let tuck=Weight(woman ? -0.00248:-0.00103)*medial*low
                let fill=Weight(woman ? 0.00338:0.00042)*back*buccal
                let angle=Weight((woman ? 0.00227:0.00072)-style.angle*0.00069)
                let plane=Weight(-0.081,-0.051,p.y,up)
                let side=Weight(0.034,0.049,u,lateral)*Weight(0.071,0.044,u,lateral)
                let hollow=shape*side*plane*Weight(woman ? 0.00144:0.00056)
                z=z+hollow
                y=y+shape*low*medial*angle
                x=x+shape*Weight(s)*(fill+tuck)
            }
            // The nasolabial fold is the boundary between two volumes.
            // Let the cheek pad descend onto the firmer tissue at the
            // side of the lip. Small wrinkles sit on top of this form.
            if perioral>0 && p.y < -0.025 && p.y > -0.107 && p.z > -0.030 && u<0.065 {
                let line:Float=woman ? 0.049:0.054
                let t=Weight(-p.y-line,-up)
                let curve=t*(Weight(0.437)+t*Weight(-6.73))
                let d=Weight(u-0.0234,lateral)+curve*Weight(-1)
                func ramp(_ a:Float,_ b:Float)->Weight {Weight(a,b,d.value,d.gradient)}
                let crest=ramp(-0.0023,0.0059)*ramp(0.026,0.008)
                let dip=ramp(-0.008,-0.0007)*ramp(0.004,-0.0007)
                let band=Weight(0.065,0.044,u,lateral)*Weight(0.004,0.013,u,lateral)
                let deep=band*Weight(-0.030,0.006,p.z,south)
                let zone=Weight(-0.025,-line,p.y,up)*Weight(-0.107,-line-0.013,p.y,up)
                let cheek=deep*zone*Weight(perioral)
                let round=Weight(woman ? 0.00137:0.00076)
                let sulcus=Weight(woman ? -0.00039:-0.00019)
                z=z+cheek*(round*crest+sulcus*dip)
                y=y+cheek*ramp(-0.001,0.014)*Weight(-0.00169)
            }
        }
        // Bend the lower lid and the groove below it around the medial
        // orbit. The pad ends above the broader cheek volume. Shape
        // reference: J. Soc. Cosmet. Chem. Jpn. 50 (2016), Figs. 2–5.
        if adult>0 && p.y < -0.005 && p.y > -0.037 && p.z > -0.021 && abs(p.x)>0.008 && abs(p.x)<0.062 {
            let t=abs(p.x)-0.032
            let xAxis=east*s
            let u=Weight(t,xAxis)
            let nose=Weight(-0.024,-0.008,t,xAxis)
            let temple=Weight(0.030,0.004,t,xAxis)
            let pass=Weight(-0.021,0.003,p.z,south)*Weight(-0.005,-0.011,p.y,up)
            let active=nose*temple*pass*Weight(-0.037,-0.029,p.y,up)
            let baseline=Weight(p.y,up)+u*Weight(0.387)+u*u*Weight(-16.8)
            let late=perioral*(1.66-0.66*perioral)
            let strength=0.917+0.346*style.pad+0.216*style.raise
            let height=0.0166+0.00121*style.cant+0.00216*late
            let crest=baseline+Weight(height-0.00508)
            let channel=baseline+Weight(height)
            func band(_ a:Weight,_ r:Float)->Weight {
                Weight(-r,0,a.value,a.gradient)*Weight(r,0,a.value,a.gradient)
            }
            let pad=band(crest,0.00927)
            let hollow=band(channel,0.00526)
            let relief:Float=woman ? 0.000264+0.001161*late:0.000034+0.000989*late
            let protrusion=Weight(relief*strength)
            let depth=Weight((-0.00008-0.00066*late)*strength)
            z=z+active*Weight(adult)*(protrusion*pad+depth*hollow)
        }
        if p.z > -0.012 && abs(p.y)<0.026 && abs(p.x)>0.006 && abs(p.x)<0.058 {
            // Roll the opening in its socket. Rotate the iris rigidly
            // about the pole with the lids. Vary the width at the two
            // corners, tapering away into the bridge and the temple.
            let u=abs(p.x)-0.032
            let h=abs(u),away=east*(u<0 ? -s:s)
            let reach=Weight(0.0028,0.015,h,away)*Weight(u<0 ? -1:1)
            let fall=Weight(0.026,0.015,h,away)
            let depth=Weight(-0.012,0.006,p.z,south)
            let fade=Weight(0.026,0.007,abs(p.y),p.y<0 ? -up:up)
            let gain=fall*fade*depth
            let angle=(tail.y+s*tail.z)/0.0125
            let sn=Weight(angle*(1-angle*angle/6)),cs=Weight(-0.5*angle*angle)
            let px=Weight(u,east*s),py=Weight(p.y-0.00015,up)
            x=x+gain*Weight(s)*(reach*Weight(tail.x)+px*cs+py*sn*Weight(-1))
            y=y+gain*(px*sn+py*cs)
        }
        if p.y > 0.005 && p.y < 0.052 && p.z > -0.024 && abs(p.x)>0.004 && abs(p.x)<0.068 {
            // Resting brow height is independent of eyelid closure.
            // Taper back into the forehead, away from the temples.
            let u=abs(p.x),away=east*s
            let head=Weight(0.032,0.015,u,away)
            let end=Weight(0.032,0.05,u,away)
            let mask=Weight(-0.024,0.006,p.z,south)*Weight(0.004,0.015,u,away)
            let area=mask*Weight(0.068,0.052,u,away)*Weight(0.052,0.021,p.y,up)
            let brow=area*Weight(0.0067,0.0163,p.y,up)
            let late=perioral*(woman ? 0.00482:0.00211)
            let middle=(woman ? 0.00164:-0.00191)+late+0.00204*style.lip
            let base=Weight(max(-0.00377,middle))
            // Limit the end heights before interpolation. Even a very low
            // brow must leave a positive slope above the lid.
            let inner=middle+0.00121*style.point-0.0008-0.00029*style.skew*s
            let outer=middle+0.0019*style.cant+0.00088*style.bridge+0.00045
            let from=head.mix(base,Weight(max(-0.00377,inner)))
            let arch=end.mix(from,Weight(max(-0.00377,outer)))
            y=y+brow*arch*Weight(0.35+0.65*force)
        }
        if p.z>0.002 && abs(p.x)<0.036 && p.y < 0.013 && p.y > -0.071 {
            // Keep the bridge between the sockets and let the alar
            // cartilage grow away from it. A slight sideways deviation
            // continues through the columella into the philtrum.
            let u=abs(p.x),lateral=east*s
            let top=Weight(0.013,-0.017,p.y,up)
            let end:Float=woman ? -0.064:-0.071
            let gain=Weight(force)*Weight(0.002,0.015,p.z,south)
            let keel=top*Weight(end,-0.041,p.y,up)*Weight(0.016,0.006,u,lateral)
            let bridge=keel*Weight(-0.042,-0.021,p.y,up)
            let cart=Weight(-0.015,-0.038,p.y,up)*Weight(end,-0.047,p.y,up)
            let wing=cart*Weight(0.036,0.019,u,lateral)
            let dome=cart*Weight(0.021,0.009,u,lateral)*Weight(0.016,0.030,p.z,south)
            let spread=adult*(woman ? 0.058:0.029)
            let sideways=Weight(p.x,east)*Weight(0.128*style.alar+spread-(woman ? 0.028:0))
            let drift=Weight(0.0019*style.skew)
            x=x+gain*(wing*(sideways+drift)+bridge*Weight(0.00066*style.skew))
            let arch=Weight(0.0032*style.arc+0.00071*style.alar-adult*(woman ? 0.00133:0.00082))
            y=y+gain*(dome*arch+wing*Weight(0.0011*style.arc))
            let ridge=Weight(0.00291*style.bridge)
            z=z+gain*(bridge*ridge+keel*Weight(0.00082*style.bridge)
               + dome*Weight(0.0011*style.edge)+wing*Weight(0.00129*style.alar))
        }
        if adult>0 && p.z>0 && abs(p.x)<0.0275 && p.y<0.029 && p.y > -0.055 {
            // The nasion and the lower cartilage do not lie on one
            // straight ridge. Bring the root forward below the brow
            // and blend the two slopes through the rhinion.
            let h=abs(p.x),axis=east*s
            let level=Weight(0.029,-0.014,p.y,up)
            let breadth=Weight(0.023,0.0008,h,axis)
            let root=level*Weight(-0.035,-0.008,p.y,up)*breadth
            let arc=Weight(0.011,-0.026,p.y,up)*Weight(-0.051,-0.011,p.y,up)
            let saddle=arc*Weight(0.015,0.004,h,axis)
            let rise=(woman ? 0.00378:0.00244)+style.bridge*0.00086
            let arch=(woman ? 0.00302:0.00216)+style.span*0.00202-0.00119*style.arc
            let broad=Weight(0.019,0.008,h,axis)*Weight(0,0.014,h,axis)
            let top=Weight(-0.016,-0.037,p.y,up)*Weight(-0.055,-0.044,p.y,up)
            let tip=Weight(0.015,0.004,h,axis)*Weight(0.016,0.031,p.z,south)
            let cover=Weight(0,0.016,p.z,south)*Weight(adult)
            let lower=Weight((woman ? -0.00096:-0.00051)+0.00153*style.height)
            let flank=Weight(0.00084*style.alar+0.00067*style.skew*s)
            z=z+cover*(root*Weight(rise)+saddle*Weight(arch)+top*(tip*lower+broad*flank))
            // Round the transition from the root of the nose to the
            // inner orbit. Leave room for the punctum and lid movement.
            let hollow=Weight(-0.023,-0.005,p.y,up)*Weight(0.016,0.002,p.y,up)
            let tissue=Weight(0.001,0.017,h,axis)*Weight(0.023,0.013,h,axis)
            let shelf=Weight((woman ? 0.00247:0.00178)+0.00034*style.alar+0.00065*style.bridge)
            // Keep a continuous slope over the inside edge of the
            // socket. The shelf alone left a second dimple that cast
            // a detached oval shadow in raking sun.
            let crown=Weight(0.003,0.01482,h,axis)*Weight(0.0275,0.01293,h,axis)
            let head=Weight(0.014,0.0012,p.y,up)*Weight(-0.031,-0.005,p.y,up)
            let mass=Weight(woman ? 0.00217:0.0019)
            let tissueDepth=Weight(adult)*Weight(0,0.012,p.z,south)
            z=z+cover*hollow*tissue*shelf+crown*head*mass*tissueDepth
        }
        if adult>0 && p.z > -0.019 && abs(p.x)<0.055 && p.y < -0.049 && p.y > -0.132 {
            // Length of the cutaneous upper lip is independent of
            // vermilion thickness. Translate the socket, dental anchors
            // and labial seal together, easing out into the chin.
            let height=Weight(woman ? -0.050:-0.054,woman ? -0.062:-0.069,p.y,up)
            let returnToChin=Weight(-0.132,-0.091,p.y,up)
            let width=Weight(0.055,0.023,abs(p.x),east*s)
            let depth=Weight(-0.019,0.008,p.z,south)
            let descent:Float=(woman ? -0.00379:-0.00249)-(woman ? 0.00148:0.00207)*perioral
            let dip=Weight(descent*adult)
            y=y+height*returnToChin*width*depth*dip
        }
        if p.z>0 && abs(p.x)<0.051 && p.y < -0.045 && p.y > -0.122 {
            // Vary the breadth and eversion separately. Warp the entire
            // seam, including its underside, so the two lips still meet.
            let u=abs(p.x),lateral=east*s
            let line:Float=woman ? 0.06854:0.07678
            let rise=p.y+line
            let gain=Weight(force)*Weight(0,0.016,p.z,south)
            let strip=Weight(0.023,0.008,rise,up)*Weight(-0.038,-0.015,rise,up)
            let corners=Weight(0.051,0.026,u,lateral)*strip
            let centre=Weight(0.033,0.011,u,lateral)*strip
            let lip=Weight(-0.007,0.005,rise,up)
            let roll=Weight(-0.024,-0.009,rise,up)*Weight(0.019,0.008,rise,up)
            let balance=Weight(0.00184*style.lip-0.00062)
            let length=Weight(0.16*style.span+(woman ? 0.052:0.04))
            let offset=Weight(p.x,east)*length+Weight(0.00083*style.skew)
            let corner=Weight(0.006,0.024,u,lateral)*Weight(0.00175*style.edge)
            x=x+gain*corners*offset
            y=y+gain*(centre*Weight(rise,up)*Weight(0.149*style.lip)
                      + corners*(corner+Weight(0.00091*style.arc)))
            let split=Weight(-0.67)+lip*Weight(1.67)
            if suckling>0 {
                // Scale the red of the lip about its own seam. A little
                // more cutaneous upper lip keeps the vermilion clear
                // of the nose as the lower face shortens.
                let lineDrop=Weight(-0.00535*chin)
                let part=Weight(-0.044,-0.008,rise,up)*Weight(0.021,0.003,rise,up)
                let core=Weight(-0.022,-0.006,rise,up)*Weight(0.023,0.005,rise,up)
                let side=Weight(0.047,0.026,u,lateral)
                let wet=Weight(0.001,0.012,p.z,south)*side*Weight(suckling)
                let fill=Weight((woman ? 0.0007:0.0013)*front)
                let thickness=Weight((woman ? 0.111:0.226)*chin)
                y=y+wet*(part*lineDrop+core*Weight(rise,up)*thickness)
                z=z+wet*core*Weight(0.028,0.004,u,lateral)*fill*Weight(0.007,-0.003,rise,up)
            }
            let depth=Weight(0.00096*style.arc)+roll*balance*split
            z=z+gain*(centre*depth+corners*Weight(0.00077*style.span))
            if adult>0 {
                // The outer lip becomes less everted. More of the span
                // below the columella belongs to the cutaneous lip.
                // Translate the seam before narrowing the visible bands.
                // A gentle convexity develops in the upper third.
                let full=Weight((woman ? 0.054:0.084)-perioral*(woman ? 0.113:0.107))
                let relax=Weight((woman ? -0.00021:0.00051)-perioral*(woman ? 0.00182:0.00126))
                let crown=Weight(0.022,0.012,rise,up)*Weight(0.002,0.012,rise,up)
                let pout=Weight(0.002,0.007,rise,up)*Weight(0.017,0.006,rise,up)
                let height=roll*Weight(rise,up)*full
                let turn=Weight(perioral*(woman ? 0.00106:0.00043))*crown
                let edge=pout*Weight((woman ? 0.00216:-0.00053)-perioral*0.00073)
                let shape=gain*Weight(adult)
                let span=Weight((woman ? 0.044:0.062)-0.022*style.span)
                x=x+shape*corners*Weight(p.x,east)*span
                y=y+shape*(corners*relax+centre*height)
                let seam=Weight(-0.005,-0.001,rise,up)*Weight(0.008,0,rise,up)
                let arc=seam*Weight(0.008,0.019,u,lateral)*Weight(0.54)+seam*Weight(0.46)
                let tuck=Weight(0.005,0.012,rise,up)*Weight(0.021,0.013,rise,up)*Weight(woman ? -0.00038:0.00011)
                let seat=Weight(0.00098)*arc
                // Let the central roll project in front of the fold below
                // the lip. The two peaks of the upper lip slope out
                // toward the hollow at the corner of the mouth.
                let row=Weight(0.006,0,u,lateral)
                let cushion=Weight(0.006,-0.002,rise,up)*Weight(-0.024,-0.008,rise,up)
                let chin=Weight(0.032,0.013,u,lateral)*cushion
                let drift=(0.00029*style.pad+0.00044*style.point)-0.00015*style.arc
                let forward=Weight((woman ? 0.00098:0.00045)+drift)
                let philtrum=Weight(0.017,0.009,rise,up)*Weight(-0.003,0.009,rise,up)
                let top=Weight(woman ? 0.00043:0)*philtrum
                let swing=Weight(p.x,east)*Weight(0.034*style.skew)
                let lobe=Weight(0.01,0.002,rise,up)*Weight(-0.012,-0.004,rise,up)
                y=y+shape*(strip*row*Weight(0.00058)+corners*swing*lobe)
                z=z+shape*(centre*(turn+edge+seat+tuck+top)+chin*forward)
                // The paired philtral columns continue into the peaks
                // of the bow. Ease them towards the midline at the
                // columella, keeping a softer valley through the centre.
                let start=Weight(0.004,0.009,rise,up)
                let end=Weight(0.021,0.014,rise,up)
                let cleft=Weight(0.0056,0,u,lateral)
                let inward=Weight(0.003,0.0058,u,lateral)*Weight(0.011,0.0056,u,lateral)
                let pillar=inward*Weight(0.00032+0.00014*style.lip)
                let hollow=cleft*Weight((woman ? -0.00094:-0.00051)-0.00016*style.arc)
                let inlay=(pillar+hollow)*start*end
                let node=Weight(0.006,0,u,lateral)*Weight(0.010,0.004,rise,up)
                let knot=node*Weight(0.00029)*Weight(-0.001,0.004,rise,up)
                z=z+shape*(inlay+knot)
            }
        }
        return orient(&p,surface,x,y,z)
    }

    @inline(__always) private func orient(_ p:inout V,_ surface:V?,_ x:Weight,_ y:Weight,_ z:Weight)->V? {
        p=V(x.value,y.value,z.value+advance)
        guard let n=surface else {return nil}
        let a=x.gradient*widening,b=y.gradient,c=z.gradient*widening
        let q=V(dot(n,cross(b,c)),dot(n,cross(c,a)),dot(n,cross(a,b)))
        return length_squared(q)>1e-12 ? normalize(q):n
    }
}
