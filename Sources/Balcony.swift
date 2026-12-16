import Foundation
import simd

// A tree in a pot and fabric aired over a rail, attached to the deck
// coordinate system. Placement never consumes a simulation random value.
extension Mesh {
    func household(_ deck:Frontage.Deck,_ plot:Int,_ floor:Int,_ side:Float) {
        let y=Float(floor)*2.85
        let z=south*side,x=east*side
        var r=RNG(seed:UInt64(49752+120971*plot+4239*floor+(side>0 ? 793:0)))
        let towardsRight=r.r()>0.5
        let edge=towardsRight ? deck.right-0.544:deck.start+0.544
        let center=0.5*(deck.start+deck.right)
        if r.r()<(side>0 ? 0.737:0.371) {
            let angle=r.r(-3.14,3.14)
            let facing=cos(angle)*z+sin(angle)*x
            let scale=r.r(0.728,1.043)
            let root=x*edge+V(0,y+0.199,3.212*side)
            let tone=V(r.r(0.87,1.184),r.r(0.92,1.12),r.r(0.89,1.18))
            let view=rotate(x*(towardsRight ? -1:1)+z*0.113)
            fit(.potted,root,cross(up,facing)*scale,up*scale,facing*scale,tone,
                size:0.81*scale,bounds:1.681*scale+0.055,phase:angle+Float(floor),info:atan2(view.x,view.z))
        }
        // Airing is for rails with a thin metal cap. Both faces fall
        // clear of the balusters. On enclosed terraces the sill is wider.
        if deck.barrier == .ceramicGuard || r.r()>0.413 {return}
        let colours=[0xe0d2b9,0x4b6c7e,0xaac4cb,0xf2ece1,0x736d5c,0x7d889a,0xb87155]
        let count=deck.bays.count>3 && r.r()>0.45 ? 2:1
        for i in 0..<count {
            let u=center+(Float(i)-Float(count-1)*0.5)*1.21
            let crest=x*u+V(0,y+1.295,3.691*side)
            let sample=(plot+floor*3+i)%colours.count
            fit(.airing,crest,x,up,z,rgb(colours[sample]),
                size:0.654,bounds:0.991,phase:r.r(0,tau),info:r.r())
        }
    }

    func potted(_ level:Int) {
        let kit=PanelShop(self,level)
        let n=[6,13,25,57][level]
        let clay=rgb(0x92624d),bark=rgb(0x73523a)
        if level==0 {
            rod(.zero,up*0.349,0.096,0.158,clay,193,n)
        } else {
            let pot=[P(0,0.016),P(0,0.164),P(0.009,0.167),P(0.033,0.169),P(0.034,0.151),
                     P(0.012,0.147),P(0.012,0.107),P(0.024,0.102),P(0.046,0.106),
                     P(0.284,0.152),P(0.289,0.166),P(0.341,0.17),P(0.349,0.165),
                     P(0.351,0.157),P(0.348,0.149),P(0.261,0.137)]
            kit.spun(.zero,up,pot,clay,193,n)
            rod(up*0.287,up*0.296,0.144,0.145,rgb(0x44382a),193,n)
            if level>1 {
                for i in 0..<58 {
                    let t=Float(i)
                    let o=up*0.295+dir(2.397*t)*(0.035+0.086*sqrt(t/58))
                    oval(o,V(0.016,0.008,0.013),bark*(0.845+0.331*sin(31*t)),193,level*3,0.093)
                }
            }
        }
        let span=V(0.024,0.967,-0.035)
        let points=[up*0.276,V(-0.031,0.516,0.006),V(0.043,0.769,-0.019),span]
        kit.cord(points,0.017,bark,195,max(4,n/3))
        for j in 0..<15 {
            let t=Float(j)/14
            let a=2.3991*Float(j)
            let radial=dir(a)
            let b=1+min(1,j/8)
            let begin=points[b]+(points[b+1]-points[b])*(Float(j%8)*0.124)
            let p=begin+radial*(0.148-0.089*t)+up*(0.064+0.133*t)
            let v=p+radial*(0.061-0.014*t)+up*0.102
            kit.cord([begin,p,v],0.00425,bark,195,level*3+3)
            var rng=RNG(seed:5819+UInt64(j*19))
            for k in 0..<4 {
                let lean=Float(k)/4
                let o=p+(v-p)*lean
                let angle=a+rng.r(-1.72,1.72)
                let q=o+dir(angle)*rng.r(0.048,0.086)+up*rng.r(0.034,0.133)
                if level>0 {kit.cord([o,q],0.0019,bark,195,3+level*2)}
                let odd=Float(k%2)
                for h in 0..<6 {
                    let t=Float(h)*0.2
                    let d=normalize(dir(angle+2.399*Float(h)+odd)+up*(1.138*t-0.164))
                    let size=rng.r(0.062,0.084)
                    let hue=rgb((k+j)%2==0 ? 0x74913f:0x48672f)*rng.r(0.8,1.122)
                    if level==0 && h>1 {continue}
                    let origin=level==0 ? o:o+(q-o)*t
                    leafStrip(origin,d,size*(level==0 ? 1.725:1),hue,level)
                }
            }
        }
    }

    private func leafStrip(_ o:V,_ d:V,_ width:Float,_ hue:V,_ level:Int) {
        let x=normalize(cross(up,d)),y=cross(d,x)
        let a=[2,4,8,18][level],b=[1,2,4,8][level]
        for i in 0...a {
            let u=Float(i)/Float(a)
            let halfWidth=width*0.26*(0.043+sin(u*3.139))
            let p=o+width*(d*u+y*(0.167*sin(2.313*u)-0.275*u*u))
            let rise=0.386*cos(2.313*u)-0.55*u
            for k in 0...b {
                let s=2*Float(k)/Float(b)-1
                let q=p+halfWidth*(x*s-y*(0.281*s*s))
                add(q,normalize(y+x*(0.562*s)-d*rise),hue*(0.815+0.287*u),196,s,u)
                if k>0 && i>0 {
                    let z=start-1,h=UInt32(b+1)
                    face(z-h-1,z-1,z,z-h)
                }
            }
        }
    }

    // Start at the inside hem, roll over the top of the cap, then fall
    // down the outside. The two tails move independently in the breeze.
    func airing(_ level:Int) {
        let kit=PanelShop(self,level)
        let white=V(repeating:1)
        let rows=[5,11,26,62][level],cols=[6,14,38,121][level]
        let bends=[6,12,20,36][level]
        var line=[P]()
        for i in (0...rows).reversed() {line.append(P(-0.053,-0.026-0.708*Float(i)/Float(rows)))}
        for i in 1...bends {
            let a=Float(i)*Float.pi/Float(bends)
            let c=cos(a),s=sin(a)
            let z:Float=0.053*(c>0 ? -1:1)*sqrt(abs(c))
            line.append(P(z,-0.026+0.029*sqrt(max(0,s))))
        }
        for i in 1...rows {line.append(P(0.053,-0.026-0.786*Float(i)/Float(rows)))}
        func drape(_ row:Int,_ x:Float) -> V {
            let a=line[row]
            let sign:Float=a.x>0 ? 1:-1
            let t=max(0,-a.y-0.026)
            let ripple=0.58*sin(19.6*x+2.23*t)+0.38*sin(32.5*x-1.884*t)
            let y=a.y+t*t*(0.0197*ripple+0.019*x*x)
            let z=a.x+sign*t*(0.056*ripple+0.063)
            return V(0.436*x+t*0.0083*sin(x*6.01),y,z)
        }
        let stride=UInt32(cols+1)
        for j in line.indices {
            for k in 0...cols {
                let x=Float(k)*2/Float(cols)-1
                let q=drape(j,x)
                let dx=drape(j,x+0.001)-drape(j,x-0.001)
                let dy=drape(min(j+1,line.count-1),x)-drape(max(0,j-1),x)
                add(q,normalize(cross(dy,dx)),white,209,x,line[j].y)
                if j>0 && k>0 {
                    let a=start-1
                    face(a-1-stride,a-1,a,a-stride)
                }
            }
        }
        for s:Float in [-1,1] {
            let x=0.302*s
            var fold=[V(x,-0.133,-0.055),V(x,-0.051,-0.064)]
            let count=4+level*9
            for i in 0...count {
                let a=Float(i)*Float.pi/Float(count)
                fold.append(V(x,-0.027+sin(a)*0.042,-0.064*cos(a)))
            }
            fold+=[V(x,-0.051,0.064),V(x,-0.133,0.055)]
            let blue=rgb(0xacc5c4)
            kit.cord(fold,0.008,blue,210,4+level*3,facet:east,flat:1.855)
            if level>0 {
                for h:Float in [-1,1] {
                    let end=V(x,-0.122,0.065*h)
                    kit.stamp(end,east,up,V(0.037,0.031,0.015),0.003,blue,210)
                }
            }
        }
    }
}
