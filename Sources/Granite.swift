import Foundation
import simd

extension Mesh {
    func gardenLantern(_ level:Int) {
        let sides=[12,26,48,104][level]
        let granite=V(0.83,0.85,0.804)
        func turning(_ profile:[P],_ canopy:Bool=false,_ carved:Bool=false) {
            for j in profile.indices {
                let s=profile[j]
                let prev=profile[max(0,j-1)],next=profile[min(j+1,profile.count-1)]
                let tangent=normalize(next-prev)
                for step in 0...sides {
                    let a=tau*Float(step)/Float(sides),d=dir(a)
                    let ripple=sin(a*5.0+13*s.y)+0.58*cos(a*10.0+s.y*14)
                    let e=pow(abs(cos(2*a-1.57)),4)
                    let fin=carved ? 0.007*pow(max(0,sin(a*8+0.423)),4):0
                    let fold=canopy ? 0.041*e*smooth(0.135,0.39,s.x):0
                    let r=s.x*(1+0.0061*ripple)+fin+fold
                    let h=s.y+fold*0.92+0.0014*sin(5*a+0.624)*(1-smooth(0.25,0.43,s.x))
                    let n=normalize(d*tangent.y-up*tangent.x)
                    let k=start
                    let v=granite*(0.91+0.085*n.y+0.062*sin(38.6*s.y))
                    add(d*r+up*h,n,v,80)
                    if j>0 && step>0 {
                        let first=k-UInt32(sides+1)
                        face(first-1,first,k,k-1)
                    }
                }
            }
            for (idx,sign):(Int,Float) in [(0,-1),(profile.count-1,1)] {
                let end=start,first=end-UInt32((profile.count-idx)*(sides+1))-(idx>0 ? 1:0)
                add(up*profile[idx].y,up*sign,granite,80)
                for k in 0..<UInt32(sides) {i += [end,first+k,first+k+1]}
            }
        }
        if level==0 {
            rod(.zero,up*0.17,0.265,0.211,granite,80,8)
            rod(up*0.13,up*0.79,0.119,0.098,granite,80,8)
            rod(up*0.725,up*0.891,0.128,0.262,granite,80,8)
            rod(up*1.206,up*1.379,0.389,0.112,granite,80,8)
        } else {
            turning([P(0.278,-0.021),P(0.29,0.03),P(0.28,0.098),P(0.242,0.124),
                     P(0.238,0.155),P(0.203,0.179),P(0.158,0.187),P(0.133,0.211)])
            turning([P(0.128,0.193),P(0.135,0.218),P(0.126,0.239),P(0.116,0.243),P(0.104,0.278),
                     P(0.093,0.624),P(0.107,0.653),P(0.12,0.664),P(0.127,0.693),
                     P(0.12,0.704),P(0.115,0.711),P(0.12,0.733)],false,true)
            turning([P(0.128,0.709),P(0.163,0.733),P(0.205,0.777),P(0.235,0.795),P(0.237,0.813),
                     P(0.222,0.836),P(0.231,0.842),P(0.278,0.844),P(0.274,0.871),
                     P(0.263,0.887),P(0.247,0.894)])
            turning([P(0.207,1.169),P(0.251,1.178),P(0.262,1.189),P(0.26,1.203),
                     P(0.313,1.214),P(0.38,1.219),P(0.389,1.234),P(0.375,1.245),
                     P(0.303,1.258),P(0.223,1.288),P(0.168,1.323),P(0.113,1.377),P(0.085,1.396)],true)
        }
        turning([P(0.079,1.369),P(0.096,1.397),P(0.092,1.408),P(0.067,1.421),
                 P(0.081,1.451),P(0.077,1.481),P(0.061,1.502),P(0.032,1.524),P(0.009,1.556)])
        box(up*1.036,V(0.257,0.291,0.257),rgb(0xf5d293),6)
        for x:Float in [-1,1] {for z:Float in [-1,1] {
            let o=V(x*0.142,1.033,z*0.142)
            extrusion(o,up*0.15,east*0.035,south*0.035,0.0094,granite,80,[0,1,4,10][level])
        }}
        if level==0 {return}
        for j in 0..<4 {
            let z=dir(Float(j)*tau/4),x=cross(up,z)
            for sign:Float in [-1,1] {
                let q=z*0.137+up*(1.036+sign*0.127)
                extrusion(q,x*0.113,z*0.016,up*0.022,0.0041,granite*0.92,80,level)
            }
            for h in -2...2 {
                let q=z*0.134+up*1.037+x*(0.037*Float(h))
                extrusion(q,up*0.123,x*0.0045,z*0.0061,0.0022,V(0.135,0.094,0.052),7,level)
            }
            for sign:Float in [-1,1] {
                let q=z*0.142+up*(1.036+sign*0.074)
                extrusion(q,x*0.115,up*0.0041,z*0.0034,0.0016,V(0.17,0.117,0.086),7,level)
            }
        }
    }
}
