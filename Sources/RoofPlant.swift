import Foundation
import simd

extension Mesh {
    // Six by ten cells on slanted rails. The same panel, feet and anchors
    // remain in place through all four levels.
    func pvModule(_ level:Int) {
        let rim=rgb(0x98a19d),black=rgb(0x203042),metal=rgb(0x657276),slab=rgb(0x999a8e)
        let n=[0,1,2,5][level],kit=PanelShop(self,level)
        let length:Float=1.592,width:Float=0.971
        let c=V(0,0.438,0)
        let normal=normalize(V(0,1,0.386)),long=east,short=cross(normal,long)
        kit.stamp(c,long,short,V(length,width,0.052),0.012,rim,63)
        let front=c+normal*0.026
        kit.stamp(front,long,short,V(length-0.03,width-0.03,0.01),0.003,black,192)
        for x:Float in [-0.516,0.516] {
            for z:Float in [-0.309,0.309] {
                let q=V(x,0,z),p=V(x,0.371-z*0.386,z)
                kit.stamp(q+up*0.047,east,south,V(0.218,0.199,0.096),0.013,slab,193)
                extrusion((q+p)*0.5+up*0.053,(p-q)*0.5-up*0.037,east*0.027,south*0.027,0.003,metal,63,n)
                if level>0 {
                    kit.stamp(q+up*0.096,east,south,V(0.16,0.146,0.009),0.013,metal,63)
                    for dx:Float in [-0.061,0.061] {
                        let stud=q+V(dx,0.099,0)
                        rod(stud,stud+up*0.011,0.012,0.012,rim,63,6)
                    }
                }
            }
            extrusion(c+east*x-normal*0.052,short*0.467,long*0.026,normal*0.028,0.002,metal,63,n)
        }
        if level==0 {return}
        for s:Float in [-1,1] {
            extrusion(front+short*(s*(width*0.5-0.008)),long*(length*0.5),short*0.008,normal*0.009,0.002,rim,63,n)
            extrusion(front+long*(s*(length*0.5-0.008)),short*(width*0.5),long*0.008,normal*0.009,0.002,rim,63,n)
        }
        let dx:Float=0.1553,dy:Float=0.155
        for j in 0..<6 {for i in 0..<10 {
            let p=front+long*((Float(i)-4.5)*dx)+short*((Float(j)-2.5)*dy)+normal*0.0054
            let color=rgb(0x102036)*(1+0.134*cos(Float(13*j+7*i)))
            kit.stamp(p,long,short,V(dx-0.0021,dy-0.0021,0.00097),0.0091,color,192,lip:0.00018,[1,1,2,3][level])
            if level>=2 {
                for a in -2...2 {
                    let trace=p+normal*0.000598+short*(Float(a)*0.0299)
                    let bright=color
                    if level==2 {
                        quad(trace-long*0.077-short*0.0005,trace+long*0.077-short*0.0005,
                             trace+long*0.077+short*0.0005,trace-long*0.077+short*0.0005,bright,198,normal)
                    } else {extrusion(trace,long*0.0773,short*0.00057,normal*0.00017,0.00009,bright,198,1)}
                }
            }
        }}
        if level>1 {
            kit.stamp(c-normal*0.06,long,short,V(0.287,0.151,0.075),0.019,rgb(0x272927),63)
            for s:Float in [-1,1] {
                let line=(0...26).map { k -> V in
                    let t=Float(k)/26
                    let y=0.35-0.11*t-0.14*sin(3.14*t)
                    return V(s*(0.06+t*0.462),y,0.309*t*t)
                }
                kit.cord(line,0.005,black,63,level*4)
            }
        }
    }

    func roofVent(_ level:Int) {
        let kit=PanelShop(self,level),n=[8,17,27,48][level]
        let zinc=rgb(0x999d96),band=rgb(0x5e696e),shade=rgb(0x262a2c)
        kit.stamp(up*0.087,east,south,V(0.679,0.657,0.186),0.034,band,193)
        kit.spun(.zero,up,[P(0.18,0.289),P(0.248,0.255),P(0.27,0.216),P(0.724,0.216)],zinc,63,n)
        rod(up*0.57,up*0.937,0.279,0.289,shade,63,n)
        kit.spun(.zero,up,[P(0.903,0.373),P(0.927,0.382),P(0.954,0.377),P(0.992,0.232),P(1.012,0.001)],zinc,63,n)
        if level==0 {return}
        for k in 0...5 {
            let y=0.558+Float(k)*0.062
            kit.spun(up*y,up,[P(0.034,0.274),P(-0.014,0.356),P(0.001,0.363),P(0.053,0.279)],zinc,63,n)
        }
        for j in 0...5 {
            let p=dir(Float(j)*tau/6)*0.36
            rod(p+up*0.519,p+up*0.932,0.012,0.012,band,63,level*4)
        }
        for h:Float in [0.291,0.483] {
            rod(up*h,up*(h+0.031),0.224,0.224,band,63,n)
        }
    }

    func roofStack(_ level:Int) {
        let kit=PanelShop(self,level)
        let metal=rgb(0x514c45),oxide=rgb(0x733e2a),soot=rgb(0x191815),trim=rgb(0xbeb5a7)
        let n=[14,24,48,97][level]
        let line=[P(0,0.527),P(0.509,0.49),P(3.492,0.343),P(4.709,0.327),P(4.752,0.343),P(4.855,0.343)]
        kit.spun(.zero,up,line,oxide,197,n)
        kit.spun(.zero,up,[P(4.832,0.371),P(4.847,0.398),P(4.923,0.391),P(4.948,0.361),
                          P(4.952,0.296),P(4.941,0.267),P(4.918,0.253)],metal,63,n)
        kit.spun(.zero,up,[P(4.919,0.253),P(4.36,0.238),P(3.859,0.001)],soot,197,n)
        rod(.zero,up*0.174,0.582,0.588,metal,63,n)
        for t:Float in [0.57,1.542,2.723,3.646,4.538] {
            let r=0.022+max(0.331,0.512-0.049*t)
            rod(up*t,up*(t+0.066),r,r,metal,63,n)
            if level>=2 {
                for j in 0..<24 {
                    let a=dir(Float(j)*tau/24)
                    let p=a*r+up*(t+0.031)
                    rod(p-a*0.006,p+a*0.012,0.014,0.014,trim*0.68,63,6)
                }
            }
        }
        // White courses below the open cap.
        for j in 0..<2 {
            let y=3.729+Float(j)*0.489
            kit.spun(.zero,up,[P(y,0.348),P(y+0.242,0.347)],trim*0.83,193,n)
        }
        if level==0 {return}
        for x:Float in [-0.214,0.214] {
            let a=V(x,0,-0.691),b=V(x,4.714,-0.547)
            rod(a,b,0.019,0.019,metal,63,level*6)
            for k in 1...4 {
                let p=a+(b-a)*(Float(k)*0.236)
                rod(p,p+south*0.357,0.023,0.023,metal,63,level*5)
            }
        }
        for j in 1...16 {
            let p=V(0,0.287*Float(j),-0.691+0.00878*Float(j))
            rod(p-east*0.221,p+east*0.221,0.019,0.019,metal,63,level*5)
        }
    }
    func roofPipes(_ level:Int) {
        let kit=PanelShop(self,level)
        let dark=rgb(0x465158),steel=rgb(0x909b9a),light=rgb(0xc2c8bc),iron=rgb(0x984539)
        let n=[0,1,2,4][level]
        for x:Float in [-0.628,0.628] {
            for z:Float in [-0.628,0.628] {
                let o=V(x,0,z)
                kit.stamp(o+up*0.074,east,south,V(0.353,0.354,0.151),0.021,steel,193)
                extrusion(o+up*0.384,up*0.251,east*0.061,south*0.063,0.006,dark,63,n)
                let a=V(x,0.142,z),b=V(-x,0.555,z)
                rod(a,b,0.032,0.032,dark,63,5+n*3)
                rod(a,V(x,0.586,-z),0.032,0.032,dark,63,5+n*3)
            }
            extrusion(V(x,0.547,0),south*0.793,east*0.084,up*0.053,0.003,steel,63,n)
        }
        kit.stamp(up*0.624,east,south,V(1.88,1.765,0.064),0.061,dark,63)
        for j in 0...2 {
            let p=V(-0.78,0.911+Float(j)*0.228,Float(j-1)*0.14)
            let r:Float=j==1 ? 0.059:0.041
            var line=[p]
            for k in 0...8 {
                let a=Float(k)*Float.pi/16
                line.append(p-east*(0.426+Float(j)*0.173+0.193*sin(a))-up*(0.193*(1-cos(a))))
            }
            let elbow=line.last!
            let foot=V(elbow.x,0,elbow.z)
            line.append(foot)
            kit.cord(line,r,j==1 ? light:steel,63,7+n*5,facet:south)
            rod(foot,foot+up*0.042,r*1.63,r*1.51,dark,63,8+n*6)
            if level==0 {continue}
            for h:Float in [0.329,0.449] {
                rod(foot+up*h,foot+up*(h+0.032),r*1.46,r*1.46,dark,63,9+n*7)
            }
            let pin=foot+up*0.412
            rod(pin,pin+south*0.189,0.021,0.021,dark,63,7+n*2)
            kit.spun(pin+south*0.174,south,[P(0,0.089),P(0.014,0.098),P(0.03,0.086),P(0.021,0.073),
                                         P(0.009,0.072),P(0,0.089)],iron,63,8+n*6)
            for k in 0..<4 {
                let a=Float(k)*tau*0.25
                let p=pin+south*0.188
                rod(p,p+(east*cos(a)+up*sin(a))*0.081,0.007,0.007,iron,63,4+n*3)
            }
        }
    }
    func roofAerial(_ level:Int) {
        let zinc=rgb(0x908f83),dark=rgb(0x353633)
        let n=[5,8,14,24][level]
        rod(.zero,up*0.118,0.189,0.169,dark,63,n*2)
        rod(.zero,up*2.254,0.034,0.019,zinc,63,n)
        let y=up*1.989,d=dir(0.911),x=cross(up,d)
        rod(y-d*0.601,y+d*0.477,0.017,0.017,dark,63,n)
        for j in 0..<11 {
            let center=y+d*(Float(j)*0.101-0.59)
            let r=0.39-Float(j)*0.018
            rod(center-x*r,center+x*r,0.008,0.008,zinc,63,n)
        }
        oval(up*2.259,V(0.053,0.071,0.053),rgb(0xff421d),6,n)
        if level>0 {
            for j in 0..<3 {
                let a=dir(Float(j)*tau/3)*0.672
                rod(a,a+up*0.064,0.047,0.034,dark,63,n)
                rod(a+up*0.063,up*1.286,0.004,0.004,zinc,63,n)
            }
            for h:Float in [0.269,1.214,1.683] {
                rod(up*h,up*(h+0.079),0.043,0.043,dark,63,n)
            }
        }
    }
}
