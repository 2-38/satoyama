import Foundation
import simd

// An original six-rotor sightseeing pod. Each level is built once in
// cabin coordinates. Glass and moving doors use the same section curves.
private struct PodProfile {
    let y,width,front,rear:Float
    init(_ y:Float,_ width:Float,_ front:Float,_ rear:Float) {
        self.y=y;self.width=width;self.front=front;self.rear=rear
    }
    static let shape:[Self]=[
        .init(0.316,0.496,0.667,0.521),
        .init(0.335,0.574,0.802,0.641),
        .init(0.413,0.744,1.081,0.907),
        .init(0.519,0.827,1.239,1.019),
        .init(0.605,0.851,1.320,1.112),
        .init(0.679,0.871,1.361,1.166),
        .init(0.729,0.878,1.386,1.196),
        .init(0.762,0.881,1.395,1.209),
        .init(0.824,0.885,1.407,1.227),
        .init(0.985,0.891,1.405,1.246),
        .init(1.147,0.895,1.367,1.225),
        .init(1.455,0.892,1.247,1.154),
        .init(1.708,0.848,1.067,1.061),
        .init(1.892,0.772,0.881,0.928),
        .init(2.018,0.694,0.714,0.808),
        .init(2.084,0.637,0.643,0.723),
        .init(2.149,0.518,0.557,0.583),
        .init(2.188,0.354,0.412,0.449)
    ]
    static let leading:Float = -0.696,trailing:Float=0.701
    func point(_ angle:Float,_ back:Bool)->V {
        let z=back ? Self.trailing+rear*cos(angle):Self.leading-front*cos(angle)
        return V(width*sin(angle),y,z)
    }
    func unit(_ angle:Float,_ back:Bool,_ index:Int)->V {
        let previous=Self.shape[max(0,index-1)],next=Self.shape[min(Self.shape.count-1,index+1)]
        let vertical=next.point(angle,back)-previous.point(angle,back)
        let tangent=V(width*cos(angle),0,(back ? -rear:front)*sin(angle))
        return normalize(cross(tangent,vertical))*(back ? 1:-1)
    }
    static var window:ClosedRange<Int> {7...14}
}

private struct ShuttleSkin {
    private typealias Body=PodProfile
    private static let white=rgb(0xebeadc),foam=rgb(0xb1d2c5),jade=rgb(0x136769)
    private static let ink=rgb(0x192c32),seal=rgb(0x11191d),alloy=rgb(0x8b9e9e),brass=rgb(0xe39838)
    private let points,glass:[Vertex]
    private let indices,sheets:[UInt32]
    private let slider,window:Range<Int>

    init(_ lod:Int) {
        let m=Mesh(),g=Mesh()
        Self.shell(m,g,lod)
        let first=m.v.count,start=g.v.count
        Self.entry(m,g,lod)
        slider=first..<m.v.count
        window=start..<g.v.count
        Self.landing(m,lod)
        Self.motors(m,lod)
        if lod>0 {Self.room(m,lod)}
        points=m.v;indices=m.i;glass=g.v;sheets=g.i
    }
    func append(_ m:Mesh,_ f:AirShuttle) {
        let transform=f.orientation
        let opening=V(-smooth(0,0.18,f.doors)*0.128,0,smooth(0.13,1,f.doors)*1.126)
        func place(_ target:Mesh,_ v:[Vertex],_ indices:[UInt32],_ moving:Range<Int>) {
            let k=target.start,first=target.v.count
            target.i.reserveCapacity(target.i.count+indices.count)
            for i in indices {target.i.append(k+i)}
            target.v.append(contentsOf:v)
            target.v.withUnsafeMutableBufferPointer { points in
                for i in v.indices {
                    let vertex=points[first+i]
                    let offset=moving.contains(i) ? opening:V.zero
                    points[first+i].p=F(f.base+transform*(vertex.p.xyz+offset),vertex.p.w)
                    points[first+i].n=F(transform*vertex.n.xyz,vertex.n.w)
                }
            }
        }
        place(m,points,indices,slider)
        if !glass.isEmpty {
            let pane=m.gauze ?? Mesh()
            m.gauze=pane
            place(pane,glass,sheets,window)
        }
    }
    private static func finish(_ station:Int)->(V,Float) {
        switch station {
        case 0...2:return (ink,7)
        case 3...4:return (jade,7)
        case 5:return (brass,63)
        case 6:return (ink,7)
        case 7...13:return (white,7)
        case 14:return (jade,7)
        case 15:return (ink,7)
        default:return (white,7)
        }
    }
    private static func shell(_ m:Mesh,_ g:Mesh,_ level:Int) {
        let s=Body.shape,n=[10,24,56][level]
        let start=Body.leading,end=Body.trailing
        for back in [false,true] {
            let sign:Float=back ? 1:-1
            // One continuous bowed windscreen with a narrow side return.
            for i in 0..<(s.count-1) {
                let light=i>=7 && i<14 && (!back || i>9 && i<13)
                let cover=light && level>0
                let target=cover ? g:m
                let (color,mat)=finish(i)
                let tone=light ? rgb(0x173849):color
                let kind:Float=cover ? 333:light ? 109:mat
                let base=target.start
                for j in 0...n {
                    let angle=Float.pi*(Float(j)/Float(n)-0.5)
                    for k in i...i+1 {
                        let norm=s[k].unit(angle,back,k)
                        let point=s[k].point(angle,back)
                        target.add(point,norm,tone,kind,0,cover ? 0.91:1)
                    }
                    if j<n {
                        let q=base+UInt32(2*j)
                        if back {target.face(q,q+2,q+3,q+1)}
                        else {target.face(q,q+1,q+3,q+2)}
                    }
                }
                if level>0 {
                    for side:Float in [-1,1] {
                        let theta=side*Float.pi*0.5
                        let a=s[i].point(theta,back),b=s[i+1].point(theta,back)
                        m.rod(a,b,0.045,0.045,(7...14).contains(i) ? ink:color,7,level==2 ? 9:5)
                    }
                }
            }
            for k in [0,s.count-1] {
                let center=V(0,s[k].y,back ? end:start)
                let p=m.start
                let cap=k==0 ? ink:white
                let normal=up*(k==0 ? -1:Float(1))
                m.add(center,normal,cap,7)
                for j in 0...n {
                    let angle=Float.pi*(Float(j)/Float(n)-0.5)
                    m.add(s[k].point(angle,back),normal,cap,7)
                    if j<n {m.i.append(contentsOf:[p,p+UInt32(j)+1,p+UInt32(j)+2])}
                }
            }
            for j in back ? [10,13]:[7,14] {
                if level==0 {continue}
                for k in 0..<n {
                    let a=Float.pi*(Float(k)/Float(n)-0.5)
                    let b=a+Float.pi/Float(n)
                    m.rod(s[j].point(a,back),s[j].point(b,back),0.026,0.026,ink,7,6)
                }
            }
            if level==2 {
                let a=Float.pi*(back ? 0.23:0.325)
                for angle in [a,-a] {
                    for j in (back ? 10:7)..<(back ? 13:14) {
                        let p=s[j].point(angle,back),q=s[j+1].point(angle,back)
                        m.rod(p,q,0.023,0.023,ink,7)
                    }
                }
                for q:Float in [-1,1] {
                    let theta=q*0.78
                    let light=s[7].point(theta,back)
                    let color=back ? rgb(0xff4534):rgb(0xd1f7ec)
                    m.oval(light,V(0.152,0.054,0.069),ink,7,12)
                    m.oval(light+V(q*0.031,0,0.046*sign),V(0.114,0.031,0.054),color,110,12)
                }
            }
        }

        for i in 0..<(s.count-1) {
            for side:Float in [-1,1] {
                let (paint,mat)=finish(i)
                let glass=(7...13).contains(i)
                let a=V(side*s[i].width,s[i].y,0)
                let b=V(side*s[i+1].width,s[i+1].y,0)
                let u=(3...13).contains(i) && side<0
                let spans:[P]=u ? [P(start,-0.464),P(0.519,end)]:[P(start,end)]
                for span in spans {
                    let norm=normalize(cross(b-a,south))*side
                    let color=glass ? rgb(0x1f4951):paint
                    let target=glass && level>0 ? g:m
                    let kind:Float=glass ? (level>0 ? 333:109):mat
                    target.quad(a+south*span.x,b+south*span.x,b+south*span.y,a+south*span.y,color,kind,norm)
                }
            }
        }
        for endRing in [0,s.count-1] {
            let ring=s[endRing],side:Float=endRing==0 ? -1:1
            let p=up*ring.y,x=east*ring.width
            m.quad(p-x+south*start,p+x+south*start,p+x+south*end,p-x+south*end,side>0 ? white:ink,7,up*side)
        }
        for side:Float in [-1,1] {
            let x=side*0.78
            m.rod(V(x,0.766,start),V(x,0.766,end),0.045,0.045,ink,7)
        }
    }

    private static func entry(_ m:Mesh,_ g:Mesh,_ level:Int) {
        let s=Body.shape
        for i in 3..<14 {
            let a=V(-s[i].width,s[i].y,0),b=V(-s[i+1].width,s[i+1].y,0)
            let norm=normalize(cross(south,b-a))
            let glass=(9...12).contains(i)
            let (color,mat)=finish(i)
            let plate=glass && level>0 ? g:m
            let kind:Float=glass ? (level>0 ? 333:109):mat
            plate.quad(a-south*0.464,a+south*0.519,b+south*0.519,b-south*0.464,
                       glass ? ink:color,kind,norm)
            if level>0 {
                for z:Float in [-0.465,0.519] {
                    m.rod(a+south*z,b+south*z,0.031,0.031,ink,7,7)
                }
            }
        }
        if level==0 {return}
        for j in [3,9,13,14] {
            let mid=V(-s[j].width,s[j].y,0)
            m.rod(mid-south*0.462,mid+south*0.517,0.028,0.028,ink,7)
        }
        m.box(V(-0.888,0.841,0.412),V(0.042,0.079,0.15),ink)
        m.box(V(-0.911,0.857,0.406),V(0.013,0.027,0.115),alloy,63)
    }
    private static func landing(_ m:Mesh,_ level:Int) {
        let n=[4,7,14][level]
        for side:Float in [-1,1] {
            let foot=V(side*0.724,0.049,0)
            let a=foot-south*1.084,b=foot+south*1.198
            m.extrusion(foot+south*0.057,south*1.141,up*0.049,east*0.057,0.033,seal,7,level)
            m.rod(a,b,0.045,0.045,alloy,63,n)
            m.rod(a,a+V(0,0.142,-0.354),0.045,0.043,ink,7,n)
            m.rod(b,b+V(0,0.089,0.179),0.045,0.042,ink,7,n)
            for sign:Float in [-1,1] {
                let root=foot+south*(sign*0.906)
                let top=V(side*0.545,0.464,sign*0.644)
                m.rod(root,top,0.043,0.078,ink,7,n)
                let link=0.72*root+0.28*top
                m.rod(link,top,0.071,0.089,white,7,n)
                if level>0 {
                    m.rod(root+south*0.09,root-south*0.09,0.058,0.058,seal,7,n)
                    m.rod(link,0.59*root+0.41*top,0.074,0.078,brass,63,n)
                }
            }
        }
        if level>0 {
            for z:Float in [-0.352,0.41] {
                m.rod(V(-0.591,0.37,z),V(-0.978,0.251,z),0.031,0.031,alloy,63,n)
            }
            m.extrusion(V(-0.942,0.277,0.036),south*0.437,up*0.022,east*0.123,0.011,ink,7,2)
            m.box(V(-1.047,0.301,0.032),V(0.027,0.003,0.858),brass)
        }
    }

    private static func motors(_ m:Mesh,_ level:Int) {
        let n=[6,12,24][level]
        // The two longitudinal spars meet four swept arms above the doors.
        for side:Float in [-1,1] {
            let center=V(side*AirShuttle.span,2.142,0)
            m.extrusion(center,south*1.884,up*0.061,east*0.092,0.041,ink,7,level)
            for q:Float in [-1,1] {
                let at=V(0.191*side,2.081,q*0.596)
                let to=center+south*(q*1.386)
                m.rod(at,to,0.123,0.082,white,7,n)
                if level>0 {
                    m.rod(at+south*(q*0.081),to,0.082,0.057,jade,7,n)
                    let a=V(side*0.381,2.151,q*0.27)
                    let b=center+south*(q*0.216)
                    m.rod(a,b,0.069,0.049,ink,7,n)
                    m.rod(a,b-up*0.012,0.051,0.049,alloy,63,n)
                    m.rod(to-up*0.086,to+up*0.077,0.108,0.118,jade,7,n)
                }
            }
        }
        for p in AirShuttle.hubs {
            let center=p-up*0.156
            m.rod(center-up*0.142,center+up*0.096,0.138,0.161,white,7,n)
            m.rod(center-up*0.157,center-up*0.141,0.104,0.139,ink,7,n)
            m.rod(center+up*0.086,center+up*0.121,0.165,0.157,jade,7,n)
            m.rod(center+up*0.115,p+up*0.057,0.079,0.071,seal,7,n)
            if level>0 {
                m.oval(p+up*0.063,V(0.068,0.044,0.068),alloy,63,n)
                let lamp=p+V(0.127*(p.x>0 ? 1:-1),-0.168,0)
                m.oval(lamp,V(0.071,0.039,0.062),p.x>0 ? rgb(0x43e693):rgb(0xff5241),110,8)
                for l in 0..<12 {
                    let d=dir(Float(l)*tau/12)
                    let b=center+d*0.148
                    m.rod(b,b+up*0.071,0.013,0.017,ink,7,4)
                }
            }
        }
        m.extrusion(V(0,1.815,1.357),south*0.916,up*0.103,east*0.231,0.082,jade,7,level)
        for side:Float in [-1,1] {
            let fin=V(0.192*side,1.806,2.109)
            let e=V(side*0.162,0.289,0.158)
            m.block(fin,e,normalize(cross(e,south))*0.043,south*0.341,jade,7)
            m.block(fin+e*0.792,e*0.148,normalize(cross(e,south))*0.048,south*0.343,brass,7)
        }
    }

    private static func room(_ m:Mesh,_ level:Int) {
        let n=level==2 ? 3:1
        let cloth=rgb(0x784a3d),trim=rgb(0xc48453),night=rgb(0x9be4df)
        m.extrusion(V(0,0.492,0),south*1.127,up*0.033,east*0.782,0.019,ink,7,n)
        for side:Float in [-1,1] {
            let at=V(0.327*side,0.815,0.654)
            m.extrusion(at-up*0.164,up*0.167,east*0.169,south*0.213,0.083,ink,7,n)
            m.extrusion(at,south*0.249,up*0.076,east*0.255,0.071,cloth,7,n)
            let rear=at+V(0,0.323,0.255)
            m.extrusion(rear,V(0,0.417,0.072),east*0.245,V(0,-0.017,0.087),0.05,trim,7,n)
            m.oval(rear+V(0,0.456,0.085),V(0.167,0.118,0.102),cloth,7,14)
            m.rod(at+east*side*0.263,rear+east*side*0.263,0.023,0.039,ink,7,6)
            m.extrusion(at+V(side*0.263,0.219,0),south*0.195,up*0.034,east*0.039,0.03,ink,7,n)
            if level==2 && side<0 {
                let high=rear+V(side*0.174,0.337,-0.035)
                let low=rear+V(-side*0.167,-0.273,-0.142)
                let along=normalize(cross(high-low,south))
                m.block((high+low)*0.5,(high-low)*0.5,along*0.029,south*0.004,seal)
                m.box(low,V(0.104,0.068,0.041),alloy,63)
            }
        }
        let front=V(0,0.664,-1.264)
        m.extrusion(front,east*0.657,up*0.144,south*0.228,0.098,seal,7,n)
        m.extrusion(front+up*0.131,east*0.436,up*0.094,south*0.11,0.047,ink,7,n)
        let screen=front+V(0,0.151,0.107)
        m.block(screen,east*0.379,up*0.056,south*0.009,rgb(0x08363d),7)
        m.box(screen+V(0,0,0.012),V(0.663,0.006,0.009),night,110)
        for k in -2...2 {
            let r:Float=abs(k)==2 ? 0.019:0.011
            let p=screen+V(Float(k)*0.165,0,0.026)
            m.rod(p-south*0.011,p+south*0.002,r,r,night,110,12)
        }
        for side:Float in [-1,1] {
            let metal=V(side*0.562,0.905,-0.884)
            m.rod(metal-up*0.386,metal,0.019,0.019,alloy,63)
            m.rod(metal,metal+V(0,-0.17,-0.265),0.022,0.022,ink,7)
        }
        if level==2 {
            for side:Float in [-1,1] {
                let strip=V(side*0.45,2.067,0)
                m.extrusion(strip,south*0.722,up*0.017,east*0.043,0.016,night,110,2)
            }
        }
    }
}

extension AirShuttle {
    static let span:Float=1.915
    static let propRadius:Float=0.865
    static let hubs:[V]=[-span,span].flatMap { x -> [V] in
        [-1.884,0,1.884].map { z in V(x,2.298,z) }
    }
    private static let close=ShuttleSkin(2)
    private static let mid=ShuttleSkin(1)
    private static let far=ShuttleSkin(0)

    func draw(_ m:Mesh,_ camera:Camera) {
        let range=distance(center,camera.eye)
        let skin=range<20 ? Self.close:(range<54 ? Self.mid:Self.far)
        skin.append(m,self)
        let saved=(m.base,m.right,m.forward)
        defer {(m.base,m.right,m.forward)=saved}
        m.pose()
        if range<44 && dot(camera.center-camera.eye,world(V(0.33,1.35,0.72))-camera.eye)>0 {
            guide(m)
        }
        if range<19 {panel(m)}
        if range<9 {
            let x:Float=smooth(12.5,67,seconds)*0.66-0.33
            let p=world(V(x,0.815,-1.119))
            m.rod(p+nose*0.011,p-nose*0.003,0.032,0.024,rgb(0xffb433),110,12)
        }
        if thrust<0.055 {
            for (index,p) in Self.hubs.enumerated() {
                let side:Float=index%2==0 ? 1:-1
                let a=spin*side+Float(index)*1.35
                let d=right*cos(a)-nose*sin(a)
                let b=cross(axis,d)*side
                let hub=world(p)
                for sign:Float in [-1,1] {
                    let radial=d*sign,tangent=b*sign
                    if range>=32 {
                        m.block(hub+radial*0.451,tangent*0.053,axis*0.013,radial*0.412,rgb(0x2c3637),7)
                        continue
                    }
                    // Thin swept tips catch warm light. Repeat the profile
                    // on both sides so the parked blade has a real edge.
                    func section(_ r:Float)->(V,V,V,V) {
                        let h=r/Self.propRadius
                        let q=hub+radial*r+tangent*(0.062*h*h)+axis*(h*h*0.011)
                        let chord=max(0.025,0.063-0.029*h+0.008*sin(h*Float.pi))
                        let w=(tangent+axis*(0.26-0.192*h))*chord
                        let t=axis*(0.013-0.008*h)
                        return (q-w+t,q+w+t,q+w-t,q-w-t)
                    }
                    var a=section(0.033)
                    for r:Float in [0.15,0.27,0.45,0.64,0.71,0.807,Self.propRadius] {
                        let b=section(r)
                        let paint=r==0.807 ? rgb(0xf3a638):rgb(0x253439)
                        m.quad(a.0,a.1,b.1,b.0,paint,7,axis)
                        m.quad(a.2,a.3,b.3,b.2,paint,7,-axis)
                        m.quad(a.1,a.2,b.2,b.1,paint,7,tangent)
                        m.quad(a.3,a.0,b.0,b.3,paint,7,-tangent)
                        a=b
                    }
                    m.quad(a.0,a.3,a.2,a.1,rgb(0x23343b),7,radial)
                }
            }
            return
        }
        // After spin-up, integrate the blades over a virtual exposure.
        let pane=m.gauze ?? Mesh()
        m.gauze=pane
        let state=(pane.base,pane.right,pane.forward)
        defer {(pane.base,pane.right,pane.forward)=state}
        pane.pose()
        let n=range<20 ? 48:(range<54 ? 24:12)
        for (index,p) in Self.hubs.enumerated() {
            let side:Float=index%2==0 ? 1:-1
            let hub=world(p),k=pane.start
            let phase=spin*side+Float(index)*1.35
            for j in 0...n {
                let a=tau*Float(j)/Float(n)
                let dir=right*cos(a)-nose*sin(a)
                let data=V(thrust,side,0)
                pane.add(hub+dir*0.051,axis,data,334,a-phase,0.059)
                pane.add(hub+dir*Self.propRadius+axis*0.011,axis,data,334,a-phase,1)
                if j<n {
                    let l=k+UInt32(j)*2
                    pane.face(l,l+1,l+3,l+2)
                }
            }
        }
    }
}

extension AirShuttle {
    // One round-trip guide in the right-hand seat. Like the rail crew,
    // this person does not claim a villager's identity. Draw in the
    // cabin basis so the body, head and shoes all bank with the vehicle.
    func guide(_ mesh:Mesh) {
        let p=Mesh()
        let t=seconds+(returning ? Self.leg:0)
        let door=doors
        let outside=smooth(14,27,seconds)*(1-smooth(43,59,seconds))
        let check=smooth(6,7,seconds)*(1-smooth(10,13,seconds))
        var head=ConversationPose()
        head.yaw=0.57*door-0.54*outside-0.16*check
        head.pitch = -0.16*door-0.167*outside-0.193*check
        head.looking=true
        head.gaze=P(head.yaw*0.0033,head.pitch*0.005)
        let seat=V(0.327,0.526,0.727)
        p.pose(seat,Float.pi)
        p.human(Person(species:0,p:.zero,goal:.zero),109,true,t,false,nil,0,nil,head,
                seated:true,levelGround:true)
        p.pose()
        // Lap-and-shoulder webbing. The buckle is on the aisle side.
        let path:[V]=[V(0.199,0.917,0.175),V(0.164,0.982,-0.011),V(0.112,0.914,-0.123),
                      V(-0.103,0.677,-0.157),V(-0.218,0.481,-0.132),V(-0.221,0.352,0.034)]
        let canvas=rgb(0x213435)
        for i in 1..<path.count {
            let a=seat+path[i-1],b=seat+path[i],d=(b-a)*0.5
            let side=normalize(cross(d,i==1 || i==5 ? up:south))
            p.block((a+b)*0.5,d*1.052,side*0.021,normalize(cross(side,d))*0.003,canvas,7)
        }
        p.box(seat+path[4],V(0.056,0.061,0.039),rgb(0x93502e),7)
        let basis=orientation
        let k=mesh.start,first=mesh.v.count
        mesh.v.append(contentsOf:p.v)
        for j in p.i {mesh.i.append(k+j)}
        mesh.v.withUnsafeMutableBufferPointer { list in
            for j in first..<list.count {
                let local=list[j]
                list[j].p=F(base+basis*local.p.xyz,local.p.w)
                list[j].n=F(basis*local.n.xyz,local.n.w)
            }
        }
    }
    struct Dial {
        let n,x,y,pivot,foot:V
        let fraction:Float
        init(_ f:AirShuttle,_ side:Float) {
            n=normalize(f.axis*0.44-f.nose*0.74-f.right*(0.503*side))
            x=normalize(cross(f.axis,n));y=normalize(cross(n,x))
            // Mount the two cases inside the curve of the windshield.
            pivot=f.world(V(side*0.458,1.172,-1.634))
            foot=f.world(V(side*0.471,0.696,-1.765))
            fraction=side<0 ? sat(f.base.y/50):f.thrust
        }
    }
    // Negative slack would put the case outside the windscreen.
    func glassMargin(_ point:V)->Float {
        let q=simd_transpose(orientation)*(point-base)
        let s=PodProfile.shape
        guard let j=s.indices.dropFirst().first(where:{s[$0].y>=q.y}) else {return -1}
        let a=s[j-1],b=s[j],k=sat((q.y-a.y)/(b.y-a.y))
        let width=a.width+(b.width-a.width)*k
        let reach=a.front+(b.front-a.front)*k
        let r=abs(q.x)/width
        return q.z-PodProfile.leading+reach*sqrt(max(0,1-r*r))
    }
    // Keep the central glazing unobstructed. Two small analogue gauges
    // with independent needles flank the forward passenger's line of sight.
    private func panel(_ m:Mesh) {
        let surround=rgb(0x192629),trim=rgb(0x917d54),casework=rgb(0x303935)
        let jade=rgb(0x80dfc1),amber=rgb(0xffbe71)
        for side:Float in [-1,1] {
            let d=Dial(self,side),n=d.n,x=d.x,y=d.y,pivot=d.pivot,foot=d.foot
            m.rod(foot,pivot,0.032,0.025,casework,7,8)
            m.rod(foot+axis*0.086,foot+axis*0.117,0.036,0.036,trim,63,10)
            m.rod(pivot-n*0.069,pivot-n*0.025,0.041,0.107,casework,7,32)
            m.rod(pivot-n*0.026,pivot+n*0.009,0.107,0.104,surround,7,36)
            m.rod(pivot+n*0.001,pivot+n*0.013,0.102,0.102,trim,63,36)
            m.rod(pivot+n*0.012,pivot+n*0.014,0.096,0.096,surround,7,36)
            let origin=pivot+n*0.016
            let color=side<0 ? jade:amber
            let fraction=d.fraction
            func mark(_ f:Float)->V {
                let a=(f-0.5)*4.59
                return x*sin(a)+y*cos(a)
            }
            for j in 0...20 {
                let long=j%4==0
                let ray=mark(Float(j)/20)
                m.block(origin+ray*(long ? 0.076:0.082),ray*(long ? 0.011:0.006),
                        normalize(cross(n,ray))*(long ? 0.0025:0.001),n*0.001,color,110)
            }
            let aim=mark(fraction)
            let width=cross(n,aim)*0.004
            let o=origin+n*0.005
            m.block(o+aim*0.026,aim*0.047,width,n*0.0015,rgb(0xff702b),110)
            m.rod(o-n*0.003,o+n*0.006,0.012,0.009,trim,63,12)
            // Rotor symbol or altimeter chevron.
            let q=origin-y*0.053
            if side<0 {
                for u:Float in [-1,1] {
                    m.rod(q+x*(u*0.016)-y*0.007,q+y*0.007,0.0026,0.0026,color,110,6)
                }
            } else {
                for j in 0..<3 {
                    let ray=mark(0.5+Float(j)*tau/(3*4.59))
                    m.rod(q+ray*0.005,q+ray*0.018,0.0043,0.0026,color,110,6)
                }
            }
        }
    }
}
