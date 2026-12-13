import Foundation
import simd

extension Mesh {
    func roof(_ y:Float,_ width:Float,_ depth:Float,_ rise:Float,_ rng:inout RNG){
        let tile=rgb(0x656b6c)*rng.r(0.8,1.2)
        let length=sqrt(depth*depth+rise*rise)
        for s:Float in [-1,1] {
            let edge=V(0,y,s*depth), ridge=up*(y+rise)
            let slope=normalize(ridge-edge), n=V(0,depth,s*rise)/length
            block((edge+ridge)*0.5-n*0.11,east*width,n*0.11,slope*length*0.5,bark,2)
            block((edge+ridge)*0.5,east*width,n*0.045,slope*length*0.5,tile,7)
            let count=Int(width*10)
            for j in 0...count {
                let offset=east*(width*(Float(j)*2/Float(count)-1))
                let r:Float=(j==0 || j==count) ? 0.11:0.059
                rod(edge+offset-slope*0.08+n*0.05,ridge+offset+n*0.05,r,r,tile*rng.r(0.84,1.19),7,8)
            }
            for j in 0..<Int(length*4.5) {
                let a=edge+slope*(Float(j)*0.22)+n*0.047
                block(a,east*width,n*0.016,slope*0.02,tile*0.72,7)
            }
        }
        let ridge=up*(y+rise+0.15)
        box(ridge,V(width*2,0.22,0.24),tile,7)
        rod(ridge-east*(width+0.14)+up*0.12,ridge+east*(width+0.14)+up*0.12,0.155,0.155,tile,7,12)
    }
    func house(_ shop:Bool,_ rng:inout RNG){
        yard(&rng)
        let wall=rgb(0xe5d5b4), wood=bark*rng.r(0.82,1.19)
        box(V(0,0.13,0),V(6.3,0.52,4.72),stone,3)
        box(V(0,1.62,0),V(6,2.56,4.4),wall)
        for side:Float in [-1,1] {
            let z=side*2.25
            for j in 0...6 {
                let x=Float(j)-3
                box(V(x,1.66,z),V(0.13,2.73,0.16),wood,2)
                if j==6 { continue }
                box(V(x+0.5,1.38,z),V(0.94,1.96,0.04),rgb(0xf1dbac),5)
                for k in 1...4 { box(V(x+Float(k)*0.2,1.38,z+side*0.04),V(0.024,1.96,0.03),wood,2) }
            }
            for j in 0...10 {
                let y=0.4+Float(j)*0.217
                box(V(0,y,z+side*0.055),V(6.1,j%5==0 ? 0.082:0.023,0.052),wood,2)
            }
            for j in 0...27 {
                let z=Float(j)*0.16-2.16
                box(V(side*3.027,1.3,z),V(0.08,1.9,0.152),wood*rng.r(0.8,1.2),2)
            }
            for j in 0...19 {
                let z=Float(j)*0.228-2.16
                let h=(2.4-abs(z))*0.56
                box(V(side*2.97,2.87+h*0.5,z),V(0.09,h+0.12,0.23),wall)
                if j%3==0 { box(V(side*3.06,3.02+h*0.5,z),V(0.1,h+0.35,0.085),wood,2) }
            }
            for y:Float in [0.4,2.28,2.84] {
                box(V(0,y,z),V(6.34,0.16,0.22),wood,2)
                box(V(3.06*side,y,0),V(0.17,0.16,4.72),wood,2)
            }
            for x:Float in [-3,0,3] {
                box(V(x,1.55,side*2.96),V(0.125,2.96,0.125),wood,2)
                oval(V(x,0.09,side*2.96),V(0.23,0.15,0.23),stone,3)
            }
        }
        for j in 0..<7 { box(V(0,0.32,2.32+Float(j)*0.14),V(6.36,0.12,0.132),timber*rng.r(0.8,1.22),2) }
        roof(2.83,3.62,3.34,1.84,&rng)
        for j in -12...12 { box(V(Float(j)*0.278,2.72,0),V(0.085,0.11,6.5),timber,2) }
        let curtain=shop ? rgb(0x813329):rgb(0x253d58)
        for j in 0..<5 {
            let x=Float(j)*0.38-1.79
            box(V(x,2.12,2.94),V(0.365,0.88,0.035),curtain,9)
            oval(V(x,2.16,2.965),V(0.083,0.083,0.008),wall)
            oval(V(x,2.16,2.975),V(0.064,0.064,0.006),curtain)
        }
        for x:Float in [-2.6,2.56] {
            let o=V(x,2.22,3.08)
            oval(o,V(0.19,0.33,0.19),shop ? rgb(0xeb4a23):rgb(0xffb351),6,16)
            for s:Float in [-1,1] { rod(o+up*0.29*s,o+up*0.35*s,0.11,0.11,bark) }
            for j in -5...5 {
                let y=Float(j)*0.05, r=0.194*sqrt(1-y*y/0.109)
                rod(o+up*y,o+up*(y+0.009),r,r,bark,0,12)
            }
        }
        for j in 0..<15 {
            let x=Float(j%5)*0.22+1.55, y=Float(j/5)*0.2+0.49
            rod(V(x,y,2.34),V(x,y,3.05),0.11,0.11,timber*rng.r(0.65,1.22),2)
        }
    }
    func plot(_ j:Int,_ lot:Lot){
        var rng=RNG(seed:UInt64(j+112))
        let p=lotCenter(j)
        pose(V(p.x,0.56,p.y),p.y>0 ? .pi:0)
        if lot.damage>0 {
            for _ in 0..<125 {
                let o=V(rng.r(-3.3,3.3),0,rng.r(-2.6,2.6))
                oval(o,V(rng.r(0.1,0.55),rng.r(0.1,0.8),0.44),stone*rng.r(0.3,0.8),3,7,0.25)
                if rng.r()<0.18 { rod(o,o+dir(rng.r(0,tau))*2+up*rng.r(0,1.3),0.1,0.08,bark,2) }
            }
        } else if lot.work>0 {
            box(.zero,V(6.4,0.38,5.4),stone,3)
            for x:Float in [-3,-1,1,3] {
                for z:Float in [-2.5,0,2.5] { box(V(x,1.55,z),V(0.18,3.1,0.18),timber,2) }
                box(V(x,3,0),V(0.18,0.18,5.48),timber,2)
            }
            for z:Float in [-2.5,0,2.5] { box(V(0,2.89,z),V(6.5,0.16,0.18),bark,2) }
        } else {
            switch lot.use {
            case .vacant:
                for _ in 0..<130 {
                    let root=V(rng.r(-3.9,3.9),-0.04,rng.r(-4,4))
                    for _ in 0..<7 {
                        let d=dir(rng.r(0,tau))
                        blade(root,root+d*0.18+up*rng.r(0.1,0.54),cross(up,d)*0.022,rgb(0x909f3c),0.033)
                    }
                }
                if j<16 { maple(V(2.1,0,-0.75),rng.r(0.8,1.38),rgb(0x789f3e),&rng) }
                else { cedar(V(1,0,0),rng.r(5,9),&rng,true) }
            case .home,.shop: house(lot.use == .shop,&rng)
            case .farm:
                for x in -5...5 {
                    let a=Float(x)*0.6
                    // Continuous raised soil with sloping sides and tapered ends.
                    for k in -18...18 {
                        let z=Float(k)*0.18
                        let fade=smooth(2.85,3.24,abs(z))
                        let sway=0.025*sin(a*3.4+z*2)
                        for i in -4...4 {
                            let u=Float(i)*0.25
                            let crown=1-smooth(0.32,1,abs(u))
                            let h=(0.035+0.089*crown)*(1-fade)-0.048*fade
                            let loc=V(a+0.30*u+sway,h+0.009*sin(z*9+a+u*3),z)
                            let n=normalize(V(u*0.68,1,fade*z*0.16))
                            let idx=start
                            add(loc,n,V(repeating:0.65+0.19*crown),34)
                            if k > -18 && i > -4 {face(idx-10,idx-9,idx,idx-1)}
                        }
                    }
                    for z in -10...10 {
                        let o=V(a+rng.r(-0.104,0.104),0.11,Float(z)*0.286+rng.r(-0.09,0.09))
                        let height=rng.r(0.26,0.57)*(1+0.23*sin(a+o.z*1.73))
                        let leafColor=rgb(0x859d44)*rng.r(0.64,1.12)
                        for _ in 0..<9 {
                            let d=dir(rng.r(0,tau))
                            let middle=o+d*0.084+up*height*rng.r(0.46,0.78)
                            let end=o+d*rng.r(0.16,0.29)+up*height*rng.r(0.42,1.3)
                            let u=cross(d,up)*rng.r(0.013,0.032)
                            quad(o-u*0.45,o+u*0.45,middle+u,middle-u,leafColor*0.77,4,normalize(up-d))
                            blade(middle,end,u,leafColor,0.028)
                        }
                    }
                }
                for s:Float in [-1,1] {
                    for j in -4...4 { box(V(3.42*s,0.36,Float(j)*0.78),V(0.085,0.76,0.085),timber,2) }
                    for y:Float in [0.23,0.56] { box(V(3.42*s,y,0),V(0.075,0.072,6.62),bark,2) }
                }
            default: urban(lot.use,j,&rng)
            }
        }
        pose()
    }
    func urban(_ use:Use,_ j:Int,_ rng:inout RNG){
        let floors=use == .tower ? Int(rng.r(5,j<12 ? 8:13)):use == .flat ? 3:2
        let h=Float(floors)*2.85
        let color=use == .mill ? rgb(0x915c44):rgb([0x455565,0xc9b39a,0xe5e1da,0x687278,0x95847a][j%5])*rng.r(0.84,1)
        if j%4==0 {
            for k in 0..<4 {
                let y=h+0.3+Float(k)*0.22
                box(up*y,V(4-Float(k)*0.36,0.24,3.24-Float(k)*0.31),color*0.78)
            }
            rod(up*(h+1),up*(h+3.1),0.81,0.79,stone,7,18)
            for i in 1...7 {rod(up*(h+1+Float(i)*0.29),up*(h+1.05+Float(i)*0.29),0.82,0.82,bark,7,18)}
        }
        for side:Float in [-1,1] {
            box(V(side*3.16,h+0.17,0),V(0.11,0.36,5.46),color)
            box(V(0,h+0.17,side*2.68),V(6.4,0.36,0.12),color)
            for k in -2...2 {
                if j%3==0 && side>0 {
                    let o=V(2.27,h+0.24,Float(k)*0.86)
                    box(o,V(1.12,0.39,0.86),color)
                    foliage(o+up*0.43,V(0.61,0.49,0.59),rgb(0x5b7834),21,&rng)
                    continue
                }
                let p=V(side*2.24,h+0.18,Float(k)*0.85)
                box(p,V(0.79,0.39,0.72),stone)
                rod(p+up*0.19,p+up*0.22,0.28,0.28,rgb(0x363739),7,10)
            }
        }
        if j%3==1 {
            rod(up*h,up*(h+4),0.066,0.037,stone,7)
            oval(up*(h+4.05),V(repeating:0.075),rgb(0xfd3208),6)
            for k in 0...5 {
                let x=Float(k)*1.2-3
                box(V(x,h*0.5,2.82),V(0.11,h,0.23),color)
                box(V(x,h*0.5,-2.82),V(0.11,h,0.23),color)
            }
        }
        box(up*h*0.5,V(6.34,h,5.42),color)
        box(up*(h+0.52),V(2.9,1.04,2.2),color*0.82)
        for f in 0..<floors {
            let y=Float(f)*2.85
            box(up*(y+2.78),V(6.52,0.19,5.62),color*0.8)
            for s:Float in [-1,1] {
                for k in -2...2 {
                    let x=Float(k)
                    let c=rgb([0x304859,0x445655,0x33455c][j%3])*rng.r(0.68,1.17)
                    box(V(x*1.21,y+1.48,s*2.73),V(j%2==0 ? 1.13:0.81,j%3==0 ? 1.41:1.99,0.06),c,11)
                    box(V(s*3.19,y+1.48,x*1.01),V(0.06,j%2==0 ? 1.51:2.08,0.93),c,11)
                }
            }
            if j%3==0 && use == .tower {
                box(V(0,y+0.28,2.93),V(6.59,0.17,0.86),color)
                box(V(0,y+0.83,3.29),V(6.53,0.81,0.056),rgb(0x536f6f),7)
                for k in -3...3 { box(V(Float(k),y+0.84,3.36),V(0.06,1.04,0.06),color) }
            }
            if use == .flat {
                box(V(0,y+0.12,2.99),V(6.45,0.15,0.86),color)
                box(V(0,y+0.6,3.34),V(6.45,0.84,0.1),color)
            }
        }
        if use == .mill {
            for s:Float in [-1,1] {
                let a=V(2*s,h,0)
                rod(a,a+up*5,0.54,0.35,color,3,14)
                rod(a+up*4,a+up*4.52,0.39,0.37,rgb(0xe3dac2),0,14)
            }
        }
    }
}
