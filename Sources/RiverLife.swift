import Foundation
import simd

// A small freshwater fish. Model space runs from the tip of the snout (u=0)
// to the trailing tips of the caudal fin (u=1). Only the render snapshot is
// bent. Neither the fish's swimming direction nor its catch position changes.
private enum Minnow {
    static let near=make(2), middle=make(1), far=make(0)
    static func make(_ level:Int)->Mesh {
        let m=Mesh()
        let near=level==2
        let rings=[12,28,64][level],sides=[8,14,36][level]
        func radius(_ u:Float)->P {
            let head=sqrt(max(0.001,1-pow(max(0,1-u*4.38),2)))
            let tail=smooth(0.29,0.79,u)
            let base=head*(1.0-0.765*tail)
            return P(base*0.060+0.002,base*0.098+0.001+0.016*smooth(0.73,0.84,u))
        }
        func disk(_ u:Float,_ angle:Float)->V {
            let r=radius(u),h=sin(angle)
            return V(cos(angle)*r.x,h*r.y+0.012*sin(5.1*u)-0.003,0.5-u)
        }
        func normal(_ u:Float,_ a:Float)->V {
            let across=disk(u,a+0.02)-disk(u,a-0.02)
            let along=disk(u+0.001,a)-disk(u-0.001,a)
            return normalize(cross(along,across))
        }
        func hue(_ u:Float,_ a:Float)->V {
            let y=sin(a)
            let top=rgb(0x405944),belly=rgb(0xeee8d2),green=rgb(0x99b7a1)
            let fade=smooth(0.0,0.91,y)
            var c=green+(top-green)*fade
            c+=(belly-green)*smooth(-0.12,-0.82,y)
            let line=y-0.033*cos(u*17)+0.06
            let band=smooth(0.07,0.19,u)*smooth(0.815,0.71,u)
            let scale=1-0.38*(1-smooth(0.04,0.192,abs(line)))*band
            c=c*scale+rgb(0x92a5b5)*(0.18*band*(1-smooth(0.01,0.07,abs(line-0.18))))
            return c
        }
        for j in 0...rings {
            let u=Float(j)*0.816/Float(rings)
            for i in 0..<sides {
                let a=Float(i)*tau/Float(sides)
                let k=m.start
                m.add(disk(u,a),normal(u,a),hue(u,a),48)
                if j>0 {
                    let n=i+1==sides ? k-UInt32(sides-1):k+1
                    m.face(k-UInt32(sides),k,n,n-UInt32(sides))
                }
            }
        }
        for i in 1..<(sides-1) {m.i += [0,UInt32(i),UInt32(i+1)]}
        var rng=RNG(seed:3945)
        if near {
            // Arched shingle scales. Stagger the rows. The loose edge sits
            // slightly higher than the edge tucked into the previous row.
            for j in 0..<36 {
                let a=Float(j)*tau/36
                let sine=sin(a)
                let last=0.799-0.073*abs(sine)
                for l in 0..<36 {
                    let u=0.206+0.016*Float(l)+0.008*Float(j%2)+0.003*sin(a*6)
                    if u>last {break}
                    let sheen=rng.r(0.88,1.11)
                    let curve=0.0018*(1-0.39*abs(sine))
                    let radiusU=0.024*(1-0.18*smooth(0.51,0.8,u))
                    let color=hue(u,a)*sheen
                    for r in 0...3 {
                        let h=Float(r)/3
                        for s in -2...2 {
                            let x=Float(s)*0.5
                            let angle=a+x*0.095
                            let z=u+radiusU*h*(1-0.32*x*x)
                            let n=normal(z,angle)
                            let q=disk(z,angle)+n*(curve*(0.16+h*(1-0.68*x*x)))
                            let facet=normalize(n+south*(0.087*h)+V(-sine,cos(a),0)*0.079*x)
                            let k=m.start
                            m.add(q,facet,color*(0.92+0.16*h),48)
                            if r>0 && s > -2 {m.face(k-6,k-1,k,k-5)}
                        }
                    }
                }
            }
        }
        // Membranes bow between the individual rays, with a thin pigment
        // line on the rib. Each fan is attached along a root curve.
        func fin(_ count:Int,_ color:V,_ base:(Float)->V,_ tip:(Float)->V) {
            let rows=near ? 6:2
            let segments=near ? count*3:level==1 ? count:4
            for f in 0...segments {
                let x=Float(f)/Float(segments)
                let a=base(x),b=tip(x),rib=cos(tau*x*Float(count))
                let axis=tip(min(1,x+0.001))-tip(max(0,x-0.001))
                let n=normalize(cross(axis,b-a))
                for step in 0...rows {
                    let y=Float(step)/Float(rows)
                    let p=a+(b-a)*y+n*(sin(y*Float.pi)*(0.0035+rib*0.0018))
                    let k=m.start
                    m.add(p,n,color*(0.94-0.14*rib+0.09*y),49)
                    if f>0 && step>0 {
                        let q=k-UInt32(rows+1)
                        m.face(q-1,k-1,k,q)
                    }
                }
            }
        }
        fin(22,rgb(0xb99e67),{V(0,($0-0.5)*0.048-0.013,-0.288)},{
            let y=$0-0.5
            return V(0,(0.186*y)-0.009,-0.409-0.091*pow(abs(y*2),1.6))
        })
        fin(13,rgb(0x92885b),{disk(0.36+$0*0.19,Float.pi*0.5)},{
            V(0,0.098+0.069*pow(1-$0,1.4),0.073-$0*0.204)
        })
        fin(9,rgb(0xbe965a),{disk(0.56+0.11*$0,-Float.pi*0.5)},{
            V(0,-0.10+0.031*$0,-0.14-0.10*$0)
        })
        for s:Float in [-1,1] {
            let angle:Float=s>0 ? -0.39:Float.pi+0.39
            fin(11,rgb(0xcab387),{disk(0.213+0.036*$0,angle-0.31*$0*s)},{
                V((0.104-0.018*$0)*s,-0.036-0.064*$0,0.108+0.05*$0)
            })
            fin(7,rgb(0xd5ae70),{disk(0.433+0.035*$0,angle-0.67*s)},{
                V(0.051*s,-0.118+0.017*$0,-0.034-0.046*$0)
            })
            let n=near ? 24:level==1 ? 10:6
            let p=V(s*0.049,0.022,0.378)
            m.oval(p,V(0.011,0.023,0.025),rgb(0x1c2421),22,n)
            m.oval(p+east*s*0.003,V(0.01,0.02,0.022),rgb(0xe8bd6f),22,n)
            m.oval(p+east*s*0.007+south*0.001,V(0.008,0.014,0.014),rgb(0x101618),22,n)
            if near {
                m.oval(p+V(0.014*s,0.006,0.005),V(repeating:0.0035),rgb(0xeff9e9),22,10)
                func operculum(_ x:Float)->V {
                    disk(0.18+0.043*sin(x*Float.pi),angle+s*(1.56-2.24*x))
                }
                for k in 0..<24 {
                    let a=operculum(Float(k)/24),b=operculum(Float(k+1)/24)
                    m.rod(a,b,0.002,0.002,rgb(0x755847),48,6)
                }
            }
        }
        if level>0 {
            m.oval(V(0,-0.017,0.492),V(0.018,0.004,0.007),rgb(0x604a3c),22,14)
        }
        return m
    }
}

extension Mesh {
    func minnow(_ size:Float,_ t:Float,_ pace:Float,_ dist:Float) {
        let fish=dist<1.65*size ? Minnow.near:dist<4.8*size ? Minnow.middle:Minnow.far
        let k=start
        let amplitude=0.037+0.052*sat(pace)
        let phase=t*4.19
        for a in fish.v {
            var p=a.p.xyz
            let u=0.5-p.z
            let angle=5.78*u-phase
            let slope=amplitude*u*(2*sin(angle)+5.78*u*cos(angle))
            let side=1/sqrt(1+slope*slope)
            let dx=p.x*side
            p.z+=dx*slope
            p.x=dx+amplitude*u*u*sin(angle)
            let n=a.n.xyz
            add(p*(0.19*size),V((n.x-n.z*slope)*side,n.y,(n.z+n.x*slope)*side),a.c.xyz,a.n.w)
        }
        for j in fish.i {i.append(k+j)}
    }
}
