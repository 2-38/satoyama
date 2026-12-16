import Foundation
import simd

// One deterministic set of silhouettes for the distant texture, the
// intermediate fork and the fully separated, folded leaf blades.
func maplePattern(_ branch:(P,P,Float)->Void,_ leaf:(P,P,Float,Float,Float)->Void) {
    var rng=RNG()
    let origin=P(256,0)
    for j in 0..<10 {
        let f=Float(j)/10, s:Float=j%2==0 ? -1:1
        let a=origin+P(0,350*f)
        let b=a+P(s*(155-85*f)*rng.r(0.72,1.08),rng.r(60,102))
        branch(a,a+P(0,35),7-5*f)
        branch(a,b,3)
        for k in 0...4 {
            let p=a+(b-a)*(Float(k)*0.18+0.27)
            let angle=rng.r(-1.7,1.7)
            let d=P(sin(angle),cos(angle))
            branch(p,p+d*19,1.7)
            leaf(p+d*19,d,rng.r(35,68),rng.r(0.52,0.97),rng.r(0.2,0.9))
        }
    }
}

extension Mesh {
    // Meniscus centred on an actual ridge vertex. The rim dips below
    // the blade so the profile has a visible contact area from either side.
    private func lensDrop(_ p:V,_ n:V,_ d:V,_ radius:Float,_ k:Float) {
        let across=normalize(cross(n,d)),along=cross(across,n)
        let rings=5,sides=12
        let pole=start
        let h=0.713-0.198*k
        add(p+n*(radius*h),n,n,140,0,k)
        for j in 1...rings {
            let t=Float(j)/Float(rings)
            let a=t*1.75,r=radius*sin(a)
            let q=p+n*(radius*h*cos(a))
            let off=radius*0.24*k*(1-cos(a))
            let ring=start
            for i in 0..<sides {
                let b=tau*Float(i)/Float(sides)
                let span=1+0.339*k
                let crossSection=across*cos(b)+along*(span*sin(b))
                let outward=across*cos(b)+along*(sin(b)/span)
                let dir=normalize(n*cos(a)+outward*(sin(a)*h))
                add(q+crossSection*r+along*off,dir,n,140,t,k)
                let v=ring+UInt32(i),w=ring+UInt32((i+1)%sides)
                if j==1 {self.i += [pole,w,v]}
                else {face(v-UInt32(sides),v,w,w-UInt32(sides))}
            }
        }
    }
    // Re-run just the small generator to find the actual middle of a blade,
    // using its fold and petiole. The observer never targets empty space
    // between two branches. No render geometry is retained by the camera.
    static let mapleEyes:[(V,V,Float)]={
        var points=[(V,V,Float)]()
        Mesh().mapleSpray(3,survey:{points.append(($0,$1,$2))})
        return points
    }()
    func mapleSpray(_ level:Int,beads:Bool=false,survey:((V,V,Float)->Void)?=nil) {
        let white=V(repeating:1)
        if level==0 {
            // Keep a single cut-out for distant patches and reflections.
            let rows=1, cols=1
            for row in 0...rows {
                let t=Float(row)/Float(rows)
                for j in 0...cols {
                    let s=Float(j)/Float(cols),x=s-0.5
                    let k=start
                    let y:Float=0
                    let n=normalize(V(x*0.46,1,-0.16*t))
                    add(V(x,y,t),n,white,14+s*0.4,0,1-t)
                    if row>0 && j>0 {
                        let m=k-UInt32(cols+1)
                        face(m-1,m,k,k-1)
                    }
                }
            }
            return
        }
        let close=level==3
        var rng=RNG(seed:111),dew=RNG(seed:313791)
        var sideA=V.zero,sideB=V.zero,last=V.zero
        // Parameterise the sloped stems in the original texture's coordinates.
        func wood(_ a:P,_ b:P,_ width:Float) {
            if width>3 || a.x==b.x {
                let t=a.y/512,u=b.y/512
                sideA=V(0,0.08*t*t,t)
                sideB=V(0,0.08*u*u,u)
                if !beads && survey==nil {rod(sideA,sideB,width/986,(width-0.47)/986,rgb(0x9f7954),66,close ? 6:3)}
            } else if width>2 {
                let x=(b.x-256)/512,t=b.y/512
                sideB=V(x,0.08*t*t-0.23*x*x+rng.r(-0.047,0.047),t)
                let half=(sideA+sideB)*0.5-up*0.012
                if !beads && survey==nil {rod(sideA,half,0.00317,0.0021,rgb(0x9d6349),66,close ? 5:3)}
                if !beads && survey==nil {rod(half,sideB,0.00218,0.00129,rgb(0x9d6349),66,close ? 5:3)}
            } else {
                let f=(a.x-256)/(512*sideB.x)
                let base=sideA+(sideB-sideA)*f-up*(0.024*min(f,1-f))
                let shift=b-a
                last=base+V(shift.x/512,rng.r(-0.018,0.026),shift.y/512)
                if !beads && survey==nil {rod(base,last,0.00172,0.00112,rgb(0xc75b4d),66,close ? 4:3)}
            }
        }
        func leaf(_ p:P,_ d:P,_ radius:Float,_ lum:Float,_ hue:Float) {
            let tint=V(0.86+hue*0.27,1,0.93)*(1.32*lum)
            let lift=rng.r(-0.46,0.47),spin=rng.r(-0.65,0.65)
            let stem=normalize(V(d.x,lift,d.y))
            let side=normalize(cross(up,stem))
            let lateral=side*cos(spin)+cross(stem,side)*sin(spin)
            let normal=cross(stem,lateral)
            let curl=rng.r(-0.33,0.043)
            let width:Float=0.59+0.09*hue
            let peak=radius/512
            if let survey {
                survey(last+(stem*0.387+normal*(curl*0.15))*peak,normal,peak)
                return
            }
            mapleBlade(level,stem,lateral,normal,last,tint,width,peak,curl,beads,&dew)
        }
        maplePattern(wood,leaf)
    }

    // Fold the same seven lobes around the petiole, whether still
    // attached to a branch or curled up among the dead leaves below.
    func mapleBlade(_ level:Int,_ stem:V,_ lateral:V,_ normal:V,_ last:V,_ tint:V,
                    _ width:Float,_ peak:Float,_ curl:Float,_ beads:Bool,_ dew:inout RNG) {
        let close=level==3
        let teeth=8
        // The first third of the blade is a continuous web. Store the
        // corners as actual shared points to avoid slits in the shadow.
        func ray(_ j:Float)->V {
            let angle=j*width
            return stem*cos(angle)-lateral*sin(angle)
        }
        func tip(_ j:Float)->Float {peak*(1-0.046*abs(j)-0.033*j*j)}
        func sinus(_ k:Float)->V {
            let s=abs(k)
            let z:Float=s>=3 ? 0.196:0.355
            let h=tip(k)
            return last+h*(ray(k)*z+normal*(z*k*0.036+z*z*curl-0.0238))
        }
        // A shallow central fold and all seven lobes already read in
        // silhouette at branch distance. Keep the same petiole and
        // corner locations when resolving the veins and serrations.
        let cuts=close ? teeth*3:level==1 ? 1:4
        for j in -3...3 {
            let f=Float(j)
            let r=tip(f)
            let d=ray(f),across=normalize(cross(normal,d))
            let margin=[sinus(f+0.5),sinus(f-0.5)]
            let turn=f*0.036
            func center(_ t:Float)->V {last+r*(d*t+normal*(t*t*curl+t*turn))}
            if beads {
                // Construct the same affine section used by the blade.
                // The smaller beads settle on opposite flanks of a rib.
                let wet=dew.r()
                for drop in 0..<(wet<0.23 ? 2:wet<0.63 ? 1:0) {
                    let big=drop==0 && dew.r()<0.66
                    let span:Float=drop>0 ? 11:2
                    let t=Float(Int(dew.r(span,span+8)))
                    let side:Float=dew.r()<0.5 ? -1:1
                    let z=(t-(Int(t)%3==2 ? 0.291:0))/Float(cuts)
                    let at:Float=0.32+0.68*z
                    let tooth:Float=Int(t)%3==2 ? 0.793:1
                    let w=tooth*(0.104+0.088*sin(3.24*z))*(1-z)*(1+z*0.61)
                    let edge=center(at)+r*(across*w*side+normal*(0.0061*sin(46.67*at)*at-0.19*w))
                    let b=margin[side<0 ? 0:1]
                    let s=b+(edge-b)*smooth(0.32,0.44,at)
                    let q=center(at)+(s-center(at))*dew.r(0.029,0.568)
                    let n=normalize(normal-d*(turn+2*at*curl)+across*(side*0.183))
                    let size=r*(big ? dew.r(0.02,0.038):dew.r(0.006,0.014))
                    lensDrop(q,n,d,size,dew.r())
                }
                continue
            }
            let k=start
            add(last,normal,tint*0.68,65,0,0)
            for step in 0..<cuts {
                var z=Float(step)/Float(cuts)
                if close && step%3==2 {z-=0.291/Float(cuts)}
                let t:Float=0.32+0.68*z
                let m=center(t)
                let n=normal-d*(turn+2*t*curl)
                let tooth:Float=close && step%3==2 ? 0.793:1
                let w=tooth*(0.104+0.088*sin(3.24*z))*(1-z)*(1+z*0.61)
                let dimple=0.0061*sin(46.67*t)*t
                let root=start
                for (i,s) in [Float(-1),0,1].enumerated() {
                    var pos=m
                    if i != 1 {
                        let fold:Float = -0.19*w+dimple
                        let dest=m+r*(across*(w*s)+normal*fold)
                        let b=margin[i/2]
                        pos=b+(dest-b)*smooth(0.32,0.44,t)
                    }
                    let faceN=normalize(n+across*((0.186+0.062*sin(t*31.54))*s))
                    add(pos,faceN,tint*(0.777+0.284*t),65,s,t)
                }
                if step==0 {i += [k,root,root+1,k,root+1,root+2]}
                else {
                    face(root-3,root-2,root+1,root)
                    face(root-2,root-1,root+2,root+1)
                }
            }
            let tip=start
            add(center(1),normalize(normal-d*(turn+2*curl)),tint*1.088,65,0,1)
            i += [tip-3,tip-2,tip,tip-2,tip-1,tip]
        }
    }
}
