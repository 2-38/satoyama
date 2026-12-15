import Foundation
import simd

// The sedge is laid over the very same shell that casts the face shadow.
// Brim coordinates are relative to (0, 0.85, -0.012) in the posed figure.
enum Kasa {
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
    func mountKasa(_ shell:Int) {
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
