import Foundation
import simd

extension Coachwork {
    func cargoBed() {
        // Ladder frame and sprung rear axle below a 650 mm load floor.
        let steel=rgb(0x595654),enamel=paint*0.921
        for s:Float in [-1,1] {
            let x=s*0.361
            m.box(V(x,0.383,-0.609),V(0.096,0.159,1.924),seal,154)
            m.box(V(x,0.481,-0.609),V(0.122,0.031,1.944),trim,146)
            let n=n(4,8,16,26)
            let a=axles.x
            for i in 0..<(level==0 ? 1:4) {
                let l=Float(i)
                let u=0.506-0.082*l
                shop.skin(n,1,up,trim,146){t,j in
                    let z=(t-0.5)*2*u
                    return V(x+(j-0.5)*0.08,0.337+0.31*z*z+0.012*l,z+a)
                }
            }
            let bottom=V(s*0.627,hub,a)
            let r:Float=0.305
            let points=(0...n).map{t -> V in
                let angle=Float(t)/Float(n)*Float.pi
                return bottom+V(0,sin(angle)*r,cos(angle)*r)
            }
            let array=[points[0]-up*0.053]+points+[points[n]-up*0.091]
            for j in 0..<array.count-1 {
                let p=array[j],q=array[j+1]
                m.quad(p-east*0.111,p+east*0.111,q+east*0.111,q-east*0.111,trim,146)
            }
            shop.cord(array.map{$0+east*s*0.104},0.014,enamel,145,7)
            m.box(V(s*0.622,0.206,a-0.306),V(0.212,0.218,0.017),black,154)
            shop.stamp(V(0.419*s,0.362,-0.096),east,south,V(0.443,0.521,0.307),0.04,steel,146)
            if level>=1 {
                let q=V(s*0.65,0.373,-0.176)
                m.rod(q-east*s*0.021,q+east*s*0.02,0.058,0.061,seal,154,13)
                for j in 0...1 {
                    shop.stamp(V(0.419*s,0.359,-0.237+Float(j)*0.31),east,south,V(0.453,0.054,0.324),0.019,trim,154)
                }
            }
            tailLamp(V(s*0.511,0.417,-1.635))
        }
        plate(-1.629,0.402,-1)
        m.box(V(0,0.413,-1.592),V(1.281,0.184,0.089),trim,154)
        shop.stamp(V(0,0.611,-0.706),east,south,V(1.453,1.906,0.078),0.033,enamel,145)
        let mat=rgb(0x615f55)
        m.box(V(0,0.65,-0.705),V(1.374,0.02,1.893),mat,154)
        // Roll-formed boards with interleaved knuckles and tie eyes.
        for i in 0...2 {
            let rear=i==2,side:Float=i==0 ? -1:1
            let out=rear ? -south:east*side
            let u=cross(up,out)
            let a=rear ? V(0,0.789,-1.649):V(side*0.704,0.789,-0.691)
            let width:Float=rear ? 1.416:1.871
            shop.stamp(a,u,up,V(width,0.286,0.044),0.015,paint,145)
            if level==0 {continue}
            for j in -1...1 {
                let span=width-0.106
                let p=a+out*0.023+up*(Float(j)*0.078)
                shop.stamp(p,u,up,V(span,0.049,0.027),0.023,enamel,145,lip:0.011)
                shop.stamp(p+out*0.003,u,up,V(span-0.046,0.027,0.031),0.013,paint,145)
            }
            for j in -1...1 {
                let p=a+u*(width*0.409*Float(j))+out*0.023-up*0.149
                m.rod(p-u*0.083,p+u*0.083,0.014,0.014,seal,154,n(5,7,12,22))
                if level<2 {continue}
                for k in -1...1 {
                    let q=p+u*(0.058*Float(k))
                    m.rod(q-u*0.026,q+u*0.026,0.021,0.021,light,146,n(5,8,14,26))
                    let l:Float=k==0 ? -1:1
                    m.block(q+up*(l*0.033),u*0.021,up*0.038,out*0.009,light,146)
                    let bolt=q+up*(l*0.055)
                    m.rod(bolt,bolt+out*0.016,0.009,0.009,trim,146,6)
                }
                let start=p+u*(j==0 && !rear ? -0.151*side:0)
                let hook=[start-up*0.044,start-up*0.079,start-up*0.101+out*0.023,start-up*0.079+out*0.036]
                shop.cord(hook,0.0069,light,146,8)
            }
        }
        for x:Float in [-0.601,-0.213,0.213,0.601] {
            let p=V(x,0.656,0.235)
            m.rod(p,p+up*0.994,0.022,0.019,trim,146,n(5,7,11,19))
            if abs(x)>0.46 {
                let a=p+up*0.53
                m.rod(a,a-up*0.49-south*0.237,0.014,0.014,trim,146,12)
            }
        }
        for y:Float in [0.904,1.643] {
            m.rod(V(-0.619,y,0.235),V(0.619,y,0.235),0.023,0.023,trim,146,n(6,8,14,22))
        }
        for row in 0...2 {
            for x:Float in [-0.304,0.304] {
                let o=V(x,0.67,-0.101-Float(row)*0.402)
                let stack=row==0 || row==1 && x>0
                basket(o,!stack,row==2)
                if stack {basket(o+up*0.253,true,row==2)}
            }
        }
    }
    func basket(_ p:V,_ load:Bool,_ blue:Bool) {
        let c=blue ? rgb(0x557994):rgb(0xd8913e)
        if level<2 {
            m.box(p+up*0.127,V(0.578,0.376,0.378)*V(1,0.675,1),c,154)
            m.box(p+up*0.246,V(0.595,0.024,0.393),c*0.73,154)
        } else {
            m.box(p,V(0.578,0.014,0.378),c,154)
            for j in 0..<4 {
                let u=dir(tau*Float(j)*0.25)
                let across=cross(up,u)
                let w:Float=j%2==0 ? 0.578:0.378
                let dist:Float=j%2==0 ? 0.189:0.289
                let o=p+u*dist
                for k in 0...4 {
                    let y=0.011+Float(k)*0.059
                    if k==3 {
                        for x:Float in [-1,1] {
                            m.block(o+up*y+across*(x*(w*0.25+0.034)),across*(w*0.25-0.034),up*0.008,u*0.006,c,154)
                        }
                    } else {
                        m.block(o+up*y,across*(w*0.5+0.006),up*0.009,
                                u*(k==4 ? 0.012:0.006),c,154)
                    }
                }
                let n=j%2==0 ? 8:5
                for k in -n...n {
                    let x=Float(k)*w*0.5/Float(n)
                    let h:Float=abs(x)<0.071 ? 0.134:0.246
                    m.block(o+up*(0.5*h)+across*x,across*0.005,up*(h*0.5),u*0.0057,c*0.888,154)
                }
                if level==3 {
                    m.rod(o+up*0.242+across*0.074,o+up*0.242-across*0.074,0.012,0.012,c,154,9)
                }
            }
        }
        if !load {return}
        m.box(p+up*0.167,V(0.544,0.073,0.341),blue ? rgb(0x475630):rgb(0xb77634),153)
        if level<2 {return}
        var rng=RNG(seed:UInt64(abs(p.z)*41398+50109*p.y))
        let size=blue ? V(0.058,0.062,0.061):V(0.043,0.039,0.042)
        let nx=blue ? 4:6,ny=blue ? 3:4
        for j in 0..<ny {
            for i in 0..<nx {
                let x=(Float(i)+0.5)*0.542/Float(nx)-0.271+rng.r(-0.004,0.004)
                let z=(Float(j)+0.5)*0.338/Float(ny)-0.169+rng.r(-0.004,0.004)
                let o=p+V(x,0.215+rng.r(-0.008,0.011),z)
                let color=rgb(blue ? 0x96a34a:0xf49536)*rng.r(0.81,1.11)
                m.oval(o,size,color,153,level==3 ? 18:8)
                if level==3 {
                    let stalk=o+V(rng.r(-0.01,0.01),size.y*0.982,rng.r(-0.01,0.01))
                    m.rod(stalk,stalk+up*0.006,0.0076,0.0044,rgb(0x657330),153,7)
                }
            }
        }
    }
}
