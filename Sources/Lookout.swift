import Foundation
import simd

extension Camera {
    static func watch(from eye:V,to point:V)->Camera {
        let d=eye-point
        let r=max(0.0001,length(d))
        return Camera(center:point,yaw:atan2(d.x,d.z),pitch:asin(min(0.99999,max(-0.99999,d.y/r))),radius:r)
    }
}

// These are glass and metal fixtures in the simulated village. A feed
// renders exactly the same current world, from a fixed optical centre.
// It cannot open a wall, aim into a room, retain images or use a device.
enum Lookout:Int,CaseIterable {
    case bridge, avenue, quay, terminal
    static func stations(_ w:World)->[Self] {
        guard w.horizons.streetCamera else {return []}
        var posts:[Self]=[.bridge,.avenue]
        if w.setting.coastline && w.hasHarbour {posts.append(.quay)}
        if w.horizons.airShuttle {posts.append(.terminal)}
        return posts
    }
    var title:String {
        switch self {
        case .bridge:return "橋の東詰"
        case .avenue:return "西の大通り"
        case .quay:return "渡し場"
        case .terminal:return "駅の発着場"
        }
    }
    var root:V {
        switch self {
        case .bridge:return V(5,0.58,Walkway.lampOffset)
        case .avenue:return V(-13,0.58,-Walkway.lampOffset)
        case .quay:return V(6.18,0.53,-32.60)
        case .terminal:return AirShuttle.eyePost
        }
    }
    var subject:V {
        switch self {
        case .bridge:return V(-0.26,1.10,-0.04)
        case .avenue:return V(-22.68,1.26,-0.18)
        case .quay:return V(4.38,0.84,-39.93)
        case .terminal:return AirShuttle.station+up*1.71
        }
    }
    var high:V {root+up*(self == .terminal ? 4.39:self == .quay ? 3.77:2.94)}
    var mount:V {self == .terminal ? high+east*0.571:high+south*(self == .bridge ? -0.889:self == .avenue ? 0.467:-0.27)}
    var forward:V {normalize(subject-mount)}
    var lens:V {mount+forward*0.246}
    var camera:Camera {Camera.watch(from:lens,to:subject)}

    func fixture(_ m:Mesh,eye:V,hasPost:Bool) {
        let range=distance(eye,mount)
        guard range<133 && range>0.32 else {return}
        m.pose()
        let ivory=rgb(0xdcdad2),steel=rgb(0x87918c),black=rgb(0x27292b)
        let f=forward,x=normalize(cross(up,f)),y=cross(f,x)
        let detailed=range<11
        let n=detailed ? 24:9
        if !hasPost {
            let base=self == .terminal ? root+up*2.35:V(root.x,-0.52,root.z)
            m.rod(base,high+up*0.09,0.061,0.042,steel,165,12)
            let foot=self == .terminal ? base+up*0.14:root
            m.rod(foot-up*0.013,foot+up*0.17,0.093,0.073,black,165,12)
            m.rod(high+up*0.09,high+up*0.105,0.053,0.045,black,165,12)
            m.box(foot+up*0.91-east*0.10,V(0.13,0.29,0.21),ivory,165)
        }
        for s:Float in [-1,1] {
            let p=high+up*s*0.050
            m.rod(p-up*0.014,p+up*0.014,0.053,0.053,steel,165,n)
        }
        m.rod(high,mount,0.033,0.021,ivory,165,n)
        m.oval(mount,V(repeating:0.039),steel,165,n)
        m.rod(mount,mount+f*0.057,0.021,0.032,black,165,n)
        m.extrusion(mount+f*0.132,f*0.084,x*0.055,y*0.051,0.023,ivory,165,detailed ? 5:1)
        m.block(mount+f*0.15+y*0.053,x*0.059,y*0.0026,f*0.104,ivory,165)
        m.rod(mount+f*0.216,mount+f*0.223,0.048,0.047,black,68,n)
        m.rod(mount+f*0.223,mount+f*0.229,0.026,0.024,rgb(0x16313e),165,n)
        if detailed {
            m.rod(mount+f*0.230,mount+f*0.231,0.011,0.010,rgb(0x0e1420),165,n)
            for j in 0..<10 {
                let a=Float(j)*tau/10
                let p=mount+f*0.224+(cos(a)*x+sin(a)*y)*0.035
                m.rod(p,p+f*0.001,0.0036,0.0036,steel,165,8)
            }
            for side:Float in [-1,1] {
                m.block(mount+f*0.147+y*0.045+x*(side*0.057),x*0.002,y*0.0077,f*0.102,ivory,165)
                for j in 0..<5 {
                    let p=mount+f*(0.075+Float(j)*0.009)+side*x*0.0558
                    m.block(p,x*0.001,y*0.014,f*0.0016,black,68)
                }
            }
            let a=mount+f*0.105-y*0.046
            let b=high-up*0.110
            var cord=[(V,Float,Float)]()
            for j in 0...14 {
                let t=Float(j)/14
                let p=a+(b-a)*t-up*t*(1-t)*0.4
                cord.append((p,0.005,0.005))
            }
            m.sweep(cord,black,68,8)
        }
    }
}

// The village is 72 m across. The service route clears the highest
// residential roof and mast even at the low end of a bank. Integrate no
// state in a draw call. Sampling a saved clock reconstructs every pose.
struct SurveyFlight {
    let position,velocity:V
    let right,top,nose:V
    let gimbal,aim:V
    let phase,spin:Float

    init(_ w:World,_ fraction:Float) {
        // Use the same stored body ticks as the ground traffic. A week
        // per second does not mean 6,300 circuits in one wall second.
        // Reduce the integer first, preserving sub-frames even at year 100.
        let ticks=Double(w.tick%960)+Double(sat(fraction)-1)
        let a=Float((ticks/960).truncatingRemainder(dividingBy:1))*tau
        let rate=tau/96
        let direction:Float=(w.setting.seed&1)==0 ? 1:-1
        let angle=a*direction
        let p=V(32.7*cos(angle),49+3.4*sin(a*2),30*sin(angle))
        let v=V(-32.7*sin(angle)*direction,6.8*cos(a*2),30*cos(angle)*direction)*rate
        let centripetal=V(-32.7*cos(angle),-13.6*sin(a*2),-30*sin(angle))*rate*rate
        let level=normalize(up*9.81+centripetal+v*0.14)
        let x=normalize(cross(level,v))
        position=p;velocity=v;right=x;top=level;nose=normalize(cross(x,level))
        phase=angle
        // An integer number of turns in every full circuit keeps it seamless.
        // Opposite diagonals spin together, adjacent discs counter-rotate.
        spin=Float((ticks*9.375).truncatingRemainder(dividingBy:1))*tau
        gimbal=p+0.088*nose-0.080*level
        aim=V(5.3*cos(angle+0.68),1.14,5.7*sin(angle+0.68))
    }
    var camera:Camera {Camera.watch(from:gimbal+normalize(aim-gimbal)*0.040,to:aim)}
    func chase(_ index:Int,offset:Float=0,pitch:Float=0,zoom:Float=1)->Camera {
        if index==0 {return camera}
        let azimuth=atan2(position.x,position.z)+(index==1 ? -0.12:0.35)+offset
        let tilt:Float=min(1.545,max(-1.545,(index==1 ? 1.08:0.78)+pitch))
        let range:Float=(index==1 ? 1.98:0.762)*zoom
        return Camera(center:position+(index==1 ? nose*0.068:V.zero),yaw:azimuth,pitch:tilt,radius:range)
    }
}

extension Mesh {
    func streetEquipment(_ w:World,_ eye:V,_ fraction:Float) {
        guard w.horizons.streetCamera else {return}
        let saved=(base,right,forward)
        defer {(base,right,forward)=saved}
        let road=Paving.Layout(w)
        for stop in Lookout.stations(w) {
            let row=Paving.lane(stop.root.x,0)
            let lit=(stop == .bridge || stop == .avenue) && Float(road?.end[row] ?? 0)>abs(stop.root.x)
            stop.fixture(self,eye:eye,hasPost:lit)
        }
        guard w.horizons.drone else {return}
        pose()
        let f=SurveyFlight(w,fraction),d=distance(eye,f.position)
        guard d>0.42,d<108 else {return}
        surveyAircraft(f,d)
    }

    private func surveyAircraft(_ f:SurveyFlight,_ range:Float) {
        let o=f.position,x=f.right,y=f.top,z=f.nose
        let grey=rgb(0xa7acae),shell=rgb(0xe4e0d7),carbon=rgb(0x272a2d)
        let ring=rgb(0x60676e),copper=rgb(0xb36038),blue=rgb(0x173145)
        let detailed=range<7
        let n=detailed ? 28:range<18 ? 12:6
        let sides=detailed ? 5:1
        extrusion(o,z*0.113,x*0.047,y*0.031,0.023,grey,165,sides)
        extrusion(o+y*0.019,z*0.090,x*0.046,y*0.023,0.016,shell,165,sides)
        extrusion(o-z*0.066+y*0.012,z*0.059,x*0.044,y*0.028,0.014,carbon,68,sides)
        extrusion(o-z*0.069+y*0.022,z*0.055,x*0.043,y*0.020,0.012,ring,165,sides)
        if detailed {
            let cover=o-z*0.069+y*0.042
            extrusion(cover,y*0.0013,z*0.052,x*0.033,0.010,rgb(0x6b7277),165,5)
            for k in 0..<4 {
                let p=cover-z*0.025+y*0.0015+x*(Float(k)*0.009-0.0135)
                block(p,x*0.0026,y*0.0008,z*0.0012,rgb(0x75cd95),330)
            }
            for j in 0..<11 {
                let t=cover+y*0.00135+z*(0.006+Float(j)*0.0032)
                block(t,x*0.024,y*0.00018,z*0.0008,carbon,68)
            }
            let cap=o+z*0.052+y*0.042
            rod(cap,cap+y*0.0011,0.022,0.021,shell,165,n)
            rod(cap+y*0.0011,cap+y*0.0014,0.018,0.018,rgb(0xa4b9bb),165,n)
            rod(cap+y*0.0014,cap+y*0.0026,0.017,0.015,rgb(0xd8dbd6),165,n)
            for j:Float in [-1,1] {
                for k:Float in [0.024,0.081] {
                    let r=o+x*(j*0.026)+y*0.042+z*k
                    rod(r,r+y*0.0004,0.0016,0.0015,ring,165,10)
                    block(r+y*0.00054,x*0.0009,y*0.0001,z*0.00032,carbon,68)
                }
            }
            for s:Float in [-1,1] {
                for j in 0..<9 {
                    let t=x*(s*0.047)+z*(0.019+Float(j)*0.0063)
                    block(o+t,x*0.001,y*0.009,z*0.0012,carbon,68)
                }
                let eye=o+x*(s*0.025)+z*0.113+y*0.004
                rod(eye,eye+z*0.005,0.011,0.010,carbon,68,n)
                rod(eye+z*0.005,eye+z*0.006,0.0068,0.0065,blue,165,n)
            }
            let aim=normalize(f.aim-f.gimbal)
            let across=normalize(cross(up,aim)),level=cross(aim,across)
            let t=f.gimbal
            rod(o+0.086*z-0.028*y,t+0.014*level,0.014,0.012,ring,165,n)
            extrusion(t,aim*0.019,across*0.024,level*0.018,0.009,carbon,165,4)
            for i in 0..<4 {
                let front=t+aim*(0.019+0.003*Float(i))
                let r=0.016-Float(i)*0.002
                rod(front,front+aim*0.0031,r,r,[ring,carbon,blue,rgb(0x060b12)][i],165,n)
            }
            let dot=t+aim*0.0312+level*0.004-across*0.003
            rod(dot,dot+aim*0.0003,0.0017,0.0017,rgb(0xd7e4fb),330,10)
        }
        for side:Float in [-1,1] {
            let front=o+z*0.081+x*(0.027*side)
            let foot=front+x*(0.056*side)-y*0.116
            rod(front,foot,0.007,0.005,carbon,68,n)
            rod(foot,foot-z*0.130,0.004,0.004,ring,165,n)
            rod(foot-z*0.130,o-z*0.083+x*(0.025*side),0.005,0.007,carbon,68,n)
            for fore:Float in [-1,1] {
                let mount=o+x*(side*0.026)+z*(0.062*fore)
                let engine=o+x*(side*0.173)+z*(fore*0.155)+y*(fore*0.009)
                let beam=engine-mount
                let axis=normalize(beam),across=normalize(cross(y,axis))
                let lateral=cross(axis,across)
                extrusion((mount+engine)*0.5,beam*0.50,across*0.014,lateral*0.010,0.0063,grey,165,sides)
                if detailed {
                    for q:Float in [0.26,0.30] {
                        extrusion(mount+beam*q,axis*0.0024,across*0.0144,lateral*0.0104,0.0063,carbon,68,2)
                    }
                    let led=engine-y*0.016
                    let signal=fore>0 ? rgb(0xf4382c):rgb(0x40e978)
                    rod(led,led-y*0.008,0.009,0.005,signal,110,12)
                    rod(engine+y*0.009,engine+y*0.022,0.015,0.015,copper,165,n)
                }
                rod(engine-y*0.016,engine+y*0.013,0.014,0.019,ring,165,n)
                rod(engine+y*0.016,engine+y*0.027,0.019,0.016,carbon,68,n)
                let hub=engine+y*0.032
                rod(engine+y*0.024,hub+0.004*y,0.008,0.006,ring,165,n)
                if detailed {
                    rod(hub+y*0.003,hub+y*0.005,0.0059,0.0059,carbon,165,n)
                    rod(hub+y*0.005,hub+y*0.0065,0.0037,0.0032,grey,165,6)
                    for j in 0..<9 {
                        let a=Float(j)*tau/9
                        let u=cos(a)*x+sin(a)*z
                        let p=engine+u*0.015+y*0.014
                        rod(p,p+y*0.0031,0.0013,0.0013,carbon,165,6)
                    }
                }
                if range<25 {
                    rotorDisc(hub,x,y,z,f.spin*side*fore+fore+side*0.47,detailed:range<4)
                }
            }
        }
    }

    // In one exposure each blade travels through a substantial arc. A
    // translucent annulus stores both the swept chord and blade phase.
    private func rotorDisc(_ hub:V,_ x:V,_ y:V,_ z:V,_ angle:Float,detailed:Bool) {
        let ribbon=gauze ?? Mesh()
        gauze=ribbon
        let saved=(ribbon.base,ribbon.right,ribbon.forward)
        defer {(ribbon.base,ribbon.right,ribbon.forward)=saved}
        ribbon.pose()
        let n=detailed ? 52:16
        let base=ribbon.start
        for k in 0...n {
            let a=Float(k)*tau/Float(n)
            let d=cos(a)*x+sin(a)*z
            for t:Float in [0.005,0.106] {
                let h=smooth(0,0.108,t)
                let paint=rgb(0x27292a)
                ribbon.add(hub+d*t+y*(h*0.0026),y,paint,331,a-angle,h)
            }
            if k<n {
                let j=base+UInt32(k)*2
                ribbon.face(j,j+1,j+3,j+2)
            }
        }
    }
}
