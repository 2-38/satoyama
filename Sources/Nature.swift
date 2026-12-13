import Foundation
import simd

let bark=rgb(0x634331), stone=rgb(0x999388), timber=rgb(0x77452b)
extension Mesh {
    func terrain(){
        let radius=218
        func axis(_ j:Int)->Float {
            let a=Float(abs(j))
            return (j<0 ? -1:1)*(a*0.22+pow(max(0,a-150)*0.18,2))
        }
        for j in -radius...radius {
            for l in -radius...radius {
                let p=P(axis(l),axis(j)), d:Float=0.12
                let dx=ground(p+P(d,0))-ground(p-P(d,0)), dz=ground(p+P(0,d))-ground(p-P(0,d))
                let near=abs(p.y)<1.32 && abs(p.x)<12
                let n=normalize(V(-dx,d*2,-dz))
                let shade=0.88+0.12*sin(p.x*1.8+p.y)*cos(p.y)
                let k=start, w=UInt32(radius*2+1)
                add(V(p.x,ground(p),p.y),n,V(near ? 1:0,shade,smooth(1.7,2.65,bank(p))),1)
                if j > -radius && l > -radius { face(k-w-1,k-w,k,k-1) }
            }
        }
    }
    func blade(_ root:V,_ tip:V,_ width:V,_ col:V,_ sway:Float) {
        let n=normalize(up*0.8+normalize(width)*0.32)
        let k=start
        add(root-width,n,col*0.55,4)
        add(root+width,n,col*0.55,4)
        add(tip,n,col,4,sway)
        i += [k,k+1,k+2]
    }
    func foliage(_ p:V,_ size:V,_ color:V,_ clusters:Int,_ rng:inout RNG) {
        for _ in 0..<clusters {
            let d=dir(rng.r(0,tau)), y=rng.r(-0.85,0.95)
            let o=p+(d*sqrt(1-y*y)+up*y)*size*rng.r(0.32,1)
            let a=dir(rng.r(0,tau)), n=normalize(d+up*(1.1+y))
            let c=color*rng.r(0.76,1.19)*(0.88+y*0.21)
            let r=size.x*rng.r(0.36,0.73)
            let axis=normalize(o-p+up*0.17)
            let tip=o+axis*r*0.57, stem=o-axis*r*0.5
            let width=normalize(cross(axis,a+up*0.6))*r*0.47
            let k=start
            add(stem-width,n,c,14,0.023,1)
            add(stem+width,n,c,14.4,0.023,1)
            add(tip+width,n,c,14.4,0.064,0)
            add(tip-width,n,c,14,0.064,0)
            face(k,k+1,k+2,k+3)
            if length(stem-p)>0.18 { rod(p,stem,0.005,0.002,bark,2,3) }
        }
    }
    func maple(_ p:V,_ scale:Float,_ col:V,_ rng:inout RNG){
        let fork=p+V(0.22,1.32,0.12)*scale
        rod(p-up*0.3,fork,0.26*scale,0.135*scale,bark,2)
        rod(fork,fork+up*2.45*scale,0.146*scale,0.053*scale,bark,2)
        for j in 0..<11 {
            let d=dir(Float(j)*2.4), reach=scale*rng.r(1.2,2.25)
            let start=fork+up*scale*Float(j)*0.215
            let mid=start+(up*rng.r(0.52,0.92)+d*0.62)*scale
            let end=fork+d*reach+up*scale*(1.25+Float(j)*0.22)
            rod(start,mid,scale*0.088,scale*0.056,bark,2)
            rod(mid,end,scale*0.056,scale*0.021,bark,2)
            for _ in 0..<4 {
                let tip=end+(dir(rng.r(0,tau))*0.8+up*rng.r(0,0.85))*scale
                rod(end+(mid-end)*rng.r(0,0.5),tip,0.023*scale,0.006*scale,bark,2,5)
                foliage(tip,V(0.98,0.62,0.98)*scale,col,27,&rng)
            }
        }
    }
    func cedar(_ p:V,_ h:Float,_ rng:inout RNG,_ far:Bool){
        let col=rgb(0x3f633b)*rng.r(0.62,1.28)
        rod(p-up*1,p+up*h,0.027*h,0.04,bark,2,6)
        let count=far ? 43:115
        for j in 0..<count {
            let t=Float(j)/Float(count), r=h*(1-t)*rng.r(0.16,0.29)+0.08
            let d=dir(Float(j)*2.4), root=p+up*(h*(0.23+0.77*t))
            let tip=root+d*r-up*r*rng.r(0.05,0.46)
            let w=cross(d,up)*r
            let c=col*rng.r(0.68,1.18)*(0.78+0.38*t)
            let n=normalize(d+up)
            let k=start
            add(root,n,c*0.6,4); add(tip,n,c,4,0.06)
            add(root+w*0.47+d*r*0.36-up*r*0.36,n,c,4,0.03)
            add(root-w*0.47+d*r*0.36-up*r*0.36,n,c,4,0.03)
            face(k,k+2,k+1,k+3)
            if !far {
                for l in 1...5 {
                    let f=Float(l)*0.16
                    let o=root+(tip-root)*f
                    for s:Float in [-1,1] {
                        blade(o,o+w*(s*(1-f)*0.58)+(d-up*0.9)*r*0.24,d*r*0.18,c,0.055)
                    }
                }
            }
        }
    }
    func grasses(_ p:P,_ h:Float,_ rng:inout RNG){
        let base=pos(p)-up*0.025, color=rgb(0x9eaf46)*rng.r(0.7,1.15)
        for _ in 0..<7 {
            let d=dir(rng.r(0,tau)), o=base+d*rng.r(0,0.08)
            blade(o,o+(up*rng.r(0.4,1)+d*rng.r(0.05,0.55))*h,cross(up,d)*rng.r(0.009,0.022),color,0.05*h)
        }
    }
    func nature(){
        var rng=RNG()
        for _ in 0..<1320 {
            let p=P(rng.r(-79,79),rng.r(-79,79))
            if max(abs(p.x),abs(p.y))<31 || bank(p)<2.7 { continue }
            cedar(pos(p),rng.r(5,14),&rng,length(p)>40)
        }
        for _ in 0..<1750 {
            let z=rng.r(-32,32), s:Float=rng.r()<0.5 ? -1:1
            let p=P(stream(z)+s*rng.r(1.34,2.59),z)
            if abs(z)<1.45 { continue }
            let r=rng.r(0.06,0.36)
            oval(pos(p),V(r*1.26,r*rng.r(0.54,1.23),r),stone*rng.r(0.52,1.08),3,8,0.25)
        }
        for _ in 0..<4600 {
            let z=rng.r(-30,30), s:Float=rng.r()<0.5 ? -1:1
            let p=P(stream(z)+s*rng.r(1.95,3.35),z)
            if abs(z)<1.6 || abs(p.x)>3.72 { continue }
            grasses(p,rng.r(0.15,0.64),&rng)
            if rng.r()<0.025 { foliage(pos(p)+up*0.34,V(0.65,0.44,0.65),rgb(0x648631),26,&rng) }
        }
        for (p,c) in [(P(-3.3,-4.5),0x829d42),(P(3.4,9.4),0x798b36),(P(2.7,-12),0x72983e),(P(-2.9,14),0x9b5d2d),(P(-3,-20),0x669832),(P(3.5,18),0x93a533)] {
            maple(pos(p),rng.r(0.82,1.26),rgb(c),&rng)
        }
        for j in 0..<43 {
            let x=Float(j-21)*0.156
            let y=floorY(P(x,0))
            box(V(x,y-0.066,0),V(0.149,0.13,2.56),timber*rng.r(0.78,1.28),2)
        }
        for s:Float in [-1,1] {
            for j in -3...3 {
                let x=Float(j)*1.03
                let y=floorY(P(x,0))
                box(V(x,y+0.27,s*1.2),V(0.105,1.18,0.105),bark,2)
                box(V(x,y+0.88,s*1.2),V(0.135,0.052,0.135),rgb(0x374035),7)
                if j<3 {
                    for a:Float in [0.34,0.74] {
                        rod(V(x,y+a,s*1.2),V(x+1.03,floorY(P(x+1.03,0))+a,s*1.2),0.052,0.052,timber,2)
                    }
                }
            }
            box(V(0,0.36,s*1.06),V(6.75,0.25,0.19),bark,2)
        }
    }
}
