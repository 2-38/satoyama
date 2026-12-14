import Foundation
import simd

// Reference dimensions in millimetres. No inferred wingspans.
struct BirdForm:Decodable {
    let ja:String
    let lengthMM,tailMM,culmenMM,billWidthMM,billDepthMM,tarsusMM:Float
    let spanMM,naresMM:Float?
    static let table:[String:BirdForm]=assetJSON("BirdForm")
}
enum FieldBird:Int,CaseIterable {
    case duck=3,sparrow,tit,whiteEye,swallow,whiteWagtail,blackWagtail
    var name:String {
        switch self {
        case .duck:return "Anas zonorhyncha"
        case .sparrow:return "Passer montanus"
        case .tit:return "Periparus ater"
        case .whiteEye:return "Zosterops japonicus"
        case .swallow:return "Hirundo rustica"
        case .whiteWagtail:return "Motacilla alba"
        case .blackWagtail:return "Motacilla grandis"
        }
    }
    var form:BirdForm { BirdForm.table[name]! }
    var wagtail:Bool { self == .whiteWagtail || self == .blackWagtail }
    var perch:V { self == .tit ? V(-12,ground(P(-12,30))+2.34,30):V(11,ground(P(11,31))+1.88,31) }
    var height:Float {form.tarsusMM*0.001+form.lengthMM*0.001*(wagtail ? 0.135:0.20)}
    static func observed(_ w:World)->Critter? {
        // Do not turn a bird inside a building into an observation target.
        w.ecology.animals.first { a in
            a.species == .sparrow && Walkway.clear(a.p) &&
            !w.people.contains(where:{distance_squared($0.p,a.p)<0.35})
        } ?? w.ecology.animals.first { inView($0,w) }
    }
    static func inView(_ a:Critter,_ w:World)->Bool {
        a.species == .sparrow && !w.lots.indices.contains { i in
            let d=abs(a.p-w.site(i))
            return d.x<3.8 && d.y<3.3 && w.lots[i].use != .farm && w.lots[i].use != .vacant
        }
    }
    static func sparrowCenter(_ w:World,_ a:Critter,_ t:Float,_ size:Float)->V {
        let flying=a.state != "休息" && a.pace>0
        var feet=pos(a.p)
        for i in w.lots.indices where w.lots[i].use == .farm && w.lots[i].damage==0 && w.lots[i].work==0 {
            let offset=abs(a.p-w.site(i))
            if offset.x<3.1 && offset.y<3.1 {
                let distance=abs(offset.x-0.6*round(offset.x/0.6))
                feet.y=max(feet.y,0.628+0.056*(1-smooth(0.096,0.3,distance)))
            }
        }
        let z = a.flight?.height ?? (flying ? 1.6 + sin(2*t+Float(a.id)) : 0)
        if w.era>=3 && z<0.32 {
            let lift=max(0,w.footing(a.p).y-feet.y)
            feet.y+=lift*(1-smooth(0.018,0.32,z))
        }
        // Match the inherited scale applied by Mesh.markings to the toes.
        let growth=a.genes.map { 0.93+0.14*$0[2] } ?? 1
        return feet + up * (sparrow.height * size * growth + z)
    }
    func location(_ w:World,_ t:Float)->(V,Float) {
        switch self {
        case .duck,.swallow:
            let duck=self == .duck, phase=t*(duck ? 0.31:0.85)
            let z:Float=duck ? 22+2.8*sin(phase):10+7*sin(phase)
            let r:Float=duck ? 0.39:1.15
            let dz:Float=(duck ? 2.8:7)*cos(phase)
            let dx=(0.312*cos(z*0.26)+0.176*cos(z*0.55))*dz-r*sin(phase)
            let y:Float=duck ? 0.048+0.006*sin(4*t):1.68+0.55*sin(2*phase)
            return (V(stream(z)+r*cos(phase),y,z),atan2(dx,dz))
        case .tit,.whiteEye:
            return (perch+up*height,0.18+0.38*sin(t*1.7))
        case .sparrow:
            guard let a=Self.observed(w) else {return (.zero,0)}
            return (Self.sparrowCenter(w,a,t,a.size(w.wildTime)),a.heading)
        case .whiteWagtail,.blackWagtail:
            let z:Float=(self == .whiteWagtail ? 16:-21)
            let p=P(stream(z)+1.05,z)
            return (V(p.x,0.19+height,p.y),-1.12+0.28*sin(1.4*t))
        }
    }
    func camera(_ w:World,_ t:Float,_ individual:Critter?=nil,
                after previous:Camera?=nil, elapsed:Float=0, reduced:Bool=false)->Camera {
        if self == .sparrow, let bird = individual ?? Self.observed(w), let flight = bird.flight {
            let center = Self.sparrowCenter(w,bird,t,bird.size(w.wildTime))
            let air = smooth(0,0.24,flight.height) * flight.spread
            let resting = flight.height > 1.9 && flight.spread < 0.02
            let r: Float = (0.395 + 0.143*air + (resting ? 0.063:0)) * max(0.52,pow(bird.size(w.wildTime),0.78))
            let pitch: Float = resting ? 0.15 : 0.235 + 0.149*air
            var angle = bird.heading + 1.12
            let prior = previous.flatMap { distance($0.center,center) < 0.84 && $0.radius < 0.75 ? $0 : nil }
            var best = Float.infinity
            let profile: Float = resting ? 0.83 : 1.12
            let nearby=w.lots.indices.filter { j in
                let d=abs(bird.p-w.site(j))
                return d.x<4.56 && d.y<4.14 && w.lots[j].use != .vacant
            }
            for side: Float in [profile,-profile,0.57,-0.57,1.88,-1.88] {
                let yaw = bird.heading + side
                let direction = P(sin(yaw),cos(yaw))
                let aim = bird.p + direction*(r*cos(pitch))
                var cost = abs(abs(side)-profile)
                if flight.height > 1.95 {
                    for other in w.ecology.animals where other.species == .sparrow && other.id != bird.id {
                        let v = other.p-bird.p
                        if length_squared(v)>0.46 { continue }
                        let separation = length(v-direction*min(r,max(0,dot(v,direction))))
                        cost += 12*max(0,0.13-separation)
                    }
                    for trunk in SparrowFlight.maples {
                        if distance_squared(aim,trunk) < 0.29 {cost += 2}
                    }
                }
                if let prior { cost += 1 - cos(prior.yaw-yaw) }
                if abs(aim.y)>1.34 && SparrowFlight.passage(aim.x)==0 {cost += 3}
                for j in nearby {
                    let d=abs(aim-w.site(j))
                    let edge=max(d.x-3.91,d.y-3.52)
                    cost+=min(5,max(0,0.10-edge)*19)
                }
                if flight.height<0.98 && abs(aim.x)<3.28 {
                    cost+=max(0,0.13-abs(abs(aim.y)-1.2))*19
                }
                for walker in w.people where distance_squared(bird.p,walker.p)<1 && walker.travel == nil {
                    let h: Float = walker.species==0 ? 1.97 : 0.68
                    if flight.height > h {continue}
                    let v = walker.p - bird.p
                    let d = length(v-direction*min(r,max(0,dot(v,direction))))
                    if d<0.34 {cost += 6*(0.34-d)}
                }
                if cost < best { best=cost; angle=yaw }
            }
            var next = Camera(center:center,yaw:angle,pitch:pitch,radius:r)
            if let prior {
                // Keep the body centred. Limit the orbit even if the bird
                // redirects its flight by half a turn in a single step.
                let seconds = min(0.06,max(0,elapsed))
                let limit = seconds * (reduced ? 0.18 : 0.78)
                let delta = angle - prior.yaw
                let ease = 1-exp(-seconds*5.2)
                next.yaw = prior.yaw + min(limit,max(-limit,atan2(sin(delta),cos(delta))*ease))
                next.pitch = prior.pitch + (pitch-prior.pitch)*ease
                next.radius = prior.radius + (r-prior.radius)*ease
            }
            return next
        }
        let p=individual.map{Self.sparrowCenter(w,$0,t,$0.size(w.wildTime))} ?? location(w,t).0
        let r:Float=self == .duck ? 1.32:self == .swallow ? 0.57:0.41
        let yaw:Float=wagtail ? -2.62:self == .swallow ? 1.4:self == .duck ? 1.14:self == .whiteEye ? 0.92:1.32
        return Camera(center:p,yaw:yaw,pitch:self == .sparrow ? 0.59:0.22,radius:r)
    }
}

extension Mesh {
    func localBirds(_ w:World,_ t:Float) {
        for slot in Watch.slots(w) {
            guard let b=FieldBird(rawValue:slot),b != .sparrow else {continue}
            let (p,yaw)=b.location(w,t)
            pose()
            if b.wagtail {
                // Flat water-worn stone in the shallows, feet on the top face.
                let rock=V(p.x,0,p.z)
                rod(rock-up*0.48,rock+up*0.19,0.26,0.123,stone*0.52,3,9)
            }
            if b == .tit || b == .whiteEye {
                let branch=b.perch-up*0.008
                let root=pos(P(branch.x-0.84,branch.z-0.50))
                var rng=RNG(seed:165)
                if b == .tit {cedar(root,3.85,&rng,false)}
                else {maple(root,1.23,rgb(0x668739),&rng)}
                let start=V(root.x,branch.y-0.13,root.z)+(b == .tit ? .zero:V(0.27,0,0.15))
                let joint=branch-east*0.085
                rod(start,joint,0.025,0.009,bark,23)
                rod(joint,branch+east*0.064,0.009,0.007,bark,23)
                rod(branch+east*0.06,branch+V(0.12,0.014,-0.21),0.008,0.002,bark,23)
            }
            pose(p,yaw)
            plumage(b,t,b == .swallow ? sin(t*36)*0.65:0,b == .swallow)
            if b == .duck {
                for j in 0..<3 {
                    let u=(t*0.83+Float(j)/3).truncatingRemainder(dividingBy:1)
                    let r=0.16+0.30*u
                    func wake(_ i:Int,_ extra:Float)->V {
                        let a=tau*Float(i)/38
                        return V(sin(a)*(r+extra),0.011-p.y,(r+extra)*cos(a)-0.59*u)
                    }
                    for i in 0..<38 where i>4 && i<34 {
                        let edge=0.009*(1-u)
                        quad(wake(i,0),wake(i+1,0),wake(i+1,edge),wake(i,edge),rgb(0x93b5b0),0,up)
                    }
                }
            }
        }
        pose()
    }

    // The bill tip, tail tips and primary tips are independent landmarks.
    func plumage(_ b:FieldBird,_ t:Float,_ lift:Float,_ flying:Bool,_ peck:Bool=false,_ flight:SparrowFlight?=nil) {
        if b == .sparrow {treeSparrow(t,lift,flying,peck,flight);return}
        let f=b.form
        let length=f.lengthMM*0.001,tail=f.tailMM*0.001
        let bill=((f.naresMM ?? 0)*0.58+f.culmenMM*0.42)*0.001
        let trunk=length-tail-bill
        let duck=b == .duck,tit=b == .tit,swift=b == .swallow,eyeRing=b == .whiteEye
        let white=rgb(0xefede1),black=rgb(0x1d2022),tan=rgb(0xc0a27a)
        let back=rgb(duck ? 0x634936:tit ? 0x515863:eyeRing ? 0x818c28:swift ? 0x192d43:b == .whiteWagtail ? 0x60656b:b == .blackWagtail ? 0x222325:0x795032)
        let cap=eyeRing || swift ? back:duck ? rgb(0x614531):black
        let belly=duck ? tan:white
        let tuck:Float = flying ? 1:0
        let h=trunk*(duck ? 0.22:b.wagtail ? 0.175:0.239)
        let head=trunk*(duck ? 0.145:0.226)
        let baseZ = -0.38*trunk
        let face=trunk*0.62
        let dip:Float=peck ? pow(max(0,sin(13*t)),3):0
        let nod=duck ? 0.07*sin(t*3):0
        let center=V(0,trunk*((duck ? 0.32:0.19)+nod)-h*2.35*dip,face-head*0.92)
        oval(.zero,V(h,h,trunk*0.39),belly,15,14)
        oval(up*h*0.42,V(h*0.94,h*0.74,trunk*0.389),back,15,12)
        if duck {
            let neck=V(0,h*0.14,trunk*0.22)
            sweep([(neck,head*1.16,head*1.14),((center+neck)*0.5,head*0.82,head*0.82),(center,head*0.77,head*0.77)],back,15,14)
        }
        oval(center,V(repeating:head),duck ? tan:cap,15,16)
        if duck {oval(center+up*head*0.59,V(head*0.84,head*0.52,head*0.89),cap,15)}
        if tit {
            rod(center+up*head*0.82,center+V(0,1.43,-0.55)*head,head*0.52,0.0005,black,15)
            oval(center-south*head*0.92,V(0.62,0.68,0.31)*head,white,15)
        }
        let throat=swift ? rgb(0xa34826):eyeRing ? rgb(0xd2c837):black
        if !duck {oval(center+V(0,-0.69,0.49)*head,V(0.63,0.54,0.48)*head,throat,15)}
        let tip=V(0,center.y-head*(0.16+dip*0.7),face+bill)
        let w=f.billWidthMM*0.0005,d=f.billDepthMM*0.0005
        let nose=V(0,center.y-head*0.12,face-head*0.23)
        for i in 0..<3 {
            let col=duck && i==2 ? rgb(0xf1bc32):black
            let z:[Float]=[0,0.49,0.81,1]
            let a=nose+(tip-nose)*z[i],c=nose+(tip-nose)*z[i+1]
            let breadth:Float=duck ? 1:1-z[i]*0.90
            let taper:Float=duck ? (i==2 ? 0.64:1):(1-z[i+1]*0.90)/breadth
            let width=w*breadth,depth=d*breadth
            for j in 0..<10 {
                func section(_ u:Int)->V {
                    let angle=tau*Float(u)/10
                    return V(width*cos(angle),depth*sin(angle),0)
                }
                let l=section(j),r=section(j+1)
                quad(a+l,a+r,c+r*taper,c+l*taper,col,15,normalize(l+r))
                if i==2 {quad(c,c+l*taper,c+r*taper,c,col,15,south)}
            }
        }
        let bob:Float=b.wagtail ? 0.24*sin(t*8):0.035
        for s:Float in [-1,1] {
            let side=east*s
            func patch(_ x:Float,_ y:Float,_ z:Float,_ size:V,_ color:V) {
                oval(center+V(s*x,y,z)*head,size*head,color,15,12)
            }
            if tit || b == .whiteWagtail {
                patch(0.80,-0.29,0,V(0.23,0.49,0.72),white)
            }
            if duck || b == .whiteWagtail {patch(0.94,0.06,-0.08,V(0.089,0.094,0.70),black)}
            if duck {
                patch(1.02,0.08,0.23,V(0.135,0.185,0.18),tan)
                for row in 0..<3 {
                    for i in 0..<8 {
                        let u=Float(i)/7
                        let a=side*h*(0.98-0.19*abs(2*u-1))+south*trunk*(0.24-u*0.47)+up*h*(0.53-Float(row)*0.37)
                        let l=0.036*trunk
                        oval(a,V(0.014,0.022,l*1.37),tan,15,8)
                        oval(a+side*0.004+up*0.004,V(0.012,0.016,l*1.27),back*0.77,15,8)
                    }
                }
            }
            if duck || b.wagtail {patch(0.88,0.32,0,V(0.115,0.112,0.75),white)}
            if eyeRing {patch(0.96,0.09,0.23,V(0.12,0.263,0.265),white)}
            if tit || swift || b.wagtail {patch(0.975,0.09,0.23,V(0.096,0.196,0.195),rgb(0x825a3b))}
            patch(duck ? 1.09:1.01,0.09,0.23,V(0.12,0.172,0.172),black)
            patch(duck ? 1.20:1.12,0.144,0.28,V(repeating:0.036),white)
            let root=V(s*h*0.25,0.016*trunk,baseZ)
            let end=root+V(s*(swift ? 0.014:0.003),tail*sin(bob),-tail*cos(bob))
            for j in 0..<4 {
                let u=Float(j)/3
                let a=root+side*(u-0.6)*h*0.46
                let q=end+side*(u-0.4)*h*0.51+(root-end)*(1-u)*(swift ? 0.54:0.086)
                let width=side*h*0.098
                quad(a-width,a+width,q+width*0.76,q-width*0.76,back*(0.58+0.12*Float(j)),15,up)
            }
            if !duck && tuck < 0.995 {
                let skin = black
                let length = f.tarsusMM * 0.001
                let heel = V(s*h*0.45,-b.height+length+0.011*tuck,-0.005-0.005*tuck)
                let foot = V(s*h*0.45,-b.height + tuck*0.66*b.height,-tuck*0.024)
                rod(foot,heel,0.001,0.0014,skin)
                rod(heel,side*h*0.39,0.0015,0.002,skin)
                for j in -1...1 {
                    let end = foot + V(Float(j)*0.005,0,0.011-0.015*tuck)
                    rod(foot,end,0.00085,0.00038,skin)
                }
            }
            let shoulder=side*h*0.68+up*h*0.46+south*trunk*0.21
            if flying,let span=f.spanMM {
                let n=up*cos(lift)-side*sin(lift)
                let reach=span*0.0005
                let elbow=(side*cos(lift)+up*sin(lift))*reach*0.53
                let primary=(side*cos(lift)+up*sin(lift))*reach-south*trunk*0.56
                let edge=elbow-south*trunk*0.48
                quad(shoulder,elbow,edge,shoulder-south*trunk*0.49,back,15,n)
                quad(elbow,primary,primary-south*0.001,edge,cap,15,n)
            } else {
                oval(side*h*0.85,V(0.235*h,0.75*h,trunk*0.349),back,15,12)
                for j in 0..<7 {
                    let u=Float(j)/6
                    let a=side*h*0.97+up*h*(0.62-u*1.06)
                    let end=side*h*0.49-south*trunk*(0.49-0.21*u)
                    let color=duck && j==3 ? rgb(0x224436):back*(0.56+0.1*Float(j%3))
                    rod(a,end,h*0.165,h*0.039,color,15,6)
                }
                if tit || b.wagtail {
                    for z:Float in [-0.06,0.06] {
                        let a=side*h*1.083+south*trunk*z
                        rod(a-up*h*0.43,a+up*h*0.37,h*0.061,h*0.083,white)
                    }
                }
            }
        }
    }
}

// Axes are local to the bird. The wrist sweeps back as the hand folds,
// and the primaries follow the wrist rather than rotating a rigid plate.
extension Mesh {
    // A curved feather with a narrow shaft, a broad vane and a fine edge.
    // The pale terminal band is on the vane, not a separate floating strip.
    func vane(_ root:V,_ end:V,_ side:V,_ normal:V,_ bow:V,
                      _ tone:V,_ rim:V,_ band:Float,_ detail:Bool) {
        let rows:[Float]=detail ? [0,0.35,0.72,0.82,0.92,1]:[0,0.68,0.9,1]
        let columns:[Float]=detail ? [-1,-0.84,0,0.82,1]:[-1,0,1]
        let stride=UInt32(columns.count)
        let k=start
        for (step,t) in rows.enumerated() {
            let swell=4*t*(1-t)
            let center=root+(end-root)*t+bow*swell
            let width:Float=0.58+0.45*sin(t*2.71)-0.63*smooth(0.87,1,t)
            let shade=band*smooth(0.73,0.91,t)
            for (col,u) in columns.enumerated() {
                let margin=abs(u)
                let curve:Float=0.00055*(1-margin*margin)*swell
                let p=center+side*(width*u)+normal*curve
                let n=normalize(normal+side*(u*59))
                let wash:Float=max(shade,(u>0 ? 0.66:0.28)*smooth(0.81,1,margin))
                let dye=tone*(0.89+0.15*swell+0.051*u)
                add(p,n,dye+(rim-dye)*wash,36,u,t)
                if col>0 && step>0 {
                    let l=k+UInt32(step)*stride+UInt32(col)
                    face(l-stride-1,l-stride,l,l-1)
                }
            }
        }
    }

    func sparrowWing(_ shoulder: V, _ side: V, _ h: Float, _ trunk: Float,
                     _ span: Float, _ open: Float, _ lift: Float, _ back: V,_ detail:Bool) {
        let edge=rgb(0xc39a72), dark=rgb(0x433429), ivory=rgb(0xe1c9a3)
        let fold=1-open
        if fold>0.006 {
            // Three layers on the flank. Long folded flight feathers
            // point back, coverts run diagonally over their bases.
            let pivot=side*0.015+up*0.005+south*0.009
            func folded(_ x:Float,_ y:Float,_ z:Float)->V {
                let q=side*x+up*y+south*z
                return pivot+(q*0.001-pivot)*fold
            }
            let wing=folded(15.2,1.5,-1.6)
            oval(wing,V(0.0064,0.0128,0.0236)*fold,back,15,detail ? 12:8)
            let layers=detail ? 9:6
            for j in 0..<layers {
                let t=Float(j)/Float(layers-1)
                let a=folded(14.8,10.2-t*17,13.5)
                let end=folded(8.2+10*t,3-12*t,-54+33*t*t)
                let arc=side*(0.0103-0.005*t)+up*0.0014
                let n=normalize(side+up*(0.68-1.1*t))
                let c=dark*(0.96+0.12*Float(j%3))
                let across=normalize(up+south*0.20)*Float(detail ? 0.00224:0.0038)
                vane(a,end,across*fold,n,arc*fold,c,edge,0.14,detail)
            }
            for layer in 0...1 {
                let d=Float(layer)
                let count=detail ? 7:5
                for j in 0..<count {
                    let t=Float(j)/Float(count-1)
                    let sides=1-abs(2*t-1)*0.28
                    let startZ:Float=12+4*d-7.5*pow(1-t,1.4)
                    let a=folded(14.6+1.9*d,13.3-12.4*t,startZ)
                    let stopZ:Float = -27.1+11.4*d+14*pow(t,1.32)+0.64*sin(18*t+d)
                    let end=folded(15.4+3.8*sides+2.1*d,9.6-17.3*t,stopZ)
                    let curving=side*(0.0057*sides+0.0014*d)+up*0.0013
                    let n=normalize(side+up*(0.89-1.31*t))
                    let color=(layer==0 ? rgb(0x5d4434):rgb(0x945435))*(0.95+0.094*sin(6*t))
                    let across=normalize(up+south*(0.04+0.32*t))*Float(detail ? 0.00268:0.00385)
                    vane(a,end,across*fold,n,curving*fold,color,ivory,0.90-d*0.28,detail)
                }
            }
        }
        if open<=0.004 {return}
        let arm=side*cos(lift*0.82)+up*sin(lift*0.82)
        let hand=side*cos(lift*1.18)+up*sin(lift*1.18)
        let normal=up*cos(lift)-side*sin(lift)
        let wrist=arm*(span*0.57)+up*0.006+south*0.007
        let folded=side*h*0.83-south*trunk*0.54
        let a=shoulder
        let c=mixPoint(folded,wrist,open)
        let root=side*h*0.67-south*trunk*0.34
        let baseTip=c-south*(0.006+0.027*open)
        // The underside follows the same span as the secondaries, even
        // at the top of a beat. Keep its trailing edge inside the vanes.
        for j in 0..<6 {
            let u=Float(j)/6, v=Float(j+1)/6
            let b=mixPoint(a,c,u), d=mixPoint(a,c,v)
            let low=mixPoint(root,baseTip,u), high=mixPoint(root,baseTip,v)
            quad(b,d,mixPoint(d,high,0.79),mixPoint(b,low,0.79),dark*1.13,15,normal)
        }
        // Primary feathers sweep back from the wrist. Keep the narrowest
        // gaps at their bases and part the tips on the downstroke.
        for j in 0...9 {
            let u=Float(j)/9
            let start=c-(south*0.007+hand*(0.009*u))*open
            let length=span*0.43-0.00018-0.043*u*u
            let blade=hand*length-south*(0.017+0.054*pow(u,0.82))
            let end=c+blade*open-south*fold*0.006
            let across=normalize(hand*(0.10+u*1.7)+south*(1-u*0.48))*(0.0064*open)
            let curve=(normal*0.0035+hand*0.0016)*open
            vane(start,end,across,normal,curve,dark*(1+0.045*Float(j%4)),edge,0.06,detail)
        }
        for j in 0...9 {
            let u=Float(j)/9
            let start=mixPoint(a,c,u*0.94)+normal*(0.0014*open)
            let flare=0.012+0.019*u+0.006*sin(u*3)
            let end=mixPoint(root,baseTip,u)-south*(flare*open)
            let curve=normal*open*(0.003-0.0008*u)
            let color=dark*(1.14+0.07*Float(j%3))
            vane(start,end,arm*(open*0.0045),normal,curve,color,edge,0.16,detail)
        }
        for row in 0...1 {
            let d=Float(row)
            for j in 0...9 {
                let u=Float(j)/9
                let start=mixPoint(a,c,u)+normal*open*(0.003+0.0022*d)
                let reach=0.030-0.005*u-0.011*d+0.003*sin(4*u)
                let end=start-south*open*reach+arm*open*0.004
                let curve=normal*open*0.0026
                let color=back*(0.72+0.29*d+0.08*Float(j%3))
                vane(start,end,arm*open*0.0042,normal,curve,color,ivory,0.68-0.28*d,detail)
            }
        }
    }

    private func mixPoint(_ a: V, _ b: V, _ t: Float) -> V { a + (b-a)*t }

    func sparrowPose(_ start: Int, _ size: Float, _ flight: SparrowFlight?) {
        guard let flight, flight.spread > 0 else {
            rescale(start, V(repeating: size))
            return
        }
        let angle = smooth(0.01,0.19,flight.height)*(0.052+abs(flight.vertical)*0.115)
        let axis = forward*cos(angle)+up*sin(angle)
        let top = up*cos(angle)-forward*sin(angle)
        let wing = right*cos(flight.bank)-top*sin(flight.bank)
        let normal = top*cos(flight.bank)+right*sin(flight.bank)
        func turn(_ a: V) -> V { wing*dot(a,right)+normal*a.y+axis*dot(a,forward) }
        for j in start..<v.count {
            let pt = v[j].p, n = v[j].n
            v[j].p = F(base + turn(pt.xyz-base)*size,pt.w)
            v[j].n = F(turn(n.xyz),n.w)
        }
    }
}
