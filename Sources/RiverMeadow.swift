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
        StoneRun.bank(self)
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

// The lower bend lies downstream of both breeding pools, beyond the
// settlement. Use the very same boulders for light, depth and the wake map.
enum StoneRun {
    struct Stone {
        let seat,size:V
        let growth:Float
        init(_ z:Float,_ offset:Float,_ r:Float,_ h:Float,_ top:Float,_ growth:Float=0.42) {
            let p=P(stream(z)+offset,z)
            // The lowest LOD still penetrates the actual inclined riverbed.
            let y=min(top-0.92*h,ground(p)+0.61*h)
            seat=V(p.x,y,z)
            size=V(r*1.097,h,r)
            self.growth=growth
        }
    }
    static let ledges:[Stone]=[
        // Outcrops follow three diagonal fractures, not a dam across the
        // river. Short ledges barely touch the free surface in the gaps.
        Stone(-14.81, 1.92,0.66,0.80,0.91,0.98),
        Stone(-14.60, 0.80,0.43,0.43,0.23),
        Stone(-14.72, 0.25,0.32,0.31,0.016),
        Stone(-14.37,-0.82,0.51,0.48,0.16),
        Stone(-14.12,-1.70,0.56,0.68,0.72,0.98),
        Stone(-13.68, 1.62,0.42,0.49,0.34),
        Stone(-12.84,-1.75,0.47,0.61,0.51,0.88),
        Stone(-12.16, 1.53,0.53,0.51,0.37,0.88),
        Stone(-11.88,-1.31,0.48,0.48,0.24,0.62),
        Stone(-11.34,-1.98,0.72,0.83,1.06,0.98),
        Stone(-11.14,-0.98,0.35,0.39,0.096),
        Stone(-10.87, 1.66,0.61,0.65,0.58,0.97),
        Stone(-10.41,-1.73,0.52,0.59,0.43,0.94),
        Stone(-10.02, 1.13,0.39,0.42,0.17),
        Stone( -9.88, 1.81,0.58,0.78,0.89,0.96),
        Stone( -9.73, 0.52,0.26,0.31,0.064),
        Stone( -9.57, 0.06,0.33,0.29,0.017),
        Stone( -9.45,-0.59,0.45,0.49,0.22,0.61),
        Stone( -9.39,-1.13,0.28,0.34,0.093),
        Stone( -9.21,-1.79,0.57,0.83,0.94,0.97),
        Stone( -9.07, 1.42,0.44,0.46,0.26,0.89),
        Stone( -8.61,-1.84,0.59,0.61,0.92,0.98),
        Stone( -8.16, 1.82,0.67,0.89,0.96,0.92),
        Stone( -7.63,-1.46,0.33,0.49,0.29,0.75),
        Stone( -7.14,-1.71,0.45,0.67,0.81,0.91),
        Stone( -7.07,-0.96,0.45,0.49,0.11),
        Stone( -6.92,-0.27,0.36,0.32,0.03),
        Stone( -6.79, 0.54,0.46,0.46,0.29,0.68),
        Stone( -6.68, 1.59,0.60,0.68,0.69,0.98)
    ]

    static func bank(_ m:Mesh) {
        var rng=RNG(seed:0xf7ec521)
        for a in ledges {
            let seat=a.seat,size=a.size,shade=rgb(0x777369)*rng.r(0.63,1.18)
            m.rock(seat,size,shade,a.growth,24)
            if a.growth>0.59 {
                let s:Float=seat.x>stream(seat.z) ? 1:-1
                // Seed ferns on the exposed shoulder rather than behind
                // the boulder. The roots are buried in a moist crevice.
                let foot=seat+V(-s*0.48,0.69,-0.21)*size
                let rise=min(size.x,0.62)*(a.growth>0.86 ? 1:0.74)
                fern(m,foot,-s,rise*rng.r(0.91,1.28),&rng)
                for j in 0..<6 {
                    let az=Float(j)*1.21+rng.r(-0.25,0.25)
                    let root=foot+dir(az)*rise*0.21-up*0.043
                    let col=(j%2==0 ? rgb(0x69992b):rgb(0x87a631))*rng.r(0.76,1.19)
                    m.tussock(root,rise*rng.r(0.49,1.13),col,az,false)
                }
                if a.growth>0.85 {
                    // Smaller fragments flake off the sides of an outcrop.
                    // Use independent orientations and light response.
                    for j in 0..<6 {
                        let az=Float(j)*1.12+rng.r(-0.35,0.35)
                        let f=dir(az)
                        let off=(V(0,0.18,0)+f*0.79)*size
                        let r=size.z*rng.r(0.24,0.53)
                        let p=seat+off
                        if abs(p.x)+r*1.29>3.54 {continue}
                        let h=r*rng.r(0.54,1.36)
                        if p.y+h>0.53 && abs(p.x-stream(p.z))<1.13+r {continue}
                        let tilt=normalize(up+f*rng.r(-0.49,0.17))
                        let x=normalize(cross(tilt,f))
                        m.fit(.pebble,p,x*r*1.19,tilt*h,cross(x,tilt)*r,shade*rng.r(0.81,1.09),
                              size:r*2.7,bounds:r*1.77,phase:az,info:rng.r(0.64,1.0))
                    }
                    let tip=seat+V(-s*0.18,0.72,0.38)*size
                    fern(m,tip,-s,rise*rng.r(0.61,1.02),&rng)
                }
            }
        }
        // A few low broadleaf limbs overhang the riffles. Each grows
        // from the stony bank, clear of the public path and the pool.
        for (site,hue) in [(P(1.71,-6.49),0x6a9332),(P(-2.93,-8.59),0x638336),
                           (P(2.16,-12.23),0x6f9025),(P(-2.29,-14.64),0x648839)] {
            let foot=pos(site)-up*0.16
            let reach:Float=site.x<0 ? 1:-1
            let elbow=foot+V(0.31*reach,0.86,-0.13)
            let d=east*reach
            m.mainLimb(foot,elbow,1.32,d)
            let branches=[V(0.79,0.27,-0.58),V(0.47,0.66,0.59),V(0.17,1.24,-0.13)]
            for (k,branch) in branches.enumerated() {
                let mid=elbow+V(reach,1,1)*branch
                let axis=normalize(d+south*branch.z)
                let end=mid+axis*(k==0 ? 0.96:0.74)+up*rng.r(0.09,0.45)
                let scale=rng.r(0.36,0.60),col=rgb(hue)*rng.r(0.91,1.24)
                // Shorten an entire branch if its wind envelope enters
                // the birds' flight corridor. Never remove single twigs.
                let start=m.parts.count
                for ratio:Float in [1,0.72,0.51,0.36,0.24] {
                    var seed=rng
                    let joint=elbow+(mid-elbow)*ratio
                    m.mainLimb(elbow,joint,scale*1.87*ratio,axis)
                    m.crownFork(joint,elbow+(end-elbow)*ratio,axis,scale*ratio,col,&seed)
                    if m.parts[start...].allSatisfy({ item in
                        let c=item.transform.anchor.xyz,r=item.radius
                        let room=abs(c.x-stream(c.z))-r*1.12
                        return (room>0.65 || c.y+r<1.14) && (abs(c.x)+r<3.59 || c.y-r>2.63)
                    }) {rng=seed;break}
                    m.parts.removeSubrange(start...)
                }
            }
        }

        // Pocket growth on soil above the bedrock. Keep the towpath open.
        for j in 0..<26 {
            let z=Float(j/2)*0.67-14.86+rng.r(-0.17,0.17)
            let s:Float=j%2==0 ? 1:-1
            let p=P(s*min(2.84,s*stream(z)+2.26),z)
            let seat=pos(p)
            if seat.y<0.25 {continue}
            let k=rng.r(0.41,0.89)
            let canopy=seat+up*k*0.47
            m.foliage(canopy,V(0.58,0.54,0.83)*k,rgb(0x658831)*rng.r(0.82,1.18),25,&rng)
            for _ in 0..<6 {
                let a=rng.r(0,tau),q=dir(a)*rng.r(0.14,0.53)
                let at=P(seat.x+q.x,seat.z+q.z)
                m.tussock(pos(at)-up*0.024,rng.r(0.23,0.59),rgb(0x91a84a)*rng.r(0.63,1.08),a,false)
            }
        }
    }

    // Each pinna has its own curved midrib, taper, camber and veins.
    // Preserve the waving stem attachment in the shadow and colour passes.
    static func fern(_ m:Mesh,_ root:V,_ side:Float,_ scale:Float,_ rng:inout RNG) {
        let green=rgb(0x77ab38)*rng.r(0.68,1.12)
        for j in 0..<7 {
            let a=Float(j)*2.397+rng.r(-0.53,0.53)
            let f=normalize(dir(a)+east*side*0.61),w=cross(up,f)
            let spread=rng.r(0.61,1.14),reach=scale*rng.r(0.79,1.28)
            let rise=1.66-spread*0.53,curl=rng.r(0.47,1.29)
            let roll=rng.r(-1.07,1.07),phase=rng.r(0,tau)
            let tint=green*rng.r(0.69,1.13)
            var anchor=root,flex:Float=0
            let pairs=Int(13+reach*7)
            var last=m.start
            for i in 0...pairs {
                let u=Float(i)/Float(pairs),arc=u*spread
                let p=root+reach*(f*(arc*(0.75+0.25*u))+up*((rise-curl*u)*u))
                let t=normalize(f*spread*(0.75+0.5*u)+up*(rise-2*curl*u))
                let a=roll*u+0.25*sin(4*u+phase)
                let x=w*cos(a)+cross(t,w)*sin(a),normal=cross(t,x)
                let col=tint*(0.43+0.78*u)
                let k=m.start,current=reach*0.032*u*u
                let width=reach*(0.0046-0.0036*u)
                m.add(p-x*width,normal,col,4,current)
                m.add(p+x*width,normal,col*1.14,4,current)
                if i>0 {m.face(last,last+1,k+1,k)}
                last=k
                if i>2 {
                    for s:Float in [-1,1] {
                        let station:Float=s>0 ? 0.81:0.47
                        let start=anchor+(p-anchor)*station
                        let wind=flex+(current-flex)*station
                        let len=reach*(0.027+0.16*sin(u*3.09))*rng.r(0.83,1.11)
                        let along=normalize(x*s+t*rng.r(0.26+0.45*u,0.48+0.68*u))
                        let cut=cross(normal,along)
                        let sag=rng.r(0.03,0.36),tilt=rng.r(-0.47,0.47)
                        let chord=rng.r(0.09,0.149)
                        let light=col*rng.r(0.77,1.17)
                        let n=len>0.067 ? 7:4
                        for l in 0...n {
                            let r=Float(l)/Float(n)
                            let mid=start+len*(along*r+t*(0.078*r*r)+normal*((0.15-r*sag)*r))
                            let flap=tilt*r
                            let across=cut*cos(flap)+normal*sin(flap)
                            let bend=normal*cos(flap)-cut*sin(flap)
                            let norm=normalize(bend+along*(2*sag*r-0.15))
                            let span=len*chord*(0.039+pow(max(0,sin(Float.pi*pow(r,0.79))),0.69))
                            let width=span*(l%2==0 ? 0.94:1.04)
                            let color=light*(0.62+0.47*sqrt(r))
                            let k=m.start
                            // Encode the leaf chart within material 4. All
                            // other blades have nonnegative occlusion.
                            let m4:Float=4.06+0.33*r
                            m.add(mid-across*width,normalize(norm-across*0.29),color,m4,wind,-4)
                            m.add(mid+across*(width*0.93),normalize(norm+across*0.29),color,m4,wind,-2)
                            if l>0 {m.face(k-2,k-1,k+1,k)}
                        }
                    }
                }
                anchor=p;flex=current
            }
        }
    }
}
