import Foundation
import simd

extension Mesh {
    // Measure along body axes before banking and scaling for a coastal species.
    func gullMantle(_ band:Bool,_ large:Bool,_ level:Int,_ totalLength:Float,
                    _ white:V,_ slate:V,_ neck:AvianNeckPose) {
        let mark=i.count
        let frame=AvianFrame(origin:.zero,right:east,up:up,forward:south)
        let body=FeatherSection(rings:[
            F(-0.215,0.015,0,0),F(-0.182,0.009,0.033,0.027),
            F(-0.132,0.004,0.058,0.049),F(-0.063,0.000,0.072,0.066),
            F(0.009,0.000,0.076,0.078),F(0.072,0.008,0.069,0.072),
            F(0.117,0.014,0.051,0.054),F(0.152,0.023,0.041,0.045),
            F(0.178,0.038,0.025,0.026),F(0.19,0.042,0,0)])
        featherBody(body,frame,1,level,98) { p,y,_ in
            let chest=1-smooth(0.033,0.077,p.z+y*0.009)
            let tail=smooth(-0.153,-0.102,p.z+abs(p.x)*0.466)
            let saddle=chest*tail*smooth(0.237,0.477,y)
            return avianMix(white,slate,saddle)
        }
        let hf=neck.frame
        let cheek=FeatherSection(rings:[
            F(-0.086,-0.012,0,0),F(-0.057,-0.008,0.044,0.039),
            F(-0.025,-0.003,0.052,0.051),F(0.003,0,0.056,0.056),
            F(0.029,-0.004,0.049,0.051),F(0.05,-0.006,0.033,0.032),
            F(0.067,-0.007,0.015,0.016),F(0.071,-0.006,0,0)])
        featherBody(cheek,hf,1,level,99) { p,y,_ in
            let ear=length(P((p.y-0.008)*1.4,p.z+0.017))
            return white*(0.95+0.057*y+0.086*smooth(0.018,0.066,ear))
        }
        pelt(mark,"down",totalLength)
        if level>0 {
            for side:Float in [-1,1] {
                for j in 0..<11 {
                    let u=Float(j)/10
                    let seed=Float(j)*2.72
                    let n=avianSafeNorm(east*side*(0.89-u*0.71)+up*(0.35+u*0.86))
                    let a=V(0.068*side*(1-0.659*u),0.026+0.041*u,0.035-0.025*u)
                    let b=V((0.067-0.045*u)*side,0.008+0.041*u,-0.125+0.021*u+0.006*cos(seed))
                    let width=avianSafeNorm(cross(b-a,n))*0.0164
                    quill(a,b,width,n*0.0278,n,slate,slate*1.31,0.13,level,seed,0.64)
                }
            }
        }
        for s:Float in [-1,1] {
            let c=hf.point(V(0.0493*s,0.0115,0.024))
            if level>0 {
                birdEye(c,hf.dir(V(s,0.102,0.449)),hf.up,0.00661,
                        rgb(band ? 0xc8a453:0x9f9471),rgb(0xc65037))
            } else {oval(c,V(repeating:0.00765),rgb(0x1a1614),22,6)}
        }
        let root=V(0,-0.009,0.054)
        let end=V(0,-0.019,0.144)
        let gold=rgb(0xf1bb31)
        birdBill(hf,root,end,0.00544,0.009,gold,gold*0.923,level,
                 false,nil,0.0069,band ? 1:large ? 2:0)
    }
    func gullTail(_ level:Int,_ pitch:Float,_ spread:Float,_ white:V,_ band:Bool) {
        let axis=V(0,sin(pitch),-cos(pitch))
        let rise=V(0,cos(pitch),sin(pitch))
        let n=level==0 ? 3:6
        for side:Float in [-1,1] {
            for j in 0..<n {
                let u=(0.5+Float(j))/Float(n)
                let a=V(0.035*u*side,0.013,-0.13)
                let end=V(u*side*(0.087+0.061*spread),0.006-0.017*u*u,-0.13)
                let b=end+axis*(j==0 ? 0.158:0.158-0.019*u*u)
                let w=east*((0.146+0.077*spread)/Float(n))
                let k=v.count
                quill(a,b,w,rise*0.016,rise,white,rgb(0xfffdf2),0.23,level,u,1.92)
                if band {
                    for idx in k..<v.count {
                        let t=v[idx].c.w
                        let stripe=smooth(0.602,0.682,t)*(1-smooth(0.881,0.953,t))
                        let c=avianMix(v[idx].c.xyz,rgb(0x202128),stripe)
                        v[idx].c=F(c,t)
                    }
                }
            }
        }
    }
}
