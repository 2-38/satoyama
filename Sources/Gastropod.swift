import Foundation
import simd

// One logarithmically expanding aperture, wound clockwise as viewed
// from the apex. The aperture has a real rolled edge and an inner wall.
// Use the survey key from the save. Museums also list the Hokkaido
// animal under Ezohelix gainesi.
// https://shiretoko-museum.jpn.org/media/shuppan/kempo/3801s_morii.pdf
// https://www.yamahaku.pref.yamaguchi.lg.jp/pdf/yamaguchi_shizen/vol73-25-32.pdf
// https://www.city.matsuyama.ehime.jp/shisei/hozen/red/group8/1_2/
enum Snail:Int,CaseIterable {
    case ezo,batillaria
    var taxon:String {self == .ezo ? "Karaftohelix gainesi":"Batillaria multiformis"}
    var long:Bool {self == .batillaria}
}

struct Gastropod {
    let s:PanelShop
    let kind:Snail
    init(_ m:Mesh,_ level:Int,_ type:Snail) {s=PanelShop(m,level);kind=type}
    private var marine:Bool {kind.long}
    private var foot:V {rgb(marine ? 0xab8852:0xc5b293)}
    private var mantle:V {rgb(marine ? 0xa07b39:0xc1b095)}
    private var face:V {rgb(marine ? 0x87622d:0x9d846f)}
    private var black:V {rgb(marine ? 0x24190d:0x3d281f)}
    private var back:V {rgb(marine ? 0x755e3f:0x937539)}
    private var bone:V {rgb(marine ? 0xefdfc2:0xd4c098)}
    private var eyes:V {rgb(0x201a18)}
    private func mix(_ a:V,_ b:V,_ u:Float)->V {a+(b-a)*u}
    private var center:V {marine ? V(0.196,6.814,3.992):V(-5.327,17.258,1.346)}
    private var pole:V {normalize(marine ? V(0.086,-0.147,-1):V(0.696,0.673,-0.311))}
    private var radial:V {normalize(cross(marine ? V(-0.139,1,0.321):V(0.231,0.218,-1),pole))}
    private var thickness:Float {marine ? 0.338:0.493}
    private var turns:Float {marine ? 8.183:4.75}
    private var ringCount:Int {marine ? s.steps(81,227,577,1221):s.steps(52,133,421,986)}
    private var sectionCount:Int {s.steps(9,21,47,101)}
    private struct Aperture {
        let core,north,outer,tangent:V
        let major,minor,phase,gain,lip:Float
    }
    private func coils()->[Aperture] {
        let axis=pole
        let vector=radial
        let other=cross(axis,vector)
        let start=center
        let count=ringCount
        let close=s.steps(3,8,18,34)
        var path=[Aperture]()
        for i in 0...(count+close*2) {
            let lip=sat(Float(i-count)/Float(close))
            let interior=sat(Float(i-count-close)/Float(close))
            let h=Float(min(i,count))/Float(count)
            let turnsToGo=turns*(1-h)*(1-0.268*h)+0.173*interior
            let theta=tau*turnsToGo
            let radius=exp((marine ? -0.247:-0.742)*turnsToGo)
            let angle=theta+(marine ? -0.536:0.852)
            let outward=vector*cos(angle)+other*sin(angle)
            let tangent=vector*sin(angle)-other*cos(angle)
            let offset=(1-radius)*(marine ? 29.653:18.51)
            let core=start+axis*offset+outward*((marine ? 3.707:10.98)*radius)
            let scale:Float=radius*smooth(0,0.049,h)
            let edge=smooth(0.11,0.0,turnsToGo)*(marine ? 0.067:0.041)
            let roll=lip*Float.pi
            let shell=thickness*(cos(roll)-1)*0.5
            let flare=scale*(1+edge)
            let recessed=smooth(0.913,1,interior)
            let major=max(0,(marine ? 3.001:9.012)*flare+shell)*(1-recessed)
            let minor=max(0,(marine ? 4.637:9.43)*flare+shell)*(1-recessed)
            let point=core+tangent*(sin(roll)*thickness*0.5+0.819*recessed)
            path.append(Aperture(core:point,north:axis,outer:outward,tangent:tangent,
                                 major:major,minor:minor,phase:turnsToGo,gain:scale,lip:lip+interior))
        }
        return path
    }
    private func surface(_ r:Aperture,_ d:P)->V {
        let u=atan2(d.y,d.x)
        let axial=r.phase*37.234+0.11*d.y
        let flank=smooth(0.035,0.527,d.x)
        let moss=sin(r.phase*15.342+1.219*d.y)
        let cross=0.837*sin(tau*axial)+0.126*sin(tau*axial*2+0.227)
        let rings=pow(0.5+0.5*cos(13*u+0.044*moss),2)
        let ridges:Float=marine ? 0.158*rings+0.038*cross+0.029*rings*cross:0.012*cross
        let relief=r.gain*flank*(1-smooth(0.441,0.762,r.lip))*ridges
        let offset=(marine ? 0.493:0.381)*d.y*smooth(0.111,0,r.phase)
        return r.core+r.outer*(r.major*d.x+relief)+r.north*(r.minor*d.y)+r.tangent*offset
    }
    private func pigment(_ r:Aperture,_ d:P)->V {
        let turn=r.phase
        let stria=sin(turn*92.14+0.998*d.y)*cos(turn*219.118+0.317*d.y)
        let spiral=cos(atan2(d.y,d.x)*13)
        let edge=1-smooth(0.0007,0.021,turn)
        let spiralGap=smooth(0.057,0.962,spiral)
        var c=back
        if marine {
            let pale=0.113*stria+0.233*spiralGap
            let jet=0.594*smooth(-0.137,-0.396,d.x)
            c=mix(c,bone,pale)
            c=mix(c,black,jet)
            let rim=0.823*edge+0.431*smooth(0.046,0.199,r.lip)
            c=mix(c,bone,min(1,rim))
        } else {
            let shallow=0.375*smooth(0.31,0.76,-d.y)
            let brown=0.432*smooth(0.101,1.147,turn)
            let band=0.412*smooth(0.624,0.897,d.y)
            c=mix(back,rgb(0x6c4426),min(1,brown+band+0.081*stria))
            c=mix(c,bone,max(shallow,edge*0.716))
        }
        return mix(c,black,smooth(1.038,1.446,r.lip))
    }
    func whorl() {
        let path=coils()
        let n=sectionCount
        let first=s.m.v.count
        s.shellMM(n,path.count-1,back,254) {j,d in self.surface(path[j],d)}
        for i in first..<s.m.v.count {
            let j=i-first-1
            let k=j<0 ? 0:min(path.count-1,j/n+1)
            let angle=Float(max(0,j)%n)*tau/Float(n)
            let d=P(cos(angle),sin(angle))
            let r=path[k]
            let hue=pigment(r,d)
            s.m.v[i].c=F(hue,d.y)
            s.m.v[i].p.w=r.phase
            s.m.v[i].n.w=marine ? 254.1:254
        }
    }
    private var body:[F] {
        // z, centre, width, depth of the creeping foot and head.
        if marine {
            return [F(-9.913,0.528,0,0),F(-7.672,0.741,1.773,0.819),
                    F(-4.226,1.272,2.712,1.713),F(-0.496,1.938,3.751,2.364),
                    F(2.119,2.881,3.966,2.934),F(5.903,2.682,3.639,2.991),
                    F(8.348,2.329,3.427,2.581),F(10.911,1.923,2.919,1.998),
                    F(12.91,1.748,1.539,1.281),F(13.94,1.584,0,0)]
        }
        return [F(-31.789,0.447,0,0),F(-28.658,1.164,2.737,1.471),
                F(-23.112,2.447,5.191,2.757),F(-15.133,4.212,7.954,4.737),
                F(-7.936,5.281,9.213,5.861),F(0.227,6.17,9.641,7.024),
                F(6.238,6.554,9.251,7.133),F(11.82,5.658,8.527,6.164),
                F(17.37,4.713,6.74,5.238),F(22.318,4.612,5.37,4.71),
                F(25.857,4.738,4.152,4.347),F(27.681,5.173,3.246,2.954),
                F(28.941,5.683,2.025,1.442),F(29.617,5.887,0,0)]
    }
    private var skin:Float {marine ? 255.1:255}
    private func pedal() {
        let guide=body
        let span=s.steps(28,72,173,327)
        let rows=(0...span).map{PanelShop.interpolate(guide,Float($0)/Float(span))}
        let growth:Float=marine ? 2.066:1
        s.shellMM(s.steps(12,26,53,109),span,foot,skin,tint:{p,n in
            let edge=1-smooth(0.35,1.334,p.y*growth)
            let top=smooth(0.42,7.726,p.y*growth)
            let head=smooth(11.37,25.05,p.z*growth)
            let side=self.mix(self.foot,self.face,top*(0.38+0.62*head))
            return self.mix(side,self.mantle,edge)*(0.91+0.081*n.y)
        }) {j,d in
            let a=rows[j]
            let y=max(-0.066,a.y+d.y*a.w)
            let ridge=smooth(-0.04,-0.44,d.y)
            let pad=smooth(-0.11,0.253,d.y)
            let rim=ridge*0.173+0.021*pad
            let grain=0.021*cos(1.173*a.x+0.441*d.y)
            let half=a.z*d.x*(1+rim+grain)
            return V(half,y,a.x)
        }
        let halo=marine ? V(-0.118,4.531,4.121):V(-0.197,9.414,-3.146)
        let size=marine ? V(3.959,3.241,5.153):V(9.467,7.146,12.673)
        s.lobeMM(halo,size,mantle,skin,n:s.steps(12,27,59,125))
        if !marine {
            s.lobeMM(V(-9.271,8.744,1.942),V(0.67,0.686,1.246),black,skin,n:s.steps(5,11,24,37))
        }
    }
    private func antenna(_ d:Float) {
        let n=s.steps(5,11,27,48)
        let base=marine ? V(1.98*d,2.876,10.312):V(2.469*d,8.062,24.865)
        let end=marine ? V(4.991*d,4.821,16.427):V(9.263*d,20.453,36.278)
        let line=end-base
        let scale:Float=marine ? 0.533:1
        let first=s.m.v.count
        let curve=V(0.827*d,0.734,-0.816)*scale
        s.spindleMM([F(base-line*0.13,0),F(base,1.641*scale),
                       F(base+line*0.218+curve*0.377,1.164*scale),F(base+line*0.548+curve,0.734*scale),
                       F(base+line*0.814+curve*0.754,0.569*scale),F(end,marine ? 0:0.717),
                       F(end+line*0.026,0)],face,256,n:n,per:s.steps(1,3,8,16))
        if !marine {
            s.lobeMM(end,V(0.927,0.927,1.34),face,256,axis:line,n:n)
            let iris=end+normalize(line+south*5.38)*0.814
            s.lobeMM(iris,V(0.738,0.722,0.816),eyes,257,axis:line,n:n)
            let lip=V(4.244*d,4.468,26.084)
            s.spindleMM([F(lip-V(d,0,1)*1.567,0),F(lip,0.943),
                           F(lip+V(2.398*d,0.831,2.481),0.604),
                           F(lip+V(4.373*d,0.623,4.943),0.411),F(lip+V(4.712*d,0.7,5.269),0)],
                        foot,256,n:n)
        } else {
            // These eyes sit at the bases, not at the free tips.
            s.lobeMM(base+V(1.228*d,0.72,0.893),V(0.372,0.373,0.451),eyes,257,n:n)
        }
        for i in first..<s.m.v.count {
            let p=s.m.v[i].p.xyz*1000
            let u=sat(dot(p-base,line)/dot(line,line))
            let a=marine ? u:(p.y<6 ? 0.163*smooth(26,31,p.z):u)
            s.m.v[i].p.w=a*a
            s.m.v[i].c.w=d
            if marine {s.m.v[i].n.w+=0.1}
        }
    }
    func build() {
        whorl()
        pedal()
        antenna(1);antenna(-1)
    }
}

// MARK: Habitat

extension Snail {
    var shape:Piece {marine ? .winkle:.ezo}
    var marine:Bool {self == .batillaria}
    var groundPiece:Piece {marine ? .redSlope:.snakeBank}
    var radius:Float {marine ? 0.047:0.108}
    var duration:Int {marine ? 5700:3970}
    func visible(_ w:World)->Bool {
        guard w.setting.coastline,let j=w.community.taxa.firstIndex(where:{$0.name==taxon}),
              w.community.values.indices.contains(j) else {return false}
        return w.community.values[j]>=0.072
    }

    struct Surface {
        let origin,x,y,z:V
        let scale,bounds:Float
        func site(_ angle:Float,_ radius:Float)->(V,V,V) {
            let right=x*cos(angle)+z*sin(angle)
            return (origin+right*radius,right,cross(right,y))
        }
    }
    // The northern snail grazes on a boulder beside the stream. The
    // southern species stays clear of the wharf on a damp tidal bench.
    static let inland:Surface={
        let anchor=CoilBank.stripe.at
        return Surface(origin:anchor,x:east,y:up,z:south,scale:1,bounds:0.75)
    }()
    static let strand:Surface={
        let p=Strand.seek(-16.241,0.193)
        let dx=P(0.081,0),dz=P(0,0.081)
        let y=normalize(V(Strand.height(p-dx)-Strand.height(p+dx),0.162,Strand.height(p-dz)-Strand.height(p+dz)))
        let x=normalize(cross(y,south))
        return Surface(origin:V(p.x,Strand.height(p)+0.012,p.y),x:x,y:y,z:cross(x,y),scale:0.833,bounds:0.245)
    }()
    var bed:Surface {marine ? Self.strand:Self.inland}
    func angle(_ w:World,_ f:Float)->Float {
        let u=(Float(w.tick%duration)+f-1)/Float(duration)
        return (marine ? 2.894:0.175)+u*tau+0.028*sin(u*tau*11)
    }
    func pose(_ w:World,_ f:Float)->F {
        let t=(Float(w.tick%480)+f-1)/480*tau
        let wave=sin(7*t+0.732*sin(3*t))
        let reach=0.626*cos(3*t)+0.371*cos(9*t+0.383)
        let turn=0.157*wave+0.066*sin(11*t)
        let sway=0.796*sin(5*t+1.521)+0.201*sin(17*t)
        return F(turn,reach,sway,t*16)
    }
    func place(_ m:Mesh,_ w:World,_ f:Float,_ active:Bool) {
        guard w.setting.coastline else {return}
        let b=bed,theta=angle(w,f)
        let (p,x,z)=b.site(theta,radius)
        let white=V(repeating:1)
        m.pose()
        m.fit(groundPiece,b.origin,b.x*b.scale,b.y*b.scale,b.z*b.scale,white,
              size:marine ? 0.195:0.751,bounds:b.bounds,
              phase:active ? -1:0,wind:radius,offset:b.scale,info:theta)
        if !active {return}
        let a=pose(w,f)
        m.fit(shape,p,x,b.y,z,white,size:marine ? 0.038:0.065,
              bounds:marine ? 0.031:0.053,phase:a.x,wind:a.y,offset:a.z,info:a.w)
    }
    func views(_ w:World,_ f:Float)->[Camera] {
        let b=bed
        let (p,x,z)=b.site(angle(w,f),radius)
        let yaw=atan2(z.x,z.z)
        let middle=p+b.y*(marine ? 0.0054:0.018)
        let head=p+z*(marine ? 0.011:0.028)+b.y*(marine ? 0.0041:0.0138)
        let shell=middle-z*(marine ? 0.008:0.003)
        let side:Float=marine ? -1:1
        let wide=yaw+side*1.311
        let close=yaw+(marine ? 0.228:-0.35)
        return [
            Camera(center:middle,yaw:wide,pitch:0.284-dot(b.y,dir(wide)),radius:marine ? 0.039:0.073),
            Camera(center:head+x*pose(w,f).x*0.01,yaw:close,pitch:(marine ? 0.412:0.13)-dot(b.y,dir(close)),radius:marine ? 0.026:0.048),
            Camera(center:shell,yaw:yaw+(marine ? 2.125:1.582),pitch:marine ? 0.793:0.397,radius:marine ? 0.035:0.061)
        ]
    }
}
