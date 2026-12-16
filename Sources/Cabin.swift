import Foundation
import simd

extension Coachwork {
    var driverZ:Float {truck ? 0.842:bus ? 0.671:0.236}
    var driverX:Float {0.325}
    var eyeY:Float {height-(truck ? 0.334:bus ? 0.388:0.303)}
    func panelLines() {
        let d:[Float]=truck ? [0.396,1.398]:bus ? [-1.391,-0.483,0.41,1.355]:[-0.931,-0.071,0.871]
        for s:Float in [-1,1] {
            // A pair of continuous seams, interrupted by the arch return.
            for (i,z) in d.enumerated() {
                let high=z,u=high
                let v:Float=i==0 ? -1:1
                let latch=i<d.count-1
                let a:Float=truck ? high-0.051:high-0.029
                let b:Float=truck ? high-0.036:high-0.128*v
                var seam=[V]()
                for j in 0...24 {
                    let t=Float(j)/24
                    let h=belt-0.005-(belt-0.239)*t
                    var z=u+(a-high)*sin(t*Float.pi)+smooth(0.64,0.95,t)*(b-high)
                    if i==0 && !truck || i==d.count-1 {
                        let axle=i==0 ? axles.x:axles.y
                        let archHeight=max(0,h-hub)
                        let edge=axle-v*sqrt(max(0,0.348*0.348-archHeight*archHeight))
                        let along=(z-edge)*v
                        if !truck || i==0 {z-=v*max(0,along)}
                        if truck && h<hub+0.178 {break}
                    }
                    seam.append(flank(s,z,h,0.0011))
                }
                if level>=1 {
                    shop.cord(seam,0.004,seal,154,n(4,5,7,9))
                    if level>=2 {
                        shop.cord(seam.map{$0-south*0.004},0.002,paint,145,6)
                    }
                }
                if latch {
                    let p=flank(s,u+(truck ? 0.138:0.157),belt-0.104,0.003)
                    let x=east*s
                    let k=south*s
                    if level>0 {
                        shop.stamp(p,k,up,V(0.191,0.067,0.016),0.032,paint*0.63,145)
                        for e:Float in [-1,1] {
                            shop.stamp(p+k*(0.069*e)+x*0.019,k,up,V(0.034,0.026,0.046),0.01,trim,154)
                        }
                    }
                    shop.stamp(p+x*0.039,k,up,V(0.181,0.026,0.023),0.013,truck ? seal:light,truck ? 154:146)
                    if level>=2 {
                        let lock=p+south*0.071
                        m.rod(lock,lock+x*0.053,0.011,0.009,trim,154,14)
                        m.rod(lock+x*0.051,lock+x*0.054,0.008,0.008,light,146,14)
                    }
                }
            }
            if level>0 {
                let a=rear+corner,b=forward-corner
                var ridge=[V]()
                for j in 0...40 {
                    let t=Float(j)/40
                    ridge.append(flank(s,a+(b-a)*t,belt-0.053-0.011*sin(Float.pi*t),0.001))
                }
                shop.cord(ridge,0.006,truck ? seal:light,truck ? 154:146,n(4,5,9,15))
                for u:Float in [-1,1] {
                    let f=flank(s,u>0 ? b:a,0.426)
                    if !truck {
                        shop.stamp(f,south,up,V(0.066,0.032,0.024),0.009,
                                   u>0 ? rgb(0xe39733):rgb(0xa92211),u>0 ? 150:149)
                    }
                }
            }
            let z=windscreen-(truck ? 0.232:0.296)
            let p=flank(s,z,belt-0.004)
            let center=V(0.824*s,belt+0.142,z-0.018)
            let bar=[p,p+east*(s*0.049)+up*0.023,center-V(0.044*s,0.085,0),center-up*0.052]
            shop.cord(bar,0.023,seal,154,n(6,8,14,20))
            let x=normalize(V(0.973,0,0.223*s))
            let axis=cross(x,up)
            shop.stamp(center,x,up,V(0.181,0.138,0.126),0.054,paint,145,lip:0.053)
            shop.stamp(center-axis*0.054,x,up,V(0.191,0.137,0.031),0.039,seal,154,lip:0.012)
            if level>=1 {
                shop.stamp(center-axis*0.069,x,up,V(0.166,0.116,0.012),0.037,trim,157)
                shop.stamp(center+axis*0.047,x,up,V(0.161,0.013,0.024),0.006,light,146)
                m.oval(p+V(0,0.016,0),V(0.041,0.092,0.081),seal,154,n(5,7,13,24))
            }
        }
    }

    func dashboard() {
        let z=driverZ+0.416
        let bottom=eyeY-0.755
        let color=rgb(0x433f3b)
        let dash=V(0,belt-0.066,z+0.151)
        // Separate floor, inside return, dashboard and rear parcel shelf.
        m.box(V(0,bottom-0.146,(rear+forward)*0.5),V(1.063,0.082,forward-rear-0.1),trim,153)
        shop.stamp(dash,east,up,V(1.306,0.19,0.294),0.064,color,153,lip:0.05)
        if !truck {
            shop.stamp(V(0,belt-0.064,rear+0.351),east,up,V(1.311,0.146,0.586),0.058,color,153)
        }
        let z0=driverZ-0.263
        let seats=truck ? [z0]:[z0,z0-0.802]
        for a in seats {
            for s:Float in [-1,1] {
                let lift:Float=a==z0 ? 0:0.066
                let p=V((a==z0 ? driverX:0.241)*s,bottom+lift,a)
                let c=rgb(truck ? 0x484540:bus ? 0x756247:0x755b49)
                shop.stamp(p+up*0.271,east,up,V(0.514,0.667,0.133),0.099,c,153,lip:0.049)
                shop.stamp(p+up*0.702,east,up,V(0.279,0.216,0.158),0.079,c,153,lip:0.061)
                if level>=1 {
                    shop.stamp(p+V(0,-0.017,0.243),east,up,V(a==z0 ? 0.522:0.477,0.122,0.518),0.048,c,153,lip:0.041)
                    for j:Float in [-1,1] {
                        let k=p+V(j*0.073,0.56,0)
                        m.rod(k,k+up*0.13,0.008,0.008,light,146,7)
                        m.oval(p+V(j*0.223,0.314,0.05),V(0.064,0.246,0.091),c*0.901,153,n(7,9,16,27))
                    }
                }
                if level>=2 {
                    for j in -3...3 {
                        let k=p+V(Float(j)*0.043,0.154,0.066)
                        m.rod(k,k+up*0.355,0.002,0.002,rgb(0x4d4239),153,6)
                    }
                }
            }
        }
        if level==0 {return}
        let p=shield(1,0.5,0.836,-0.069)
        m.rod(p+south*0.074,p-up*0.055,0.013,0.017,seal,154,8)
        shop.stamp(p-up*0.049,east,up,V(0.235,0.076,0.033),0.026,seal,154)
        let wheel=V(driverX,eyeY-0.314,driverZ+0.354)
        let high=normalize(V(0,1,0.48)),toward=cross(east,high)
        let steps=n(8,16,29,62)
        let circle=(0..<steps).map{k -> V in
            let t=tau*Float(k)/Float(steps)
            return wheel+(east*cos(t)+high*sin(t))*0.172
        }
        shop.cord(circle,0.018,seal,154,n(4,6,9,13),facet:toward,loop:true)
        shop.stamp(wheel,east,high,V(0.164,0.119,0.071),0.049,seal,154)
        for d in [east,-east,-high] {m.rod(wheel,wheel+d*0.171,0.023,0.014,trim,154,9)}
        m.rod(wheel,dash+east*driverX,0.044,0.047,trim,154,14)
        if level>=2 {
            let instruments=dash+V(driverX,0.099,0)
            m.oval(instruments,V(0.178,0.109,0.121),trim,154,n(6,9,18,26))
            shop.stamp(dash-south*0.147,east,up,V(0.234,0.137,0.023),0.009,seal,154)
            for i in -1...1 {
                let p=dash+V(Float(i)*0.099,0.022,-0.168)
                m.rod(p,p-south*0.028,0.021,0.023,light,146,12)
            }
        }
        passenger(wheel,high)
    }
    /// The driver is a traffic extra, drawn only inside this cab. Never
    /// create a resident, a family link or a simulation decision here.
    func passenger(_ wheel:V,_ high:V) {
        let eye=V(driverX,eyeY,driverZ)
        let skin=rgb(0xb67e5e)
        let fabric=truck ? rgb(0x596277):bus ? rgb(0x304559):rgb(0x7e4940)
        let level=self.level
        let body=eye+V(0,-0.442,-0.057)
        m.oval(body,V(0.196,0.32,0.132),fabric,153,n(5,12,19,42))
        m.rod(eye+V(0,-0.248,-0.071),eye-south*0.071,0.061,0.054,skin,158,n(6,11,17,32))
        if level>=2 {
            let name=truck ? "male":"female"
            let first=m.v.count
            m.asset(name+(level==2 ? "Low":""),eye)
            let last=m.v.count
            m.asset(name+(truck ? "CombLow":"SpringLow"),eye)
            for i in first..<m.v.count {
                m.v[i].n.w=i<last ? 158:153
                if i>=last {m.v[i].c *= 0.631}
            }
            for s:Float in [-1,1] {
                let p=eye+V(s*0.031,0,0.002)
                m.oval(p,V(0.014,0.014,0.014),rgb(0xc5bcb2),158,18)
                m.oval(p+south*0.012,V(0.0059,0.006,0.003),rgb(0x2c221a),158,14)
                let q=p+V(0,0.021,0.014)
                m.rod(q-east*0.019,q+east*0.019,0.0022,0.0019,seal,153,6)
            }
        } else {
            m.oval(eye+V(0,-0.003,-0.063),V(0.084,0.113,0.095),skin,158,11)
            m.oval(eye+V(0,0.048,-0.091),V(0.089,0.092,0.121),seal,153,11)
        }
        for s:Float in [-1,1] {
            let shoulder=eye+V(s*0.185,-0.245,-0.084)
            let elbow=eye+V(s*0.216,-0.454,0.106)
            let grip=wheel+(east*(0.936*s)+high*0.353)*0.172
            m.oval(shoulder,V(0.084,0.085,0.092),fabric,153,n(6,9,17,29))
            m.sweep([(shoulder,0.079,0.075),(shoulder*0.3+elbow*0.7,0.059,0.065),
                     (elbow,0.056,0.059),(elbow*0.26+grip*0.74,0.046,0.041)],fabric,153,n(5,8,16,28))
            m.rod(elbow,grip,0.044,0.026,skin,158,n(6,9,13,19))
            m.oval(grip,V(0.041,0.061,0.042),skin,158,n(6,8,16,23))
            if level>=2 {
                for i in -2...1 {
                    let q=grip+high*(Float(i)*0.017)
                    m.rod(q+V(s*0.027,0.012,0.019),q+V(-s*0.012,0.012,0.031),0.009,0.008,skin,158,9)
                }
            }
        }
        let a=eye+V(0.272,-0.105,-0.13)
        let b=body+V(0.172,0.211,0.043)
        let c=body+V(0.015,0.034,0.148)
        let d=body+V(-0.163,-0.161,0.059)
        shop.cord([a,b,c,d],0.023,black,154,7,facet:south,flat:0.107)
    }
}
