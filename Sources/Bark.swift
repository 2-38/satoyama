import Foundation
import simd

extension Mesh {
    // Bole with a flared foot, taper and flutes. Its radial displacement is
    // evaluated in the same periodic coordinates at all four resolutions.
    func bole(_ level:Int,_ conifer:Bool) {
        let n=[10,18,46,112][level], count=[4,9,31,86][level]
        let material:Float=conifer ? 70:69
        let taper:Float=conifer ? 0.294:0.592
        let height:Float=conifer ? 1/0.62:1+2.45/1.32
        let upper:Float=conifer ? 0.032:0.218
        func at(_ a:Float,_ s:Float)->V {
            let lean=0.21*sin(s*4)-0.125*s
            let crease=a+0.037*sin(9*s+2*a)+lean*0.33
            let facet=0.05*sin(7*crease+0.4)+0.038*cos(5*crease-0.21)
            let curl=0.092*sin(s*8.3+a)+0.033*sin(s*17)
            let deep=pow(max(0,cos(6*a+0.37+0.18*sin(a*4))),4)
            let flare=pow(1-smooth(-0.01,conifer ? 0.15:0.46,s),2)
            let q=s<=1 ? 1-(1-taper)*sat(s):taper+(upper-taper)*(s-1)/(height-1)
            var r=q*(1+facet+0.036*cos(2*crease+1.3))
            r+=flare*(0.14+0.59*deep)
            let line=22*crease+3*curl+sin(5*a)
            r*=1+0.014*sin(line)+0.008*sin(47*crease+0.41+curl)
            let center=dir(s*3.85)*((conifer ? 0.047:0.136)*sin(s*Float.pi)*q)
            return center+dir(a)*r+up*s
        }
        let leader=max(2,count/2)
        for j in 0...(count+leader) {
            let f=Float(j)/Float(count)
            let foot=j==0 ? Float(-0.232):pow((f-1/Float(count))/(1-1/Float(count)),1.3)
            let t=j<=count ? foot:1+(height-1)*Float(j-count)/Float(leader)
            for k in 0...n {
                let a=tau*Float(k)/Float(n)
                let dx=at(a+0.018,t)-at(a-0.018,t)
                let dy=at(a,t+0.003)-at(a,t-0.003)
                let normal=normalize(cross(dx,dy))
                let shade:Float=0.63+0.37*smooth(-0.057,0.26,t)
                let p=at(a,t)
                let u=start
                add(p,normal,V(repeating:shade),material,Float(k)/Float(n),t)
                if k>0 && j>0 {
                    let b=u-UInt32(n+1)
                    face(b-1,b,u,u-1)
                }
            }
        }
        let tip=start,edge=tip-UInt32(n+1)
        add(up*height,up,V(repeating:1),material,0.5,height)
        for k in 0..<UInt32(n) {i += [tip,edge+k,edge+k+1]}
    }
    func baseOfTree(_ p:V,_ fork:V,_ r:Float,_ cedar:Bool) {
        let axis=fork-p
        let h=length(axis)
        let a=dot(p,V(3.19,11.2,5.47))
        let across=normalize(cross(axis,dir(a)))
        let front=normalize(cross(across,axis))
        fit(cedar ? .trunk:.bole,p,across*r,axis,front*r,V(repeating:1),
            size:r*2.7,bounds:h*(cedar ? 1.65:2.89)+r,phase:a,wind:r,offset:h)
    }
}
