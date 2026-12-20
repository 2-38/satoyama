import Foundation
import simd

// The longitudinal coordinate u runs from snout to tail tip. The
// neutral colour scheme and the lateral line follow a stream cyprinid.
// Ecology still models freshwater fish as a guild across localities.
extension Critter {
    func swimmingLevel(_ t:Float,_ scale:Float)->Float {
        let stroke=0.003*sin(t*2.52+Float(id))
        if let depth=validSwimDepth {
            return -min(RiverReach.limit(p),max(0.022+0.021*scale,depth))+stroke
        }
        return -0.022-0.021*scale+stroke
    }
}

private enum Minnow {
    // Stations one twentieth of a body length apart. x=half breadth,
    // y=top, z=lower edge. The jaw and narrow peduncle need their own
    // tangents. Ease the crown into the mouth over the first two rings.
    static let profile:[V]=[
        V(0,3,3),V(35,39,-30),V(51,64,-48),V(58,77,-62),
        V(61,87,-77),V(64,94,-88),V(65,100,-94),V(64,103,-96),
        V(62,104,-94),V(58,103,-90),V(53,97,-80),V(47,84,-70),
        V(39,70,-58),V(31,56,-45),V(25,46,-37),V(19,40,-37),
        V(15,38,-42),V(9,39,-44),V(1,29,-26)]
    static func station(_ u:Float)->V {
        let t=min(16.9999,max(0,u*20)),i=Int(t),r=t-Float(i)
        let p=profile[i],q=profile[i+1],a=(q-profile[max(0,i-1)])*0.5,b=(profile[i+2]-p)*0.5
        let z:V=p+r*(a+r*((q-p)*3-2*a-b+r*((p-q)*2+a+b)))
        let arc:V=V(24,21,-21)*sqrt(max(0,t))*exp(-2.18*t)
        return (z+arc)*0.001
    }
    static func skin(_ u:Float,_ a:Float)->V {
        let r=station(u), y=sin(a)
        let x=cos(a)*r.x*(1-0.079*y)
        return V(x,(r.y+r.z+(r.y-r.z)*y)*0.5,0.5-u)
    }
    static func normal(_ u:Float,_ a:Float)->V {
        if u<0.00001 {return south}
        let width=skin(u,a+0.011)-skin(u,a-0.011)
        let length=skin(u+0.00048,a)-skin(u-0.00048,a)
        return normalize(cross(length,width))
    }
    static func mix(_ a:V,_ b:V,_ f:Float)->V {a+(b-a)*f}
    static var blue:V {rgb(0x242d37)}
    static func pigment(_ u:Float,_ a:Float)->V {
        let y=sin(a)
        let strip=y-0.104-0.133*cos(u*6.3)
        let taper=smooth(0.494,0.834,u)
        let crown=mix(rgb(0x81784a),rgb(0x403f28),smooth(0.62,0.99,y))
        var c=mix(rgb(0xd1cba1),crown,smooth(0.17,0.83,y))
        c=mix(c,rgb(0xe3dfca),smooth(-0.02,-0.81,y))
        c=mix(c,rgb(0xabc2c3),smooth(-0.59,-0.079,y)*smooth(0.33,0,y))
        let upper=0.211+taper*0.127
        let line=smooth(0.012,0.169,u)*smooth(0.879,0.814,u)
        c=mix(c,rgb(0xdedab8),0.86*line*smooth(0.15,0.027,abs(strip-upper-0.074)))
        let pigment=1-smooth(upper-0.106,upper+0.036,abs(strip))
        c=mix(c,blue,line*pigment*0.92)
        if u<0.233 {
            let cheek=mix(rgb(0xc8a056),rgb(0x706943),smooth(0.0,0.67,y))
            c=mix(c,cheek,smooth(0.219,0.097,u)*smooth(-0.92,-0.46,y)*smooth(0.81,0.27,y))
        }
        return c
    }
    static func envelope(_ s:PanelShop) {
        let m=s.m, sides=s.steps(8,16,34,60), length=s.steps(16,31,65,128)
        let first=m.start
        m.add(skin(0,0),south,rgb(0x604633),175)
        for j in 1...length {
            let t=Float(j)/Float(length),u:Float=0.839*t*(0.41+0.59*t)
            let k=m.start
            for i in 0..<sides {
                let a=Float(i)*tau/Float(sides)
                let end=smooth(0.78,0.841,u)
                let t=u-end*pow(abs(sin(a)),1.85)*0.026
                m.add(skin(t,a),normal(t,a),pigment(t,a),175,t,sin(a))
                if j==1 {m.i += [first,k+UInt32(i),k+UInt32((i+1)%sides)]}
            }
            if j>1 {s.bridge(k-UInt32(sides),sides,true)}
        }
        for i in 1..<(sides-1) {
            let k=m.start-UInt32(sides)
            m.i += [k,k+UInt32(i+1),k+UInt32(i)]
        }
    }
    // Each curved scale inclines toward the tip of its neighbour. Vary
    // their length with the girth of the body, keep the pitch measured
    // along the lateral line. Alternating rows end half a scale apart.
    static func scales(_ s:PanelShop) {
        if s.level<2 {return}
        let rows=s.level==3 ? 7:2,steps=s.level==3 ? 8:4
        let m=s.m,tracks=40
        var rng=RNG(seed:1845)
        for j in 0..<tracks {
            let a=Float(j)*tau/Float(tracks)
            let sine=sin(a)
            let phase=Float(j%2)*0.5
            for k in 0..<49 {
                let t=(Float(k)+phase)/49
                let u=0.206+0.604*t+0.026*sin(a)*sin(a+0.4)
                let last=0.819-0.028*abs(sine)
                let strength=0.95-0.23*smooth(0.35,0.74,u)
                if u>last {break}
                let shade=rng.r(0.894,1.087),mark=rng.r(-0.041,0.041)
                let slope=rng.r(0.021,0.145),lip=rng.r(0.00071,0.00146)*strength
                let width:Float=0.0881
                for r in 0...rows {
                    let y=Float(r)/Float(rows)
                    for c in 0...steps {
                        let x=2*Float(c)/Float(steps)-1
                        let angle=a+x*width
                        let z=u+(0.0198-0.002*smooth(0.59,0.77,u))*y*(1-0.339*x*x)
                        let n=normal(z,angle)
                        let rim=1-0.55*x*x
                        let q=skin(z,angle)+n*lip*(y*rim-0.16*(1-y))
                        let cross=V(-sine,cos(a),0)
                        let facet=normalize(n+south*(slope+0.026*cos(tau*y))+cross*(0.13*x))
                        let i=m.start
                        let line:Float = j==0 || j==20 ? -2:0
                        let hue=pigment(z,angle+mark)*shade
                        m.add(q,facet,hue,176,x,line+y)
                        if r>0 && c>0 {
                            let h=i-UInt32(steps+1)
                            m.face(h-1,i-1,i,h)
                        }
                    }
                }
            }
        }
    }
    static func head(_ s:PanelShop) {
        let m=s.m, sides=s.steps(10,20,50,96)
        for side:Float in [-1,1] {
            // Recess the circular iris slightly into its golden surround,
            // then pull the pupil forward with a clear, convex cornea.
            let root=skin(0.1,0.302)
            let axis=normalize(V(side,0.085,0.179))
            let c=V(root.x*side,root.y,root.z)-axis*0.004
            let top=normalize(up-axis*axis.y)
            let fwd=normalize(cross(axis,top))
            let rows=s.steps(3,6,13,24)
            let k=m.start
            m.add(c+axis*0.017,axis,rgb(0x0a0e13),179,0,0)
            for j in 1...rows {
                let r=Float(j)/Float(rows)
                let depth:Float=0.0144-0.0069*r*r-0.013*pow(r,9)
                let start=m.start
                let disc=mix(rgb(0xe6bb68),rgb(0x4b3a23),smooth(0.77,0.955,r))
                let tint=mix(rgb(0x060b0d),disc,smooth(0.414,0.562,r))
                for h in 0..<sides {
                    let a=Float(h)*tau/Float(sides),d=top*sin(a)+fwd*cos(a)
                    let n=normalize(axis+d*(0.73*r+2.12*pow(r,7)))
                    let p=c+axis*depth+d*(0.0305*r)
                    m.add(p,n,tint,179,r*cos(a)*side,r*sin(a))
                    if j==1 {m.i += [k,start+UInt32((h+1)%sides),start+UInt32(h)]}
                }
                if j>1 {s.bridge(start-UInt32(sides),sides)}
            }
            if s.level==0 {continue}
            let n=s.steps(3,8,22,42),d=s.steps(3,5,9,21)
            // The opening runs down from the nape to the lower jaw.
            // Its free rear rim lifts when the mouth shuts.
            for j in 0...n {
                let v=Float(j)/Float(n)
                let a=(side<0 ? Float.pi:0)+(1.187-2.47*v)*side
                let cap=pow(max(0,sin(v*Float.pi)),0.68)
                let rear=0.145+0.08*cap-0.019*smooth(0.46,0.96,v)
                let nose=0.111+0.018*cap
                for k in 0...d {
                    let r=Float(k)/Float(d)
                    let u=nose+(rear-nose)*r
                    let norm=normal(u,a)
                    let height=cap*0.0048*sin(1.89*r)-0.0016*(1-r)
                    let plate=skin(u,a)+norm*height
                    let i=m.start
                    m.add(plate,norm,pigment(u,a),177,r,v)
                    if j>0 && k>0 {
                        let b=i-UInt32(d+3)
                        s.side(b-1,i-1,i,b,side<0)
                    }
                    if k==d {
                        // Inner lining closes the moving gap to the skin.
                        let edge=i+1
                        m.add(plate,norm,rgb(0x564031),177,cap,v)
                        m.add(skin(u,a)-norm*0.00045,norm,rgb(0x311916),177,0,v)
                        if j>0 {
                            let p=edge-UInt32(d+3)
                            s.side(p,p+1,edge+1,edge,side<0)
                        }
                    }
                }
            }
            // Naris and rim on the front slope of the snout.
            let a:Float=side>0 ? 0.641:Float.pi-0.641
            let r=skin(0.051,a),h=normal(0.051,a)
            let across=normalize(cross(h,up)),outward=cross(across,h)
            let bore=s.steps(6,8,15,29)
            let hole=m.start
            m.add(r+h*0.00034,h,rgb(0x281e13),175,0.05,sin(a))
            for (depth,width,color) in [(0.0011,0.56,0x31281b),(0.0024,0.62,0x846036),
                                        (0.0021,0.8,0xc9a365),(-0.001,1.11,0x937548)] {
                let begin=m.start
                for i in 0..<bore {
                    let t=tau*Float(i)/Float(bore)
                    let q=across*sin(t)+outward*(0.72*cos(t))
                    let p=r+h*Float(depth)+q*(Float(width)*0.00509)
                    let n=normalize(h+q*Float(width-0.7)*4.12)
                    m.add(p,n,rgb(color),175,0.051,sin(a))
                    if begin==hole+1 {m.i += [hole,begin+UInt32((i+1)%bore),begin+UInt32(i)]}
                }
                if begin>hole+1 {s.bridge(begin-UInt32(bore),bore)}
            }
            // The hairline between the two lips follows the surface around
            // the snout. Its upper and lower margins meet on both cheeks.
            let curves=s.steps(3,7,18,38)
            for j in 0...curves {
                let t=Float(j)/Float(curves),u=0.051*t*t
                let a:Float=side>0 ? -0.288:Float.pi+0.288
                let ridge=skin(u,a)
                let n=normal(u,a)
                let w=0.00233*(1-0.84*smooth(0.29,1,t))
                let cols=s.steps(3,5,8,12)
                for l in -cols...cols {
                    let h=Float(l)/Float(cols)
                    let y=sin(h*Float.pi)
                    let c=mix(rgb(0x402321),rgb(h>0 ? 0xab7152:0xd2ae81),smooth(0.096,0.24,abs(h)))
                    let p=ridge+up*(h*w*2.2)+n*w*(0.88*y*y+0.26-h*h)
                    let i=m.start
                    m.add(p,normalize(n-up*sin(tau*h)*0.69),c,180,h,1-t)
                    if j>0 && l > -cols {
                        let b=i-UInt32(cols*2+1)
                        s.side(b-1,i-1,i,b,side<0)
                    }
                }
            }
        }
    }

    // Membranes are drawn after the opaque fish, before the water.
    // A raised ray forks in two and the soft trailing edge scallops
    // inward between rays. Radial folds follow the moving bases.
    static func fins(_ s:PanelShop) {
        let m=s.m
        func fan(_ rays:Int,_ color:V,_ root:(Float)->V,_ tip:(Float)->V) {
            let along=s.steps(2,4,11,21)
            let count=s.steps(5,rays,rays*5,rays*10)
            for i in 0...count {
                let u=Float(i)/Float(count)
                let start=root(u),end=tip(u)
                let dir=end-start
                let edge=tip(min(1,u+0.001))-tip(max(0,u-0.001))
                let axis=normalize(cross(dir,edge))
                let bend=cos(u*Float.pi)
                let k=u*Float(rays),r=k-k.rounded()
                let height=0.0036*bend+0.00091*cos(tau*r)
                for j in 0...along {
                    let v=Float(j)/Float(along)
                    let taper=v*(1-0.024*pow(v,4)*abs(2*r))
                    let p=start+dir*taper+axis*(sin(v*Float.pi)*height)
                    let n=normalize(axis+normalize(edge)*(0.29*sin(tau*r)*sin(v*Float.pi)))
                    let h=m.start
                    m.add(p,n,color,178,k,v)
                    if i>0 && j>0 {
                        let b=h-UInt32(along+1)
                        m.face(b-1,b,h,h-1)
                    }
                }
            }
        }
        fan(18,rgb(0xbda26d),{V(0,($0-0.5)*0.069-0.004,-0.296)},{
            let u=$0*2-1
            let tip=pow(abs(u),1.24)*0.097
            return V(0,0.124*u-0.0015-0.009*u*u,-0.404-tip+0.004*pow(abs(u),26))
        })
        fan(10,rgb(0xa49a72),{skin(0.388+$0*0.153,Float.pi*0.5)-up*0.0041},{
            let u=$0
            let lead=pow(1-u,7)
            return V(0,0.109+0.092*pow(1-u,0.76)-0.064*lead,0.024-0.148*u+0.063*lead)
        })
        fan(9,rgb(0xd5ae6e),{skin(0.571+0.108*$0,-Float.pi*0.5)+up*0.004},{
            V(0,-0.134+0.054*$0,-0.193-0.078*$0+0.046*pow(1-$0,6))
        })
        for side:Float in [-1,1] {
            let a:Float=side>0 ? -0.39:Float.pi+0.39
            fan(13,rgb(0xd1ae6a),{skin(0.216+0.031*$0,a-0.22*$0*side)-east*side*0.004},{
                V((0.139-0.028*$0)*side,-0.036-0.082*$0,0.107+0.093*$0*$0-0.029*sin($0*Float.pi))
            })
            fan(8,rgb(0xe3c471),{skin(0.441+0.043*$0,a-0.63*side)+up*0.003},{
                V((0.063-0.017*$0)*side,-0.126+0.038*$0,-0.064-0.036*$0+0.034*pow(1-$0,7))
            })
        }
    }
}

extension Mesh {
    func dace(_ level:Int) {
        let s=PanelShop(self,level)
        Minnow.envelope(s)
        Minnow.scales(s)
        Minnow.head(s)
    }
    func finRays(_ level:Int) {Minnow.fins(PanelShop(self,level))}
    func minnow(_ fish:Critter,_ size:Float) {
        let length=0.165*size
        let tint=fish.genes.map{V(repeating:1+0.62*($0[0]-0.5))+V(0.19,0.26,-0.32)*($0[1]-0.5)} ?? V(repeating:1)
        let contrast=fish.genes.map{$0[4]-0.5} ?? 0
        for kind:Piece in [.dace,.finRays] {
            if instanced {
                fit(kind,.zero,east*length,up*length,south*length,tint,size:length,bounds:length*0.576,
                    phase:Float(fish.id),wind:sat(fish.pace),offset:contrast)
            } else {
                let template=kind.shape(1)
                let first=start
                for a in template.v {add(a.p.xyz*length,a.n.xyz,a.c.xyz,a.n.w,a.p.w,a.c.w)}
                for j in template.i {i.append(j+first)}
            }
        }
    }
}
