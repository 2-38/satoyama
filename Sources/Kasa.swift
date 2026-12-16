import Foundation
import simd

// The sedge is laid over the very same shell that casts the face shadow.
// Brim coordinates are relative to (0, 0.85, -0.012) in the posed figure.
enum Kasa {
    struct Mount {let shell:Int,knot:Int?}
    static let chin=V(0,0.588,0.079)
    static let hatBase=V(0,0.85,-0.012)
    static func ear(_ side:Float)->V {surface(0.122,side*1.145,true).0}
    static func lift(_ a:Float,_ d:V,_ f:Float)->Float {
        let ripple=0.004*sin(2*a+0.18)+0.0015*cos(5*a)+0.002*sin(3*a+0.45)
        return 0.012*d.z+0.004*d.x+ripple*f
    }
    static func point(_ a:Float,_ r:Float,_ y:Float)->V {
        let d=dir(a),f=r/0.276
        return V(d.x*r,y-0.85+f*lift(a,d,f),d.z*r*1.025)
    }
    static let bottom=point(0,0.276,0.800)
    static let axes=simd_float3x3(columns:(point(tau/4,0.276,0.800)-bottom,
        point(tau/2,0.276,0.800)-bottom,point(0,0.022,0.946)-bottom)).inverse
    static let face:[P]=[P(0.022,0.946),P(0.033,0.941),P(0.051,0.932),P(0.109,0.896),
                           P(0.178,0.853),P(0.241,0.817),P(0.251,0.812),P(0.270,0.803)]
    static let underside=[P(0.028,0.929),P(0.106,0.887),P(0.175,0.844),P(0.239,0.809),P(0.270,0.796)]
    static func surface(_ r:Float,_ a:Float,_ back:Bool)->(V,V) {
        let profile=back ? underside:face
        var i=0
        while i+2<profile.count && r>profile[i+1].x {i+=1}
        let h=profile[i],b=profile[i+1]
        let slope=(b.y-h.y)/(b.x-h.x)
        let d=dir(a)
        let n=normalize(up-d*(slope+lift(a,d,r/0.276)/0.276))
        return (point(a,r,h.y+(r-h.x)*slope),back ? -n:n)
    }
}
extension Mesh {
    func mountKasa(_ mount:Kasa.Mount) {
        let shell=mount.shell
        // Sample three points on the posed brim and one on the crown.
        // The basis includes the hereditary head width, stature, look
        // rotation and the forward lean during lifting and drinking.
        let rim=shell+11*73
        let o=v[rim].p.xyz
        let frame=simd_float3x3(columns:(v[rim+18].p.xyz-o,v[rim+36].p.xyz-o,v[shell].p.xyz-o))*Kasa.axes
        let (x,y,z)=frame.columns
        let origin=o-frame*Kasa.bottom
        let placement=Placement(anchor:F(origin,0),x:F(x,0),y:F(y,0),z:F(z,0),tint:F(repeating:1))
        let scale=max(length(x),max(length(y),length(z)))
        parts.append(Fitting(shape:.kasa,transform:placement,size:0.55*scale,radius:0.34*scale))
        guard let marker=mount.knot else {return}
        // The upper ends pass through the underside at +/- 1.145 rad.
        // Shear about their common line to follow the chin, keeping
        // both ends fastened even on long faces or during a deep bow.
        let chin=v[marker].p.xyz
        let p=Kasa.ear(1),q=Kasa.ear(-1)
        let slope=(p.y-q.y)/(p.x-q.x)
        let local=Kasa.chin-Kasa.hatBase
        let change=(chin-(origin+frame*local))/(local.y-p.y+slope*p.x)
        let across=x-change*slope,axis=y+change
        let cord=Placement(anchor:F(chin,0),x:F(across,0),y:F(axis,0),z:F(z,0),tint:F(repeating:1))
        let extent=max(scale,max(length(axis),length(across)))
        parts.append(Fitting(shape:.hatCord,transform:cord,size:0.327*extent,radius:0.357*extent))
    }
    func weaveHat(_ level:Int) {
        // Paired cords wrap the rolled edge. The twists make a full
        // number of turns so neither end of the binding hangs in the air.
        let cane=rgb(0xb0824b),pith=rgb(0xc6a269),reed=rgb(0xba9456)
        let samples=[72,352,704,1760][level]
        let crossCount=level<2 ? 4:7
        for side:Float in [-1,1] {
            let k=start, step=UInt32(crossCount)
            for j in 0...samples {
                let a=tau*Float(j)/Float(samples),d=dir(a)
                let h=Float(176)*a
                let c=side*(0.00205*cos(h)*d+0.00205*sin(h)*up)
                let center=Kasa.point(a,0.275,0.7996)+c
                for t in 0..<crossCount {
                    let theta=tau*Float(t)/Float(crossCount)
                    let n=d*cos(theta)+up*sin(theta)
                    add(center+n*0.00247,n,side>0 ? cane:reed,86+0.00247*20,cos(theta),a*0.275)
                    if j>0 {
                        let b=k+UInt32(j*crossCount)
                        let p=b+UInt32(t),q=b+UInt32((t+1)%crossCount)
                        face(p-step,q-step,q,p)
                    }
                }
            }
        }
        if level==0 {return}
        // A stitched, domed button closes the ends of the inner reeds.
        let button=[0,48,96,192][level]
        let first=start
        for j in 0...14 {
            let t=Float(j)/14
            let r=0.00019+0.033*t
            let y=0.955-0.016*t*t
            for k in 0...button {
                let angle=Float(k)*tau/Float(button)
                let dark=cos(38*angle+1.1*t)
                let crest=0.00043*t*dark
                let loc=Kasa.point(angle,r,y+crest)
                let n=normalize(up+dir(angle)*t-cross(up,dir(angle))*(0.34*sin(38*angle+1.1*t)))
                add(loc,n,cane*(1.04+0.09*dark),86+r*(20/38),sin(angle*38),r)
                if j>0 && k>0 {
                    let s=UInt32(button+1),a=first+UInt32(j)*s+UInt32(k)
                    face(a-s-1,a-s,a,a-1)
                }
            }
        }
        let warps=[0,64,114,192][level]
        let rings=[0,22,37,56][level]
        let density=[0,2,3,5][level]
        let across=[0,2,3,5][level]
        let stride=UInt32(across+1)
        let pitch:Float=0.239/Float(rings)
        func reedEdge(_ p:V,_ n:V,_ lateral:V,_ radius:Float,_ span:Float,_ col:V,_ join:Bool) {
            for k in 0...across {
                let t=2*Float(k)/Float(across)-1
                let h:Float=0.00052*(1-t*t)-0.00016*pow(t,8)
                let q=p+lateral*(t*radius)+n*h
                let outward=normalize(n+lateral*(t*(0.29+0.65*pow(t,6))))
                add(q,outward,col*(1-0.116*t*t),86+20*radius,t,span)
                if join && k>0 {
                    let j=start-1
                    face(j-stride-1,j-stride,j,j-1)
                }
            }
        }
        for back in [false,true] {
            let c=back ? pith*0.896:reed
            for j in 0..<warps {
                let a=Float(j)*tau/Float(warps)
                let hue=c*(1+0.069*sin(45*a)+0.048*cos(77*a))
                let lateral=cross(up,dir(a))
                let shift:Float=j.isMultiple(of:2) ? 1:-1
                for k in 0...density*rings {
                    let f=Float(k)/Float(density)
                    let r=0.032+f*pitch
                    let (p,n)=Kasa.surface(r,a,back)
                    let over=shift*cos(.pi*f)
                    let center=p+n*(0.00135+0.00076*over)
                    let width=r*tau*0.451/Float(warps)
                    reedEdge(center,n,lateral,width,r,hue*(0.98+0.061*over),k>0)
                }
            }
            for j in 0...rings {
                let r=0.032+Float(j)*pitch
                let hue=c*(1.035+0.058*sin(Float(j)*32.83))
                let shift:Float=j.isMultiple(of:2) ? -1:1
                for k in 0...density*warps {
                    let f=Float(k)/Float(density)
                    let a=tau*f/Float(warps)
                    let (p,n)=Kasa.surface(r,a,back)
                    let lateral=cross(cross(up,dir(a)),n)
                    let over=shift*cos(.pi*f)
                    let center=p+n*(0.00135+0.00077*over)
                    reedEdge(center,n,lateral,pitch*0.467,r*a,hue*(0.98+0.067*over),k>0)
                }
            }
        }
    }
}

extension Kasa {
    // Control points in mm, relative to the knot. Each strand passes
    // over the other, then tucks under it before emerging on its own
    // side. The loose ends have different lengths and curvatures.
    static func path(_ s:Float)->[V] {
        let start=Kasa.ear(s)+Kasa.hatBase-Kasa.chin
        let tail=s>0 ? [V(8,-16,6),V(11,-24,12),V(10,-29,14),V(9,-33,14)]:
                          [V(10,-15,9),V(15,-19,11),V(20,-24,12)]
        let points=[V(89,153,-32),V(70,80,-28),V(59,50,-24),V(47,30,-18),
                    V(32,15,-9),V(19,7,-3),V(10,4,0),
                    V(4,3,2.7*s),V(-3,2,3.3*s),V(-6,-1,1.2*s),
                    V(-3,-4,-2.8*s),V(2,-5,-3.1*s),V(6,-8,0)]+tail
        return [start]+points.map{V(s*$0.x,$0.y,$0.z)*0.001}
    }
}

extension Mesh {
    // Three plies laid along a single bent axis. Integrating arc length
    // keeps the pitch of the twist constant at the small loops where
    // a chord measured between control points would be much shorter.
    func weaveCord(_ level:Int) {
        let step:[Float]=[0.024,0.0068,0.0021,0.00084]
        let sectors=[5,7,5,9][level],lanes=level<2 ? 1:3
        let color=[rgb(0x825c38),rgb(0x946e47),rgb(0x775435)]
        for sign:Float in [-1,1] {
            let guide=Kasa.path(sign)
            var path=[V]()
            var walk=[Float]()
            for k in 0..<(guide.count-1) {
                let a=guide[k],b=guide[k+1]
                let prev=k==0 ? b-a:a-guide[k-1]
                let next=k+2==guide.count ? b-a:guide[k+2]-b
                let d=distance(a,b),direction=(b-a)/d
                let c=normalize(direction+normalize(prev))*min(d,length(prev)*1.5)
                let e=normalize(direction+normalize(next))*min(d,length(next)*1.5)
                let count=max(k<6 ? 1:2,Int(ceil(d/step[level])))
                for j in 0..<count {
                    let t=Float(j)/Float(count),u=1-t
                    let p=a+(b-a)*(t*t*(3-2*t))+(c*u-e*t)*(u*t)
                    if let q=path.last,let s=walk.last {walk.append(s+distance(p,q))}
                    else {walk.append(0)}
                    path.append(p)
                }
            }
            let tip=guide.last!
            walk.append(walk.last!+distance(path.last!,tip))
            path.append(tip)
            // Parallel transport avoids a flip as the cord doubles back
            // through the other loop. Both tips are bound, then fray.
            var x=south
            var across=[V](),tangents=[V]()
            for j in path.indices {
                let tangent=normalize(path[min(j+1,path.count-1)]-path[max(0,j-1)])
                if j>0 {x=simd_quatf(from:tangents[j-1],to:tangent).act(x)}
                x=normalize(x-tangent*dot(x,tangent))
                across.append(x);tangents.append(tangent)
            }
            for ply in 0..<lanes {
                let index=start
                let hue=color[ply]
                var strand=[V](),radial=[V]()
                for j in path.indices {
                    let a=sign*(0.49+walk[j]*(tau/0.0146))+Float(ply)*(tau/3)
                    let r=across[j]*cos(a)+cross(tangents[j],across[j])*sin(a)
                    radial.append(r)
                    let left=walk.last!-walk[j]
                    let loose:Float=0.0014*(1-smooth(0,0.0059,left))
                    strand.append(path[j]+r*(lanes==1 ? 0:0.00129+loose))
                }
                for j in strand.indices {
                    let d=normalize(strand[min(j+1,path.count-1)]-strand[max(0,j-1)])
                    let v=normalize(cross(d,radial[j])),u=cross(v,d)
                    let left=walk.last!-walk[j]
                    let narrow=0.89+0.11*smooth(0,0.043,left)
                    let finish=(lanes==1 ? 0.07:0.02)+0.98*smooth(0,0.0036,left)
                    let radius=(lanes==1 ? 0.00250:0.00130)*narrow*finish
                    for t in 0..<sectors {
                        let a=Float(t)*tau/Float(sectors)
                        let n=u*cos(a)+v*sin(a)
                        let cavity:Float=lanes==1 ? 1:0.82+0.21*cos(a)
                        let tint=hue*(cavity*(0.991+0.044*sin(walk[j]*353)))
                        add(strand[j]+n*radius,n,tint,86+20*radius,sin(a),walk[j])
                        if j>0 {
                            let s=UInt32(sectors),k=index+UInt32(j)*s
                            let p=k+UInt32(t),q=k+UInt32((t+1)%sectors)
                            face(p-s,q-s,q,p)
                        }
                    }
                }
            }
        }
    }
}
