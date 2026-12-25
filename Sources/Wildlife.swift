import Foundation
import simd

extension Critter {
    var frameScale: Float { genes.map { 0.93 + 0.14 * $0[2] } ?? 1 }
}
extension Mesh {
    func fauna(_ w:World,_ eye:V,_ t:Float,_ slice:Range<Int>?=nil){
        let animals=w.ecology.animals
        for a in animals[slice ?? animals.indices] {
            let s=a.species
            let ageScale = (s == .sparrow && a.nestRole != nil) ? SparrowNesting.visualScale(w, a) : a.size(w.wildTime)
            let scale = ageScale * a.frameScale
            let phase=t*2+Float(a.id), active=a.state != "休息"
            let p=a.p
            var o=w.footing(p,paving)
            if s == .fish {
                let swim=a.swimmingLevel(t,scale)
                if w.hasTerrainSculpt {
                    let bed=w.terrainGround(p), surf=w.dynamicWaterSurface(p)
                    o.y=min(surf-0.025,max(bed+0.035,surf+swim))
                } else {
                    o.y=swim
                }
            }
            if s == .heron {o=a.wadingPoint(w,scale,paving)}
            if s == .firefly {if !active { continue }; o.y=0.87+0.29*sin(phase)}
            if s == .bat {if !active {continue};o.y=3.85+0.78*cos(phase)}
            if s == .sparrow {o=FieldBird.sparrowCenter(w,a,t,ageScale)}
            if s == .butterfly {o=a.focus(t)}
            pose(o,a.heading)
            let startIndex=v.count
            let close=distance(o,eye)<5.5
            switch s {
            case .hare,.fox:
                let id=s == .hare ? "hare":"fox"
                mammal(id,ageScale*(s == .hare ? 0.55:0.715),a.phase,a.pace,a.state=="採食" || a.state=="捕食" ? 1:0,t,close,
                       identity:a.id,genes:a.genes)
            case .fish:
                minnow(a,scale)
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
                let role=a.nestRole ?? 0
                let cue=role != 0 ? SparrowNesting.feedingCue(w,a):(gape:Float(0),lean:Float(0),carryPhase:Float(0))
                let nAge=role == SparrowNestRole.nestling.rawValue ? SparrowNesting.nestlingAge(w,a):1
                treeSparrow(t,lift,flying,a.state=="採食" && !flying,a.flight,
                            age:growth,phase:Float(a.id)*1.563,near:distance_squared(eye,o)<3.24,size:scale,pace:a.pace,groundHop:role==0 || role==SparrowNestRole.fledgling.rawValue,
                            nestRole:role,nestlingAge:nAge,gape:cue.gape,feedLean:cue.lean,carryPhase:cue.carryPhase)
                sparrowPose(startIndex,scale,a.flight)
            case .bat:
                pipistrelle(a,scale,t,distance(eye,o))
            }
            if s != .hare && s != .fox && s != .butterfly, let g=a.genes {
                plumageAndScales(startIndex,s,g)
            }
        }
        pose()
    }
    // Use the natural pigment masks already in the feathers, scales and
    // wing membranes. No position samples from an articulated surface.
    private func plumageAndScales(_ first:Int,_ species:Species,_ g:Inheritance) {
        let light = g[0]-0.5, warm = g[1]-0.5, contrast = g[4]-0.5
        let depth:Float = species == .heron ? 0.23 : species == .firefly ? 0.31:0.62
        let hue:V = species == .fish ? V(0.19,0.26,-0.32) : V(0.27,0.046,-0.23)
        let tint = V(repeating:1 + depth*light) + hue * warm
        for j in first..<v.count {
            let m = v[j].n.w.rounded()
            if m==22 || m==12 || m==55 || m==89 || m==91 {continue}
            let original = v[j].c.xyz
            let white = smooth(0.50,0.87,original.y)
            let dark = smooth(0.024,0.146,original.y)
            let band = (0.42 - original.y)*contrast*0.51
            let factor = dark * (1.0 - (species == .heron ? 0.56:0.84)*white)
            let shade = (tint - V(repeating:1 + band)) * factor
            v[j].c = F(original * (V(repeating:1) + shade),v[j].c.w)
        }
    }
}
