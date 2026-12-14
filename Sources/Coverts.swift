import simd
import Foundation

// A contour section is (distance along the bird, axis height, half width,
// half height). All distances are normalized by 'unit'. A separate local
// frame follows the neck on turns, and the shoulder on a folded wing.
struct FeatherSection {
    let rings:[F]
    func ring(_ t:Float)->F {
        let last=rings.count-1
        let x=sat(t)*Float(last),j=min(last-1,Int(x))
        let a=rings[max(0,j-1)],b=rings[j],c=rings[j+1],d=rings[min(j+2,last)]
        let u=x-Float(j),k=u*u
        let first=b+(c-b)*(k*(3-2*u))
        return first+((c-a)*(u-k)+(b-d)*k)*(0.5*(1-u))
    }
    func point(_ t:Float,_ rad:Float)->V {
        let q=ring(t)
        return V(sin(rad)*max(0,q.z),q.y+cos(rad)*max(0,q.w),q.x)
    }
}

extension Mesh {
    func birdLevel(_ size:Float)->Int {
        guard let c=plumageView else {return 2}
        let rel=base-c.eye
        guard c.sees(rel,dot(rel,c.direction),size) else {return 0}
        let pixels=c.scale*size/max(0.042,length(rel))
        return pixels>239 ? 2:pixels>56 ? 1:0
    }
    func featherBody(_ contour:FeatherSection,_ frame:AvianFrame,_ unit:Float,
                     _ level:Int,_ material:Float,_ color:(V,Float,Float)->V) {
        let steps=[8,18,41][level],sides=[10,23,52][level]
        let stride=UInt32(sides+1)
        let basis=(0...sides).map { j -> P in
            let rad=tau*Float(j%sides)/Float(sides)
            return P(sin(rad),cos(rad))
        }
        for l in 0...steps {
            let t=Float(l)/Float(steps)
            let r=contour.ring(t)
            let d=contour.ring(t+0.001)-contour.ring(t-0.001)
            for j in 0...sides {
                let h=basis[j]
                let p=V(h.x*r.z,r.y+h.y*r.w,r.x)
                let axial=V(h.x*d.z,d.y+h.y*d.w,d.x)
                let lateral=V(h.y*max(r.z,0.001),-h.x*max(r.w,0.001),0)
                let n=avianSafeNorm(cross(axial,lateral),fallback:V(0,0,l==0 ? -1:1))
                let k=start
                let c=color(p,h.y,t)
                add(frame.point(p*unit),frame.dir(n),c,material,Float(j)/Float(sides),t)
                if j>0 && l>0 {face(k-1-stride,k-1,k,k-stride)}
            }
        }
    }

    // Two barbed halves, with a pale feather margin. Both edges retreat
    // behind the rachis. Pinning its tip preserves the measured span.
    func quill(_ a:V,_ b:V,_ width:V,_ bow:V,_ normal:V,_ pigment:V,_ rim:V,
               _ band:Float,_ level:Int,_ seed:Float,_ blunt:Float=0) {
        let rows=[3,6,15][level],cols=[2,4,8][level]
        let stride=UInt32(cols+1)
        let axis=avianSafeNorm(b-a)
        let side=avianSafeNorm(width)
        let extent=length(width)
        let n=avianSafeNorm(normal)
        let bias=0.197*sin(seed*61.3)
        let shade=0.91+0.075*cos(31.2*seed)
        for i in 0...rows {
            let u=Float(i)/Float(rows)
            let dome=4*u*(1-u)
            let center=avianMix(a,b,u)+dome*bow
            let fan=0.45+0.56*sin(2.06*u)
            let radius=fan*sqrt(max(0,1-pow(u,2.9+blunt*2.4)))
            let end=band*smooth(0.70+0.10*blunt,0.941,u)
            let shaft=avianSafeNorm((b-a)+bow*(4-8*u),fallback:axis)
            for j in 0...cols {
                let x=2*Float(j)/Float(cols)-1,ax=abs(x)
                let w=x*radius*(1+bias*x)
                let split=1-0.121*pow(ax,5)*max(0,sin(seed*29+u*42))
                let p=center+width*(w*split)-axis*(extent*abs(w)*0.44)-n*(0.28*extent*w*x)
                let left=0.31+0.66*smooth(0.32,0.97,x)
                let edge=smooth(0.62,1,ax)*left
                let c=avianMix(pigment*(shade+0.096*u),rim,max(end,edge))
                let slope=avianSafeNorm(n+side*(0.38*x)-axis*dot(n,shaft))
                let k=start
                add(p,slope,c,36,x,u)
                if i>0 && j>0 {face(k-stride-1,k-stride,k,k-1)}
            }
        }
    }

    // Rounded maxilla, gaping seam, a separate shallower mandible and
    // paired nares. 'end' is the distal tip of the upper mandible.
    func birdBill(_ frame:AvianFrame,_ root:V,_ end:V,_ width:Float,_ depth:Float,
                  _ upper:V,_ lower:V,_ level:Int,_ flat:Bool=false,_ nail:V?=nil,
                  _ curve:Float=0,_ gull:Int?=nil) {
        let rows=[5,11,27][level],sides=[6,12,28][level]
        let stride=UInt32(sides+1)
        let rise=depth*(flat ? 0.24:0.13)+curve
        for jaw:Float in [1,-1] {
            for i in 0...rows {
                let t=Float(i)/Float(rows)
                let u=t*(jaw>0 ? 1:flat ? 0.966:0.96)
                let c=avianMix(root,end,u)+up*(rise*4*u*(1-u))
                let taper:Float = flat ? (1.054+0.633*smooth(0.36,0.85,u))*sqrt(1-smooth(0.819,1,t)):pow(1-t,0.79)
                let hook:Float=gull == nil ? 0:smooth(0.57,0.851,u)*(1-smooth(0.849,1,u))
                let lobe:Float=gull == nil ? 0:smooth(0.51,0.778,u)*(1-smooth(0.769,0.96,u))
                let w=width*taper*(flat ? 1:1.48)*(1+1.36*hook)
                let scale:Float=jaw>0 ? (1+1.27*hook):(1+2.14*lobe)
                let h=depth*scale*(jaw>0 ? 1.39:0.774)*(flat ? 1.32-0.55*smooth(0.08,0.69,u):1.2)*pow(1-t,flat ? 0.27:0.64)
                for j in 0...sides {
                    let angle=Float(j%sides)*tau/Float(sides)
                    let x=cos(angle),y=sin(angle)
                    let dy=jaw*(h*(0.095+max(y,-0.098))+0.011*depth*(1-t))
                    let n=avianSafeNorm(V(x,y*jaw*(y<0 ? 2.74:1),0.121+0.14*t))
                    let z:Float = (flat ? 0.182:0.364)*depth
                    let pos=c+V(w*x,dy,-z*x*x*taper)
                    var tint=(jaw>0 ? upper:lower)*(0.48+0.52*smooth(0.01,0.32,y))
                    if let nail {tint=avianMix(tint,nail,smooth(0.77,0.815,u))}
                    if gull==1 {
                        let red=smooth(0.724,0.761,u)*(1-smooth(0.912,0.97,u))
                        tint=avianMix(tint,rgb(0x262321),smooth(0.531,0.59,u))
                        tint=avianMix(tint,rgb(0xda3529),red)
                    } else if gull==2 && jaw<0 {
                        let spot=smooth(0.541,0.682,u)*(1-smooth(0.813,0.89,u))
                        tint=avianMix(tint,rgb(0xc93826),spot)
                    }
                    let k=start
                    add(frame.point(pos),frame.dir(n),tint,102,x,t)
                    if i>0 && j>0 {face(k-stride-1,k-stride,k,k-1)}
                }
            }
        }
        if level>0 {
            for s:Float in [-1,1] {
                let u:Float=flat ? 0.37:0.29
                let q=avianMix(root,end,u)+up*(rise*4*u*(1-u))
                let center=q+V(s*width*(flat ? 0.852:0.911),depth*(flat ? 0.946:0.834),0)
                let z=frame.forward*(flat ? 0.39:0.49)*width
                let p=frame.point(center)
                strand([p-z,p,p+z],width*0.121,width*0.061,rgb(0x221e1c),22,8)
            }
        }
    }
}
