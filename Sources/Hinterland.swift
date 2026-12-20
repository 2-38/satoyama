import simd
import Foundation

// A close camera outside the model should see its timber edge. The high
// camera carried by a pilot should see what the roads and hills run into.
// This ring belongs to that lens only and has no buildable or walkable lots.
struct Hinterland:Equatable {
    let seed:UInt64
    let coastal:Bool
    let rail:Bool

    init(_ w:World,coastal:Bool) {
        seed=w.setting.seed
        self.coastal=coastal
        rail=w.horizons.rail != .none
    }

    private var phase:Float {
        Float((seed & 65535) % 101)*0.072+(coastal ? 0.71:0)
    }
    // The clipped side of each adjoining patch is sampled along exactly
    // the same grid as the existing rim, before the first tree or field.
    func baseLevel(_ p:P)->(Float,Float) {
        let a=P(min(36,max(-36,p.x)),min(36,max(-36,p.y)))
        let d=distance(p,a)
        if rail {
            let b=P(min(72,max(-72,p.x)),min(58,max(36,p.y)))
            let margin=distance(p,b)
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
        let afar=smooth(120,440,radial)
        let mountains=(16+106*ridge+19*sin(a+0.029*x+0.011*z)+low*18)*afar
        let shore:Float = -34+smooth(2,61,abs(x)-36)*(19*sin(x*0.059+a)+13*cos(x*0.137))
        let wet=coastal ? 1-smooth(shore-4,shore+12,z):0
        let sand=min(0.81,(z-shore)*0.176+0.036*sin(z*1.57-x*1.3))
        let ground=valley+low+hill+mountains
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

    private func patch(_ m:Mesh,_ xs:[Float],_ zs:[Float]) {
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
                m.add(V(p.x,y,p.y),normalize(V(-slope,1,-grade)),tint(p,y),332)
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
        let near=points(-36,36,0.25)+[36]
        let back=points(58,98,0.75)+points(98,188,1.5)+points(188,388,4)+points(388,920,14)+[920]
        let track=points(36,58,0.5)+[58]
        let z=(coastal ? points(-68,-36,0.5):[])+near
        patch(m,side,z)
        patch(m,side.reversed().map{-$0},z)
        let outer=far.reversed().map{-$0}
        let across=outer+points(-71.5,72,0.5)+far
        if rail {
            patch(m,far,track)
            patch(m,outer,track)
        } else {patch(m,across,track)}
        patch(m,across,back)
        if !coastal {patch(m,across,side.reversed().map{-$0})}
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
                let radius=height*(conifer ? rng.r(0.277,0.391):rng.r(0.43,0.63))
                let d=dir(rng.r(-Float.pi,Float.pi))
                let green=rng.r(0,1)*0.68+0.31*(1-clump)
                let dark=rgb(0x213f2f),sunny=rgb(0x859b4e)
                let shade=(dark+(sunny-dark)*green)*(conifer ? 0.91:1.02)
                m.fit(conifer ? .mountainCedar:.mountainBroadleaf,V(p.x,y-0.29,p.y),
                      cross(up,d)*radius,up*height,d*radius,shade,
                      size:height*0.74,bounds:height*1.38,phase:rng.r(0,tau))
            }
        }
    }
}
