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

    // A modelled mitsudomoe in the centre of the eave. Sweep a
    // progressively narrower bead out from each head. Distances on
    // the stamp are in mm. Only four shared meshes are ever made.
    private struct Arc {
        let a:P, d:P, inv:Float, start:Float, taper:Float
        init(_ p:P,_ q:P,_ r:Float,_ next:Float) {
            a=p;d=q-p;inv=1/dot(d,d);start=r;taper=next-r
        }
        func distance(_ point:P)->Float {
            let q=point-a
            let u=sat(dot(q,d)*inv)
            return length(q-d*u)-(start+taper*u)
        }
    }
    private static let curls:[Arc] = {
        var arcs=[Arc]()
        for j in 0..<3 {
            var previous=P.zero
            var radius:Float=0
            for k in 0...34 {
                let u=Float(k)/34
                let outer:Float=16.68+4.33*pow(sin(1.57*u),1.42)
                let inner:Float=2.76+17.9*(1-cos(1.57*u))
                let a=Float(j)*tau/3+u*2.05
                let p=P(cos(a),sin(a))*((inner+outer)*0.5)
                let r=(outer-inner)*0.5
                if k>0 {arcs.append(Arc(previous,p,radius,r))}
                previous=p;radius=r
            }
        }
        return arcs
    }()
    static func stamp(_ q:P)->(depth:Float,tone:Float) {
        let r=length(q)
        var d:Float=8
        if r<22.6 {
            for arc in curls {d=min(d,arc.distance(q))}
        }
        let sign=1-smooth(-1.78,1.16,d)
        let ring=exp(-pow((r-23.49)*0.69,2))
        let crown=(1-smooth(24.3,27.45,r))
        let depth=1.77+2.98*sign+0.76*sat(-0.151*d)+ring*2.16
        let tone:Float=0.712+0.23*sign+ring*0.172-0.13*exp(-abs(d)*0.61)
        return (depth*crown-1.03*(1-crown),tone)
    }
    func tomoe(_ level:Int,_ foot:V) {
        let turns=[0,30,69,144][level],rings=[0,8,18,45][level]
        let step=UInt32(turns)
        let pitch=27/Float(rings)
        let sample=(0..<turns).map { i -> P in
            let theta=tau*Float(i)/Float(turns)
            return P(cos(theta),sin(theta))
        }
        let index=start
        func put(_ at:P,_ rise:(depth:Float,tone:Float),_ n:V) {
            let v=V(at.x,at.y,-rise.depth)*0.001
            add(foot+v,n,V(repeating:rise.tone),56,0.5+at.x*0.009,at.y*0.009+0.5)
        }
        put(.zero,Mesh.stamp(.zero),-south)
        // Smooth the stamp over the real spacing of each ring. No
        // derivative or height texture is needed at draw time.
        var prev=[Float](repeating:Mesh.stamp(.zero).depth,count:turns)
        var current=sample.map{Mesh.stamp($0*pitch)}
        for j in 1...rings {
            let r=Float(j)*pitch
            let next=sample.map{Mesh.stamp($0*(r+pitch))}
            let length=Float(turns)/(2*r*tau)
            for k in 0..<turns {
                let e=sample[k],a=(k+turns-1)%turns,b=(k+1)%turns
                let tangent=(current[b].depth-current[a].depth)*length
                let radial=(next[k].depth-prev[k])/(2*pitch)
                let slope=e*radial+P(-e.y,e.x)*tangent
                let h=start
                put(e*r,current[k],normalize(V(-slope.x,-slope.y,-1)))
                let last=h+1==index+1+UInt32(j)*step ? h+1-step:h+1
                if j>1 {face(h-step,last-step,last,h)}
                else {i += [index,last,h]}
            }
            prev=current.map{$0.depth}
            current=next
        }
    }

    // Rolled crest, flat watercourse and tucked return. The upstream
    // end passes beneath the next piece. The front edge turns back under
    // the glaze in a round drip and casts a narrow shadow on the pan below.
    func kawara(_ level:Int,_ first:Bool) {
        let width=[6,16,35,58][level],rows=[1,5,13,26][level]
        let white=V(repeating:1)
        func section(_ f:Float)->P {
            let x=0.265*f
            let u=(x-0.223)/0.043
            let v=(x-0.088)*7.1
            let trough=0.0195*v*v
            let dome=0.046*exp(-1.48*u*u)
            let edge=0.010*smooth(0.252,0.275,x)
            return P(x,trough+dome-edge)
        }
        // The return follows the very same points as the left and
        // right arrises. A separate flat quad can cut through the glaze.
        var side=[V]()
        func strip(_ z:Float,_ h:Float,_ angle:Float,_ intensity:Float,_ prior:Bool,_ upper:Bool=false) {
            for j in 0...width {
                let f=Float(j)/Float(width)
                let q=section(f)
                let derivative=section(f+0.001)-section(f-0.001)
                let lip=first ? 0.0039*exp(-pow((z-0.016)/0.0106,2)):0
                let gutter:Float=1-smooth(0.08,0.122,abs(q.x-0.096))
                let nose=0.0024*exp(-pow((z-0.025)/0.0088,2))*gutter
                let line=0.0009*exp(-pow((z-0.043)/0.0038,2))*gutter
                let scallop=0.0023*cos(tau*f)+0.0027*exp(-pow((q.x-0.223)/0.041,2))
                let p=V(q.x,q.y+h+lip+nose-line,z-scallop)
                let drop=2*(z-0.016)*lip/(0.0106*0.0106)
                let drip=2*(z-0.025)*nose/(0.0088*0.0088)
                let cut=2*(z-0.043)*line/(0.0038*0.0038)
                let pitch:Float=0.10+drop+drip-cut
                let bevel=normalize(V(-derivative.y,derivative.x,0))
                let n=normalize(bevel*cos(angle)+south*(bevel.y*pitch*cos(angle)-sin(angle)))
                let k=start
                let dye=intensity*(0.883+0.129*smooth(0.003,0.053,q.y))
                add(p,n,white*dye,56,f,z/0.235)
                let stride=UInt32(width+1)
                if j>0 && prior {face(k-1-stride,k-stride,k,k-1)}
                if upper && j==width {side.append(p)}
            }
        }
        for i in (0...rows).reversed() {
            let a=Float(i)/Float(rows)
            let t=a*(0.387+0.613*a)
            let z=0.0045+t*0.297
            let warp=0.00211*sin(t*3.87)+0.0015*cos(1.57*t)
            let gain=1-0.38*smooth(0.178,0.236,z)
            strip(z,0.044-0.10*z+warp,0,gain,i<rows,true)
        }
        let rim=[1,3,6,10][level]
        for j in 1...rim {
            let r=Float(j)/Float(rim)
            let a=r*3.14159
            strip(0.0045-0.0091*sin(a),0.036+0.0091*cos(a),a,1.016-0.31*r,true)
        }
        if level>0 {
            if level>1 {
                // Rolled drip and the recess immediately behind it.
                strip(0.012,0.022,.pi,0.75,true)
                strip(0.018,0.024,.pi,0.69,true)
                strip(0.031,0.025,.pi,0.62,true)
            }
            strip(0.087,0.018,.pi,0.58,true)
            strip(0.286,-0.002,.pi,0.41,true)
            // Tuck into the pan on the right. This wall ends below its
            // neighbour through the full height of the relief at the eave.
            let fold=V(0,-0.043,0)
            for j in 1..<side.count {
                let a=side[j-1],b=side[j]
                quad(a,a+fold,b+fold,b,white*0.664,7,east)
            }
        }
        if first {
            let center=V(0.223,0.057,-0.0057)
            let n=[8,18,36,72][level]
            rod(center+south*0.043,center-south*0.0086,0.048,0.055,white*0.844,7,n)
            if level>0 {
                // Flat face normals keep specular bands off the disk.
                for (a,b,r,t,g): (Float,Float,Float,Float,Float) in
                    [(0.0084,0.014,0.051,0.046,0.974),(0.0138,0.015,0.043,0.04,0.838)] {
                    for k in 0..<n {
                        let angle=Float(k)*tau/Float(n)
                        let next=Float(k+1)*tau/Float(n)
                        let e=V(cos(angle),sin(angle),0)
                        let d=V(cos(next),sin(next),0)
                        let near=center-south*b,far=center-south*a
                        let normal=normalize((d+e)*0.5*(b-a)-south*(r-t))
                        quad(far+e*r,near+e*t,near+d*t,far+d*r,white*g,7,normal)
                        let at=start
                        for off in [V.zero,d*t,e*t] {
                            add(near+off,-south,white*(g*0.876),56,0.5+off.x*7,0.5+off.y*7)
                        }
                        i += [at,at+1,at+2]
                    }
                }
                tomoe(level,center-south*0.015)
            }
            if level>1 {
                for j in 0..<15 {
                    let a=Float(j)*tau/15
                    let p=center+V(0.034*cos(a),0.034*sin(a),-0.015)
                    oval(p,V(0.0035,0.0035,0.0029),white*0.866,7,level==3 ? 12:7)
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
    // One diagonal cut. The exposed end and the first part of the
    // stem share their rim so the cut never hangs in front of a stalk.
    // q.y grows up the roof and local -Z faces out of the eave.
    private func culm(_ p:V,_ next:V,_ radii:P,_ slope:P,_ turn:Float,_ color:V,
                      _ half:Int,_ narrow:Bool,tip:Float=0.63) {
        let count=2*half
        let begin=start
        let edge=normalize(V(slope.x,slope.y,-1))
        for k in 0..<count {
            let a=Float(k)*tau/Float(count)-0.5*Float.pi
            let u=sin(a),h=cos(a)
            let radial=P(u,h+turn*u)*radii
            let sill=V(radial.x,radial.y,dot(radial,slope))
            let n=normalize(V((u-h*turn)/radii.x,h/radii.y,0))
            let place=p+sill
            let lumen=p+sill*tip
            let uv=(u+2*h)*0.00143+p.x
            let shade=color*(0.88+0.086*h)
            add(next+V(radial.x,radial.y,0),n,shade,61,uv,next.z)
            add(place,n,shade*1.06,61,uv,p.z)
            let face=normalize(edge+n*0.28)
            add(place,face,color*V(1.18,1.137,1.018),61,uv,p.z)
            add(lumen,edge,color*1.012,61,uv,p.z)
            if !narrow {
                add(lumen,normalize(-n+edge*0.36),shade*0.52,61,uv,p.z)
                add(lumen+south*radii.y*1.53,-n,color*0.217,61,uv,p.z)
            }
        }
        let stride=UInt32(narrow ? 4:6)
        let core=start
        add(p+south*radii.y*(narrow ? 0.51:1.93),edge,color*(narrow ? 0.362:0.195),61,p.x,p.z)
        for k in 0..<count {
            let a=begin+stride*UInt32(k),b=begin+stride*UInt32((k+1)%count)
            // The visible, upper half is continued by the strip.
            if narrow || k>=half {face(a,b,b+1,a+1)}
            face(a+2,b+2,b+3,a+3)
            if !narrow {face(a+4,b+4,b+5,a+5)}
            i += [core,a+stride-1,b+stride-1]
        }
    }
    // A trimmed lower edge. Fine stems and the dark continuous bedding
    // behind them share the same tilted cut with a little local wear.
    private func thatchCut(_ x:Float,_ y:Float)->Float {
        -0.151-0.129*y+0.0032*sin(x*48+17*y)+0.0015*cos(x*87-22*y)
    }
    func thatch(_ level:Int,_ first:Bool) {
        var rng=RNG(seed:first ? 111:1993)
        let white=V(repeating:1)
        let pieces=[12,42,82,150][level],steps=[1,3,5,8][level]
        let half=[1,1,3,5][level]
        let columns=UInt32(half+1)
        // Staggered seams in the exposed ends along the drip line.
        let extra=first ? [8,29,120,214][level]:0
        for j in 0..<(pieces+extra) {
            let lip=j>=pieces
            let slot=lip ? j-pieces:j
            let pitch=0.295/Float(lip ? extra:pieces)
            let x=(Float(slot)+rng.r(0.13,0.87))*pitch-0.1475
            let trim=first ? rng.r(-0.006,0.005):rng.r(-0.137,0.008)
            let run:Float=lip ? 0.156:rng.r(0.49,0.592)
            let rad:Float=[0.017,0.0069,0.00326,0.00234][level]*rng.r(0.81,1.31)
            let skew=rng.r(-0.017,0.017),rise=rng.r(-0.009,0.018)
            let drift=rng.r(-0.009,0.008)
            let y=lip ? rng.r(-0.253,-0.009):rng.r(0.002,0.012)
            let gain=rng.r(0.617,1.084)
            let tone=V(gain,gain*rng.r(0.963,1.069),gain*rng.r(0.972,1.168))
            let straw=lip ? tone*0.731:tone
            let curl=rng.r(-0.32,0.36)
            let taper=P(-0.31+0.29*curl,-0.129+0.086*sin(x*29.1))
            let radius=P(rad,rad*(0.813+0.229*sin(173*x+rise*343)))
            let bottom=first ? thatchCut(x,y+rise-0.009)+trim:trim
            let foot=V(x,y+rise-0.009-radius.y,bottom)
            let height=rise-0.009
            func point(_ v:Float)->V {
                let h=1-v
                let bend=h*h*height
                let d=0.011*v+0.013*sin(.pi*v)
                return V(x+v*skew+h*v*4*drift,y+bend+d-radius.y,bottom+run*v)
            }
            let precise=level>=2
            for k in 0...(lip ? 1:steps) {
                let v=Float(k)/Float(steps)
                let p=point(v)
                let core=straw*(0.91+0.09*sin(v*3.41))
                for c in 0...half {
                    let angle=Float(c)*tau/Float(half*2)-0.5*Float.pi
                    let u=sin(angle),h=half==1 ? Float(0.73):cos(angle)
                    let d=P(u,h+curl*u)*radius
                    let q=p+V(d.x,d.y,k==0 ? dot(d,taper):0)
                    let nx:Float=half==1 ? u*0.284-curl:u-curl*h
                    let n=normalize(V(nx,h,-0.043))
                    let s=start
                    add(q,n,core,61,x+u*0.003,p.z)
                    if k>0 && c>0 {face(s-1-columns,s-1,s,s-columns)}
                }
            }
            if precise {
                culm(foot,point(1/Float(steps)),radius,taper,curl,straw,half,false,
                     tip:0.271+0.335*abs(cos(132*x-53*y)))
            }
        }
        if first {
            block(V(0,-0.124,-0.048),east*0.144,up*0.133,south*0.055,white*0.44,7)
            let cols=[0,0,19,45][level],rows=[0,0,16,35][level]
            for j in 0..<rows {
                for k in 0..<cols {
                    let u=(Float(k)+(j%2==0 ? 0.31:0.71)+rng.r(-0.23,0.23))/Float(cols)
                    let v=(Float(j)+rng.r(0.18,0.84))/Float(rows)
                    let x=0.291*u-0.1455,y=0.248*v-0.256
                    let p=V(x,y,thatchCut(x,y)+rng.r(-0.003,0.007))
                    let size=0.151/Float(cols)*rng.r(0.78,1.18)
                    let shade=rng.r(0.562,1.068)*(0.79+0.135*v)
                    let cut=P(rng.r(-0.28,0.24),rng.r(-0.33,0.09))
                    let tone=V(shade,shade*rng.r(0.91,1.07),shade*rng.r(0.93,1.08))
                    let radius=P(size,size*rng.r(0.53,1.18))
                    culm(p,p+south*max(0.009,-p.z-0.092),radius,cut,rng.r(-0.19,0.19),tone,
                         level==2 ? 2:4,true,tip:rng.r(0.227,0.646))
                }
            }
        }
    }

}
