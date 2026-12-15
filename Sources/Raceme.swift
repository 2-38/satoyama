import Foundation
import simd

// The raceme's origin is the node on the vine. The banner, paired wings
// and two sides of the keel all begin inside the same calyx. The petals
// at the bottom of the flower cluster are still enclosed in buds.
extension Mesh {
    static let flowersPerStem=97
    static func spine(_ t:Float)->V {
        let arc=sin(8.27*t)
        return V(t*(0.00219*arc+0.0043*t),-0.418*t,0.005*t*sin(6.2*t+0.21))
    }
    static func node(_ i:Int)->(V,V,V,Float,Float) {
        let t=Float(i)/Float(flowersPerStem-1)
        let h=0.105+0.887*t
        let f=Float(i)
        let radial=dir(2.397*f+0.36*sin(2.4281*f))
        let bloom=1-smooth(0.754,0.919,t)
        let start=spine(h)
        let spread=0.0172+0.0055*sin(f*1.8142)
        let end=start+radial*(spread*(0.368+0.632*bloom))-up*(0.0107+0.0068*bloom+0.0042*cos(f*2.831))
        let axis=normalize(radial*(0.251+bloom)-up*(0.928-0.701*bloom+0.212*sin(f*2.63)))
        let vigor=(0.977+0.077*cos(f*4.52))*(0.487+0.513*smooth(1,0.699,t))
        return (start,end,axis,vigor,bloom)
    }

    func raceme(_ level:Int) {
        let green=rgb(0x837d58),lilac=rgb(0xb092df),snow=rgb(0xf9efff)
        let wing=rgb(0x7d59b3),heart=rgb(0x593d91)
        let steps=Self.flowersPerStem
        let kit=PanelShop(self,level)
        let n=[3,4,6,9][level]
        if level==0 {
            // A tapered group of lobes, never a painted plane.
            var prev:UInt32=start
            for j in 0...14 {
                let u=Float(j)/14
                let o=Self.spine(u)
                let first=start
                let amp=0.04*(1-smooth(0.54,1.14,u))*smooth(0,0.13,u)+0.0015
                for i in 0..<6 {
                    let a=Float(i)*tau/6+Float(j)*0.314
                    let n=dir(a)
                    let p=o+n*(amp*(0.82+0.188*sin(43*a)))
                    let shade=0.998+0.195*sin(a*59+u*162)
                    add(p,normalize(n+up*(0.4-u)),lilac*shade,203)
                }
                if j>0 {
                    for i:UInt32 in 0..<6 {
                        let k=(i+1)%6
                        face(prev+i,prev+k,first+k,first+i)
                    }
                }
                prev=first
            }
            return
        }
        var rachis=[V.zero]
        for i in 0..<steps {rachis.append(Self.node(i).0)}
        kit.cord(rachis,0.00137,green,203,n)
        for i in 0..<steps {
            let (upper,cup,d,size,open)=Self.node(i)
            let pigment=0.961+0.084*sin(Float(i)*8.783)
            let x=normalize(cross(up,d))
            let y=cross(d,x)
            if level==1 {
                rod(upper,cup,0.00086,0.0015,green,203,3)
            } else {
                let shift=normalize(cup-upper)
                let side=(cup+upper)*0.5+(up*0.0016+x*0.0023)*sin(Float(i)*2.15)
                kit.cord([upper,side,cup-shift*0.002,cup],0.00057,green,203,n)
                rod(cup-shift*0.0044,cup+d*0.00049,0.00109,0.0031*size,green,203,n)
            }
            if open<0.09 {
                kit.spun(cup,d,[P(-0.0005,0.00061),P(0.0024,0.00354),P(0.0092,0.00405),
                                  P(0.014,0.00217),P(0.0154,0.00015)].map{$0*size},lilac*pigment,203,n)
                continue
            }
            for part in 0..<(level==1 ? 2:5) {
                let primary=part==0
                let fan=primary ? [1,3,7,14][level]:[1,2,5,10][level]
                let rows=primary ? [1,3,8,18][level]:[1,2,4,10][level]
                let shade=part<3 ? wing:heart
                let side:Float=part%2==0 ? 1:-1
                let future=sin(Float(i)*2.318)
                func shape(_ v:Float,_ s:Float)->V {
                    let delta=sqrt(max(0.0001,4*v*(1-v)))
                    let swell=0.044+delta*(0.546+0.754*v)
                    let w=s*open
                    let s2=s*s
                    if primary {
                        let span=0.0134*w*swell
                        let ruffle=(0.46*sin(11*s+2*future)+0.54*cos(16*s))*v*v*0.0006
                        let fold=1-abs(s)
                        let tip=0.0039*v*v*s2+0.0017*v*exp(-18*s2)
                        let h=(0.019*v-tip+ruffle)*open
                        let z=0.0064*sin(v*2.141)-0.0027*s2*swell+0.0025*fold*v
                        return V(span,h,open*z+(1-open)*v*0.018)
                    }
                    if level==1 {
                        return V(s*swell*0.011,-v*0.008,0.016*v)
                    }
                    if part<3 {
                        let h=(-0.0083*v+0.0067*s*swell)*open
                        let span=side*(0.0017+0.0052*swell+0.0023*s*swell)*open
                        return V(span,h,v*0.01764)
                    }
                    let h=(-0.0062*v+0.0042*s*swell)*open
                    return V(side*(0.0036-0.00371*s2)*swell*open,h,v*0.0167)
                }
                let first=start
                let stride=UInt32(fan+1)
                for k in 0...rows {
                    let v=Float(k)/Float(rows)
                    for j in 0...fan {
                        let t=2*Float(j)/Float(fan)-1
                        let p=shape(v,t)
                        let a=shape(v,t+0.002)-shape(v,t-0.002)
                        let b=shape(min(v+0.001,1),t)-shape(max(v-0.001,0),t)
                        let axis=cross(a,b)
                        let n=length_squared(axis)>1e-25 ? normalize(axis):south
                        let pale=smooth(0.631,0.127,length(P(0.747*t,v-0.284)))
                        let c=primary ? lilac+(snow-lilac)*pale:shade*(0.863+0.39*v)
                        let q=cup+(x*p.x+y*p.y+d*p.z)*size
                        let normal=x*n.x+y*n.y+d*n.z
                        add(q,normal,c*pigment,primary ? 200:201,t,v)
                        if k>0 && j>0 {
                            let here=first+UInt32(k)*stride+UInt32(j)
                            face(here-stride-1,here-stride,here,here-1)
                        }
                    }
                }
            }
        }
    }

    func wisteriaLeaves(_ level:Int) {
        let green=rgb(0x669433),leaf=rgb(0x81a346)
        let kit=PanelShop(self,level)
        func mid(_ t:Float)->V {V(0.013*sin(3.63*t),0.027*sin(3.23*t)-0.024*t*t,0.235*t)}
        let chain=(0...7).map{mid(Float($0)/7)}
        kit.cord(chain,level==0 ? 0.002:0.00106,green,204,max(3,level*3+1))
        for i in 1...7 {
            let t=Float(i)/7
            for s:Float in [-1,1] where i != 7 || s>0 {
                let end=i==7
                let curl:Float=end ? 0.165:1-t*0.39
                let d=normalize(V(s*curl,-0.37*t,end ? 1:0.21+t*0.53))
                let x=normalize(cross(up,d))
                let y=cross(d,x)
                let length:Float=0.052+t*0.018+0.0043*cos(s+3.71*t)
                let width:Float=length*(0.213+0.023*s)
                let o=chain[i]
                let rows=[2,5,10,17][level],cols=[1,2,4,8][level]
                let phase=Float(i)*83.721+s
                let torsion=sin(phase)*0.32
                var spine=[V]()
                for j in 0...rows {
                    let v=Float(j)/Float(rows)
                    let wide=(0.026+sin(pow(v,0.904)*3.141)*0.965)*width
                    let along=length*v
                    let rise=length*(0.081*sin(3.91*v)-0.132*v*v+0.029*v*cos(phase))
                    let point=o+y*rise+d*along
                    let grad=0.317*cos(3.91*v)-0.264*v+0.029*cos(phase)
                    spine.append(point+y*0.000091)
                    let tint=leaf*(0.907+0.093*cos(phase)+0.13*v)
                    for k in 0...cols {
                        let a=2*Float(k)/Float(cols)-1
                        let q=point+wide*a*(x+y*(torsion*v-0.204*a))
                        let n=normalize(y-d*grad-x*(torsion*v-0.408*a))
                        add(q,n,tint,202,a,v)
                        if j>0 && k>0 {
                            let h=start-1,r=UInt32(cols+1)
                            face(h-r-1,h-1,h,h-r)
                        }
                    }
                }
                if level==3 {
                    kit.cord(spine,0.00022,green*1.191,204,4)
                }
            }
        }
    }
}
