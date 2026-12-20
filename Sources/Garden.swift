import simd
import Foundation
extension Mesh {
    // Uneven dry-stack masonry. Each block has inset corners and a battered face.
    func stonework(_ p:V,_ size:V,_ color:V,_ rng:inout RNG){
        if instanced {
            let angle=rng.r(0,tau)
            let x=size.x*rng.r(0.972,1.029)
            let y=size.y*rng.r(0.956,1.039)
            let z=size.z*rng.r(0.977,1.035)
            for _ in 4..<32 {_=rng.r()}
            fit(.quarry,p,east*x,up*y,south*z,color,size:2*max(x,z),bounds:1.1*length(size),phase:angle,info:1)
            return
        }
        let k=start
        for y:Float in [-1,-0.81,0.69,1] {
            let bevel:Float=abs(y)==1 ? 0.81:1
            for j in 0..<8 {
                let d=dir(Float(j)*0.7854+0.3927)
                let v=V(d.x>0 ? 1:-1,0,d.z>0 ? 1:-1)
                let b=V(abs(d.x)>0.7 ? v.x:0.73*v.x,0,abs(d.z)>0.7 ? v.z:0.73*v.z)
                let n=normalize(d+up*(abs(y)==1 ? y*1.9:y*0.14))
                add(p+(b*bevel+up*y)*size*rng.r(0.91,1.055),n,color,24)
                if y > -1 {
                    let a=start-1,h=j==7 ? a-7:a+1
                    face(a-8,h-8,h,a)
                }
            }
        }
        for j in 1...6 {i += [k+24,k+UInt32(j)+24,k+UInt32(j)+25]}
    }
    func yard(_ rng:inout RNG) {
        for side:Float in [-1,1] {
            for layer in 0..<2 {
                for j in 0..<8 {
                    let p=V(side*3.36,0.081+Float(layer)*0.214,Float(j)*0.656-2.15+Float(layer)*0.17)
                    stonework(p,V(0.283,0.122,0.34),stone*rng.r(0.82,1.13),&rng)
                }
            }
            for j in 0..<6 {
                let p=V(side*3.47,0.5,Float(j)*0.92-2)
                foliage(p,V(0.39,0.6,0.52),rgb(0x4f7639),32,&rng)
            }
            let pipe=rgb(0x4f5247)
            rod(V(3.48*side,0,2.47),V(3.48*side,2.67,2.47),0.054,0.055,pipe,7)
            rod(V(3.48*side,2.67,2.47),V(3.48*side,2.65,3.32),0.054,0.055,pipe,7)
            rod(V(-3.6,2.65,3.32*side),V(3.6,2.65,3.32*side),0.065,0.065,pipe,7,12)
        }
        let pots:[Float]=accessibleEntry ? [-2.58,-2.12,-1.63,-1.19]:[-2.58,-2.12,0.88,1.21]
        for x in pots {
            let z:Float=accessibleEntry ? min(3.01,EntranceClearance.usable(base.z)-0.20):3.01
            let p=V(x,0.39,z)
            let c=[rgb(0xa65d38),rgb(0x385652)][x<0 ? 0:1]
            if instanced {
                fit(.vessel,p,east,up,south,c,size:0.34,bounds:0.31,phase:x*2.71)
                for j in 0..<11 {
                    let height=rng.r(0.39,0.68),angle=rng.r(0,tau)
                    let d=dir(angle)
                    let seed=p+up*0.211+d*0.051
                    let bend=p+up*(height*0.55+0.094)+d*0.075
                    let tip=p+up*height+d*0.124
                    let green=rgb(0x366737)
                    rod(seed,bend,0.0041,0.0034,green,4,5)
                    rod(bend,tip,0.0034,0.0026,green,4,5)
                    let n=dir(angle+Float(j))
                    hangingLeaf(bend,up*0.039+n*0.083,green*0.85,0.55)
                    if rng.r()<0.57 {
                        let r=rng.r(0.038,0.064)
                        let tilt=rng.r(0.24,0.852)
                        let tint=rng.r(0.75,1.081)
                        let hue=rng.r(0.41,0.78)
                        blossom(tip,r,angle+rng.r(-0.34,0.34),tilt,V(1.208,hue,hue+0.091)*tint)
                    } else {
                        hangingLeaf(tip,up*0.072+d*0.118,green,0.51,-0.31)
                    }
                }
                continue
            }
            rod(p,p+up*0.217,0.107,0.154,c,7,16)
            rod(p+up*0.198,p+up*0.24,0.165,0.163,c,7,16)
            rod(p+up*0.239,p+up*0.245,0.139,0.137,bark)
            for _ in 0..<11 {
                let tip=p+up*rng.r(0.39,0.68)+dir(rng.r(0,tau))*0.124
                rod(p+up*0.24,tip,0.009,0.004,rgb(0x366737),4,4)
                if rng.r()<0.57 {
                    for j in 0..<5 {
                        let d=dir(Float(j)*1.2566)
                        blade(tip,tip+d*0.06+up*rng.r(0.018,0.054),cross(up,d)*0.024,rgb(0xe1b4ac),0.007)
                    }
                } else { blade(tip,tip+up*0.084+east*0.095,south*0.035,rgb(0x60874b),0.019) }
            }
        }
        for j in 0...4 {
            let x=Float(j)*0.541-1.58
            let z=accessibleEntry ? min(2.96,EntranceClearance.usable(base.z)-0.25):Walkway.stepOffset
            stonework(V(x,0.093,z),V(0.269,0.115,0.207),stone,&rng)
        }
        let o=V(Walkway.gardenLamp.x,0,Walkway.gardenLamp.y)
        if instanced {
            fit(.toro,o,east,up,south,V(repeating:1),size:0.642,bounds:1.65,phase:dot(base,V(3.54,4.7,2.88)))
            return
        }
        rod(o,o+up*0.158,0.28,0.223,stone,24)
        rod(o+up*0.14,o+up*0.77,0.122,0.107,stone,24)
        rod(o+up*0.77,o+up*0.89,0.196,0.277,stone,24)
        box(o+up*1.04,V(0.263,0.312,0.263),rgb(0xedb268),6)
        for x:Float in [-1,1] { for z:Float in [-1,1] {
            box(o+V(x*0.139,1.04,z*0.139),V(0.058,0.39,0.058),stone,24)
        }}
        rod(o+up*1.23,o+up*1.39,0.39,0.127,stone,24,6)
        oval(o+up*1.48,V(0.083,0.123,0.083),stone,24)
    }
    func embankment(_ rng:inout RNG) {
        for side:Float in [-1,1] {
            for layer in 0..<3 {
                for j in 0..<21 {
                    let z = -1.57-Float(j)*0.54+Float(layer%2)*0.23
                    let p=V(stream(z)+side*(1.96+0.14*Float(layer)),Float(layer)*0.234+0.047,z)
                    stonework(p,V(0.34,0.138,0.312),stone*rng.r(0.77,1.24),&rng)
                    if layer==2 && rng.r()<0.63 {
                        var o=p+up*0.15
                        // Keep the rim open. Use the next course for plants
                        // that rooted at the head of the wall by the bridge.
                        if instanced && distance(abs(P(o.x,o.z)),Shimizu.bank)<0.902 {
                            o.z-=1.08
                            o.x+=stream(o.z)-stream(z)
                        }
                        foliage(o,V(0.39,0.31,0.45),rgb(0x527438),19,&rng)
                        for _ in 0..<3 {
                            let a=o-east*side*0.34+south*rng.r(-0.21,0.21)
                            let b=a-up*rng.r(0.19,0.54)-east*side*0.18
                            rod(a,b,0.006,0.004,rgb(0x586b30),4,4)
                            for k in 0..<7 {
                                let q=a+(b-a)*Float(k)/7
                                let d=dir(Float(k)*2.4)
                                if instanced {
                                    let f=Float(k)
                                    let axis=d*(0.099+0.019*cos(f*0.81))-up*(0.035+0.018*sin(f*1.2))
                                    hangingLeaf(q,axis,rgb(0x6b883a)*(1-0.18*sin(3*f+z)),0.86,0.36*cos(f+z))
                                } else {blade(q,q+d*0.09-up*0.05,cross(d,up)*0.044,rgb(0x7f9f39),0.021)}
                            }
                        }
                    }
                }
            }
        }
    }
    func shore(_ rng:inout RNG,unbuilt:Bool) {
        if unbuilt {
            // Consume the same random draws without building retaining walls.
            Mesh().embankment(&rng)
        } else {embankment(&rng)}
        for _ in 0..<550 {
            let z=rng.r(-15,12), p=V(stream(z)+rng.r(-1.46,1.46),rng.r(-0.16,-0.047),z)
            let r=rng.r(0.084,0.24)
            let margin=abs(p.x-stream(z))-1.26*r
            var center=p
            center.y=min(p.y,-0.138-r*0.77+0.31*smooth(0.71,1.25,margin))
            center=streamSeat(center,V(r*1.24,r*0.77,r))
            // An isolated round stone has to touch the bed at its own
            // station. Preserve the current above any taller outcrop.
            if instanced {
                let bed=ground(P(p.x,p.z))
                center.y=min(center.y,bed+0.56*r-0.008)
            }
            riffles.append(F(center,r))
            rock(center,V(r*1.24,r*0.77,r),stone*rng.r(0.55,1.09),0.2,24)
        }
        if unbuilt {return}
        for _ in 0..<1650 {
            let x=rng.r(-12,12),z=rng.r(-1.69,1.69)
            if abs(x)>3.38 {
                let p=P(x,z)
                let r=rng.r(0.008,0.038)
                gravel(p,r,rng.r(0.57,1.08))
                if abs(z)>1.22 && rng.r()<0.5 {
                    // Keep the path from the central street to the entrance
                    // clear, including the variation in the parcel centre.
                    let margin=abs(x)-8
                    var site=p
                    if abs(margin)<2.046 {
                        site.x=(x<0 ? -1:1)*(margin<0 ? 5.10-0.21*margin:10.49+0.26*margin)
                    }
                    grasses(site,rng.r(0.064,0.21),&rng)
                }
            }
        }
    }
}

// Thumb-size chips break out of loose soil at the edges. Across the
// tread the smaller aggregate comes entirely from the scanned height map.
extension Mesh {
    func gravel(_ p:P,_ r:Float,_ value:Float) {
        if !instanced {oval(pos(p),V(r,r*0.43,r),stone*value,3,6,0.146);return}
        let side=abs(p.y)
        let verge=smooth(0.94,1.36,side)
        let x=abs(p.x)
        let margin=min(abs(x-4)*1.32,abs(x-8)*0.46,abs(x-12.5))
        if verge<=0 || margin<0.61 || x<3.55 {return}
        let theta=dot(p,P(109.72,302.68)),d=dir(theta)
        let g=0.5+0.5*sin(2.61*theta)
        let axis=cross(up,d)
        let rise=r*(0.36+0.37*g)*verge
        if rise<0.004 {return}
        let o=pos(p)-up*rise*0.18
        let dark=rgb(0x68615a),pale=rgb(0xcdbca8)
        let color=(dark+(pale-dark)*g)*value
        fit(.shingle,o,axis*(r*(0.53+0.26*g)),up*rise,d*r,color,
            size:2*r,bounds:1.58*r+0.022,phase:theta)
    }
    func flake(_ level:Int) {
        let steps=[2,5,11,19][level]
        let slope:Float=0.013
        func shape(_ a:V)->V {
            let d=normalize(a)
            let q=d*d
            let t=d*pow(dot(q,q),-0.174)
            let lip=0.016*sin(11*t.x+21*t.z)+0.011*sin(29*t.z+18*t.y)
            var p=t*(0.918+lip+0.085*sin(dot(t,V(4,3,-2))))
            p.y=min(p.y,0.80+t.x*0.201-t.z*0.17+lip)
            p.z=max(p.z,-0.83+t.x*0.19+lip);p.x+=0.18*t.z
            return p
        }
        let width=UInt32(steps+1)
        for (u,v,h) in [(east,up,south),(up,south,east),(south,east,up)] {
            for sign:Float in [-1,1] {
                for j in 0...steps {
                    for l in 0...steps {
                        let a=sign*u+v*((Float(l)*2/Float(steps)-1)*sign)+h*(Float(j)*2/Float(steps)-1)
                        let p=shape(a)
                        let t=normalize(cross(a,abs(a.y)>0.8 ? south:up))*slope
                        let b=normalize(cross(a,t))*slope
                        let n=normalize(cross(shape(a+t)-shape(a-t),shape(a+b)-shape(a-b)))
                        let k=start
                        add(p,n,V(repeating:1),134,p.x*0.56+p.z,p.y)
                        if l>0 && j>0 {face(k-width-1,k-width,k,k-1)}
                    }
                }
            }
        }
    }
}
