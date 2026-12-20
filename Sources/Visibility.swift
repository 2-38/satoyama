import Foundation
import Metal
import simd

// Ranges are in the original index buffer. Preserve the order of every
// triangle, including coplanar faces. A partition never crosses a dynamic
// relief patch. Instance templates have their own placement bounds.
enum SurfaceKind:UInt8 {
    case general,soil,coast,mountain,millwork
}
struct DrawRange {
    let start,end:Int
    let low,high:V
    let masked:Bool
    let basin:Bool
    let surface:SurfaceKind
    var soil:Bool {surface == .soil}
    init(start:Int,end:Int,low:V,high:V,masked:Bool,basin:Bool,soil:Bool,surface:SurfaceKind?=nil) {
        self.start=start;self.end=end;self.low=low;self.high=high
        self.masked=masked;self.basin=basin
        self.surface=surface ?? (soil ? .soil:.general)
    }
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
            var mask=false,ground=false,basin=false,soil=true,coast=true,mountain=true
            for i in k..<end {
                let a=m.v[Int(m.i[i])]
                let motion=a.n.w>=29.5 ? 0:2*abs(a.p.w)
                let pad=motion*V(1,0.16,0.3)
                low=min(low,a.p.xyz-pad)
                high=max(high,a.p.xyz+pad)
                let kind=Int(a.n.w+0.5)
                if kind != 1 {soil=false}
                if kind != 114 && kind != 116 && kind != 297 {coast=false}
                if kind != 27 {mountain=false}
                switch kind {
                case 1:ground=true
                case 14,17,18:mask=true
                case 45:basin=true
                default:break
                }
            }
            if ground && high.x>29.72 && low.x<32.28 && high.z>5.72 && low.z<8.28 {mask=true}
            let surface:SurfaceKind = soil ? .soil:coast ? .coast:mountain ? .mountain:.general
            result.append(DrawRange(start:k,end:end,low:low,high:high,masked:mask,basin:basin,soil:soil,surface:surface))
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
    init?(_ camera:Camera,_ sun:V,_ daylight:Float,_ storm:Float) {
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
        settings=F(pitch,1/Float(Self.span),strength,0.00468+(0.014-0.00468)*sat(storm))
        rowX=x;rowY=y
    }
    func sees(_ p:V,_ r:Float)->Bool {
        let pad=r+0.005
        let h=settings.x*Float(Self.span)*0.5
        return abs(dot(rowX,p)+transform.columns.3.x*h)<=h+pad
            && abs(dot(rowY,p)+transform.columns.3.y*h)<=h+pad
    }
}

// The two mirrors and the main camera have different visible sets. Clip
// instance bins against the *reflected* projection before submitting them.
// The estuary interpolates between two heights, so expand the interval
// for the entire tide even for bins which just graze the transition.
struct MirrorLens {
    private let left,right,bottom,top:F
    private let clip:F
    private let displacement:Float
    private let slack:Float
    let vessel:Bool

    init(_ u:Uniforms,_ tide:Float,_ crop:MTLScissorRect?,_ width:Int,_ height:Int) {
        let view=u.vp.transpose
        let a=view.columns.0,b=view.columns.1,w=view.columns.3
        let pixels=P(Float(width),Float(height))
        var lo=P(repeating:-1),hi=P(repeating:1)
        if let c=crop {
            // Add a guard for partially populated tiles and edge derivatives.
            let p=P(Float(c.x-4),Float(c.y-4))/pixels*2-1
            let q=P(Float(c.x+c.width+4),Float(c.y+c.height+4))/pixels*2-1
            lo=P(p.x,-q.y);hi=P(q.x,-p.y)
        }
        func plane(_ row:F)->F {row/max(0.00001,length(row.xyz))}
        left=plane(a-w*lo.x);right=plane(w*hi.x-a)
        bottom=plane(b-w*lo.y);top=plane(w*hi.y-b)
        vessel=u.eye.w == -2
        if u.eye.w == -3 {
            clip=F(u.pane.x,0,u.pane.z,-u.pane.w-0.001)
            displacement=0;slack=0
        } else if vessel {
            clip=F(0,1,0,0.0005-u.wash.y)
            displacement=0;slack=0
        } else {
            clip=u.dive.x>0 ? F(0,-1,0,0.002+0.5*tide):F(0,1,0,0.012-0.5*tide)
            displacement=tide;slack=0.5*abs(tide)
        }
    }
    // -1 outside, 0 crosses a clip plane, 1 wholly on the reflective side.
    func relation(_ bin:Parts.Chunk)->Int {
        let r=bin.radius*1.045+0.068
        let value=dot(clip,F(bin.center,1))
        if value < -r-slack {return -1}
        let point=F(bin.center-up*displacement,1)
        let edge = -r-abs(displacement)
        if dot(left,point)<edge || dot(right,point)<edge ||
           dot(bottom,point)<edge || dot(top,point)<edge {return -1}
        return value>r+slack ? 1:0
    }
}
