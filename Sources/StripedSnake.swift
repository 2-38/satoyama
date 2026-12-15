import Foundation
import simd

// Elaphe quadrivirgata. Four longitudinal markings, a pale jaw, round
// scales around the eye and a broad lower contact strip. The reference
// length here follows the winding dorsal midline of an adult illustration.
// https://www.cgr.mlit.go.jp/ootagawa/Bio/amphi/index440.htm
// https://www.pref.kyoto.jp/kankyo/rdb2002/bio/db/craw0008.html
struct StripedSnake {
    let s:PanelShop
    private let ink=rgb(0x312922)
    private let cream=rgb(0xf3e596)
    private let olive=rgb(0x917441)
    private let earth=rgb(0x72543e)
    init(_ m:Mesh,_ level:Int) {s=PanelShop(m,level)}
    private func mix(_ a:V,_ b:V,_ t:Float)->V {a+(b-a)*t}

    // The resting loops end along +Z. Only the forward 17 cm can rise.
    private let guide:[F]=[
        F(-58,-112,0,0),F(-1,-141,0,0),F(66,-164,0,0),F(131,-160,0,0),F(169,-128,0,0),
        F(185,-76,0,0),F(186,-24,0,0),F(169,8,0,0),F(139,24,0,0),F(112,27,0,0),
        F(87,18,0,0),F(74,-7,0,0),F(70,-50,0,0),F(51,-78,0,0),F(24,-91,0,0),
        F(-31,-82,0,0),F(-88,-73,0,0),F(-137,-92,0,0),F(-173,-68,0,0),F(-179,-26,0,0),
        F(-153,7,0,0),F(-125,21,0,0),F(-96,20,0,0),F(-76,10,0,0),F(-61,-8,0,0),
        F(-40,-26,0,0),F(-21,-27,0,0),F(-5,-17,0,0),F(0,0,0,0)
    ]
    private func width(_ u:Float)->Float {
        let near=smooth(0,0.212,u)
        let start=0.978+near*9.673
        let mass=2.731*sin(.pi*u)+0.148*cos(13.4*u)
        let taper=smooth(0.657,1,u)
        return start+mass-taper*1.751
    }
    // z, height of centre, radius across, half depth in mm. Insert extra
    // cross sections along the jaw and keep the tail point collapsed.
    private let skull:[F]=[
        F(0,8.483,9.01,8.472),F(37.5,8.483,8.561,7.938),F(72,8.483,8.014,7.59),
        F(104,8.483,7.795,7.318),F(118,8.483,7.521,6.941),
        F(127,8.483,8.228,7.052),F(132,8.884,9.278,7.397),
        F(136.81,9.322,9.83,7.781),F(142.41,9.653,9.764,7.828),
        F(147.44,9.974,9.018,7.236),F(152.897,10.176,8.166,6.692),
        F(157.729,10.22,7.043,6.058),F(162.51,10.659,5.72,4.812),
        F(165.99,10.635,4.183,3.471),F(167.172,10.249,2.654,2.02),F(167.824,10.318,0,0)
    ]
    private struct Ring {
        let p:V
        let axis:V
        let width,high,mm:Float
    }
    private func rings()->[Ring] {
        let stride=s.steps(2,5,16,44)
        let span=(guide.count-1)*stride
        let n=s.steps(2,6,16,43)*(skull.count-1)
        let trail=(0...span).map{j->P in
            let a=PanelShop.interpolate(guide,Float(j)/Float(span))
            return P(a.x,a.y)
        }
        var sizes=[Float](repeating:0,count:span+1)
        for i in 1...span {sizes[i]=sizes[i-1]+length(trail[i]-trail[i-1])}
        let total=sizes[span]
        var rows=[Ring]()
        rows.reserveCapacity(span+n+1)
        for i in 0..<span {
            let p=trail[i]
            let tangent=normalize(trail[i+1]-trail[max(0,i-1)])
            let width=width(sizes[i]/total)*smooth(0,1.49,sizes[i])
            let high=width*(0.916+0.024*smooth(0.73,1,sizes[i]/total))
            let tail=1-smooth(0,0.032,sizes[i]/total)
            let local=V(p.x,high*0.967+0.484*tail,p.y)
            rows.append(Ring(p:local,axis:V(tangent.y,0,-tangent.x),width:width,high:high,mm:sizes[i]-total))
        }
        for i in 0...n {
            let section=PanelShop.interpolate(skull,Float(i)/Float(n))
            rows.append(Ring(p:V(0,section.y,section.x),axis:east,
                             width:section.z,high:section.w,mm:section.x))
        }
        return rows
    }
    private func marks(_ p:V)->P {
        let e=P((p.z-151.7)*0.327,(p.y-11.43)*0.377)
        let pit=P((p.z-162.38)*1.621,(p.y-11.528+0.017*(p.z-162))*2.48)
        return P(length(e),length(pit))
    }
    private func lip(_ z:Float)->Float {
        6.184+0.061*(z-145)+0.0191*pow(max(0,z-156.93),2)
    }
    private func surface(_ r:Ring,_ d:P)->V {
        let skull=smooth(121,135,r.mm)
        let flatten=1-0.177*skull*smooth(0.721,0.993,d.y)
        let jaw=1-0.161*skull*smooth(0.476,0.97,-d.y)
        let side=1+0.122*skull*smooth(0.195,0.677,-d.y)
        let y=max(-0.089,r.p.y+r.high*d.y*jaw*flatten)
        let x=r.width*d.x*side
        var a=V(r.p.x,y,r.p.z)+r.axis*x
        guard r.mm>117 else {return a}
        let q=marks(a)
        let cleft=(1-smooth(0.076,0.573,abs(y-lip(a.z))))*smooth(132,145,r.mm)
        let nares=0.472*(1-smooth(0.52,1.162,q.y))
        let socket=1.023*(1-smooth(0.612,1.023,q.x))
        let edge=1-smooth(0.022,0.317,abs(1.071-q.x))
        let brow=smooth(11.917,14.12,a.y)*(1-smooth(0.773,1.767,q.x))
        let amount=0.168*edge+0.645*brow-nares-socket-0.416*cleft
        a.x+=smooth(1.078,3.021,abs(x))*(x>0 ? 1:-1)*amount
        a.z-=0.271*cleft
        return a
    }
    private func color(_ z:Float,_ a:Float,_ p:V)->V {
        let under=smooth(1.836,2.319,a)
        let back=mix(olive,earth,0.356+0.284*sin(z*0.093))
        var c=mix(back,cream,under)
        let warp=0.011*sin(z*0.141)+0.007*cos(z*0.698)
        let d=min(abs(a-(0.467+warp)),abs(a-(1.342-warp)))
        let stripe=(1-smooth(0.086,0.16,d))*(1-smooth(87,140,z))
        c=mix(c,ink,stripe)
        if z<117 {return c}
        let cheek=smooth(123,137,z)
        let line=lip(z)
        let edge=p.y-line
        let band=abs(p.y-(line+3.584+0.071*(p.z-135)))
        let mask=(1-smooth(0.557,1.314,band))*smooth(121.4,137.11,z)
        let nose=1-smooth(150.787,152.661,z)
        c=mix(c,cream,0.867*smooth(4.272,1.318,edge)*cheek)
        c=mix(c,ink*0.762,mask*nose)
        let q=marks(p)
        let nares=1-smooth(0.714,1.341,q.y)
        let socket=1-smooth(0.831,1.132,q.x)
        let jaw=(1-smooth(0.099,0.346,abs(edge)))*smooth(132,145,z)
        c=mix(c,mix(olive,cream,0.786),0.644*(1-smooth(0.047,0.279,abs(q.x-1.19))))
        c=mix(c,ink*0.254,max(socket,nares,jaw))
        return c
    }
    func body() {
        let rows=rings(),n=s.steps(11,27,58,124)
        let start=s.m.v.count
        s.shellMM(n,rows.count-1,olive,244) {j,d in
            self.surface(rows[j],d)
        }
        let phi=(0..<n).map{i->Float in
            let a=Float(i)*tau/Float(n)-Float.pi*0.5
            return abs(atan2(sin(a),cos(a)))
        }
        for i in start..<s.m.v.count {
            let j=i-start-1
            let row=rows[j<0 ? 0:min(rows.count-1,j/n+1)]
            let t=j<0 ? 0:phi[j%n]
            let hue=color(row.mm,t,s.m.v[i].p.xyz*1000)
            s.m.v[i].p.w=t
            s.m.v[i].c=F(hue,row.mm)
        }
        for side:Float in [-1,1] {
            let p=V(7.271*side,11.432,151.711)
            let axis=normalize(V(side*0.936,0.256,0.247))
            s.lobeMM(p,V(repeating:2.661),ink,245,axis:axis,n:s.steps(9,19,36,73))
        }
    }
    func tongue() {
        let n=s.steps(5,9,17,28)
        let red=rgb(0x461225)
        let start=[F(0,9,160,0),F(0,9.2,164,0.784),F(0,9.46,169,0.733),F(0,9.341,174,0.617),
                   F(0,9.025,180,0.54),F(0,8.911,183,0.521),F(0,8.667,184.35,0)]
        s.spindleMM(start,red,246,flatten:0.739,n:n)
        for sign:Float in [-1,1] {
            let path=[F(0,9.125,181.3,0),F(sign*0.184,8.973,182.41,0.348),
                      F(sign*0.729,8.441,185.839,0.266),F(sign*2.073,8.713,191.658,0.168),
                      F(sign*2.341,8.794,194.718,0)]
            s.spindleMM(path,red*0.82,246,n:n)
        }
    }
    func build() {body();tongue()}
}

// MARK: Habitat

extension StripedSnake {
    // Flatten only the basking patch. Store the nearest resting loop in
    // the rock mesh so daylight still gives the belly a contact shadow
    // when the sun map spans the entire village.
    func bank() {
        let n=s.steps(13,47,183,392),k=s.steps(9,34,125,253)
        let origin=s.m.v.count
        s.shellMM(n,k,rgb(0x998873),247) {j,d in
            let t=Float(j)/Float(k)
            let w=atan2(d.x,d.y)
            let r=min(1,t*4.3)*(1-1.25*max(0,t-0.2))
            let rough=sin(6*w+0.7)+0.61*cos(15*w-0.64)+0.23*cos(33*w+0.52)
            let varR=(1+rough*0.078*r)*r
            let x=581*d.x*varR,z = -503*d.y*varR
            let seams=sin(0.087*x+0.053*z)+cos(0.049*x-0.021*z)
            let y = -159*(1-smooth(0.109,0.493,t))
            let ripple=13.3*sin(4*w+0.17)+12.51*rough+2.8*seams
            let drop=smooth(0.239,0.538,length(P(x,z))*0.001)
            return V(x,y+drop*(ripple-36),z)
        }
        let rest=(0...104).map{i->V in
            let t=Float(i)/104
            let q=PanelShop.interpolate(guide,t)
            return V(q.x,q.y,width(t))
        }
        for i in origin..<s.m.v.count {
            let a=s.m.v[i].p
            if a.y < -0.003 || abs(a.x)>0.259 || abs(a.z)>0.238 {continue}
            let q=P(a.x,a.z)*1000
            var edge:Float=41
            for j in 1..<rest.count {
                let p=rest[j-1],b=rest[j]
                if abs(q.x-p.x)>74 || abs(q.y-p.y)>74 {continue}
                let d=P(b.x-p.x,b.y-p.y)
                let delta=q-P(p.x,p.y)
                let t=sat(dot(d,delta)/max(0.001,dot(d,d)))
                edge=min(edge,length(delta-d*t)-p.z-(b.z-p.z)*t)
            }
            s.m.v[i].p.w=1-smooth(-8,18,edge)
        }
    }
}

enum CoilBank:CaseIterable {
    case stripe
    var taxon:String {"Elaphe quadrivirgata"}
    static let shelf=P(2.046,19.47)
    var at:V {pos(Self.shelf)+up*0.094}
    var yaw:Float {-0.44}
    func visible(_ w:World)->Bool {
        guard let j=w.community.taxa.firstIndex(where:{$0.name==taxon}),
              w.community.values.indices.contains(j) else {return false}
        return w.community.values[j]>=0.072
    }
    func pose(_ w:World,_ fraction:Float)->F {
        let turns=(Float(w.tick%180)+fraction-1)/180
        let t=turns*tau
        let lift=smooth(-0.81,0.79,cos(3*t+1.27))
        let turn=0.214*sin(t*2)+0.146*sin(5*t+0.471)*lift
        let pitch=0.147+0.235*lift+0.036*sin(4*t)
        // Two strokes, then a long rest. Time is always in simulation ticks.
        let beat=turns*6
        let u=beat-floor(beat)
        let pulse=smooth(0.203,0.262,u)*(1-smooth(0.436,0.508,u))
        let reach=pulse*(1-0.49*(1-smooth(0.012,0.047,abs(u-0.332))))
        return F(turn,pitch,reach,sin(t*42)*reach)
    }
    func place(_ m:Mesh,_ w:World,_ f:Float,_ active:Bool) {
        m.pose(at,yaw)
        let white=V(repeating:1),b=pose(w,f)
        m.fit(.snakeBank,.zero,east,up,south,white,size:0.716,bounds:0.75,phase:active ? 1:0)
        if active {
            m.fit(.stripe,.zero,east,up,south,white,
                  size:0.396,bounds:0.292,phase:b.x,wind:b.y,offset:b.z,info:b.w)
        }
    }
    // Two tangent arcs preserve the length of the free neck. The first
    // leaves the ground, the second levels the head along the new bearing.
    // Kept in lockstep with snakePoint() in Instances.msl.
    func point(_ b:F,_ p:V)->V {
        let a=length(P(b.x,b.y)),side=V(b.x,b.y,0)/a
        let r=0.081/a
        let u=min(p.z,0.081)/r
        let origin=V(0,0.008483,0)
        var center=origin+r*(side*(1-cos(u))+south*sin(u))
        let tangent=side*sin(u)+south*cos(u)
        let right=normalize(cross(up,tangent)),forward=cross(right,up)
        let entry=asin(tangent.y)
        let radius:Float=0.042/max(0.00001,entry)
        let beta=entry-min(0.042,max(0,p.z-0.081))/radius
        if p.z>0.081 {
            center+=forward*(radius*(sin(entry)-sin(beta)))
            center+=up*(radius*(cos(beta)-cos(entry)))
        }
        center+=forward*max(0,p.z-0.123)
        return center+right*p.x+(up*cos(beta)-forward*sin(beta))*(p.y-origin.y)
    }
    func views(_ w:World,_ f:Float)->[Camera] {
        let b=pose(w,f)
        let ahead=dir(yaw),eastward=cross(up,ahead)
        let face=point(b,V(0,0.01,0.157))
        let head=at+ahead*face.z+up*face.y+eastward*face.x
        return [
            Camera(center:at-ahead*0.002+up*0.013,yaw:yaw+0.62,pitch:0.776,radius:0.433),
            Camera(center:head,yaw:yaw+0.893+b.x,pitch:0.249,radius:0.068),
            Camera(center:at-ahead*0.048+up*0.01,yaw:yaw+2.314,pitch:0.359,radius:0.193)
        ]
    }
}
