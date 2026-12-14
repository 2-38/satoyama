import Foundation
import simd

extension Mesh {
    func fauna(_ w:World,_ eye:V,_ t:Float){
        for a in w.ecology.animals {
            let scale=a.size(w.wildTime), s=a.species
            let phase=t*2+Float(a.id), active=a.state != "休息"
            let p=a.p
            var o=pos(p)
            if s == .fish {o.y = -0.038*scale+0.004*sin(t*2.52+Float(a.id))}
            if s == .heron {o=a.wadingPoint(w,scale,paving)}
            if s == .firefly {if !active { continue }; o.y=0.87+0.29*sin(phase)}
            if s == .bat {if !active {continue};o.y=3.85+0.78*cos(phase)}
            if s == .sparrow {o=FieldBird.sparrowCenter(w,a,t,scale)}
            if s == .butterfly {o=a.focus(t)}
            pose(o,a.heading)
            let startIndex=v.count
            let close=distance(o,eye)<5.5
            switch s {
            case .hare,.fox:
                let id=s == .hare ? "hare":"fox"
                mammal(id,scale*(s == .hare ? 0.55:0.715),a.phase,a.pace,a.state=="採食" || a.state=="捕食" ? 1:0,t,close,
                       identity:a.id,genes:a.genes)
            case .fish:
                minnow(scale,phase,a.pace,distance(eye,o))
            case .firefly:
                lampyrid(a,scale,phase,distance(eye,o))
            case .butterfly:fritillary(a,scale,phase,distance(eye,o))
            case .heron:
                heron(a,scale,t,distance(eye,o),w.wildTime)
            case .sparrow:
                let flying = a.flight.map { $0.spread > 0 } ?? (active && a.pace > 0)
                let phase = t * 48 + Float(a.id) * 2.31
                let accent = smooth(0.22, 0.92, sin(t*6.4 + Float(a.id)))
                let lift = (0.64 + 0.29 * accent) * sin(phase) + 0.08
                let growth=Float(w.wildTime-a.born)/Float(Species.sparrow.maturity)
                treeSparrow(t,lift,flying,a.state=="採食" && !flying,a.flight,
                            age:growth,phase:Float(a.id)*1.563,near:distance_squared(eye,o)<3.24,size:scale,pace:a.pace,groundHop:true)
                sparrowPose(startIndex,scale,a.flight)
            case .bat:
                pipistrelle(a,scale,t,distance(eye,o))
            }
            markings(startIndex,a.genes,s == .fox,s == .fox,rescale:s != .hare && s != .fox)
        }
        pose()
    }
}
