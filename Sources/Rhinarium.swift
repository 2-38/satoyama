import simd
import Foundation

// Two radial fans share the sagittal seam. Each starts inside a blind
// vestibule, rolls over the wing, then follows a great circle across the
// outside of the pad. A ray nearly parallel to the lip takes the long
// way around the lateral slit. Every ring has the same connectivity.
struct Rhinarium {
    enum Kind:Int, CaseIterable {
        case dog, cat, fox, hare

        var radii:V {
            switch self {
            case .dog:return V(0.0274,0.0202,0.0206)
            case .cat:return V(0.0163,0.0108,0.0110)
            case .fox:return V(0.0198,0.0139,0.0147)
            case .hare:return V(0.0112,0.0078,0.0090)
            }
        }
        var tint:V {
            switch self {
            case .dog:return rgb(0x342e2e)
            case .cat:return rgb(0xb86562)
            case .fox:return rgb(0x302725)
            case .hare:return rgb(0x764842)
            }
        }

        // Use the same motion clock as the existing muzzle and whiskers.
        // Short bouts of sniffing alternate with the small resting motion.
        func flare(_ t:Float,_ drink:Float)->Float {
            let wave=sin(t*3.49)
            switch self {
            case .hare:return 0.5+0.5*sin(t*22)
            case .fox:
                let flick=smooth(-0.4,0.95,sin(t*2.4))
                return 0.32+0.21*wave+flick*(0.17+0.286*sin(t*11.6))
            case .cat,.dog:
                let cycle:Float=self == .cat ? 14.5:27.1
                let burst=smooth(-0.3,0.85,sin(t*1.91))*(1-sat(drink))
                let open=sin(t*cycle+0.35*wave)
                return 0.24+0.14*wave+burst*(0.19+0.405*open)
            }
        }
    }

    struct Node {
        let p,delta,n,normalDelta,colour:V
        let uv:P
    }
    let nodes:[Node]
    let faces:[UInt32]
    let edges:Int
    let lip:Int

    // The two poses use the exact same papilla coordinates. The opening
    // can flex under the nostril while the grain stays on the skin.
    private static let fine=Kind.allCases.map{Rhinarium($0,true)}
    private static let coarse=Kind.allCases.map{Rhinarium($0,false)}
    static func get(_ kind:Kind,_ detail:Bool)->Rhinarium {
        (detail ? fine:coarse)[kind.rawValue]
    }
    private init(_ kind:Kind,_ detail:Bool) {
        let feline=kind == .cat
        let hare=kind == .hare
        let fox=kind == .fox
        let canid = !hare && !feline
        let wing:Float=feline ? 0.51:hare ? 0.473:fox ? 0.49:0.426
        let lateral:Float=canid ? 1.118:hare ? 0.271:0.656
        let width:Float=feline ? 0.169:hare ? 0.098:fox ? 0.164:0.177
        let height:Float=feline ? 0.167:hare ? 0.135:fox ? 0.212:0.228
        let depth:Float=canid ? 0.407:0.32
        let pitch:Float=feline ? 0.413:hare ? 0.856:fox ? 0.11:0.087
        let spread:Float=feline ? 0.604:hare ? 0.296:fox ? 0.273:0.197
        let axis=dir(wing)
        let xAxis=V(axis.z,0,-axis.x)
        let sections=detail ? 156:36
        let inside=detail ? 10:3
        let border=detail ? 8:3
        let outside=detail ? 29:6
        let rows=inside+border+outside
        edges=sections
        lip=inside
        var indices=[UInt32]()
        indices.reserveCapacity(6*sections*(2*rows-1))
        var rest=[V](),sniff=[V](),pigment=[V](),coords=[P]()
        // All lengths here are in units of the radius on the corresponding
        // axis. Profiles are sculpted for the four game animals.
        func sample(_ j:Int,_ k:Int,_ opening:Float)->(V,Float,P) {
            // Extra rays along the narrow sweep, few at the medial wall.
            let t=tau*Float(k)/Float(sections)
            let angle=t-0.1*sin(t)-0.19*sin(2*t)
            let c=cos(angle),s=sin(angle)
            let toward=xAxis*c+up*s
            let end=atan2(axis.x,-toward.x)
            let bore=width*(1+(hare ? 0.50:0.10)*opening)
            let rise=height*(1+(hare ? 0.32:0.17)*opening)
            let hole=1/sqrt(c*c/(bore*bore)+s*s/(rise*rise))
            let lipWidth:Float=hare ? 0.159:0.186
            let radius:Float, surface:Float, occlusion:Float
            let f=Float(j-inside)/Float(border)
            let upper=smooth(-0.3,0.36,s)
            let blend:Float
            if j<=inside {
                let p=Float(j)/Float(inside)
                radius=hole*(0.61*p+0.39*sin(p*Float.pi*0.5))
                let h=1-p*p
                surface=0.96-depth*h
                occlusion=0.027+0.508*pow(p,5)
                blend=1
            } else if j<=inside+border {
                let r=f*Float.pi*0.5
                radius=hole+lipWidth*(1-cos(r))
                let crest=sin(f*Float.pi)
                surface=0.96+0.04*sin(r)+crest*(0.013+0.009*upper)
                occlusion=0.535+0.465*smooth(0,0.54,f)
                blend=1-0.16*f
            } else {
                let d=Float(j-inside-border)/Float(outside)
                let u=d*(0.59+0.41*d)
                radius=hole+lipWidth+(end-hole-lipWidth)*u
                let outerFade=1-smooth(0,0.28,radius-hole-lipWidth)
                surface=1-0.013*sin(outerFade*Float.pi)*smooth(0.07,0.47,end-radius)
                occlusion=1
                blend=0.84*outerFade
            }
            var v=axis*cos(radius)+toward*sin(radius)
            if j==rows {v=normalize(V(0,v.y,v.z))}
            // Bend the front of an oval around the side. The stretch is
            // monotone in azimuth and drops off towards both poles. This
            // preserves ordered rings, including across the short axis at
            // the end of the slit.
            let lon=atan2(v.x,v.z)
            let dorsum=smooth(0.96,0.18,abs(v.y))
            let distance=max(0,lon-wing)
            let ramp=smooth(0.361*bore,bore*1.318,distance)
            let recover=smooth(bore,Float.pi-wing,distance)
            let warp=(lateral-bore)*ramp*(1-recover)*dorsum
            let a=lon+warp
            let old=v.y
            let hollow=smooth(-0.094,bore*1.052,lon-wing)
            let cap:Float=canid ? (detail ? 0.72:0.513):feline ? 0.54:0.267
            let w=hollow*smooth(1.72,0.63,distance)*dorsum
            let y=old*(1-cap*w)
            let perp=sqrt(max(0,1-y*y))
            v=V(sin(a)*perp,y,cos(a)*perp)
            if j==rows {v.x=0}
            let front=smooth(-0.34,0.69,v.z)
            let u=dot(v,xAxis)
            let slope=pitch*(0.316*smooth(-0.36,0.132,u)-0.201)
            let turn:Float=canid ? 0.181:hare ? 0.0:0.103
            let sweepY=slope-turn*hollow+(hare ? 0.004:feline ? -0.01:0.116)
            let cheeks=smooth(0.76,0.22,abs(v.y))
            var q=v
            q.y+=sweepY*cheeks*smooth(-0.71,0.25,v.z)
            q.y+=0.019*opening*upper*blend*min(1,abs(v.x)*4)*smooth(0,0.24,radius)
            let crease=exp(-v.x*v.x*107)*smooth(0.465,-0.624,v.y)*front
            let arch:Float=feline ? 0.103:canid ? 0.074:0.061
            q.x*=1+spread*v.y
            q.z+=arch*v.x*v.x*front-0.115*crease
            let bulb=smooth(-0.338,0.128,v.y)*smooth(0.61,0.08,v.y)*hollow
            q.z+=0.044*bulb*smooth(0.04,0.74,v.z)
            q.y-=v.x*v.x*(hare ? 0.076:0.106)
            q.y*=1-(feline ? 0.151:0.103)*smooth(0.431,1,v.y)
            q.y+=0.048*crease
            let grain=P(atan2(v.x,v.z)*sqrt(max(0,1-v.y*v.y)),v.y)
            return (q*surface*kind.radii,occlusion*(1-0.513*crease),grain)
        }
        for side in 0...1 {
            let mirror:Float=side==0 ? 1:-1
            let reflect=V(mirror,1,1)
            let offset=rest.count
            for j in 0...(rows-side) {
                for k in 0..<(j==0 ? 1:sections) {
                    let (p,shade,uv)=sample(j,k,0)
                    let open=sample(j,k,1).0
                    rest.append(p*reflect)
                    sniff.append(open*reflect)
                    pigment.append(kind.tint*shade)
                    coords.append(P(mirror*uv.x,uv.y))
                }
            }
            func id(_ j:Int,_ k:Int)->UInt32 {
                let origin=j==rows ? 0:offset
                return UInt32(j==0 ? origin:origin+1+(j-1)*sections+(k%sections))
            }
            for j in 1...rows {
                for i in 0..<sections {
                    let a=id(j-1,i),b=id(j,i),c=id(j,i+1),d=id(j-1,i+1)
                    // Keep the short diagonal along the slit. Use both
                    // endpoints of the breathing cycle so the triangulation
                    // stays fixed as the animal inhales.
                    func cost(_ a:UInt32,_ b:UInt32)->Float {
                        distance_squared(rest[Int(a)],rest[Int(b)])+distance_squared(sniff[Int(a)],sniff[Int(b)])
                    }
                    if j>1 && cost(a,c)>cost(b,d) {
                        indices += side==0 ? [a,b,d,d,b,c]:[a,d,b,d,c,b]
                    } else {
                        indices += side==0 ? [a,b,c]:[a,c,b]
                        if j>1 {indices += side==0 ? [a,c,d]:[a,d,c]}
                    }
                }
            }
        }
        func normals(_ p:[V])->[V] {
            var result=Array(repeating:V.zero,count:p.count)
            for i in stride(from:0,to:indices.count,by:3) {
                let a=Int(indices[i]),b=Int(indices[i+1]),c=Int(indices[i+2])
                let face=cross(p[b]-p[a],p[c]-p[a])
                result[a]+=face;result[b]+=face;result[c]+=face
            }
            return result.map{normalize($0)}
        }
        let n=normals(rest),m=normals(sniff)
        var all=[Node]()
        for i in rest.indices {
            all.append(Node(p:rest[i],delta:sniff[i]-rest[i],n:n[i],normalDelta:m[i]-n[i],colour:pigment[i],uv:coords[i]))
        }
        nodes=all
        faces=indices
    }
}

extension Mesh {
    func nosePad(_ kind:Rhinarium.Kind,_ center:V,_ air:Float,_ head:V,_ tilt:simd_float3x3,
                 _ skull:CompanionSkull,_ size:Float,_ detail:Bool) {
        let pad=Rhinarium.get(kind,detail)
        let f=sat(air)
        let k=start
        v.reserveCapacity(v.count+pad.nodes.count)
        let slope=V(1,1,1)/V(1+0.18*skull.young,1-0.09*skull.young,1-(skull.cat ? 0.14:0.30)*skull.young)
        for u in pad.nodes {
            let point=center+(u.p+f*u.delta)
            let n=normalize((u.n+f*u.normalDelta)*slope)
            add((head+tilt*skull.local(point))*size,tilt*n,u.colour,43,u.uv.x,u.uv.y)
        }
        i.reserveCapacity(i.count+pad.faces.count)
        for a in pad.faces {i.append(a+k)}
    }
}
