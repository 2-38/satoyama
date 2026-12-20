import simd
import Foundation

// Surround the playable land with hills and agriculture. This outer
// landscape has no lots, pathfinding or hydrology of its own. The player
// can expose the original wooden base without changing the world.
struct Hinterland:Equatable {
    let seed:UInt64
    let coastal:Bool
    let rail:Bool

    // The bundled northern bay keeps its own ridges and woodland on
    // play, replay and the saver without copying location data.
    init(_ w:World,coastal:Bool,north:Bool) {
        seed=w.setting.seed ^ (north ? 0xa1b89d9:0)
        self.coastal=coastal
        rail=w.horizons.rail != .none
    }

    static func cultivation(_ w:World)->Float {
        if w.isWilderness {return 0}
        let tended=w.lots.reduce(0){$0+($1.use == .farm ? 1:0)}
        return min(1,Float(tended)*0.218+0.107*Float(w.era))
    }
    private var phase:Float {
        Float((seed & 65535) % 101)*0.072+(coastal ? 0.71:0)
    }
    // The clipped side of each adjoining patch is sampled along exactly
    // the same grid as the existing rim, before the first tree or field.
    func baseLevel(_ p:P)->(Float,Float) {
        let a=P(min(36,max(-36,p.x)),min(36,max(-36,p.y)))
        let d=distance(p,a)
        // The outer hills no longer sample the native village height past
        // the blend strip. Avoid evaluating the beach for distant cells.
        if d>=4.1 && !rail {return (0,d)}
        if rail {
            let b=P(min(72,max(-72,p.x)),min(58,max(36,p.y)))
            let margin=distance(p,b)
            if min(d,margin)>=4.1 {return (0,min(d,margin))}
            if d>0 {
                // On the diagonal between the two edges a nearest-edge
                // choice would leave a step. Match each edge exactly.
                let village=coastal ? beach(a):ground(a)
                let weight=smooth(0,1,d/(d+margin))
                let base=village+(Railway.elevation(b)-village)*weight
                return (base,min(d,margin))
            }
        }
        let rim=coastal ? beach(a):ground(a)
        return (rim,d)
    }
    func rise(_ p:P)->Float {
        let (base,d)=baseLevel(p)
        if d<0.001 {return base}
        let a=phase
        let x=p.x,z=p.y
        let radial=length(p)
        let valley=0.58+0.15*sin(x*0.169+z*0.22)+0.17*cos(x*0.134-z*0.33)
        let ridge=0.51+0.19*sin(x*0.074+cos(z*0.097+a))+0.16*sin(z*0.092+cos(x*0.148-a))
        let low=0.17*cos(x*0.27+z*0.223)+0.12*sin(x*0.51+z*0.36)
        let hillBand=0.4+0.25*sin(a+0.062*x+z*0.019)+0.34*cos(0.044*z-0.031*x-a)
        let hill=pow(max(0,hillBand),1.33)*smooth(5,35,d)*(9.53+ridge*5.1)
        let shore:Float = -34+smooth(2,61,abs(x)-36)*(19*sin(x*0.059+a)+13*cos(x*0.137))
        // A distant 70 m ridge cannot join the beach over a 4 m cell.
        // Fold it back into its foothills before it reaches the sea.
        let coastSlope:Float=coastal ? smooth(shore+5,shore+107,z):1
        let coastHill:Float=coastal ? smooth(shore-2,shore+28,z):1
        let afar=smooth(120,440,radial)
        let folds=13*sin(0.016*z+0.027*x+a)+7.5*cos(0.033*z-0.046*x)
        let mountains=(18+92*ridge+folds+low*4)*afar*coastSlope
        let wet=coastal ? 1-smooth(shore-4,shore+12,z):0
        let sand=min(0.81,(z-shore)*0.176+0.036*sin(z*1.57-x*1.3))
        let ground=valley+low+hill*coastHill+mountains
        let external=ground+(sand-ground)*wet
        let blend=smooth(0,4.1,d)
        return base+(external-base)*blend
    }
    private func planting(_ p:P,_ y:Float)->Float {
        let terrace=smooth(1.6,4.8,y)
        let bunch=0.44*sin(p.x*0.228+p.y*0.28)+0.38*sin(p.y*0.51-p.x*0.19+phase)
        let edge=1-smooth(0,6,baseLevel(p).1)
        return sat(0.21+0.52*bunch+0.55*terrace+0.46*edge)
    }
    private func tint(_ p:P,_ y:Float)->V {
        let clump=planting(p,y)
        let l=0.945+0.085*sin(p.x*0.43+p.y*0.24)+0.051*cos(p.x*0.704-p.y*0.74)
        let grass=rgb(0x899050)
        let edge=grass+(rgb(0x334a2b)-grass)*clump
        let land=edge+(rgb(0x536539)-edge)*smooth(65,200,length(p))
        let dune=rgb(0xb8a07b)
        return (land+(dune-land)*(1-smooth(-0.04,0.54,y)))*l
    }

    // A single, transient half-metre lattice registers the actual forest
    // against all terrain patches. Stamp the same trunks the renderer uses.
    // Even where rows change spacing the shades agree at a shared vertex.
    struct Shelter {
        private static let r=384,n=2*r+1
        private var value=[Float](repeating:1,count:n*n)
        mutating func plant(_ p:P,crown:Float) {
            let x=p.x*2,z=p.y*2
            let diameter=max(3.5,2.5*crown)
            let k=1/(diameter*diameter)
            let a=max(-Self.r,Int(floor(x-diameter)))
            let b=min(Self.r,Int(ceil(x+diameter)))
            let c=max(-Self.r,Int(floor(z-diameter)))
            let d=min(Self.r,Int(ceil(z+diameter)))
            if a>b || c>d {return}
            for j in c...d {
                let dz=Float(j)-z,offset=(j+Self.r)*Self.n+Self.r
                for i in a...b {
                    let dx=Float(i)-x
                    let distance=(dz*dz+dx*dx)*k
                    value[offset+i]=min(value[offset+i],distance)
                }
            }
        }
        func light(_ p:P)->Float {
            let x=p.x*2,z=p.y*2
            let r=Float(Self.r)
            if abs(x)>=r || abs(z)>=r {return 1}
            let i=Int(floor(x)),j=Int(floor(z))
            let f=x-Float(i),g=z-Float(j)
            let t=(j+Self.r)*Self.n+(i+Self.r)
            let u=t+Self.n
            let front=value[t]+(value[t+1]-value[t])*f
            let back=value[u]+(value[u+1]-value[u])*f
            return front+(back-front)*g
        }
    }

    private func patch(_ m:Mesh,_ shelter:Shelter,_ xs:[Float],_ zs:[Float]) {
        let columns=xs.count,rows=zs.count
        var heights=[Float]()
        heights.reserveCapacity(columns*rows)
        for z in zs {
            for x in xs {heights.append(rise(P(x,z)))}
        }
        func h(_ i:Int,_ j:Int)->Float {heights[columns*j+i]}
        for j in 0..<rows {
            let lo=max(0,j-1),hi=min(rows-1,j+1)
            for i in 0..<columns {
                let west=max(0,i-1),east=min(columns-1,i+1)
                let slope=(h(east,j)-h(west,j))/(xs[east]-xs[west])
                let grade=(h(i,hi)-h(i,lo))/(zs[hi]-zs[lo])
                let p=P(xs[i],zs[j])
                let vertex=m.start
                let y=h(i,j)
                m.add(V(p.x,y,p.y),normalize(V(-slope,1,-grade)),tint(p,y),332,0,shelter.light(p))
                if i>0 && j>0 {
                    if coastal && max(y,h(i-1,j),h(i-1,j-1),h(i,j-1)) < -0.43 {continue}
                    let pitch=UInt32(columns)
                    m.face(vertex-pitch-1,vertex-1,vertex,vertex-pitch)
                }
            }
        }
    }
    func build(_ m:Mesh) {
        func points(_ start:Float,_ end:Float,_ step:Float)->[Float] {
            Array(stride(from:start,to:end,by:step))
        }
        // Indexed strips at decreasing density with no edges left exposed
        // around the station, including in the days before tracks exist.
        let far=points(72,104,0.75)+points(104,188,1.5)+points(188,388,4)+points(388,920,14)+[920]
        let side=points(36,72,0.5)+far
        let near=(-SoilGrid.radius...SoilGrid.radius).map{Float($0)*SoilGrid.pitch}
        let back=points(58,98,0.75)+points(98,188,1.5)+points(188,388,4)+points(388,920,14)+[920]
        let track=points(36,58,0.5)+[58]
        let z=(coastal ? points(-68,-36,0.5):[])+near
        var shelter=Shelter()
        var rng=RNG(seed:seed ^ 0x7450_2094)
        for z in -25...83 {
            for x in -78...78 {
                var p=P(Float(x)*2.25,Float(z)*2.25)
                p+=P(rng.r(-1.04,1.04),rng.r(-1.04,1.04))
                let y=rise(p)
                if y<0.62 || baseLevel(p).1<1.54 {continue}
                let scale=1-smooth(110,183,length(p))
                let clump=planting(p,y)
                if rng.r()>clump*scale {continue}
                let conifer=rng.r()<0.53
                let height=rng.r(3.25,9.35)*(conifer ? 1:0.85)
                let radius=height*(conifer ? rng.r(0.157,0.257):rng.r(0.285,0.478))
                let d=dir(rng.r(-Float.pi,Float.pi))
                let green=rng.r(0,1)*0.68+0.31*(1-clump)
                let dark=rgb(0x29452f),sunny=rgb(0x87a14e)
                let shade=(dark+(sunny-dark)*green)*(conifer ? V(0.71,0.85,0.92):V(1.02,0.96,0.91))
                let piece:Piece=conifer ? .valleyCedar:.valleyOak
                shelter.plant(p,crown:radius)
                m.fit(piece,V(p.x,y-0.23,p.y),
                      cross(up,d)*radius,up*height,d*radius,shade,
                      size:height*0.74,bounds:height*1.38,phase:rng.r(0,tau),wind:0.012,offset:0.007)
            }
        }
        patch(m,shelter,side,z)
        patch(m,shelter,side.reversed().map{-$0},z)
        let outer=far.reversed().map{-$0}
        // Share vertices with the 20 cm soil grid (and with the
        // railway board). A quarter-metre row leaves thin pinholes.
        let edges=points(36.5,72,0.5)
        let across=outer+edges.reversed().map{-$0}+near+edges+far
        if rail {
            patch(m,shelter,far,track)
            patch(m,shelter,outer,track)
        } else {patch(m,shelter,across,track)}
        patch(m,shelter,across,back)
        if !coastal {patch(m,shelter,across,side.reversed().map{-$0})}
    }
}

// Four resolutions of the same branching pattern. The coarse silhouette
// retains the gaps between boughs: even from a train these should read
// as different species. Lengths are in units of crown radius and height.
extension Mesh {
    func valleyTree(_ level:Int,_ cedar:Bool) {
        let bark=cedar ? rgb(0x604734):rgb(0x544437)
        let tip=cedar ? V(0,0.974,0):V(0.105,0.81,-0.059)
        rod(-up*0.115,tip,cedar ? 0.069:0.051,0.011,bark,117,3+level)
        // Submit alpha-tested foliage independently. Otherwise a single
        // leaf would make every trunk fragment take the full discard path.
        let cards=Mesh()
        if level>0 {gauze=cards}
        func shoot(_ base:V,_ axis:V,_ half:V,_ normal:V,_ color:V) {
            let k=cards.start
            let kind:Float=cedar ? 18:14
            let variation=normalize(normal+up*0.13)
            cards.add(base-half,normal,color*0.81,kind,0,1)
            cards.add(base+half,normal,color*0.78,kind+0.4,0,1)
            cards.add(base+axis+half,variation,color*1.04,kind+0.4,0,0)
            cards.add(base+axis-half,variation,color*1.11,kind,0,0)
            cards.face(k,k+1,k+2,k+3)
        }
        let tiers=cedar ? 13:7
        let count=cedar ? [18,31,51,75][level]:[9,11,16,23][level]
        var rng=RNG(seed:cedar ? 341:511)
        for j in 0..<count {
            let index=(8*j+j/tiers*3)%tiers
            let angle=Float(j)*2.399963+0.353
            let forward=dir(angle),right=cross(up,forward)
            let t=(Float(index)+rng.r(0.13,0.92))/Float(tiers)
            let root=tip*(cedar ? 0.31+0.673*t:0.30+t*0.621)
            let span=(cedar ? pow(1.08-t,0.61):sqrt(1-t*t))*rng.r(0.74,1.07)
            let gain=rng.r(0.81,1.12)*(0.81+0.29*t)
            if cedar {
                let axial=up*((0.05-0.13*span)*rng.r(0.77,1.36))
                let end=root+forward*span+axial
                let spread=span*rng.r(0.35,0.65)
                let side=right*spread*(level<2 ? 1:0.63)
                let middle=root+(end-root)*0.47
                let flare=up*(0.051+0.041*span)*(level<2 ? 1:0.49)
                let k=start
                let green=V(0.92,1,0.97)*gain
                add(root,forward,green*0.51,115,0,0.3)
                add(middle+flare,normalize(forward+up*0.39),green,115,0,0.88)
                add(middle+side,normalize(right+up*0.14),green*0.846,115,0,0.75)
                add(end,normalize(forward+up*0.077),green*1.095,115,0,1)
                add(middle-side,normalize(-right+up*0.17),green*0.9,115,0,0.81)
                i += [k,k+1,k+2,k+1,k+3,k+2,k+4,k+1,k,k+4,k+3,k+1]
                if level>=2 {
                    let n=normalize(forward*0.61+up*0.38)
                    let fan=right*spread*1.053+up*(0.053*sin(angle))
                    shoot(root,end-root,fan,n,green*1.05)
                    if level==3 {
                        for sign:Float in [-1,1] {
                            let ray=(end-root)*0.595+forward*(span*0.093)+side*(sign*1.28)
                            let width=side*0.83+up*(sign*0.075)
                            shoot(root+(end-root)*0.294,ray,width,normalize(n+right*sign),green)
                        }
                    }
                } else if level>0 {
                    let branchlets=[0,1,3,7][level]
                    for sign:Float in [-1,1] {
                        for a in 0..<branchlets {
                            let f=(Float(a)+0.39)/Float(branchlets)
                            let o=root+(end-root)*(0.17+0.74*f)+flare*(0.64-0.48*f)
                            let h=side*(sign*(1.15-0.63*f))
                            let flow=forward*span*(0.48-0.32*f)
                            let normal=normalize(sign*right+up*(0.09+0.38*t))
                            let startPoint=start
                            add(o,normal,green*0.745,115,0,0.53)
                            add(o+h+flow-up*0.044,normal,green*1.13,115,0,1)
                            add(o+flow*0.76-up*0.039,normal,green*0.92,115,0,0.85)
                            i += [startPoint,startPoint+1,startPoint+2]
                        }
                    }
                }
            } else {
                let off=forward*span*0.59+up*(0.21-0.119*t)
                let mid=root+off
                if level>0 {rod(root,mid,0.025,0.008,bark,117,3)}
                let envelope=rng.r(0.30,0.495)*(1.13-0.362*t)
                let radius=envelope*(level>0 ? 0.648:0.908)
                let h:Float=level>0 ? 0.101:0.142
                let q=[5,7,9,13][level]
                let startColor=V(1.035,1,0.928)*gain
                let k=start
                add(mid-up*h,forward-up,startColor*0.42,115,0,0.31)
                add(mid+up*h,normalize(up*0.84+forward),startColor*1.068,115,0,1)
                for n in 0..<q {
                    let a=angle+tau*Float(n)/Float(q)
                    let d=dir(a)
                    let inner=radius*(1+0.13*sin(5*a+angle))
                    let r=mid+d*inner+up*(0.041*sin(a*3+angle))
                    let light=0.78+0.24*sin(angle+5*a+0.46)
                    let color=startColor*light
                    add(r,normalize(d+up*0.21),color,115,0,0.83)
                    let x=k+UInt32(2+n),z=k+UInt32(2+(n+1)%q)
                    i += [x,k+1,z,k,x,z]
                }
                let fans=[0,5,9,16][level]
                for n in 0..<fans {
                    let f=(Float(n)+0.5)/Float(fans)
                    let a=angle+Float(n)*2.399963
                    let d=dir(a)
                    let w=sin(f*2.34+0.5)
                    let p=mid+up*h*(1-1.51*f)+d*radius*w*0.73
                    let norm=normalize(d+up*(0.48-0.49*f))
                    let c=startColor*(0.999+0.195*sin(3*a))
                    let tip=d*(envelope*0.874)+up*(0.112-0.12*f)
                    let half=cross(up,d)*(0.61*envelope)+up*(0.072*sin(2.41*a))
                    shoot(p-tip*0.249,tip,half,norm,c)
                }
            }
        }
    }
}
