import Foundation
import simd

extension Mesh {
    func gaff(_ level:Int) {
        let n=[9,18,46,117][level],rows=[9,20,54,128][level]
        let color=rgb(0x714127),sail=rgb(0xfff5d7),rope=rgb(0xd8b785)
        let sides=[6,10,14,21][level]
        let foot=V(0,0.234,0.105), head=V(0,3.625,0.105)
        rod(foot,head,0.061,0.032,color,104,sides)
        let edge=V(0,1.133,1.97),tip=V(0,2.76,1.543)
        let heel=V(0,1.116,0.105), peak=V(0,3.34,0.105)
        rod(heel,edge,0.027,0.018,color,104,sides)
        rod(peak,tip,0.025,0.021,color,104,sides)
        for s:Float in [-1,1] {
            let post=V(0.681*s,0.446,-0.463)
            hawser([post,V(0.25*s,2.2,-0.122),head-up*0.238],0.0095,rope,level)
            if level>1 {
                let axis=normalize(head-post)
                deckEye(post+axis*0.13,east,0.037,0.008,rgb(0x42342c),109,18,7)
                rod(post,post+axis*0.078,0.026,0.021,color,104,12)
            }
        }
        hawser([head-up*0.031,V(0,2.453,1.184),V(0,0.796,2.29)],0.0095,rope,level)
        hawser([head-up*0.041,tip],0.0078,rope,level)
        func cloth(_ u:Float,_ v:Float)->V {
            let a=heel+(edge-heel)*(u*0.916+0.049)+up*0.039
            let b=peak+(tip-peak)*(u*0.9+0.051)-up*0.042
            let belly=sin(u*Float.pi)*sin(v*Float.pi)
            let pleat=cos(6*tau*u)
            let bias=0.272*belly-0.097*belly*(u-0.42)
            let pull=0.014*pleat*belly-0.025*u*u*sin(v*Float.pi)
            return a+(b-a)*v+east*(bias+pull)
        }
        for j in 0...rows {
            let v=Float(j)/Float(rows)
            for k in 0...n {
                let u=Float(k)/Float(n)
                let p=cloth(u,v)
                let a=cloth(u+0.001,v)-cloth(u-0.001,v)
                let b=cloth(u,v+0.001)-cloth(u,v-0.001)
                let idx=start,stride=UInt32(n+1)
                add(p,normalize(cross(b,a)),sail,108,u,v)
                if j>0 && k>0 {face(idx-stride-1,idx-stride,idx,idx-1)}
            }
        }
        if level>0 {
            for j in 0...6 {
                let u=Float(j)/6
                for v:Float in [0,1] {
                    let p=cloth(u,v)
                    let d=v==0 ? Float(-1):1
                    deckEye(p+up*0.014*d,south,0.043,0.004,rope,107,level>1 ? 18:7,6)
                }
            }
            for j in 0...8 {
                let p=cloth(0,Float(j)/8)
                deckEye(p-south*0.042,up,0.059,0.0048,rope,107,level>1 ? 20:8,6)
            }
            for j in 0...1 {
                let edge=(0...rows).map { k in cloth(Float(j),Float(k)/Float(rows)) }
                strand(edge,0.008,0.008,rope,107,7)
            }
            for j in 0..<7 {
                let y=Float(j)*0.0175
                deckEye(up*y+heel-up*0.11,up,0.053,0.009,rope,107,sides,7)
            }
            if level>1 {
                // Halyard coiled around the bitt and laid down on deck.
                let coil=(0...192).map { k->V in
                    let u=Float(k)/192, a=u*6*tau
                    return V(0.386,0.251,-0.335)+dir(a)*(0.054+0.115*u)+up*(0.007*u)
                }
                hawser(coil,0.0087,rope,level)
                let p=V(0.548,0.26,-0.35)
                rod(p,p+up*0.277,0.042,0.036,color,104,sides)
                hawser([p+up*0.23,heel-east*0.011,peak-east*0.036],0.007,rope,level)
                let oarA=V(-0.376,0.541,-1.922), oarB=V(-0.681,0.49,0.609)
                rod(oarA,oarB,0.016,0.023,rgb(0x915538),104,sides)
                block(V(-0.692,0.49,0.75),east*0.072,up*0.011,south*0.233,color,104)
                for z:Float in [-1.76,0.38] {
                    let u=(z+1.922)/2.531
                    let p=oarA+(oarB-oarA)*u
                    deckEye(p,south,0.034,0.005,rope,107,20,6)
                    rod(p-east*0.028,p-east*0.028-up*0.125,0.011,0.009,color,104,9)
                }
            }
        }
    }
}
