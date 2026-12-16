import Foundation
import simd

// Coopering. Cut the staves individually so both ends of each join
// turn into shadow, including the end grain across the curved rim.
extension Mesh {
    func washTub(_ level:Int) {
        let sides=28
        let n=[1,4,12,29][level]
        let steps=[1,1,2,4][level]
        let points:[P]=[P(109,0),P(121,1),P(123.7,2.5),P(125,10),P(130.7,17.5),
                        P(148.6,41),P(157,52),P(166.7,69.6),P(171,78),P(172,81.6),
                        P(171.6,83.4),P(170.8,85.1),P(169,86.6),P(167,87),P(163,87),
                        P(160.9,86.5),P(159.7,85.2),P(159.1,83.7),P(158,75),
                        P(156.3,72),P(137,45),P(112,14),P(109,13)]
        var ring=[P]()
        for i in 0..<points.count-1 {
            let a=points[max(0,i-1)],b=points[i],c=points[i+1],d=points[min(points.count-1,i+2)]
            let e=normalize(c-a)*distance(c,b)
            let f=normalize(d-b)*distance(c,b)
            for j in 0..<steps {
                let t=Float(j)/Float(steps),s=1-t
                let p=b*s*s*(1+2*t)+c*t*t*(1+2*s)
                let bend=e*t*s*s-f*t*t*s
                ring.append((p+bend)*0.001)
            }
        }
        ring.append(points.last!*0.001)
        let pitch=tau/Float(sides)
        for plank in 0..<sides {
            let f=Float(plank),h=sin(f*71+0.73)
            let honey=V(0.743+0.038*h,0.524+0.036*h,0.32+0.023*h)
            let fade=0.93+0.076*cos(f*95)
            let width=n+1
            for j in ring.indices {
                let p=ring[j]
                let before=ring[max(0,j-1)],after=ring[min(ring.count-1,j+1)]
                let slope=normalize(after-before)
                let edge=Float(j)/Float(steps)
                let dry=1-0.27*smooth(17,19,edge)
                let cap=smooth(9,12,edge)*(1-smooth(14,17,edge))
                let dye=honey*fade*(0.84+0.16*smooth(0,0.07,p.y)+0.13*cap)*dry
                let first=start
                for k in 0...n {
                    let t=Float(k)/Float(n)
                    let u=f+t
                    let end=level==0 ? 0:smooth(0.401,0.50,abs(t-0.5))
                    let d=dir(pitch*u)
                    let outward=d*slope.y-up*slope.x
                    let round:Float=0.00083*end*end
                    let wear=sin(42*t+11*h+44*p.y)+0.26*cos(76*t+17*f+41*p.y)
                    let patina=Float(level)*0.000025*wear*(0.70+0.3*cap)
                    let pos=d*p.x+up*p.y+outward*(patina-round)
                    let normal=normalize(outward+cross(up,d)*(end*(t-0.5)*1.72))
                    add(pos,normal,dye*(1-0.29*end),121,u,p.y)
                    if k==0 || j==0 {continue}
                    let b=first+UInt32(k),a=b-UInt32(width)
                    face(a-1,a,b,b-1)
                }
            }
        }
        // Recessed base and the floor seen through the water.
        rod(.zero,up*0.014,0.111,0.113,rgb(0x895930),2,sides*2)
        let count=[28,84,196,448][level]
        func bind(_ h:Float,_ r:Float,_ gradient:Float,_ width:Float) {
            let corners=[P(-1,-0.32),P(-1,0.86),P(-0.95,1.4),P(-0.78,1.68),
                         P(0.75,1.68),P(0.93,1.53),P(1,0.91),P(1,-0.36)]
            for (j,p) in corners.enumerated() {
                let span=corners[min(j+1,corners.count-1)]-corners[max(j-1,0)]
                let rise=span.x*width
                let slope=normalize(P(rise,-rise*gradient-span.y*0.001))
                let first=start
                let z=p.x*width
                for k in 0...count {
                    let u=Float(k)/Float(count)
                    let d=dir(tau*u)
                    let rise=0.00022*cos(u*6*tau)
                    let rr=r+(z+rise)*gradient+p.y*0.001
                    add(d*rr+up*(h+z+rise),d*slope.x+up*slope.y,rgb(0x906143),122,u,z)
                    if k==0 || j==0 {continue}
                    let b=first+UInt32(k),a=b-UInt32(count+1)
                    face(a-1,a,b,b-1)
                }
            }
            if level>0 {
                for j in 0..<3 {
                    let direction=dir(0.71+0.032*Float(j))
                    oval(direction*(r+0.0016)+up*h,V(0.00192,0.00197,0.00169),rgb(0x9f754e),122,level*3+3)
                }
            }
        }
        bind(0.0445,0.1513,0.763,0.00385)
        bind(0.068,0.1658,0.548,0.00292)
    }

    func tubSurface(_ o:V,_ guest:Person?,_ tick:Int,_ fraction:Float) {
        let place=o+up*0.075
        let white=V(repeating:1)
        fit(.staves,o,east,up,south,white,size:0.344,bounds:0.201)
        var source=P.zero,phase:Float=0,weight:Float=0,impact:Float=0
        if let a=guest,let visit=a.atCup {
            if a.species>0 {
                let motion=a.drinkingMotion(fraction)
                let tongue=LapStroke(a.species==2,a.animalScale(tick))
                source=a.p-P(o.x,o.z)+P(sin(a.heading),cos(a.heading))*(a.reach(tick)-0.095+tongue.foot)
                phase=motion.phase
                weight=motion.ripple*(a.species==2 ? 0.57:1)
            } else if let item=parts.last(where:{$0.shape == .yunomi && distance($0.transform.anchor.xyz,place)<0.20}) {
                let p=item.transform.anchor.xyz-place
                source=P(p.x,p.z)
                phase=1.51*(Float(visit.hold+(visit.leaving ?? 0))+fraction)
                weight=0.9*(1-smooth(0.042,0.179,p.y))
                impact=(1-smooth(0.025,0.051,p.y))*length(item.transform.x.xyz)
            }
        }
        fit(.basinWater,place,east,up,south,V(impact,1,1),size:0.316,bounds:0.16,
            phase:source.x,wind:source.y,offset:phase,info:weight)
    }
}
