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
    func mapleSpray(_ level:Int) {
        let white=V(repeating:1)
        if level<2 {
            // Keep the curve on both sides of the switch to separate leaves.
            let rows=level==0 ? 1:3, cols=level==0 ? 1:2
            for row in 0...rows {
                let t=Float(row)/Float(rows)
                for j in 0...cols {
                    let s=Float(j)/Float(cols),x=s-0.5
                    let k=start
                    let y:Float=level==0 ? 0:0.08*t*t-0.23*x*x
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
        var rng=RNG(seed:111)
        var sideA=V.zero,sideB=V.zero,last=V.zero
        // Parameterise the sloped stems in the original texture's coordinates.
        func wood(_ a:P,_ b:P,_ width:Float) {
            if width>3 || a.x==b.x {
                let t=a.y/512,u=b.y/512
                sideA=V(0,0.08*t*t,t)
                sideB=V(0,0.08*u*u,u)
                rod(sideA,sideB,width/986,(width-0.47)/986,rgb(0x9f7954),66,close ? 6:3)
            } else if width>2 {
                let x=(b.x-256)/512,t=b.y/512
                sideB=V(x,0.08*t*t-0.23*x*x+rng.r(-0.047,0.047),t)
                let half=(sideA+sideB)*0.5-up*0.012
                rod(sideA,half,0.00317,0.0021,rgb(0x9d6349),66,close ? 5:3)
                rod(half,sideB,0.00218,0.00129,rgb(0x9d6349),66,close ? 5:3)
            } else {
                let f=(a.x-256)/(512*sideB.x)
                let base=sideA+(sideB-sideA)*f-up*(0.024*min(f,1-f))
                let shift=b-a
                last=base+V(shift.x/512,rng.r(-0.018,0.026),shift.y/512)
                rod(base,last,0.00172,0.00112,rgb(0xbd7455),66,close ? 4:3)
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
            for j in -3...3 {
                let a=Float(j)*0.52
                let r=radius*(1-abs(Float(j))*0.13)/512
                let axis=stem*cos(a)-lateral*sin(a)
                let width=lateral*cos(a)+stem*sin(a)
                let turn=Float(j)*0.044
                let u:V=axis+normal*turn
                if close {
                    // Paired tooth and sinus positions on each side of the vein.
                    let knots:[P]=[P(0.14,0.043),P(0.26,0.077),P(0.395,0.127),P(0.54,0.163),P(0.559,0.114),
                                    P(0.68,0.14),P(0.695,0.09),P(0.815,0.08),P(0.828,0.048)]
                    let k=start
                    add(last,normal,tint*0.78,65,0,0)
                    for (step,knot) in knots.enumerated() {
                        let t=knot.x,w=knot.y
                        let root=start
                        let center=last+r*(u*t+normal*(t*t*curl))
                        let tangentNormal=normal-axis*(turn+t*2*curl)
                        for s:Float in [-1,0,1] {
                            let blade=center+(width*s-normal*(abs(s)*0.32))*(w*r)
                            let n=normalize(tangentNormal+width*(0.28*s))
                            add(blade,n,tint*(0.79+0.28*t),65,s,t)
                        }
                        if step==0 {i += [k,root,root+1,k,root+1,root+2]}
                        else {
                            face(root-3,root-2,root+1,root)
                            face(root-2,root-1,root+2,root+1)
                        }
                    }
                    let tip=start
                    add(last+(u+normal*curl)*r,normalize(normal-axis*(2*curl+turn)),tint*1.09,65,0,1)
                    i += [tip-3,tip-2,tip,tip-2,tip-1,tip]
                } else {
                    let k=start
                    let mid=last+r*(u*0.554+normal*(curl*0.3))
                    let n=normalize(normal-axis*(turn+curl))
                    add(last,normal,tint*0.79,65,0,0)
                    add(mid-width*(0.153*r),normalize(n-width*0.19),tint,65,-1,0.55)
                    add(last+(u+normal*curl)*r,n,tint*1.06,65,0,1)
                    add(mid+width*(0.153*r),normalize(n+width*0.19),tint,65,1,0.55)
                    face(k,k+1,k+2,k+3)
                }
            }
        }
        maplePattern(wood,leaf)
    }
}
