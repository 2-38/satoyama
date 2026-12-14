import Foundation
import simd

extension Mesh {
    // Curtain rod and hanging tabs. Draw the same five panels at every
    // distance, including the two hems and the open slits at their sides.
    func veranda(_ shop:Bool,_ curtain:V,_ rng:inout RNG) {
        let brass=rgb(0xb19558)
        let rail=V(-1.041,2.546,2.958)
        rod(rail-east*1.154,rail+east*1.154,0.022,0.022,timber,2,12)
        for s:Float in [-1,1] {
            let end=rail+east*1.087*s
            rod(end-up*0.037,end+up*0.142,0.008,0.008,brass,7)
            rod(end+up*0.13,end+up*0.13-south*0.57,0.023,0.023,bark,2)
        }
        for j in -2...2 {
            let o=rail+east*(Float(j)*0.38)
            for k in -1...1 {
                let p=o+east*(Float(k)*0.137)
                box(p-south*0.023,V(0.056,0.13,0.009),curtain)
                box(p+south*0.023,V(0.056,0.13,0.009),curtain)
                box(p+up*0.061,V(0.056,0.009,0.05),curtain)
            }
            let phase=Float(j)*1.721
            fit(.screen,o+south*0.026-up*0.058,east,up,south,curtain,
                size:0.59,bounds:1,phase:phase,wind:0.033)
        }
        for x:Float in [-2.6,2.56] {
            let p=V(x,2.22,3.08)
            let paper=shop ? rgb(0xe96239):rgb(0xffcf84)
            rod(p+up*0.342,p+up*0.514,0.005,0.005,brass,7,8)
            fit(.light,p,east,up,south,paper,size:0.54,bounds:0.423)
        }

        // Timber rests on two cross rails. Turn a subset of logs with
        // split sides down, leaving the rings and irregular end grain visible.
        woodPile(V(1.99,0.425,2.717),1,&rng)
    }
    func woodPile(_ middle:V,_ scale:Float,_ rng:inout RNG) {
        for z:Float in [-0.21,0.21] {
            box(middle+south*(z*scale),V(1.177,0.092,0.085)*scale,bark,2)
            for side:Float in [-1,1] {
                let p=middle+V(side*0.558,0.185,z)*scale
                box(p,V(0.049,0.466,0.069)*scale,bark,2)
            }
        }
        var gen=RNG(seed:rng.seed ^ 0x3737746)
        for j in 0..<15 {
            let row=j<5 ? 0:j<9 ? 1:j<13 ? 2:3
            let split=[1,4,7,10,11,12,13].contains(j)
            let x=Float(j-[0,5,9,13][row])*0.211+[-0.423,-0.316,-0.384,-0.284][row]
            let y:Float=0.148+Float(row)*0.181+gen.r(-0.008,0.007)
            let point=middle+V(x+gen.r(-0.011,0.012),y,gen.r(-0.067,0.052))*scale
            let theta=split ? gen.r(-0.63,0.62)+(row==2 ? Float.pi:0):gen.r(0,tau)
            let radius=gen.r(0.098,0.111)*scale
            let branch=V(cos(theta),sin(theta),0)
            let gain=rng.r(0.781,1.111)
            fit(split ? .splitLog:.firewood,point,branch*radius,cross(south,branch)*radius,
                south*(scale*gen.r(0.269,0.341)),rgb(0xbb925f)*gain,size:0.21*scale,bounds:0.42*scale,phase:gen.r(0,tau))
        }
    }

    // The top edge stays still. PiecePoint adds a breeze to these folds.
    func noren(_ level:Int) {
        let columns=[5,13,32,59][level],rows=[3,9,24,58][level]
        let step=UInt32(columns+1)
        func surface(_ x:Float,_ v:Float)->V {
            let curve:Float=0.013*sin(x*10.27+v*2.33)+0.007*sin(x*23.8-v)
            let curl:Float=0.0043*sin(x*36+3*v)*smooth(0.17,1,v)
            let y:Float = -0.803*v+0.008*v*sin(x*10.41+1.1)
            return V(0.364*(x-0.5),y,smooth(0,0.19,v)*curve+curl)
        }
        for row in 0...rows {
            let t=Float(row)/Float(rows)
            for j in 0...columns {
                let u=Float(j)/Float(columns)
                let p=surface(u,t),dx=surface(u+0.001,t)-surface(u-0.001,t)
                let dy=surface(u,t+0.001)-surface(u,t-0.001)
                let n=normalize(cross(dy,dx))
                let k=start
                add(p,n,V(repeating:1),57,u,t)
                if row>0 && j>0 {face(k-1-step,k-1,k,k-step)}
            }
        }
    }
    func chochin(_ level:Int) {
        let sides=[12,24,40,62][level]
        let ribs=26
        let bands=[12,26,104,208][level]
        let scale=UInt32(sides)
        for j in 0...bands {
            let v=Float(j)/Float(bands)
            let y=(v-0.5)*0.576
            let wave=v*Float(ribs)*tau
            let comb:Float=level<2 ? 0:0.0027
            let radius:Float=0.188*sqrt(1-7.19*y*y)+comb*cos(wave)
            let dr:Float=1.35*y/sqrt(1-7.19*y*y)+comb*283.61*sin(wave)
            for i in 0..<sides {
                let theta=Float(i)*tau/Float(sides)
                let n=dir(theta),p=up*y+radius*n
                let a=start
                add(p,normalize(n+dr*up),V(repeating:1),58,sin(theta)*0.85+cos(theta)*0.216,v)
                if j>0 {
                    let b=a+1-UInt32(i==sides-1 ? sides:0)
                    face(a-scale,b-scale,b,a)
                }
            }
        }
        for s:Float in [-1,1] {
            let end=up*s
            let dark=V(0.197,0.187,0.157)
            rod(end*0.279,end*0.307,0.132,0.117,dark,7,sides)
            rod(end*0.305,end*0.344,0.118,0.103,dark*0.83,7,sides)
            if level>0 {
                rod(end*0.291,end*0.30,0.129,0.129,dark*1.46,7,sides)
                rod(end*0.332,end*0.339,0.113,0.111,dark*1.28,7,sides)
                rod(end*0.343,end*0.352,0.08,0.076,dark*0.69,7,sides)
            }
        }
    }

    // Saw cuts have bark, cambium and exposed wood in separate rings.
    // Irregular section, continuous ring coordinates and cuts at both ends.
    func logSection(_ level:Int,_ split:Bool=false) {
        let sides=[9,18,48,92][level]
        let rings=[2,4,12,29][level]
        let width=UInt32(sides)
        let one=V(repeating:1)
        func limb(_ a:Float,_ t:Float)->V {
            let r:Float=1+0.043*cos(a*2+t*0.75)+0.013*cos(13*a+t)+0.025*cos(5*a+1.3)
            let u=t+0.014*sin(a*3.0+t)+0.009*cos(a*12)
            var p=V(sin(a)*r,cos(a)*r,u)
            if split {
                p.y=max(-0.32+0.121*p.x+0.018*sin(p.x*11+t),p.y)
                p.y=(p.y-0.32)*1.39
            }
            return p
        }
        for j in 0...rings {
            let t=2*Float(j)/Float(rings)-1
            for i in 0..<sides {
                let a=Float(i)*tau/Float(sides)
                let p=limb(a,t)
                let dx=limb(a+0.009,t)-limb(a-0.009,t)
                let dz=limb(a,t+0.008)-limb(a,t-0.008)
                let n=normalize(cross(dz,dx))
                let k=start
                let tone=split && p.y < -0.685 ? one*0.971:V(0.433,0.47,0.539)
                add(p,n,tone,59,p.x+0.48*p.y,t)
                if j>0 {
                    let next=k+1-UInt32(i==sides-1 ? sides:0)
                    face(k-width,k,next,next-width)
                }
            }
        }
        for s:Float in [-1,1] {
            let profile:[Float]=level<1 ? [0.001,0.91,1]:[0.0007,0.25,0.56,0.89,0.921,0.937,0.994,1]
            for (j,r) in profile.enumerated() {
                for i in 0..<sides {
                    let a=Float(i)*tau/Float(sides)
                    let d=limb(a,s)
                    let dz=r<0.94 ? (1-r)*0.002:0.003
                    let p=V(r*d.x,r*d.y,s+(d.z-s)*r+s*dz)
                    let n=normalize(south*s+V(d.x,d.y,0)*smooth(0.957,1,r))
                    let k=start
                    let tint=r>0.927 ? V(0.51,0.475,0.462):one*(r>0.84 ? 1.1:1)
                    add(p,n,tint,60,p.x,p.y)
                    if j>0 {
                        let q=k+1-UInt32(i==sides-1 ? sides:0)
                        face(k-width,k,q,q-width)
                    }
                }
            }
        }
    }

}
