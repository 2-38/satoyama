import Foundation
import simd

// A cultivated roof plant. The wood remains through winter. Use the
// calendar and the same climate normals as the garden, even in a replay.
// This is a display schedule, not a phenology or distribution forecast.
enum Pergola:Int {
    case absent,dormant,opening,bloom,foliage,gold
    static func view(_ w:World,_ j:Int)->Self {
        let lot=w.lots[j]
        guard lot.work==0 && lot.damage==0 && (lot.use == .flat || lot.use == .tower) &&
            RoofLayout.select(lot.use,j) == .garden else {return .absent}
        let local=(w.month+(w.setting.latitude<0 ? 6:0))%12
        let warm=w.setting.climate==nil ? Float(14+12*cos(Double(local-6)*Double.pi/6)):w.temperature
        if warm<4 || local==11 || local<=1 {return .dormant}
        if local==2 {return .opening}
        if local==3 || local==4 {return warm>10 ? .bloom:.opening}
        return local>8 || warm<9 ? .gold:.foliage
    }

    // The same knots anchor the flower stalks and the compound leaves at
    // every resolution. Thread pendant clusters through the gaps between
    // slats, not through the beams supporting the two ends.
    static let center=V(0.331,0,1.288)
    static let knots:[(line:[V],side:Float)] = {
        var result=[(line:[V],side:Float)]()
        var rng=RNG(seed:421674)
        for i in -9...8 {
            let x=(Float(i)+0.5)*0.162
            let count=6+(i+9)%3
            let start=V(x,2.634,-0.846)
            var b=[start]
            for k in 0..<count {
                let z = -0.662+Float(k)*1.324/Float(count-1)
                b.append(V(x+rng.r(-0.014,0.014),2.65+rng.r(-0.013,0.105),z+rng.r(-0.047,0.046)))
            }
            b.append(V(x+rng.r(-0.042,0.042),2.661+rng.r(-0.012,0.083),rng.r(1.145,1.232)))
            result.append((b,x>0 ? 1:-1))
        }
        return result
    }()
    static let featureLane=6
    static func suspended(_ knot:V)->V {
        let t=sin(27.864*knot.x+4.316*knot.z)
        return V(knot.x,knot.z>1 ? 2.544+0.083*t:2.397+0.024*t,knot.z)
    }
    static func measure(_ k:Int,_ j:Int)->Float {
        0.55+0.45*(0.5+0.5*cos(37*Float(k)+41*Float(j)))
    }
}

extension Mesh {
    func vine(_ root:V,_ flip:Float,_ j:Int,_ stage:Pergola) {
        if stage == .absent {return}
        let axis=east*flip
        fit(.vineStock,root,axis,up,south,V(repeating:1),size:1.62,bounds:3.51)
        if stage == .dormant {return}
        let amber=stage == .gold,early=stage == .opening
        for (lane,knot) in Pergola.knots.enumerated() {
            let path=knot.line
            for i in 1..<path.count {
                var rng=RNG(seed:52728+UInt64(2311*j+57*lane+i))
                let p=path[i]
                let tip=i+1==path.count
                let tint=rng.r(0.862,1.095)
                let angle=rng.r(-2.975,2.975)
                let shoot=dir(angle)
                let lateral=cross(up,shoot)
                let vigor=Pergola.measure(lane,i)
                let tail=(lane==Pergola.featureLane && tip)
                let scale:Float=tail ? 1.289:0.192+1.12*vigor
                let base=root+V(p.x*flip,p.y,p.z)
                let phase=rng.r(0,tau)
                let col=V(0.995,0.984,1)*tint
                let hasFlower=rng.r()<(tip ? 0.87:0.655) || tail
                if stage == .bloom && hasFlower {
                    let width=0.91+0.106*scale
                    let point=Pergola.suspended(p)
                    let attachment=base+up*(point.y-p.y)
                    let hue=rgb(0x78814d)
                    rod(base,attachment,0.00283,0.00169,hue,199,7)
                    fit(.raceme,attachment,lateral*width,up*scale,shoot*width,col,
                        size:0.413*scale,bounds:0.478*scale+0.048,phase:phase,
                        offset:tail ? 1:0,info:forward.z)
                }
                let count=(stage == .foliage || amber) && (lane+i)%2==0 ? 4:3
                let angle0=Float((lane+i)*7)
                for m in 0..<count {
                    let theta=tip && m==0 ? rng.r(-0.584,0.584):angle0+Float(m)*2.48+rng.r(-1.174,1.174)
                    let inclination=rng.r(0.174,1.121)-(tip && m==0 ? 1.141:0)
                    let side=cross(up,dir(theta))
                    let out=dir(theta)*cos(inclination)+up*sin(inclination)
                    let x=rng.r(0.697,1.126)*(early ? 0.312:stage == .bloom ? 0.95:1)
                    let tone:V=amber ? V(1.389,0.927,0.49):early ? V(1.254,1.219,1.066):V(0.876,1,0.882)
                    fit(.pinnae,base,side*x,cross(out,side)*x,out*x,tone*rng.r(0.824,1.154),
                        size:0.25*x,bounds:0.361*x+0.012,phase:theta+Float(lane))
                }
            }
        }
    }

    func vineStock(_ level:Int) {
        let kit=PanelShop(self,level),n=[4,6,11,18][level]
        let bark=rgb(0x6b5042),lime=rgb(0x7a8141),clay=rgb(0x9d7460)
        for s:Float in [-1,1] {
            let post=V(1.51*s,0,-0.846)
            let pot=post-east*(0.377*s)
            let section=[P(0,0.124),P(0,0.171),P(0.028,0.174),P(0.035,0.17),
                         P(0.353,0.223),P(0.357,0.232),P(0.384,0.235),P(0.389,0.232),
                         P(0.393,0.214),P(0.389,0.21),P(0.32,0.2)]
            kit.spun(pot,up,section,clay,193,n*4)
            rod(pot+up*0.351,pot+up*0.361,0.21,0.211,rgb(0x42312a),193,4*n)
            var old=[pot+up*0.332,pot+up*0.465+V(0.071*s,0,-0.052)]
            let steps=[22,42,75,161][level]
            for k in 0...steps {
                let t=Float(k)/Float(steps)
                let twist=0.76*sin(12*t+1.52*s)+0.39*cos(8*t)
                let a = -1.57*s-(2*tau+Float.pi-1.57*s)*t+twist*sin(.pi*t)
                let r=0.115+0.0067*cos(23*t+0.34*s)+0.026*smooth(-0.63,0.96,cos(9*t+0.86*s))
                old.append(post+dir(a)*r+up*(0.638+1.423*t))
            }
            let p=post+V(-0.069*s,2.375,-0.257)
            old.append(p);old.append(p+up*0.261)
            old.append(post+V(-0.076*s,2.634,0))
            old.append(V(-0.027*s,2.634,-0.846))
            kit.cord(old,0.023,bark,199,n)
            for k in 0..<4 {
                let side=k%2==0 ? s:-s
                let h=Float(k)/3
                let index=2+Int((0.23+0.515*h)*Float(steps))
                let p=old[index]
                let radial=normalize(V(p.x-post.x,0,p.z-post.z))
                let link=p+radial*0.092+up*(0.086*side)
                let end=link+radial*0.078+up*(0.111+0.049*side)
                kit.cord([p,link,end],0.0081,bark*0.87,199,n)
                if level>0 {
                    kit.cord([link,link+radial*0.069+up*0.025],0.0032,bark,199,n)
                }
            }
            if level>0 {
                for k in 0..<4 {
                    var offshoot=[V]()
                    for (i,p) in old.enumerated() {
                        let a=Float(i)*25/Float(steps)+1.57*Float(k)
                        offshoot.append(p+dir(a)*0.021)
                    }
                    kit.cord(offshoot,0.0061,bark*(0.79+0.113*Float(k)),199,n/2)
                }
            }
        }
        for knot in Pergola.knots {
            let line=knot.line
            kit.cord(line,0.0081,bark*1.08,199,max(3,n/2))
            if level==0 {continue}
            for i in 1..<(line.count-1) {
                let start=line[i]
                let side=Float(i%2==0 ? 1:-1)*knot.side
                let split=start+V(0.086*side,0.019,-0.026)
                let tip=split+V(0.138*side,0.024,0.059)
                kit.cord([start,split,tip],0.0032,lime*0.684,199,max(3,n/3))
                if level>=2 {oval(tip,V(0.0084,0.0052,0.0058),lime,199,n/2)}
            }
        }
    }
}
