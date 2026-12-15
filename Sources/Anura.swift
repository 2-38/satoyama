import Foundation
import simd

// Two designs for the amphibians in the Hiroshima survey. The Ota River
// inventory shows the paired dorsal folds, tympanum and mottled flanks
// of the pond frog, and the lower profile and longitudinal warts of the
// wrinkled frog. Dimensions within the silhouette are artistic estimates.
struct Anura {
    let s:PanelShop
    let rugose:Bool
    private func blend(_ a:V,_ b:V,_ t:Float)->V {a+(b-a)*t}
    private var level:Int {s.level}
    private var earth:V {rgb(rugose ? 0x85674b:0x8b9053)}
    private var gold:V {rgb(rugose ? 0xc59e72:0xdec586)}
    private var cream:V {rgb(rugose ? 0xd7bc95:0xe5d5ae)}
    private var ink:V {rgb(rugose ? 0x37231a:0x221e12)}
    private var skin:Float {rugose ? 224.1:224}
    init(_ mesh:Mesh,_ n:Int,_ wrinkled:Bool) {
        s=PanelShop(mesh,n);rugose=wrinkled
    }
    // Station along the body, half width, belly and crown.
    private static let sections:[F]=[
        F(-32,0,10,10),F(-30,6,6.9,14),F(-26,11.6,5.1,18.1),
        F(-20,13.1,3.2,22),F(-11,14.3,2.5,24),F(-2,14,4.6,25.1),
        F(6,13.7,7.4,25.7),F(12,14,10.7,26),F(17,12.7,13.2,26.1),
        F(22,10.5,14.5,24.6),F(28,7.7,16,23.2),F(31.4,3.4,17,21.9),
        F(32,0,19.9,19.9)
    ]
    // The lateral outline near the jaw is rounder than a pure ellipse.
    private func body(_ section:F,_ p:P)->V {
        let width=1+0.092*p.y*p.y
        let y=0.5*(section.z+section.w+(section.w-section.z)*p.y)
        return V(p.x*section.y*width,y,section.x)
    }
    private func surface(_ t:Float,_ radians:Float,_ side:Float)->V {
        body(PanelShop.interpolate(Self.sections,t),P(sin(radians)*side,cos(radians)))
    }
    private func spot(_ p:V,_ seed:Float)->Float {
        let a=sin(p.x*0.816+p.y*1.117+p.z*0.794+seed)
        let b=cos(1.26*p.z+0.931*p.x-1.195*p.y+0.37*seed)
        let c=sin(2.727*p.x-1.492*p.y+2.15*p.z)
        return a+0.81*b+0.384*c+0.175*sin(6.29*p.x+8.914*p.z+4.877*p.y)
    }
    private func belly(_ p:V,_ n:V)->V {
        let head=smooth(7,17,p.z),chin=1-smooth(18,22.25,p.y)
        let flank=1-smooth(-0.78,-0.14,n.y)
        let dark=spot(p*V(0.792,1,0.746),6.73)
        let back=spot(p*V(0.945,0.693,0.516),1.88)
        let ochre=earth*(0.967+0.115*back)
        let green=rgb(rugose ? 0x927354:0x899b47)
        let dorsal=blend(ochre,green,smooth(-0.15,1.1,n.y+0.403*back))
        let ventral=max(smooth(0,0.8,-n.y-0.17*dark)*(1-head),head*chin)
        var c=blend(dorsal,cream,ventral)
        // A light rim surrounds the patches on the flank.
        let d=dark+(back-dark)*smooth(0.19,0.506,n.y)
        let pattern=smooth(-0.844,-0.285,n.y+0.146*back)*(1-head)
        let mask=smooth(0.436,0.862,d)*pattern
        let flankHue=blend(c,cream,mask*0.76)
        c=blend(flankHue,ink,smooth(0.797,1.126,d)*pattern*(rugose ? 0.59:1))
        let band=(1-smooth(0.9,2.71,abs(p.y-21.19-0.087*p.z)))*head
        c=blend(c,ink,band*(0.47+0.28*flank))
        if !rugose {
            let stripe=(1-smooth(0.527,0.778,abs(p.x+0.08*sin(2*p.z))))
            let spine=smooth(0.67,0.923,n.y)*(1-smooth(9,17,p.z))
            c=blend(c,rgb(0xe0cf62),stripe*spine)
        }
        return c*(0.55+0.45*smooth(1.94,11,p.y))
    }
    private func trunk() {
        let span=s.steps(8,22,68,174)
        let sections=(0...span).map{PanelShop.interpolate(Self.sections,Float($0)/Float(span))}
        let sides=s.steps(8,17,56,192)
        s.shellMM(sides,span,earth,skin,tint:belly) {j,p in
            // p=(cos a,sin a) around +Z.
            let q=body(sections[j],p)
            if level<2 {return q}
            let high=smooth(1,9,q.y)*(1-smooth(16,26,q.z))
            let h=high*spot(q*V(1.2,1.2,0.61),2.67)*(rugose ? 0.198:0.071)
            return q+V(p.x,p.y,0)*h
        }
        if level==0 {return}
        for side:Float in [-1,1] {
            let count=s.steps(0,1,2,2)
            for j in 0..<count {
                var ridge=[F]()
                let main=j==0
                if rugose && !main {continue}
                for i in 0...9 {
                    let u=Float(i)*0.111111
                    let t=(main ? 0.089:0.127)+(main ? 0.507:0.402)*u
                    let angle:Float=main ? 0.899+0.061*sin(t*7):0.494+0.04*sin(t*8)
                    let p=surface(t,angle,side)
                    let end=smooth(0,0.28,u)
                    let w:Float=main ? (rugose ? 0.52:0.813):0.325
                    ridge.append(F(p,w*(0.35+0.65*end)))
                }
                s.spindleMM(ridge,main && !rugose ? gold:earth*1.13,skin,flatten:0.744)
            }
        }
        if level<2 {return}
        var rng=RNG(seed:rugose ? 471:416)
        // Elongate glands follow the back. Smaller granular glands cluster
        // on the side of the body below the dorsolateral line.
        for k in 0..<(rugose ? 139:54) {
            let side:Float=k%2==0 ? -1:1
            let t=rng.r(0.11,0.519),angle=rng.r(0.078,1.79)
            if abs(angle-0.9)<0.12 || (!rugose && angle<0.834) {continue}
            let p=surface(t,angle,side)
            let w=rng.r(0.26,0.895)
            let r=V(w,w*0.83,w*rng.r(1.17,rugose ? 3.83:1.75))
            let c=blend(earth,gold,rng.r(0.02,0.86))
            if level==2 && r.z<0.98 {continue}
            let tangent=surface(t+0.015,angle,side)-surface(t-0.015,angle,side)
            let vertical=V(sin(angle)*side,cos(angle),0)
            s.lobeMM(p-vertical*w*0.21,r,c,skin,axis:tangent,vertical:vertical,n:level==2 ? 6:15)
        }
    }
    // Aperture and lid dimensions paired with the piece vertex functions.
    private func orbit(_ side:Float) {
        let axis=normalize(V(side*0.804,0.12,0.591))
        let right=normalize(cross(up,axis)),vertical=cross(axis,right)
        let eye=V(10.11*side,24.81,17.61)
        let globe=eye+axis*0.59
        let n=s.steps(7,17,39,87)
        let outer=globe-axis*1.37
        let cheek=outer-V(1.683*side,1.807,1.44)
        s.lobeMM(cheek,V(6.63,5.839,3.522),earth,skin,axis:axis,n:n) {p,d in
            let band=smooth(19.42,22.68,p.y)*(1-smooth(23.1,25.2,p.y))
            return blend(earth,ink,band*0.73)*(1+spot(p,0.133)*0.135)
        }
        s.lobeMM(outer,V(repeating:4.58),earth,skin,axis:axis,n:n) {p,d in
            let h=dot(d,axis)
            let fleck=spot(p,2.182)
            let arc=blend(earth,gold,smooth(0.568,0.807,h)*0.983)
            return arc*(0.92+0.12*fleck)*(0.78+0.22*smooth(20,25,p.y))
        }
        // The black eye and gold iris share a convex, clear surface.
        s.lobeMM(globe,V(repeating:3.6),ink,225,axis:axis,n:n) {_,d in
            let u=dot(d,right),v=dot(d,vertical)
            let r=length(P(u*0.818,v*1.28))
            let brown=blend(rgb(0x956320),rgb(0xf6d579),smooth(0.292,0.63,r))
            return blend(rgb(0x100c09),brown,smooth(0.326,0.373,r))
        }
        if level<1 {return}
        let across=s.steps(5,12,23,66),verticals=s.steps(1,5,13,36)
        // Sweep a lower lid along a concentric sphere. Both ends finish
        // inside the upper fold, even when the aperture opens fully.
        let stride=UInt32(across+1),mat:Float=226
        for j in 0...verticals {
            let t=Float(j)/Float(verticals),a = -1.345+t*0.376
            for i in 0...across {
                let u=Float(i)*2.278/Float(across)-1.139
                let d=right*sin(u)+(vertical*sin(a)+axis*cos(a))*cos(u)
                let c=blend(earth,gold,0.22+0.51*smooth(0.79,1,t))
                let k=s.m.start
                s.m.add((globe+d*3.659)*0.001,d,c,mat,u,t)
                if i<across && j<verticals {
                    s.m.face(k,k+1,k+stride+1,k+stride)
                }
            }
        }
    }
    private func head() {
        for side:Float in [-1,1] {
            orbit(side)
            if level==0 {continue}
            let p=V(13.493*side,20.538,9.72),normal=normalize(V(side,0.156,0.041))
            let n=s.steps(4,11,26,60)
            // A depressed tympanum framed by a raised annulus.
            s.lobeMM(p-normal*1.99,V(4.993,3.962,2.114),earth,skin,axis:normal,n:n) {p,d in
                let fold=smooth(0.665,0.908,dot(d,normal))
                return blend(earth,ink,fold)*(1+0.174*spot(p,5.48))
            }
            s.lobeMM(p-normal*0.536,V(2.71,2.59,0.795),gold,skin,axis:normal,n:n) {_,d in
                let h=dot(d,normal)
                let centre=blend(rgb(0x593922),rgb(0x96622e),smooth(0.65,0.988,h))
                return blend(centre,gold,1-smooth(0.635,0.779,h))
            }
            var line=[F](),shadow=[F]()
            // The seam follows a level of the transverse section through
            // to the end of the nose and does not float past the snout.
            let steps=s.steps(4,8,16,31)
            for k in 0...steps {
                let u=Float(k)/Float(steps)
                let t=0.522+0.478*u
                let q=surface(t,1.892-0.08*u,side)
                let w=0.793-0.541*smooth(0.159,0.96,u)
                line.append(F(q+up*(0.28*w)-east*side*w*0.36,w*0.928))
                shadow.append(F(q-up*(0.51*w),0.28*w+0.096))
            }
            let sides=s.steps(4,6,11,18)
            s.spindleMM(line,cream,skin,n:sides,per:2)
            s.spindleMM(shadow,ink,skin,n:sides,per:2)
            let nostril=surface(0.867,0.736,side)
            let nose=normalize(V(side*0.41,0.88,0.494))
            s.lobeMM(nostril,V(0.76,0.937,0.49),gold,skin,axis:nose,n:sides)
            s.lobeMM(nostril+nose*0.373,V(0.451,0.593,0.20),ink,skin,axis:nose,n:sides)
        }
    }
    private func limbs(_ side:Float) {
        let pale=blend(cream,earth,0.39)
        func span(_ p:[F],_ thickness:Float,_ band:V,_ phase:Float,_ hind:Bool) {
            let curve=p.map{F(side*$0.x,$0.y,$0.z,$0.w)}
            let sides=hind ? s.steps(6,12,24,53):s.steps(5,9,19,38)
            s.spindleMM(curve,earth,skin,flatten:thickness,n:sides,tint:{p,d in
                let pos=V(abs(p.x),p.y,p.z)
                let f=spot(pos*1.06,5.61)
                let a=cos(dot(pos,band)+phase+f*0.38)
                let stripe=smooth(0.418,0.832,a)
                let base=blend(earth,pale,0.322+0.194*f)
                let c=blend(base,ink,stripe*(rugose ? 0.484:0.778))
                let belly=1-smooth(-0.88,-0.247,d.y+f*0.17)
                return blend(c,pale,belly)*(0.538+0.462*smooth(0,6.2,p.y))
            })
        }
        // A muscular thigh and folded shin. Their long axes return in
        // opposite directions and the hock lies behind the rump.
        span([F(6,11,-27,0),F(9,12,-25,5.1),F(14.3,13.7,-20.11,7.06),
              F(17.55,14.4,-13,6.85),F(18.96,13.46,-7.72,4.27),F(19,11.19,-5.3,0)],
             1.062,V(0.333,0.091,0.494),2.25,true)
        span([F(18.51,14.46,-5.87,0),F(20.41,11.93,-7.9,3.46),F(21.38,8.09,-13,4.62),
              F(21.91,5.28,-20.48,5.04),F(19.11,4.6,-29.43,4.01),
              F(16.88,3.33,-34.72,2.39),F(15.15,2.91,-36.69,0)],
             0.937,V(0.633,0.188,0.491),0.1,true)
        span([F(16.14,3.89,-36.57,0),F(16.21,3.17,-34.16,2.27),
              F(16.7,2.14,-30.17,2.46),F(17.23,1.86,-22.19,2.46),
              F(17.83,1.627,-15.81,2.54),F(18.54,1.18,-10.42,1.63),F(19,1,-8.1,0)],
             0.575,V(0.586,0.224,0.723),2.87,false)
        // Forelimb bearing weight under the jaw. Avoid a spherical
        // shoulder at the elbow by continuing the flexor past the joint.
        span([F(8.15,16,8,0),F(11,15.55,8,3.09),F(14.89,12.37,6.27,3.8),
              F(18.07,9.43,2.73,2.83),F(18.54,7,1.25,0)],
             0.98,V(0.618,0.592,0.06),0.67,false)
        span([F(17.22,9.1,1.12,0),F(18.18,8.65,3.46,2.51),F(17.47,6.717,7.58,2.78),
              F(17.13,3.53,11.72,2.03),F(17.952,1.62,14.2,1.62),F(18.41,1.19,15.6,0)],
             0.94,V(0.219,0.562,0.681),0.46,false)
        if level>0 {
            fingers(side,false)
            fingers(side,true)
        }
    }
    private func fingers(_ side:Float,_ hind:Bool) {
        let center=V(side*(hind ? 18.68:18.4),1.131,hind ? -9.3:15.837)
        let pale=blend(cream,earth,0.31)
        let n=s.steps(5,6,9,18)
        s.lobeMM(center,V(hind ? 3.16:2.36,1.21,hind ? 3.24:2.681),pale,skin,n:n)
        let ends=hind ? [P(-5.52,6.78),P(-1.83,9.69),P(2.617,12.661),P(9.27,14.572),P(10.95,7.33)]:
                        [P(-4.489,6.09),P(0.96,9.55),P(6.639,8.56),P(6.74,3.861)]
        var toes=[[F]]()
        for (k,end) in ends.enumerated() {
            let shift=Float(k)-(hind ? 2:1.5)
            let p=center+V(side*0.958*shift,-0.327,0.61)
            let tip=V(center.x+side*end.x,0.527,center.z+end.y)
            let middle=blend(p,tip,0.616)+V(side*(0.335*shift-0.113),0.035,-0.447)
            let curve=[F(p-up*0.03,0),F(blend(p,middle,0.265),0.889),F(blend(p,middle,0.734),0.645),
                       F(middle,0.732),F(blend(middle,tip,0.62)-up*0.071,0.51),F(tip,0.635),
                       F(tip+normalize(tip-middle)*0.661,0)]
            s.spindleMM(curve,pale,skin,flatten:0.836,n:n,per:s.steps(1,1,3,6))
            toes.append(curve)
        }
        if !hind || level<2 {return}
        // The interdigital web is thin, with a concave margin.
        let span=s.steps(1,2,5,17)
        let count=UInt32(span+1)
        for i in 1..<toes.count {
            for row in 0...span {
                let f=Float(row)/Float(span)
                for j in 0...span {
                    let t=Float(j)/Float(span)
                    let depth=0.119+f*(0.514-0.143*sin(t*Float.pi))
                    let a=PanelShop.interpolate(toes[i-1],depth).xyz
                    let b=PanelShop.interpolate(toes[i],depth).xyz
                    let q=blend(a,b,t)-up*(sin(t*Float.pi)*0.225)
                    let k=s.m.start
                    s.m.add(q*0.001,up,pale*(0.615+0.145*f),skin)
                    if row<span && j<span {
                        s.side(k,k+1,k+count+1,k+count,side>0)
                    }
                }
            }
        }
    }

    func build() {
        trunk()
        head()
        for side:Float in [-1,1] {limbs(side)}
    }
}

// MARK: Habitat

// The boulders persist even when weather or population takes the
// visitors out of the scene. The plateau and the soles use local y=0.
enum FrogBank:CaseIterable {
    case pond,wrinkled
    var taxon:String {self == .pond ? "Pelophylax nigromaculatus":"Glandirana rugosa"}
    var piece:Piece {self == .pond ? .pondFrog:.wrinkledFrog}
    var size:Float {self == .pond ? 1:49/64}
    var yaw:Float {self == .pond ? -1.931:-0.947}
    var at:V {
        let z:Float=self == .pond ? 4.273:4.841
        return V(stream(z)+1.503,self == .pond ? 0.047:0.041,z)
    }
    func visible(_ w:World)->Bool {
        guard let i=w.community.taxa.firstIndex(where:{$0.name==taxon}),
              w.community.values.indices.contains(i) else {return false}
        return w.community.values[i]>=0.072
    }
    var views:[Camera] {
        let ahead=dir(yaw)
        let side:Float=self == .pond ? 1:-1
        let eye=up*0.0201+ahead*0.0151+cross(up,ahead)*(0.0039*side)
        return [
            Camera(center:at+(up*0.013-ahead*0.001)*size,
                   yaw:yaw+side*0.986,pitch:0.286,radius:0.0793*size),
            Camera(center:at+eye*size,yaw:yaw+side*0.62,pitch:0.086,radius:0.048),
            Camera(center:at+(up*0.013-ahead*0.002)*size,
                   yaw:yaw-side*1.98,pitch:0.733,radius:0.096*size)
        ]
    }
    func place(_ m:Mesh,_ w:World,_ fraction:Float,_ here:Bool) {
        m.pose(at,yaw)
        let white=V(repeating:1)
        m.fit(.graniteShelf,.zero,east,up,south,white,size:0.192,bounds:0.476,phase:here ? 1:0,info:size)
        guard here else {return}
        // Keep the beat independent of the instancing order and refresh
        // rate, even after an offline catch-up or a rewind in a replay.
        let t=(Float(w.tick%3600)+fraction-1)*0.1
        let v=self == .pond ? t:t+0.742
        let beat=v*(tau*(self == .pond ? 457:381)/360)
        let lift=0.5+0.5*sin(beat+sin(v*(tau*(self == .pond ? 228:191)/360))*0.372)
        let full=0.599+0.401*pow(sin(v*(tau/9)),2)
        let period:Float=self == .pond ? 6:7.5
        let mark=v.truncatingRemainder(dividingBy:period)
        let shut=smooth(1.611,1.733,mark)*(1-smooth(1.796,1.922,mark))
        let axes=V(size,self == .pond ? size:size*0.94,size)
        m.fit(piece,.zero,east*axes.x,up*axes.y,south*axes.z,white,
              size:0.064*size,bounds:0.052*size,phase:shut,wind:lift*full)
    }
    static func rock(_ m:Mesh,_ level:Int) {
        let s=PanelShop(m,level)
        let profile=[F(0,-454,0,0),F(57,-396,0,0),F(93,-264,0,0),
                     F(115,-101,0,0),F(121,-48,0,0),F(113,-22,0,0),
                     F(91,-8,0,0),F(70,-2,0,0),F(51,0,0,0),F(33,0,0,0),F.zero]
        let span=s.steps(10,17,62,159)
        let rows=(0...span).map{PanelShop.interpolate(profile,Float($0)/Float(span))}
        s.shellMM(s.steps(9,18,66,171),span,rgb(0x948472),227) {i,axis in
            let row=rows[i],x=row.x*axis.x,z = -row.x*axis.y
            let h=cos(0.096*x+0.105*z+0.05*row.y)
            let fine=sin(0.331*x-0.281*z+0.061*row.y)*cos(0.481*x+0.188*z)
            let terrace=smooth(51,109,row.x)
            let height=min(0,row.y)+terrace*(3.747*h+2.09*fine-5.89)
            let width=1+terrace*(0.043*h+0.014*fine+0.136*sin(x*0.021))
            return V(x*width,height,z*width*0.837)
        }
    }
}
