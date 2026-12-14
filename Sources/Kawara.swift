import Foundation
import simd

// A small library of formed, overlapping ceramic pieces. Axes on a roof
// run across the slope, out along the normal, then up from eaves to ridge.
// Dimensions are in metres. The typical repeating module is 265 by 235 mm.
// Irregularities in colour and bedding use a separate stream: they cannot
// affect parcel generation or the placement of plants in the courtyard.
extension Mesh {
    func ceramicRoof(_ y:Float,_ width:Float,_ depth:Float,_ rise:Float,_ clay:V,_ rng:inout RNG) {
        let span=sqrt(depth*depth+rise*rise)
        let columns=max(1,Int(round(2*width/0.265)))
        let rows=max(1,Int(round(span/0.235)))
        let w=2*width/Float(columns),run=span/Float(rows)
        var luck=RNG(seed:rng.seed ^ 0x4516113)
        let tint=clay*V(0.84,0.873,0.955)
        for s:Float in [-1,1] {
            let edge=V(0,y,s*depth),ridge=up*(y+rise)
            let slope=(ridge-edge)/span, n=normalize(V(0,depth,s*rise))
            let across=east*s
            // Sawn rafters, underboard, barge boards, lip with a drip line.
            block((edge+ridge)*0.5-n*0.072,east*width,n*0.068,slope*(span*0.5),bark,2)
            block(edge-n*0.084+slope*0.022,east*(width+0.006),n*0.094,slope*0.027,timber*0.78,2)
            block(edge-n*0.018,east*(width+0.019),n*0.012,slope*0.018,bark*0.71,2)
            for sign:Float in [-1,1] {
                let d=across*(sign*width)
                let mid=(edge+ridge)*0.5+d
                block(mid-n*0.062,east*0.026,n*0.114,slope*(span*0.5+0.046),bark*1.13,2)
                block(mid+n*0.022,east*0.029,n*0.033,slope*(span*0.5+0.083),tint*0.83,7)
                for row in 0..<rows {
                    let q=edge+d+slope*((Float(row)+0.19)*run)
                    block(q+across*(0.025*sign),east*0.021,n*0.079,slope*(run*0.49),tint*luck.r(0.79,0.95),7)
                }
            }
            for j in 0..<columns {
                let off=across*(Float(j)*w-width)
                let tone=tint*luck.r(0.976,1.024)
                for row in 0..<rows {
                    let foot=edge+off+slope*(Float(row)*run-0.082+luck.r(-0.0013,0.0013))
                    let height=luck.r(-0.0021,0.0021)
                    let c=tone*luck.r(0.887,1.091)
                    fit(row==0 ? .eaveTile:.pantile,foot+n*height,across*(w/0.265),n,slope*(run/0.235),c,
                        size:w,bounds:0.47,phase:luck.r(0,tau))
                }
            }
            // Consume the draws used by the original continuous rolls.
            for _ in 0...Int(width*10) {_=rng.r()}
        }
        let ridge=up*(y+rise+0.11)
        box(ridge-up*0.095,V(width*2.006,0.185,0.174),tint*0.55,7)
        box(ridge,V(width*2.03,0.165,0.225),tint*0.65,7)
        let count=max(1,Int(2*width/0.29))
        let pitch=(width*2+0.21)/Float(count)
        for j in 0..<count {
            let center=ridge+east*((Float(j)+0.5)*pitch-width-0.105)
            for i in 0..<3 {
                box(center+up*(Float(i)*0.044-0.048),V(pitch-0.005,0.039,0.303-Float(i)*0.027),
                    tint*luck.r(0.79,0.98),7)
            }
            fit(.crownTile,center+up*0.058,east*(pitch/0.298),up,south,tint*luck.r(0.85,1.052),
                size:0.32,bounds:0.32,phase:luck.r(0,tau))
        }
        for sign:Float in [-1,1] {
            let x=east*sign
            let end=ridge+x*(width+0.104)+up*0.073
            rod(end-x*0.01,end+x*0.032,0.135,0.139,tint*0.86,7,22)
            rod(end+x*0.033,end+x*0.043,0.112,0.099,tint*1.09,7,22)
            rod(end+x*0.042,end+x*0.054,0.076,0.063,tint*0.84,7,24)
            for j in 0..<6 {
                let d=Float(j)*tau/6
                let p=end+x*0.054+(south*sin(d)+up*cos(d))*0.039
                oval(p,V(0.009,0.014,0.014),tint,7,8)
            }
        }
    }

    // Rolled crest, flat watercourse and tucked return. The upstream
    // end passes beneath the next piece. The front edge turns back under
    // the glaze in a round drip and casts a narrow shadow on the pan below.
    func kawara(_ level:Int,_ first:Bool) {
        let width=[6,12,23,43][level],rows=[1,3,8,18][level]
        let white=V(repeating:1)
        let roll:Float=0.043
        let step=UInt32(width+1)
        func section(_ f:Float)->P {
            let x=0.265*f
            let u=(x-0.223)/roll
            let v=(x-0.088)*7.1
            let trough=0.0195*v*v
            let dome=0.046*exp(-1.48*u*u)
            let edge=0.010*smooth(0.252,0.275,x)
            return P(x,trough+dome-edge)
        }
        func strip(_ z:Float,_ h:Float,_ angle:Float,_ intensity:Float,_ prior:Bool) {
            for j in 0...width {
                let f=Float(j)/Float(width)
                let q=section(f)
                let derivative=section(f+0.001)-section(f-0.001)
                let n=normalize(V(-derivative.y,derivative.x,0.10*derivative.x))
                let lip=first ? 0.006*exp(-pow((z-0.016)/0.011,2)):0
                let p=V(q.x,q.y+h+lip,z-0.0042*cos(6.28*f))
                let k=start
                let dye=intensity*(0.883+0.129*smooth(0.003,0.053,q.y))
                add(p,n*cos(angle)-south*sin(angle),white*dye,56,f,z/0.235)
                if j>0 && prior {face(k-1-step,k-step,k,k-1)}
            }
        }
        // Rear, upper surface, rounded nose, underside.
        for i in (0...rows).reversed() {
            let t=Float(i)/Float(rows)
            let z=0.0045+t*0.297
            let warp=0.00211*sin(t*3.87)+0.0015*cos(1.57*t)
            let gain=1-0.38*smooth(0.178,0.236,z)
            strip(z,0.044-0.10*z+warp,0,gain,i<rows)
        }
        let rim=[1,2,4,7][level]
        for j in 1...rim {
            let r=Float(j)/Float(rim)
            let a=r*3.1316
            strip(0.0045-0.0091*sin(a),0.036+0.0091*cos(a),a,1.016-0.31*r,true)
        }
        if level>0 {
            strip(0.087,0.018,.pi,0.58,true)
            strip(0.276,-0.001,.pi,0.41,true)
        }
        if level>0 {
            // Fold the free side down over its neighbour. Both rows match
            // the rain channel, even at the outermost gable.
            let u=section(1)
            let top=V(u.x,u.y+0.04,0)
            let end=top+V(0,-0.029,0.292)
            let lip=V(0.001,-0.038,0)
            quad(top,top+lip,end+lip,end,white*0.75,7,east)
        }
        // Axial end cap and bead on the lowest course.
        if first {
            let center=V(0.223,0.057,-0.0057)
            let n=[8,14,25,42][level]
            rod(center+south*0.043,center-south*0.0086,0.048,0.055,white*0.844,7,n)
            if level>0 {
                rod(center-south*0.0084,center-south*0.014,0.051,0.046,white,7,n)
                rod(center-south*0.0138,center-south*0.015,0.043,0.04,white*0.67,7,n)
                rod(center-south*0.015,center-south*0.021,0.027,0.024,white*0.91,7,n)
            }
            if level>1 {
                for j in 0..<15 {
                    let a=Float(j)*tau/15
                    let p=center+V(0.034*cos(a),0.034*sin(a),-0.015)
                    oval(p,V(0.0035,0.0035,0.0029),white*0.866,7,level==3 ? 9:6)
                }
            }
        }
    }
    func ridgeCap(_ level:Int) {
        let slices=[8,14,27,46][level]
        let white=V(repeating:1)
        let a:[P]=[P(-0.159,0.117),P(-0.157,0.128),P(-0.15,0.137),
                   P(-0.142,0.139),P(-0.124,0.139),P(-0.12,0.133),P(-0.11,0.131),P(0.159,0.124)]
        let profile=level>0 ? a:[a[2],a[7]]
        for (j,v) in profile.enumerated() {
            let d=profile[min(j+1,profile.count-1)]-profile[max(0,j-1)]
            for i in 0...slices {
                let u=Float(i)/Float(slices)
                let azimuth=(u-0.5)*3.34
                let radius=up*cos(azimuth)+south*sin(azimuth)
                let p=east*v.x+radius*v.y
                let n=normalize(radius*d.x-east*d.y)
                let k=start,s=UInt32(slices+1)
                add(p,n,white*(0.952+0.048*cos(azimuth)),56,u,v.x+0.16)
                if i>0 && j>0 {face(k-s-1,k-1,k,k-s)}
            }
        }
    }
    // Curved stalks lap the next row. The lower edge is a dense roll of
    // clipped ends rather than a board with a straw texture.
    func thatch(_ level:Int,_ first:Bool) {
        var rng=RNG(seed:first ? 111:1993)
        let white=V(repeating:1)
        let pieces=[12,42,82,150][level],steps=[1,3,5,9][level]
        let wide=[1,1,2,2][level]
        let columns=UInt32(wide+1)
        let extra=first ? [8,27,66,119][level]:0
        for j in 0..<(pieces+extra) {
            let lip=j>=pieces
            let slot=lip ? j-pieces:j
            let width:Float=0.295
            let pitch=width/Float(lip ? extra:pieces)
            let x=(Float(slot)+rng.r(0.13,0.87))*pitch-width*0.5
            let bottom=first ? rng.r(-0.183,-0.087):rng.r(-0.142,0.018)
            let run:Float=lip ? 0.217:rng.r(0.49,0.592)
            let rad:Float=[0.017,0.0069,0.0043,0.00245][level]*rng.r(0.83,1.34)
            let skew=rng.r(-0.017,0.017),rise=rng.r(-0.009,0.018)
            let drift=rng.r(-0.009,0.008)
            let y=lip ? rng.r(-0.269,-0.014):rng.r(0.002,0.012)
            let gain=rng.r(0.584,1.04)
            let straw=V(gain,gain*rng.r(0.963,1.069),gain*rng.r(0.972,1.168))
            let curl=rng.r(-0.32,0.36)
            for k in 0...steps {
                let v=Float(k)/Float(steps)
                let h=1-v
                let bend=h*h*(rise-0.009)
                let height=y+bend+0.011*v+0.013*sin(.pi*v)
                let p=V(x+v*skew+h*v*4*drift,height,bottom+run*v)
                let core=straw*(0.91+0.09*sin(v*3.41))
                for c in 0...wide {
                    let u=Float(c)*2/Float(wide)-1
                    let q=p+V(u*rad,-rad*u*u+curl*u*rad,-0.0014*u)
                    let n=normalize(V(u*(wide==1 ? 0.22:0.77)+curl,1,-0.043))
                    let k=start
                    add(q,n,core,61,x,v)
                    if v>0 && c>0 {face(k-1-columns,k-1,k,k-columns)}
                }
            }
            if level>=2 {
                let p=V(x,y+rise-0.009,bottom)
                let depth=lip ? 0.024:0.019
                let b=p+south*Float(depth)
                rod(p,b,rad,rad,straw*(lip ? 0.69:0.82),0,level==3 ? 6:4)
            }
        }
        if first {
            // Dense centre of the thatch, visible from underneath.
            block(V(0,-0.123,-0.027),east*0.144,up*0.132,south*0.065,white*0.6,7)
        }
    }

}
