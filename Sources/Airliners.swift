import Foundation
import simd

// A visiting scheduled flight. Its frame is a pure function of the same
// stepping clock and civil clock used for replay, including sub-tick frames.
// Model axes are starboard, up, aft. Stations run from 0 at the nose to 1
// at the tail. The diorama compresses all dimensions by a common factor.
enum Airliners {
    enum Design:Int,CaseIterable {
        case propeller, fourJet, twinJet, blended
        var prop:Bool {self == .propeller}
        var future:Bool {self == .blended}
        var length:Float {
            switch self {
            case .propeller:return 4.90
            case .fourJet:return 10.24
            case .twinJet:return 8.42
            case .blended:return 8.06
            }
        }
        var span:Float {
            switch self {
            case .propeller:return 1.307
            case .fourJet:return 0.944
            case .twinJet:return 0.953
            case .blended:return 1.556
            }
        }
        var waist:Float {
            switch self {
            case .propeller:return 0.062
            case .fourJet:return 0.041
            case .twinJet:return 0.0526
            case .blended:return 0.144
            }
        }
        var period:Int {
            switch self {
            case .propeller:return 1740
            case .fourJet:return 1440
            case .twinJet:return 1320
            case .blended:return 1280
            }
        }
    }
    struct Flight {
        let design:Design
        let center,forward,right,top:V
        let phase,bank,roll,climb,yaw,flap:Float
        let spin,beacon,night:Float
        let shore:Bool
        var matrix:simd_float3x3 {simd_float3x3(columns:(right,top,-forward))}
        func world(_ local:V)->V {center+(matrix*local)*design.length}
    }

    static func design(_ w:World)->Design? {
        let age=w.horizons
        switch age.air {
        case .none:return nil
        case .propeller:return .propeller
        case .jet:return age.reached(.urban) ? .twinJet:.fourJet
        case .future:return .blended
        }
    }

    // One continuous circuit with a broad leg over the village and a
    // lower pass along the harbour. Inland villages use a shorter circuit.
    // Keep derivatives alongside position for bank, pitch and turn onset.
    // Separate the airliner and its two cameras from the quadrotor's
    // flight volume (45.6 ... 52.4 m, |z| <= 30) even when both circle
    // over the same part of the city. Only the far bay sees lower passes.
    static let separation:Float=19
    private static func arc(_ model:Design,_ a:Float,_ coast:Bool)->(V,V,V) {
        let sx,sz,alt,inland:Float
        switch model {
        case .propeller:(sx,sz,alt,inland)=(19.3,37,44.31,1.8)
        case .fourJet:(sx,sz,alt,inland)=(23.8,38.9,45.7,-0.6)
        case .twinJet:(sx,sz,alt,inland)=(25.2,40,45.35,2.3)
        case .blended:(sx,sz,alt,inland)=(27.6,42.6,46.1,-1.2)
        }
        let s=sin(a),c=cos(a),b=sin(2*a),d=cos(2*a)
        let reach=coast ? sz:sz*0.57
        let z=coast ? -31.71-reach*c : -reach*c
        let dz=reach*s,ddz=reach*c
        var skew=inland,offset:Float=0
        if coast {
            // Pick the two coefficients so the analytic curve goes
            // over each of the ferry piers on successive passes.
            let a=(38.1-31.71)/reach
            let b=(46.43-31.71)/reach
            let v=sqrt(1-a*a),u = -sqrt(1-b*b)
            skew=(16-2*sx*(a*v-b*u))/(v-u)
            offset=5-(2*sx*a+skew)*v
        }
        let x=sx*b+skew*s+offset
        // Descend over the open bay. The smoothed negative part is
        // essentially flat on the town side of the ferry quay.
        let h=z+33
        let t=sqrt(h*h+27.04)
        let y=alt+separation+0.192*(h-t)+0.66*b
        let gradient=0.192*(1-h/t)
        let curve = -0.192*27.04/(t*t*t)
        let p=V(x,y,z)
        let v=V(2*sx*d+skew*c,gradient*dz+1.32*d,dz)
        let dv=V(-4*sx*b-skew*s,curve*dz*dz+gradient*ddz-2.64*b,ddz)
        return (p,v,dv)
    }
    private static func posture(_ model:Design,_ phase:Float,_ coast:Bool)->(V,V,V,V,Float) {
        let (p,v,acc)=arc(model,phase,coast)
        let line=normalize(v)
        let right=normalize(cross(line,up))
        let normal=cross(right,line)
        let roll=0.416*tanh(0.43*dot(acc,right)/length(v))
        let level=normal*cos(roll)+right*sin(roll)
        let wing=right*cos(roll)-normal*sin(roll)
        // The nose points a little above the flight path.
        let angle:Float=model.prop ? 0.052:0.032
        let f=line*cos(angle)+level*sin(angle)
        return (p,f,wing,cross(wing,f),roll)
    }
    static func flight(_ w:World,_ fraction:Float=1)->Flight? {
        guard let model=design(w),let clock=w.season else {return nil}
        let sub=Double(fraction.isFinite ? sat(fraction)-1:0)
        // Do all reductions as integers before converting to floating point.
        // The body clock bounds the motion even at a week per second. The
        // slow calendar phase keeps a particular village's route changing.
        let body=Double(w.tick % model.period)+sub
        let civil=Double(clock.elapsed % Season.year)+Double(clock.span)*sub
        let seed=Double(w.setting.seed % 53)/53
        let turns=body/Double(model.period)+civil/Double(Season.year)+seed
        let a=Float((turns-floor(turns))*Double.pi*2)
        let coast=w.setting.coastline
        let (p,f,r,n,bank)=posture(model,a,coast)
        let before=posture(model,a-0.037,coast)
        let after=posture(model,a+0.037,coast)
        let roll=max(-0.163,min(0.163,(after.4-before.4)*2.9))
        // Positive pitch demand raises the trailing edge of the
        // elevator. The slight nose-up trim remains in level flight.
        let climb=(after.1.y-before.1.y)*1.76+0.026
        let turn=bank*0.184+roll*0.24
        let flap=smooth(0.53,0.96,cos(a))*(model.prop ? 0.146:0.078)
        let rotor=Double(w.tick % 600)+sub
        let speed:Double=model.prop ? 49:model.future ? 21:17
        let spin=Float((rotor*speed/600).truncatingRemainder(dividingBy:1))*tau
        let flash=Float((Double(w.tick % 17)+sub)/17)*tau
        let light=pow(max(0,cos(flash)),8)
        let night=smooth(-0.56,0.60,abs(w.hour-12)-w.daylight*0.5)
        return Flight(design:model,center:p,forward:f,right:r,top:n,phase:a,bank:bank,
                      roll:roll,climb:climb,yaw:turn,flap:flap,spin:spin,beacon:light,
                      night:night,shore:coast)
    }

    static func camera(in w:World,close:Bool=true,fraction:Float=1)->Camera? {
        guard let f=flight(w,fraction) else {return nil}
        let len=f.design.length
        // Keep the horizon level. A roll belongs to the aircraft alone.
        let side=normalize(cross(f.forward,up))
        let ahead=cross(up,side)
        let open=1-smooth(31,44,f.center.y-separation)
        let rise=asin(f.forward.y)
        let turn=asin(f.right.y)
        // The upper intakes of the flying wing are best seen from above,
        // the underslung engines of the jets from just below the wing.
        let azimuth,head,near,far:Float
        let offset:Float
        switch f.design {
        case .propeller:
            (azimuth,head,near,far)=(-0.626, 0.058,1.106,1.688)
            offset=close ? 0.105:0.045
        case .fourJet:
            (azimuth,head,near,far)=(-0.677,-0.032,0.914,1.464)
            offset=close ? 0.047:-0.041
        case .twinJet:
            (azimuth,head,near,far)=(-0.623,-0.019,0.938,1.464)
            offset=close ? 0.039:-0.041
        case .blended:
            (azimuth,head,near,far)=(-0.675, 0.305,1.299,2.014)
            offset=close ? 0.215:-0.073
        }
        // Look more directly over the tail at the two crossings so the
        // town, piers and navigation channel lie below the flight path.
        let crossing=smooth(0.23,0.956,abs(sin(f.phase)))
        let distant:Float=0.716+0.158*open+0.073*crossing
        let tilt:Float=close ? head+0.63*rise-0.493*turn+0.062*cos(f.phase):distant
        let yaw:Float=close ? azimuth+0.118*sin(f.phase+0.221):2.479+0.171*crossing
        let ray=ahead*cos(yaw)+side*sin(yaw)
        let radius=close ? near:far
        // Centre the apparent span, including the near wingtip. These
        // offsets keep both lenses within a 4:3 frame throughout the turn.
        let bias=cross(up,ray)*offset
        let aim=f.center+(f.forward*(close ? 0.061:0.045)+up*0.016+bias)*len
        return Camera(center:aim,yaw:atan2(ray.x,ray.z),pitch:tilt,radius:radius*len)
    }

    #if MOBILE
    // Shared immutable vertices for portrait framing and its fit check.
    static func silhouette(_ design:Design,level:Int=0)->[Vertex] { library(design,level).points }
    #endif

    static func draw(_ m:Mesh,_ w:World,_ camera:Camera,_ fraction:Float=1) {
        guard let f=flight(w,fraction) else {return}
        let range=distance(camera.eye,f.center)/f.design.length
        let level=range<2.8 ? 2:range<8.6 ? 1:0
        let airframe=library(f.design,level)
        airframe.append(m,f)
        if range<40 {
            wake(m,w,camera,f,airframe.nozzles,level)
            scatter(m,camera,f,airframe.lights,level)
        }
    }
}

private extension Airliners {
    enum Motion {
        case rotor(Float), aileron(Float), flap, elevator, rudder, elevon(Float)
        func angle(_ f:Flight)->Float {
            switch self {
            case .rotor(let offset):return f.spin+offset
            case .aileron(let sign):return -f.roll*sign
            case .flap:return f.flap
            case .elevator:return -f.climb
            case .rudder:return f.yaw
            case .elevon(let sign):return -f.climb-sign*f.roll
            }
        }
    }
    struct Hinge {
        let range:Range<Int>
        let point,axis:V
        let motion:Motion
    }

    // Draw a soft falloff only after dark. It passes the scene depth test,
    // so a far wing light cannot shine through the fuselage.
    struct Signal {
        let center:V
        let color:V
        let size:Float
        let blink:Bool
    }
    static func scatter(_ m:Mesh,_ camera:Camera,_ f:Flight,_ lights:[Signal],_ level:Int) {
        guard f.night>0.018,let g=m.gauze else {return}
        let axis=normalize(camera.eye-camera.center)
        let across=cross(up,axis)
        guard length_squared(across)>0.0001 else {return}
        let side=normalize(across)
        let vertical=cross(axis,side)
        let count=level==0 ? 7:12
        let angles=(0..<count).map {j -> V in
            let a=tau*Float(j)/Float(count)
            return side*cos(a)+vertical*sin(a)
        }
        for signal in lights {
            let gain=signal.blink ? f.beacon:0.64
            if gain<0.04 {continue}
            let size=signal.size*f.design.length
            let p=f.world(signal.center)
            let pigment=normalize(signal.color*V(1,0.75,0.49))*2.96
            let density=f.night*(0.018+0.103*gain)
            let center=g.start
            g.v.append(Vertex(p:F(p,0),n:F(axis,98),c:F(pigment,density)))
            for d in angles {
                let v=p+d*(size*(3.3+gain*1.9))
                g.v.append(Vertex(p:F(v,0.578),n:F(axis,98),c:F(pigment,0)))
            }
            for j in 0..<count {
                g.i.append(contentsOf:[center,center+1+UInt32(j),center+1+UInt32((j+1)%count)])
            }
        }
    }

    // Immutable model space buffers. A flap or fan has one pivot and one
    // axis. No accumulated matrix state survives the simulation tick.
    struct Shape {
        let points:[Vertex]
        let indices:[UInt32]
        let hinges:[Hinge]
        let nozzles:[V]
        let lights:[Signal]
        func append(_ m:Mesh,_ f:Flight) {
            let start=m.start, k=m.v.count
            m.v.append(contentsOf:points)
            m.i.reserveCapacity(m.i.count+indices.count)
            for id in indices {m.i.append(start+id)}
            let basis=f.matrix,scale=f.design.length
            m.v.withUnsafeMutableBufferPointer { v in
                for hinge in hinges {
                    let angle=hinge.motion.angle(f)
                    let turn=simd_float3x3(simd_quatf(angle:angle,axis:hinge.axis))
                    let shift=hinge.point-turn*hinge.point
                    for j in hinge.range {
                        let i=k+j
                        let a=v[i]
                        v[i].p=F(turn*a.p.xyz+shift,0)
                        v[i].n=F(turn*a.n.xyz,a.n.w)
                    }
                }
                for j in k..<(k+points.count) {
                    let a=v[j]
                    var kind=a.n.w
                    let p=f.center+basis*(a.p.xyz*scale)
                    if kind == window {
                        let glow=f.night*a.c.w
                        kind=glow>0.12 ? 6:28
                        let glass=V(0.034,0.086,0.122)
                        let amber=V(0.623,0.596,0.474)
                        v[j].c=F(glass+(amber-glass)*glow,1)
                    } else if kind == strobe {
                        kind=6
                        // Material 6 emits warmer light after dark. Limit
                        // highlights before the full-screen bloom pass.
                        let lit=V(0.293,0.339,0.589)*(0.15+0.96*f.beacon)
                        let sun=V(repeating:0.49+1.14*f.beacon)
                        v[j].c=F(a.c.xyz*(sun+(lit-sun)*f.night),1)
                    } else if kind == lamp {
                        kind=6
                        let sun=V(repeating:0.91)
                        let lit=V(0.273,0.440,0.656)
                        v[j].c=F(a.c.xyz*(sun+(lit-sun)*f.night),1)
                    }
                    v[j].p=F(p,0)
                    v[j].n=F(basis*a.n.xyz,kind)
                }
            }
        }
    }
    static let lamp:Float = -11, strobe:Float = -12, window:Float = -13
    static let lacquer:Float=145, metal:Float=146, trim:Float=154, glass:Float=28
    // Swift's lazy statics let a village load only the geometry it reaches.
    private enum Fleet {
        static let prop0=Builder(.propeller,0).assemble()
        static let prop1=Builder(.propeller,1).assemble()
        static let prop2=Builder(.propeller,2).assemble()
        static let four0=Builder(.fourJet,0).assemble()
        static let four1=Builder(.fourJet,1).assemble()
        static let four2=Builder(.fourJet,2).assemble()
        static let twin0=Builder(.twinJet,0).assemble()
        static let twin1=Builder(.twinJet,1).assemble()
        static let twin2=Builder(.twinJet,2).assemble()
        static let future0=Builder(.blended,0).assemble()
        static let future1=Builder(.blended,1).assemble()
        static let future2=Builder(.blended,2).assemble()
    }
    static func library(_ design:Design,_ level:Int)->Shape {
        switch design {
        case .propeller:return level==2 ? Fleet.prop2:level==1 ? Fleet.prop1:Fleet.prop0
        case .fourJet:return level==2 ? Fleet.four2:level==1 ? Fleet.four1:Fleet.four0
        case .twinJet:return level==2 ? Fleet.twin2:level==1 ? Fleet.twin1:Fleet.twin0
        case .blended:return level==2 ? Fleet.future2:level==1 ? Fleet.future1:Fleet.future0
        }
    }
}


private extension Airliners {
    // Pressure condensation is brief on a propeller craft. A longer
    // jet trail is favoured by cool, moist air. These are visual proxies
    // on the diorama, not an upper-atmosphere weather calculation.
    static func wake(_ m:Mesh,_ w:World,_ camera:Camera,_ f:Flight,_ nozzles:[V],_ lod:Int) {
        guard !nozzles.isEmpty else {return}
        let humid=sat(0.27+0.005*w.precipitation)
        let cold=smooth(32,-3,w.temperature)
        let strength:Float=0.33+0.27*humid+0.38*cold
        let fade=(1-0.72*f.night)*(w.rain ? 0.37:1)*strength
        let short=f.design.prop || f.design.future
        let lengthInBodies=short ? 0.54+humid*0.41:1.24+strength*2.37
        let reference=length(arc(f.design,f.phase,f.shore).1)
        let history=lengthInBodies*f.design.length/max(12,reference)
        let count=lod==0 ? 20:44
        let g=m.gauze ?? Mesh()
        m.gauze=g
        let frames=(0...count).map {j in
            posture(f.design,f.phase-history*Float(j)/Float(count),f.shore)
        }
        let spread=f.design.length*(short ? 0.014 as Float:0.032)
        for (nozzleIndex,origin) in nozzles.enumerated() {
            let seed=Float(nozzleIndex)*8.13
            let sign:Float=origin.x<0 ? -1:1
            let first=g.start
            for j in 0...count {
                let s=Float(j)/Float(count)
                let (p,d,r,n,_)=frames[j]
                let left=cross(d,camera.eye-p)
                let axis=length_squared(left)>0.00001 ? normalize(left):up
                let angle=seed+f.phase*15.0-s*29
                let sway=sin(angle)*0.52+sin(angle*2.07)*0.16
                let center=p+(r*origin.x+n*origin.y-d*origin.z)*f.design.length
                let drift=(r*(sway+sign*1.6)-up*(1.7+sway))*spread*s
                let trail=center+drift
                let width=spread*(0.17+s*1.46)*(0.97+0.19*sway)
                let start=smooth(0,0.145,s)
                let end=1-smooth(0.24,1,s)
                let density=fade*start*end*(0.116+0.029*sway)*(short ? 0.67:1)
                // The existing translucent pass accepts a transverse
                // coordinate and a half width in the two scalar channels.
                for edge:Float in [-1,1] {
                    g.v.append(Vertex(p:F(trail+axis*(edge*width),edge*0.87),
                                      n:F(d,98),c:F(1.16,1.19,1.24,density)))
                }
                if j>0 {
                    let k=first+UInt32(2*j)
                    g.face(k-2,k-1,k+1,k)
                }
            }
        }
    }
}


private extension Airliners {
    final class Builder {
        let model:Design, level:Int
        let m=Mesh()
        var hinges=[Hinge](),nozzles=[V](),lights=[Signal]()
        let pearl=rgb(0xece9dd),steel=rgb(0x9ba9ae),edge=rgb(0xd6dfdf)
        let carbon=rgb(0x18252a),rubber=rgb(0x253034),ink=rgb(0x0d3440)
        let blue,gold,accent:V
        var close:Bool {level==2}
        var mid:Bool {level>0}
        var future:Bool {model.future}
        var prop:Bool {model.prop}
        var radius:Float {model.waist}
        var vertical:Float {future ? 0.065:radius*1.034}
        var half:Float {model.span*0.5}

        init(_ craft:Design,_ quality:Int) {
            model=craft
            level=quality
            switch craft {
            case .propeller:(blue,gold,accent)=(rgb(0x0d5e58),rgb(0xffbf65),rgb(0xc95f32))
            case .fourJet:(blue,gold,accent)=(rgb(0x1b4266),rgb(0xffb75a),rgb(0xbb3929))
            case .twinJet:(blue,gold,accent)=(rgb(0x0b4653),rgb(0xf0b74f),rgb(0x1a9e99))
            case .blended:(blue,gold,accent)=(rgb(0x1b345c),rgb(0x90eddb),rgb(0x397e9a))
            }
        }
        func assemble()->Shape {
            fuselage()
            for side:Float in [-1,1] {
                if mid {portholes(side)}
                canopy(side)
                wing(side)
                if !future {tailplane(side)}
                motors(side)
            }
            if future {
                fin(-1)
                fin(1)
            } else {fin(0)}
            signals()
            return Shape(points:m.v,indices:m.i,hinges:hinges,nozzles:nozzles,lights:lights)
        }
        func move(_ first:Int,_ a:V,_ b:V,_ motion:Motion) {
            guard first<m.v.count else {return}
            hinges.append(Hinge(range:first..<m.v.count,point:a,axis:normalize(b-a),motion:motion))
        }
        func line(_ a:V,_ b:V,_ r:Float,_ c:V,_ material:Float=0) {
            if distance_squared(a,b)>0.0000000001 {m.rod(a,b,r,r,c,material,close ? 6:4)}
        }
        func bead(_ p:V,_ size:V,_ color:V,_ material:Float=0) {
            m.oval(p,size,color,material,close ? 9:6)
        }
        func steps(_ n:Int,_ a:Float=0,_ b:Float=1)->[Float] {
            (0...n).map { j in a+(b-a)*Float(j)/Float(n) }
        }
        func orient(_ v:V,_ fallback:V)->V {
            guard length_squared(v)>1.0e-24 else {return fallback}
            return (dot(v,fallback)<0 ? -1:1)*normalize(v)
        }
        // Handy for a narrow strip of paint or foil with a curved host.
        func strip(_ u:[Float],_ low:(Float)->V,_ high:(Float)->V,
                   _ normal:V,_ color:V,_ material:Float=0) {
            let k=m.start
            for (j,t) in u.enumerated() {
                let a=low(t),b=high(t)
                let before=u[max(0,j-1)],after=u[min(j+1,u.count-1)]
                let n=orient(cross(low(after)-low(before),b-a),normal)
                m.add(a,n,color,material);m.add(b,n,color,material)
                if j>0 {
                    let i=k+UInt32(2*j)
                    m.face(i-2,i-1,i+1,i)
                }
            }
        }
    }
}


private extension Airliners.Builder {
    var nose:Float {future ? 0.269:prop ? 0.154:0.137}
    var shoulder:Float {future ? 0.513:prop ? 0.591:0.696}
    func crossSection(_ station:Float)->(Float,Float) {
        let x=sat(station)
        if x<nose {
            let u=1-x/nose
            let arc=sqrt(max(0,1-u*u))
            return (arc,-vertical*0.238*u*u)
        }
        let tail=sat((x-shoulder)/(1-shoulder))
        let r=1-tail*tail*(1.276-0.314*tail)
        return (r,tail*tail*vertical*(future ? 0.54:0.91))
    }
    func shell(_ station:Float,_ a:Float,_ side:Float,_ extra:Float=0)->V {
        let (r,y)=crossSection(station)
        let x=side*sin(a)*(radius*r+extra)
        return V(x,y+cos(a)*(vertical*r+extra),station-0.5)
    }
    func surface(_ station:Float,_ height:Float,_ side:Float,_ extra:Float=0)->V {
        shell(station,acos(max(-1,min(1,height))),side,extra)
    }
    func fuselage() {
        let count=close ? 14:mid ? 8:4
        var stations=steps(count,0,Float.pi/2).map{nose*(1-cos($0))}
        stations.append(contentsOf:steps(close ? 16:mid ? 5:1,nose,shoulder).dropFirst())
        stations.append(contentsOf:steps(count,shoulder,1).dropFirst())
        let silver=prop || model == .fourJet
        let body=future ? rgb(0xdbe6ed):rgb(0xe3dfd2)
        let bands:[(Float,Float,V,Float,Int)]=[
            (1,0.340,body,Airliners.lacquer,count),
            (0.340,0.297,gold,Airliners.lacquer,1),
            (0.297,-0.054,blue,Airliners.lacquer,max(count/4,1)),
            (-0.054,-0.087,accent,Airliners.lacquer,1),
            (-0.087,-0.514,silver ? rgb(0xb3c0c7):body,silver ? Airliners.trim:Airliners.lacquer,max(2,count/3)),
            (-0.514,-1,silver ? steel*0.89:blue,silver ? Airliners.trim:Airliners.lacquer,count)]
        for sign:Float in [-1,1] {
            for (a,b,col,material,n) in bands {
                let angles=steps(n,acos(a),acos(b))
                let start=m.start
                for (j,s) in stations.enumerated() {
                    let paint=smooth(nose*0.40,nose*0.88,s)
                    let overlap=smooth(0.198,0.357,s)*(1-smooth(0.508,0.651,s))
                    let panels:Float=close ? 0.991+0.009*sin(4.279*Float(j)):1
                    for (h,t) in angles.enumerated() {
                        let p=shell(s,t,sign)
                        let tangent=V(sign*cos(t)*radius,-sin(t)*vertical,0)
                        let line=shell(s+0.0008,t,sign)-shell(s-0.0008,t,sign)
                        let normal=orient(cross(tangent,line),V(sign*sin(t),cos(t),0))
                        let root=smooth(-0.95,-0.65,cos(t))*(1-smooth(-0.47,0.13,cos(t)))
                        let shade=panels*(1-overlap*root*0.327)
                        let paintColor=(body+(col-body)*paint)*shade
                        m.add(p,j==0 ? -south:normal,paintColor,material)
                        if j>0 && h>0 {
                            let i=start+UInt32(j*(n+1)+h)
                            let previous=i-UInt32(n+1)
                            if j==1 {m.i.append(contentsOf:[previous,i,i-1])}
                            else {m.face(previous-1,previous,i,i-1)}
                        }
                    }
                }
            }
            if close {
                let angles=steps(36,0,Float.pi)
                for x in [nose*0.153,0.836,0.955] {
                    strip(angles,{self.shell(x,$0,sign,0.00013)},
                         {self.shell(x+0.00065,$0,sign,0.00013)},east*sign,steel,Airliners.trim)
                }
                let panel=steps(12,0.051,1.23)
                let masts:[Float]=future ? []:[0.218,0.352,0.558,0.715]
                for station in masts {
                    strip(panel,{self.shell(station,$0,sign,0.00013)},
                          {self.shell(station+0.00047,$0,sign,0.00013)},up,steel*1.17,Airliners.trim)
                }
                let rail=steps(12,0.154,0.744)
                strip(rail,{self.surface($0,-0.385,sign,0.00016)},
                     {self.surface($0,-0.401,sign,0.00016)},east*sign,edge,Airliners.metal)
            }
        }
        let tail=V(0,crossSection(1).1,0.498)
        m.rod(tail,tail+south*0.004,0.0042,0.0037,steel,Airliners.metal,12)
        m.rod(tail+south*0.003,tail+south*0.0043,0.00285,0.00285,carbon,0,12)
        if mid {
            let top=shell(0.362,0,1)
            m.rod(top,top+up*0.012+south*0.004,0.0026,0.0009,edge,Airliners.trim,6)
            if !prop {
                let p=shell(0.652,0,1)
                bead(p,V(0.0112,0.00467,0.024),pearl,Airliners.lacquer)
            }
        }
    }
}


private extension Airliners.Builder {
    func canopy(_ side:Float) {
        func point(_ u:Float,_ v:Float,_ lift:Float)->V {
            let azimuth=0.023+u*(1.348-0.206*v)
            let station=nose*(0.184+0.161*v+0.445*u*u-0.089*u*v)
            return shell(station,azimuth,side,lift)
        }
        let dark=rgb(0x0b1726)
        let panels:[Float]=[0,0.452,0.742,1]
        let dir=normalize(east*side-south+up*0.6)
        for j in 0..<3 {
            let u=panels[j],end=panels[j+1]
            let span=steps(close ? 10:4,u,end)
            let rise=steps(close ? 6:3)
            for k in 1..<rise.count {
                let y=rise[k-1],z=rise[k]
                let color=(j==0 ? dark:rgb(0x172d38))*(0.678+0.923*y)
                strip(span,{point($0,y,0.00083)},{point($0,z,0.00083)},dir,color,Airliners.glass)
            }
            if mid {
                let top=steps(close ? 8:4)
                for s in [u,end] {
                    strip(top,{point(s-0.017,$0,0.00101)},{point(s+0.017,$0,0.00101)},dir,rubber)
                    strip(top,{point(s-0.007,$0,0.00112)},{point(s+0.007,$0,0.00112)},dir,pearl,Airliners.trim)
                }
                for s:Float in [0,1] {
                    strip(span,{point($0,s-0.057,0.00103)},{point($0,s+0.057,0.00103)},dir,rubber)
                    strip(span,{point($0,s-0.016,0.00116)},{point($0,s+0.016,0.00116)},dir,steel,Airliners.metal)
                }
                if j==0 && close {
                    let sweep=steps(6,0.074,0.381)
                    strip(sweep,{point($0,0.10+$0*0.32,0.00132)},
                         {point($0,0.124+$0*0.32,0.00132)},dir,rubber)
                }
            }
        }
    }

    func portholes(_ side:Float) {
        let number:Int
        switch model {
        case .propeller:number=10
        case .fourJet:number=30
        case .twinJet:number=25
        case .blended:number=16
        }
        let first:Float=future ? 0.244:0.215
        let last:Float=future ? 0.568:prop ? 0.666:0.731
        let spacing=(last-first)/Float(number-1)
        let forward=first-spacing*1.55
        let rear=last+spacing*1.71
        let normal=east*side
        let angles=steps(close ? 16:8,0,tau)
        func pane(_ x:Float,_ width:Float,_ high:Float,_ amber:Float) {
            let height:Float=future ? 0.887:0.124
            func rim(_ t:Float,_ r:Float,_ z:Float)->V {
                let dx=sin(t),dy=cos(t)
                let shape=1+0.34*dx*dx*dy*dy
                return surface(x+width*r*dx*shape,height+high*r*dy*shape,side,z)
            }
            if close {
                strip(angles,{rim($0,1.165,0.00029)},{rim($0,1.02,0.00065)},normal,edge,Airliners.metal)
            }
            let p=surface(x,height,side,future ? 0.00116:0.00046)
            let start=m.start
            m.add(p,future ? normalize(normal*0.28+up):normal,ink,Airliners.window,0,amber)
            for (j,t) in angles.enumerated() {
                let q=rim(t,1,0.00043)
                let outside=normalize(normal*(future ? 0.28:1)+up*(height+cos(t)*high))
                m.add(q,outside,ink,Airliners.window,0,amber)
                if j>0 {m.i.append(contentsOf:[start,start+UInt32(j),start+UInt32(j+1)])}
            }
        }
        if future {
            let samples=steps(close ? 24:12,first-0.022,last+0.033)
            for h:Float in [0.817,0.948] {
                strip(samples,{self.surface($0,h,side,0.00076)},
                      {self.surface($0,h+0.015,side,0.00076)},up,blue,Airliners.lacquer)
            }
        }
        for k in 0..<number {
            let u=first+spacing*Float(k)
            if !prop && !future && (k==number/2 || k==number/2+1) {continue}
            let bright:Float=(k*7+Int(side+1))%11<2 ? 0.07:0.73+0.23*cos(Float(k)*2.72)
            pane(u,spacing*(future ? 0.349:prop ? 0.185:0.205),future ? 0.045:prop ? 0.131:0.114,bright)
        }
        if future {return}
        let h:Float=prop ? 0.68:0.56
        let width:Float=prop ? 0.018:0.0111
        let doors=prop ? [forward,rear]:[forward,(first+last)*0.5+spacing*0.41,rear]
        for z in doors {
            let centre:Float = -0.016
            let gasket:Float=prop ? 0.00089:0.00064
            let fillet=width*0.29
            func corner(_ a:Float,_ signX:Float,_ signY:Float,_ offset:Float,_ lift:Float)->V {
                let r=fillet+offset
                let station=z+signX*(width-fillet)+r*cos(a)
                let height=centre+signY*(h-fillet/vertical)+r*sin(a)/vertical
                return surface(station,height,side,lift)
            }
            let rise=steps(close ? 13:6,-1,1)
            for s:Float in [-1,1] {
                strip(rise,{self.surface(z+s*width-gasket,centre+$0*(h-fillet/self.vertical),side,0.00074)},
                           {self.surface(z+s*width+gasket,centre+$0*(h-fillet/self.vertical),side,0.00074)},
                           normal,rubber)
                strip(rise,{self.surface(z+$0*(width-fillet),centre+s*h-gasket/self.vertical,side,0.00074)},
                           {self.surface(z+$0*(width-fillet),centre+s*h+gasket/self.vertical,side,0.00074)},
                           normal,rubber)
            }
            for k in 0..<4 {
                let x:Float=k==1 || k==2 ? -1:1
                let y:Float=k>=2 ? -1:1
                let sweep=steps(close ? 5:2,Float(k)*tau/4,Float(k+1)*tau/4)
                strip(sweep,{corner($0,x,y,-gasket,0.00074)},
                            {corner($0,x,y,gasket,0.00074)},normal,rubber)
            }
            if close {
                pane(z,width*0.254,0.086,0.62)
                let p=surface(z-0.001,-0.12,side,0.00093)
                bead(p,V(0.0006,0.0021,0.0045),steel,Airliners.trim)
                line(p-south*0.003,p+south*0.003,0.00084,edge,Airliners.metal)
                let s=steps(5,z-width*0.48,z+width*0.48)
                strip(s,{self.surface($0,-0.217,side,0.00048)},
                        {self.surface($0,-0.245,side,0.00048)},normal,accent)
            }
        }
        guard close else {return}
        // A small painted sunrise and two terraces ahead of the main door.
        let badge=prop ? forward-0.031:forward-0.032
        let r:Float=prop ? 0.0074:0.0096
        let circle=steps(21,0,tau)
        let a=m.start
        let centre:Float=prop ? 0.063:0.123
        m.add(surface(badge,centre,side,0.00074),normal,gold,Airliners.lacquer)
        for (k,t) in circle.enumerated() {
            m.add(surface(badge+r*cos(t),centre+r*sin(t)/vertical,side,0.00074),normal,gold,Airliners.lacquer)
            if k>0 {m.i.append(contentsOf:[a,a+UInt32(k),a+UInt32(k+1)])}
        }
        let swale=steps(13,-1.33,1.33)
        for j in 0..<2 {
            func stroke(_ u:Float,_ d:Float)->V {
                let h=r*(0.074*cos(4*u)+0.187*sin(2.5*u)-0.157-Float(j)*0.36+d)
                return surface(badge+u*r,centre+h/vertical,side,0.00094)
            }
            strip(swale,{stroke($0,0)},{stroke($0,0.213)},normal,j==0 ? pearl:accent,Airliners.trim)
        }
    }
}


private extension Airliners.Builder {
    enum Foil {case wing,tail,fin}
    struct Section {
        let start:V
        let chord:Float
        let thickness:Float
        let normal:V
        let camber:Float
        func point(_ fraction:Float,_ face:Float,_ lift:Float=0)->V {
            let x=sat(fraction)
            // Closed trailing edge. Use a rounded nose and an
            // asymmetric mean line on the lifting surface only.
            let h=0.2969*sqrt(x)-x*(0.126+x*(0.3516-x*(0.2843-0.1036*x)))
            let depth=5*thickness*h*face+4*x*(1-x)*camber
            return start+south*(chord*x)+normal*(depth*chord+lift*face)
        }
    }
    func section(_ plane:Foil,_ side:Float,_ u:Float)->Section {
        switch plane {
        case .wing:
            let root,tip,sweep,lead,rise,origin:Float
            switch model {
            case .propeller:(root,tip,sweep,lead,rise,origin)=(0.232,0.075,0.083,0.260,0.066,-0.022)
            case .fourJet:(root,tip,sweep,lead,rise,origin)=(0.210,0.048,0.286,0.304,0.046,-0.027)
            case .twinJet:(root,tip,sweep,lead,rise,origin)=(0.210,0.040,0.245,0.311,0.047,-0.032)
            case .blended:(root,tip,sweep,lead,rise,origin)=(0.742,0.051,0.595,0.082,0.074,-0.009)
            }
            let winglet=model == .twinJet || future
            let bend=winglet ? sat((u-0.890)/0.110):0
            let tipRise=winglet ? 0.066 as Float:0
            let factor=u*(1.19-0.19*u)
            let flex=winglet ? sat((u-0.5)*2):0
            let q=side*half*(u+0.032*(flex*flex-bend*bend))
            let z=lead+sweep*u+0.027*bend*bend
            let y=origin+rise*(0.76*u+0.24*u*u)+tipRise*bend*bend
            let normal=normalize(V(-side*(rise*(0.76+0.48*u)+2*tipRise*bend/0.110),
                                   half*(1+0.128*flex-0.064*bend/0.110),0))
            let chord=root+(tip-root)*factor
            return Section(start:V(q,y,z-0.5),chord:chord,thickness:0.137-0.060*u,
                           normal:normal,camber:0.012)
        case .tail:
            let z:Float=prop ? 0.736:0.769
            let length:Float=prop ? 0.235:0.179
            let y=vertical*0.23+u*(prop ? 0.012:0.029)
            let x=length*u*side
            return Section(start:V(x,y,z+0.112*u-0.5),chord:0.131-0.083*u,
                           thickness:0.086,normal:normalize(V(-side*0.097,1,0)),camber:0)
        case .fin:
            let z:Float=future ? 0.572:prop ? 0.678:0.692
            let y0:Float=future ? 0.023:vertical*0.31
            let height:Float=future ? 0.119:prop ? 0.204:0.176
            let offset=side*(0.251+0.047*u)
            let chord=future ? 0.218-0.146*u:0.266-0.190*u
            let sweep=future ? 0.148 as Float:0.179
            return Section(start:V(offset,y0+height*u,z+sweep*u-0.5),chord:chord,
                           thickness:0.084,normal:normalize(V(1,-side*0.38,0)),camber:0)
        }
    }
    func skin(_ plane:Foil,_ side:Float,_ a:Float,_ b:Float,_ rows:Int,
              _ chord:[Float],_ c:V,_ material:Float) {
        let samples=steps(rows,a,b)
        for sign:Float in [-1,1] {
            let base=m.start
            for (j,u) in samples.enumerated() {
                let profile=section(plane,side,u)
                let prev=section(plane,side,max(0,u-0.0004))
                let next=section(plane,side,min(1,u+0.0004))
                for (h,t) in chord.enumerated() {
                    let out=next.point(t,sign)-prev.point(t,sign)
                    let back=profile.point(t+0.0004,sign)-profile.point(t-0.0004,sign)
                    var normal=orient(cross(out,back),profile.normal*sign)
                    if t==0 {normal = -south}
                    let p=profile.point(t,sign)
                    let shoulder:Float=plane == .wing ? 0.776+0.224*smooth(0.041,0.24,u):1
                    let rib:Float=close && plane == .wing ? 0.986+0.014*cos(1.198*Float(h)):1
                    m.add(p,normal,c*(shoulder*rib),material)
                    if j>0 && h>0 {
                        let i=base+UInt32(j*chord.count+h)
                        let q=i-UInt32(chord.count)
                        m.face(q-1,i-1,i,q)
                    }
                }
            }
        }
    }


    func surfacePanel(_ plane:Foil,_ side:Float,_ a:Float,_ b:Float,_ rows:Int,_ tint:V,
                      _ control:Airliners.Motion?=nil) {
        let fin=plane == .fin
        let hinge:Float=fin ? 0.718:0.748
        let polished=mid && !fin
        if polished {
            let leading:[Float]=close ? [0,0.003,0.011,0.025,0.051]:[0,0.012,0.051]
            skin(plane,side,a,b,rows,leading,steel,Airliners.metal)
        }
        let chord:[Float]=close ? [polished ? 0.051:0,0.083,0.12,0.18,0.27,0.40,0.53,0.644,hinge]:
            [polished ? 0.051:0,0.21,0.44,hinge]
        skin(plane,side,a,b,rows,chord,tint,Airliners.lacquer)
        let low=section(plane,side,a)
        let high=section(plane,side,b)
        let axis=fin ? up:east
        if b==1 {
            let cap=steps(close ? 18:6)
            strip(cap,{high.point($0,-1)},{high.point($0,1)},fin ? axis:axis*side,accent,Airliners.trim)
        }
        let moving=m.v.count
        let aft:[Float]=close ? [hinge,0.807,0.878,0.946,1]:[hinge,1]
        skin(plane,side,a,b,rows,aft,fin ? blue:tint*0.905,Airliners.lacquer)
        let samples=steps(rows,a,b)
        if mid {
            for face:Float in [-1,1] {
                strip(samples,{self.section(plane,side,$0).point(hinge,face,0.00027)},
                      {self.section(plane,side,$0).point(hinge+0.007,face,0.00023)},
                      low.normal*face,ink,Airliners.trim)
            }
        }
        if let control {
            strip(samples,{self.section(plane,side,$0).point(hinge,-1)},
                  {self.section(plane,side,$0).point(hinge,1)},-south,carbon,0)
            let p=low.point(hinge,0),q=high.point(hinge,0)
            move(moving,p,dot(q-p,axis)>0 ? q:2*p-q,control)
        }
    }
    func wing(_ side:Float) {
        let color=prop ? rgb(0xadbcc3):future ? rgb(0xcfdae1):rgb(0xc7d2d2)
        let n=close ? 4:2
        surfacePanel(.wing,side,0,0.21,n,color)
        surfacePanel(.wing,side,0.21,0.595,n,color,future ? .elevon(side):.flap)
        surfacePanel(.wing,side,0.595,0.874,n,color,future ? .elevon(side):.aileron(side))
        surfacePanel(.wing,side,0.874,0.904,2,gold)
        surfacePanel(.wing,side,0.904,1,close ? 11:4,blue)
        if close {
            for u:Float in [0.256,0.381,0.524,0.746] {
                let profile=section(.wing,side,u)
                let p=profile.point(0.729,-1,0.0011)
                let size=profile.chord
                bead(p,V(0.026,0.031,0.142)*size,steel,Airliners.trim)
                if u<0.55 {
                    let bolt=profile.point(0.181,1,0.00023)
                    bead(bolt,V(0.0043,0.0005,0.0053),steel,Airliners.metal)
                }
                let chord=steps(8,0.113,0.737)
                strip(chord,{profile.point($0,1,0.00013)},
                     {self.section(.wing,side,u+0.0019).point($0,1,0.00013)},up,
                     color*0.72,Airliners.trim)
            }
            let line=steps(12,0.256,0.862)
            for t:Float in [0.19,0.575] {
                strip(line,{self.section(.wing,side,$0).point(t,1,0.00021)},
                     {self.section(.wing,side,$0).point(t+0.004,1,0.00021)},up,steel,Airliners.trim)
            }
        }
    }
    func tailplane(_ side:Float) {
        surfacePanel(.tail,side,0,0.92,mid ? 5:2,prop ? steel:pearl,.elevator)
        surfacePanel(.tail,side,0.92,1,1,blue)
    }
    func fin(_ side:Float) {
        surfacePanel(.fin,side,0,1,close ? 12:5,blue,.rudder)
        guard mid else {return}
        // A stream bending past three fields. The motif is painted
        // through the fin's own thickness profile on both sides.
        for face:Float in [-1,1] {
            let samples=steps(close ? 18:8,0.136,0.921)
            for k in 0..<3 {
                let line=0.089+Float(k)*0.149
                func mark(_ t:Float,_ width:Float)->V {
                    let u=line+0.126*sin(4.1*t-0.63)+0.074*t
                    return section(.fin,side,t).point(u+width*(0.59+t*0.53),face,0.00054)
                }
                strip(samples,{mark($0,0)},{mark($0,k==0 ? 0.117:0.058)},
                      east*face,k==0 ? accent:k==1 ? pearl:gold,Airliners.lacquer)
            }
        }
    }
}


private extension Airliners.Builder {
    // A section is (distance aft, radius). Only the inner duct reverses
    // its normal. No cap is stretched across the intake.
    func round(_ p:V,_ profile:[(Float,Float)],_ color:V,_ material:Float,_ inside:Bool=false) {
        let n=close ? 40:mid ? 18:10
        let start=m.start
        let sign:Float=inside ? -1:1
        for (j,q) in profile.enumerated() {
            let low=profile[max(0,j-1)],high=profile[min(profile.count-1,j+1)]
            for k in 0..<n {
                let a=tau*Float(k)/Float(n)
                let unit=V(cos(a),sin(a),0)
                let v=unit*(high.0-low.0)-south*(high.1-low.1)
                let normal=orient(v,unit)*sign
                let x=p+unit*q.1+south*q.0
                m.add(x,normal,color,material)
                if j>0 {
                    let base=start+UInt32(j*n)
                    let u=base+UInt32(k),b=base+UInt32((k+1)%n)
                    m.face(u-UInt32(n),b-UInt32(n),b,u)
                }
            }
        }
    }

    func fan(_ p:V,_ radius:Float,_ number:Int,_ sign:Float) {
        let first=m.v.count
        let segments=close ? 5:2
        for k in 0..<number {
            let origin=tau*Float(k)/Float(number)
            let width=tau/Float(number)
            var base=m.start
            for j in 0...segments {
                let f=Float(j)/Float(segments)
                let sweep=origin+0.30*f*f-0.12*f
                let reach=radius*(0.16+0.832*f)
                let radial=V(cos(sweep),sin(sweep),0)
                let tangent=V(-radial.y,radial.x,0)
                let normal=normalize(-south+tangent*(0.21+0.80*f))
                for edge:Float in [0,1] {
                    let a=sweep+width*(edge-0.51)*(0.98-0.228*f)
                    let unit=V(cos(a),sin(a),0)
                    let z=(edge-0.5)*radius*(0.082+f*0.181)
                    let c=ink*(1.13-f*0.24)+edge*V(0.151,0.192,0.203)
                    m.add(p+unit*reach+south*z,normal,c,Airliners.trim)
                }
                if j>0 {m.face(base-2,base-1,base+1,base)}
                base+=2
            }
        }
        let spinner=p-south*(0.42*radius)
        round(spinner,[(0,0.004*radius),(0.21*radius,0.181*radius),
                       (0.342*radius,0.212*radius),(0.58*radius,0.216*radius)],carbon,Airliners.metal)
        if close {
            let angles=steps(10,0,5.22)
            func mark(_ a:Float,_ width:Float)->V {
                let rad=radius*(0.021+a*0.026+width)
                return spinner+V(cos(a),sin(a),0)*rad+south*(rad*1.04)
            }
            strip(angles,{mark($0,0)},{mark($0,0.025)},-south,pearl,Airliners.trim)
        }
        move(first,p,p+south,.rotor(sign*0.543))
    }
    func propeller(_ p:V,_ radius:Float,_ sign:Float) {
        let first=m.v.count
        let profile:[(Float,Float)]=[(0.065,0.056),(0.28,0.087),(0.63,0.082),
                                     (0.861,0.057),(0.917,0.050),(0.977,0.033),(1,0.009)]
        for k in 0..<3 {
            let angle=Float(k)*tau/3
            let radial=V(cos(angle),sin(angle),0)
            let tangent=V(-radial.y,radial.x,0)
            for j in 1..<profile.count {
                let c=j>4 ? gold:j==4 ? pearl:carbon
                let root=profile[j-1],end=profile[j]
                let samples=steps(close ? 5:2,-1,1)
                func blade(_ f:Float,_ section:(Float,Float),_ face:Float)->V {
                    let (s,r)=section
                    let shift=0.028*s*s+f*r
                    let pitch=shift*(0.83-0.57*s)+face*(1-f*f)*0.009
                    return p+(radial*s+tangent*shift+south*pitch)*radius
                }
                for face:Float in [-1,1] {
                    strip(samples,{blade($0,root,face)},{blade($0,end,face)},south*face,c,Airliners.trim)
                }
            }
        }
        round(p,[(radius * -0.21,0.004*radius),(radius * -0.156,0.08*radius),
                 (radius * -0.064,0.125*radius),(radius*0.1,0.142*radius)],edge,Airliners.metal)
        move(first,p,p+south,.rotor(sign*0.454))
    }
}


private extension Airliners.Builder {
    func motors(_ side:Float) {
        if prop {
            let seat=section(.wing,side,0.269).start
            let p=seat+V(0,0.005,-0.056)
            round(p,[(0,0.030),(0.003,0.034),(0.009,0.036)],edge,Airliners.metal)
            round(p,[(0.009,0.036),(0.063,0.036),(0.135,0.030),
                     (0.185,0.021),(0.224,0.003)],steel,Airliners.metal)
            round(p,[(0.015,0.0364),(0.019,0.0365)],blue,Airliners.lacquer)
            m.rod(p+south*0.003,p+south*0.011,0.0301,0.0301,carbon,0,mid ? 22:12)
            if mid {
                for k in 0..<9 {
                    let a=tau*Float(k)/9
                    let unit=V(cos(a),sin(a),0)
                    let q=p+south*0.004
                    m.rod(q+unit*0.011,q+unit*0.027,0.004,0.0056,steel,Airliners.trim,6)
                    if close {
                        line(q+unit*0.010-south*0.005,q+unit*0.025-south*0.005,0.00064,edge,Airliners.metal)
                    }
                }
                let exhaust=p-up*0.034
                m.rod(exhaust+south*0.038,exhaust+south*0.065,0.0054,0.006,carbon,Airliners.trim)
            }
            let hub=p-south*0.014
            m.rod(hub,hub+south*0.018,0.011,0.0145,ink,0)
            propeller(hub,0.092,side)
            nozzles.append(section(.wing,side,0.956).point(1,0))
            return
        }
        if future {
            // Rear, upper-surface distributed units and raised centre deck.
            for k in 0..<4 {
                let x=side*(0.032+Float(k)*0.053)
                let u=abs(x)/half
                let q=section(.wing,side,u)
                let root=q.point(0.73,1)
                let y=max(root.y,vertical*0.893-abs(x)*0.13)
                let p=V(x,y+0.017,0.099+abs(x)*0.29)
                bead(p+south*0.049-up*0.027,V(0.022,0.018,0.044),steel,Airliners.trim)
                turbofan(p,0.0224,0.091,side,12)
            }
            let end=section(.wing,side,0.940).point(1,0)
            nozzles.append(end)
            return
        }
        let wide=model == .twinJet
        let seats:[Float]=wide ? [0.335]:[0.365,0.626]
        for u in seats {
            let mount=section(.wing,side,u)
            let radius:Float=wide ? 0.0328:0.0185
            let length:Float=wide ? 0.143:0.145
            let p=mount.start+V(0,-radius*1.43,wide ? -0.078:-0.081)
            let z=p+south*0.051+up*radius*0.61
            let a=mount.point(0.335,0)
            let b=mount.point(0.06,0)
            let aft=p+south*(length*0.845)+up*radius*0.54
            let axis=east*0.0046
            for hand:Float in [-1,1] {
                let e=axis*hand
                m.quad(z+e,b+e,a+e,aft+e,steel,Airliners.trim,east*hand)
            }
            m.quad(b+axis,b-axis,z-axis,z+axis,edge,Airliners.metal,-south)
            m.quad(a+axis,a-axis,aft-axis,aft+axis,steel,Airliners.trim,south)
            turbofan(p,radius,length,side,wide ? 18:16)
            nozzles.append(p+south*length)
        }
    }

    func turbofan(_ p:V,_ r:Float,_ length:Float,_ sign:Float,_ blades:Int) {
        let narrow=model == .fourJet
        let paint=narrow ? steel:blue
        let front=narrow ? 0.076 as Float:0.105
        let end=narrow ? 0.753 as Float:0.609
        func skin(_ profile:[(Float,Float)],_ c:V,_ mat:Float,_ inner:Bool=false) {
            round(p,profile.map {($0.0*length,$0.1*r)},c,mat,inner)
        }
        skin([(0,0.891),(0.006,0.928),(0.031,0.981),(front,1.0)],edge,Airliners.metal)
        skin([(0,0.891),(0.009,0.846),(0.025,0.817)],steel,Airliners.metal,true)
        skin([(0.025,0.817),(0.125,0.810),(0.255,0.789)],rubber,Airliners.trim,true)
        skin([(front,1),(0.24,1.01),(end,0.81)],paint,narrow ? Airliners.metal:Airliners.lacquer)
        if mid {
            skin([(0.198,1.015),(0.205,1.016)],gold,Airliners.lacquer)
            skin([(0.29,1.0),(0.309,0.992)],accent,Airliners.lacquer)
            skin([(end,0.81),(end+0.025,0.791)],edge,Airliners.metal)
        }
        let frontDisk=p+south*(0.208*length)
        m.rod(frontDisk,frontDisk+south*0.002,r*0.80,r*0.81,carbon,0,mid ? 20:8)
        if mid {fan(p+south*(0.128*length),r*0.827,blades,sign)}
        skin([(0.42,0.428),(0.82,0.55),(0.96,0.445)],steel,Airliners.metal)
        skin([(0.84,0.515),(0.945,0.459),(0.977,0.445)],carbon,Airliners.trim)
        skin([(end,0.81),(end,0.425)],ink,0)
        skin([(0.975,0.446),(0.971,0.328)],steel,Airliners.trim)
        let rear=p+south*length*0.965
        m.rod(rear-south*0.003,rear,0.45*r,0.421*r,carbon,0,mid ? 18:8)
        m.rod(rear,rear+south*(0.080*length),r*0.16,r*0.047,steel,Airliners.metal,10)
    }

    func signals() {
        func light(_ p:V,_ size:V,_ color:V,_ kind:Float) {
            lights.append(Airliners.Signal(center:p,color:color,size:size.x,blink:kind==Airliners.strobe))
            bead(p,size,color,kind)
        }
        for side:Float in [-1,1] {
            let tip=section(.wing,side,0.999)
            let size:Float=close ? 0.0042:mid ? 0.005:0.0085
            let c=side<0 ? V(1.5,0.026,0.041):V(0.044,1.73,0.439)
            light(tip.point(0.185,0)+east*(side*size*0.36),V(1,0.85,1.63)*size,c,Airliners.lamp)
            light(tip.point(0.879,0),V(repeating:size*0.72),V(1,1.28,1.96),Airliners.strobe)
        }
        let n=mid ? 0.0027 as Float:0.005
        let y=crossSection(1).1
        light(V(0,y,0.501),V(repeating:n),V(1.06,1.42,2.10),Airliners.lamp)
        for sign:Float in [-1,1] {
            let u:Float=sign>0 ? 0.420:0.347
            let p=surface(u,sign,1)
            light(p,V(1.18,1,1.38)*n,V(1.52,0.012,0.032),Airliners.strobe)
        }
    }
}
