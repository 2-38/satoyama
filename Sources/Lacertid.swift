import Foundation
import simd

// Reference populations and markings:
// https://www.nies.go.jp/biodiversity/invasive/DB/detail/30290.html
// https://www.cgr.mlit.go.jp/ootagawa/Bio/amphi/index438.htm
// https://www.cgr.mlit.go.jp/ootagawa/Bio/amphi/index436.htm
// Dimensions below describe one illustrative individual of each species.
// In the common construction frame, the vent is at z=0, the snout at
// z=68 mm, right is +X, and toes land on local y=0.
struct Lacertid {
    let s:PanelShop
    let skink:Bool
    private var brown:V {rgb(skink ? 0x32252a:0x835437)}
    private var back:V {rgb(skink ? 0x2a2626:0x856037)}
    private var ink:V {rgb(skink ? 0x17151a:0x3d2a25)}
    private var bone:V {rgb(skink ? 0xcabcd2:0xe4d7ae)}
    private var cream:V {rgb(skink ? 0xf2de95:0xeadaad)}
    private var plate:Float {skink ? 237:237.1}
    private var skin:Float {skink ? 238:238.1}
    init(_ m:Mesh,_ level:Int,_ blue:Bool) {
        s=PanelShop(m,level);skink=blue
    }
    func mix(_ a:V,_ b:V,_ t:Float)->V {a+(b-a)*t}
    // (longitudinal position, height of centre, half width, half height)
    // at anatomical landmarks. The taper behind the pelvis extends freely
    // to the left. The neck is rigged forward of the shoulder.
    private var controls:[F] {
        var head=[F(0,6.133,5.146,4.199),F(7.053,6.537,6.42,5.258),
                  F(15.882,6.02,6.737,5.628),F(24.28,6.265,6.451,5.33),
                  F(31.21,6.59,5.938,5.249),F(37.513,7.115,5.669,5.172),
                  F(41.917,7.927,4.682,4.603),F(45.231,8.741,4.327,4.569),
                  F(49.934,9.74,5.097,4.841),F(53.146,10.191,5.473,4.941),
                  F(56.843,10.701,4.908,4.817),F(60.097,10.88,4.573,4.319),
                  F(62.94,10.935,3.809,3.587),F(65.38,10.923,2.984,2.637),
                  F(67.323,10.717,2.081,1.736),F(68.085,10.701,0,0)]
        if skink {
            for i in head.indices where i<8 {
                head[i].y+=0.244;head[i].w+=0.203
                head[i].z+=0.594
            }
            return [F(-93.74,0.916,0,0),F(-92.415,0.834,0.467,0.454),
                    F(-84.82,0.833,0.795,0.743),F(-72.21,1.119,1.088,1.012),
                    F(-59,1.437,1.482,1.39),F(-44.267,1.976,1.917,1.931),
                    F(-30.18,2.922,2.924,2.756),F(-17.316,4.213,4.047,3.648),
                    F(-9.772,5.268,4.895,4.037)]+head
        }
        return [F(-128.4,0.576,0,0),F(-126.72,0.549,0.356,0.342),
                F(-117.43,0.639,0.557,0.594),F(-105.16,0.896,0.834,0.854),
                F(-86.15,1.173,1.117,1.11),F(-66.82,1.497,1.537,1.39),
                F(-47.356,1.921,2.159,1.89),F(-29.73,2.586,2.63,2.491),
                F(-16.84,3.775,3.752,3.186),F(-7.131,4.981,4.417,3.74)]+head
    }
    private func curve(_ z:Float)->Float {
        let sway:Float=skink ? -1:1
        if z<0 {
            let t = -z*0.01
            let rise=smooth(0,0.588,t)
            let wave=(sin(6.34*t-1.3)+0.382*sin(2.638*t))*11.68
            return sway*rise*wave
        }
        return sway*3.28*pow(sin(Float.pi*sat(z/45)),2)
    }

    // Theta is measured from the spine. A light middorsal stripe bifurcates
    // on the juvenile's crown. In the grass lizard the light line runs
    // below the deep brown flank, and the dorsal scales carry raised keels.
    private func hue(_ z:Float,_ theta:Float,_ lip:Float)->V {
        let a=abs(theta)
        let cheek=smooth(43.926,55.116,z)
        let base=mix(back,rgb(skink ? 0x82513a:0x9b713f),cheek)
        let throat=mix(bone,rgb(0xddd09b),0.424*cheek)
        let stripe=0.071+0.022*cheek
        var c=base
        if skink {
            let crest=0.309*smooth(43.196,55.84,z)
            let line=min(abs(a-crest),abs(a-0.83),abs(a-(1.639+0.138*cheek)))
            let yellow=1-smooth(0.032,stripe+0.053,line)
            let flank=smooth(1.91,2.38,a)
            c=mix(base,ink,smooth(0.78,1.249,a))
            c=mix(c,cream,yellow*(1-smooth(53.13,62.86,z)))
            c=mix(c,throat,flank)
            let gradual=smooth(5.851,-33.22,z)
            let blue=mix(rgb(0x234978),rgb(0x4495ae),smooth(-18.15,-61.184,z))
            let sky=mix(blue,rgb(0xacd6df),smooth(1.783,2.581,a))
            let edge=smooth(-63,-18,z)
            c=mix(c,sky,gradual*(1-0.713*edge*yellow))
        } else {
            let edge=1.649+0.118*cheek
            let shoulder=smooth(0.832,1.115,a)
            let broad=shoulder*(1-smooth(edge-0.174,edge-0.053,a))
            c=mix(base,ink,0.806*broad)
            let narrow=1-smooth(0.062,0.229,abs(a-edge))
            c=mix(c,cream,narrow)
            let spots=sin(2.408*z+a*19.419)*sin(0.993*z-a*13.309)
            let broken=1-smooth(0.061,0.175,abs(a-0.865))
            c=mix(c,cream,broken*(0.364+0.497*smooth(0.011,0.872,spots)))
            c=mix(c,brown,0.39*smooth(1.793,1.901,a))
            c=mix(c,throat,smooth(1.889,2.203,a))
            c=mix(c,brown,smooth(-8,-45.1,z)*(1-smooth(1.45,2.465,a))*0.616)
        }
        let jaw=smooth(50.255,58.718,z)
        c=mix(c,throat,jaw*(1-smooth(0.108,1.098,lip)))
        c=mix(c,ink*0.442,(1-smooth(0.083,0.273,abs(lip)))*jaw)
        return c
    }
    func body() {
        let n=s.steps(14,41,97,188)
        let span=s.steps(32,97,287,834)
        let path=controls
        let sections=(0...span).map{ j->F in
            PanelShop.interpolate(path,Float(j)/Float(span))
        }
        let sides=sections.map{ a in normalize(V(1,0,curve(a.x-0.5)-curve(a.x+0.5))) }
        let initial=s.m.v.count
        // Subdivide the animal only once. Age and coat here select the
        // immutable template. Bone motion is evaluated in the Metal pass.
        s.shellMM(n,span,back,plate) {j,d in
            let knot=sections[j],z=knot.x
            let theta=atan2(d.x,d.y)
            let theta0=abs(theta)
            let ridge=smooth(1,0.423,theta0)*(1-smooth(41,53,z))
            let width=knot.z
            let keel=1-smooth(0.026,0.422,abs(sin(9.641*theta)))
            let crest:Float=skink ? 0:0.168*ridge*keel*smooth(2,4,width)
            let plate=smooth(48,51,z)
            let occiput=1-plate*0.116*smooth(0.773,1,d.y)
            let chin=1-plate*0.155*smooth(0.57,0.976,-d.y)
            let y=knot.y+(knot.w+crest)*d.y*chin*occiput
            let lip=y-(9.173+0.105*(z-56)+0.067*pow(max(0,z-65),2))
            let cleft=(1-smooth(0.095,0.356,abs(lip)))*smooth(51.5,58.068,z)
            let wide=1+0.085*smooth(0.002,0.471,-d.y)*plate
            let x=(width+crest)*wide*d.x*(1-0.049*cleft)
            let offset=sides[j]*x+V(curve(z),max(-0.042,y),z)
            return profile(offset-south*cleft*0.115,plate)
        }
        // Use an unfolded angular coordinate to avoid stretching the
        // scales around the tail. The centre remains continuous at the
        // rear seam by mirroring the two flanks.
        let angles=(0..<n).map{j->Float in
            let turn=Float.pi*0.5-Float(j)*tau/Float(n)
            return atan2(sin(turn),cos(turn))
        }
        for k in initial..<s.m.v.count {
            let j=k-initial-1
            let section=sections[j<0 ? 0:min(span,j/n+1)]
            let z=section.x,y=s.m.v[k].p.y*1000
            let theta=j<0 ? 0:angles[j%n]
            let lip=y-(9.173+0.105*(z-56)+0.067*pow(max(0,z-65),2))
            let color=paint(hue(z,theta,lip),s.m.v[k].p.xyz*1000)
            s.m.v[k].c=F(color,abs(theta))
            s.m.v[k].p.w=z
        }
    }

    // Model the socket, nostril and ear as depressions in the continuous
    // skin. Measure them in (snout direction, height) on the cheek.
    private func marks(_ z:Float,_ y:Float)->V {
        let eye=P((z-58.586)*0.566,(y-11.874+0.058*(z-58.586))*0.797)
        let ear=P((z-50.663-0.244*(y-10.457))*1.489,(y-10.457)*1.022)
        let nose=P((z-64.718-0.237*(y-11.31))*2.355,(y-11.31)*3.393)
        return V(length(eye),length(ear),length(nose))
    }
    private func profile(_ p:V,_ plate:Float)->V {
        guard p.z>45 && plate>0.001 else {return p}
        let d=marks(p.z,p.y)
        let side=smooth(0.825,2.518,abs(p.x))
        let eye=d.x
        let brow=1-smooth(0.551,2.374,eye)
        let rim=1-smooth(0.007,0.381,abs(eye-0.96))
        let socket=1-smooth(0.619,1.067,eye)
        let lid=0.241+0.771*smooth(12.151,13.77,p.y)
        let upper=(brow*lid+0.124*rim-0.341*socket)
        let trough=0.534*(1-smooth(0.484,1.173,d.y))
        let lip=0.145*(1-smooth(0.047,0.547,abs(d.y-1.05)))
        let nares=0.252*(1-smooth(0.386,1.284,d.z))
        let height=(upper+lip-trough-nares)*side*plate
        return p+V((p.x>0 ? 1:-1)*height,0.17*upper*side,0.084*height)
    }
    private func paint(_ c:V,_ p:V)->V {
        if p.z<45 {return c}
        let mark=marks(p.z,p.y)
        let rim=1-smooth(0.061,0.417,abs(mark.x-1.104))
        let scale=mix(cream,brown,0.263+0.522*smooth(10.9,12.132,p.y))
        var skin=mix(c,scale,rim*0.603)
        let lash=1-smooth(0.843,1.021,mark.x)
        let ear=1-smooth(0.643,1.122,mark.y)
        let nose=1-smooth(0.817,1.244,mark.z)
        let edge=1-smooth(0.033,0.396,min(abs(mark.z-1.261),abs(mark.y-1.246)))
        skin=mix(skin,cream,0.342*edge)
        return mix(skin,ink*0.343,max(ear,lash,nose))
    }
    private func face(_ side:Float) {
        let n=s.steps(6,18,35,71)
        let globe=V(side*3.921,11.937,58.586)
        let normal=normalize(V(side*0.913,0.317,0.327))
        let right=normalize(cross(up,normal))
        let sky=cross(normal,right)
        s.lobeMM(globe,V(repeating:1.667),ink,239,axis:normal,n:n)
        if s.level<1 {return}
        let w=s.steps(5,13,24,51),h=s.steps(4,6,12,29)
        let lower=mix(cream,brown,0.591)
        for j in 0...h {
            let t=Float(j)/Float(h)
            for i in 0...w {
                let a=Float(i)/Float(w)*2.239-1.1195
                let b = -1.329+0.595*t
                let d=right*sin(a)+(sky*sin(b)+normal*cos(b))*cos(a)
                let u=s.m.start,count=UInt32(w+1)
                let tint=mix(lower,ink,smooth(0.701,0.978,t))
                s.m.add((globe+d*1.701)*0.001,d,tint,240,a,t)
                if i<w && j<h {s.m.face(u,u+1,u+1+count,u+count)}
            }
        }
    }

    private func foot(_ side:Float,_ rear:Bool) {
        // Bent knees project forward, elbows aft. Anchor the limb to
        // the same curved backbone on both sides, then fan five digits.
        let shoulder:Float=rear ? 5.13:36.826
        let joint=V(curve(shoulder),0,shoulder)
        let handed:Float=skink ? -1:1
        let step=side*handed
        let flex:Float=step*(rear ? 2.126:2.931)
        let row:[F]
        if rear {
            row=[F(2.178,6.31,-1.051,0),F(4.942,6.753,-0.747,2.601),
                 F(9.235,7.436,1.276,2.373),F(12.854,7.678,3.089,2.138),
                 F(14.105,7.731,3.864,1.943),F(14.962,6.343,1.574,1.593),
                 F(16.216,4.145,-2.313,1.484),F(17.372,1.367,-6.056,1.191),
                 F(19.228,0.893,-7.313,0.839),F(21.371,0.622,-7.903,0.843),
                 F(23.179,0.516,-8.289,0)]
        } else {
            row=[F(2.827,6.511,-0.614,0),F(4.686,6.537,-1.204,1.928),
                 F(8.157,6.267,-2.614,1.783),F(10.913,6.215,-3.912,1.394),
                 F(11.768,5.838,-4.103,1.327),F(12.061,4.775,-2.177,1.302),
                 F(12.926,2.938,0.161,1.214),F(14.923,1.013,2.087,0.918),
                 F(15.929,0.796,3.095,0.824),F(16.621,0.601,4.172,0.731),
                 F(17.316,0.522,4.376,0)]
        }
        let scale:Float=skink ? (rear ? 0.846:0.911):1
        let frame=row.enumerated().map{i,p->F in
            let n=smooth(0,7,Float(i)),s=1+(scale-1)*n
            return F(joint+V(p.x*side*s,p.y,p.z*s+flex*n),p.w*(skink ? 1.117:1))
        }
        let origin=s.m.v.count
        s.spindleMM(frame,brown,242,flatten:0.852,n:s.steps(7,12,19,42)) {p,d in
            let band=0.641*p.z+0.536*p.x
            let marks=sin(band*2.92)*sin(3.717*p.z-3.612*p.x)
            let speckle=smooth(0.375,0.918,marks)
            let wash=0.722*smooth(0.11,-0.417,d.y)
            let mottled=mix(brown,cream,wash+speckle*0.236)
            return mix(mottled,ink,0.397+0.296*sin(1.861*band))
        }
        let palm=frame[9].xyz
        let n=s.steps(4,7,11,16)
        for i in 0..<5 {
            let digit=Float(i)-2
            let edge:Float=rear ? -1:1
            let direction:Float=rear ? 1.294:0.716
            let angle=direction+digit*(rear ? 0.584:0.521)
            let v=V(side*sin(angle),0,edge*cos(angle))
            let l:Float=rear ? [3.126,4.926,6.217,9.017,6.322][i]:[2.537,3.821,4.171,4.014,2.861][i]
            let spread=V(side*cos(direction),0,-edge*sin(direction))*digit*0.441
            let a=palm+spread+v*0.392
            let b=a+v*(l*0.331*scale)
            let c=a+v*(l*0.719*scale)+cross(up,v)*(side*0.317)
            let d=a+v*(l*scale)+cross(up,v)*(side*0.203)
            let q=d+v*0.626
            let path=[F(palm-v*0.571,0),F(a.x,0.441,a.z,0.473),F(b.x,0.31,b.z,0.411),
                      F(c.x,0.41,c.z,0.399),F(d.x,0.262,d.z,0.273),F(q.x,0.132,q.z,0)]
            s.spindleMM(path,mix(brown,cream,0.244),242,flatten:0.862,n:n,per:s.steps(1,2,3,6))
            if s.level>0 {
                let tip=d+v*1.416
                let claw=[F(d.x,0.247,d.z,0),F(q.x,0.336,q.z,0.167),F(tip.x,-0.031,tip.z,0)]
                s.spindleMM(claw,ink,242,n:n,per:s.steps(1,1,2,4))
            }
        }
        for i in origin..<s.m.v.count {
            s.m.v[i].p.y=max(-0.000046,s.m.v[i].p.y)
        }
    }
    func build() {
        body()
        for side:Float in [-1,1] {
            face(side);foot(side,false);foot(side,true)
        }
    }
}

// MARK: Habitat
enum SunLizard:CaseIterable {
    case skink,grass
    var taxon:String {self == .skink ? "Plestiodon japonicus":"Takydromus tachydromoides"}
    var piece:Piece {self == .skink ? .skink:.grassLizard}
    var size:Float {self == .skink ? 0.642:1}
    var yaw:Float {self == .skink ? 3.453:0.26}
    static let logCenter=P(-2.783,12.518)
    // Rest near the edge of the gravel bank, away from the field path.
    var at:V {pos(Self.logCenter)+up*0.312}
    func visible(_ w:World)->Bool {
        guard let j=w.community.taxa.firstIndex(where:{$0.name==taxon}),
              w.community.values.indices.contains(j) else {return false}
        return w.community.values[j]>=0.072
    }
    func pose(_ w:World,_ fraction:Float)->F {
        let t=(Float(w.tick%180)+fraction-1)*(tau/180)+(self == .grass ? 2.13:0)
        let pause=smooth(-0.742,0.87,sin(5*t-0.89))
        let turn=0.184*sin(2*t)-0.352*pause
        let pitch=0.055+0.056*sin(4*t+1.19)+0.119*pause
        let sway=0.074*sin(3*t)+0.041*sin(5*t)
        let blink=1-smooth(0.028,0.094,abs(atan2(sin(3*t-1.46),cos(3*t-1.46))))
        return F(turn,pitch,sway,blink)
    }
    func place(_ m:Mesh,_ w:World,_ fraction:Float,_ active:Bool) {
        m.pose(at,yaw)
        let white=V(repeating:1),p=pose(w,fraction)
        m.fit(.driftwood,.zero,east,up,south,white,size:0.718,bounds:0.707,phase:active ? size:0)
        if !active {return}
        m.fit(piece,.zero,east*size,up*size,south*size,white,
              size:0.181*size,bounds:0.136*size,phase:p.x,wind:p.y,offset:p.z,info:p.w)
    }
    func point(_ pose:F,_ a:V)->V {
        let pivot=V(0,0.008,0.043)
        let turn=pose.x*smooth(0.038,0.049,a.z)+pose.z*smooth(-0.005,-0.082,a.z)
        let pitch=pose.y*smooth(0.038,0.049,a.z)
        let center=a.z<0 ? V(0,0,-0.005):pivot
        let q=a-center
        let x=dir(turn+Float.pi*0.5),z=dir(turn)*cos(pitch)+up*sin(pitch),y=cross(z,x)
        return center+x*q.x+y*q.y+z*q.z
    }
    func views(_ w:World,_ f:Float)->[Camera] {
        let motion=pose(w,f)
        let ahead=dir(yaw)
        let side:Float=self == .skink ? -1:1
        let face=point(motion,V(0,0.01114,0.0572))
        let eye=at+(ahead*face.z+up*face.y+cross(up,ahead)*face.x)*size
        let rest=at-ahead*(self == .skink ? 0.003:0.018)+up*0.003
        return [
            Camera(center:rest,yaw:yaw+side*1.201,pitch:0.592,
                   radius:self == .skink ? 0.094:0.168),
            Camera(center:eye,yaw:yaw+side*0.981,pitch:0.257,radius:0.0267*size),
            Camera(center:at+(ahead*0.031+up*0.006)*size,
                   yaw:yaw-side*1.402,pitch:0.385,radius:0.083*size)
        ]
    }
}

struct Driftwood {
    // Fallen limb with splintered ends, worn flat in the middle.
    static func log(_ m:Mesh,_ level:Int) {
        let s=PanelShop(m,level)
        let length=s.steps(9,27,81,171)
        let sides=s.steps(19,43,128,311)
        let start=m.v.count
        let color=rgb(0x9a7653)
        let wood=rgb(0x5c4332)
        let edge=s.steps(2,4,10,19)
        s.shellMM(sides,length+edge*2,color,241) {j,d in
            let radius=sat(Float(min(j,length+edge*2-j))/Float(edge))
            let t=sat(Float(j-edge)/Float(length))
            let angle=atan2(d.y,d.x)
            let z:Float = -504+t*1024
            let wave=2.961*sin(0.011*z+13.17*d.x)
            let crag=sin(19*angle+0.041*wave)*sin(13*angle-0.311*wave)
            let flake=sin(37*angle+0.259*wave)
            let groove=17.93*smooth(-0.674,0.531,crag)*smooth(0.233,0.784,flake)
            let old=4.02*cos(d.x*5.41+0.003*z)
            let wear=153.47+crag*7.402+old+wave+flake*4.391-groove
            let x=wear*d.x*radius
            let y=wear*d.y*radius*1.243-171.23
            let rise=smooth(49.148,117,abs(x))+smooth(151,363,abs(z))
            let taper=min(1.0,rise)
            let p=d.x*12.115+d.y*7.572
            let fracture=91.442*pow(abs(sin(p*0.63)),30)+15.96*cos(p*3.42+1.157*d.x)
            let split=(radius*0.214+radius*radius*0.786)*(fracture+51.167*crag)
            let end=z-(smooth(377,520,abs(z))*(t>0.5 ? 1:-1))*split
            if radius<=0 {return V(0,-171.23,z)}
            let shoulder=smooth(-71,-31,y)
            return V(x+sin(z*0.0071)*12*taper,y*(1-shoulder*(1-taper)),end)
        }
        for k in start..<m.v.count {
            var v=m.v[k]
            let x=v.p.x,z=v.p.z
            let p=smooth(0.037,0.138,abs(x))+smooth(0.121,0.451,abs(z))
            let worn=smooth(-0.019,0.001,v.p.y)*(1-sat(p)*0.745)
            let pigment=wood+(color-wood)*worn
            v.c=F(pigment,worn)
            m.v[k]=v
        }
    }
}
