import Foundation
import simd

// Two designs for the amphibians in the Hiroshima survey. The Ota River
// inventory shows the paired dorsal folds, tympanum and mottled flanks
// of the pond frog, and the lower profile and longitudinal warts of the
// wrinkled frog. Dimensions within the silhouette are artistic estimates.
struct Anura {
    let s:PanelShop
    let rugose:Bool
    private func blend(_ a:V,_ b:V,_ t:Float)->V {a+(b-a)*t}
    private var level:Int {s.level}
    private var earth:V {rgb(rugose ? 0x85674b:0x8b9053)}
    private var gold:V {rgb(rugose ? 0xc59e72:0xdec586)}
    private var cream:V {rgb(rugose ? 0xd7bc95:0xe5d5ae)}
    private var ink:V {rgb(rugose ? 0x37231a:0x221e12)}
    private var skin:Float {rugose ? 224.1:224}
    init(_ mesh:Mesh,_ n:Int,_ wrinkled:Bool) {
        s=PanelShop(mesh,n);rugose=wrinkled
    }
    private func orbit(_ side:Float) {
        let axis=normalize(V(side*0.804,0.12,0.591))
        let right=normalize(cross(up,axis)),vertical=cross(axis,right)
        let eye=V(10.11*side,24.81,17.61)
        let globe=eye+axis*0.59
        let n=s.steps(7,17,39,87)
        // The black eye and gold iris share a convex, clear surface.
        s.lobeMM(globe,V(repeating:3.6),ink,225,axis:axis,n:n) {_,d in
            let u=dot(d,right),v=dot(d,vertical)
            let r=length(P(u*0.818,v*1.28))
            let brown=blend(rgb(0x956320),rgb(0xf6d579),smooth(0.292,0.63,r))
            return blend(rgb(0x100c09),brown,smooth(0.326,0.373,r))
        }
        if level<1 {return}
        let across=s.steps(5,12,23,66),verticals=s.steps(1,5,13,36)
        // Sweep a lower lid along a concentric sphere. Both ends finish
        // inside the upper fold, even when the aperture opens fully.
        let stride=UInt32(across+1),mat:Float=226
        for j in 0...verticals {
            let t=Float(j)/Float(verticals),a = -1.345+t*0.376
            for i in 0...across {
                let u=Float(i)*2.278/Float(across)-1.139
                let d=right*sin(u)+(vertical*sin(a)+axis*cos(a))*cos(u)
                let c=blend(earth,gold,0.22+0.51*smooth(0.79,1,t))
                let k=s.m.start
                s.m.add((globe+d*3.659)*0.001,d,c,mat,u,t)
                if i<across && j<verticals {
                    s.m.face(k,k+1,k+stride+1,k+stride)
                }
            }
        }
    }
    private func web(_ side:Float) {
        guard level>=2 else { return }
        let center=V(side*18.68,1.124,-9.3)
        let pale=blend(cream,earth,0.31)
        let ends=[P(-5.52,6.78),P(-1.83,9.69),P(2.617,12.661),P(9.27,14.572),P(10.95,7.33)]
        var toes=[[F]]()
        for (k,end) in ends.enumerated() {
            let shift=Float(k)-2
            let p=center+V(side*0.958*shift,-0.32,0.61)
            let tip=V(center.x+side*end.x,0.541,center.z+end.y)
            let middle=blend(p,tip,0.616)+V(side*(0.335*shift-0.113),0.035,-0.447)
            toes.append([F(p,0),F(blend(p,middle,0.276),0),F(middle,0),
                         F(blend(middle,tip,0.56)-up*0.068,0),F(tip,0)])
        }
        // The interdigital web is thin, with a concave margin.
        let span=s.steps(1,2,5,17)
        let count=UInt32(span+1)
        for i in 1..<toes.count {
            for row in 0...span {
                let f=Float(row)/Float(span)
                for j in 0...span {
                    let t=Float(j)/Float(span)
                    let depth=0.119+f*(0.514-0.143*sin(t*Float.pi))
                    let a=PanelShop.interpolate(toes[i-1],depth).xyz
                    let b=PanelShop.interpolate(toes[i],depth).xyz
                    let q=blend(a,b,t)-up*(sin(t*Float.pi)*0.225)
                    let k=s.m.start
                    s.m.add(q*0.001,up,pale*(0.615+0.145*f),skin)
                    if row<span && j<span {
                        s.side(k,k+1,k+count+1,k+count,side>0)
                    }
                }
            }
        }
    }

    func build() {
        // A watertight skin from nose to toe pads. The web is open at
        // the free margin, and the lid follows a separate spherical cap.
        let shape=Surface.get((rugose ? "ranidW":"ranidP")+String(level))
        let k=s.m.start
        s.m.v.append(contentsOf:shape.vertices)
        if k==0 {s.m.i.append(contentsOf:shape.indices)}
        else {s.m.i.append(contentsOf:shape.indices.map{$0+k})}
        for side:Float in [-1,1] {orbit(side);web(side)}
    }
}

// MARK: Habitat

// The boulders persist even when weather or population takes the
// visitors out of the scene. The plateau and the soles use local y=0.
enum FrogBank:CaseIterable {
    case pond,wrinkled
    var taxon:String {self == .pond ? "Pelophylax nigromaculatus":"Glandirana rugosa"}
    var piece:Piece {self == .pond ? .pondFrog:.wrinkledFrog}
    var size:Float {self == .pond ? 1:49/64}
    var yaw:Float {self == .pond ? -1.931:-0.947}
    var at:V {
        let z:Float=self == .pond ? 4.273:4.841
        return V(stream(z)+1.503,self == .pond ? 0.047:0.041,z)
    }
    func visible(_ w:World)->Bool {
        guard let i=w.community.taxa.firstIndex(where:{$0.name==taxon}),
              w.community.values.indices.contains(i) else {return false}
        return w.community.values[i]>=0.072
    }
    var views:[Camera] {
        let ahead=dir(yaw)
        let side:Float=self == .pond ? 1:-1
        let eye=up*0.0201+ahead*0.0151+cross(up,ahead)*(0.0039*side)
        return [
            Camera(center:at+(up*0.013-ahead*0.001)*size,
                   yaw:yaw+side*0.986,pitch:0.286,radius:0.0793*size),
            Camera(center:at+eye*size,yaw:yaw+side*0.62,pitch:0.086,radius:0.048),
            Camera(center:at+(up*0.013-ahead*0.002)*size,
                   yaw:yaw-side*1.98,pitch:0.733,radius:0.096*size)
        ]
    }
    func place(_ m:Mesh,_ w:World,_ fraction:Float,_ here:Bool) {
        m.pose(at,yaw)
        let white=V(repeating:1)
        m.fit(.graniteShelf,.zero,east,up,south,white,size:0.192,bounds:0.476,phase:here ? 1:0,info:size)
        guard here else {return}
        // Keep the beat independent of the instancing order and refresh
        // rate, even after an offline catch-up or a rewind in a replay.
        let t=(Float(w.tick%3600)+fraction-1)*0.1
        let v=self == .pond ? t:t+0.742
        let beat=v*(tau*(self == .pond ? 457:381)/360)
        let lift=0.5+0.5*sin(beat+sin(v*(tau*(self == .pond ? 228:191)/360))*0.372)
        let full=0.599+0.401*pow(sin(v*(tau/9)),2)
        let period:Float=self == .pond ? 6:7.5
        let mark=v.truncatingRemainder(dividingBy:period)
        let shut=smooth(1.611,1.733,mark)*(1-smooth(1.796,1.922,mark))
        let axes=V(size,self == .pond ? size:size*0.94,size)
        m.fit(piece,.zero,east*axes.x,up*axes.y,south*axes.z,white,
              size:0.064*size,bounds:0.052*size,phase:shut,wind:lift*full)
    }
    static func rock(_ m:Mesh,_ level:Int) {
        let s=PanelShop(m,level)
        let profile=[F(0,-454,0,0),F(57,-396,0,0),F(93,-264,0,0),
                     F(115,-101,0,0),F(121,-48,0,0),F(113,-22,0,0),
                     F(91,-8,0,0),F(70,-2,0,0),F(51,0,0,0),F(33,0,0,0),F.zero]
        let span=s.steps(10,17,62,159)
        let rows=(0...span).map{PanelShop.interpolate(profile,Float($0)/Float(span))}
        s.shellMM(s.steps(9,18,66,171),span,rgb(0x948472),227) {i,axis in
            let row=rows[i],x=row.x*axis.x,z = -row.x*axis.y
            let h=cos(0.096*x+0.105*z+0.05*row.y)
            let fine=sin(0.331*x-0.281*z+0.061*row.y)*cos(0.481*x+0.188*z)
            let terrace=smooth(51,109,row.x)
            let height=min(0,row.y)+terrace*(3.747*h+2.09*fine-5.89)
            let width=1+terrace*(0.043*h+0.014*fine+0.136*sin(x*0.021))
            return V(x*width,height,z*width*0.837)
        }
    }
}
