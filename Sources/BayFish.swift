import Foundation
import simd

// The two silhouettes use different station tables, fin plans and jaw
// lines. Axial coordinates are fractions of standard length (nose to the
// caudal base); the tail extends past 1. Local modelling units are mm.
struct BayFish {
    let s:PanelShop
    let cod:Bool
    let sl:Float
    let profiles:[V]
    let cheek:Float
    let radius:Float
    init(_ m:Mesh,_ level:Int,cod:Bool) {
        self.s=PanelShop(m,level)
        self.cod=cod
        sl=cod ? 269.3:141.2
        radius=cod ? 4.883:5.921
        cheek=cod ? 0.237:0.397
        // Half beam, dorsal and ventral ordinates, every 5% SL. The
        // ventral line of a morid tapers up to a very narrow caudal root.
        if cod {
            profiles=[V(0,3.1,3.1),V(10.4,11.2,-8.6),V(14.7,16.37,-14.1),
                      V(18.6,19.7,-20.3),V(20.1,20.7,-24),V(20.4,21.35,-28.2),
                      V(20.3,21.7,-32.6),V(20.7,21.36,-36.55),V(20.1,21,-38.62),
                      V(18.4,20.1,-34.28),V(16.4,18.77,-28.5),V(13.9,17.44,-23.1),
                      V(11.4,16.32,-19.05),V(9.56,15.33,-15),V(7.88,14.27,-11.92),
                      V(6.64,13.27,-8.01),V(5.4,12.36,-4.9),V(4.22,11.7,-2.11),
                      V(3.26,10.8,0.24),V(2.78,10.46,2.33),V(2.42,10.62,3.16)]
        } else {
            profiles=[V(0,-5.23,-5.23),V(6.92,2.979,-12.61),V(9.79,9.154,-15.49),
                      V(11.29,13.76,-16.19),V(12.46,18.23,-17.64),V(13.98,21.81,-19.91),
                      V(14.48,24.18,-22.91),V(14.76,26.38,-24.75),V(15.22,27.4,-26.22),
                      V(15.22,27.96,-27.07),V(14.81,27.09,-26.44),V(13.78,25.8,-25.73),
                      V(12.13,24.75,-24.21),V(10.76,23.25,-21.25),V(9.13,20.93,-17.71),
                      V(7.57,18.84,-15.02),V(6.43,16.09,-12.69),V(5.28,12.62,-9.89),
                      V(4.56,10.02,-7.58),V(4.14,9.46,-6.66),V(4.19,9.96,-6.49)]
        }
    }
    func station(_ u:Float)->V {
        let f=sat(u)*20,i=min(Int(f),19),t=f-Float(i)
        let a=profiles[i],b=profiles[i+1]
        let d0=(b-profiles[max(0,i-1)])*0.5,d1=(profiles[min(20,i+2)]-a)*0.5
        var p=a+(b-a)*smooth(0,1,t)+(d0*(1-t)-d1*t)*(t*(1-t))
        if f<1 {
            let crest=sqrt(f)*(1-f)*(1-f)
            p+=V(1,0.78,-0.86)*((cod ? 10.02:5.91)*crest)
        }
        return p
    }
    func z(_ u:Float)->Float {(0.47-u)*sl}
    func hull(_ u:Float,_ q:P)->V {
        let f=station(u)
        let t=(f.y+f.z)*0.5,d=(f.y-f.z)*0.5
        let nape=1-smooth(cheek*0.32,cheek,u)
        let head=nape*smooth(0,0.073,u)
        let keel=(cod ? -0.005:0.14)*(1-head)
        let flat:Float=cod ? 0.268:0.134
        let width=f.x*q.x*(1-keel*q.y+flat*head*q.y*q.y)
        return V(width,t+d*q.y,z(u))
    }
    func point(_ u:Float,_ a:Float)->V {hull(u,P(cos(a),sin(a)))}
    func surface(_ u:Float,_ a:Float)->V {
        let dt=point(u+0.00053,a)-point(u-0.00053,a)
        let da=point(u,a+0.0075)-point(u,a-0.0075)
        return normalize(cross(dt,da))
    }
    func cheekPoint(_ u:Float,_ h:Float,_ side:Float)->V {
        let f=station(u)
        let t=min(0.998,max(-0.998,(2*h-f.y-f.z)/(f.y-f.z)))
        return hull(u,P(side*sqrt(1-t*t),t))
    }
    func dye(_ a:V,_ b:V,_ t:Float)->V {a+(b-a)*t}
    func pigment(_ p:V)->V {
        let u=0.47-p.z/sl, y=p.y
        let lateral=abs(p.x)
        if cod {
            let shade=smooth(-16,15.7,y)
            let back=dye(rgb(0xbe9374),rgb(0x89564a),shade)
            let belly=dye(rgb(0x251e26),rgb(0x735157),smooth(-33,-12,y))
            let light=smooth(-10,-1.74,y+0.191*lateral-2.18*sin(7.32*u))
            let upper=dye(belly,back,light)
            return dye(upper,rgb(0xafa194),smooth(0.225,0.132,u)*0.68)
        }
        let mottled=sin(y*0.267+u*15.1)*sin(59.1*u+0.096*lateral)*0.47
        let mixin=0.37+0.434*sin(u*33.8-0.168*y)+mottled
        let black=dye(rgb(0x322326),rgb(0x805044),sat(mixin))
        let pale=dye(black,rgb(0xad8871),0.68*smooth(-4.5,-23.24,y))
        let band=atan2(y-6.3,(u-0.15)*sl)
        let k=abs(sin((band-0.68)*3.8+0.52*sin(u*39)))
        let stripe=smooth(0.147,0.204,u)*smooth(0.45,0.282,u)*(1-smooth(0.19,0.744,k))
        return dye(pale,rgb(0x1d1519),0.81*stripe)
    }
    func body() {
        let rows=s.steps(22,43,85,176)
        let n=s.steps(10,19,44,90)
        s.shellMM(n,rows,.zero,286,tint:{p,_ in pigment(p)}) {j,q in
            if j==0 {
                let f=station(1)
                return V(0,(f.y+f.z)*0.5,z(1)-0.17)
            }
            let t=Float(j-1)/Float(rows-1)
            return hull((1-t)*(1-0.701*t),q)
        }
    }
    func scales() {
        if s.level<2 {return}
        // Alternate half rows from either side of the line of pores.
        // The exposed edge is toothed on the rockfish's flanks and
        // rounded on its belly and on the morid.
        let rows=cod ? 52:42,columns=cod ? 83:46
        let along=s.steps(1,1,2,cod ? 4:7),across=s.steps(1,1,3,cod ? 7:10)
        let m=s.m
        var rng=RNG(seed:cod ? 763:63)
        for j in 0..<rows {
            let az=(Float(j)+0.5)*tau/Float(rows)
            let sine=sin(az)
            let groove=abs(sine)<0.136
            let end:Float=0.999-0.016*abs(sine)
            let bare:Float=cod ? 0.005:smooth(0.81,1,sine)*0.057
            let start=cheek-0.174*cheek*abs(sine)+bare
            let pitch=(end-start)/Float(columns)
            let half:Float=3.69/Float(rows)
            let tooth:Float = !cod && sine > -0.66 ? 1:0
            for k in 0..<columns {
                let u=start+(Float(k)+Float(j%2)*0.5)*pitch
                let glint=rng.r(0.891,1.093)
                let step=rng.r(0.012,0.0714)
                let height=rng.r(0.087,0.164)*smooth(1.062,0.72,u)
                let arc=az-0.112*sin(4.31*u+0.18*sine)*cos(az)
                let xStep=UInt32(across+1)
                let data=(0...across).map {col->(Float,Float,Float) in
                    let x=Float(col)*2/Float(across)-1
                    let tip=step+0.967-0.314*x*x+tooth*0.102*Float(col%2)
                    return (x,arc+x*half,min(pitch*1.33*tip,end-u))
                }
                for row in 0...along {
                    let y=Float(row)/Float(along)
                    for col in 0...across {
                        let (x,a,length)=data[col]
                        let t=u+y*length
                        let n=surface(t,a)
                        let base=point(t,a)
                        let p=base+n*height*(y*(1.15-0.59*x*x)-0.172)
                        let i=m.start
                        let direction=normalize(n+south*(0.011+step)+V(-sine,cos(a),0)*(0.181*x))
                        let pore=groove && j%(rows/2)==0
                        m.add(p*0.001,direction,pigment(base)*glint,287,x,pore ? y-2:y)
                        if col>0 && row>0 {m.face(i-xStep-1,i-1,i,i-xStep)}
                    }
                }
            }
        }
    }
    func eye(_ side:Float) {
        let u:Float=cod ? 0.092:0.152, y:Float=cod ? 7.22:6.331
        let socket=cheekPoint(u,y,side)
        let axis=normalize(V(side,cod ? 0.262:0.321,cod ? 0.282:0.352))
        let forward=normalize(cross(axis,up))*side
        let bump=cross(forward,axis)*side
        let center=socket-axis*0.651
        let m=s.m,n=s.steps(9,17,47,94),rings=s.steps(4,7,15,35)
        for j in 0...rings {
            let first=m.start
            let t=Float(j)/Float(rings)
            let slope=(0.831*t+4.7*pow(t,12))*0.788
            let depth:Float=0.542-0.391*t*t-0.379*pow(t,13)
            let limb=1.109*t
            let c=dye(rgb(0xb88952),rgb(0x251c1d),smooth(0.724,0.86,t))
            let iris=dye(rgb(0x080910),c,smooth(0.467,0.569,t))
            for k in 0..<(j==0 ? 1:n) {
                let a=Float(k)*tau/Float(n)
                let r=forward*cos(a)+bump*sin(a)
                let point=center+axis*(depth*radius)+r*(radius*limb)
                m.add(point*0.001,normalize(axis+slope*r),iris,288,limb*cos(a),limb*sin(a))
                if j==1 {
                    let i=first+UInt32(k),h=first+UInt32((k+1)%n)
                    m.i += side>0 ? [first-1,h,i]:[first-1,i,h]
                }
                if j>1 {
                    let i=first+UInt32(k),h=first+UInt32((k+1)%n),d=UInt32(n)
                    s.side(i-d,h-d,h,i,side<0)
                }
            }
        }
        if s.level==0 {return}
        var rim=[F]()
        for i in 0...21 {
            let a:Float=Float(i)*tau/19-0.391
            let r=forward*cos(a)+bump*sin(a)
            let pt=center+axis*(0.091*radius)+r*(radius*1.041)
            let w:Float=(cod ? 0.729:0.953)+0.358*sin(a+0.241)
            rim.append(F(pt,w))
        }
        s.spindleMM(rim,rgb(cod ? 0x7d6350:0x664334),286,n:s.steps(4,6,10,16),per:s.steps(1,1,2,3),tint:{p,_ in pigment(p)*1.092})
        // Bridge the hardened rim to the angled cheek with a sloping
        // socket. Leave a narrower ledge under the eye than over it.
        let start=s.m.v.count
        s.skin(n,s.steps(2,3,7,10),axis,.zero,286) {x,y in
            let a=x*tau
            let d=forward*cos(a)+bump*sin(a)
            let rise:Float=0.958+0.556*sin(a)
            let w=radius*(0.993+0.686*y)
            let p=center+axis*(rise*(1-y)-3.987*y*y)+d*w
            return p*0.001
        }
        for j in start..<s.m.v.count {
            let point=s.m.v[j].p.xyz*1000
            let t=s.m.v[j].c.w
            s.m.v[j].c=F(pigment(point)*(0.613+0.482*sin(t*Float.pi)),t)
        }
        // The nostril above the gape has a small fleshy tube.
        let front=cheekPoint(cod ? 0.042:0.063,cod ? 6.86:1.673,side)
        let nose=normalize(V(0.65*side,0.51,0.64))
        s.lobeMM(front,V(1.127,0.961,0.765),rgb(cod ? 0x866856:0x9e7357),286,axis:nose)
        s.lobeMM(front+nose*0.704,V(0.611,0.492,0.131),rgb(0x1c1318),286,axis:nose)
    }

    func head() {
        let height=s.steps(5,10,21,34),width=s.steps(3,6,18,34)
        for sign:Float in [-1,1] {
            eye(sign)
            let d=east*sign
            // The rear edge lifts with each breath. The dark recess under
            // the plate remains covered at the top and at the isthmus.
            let end:Float=sign>0 ? 0:Float.pi
            func lid(_ x:Float,_ v:Float)->V {
                let a:Float = -1.318+2.181*v
                let arc=sin(v*Float.pi)
                let trailing=cheek*(0.754+0.246*arc)
                let start=cheek*(0.613+0.093*v)
                let station=start+x*(trailing-start)
                let h:Float=(0.681+0.351*sin(x*Float.pi))*arc*smooth(0,0.446,x)
                let r=point(station,end+sign*a)
                return r+d*(h+0.131*x-0.426*(1-x))
            }
            let plate=s.m.v.count
            s.skin(width,height,d,.zero,289) {x,v in lid(x,v)*0.001}
            let endPlate=s.m.v.count
            s.skin(2,height,d,rgb(0x372c2b),286) {x,v in
                let a:Float = -1.318+2.181*v
                let u=cheek*(0.754+0.246*sin(v*Float.pi))
                return (point(u-0.0101+x*0.0121,end+sign*a)+d*(0.438*sin(v*Float.pi)-0.108))*0.001
            }
            for j in plate..<endPlate {
                let p=s.m.v[j].p.xyz*1000
                let t=s.m.v[j].p.w
                let tint=pigment(p)*(1.01+0.052*sin(t*Float.pi)-0.23*t*t*t)
                s.m.v[j].c=F(tint,s.m.v[j].c.w)
            }
            if s.level>=1 {
                var trim=[F]()
                for k in 0...11 {
                    let t=Float(k)/11
                    let z=lid(0.642+0.162*sin(Float.pi*t),0.152+0.812*t)
                    trim.append(F(z,0.551+0.187*cos(t*2.891)))
                }
                s.spindleMM(trim,rgb(cod ? 0x815a47:0x604037),286,flatten:0.684,n:s.steps(4,5,9,14))
                // Supraorbital, postorbital and occipital spines.
                if !cod {
                    for (u,k,r) in [(0.081,0.61,1.43),(0.136,1.061,1.17),(0.187,1.291,0.99),
                                    (0.224,0.923,1.36),(0.264,0.918,1.03),(0.331,0.621,0.983)] {
                        let a=end+sign*Float(k)
                        let p=point(Float(u),a)
                        let grow=normalize(surface(Float(u),a)-south*1.26+up*0.572)
                        let h=Float(r)
                        let root=p-1.884*grow,tip=p+3.968*grow
                        s.spindleMM([F(root,0),F(p,h),F(p+1.345*grow,h*0.628),F(tip,0)],rgb(0x764b32),286)
                    }
                }
            }
        }

        // Follow both halves of the gape around the tip of the snout
        // with a single unbroken fold. Lower lip projects in the rockfish.
        let jaw:Float=cod ? 0.104:0.184
        for k in -1...1 {
            var path=[F]()
            for i in -11...11 {
                let v=Float(i)/11,t=abs(v)
                let f=t*t
                let u=jaw*f+(cod ? 0.0027:0.0016)
                let h:Float=cod ? (-0.439-0.161*t):(-0.11-0.309*t)
                let q=P((v>0 ? 1:-1)*sqrt(1-h*h),h)
                var p=hull(u,q)
                let angle=atan2(q.y,q.x)
                let bulge:Float=(cod ? 0.32:0.451)-1.04*smooth(0.682,1,t)
                p+=surface(u,angle)*bulge
                if cod {
                    let r=1-smooth(0.063,0.526,t)
                    let near=V(v*18.94,0.167-10.81*f,z(0.0012+0.191*f)+0.311)
                    p=dye(p,near,r)
                } else if i==0 {p.x=0;p.z+=0.201}
                let width:Float=(1.588-1.091*f)*(k==0 ? 0.391:1)
                p.y+=Float(k)*(0.44+0.581*(1-f))*(1-0.95*pow(t,3))+(cod ? -0.642:-0.124)*sin(t*Float.pi)-2.788*f
                p.z-=Float(k)*(cod ? -0.396:0.354)*(1-t)
                path.append(F(p,width))
            }
            let tone=k==0 ? 0x200f14:(k>0 ? 0x774e38:0x815843)
            s.spindleMM(path,rgb(tone),k<0 ? 290:286,flatten:k==0 ? 0.826:0.797,
                        n:s.steps(5,8,15,22),per:s.steps(1,2,3,6))
        }
        if cod {
            let a=point(0.058,-Float.pi*0.5)
            let chin=[F(a+up,0),F(a-0.69*up,0.704),F(a-4.82*up-0.617*south,0.57),
                      F(a-9.56*up-2.44*south,0.105)]
            s.spindleMM(chin,rgb(0xcfae8d),290)
            let pore=point(0.231,-Float.pi*0.5)
            s.lobeMM(pore,V(1.04,0.49,2.88),rgb(0x513c34),286)
        }
    }
    func solid() {
        body()
        scales()
        head()
        fins(false)
    }
}

extension BayFish {
    // Build a ray fan in its own span and chord coordinates. Opaque pins
    // at the leading edge cast a serrated shadow over the translucent web.
    // Film and pins share roots, curvature and the in-flight bend.
    func fins(_ film:Bool) {
        let spiny=rgb(0xb98251)
        let web=rgb(cod ? 0x875547:0x745034)
        let m=s.m
        func fan(_ count:Int,_ pins:Int,_ color:V,_ normal:V,
                 _ base:(Float)->V,_ margin:(Float)->V) {
            if !film && pins==0 {return}
            let curves=s.steps(2,4,9,17)
            let sectors=s.steps(1,2,5,9)
            let w=sectors*(count-1)
            func map(_ j:Int,_ t:Float)->V {
                let ri=min(j/sectors,count-2)
                let q=Float(j-ri*sectors)/Float(sectors)
                let u=Float(j)/Float(w)
                let a=base(u)
                let r=margin(Float(ri)/Float(count-1))
                let e=margin(Float(ri+1)/Float(count-1))
                let b=r+(e-r)*q
                let spike=ri<pins
                let h=sin(q*Float.pi)
                let shortening:Float=spike ? 0.168:0.041
                let reach=t*(1-(shortening*h+(spike ? 0.068:0))*t*t)
                let rib=sin(t*Float.pi)*(0.0072*cos(q*tau)+0.118*abs(normal.x))
                return a+(b-a)*reach+normal*(rib*distance(a,b))
            }
            if !film {
                let sides=s.steps(4,6,11,19)
                for i in 0..<pins {
                    let tip=margin(Float(i)/Float(count-1))
                    var knots=[F]()
                    for k in 0...6 {
                        let t=Float(k)/6
                        let p=k==6 ? tip:map(i*sectors,t)
                        let thick=min(0.94,distance(tip,base(Float(i)/Float(count-1)))*0.045)
                        knots.append(F(p,thick*(1-0.789*t)))
                    }
                    s.spindleMM(knots,spiny,292,n:sides,per:s.steps(1,1,3,4))
                }
                return
            }
            for j in 0...w {
                let a=Float(j)/Float(sectors)
                let z=Float(j)/Float(w)
                for k in 0...curves {
                    let t=Float(k)/Float(curves)
                    let v=map(j,t)
                    let ds=map(min(j+1,w),t)-map(max(j-1,0),t)
                    let dr=map(j,min(1,t+0.013))-map(j,max(0,t-0.013))
                    let n=cross(ds,dr)
                    let face=length_squared(n)>1e-9 ? normalize(n):normal
                    let p=m.start
                    let dark=1-0.581*smooth(0.844,0.953,t)
                    let bar=sin(t*30.419+z*7.91+0.656*cos(a*2.687))
                    let hue=dye(color,rgb(0xfabe59),cod ? 0:smooth(0.104,0.894,bar)*0.561)
                    m.add(v*0.001,face,hue*dark,291,a,t)
                    if j>0 && k>0 {
                        let b=p-UInt32(curves+1)
                        m.face(b-1,p-1,p,b)
                    }
                }
            }
        }
        func crest(_ u:Float)->V {
            V(0,station(u).y-1.282,z(u))
        }
        func belly(_ u:Float)->V {
            V(0,station(u).z+0.984,z(u))
        }
        if cod {
            fan(9,0,web,east,{crest(0.291+0.063*$0)},{t in
                let a=0.309+0.065*t
                let h:Float=15.2+9.413*sin(0.37+t*2.33)
                return V(0.393,station(a).y+h,z(a))
            })
            fan(64,0,web,east,{crest(0.369+0.591*$0)},{t in
                let u=0.402+0.591*t
                let blade:Float=4.22+12.483*pow(1-t,1.43)+1.984*sin(t*3.83)
                return V(0,station(u).y+blade+1.671*cos(t*14),z(u))
            })
            fan(71,0,web,east,{belly(0.378+0.581*$0)},{t in
                let u=0.395+0.587*t
                let reach:Float=4.322+5.03*pow(1-t,1.77)+1.193*sin(2.935*t)
                return V(0,station(u).z-reach,z(u))
            })
        } else {
            let spines:[Float]=[5.8,10.3,14.3,16.2,16.7,15.62,14.98,14.5,13.2,12.3,11.6,10.3,11.8]
            let leading:Float=0.335
            let interval:Float=0.0316
            fan(25,13,web,east,{t in
                let needle=t*24
                let u=leading+min(needle,12)*interval+max(0,needle-12)*0.0121
                return crest(u)
            },{t in
                let i=Int(round(t*24))
                if i<13 {
                    let base=crest(leading+Float(i)*interval)
                    let reach=spines[i]*sl*0.01
                    let angle=0.242+Float(i)*0.0436
                    return base+V(0,1.29+reach*cos(angle),-reach*sin(angle))
                }
                let j=Float(i-12)/12
                let r:Float=0.797+0.145*j+0.009*sin(j*Float.pi)
                return V(0.433,28.39+11.02*sin(0.24+3.36*j)-7.86*j,z(r))
            })
            fan(9,3,web,-east,{belly(0.691+0.157*$0)},{t in
                let u=0.738+0.179*t+0.031*sin(2.76*t)
                let l:Float=t<0.04 ? -27.41:(-34.3+13.65*t*t)
                return V(-0.363,l,z(u))
            })
        }
        let base=station(1)
        let mid=(base.y+base.z)*0.5
        let height=(base.y-base.z)*0.481
        fan(cod ? 23:16,0,web,east,{t in
            let a=t*2-1
            return V(0,mid+height*a,z(0.987-0.023*a*a))
        },{t in
            let a=t*2-1
            let f:Float=cod ? 1.116:1.204
            let reach=f-(cod ? 0.024:0.013)*a*a
            return V(0,mid+(cod ? 10.28:16.297)*a,z(reach))
        })
        for sign:Float in [-1,1] {
            let side=east*sign,r:Float=sign>0 ? 0:Float.pi
            let p:Float=cod ? 0.249:0.389
            let broad=rgb(cod ? 0x68433e:0x946642)
            fan(cod ? 23:17,0,broad,side,{t in
                let a:Float=cod ? 0.034:0.174
                return point(p+0.023*t,r+sign*(a-0.62*t))-side*1.11
            },{t in
                let z0:Float=cod ? 0.471:0.639
                let h:Float=cod ? 0.17:0.184
                let arc=z0+h*(0.16*sin(Float.pi*t)-t*t)
                let width:Float=cod ? 32.98:30.172
                let y:Float=cod ? (-1.2-33.91*t):(-4.2-23.691*t)
                return V(sign*(width+5.765*sin(2.99*t)),y,z(arc))
            })
            fan(cod ? 8:6,cod ? 0:1,broad,-side,{t in
                let u:Float=cod ? 0.173:0.405
                return point(u+0.034*t,r+sign*(-1.273+0.193*t))+up*0.812
            },{t in
                let u:Float=cod ? 0.235+0.097*t:0.521+0.105*t
                let v:Float=cod ? -61.22+29.438*t:-45.522+10.564*t
                return V(sign*(13.769+4.81*t),v,z(u))
            })
        }
    }
}

// MARK: Habitat

// This is a diorama of regional species in the model channel, not a
// bathymetric record. A morid would generally live in much deeper water.
enum Isoya {
    case rockfish,morid
    var taxon:String {self == .morid ? "Physiculus japonicus":"Sebastes nudus"}
    var flesh:Piece {self == .morid ? .chigodara:.murasoi}
    var web:Piece {self == .morid ? .moridFins:.isoFins}
    func visible(_ w:World)->Bool {
        guard w.setting.coastline,let j=w.community.taxa.firstIndex(where:{$0.name==taxon}),
              w.community.values.indices.contains(j) else {return false}
        return w.community.values[j]>=0.072
    }

    struct Drift {
        let center,x,y,z:V
        let angle,phase,tail,gill:Float
        let cod:Bool
        init(_ w:World,_ f:Float,_ species:Isoya) {
            func cycle(_ n:Int)->Float {(Float(w.tick % n)+f-1)*(tau/Float(n))}
            cod=species == .morid
            let p=BayFloor.isoya
            let current=cycle(cod ? 378:495)
            let beat=cycle(cod ? 117:105)
            let slow=cycle(cod ? 61:91)
            let ease=1-smooth(-0.426,0.542,cos(slow))
            let u=current+(cod ? 0.119:0.389)*sin(2*current)
            let track:Float=cod ? 1.874:0.813
            let height:Float=(cod ? -0.356:-0.409)+0.412*w.tide+0.022*cos(slow)+0.012*cos(u)
            let drift:Float=cod ? -0.016:0.066
            let pitch=drift+0.041*cos(slow)+0.024*cos(2*u)
            let turn=0.038*sin(beat)+0.021*sin(slow)
            angle=u+Float.pi*0.5+0.097*cos(beat)
            center=V(p.x,height,p.y)+dir(u)*track
            z=normalize(dir(angle)+up*pitch)
            let a=cross(up,z)
            x=normalize(a*cos(turn)+cross(z,a)*sin(turn))
            y=cross(z,x)
            phase=beat*(cod ? 11:8)
            tail=(cod ? 0.026:0.019)+(cod ? 0.036:0.054)*ease
            gill=sin(5*cycle(cod ? 53:49))
        }
        func world(_ p:V)->V {center+x*p.x+y*p.y+z*p.z}
        func views()->[Camera] {
            let flank=cod ? V(0,-0.007,-0.018):V(0,0.001,-0.011)
            let face=cod ? V(0.011,0.0053,0.0917):V(0.009,0.004,0.037)
            let offset:Float=cod ? 1.192:1.147
            return [
                Camera(center:world(flank),yaw:angle+offset,pitch:0.113,radius:cod ? 0.224:0.148),
                Camera(center:world(face),yaw:angle+0.974,pitch:0.137,radius:cod ? 0.069:0.066),
                Camera(center:world(flank),yaw:angle-1.713,pitch:-0.215,radius:cod ? 0.297:0.162)
            ]
        }
    }
    func place(_ m:Mesh,_ w:World,_ f:Float) {
        m.pose()
        let a=Drift(w,f,self)
        let size:Float=a.cod ? 0.284:0.181
        for piece in [flesh,web] {
            m.fit(piece,a.center,a.x,a.y,a.z,V(repeating:1),size:size,bounds:a.cod ? 0.209:0.133,
                  phase:a.phase,wind:a.tail,offset:a.gill,info:a.cod ? 0.2693:0.1412)
        }
    }
    func views(_ w:World,_ f:Float)->[Camera] {Drift(w,f,self).views()}
}
