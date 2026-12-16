import Foundation
import simd

// Iris japonica. Three clawed falls, alternating standards and crested
// style branches, each sheltering a stamen. Coordinates in millimetres.
// https://www1.ous.ac.jp/garden/hada/plantsdic/angiospermae/monocotyledoneae/iridaceae/syaga/syaga.htm
// https://www.m-ecokosha.or.jp/ikimono-grass-sya-ga/
// Lilium lancifolium. Six reflexed tepals in two ranks, pendant anthers
// and bulbils at the alternate leaf axils.
// https://www.pharm.kumamoto-u.ac.jp/yakusodb/detail/003350.php
// https://www.osaka-kyoiku.ac.jp/~deno/lib/a/oniyuri.html
struct Tepal {
    let s:PanelShop
    init(_ m:Mesh,_ level:Int) {s=PanelShop(m,level)}
    let leaf=rgb(0x5b8629),sheath=rgb(0x86a34a)
    let pollen=rgb(0xf7a920),violet=rgb(0xdcd7ff),cream=rgb(0xfff7d6)
    let petal=rgb(0xff7815),blood=rgb(0x7c091f)

    // Flat at the throat, ruffles outward from a narrow channel. Sample
    // the keel from this surface too, so its base never leaves the fold.
    func irisPoint(_ u:Float,_ v:Float,_ a:Float,_ fall:Bool)->V {
        let d=dir(a),x=cross(up,d)
        let r=2*u-1
        let shoulder=smooth(0.054,0.768,v)
        let width:Float=fall ? 8.244:5.677
        let jitter=sin(64.6*r+51*v+a)*0.32+0.68*sin(94.3*r-3.2*v-a)
        let end=smooth(0.835,1,v)
        let edge=0.12*end*(r*r+0.327*pow(abs(r),4))
        let t=v-edge+end*(0.014*jitter+0.028*sin(7.51*r+a))
        let length:Float=fall ? 24.817:20.141
        let l=length+0.72*cos(4*a)
        let rim=pow(abs(r),8)
        let fringe=sin(175.3*v+a)*0.196+0.174*cos(135*v)
        let w=width*(0.161+shoulder*0.729+0.224*sin(3.3*t)+0.119*sin(5.132*t))
        let side=r*(w+shoulder*(0.37*sin(17*t+u+a)+fringe*rim))
        let center:Float=fall ? 3.1*sin(3.416*t)-3*t*t*t:6.371*sin(2.586*t)+1.46*t
        let flutes=0.746*sin(8.157*r+4.029*t+a)+0.246*sin(23.564*r-2*t+a)
        let twist:Float=0.616*sin(8.3*t+1.641*a)*r
        let noise=0.14*rim*fringe+0.13*jitter*end
        let curl=shoulder*(flutes+twist+r*r*0.997+noise)
        let y=center+curl+(fall ? 0:1.143*t)
        return d*(0.468+t*l)+x*side+up*y
    }
    func flag() {
        let n=s.steps(3,6,10,20)
        s.spindleMM([F(0,-15,0,0),F(0,-12,0,1.7),F(0,-6.9,0,1.39),
                       F(0,-1.1,0,2.134),F(0,0.53,0,1.139),F(0,0.66,0,0)],sheath,264,n:n,per:s.steps(1,3,6,12))
        s.lobeMM(up*0.513,V(1.981,1.26,1.981),rgb(0xfff1cf),266,n:n)
        for j in 0...5 {
            let a=Float(j)*tau/6,fall=j%2==0
            let d=dir(a),x=cross(up,d)
            let color=fall ? rgb(0xf6f4ff):violet
            s.skin(s.steps(6,16,46,116),s.steps(7,18,44,124),up,color,fall ? 271:272) {u,v in
                irisPoint(u,v,a,fall)*0.001
            }
            if !fall {continue}
            // The coloured keel rises into a narrow scalloped fin.
            let amber=rgb(0xf99e0b)
            let top=s.steps(5,12,34,91)
            s.shellMM(n,top,amber,266) {i,f in
                let t=Float(i)/Float(top)
                let v=0.154+t*0.493
                let p=irisPoint(0.5,v,a,true)
                let crest=pow(max(0,sin(t*Float.pi)),0.644)
                let y=crest*(0.581+t*1.441+0.182*sin(45*t))
                return p+up*(y*0.827+f.y*y-0.033)+x*(0.441*f.x*crest)
            }
            if s.level>0 {
                // A white, deeply split style extends over each keel.
                let root=d*0.254+up*0.126
                let tip=d*9.188+up*7.07
                let milky=rgb(0xf4efff)
                let stalk=tip-d*0.281-up*1.321
                s.spindleMM([F(root,0),F(d*2.16+up*2.95,0.172),F(stalk,0.148),F(stalk+up*0.416,0)],cream,266,n:n)
                s.lobeMM(stalk-d*1.372,V(0.216,0.178,1.946),pollen,266,axis:d,n:n)
                s.skin(s.steps(4,8,19,32),s.steps(7,14,24,46),up,milky,272) {u,t in
                    let h=2*u-1
                    let y=sin(2.796*t)*1.776+1.237*h*h*t
                    return (root+(tip-root)*t+up*y+x*(h*(0.451+2.733*t)))*0.001
                }
                let parts=s.steps(1,3,6,11)
                for i in -parts...parts {
                    let k=Float(i)/Float(parts)
                    let m=tip+x*(3.185*k)+up*(0.594+1.237*k*k)
                    let forward=d*(2.519+0.641*cos(k*8.921))+up*(1.717+2.15*abs(k))
                    let line=forward+x*(1.851*k+0.177*cos(k*32))-up*(abs(k)*0.911)
                    let base=m-line*0.136
                    s.spindleMM([F(base,0),F(m,1.926/Float(parts)),F(m+line*0.479,0.149),
                                  F(m+line-forward*0.164,0.065),F(m+line,0)],
                                milky,266,flatten:0.43,n:n,per:s.steps(1,2,4,7))
                }
            }
        }
    }
    // A shared arc-length parameter makes the spots wrap around the
    // curled edge. The centre line bends through more than 180 degrees.
    func lilyPoint(_ u:Float,_ v:Float,_ angle:Float,_ outer:Bool)->V {
        let w=2*u-1
        let d=dir(angle),x=cross(up,d)
        let length:Float=(outer ? 82.613:86.345)+3.54*sin(3.65*angle+0.519)
        let phi:Float=(outer ? 3.737:3.606)+0.088*cos(4.911*angle)
        let bias:Float=outer ? 0.665:0.505
        let t=v-0.077*w*w*smooth(0.728,1,v)
        let a=bias+t*phi,rad=length/phi
        let out=d*cos(a)-up*sin(a)
        let tip=pow(max(sin(Float.pi*t),0),0.831)
        let width:Float=outer ? 8.746:9.829
        let r=rad*(cos(bias)-cos(a))+(outer ? 3.71:2)
        let y=rad*(sin(a)-sin(bias))
        let wave=0.536*sin(angle+v*23.45+w*0.556)+0.286*cos(42.97*v-0.694*w)
        let flare=(w*w*(2.125+wave)+0.344*wave*w)*tip
        let groove=exp(-w*w*25)*(1.365-0.866*v)
        let seam=1.036*sin(v*11.68+angle)*w*tip
        let z=0.215+width*tip+3.139*pow(1-v,2)+1.273*sin(Float.pi*v)
        let h=0.833*sin(5.176*v)*tip
        let curl=groove-flare-seam+h
        return d*r+up*y+x*(w*z)+out*curl
    }
    func lily() {
        let n=s.steps(4,8,18,36)
        let colors=[petal,rgb(0xe95c14)]
        s.spindleMM([F(0,-13.21,0,0),F(0,-9.11,0,2.384),F(0,-2.03,0,4.731),
                       F(0,1.85,0,4.71),F(0,4.79,0,0)],sheath,264,n:n,per:s.steps(1,3,7,17))
        for j in 0...5 {
            let a=Float(j)*tau/6,outer=j%2==0
            s.skin(s.steps(5,13,29,64),s.steps(12,28,59,128),-dir(a),colors[j%2],273+Float(j)/40) {u,v in
                lilyPoint(u,v,a,outer)*0.001
            }
            // Small dark papillae rise above the depressed nectar channels.
            if s.level>=2 {
                for k in 0..<24 {
                    let u=(k%2==0 ? Float(0.601):0.29)+0.073*sin(13.471*Float(k)+a)
                    let v=0.073+Float(k)/97+0.021*sin(a*9.613+Float(k)*2.91)
                    let p=lilyPoint(u,v,a,outer)
                    let r=lilyPoint(u+0.004,v,a,outer)-p
                    let t=lilyPoint(u,v+0.003,a,outer)-p
                    let axis=normalize(cross(t,r))
                    let size:Float=0.343+0.104*sin(a+Float(k))
                    let center=p-axis*(size*0.421)
                    let red=k%4==3 ? petal:rgb(0x741613)
                    s.lobeMM(center,V(size,size*1.274,size*2.064),red,266,axis:axis,n:s.steps(3,3,6,12))
                }
            }
        }
        for k in 0...6 {
            let a=Float(k)*tau/6+0.491,d=dir(a)
            let style=k==6
            let r:Float=style ? 1.571:0.937
            let base=d*(style ? 0.01:3.095)
            let reach=d*(style ? 4.767:19.103+1.726*cos(2*a))
            let tip=reach+up*(style ? 70.591:54.674+5.179*sin(a*3))
            let arm=up*31.895+reach*0.295
            s.spindleMM([F(base,0),F(base+up*4.871,r*1.448),F(arm,r*0.882),
                         F(tip,r*0.639),F(tip+up*0.888,0)],cream,266,n:n,per:s.steps(1,3,8,17))
            if style {
                s.lobeMM(tip,V(1.731,1.541,2.196),blood,266,axis:up,n:n)
            } else {
                let x=cross(up,d)
                let axis=normalize(up+d*0.339+x*(0.611*sin(a*1.761)))
                for side:Float in [-1,1] {
                    let q=tip+x*(side*0.623)
                    let path=[F(q-axis*7.646,0),F(q-axis*6.931,0.791),
                              F(q,0.968),F(q+axis*6.576,0.814),F(q+axis*7.653,0)]
                    s.spindleMM(path,blood,266,n:n,per:s.steps(1,2,6,13))
                }
            }
        }
    }

    func branch(_ type:BankFlower) {
        let n=s.steps(4,7,13,23)
        let iris=type == .iris
        guard let top=type.plumes.last?.base else {return}
        let r:Float=iris ? 2.641:5.278
        let tint=iris ? leaf:rgb(0x7e9135)
        s.spindleMM([F(0,-47,0,0),F(0,-23,0,r),F(up*top.y*0.736,r*0.76),
                       F(top,r*0.499),F(top+up*2.7,0)],tint,264,n:n,per:s.steps(1,3,7,13))
        for point in type.plumes {
            let socket=point.tip
            let axis=point.axis
            let base=point.base
            let end=socket-axis*(iris ? 10.581:7.33)*point.scale
            let mid=(base+end)*0.5+up*(iris ? 2.57:27.87)
            let v:Float=iris ? 1.677:2.42
            let hub=point.open ? end:socket
            s.spindleMM([F(base-up*3.623,0),F(base,v*1.263),F(mid,v*0.882),
                          F(end-axis*9.31,v*0.726),F(hub,v*0.831),F(hub+axis*0.956,0)],
                       tint,264,n:n,per:s.steps(2,4,8,17))
            if !point.open {
                let l:Float=iris ? 19.127:53.37
                let a:Float=iris ? 2.655:6.125
                s.spindleMM([F(socket-axis*3.281,0),F(socket,a*0.34),F(socket+axis*(l*0.451),a),
                             F(socket+axis*(l*0.841),a*0.568),F(socket+axis*l,0)],
                            iris ? rgb(0xcecfac):rgb(0xe18936),264,n:n,per:s.steps(2,4,8,13))
            }
            if iris {
                let d=normalize(V(axis.x,0,axis.z)),x=cross(up,d)
                for side:Float in [-1,1] {
                    let at=end-axis*10.516-x*1.212*side
                    s.skin(s.steps(3,5,9,16),s.steps(4,7,13,32),x*side,sheath,274) {u,v in
                        let h=2*u-1
                        let width=3.214*(1.035-v*v)
                        let a=(at+axis*(v*26.714))+x*side*(0.436-1.351*h*h)
                        return (a+d*h*width+up*3.461*v)*0.001
                    }
                }
            }
        }
        if !iris {foliage(type)}
    }
    func foliage(_ type:BankFlower) {
        let iris=type == .iris
        let n=s.steps(4,6,11,18)
        let count=iris ? 12:54
        for k in 0..<count {
            let j=Float(k),q=j/Float(count)
            let shade=0.759+0.245*cos(7.531*j)
            let a=iris ? (j*Float.pi+0.145*sin(7*j)):j*2.399963
            let radial=dir(a),side=cross(up,radial)
            let base=iris ? radial*(q*21.981)+up*(-34):up*(74.912+856.6*q)
            let bulb=base+radial*(3.47+1.351*(1-q))+up*6.174
            if !iris && s.level>0 {
                let p=V(3.213,3.183,4.77)*(1.264-q*0.4)
                s.lobeMM(bulb,p,rgb(0x311727),266,axis:normalize(up+radial*0.231),n:n)
                if s.level>1 {
                    s.lobeMM(bulb+up*p.z*0.664,p*0.479,rgb(0x463120),266,axis:up,n:n/2)
                }
            }
            let width:Float=iris ? 13.714-1.387*sin(3.23*j):5.932-1.517*q
            let len:Float=iris ? 571.8-q*211+31*sin(2.749*j):144.36-57.142*q+13.52*cos(4.08*j)
            let bend:Float=iris ? 0.52+2.349*q:2.313+0.597*sin(j)
            let phi:Float=iris ? 0.083*q:0.596-q*0.292
            let color=iris ? rgb(0x427631):rgb(0x668c32)
            s.skin(s.steps(2,6,12,23),s.steps(5,11,26,57),up,color*(0.821+0.31*shade),274) {u,t in
                let h=2*u-1
                let theta=phi+bend*t
                let x=(cos(phi)-cos(theta))*(len/bend)
                let y=(sin(theta)-sin(phi))*(len/bend)
                let v=radial*cos(theta)-up*sin(theta)
                let taper:Float=iris ? 1-0.995*pow(t,3.5):0.345*(1-t)+0.693*sin(t*Float.pi)+0.007
                let sway=h*t*sin(4*t+a)*0.228
                let curve=abs(h)*0.113+h*h*0.095+sway-0.181
                return (base+radial*x+up*y+(side*h-v*curve)*(width*taper))*0.001
            }
        }
    }
}

enum BankFlower:Int,CaseIterable {
    case iris,tigerLily
    struct Plume {
        var base,tip,axis:V
        var yaw,scale:Float
        var open:Bool
    }
    static let flags=BankFlower.iris.grow(),tigers=BankFlower.tigerLily.grow()
    var plumes:[Plume] {self == .iris ? Self.flags:Self.tigers}
    func grow()->[Plume] {
        var heads=[Plume]()
        for j in 0..<7 {
            let i=Float(j)
            let iris=self == .iris
            let a=1.312+i*2.4
            let spoke=dir(a)
            let root=up*(iris ? 378.71+i*18.814:939.64+i*38.918)
            let immature=j==2 || j>4
            let h:Float=iris ? 78-0.579*i:53.61-3.98*i
            let r:Float=iris ? 79.154-7.581*i:157.39-12.438*i
            let axis=normalize(up*(iris ? 1:(immature ? 0.237:-1))+spoke*(iris ? 0.301:0.774))
            let direction=immature && iris ? normalize(up+spoke*0.593):axis
            let bud=root+up*h+spoke*r
            let p=Plume(base:root,tip:bud,axis:direction,yaw:a+0.568,scale:1.012-0.043*i,open:!immature)
            heads.append(p)
        }
        return heads
    }
}

// MARK: Habitat

extension BankFlower {
    var iris:Bool {self == .iris}
    var taxon:String {iris ? "Iris japonica":"Lilium lancifolium"}
    var flower:Piece {iris ? .shaga:.oni}
    var sprout:Piece {iris ? .shagaStem:.oniStem}
    var season:ClosedRange<Int> {iris ? 3...4:6...7}
    static let site=P(stream(-16.83)-2.953,-16.83)
    func visible(_ w:World)->Bool {
        guard season.contains(w.month),let j=w.community.taxa.firstIndex(where:{$0.name==taxon}),
              w.community.values.indices.contains(j) else {return false}
        return w.community.values[j]>=0.072
    }
    // The stem, anthers and corolla share their moving basis.
    func frame(_ w:World,_ f:Float,_ id:Int=0)->simd_float3x3 {
        let t=(Float(w.tick%790)+f-1)*(tau/790)
        let phase=Float(id)*2.39996
        let scale:Float=id==0 ? 1:0.672-0.188*cos(phase)
        let amp:Float=(iris ? 0.022:0.032)*(w.rain ? 1.48:1)
        let x=sin(t*28.0+phase)*0.347+sin(t*15.0+phase)*0.613
        let z=cos(t*11.0+phase+1.7)*0.411+sin(t*3.0)*0.268
        let y=normalize(V(x*amp,1,z*amp))
        let a=normalize(cross(y,dir(phase)))
        return simd_float3x3(a*scale,y*scale,cross(a,y)*scale)
    }
    func place(_ m:Mesh,_ w:World,_ f:Float,_ value:Float) {
        let bush=season.contains(w.month)
        if !bush && !iris {return}
        let white=V(repeating:1)
        let count=1+min(3,Int(value*7.41))
        for i in 0..<count {
            let a=Float(i)*2.39996
            var p=Self.site
            if i>0 {p+=P(-0.149+0.046*cos(a),0.415*(i==2 ? -1:Float((i+1)/2)))}
            let pose=frame(w,f,i)
            let x=pose.columns.0,y=pose.columns.1,z=pose.columns.2
            let scale=length(y)
            let shade:Float=i==0 ? 1:0.916+0.071*sin(2*a)
            let color=white*shade
            m.pose(pos(p))
            if iris {
                m.fit(.irisFan,.zero,x,y,z,color,size:scale*0.276,bounds:scale*0.682)
            }
            if !bush {continue}
            m.fit(sprout,.zero,x,y,z,color,size:scale*(iris ? 0.123:0.441),
                  bounds:scale*(iris ? 0.642:1.324))
            for point in plumes where point.open {
                let h=pose*(point.tip*0.001)
                let r=point.scale
                let u=normalize(cross(point.axis,dir(point.yaw)))
                let v=cross(u,point.axis)
                m.fit(flower,h,pose*(u*r),pose*(point.axis*r),pose*(v*r),color,
                      size:scale*r*(iris ? 0.048:0.091),
                      bounds:scale*r*(iris ? 0.028:0.089))
            }
        }
    }
    func views(_ w:World,_ f:Float)->[Camera] {
        let p=plumes[0]
        let pose=frame(w,f)
        let bed=pos(Self.site)
        let top=bed+pose*(p.tip*0.001)
        let d=pose*p.axis
        let center=top+d*(iris ? 0.003:0.012)
        let over=iris ? Float(1.276):-0.362
        return [
            Camera(center:center,yaw:1.127,pitch:over,radius:iris ? 0.071:0.192),
            Camera(center:center+d*(iris ? 0:0.022),yaw:2.082,pitch:iris ? 0.236:-0.068,radius:iris ? 0.041:0.131),
            Camera(center:bed+pose*up*(iris ? 0.377:0.838),yaw:2.17,pitch:0.196,radius:iris ? 0.574:1.02)
        ]
    }
}
