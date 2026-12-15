import Foundation
import simd

// Native survey butterflies have separate wing shapes and characters;
// they do not inherit the village fritillary's branching colour traits.
// https://www.cgr.mlit.go.jp/ootagawa/Bio/terrest/index188.htm
// https://www.qsr.mlit.go.jp/osumi/river/ikimono/kimotsuki_river_INSECT/i_namiageha.html
// https://y-field.com/butterfly/ageha/miyamakarasu/specimen.html
// https://y-field.com/butterfly/ageha/ageha/specimen2.html
enum Papilio:Int,CaseIterable {
    case maackii,xuthus
    var taxon:String {self == .maackii ? "Papilio maackii":"Papilio xuthus"}
    var green:Bool {self == .maackii}
    var scale:Float {green ? 1.19:1}
}

struct Tailwing {
    let s:PanelShop
    let front:Bool
    let kind:Papilio
    init(_ m:Mesh,_ level:Int,_ fore:Bool,_ type:Papilio) {
        s=PanelShop(m,level);front=fore;kind=type
    }

    // In mm, x from hinge to apex and z towards the antenna.
    // u follows the perimeter, v runs from the wing root outwards.
    static func arc(_ a:P,_ b:P,_ c:P,_ d:P,_ t:Float)->P {
        let r=1-t
        return a*(r*r*r)+b*(3*t*r*r)+c*(3*t*t*r)+d*(t*t*t)
    }
    func rim(_ u:Float)->P {
        if front {
            if u<0.34 {
                return Self.arc(P(0,3.26),P(9.21,11.43),P(37.16,33.7),P(42.17,26.62),u/0.34)
            }
            if u<0.82 {
                let g=(u-0.34)/0.48
                let a=Self.arc(P(42.17,26.62),P(45.1,22.31),P(31.64,5.71),P(30.69,-3.69),g)
                return a*(1-0.012*(1-cos(9*tau*g))*smooth(0.09,0.27,g))
            }
            return Self.arc(P(30.69,-3.69),P(18.24,-5.21),P(5.29,-3.77),P(0,-4.021),(u-0.82)/0.18)
        }
        if u<0.23 {
            return Self.arc(P(0,2.913),P(12.19,2.96),P(26.11,-1.134),P(28.07,-11.15),u/0.23)
        }
        if u<0.86 {
            let t=(u-0.23)/0.63
            let point=Self.arc(P(28.07,-11.15),P(29.56,-19.62),P(18.69,-28.96),P(8.672,-28.74),t)
            let lobes=0.5+0.5*cos(t*7*tau)
            return point*(1+0.049*pow(lobes,3)-0.014*sin(t*7*tau))
        }
        return Self.arc(P(9.097,-30.148),P(5.44,-27.59),P(1.636,-14.71),P(0,-3.985),(u-0.86)/0.14)
    }
    private func point(_ u:Float,_ v:Float)->V {
        let r=rim(u)
        let cells=front ? (u-0.34)*(9/0.48):(u-0.23)*(7/0.63)
        let wrinkle=cos(cells*tau-0.191*sin(3.14*v))
        let fold=sin(v*Float.pi)*(0.85+0.117*wrinkle)+0.072*v*wrinkle
        let depth:Float=front ? 0.982:-0.612
        let y=v*depth+fold*smooth(0,12.5,r.x)
        return V(r.x*v,y,r.y*v)
    }

    private struct Sample {let p,n,across,along:V}
    private func frame(_ u:Float,_ v:Float)->Sample {
        let a=max(0,u-0.0005),b=min(1,u+0.0005),h=max(v,0.003)
        let c=max(0,v-0.0005),d=min(1,v+0.0005)
        let x=(point(b,h)-point(a,h))/(b-a)
        let z=(point(u,d)-point(u,c))/(d-c)
        let n=cross(z,x)
        return Sample(p:point(u,v),n:length_squared(n)>0.000001 ? normalize(n)*(n.y<0 ? -1:1):up,across:x,along:z)
    }
    var pigment:Float {(front ? 258:259)+(kind.green ? 0:0.125)}
    private func vertex(_ p:V,_ n:V,_ k:Float,_ u:Float,_ v:Float) {
        s.m.add(p*0.001,n,V(repeating:k),pigment,u,v)
    }
    func membrane() {
        let m=s.m
        let cols=s.steps(50,100,200,400),rows=s.steps(4,11,23,47)
        let first=m.start,step=UInt32(cols+1)
        vertex(.zero,up,1,0.5,0)
        for i in 1...rows {
            let v=Float(i)/Float(rows)
            for j in 0...cols {
                let u=Float(j)/Float(cols),a=frame(u,v),k=m.start
                vertex(a.p,a.n,1,u,v)
                if j==0 {continue}
                if i==1 {m.i += [first,k-1,k]}
                else {m.face(k-step-1,k-1,k,k-step)}
            }
        }
    }
    // A continuation of the fourth marginal lobe forms the spatulate tail.
    // Stitch it to the tips of adjoining membrane triangles. Radially
    // stretching that arc all the way to the tip would pull the markings.
    func tail() {
        let m=s.m
        let k:Float=kind.green ? 1:0
        // Exactly the last transverse row of the membrane, including
        // coarser outlines. Split normals at the vein, never positions.
        let border=s.steps(50,100,200,400)
        let lo=border*56/100,hi=border*62/100,cols=hi-lo,rows=s.steps(6,13,29,49)
        let step=UInt32(cols+1)
        let axis=normalize(V(0.231+k*0.383,0,-1))
        let transverse=V(axis.z,0,-axis.x)
        let center=point(0.59,1)
        for j in 0...rows {
            let d=Float(j)/Float(rows)
            let w=0.654+(0.264+0.235*k)*smooth(0.242,0.711,d)
            let width=w*sqrt(max(0.001,1-pow(d,11)))
            let offset=axis*((11.113+2.653*k)*d)
            let drift=V(-0.439*k,1.317,-0.131*(1-k))*sin(d*3.141593)
            let flow=smooth(0,0.397,d)
            for i in 0...cols {
                let u=Float(i)/Float(cols),q=u*2-1
                let root=point(Float(i+lo)/Float(border),1)
                let edge=center+transverse*(q*width)
                let p=root+(edge-root)*flow+drift+offset+up*(0.112*(1-q*q)*flow)
                let normal=normalize(up+transverse*(q*0.188)+axis*(-0.277+0.566*d))
                let start=m.start
                m.add(p*0.001,normal,V(repeating:1),260+k*0.125,q,d)
                if i>0 && j>0 {m.face(start-step-1,start-1,start,start-step)}
            }
        }
    }
    static func vein(_ u:Float,_ v:Float,_ front:Bool)->Float {
        let aim:Float=front ? 0.463:0.329
        let fan:Float=front ? 0.31:0.589
        let width=fan+(1-fan)*smooth(0.153,0.842,v)
        return aim+(u-aim)*width
    }
    func veins() {
        let count=s.steps(0,7,17,31)
        guard count>0 else {return}
        let n=s.steps(3,5,6,9)
        let color=rgb(kind.green ? 0x172629:0x291f15)
        let total=front ? 9:7
        for j in 0...total {
            let arc:Float=front ? 0.34+0.48*Float(j)/9:0.23+0.09*Float(j)
            var guide=[F]()
            for i in 0...count {
                let v=0.082+0.917*Float(i)/Float(count)
                let a=frame(Self.vein(arc,v,front),v)
                let depth:Float=i==0 || i==count ? 0:0.157-0.102*v
                guide.append(F(a.p+a.n*0.027,depth))
            }
            s.spindleMM(guide,color,261,flatten:0.811,n:n,per:1)
        }
    }
    func mosaic() {
        let ranks=s.steps(0,0,0,front ? 147:131)
        if ranks==0 {return}
        var rng=RNG(seed:front ? 937:339)
        for j in 8..<ranks {
            let v=Float(j)/Float(ranks)
            let count=Int(354*v)
            for k in 1...count {
                let mid=Float(k)-(j%2==0 ? 0.25:0.75)
                let u=(mid+rng.r(-0.132,0.132))/Float(count)
                let a=frame(u,v)
                let w=rng.r(0.491,0.588)/Float(count),len=rng.r(1.131,1.463)/Float(ranks)
                let x=a.across*w,z=a.along*len
                let tilt=normalize(a.along)*rng.r(-0.123,0.074)
                let n=a.n,y=n*rng.r(0.027,0.061)
                let skew=normalize(a.across)*0.235
                let l=normalize(n+tilt-skew),r=normalize(n+tilt+skew)
                let root=a.p+n*0.008,crown=root+z+y,shoulder=root+z*0.74+y*0.692
                let color=rng.r(0.746,1.191)
                let i=s.m.start
                vertex(root-x*0.48,l,color*0.783,u-w*0.48,v)
                vertex(root+x*0.48,r,color*0.783,u+w*0.48,v)
                vertex(shoulder-x,l,color,u-w,v+len*0.74)
                vertex(shoulder+x,r,color,u+w,v+len*0.74)
                vertex(crown-x*0.799,l,color,u-w*0.799,v+len)
                vertex(crown+x*0.799,r,color,u+w*0.799,v+len)
                vertex(crown+n*0.016+z*0.088,n,color*1.098,u,v+len*1.088)
                s.m.face(i,i+2,i+3,i+1);s.m.face(i+2,i+4,i+5,i+3)
                s.m.i += [i+4,i+6,i+5]
            }
        }
    }
    func build() {
        membrane()
        if !front {tail()}
        veins()
        mosaic()
    }
}

struct PapilioBody {
    let s:PanelShop
    let kind:Papilio
    init(_ m:Mesh,_ level:Int,_ k:Papilio) {s=PanelShop(m,level);kind=k}
    var soot:V {rgb(kind.green ? 0x162123:0x28201a)}
    var yellow:V {rgb(kind.green ? 0x298c79:0xe7d49f)}
    func thorax() {
        let n=s.steps(6,14,35,72)
        let color=yellow,base=soot
        s.spindleMM([F(0,-0.872,-15.66,0),F(0,-0.68,-14.732,0.664),
                        F(0,-0.16,-7.42,1.384),F(0,0,-2.26,1.565),
                        F(0,0.135,0.215,1.611),F(0,0.102,1.817,0)],
                    base,261,flatten:1.07,n:n,per:s.steps(2,4,9,21)) {p,n in
            let phase=(p.z+15.73)*0.493
            let rings=smooth(0.877,0.995,phase-floor(phase))
            let stripe=smooth(0.151,0.03,abs(n.y-0.44))+smooth(0.142,0.038,abs(n.y+0.312))
            let touch:Float=self.kind.green ? 0.091:0.713
            return (base+(color-base)*stripe*touch)*(1-0.43*rings)
        }
        s.lobeMM(V(0,0.07,3.798),V(2.593,2.741,5.42),base,261,axis:south,n:n) {p,n in
            let a=smooth(0.171,0.042,abs(abs(n.x)-0.671))
            return base+(color-base)*a*smooth(-0.517,0.157,n.y)*(self.kind.green ? 0.179:0.831)
        }
        s.lobeMM(V(0,-0.046,10.086),V(2.197,2.203,2.711),base,261,axis:south,n:n)
        for side:Float in [-1,1] {
            let optic=V(side*1.774,0.277,10.684)
            let iris:Int=kind.green ? 0x15222a:0x201a18
            s.lobeMM(optic,V(1.407,1.619,1.546),rgb(iris),262,n:n)
            let a=V(side*0.75,0.441,11.177),b=V(side*0.813,-1.502,12.812)
            s.spindleMM([F(a,0),F(a+V(0.13*side,-1.46,0.913),0.631),
                           F(b,0.483),F(b+V(-0.07*side,1.451,0.417),0)],
                        color,261,n:s.steps(5,9,17,29))
            let end=V(side*8.94,5.361,26.779)
            s.spindleMM([F(0.75*side,1.08,10.887,0),F(1.03*side,1.688,11.614,0.224),
                           F(1.972*side,3.386,15.21,0.146),F(4.969*side,4.793,21.181,0.117),
                           F(7.551*side,5.282,24.883,0.165),F(8.341*side,5.338,26.106,0.316),
                           F(end,0.225),F(end+V(side*0.293,0.006,0.223),0)],
                        soot,261,n:s.steps(4,6,12,20),per:s.steps(1,3,6,9))
            s.lobeMM(V(side*1.021,1.481,11.289),V(0.34,0.45,0.344),yellow,261,n:s.steps(4,7,13,21))
            for j in 0...2 {leg(side,j)}
        }
    }
    // The two flowers have different throat depths. In a common body
    // frame, place the first two pairs of feet separately on the curved
    // surface of their respective petals. Verify against the triangulation.
    func landing(_ d:Float,_ j:Int)->V {
        if j==0 {
            let height:Float=kind.green ? (d<0 ? 0.014:0.584):(d<0 ? 2.154:1.544)
            return V(5.911*d,height-11.436,10.874)
        }
        let height:Float=kind.green ? (d<0 ? 0.070:0.996):(d<0 ? 1.162:0.484)
        return V(4.559*d,height-11.436,7.229)
    }
    func leg(_ d:Float,_ j:Int) {
        let x=Float(j)
        let h=V(d*1.27,-1.426,7.487-x*2.646)
        let c=h+V(d*0.553,-1.126,0.243)
        let knee=c+V(d*(1.946+0.546*x),-0.397,3.31-3.491*x)
        let ankle=knee+V(1.303*d,-4.183,1.521-1.478*x)
        let sole=j<2 ? landing(d,j):V(d*7.181,-8.761,-7.519)
        let arch=j<2 ? (sole+ankle)*0.5+V(0.217*d,0.224,0.153):V(d*6.513,-8.037,-5.282)
        let tooth=sole+V(-0.093*d,0.389,0.072)
        let n=s.steps(3,6,12,24)
        let first=s.m.v.count
        s.spindleMM([F(h,0),F(c,0.339),F(knee,0.293),F(ankle,0.151),F(arch,0.104),
                        F(tooth,0.071),F(sole,0)],
                    soot,270,n:n,per:s.steps(1,3,7,14))
        if s.level>0 {
            s.lobeMM(knee,V(0.296,0.291,0.293),soot*0.71+yellow*0.29,270,n:n)
            let edge=normalize(cross(ankle-knee,south))*0.126*d
            s.spindleMM([F(knee+edge,0),F(knee+edge*1.84,0.071),
                           F(ankle+edge*1.041,0.04),F(ankle,0)],
                        yellow,270,n:max(4,n/2))
        }
        for i in first..<s.m.v.count {
            s.m.v[i].p.w=h.z*0.001
            s.m.v[i].c.w=0.893-x*0.201
        }
    }
    func pile() {
        var rng=RNG(seed:10249)
        let count=s.steps(0,0,211,2392)
        for i in 0..<count {
            let d=rng.r(-0.914,0.968),phase=Float(i)*2.399963
            let a=cos(phase),b=sin(phase),width=sqrt(1-d*d)
            let root=V(2.554*width*a,2.712*width*b+0.07,3.798+d*5.39)
            let axis=normalize(V(a,b,-0.673))
            let tip=root+axis*rng.r(0.298,0.648)-south*rng.r(0.11,0.431)
            let n=normalize(V(a*width,b*width,d*0.5))
            let color:V
            if kind.green {
                color=(rng.r()<0.226 ? yellow:soot)*rng.r(0.524,1.126)
            } else {
                color=(abs(abs(a)-0.638)<0.191 && b>0 ? yellow:soot)*rng.r(0.723,1.215)
            }
            let x=normalize(cross(axis,south))*rng.r(0.012,0.041)
            let y=normalize(cross(axis,x))*0.029
            let start=s.m.start
            for v in [x,y,-x,-y] {
                let normal=normalize(n+normalize(v)*0.531)
                s.m.add((root+v)*0.001,normal,color,261)
            }
            s.m.add(tip*0.001,n,color*1.07,261)
            for j:UInt32 in 0...3 {s.m.i += [start+j,start+(j+1)%4,start+4]}
        }
    }

    // Follow a centreline of constant length. The two halves unroll
    // from below the palps, keeping their groove continuous along the tip.
    func siphon() {
        let count=s.steps(16,27,62,134),sides=s.steps(4,8,15,24)
        let white=rgb(0x563c23)
        for d:Float in [-1,1] {
            let start=s.m.v.count
            s.shellMM(sides,count,white,263) {j,u in
                let t=Float(j)/Float(count)
                let r:Float=j==0 || j==count ? 0:0.128-0.068*t
                return V(d*(0.126-0.067*t)+r*u.x,-1.151-11.964*t,12.13+r*u.y)
            }
            for i in start..<s.m.v.count {
                let y=s.m.v[i].p.y
                s.m.v[i].p.w=sat((-1000*y-1.151)/11.964)
            }
        }
    }
    func build() {thorax();pile();siphon()}
}

// MARK: Habitat

extension Papilio {
    var thorax:Piece {green ? .peacock:.tiger}
    func wing(_ fore:Bool)->Piece {
        green ? (fore ? .peacockFront:.peacockBack):(fore ? .tigerFront:.tigerBack)
    }
    func visible(_ w:World)->Bool {
        guard !w.rain,w.hour>=6,w.hour<=18,let i=w.community.taxa.firstIndex(where:{$0.name==taxon}),
              w.community.values.indices.contains(i) else {return false}
        return w.community.values[i]>=0.072
    }
    var patch:P {
        let z:Float=green ? 22.754:22.371
        return P(stream(z)+2.941,z)
    }
    var landing:V {pos(patch)}
    var stand:Nectar.Stand {green ? .azalea:.orange}
    func bloom(_ w:World,_ f:Float)->V {landing+stand.frame(w,f).columns.1*(stand.height*0.001)}
    var heading:Float {green ? 0.116:-0.089}
    func feeding(_ w:World)->Bool {
        let flower=green ? "Rhododendron reticulatum":"Pilosella aurantiaca"
        let season=stand.season
        guard season.contains(w.month),let j=w.community.taxa.firstIndex(where:{$0.name==flower}),
              w.community.values.indices.contains(j) else {return false}
        return w.community.values[j]>=0.072
    }
    struct Path {
        var p,x,y,z:V
        var yaw,flap,bend,sip,tuck:Float
        func place(_ a:V)->V {x*a.x+y*a.y+z*a.z}
    }
    func flight(_ w:World,_ f:Float)->Path {
        // A closed curve tangent to the flower. Land parallel to
        // the bank. Allow short hovering passes if nectar is absent.
        let tick=Float(w.tick%300)+f-1
        let u=tick<0 ? (tick+300)/300:tick/300
        let a=u*tau
        let sit=feeding(w)
        let progress=sit ? smooth(0.188,0.938,u):u
        let arc=tau*progress
        let fly=sit ? smooth(0.158,0.242,u)*smooth(0.967,0.88,u):1
        let reach=sit ? 1-smooth(0.117,0.153,u)*smooth(0.99,0.97,u):0
        let yaw=heading-arc+fly*(0.261*sin(5*arc)+0.066*cos(11*arc))
        let length:Float=1.02+0.161*sin(3*arc)+0.072*cos(8*arc)
        let span=V(-1+cos(arc),0,sin(arc))*length
        let start=dir(heading),side=cross(up,start)
        let horizontal=side*span.x+start*span.z
        let h=0.348+0.129*sin(3*arc)+0.04*sin(13*a)
        let air=0.182*fly+0.474*(1-cos(arc))
        let above=fly*(0.119+0.029*sin(17*a))+h*air
        let roll=fly*(-0.145+0.234*sin(7*arc))
        let pitch=fly*(0.188+0.081*cos(13*a))
        let front=dir(yaw),right=cross(up,front)
        let z=front*cos(pitch)+up*sin(pitch)
        let normal=up*cos(pitch)-front*sin(pitch)
        let x=right*cos(roll)+normal*sin(roll)
        let y=normal*cos(roll)-right*sin(roll)
        let wave=162*a+0.82*sin(7*a)
        let beat=0.373+0.841*sin(wave)
        let fan=0.387-0.368*cos(17*a+0.896*sin(5*a))
        let angle=fan+(beat-fan)*fly
        let roost=stand.frame(w,f)
        let stalk=sit ? 1-fly:0
        let vx=normalize(x+(roost*x-x)*stalk)
        let vz=normalize(z+(roost*z-z)*stalk)
        let vy=normalize(cross(vz,vx))
        let base=(-start*0.014+up*0.0114)*scale
        let fixed=bloom(w,f)+base+(roost*base-base)*stalk
        let drift:Float=sit ? 0:0.181
        let p=fixed+horizontal+up*(above+drift+0.0021*fly*sin(wave+0.742))
        let tuck=fly*(0.921+0.079*sin(13*a))
        return Path(p:p,x:vx,y:vy,z:normalize(cross(vx,vy)),yaw:yaw,flap:angle,bend:fly*cos(wave),sip:reach,tuck:tuck)
    }
    func place(_ m:Mesh,_ w:World,_ fraction:Float,_ awake:Bool) {
        guard awake && !w.rain && w.hour>=6 && w.hour<=18 else {return}
        let a=flight(w,fraction)
        m.pose(a.p)
        let white=V(repeating:1)
        let size=scale
        m.fit(thorax,.zero,a.x*size,a.y*size,a.z*size,white,
              size:0.04*size,bounds:0.036*size,phase:a.sip,wind:a.tuck)
        for fore in [true,false] {
            for side:Float in [-1,1] {
                let flap=a.flap+(fore ? 0.016:0)
                let x=a.x*(side*cos(flap))+a.y*sin(flap)
                let n=a.y*cos(flap)-a.x*(side*sin(flap))
                let pitch=0.16*a.bend
                let y=n*cos(pitch)-a.z*sin(pitch)
                let z=a.z*cos(pitch)+n*sin(pitch)
                let hinge=V(1.161*side,fore ? 1.357:0.951,fore ? 5.431:2.156)
                let offset=a.place(hinge)*(0.001*size)
                m.fit(wing(fore),offset,x*size,y*size,z*size,white,size:0.053*size,bounds:0.055*size)
            }
        }
    }
    func views(_ w:World,_ f:Float)->[Camera] {
        let a=flight(w,f)
        let center=a.p+(a.y*0.012+a.z*0.001)*scale
        let face=a.p+(a.y*0.0001+a.z*0.011)*scale
        return [
            Camera(center:center,yaw:a.yaw-0.819,pitch:0.761,radius:0.136*scale),
            Camera(center:face,yaw:a.yaw+0.457,pitch:0.041,radius:0.046*scale),
            Camera(center:center,yaw:a.yaw+3.142,pitch:1.441,radius:0.104*scale)
        ]
    }
}
