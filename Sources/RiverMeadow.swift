import Foundation
import simd

// Habitat, not a species record. The long leaves use the rosette and
// stolon habit of tape grass. Put the beds in pockets of finer sediment,
// outside the current swept clear in the middle of the channel.
enum RiverMeadow {
    static let pools=[P(0.58,20.87),P(-0.68,-21.385),P(-0.74,17.6)]
    static func root(_ station:P)->V {
        let p=P(stream(station.y)+station.x,station.y)
        return V(p.x,ground(p)-0.018,p.y)
    }
    static func view(_ i:Int)->Camera {
        let at=root(pools[i])
        let angle:Float=i==0 ? -1.273:i==1 ? 1.647:0.883
        return Camera(center:at+V(0,0.174,-0.167),yaw:angle,pitch:0.15,radius:0.405)
    }

    // A midrib with a tapered, twisted cross-section. The same leading
    // leaves and the same curves survive at each coarser sampling rate.
    static func rosette(_ s:PanelShop) {
        let m=s.m,n=s.steps(6,16,39,99),across=s.steps(1,2,5,10)
        var rng=RNG(seed:0xc0a517)
        let palette=[0xa0ae45,0x5d9438,0x73a030,0x9dab3f,0x528d45]
        for i in 0..<s.steps(4,7,10,10) {
            let outer=Float((i*7+1)%10)/10
            let phase=rng.r(0,tau),ang=Float(i)*2.397
            let width=rng.r(0.0027,0.0053)
            let reach=rng.r(0.323,0.553)*(1-outer*0.157)
            let height=rng.r(0.227,0.302)*(1-outer*0.45)
            let lateral=sin(ang)*(0.052+0.109*outer)
            let twist=rng.r(-0.94,0.94)
            let root=dir(ang)*(0.016*outer+0.004)
            let color=rgb(palette[i%palette.count])
            func rib(_ t:Float)->V {
                let start=0.54*t+0.46*t*t
                let x=lateral*start+0.023*sin(t*4.1+phase)*t*t
                let y=height*(1-exp(-3.31*t))*(1-0.33*t*t)
                let z=reach*t*t*(1.38-0.38*t)
                return root+V(x,y,z)
            }
            let first=m.start
            for j in 0...n {
                let v=Float(j)/Float(n),a=rib(v),direction=normalize(rib(v+0.002)-rib(v-0.002))
                let b=normalize(cross(direction,east)),axis=cross(b,direction)
                let roll=0.63*sin(phase+4.3*v)+twist*v+0.37*cos(ang)
                let side=axis*cos(roll)+b*sin(roll),front=cross(direction,side)
                let tip=sqrt(max(0.009,1-smooth(0.912,1,v)))
                let r=width*(0.72+0.28*smooth(0.03,0.18,v))*(1-0.17*v)*tip
                let shell=0.149+0.095*sin(v*6+phase)
                for k in 0...across {
                    let u=2*Float(k)/Float(across)-1
                    let curl=u*u*shell+0.068*exp(-27*u*u)
                    let p=a+side*(u*r)+front*(r*curl)
                    let normal=normalize(front-side*(2*u*shell))
                    let tint=color*(0.73+0.31*smooth(0.01,0.44,v))
                    m.add(p,normal,tint,181,u,v)
                    if j>0 && k>0 {
                        let d=first+UInt32(j*(across+1)+k)
                        let c=d-UInt32(across+1)
                        m.face(c-1,d-1,d,c)
                    }
                }
            }
        }
    }

    // A patch is rotated and stretched to the local bed. The shader
    // anchors each pebble's skirt at the true elevation in world space.
    static func gravel(_ s:PanelShop) {
        let m=s.m,n=s.steps(4,6,10,18),rings=s.steps(1,2,4,8)
        let small:Float=[0.012,0.0072,0.005,0][s.level]
        var rng=RNG(seed:132)
        let palette=[0x746053,0x8c735e,0xc1b094,0x81736a,0x474338,0xa36f47,0x5f6975,0xb9a393,0x8e8a7a]
        for j in 0..<9 {
            for k in 0..<18 {
                let fine=k>=9
                let shift=rng.r(0,tau),yaw=rng.r(0,tau)
                let r=fine ? rng.r(0.003,0.012):rng.r(0.008,0.022)
                let y=r*rng.r(0.291,0.71)
                let bump:Float=fine ? 0.013:-0.004
                let x=rng.r(-0.0102,0.0102)+Float(j-4)*0.035+bump
                let z=rng.r(-0.0102,0.0102)+Float(k%9-4)*0.035+bump
                let v=dir(yaw),u=cross(up,v)
                let aspect=rng.r(0.67,1.49)
                let tone=rgb(palette[Int(rng.r(0,Float(palette.count)))])*rng.r(0.802,1.05)
                let start=m.start
                guard r>small else {continue}
                for row in 0...rings {
                    let t=Float(row)/Float(rings)
                    let a=t*1.47-0.35
                    for side in 0..<n {
                        let b=tau*Float(side)/Float(n)
                        let elongation=1+0.095*sin(b*3+shift)+0.052*cos(b*5-3*t)
                        let radial=u*cos(b)*aspect+v*sin(b)
                        let h=sin(a)+(0.267*cos(b+shift)+0.113*sin(3*b+a+shift))*cos(a)
                        let p=V(x,h*y,z)+radial*(cos(a)*r*elongation)
                        let cut=cos(a)*(0.138*sin(3*b+shift)+0.152*cos(b+shift))
                        let normal=u*(cos(a)*cos(b+cut)/aspect)+v*(cos(a)*sin(b+cut))+up*(sin(a+cut)*r/y)
                        m.add(p,normalize(normal),tone,182,shift,h)
                    }
                    if row>0 {s.bridge(start+UInt32((row-1)*n),n,true)}
                }
                let top=m.start
                m.add(V(x,y,z),up,tone,182,shift,1)
                for i in 0..<n {
                    m.i.append(top-UInt32(n)+UInt32(i))
                    m.i.append(top)
                    m.i.append(top-UInt32(n)+UInt32((i+1)%n))
                }
            }
        }
    }
}

extension Mesh {
    func ribbonWeed(_ level:Int) {RiverMeadow.rosette(PanelShop(self,level))}
    func gravelBar(_ level:Int) {RiverMeadow.gravel(PanelShop(self,level))}
    func swales() {
        guard instanced else {return}
        var rng=RNG(seed:218524)
        func plant(_ p:P,_ scale:Float,_ turn:Float,_ phase:Float) {
            let root=RiverMeadow.root(p)
            let d=0.312*cos(p.y*0.26)+0.176*cos(p.y*0.55)
            let z=dir(.pi+atan(d)+turn),x=cross(up,z)
            let tint=V(1+rng.r(-0.31,0.08),rng.r(0.87,1.12),rng.r(0.83,1.17))
            fit(.ribbonWeed,root,x*scale,up*scale,z*scale,tint,
                size:0.284*scale,bounds:0.72*scale,phase:phase)
        }
        for p in RiverMeadow.pools {plant(p,1,0,0)}
        for index in 0..<137 {
            let side:Float=index%2==0 ? 1:-1
            let station=P(side*rng.r(0.47,1.07),rng.r(-24,26.4))
            if abs(station.y)<1.61 {continue}
            let phase=rng.r(0,tau)
            let group=Int(rng.r(3,10))
            for j in 0..<group {
                let z=Float(j)*0.094
                let local=station+P(side*0.088*cos(phase+4.93*z)+rng.r(-0.066,0.066),z)
                let root=RiverMeadow.root(local)
                if riffles.contains(where:{abs(root.z-$0.z)<$0.w && length_squared(root-$0.xyz)<pow(1.31*$0.w,2)}) {continue}
                if RiverMeadow.pools.contains(where:{length_squared(local-$0)<0.026}) {continue}
                let reach=rng.r(0.53,1.04)
                plant(local,reach,rng.r(-0.48,0.48),phase+1.61*z)
            }
        }
        for i in -81...85 {
            let z=Float(i)*0.317
            for j in -4...4 where abs(j)<4 || i%3==0 {
                let o=V(stream(z)+0.317*Float(j),-0.42,z)
                let a=Float(Int(rng.r(0,4))) * Float.pi/2
                let front=dir(a),right=cross(up,front)
                let tint=V(repeating:rng.r(0.62,1.03))
                fit(.gravelBar,o,right,up,front,tint,size:0.074,bounds:0.431,phase:rng.r(0,tau))
            }
        }
    }
}

// A fish can turn into the outside bank between two simulation steps.
// Adjust only the displayed orbit, so scrolling and dragging continue to
// store the requested radius and angles, including during replay.
extension Camera {
    func channelLens(_ focus:V,slide:Bool=true)->Camera {
        guard radius<2.26 else {return self}
        let protection=1-smooth(1.39,2.26,radius)
        var frame=self
        frame.center+=(focus-center)*protection
        let axis=dir(yaw)*cos(pitch)+up*sin(pitch)
        // Within this lane the top of the stones was restricted at
        // placement. Below the lane, allow deliberate dives to see the
        // bottom. Fade the correction out at the same time as the push in.
        let wet=1-smooth(0.125,0.312,abs(pitch))
        var reach=radius
        if axis.y < -0.0001 {
            // A fish in a deeper pool may already be below the usual
            // lens floor. Keep some room to look down from the horizon.
            let floor=min(-0.105,focus.y-0.014)
            let safe=(floor-focus.y)/axis.y
            reach=min(reach,max(0.093,safe))
        }
        let available=reach
        let step=reach/24
        for i in 1...24 {
            let r=step*Float(i)
            let p=focus+axis*r
            let distance=abs(p.x-stream(p.z))
            if distance>1.246 || p.z<1.79 || p.z>28.31 {
                var lo=r-step,hi=r
                for _ in 0..<8 {
                    let mid=(lo+hi)*0.5,q=focus+axis*mid
                    if abs(q.x-stream(q.z))>1.246 || q.z<1.79 || q.z>28.31 {hi=mid}
                    else {lo=mid}
                }
                reach=max(0.093,lo)
                break
            }
        }
        // Glide a little upstream or downstream instead of colliding
        // head-on with the animal. Fade out at perpendicular orbits so a
        // tiny drag can never jump from one end of the shoal to the other.
        if slide && reach<available && abs(axis.z)>0.001 {
            let stop=focus+axis*reach
            let amount=min(0.431,0.54*(available-reach))*smooth(0.002,0.31,abs(axis.z))
            let z=max(1.79,min(28.31,stop.z+(axis.z>0 ? amount:-amount)))
            let x=stop.x+stream(z)-stream(stop.z)
            let d=P(x-focus.x,z-focus.z)
            let angle=atan2(d.x,d.y)-yaw
            let lengthAlong=length(d)/max(0.1,cos(pitch))
            let gain=smooth(0,0.018,lengthAlong-reach)*wet*protection
            frame.yaw+=atan2(sin(angle),cos(angle))*gain
            reach+=(min(available,lengthAlong)-reach)*gain
        }
        frame.radius+=(reach-radius)*(wet*protection)
        return frame
    }
}
