import Foundation
import simd

// Crab outlines are drawn in millimetres at a common 30 mm carapace
// width and scaled once into each bay. The proportions and pigment are
// interpretations. The red claws, slender white major hand and sand
// pellets refer to the photographs and measurements in these records.
// https://www.marinepia.or.jp/picturebook/invertebrate/entry-10950.html
// https://www.cgr.mlit.go.jp/okakawa/kouhou/kisha/H26/141112siomaneki/141112siomaneki.pdf
// https://www.ugui-vc.jp/zukan/detail/258/
// https://www.kankyo.pref.hyogo.lg.jp/application/files/8216/2304/3420/55_kometsukigani.pdf
enum Crab:Int, CaseIterable {
    case red, fiddler, bubbler
    var taxon:String {
        switch self {
        case .red:return "Chiromantes haematocheir"
        case .fiddler:return "Austruca lactea"
        case .bubbler:return "Scopimera globosa"
        }
    }
    var size:Float {self == .red ? 1:(self == .fiddler ? 0.62:0.33)}
}

struct Decapod {
    let s:PanelShop
    let kind:Crab
    private var red:Bool {kind == .red}
    private var blue:Bool {kind == .fiddler}
    private var sand:Bool {kind == .bubbler}
    private var shell:V {rgb(red ? 0x562d26:(blue ? 0x554c37:0x8d7557))}
    private var dorsal:V {rgb(red ? 0x34453e:(blue ? 0x728485:0x69594a))}
    private var heel:V {rgb(red ? 0x1d1711:(blue ? 0x443f30:0x5b4132))}
    private var ivory:V {rgb(red ? 0xc39763:(blue ? 0xe1d3aa:0xd2b484))}
    private var toes:V {rgb(red ? 0x713326:(blue ? 0xa4997a:0xa58a70))}
    private var dark:V {rgb(0x12100e)}
    private func mix(_ a:V,_ b:V,_ q:Float)->V {a+(b-a)*q}
    private func flip(_ d:Float,_ v:V)->V {V(v.x*d,v.y,v.z)}
    private var widthSteps:Int {s.steps(8,18,42,84)}
    private var spoke:Int {s.steps(5,9,17,34)}
    private var intervals:Int {s.steps(1,2,4,8)}
    private var eyeHeight:Float {red ? 16.23:(blue ? 21.75:20.48)}
    private var socket:Float {red ? 10.41:(blue ? 10.89:7.77)}
    init(_ m:Mesh,_ level:Int,_ k:Crab) {s=PanelShop(m,level);kind=k}

    private func plate() {
        let span=s.steps(9,31,74,172),steps=s.steps(15,44,92,193)
        let h:Float=red ? 7.31:(blue ? 5.51:8.32)
        let depth:Float=red ? 12.58:(blue ? 9.47:13.11)
        let base=h+4.98
        let power:Float=sand ? 0.819:0.572
        func rounded(_ a:Float)->Float {
            a*pow(a*a+0.003,(power-1)*0.5)
        }
        s.shellMM(steps,span,shell,248,tint:{p,_ in
            let back=1-smooth(-6,8,p.z)
            let light=1-smooth(9.24,14.48,p.y)
            let fleck=sin(1.371*p.x+0.816*p.z)*cos(p.z*1.829)
            let stripe=abs(p.z+5.132-3.19*smooth(1.25,5.41,abs(p.x)))
            let spot=(1-smooth(0.321,0.71,stripe))*(1-smooth(5.111,7.411,abs(p.x)))
            let f=self.mix(self.shell,self.dorsal,sat(back))
            let c=self.mix(f,self.ivory*0.89,0.574*light)
            let ink=self.red ? rgb(0xae5722):self.heel
            return self.mix(c,ink,spot*(1-light)*0.816)*(1+0.049*fleck)
        }) {j,d in
            let t=Float(j)/Float(span)
            if j==0 || j==span {return V(0,base-1.52,j==0 ? -depth:depth)}
            let z=rounded(-cos(t*Float.pi))
            let r=pow(max(0,sin(t*Float.pi)),power)
            let broad:Float=blue ? 0.248:0.123
            let shoulder=1-broad*smooth(-0.26,-0.995,z)
            let x=15*rounded(d.x)*min(1,r*(sand ? 1.042:1.182))*shoulder
            let y=h*rounded(d.y)*r
            let gap=abs(abs(x)-socket)
            let socketBack=smooth(0.54,0.972,z)*(1-smooth(0.946,3.117,gap))
            let rim=sin(x*0.618)*sin(z*5.11)
            let groove=smooth(0.126,0.031,abs(abs(x)*0.079-0.415-0.147*sin(5*z)))
            let ridge=0.283*rim-0.519*groove
            let peak=smooth(0,0.68,d.y)
            let dip=z*z*(sand ? 3.82:1.841)
            let crown=base-dip+y+(ridge+0.037*sin(z*61+2.891*x)*sin(3.4*x))*peak-1.473*socketBack
            let brow=0.731*smooth(0.4,0.98,z)*cos(1.34*x)
            return V(x,crown,z*depth-1.251*socketBack+brow*peak)
        }
        // Abdominal shield, sternites and paired maxillipeds.
        s.lobeMM(V(0,5.45,0.4),V(10.8,1.771,depth*0.73),ivory*0.864,248,n:spoke)
        for j in 0..<5 {
            let q=Float(j)
            s.lobeMM(V(0,4.236+0.054*q,2.45*q-5.64),
                     V(6.2-0.771*q,0.82,1.64),ivory*(0.678+0.039*q),248,n:spoke)
        }
        for d:Float in [-1,1] {
            let lip=flip(d,V(1.932,8.007,depth+0.232))
            s.lobeMM(lip,V(1.934,3.131,0.838),ivory*0.735,248,n:spoke)
            s.lobeMM(lip+V(-d*0.356,1.22,0.658),V(0.846,1.913,0.391),ivory*1.08,248,n:spoke)
            let nose=flip(d,V(1.654,11.643,depth))
            s.spindleMM([F(nose,0),F(nose+V(0.917*d,0.62,0.93),0.27),
                          F(nose+V(2.27*d,1.563,1.979),0.117),F(nose+V(4.031*d,1.119,3.077),0)],
                         ivory,248,n:s.steps(4,6,10,19))
        }
    }
    private func eye(_ d:Float) {
        let p=flip(d,V(socket,eyeHeight,red ? 10.621:(blue ? 8.806:10.316)))
        let start=flip(d,V(red ? 8.691:5.121,red ? 11.156:8.851,p.z-0.579))
        let v=p-start
        let scale:Float=red ? 1.422:(blue ? 1.106:1.291)
        s.spindleMM([F(start,0),F(start+v*0.134,1.24*scale),F(start+v*0.416,0.832*scale),
                    F(start+v*0.848,0.741*scale),F(p,0.692*scale),F(p+v*0.026,0)],ivory*0.687,248,n:spoke)
        s.lobeMM(p,V(1.121,1.231,1.229)*scale,dark,251,n:widthSteps)
        s.lobeMM(p-up*(1.016*scale),V(1.134,0.445,1.157)*scale,shell*0.843,248,n:spoke)
    }
    private func segment(_ a:V,_ b:V,_ ra:Float,_ rb:Float,_ c:V,_ fat:Float=1,
                         _ material:Float=249) {
        let link=b-a
        let q=normalize(link)
        s.spindleMM([F(a-q*ra*0.461,0),F(a+link*0.051,ra*0.841),F(a+link*0.321,ra),
                      F(a+link*0.724,rb*1.091),F(b-link*0.051,rb*0.81),F(b+q*rb*0.512,0)],
                    c,material,flatten:fat,n:spoke,per:intervals,tint:{p,_ in
            let t=dot(p-a,link)/max(0.001,dot(link,link))
            let seam=smooth(0.259,0.032,t)+smooth(0.764,1.047,t)
            let ring=smooth(0.1,0.047,abs(t-0.764))
            return c*(1-0.372*seam+0.206*ring)
        })
    }
    private func leg(_ j:Int,_ d:Float) {
        // Coxa, broad merus, carpus, propodus and dark dactyl.
        let root=flip(d,[V(11.48,7.84,2.729),V(12.04,8.19,-0.441),
                         V(11.84,8.043,-3.936),V(9.745,7.74,-7.327)][j])
        let knuckle=flip(d,[V(21.821,13.832,6.683),V(25.476,14.07,0.538),
                            V(24.66,13.232,-7.861),V(19.316,11.891,-15.763)][j])
        let wrist=flip(d,[V(27.842,9.127,15.782),V(32.218,9.351,3.61),
                          V(31.29,9.13,-10.914),V(23.56,8.852,-21.034)][j])
        let foot=flip(d,[V(27.982,4.412,18.211),V(34.848,4.193,4.761),
                         V(34.447,4.606,-13.016),V(24.781,4.369,-25.527)][j])
        let tip=flip(d,[V(28.04,-0.148,18.524),V(36.471,-0.143,4.234),
                        V(36.417,-0.123,-14.789),V(26.001,-0.131,-28.607)][j])
        let width:Float=(j==3 ? 0.886:1)*(red ? 1:0.913)
        let bone=mix(shell,toes,sand ? 0.706:0.41)
        let far=mix(heel,toes,(red ? 0.416:0.721))
        let k=knuckle-root
        segment(root-k*0.16,root+k*0.217,1.89*width,1.719*width,bone)
        segment(root+k*0.115,knuckle,1.527*width,1.332*width,bone,1.54)
        s.lobeMM(knuckle,V(1.461,1.061,1.431)*width,heel*0.961,249,n:spoke)
        segment(knuckle,wrist,1.291*width,1.024*width,far,1.181)
        s.lobeMM(wrist,V(repeating:1.002*width),heel,249,n:spoke)
        segment(wrist,foot,1.016*width,0.778*width,far,0.876)
        let q=tip-foot
        s.spindleMM([F(foot-q*0.151,0),F(foot,0.696*width),F(foot+q*0.389,0.544*width),
                      F(foot+q*0.731,0.329*width),F(tip,0)],heel*1.179,249,n:spoke)
        if sand {
            let folded=normalize(cross(k*d,up))
            let long=normalize(k),sky=cross(folded,long)
            let centre=root+0.586*k+folded*1.28
            let art=rgb(0x8e6f64)
            s.lobeMM(centre,V(0.381,1.264,length(k)*0.312),ivory,249,axis:long,vertical:sky,n:spoke)
            s.lobeMM(centre+folded*0.097,V(0.38,1.038,length(k)*0.269),art,249,axis:long,vertical:sky,n:spoke)
        }
    }
    private func claw(_ d:Float) {
        let major=blue && d>0
        let small = !red && !major
        let armStart=s.m.v.count
        let hinge=flip(d,V(10.18,7.981,6.14))
        let elbow=flip(d,major ? V(19.451,8.011,16.101):(small ? V(16.411,7.723,12.518):V(19.716,8.796,14.031)))
        let wrist=flip(d,major ? V(18.793,8.293,21.838):(small ? V(10.329,5.834,16.883):V(15.521,9.334,17.38)))
        let base=major ? rgb(0xc49742):(small ? rgb(0xbba58b):rgb(0xad3421))
        let palm=major ? rgb(0xe2b654):(small ? rgb(0xb39679):rgb(0xba2a1a))
        let tooth=major ? rgb(0xfffbe9):(small ? rgb(0xdbcab4):rgb(0xecad6f))
        let width:Float=small ? 0.63:(major ? 1.08:1)
        segment(hinge,elbow,2.641*width,2.383*width,base*0.841,1.046,250)
        s.lobeMM(elbow,V(2.737,2.082,2.59)*width,base*0.657,250,n:spoke)
        segment(elbow,wrist,2.072*width,2.729*width,base,1.147,250)
        s.lobeMM(wrist,V(2.762,2.591,2.472)*width,base,250,n:spoke)
        // Palm to immovable finger. Each opposing blade closes about a
        // fixed condyle, so its base stays buried at both extremes.
        let root=flip(d,major ? V(13.571,10.736,24.919):(small ? V(6.734,6.119,18.672):V(9.319,12.511,19.671)))
        let tip=flip(d,major ? V(-9.29,9.844,31.237):(small ? V(2.154,3.997,19.993):V(1.452,10.362,20.938)))
        let q=tip-root
        let baseMid=mix(wrist,root,0.574)-up*2.206*width
        let bottom=root-up*5.331*width
        let shape=[F(wrist-q*0.218,0),F(wrist,2.771*width),F(baseMid,4.667*width),
                   F(root-up*2.414*width,3.923*width),F(bottom+q*0.103,1.792*width),
                   F(bottom+q*0.414+up*0.326*width,1.299*width),
                   F(tip-q*0.221-up*3.014*width,0.926*width),F(tip-up*1.269*width,0)]
        let color:(V,V)->V={p,_ in
            let v=dot(p-root,q)/dot(q,q)
            let yellow=smooth(0.021,0.549,v)
            let light=smooth(1,13,p.y)
            let shade=1-0.326*(1-light)+0.068*sin(2.341*p.y+3.741*p.x)
            return self.mix(palm,tooth,yellow)*shade
        }
        s.spindleMM(shape,palm,250,flatten:0.882,n:widthSteps,per:s.steps(1,4,8,16),tint:color)
        let finger=s.m.v.count
        s.spindleMM([F(root-q*0.189,0),F(root,1.877*width),F(root+q*0.183+up*0.181,1.711*width),
                      F(root+q*0.461+up*0.541,1.309*width),F(tip-q*0.243+up*0.311,0.821*width),
                      F(tip,0)],palm,250,n:widthSteps,per:s.steps(1,3,7,12),tint:color)
        for j in armStart..<s.m.v.count {s.m.v[j].p.w=d*(j>=finger ? 2:1)}
    }
    func build() {
        let start=s.m.v.count
        plate()
        for d:Float in [-1,1] {
            eye(d)
            for i in 0..<4 {leg(i,d)}
            claw(d)
        }
        for j in start..<s.m.v.count {s.m.v[j].c.w=Float(kind.rawValue)}
    }
}

// Normalised station in the same units as the leg sections. The sand
// opening and a fan of discarded grains stay in the bed when it is empty.
extension Decapod {
    private func castings() {
        guard sand else {return}
        let chalk=rgb(0xb39a76)
        for group in 0..<7 {
            for i in 0..<(6+group%4) {
                let step=Float(i)+0.38*cos(Float(group)*3.318)
                let x=Float(group)*0.418-1.213+0.105*sin(9.871*step+Float(group))
                let t=45.612+step*7.631
                let r=2.877+0.673*cos(step*4.03)
                let p=dir(x)*t
                let a=1+0.161*sin(23.54*step)
                let color=chalk*(0.934+0.146*cos(5.14*step))
                let start=s.m.v.count
                s.lobeMM(p+up*(0.634*r),V(a*r,r,1.141*r),color,253,n:s.steps(4,8,19,37))
                for id in start..<s.m.v.count {
                    let q=s.m.v[id].p.xyz*1000-p
                    let texture=sin(q.x*1.969+q.y)*cos(q.z*2.791+q.y)*0.096
                    s.m.v[id].p.y+=texture*0.001
                }
            }
        }
    }
    func dune() {
        let count=s.steps(19,49,129,247),span=s.steps(16,42,111,211)
        let base=s.m.v.count
        let pigment=rgb(red ? 0x8d6238:(sand ? 0xb89f7e:0x967654))
        let hole=V(-52.432,0,-47.33)
        let radius:Float=sand ? 14.8:14.383
        s.shellMM(count,span,pigment,252) {j,q in
            let t=Float(j)/Float(span)
            let w=atan2(q.y,q.x)
            let h=sin(w*5)+0.571*cos(w*17)+0.37*cos(w*31+1.53)
            if j==0 {return V(0,-124,0)}
            if j==span {return self.red ? hole:hole-up*47}
            let extent=min(1,t*4.976)
            let dist=1-smooth(0.217,0.937,t)
            let outer=(1+0.13*h)*extent*171
            let lip=V(q.x,0,-q.y)*radius*(1+0.051*h+0.028*cos(16*w+14*t))
            let center=hole+lip*(1-smooth(0.914,1,t))
            var p=mix(center,V(q.x*outer,0,-q.y*outer),dist)
            let v=smooth(0.058,0.221,t)
            let edge=smooth(109,178,length(p))
            let wide=sin(p.x*0.091+p.z*0.021)*cos(p.z*0.083)
            let n=sin(p.x*0.54+p.z)*cos(p.z*0.42)
            let dune=min(0.424,edge)*(7*h+9*wide+2.3*n)
            p.y = -122+122*v+edge*(dune-65)
            if !self.red {
                let rise=1-smooth(16,24.63,length(p-hole))
                p.y+=rise*(2+0.83*h)
                p.y-=47*smooth(0.89,0.993,t)
            }
            return p
        }
        for j in base..<s.m.v.count {
            let p=s.m.v[j].p.xyz*1000
            let belly=length(P(p.x*0.796,p.z))
            var shade=1-smooth(5.63,19.97,belly)
            if abs(p.x)>18 && abs(p.x)<41 && abs(p.z)<34 {
                for q in [P(28.04,18.524),P(36.471,4.234),P(36.417,-14.789),P(26.001,-28.607)] {
                    let d=length(P(abs(p.x),p.z)-q)
                    shade=max(shade,0.941*(1-smooth(0.216,2.743,d)))
                }
            }
            s.m.v[j].p.w=shade
            s.m.v[j].c.w=red ? 1:smooth(-16,2,p.y)
        }
        castings()
    }
}

// MARK: Habitat

extension Crab {
    var plate:Piece {self == .red ? .redClaw:(self == .fiddler ? .fiddle:.bubbler)}
    var bed:Piece {self == .red ? .redSlope:(self == .fiddler ? .tidalHood:.pellets)}
    func visible(_ w:World)->Bool {
        guard w.setting.coastline,let j=w.community.taxa.firstIndex(where:{$0.name==taxon}),
              w.community.values.indices.contains(j) else {return false}
        return w.community.values[j]>=0.072
    }
    // Keep each burrow clear of the pier and the permanent wrack line.
    private static let stations:[P]=[
        Strand.seek(-11.372,0.339),Strand.seek(-13.163,0.217),Strand.seek(-17.822,0.215)
    ]
    var site:P {Self.stations[rawValue]}
    var yaw:Float {self == .red ? 2.817:(self == .fiddler ? 3.14:3.524)}
    var frame:(V,V,V,V) {
        let p=site,rad=0.098*size
        let x=P(rad,0),z=P(0,rad)
        let a=V(p.x,Strand.height(p)+0.006+0.006*size,p.y)
        let y=normalize(V(Strand.height(p-x)-Strand.height(p+x),2*rad,Strand.height(p-z)-Strand.height(p+z)))
        let across=normalize(cross(y,dir(yaw)))
        return (a,across,y,cross(across,y))
    }
    func pose(_ w:World,_ f:Float)->F {
        let t=(Float(w.tick%360)+f-1)*tau/360
        let slow=sin(5*t+1.38)
        let offer=smooth(-0.967,0.69,cos(11*t+0.743*sin(2*t)))
        let l=sin(19*t+0.13+slow)
        let r=sin(13*t+0.32*cos(7*t)+1.81)
        switch self {
        case .red:return F(0.053+0.092*l,0.116+0.183*r,0.081*(1-l),0.058*(1+r))
        case .fiddler:return F(0.128+0.192*l,0.023+offer*(0.832+0.101*slow),
                               0.084*(1-l),0.036+0.069*offer)
        case .bubbler:return F(0.146+0.239*l,0.132+0.226*r,0.082*(1-l),0.081*(1-r))
        }
    }
    func place(_ m:Mesh,_ w:World,_ f:Float,_ active:Bool) {
        guard w.setting.coastline else {return}
        let white=V(repeating:1),b=pose(w,f)
        let (a,x,y,z)=frame
        m.pose(a)
        m.fit(bed,.zero,x*size,y*size,z*size,white,size:0.194*size,
              bounds:0.281*size,phase:active ? 1:0)
        if active {
            m.fit(plate,.zero,x*size,y*size,z*size,white,
                  size:0.064*size,bounds:0.059*size,phase:b.x,wind:b.y,offset:b.z,info:b.w)
        }
    }
    func views(_ w:World,_ f:Float)->[Camera] {
        let (a,_,y,z)=frame
        let center=a+y*((self == .fiddler ? 0.016:0.009)*size)
        let eye=center+(y*(self == .red ? 0.004:0.005)+z*0.013)*size
        let roll=atan2(z.y,1)
        let clearance:Float=self == .fiddler ? 0.066:0.042
        return [
            Camera(center:center,yaw:yaw+(self == .fiddler ? -0.233:0.296),pitch:0.466+roll,radius:0.075*size),
            Camera(center:eye,yaw:yaw+(self == .red ? -0.452:(self == .fiddler ? -0.634:0.331)),
                   pitch:0.226+roll,radius:clearance*size),
            Camera(center:center-z*(0.008*size),yaw:yaw-0.853,pitch:1.078+roll,radius:0.139*size)
        ]
    }
}
