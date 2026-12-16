import Foundation
import simd

// Measurements and rosette/leaf arrangement from the botanical gardens.
// https://www.shigei.or.jp/herbgarden/album/kobanomitsubatsutsuji/album_kobanomitsubatsutsuji.html
// https://www1.ous.ac.jp/garden/hada/plantsdic/angiospermae/dicotyledoneae/sympetalae/compositae/kourintanpopo/kourinntannpopo.htm
// The blossoms are independent templates, so only the one in focus needs
// filaments, forked stigmas, raised veins or the small teeth on a ligule.
struct Nectar {
    let s:PanelShop
    init(_ m:Mesh,_ level:Int) {s=PanelShop(m,level)}
    let sepals=rgb(0x4c741d),anther=rgb(0xfac475),leaf=rgb(0x83a843)
    let pink=rgb(0xe354bf),rose=rgb(0xbf3398),stem=rgb(0x745339)
    let flame=rgb(0xf45a12),apricot=rgb(0xff9904)

    func corolla() {
        let n=s.steps(4,7,14,24)
        let tube=V(0,-14.27,0)
        s.spindleMM([F(tube-up*4.2,0),F(tube-up*1.28,2.19),F(tube+up*2.36,2.985),
                       F(tube+up*5.62,0.914),F(tube+up*5.98,0)],
                    sepals,264,n:n)
        for k in 0..<5 {
            let a=Float(k)*tau/5+0.397
            let lobe=dir(a),x=cross(up,lobe)
            let width=s.steps(4,12,32,84),height=s.steps(6,13,38,94)
            let color=k==0 ? rose:pink
            s.skin(width,height,normalize(up-lobe),color,k==0 ? 265.125:265) {f,t in
                // Shared circular tube for the first half. Above the fork,
                // each petal has its own ruffled, round-ended lip.
                let w=2*f-1
                let v=smooth(0.403,0.923,t)
                let end=t-0.107*w*w*smooth(0.521,1,t)
                let phi=w*(0.628319+0.039*v-0.218*pow(v,6))
                let ray=lobe*cos(phi)+x*sin(phi)
                let h:Float=15.681+0.83*cos(7.21*a)
                let r=2.19+3.28*end+10.92*end*end
                let oscillation=0.359*sin(2.74*t+13.32*w+a)+0.251*sin(22.41*w-2.491*t)
                let fold=v*(oscillation-0.786*w*w)+0.226*pow(end,6)*sin(31.6*w+a)
                let y=h*(sin(1.719*end)+end*0.139)-1.522*v+fold
                return (tube+up*y+ray*r)*0.001
            }
        }
        if s.level==0 {return}
        for k in 0...10 {
            let a=Float(k)*tau/10+0.736
            let d=dir(a)
            let height:Float=k==10 ? 18.269:14.765+1.735*cos(2*a)+0.963*sin(3*a)
            let x:Float=k==10 ? 0.441:1.501
            let base=tube+d*x+up*1.114
            let lean=d*(k==10 ? 0.498:1.997)+south*2.612
            let tip=base+lean+up*height
            let r:Float=k==10 ? 0.227:0.139
            let line=[F(base-up*1.53,0),F(base,r*1.153),
                      F(base+up*height*0.489+lean*0.157,r),F(tip,r*0.71),
                      F(tip+up*0.279,0)]
            s.spindleMM(line,rgb(0xffbadb),266,n:n,per:s.steps(1,2,6,13))
            if k==10 {
                s.lobeMM(tip,V(0.476,0.328,0.467),anther,266,n:n)
            } else {
                let axis=normalize(up+lean*0.317)
                for d:Float in [-1,1] {
                    let p=tip+cross(up,dir(a))*(d*0.181)
                    let r=V(0.21,0.243,0.713)
                    s.lobeMM(p,r,rgb(0xa93255),266,axis:axis,n:n)
                    if s.level>1 {
                        s.lobeMM(p+axis*0.58,r*0.418,anther,266,axis:axis,n:n/2)
                    }
                }
            }
        }
    }
    func hawkweed(_ bud:Bool) {
        let n=s.steps(5,11,16,24)
        let tube=V(0,-8.82,0)
        s.spindleMM([F(tube-up*3,0),F(tube,1.748),F(tube+up*3.49,2.861),
                       F(tube+up*6.648,3.08),F(tube+up*8.029,0)],
                    sepals,264,n:n)
        let tips=s.steps(7,10,14,17)
        for j in 0..<tips {
            let a=Float(j)*tau/Float(tips)
            let d=dir(a),x=cross(up,d)
            let p=tube+d*1.41+up*0.176
            let end=p+d*2.612+up*(6.71+0.483*cos(4*a))
            s.spindleMM([F(p-up*0.73,0),F(p,0.445),
                           F(p+up*2.46+d*1.177,0.752),F(end-d*0.54-up*0.856,0.398),F(end,0)],
                        sepals,264,flatten:0.413,vertical:d,n:max(3,n/2))
            if s.level>=2 {
                for i in 0..<11 {
                    let t=Float(i)/11
                    let site=p+up*(1.231+4.45*t)+d*(0.885+2.206*t)+x*(0.29*sin(t*25))
                    let axis=normalize(d+up*(0.723+0.345*cos(t*12))+x*(0.241*sin(4*a)))
                    let tip=site+axis*(0.616+0.397*sin(8*a+11*t))
                    s.spindleMM([F(site-axis*0.485,0),F(site,0.044),F(tip,0)],rgb(0x2c2915),266,n:4,per:1)
                }
            }
        }
        if bud {
            s.lobeMM(V(0,-1.717,0),V(2.635,2.391,3.77),rgb(0xa8320d),266,axis:up,n:n)
            return
        }
        // Each narrow ligule is one floret. Shorter central flowers
        // stay upright, while long outer florets fold away from the disc.
        let count=s.steps(22,47,75,81)
        for j in 0..<count {
            let a=Float(j)*2.399963
            let d=dir(a),x=cross(up,d)
            let f=sqrt((Float(j)+0.5)/Float(count))
            let p=d*2.55*f-up*(2.514+0.372*f)
            let bloom=0.097+0.903*smooth(0.117,1,f)
            let length=2.231+5.92*bloom+0.768*sin(11*a)
            let curl=0.16+0.769*f
            let width:Float=0.523+0.329*f
            let shade=flame+(apricot-flame)*(0.813-0.659*f+0.152*sin(5*a))
            let columns=s.steps(2,4,11,25)
            s.skin(columns,s.steps(3,7,13,29),normalize(up-d*0.465),shade,267) {u,v in
                let t=u*2-1
                let serration=0.017*(1+cos(5*t*Float.pi))*pow(v,8)
                let g=v-serration
                let w=width*(0.331+0.633*pow(max(0.001,sin(2.328*g)),0.784))
                let y=(4.97+0.71*sin(2*a))*g-0.434*curl*g*g+0.269*t*t
                let r=length*g*(0.337+0.663*g)
                let fold=sin(t*12.71)*v*0.071+0.184*cos(g*5+3*a)
                return (p+d*(r-0.061*t*t)+x*(w*t)+up*(y+fold))*0.001
            }
            if s.level<2 || f>0.781 {continue}
            let end=p+up*(5.279+0.59*sin(3*a))+d*f*2.883
            s.spindleMM([F(p,0),F(p+up*2.547+d*f*0.643,0.123),F(end,0.064),F(end+up*0.167,0)],
                      anther,266,n:max(4,n/3),per:s.steps(1,2,4,9))
            for sign:Float in [-1,1] {
                let site=end+up*0.243+x*(sign*0.163)
                s.spindleMM([F(end-up*0.26,0),F(end,0.084),F(site,0.057),F(site+d*0.224,0)],
                          rgb(0xffdf83),266,n:5,per:2)
            }
        }
    }
}

// Millimetres from a single root. Branch nodes also locate flowers;
// making a separate noisy copy causes visible gaps when viewed obliquely.
extension Nectar {
    struct Sprig {
        let bud,axis:V
        let angle,scale:Float
        let immature:Bool
    }
    enum Stand {
        case azalea,orange
        var bush:Bool {self == .azalea}
        var height:Float {bush ? 1116:408}
        var branches:Piece {bush ? .azaleaWood:.hawkTuft}
        var flower:Piece {bush ? .azaleaFlower:.hawkHead}
        var bud:Piece {bush ? .azaleaFlower:.hawkBud}
        var season:ClosedRange<Int> {bush ? 2...4:5...7}
        var visitor:Papilio {bush ? .maackii:.xuthus}
        var leaf:Piece {bush ? .azaleaFan:.hawkLeaf}
        var cluster:[Sprig] {bush ? Self.thicket:Self.rays}
        static let thicket=Stand.azalea.grow(),rays=Stand.orange.grow()

        func grow()->[Sprig] {
            var rng=RNG(seed:bush ? 981652:11841)
            let central=Sprig(bud:up*(height-(bush ? 15.66:8.94)),axis:up,angle:0.61,scale:1,immature:false)
            var heads=[central]
            if !bush {
                for i in 0..<9 {
                    let a=Float(i)*2.399963
                    let d=dir(a)
                    let axis=normalize(up+d*rng.r(0.23,0.784))
                    let w:Float=i<3 ? 14.374:26.09
                    let p=central.bud+d*w-up*(rng.r(5,9)+w*0.576)
                    heads.append(Sprig(bud:p,axis:axis,angle:a,scale:rng.r(0.814,1.027),immature:i%3==1))
                }
                return heads
            }
            for i in 0...13 {
                let a=Float(i)*2.399963
                let d=dir(a),x=cross(up,d)
                let h=Float(i)/13
                let p=d*(130+264*h)+up*(height-69-466*h+rng.r(-31,31))
                let w:Float=0.37+0.42*h
                for j in 0..<4 {
                    let k=a+Float(j)*2.273
                    let axis=normalize(up*(1-w)+d*w+x*(0.512*cos(k)))
                    let extra=j==0 ? V.zero:dir(k)*rng.r(41,112)+up*rng.r(-113,-51)
                    heads.append(Sprig(bud:p+extra,axis:axis,angle:2*k,scale:rng.r(0.796,1.128),immature:false))
                }
            }
            return heads
        }
        // The same wind rotates all sockets, the visitor and the camera
        // around the root. No sag accumulates between animation frames.
        func frame(_ w:World,_ f:Float)->simd_float3x3 {
            let t=(Float(w.tick%790)+f-1)*(tau/790)
            let wind=(bush ? Float(0.0077):0.032)*(w.rain ? 1.54:1)
            let x=wind*(0.712*sin(21*t)+0.267*sin(36*t+1.311))
            let z=wind*(0.446*cos(12*t)+0.217*sin(32*t))
            let y=normalize(V(x,1,z))
            let right=normalize(cross(y,south))
            return simd_float3x3(right,y,cross(right,y))
        }
        func place(_ m:Mesh,_ w:World,_ f:Float,_ amount:Float) {
            let bed=visitor.landing
            let axis=frame(w,f),white=V(repeating:1)
            let root=axis.columns.0,top=axis.columns.1,forward=axis.columns.2
            let size:Float=bush ? 0.463:0.163
            let blossoms=season.contains(w.month)
            var veg:Float=bush ? (blossoms ? 0.471:1):1
            if w.month==11 || w.month<=1 {veg=bush ? 0:0.61}
            m.pose(bed)
            m.fit(branches,.zero,root,top,forward,white,size:size,bounds:bush ? 1.335:0.446)
            for (j,point) in cluster.enumerated() {
                let stem=axis*(point.bud*0.001)
                let y=axis*point.axis
                let x=normalize(cross(y,axis*dir(point.angle)))
                let z=cross(x,y)
                if blossoms && (j==0 || amount>Float((j*37)%11)*0.018) {
                    let a=point.scale
                    let seat=stem+y*(a*(bush ? 0.01566:0.00894))
                    let k=point.immature ? bud:flower
                    m.fit(k,seat,x*a,y*a,z*a,V(repeating:0.972+0.046*sin(Float(j))),
                          size:(bush ? 0.036:0.022)*a,bounds:(bush ? 0.027:0.018)*a)
                }
                if veg>0 && bush {
                    let k=point.scale*veg
                    let tint=w.month>=9 ? V(1.421,0.635,0.547):white
                    m.fit(leaf,stem,x*k,y*k,z*k,tint,size:0.093*k,bounds:0.082*k)
                }
            }
            if !bush {
                let tint=w.month>=9 ? V(1.22,0.673,0.671):white
                m.fit(leaf,.zero,root*veg,top*veg,forward*veg,tint,size:0.158*veg,bounds:0.158*veg)
            }
        }
    }
    func plant(_ stand:Stand) {
        let heads=stand.cluster
        let tip=heads[0].bud
        let n=s.steps(5,8,13,19)
        let per=s.steps(1,2,4,6)
        if stand.bush {
            var guide=[F(V(0,-44,0),0),F(V(0,-15,0),19.2)]
            for j in 0...6 {
                let h=Float(j)
                guide.append(F(33*sin(h*1.379)+11,91+142*h,19*cos(h*1.39)-25,16.86-2.347*h))
            }
            guide.append(F(tip,1.134));guide.append(F(tip+up*2.214,0))
            s.spindleMM(guide,stem,268,n:n,per:per)
            for j in 0...13 {
                let site=j*4+1
                let c=guide[2+(13-j)/3].xyz
                let end=heads[site].bud
                let a=c+(end-c)*0.396+dir(Float(j)*4.23)*34
                let b=c+(end-c)*0.804+dir(Float(j)*4.741)*18
                let side=guide[2+(13-j)/3].w
                let point=heads[site].axis
                s.spindleMM([F(c-up*3.87,0),F(c,side*0.54),F(a,4.21),F(b,2.317),
                              F(end,1.342),F(end+point*2.121,0)],stem,268,n:n,per:per)
                for k in (site+1)...(site+3) {
                    let d=heads[k]
                    let split=k==site+1 ? a:b
                    let axis=normalize(d.bud-split)
                    let elbow=split+(d.bud-split)*0.636-up*14.23
                    s.spindleMM([F(split-axis*2.384,0),F(split,2.1),F(elbow,1.448),
                                 F(d.bud,1.07),F(d.bud+d.axis*2.21,0)],stem,268,n:n,per:per)
                }
            }
        } else {
            let node=tip-up*58.2
            let main=[F(0,-18,0,0),F(0,-1,0,2.14),F(8,125,3,2.01),
                      F(-3,291,5.69,1.872),F(node,1.692),F(tip,1.312),F(tip+up*2.32,0)]
            s.spindleMM(main,sepals,264,n:n,per:per)
            for d in heads.dropFirst() {
                let mid=node+(d.bud-node)*0.59+d.axis*2.271
                s.spindleMM([F(node-up*1.923,0),F(node,0.922),F(mid,0.778),
                              F(d.bud,0.683),F(d.bud+d.axis*3.178,0)],sepals,264,n:n,per:per)
            }
            if s.level<2 {return}
            var rng=RNG(seed:78161)
            for _ in 0..<s.steps(0,0,294,971) {
                let u=rng.r(0.164,0.831),c=PanelShop.interpolate(main,u)
                let d=dir(rng.r(0,tau))
                let p=c.xyz+d*(c.w*0.896)
                let tip=p+d*rng.r(0.894,2.514)+up*rng.r(0.714,2.11)
                let color=rng.r()<0.436 ? rgb(0xd7d2b4):rgb(0x433516)
                s.spindleMM([F(p-d,0),F(p,0.052),F(tip,0)],color,266,n:4,per:2)
            }
        }
    }
    func fans(_ stand:Stand) {
        var rng=RNG(seed:91731)
        for j in 0..<(stand.bush ? 3:11) {
            let d=dir(stand.bush ? tau*Float(j)/3:Float(j)*2.399963)
            let r=cross(up,d)
            let length:Float=stand.bush ? rng.r(34,51):rng.r(68,112)
            let breadth:Float=stand.bush ? rng.r(9.31,14.93):rng.r(8.41,19.51)
            let edge=stand.bush ? rng.r(0.36,0.81):rng.r(-0.16,0.28)
            let root=stand.bush ? V(0,-0.381,0):V(0,5.642,0)
            let lane:Float=stand.bush ? -0.71:0.537
            let x=s.steps(2,5,11,21),y=s.steps(4,9,24,43)
            let color=(stand.bush ? leaf:rgb(0x748643))*rng.r(0.82,1.111)
            s.skin(x,y,up,color,269) {u,v in
                let f=u*2-1
                let t=sat(v*(1+lane*(v-1)))
                let w=pow(max(0.0001,sin(t*Float.pi)),0.796)
                let width=breadth*(0.063*(1-v)+0.95*w)
                let fold=abs(f)*w*2.136+sin(4.341*v+4.121*f)*0.814*w
                let h=stand.bush ? (0.476*sin(v*3.17)-edge*v)*length*0.51:length*v*(edge+0.479*(1-v))+1.732
                return (root+up*(fold+h)+d*(length*v)+r*(width*f))*0.001
            }
        }
    }
}
