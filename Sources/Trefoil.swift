import Foundation
import simd

// A cluster of florets opens from base to tip. The oldest stems
// curl back to the stalk.
// All coordinates here are metres before the colony's variation in size.
extension Mesh {
    func shamrock(_ level:Int,_ flowering:Bool) {
        let sides=[3,4,6,9][level]
        let leafGreen=V(0.32,0.545,0.19)
        let root=V(0,-0.024,0)
        var scatter=RNG(seed:flowering ? 527:109)
        if flowering {
            let top=Trefoil.head
            let tint=V(0.44,0.643,0.204)
            let mid=V(0.012,0.051,0.004)
            let upper=V(0.001,0.085,0.009)
            flowerStalk(root,mid,upper,top,0.00134,0.0007,tint,sides,[3,5,10,24][level])
            floretHead(top,level)
        }
        // Distinct leaf stalks share a runner at the base of the plant.
        let count=[3,6,9,11][level]
        for j in 0..<count {
            let angle=Float(j)*2.396+scatter.r(-0.69,0.69)
            let d=dir(angle),side=cross(up,d)
            let reach=scatter.r(0.018,0.061)
            let junction=root+d*0.002
            let height=scatter.r(0.031,0.087)*(1.1-(reach-0.018)*4.1)
            let finish=d*reach+up*height
            let mid=(junction+finish)*0.5+side*scatter.r(-0.013,0.013)-up*0.006
            let tint=leafGreen*scatter.r(0.78,1.24)
            if level>0 {
                let thick=max(3,sides-1)
                let height=finish.y-junction.y
                let first=mid-up*(0.285*height)
                let next=finish+side*0.002-up*(0.29*height)
                flowerStalk(junction,first,next,finish,0.00076,0.00042,tint,thick,[1,3,7,12][level])
            } else {
                rod(junction,finish,0.0016,0.0011,tint,135,3)
            }
            let size=scatter.r(0.0138,0.0212)
            let e=angle+scatter.r(-0.66,0.66)
            let incline=scatter.r(0.09,0.89)
            for k in -1...1 {
                let theta=e+Float(k)*2.048
                let axis=dir(theta)
                let length=size*scatter.r(0.884,1.045)
                let tip=normalize(axis+up*(incline+scatter.r(-0.21,0.21)))
                let width=normalize(cross(up,tip))
                let plane=cross(tip,width)
                let curl=scatter.r(0.037,0.254)
                let twist=scatter.r(-0.25,0.25)
                leaflet(finish,tip,width,plane,length,curl,twist,tint,level)
            }
        }
    }
    private func flowerStalk(_ p:V,_ a:V,_ b:V,_ c:V,_ r:Float,_ end:Float,_ tint:V,_ sides:Int,_ rows:Int) {
        // A single transported ring keeps the stem tangent continuous.
        var x=normalize(cross(a-p,south))
        let count=UInt32(sides)
        for j in 0...rows {
            let t=Float(j)/Float(rows),u=1-t
            let y=normalize((a-p)*(u*u)+(b-a)*(2*t*u)+(c-b)*(t*t))
            let point=p*(u*u*u)+a*(3*t*u*u)+b*(3*t*t*u)+c*(t*t*t)
            let radius=(r+(end-r)*t)*(1+0.25*smooth(0.87,1,t))
            let z=normalize(cross(y,x))
            x=normalize(cross(z,y))
            let color=tint*(0.49+0.61*smooth(0.02,0.82,t))
            let k=start
            for i in 0..<sides {
                let f=Float(i)*tau/Float(sides)
                let n=x*cos(f)+z*sin(f)
                add(point+n*radius,n,color*(0.94+0.05*sin(f*3.4)),135,f,t)
                if j>0 {
                    let last=k+UInt32(i),next=k+UInt32((i+1)%sides)
                    face(last-count,next-count,next,last)
                }
            }
        }
    }
    private func leaflet(_ p:V,_ d:V,_ across:V,_ up:V,_ length:Float,_ curl:Float,_ twist:Float,
                         _ tint:V,_ level:Int) {
        if level==0 {
            let x=across*length*0.56
            let k=start
            add(p,up,tint*0.7,136,0,0)
            add(p+d*(length*0.76)-x,up,tint,136,-1,0.73)
            add(p+d*(length*0.76)+x,up,tint,136,1,0.73)
            i += [k,k+1,k+2]
            return
        }
        let span=[1,2,6,12][level],steps=[1,4,9,20][level]
        let width=UInt32(span+1)
        for j in 0...steps {
            let t=Float(j)/Float(steps)
            let rad:Float=sin(.pi*t)
            let breadth=0.436*pow(max(0.00012,rad),0.486)*(0.69+0.56*t)
            let bend=sin(2.41*t)
            let lip=smooth(0.64,1,t)
            for k in 0...span {
                let w=2*Float(k)/Float(span)-1
                let b=abs(w)
                let edge=breadth*(1+0.033*pow(b,5)*cos(43*t))
                let x=edge*w
                let y=0.189*abs(x)-0.048*b*b+curl*bend*t+twist*x*t
                let z=t-0.075*lip*exp(-6.4*b*b)+0.039*lip*b
                let pos=p+length*(across*x+up*y+d*z)
                let tilt=curl*(bend+t*2.41*cos(2.41*t))+twist*x
                let n=normalize(up-d*tilt-across*(0.184*tanh(w*6)-0.096*w+twist*t))
                let u=start
                add(pos,n,tint*(0.66+0.34*t),136,w,t)
                if k>0 && j>0 {face(u-width-1,u-width,u,u-1)}
            }
        }
    }
    private func floretHead(_ p:V,_ level:Int) {
        let cream=V(1,0.984,0.878)
        let count=[0,16,38,48][level]
        if count==0 {
            oval(p,V(0.0123,0.0098,0.0123),cream,137,6)
            return
        }
        // Each blossom has a standard folded over two wings. Lower
        // pedicels darken and bend down while the central buds stay shut.
        var color=RNG(seed:27)
        for j in 0..<count {
            let f=(Float(j)+0.49)/Float(count)
            let d=dir(Float(j)*2.39996)
            let width=cross(up,d)
            let phi=min(1.55,1.063*asin(f)+0.128)
            let old=1-smooth(0.018,0.254,f)
            let age=color.r(0.61,1.01)*old
            let a=phi-old*0.84+color.r(-0.158,0.107)+0.051*sin(Float(j)*7.021)
            let stipe=d*cos(a)+up*sin(a)
            let shoulder=p+up*((f-0.44)*0.0048)
            let base=shoulder+stipe*color.r(0.00313,0.00434)
            let c=V(0.584,0.714,0.286)*(1-0.31*age)
            let open=1-smooth(0.61,0.97,f)
            let pink=V(0.739,0.419,0.372)
            let tint=(cream+(pink-cream)*age)*color.r(0.91,1.04)
            let length=color.r(0.0077,0.0099)*(1-0.31*(1-open))
            let axis=normalize(stipe+up*(0.149+0.18*open-0.28*old)+width*(0.088*sin(Float(j)*26.35)))
            let v=normalize(cross(axis,width))
            if level>=2 {
                rod(shoulder,base,0.00049,0.00067,c,135,level==2 ? 3:5)
                rod(base,base+length*axis*0.26,0.00065,0.00086,c*0.94,135,level==2 ? 3:5)
                if level==3 {
                    for k in 0..<5 {
                        let f=Float(k)*tau*0.2
                        let n=v*cos(f)+width*sin(f)
                        let side=cross(axis,n)
                        let middle=base+axis*(length*0.199)+n*0.000771
                        let end=base+axis*(length*0.38)+n*0.00135
                        let u=start
                        add(base+n*0.00062,n,c*0.62,135)
                        add(middle+side*0.00042,n,c*0.86,135)
                        add(middle-side*0.00042,n,c*0.86,135)
                        add(end,n,c,135)
                        face(u,u+1,u+3,u+2)
                    }
                }
            }
            let rows=[1,3,7,11][level]
            let columns=[1,2,4,6][level]
            let stride=UInt32(columns+1)
            let opening=0.57+0.43*open
            for panel in 0..<(level==3 ? 3:1) {
                let upper=panel==0
                let splay:Float=panel==0 ? 0:panel==1 ? -1:1
                let toward=normalize(v*(upper ? 1:-0.54)+width*(0.841*splay))
                let lateral=cross(toward,axis)
                let white=tint*(upper ? 1:0.865)
                let span:Float=(upper ? 0.00199:0.00147)*opening*(level==1 ? 1.58:1)
                for row in 0...rows {
                    let t=Float(row)/Float(rows)
                    let radius=span*pow(max(0.008,sin(2.94*t)),0.68)*(0.68+0.68*t)
                    let cap=length*(upper ? 1:0.74)*t
                    let bend=span*(0.26+(upper ? 1.27:0.84)*t*t*open)
                    for col in 0...columns {
                        let w=Float(col)*2/Float(columns)-1
                        let x=radius*w,y=bend-radius*w*w*(upper ? 0.441:0.77)
                        let n=normalize(toward+lateral*(1.10*w)-axis*(0.461*t))
                        let q=base+axis*(cap-0.24*radius*w*w)+lateral*x+toward*y
                        let k=start
                        let core=V(0.667,0.508,0.201)
                        add(q,n,core+(white-core)*smooth(0,0.49,t),137,w,t)
                        if col>0 && row>0 {face(k-stride-1,k-stride,k,k-1)}
                    }
                }
            }
        }
    }
}
enum Trefoil {
    static let head=V(0.005,0.123,0.008)
}
