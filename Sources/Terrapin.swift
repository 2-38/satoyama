import Foundation
import simd

// Both basking poses share a 200 mm construction frame, +Z anterior.
// The scute joins and longitudinal keels are modelled in the surface.
// Ring spacing and individual markings are artistic estimates. References:
// https://www.nies.go.jp/biodiversity/invasive/DB/detail/30030.html
// https://www.nies.go.jp/biodiversity/invasive/DB/detail/30050.html
// https://ikimono.city.nagoya.jp/nagoya/miwakekata/
struct Terrapin {
    let s:PanelShop
    let slider:Bool
    private var bone:V {rgb(slider ? 0xdec571:0xb49361)}
    private var stone:V {rgb(slider ? 0x71633d:0x514238)}
    private var dark:V {rgb(slider ? 0x232821:0x281f1a)}
    private var skin:V {rgb(slider ? 0x45482e:0x433e35)}
    private var ochre:V {rgb(slider ? 0xe2d473:0xcab665)}
    private var shield:Float {slider ? 233:233.1}
    init(_ m:Mesh,_ level:Int,_ light:Bool) {
        s=PanelShop(m,level);slider=light
    }
    private func mix(_ a:V,_ b:V,_ x:Float)->V {a+(b-a)*x}

    // Distance to the nearest vertebral, costal or marginal scute
    // boundary in the projected disk, in mm. Stagger the five central
    // plates against the four lateral ones on each side.
    private func groove(_ x:Float,_ z:Float,_ distance:Float)->Float {
        let rim=(distance-0.803)*91
        if rim>0 {
            let phi=atan2(abs(x),z)
            let k=max(0,(phi-0.052)/(Float.pi-0.052))*12
            let seam=phi<0.052 ? 0.052-phi:abs(k-k.rounded())*0.236
            return min(rim,seam*84)
        }
        let axis=abs(x)
        let drift=0.039*sin(8.42*z+9.46*x)+0.197*(axis*axis)
        let u=2.5+z*3.031+drift
        let width=0.233+0.276*abs(u-u.rounded())
        let side=abs(x)-width*sqrt(max(0,1.024-z*z))
        let a=side>0 ? u+0.5:u
        let rib=abs(a-a.rounded())*31.2
        return min(-rim,abs(side)*64,rib)
    }

    private func vault() {
        let n=s.steps(26,69,183,421)
        let span=s.steps(13,39,84,174)
        let under=s.steps(4,8,13,19)
        let width:Float=slider ? 76.8:69.2
        let dome:Float=slider ? 34.16:38.27
        let rows=(0...span).map {j->P in
            if j<under {
                let d=Float(j)/Float(under)
                return P(sin(d*1.571),3.91+cos(d*1.571)*2.541)
            }
            let d=Float(j-under)/Float(span-under)
            return P(cos(d*Float.pi*0.5),0)
        }
        s.shellMM(n,span,stone,shield,tint:{p,d in
            let edge=smooth(37.1,32.5,p.y)
            let base=mix(stone,dark,edge*0.36)
            return mix(base,bone,0.633*(1-smooth(1.07,3.47,abs(p.y-32.916))))
        }) {j,polar in
            if j==0 {return V(0,31,0)}
            if j==span {return V(0,35+dome+(slider ? 1.41:5.537),0)}
            let ring=rows[j],r=ring.x
            let x=r*polar.x,z = -r*polar.y
            let g=self.groove(x,z,r)
            let phi=atan2(abs(x),z)
            let t=max(0,(phi-0.052)/(Float.pi-0.052))*12
            let saw=1-smooth(0,0.246,abs(t-t.rounded()))
            let tooth=smooth(-0.223,-0.804,z)*smooth(0.873,0.996,r)*saw
            let notch:Float=1-tooth*(slider ? 0.032:0.004)
            let a=1-0.087*z+0.123*z*z
            let xx=x*width*a*notch
            let zz=z*100*notch
            let rise:Float=2.161*z+2.628*abs(x)*smooth(0.71,1,r)
            if j<under {
                let side=0.886+0.114*r
                return V(xx*side,34.375-ring.y+rise,zz*side)
            }
            let h=pow(max(0,1-pow(r,2.538)),0.924)
            let rim=2.116*smooth(0.904,0.994,r)-3.184*smooth(0.765,0.89,r)
            let undulation=1.207*sin(9.17*r+2.971*x+9.36*z)*smooth(0.1,0.487,r)
            let wear=0.29*sin(xx*0.39)*sin(zz*0.283)
            let crown=(undulation+wear)*smooth(0.99,0.81,r)
            let across=sqrt(max(0,1-z*z))
            let keel=1-smooth(0.006,0.091,abs(x))
            let lateral=1-smooth(0.014,0.109,abs(abs(x)-0.587*across))
            let ribs=(slider ? 1.41*keel:5.537*keel+5.974*lateral)*(1-smooth(0.647,0.832,r))
            let gutter=(1-smooth(0.021,1.458,g))*(s.level<2 ? 0.396:0.837)
            let roll=0.157*sqrt(max(0,r))*cos(g*3.971)
            return V(xx,35+dome*h+rise+rim+ribs-gutter+roll+crown,zz)
        }
    }

    private func underside() {
        let n=s.steps(11,29,59,108)
        s.lobeMM(V(0,27,-2.853),V(59.23,23.004,77.4),dark,234,n:n)
        s.lobeMM(V(0,17.4,-5.13),V(54.106,15.1,82.104),bone,234,n:n) {p,d in
            let band=sin(0.137*p.z+sin(0.087*p.x))
            let center=smooth(0.827,3.14,abs(p.x))
            let blocks=center*smooth(0.017,0.228,abs(band))
            let patch=0.533+0.162*sin(0.198*p.z)+0.267*sin(0.271*p.x)
            return mix(bone,dark,blocks*(slider ? patch:0.936))
        }
        for side:Float in [-1,1] {
            let center=V(54.966*side,25.618,-2.551)
            let axis=normalize(V(side*0.919,-0.272,0))
            s.lobeMM(center,V(38.9,14.411,11.492),bone,234,axis:axis,n:n/2+3) {p,d in
                let spots=cos(p.z*0.153+sin(p.y*0.217)*0.664)+sin(p.y*0.347)*0.272
                return mix(slider ? bone:rgb(0x754736),dark,0.179+0.821*smooth(-0.345,0.537,spots))
            }
        }
        let end:Float=slider ? -126.5:-153.8
        s.spindleMM([F(0,20,-63,0),F(0,19.03,-72.21,9.37),F(-1,13.4,-87.74,7.09),
                     F(-4.113,6.33,-102,4.533),F(-10,3.41,end+9.15,2.155),F(-12,2.018,end,0)],
                    skin,234,flatten:0.864)
    }

    private func limbs(_ side:Float,_ rear:Bool) {
        let direction:Float=rear ? -1:1
        let leg=[F(24.31,22.6,34.18,0),F(36.927,21.27,42.193,13.7),
                 F(54.627,19.987,46.15,11.865),F(62.477,17.39,45.137,10.873),
                 F(69.523,15.07,53.94,11.84),F(70.76,9.642,63.886,10.774),
                 F(71.05,6.938,72.581,9.549),F(72.24,6.761,80.92,10.21),
                 F(73.804,5.616,87.014,7.246),F(75.44,4.341,93.341,0)]
        let base=leg.map{p->F in
            var q=p
            if rear {
                q.x+=4.12*sin(p.z*0.041)
                q.z+=3.856
            }
            q.x*=side;q.z*=direction
            return q
        }
        let scale:Float=rear ? 0.538:0.612
        let startIndex=s.m.v.count
        let sides=s.steps(7,14,26,53)
        let span=s.steps(1,2,5,9)
        s.spindleMM(base,skin,234,flatten:scale,n:sides,per:span) {p,d in
            let stripe=0.795*p.y+0.11*p.z+0.186*p.x
            let fleck=sin(stripe)+0.915*cos(0.617*p.z+0.652*p.x)
            return mix(skin,ochre,smooth(0.898,1.65,fleck)*0.598)
        }
        // The broad pads bend over the lateral digits. Each keratin
        // claw narrows before it touches the shelf.
        let n=s.steps(4,7,11,17)
        var paths=[[F]]()
        let total=rear ? 4:5
        for j in 0..<total {
            let f=Float(j)-Float(total-1)*0.5
            let spread=f/(Float(total-1)*0.5)
            let start=base[7].xyz+V(side*f*2.945,-0.257,0)
            let bent=base[8].xyz+V(side*spread*9.173,-1.12,-direction*1.615*abs(f))
            let tip=V((78.46+spread*13.191)*side,2.947,(98.186-abs(f-0.38)*3.672+(rear ? 4:0))*direction)
            let end=tip+V((1.638+f)*side,-3.035,(rear ? 4.807:6.933)*direction)
            let knuckle=tip*0.928+end*0.072
            let line=[F(start-up*2,0),F(start,3.417),F(bent,3.264),F(knuckle,2.413),F(tip+(end-tip)*0.58,0)]
            paths.append(line)
            s.spindleMM(line,skin,234,flatten:0.79,n:n,per:s.steps(1,2,4,7))
            if s.level>0 {
                let arc=tip+(end-tip)*0.623+up*0.771
                s.spindleMM([F(tip-(end-tip)*0.21,0),F(tip,1.647),F(arc,0.926),F(end,0)],
                            rgb(slider ? 0x837041:0x726153),234,flatten:0.774,n:n,per:s.steps(1,1,2,4))
            }
        }
        guard s.level>0 else {return}
        let div=s.steps(2,3,8,14)
        for a in 1..<total {
            for j in 0...div {
                for i in 0...div {
                    let u=Float(i)/Float(div)
                    let v=Float(j)/Float(div)
                    let t=0.329+v*(0.39-0.137*sin(u*Float.pi))
                    let pa=PanelShop.interpolate(paths[a-1],t)
                    let pb=PanelShop.interpolate(paths[a],t)
                    let p=mix(pa.xyz,pb.xyz,u)-up*(0.79+1.688*sin(u*Float.pi))
                    let k=s.m.start,count=UInt32(div+1)
                    s.m.add(p*0.001,up,skin*(0.548+0.332*v),234)
                    if i<div && j<div {
                        s.side(k,k+1,k+count+1,k+count,side*direction>0)
                    }
                }
            }
        }
        // Forearm scales use the same tangent and outer radius as the skin.
        if s.level>1 {
            let rows=s.steps(0,0,5,11)
            for i in 0..<rows {
                let t=0.434+0.325*(Float(i)+0.5)/Float(rows)
                let row=Int((t*Float(span*(base.count-1))).rounded())
                let d=normalize((PanelShop.interpolate(base,t+0.009)-PanelShop.interpolate(base,t-0.009)).xyz)
                for j in -2...2 {
                    let offset=(Float(j)+(i%2==1 ? 0.237:-0.237))*0.055
                    let k=Int(((0.25+offset)*Float(sides)).rounded())
                    let sample=s.m.v[startIndex+1+(row-1)*sides+k]
                    let sky=sample.n.xyz
                    let o=sample.p.xyz*1000-sky*1.117
                    let col=(i+j)%3==0 ? bone:mix(ochre,skin,0.69)
                    s.lobeMM(o,V(1.733,1.659,2.349),col,234,axis:d,vertical:sky,n:s.level==2 ? 5:9)
                }
            }
        }
    }

    func body() {
        vault();underside()
        let first=s.m.v.count
        for side:Float in [-1,1] {
            limbs(side,true);limbs(side,false)
        }
        for i in first..<s.m.v.count {
            // Flatten the pads against the basking surface.
            let y=s.m.v[i].p.y
            if y<0.0008 {s.m.v[i].p.y=max(-0.00022,y*1.069-0.0000552)}
        }
    }

    private func expression(_ p:V,_ normal:V)->V {
        let side=smooth(0,0.59,abs(normal.x))
        let t=p.z
        let y=p.y
        let q=y-0.482*t+0.00431*(t-63.8)*(t-63.8)
        let edge=smooth(-0.191,0.61,-normal.y)
        let base=mix(skin,mix(ochre,skin,0.393),edge)
        let bend=q+0.675*sin(0.254*t+0.368*p.y)
        let pattern=0.517+0.482*cos(bend*1.466+sin(0.313*t)*0.769)
        let line=smooth(0.451,0.91,pattern)
        let stripes=line*(slider ? 0.957:0.51)*(1-smooth(0.344,0.891,normal.y))
        var c=mix(base,ochre,stripes*(1-smooth(49.221,65.103,t)))
        let brow=0.276*t+5.87+sin(0.363*t)
        let browLine=1-smooth(0.151,slider ? 1.501:0.741,abs(y-brow))
        let low=0.284*t-3.148+1.137*sin(t*0.22)
        let lip=1-smooth(0.153,1.283,abs(y-low))
        let stripe=max(browLine,lip)*smooth(21,51.967,t)
        c=mix(c,ochre,stripe*0.949)
        if slider {
            let band=abs(y-(0.252*t+3.491))
            let spot=length(P((t-57.925)*0.081,band*0.294))
            let red=mix(rgb(0xe23912),rgb(0xcc7721),smooth(0.291,1.08,spot))
            c=mix(c,red,(1-smooth(0.764,1.101,spot))*side)
            let arch=1-smooth(0.33,1.211,abs(abs(p.x)-6.1+sin(t*0.263)))
            c=mix(c,ochre,arch*smooth(0.385,0.914,normal.y))
        } else {
            let dots=sin(t*0.883+q*1.728)+cos(q*1.621-t*0.658)
            let dot=smooth(0.72,1.761,dots)*0.87
            let stripe=abs(length(P((t-58.22)*0.146,(y-20.547)*0.203))-1)
            c=mix(c,ochre,side*max(dot*(1-smooth(47.83,64.332,t)),1-smooth(0.064,0.207,stripe)))
        }
        let jaw=y-(13.184+0.188*(t-65)+0.0175*pow(max(0,t-82),2))
        let muzzle=smooth(62.87,75.952,t)
        c=mix(c,bone,(1-smooth(0.411,1.423,abs(jaw+1.726)))*muzzle)
        return mix(c,dark*0.342,(1-smooth(0.317,0.882,abs(jaw)))*muzzle)
    }
    private func eye(_ side:Float) {
        let n=s.steps(7,19,39,66)
        let axis=normalize(V(side*0.893,0.167,0.461))
        let right=normalize(cross(up,axis)),sky=cross(axis,right)
        let globe=V(side*14.434,24.502,74.201)
        let root=globe-axis*1.986
        s.lobeMM(root,V(6.157,5.287,4.76),skin,234,axis:axis,n:n) {p,d in
            let band=smooth(0.391,0.91,dot(axis,d))
            return mix(skin,ochre,band*0.71)
        }
        s.lobeMM(globe,V(repeating:3.961),dark,235,axis:axis,n:n)
        if s.level<1 {return}
        let width=s.steps(6,13,31,62),height=s.steps(3,7,12,26)
        let stride=UInt32(width+1)
        for j in 0...height {
            let t=Float(j)/Float(height)
            let a = -1.345+0.376*t
            for i in 0...width {
                let u=Float(i)/Float(width)*2.268-1.134
                let d=right*sin(u)+(sky*sin(a)+axis*cos(a))*cos(u)
                let k=s.m.start
                let hue=mix(skin,ochre,0.377+0.422*smooth(0.718,0.95,t))
                s.m.add((globe+d*4.021)*0.001,d,hue,236,u,t)
                if j<height && i<width {s.m.face(k,k+1,k+stride+1,k+stride)}
            }
        }
    }

    func head() {
        let n=s.steps(11,31,62,133)
        // Neck diameter changes at the shell rim. From there, lift the
        // jaw and draw the beak up toward the nostrils.
        let knots:[F]=[F(-19,5.68,0,0),F(-13.47,6.521,16.8,13.49),F(1,4.016,14.68,10.41),
                       F(19,0.871,11.73,9.748),F(34,1.131,11.398,10.368),
                       F(43.79,5.621,11.614,11.156),F(50.5,11.417,13.03,12.668),
                       F(59,16.42,16.683,14.515),F(67,18.889,17.961,14.219),
                       F(75.211,19.33,16.041,13.627),F(82.17,19.63,13.916,11.143),
                       F(89.929,20.376,8.914,7.932),F(92.806,21.292,5.017,5.104),
                       F(94.683,21.433,0,0)]
        let span=s.steps(13,36,90,203)
        let sections=(0...span).map{ PanelShop.interpolate(knots,Float($0)/Float(span)) }
        s.shellMM(n,span,skin,234,tint:expression) {j,d in
            let profile=sections[j]
            let z=profile.x
            let folds=0.496*sin(z*1.186+d.y*2.917)*smooth(2,14,z)*(1-smooth(45,58,z))
            let y=profile.y+d.y*(profile.w+folds)
            let jaw=y-(13.184+0.188*(z-65)+0.0175*pow(max(0,z-82),2))
            let crease=(1-smooth(0.154,1.033,abs(jaw)))*smooth(62,73,z)
            let x=(profile.z+folds-crease*0.833)*d.x
            return V(x,y,z-crease*0.463)
        }
        for side:Float in [-1,1] {
            eye(side)
            if s.level==0 {continue}
            let pit=V(3.91*side,24.62,92.104)
            let normal=normalize(V(side*0.416,0.581,0.714))
            let n=s.steps(4,7,13,27)
            s.lobeMM(pit,V(1.541,1.13,0.683),skin,234,axis:normal,n:n)
            s.lobeMM(pit+normal*0.511,V(0.956,0.466,0.263),dark*0.211,234,axis:normal,n:n)
        }
    }
}

// MARK: Habitat
enum RiverTurtle:CaseIterable {
    case slider,pond
    var taxon:String {self == .pond ? "Mauremys reevesii":"Trachemys scripta"}
    var body:Piece {self == .pond ? .pondTurtle:.sliderTurtle}
    var head:Piece {self == .pond ? .pondSnout:.sliderSnout}
    var size:Float {self == .pond ? 0.866:1.026}
    var yaw:Float {self == .pond ? -1.406:-2.011}
    private var station:Float {self == .pond ? 14.48:17.58}
    var at:V {
        let z=station
        return V(stream(z)+1.722,self == .pond ? 0.116:0.154,z)
    }
    func clearance(_ p:P)->Float {
        guard abs(p.y-station)<1.28 else {return 2}
        let o=at
        return distance(p,P(o.x,o.z))
    }
    func visible(_ w:World)->Bool {
        guard let j=w.community.taxa.firstIndex(where:{$0.name==taxon}),
              w.community.values.indices.contains(j) else {return false}
        return w.community.values[j]>=0.072
    }
    func phase(_ w:World,_ f:Float)->Float {
        (Float(w.tick%120)+f-1)*(tau/120)+(self == .pond ? 0:2.184)
    }
    func gaze(_ t:Float)->(V,V,V,V,Float) {
        // A rigid cranium rotates from inside the shell, leaving the pads
        // in contact with the stone. The eye closes from the lower lid.
        let angle=0.191*sin(2*t)+0.064*cos(5*t+0.47)
        let pitch=0.014+0.038*sin(3*t-0.751)+0.009*sin(8*t)
        let anchor=V(0,0.014,0.0645+0.00074*cos(t*4))
        let dx=dir(angle+Float.pi*0.5)
        let dz=dir(angle)*cos(pitch)+up*sin(pitch)
        let dy=cross(dz,dx)
        let shut=1-smooth(0.046,0.148,abs(atan2(sin(2*t-1.77),cos(2*t-1.77))))
        return (anchor,dx,dy,dz,shut)
    }
    func place(_ m:Mesh,_ w:World,_ fraction:Float,_ here:Bool) {
        m.pose(at,yaw)
        let white=V(repeating:1)
        // Negative info selects contact occlusion for a turtle. The same
        // granite template supports both animals at a different scale.
        m.fit(.graniteShelf,.zero,east*2.59,up*1.48,south*3.022,white,
              size:0.558,bounds:0.694,phase:here ? 1:0,info:-size)
        guard here else {return}
        let (p,x,y,z,shut)=gaze(phase(w,fraction))
        m.fit(body,.zero,east*size,up*size,south*size,white,size:0.235*size,bounds:0.159*size)
        m.fit(head,p*size,x*size,y*size,z*size,white,size:0.105*size,bounds:0.102*size,phase:shut)
    }
    func views(_ w:World,_ f:Float)->[Camera] {
        let (p,x,y,z,_)=gaze(phase(w,f))
        let side:Float=self == .slider ? -1:1
        let face=p+z*0.066+y*0.021+x*(0.004*side)
        let front=dir(yaw),right=cross(up,front)
        let eye=at+(front*face.z+up*face.y+right*face.x)*size
        let center=at+up*0.036*size
        return [Camera(center:center+front*0.012,yaw:yaw+1.146*side,pitch:0.344,radius:0.343*size),
                Camera(center:eye,yaw:yaw+side*1.081,pitch:0.169,radius:0.0813*size),
                Camera(center:center,yaw:yaw-2.041*side,pitch:0.951,radius:0.386*size)]
    }
}
