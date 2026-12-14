import simd
import Foundation

extension Coachwork {
    func lamp(_ side:Float) {
        let hub=V(side*0.452,truck ? 0.637:0.632,forward)
        let n=self.n(12,22,48,100)
        if !truck && !bus {
            let sections=[P(-0.012,0.123),P(0.004,0.128),P(0.017,0.127),P(0.022,0.119),
                          P(0.024,0.111),P(0.012,0.100)]
            shop.spun(hub,south,sections,light,146,n)
            shop.spun(hub,south,[P(0.021,0.113),P(0.024,0.107),P(0.023,0.094),P(0.011,0.077)],black,154,n)
            // Silvered reflector, fluted upper and lower banks and bulb.
            shop.spun(hub,south,[P(0.012,0.095),P(0.019,0.091),P(0.022,0.086),P(0.008,0.019)],light,146,n)
            shop.spun(hub,south,[P(0.017,0.095),P(0.024,0.097),P(0.027,0.094),P(0.026,0.09)],rgb(0xfdf4d9),148,n)
            if level>=2 {
                let ribs=self.n(8,11,26,52)
                for i in 0..<ribs {
                    let t=tau*Float(i)/Float(ribs)
                    let v=east*cos(t)+up*sin(t)
                    let a=hub+south*0.014+v*0.036
                    let b=hub+south*0.0228+v*0.086
                    m.rod(a,b,0.0017,0.00446,light*(0.66+0.21*cos(Float(i)*0.75)),146,level==3 ? 9:5)
                }
                for i in -1...1 {
                    let y=Float(i)*0.061
                    let p=hub+south*0.027+up*y
                    let x:Float=abs(i)==1 ? 0.062:0.087
                    m.rod(p-east*x,p+east*x,0.002,0.002,trim,146,7)
                }
            }
            shop.spun(hub,south,[P(0.016,0.044),P(0.032,0.041),P(0.034,0.039),P(0.031,0.033)],trim,146,n/2)
            m.oval(hub+south*0.033,V(0.034,0.034,0.017),rgb(0xd4e5ed),148,max(8,n/2))
            if level>=1 {
                let p=V(side*0.533,0.438,forward+0.012)
                shop.stamp(p,east,up,V(0.105,0.048,0.025),0.015,seal,154)
                shop.stamp(p+south*0.012,east,up,V(0.091,0.037,0.014),0.013,rgb(0xe38e25),150)
            }
        } else {
            let p=hub+east*(0.013*side)
            shop.stamp(p,east,up,V(0.296,0.194,0.056),0.057,seal,154)
            shop.stamp(p+south*0.020,east,up,V(0.283,0.178,0.042),0.041,light,146)
            for j in 0..<2 {
                let q=p+east*(Float(j)*0.105-0.073)*side+south*0.042
                shop.spun(q,south,[P(-0.004,0.051),P(0.007,0.048),P(0.001,0.01)],trim,146,n/2)
                m.oval(q+south*0.006,V(0.035,0.035,0.009),light,148,max(8,n/3))
            }
            shop.stamp(p+east*(0.104*side)+south*0.039,east,up,V(0.039,0.123,0.026),0.013,rgb(0xf69d37),150)
            if level>=2 {
                for i in -3...3 {
                    let a=p+V(-0.012*side,Float(i)*0.0191,0.058)
                    m.rod(a-east*0.117,a+east*0.117,0.0011,0.0011,light,146,6)
                }
            }
        }
    }
    func plate(_ z:Float,_ height:Float,_ s:Float) {
        let a=V(0,height,z)
        let x=east*s,d=south*s
        shop.stamp(a-d*0.009,x,up,V(0.346,0.182,0.027),0.019,seal,154)
        shop.stamp(a+d*0.004,x,up,V(0.334,0.169,0.016),0.014,light,146)
        shop.stamp(a+d*0.012,x,up,V(0.328,0.161,0.008),0.011,rgb(0xeec058),151)
        if level<2 {return}
        for side:Float in [-1,1] {
            let p=a+up*0.051+x*(side*0.105)
            m.rod(p+d*0.014,p+d*0.022,0.008,0.007,trim,146,10)
            m.rod(p+d*0.021,p+d*0.024,0.005,0.004,light,146,6)
        }
        // Raised village mark. Only a pair of local digits, never the
        // registration of a real vehicle.
        let o=a+d*0.0175-up*0.015
        let band=[P(-0.067,0.005),P(-0.038,0.036),P(-0.012,0.004),
                  P(0.006,0.026),P(0.046,-0.008)]
        shop.cord(band.map{o+x*$0.x+up*$0.y},0.0046,black,154,6)
        m.rod(o-x*0.069-up*0.022,o+x*0.064-up*0.022,0.004,0.004,black,154,6)
        let digits=[[0,1,2,3,4,5],[1,2],[0,1,3,4,6],[0,1,2,3,6],[1,2,5,6],[0,2,3,5,6],
                    [0,2,3,4,5,6],[0,1,2],[0,1,2,3,4,5,6],[0,1,2,3,5,6]]
        let ends=[P(-1,2),P(1,2),P(1,0),P(1,-2),P(-1,-2),P(-1,0)]
        let index=truck ? 13:bus ? 27:81
        for sign:Float in [-1,1] {
            let point=o+x*(sign*0.107)
            for j in digits[sign>0 ? index%10:index/10] {
                let u=j==6 ? ends[5]:ends[j]
                let v=j==6 ? ends[2]:ends[(j+1)%6]
                let a=point+(x*u.x+up*u.y)*0.017
                let b=point+(x*v.x+up*v.y)*0.017
                m.rod(a,b,0.0042,0.0042,seal,154,6)
            }
        }
    }
    func nose() {
        let front=south*forward
        let w:Float=truck ? 0.56:0.592
        let p=front+up*0.618
        shop.stamp(p,east,up,V(w,0.212,0.033),0.082,light,146,lip:0.011)
        shop.stamp(p+south*0.013,east,up,V(w-0.029,0.187,0.024),0.072,black,154)
        for i in -2...2 where level>0 || i==0 {
            let y=Float(i)*0.034
            let a=p+up*y+south*0.027
            let half=w*0.444-y*y*6.27
            if level>=2 {
                let curve=(0...14).map {j -> V in
                    let x=Float(j)/7-1
                    return a+east*(x*half)+south*(0.012*(1-x*x))
                }
                shop.cord(curve,0.0036,light,146,level==3 ? 10:6)
            } else {m.rod(a-east*half,a+east*half,0.006,0.006,light,146,5)}
        }
        if level>=2 {
            let cols=level==3 ? 37:19
            for j in 0...cols {
                let p=p+south*0.025+east*(0.442*(Float(j)/Float(cols)-0.5))
                m.rod(p-up*0.086,p+up*0.086,0.0013,0.0013,trim,146,6)
            }
            m.oval(p+south*0.045,V(0.045,0.037,0.011),seal,154,19)
            let points=[V(-0.03,0.0,0.055),V(-0.01,0.021,0.058),V(0.002,0.004,0.059),
                        V(0.011,0.014,0.058),V(0.027,-0.005,0.055)]
            shop.cord(points.map{$0+p},0.00295,light,146,8)
        }
        bumper(1)
        plate(forward+0.041,0.349,1)
        for s:Float in [-1,1] {lamp(s)}
    }
    func bumper(_ s:Float) {
        let z=s>0 ? forward:rear
        let d=south*s,x=east*s
        let p=V(0,truck ? 0.302:0.281,z)
        shop.stamp(p-d*0.041,x,up,V(1.273,0.183,0.155),0.081,seal,154,lip:0.067)
        shop.stamp(p+d*0.012,x,up,V(1.173,0.111,0.071),0.048,trim,154,lip:0.024)
        if level==0 {return}
        shop.stamp(p+d*0.039,x,up,V(1.084,0.077,0.02),0.032,black,154)
        for v:Float in [-1,1] {
            let q=p+d*0.001+x*(0.552*v)
            m.oval(q,V(0.063,0.056,0.044),trim,154,n(6,10,16,24))
            m.rod(q+d*0.021,q+d*0.05,0.042,0.039,light,146,n(6,12,17,29))
            m.rod(q+d*0.049,q+d*0.052,0.034,0.035,rgb(0x9b9d93),148,n(6,12,17,29))
            if level>=2 {
                for j in -1...1 {
                    let bar=p+x*(0.336*v)+up*(Float(j)*0.021)+d*0.05
                    m.rod(bar-x*0.152,bar+x*0.152,0.004,0.004,trim,154,6)
                }
            }
        }
    }
    func tail() {
        bumper(-1)
        plate(rear-0.019,0.53,-1)
        let lift=V(0,0.726,rear)
        shop.stamp(lift,east,up,V(0.297,0.077,0.018),0.013,seal,154)
        shop.stamp(lift+V(0,0.022,-0.012),east,up,V(0.317,0.048,0.029),0.013,light,146)
        if level>0 {
            // Broad rubber gasket and narrow painted flange of the hatch.
            let path=shop.outline(0.891,0.491,0.094,n(1,4,7,12))
            let line=path.map{V($0.x,0.584+$0.y,rear-0.001)}
            shop.cord(line,0.0044,seal,154,n(4,5,7,9),loop:true)
            let p=shield(-1,0.5,0.875,-0.015)
            shop.stamp(p,east,up,V(0.31,0.035,0.05),0.011,seal,154)
            shop.stamp(p-south*0.023,east,up,V(0.283,0.023,0.012),0.008,rgb(0xb91208),149)
            m.rod(V(0.344,0.221,-1.413),V(0.344,0.178,-1.67),0.044,0.036,trim,146,18)
            m.rod(V(0.344,0.178,-1.662),V(0.344,0.177,-1.671),0.03,0.031,black,154,16)
        }
        for s:Float in [-1,1] {
            tailLamp(V(0.526*s,0.632,rear-0.006))
        }
    }
    func tailLamp(_ p:V) {
        let x=truck ? up:east
        let y=truck ? east:up
        let dims=V(0.144,0.315,0.058)
        shop.stamp(p,x,y,dims,0.056,seal,154,lip:0.013)
        shop.stamp(p-south*0.017,x,y,V(0.131,0.303,0.052),0.058,light,146,lip:0.021)
        for j in 0..<3 {
            let z=p+y*(0.083-Float(j)*0.094)-south*0.042
            let h:Float=j==0 ? 0.124:j==1 ? 0.058:0.097
            let c=rgb([0xbb170c,0xea8712,0xb9afa0][j])
            let mat:Float=[149,150,156][j]
            shop.stamp(z,x,y,V(0.114,h,0.026),min(h*0.29,0.033),c,mat,lip:0.012)
            if level>=2 {
                let rows=j==0 ? 5:3
                for i in 0..<rows {
                    let a=z+y*(h*(Float(i)-Float(rows-1)*0.5)/Float(rows))-south*0.013
                    m.rod(a-x*0.044,a+x*0.044,0.002,0.002,c*0.69,mat,7)
                    if level==3 {
                        for l in -2...2 {
                            let q=a+x*(Float(l)*0.018)
                            m.rod(q,q-south*0.0036,0.007,0.0051,c*1.144,mat,10)
                        }
                    }
                }
            }
        }
    }
}
