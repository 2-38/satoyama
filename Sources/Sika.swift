import Foundation
import simd

// A regional adult doe. Like the other indicator species this is a
// deterministic visitor. It neither consumes the life simulation's RNG
// nor adds an individual to the save file.
struct Sika {
    typealias R = simd_float3x3
    typealias Q = QuadSolver

    // 53 circuits = 1760 strides. Wrap *before* rounding tenths to
    // Float, keeping contact poses smooth even in year-old recordings.
    static let loop=352*53
    static func time(_ w:World,_ fraction:Float)->Float {
        (Float(w.tick % loop)+(fraction-1))*0.1
    }
    static func angle(_ t:Float,_ rate:Float)->Float {
        let unit=tau/(Float(loop)*0.1)
        return t*(round(rate/unit)*unit)
    }
    static func present(_ world:World)->Bool {
        let community=world.community
        guard let j=community.taxa.firstIndex(where:{$0.name=="Cervus nippon"}),
              community.values.indices.contains(j) else {return false}
        return community.values[j]>=0.072
    }
    static func summer(_ world:World)->Float {
        var month=Float(world.month)+0.5
        if let date=world.setting.origin,let season=world.season {
            let d=date.midnight+(date.time+season.elapsed)/Season.day
            var calendar=Calendar(identifier:.gregorian)
            calendar.timeZone=TimeZone(secondsFromGMT:0)!
            let days=calendar.component(.day,from:Date(timeIntervalSince1970:Double(d)*86400))
            month=Float(world.month)+Float(days-1)/31
        }
        return smooth(4,5.76,month)*smooth(9.88,8.03,month)
    }

    // The path runs along the open margin between the last parcels and
    // the tree line. Distance along each straight and bend is continuous.
    struct Route {
        let p:P,yaw:Float,phase:Float,speed:Float
        var base:V {pos(p)}
        var turn:R {Q.rotY(yaw)}
        static let half:Float=17.6, walk:Float=10.8, ramp:Float=0.8
        init(_ seconds:Float) {
            let t=seconds+3.4555556
            let h=Self.half,run=Self.walk,fade=Self.ramp
            let u=t-floor(t/(2*h))*(2*h)
            phase=u<h ? u:u-h
            let wait=min(run,max(0,phase))
            func integral(_ t:Float)->Float {
                let a=min(1,t/fade)
                return fade*a*a*a*(1-0.5*a)+max(0,t-fade)
            }
            let d=wait<run/2 ? integral(wait):run-fade-integral(run-wait)
            speed=smooth(0,fade,wait)*smooth(run,run-fade,wait)
            let width:Float=4.4, r:Float=2.8/Float.pi
            let direction:Float=u<h ? 1:-1
            let x:Float=d*0.72
            let center=P(-9,31.23-r)
            let angle=max(0,x-width)/r
            yaw=(u<h ? Float.pi/2:-Float.pi/2)+angle
            let point=P(min(width,x)-width/2+r*sin(angle),r*cos(angle))
            p=center+direction*point
        }
    }

    let route:Route
    let t:Float
    var rot=[R](repeating:matrix_identity_float3x3,count:28)
    var off=[V](repeating:.zero,count:28)
    var feet=[V](repeating:.zero,count:4)
    var planted=[Bool](repeating:false,count:4)
    var head=V.zero
    var eating:Float=0
    var root:V {route.base}
    var turn:R {route.turn}
    var skull:R {rot[5]*Q.rotX(0.45)}

    func world(_ p:V)->V {root+turn*p}
    func bone(_ index:Int,_ p:V)->V {rot[index]*p+off[index]}
    func face(_ p:V)->V {head+skull*p}

    static func pose(_ t:Float)->Sika? {
        guard let rig=QuadRig.get("sikaFar") else {return nil}
        return Sika(rig.bones,t)
    }
    private mutating func place(_ bones:[QuadBoneDef],_ j:Int,_ origin:V,_ basis:R) {
        rot[j]=basis
        off[j]=origin-basis*bones[j].head
    }

    init(_ b:[QuadBoneDef],_ time:Float) {
        t=time
        route=Route(t)
        let p=route.phase
        eating=smooth(11.58,13.48,p)*smooth(16.94,15.44,p)
        let beat=t*tau/Self.period
        let sway=0.015*sin(beat+0.72)*route.speed
        let bob=0.013*sin(beat*2-0.45)*route.speed
        let lift:Float=0.004*sin(Self.angle(t,2.61))
        let tilt:Float=0.081*eating-0.023*sin(2*beat)*route.speed
        let center=V(0,0.738,0)
        let sink:Float=lift-0.045*eating+0.25*bob
        for k in 0..<3 {
            let s=Float(k-1)
            let q=Q.rotX(tilt)*Q.rotY(-0.032*s*sin(beat-0.3)*route.speed)
            let slide=V(s*sway,sink+s*bob,0)
            place(b,k,center+slide+q*(b[k].head-center),q)
        }
        for j in 0..<4 {leg(j,b)}
        for j in 24..<28 {
            let k=Float(j-23)
            let flick=pow(max(0,sin(Self.angle(t,2.27))),10)
            let twist=Q.rotZ(k*(0.045*sin(beat)+0.141*flick*sin(Self.angle(t,23))))
            let flickUp=Q.rotX(k*(0.026+0.15*flick))
            let a=j==24 ? bone(0,b[j].head):bone(j-1,b[j].head)
            place(b,j,a,rot[0]*twist*flickUp)
        }
        cervical(b,bob)
    }

    private mutating func cervical(_ b:[QuadBoneDef],_ bob:Float) {
        let v=eating
        let root=bone(2,b[3].head)
        let pitch:Float=0.035*sin(Self.angle(t,2.08))+bob*2.16
        let swivel:Float=0.34*sin(Self.angle(t,0.884))+0.112*sin(Self.angle(t,1.66))
        let earTurn:Float=0.24*sin(Self.angle(t,1.14))
        let nod:Float=0.04*sin(Self.angle(t,7.84))
        let yaw:Float=swivel*(1-v)+v*0.134*sin(Self.angle(t,3.9))
        // At full reach use the height below the lips to bend the neck.
        // Sample in the current direction so the same pose works on either
        // side of the path and the nose does not disappear into the bank.
        let q=world(root+Q.rotY(yaw)*south*0.289)
        let height:Float=route.base.y+root.y-ground(P(q.x,q.z))
        let bend=acos(max(-0.977,min(0.9,(0.207-height)/0.488)))-0.56
        let lower=0.034+pitch+(bend-0.148+nod)*v
        let upper=0.046+1.28*pitch+(bend+0.108+nod)*v
        let chin=0.055*sin(Self.angle(t,2.65))+(0.872+nod*1.61)*v
        place(b,3,root,Q.rotY(yaw*0.43)*Q.rotX(lower))
        place(b,4,bone(3,b[3].tail),Q.rotY(yaw*0.81)*Q.rotX(upper))
        head=bone(4,b[4].tail)
        let tilt=0.062*cos(Self.angle(t,1.77))
        place(b,5,head,Q.rotY(yaw+earTurn*(1-v))*Q.rotX(chin)*Q.rotZ(tilt))
        for j in 6...7 {
            let s:Float=j==6 ? -1:1
            let twitch=pow(max(0,cos(Self.angle(t,3.23)+s*1.92)),16)*sin(Self.angle(t,33))
            let listen=0.138*sin(Self.angle(t,1.66)+s*0.45)+0.27*twitch
            let basis=Q.rotY(listen*s)*Q.rotZ((0.11+0.067*cos(Self.angle(t,1.4)+s)+0.212*twitch)*s)
            place(b,j,bone(5,b[j].head),rot[5]*basis)
        }
    }

    struct Track {
        let tread:V,angle:Float
        init(_ leg:Int,_ marker:V,_ t:Float) {
            let q=Route(t)
            var p=marker
            p.z+=leg<2 ? 0.015:-0.028
            angle=q.yaw
            let d=q.turn*p+q.base
            tread=V(d.x,ground(P(d.x,d.z)),d.z)
        }
    }
    static let period:Float=1.06
    static let contact:Float=0.64
    // Evaluate each supporting hoof at the *centre of its own stance*.
    // The curve integrates through slow-down, stop and acceleration. A
    // stance straddling any of these transitions has one world position.
    private mutating func leg(_ slot:Int,_ b:[QuadBoneDef]) {
        let k=8+slot*4
        let fore=slot<2
        let sign:Float=slot%2==0 ? -1:1
        let period=Self.period,hold=Self.contact
        let offset:Float=(fore ? 0.19:0)+(slot%2==0 ? 0:0.5)
        let cycle=t/period-offset
        let progress=cycle-floor(cycle)
        let mid=(floor(cycle)+offset+hold/2)*period
        let a=Track(slot,b[k+3].tail,mid)
        let c=Track(slot,b[k+3].tail,mid+period)
        let u=sat((progress-hold)/(1-hold))
        let step=smooth(0,1,u)
        let effort=min(1,distance(a.tread,c.tread)/0.672)
        let flying=effort*pow(max(0,sin(Float.pi*u)),2)
        let d=a.tread+(c.tread-a.tread)*step
        let sweep=atan2(sin(c.angle-a.angle),cos(c.angle-a.angle))
        let heading=a.angle+sweep*step
        let outward=dir(heading+Float.pi/2)*sign
        let point=d+outward*(0.025*flying)
        let loc=P(point.x,point.z)
        let stride:Float=0.025
        let dx=ground(loc+P(stride,0))-ground(loc-P(stride,0))
        let dz=ground(loc+P(0,stride))-ground(loc-P(0,stride))
        let normal=normalize(V(-dx,2*stride,-dz))
        let ax=normalize(cross(normal,dir(heading)))
        let contact=R(columns:(ax,normal,cross(ax,normal)))
        let hoof=contact*Q.rotX((fore ? 0.79:0.65)*flying*(1.14-u))
        let local=turn.transpose*hoof
        let rise:Float=(fore ? 0.091:0.104)*flying
        let sole=V(point.x,ground(loc)+rise,point.z)
        feet[slot]=sole
        planted[slot]=progress<=hold || effort<0.00001
        let tip=turn.transpose*(sole-root)+local*up*b[k+3].tail.y
        let ankle=tip-local*(b[k+3].tail-b[k+3].head)
        place(b,k+3,ankle,local)
        let ab=b[k].length,bc=b[k+1].length,cd=b[k+2].length
        var hip=bone(fore ? 2:0,b[k].head)
        let reach=ankle.z-b[k+3].head.z
        hip.z+=reach*(fore ? 0.22:0.084)
        let axis=normalize(ankle-hip)
        let dist=min(length(ankle-hip),ab+bc+cd-0.004)
        hip=ankle-dist*axis
        // Restrict the hock/carpus to the intersection of the knee and
        // cannon reach spheres. Then solve the two proximal links exactly.
        let near=(dist*dist+cd*cd-pow(ab+bc-0.001,2))/(2*dist*cd)
        let bend=acos(min(1,max(-1,near)))
        let want:Float=fore ? 0.117+0.481*flying:0.133+0.43*flying
        let h=min(want,bend)
        let f:Float=fore ? 1:-1
        let guide=V(-sign*0.07,0,f)
        let tangent=normalize(guide-axis*dot(guide,axis))
        let wrist=ankle+cd*(sin(h)*tangent-cos(h)*axis)
        let span=distance(wrist,hip)
        let along=(ab*ab-bc*bc+span*span)/(2*span)
        let r=sqrt(max(0,ab*ab-along*along))
        let line=normalize(wrist-hip)
        let out=normalize(line*dot(line,guide)-guide)
        let elbow=hip+line*along+out*r
        let points=[hip,elbow,wrist,ankle]
        for j in 0...2 {
            let basis=Q.boneRotation(b[k+j].dir,points[j+1]-points[j])
            place(b,k+j,points[j],basis)
        }
    }
}

extension Mesh {
    func sika(_ world:World,_ t:Float) {
        guard let pose=Sika.pose(t) else {return}
        let point=pose.world(up*0.68+south*0.091)
        var close=false,eyes=false
        if let view=plumageView {
            let v=point-view.eye
            let reach=view.scale/max(0.1,length(v)-0.6)
            close=reach>203 && view.sees(v,dot(v,view.direction),1.09)
            eyes=close && reach>364
        }
        let file=close ? "sikaNear":"sikaFar"
        guard let rig=QuadRig.get(file) else {return}
        let surface=Surface.get(file)
        guard surface.vertices.count==rig.skin.count else {return}
        self.pose(pose.root,pose.route.yaw)
        let marker=start,begin=i.count
        let warm=Sika.summer(world)
        let spots=V(0.957,0.873,0.729)
        v.reserveCapacity(v.count+surface.vertices.count)
        let breath=0.009*sin(Sika.angle(t,3.8))
        let chew:Float=sin(Sika.angle(t,8.41)+0.73*sin(Sika.angle(t,3.21)))*0.0027*(0.28+0.72*pose.eating)
        for j in surface.vertices.indices {
            let a=surface.vertices[j],s=rig.skin[j]
            var p=a.p.xyz
            let coat=a.c.xyz
            let grey=dot(coat,V(0.31,0.51,0.18))*V(0.858,0.796,0.738)
            let f=warm*a.p.w
            let bleached=smooth(0.70,0.91,coat.x)
            let weight=(1-warm)*(1-bleached)*smooth(1.17,0.91,p.y)*0.89
            let pigment=coat+(grey-coat)*weight
            let color=pigment+(spots-pigment)*f
            p.x*=1+breath*smooth(0.261,0.03,abs(p.z))*smooth(0.83,0.69,p.y)
            if p.y>0.97 && p.z>0.57 {
                let jaw=p.y-1.128+(p.z-0.568)*0.483
                p.y+=chew*smooth(-0.018,-0.054,jaw)*smooth(0.59,0.70,p.z)
            }
            let n=a.n.xyz
            var u=pose.bone(Int(s.j0),p)*s.w0
            var r=pose.rot[Int(s.j0)]*n*s.w0
            if s.w1>0 {u+=pose.bone(Int(s.j1),p)*s.w1;r+=pose.rot[Int(s.j1)]*n*s.w1}
            if s.w2>0 {u+=pose.bone(Int(s.j2),p)*s.w2;r+=pose.rot[Int(s.j2)]*n*s.w2}
            if s.w3>0 {u+=pose.bone(Int(s.j3),p)*s.w3;r+=pose.rot[Int(s.j3)]*n*s.w3}
            add(u,length_squared(r)>1e-11 ? normalize(r):n,color,220+0.5*p.z,p.x,p.y)
        }
        i.reserveCapacity(i.count+surface.indices.count)
        for k in surface.indices {i.append(marker+k)}
        if close {pelt(begin,"sika",1,warm<0.5)}
        let sun=sat((world.hour-6)/2)*sat((19-world.hour)/2)
        let skull=CompanionSkull(false,1)
        cornea("sika",skull,pose.head,pose.skull,1,t,sun,pose.eating,eyes)
        let air:Float=0.5+0.21*sin(Sika.angle(t,3.78))+pose.eating*0.24*sin(Sika.angle(t,12.01))
        let pad=Rhinarium.get(.dog,eyes)
        let f=start
        let radii=V(1.151,1.006,0.823)
        for u in pad.nodes {
            let q=pose.face(V(0,0.006,0.170)+radii*(u.p+air*u.delta))
            let n=normalize((u.n+air*u.normalDelta)/radii)
            add(q,pose.skull*n,u.colour*0.745,43,u.uv.x,u.uv.y)
        }
        for j in pad.faces {i.append(j+f)}
        for slot in 0..<4 {hoof(pose,slot,rig.bones[11+4*slot].tail,close)}
        footprints.append(Footprint(center:base,direction:forward,size:1,paws:pose.feet))
    }

    private func hoof(_ pose:Sika,_ slot:Int,_ end:V,_ near:Bool) {
        let k=11+4*slot
        let foot=pose.rot[k],center=pose.bone(k,end)-foot*up*end.y
        let columns=near ? 28:8
        // Two tapered halves of the hoof with a dark inter-digital cleft.
        let shape:[(Float,Float,Float,Float)]=[
            (0,0.0108,0.030,0.004),(0.003,0.0117,0.032,0.004),
            (0.008,0.012,0.0325,0.003),(0.016,0.0118,0.03,0),
            (0.025,0.011,0.025,-0.004),(0.035,0.0101,0.021,-0.007),
            (0.041,0.0084,0.016,-0.011)]
        for side:Float in [-1,1] {
            let joint=foot*QuadSolver.rotY(0.083*side)
            let a=start
            for (j,row) in shape.enumerated() {
                let before=shape[max(j-1,0)],after=shape[min(j+1,shape.count-1)]
                for c in 0..<columns {
                    let d=dir(tau*Float(c)/Float(columns))
                    let x=side*0.0126+row.1*d.x
                    let pos=V(x,row.0,row.2*d.z+row.3)
                    let span=V((after.1-before.1)*d.x,after.0-before.0,(after.2-before.2)*d.z+after.3-before.3)
                    let tangent=V(row.1*d.z,0,-row.2*d.x)
                    let n=normalize(joint*cross(tangent,span))
                    let tint=rgb(0x392e26)*(0.747+0.26*smooth(0,0.011,abs(x))+row.0*6)
                    add(center+joint*pos,n,tint,223,row.0,Float(c)/Float(columns))
                    if j>0 {
                        let b=a+UInt32((j-1)*columns+c),h=a+UInt32((j-1)*columns+(c+1)%columns)
                        face(b,h,h+UInt32(columns),b+UInt32(columns))
                    }
                }
            }
            let h=start-UInt32(columns)
            for l in 1..<(columns-1) {
                let u=UInt32(l)
                i += [a,a+u+1,a+u,h,h+u,h+u+1]
            }
            if near {
                let q=center+joint*V(side*0.010,0.064,-0.042)
                rod(q,q+joint*V(0,-0.017,-0.009),0.0062,0.0026,rgb(0x554436),15,12)
            }
        }
    }
}

extension Sika {
    var views:[Camera] {
        let body=world(V(0,0.673,0.102))
        let face=world(self.face(V(0,0.015,0.022)))
        // Looking from inside the bend leaves the trees behind the subject.
        return [
            Camera(center:body,yaw:route.yaw+1.244,pitch:0.095,radius:1.881),
            Camera(center:face,yaw:route.yaw+0.79,pitch:0.113,radius:0.463)]
    }
}
