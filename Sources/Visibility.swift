import Foundation
import simd

// Ranges are in the original index buffer. Preserve the order of every
// triangle, including coplanar faces. A partition never crosses a dynamic
// relief patch. Instance templates have their own placement bounds.
struct DrawRange {
    let start,end:Int
    let low,high:V
    let masked:Bool
    let basin:Bool
    func visible(_ view:ViewCone,_ plane:Float?,_ tide:Float)->Bool {
        var delta=(low+high)*0.5
        var extents=(high-low)*0.5
        if let plane {
            // The mirror moves by twice the local tide, which fades between
            // the bay and the stream. Include the entire vertical interval.
            delta.y=2*plane+tide-delta.y
            extents.y+=abs(tide)
        }
        delta-=view.eye
        return view.sees(delta,dot(delta,view.direction),length(extents)+0.005)
    }
    static func masked(_ m:Float)->Bool {
        let id=Int(m+0.5)
        return id==1 || id==14 || id==17 || id==18
    }
    static func make(_ m:Mesh)->[DrawRange] {
        // With unconditional coverage the tiler can reject fragments
        // before evaluating the surface. Smoke, leaf cards, the cave mouth
        // and geometry straddling a reflection plane still need a test.
        var result=[DrawRange]()
        for k in stride(from:0,to:m.i.count,by:1536) {
            let end=min(m.i.count,k+1536)
            var low=V(repeating:.infinity),high = -low
            var mask=false,ground=false,basin=false
            for i in k..<end {
                let a=m.v[Int(m.i[i])]
                let motion=a.n.w>=29.5 ? 0:2*abs(a.p.w)
                let pad=motion*V(1,0.16,0.3)
                low=min(low,a.p.xyz-pad)
                high=max(high,a.p.xyz+pad)
                let kind=Int(a.n.w+0.5)
                switch kind {
                case 1:ground=true
                case 14,17,18:mask=true
                case 45:basin=true
                default:break
                }
            }
            if ground && high.x>29.72 && low.x<32.28 && high.z>5.72 && low.z<8.28 {mask=true}
            result.append(DrawRange(start:k,end:end,low:low,high:high,masked:mask,basin:basin))
        }
        return result
    }
}
