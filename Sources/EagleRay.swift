import simd
import Foundation

// Juvenile female H 7465-01 (516 mm DW, 1223 mm TL). Landmark
// proportions inside the published paratype ranges, not a scanned mesh.
// White, Yamaguchi & Furumitsu 2013. doi:10.1371/journal.pone.0083785
// Table S1, figs. 1–4, 8 and 12. Measurements below are millimetres.
struct EagleRay {
    let s:PanelShop
    init(_ m:Mesh,_ level:Int) {s=PanelShop(m,level)}
    let clay=rgb(0x8f6241),cream=rgb(0xe6dcc9),sunken=rgb(0x251917)
    static let nose:Float=173
    // distance from rostrum, disc half-span, midline elevation, depth radius
    static let disc:[F]=[
        F(0,0,-9.6,0),F(1.6,4.4,-9.41,1.83),F(4.7,8,-9.33,2.87),
        F(13,14.66,-10.44,3.82),F(21,19.13,-11.61,5.7),F(29,23,-10.52,8.6),
        F(34,26.61,-8.7,12.83),F(39,30.66,-6.44,16.14),F(45,35.67,-4.68,19.36),
        F(51,38.179,-3.13,21.62),F(61,39.7,-2.717,23.244),F(73,40.54,-2.142,25.48),
        F(82,43,-1.62,26.26),F(90,46.94,-0.63,28.11),
        F(97,56.63,0.614,29.73),F(108,75.259,1.31,30.89),F(132,117.83,1.79,32.71),
        F(155,169.9,1.03,33.67),F(172,211.7,0.72,33.645),F(184,236.86,0.439,33.52),
        F(192.72,253.21,0.24,32.96),F(196.4,257.27,0.1,32.84),
        F(198.09,258,0.02,32.77),F(200.07,257.43,-0.059,32.667),
        F(203.54,249.19,-0.23,32.4),F(213.5,215.7,-0.67,31.47),
        F(227,176.4,-0.938,29.73),F(242,143.7,-1.11,27.214),
        F(269,99.83,-1.062,21.75),F(286,80.88,-1.23,17.634),
        F(298,63.365,-1.416,15.63),F(304,50.933,-1.194,14.41),
        F(306.7,42.638,-1.083,13.67),F(307.6,36.717,-1.028,13.376),
        F(308.17,29.71,-0.916,13.203),F(311,20.064,-0.63,12.71),
        F(316,14.711,0,12.32),F(327,10,0.68,11.4),
        F(348,6.67,0.87,7.92),F(365,4.31,1.13,6.155),F(393,3.12,1.23,3.28),
        F(462,2.41,1.138,2.52),F(557,2.032,0.897,2.292),F(671,1.87,0.673,1.914),
        F(793,1.52,0.412,1.678),F(923,1.41,0.21,1.433),F(1059,1.16,0.08,1.194),
        F(1172,0.94,0,0.958),F(1222,0.72,0,0.74),F(1223,0,0,0)
    ]
    // Hermite interpolation, monotone around the wing tip and the very
    // different row pitches at the base and tip of the flexible whip.
    static func station(_ t:Float)->F {
        let n=disc.count-1
        let k=min(n-1,Int(t)),v=t-Float(k)
        let a=disc[k],b=disc[k+1]
        let d=b-a
        func slope(_ v:F,_ u:F)->F {
            var w=F.zero
            for j in 0..<4 where v[j]*u[j]>0 {w[j]=2*v[j]*u[j]/(v[j]+u[j])}
            return w
        }
        let w=slope(k==0 ? d:a-disc[k-1],d)
        let u=slope(d,k==n-1 ? d:disc[k+2]-b)
        return a+d*smooth(0,1,v)+(w*(1-v)-u*v)*(v*(1-v))
    }
    static func map(_ d:Float)->F {
        let k=max(0,(disc.firstIndex(where:{$0.x>=d}) ?? (disc.count-1))-1)
        var lo=Float(k),hi=lo+1
        for _ in 0..<17 {
            let m=(lo+hi)*0.5
            if station(m).x>d {hi=m} else {lo=m}
        }
        return station((lo+hi)*0.5)
    }
    static func surface(_ r:F,_ x:Float,_ side:Float)->V {
        let d=r.x,q=abs(x)
        let s=d>79 ? smooth(79,132,d)*(1-smooth(270,316,d)):0
        let f=sqrt(max(0,1-pow(q/max(0.0001,r.y),2)))
        let f1=sqrt(f)*0.72+f*0.28
        let e=smooth(28,46,d)*(1-smooth(78,94,d))
        let round=1+(f1/max(0.0001,f)-1)*(1-s)*e
        let trunk=exp(-pow(q/(48.478+21.413*s),2))
        let width=1-0.89*s*(1-trunk)
        let feather=exp(-pow((q-123)/91,2))
        let rounding=exp(-pow((q-254)/22,2))*smooth(84,249,q)
        let roll=(4.179*feather+0.483)*smooth(21,94,q)
        let keel:Float=side>0 ? 1.347*exp(-q*q*0.026)*smooth(38,108,d)*(1-smooth(200,311,d)):0
        let foil=1.156*smooth(53,98,q)*smooth(80,174,d)*(1-smooth(216,264,d))
        let y=r.z+side*f*(r.w*width*round+foil)+roll+keel+rounding
        var point=V(x,y,nose-d)
        if d>24 && d<113 && q>19 {
            let radial=length(P((d-51.337)*0.0794,(y-3.617)*0.092))
            let orbital=3.147*exp(-radial*radial*0.82)
            let socket=1.736*exp(-radial*radial*5.36)
            let arch=spiracle(d,y)
            let margin=1.276*exp(-pow((arch-1.048)*4.7,2))
            let recess=3.568*(1-smooth(0.46,1.07,arch))
            let wet=orbital-socket+margin-recess
            let mask=smooth(19,27,q)*smooth(24,33,d)*(1-smooth(101,113,d))
            point.x+=mask*wet*(x<0 ? -1:1)
        }
        return point
    }
    static func spiracle(_ d:Float,_ h:Float)->Float {
        let u=(d-81.86)*0.067
        let y=(h-11.18-2.617*u)
        return length(P(u,y/(5.266+1.684*smooth(-0.861,0.563,u))))
    }
    func body() {
        let n=s.steps(16,56,152,336),span=(Self.disc.count-1)*s.steps(1,2,4,10)
        let station=(0...span).map{Self.station(Float($0)/Float(s.steps(1,2,4,10)))}
        s.shellMM(n,span,clay,282,tint:{p,v in
            let d=Self.nose-p.z,x=abs(p.x)
            let lip=1-smooth(27,34,d)
            let line=p.y+5.5*smooth(91,38,d)+10*lip
            let margin=1-smooth(0.11,0.39,abs(v.y))
            let dark=smooth(104,156,x)*smooth(276,204,d)
            let pale:Float=1-smooth(-0.29,0.158,v.y+lip*0.807)
            let axis=1-smooth(72,109,d)
            let white=(pale*(1-axis)+(1-smooth(-8,-5,line))*axis)*(1-smooth(376,498,d))
            let umber=self.clay*(1-0.16*lip-0.297*margin-0.57*smooth(346,528,d))
            let belly=self.cream*(1-0.32*dark-0.33*margin)
            var pigment=umber+(belly-umber)*white
            if d>24 && d<113 && x>19 {
                let r=Self.spiracle(d,p.y)
                let arch=smooth(0.826,1.015,r)
                let orbital=length(P((d-51.337)*0.0794,(p.y-3.617)*0.092))
                let shade=0.337+0.663*smooth(0.364,1.034,orbital)
                let edge=self.sunken*(0.49+0.26*arch)
                let fold=0.863+0.137*smooth(0.949,1.208,r)
                pigment=edge+(pigment*(shade*fold)-edge)*arch
            }
            return pigment
        }) {j,v in
            let r=station[j]
            return Self.surface(r,-v.x*r.y,v.y < 0 ? -1:1)
        }
    }
    func visage(_ side:Float) {
        let n=s.steps(7,13,25,74)
        // Cornea and iris sit well forward of the inhalant opening.
        let out=normalize(V(side,0.314,0.329))
        let pole=normalize(up-out*out.y)
        let x=cross(pole,out)
        let eye=V(36.283*side,3.617,Self.nose-51.33)
        s.lobeMM(eye,V(6.612,6.154,3.784),clay*0.488,285,axis:out,n:n)
        s.lobeMM(eye+out*0.912,V(5.06,5.06,4.431),rgb(0x6c7158),284,axis:out,n:n,tint:{p,_ in
            let q=p-eye
            let r=P(dot(q,x),dot(q,pole))
            let u=length(r)
            let bar=atan2(r.y,r.x)
            let stripe=0.176*sin(53*bar)+0.143*cos(31*bar)
            let color=rgb(0x5f523a)*((1-smooth(2.174,5.04,u))*(1+stripe)+0.31)
            let iris=length(r*P(0.82,1.143))
            let t=smooth(2.23,2.37,iris)
            return rgb(0x0c1012)*(1-t)+color*t
        })
    }
    func ventral(_ side:Float) {
        let n=s.steps(4,7,11,26)
        // Lined up in five oblique pairs. Re-sample the continuous
        // envelope so that the short furrows sit on the changing keel.
        func point(_ x:Float,_ d:Float)->V {
            let station=Self.map(d)
            return Self.surface(station,x*side,-1)
        }
        for i in 0..<5 {
            let k=Float(i)
            let a=44.466-3.627*k
            let h=5.27-0.264*k
            let b=111.451+9.996*k
            let path=(0...6).map {j->F in
                let f=Float(j)/3-1
                let d=b-3.419*f+1.317*f*f
                let p=point(a+h*f,d)
                return F(p-up*0.163,(1-f*f)*0.982)
            }
            s.spindleMM(path,sunken*1.283,285,flatten:0.584,n:n)
            if s.level>0 {
                let rim=path.map{F($0.xyz+V(side*0.523,-0.113,-1.084),$0.w*0.883)}
                s.spindleMM(rim,cream*0.924,283,n:n)
            }
        }
        let mouth=(0...6).map {j->F in
            let u=Float(j)/6
            return F(point(18.321*u,54.114+5.383*u*u)-up*0.417,j==6 ? 0:1.116)
        }
        s.spindleMM(mouth,sunken*0.921,285,n:n)
        let slit=(0...5).map {j->F in
            let u=Float(j)/5
            return F(point(12.313+u*6.197,40.261+8.017*u)-up*0.154,0.171+1.723*sin(u*3.12))
        }
        s.spindleMM(slit,clay*0.412,285,n:n)
        let curtain=slit.map{F($0.xyz+V(-1.51*side,0.327,-0.621),$0.w*0.82)}
        s.spindleMM(curtain,cream,283,n:n)
    }

    func fins() {
        let n=s.steps(7,14,29,73),rows=s.steps(5,9,26,59)
        // Rounded, swept pelvic fins. Their bases overlap the trailing
        // corner of the disc while the two distal edges are entirely free.
        for side:Float in [-1,1] {
            s.shellMM(n,rows,clay,282,tint:{_,n in
                let pale=1-smooth(-0.07,0.07,n.y)
                return (self.cream*0.86)*pale+(self.clay*0.861)*(1-pale)
            }) {j,w in
                let t=Float(j)/Float(rows)
                let width=pow(max(0,sin(.pi*t)),0.368)
                let x:Float=side*(22.34+14.756*t)-w.x*22.431*width
                let y:Float = -11.411+6.113*t+sin(5.23*t)*2.689
                let z=Self.nose-271.54-t*81.731+(side*x-32.41)*0.238
                let fold:Float=w.y*(4.76-3.683*t)+0.29*sin(x*2.127)*t*t
                return V(x,y+width*fold,z)
            }
        }
        s.shellMM(n,rows,clay*0.679,282) {j,w in
            let t=Float(j)/Float(rows)
            let h=sqrt(max(0,sin(t*Float.pi)))
            let x=w.x*h*(3.112-1.913*t)
            let z=Self.nose-321.61-18.911*t-w.y*(17.491-11.245*t)*h
            return V(x,7.227+t*20.42,z)
        }
        s.spindleMM([F(0,4.717,-171,0),F(0,8.921,-183,2.188),F(0,11.117,-206,1.323),
                     F(0,12.118,-231,0)],clay*0.71,282,flatten:0.52,n:n,per:s.steps(1,4,8,19))
    }
    func build() {
        body()
        fins()
        for side:Float in [-1,1] {
            visage(side)
            ventral(side)
        }
    }
}

// MARK: Habitat

// A ray traces a 1.45 m circle over the sandy part of the artificial
// channel. Sweep, glide and bank are animation choices, not a telemetry
// track. The tail follows the arc already passed by the head.
struct BayRay {
    static let taxon="Aetobatus narutobiei"
    func visible(_ w:World)->Bool {
        guard w.setting.coastline,let j=w.community.taxa.firstIndex(where:{$0.name==Self.taxon}),
              w.community.values.indices.contains(j) else {return false}
        return w.community.values[j]>=0.072
    }
    struct Cruise {
        let center,x,y,z:V
        let angle,phase,sweep:Float
        init(_ w:World,_ f:Float) {
            let t=(Float(w.tick%302)+f-1)*(tau/302)
            let t1=(Float(w.tick%104)+f-1)*(tau/104)
            let a=(Float(w.tick%69)+f-1)*(tau/69)
            let beat=(Float(w.tick%110)+f-1)*(tau/110)
            let strength=(1-smooth(0.28,0.756,cos(t1)))*0.786+0.134
            let p=BayFloor.naruto
            let h:Float = -0.329+0.52*w.tide+0.0113*sin(2*a)-0.0043*cos(8*beat)
            let bank:Float=0.046+0.044*sin(a)+0.016*cos(t1)
            let b:Float=0.019*sin(a)-0.0049*sin(t1)
            angle=t+Float.pi*0.5
            phase=beat*8
            sweep=strength
            center=V(p.x,h,p.y)+dir(t)*1.45
            z=normalize(dir(angle)+up*b)
            let side=normalize(cross(up,z))
            x=side*cos(bank)-cross(z,side)*sin(bank)
            y=cross(z,x)
        }
        func world(_ p:V)->V {center+x*p.x+y*p.y+z*p.z}
        func eyes()->[Camera] {
            let f=world(V(0,0,0.023))
            let p=world(V(0.03628,0.00362,0.12167))
            return [
                Camera(center:f,yaw:angle+0.683,pitch:0.097,radius:0.463),
                Camera(center:p,yaw:angle+1.071,pitch:0.069,radius:0.114),
                Camera(center:world(V(-0.013,0,-0.046)),yaw:angle-2.381,pitch:-0.221,radius:0.447)
            ]
        }
    }
    func place(_ m:Mesh,_ w:World,_ f:Float) {
        let a=Cruise(w,f)
        m.pose()
        m.fit(.eagleRay,a.center,a.x,a.y,a.z,V(repeating:1),size:0.461,bounds:1.08,
              phase:a.phase,wind:a.sweep)
    }
    func views(_ w:World,_ f:Float)->[Camera] {Cruise(w,f).eyes()}
}
