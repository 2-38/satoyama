import simd
import Foundation

extension Mesh {
    func tussock(_ p:V,_ h:Float,_ color:V,_ angle:Float,_ ripe:Bool) {
        let z=dir(angle)
        fit(ripe ? .oat:.sward,p,cross(up,z)*h,up*h,z*h,color,
            size:h,bounds:h*(ripe ? 1.55:1.31),phase:angle,wind:h*0.063)
    }
    func sward(_ level:Int,_ ripe:Bool) {
        var rng=RNG(seed:ripe ? 716:263)
        let count=[7,12,22,31][level]
        for j in 0..<count {
            let theta=rng.r(-0.58,0.51)+Float(j)*2.39996
            let d=dir(theta),width=cross(up,d)
            let spread=rng.r(0.04,0.23)
            let root=d*spread
            let strength:Float=j<7 ? 1:rng.r(0.44,0.85)
            let height=rng.r(0.53,1.008)*strength
            let radius=rng.r(0.11,0.55)
            let flex=rng.r(0.12,0.685)*smooth(0.07,0.52,radius)
            let turn=rng.r(-0.81,0.88)
            let hand=rng.r(-0.136,0.14)
            let half=rng.r(0.0074,0.014)*strength
            var c=V(rng.r(0.654,1.014),rng.r(0.804,1.025),rng.r(0.79,1.11))
            if j%9==8 || (ripe && j%9==1) {c=V(1.29,0.898,0.68)}
            if level==0 {
                let k=start
                let n=normalize(up-d*0.21)
                add(root-width*0.023,n,c*0.43,71,-1,0)
                add(root+width*0.023,n,c*0.43,71,1,0)
                add(root+d*radius+up*(height*(1-flex)),n,c,71,0,1)
                i += [k,k+1,k+2]
                continue
            }
            let rows=[0,3,15,52][level]
            let folds:UInt32=level==3 ? 37:level==2 ? 5:2
            for k in 0...rows {
                let f=Float(k)/Float(rows)
                let lift=f*(1-flex*f*f)
                let twist=f*turn+0.16*f*sin(theta*1.164+9.82*f)
                let stem=root+d*(radius*f*f)+up*(height*lift)+width*(hand*f*f)
                let center=stem+width*(0.0081*f*f*sin(11.138*f+theta))
                let across=width*cos(twist)+d*sin(twist)
                let wave=11.138*f+theta
                let sway=0.0081*f*(2*sin(wave)+11.138*f*cos(wave))
                let tangent=(d*radius+width*hand)*(2*f)+up*(height*(1-3*flex*f*f))+width*sway
                let normal=normalize(cross(tangent,across))
                let span=half*(0.724+f*0.811-f*f*1.518)
                // Parallel vascular bundles curve with the blade. Fade
                // the finest three on either side before changing tier.
                let ribs=Float(5+j%2)*tau
                let dry=smooth(0.734+0.265*abs(sin(theta*1.53)),1,f)
                let life=V(1+0.332*dry,1-0.165*dry,1+0.119*dry)
                let curl=level==3 ? smooth(0.062,0.284,f)*(1-smooth(0.714,1,f)):0
                let tint=c*(0.346+0.643*sqrt(f))*(level==1 ? 1.15:1)
                let u=start
                for col in 0..<folds {
                    let a=2*Float(col)/Float(folds-1)-1
                    let rib=exp(-106*a*a)
                    let veins=cos(ribs*a)
                    let cut:Float=col==0 || col+1==folds ? 0.0164*(1+sin(149*f+theta*7+a)):0
                    let rise=0.353*abs(a)+0.097*rib+0.0077*veins*curl
                    let position=center+(across*(a*(1-curl*cut))+normal*rise)*span
                    let broad=0.309*a/sqrt(0.097+a*a)-8.2*a*rib
                    let pitch:Float=broad-0.00292*ribs*sin(ribs*a)*curl
                    let n=normalize(normal+up*0.316-across*pitch)
                    let hue=tint*life*(1+curl*0.034*veins)
                    add(position,n,hue,71,a,f)
                    if col>0 && k>0 {
                        let m=u+col
                        face(m-folds-1,m-folds,m,m-1)
                    }
                }
            }
        }
        guard ripe,level>0 else {return}
        if level>=2 {gauze=Mesh()}
        for j in 0..<3 { greenEar(j,level) }
    }

    // The h = 0.36 m reference tuft has a 74 mm panicle carrying
    // several short branches at each level. In a smaller or larger
    // tussock the entire head scales with the culm.
    private func greenEar(_ stalk:Int,_ level:Int) {
        let d=dir(Float(stalk)*2.4),edge=cross(up,d)
        let height:Float=1.1-0.179*Float(stalk)
        let a=d*0.087,b=a+up*height*0.74+d*0.083
        let root=b+up*0.33+d*0.107
        let straw=V(1.054,0.979,1.069)
        let sides=[0,3,5,11][level]
        rod(a,b,0.0051,0.0036,straw*0.6,72,sides)
        rod(b,root,0.0036,0.0025,straw*0.91,72,sides)
        let arc=normalize(up*0.176+d*0.103)
        let out=cross(edge,arc)
        func point(_ t:Float) -> V {
            let sweep:Float=0.038*t*(1-t)
            return root+arc*(0.205*t)+out*sweep
        }
        if level<3 {
            // Match the diameter, taper and bend of the seed mass. The
            // lowest few spikelets are set a little farther apart.
            var last=root
            let sections=level==1 ? 3:9
            var base:Float=0.0052
            for j in 1...sections {
                let f=Float(j)/Float(sections)
                let p=point(f)
                let r:Float=(level==1 ? 0.0115:0.00498)*(1-0.29*f)*smooth(1.03,0.861,f)
                rod(last,p,base,r,V(0.791,0.837,0.814)*(0.78+f*0.174),72,sides)
                base=r;last=p
            }
            if level==1 {return}
        }

        var rng=RNG(seed:31467+UInt64(stalk)*1295)
        if level==3 {
            var last=root
            for k in 1...26 {
                let t=Float(k)/26
                let p=point(t)
                rod(last,p,0.0025-0.0019*(t-1/26),0.0025-0.0019*t,straw*0.71,72,7)
                last=p
            }
        }
        // Rotate fascicles independently around the rachis. Each shares
        // one origin between its fruit, its outer scales and its bristles.
        let whole=99
        for node in 0..<whole {
            let t=(Float(node)+rng.r(0.05,0.86))/Float(whole)
            let direction=normalize(arc*0.205+out*(0.038*(1-2*t)))
            let rotation=Float(node)*2.39996+rng.r(-0.162,0.162)
            let lateral=edge*cos(rotation)+cross(edge,direction)*sin(rotation)
            let side=cross(lateral,direction)
            let lift:Float=0.0089+0.00078*sin(5.751*t)-0.00142*t
            let start=point(t)
            let bunch=start+(lift-0.003*t)*lateral+direction*rng.r(0.003,0.006)
            if level==3 {rod(start,bunch,0.00091,0.00053,straw*0.81,72,5)}
            for rank in -1...1 {
                let turn=Float(rank)
                let axis=normalize(direction+lateral*rng.r(0.52,0.971)+side*(turn*0.467))
                let free=bunch+side*(turn*0.00204)+axis*rng.r(0.00071,0.0021)
                if level==3 {rod(bunch,free,0.0004,0.00031,straw*0.913,72,4)}
                let scale=rng.r(0.0051,0.00671)
                let pigment=V(0.693,0.767,0.64)+V(0.49,0.278,0.66)*rng.r()
                if level==3 {
                    grain(free,axis,lateral,scale,pigment)
                } else {
                    // Retain all three grain centres across the cut and
                    // fit a folded bract around each side of its axis.
                    let k=self.start
                    let mid=free+axis*(scale*0.452)
                    let width=side*(scale*0.326), tip=free+axis*scale
                    add(rank==0 ? start:bunch,direction,pigment*0.63,72)
                    add(mid-width,normalize(lateral*0.5-side),pigment*0.849,72)
                    add(mid+width,normalize(lateral*0.5+side),pigment*0.843,72)
                    add(mid+lateral*(scale*0.221),lateral,pigment*0.902,72)
                    add(tip,axis,pigment*0.988,72)
                    i += [k,k+1,k+3, k,k+3,k+2, k+3,k+1,k+4, k+2,k+3,k+4]
                }
                let bristles=rng.r()<0.29 ? 3:rng.r()<0.75 ? 2:1
                let reach=rng.r(0.014,0.0276)
                for j in 0..<bristles {
                    let angle=rng.r(-1.14,1.48)+Float(j)*2.39996
                    let awn=normalize(axis+direction*t*0.49+side*(sin(angle)*0.286)+lateral*(cos(angle)*0.261))
                    let length=reach*rng.r(0.927,1.03)
                    if level==3 || j==0 {gauze?.whisk(free,awn,side,length,pigment,group:level==2)}
                }
            }
        }
    }

    private func grain(_ root:V,_ axis:V,_ radial:V,_ length:Float,_ pigment:V) {
        let side=normalize(cross(radial,axis)),front=cross(axis,side)
        let r=0.308*length
        let sides=12,rows=9
        let stride=UInt32(sides)
        for j in 0...rows {
            let y=Float(j)/Float(rows)
            let t=Float.pi*(y-0.5),h=0.5+0.5*sin(t)
            let center=root+axis*(h*length)
            let k=start
            for l in 0..<sides {
                let a=Float(l)*tau/Float(sides)
                let x=cos(a),z=sin(a)
                let n=side*x+front*z
                let pt=center+(side*x+front*(z>0 ? 0.57:0.827)*z)*(r*(0.503+0.79*(1-h))*max(0.03,cos(t)))
                let normal=normalize(n*cos(t)+axis*(sin(t)*0.617))
                add(pt,normal,pigment*(0.733+0.314*h),72,Float(l)/Float(sides),h)
                if j>0 {
                    let u=k+UInt32(l),v=k+UInt32((l+1)%sides)
                    face(u-stride,v-stride,v,u)
                }
            }
        }
        // Overlapping lower and upper glumes. Lift the central keel
        // and two narrow side ribs above the body of the floret.
        for lower in [false,true] {
            let sign:Float=lower ? 1:-1
            let span:Float=lower ? 0.368:0.955
            let rings=lower ? 5:9
            let n=13
            for j in 0...rings {
                let part=Float(j)/Float(rings)
                let h=part*span
                let center=root+axis*(h*length)
                let breadth:Float=2.18*(1-pow(part,2.94)*0.963)
                let profile=sqrt(max(0.012,4*h*(1-h)))
                let width=r*(1.302-0.79*h)*profile*(1.081+0.047*part)
                let k=start
                for l in 0..<n {
                    let t=Float(l)/6-1
                    let a=breadth*t
                    let normal=front*(cos(a)*sign)+side*sin(a)
                    let rib:Float=l==6 ? 0.193:l==3 || l==9 ? 0.092:0
                    let p=side*sin(a)+(front*sign)*cos(a)*(lower ? 0.724:0.916)
                    let tint=pigment*(0.761+0.229*part+0.646*rib)
                    add(center+p*(width*(1+rib)),normalize(normal+axis*(0.962*(part-0.27))),tint,72,t,part)
                    if l>0 && j>0 {
                        let k1=k+UInt32(l)
                        face(k1-14,k1-13,k1,k1-1)
                    }
                }
            }
        }
    }

    private func whisk(_ origin:V,_ axis:V,_ side:V,_ length:Float,_ pigment:V,group:Bool=false) {
        let transverse=normalize(cross(axis,side))
        let row=cross(axis,transverse)
        // Opposite signed radii put the two edges of the strand at
        // the same centreline until its projection in instanceVS.
        let steps=group ? 2:9
        for j in 0...steps {
            let t=Float(j)/Float(steps)
            let core=origin+(axis*t+row*(0.143*t*t))*length
            let tangent=normalize(axis+row*(0.286*t))
            let radius:Float=(group ? 0.000397:0.000201)*(1-0.919*t)
            let color=pigment+(V(1.384,1.224,1.664)-pigment)*(0.254+0.646*t)
            let k=start
            add(core,tangent,color,72,-radius,t)
            add(core,tangent,color,72,radius,t)
            if j>0 {face(k-2,k-1,k+1,k)}
        }
    }
}
