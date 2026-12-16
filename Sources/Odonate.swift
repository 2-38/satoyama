import Foundation
import simd

// Two regional adults. The large darner is drawn at full scale in mm.
// The smaller damselfly has its own section and eyes, and is scaled once
// by the placement basis so that the folded wings and all feet match it.
struct Odonate {
    let s:PanelShop
    let damsel:Bool
    let black=rgb(0x171719),umber=rgb(0x533f2d)
    var blue:V {rgb(damsel ? 0x58bade:0x51c7dd)}
    var green:V {rgb(damsel ? 0x4e7785:0x70a950)}
    var vivid:V {rgb(damsel ? 0x96bccc:0x98c763)}
    var slate:V {rgb(damsel ? 0x141e28:0x34412d)}
    init(_ mesh:Mesh,_ level:Int,_ damsel:Bool) {
        s=PanelShop(mesh,level);self.damsel=damsel
    }
    private func tint(_ a:V,_ b:V,_ f:Float)->V {a+(b-a)*f}

    private func abdomen() {
        // Ten sclerites, each overlapping the intersegmental membrane.
        // The base of the darner is blue. On the damselfly only the two
        // terminal blue bands pick up strong sky colour.
        let z:[Float]=[5.19,8.82,13.87,21.4,28.64,35.72,42.8,49.2,54.22,57.95,60.1]
        let r:[Float]=damsel ? [1.84,1.79,1.32,0.92,0.875,0.932,0.983,1.101,1.31,1.28,1.14]:
                               [3.06,3.31,2.84,2.218,2.17,2.18,2.154,1.947,1.716,1.578,1.41]
        func y(_ z:Float)->Float {damsel ? 0.43-0.075*z+0.00274*z*z:0.81+0.035*z+0.0004*z*z}
        let n=s.steps(6,10,21,39)
        let pitch:Float=damsel ? 1.039:0.927
        for j in 0..<10 {
            let a=z[j],b=z[j+1],radius=r[j],end=r[j+1]
            let h=damsel ? 0.157*r[j]:0.276*r[j]
            let segments=s.steps(3,5,9,19)
            let knots=[P(a-h,0),P(a-0.17*h,radius*0.941),P(a+0.366*h,radius),
                       P(0.42*a+0.58*b,0.421*radius+0.554*end),
                       P(b-0.513*h,end),P(b-0.153*h,end*1.038),P(b+0.134*h,end*0.876),P(b+0.75*h,0)]
            let line=knots.map{F($0.x,$0.y,0,0)}
            let rows=(0...segments).map{PanelShop.interpolate(line,Float($0)/Float(segments))}
            s.shellMM(n,segments,slate,228,tint:{p,d in
                let u=sat((-p.z-a)/(b-a))
                let seam=smooth(0.788,0.977,u)+0.53*(1-smooth(0,0.088,u))
                let low=1-smooth(-0.6,-0.2,d.y)
                if damsel {
                    let light=j==7 || j==8 || j==9
                    var base=light ? blue:slate
                    let spot=smooth(0.049,0.416,u)*(1-smooth(0.491,0.744,u))
                    if j==8 || j==9 {base=tint(base,black,spot*smooth(0.519,0.845,d.y))}
                    if j<2 {base=tint(base,rgb(0x93b6cb),0.57*abs(d.x))}
                    return tint(base,black,sat(seam))*(1-0.41*low)
                }
                let saddle=smooth(0.93,1,abs(d.y))
                var back=tint(umber,black,saddle)
                let band=smooth(0.24,0.49,u)*(1-smooth(0.741,0.949,u))
                let amber=band*smooth(0.46,0.912,abs(d.x))
                if j<2 {
                    back=tint(blue,black,saddle*0.817)
                } else {
                    back=tint(back,rgb(0xb69270),amber*0.832)
                }
                return tint(back,black,sat(seam))*(1-0.375*low)
            }) {k,p in
                let b=rows[k]
                return V(b.y*p.x,y(b.x)-b.y*p.y*pitch,-b.x)
            }
        }
        let stop=y(60)
        for side:Float in [-1,1] {
            s.spindleMM([F(0,stop,-59.4,0),F(side*0.472,stop,-60.2,0.538),
                         F(side*0.726,stop+0.111,-62.3,0.411),F(side*0.56,stop+0.21,-63.04,0)],
                        black,228,flatten:0.571,n:s.steps(4,6,9,13))
        }
    }

    private func thorax() {
        let w:Float=damsel ? 2.631:4.487
        let n=s.steps(6,11,28,67)
        let main=damsel ? slate:green
        let body=[F(0,0.45,-7.79,0),F(0,0.639,-6.494,w*0.672),F(0,0.829,-3.45,w*0.983),
                  F(0,0.63,0,w),F(0,0.172,3,w*0.791),F(0,0.18,4.763,w*0.534),F(0,0.38,5.664,0)]
        s.spindleMM(body,main,228,flatten:1.144,n:n,per:s.steps(1,2,5,9)) {p,d in
            let u=p.z-0.594*p.y
            let dark=1-smooth(0.06,0.247,abs(u+2.196))
            let bright=smooth(-1.16,1.3,-p.y)
            var c=tint(main,vivid,0.747*bright)
            if damsel {c=tint(c,rgb(0x80a9c1),0.693*smooth(0.481,0.92,abs(d.x)))}
            c=tint(c,slate,0.421*dark)
            let ventral=1-smooth(0.128,0.721,abs(p.x)+0.034*p.z)
            return tint(c,black,0.372*ventral)
        }
        s.lobeMM(V(0,0.297,4.85),V(w*0.61,w*0.58,2.24),black,228,n:n)
        if s.level==0 {return}
        // Scuta, spiracles and the pair of anterior humeral sutures.
        let thickness:Float=damsel ? 0.179:0.259
        for side:Float in [-1,1] {
            let c=V(side*w*0.488,w*1.028,-1.6)
            s.lobeMM(c,V(w*0.366,w*0.351,4.26),damsel ? slate:green,228,n:n)
            for fore in [true,false] {
                let o=V(side*w*0.614,w*1.271,fore ? 0.696:-3.783)
                s.lobeMM(o,V(w*0.288,w*0.208,1.188),damsel ? slate:rgb(0x5e683b),228,axis:normalize(V(side,0.432,-0.031)),n:n)
            }
            let ridge=[F(w*0.61*side,-w*0.68,-6,0),F(w*0.911*side,-w*0.142,-3.82,thickness),
                       F(w*0.97*side,w*0.543,-1.28,thickness),F(w*0.7*side,w*0.85,0.572,0)]
            s.spindleMM(ridge,damsel ? blue:slate,228,n:s.steps(3,5,8,13))
            s.lobeMM(V(w*0.98*side,0.93,0.41),V(0.615,0.263,0.187),slate,228,axis:east*side,n:s.steps(3,5,9,17))
        }
    }

    // The darner's paired dorsal eye surfaces meet along a short
    // sagittal seam. A flat, cream labrum sits between their lower lobes.
    private func darnerHead() {
        let n=s.steps(8,19,43,94),span=max(5,n/2)
        let pale=rgb(0xe4ce96),lip=rgb(0x5e3825)
        let rim=rgb(0x29182a),mouth=V(0,0.382,11.646)
        s.lobeMM(V(0,1.4,8.025),V(4.49,4.207,3.16),rgb(0x263b1e),228,n:n)
        for side:Float in [-1,1] {
            s.shellMM(n,span,green,229,tint:{p,d in
                let t=sin(p.z*0.417+p.x*0.682)*0.243
                let a=smooth(0.627,4.945,p.y+t)
                let shade=self.tint(rgb(0xabc051),rgb(0x224641),a)
                let strip=self.tint(shade,rgb(0x102f4d),smooth(4.26,6.48,p.y+t)*0.486)
                let mask=0.619+0.381*smooth(0,0.323,abs(p.x))
                let cheek=0.758+0.242*smooth(-2.41,1.042,p.y)
                return strip*(mask*cheek)
            }) {j,polar in
                let a=Float(j)*Float.pi/Float(span)
                let t=sin(a)
                let y=2.475+4.885*polar.y*t
                let x=2.727+4.047*polar.x*t*side-1.062*smooth(2.931,7.598,y)
                let close=0.018+0.5*(x+sqrt(x*x+0.048))
                let z=8.124-4.381*cos(a)-0.061*y
                return V(side*close,y,z)
            }
        }
        s.shellMM(n,span,pale,228,tint:{p,d in
            let dy=p.y+0.073*p.x*p.x
            let row=smooth(1.453,1.768,dy)*(1-smooth(2.334,2.658,dy))
            let stain=0.158+0.281*smooth(0.956,1.79,abs(p.x))
            let base=self.tint(pale,rgb(0xc36e25),stain)
            let band=self.tint(base,rim,row*(1-smooth(2.494,3.04,abs(p.x))))
            let spot=P(abs(p.x),p.y+0.008*p.x)
            let f=min(length(spot-P(1.729,0.556)),length(spot-P(0.008,0.889)))
            let c=self.tint(band,lip,(1-smooth(0.062,0.382,f))*0.782)
            return self.tint(c,black,smooth(2.712,3.31,abs(p.x)))
        }) {j,p in
            let u=Float(j)*Float.pi/Float(span)
            func square(_ v:Float)->Float {v*(1.179-0.179*v*v)/pow(max(0.001,abs(v)),0.183)}
            let x=square(p.x)*3.216*sin(u)
            let y=square(p.y)*3.186*sin(u)
            let fold=y+0.075*x*x
            let lip:Float=0.211*(1-smooth(0.04,0.554,abs(fold-0.866)))
            let slope:Float=0.174*sin(fold*2.977+0.602)
            let z = -cos(u)*2.317+(slope-lip)*smooth(1.317,1.925,u)
            return mouth+V(x,y,z)
        }
        if s.level==0 {return}
        // Short facial setae grow out of the sides of the cheeks.
        if s.level>1 {
            var rng=RNG(seed:498193)
            for side:Float in [-1,1] {
                for _ in 0..<s.steps(0,0,19,94) {
                    let y=rng.r(-2.181,1.362)
                    let x=3.018-0.098*y*y
                    let z=rng.r(11.423,12.388)
                    let a=V(side*(x-0.331),y,z)
                    let b=V(side*(x+0.065),y-0.084,z+0.097)
                    let tip=b+V(side*rng.r(0.134,0.531),rng.r(-0.414,0.116),rng.r(0.013,0.426))
                    let width=rng.r(0.01,0.027)
                    s.spindleMM([F(a,0),F(b,width),F(b+(tip-b)*0.473,width*0.761),F(tip,0)],
                                rgb(0x998451),228,n:s.level==2 ? 3:5,per:1)
                }
            }
        }
        // Central ocellus and paired setose antennae.
        let spot=V(0,3.772,11.326)
        s.lobeMM(spot,V(1.588,0.803,1.044),rim,228,n:n/2)
        for i in -1...1 {
            let off=Float(i)
            s.lobeMM(spot+V(0.814*off,0.42,0.846-0.216*abs(off)),
                     V(repeating:0.283),rgb(0x211926),229,n:s.steps(4,6,10,18))
        }
        // Arched central fold, labial plate and lower jaw.
        let cream=rgb(0xead99b)
        s.lobeMM(V(0,-1.943,12.915),V(2.386,0.927,1.293),cream,228,n:n/2) {p,d in
            let s=1-smooth(0.012,0.231,abs(p.y+1.993-0.032*p.x*p.x))
            return self.tint(cream,lip,s)
        }
        for row in 0...1 {
            var curve=[F]()
            for j in 0...16 {
                let u=Float(j)/8-1
                let y:Float=row==0 ? 1.168:-2.62
                let z:Float=row==0 ? 13.727:13.352
                let r:Float=row==0 ? 0.074:0.163
                curve.append(F(u*2.719,y+u*u*(row==0 ? -0.45:0.593),z-0.90*u*u,r))
            }
            s.spindleMM(curve,row==0 ? lip:rim,228,n:s.steps(3,5,8,15),per:1)
        }
        for side:Float in [-1,1] {
            let origin=V(1.113*side,3.982,11.676)
            let lift=V(side*0.616,0.453,0.49)
            let end=origin+V(1.676*side,0.865,1.417)
            let base=origin-lift*0.62
            s.spindleMM([F(base,0),F(origin,0.111),F(origin+lift*0.397,0.084),F(origin+lift,0.062),
                         F(end-lift*0.396,0.044),F(end,0)],black,228,n:s.steps(3,5,7,12))
            let hinge=V(2.325*side,-1.734,12.183)
            let tip=V(0.581*side,-3.046,13.336)
            s.spindleMM([F(hinge-up,0),F(hinge,0.834),F(hinge+V(-0.565*side,-0.685,0.639),0.618),
                         F(tip+V(side*0.71,0,0),0.342),F(tip,0)],lip,228,n:s.steps(4,6,11,17))
        }
    }

    private func damselHead() {
        let head:V=V(0,0.302,7.573)
        let c=rgb(0x121619)
        let crown=V(3.781,2.213,3.153)
        let n=s.steps(7,14,33,68)
        s.lobeMM(head,crown,c,228,n:n) {p,d in
            let stripe=smooth(0.81,0.97,d.z)
            let cheek=smooth(0,0.53,-d.y)
            let tint=damsel ? rgb(0x84b1c4):rgb(0xccde6b)
            return self.tint(c,tint,max(cheek,stripe))
        }
        for side:Float in [-1,1] {
            let at:V=V(3.775*side,0.582,7.66)
            let size=V(2.173,2.296,2.68)
            s.lobeMM(at,size,c,229,axis:normalize(V(side*0.349,0.324,0.98)),n:n) {p,d in
                let dark=rgb(0x11171f)
                let light=rgb(0x476658)
                let iris=smooth(-0.37,0.574,-d.y)
                let rim=0.78+0.22*(1-smooth(-0.291,0.225,d.y))
                return tint(dark,light,iris)*rim
            }
        }
        if s.level==0 {return}
        // Clypeus and labrum, two scapes with tapering flagella. The
        // ocelli sit between the large lateral compound eyes.
        let muzzle=V(0,-0.412,9.686)
        let r:Float=1.574
        s.lobeMM(muzzle,V(1.26*r,0.79*r,0.589*r),black,228,n:n)
        s.lobeMM(muzzle+up*(0.225*r)+south*0.123,V(1.11*r,0.425*r,0.541*r),rgb(0x82b0c6),228,n:n)
        s.lobeMM(muzzle-up*(0.53*r),V(0.889*r,0.423*r,0.42*r),slate,228,n:n)
        for k in -1...1 {
            let p=V(0.815*Float(k),0.954*crown.y-0.163*abs(Float(k)),crown.z*0.37)
            s.lobeMM(head+p,V(repeating:0.311),black,229,n:s.steps(4,6,10,18))
        }
        for side:Float in [-1,1] {
            let start=V(side*1.49,crown.y*0.498,crown.z*0.741)+head
            let end=start+V(1.31*side,2.03,1.92)
            let root=start-V(side*0.506,0.913,0.956)
            let elbow=start+V(0.812*side,0.951,0.668)
            s.spindleMM([F(root,0),F(start,0.161),F(elbow,0.113),F((end+elbow)*0.5,0.068),F(end,0)],
                        umber,228,n:s.steps(4,5,8,13))
        }
    }
    private func legs() {
        let n=s.steps(4,6,9,15)
        func chain(_ a:V,_ b:V,_ width:Float,_ r:Float) {
            let p=[F(a-(b-a)*0.079,0),F(a,width),F((a+b)*0.5,0.48*(width+r)),F(b,r),F(b+(b-a)*0.079,0)]
            s.spindleMM(p,damsel ? rgb(0x241923):rgb(0x502419),228,n:n,per:s.steps(1,1,2,4))
        }
        for side:Float in [-1,1] {
            for j in 0..<3 {
                let k=Float(j)
                let start=V((damsel ? 1.43:2.116)*side,damsel ? -1.317:-1.968,2.476-k*3.11)
                let knee:V,foot:V,claw:V
                if damsel {
                    knee=V(side*(3.9+k*0.92),-1.413,2.464-k*4.776)
                    foot=V(side*(2.449+k*0.247),-6.792,6.989-k*7.097)
                    claw=foot+V(-1.03*side,-0.155,1.542-k*1.335)
                } else {
                    knee=V((4.756-0.229*k)*side,-5.477-0.264*k,0.178-k*4.851)
                    foot=V((3.34-0.803*k)*side,-5.186-0.684*k,5.24-k*5.365)
                    claw=foot+V(-1.194*side,j==0 ? 2.858:1.124,1.57)
                }
                let width:Float=damsel ? 0.219:0.391
                chain(start,knee,width,width*0.844)
                chain(knee,foot,width*0.746,width*0.579)
                if s.level==0 {continue}
                s.lobeMM(knee,V(repeating:width*1.031),umber,228,n:n)
                chain(foot,claw,width*0.641,width*0.378)
                if s.level>1 {
                    let teeth=s.steps(0,0,4,11)
                    let through=normalize(foot-knee)
                    let outside=normalize(cross(through,east*side))
                    for i in 1...teeth {
                        let link=knee+(foot-knee)*(Float(i)/Float(teeth+2))
                        let len:Float=i%3==0 ? 0.728:0.473
                        let tip=link+outside*(i%2==0 ? len:-len)+through*0.215
                        s.spindleMM([F(link,0),F(link+(tip-link)*0.28,0.052),F(tip,0)],
                                    black,228,n:s.level==2 ? 4:7,per:2)
                    }
                }
            }
        }
    }
    func build() {
        abdomen()
        thorax()
        legs()
        if damsel {damselHead()} else {darnerHead()}
    }
}

// Local x runs outboard and -z goes from costa to trailing margin.
// The two pairs have different chord profiles. Veins, stigma and film
// all sample the same cambered sheet to stay together in flight.
struct LaceWing {
    let s:PanelShop,fore:Bool,damsel:Bool
    private let stations:[F]
    let span:Float
    init(_ mesh:Mesh,_ level:Int,_ small:Bool,_ front:Bool) {
        s=PanelShop(mesh,level)
        fore=front;damsel=small
        if small {
            span=front ? 50.41:48.89
            stations=[F(0,0,0.219,0),F(0.098,0.256,1.417,0.504),F(0.24,0.573,3.141,0.89),
                      F(0.42,0.951,5.384,1.187),F(0.638,1.93,7.716,1.187),
                      F(0.8,2.783,8.837,0.947),F(0.913,2.84,7.697,0.434),
                      F(0.98,1.35,4.137,0.31),F(1,-0.31,0.143,0.087)]
        } else if front {
            span=53.672
            stations=[F(0,0,0.34,0),F(0.096,1.314,4.185,0.472),F(0.261,2.84,7.673,1.158),
                      F(0.475,3.732,8.974,1.349),F(0.618,3.274,9.677,1.534),
                      F(0.786,2.541,10.18,1.673),F(0.911,1.124,9.041,1.705),
                      F(0.975,-0.22,5.436,1.646),F(1,-1.99,0.113,1.571)]
        } else {
            span=51.889
            stations=[F(0,0,0.373,0),F(0.086,0.137,9.473,0.33),F(0.173,-0.525,13.633,0.976),
                      F(0.346,-1.337,14.566,1.352),F(0.513,-1.975,13.351,1.504),
                      F(0.703,-2.611,12.46,1.267),F(0.866,-3.455,11.946,0.771),
                      F(0.955,-4.172,8.24,0.251),F(1,-7.668,0.112,-0.421)]
        }
    }

    func position(_ u:Float,_ v:Float)->V {
        let j=PanelShop.interpolate(stations,u)
        let camber=sin(v*Float.pi)*0.068
        let ridge=sin(v*29.08+u*2.496)*0.0091
        let sweep=0.01*(1-2*u)*(v-0.4)
        let y=j.w+(camber+ridge+sweep)*j.z
        return V(span*j.x,y,j.y-v*j.z)
    }
    func membrane() {
        let along=s.steps(9,19,49,119),across=s.steps(2,5,14,43)
        let count=UInt32(across+1)
        for i in 0...along {
            let u=Float(i)/Float(along)
            for j in 0...across {
                let v=Float(j)/Float(across)
                let k=s.m.start
                let p=position(u,v)
                let a=position(u+0.002,v)-position(u-0.002,v)
                let b=position(u,v+0.006)-position(u,v-0.006)
                let n=normalize(cross(a,b))
                let c=rgb(damsel ? 0x6892ba:0xcda253)
                s.m.add(p*0.001,n,c,231,u,v)
                if i<along && j<across {
                    s.m.face(k,k+count,k+count+1,k+1)
                }
            }
        }
    }

    func veins() {
        let dark=rgb(0x2d2418),ochre=rgb(0x805637)
        let count=s.steps(11,26,56,112)
        let r:Float=s.level==0 ? 0.173:s.level==1 ? 0.096:s.level==2 ? 0.06:0.047
        let n=s.steps(3,4,6,9)
        func lane(_ i:Int,_ u:Float)->Float {
            let broad=smooth(0.19,0.734,u)
            switch i {
            case 0:return 0
            case 1:return 0.146+0.027*cos(u*4.867)
            case 2:return 0.262-0.076*sin(u*Float.pi)
            case 3:return 0.413-0.087*sin(u*Float.pi)
            case 4:return 0.526+0.082*sin(u*7.781)
            case 5:return 0.626+0.091*sin(u*6.533)
            case 6:return 0.854-0.088*broad
            default:return 1
            }
        }
        func line(_ a:Float,_ b:Float,_ f:(Float)->Float,_ w:Float,_ tint:V,_ sides:Int) {
            let steps=max(3,Int(Float(count)*(b-a)))
            var path=[F]()
            for k in 0...steps {
                let u=a+(b-a)*Float(k)/Float(steps)
                let p=position(u,f(u))
                path.append(F(p,w*(1.099-0.291*u)))
            }
            s.spindleMM(path,tint,230,n:sides,per:1)
        }
        // The radial vein branches at the nodus; a darker costal
        // stigma occupies the last group of closed cells before the tip.
        for i in 0...7 where i==0 || i==7 || s.level>=2 || (s.level==1 && (i==2 || i==4)) {
            let a:Float=i==2 ? 0.437:0
            let w=r*(i==0 ? 1.54:i==7 ? 0.802:1.106)
            line(a,1,{t in
                let delta:Float=i==2 ? -0.055*(1-smooth(0.437,0.571,t)):0
                return max(0,lane(i,t)+delta)
            },w,i==0 || i==3 ? dark:ochre,n)
        }
        if s.level==0 {return}
        let loc:Float=damsel ? 0.757:0.734
        let d:Float=damsel ? 0.017:0.037
        let a=position(loc-d,0.074),b=position(loc+d,0.082)
        let mid=(a+b)*0.5
        let axis=normalize(b-a)
        s.lobeMM(mid,V(damsel ? 0.535:0.647,0.119,length(b-a)*0.64),
                 rgb(damsel ? 0x342431:0x6e4b2c),230,axis:axis,n:s.steps(5,7,11,23))
        if s.level<2 {return}

        var rng=RNG(seed:damsel ? 35419:fore ? 712813:251193)
        // Separate cells taper at both ends. Cross-veins are thinner
        // than the main load-bearing ribs. Fork the widest cells.
        for i in 0..<7 {
            let num=(damsel ? 22:fore ? 31:36)+(i==0 ? 9:0)
            let skip=s.level==2 ? 2:1
            for j in 1..<num {
                let u=(Float(j)+rng.r(-0.277,0.277))/Float(num)
                let slope=rng.r(-0.014,0.019)+(i>1 ? 0.01:0)
                if i==0 && abs(u-loc)<d {continue}
                if i==1 && u<0.447 {continue}
                guard j%skip==0 else {continue}
                let lo=i==2 && u<0.447 ? 1:i
                let p=position(u,lane(lo,u)),high=u+slope
                let q=position(high,lane(i+1,high))
                let wobble=rng.r(-0.0027,0.0027)
                let width=r*(i==0 ? 0.767:0.502)
                let left=P(u,lane(lo,u)),right=P(high,lane(i+1,high))
                let node=(left+right)*0.5+P(wobble,0)
                func link(_ a:P,_ b:P,_ c:P,_ small:Bool) {
                    let steps=small || s.level==2 ? 4:10
                    var path=[F]()
                    for k in 0...steps {
                        let t=Float(k)/Float(steps)
                        let loc=(t<0.5 ? a+(b-a)*(t*2):b+(c-b)*(t*2-1))
                        let p=position(loc.x,loc.y)
                        path.append(F(p,width*(small ? 0.829:1)))
                    }
                    s.spindleMM(path,small ? dark:ochre,230,n:s.level==2 ? 3:5,per:1)
                }
                link(left,node,right,false)
                if s.level==3 && i>=3 && j+1<num && length(q-p)>1.811 {
                    let v=u+0.84/Float(num),end=P(v,lane(lo,v))
                    link(node,(node+end)*0.5,end,true)
                }
            }
        }
    }
}

// A narrow blade arches over the channel. The six tarsi of the resting
// adult and the point of zero curvature share an origin in this frame.
struct DragonReed {
    static let base=V(stream(13.47)-1.385,0.328,13.47)
    static let yaw:Float=1.499
    static func blade(_ m:Mesh,_ level:Int) {
        let s=PanelShop(m,level)
        let length=s.steps(13,28,72,149),across=s.steps(2,5,9,26)
        let count=UInt32(across+1)
        let line=[F(-163,-608,20,0),F(-168,-354,18,1.12),
                  F(-144,-133,16,2.27),F(-101,-49,14,4.24),F(-50,-7.4,11.24,1.05),
                  F(-15,0,9.132,0.15),F(0,0,7.63,0),F(13,0,5.09,0.13),
                  F(29,-2.544,2.936,0.246),F(46,-7.83,0.045,0)]
        func at(_ t:Float,_ u:Float)->V {
            let p=PanelShop.interpolate(line,t)
            let a=PanelShop.interpolate(line,t-0.0007),b=PanelShop.interpolate(line,t+0.0007)
            let y:Float=smooth(6.83,13.73,abs(p.x))*p.y
            let lift=max(0,p.w)*abs(u)+0.061*sin(13.1*u)*u*u
            let pos=V(u*p.z,y,p.x)
            let n=normalize(V(0,b.x-a.x,a.y-b.y))
            return pos+n*lift
        }
        for i in 0...length {
            let t=Float(i)/Float(length)
            for j in 0...across {
                let u=Float(j)*2/Float(across)-1
                let p=at(t,u)
                let a=at(t+0.0005,u)-at(t-0.0005,u)
                let b=at(t,u+0.001)-at(t,u-0.001)
                let n=normalize(cross(a,b))
                let tint=rgb(0x72993c)*(0.768+0.232*smooth(0.32,0.701,t))
                let k=m.start
                m.add(p*0.001,n,tint,232,p.x,p.y*0.7+p.z)
                if i<length && j<across {m.face(k,k+count,k+count+1,k+1)}
            }
        }
    }
}

// MARK: Habitat

enum Dragon:CaseIterable {
    case darner,damsel
    var taxon:String {self == .darner ? "Anax parthenope":"Paracercion calamorum"}
    var size:Float {self == .darner ? 1:0.435}
    var piece:Piece {self == .darner ? .darner:.damsel}
    func pair(_ fore:Bool)->(Piece,Piece) {
        switch (self,fore) {
        case (.darner,true):return (.darnerFront,.darnerPane)
        case (.darner,false):return (.darnerBack,.darnerFan)
        case (.damsel,true):return (.damselFront,.damselPane)
        case (.damsel,false):return (.damselBack,.damselFan)
        }
    }
    func visible(_ w:World)->Bool {
        guard !w.rain,w.hour>=6,w.hour<=18,
              let j=w.community.taxa.firstIndex(where:{$0.name==taxon}),
              w.community.values.indices.contains(j) else {return false}
        return w.community.values[j]>=0.072
    }
    func phase(_ w:World,_ fraction:Float)->Float {
        // Reduce long-running clocks in ticks before converting to Float.
        (Float(w.tick%120)+fraction-1)*(tau/120)
    }
    func rest(_ a:Float)->(V,Float) {
        if self == .damsel {
            return (DragonReed.base+up*(0.007123*size),DragonReed.yaw)
        }
        let z=10.457+0.281*sin(2*a)+0.033*cos(9*a)
        let x=stream(z)+0.195*cos(2*a)+0.047*cos(7*a)
        let y=0.315+0.023*sin(7*a)+0.047*sin(2*a)
        return (V(x,y,z),-0.647+0.396*sin(3*a)+0.118*sin(7*a))
    }
    func basis(_ fore:Bool,_ a:Float,_ side:Float)->(V,V,V,V) {
        let width:Float=self == .darner ? 4.487:2.631
        let root=V(side*width*0.614,width*1.271,fore ? 0.696:-3.783)
        let dx:V,dy:V,dz:V
        if self == .darner {
            // The pairs sweep different arcs. A forward stroke changes
            // the angle of attack as well as the height of the tip.
            let beat=279*a+(fore ? 0:2.23)+0.314*sin(6*a)
            let sweep:Float=(fore ? 0.039:-0.081)+0.006*cos(beat)
            let arc:Float=(fore ? 0.066:-0.026)+sin(beat)*(0.282+0.107*sin(3*a))
            let roll=0.111*cos(beat)-0.032
            dx=normalize(V(side*cos(arc),sin(arc),sweep))
            let axis=normalize(cross(south,dx))*side
            let chord=cross(dx,axis)*side
            dz=chord*cos(roll)+axis*sin(roll)
            dy=axis*cos(roll)-chord*sin(roll)
        } else {
            // Both pairs lie along the abdomen on a resting damselfly.
            let fold=0.126+0.024*sin(3*a)
            dx=normalize(V((fore ? 0.097:0.041)*side,fold+(fore ? 0.015:0),-1))
            let chord=V(-0.62*side,0.829,0)
            dz=normalize(chord-dx*dot(chord,dx))
            dy=normalize(cross(dz,dx))*side
        }
        return (root*(size*0.001),dx*size,dy*size,dz*size)
    }
    func place(_ m:Mesh,_ w:World,_ fraction:Float,_ active:Bool) {
        let white=V(repeating:1)
        if self == .damsel {
            m.pose(DragonReed.base,DragonReed.yaw)
            m.fit(.dragonReed,.zero,east,up,south,white,size:0.074,bounds:0.657,
                  phase:active && !w.rain && w.hour>=6 && w.hour<=18 ? 1:0)
        }
        if !active || w.rain || w.hour<6 || w.hour>18 {return}
        let t=phase(w,fraction)
        let (p,yaw)=rest(t)
        m.pose(p,yaw)
        m.fit(piece,.zero,east*size,up*size,south*size,white,size:0.075*size,bounds:0.067*size)
        for fore in [true,false] {
            let (rib,skin)=pair(fore)
            for side:Float in [-1,1] {
                let (hinge,x,y,z)=basis(fore,t,side)
                for kind in [rib,skin] {
                    m.fit(kind,hinge,x,y,z,white,size:0.055*size,bounds:0.058*size)
                }
            }
        }
    }

    func views(_ w:World,_ fraction:Float)->[Camera] {
        let (p,yaw)=rest(phase(w,fraction))
        let ahead=dir(yaw)
        let center=p+(up*0.001-ahead*0.024)*size
        if self == .darner {
            return [Camera(center:center,yaw:yaw+0.78,pitch:0.395,radius:0.126),
                    Camera(center:p+up*0.0015+ahead*0.006,yaw:yaw-0.272,pitch:0.161,radius:0.038),
                    Camera(center:center,yaw:yaw-0.223,pitch:1.219,radius:0.137)]
        }
        return [Camera(center:center,yaw:yaw-1.344,pitch:0.228,radius:0.035),
                Camera(center:p+up*0.00047+ahead*0.0023,yaw:yaw-0.76,pitch:0.152,radius:0.0158),
                Camera(center:center,yaw:yaw+1.431,pitch:0.432,radius:0.042)]
    }
}
