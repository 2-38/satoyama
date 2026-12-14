import simd
import Foundation

extension Watch {
    // The talons and bark use one profile, in metres above the forest floor.
    static func boleRadius(_ y:Float)->Float {
        let taper=0.144-0.0113*y
        return taper+0.0059*sin(4.07*y+0.35)+0.0016*sin(13.27*y)
    }
    static func barkSkin(_ a:Float,_ y:Float)->V {
        let radial=dir(a)
        let plain=abs(radial.x)
        let turns=a+0.083*cos(a*3+y*1.72)
        let furrow=0.0045*sin(7*turns+1.87*y)+0.0019*cos(21*turns+3.47*y)+0.00091*sin(51*turns+10.1*y)
        let flare=pow(1-smooth(-0.09,0.72,y),2)*(0.038+0.117*max(0,cos(5*a)))
        let radius=boleRadius(y)+flare+furrow*smooth(0.093,0.48,plain+max(0,radial.z))
        return up*y+radial*radius
    }
}

extension Mesh {
    func roostBole(_ level:Int) {
        let count=[18,34,67,160][level]
        let rows=[14,31,65,163][level]
        for j in 0...rows {
            let u=Float(j)/Float(rows)
            let y=u*4.47-0.18
            for k in 0...count {
                let t=Float(k)/Float(count),a=tau*t
                let p=Watch.barkSkin(a,y)
                let r=Watch.barkSkin(a+0.011,y)-Watch.barkSkin(a-0.011,y)
                let v=Watch.barkSkin(a,y+0.003)-Watch.barkSkin(a,y-0.003)
                let n=avianSafeNorm(cross(r,v))
                let b=start
                let streak=0.922+0.091*cos(23*a+y*1.46)
                let shade=(0.59+0.41*smooth(-0.11,0.366,y))*streak
                add(p,n,V(repeating:shade),69,t,y)
                if k>0 && j>0 {
                    let q=b-UInt32(count+1)
                    face(q-1,q,b,b-1)
                }
            }
        }
    }
    func riverBough() {
        // The bird faces -X. Its two feet straddle a horizontal branch
        // running along Z, each toe curling over the cylinder.
        let b=V(2.932,1.024,5.289),c=V(2.766,1.216,5.309)
        let root=V(2.674,1.2713,5.2)
        let f=root+V(-0.063,0.008,-0.153)
        let sprig=root+V(-0.201,-0.046,-0.397)
        if instanced {
            fit(.divingPerch,root,east,up,south,V(repeating:1),
                size:0.35,bounds:1.14,phase:1.42,wind:1,offset:1,info:1)
        } else {
            rod(V(3.27,0.42,5.133),c,0.047,0.019,bark,23)
            rod(c,root+south*0.055,0.019,0.013,bark,23)
            rod(root+south*0.055,root-south*0.063,0.013,0.012,bark,23)
        }
        twig(f,f+V(-0.077,-0.076,0.015),0.0056,0.001)
        let spur=V(2.691,1.178,5.474)
        twig(c,spur,0.012,0.0062)
        twig(spur,spur+V(0.027,0.04,0.034),0.0062,0.0017)
        sprout(sprig,sprig+V(-0.137,-0.174,-0.181),rgb(0x778936))
        sprout(b,b+V(-0.25,0.01,0.421),rgb(0x64883e))
    }
}
