import Foundation
import simd

extension Mesh {
    func roofArbor(_ level:Int) {
        let n=[0,1,2,4][level],kit=PanelShop(self,level)
        let oak=rgb(0xaa7952),steel=rgb(0x363937),light=rgb(0x919588)
        for s:Float in [-1,1] {
            for t:Float in [-1,1] {
                let foot=V(s*1.51,0,t*0.846)
                extrusion(foot+up*1.151,up*1.151,east*0.052,south*0.052,0.008,steel,63,n)
                if level==0 {continue}
                kit.stamp(foot+up*0.011,east,south,V(0.231,0.228,0.025),0.016,steel,63)
                for h:Float in [0.107,2.207] {
                    kit.stamp(foot+up*h,east,south,V(0.121,0.121,0.201),0.009,light*0.51,63)
                    for a:Float in [-1,1] {
                        let lug=foot+V(0,h+0.061*a,0.06*t)
                        rod(lug,lug+south*(0.014*t),0.014,0.014,light,63,6)
                        let pin=foot+V(0.061*s,h+0.061*a,0)
                        rod(pin,pin+east*(0.014*s),0.014,0.014,light,63,6)
                    }
                }
                for x:Float in [-0.078,0.078] {for z:Float in [-0.078,0.078] {
                    let bolt=foot+V(x,0.026,z)
                    kit.spun(bolt,up,[P(-0.003,0.023),P(0.004,0.022),P(0.005,0.012)],light,63,level*5)
                    rod(bolt,bolt+up*0.023,0.014,0.014,light,63,6)
                }}
            }
            extrusion(V(0,2.349,0.846*s),east*1.682,up*0.078,south*0.051,0.006,steel,63,n)
            extrusion(V(1.51*s,2.361,0),south*1.042,up*0.065,east*0.046,0.008,steel,63,n)
        }
        for j in -9...9 {
            let x=Float(j)*0.162
            let d=V(0.024,0.071,0)
            extrusion(V(x,2.504,0),south*1.069,d,V(0.033,-0.011,0),0.006,oak*(1+0.123*sin(Float(j)*17.21)),194,n)
            if level>1 {
                for t:Float in [0.846,-0.846] {
                    let foot=V(x-0.021,2.436,t)
                    kit.stamp(foot,east,south,V(0.107,0.067,0.014),0.004,light,63)
                    for side:Float in [-1,1] {
                        let o=foot+V(0.039*side,0.032,0)
                        box(o,V(0.01,0.057,0.065),steel,63)
                        rod(o,o+east*(0.011*side),0.008,0.008,light,63,6)
                    }
                }
            }
        }
    }

    func roofSeat(_ level:Int) {
        let n=[0,1,2,4][level]
        let oak=rgb(0xaa7448),steel=rgb(0x41453e)
        for s:Float in [-0.664,0.664] {
            extrusion(V(s,0.367,0),south*0.294,up*0.037,east*0.033,0.008,steel,63,n)
            for t:Float in [-0.192,0.192] {
                let a=V(s,0,t*1.22)
                let axis=normalize(V(0,0.371,-t*0.22))
                extrusion(a+axis*0.186,axis*0.186,east*0.031,cross(axis,east)*0.029,0.007,steel,63,n)
            }
            let tilt=normalize(V(0,1,-0.18))
            extrusion(V(s,0.579,-0.248),tilt*0.293,east*0.027,cross(east,tilt)*0.021,0.009,steel,63,n)
        }
        for j in -2...2 {
            let pos=V(0,0.418-0.011*cos(Float(j)*1.1),Float(j)*0.113)
            extrusion(pos,east*0.886,south*0.052,up*0.022,0.009,oak*(1+0.13*sin(Float(j)*8.8)),194,n)
            if level>=2 {
                for side:Float in [-0.666,0.666] {
                    let p=pos+V(side,0.02,0)
                    rod(p,p+up*0.004,0.0068,0.0057,steel,63,6+n*2)
                }
            }
        }
        for j in 0...2 {
            let pos=V(0,0.53+Float(j)*0.143,-0.188-Float(j)*0.026)
            extrusion(pos,east*0.886,V(0,0.065,-0.0117),V(0,0.004,0.022),0.009,oak,194,n)
        }
    }

    // Keep the older twigs and terminal buds at all distances. Only
    // unfold individual leaf pairs as the cluster comes near.
    private func greenShoot(_ level:Int,_ a:V,_ b:V,_ size:Float,_ shade:V,_ turn:Float) {
        let d=normalize(b-a)
        let x=normalize(cross(d,abs(d.y)>0.93 ? south:up))
        let y=cross(d,x)
        if level>0 {rod(a,b,0.0035,0.0016,rgb(0x736035),195,level*2+2)}
        let count=[3,5,8,10][level]
        for j in 0..<count {
            let t=(Float(j)+0.88)/Float(count)
            let phi=Float(j)*2.397+turn
            let radial=x*cos(phi)+y*sin(phi)
            let w=normalize(d*(0.31+0.46*t)+radial*(1.1-0.34*t)+up*0.114)
            let across=normalize(cross(d,w))
            let facing=cross(w,across)
            let root=a+(b-a)*t
            let length=size*(0.812+0.205*cos(Float(j)*2.56))*(level==0 ? 1.376:1)
            let width=length*[0.495,0.391,0.324,0.29][level]
            let color=shade*(0.787+0.301*t+0.11*cos(phi))
            let sections=[1,2,4,8][level]
            let height:Float=level==0 ? 0.04:0.11
            func center(_ u:Float)->V {root+length*(w*u+facing*(height*u*(3-3.87*u)))}
            if level==0 {
                let k=start
                for q in [root,center(0.428)-across*width,center(1),center(0.428)+across*width] {
                    add(q,facing,color,196,0,0.74)
                }
                face(k,k+1,k+2,k+3)
                continue
            }
            for k in 0...sections {
                let u=Float(k)/Float(sections)
                let l=width*pow(max(0.0005,sin(Float.pi*pow(u,0.896))),0.831)
                let n=normalize(facing-w*(height*(3-7.74*u)))
                let o=center(u)
                let next=start
                for s:Float in [-1,0,1] {
                    let point=o+across*(l*s)-n*(0.24*abs(s)*l)
                    add(point,normalize(n+across*(s*0.306)),color*(1-0.093*abs(s)),196,u,0.93-0.11*abs(s))
                }
                if k>0 {
                    face(next-3,next-2,next+1,next)
                    face(next-2,next-1,next+2,next+1)
                    if level==3 {
                        rod(center(u-1/Float(sections))+n*0.00016,o+n*0.00016,
                            0.00043*(1-u)+0.00014,0.00036*(1-u)+0.00013,color*1.21,195,3)
                    }
                }
            }
        }
    }
    func roofBed(_ level:Int) {
        let n=[0,1,2,4][level],tub=rgb(0x7d7266),soil=rgb(0x5a4027)
        let kit=PanelShop(self,level)
        kit.stamp(up*0.201,east,south,V(1.221,0.581,0.402),0.038,tub,193)
        kit.stamp(up*0.414,east,south,V(1.261,0.612,0.061),0.026,tub*1.224,193)
        kit.stamp(up*0.443,east,south,V(1.153,0.494,0.011),0.014,soil,193)
        var rng=RNG(seed:24815)
        for i in 0..<32 {
            let root=V(rng.r(-0.503,0.503),0.442,rng.r(-0.216,0.216))
            let stem=V(rng.r(-0.083,0.083),rng.r(0.118,0.361),rng.r(-0.088,0.088))
            let color=rgb(i%3==0 ? 0x73823e:0x4d682d)*rng.r(0.72,1.277)
            for k in 0..<3 {
                let d=dir(4.12*Float(k)+Float(i))*0.071
                greenShoot(level,root,root+stem+d,0.091,color,Float(i+k)*2.5)
            }
        }
    }
    func roofBirch(_ level:Int) {
        let kit=PanelShop(self,level),n=[0,1,2,4][level]
        let bark=rgb(0x9c937b)
        kit.stamp(up*0.314,east,south,V(1.285,1.344,0.632),0.053,rgb(0x665749),194)
        kit.stamp(up*0.622,east,south,V(1.313,1.371,0.065),0.026,rgb(0xa48762),194)
        kit.stamp(up*0.652,east,south,V(1.204,1.255,0.026),0.026,rgb(0x554431),193)
        if level>0 {
            for j in 1...5 {
                kit.stamp(up*(Float(j)*0.105),east,south,V(1.295,1.354,0.091),0.034,rgb(0x9d714d)*(1-Float(j)*0.034),194)
            }
        }
        var rng=RNG(seed:58121)
        for stem in 0..<5 {
            let a=dir(Float(stem)*2.397)
            let root=a*0.046+up*0.648
            let height:Float=stem==0 ? 2.526:rng.r(1.527,2.148)
            let lean:Float=stem==0 ? 0.061:rng.r(0.339,0.583)
            let sideways=cross(up,a)
            func point(_ u:Float)->V {
                root+up*(height*u)+a*(lean*u+sin(u*3.13)*0.071)+sideways*(sin(u*6.65)*0.063)
            }
            func tip(_ p:V,_ end:V,_ hue:V) {
                let color=hue*rng.r(0.74,1.32)
                if level>=1 {rod(p,end,0.0067,0.0035,bark,195,level*3+1)}
                for k in 0...3 {
                    let d=Float(k)*3.892+8.22*end.y
                    let reach=dir(d)*0.153+up*(0.047+0.134*sin(d))
                    greenShoot(level,p+(end-p)*0.78,end+reach,0.136,color,d)
                }
            }
            let count=16
            for j in 0..<count {
                let u=Float(j)/Float(count)
                let v=Float(j+1)/Float(count)
                let d=Float(j)*2.397+Float(stem)
                let p=point(v)
                let r=0.0297*(1-u)+0.0064
                rod(point(u),p,r,r-0.00164,bark*(0.937+0.181*sin(d*81)),195,[4,6,12,18][level])
                if j<6 {continue}
                let axis=dir(d)*rng.r(0.232,0.482)*(1.324-u)+up*rng.r(0.128,0.276)
                let end=p+axis
                rod(p,end,r*0.67,0.0054,bark*0.839,195,3+level*2)
                let green=rgb(j%3==0 ? 0x749433:0x597f30)*(0.673+0.429*v)
                for k in 0...3 {
                    let q=p+axis*(Float(k+1)*0.25)
                    let side=dir(d+(k%2==0 ? -1:1)*1.204)
                    tip(q,q+side*rng.r(0.138,0.354)+axis*0.404,green)
                }
            }
        }
    }
}
