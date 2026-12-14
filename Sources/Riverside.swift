import Foundation
import simd

extension Mesh {
    // Eroded crown with a small common tangent under both sets of toes.
    // The feet remain on the same water-worn shelf at every LOD.
    func shelfRock(_ level:Int) {
        let n=[12,28,64,132][level]
        let rings=[8,14,31,67][level]
        func point(_ az:Float,_ lat:Float)->V {
            let r=cos(lat),h=sin(lat)
            let edge=0.093*cos(3*az+0.7)+0.057*sin(5*az-0.57)+0.026*cos(9*az+lat*2.7)
            let facet=(1+edge*r)*r
            let x=sin(az)*facet,z=cos(az)*facet
            let crack=0.048*pow(max(0,cos(x*9+z*5.2+h)),9)
            let worn=0.041*sin(x*8.7+z*10.4)+0.013*cos(x*14.8-13.3*z)
            let ridge=0.072*z-0.21*x*x+h-1+edge*r*0.44+worn-crack
            let y=ridge*0.516*smooth(0.147,0.43,r+max(0,-h))
            return V(x,y,z)
        }
        for j in 0...rings {
            let lat=(Float(j)/Float(rings)-0.5)*Float.pi
            for k in 0...n {
                let az=tau*Float(k%n)/Float(n)
                let p=point(az,lat)
                let a=point(az+0.012,lat)-point(az-0.012,lat)
                let b=point(az,lat+0.009)-point(az,lat-0.009)
                let normal=j==0 ? -up:j==rings ? up:avianSafeNorm(cross(a,b))
                let m=start
                add(p,normal,V(repeating:1),73,0,0.91)
                if k>0 && j>0 {
                    let s=UInt32(n+1)
                    face(m-s-1,m-s,m,m-1)
                }
            }
        }
    }
    func wagtailShelf(_ point:V) {
        pose()
        let root=V(point.x,0.19,point.z)
        if !instanced {oval(root-0.221*up,V(0.264,0.221,0.238),stone,3);return}
        let yaw=point.z*2.32
        let z=dir(yaw)
        fit(.shelfRock,root,0.217*cross(up,z),0.53*up,0.273*z,rgb(0x777564),
            size:0.48,bounds:0.656,phase:yaw,info:0.77)
        var random=RNG(seed:point.z>0 ? 540:389)
        for j in 0..<7 {
            let radius=random.r(0.052,0.16)
            let side=dir(Float(j)*2.421+random.r(-0.24,0.24))
            let offset=V(0.144,-0.351,0)+side*random.r(0.106,0.342)
            let center=root+offset+0.51*radius*up
            rock(center,V(1,1.18,1.25)*radius,rgb(0x9e8c71),0.38,3)
        }
    }
    // Fissures, lenticels and a tapered tip. The two endpoints do
    // not move when the upper rings resolve during a slow camera push.
    func perchGrain(_ level:Int) {
        let sides=[7,13,34,75][level],rings=[3,9,26,64][level]
        for j in 0...rings {
            let h=Float(j)/Float(rings)
            for k in 0...sides {
                let t=Float(k%sides)/Float(sides)
                let a=tau*t
                let crease=a+0.038*sin(8*h+3*a)
                let wear=0.015*sin(21*crease)+0.012*cos(16*a+22*h)
                let knot=0.039*sin(a*4+h*2.31)+0.053*cos(3*crease+7*h)
                let radius=1+wear+knot
                let radial=dir(a)
                let tangent=cross(up,radial)
                let n=normalize(radial-tangent*(0.149*cos(21*crease)+0.108*sin(3*a+7*h)))
                let p=radial*radius+up*h
                let m=start
                add(p,n,V(repeating:1),103,Float(k)/Float(sides),h)
                if j>0 && k>0 {
                    let s=UInt32(sides+1)
                    face(m-1-s,m-s,m,m-1)
                }
            }
        }
        let k=start
        add(up,up,V(repeating:1),103,0.5,1)
        for j in 0..<UInt32(sides) {i += [k,k-j-2,k-j-1]}
    }
    func twig(_ a:V,_ b:V,_ r:Float,_ tip:Float,_ tint:V=V(repeating:1)) {
        if !instanced {rod(a,b,r,tip,bark,23);return}
        let y=b-a
        let x=avianSafeNorm(cross(y,abs(y.y)>0.83*length(y) ? south:up))
        let z=avianSafeNorm(cross(x,y))
        let range=length(y)
        fit(.twig,a,r*x,y,r*z,tint,size:max(3.6*r,0.176*range),
            bounds:range+2*r,phase:dot(a,V(5.21,3.52,7.1)),wind:r,offset:range,info:tip/r)
    }
    func sprout(_ a:V,_ end:V,_ color:V) {
        let z=end-a,l=length(z)
        twig(a,end,l*0.014,l*0.004)
        if !instanced {return}
        let x=avianSafeNorm(cross(z,up))
        let n=avianSafeNorm(cross(z,x))
        fit(.spray,a,x*l*0.44,n*l*0.33,z,color,size:l*0.71,bounds:l*1.3,phase:end.y*3.5,wind:0.038*l)
    }
    func perchFork(_ start:V,_ branch:V,_ tit:Bool) {
        let joint=branch-east*0.081
        let waist=avianMix(start,joint,0.59)-0.024*up+south*0.036
        if instanced {
            fit(tit ? .winterPerch:.oakPerch,branch,east,up,south,V(repeating:1),
                size:0.327,bounds:1.17,phase:branch.x,wind:1,offset:1,info:1)
        } else {
            twig(start,waist,0.028,0.017)
            twig(waist,joint,0.017,0.0082)
            twig(joint,branch+east*0.058,0.0082,0.0079)
        }
        let a=branch+east*0.054
        let b=branch+V(0.099,0.011,-0.094)
        let c=branch+V(0.112,0.015,-0.218)
        twig(a+V(0.026,0.003,-0.026),a+V(0.042,0.026,-0.038),0.0035,0.00079)
        let t=branch-V(0.052,0,0)
        twig(t,t+V(-0.008,0.018,0.005),0.0034,0.00087)
        twig(b,b+V(0.043,-0.007,-0.04),0.0021,0.0009)
        if !tit {
            sprout(c,c+V(-0.131,0.118,-0.18),rgb(0x7c9737))
            sprout(waist,waist+V(0.171,-0.046,0.162),rgb(0x7c9336))
            sprout(b,b+V(0.132,-0.097,-0.068),rgb(0x9aab53))
        } else {
            twig(waist,waist+V(0.19,-0.05,0.275),0.009,0.0013)
            twig(c,c+V(-0.09,0.063,-0.107),0.0018,0.0005)
        }
    }
}
