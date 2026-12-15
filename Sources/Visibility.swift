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
    let soil:Bool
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
            var mask=false,ground=false,basin=false,soil=true
            for i in k..<end {
                let a=m.v[Int(m.i[i])]
                let motion=a.n.w>=29.5 ? 0:2*abs(a.p.w)
                let pad=motion*V(1,0.16,0.3)
                low=min(low,a.p.xyz-pad)
                high=max(high,a.p.xyz+pad)
                let kind=Int(a.n.w+0.5)
                if kind != 1 {soil=false}
                switch kind {
                case 1:ground=true
                case 14,17,18:mask=true
                case 45:basin=true
                default:break
                }
            }
            if ground && high.x>29.72 && low.x<32.28 && high.z>5.72 && low.z<8.28 {mask=true}
            result.append(DrawRange(start:k,end:end,low:low,high:high,masked:mask,basin:basin,soil:soil))
        }
        return result
    }
}

// The far map keeps all off-screen trees. A nested view follows the
// subject, with a guard band for filtering. Round the *light-space*
// centre, not the eye position, so whole-texel pans preserve a shadow.
struct NearSun {
    static let span=2048
    let transform:M,settings:F
    let rowX,rowY:V
    init?(_ camera:Camera,_ sun:V,_ daylight:Float,_ storm:Bool) {
        let strength=(1-smooth(13,24,camera.radius))*smooth(0.03,0.38,daylight)
        guard strength>0 else {return nil}
        let reach=max(0.32,1.14*camera.radius)
        let pitch=2*reach/Float(Self.span)
        let view=look(sun,.zero)
        let x=view.transpose.columns.0.xyz,y=view.transpose.columns.1.xyz
        let px=(dot(x,camera.center)/pitch).rounded()
        let py=(dot(y,camera.center)/pitch).rounded()
        let factor:Float=2/Float(Self.span),origin=dot(sun,camera.center)
        transform=M(rows:[F(x/reach,-px*factor),F(y/reach,-py*factor),
                          F(sun*(-1/180),(92+origin)/180),F(0,0,0,1)])
        settings=F(pitch,1/Float(Self.span),strength,storm ? 0.014:0.00468)
        rowX=x;rowY=y
    }
    func sees(_ p:V,_ r:Float)->Bool {
        let pad=r+0.005
        let h=settings.x*Float(Self.span)*0.5
        return abs(dot(rowX,p)+transform.columns.3.x*h)<=h+pad
            && abs(dot(rowY,p)+transform.columns.3.y*h)<=h+pad
    }
}
