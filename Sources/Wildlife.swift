import Foundation
import simd

extension Mesh {
    func fauna(_ w:World,_ eye:V,_ t:Float){
        for a in w.ecology.animals {
            let scale=a.size(w.wildTime), s=a.species
            let phase=t*2+Float(a.id), active=a.state != "休息"
            let p=a.p
            var o=pos(p)
            if s == .fish {o.y=0.004}
            if s == .heron {o.y=max(0.006,o.y)}
            if s == .firefly {if !active { continue }; o.y=0.87+0.29*sin(phase)}
            if s == .bat {if !active {continue};o.y=3.85+0.78*cos(phase)}
            if s == .sparrow {o=FieldBird.sparrowCenter(w,a,t,scale)}
            if s == .butterfly {o=a.focus(t)}
            if s == .hare {o.y+=max(0,sin(a.phase*1.6))*0.085*sat(a.pace)}
            pose(o,a.heading)
            let startIndex=v.count
            let close=distance(o,eye)<5.5
            switch s {
            case .hare,.fox:
                let id=s == .hare ? "hare":"fox"
                mammal(id,scale*(s == .hare ? 0.49:0.86),a.phase,a.pace,a.state=="採食" || a.state=="捕食" ? 1:0,t,close)
            case .fish:
                let k=scale*0.19
                var rings=[(V,Float,Float)]()
                for j in 0...9 {
                    let u=Float(j)*0.111
                    let p=V(0.085*u*sin(u*4+t*12),0,0.5-u)*k
                    rings.append((p,k*(0.015+sin(u*3.14)*0.085),k*(0.02+sin(u*3.14)*0.069)))
                }
                sweep(rings,rgb(0x4b7665),7,8)
                let tail=rings.last!.0
                quad(tail,tail+V(0.018,0,-0.026),tail-south*0.02,tail+V(-0.018,0,-0.026),rgb(0xa8b896),4,up)
                for side:Float in [-1,1] {oval(V(0.058*side,0.03,0.368)*k,V(repeating:0.008*scale),bark,7,6)}
            case .firefly:
                oval(.zero,V(0.0023,0.0025,0.008)*scale,rgb(0xcced47)*(0.61+0.36*sin(phase)),12,6)
            case .butterfly:butterfly(a,scale,phase,distance(eye,o)<1.8)
            case .heron:
                heron(a, scale, t, close)
            case .sparrow:
                let flying = a.flight.map { $0.spread > 0 } ?? (active && a.pace > 0)
                let phase = t * 48 + Float(a.id) * 2.31
                let accent = smooth(0.22, 0.92, sin(t*6.4 + Float(a.id)))
                let lift = (0.64 + 0.29 * accent) * sin(phase) + 0.08
                let growth=Float(w.wildTime-a.born)/Float(Species.sparrow.maturity)
                treeSparrow(t,lift,flying,a.state=="採食" && !flying,a.flight,
                            age:growth,phase:Float(a.id)*1.563,near:distance_squared(eye,o)<3.24,pace:a.pace,groundHop:true)
                sparrowPose(startIndex,scale,a.flight)
            case .bat:
                let c=rgb(0x3c2b26)
                oval(up*0.08*scale,V(0.042,0.048,0.088)*scale,c,9)
                let head=V(0,0.114,0.067)*scale
                oval(head,V(repeating:0.039*scale),c,9)
                rod(head,head+south*0.075*scale,0.022,0.002,bark)
                for side:Float in [-1,1] {
                    oval(head+V(side*0.031,0.01,0.018)*scale,V(repeating:0.006),rgb(0x120f0b))
                    if a.pace>0 {
                        let tip=V(0.46*side,0.086+0.111*sin(phase*11),0)*scale
                        quad(up*0.103*scale,tip+south*0.038*scale,tip*0.68-south*0.064*scale,V(0,0.07,-0.076)*scale,c,9,up)
                    }
                }
                rescale(startIndex,V(0.25,0.28,0.25))
            }
            markings(startIndex,a.genes,s == .hare || s == .fox,s == .fox)
        }
        pose()
    }
}
