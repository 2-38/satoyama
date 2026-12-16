import simd
import Foundation

/// Template coordinates are distance along the sweep, width and lift
/// above the windscreen. Instances.msl evaluates both curved surfaces.
extension Coachwork {
    func blades() {
        if level==0 {return}
        for j in 0...1 {
            let first=m.v.count
            let start:Float=0.081,end:Float=0.519
            let points=n(2,4,11,29)
            func beam(_ a:Float,_ b:Float,_ z:Float,_ y:Float,_ r:Float,_ bulge:Float,_ c:V) {
                var line=[V]()
                for k in 0...points {
                    let t=Float(k)/Float(points)
                    line.append(V(a+t*(b-a),y,z+bulge*sin(Float.pi*t)))
                }
                shop.cord(line,r,c,160,n(3,4,6,9),facet:south)
            }
            beam(start,end,0.003,0,0.0031,0,seal)
            beam(start,end,0.008,0,0.0047,0,trim)
            beam(0,0.339,0.030,0.003,0.008,0.016,seal)
            if level>=2 {
                beam(0.125,0.292,0.012,0,0.004,0.007,trim)
                beam(0.366,0.498,0.012,0,0.004,0.007,trim)
                beam(0.205,0.441,0.018,0,0.005,0.012,seal)
                m.rod(V(0.325,0,0.014),V(0.325,0,0.038),0.014,0.011,trim,160,14)
                m.rod(V(0,0,-0.011),V(0,0,0.038),0.022,0.018,seal,160,16)
                m.rod(V(0,0,0.038),V(0,0,0.047),0.009,0.009,trim,160,6)
                m.rod(V(0.325,-0.014,0.028),V(0.325,0.014,0.028),0.005,0.005,light*0.71,160,11)
            }
            for i in first..<m.v.count {
                m.v[i].p.w=Float(j)
                m.v[i].c.w=Float(model)
            }
        }
    }
}
