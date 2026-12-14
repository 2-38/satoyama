import simd
import Foundation

extension FieldBird {
    var breast:V {
        switch self {
        case .duck:return rgb(0xc6ac89)
        case .whiteEye:return rgb(0xe8e1b5)
        case .tit:return rgb(0xd7c4a0)
        case .swallow:return rgb(0xf0dfce)
        default:return rgb(0xf0eee5)
        }
    }
    var mantle:V {
        switch self {
        case .duck:return rgb(0x584034)
        case .whiteEye:return rgb(0x88902d)
        case .tit:return rgb(0x555e67)
        case .swallow:return rgb(0x1b354d)
        case .whiteWagtail:return rgb(0x6f757c)
        case .blackWagtail:return rgb(0x26272c)
        case .sparrow:return rgb(0x7c5035)
        }
    }
    var bib:V { self == .whiteEye ? rgb(0xd9c933):self == .swallow ? rgb(0x9c492e):rgb(0x242426) }

    func feathers(_ p:V,_ y:Float)->V {
        let x=abs(p.x),z=p.z
        let mask:Float=self == .duck ? 0.08:wagtail ? -0.12:0
        let f=smooth(mask-0.23,mask+0.28,y)
        var c=avianMix(breast,mantle,f)
        switch self {
        case .whiteEye:
            c=avianMix(c,rgb(0xba9967),smooth(-0.81,-0.38,y)*(1-f)*smooth(-0.25,-0.12,z))
            c=avianMix(c,bib,smooth(0.16,0.37,z)*(1-smooth(-0.07,0.46,y)))
        case .swallow:
            c=avianMix(c,rgb(0x191f2b),smooth(0.097,0.148,z)*(1-smooth(0.21,0.26,z)))
            c=avianMix(c,bib,smooth(0.24,0.36,z))
        case .tit,.whiteWagtail,.blackWagtail:
            let throat=z-abs(x)*(wagtail ? 0.53:0.28)
            let band=smooth(wagtail ? 0.156:0.212,wagtail ? 0.194:0.263,throat)
            c=avianMix(c,bib,band*(1-smooth(0.18,0.79,y)))
        case .duck:
            let cheek=smooth(0.19,0.4,z)*smooth(-0.8,-0.2,y)
            c=avianMix(c,rgb(0xd2b993),cheek)
        default:break
        }
        return c
    }
    func headColor(_ p:V)->V {
        let milk=rgb(0xf7f4e4),black=rgb(0x171a1c)
        let x=abs(p.x),y=p.y,z=p.z
        let eye=y-0.04-0.117*z
        let eyeStripe=1-smooth(0.077,0.153,abs(eye))
        let brow=smooth(0.111,0.224,eye)*(1-smooth(0.29,0.44,eye))
        switch self {
        case .duck:
            var c=avianMix(rgb(0xc5ae8a),rgb(0x483429),smooth(0.29,0.52,y+0.035*z))
            c=avianMix(c,rgb(0xeae0c5),max(brow,smooth(0.07,-0.78,y)*smooth(-0.35,0.38,z)))
            c=avianMix(c,rgb(0x342723),eyeStripe*smooth(0.16,0.47,x))
            let stripe=abs(eye+0.486+0.106*z)
            return avianMix(c,rgb(0x91785a),(1-smooth(0.021,0.121,stripe))*smooth(-0.46,0.44,z)*smooth(0.26,0.631,x))
        case .tit:
            let mask=length(P((z+0.108)/0.792,(y+0.302-0.156*z)/0.356))
            var c=avianMix(black,milk,1-smooth(0.77,1.07,mask))
            c=avianMix(c,milk,smooth(-0.76,-0.974,z)*smooth(0.65,0.07,x))
            return c
        case .whiteEye:
            var c=avianMix(mantle,rgb(0xabb527),smooth(-0.3,0.65,z))
            c=avianMix(c,bib,smooth(-0.18,-0.51,y)*smooth(-0.46,0.05,z))
            c=avianMix(c,rgb(0x384121),smooth(0.82,0.32,length(P((z-0.47)*0.69,y*1.73))))
            let ring=length(P(z-0.286,(y-0.115)*1.08))
            c=avianMix(c,milk,smooth(0.365,0.29,ring)*smooth(0.28,0.57,x))
            return c
        case .swallow:
            let ruff=smooth(0.14,0.58,z)*smooth(-0.032,-0.37,y)
            let blaze=smooth(0.33,0.67,z)*smooth(0.11,0.43,y)
            return avianMix(mantle,bib,max(ruff,blaze))
        case .whiteWagtail:
            var c=avianMix(black,milk,smooth(-0.69,-0.28,z)*smooth(0.51,0.27,y-0.35*z))
            c=avianMix(c,black,smooth(-0.42,-0.72,y))
            return avianMix(c,black,eyeStripe)
        case .blackWagtail:
            return avianMix(black,milk,max(brow*smooth(-0.81,-0.095,z),smooth(0.73,0.913,z)*smooth(0.03,0.28,y)))
        default:return mantle
        }
    }
}

extension Mesh {
    func fieldCover(_ b:FieldBird,_ level:Int,_ t:Float,_ h:Float,_ trunk:Float,
                    _ head:Float,_ drop:Float,_ hf:AvianFrame,_ neck:AvianNeckPose,
                    _ bill:Float,_ dip:Float) {
        let duck=b == .duck,swift=b == .swallow,tit=b == .tit
        let origin=up*drop
        let frame=AvianFrame(origin:origin,right:east,up:up,forward:south)
        let r=h/trunk
        let rump:Float=duck ? 0.079:swift ? 0.014:-0.046
        let bow:Float=duck ? 0.012:swift ? 0.043:b.wagtail ? 0.119:0.15
        let contour=FeatherSection(rings:[
            F(-0.45,rump,0,0),F(-0.38,rump,0.43*r,0.34*r),F(-0.28,rump*0.53,0.75*r,0.64*r),
            F(-0.117,0,0.931*r,r*0.938),F(0.087,0,r,1.026*r),
            F(0.206,bow*0.23,r*0.895,1.02*r),F(0.304,bow*0.45,0.766*r,0.899*r),
            F(0.381,bow*0.64,0.527*r,0.649*r),F(0.42,bow,0.24*r,0.39*r),
            F(0.426,bow+0.01,0,0)])
        let first=i.count
        featherBody(contour,frame,trunk,level,duck ? 100:98) { p,y,t in b.feathers(p,y) }
        // The arched throat joins the back to the articulated head,
        // varying in both width and colour along the S-shaped spine.
        if duck {
            let rings=neck.rings
            let count=[9,22,43][level]
            for j in rings.indices {
                let (pos,rx,ry)=rings[j]
                let tangent=rings[min(rings.count-1,j+1)].0-rings[max(0,j-1)].0
                let f=AvianFrame.look(origin:pos,forward:tangent,upHint:-south)
                let u=Float(j)/Float(rings.count-1)
                for k in 0...count {
                    let t=Float(k)/Float(count)
                    let a=tau*t
                    let radial=f.right*sin(a)-f.up*cos(a)
                    let q=pos+f.right*(rx*sin(a))-f.up*(ry*cos(a))
                    let lateral=dot(radial,south)
                    let c=avianMix(rgb(0x63503c),rgb(0xd4bc98),smooth(-0.88,-0.04,lateral))
                    let m=self.start
                    add(q,radial,c,101,t,0.64*u)
                    if j>0 && k>0 {
                        let n=UInt32(count+1)
                        face(m-n-1,m-n,m,m-1)
                    }
                }
            }
        }
        let crown:Float=tit ? 1.065:duck ? 0.835:0.978
        let cheek:Float=duck ? 0.752:0.951
        let headShape=FeatherSection(rings:[
            F(-1.19,0.04,0,0),F(-1.02,0.056,0.44*cheek,crown*0.49),
            F(-0.76,0.085,0.749*cheek,crown*0.822),F(-0.36,0.055,0.96*cheek,crown*0.973),
            F(0.017,0.026,cheek,crown),F(0.279,0.012,cheek*0.95,crown*0.955),
            F(0.529,-0.026,cheek*0.81,0.81*crown),F(0.72,-0.08,cheek*0.56,crown*0.607),
            F(0.897,-0.117,cheek*0.298,crown*0.324),F(0.972,-0.149,0,0)])
        featherBody(headShape,hf,head,level,99) { p,_,_ in b.headColor(p) }
        pelt(first,"down",b.form.lengthMM*0.00124)
        if tit && level>0 {
            for j in 0..<13 {
                let x=Float(j-6)/6
                let a=hf.point(V(x*0.431,0.78,0.029)*head)
                let tip=hf.point(V(x*0.27,1.24-0.153*abs(x)+0.052*sin(x*18),-0.7-0.121*x)*head)
                quill(a,tip,hf.right*head*0.097,hf.up*head*0.06,hf.up,rgb(0x171a1e),rgb(0x494d52),0.032,level,x)
            }
        }
        for s:Float in [-1,1] {
            let pupil=hf.point(V(s*cheek*(duck ? 0.927:0.922),0.115,0.286)*head)
            let normal=hf.dir(V(s,0.121,0.27))
            let radius=head*(duck ? 0.111:0.174)
            let iris=rgb(b == .whiteEye ? 0x968252:duck ? 0x604134:0x543a28)
            if level>0 {
                birdEye(pupil,normal,hf.up,radius,iris,b == .whiteEye ? rgb(0xf7f6e6):rgb(0x382d27))
            } else {oval(pupil,V(repeating:radius),rgb(0x14110f),22,6)}
        }
        let form=b.form
        let tip=V(0,-head*((duck ? 0.477:0.195)+dip*0.7),head*0.92+bill)
        let lower=duck ? rgb(0x564539):rgb(0x44362c)
        let nail=duck ? rgb(0xf2b827):nil
        birdBill(hf,V(0,-head*0.127,head*0.672),tip,form.billWidthMM*0.0005,
                 form.billDepthMM*0.0005,rgb(0x272629),lower,level,duck,nail,duck ? 0.0022:0)
    }

    func foldedCoverts(_ b:FieldBird,_ h:Float,_ trunk:Float,_ drop:Float,_ s:Float,_ hop:Float,_ level:Int) {
        let duck=b == .duck,tit=b == .tit,olive=b == .whiteEye
        let normal=east*s
        let body=up*drop
        let warm=rgb(0xc1a780),shaft=rgb(0x262423),white=rgb(0xefeee4)
        let flight=olive ? rgb(0x53542b):duck ? rgb(0x352922):rgb(0x262a31)
        let tint=duck ? warm:olive ? rgb(0x9c9f49):rgb(0xbfc2bc)
        let height:Float=duck ? 0.77:0.84
        // The scapulars wrap around the shoulder rather than clipping
        // through the side when it lifts during a hop.
        func cover(_ y:Float,_ z:Float,_ raise:Float)->V {
            let rear=smooth(-0.041,-0.542,z)
            let taper=smooth(0.018,0.31,z)
            let edge=1-0.36*rear-0.31*taper
            let top=y*height+rear*0.083+0.18
            let side=1.126-0.44*(top*top)-0.136*smooth(-0.17,-0.66,y)
            let width=side*edge+raise+hop*0.20*rear
            let high=top*(1-0.53*rear)+0.08*rear+0.139*hop*rear
            return body+normal*width*h+up*high*h+south*(trunk*z)
        }
        let layers=level==0 ? 1:duck ? 5:4
        for row in 0..<layers {
            let n=level==0 ? 4:(row==0 ? 11:duck ? 12:9)
            for j in 0..<n {
                let u=Float(j)/Float(n-1)
                let seed=Float(1+row*13+j)*1.513
                let y=1.04-u*1.66+0.041*sin(seed*15.7)
                let speculum=duck && u>0.47 && u<0.89 && row==1
                let bar=b.wagtail && row==1 || tit && (row==1 || row==2)
                let a:Float,bz:Float
                if row==0 {
                    a=0.022-0.13*u
                    bz = (duck ? -0.496:tit ? -0.627:-0.554)+0.232*u
                } else {
                    let r=Float(row-1)/Float(layers-1)
                    a=0.125+0.16*r-0.129*u
                    bz = -0.312+0.539*r+0.142*u
                }
                let leading=cover(y+0.23,a,-0.111)
                let trailing=cover(y-0.13,bz+0.032*cos(seed*9.21),0.018+0.016*Float(row))
                let slope=avianSafeNorm(normal+up*(0.82*y+0.17))
                let crossAxis=avianSafeNorm(cross(trailing-leading,slope))*s
                let width=h*(row==0 ? 0.225:0.214)*(level==0 ? 1.89:1)
                let dark=avianMix(flight,b.mantle,0.67*u)
                var color=row==0 ? flight:dark
                var rim=tint,band:Float=bar ? (tit ? 0.87:0.63):0.065
                if speculum {color=rgb(0x214969);rim=rgb(0x9bc1c8);band=0.12}
                if duck && row>1 {color=avianMix(shaft,b.mantle,0.89);band=0.64}
                if duck && row==1 && (j==4 || j==5) {color=white;rim=white}
                if b.wagtail && row==1 {color=avianMix(flight,white,smooth(0.17,0.51,u)*0.74);rim=white}
                if bar {rim=white}
                let arc=slope*h*(row==0 ? 0.109:0.178)
                quill(leading,trailing,crossAxis*width,arc,slope,color,rim,band,level,seed,row==0 ? 0.4:1)
            }
        }
    }

    func tailCoverts(_ b:FieldBird,_ h:Float,_ root:V,_ tail:Float,_ pitch:Float,
                      _ spread:Float,_ level:Int) {
        let back=V(0,sin(pitch),-cos(pitch))
        let top=V(0,cos(pitch),sin(pitch))
        let duck=b == .duck,swift=b == .swallow
        let n=level==0 ? 3:6
        let width:Float=swift ? 0.95:duck ? 0.73:0.64
        let start=root+up*(h*(duck ? 0.214:swift ? 0:-0.197))
        for s:Float in [-1,1] {
            for j in 0..<n {
                let t=(Float(j)+0.18)/(Float(n)-0.82)
                let from=start+east*(s*h*0.39*t)+up*h*0.088*(1-t)
                let extensionFactor=swift ? 0.46+0.54*pow(t,4):1-0.13*smooth(0.08,1,t)
                let dist=j==0 && !swift ? tail:tail*extensionFactor
                let end=start+east*(s*t*h*width*(1+spread))+back*dist-up*(t*h*0.07)
                let rim=b.wagtail && j==n-1
                let color=rim ? rgb(0xdfdfdc):b.mantle*0.69
                let edge=duck ? rgb(0x7b6957):b.mantle*1.27
                let w=east*(h*width*1.23/Float(n))*(1+spread)
                quill(from,end,w,top*(h*0.07),top,color,edge,swift && j<n-1 ? 0.73:0.06,level,t,0.76)
            }
        }
    }
}
