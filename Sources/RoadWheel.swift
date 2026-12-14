import Foundation
import simd

/// The positive axle points out of the body on either side. For a compact
/// the nominal diameter is 14 × 25.4 + 2 × 155 × .65 mm. The delivery
/// wheel gets a shorter hub and the 145/80R12 outer profile at placement.
struct RoadWheel {
    let tool:PanelShop, freight:Bool
    let rubber=rgb(0x242529),shoulder=rgb(0x303134),chrome=rgb(0xc2c1bc)
    var m:Mesh {tool.m}
    var level:Int {tool.level}
    var count:Int {tool.steps(16,28,72,168)}
    var rim:Float {freight ? 0.1579:0.1778}
    static let radius:Float=0.27855
    static let floor:Float=0.597
    static func scale(_ cargo:Bool)->V {
        if cargo {return V(145.0/155.0,0.2684/radius,0.2684/radius)}
        return V(repeating:1)
    }
    static func loaded(_ cargo:Bool)->Float {(cargo ? 0.2684:radius)-0.0055}
    func turn(_ x:Float,_ r:Float,_ angle:Float)->V {V(x,r*cos(angle),r*sin(angle))}
    func tyre() {
        let r=rim,n=count
        let profile:[P]
        if level<2 {
            profile=[P(-0.063,r),P(-0.076,0.224),P(-0.069,0.268),P(-0.049,Self.radius),
                     P(0.049,Self.radius),P(0.069,0.268),P(0.077,0.223),P(0.067,r)]
        } else {
            var l=[P(0.061,r),P(0.071,r+0.011),P(0.075,r+0.025),
                   P(0.0774,0.219),P(0.0775,0.234),P(0.076,0.249),P(0.072,0.261),
                   P(0.069,0.264),P(0.065,0.267),P(0.057,0.269)]
            // The tread is a compressible surface, not dark strokes on
            // the side walls. Four circumferential grooves drain between
            // five broken rows of blocks.
            if level==2 {l += [P(0.049,0.275),P(0.042,0.276),P(0.039,0.272),
                              P(0.036,0.277),P(0.019,0.278),P(0.016,0.273),P(0.013,Self.radius)]}
            else {l += [P(0.027,0.270),P(0.011,0.2705)]}
            profile=l.map{P(-$0.x,$0.y)}+l.reversed()
        }
        tool.spun(.zero,east,profile,rubber,147,n)
        if level>=2 {
            for (x,rise) in [(Float(0.074),r+0.018),(0.077,0.244),(0.074,0.257)] {
                tool.spun(.zero,east,[P(x-0.002,rise+0.0016),P(x+0.0013,rise),
                        P(x-0.002,rise-0.0016)],shoulder,147,n)
            }
        }
        guard level==3 else {return}
        // stagger both the breaks and the grooves to avoid a continuous
        // line across the contact patch.
        let columns=66,pitch=tau/Float(columns)
        let map:[P]=[P(-0.5,-0.32),P(-0.403,-0.5),P(0.39,-0.5),P(0.5,-0.34),
                     P(0.5,-0.055),P(0.074,-0.015),P(0.5,0.061),P(0.5,0.38),
                     P(0.388,0.5),P(-0.5,0.5)]
        let black=rgb(0x202125)
        for i in 0..<columns {
            for j in -2...2 {
                let phase=Float(i)*pitch+Float(j)*0.0407
                let outside=abs(j)==2
                let skew:Float=j>0 ? -0.31:j<0 ? 0.31:-0.12
                let half:Float=outside ? 0.0307:0.0217
                let mid:Float=outside ? 0.0543*Float(j/2):0.0253*Float(j)
                func vertex(_ q:P,_ bias:Float)->V {
                    let x=mid+half*q.x
                    let y=Self.radius-0.81*x*x-0.0091*smooth(0.055,0.071,abs(x))
                    let angle=phase+(q.y+skew*q.x)*pitch*0.856
                    return turn(x,y+bias,angle)
                }
                let c=shoulder*(0.893+0.062*cos(Float(i*5+j)*9.438))
                for row in 0...2 {
                    let h:Float=[-0.009,-0.00094,0][row]
                    let scale:Float=[1.088,1.031,0.962][row]
                    let k=m.start
                    for j in map.indices {
                        let p=vertex(map[j]*scale,h)
                        let radial=normalize(V(0,p.y,p.z)+east*(1.70*p.x))
                        let a=map[(j+map.count-1)%map.count],b=map[(j+1)%map.count]
                        let tangent=vertex(b,h)-vertex(a,h)
                        let wall=normalize(cross(radial,tangent))
                        let mix:Float=[0,0.31,1][row]
                        let normal=normalize(wall*(1-mix)+radial*mix)
                        m.add(p,normal,row==0 ? black:c,147)
                    }
                    if row>0 {tool.bridge(k-UInt32(map.count),map.count,true)}
                    if row==2 {
                        for (a,b,d):(UInt32,UInt32,UInt32) in [(0,1,5),(1,2,5),(2,3,5),(3,4,5),
                            (0,5,9),(5,6,7),(5,7,8),(5,8,9)] {
                            m.i += [k+a,k+d,k+b]
                        }
                    }
                }
            }
        }
        for i in 0..<72 {
            let t=Float(i)*tau/72
            let p=turn(0.075,0.248,t)
            let q=turn(0.073,0.257,t+0.017)
            m.rod(p,q,0.00177,0.00192,shoulder,147,5)
        }
        for i in 0..<12 {
            let t=tau*Float(i)/12
            let p=turn(0.0774,0.224,t)
            let a=turn(0,1,t),b=cross(east,a)
            let mark=[p-a*0.004-b*0.009,p+a*0.003-b*0.004,p-a*0.004,
                      p+a*0.003+b*0.005,p-a*0.004+b*0.011]
            tool.cord(mark,0.00099,shoulder,147,6)
        }
    }
    func wheel() {
        tyre()
        let n=count,r=rim
        let steel=freight ? rgb(0x98999a):rgb(0x9d9b95)
        var line=[P(-0.069,r+0.004),P(-0.066,r+0.008),P(-0.059,r+0.007),
                  P(0.057,r+0.001),P(0.067,r+0.008),P(0.071,r+0.003),P(0.064,r-0.006)]
        if level>=2 {
            line += [P(0.065,r-0.011),P(0.067,r-0.012),P(0.063,r-0.016),
                     P(0.027,r-0.021),P(-0.026,r-0.023),P(-0.064,r-0.007),P(-0.069,r+0.003)]
        }
        tool.spun(.zero,east,line,steel,146,n)
        if level==0 {
            tool.spun(.zero,east,[P(0.064,r-0.006),P(0.046,r*0.71),P(0.073,0.046),P(0.074,0.0005)],steel,146,n)
            for i in 0..<6 {
                let point=turn(0.06,r*0.664,tau*Float(i)/6)
                m.rod(point-east*0.015,point+east*0.009,r*0.173,r*0.149,rubber,154,5)
            }
            return
        }
        // Rotor below a stamped, pierced steel face or five cast spokes.
        let drum=rgb(0x504f4d)
        m.rod(-east*0.056,east*0.019,r*0.759,r*0.759,drum,146,n)
        tool.spun(.zero,east,[P(-0.01,r*0.8),P(0.017,r*0.8),P(0.021,r*0.775),
            P(0.021,r*0.514),P(0.034,r*0.46),P(0.036,0.024)],rgb(0x717173),146,n)
        if freight {pierced(r,steel)} else {spokes(r,steel)}
        tool.spun(.zero,east,[P(0.028,0.057),P(0.042,0.078),P(0.064,0.076),P(0.069,0.071),
            P(0.067,0.038),P(0.076,0.033),P(0.078,0.032),P(0.079,0.001)],steel,146,n)
        m.rod(east*0.064,east*0.078,0.024,0.025,drum,146,n/2)
        for i in 0..<4 {
            let spot=turn(0.065,0.050,tau*Float(i)/4+0.29)
            let d=level>1 ? 18:8
            m.rod(spot-east*0.003,spot+east*0.005,0.016,0.015,rubber,154,d)
            m.rod(spot,spot+east*0.013,0.010,0.010,chrome,146,6)
            if level>1 {
                tool.spun(spot,east,[P(0.011,0.0101),P(0.013,0.0103),P(0.0153,0.0088),P(0.0159,0.0007)],chrome,146,d)
            }
        }
        if level>=2 {
            let t:Float=2.059
            let port=turn(0.056,r-0.012,t)
            let q=port+turn(0.015,-0.024,t)
            m.rod(port-east*0.006,q,0.0054,0.0039,rubber,154,11)
            m.rod(q,q+east*0.008,0.0054,0.0054,drum,146,11)
            let center=east*0.0796
            let ring=[P(-0.002,0.023),P(0.001,0.027),P(0.004,0.026),P(0.004,0.022),P(0.002,0.021)]
            tool.spun(center,east,ring,chrome,146,n/2)
        }
    }
    func pierced(_ r:Float,_ steel:V) {
        // Unwrap each sector around a real opening. Bridge to the
        // adjacent sector along radial edges; roll the hole inwards.
        let holes=12
        let n=tool.steps(2,2,5,12)*4
        let w=Float.pi/Float(holes)
        for i in 0..<holes {
            let angle=Float(i)*2*w
            let middle=(r-0.009+0.068)*0.5
            let extent=(r-0.009-0.068)*0.5
            for row in 0...4 {
                let k=m.start
                for q in 0..<n {
                    let a=tau*(Float(q)/Float(n)+0.125)
                    let d=P(cos(a),sin(a))
                    let f=d/max(abs(d.x),abs(d.y))
                    let hole=P(0.018,0.195)*d
                    let outside=P(extent,w)*f
                    let h:Float=[-0.015,-0.003,0,0.001,0][row]
                    let t:Float=[0,0,0.048,0.25,1][row]
                    let p=hole+(outside-hole)*t
                    let z=(middle+p.x)
                    let x=0.0534-0.014*sin((z-middle)/extent*1.92)
                    let radial=turn(0,1,angle+p.y)
                    let rimNormal=normalize(east+radial*(0.672*cos((z-middle)/extent*1.92)))
                    let inner=normalize(-radial*d.x-cross(east,radial)*d.y)
                    let u:Float=[0,0.31,0.801,1,1][row]
                    m.add(east*(x+h)+radial*z,normalize(rimNormal*u+inner*(1-u)),steel*(0.57+0.43*u),146)
                }
                if row>0 {tool.bridge(k-UInt32(n),n,true)}
            }
        }
    }

    func spokes(_ r:Float,_ steel:V) {
        let bars=5
        for i in 0..<bars {
            let a=Float(i)*tau/Float(bars)
            let n=tool.steps(2,3,9,24)
            // Twist the facets as they flare out into the wheel barrel.
            let profile=[P(-1,-0.8),P(-0.828,-0.985),P(0.725,-0.982),P(0.96,-0.76),
                         P(1,0.475),P(0.951,0.819),P(0.73,0.94),P(0.14,1),
                         P(-0.743,0.964),P(-0.921,0.765),P(-1,0.481)]
            for j in 0...n {
                let k=m.start
                let u=Float(j)/Float(n)
                let bend=sin(u*Float.pi)
                let z=0.066+(r-0.073)*u
                let arc=a+0.081*bend
                let d=turn(0,1,arc)
                let tangent=cross(east,d)
                let width=0.023+0.006*bend+0.022*u*u*u
                let center=turn(0.052+0.013*bend,z,arc)
                for l in profile.indices {
                    let p=profile[l]
                    let h=profile[(l+1)%profile.count]-profile[(l+profile.count-1)%profile.count]
                    let n=normalize(tangent*h.y-east*h.x-d*(0.21*p.y*cos(u*Float.pi)))
                    let color=p.y>0.7 ? chrome:steel*0.487
                    m.add(center+tangent*(width*p.x)+east*(0.017*p.y),n,color,146)
                }
                if j>0 {tool.bridge(k-UInt32(profile.count),profile.count)}
            }
            if level==3 {
                let line=(1..<22).map { j -> V in
                    let u=Float(j)/24
                    let bend=sin(u*Float.pi)
                    return turn(0.0688+0.013*bend,0.066+(r-0.073)*u,a+0.081*bend)
                }
                tool.cord(line,0.00119,steel*0.5,146,6)
            }
        }
    }
}
extension Mesh {
    func roadWheel(_ level:Int,_ freight:Bool) {
        RoadWheel(tool:PanelShop(self,level),freight:freight).wheel()
    }
}
