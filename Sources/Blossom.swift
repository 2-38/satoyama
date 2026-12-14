import Foundation
import simd

extension Mesh {
    func hangingLeaf(_ p:V,_ axis:V,_ c:V,_ breadth:Float,_ slant:Float = 0) {
        let z=normalize(axis)
        let edge=normalize(cross(up,z))
        let span=edge*cos(slant)+cross(z,edge)*sin(slant)
        let h=length(axis)
        fit(.heart,p,span*(h*breadth),cross(z,span)*h,axis,c,
            size:h,bounds:h*1.28,phase:dot(p,V(53.57,71.4,4.7)),wind:h*0.074)
    }
    func blossom(_ p:V,_ r:Float,_ a:Float,_ height:Float,_ hue:V) {
        let y=normalize(up+dir(a)*height)
        let x=normalize(cross(y,dir(1.6+a*2.33)))
        fit(.bloom,p,x*r,y*r,cross(x,y)*r,hue,size:r*2,bounds:r*1.25,phase:a,wind:r*0.046)
    }

    // A single heart-shaped leaf. Both lobes twist towards the petiole
    // while the spine bows out and folds down near the tip.
    func heartLeaf(_ level:Int) {
        let cols=[2,4,8,18][level],rows=[2,5,10,27][level]
        func shape(_ s:Float,_ t:Float)->V {
            let x=sin(Float.pi*t)
            let margin=1+0.032*cos(t*58-1.15*s)
            let half=0.044+1.095*pow(max(0,x),0.724)*(1-0.75*t)+0.89*pow(1-t,4)
            let bend=0.144*sin(t*3.81)-0.052*t
            let roll=0.089*s*t+0.038*cos(t*14+s)*s
            let span=half*margin*s
            return V(span*0.5,bend+roll*half-0.071*abs(span),0.129+t*0.871-0.163*s*s*pow(1-t,3))
        }
        func leafVertex(_ s:Float,_ t:Float) {
            let axis=shape(s,min(1,t+0.007))-shape(s,max(0,t-0.007))
            let side=shape(s+0.007,t)-shape(s-0.007,t)
            let n=normalize(cross(axis,side))
            let shade=(0.67+0.39*t)*(1-0.116*abs(s))
            add(shape(s,t),n,V(repeating:shade),74,s,t)
        }
        for r in 0...rows {
            let f=Float(r)/Float(rows)
            for j in 0...cols {
                let s=Float(j)*2/Float(cols)-1,k=start
                leafVertex(s,f)
                if r>0 && j>0 {
                    let b=k-UInt32(cols+1)
                    face(b-1,b,k,k-1)
                }
            }
        }
        // A separate stalk meets the spine even when viewed from beneath.
        rod(.zero,shape(0,0.046),0.015,0.011,V(0.91,0.88,0.65),79,level<2 ? 3:6)
    }
    func flowerHead(_ level:Int) {
        let cols=[2,5,9,17][level],rows=[2,5,10,17][level]
        var rng=RNG(seed:592)
        let center=up*0.015
        for j in 0...4 {
            let d=dir(Float(j)*tau/5+rng.r(-0.028,0.028))
            let side=cross(up,d)
            let angle=rng.r(0.16,0.4),turn=rng.r(-0.22,0.136)
            let r=rng.r(0.874,1.014)
            func point(_ s:Float,_ t:Float)->V {
                let rim=sin(4*s+1.4)+0.57*sin(12.1*s)
                let notch=pow(t,4)*0.113*exp(-49*s*s)
                let reach=t*(r-0.184*s*s*s*s*t)-notch+0.006*rim*t*t
                let breadth=0.041+0.538*pow(max(0,sin(2.216*t)),0.75)
                let lip=(s*s*0.112+rim*0.022)*t
                let lift=0.34*reach+sin(3.15*t)*angle*0.34+lip+t*s*turn+angle*t*t*0.16
                return center+d*reach+side*(breadth*s)+up*lift
            }
            let tint=V(1.04,rng.r(0.9,1.03),rng.r(0.947,1.07))
            for k in 0...rows {
                let t=Float(k)/Float(rows)
                for j in 0...cols {
                    let s=Float(j)*2/Float(cols)-1
                    let tangent=point(s,t+0.002)-point(s,t-0.002)
                    let width=point(s+0.002,t)-point(s-0.002,t)
                    let n=normalize(cross(tangent,width))
                    let k0=start
                    add(point(s,t),n,tint,75,s,t)
                    if k>0 && j>0 {
                        let b=k0-UInt32(cols+1)
                        face(b-1,b,k0,k0-1)
                    }
                }
            }
            if level>0 {
                let k=start
                let sep=V(0.134,0.284,0.058)
                add(-up*0.091,d,sep,76)
                add(d*0.135+side*0.104+up*0.043,d,sep,76)
                add(d*0.445+up*0.105,d,sep,76)
                add(d*0.135-side*0.104+up*0.043,d,sep,76)
                face(k,k+1,k+2,k+3)
            }
        }
        oval(up*0.083,V(0.179,0.109,0.179),V(0.898,0.511,0.114),76,[5,6,10,16][level])
        guard level>0 else {return}
        for j in 0..<[0,7,17,27][level] {
            let w=j<9
            let d=dir(Float(j)*2.39996)
            let start=up*0.087+d*(w ? 0.049:0.109)
            let end=start+up*rng.r(0.164,0.261)+d*(w ? 0.045:0.105)
            let off=start+(end-start)*0.48-d*0.014
            let c=V(1.247,0.712,0.238)
            if level==3 {
                rod(start,off,0.0141,0.011,c,76,6)
                rod(off,end,0.011,0.0094,c,76,6)
            } else {rod(start,end,0.013,0.011,c,76,3)}
            oval(end,V(0.028,0.046,0.027),V(1.18,0.561,0.048),76,level==3 ? 8:5)
        }
    }

    func flowerpot(_ level:Int) {
        let sides=[10,20,44,88][level]
        let shoulder:[P]=[P(0.095,0),P(0.109,0.009),P(0.11,0.027),P(0.147,0.182),P(0.149,0.186),
                           P(0.16,0.187),P(0.165,0.192),P(0.166,0.229),P(0.165,0.237),P(0.161,0.241),
                           P(0.149,0.241),P(0.144,0.237),P(0.14,0.214),P(0.136,0.183)]
        for (j,s) in shoulder.enumerated() {
            let slope=normalize(shoulder[min(j+1,shoulder.count-1)]-shoulder[max(0,j-1)])
            for k in 0...sides {
                let t=Float(k)/Float(sides),a=t*tau
                let delta=0.00121*cos(a*6+0.39)+0.00039*sin(a*13+s.y*56)
                let dir0=dir(a)
                let point=dir0*(s.x+delta)+up*(s.y+0.00084*sin(3*a))
                let normal=dir0*slope.y-up*slope.x
                let shade:Float=j==4 ? 0.64:j>11 ? 0.62:j==0 ? 0.67:1
                let k0=start
                add(point,normal,V(repeating:shade),77,t,s.y)
                if k>0 && j>0 {
                    let a=k0-UInt32(sides+1)
                    face(a-1,a,k0,k0-1)
                }
            }
        }
        let mix=V(0.181,0.089,0.034)
        oval(up*0.204,V(0.143,0.023,0.143),mix,78,level<2 ? 10:20,0.019)
        var rng=RNG(seed:2671)
        for _ in 0..<[0,4,25,91][level] {
            let r=rng.r(0.054,0.137)
            let p=dir(rng.r(0,tau))*r+up*(0.227-0.62*r*r)
            let s=rng.r(0.0017,0.0094)
            let color=rng.r()<0.14 ? V(0.512,0.439,0.309):mix*rng.r(0.59,1.23)
            oval(p,V(s,s*0.59,s*0.81),color,78,5,0.144)
        }
    }
}
