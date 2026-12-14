import Foundation
import simd

/// Metres measured from the path at the foot of the stone. Each corner
/// mirrors the same source and arc about the stream and bridge axes.
enum Shimizu {
    static let bank=P(3.21,1.91)
    static let level:Float=0.346, bore:Float=0.236, reach:Float=0.243
    static let upright=V(-0.29,0,0), lip=V(-0.044,0.645,0)
    static let slope:Float=0.341
    static let axis=normalize(V(1,-slope,0))
    static let start=lip-up*0.0106
    static let speed:Float=0.456, down=speed*slope, gravity:Float=9.80665
    static func age(_ height:Float)->Float {
        (sqrt(down*down+2*gravity*(start.y-height))-down)/gravity
    }
    static func arc(_ t:Float)->V {
        start+east*(speed*t)-up*(t*(down+gravity*t*0.5))
    }
    static var inlet:V {arc(age(level))}
    static func radius(_ t:Float)->Float {
        let velocity=hypot(speed,down+t*gravity)
        return 0.0107*sqrt(hypot(speed,down)/velocity)
    }
    static func view(_ sx:Float,_ sz:Float)->Camera {
        let o=V(bank.x*sx,0.59,bank.y*sz)
        let angle=sx*(sz>0 ? 2.314:0.832)
        return Camera(center:o+up*0.414,yaw:angle,pitch:0.342,radius:1.258)
    }
    static func profile(_ u:Float,_ h:Float,_ r:Float,_ relief:Float)->V {
        let a=u*3.0-0.3+h*0.38
        let w=cos(2*u-0.84)-0.9*cos(a)+0.5*cos(5*u-0.5+h*1.3)
        let facets=abs(cos(4*u+0.21+h*0.3))-0.673
        let chip=sin(15*u-2*h)-0.71*cos(21*u-5*h)+0.463*cos(33*u+22*h)
        let granular=cos(64*u+13*h)*sin(137*h)+0.38*sin(118*u+57*h)
        let dr=0.0111*w+0.0201*facets+0.0035*chip+0.0014*granular
        let dy=0.0052*cos(u*3+0.58)-0.0047*sin(6*u-1.04)+0.0037*chip
        return dir(u)*(r+relief*dr)+up*(h+relief*(dy+0.0012*granular))
    }
}

extension Mesh {
    func fountain(_ foot:V,_ sx:Float,_ sz:Float) {
        let x=east*sx,z=south*sz,c=V(repeating:1)
        let phase:Float=sx*0.252+sz*0.475
        fit(.hewnBowl,foot,x,up,z,c,size:0.64,bounds:0.594,phase:phase)
        let spout=foot+x*Shimizu.lip.x+up*Shimizu.lip.y
        fit(.kakehi,spout,x,up,z,c,size:0.221,bounds:0.513,phase:phase)
        fit(.springWater,foot+up*Shimizu.level,x,up,z,c,size:0.469,bounds:0.249,
            phase:phase,wind:Shimizu.inlet.x)
        fit(.streamlet,spout,x,up,z,c,size:0.14,bounds:0.38,phase:phase)
    }

    func hewnBowl(_ level:Int) {
        let shop=PanelShop(self,level)
        let n=shop.steps(14,40,112,320)
        // Height, radius and degree of tool dressing. The inner lip stays
        // round even where the split surface has deep chips and hollows.
        let outline:[V]=[
            V(-0.162,0.279,0.6),V(-0.04,0.314,1),V(0.029,0.343,1),
            V(0.194,0.338,1),V(0.327,0.344,1),V(0.373,0.328,1),
            V(0.390,0.309,1),V(0.394,0.288,0.78),V(0.395,0.252,0.19),
            V(0.392,0.242,0.072),V(0.385,0.236,0),V(0.229,0.236,0),
            V(0.185,0.225,0.04),V(0.152,0.199,0.062),V(0.135,0.162,0.14),
            V(0.128,0.036,0.09),V(0.128,0.003,0)]
        var profile=[V]()
        for k in 1..<outline.count {
            let p=outline[k-1],q=outline[k]
            let stations=max(1,Int(ceil(length(P(p.x-q.x,p.y-q.y))/[0.65,0.037,0.011,0.0046][level])))
            for i in 0..<stations {profile.append(p+(q-p)*(Float(i)/Float(stations)))}
        }
        profile.append(outline.last!)
        var points=[V]()
        for step in profile {
            for j in 0..<n {
                points.append(Shimizu.profile(tau*Float(j)/Float(n),step.x,step.y,step.z))
            }
        }
        let rock=rgb(0x858379)
        for (k,s) in profile.enumerated() {
            let first=start
            for j in 0..<n {
                let t=k*n+j
                let a=points[k*n+(j+1)%n]-points[k*n+(j+n-1)%n]
                let b=points[t+(k+1<profile.count ? n:0)]-points[t-(k>0 ? n:0)]
                let normal=normalize(cross(a,b))
                add(points[t],normal,rock,168,s.z,1)
            }
            if k>0 {shop.bridge(first-UInt32(n),n)}
        }
        let end=start
        add(up*0.128,up,rock,168)
        for j in 0..<UInt32(n) {i += [end,end-UInt32(n)+j,end-UInt32(n)+(j+1)%UInt32(n)]}
        guard level>0 else {return}
        // Raised clumps follow the cut rim. Each leaf curls out from a
        // shaded root which extends slightly into the undressed surface.
        var rng=RNG(seed:3862)
        for k in 0..<shop.steps(0,24,110,370) {
            let u=Float(k%7)*0.902+rng.r(-0.126,0.143)
            let t=rng.r(0.28,0.83)
            let p=Shimizu.profile(u,0.39+0.004*t,0.309-0.021*t,1-0.22*t)
            let small=rng.r(0.0047,0.013)
            let tint=rgb(0x627238)*rng.r(0.56,1.2)
            for j in 0..<shop.steps(0,3,7,12) {
                let d=dir(Float(j)*2.41+u),side=cross(up,d)
                let size=small*rng.r(0.48,1.24),w=size*0.27
                let root=p-up*0.0036+d*rng.r(0,0.0052)
                let top=p+d*size*0.74+up*size
                let mid=(root+top)*0.5+up*0.0022
                let v=start
                let normal=normalize(up-d*0.75)
                add(root,normal,tint*0.211,169)
                add(mid-side*w,normal,tint,169)
                add(top,normalize(normal+up),tint*1.26,169)
                add(mid+side*w,normal,tint*0.86,169)
                face(v,v+1,v+2,v+3)
            }
        }
    }

    func kakehi(_ level:Int) {
        pose(-Shimizu.lip)
        let shop=PanelShop(self,level)
        let n=shop.steps(9,21,46,112)
        let pole=Shimizu.upright,lip=Shimizu.lip,d=Shimizu.axis
        let fulcrum=lip-d*((lip.x-pole.x)/d.x)
        let bamboo=rgb(0xaf965c),green=rgb(0x96964f)
        shop.spun(pole,up,[P(0.319,0.043),P(0.628,0.0407),P(0.633,0.0426),P(0.637,0.0411),
            P(0.639,0.0411),P(0.641,0.042),P(0.645,0.0401),P(0.842,0.0385),P(0.843,0.0375),
            P(0.843,0.0307),P(0.841,0.0298),P(0.797,0.0298)],green,170,n)
        shop.spun(pole,up,[P(0.797,0.030),P(0.797,0.0002)],green*0.25,170,n)
        let trim=0.0017 as Float
        // Darkened end grain just inside the obstruction. The projecting
        // end is hollow. A low lip carries a thread of water out of the bore.
        let sleeve:[P]=[P(-0.327,0.001),P(-0.327,0.032),P(-0.322,0.0338),P(-0.134,0.032),
            P(-0.129,0.033),P(-0.127,0.0346),P(-0.125,0.0337),P(-0.124,0.0331),
            P(-0.122,0.033),P(-0.119,0.0338),P(-0.115,0.032),P(-0.068,0.0314),
            P(-trim,0.031),P(-0.0006,0.0307),P(0,0.03),P(0,0.0233),
            P(-0.00038,0.0223),P(-trim,0.022),P(-0.044,0.022),P(-0.120,0.022)]
        let startArm=v.count
        shop.spun(lip,d,sleeve,bamboo,170,n)
        for k in startArm..<v.count {
            let j=(k-startArm)/n
            let s=sleeve[j]
            let q=v[k].p.xyz
            let vert=cross(south,d)
            let kappa:Float=0.26*smooth(-0.095,-0.053,s.x)
            let a=dot(q,vert)
            let r=q-d*(a*kappa)
            let normal=normalize(v[k].n.xyz+vert*(kappa*dot(v[k].n.xyz,d)))
            v[k].p=F(r,1)
            v[k].n=F(normal,170)
            let tint:V
            if j>=16 {tint=bamboo*(0.11+0.58*smooth(-0.042,0,s.x))}
            else if j>=13 || j<2 {tint=rgb(0xdac38c)}
            else {tint=bamboo}
            v[k].c=F(tint,1)
        }
        shop.spun(lip,d,[P(-0.119,0.0222),P(-0.119,0.0001)],bamboo*0.08,170,n)
        guard level>=1 else {return}
        let steps=shop.steps(0,23,72,256)
        let strand=shop.steps(0,5,6,9)
        let rope=rgb(0x514032)
        for tier in [-1,1] {
            let top=Float(tier)
            let at=fulcrum+up*top*0.053
            let plies=level==3 ? 3:1
            for j in 0..<plies {
                var path=[V]()
                for k in 0...steps {
                    let u=Float(k)/Float(steps)
                    let turn=3*top*tau*u
                    let axis=dir(turn+2.63)
                    let bias=0.0414+(tier<0 ? 0.001:0)
                    let phase=turn*14+tau*Float(j)/3
                    let broad:Float=plies==1 ? 0:0.00156
                    let height:Float=(u-0.5)*0.016+cos(phase)*broad
                    let radius=Float(bias)+broad*sin(phase)
                    path.append(at+axis*radius+up*height)
                }
                shop.cord(path,plies==1 ? 0.00291:0.00167,rope*(0.9+0.136*Float(j)),171,strand)
            }
        }
        for j in -2...2 {
            var path=[V]()
            for k in 0..<steps {
                let a=Float(k)*tau/Float(steps)
                let h=sin(a)
                let sign:Float=j%2==0 ? 1:-1
                let offset=Float(j)*0.0045
                let span=0.0446+0.0014*sign
                let y=0.057*(0.54*h+0.46*copysign(pow(abs(h),0.48),h))
                let x=sign*(y*0.352)+offset
                path.append(fulcrum+V(x,y,copysign(pow(abs(cos(a)),0.42),cos(a))*span))
            }
            shop.cord(path,0.00284,rope*(1.15+0.083*Float(j)),171,strand,loop:true)
        }
        for s:Float in [-1,1] {
            let point=fulcrum+V(0.006,0.024,s*0.044)
            shop.cord([point,point+V(-0.004,0.005,s*0.001),
                       point+V(-0.011,0.001,s*0.004),point+V(-0.005,-0.005,s*0.005),
                       point+V(0.005,-0.004,s*0.004),point+V(0.003,-0.028,s*0.007)],
                      0.0032,rope,171,strand)
        }
        pose()
    }

    func springWater(_ level:Int) {
        let n=[14,43,123,320][level],rows=[4,18,52,146][level]
        let shop=PanelShop(self,level)
        let first=start,white=V(repeating:1)
        add(.zero,up,white,172)
        for k in 1...rows {
            let r=Shimizu.reach*Float(k)/Float(rows)
            let base=start
            for j in 0..<n {
                add(dir(Float(j)*tau/Float(n))*r,up,white,172)
                if k==1 {i += [first,base+UInt32(j),base+UInt32((j+1)%n)]}
            }
            if k>1 {shop.bridge(base-UInt32(n),n,true)}
        }
    }
    func streamlet(_ level:Int) {
        let shop=PanelShop(self,level)
        let n=shop.steps(5,11,32,68),sections=shop.steps(6,20,68,185)
        let white=V(repeating:1)
        for k in 0...sections {
            let travel=Shimizu.age(Shimizu.level-0.014)+0.047
            let t=travel*(Float(k)/Float(sections))-0.047
            let point:V
            if t<0 {point=Shimizu.start+V(Shimizu.speed,-Shimizu.down,0)*t}
            else {point=Shimizu.arc(t)}
            let delta=V(Shimizu.speed,-Shimizu.down-Shimizu.gravity*max(0,t),0)
            let out=normalize(cross(south,delta))
            let base=start
            for j in 0..<n {
                let u=tau*Float(j)/Float(n)
                let normal=out*cos(u)+south*sin(u)
                let q=point-Shimizu.lip+normal*Shimizu.radius(max(0,t))
                add(q,normal,white,173,t,u)
            }
            if k>0 {shop.bridge(base-UInt32(n),n)}
        }
        guard level>0 else {return}
        // Stagger small airborne droplets. Phase and launch velocity travel
        // with a whole ellipsoid, so returning to a frame is deterministic.
        var rng=RNG(seed:43029)
        let nn=shop.steps(0,5,8,13)
        for _ in 0..<shop.steps(0,4,16,38) {
            let life=rng.r(0,1)
            let vx=dir(rng.r(0,tau))*rng.r(0.041,0.285)
            let launch=V(vx.x,rng.r(0.172,0.641),vx.z)
            let radius=rng.r(0.00037,0.00161)
            let o=Shimizu.inlet-Shimizu.lip+normalize(vx)*0.006
            for h in 0...nn {
                let angle=Float(h)/Float(nn)*Float.pi-1.570796
                let base=start
                for j in 0..<nn {
                    let a=Float(j)*tau/Float(nn)
                    let normal=dir(a)*cos(angle)+up*sin(angle)
                    add(o+normal*radius,normal,launch,174,life,1)
                }
                if h>0 {shop.bridge(base-UInt32(nn),nn)}
            }
        }
    }
}
