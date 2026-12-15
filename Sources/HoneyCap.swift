import Foundation
import simd

// Ringless honey fungus under a riverside tree. Cap, gill edges and
// stipes use millimetres and share sockets. No ring or artificial collar.
// https://www.pref.ishikawa.lg.jp/ringyo/kinoko/data/naratakemodoki.html
// https://hanamokusanpo.jp/other_book/39283
struct HoneyCap {
    let s:PanelShop
    let young:Bool
    init(_ m:Mesh,_ level:Int,_ bud:Bool) {s=PanelShop(m,level);young=bud}
    let honey=rgb(0xc88946),straw=rgb(0xf6d5ac),brown=rgb(0x774328)

    // Match wet, wavy margins using a single periodic curve for both
    // sides. Shorter, intercalated gills stop before reaching the stipe.
    func spot(_ a:Float,_ t:Float,_ side:Float)->V {
        let theta=a+0.023*t*sin(3*a-0.37)
        let a1=sin(3*theta+0.566)+0.491*cos(7*theta)
        let a2=sin(11*theta-0.86)+0.53*cos(16*theta-1.2)
        let ripple=0.33*sin(19*theta+1.46)+0.112*sin(53*theta)
        let r:Float=(young ? 21.415:27.225)+1.386*a1+0.51*a2
        let tilt=(1.53*a1+0.481*a2)*t*t
        let edge=ripple*pow(t,6)
        let w=t*r+edge*0.413
        let arc=pow(max(1-t*t,0),0.718)
        let groove=young ? -7.863*t*t:1.366*exp(-22*t*t)-1.461*exp(-10*(t-0.786)*(t-0.786))
        let crown=(young ? 9.918:5.478)*arc+groove
        let q:Float=young ? 4.546:3.686
        let thickness=side*q*sqrt(max(1-t*t,0))
        return dir(a)*w+up*(crown+edge+tilt+thickness)
    }
    func hood() {
        let n=s.steps(13,39,102,256),span=s.steps(6,14,37,95)*2
        let head=young ? rgb(0xa96a31):honey
        s.shellMM(n,span,head,276,tint:{p,normal in
            let t=smooth(-0.192,0.334,normal.y)
            return self.straw*(1-t)+head*t
        }) {i,h in
            let v=Float(i)*Float.pi/Float(span)
            let radius:Float=i==0 || i==span ? 0:sin(v)
            return spot(atan2(h.x,-h.y),radius,i<span/2 ? -1:1)
        }
        if s.level>0 {folds()}
        if s.level>1 {scales()}
    }
    func folds() {
        let count=s.steps(0,29,57,114)
        let n=s.steps(3,4,7,12)
        let rows=s.steps(1,7,15,27)
        for j in 0..<count {
            let k=Float(j)
            let a=k*tau/Float(count)
            let second=s.level==3 && j%2==1
            let bend:Float=second ? 0.013:0.016
            let inset:Float=second ? 0.46+0.081*sin(5.38*k):0.111
            let end:Float=0.952+0.026*sin(2.861*k)
            let tint=straw*(second ? 0.912:0.957+0.057*sin(k*2.477))
            let start=s.m.v.count
            s.shellMM(n,rows,tint,277) {i,h in
                let v=Float(i)/Float(rows)
                let t=inset+(end-inset)*v
                let angle=a+t*(sin(7*a)*0.041-0.15)+bend*sin(t*10.15+4*a)
                let p=spot(angle,t,-1)
                let tip:Float=i==0 || i==rows ? 0:1
                let w=(second ? 0.116:0.214)*(0.493+0.546*t)*tip
                let inside=second ? 0:1-smooth(0.111,0.43,t)
                let belly=(second ? 1.227:1.638)*sin(t*Float.pi)
                let height=(0.616+belly+1.642*inside)
                let z=h.y*height*tip
                let r=w*h.x*(1.167+0.211*h.y)
                let x=cross(up,dir(angle))
                return p+x*r+up*(z-height+0.361)
            }
            // Distance down the ridge controls light reaching the folds.
            for id in start..<s.m.v.count {
                let n=s.m.v[id].n.xyz
                s.m.v[id].p.w=0.5-0.5*n.y
                s.m.v[id].c.w=k
            }
        }
    }
    func scales() {
        var rng=RNG(seed:young ? 971:341)
        let count=s.steps(0,0,126,496)
        let steps=s.steps(4,4,6,11)
        for i in 0..<count {
            let d=Float(i)*2.399963+rng.r(-0.08,0.08)
            let t=rng.r(0.033,0.78)
            let l=dir(d)
            let p=spot(d,t,1)
            let next=spot(d,t+0.018,1)
            let v=rng.r(0.147,0.316)*(1-0.648*t)
            let r=V(v,v*0.794,rng.r(0.341,0.821))
            let needle=normalize(next-p+up*rng.r(0.09,0.36))
            let tone=brown*rng.r(0.786,1.474)
            s.lobeMM(p+up*(0.22*v),r,tone,278,axis:needle,vertical:normalize(up+l),n:steps)
        }
    }
}

struct Fruiting {
    let p,y:V
    let turn,scale:Float
    let early:Bool
    var x:V {normalize(cross(y,dir(turn)))}
    var z:V {cross(x,y)}
    var tip:V {p+y*((early ? 8.41:4.713)*scale)}
    var knee:V {p-y*(14.258*scale)}
    var base:V {V(p.x*0.414,-19.613,p.z*0.414)}
    var capRadius:Float {scale*(early ? 25:31.41)}

    static let group:[Fruiting]={
        let center=Fruiting(p:V(0,104,0),y:normalize(V(0.212,1,0.036)),
                             turn:1.663,scale:1.042,early:false)
        var reach=[center]
        for j in 0..<7 {
            let t=Float(j)
            let theta=(t+0.159)*tau/7
            let d=dir(theta)
            let k:Float=0.699+0.146*sin(t*8.661+2.139)
            let h:Float=57.184+14.142*sin(t*2.518)+14.836*k
            let h1:Float=j==1 ? 94.1:h
            let p=d*(57.19+1.095*sin(3.653*t))+up*h1
            let y=normalize(up+d*(0.313+0.194*sin(t*6.517)))
            reach.append(Fruiting(p:p,y:y,turn:1.462+t*2.392,scale:k,early:j==3 || j==6))
        }
        for j in 0..<6 {
            let t=Float(j)
            let theta=(t+0.711)*tau/7
            let d=dir(theta)
            let c=d*(91.83-5.381*cos(3.581*t))
            let p=c+up*(39.643+12.754*sin(4.625*t))
            reach.append(Fruiting(p:p,y:normalize(up+d*0.633),turn:0.235+t*1.041,
                                   scale:0.471+0.086*cos(t*5.213),early:true))
        }
        return reach
    }()
    static func stem(_ m:Mesh,_ level:Int) {
        let s=PanelShop(m,level)
        let n=s.steps(4,7,14,36)
        for node in group {
            let r=4.513*node.scale
            let arch=(node.base+node.knee)*0.5-up*7+east*(2.337*cos(node.turn))
            let root=node.base
            let path=[F(root-up*13,0),F(root,r*1.431),F(arch,r*1.077),
                      F(node.knee,r*0.826),F(node.tip-node.y*r,r*1.097),F(node.tip,0)]
            s.spindleMM(path,rgb(0xe4bc95),279,n:n,per:s.steps(1,2,6,14))
        }
    }
}

// MARK: Habitat

struct Ringless {
    static let bed=P(-2.314,-19.912)
    // A narrow patch uses the tangent plane of the wooded bank. Offset
    // adjoining patches in height so their stems are buried independently.
    static func mulch(_ m:Mesh) {
        m.pose()
        for j in 0..<11 {
            let a=Float(j)*2.399963
            let d=dir(a)*sqrt(Float(j))*0.132
            let p=bed+P(d.x,d.z)
            let z=dir(11.377*a)
            let y=normalize(V(-0.052*cos(2*p.x)*cos(1.1*p.y),1,0.0286*sin(2*p.x)*sin(1.1*p.y)))
            let x=normalize(cross(y,z))
            let k:Float=1-0.226*abs(sin(3.58*a))
            let c:Float=0.938+0.113*sin(2.613*a)
            m.fit(.leafMould,pos(p),x*k,y*k,cross(x,y)*k,V(c,c,c),size:k*0.284,bounds:k*0.218)
        }
    }

    static func litter(_ m:Mesh,_ level:Int) {
        let s=PanelShop(m,level)
        var rng=RNG(seed:587371)
        var dew=RNG(seed:812)
        for i in 0..<27 {
            let t=Float(i)
            let a=t*2.399963+rng.r(-0.12,0.12)
            let hue=rng.r(0.71,1.2)
            let color=rgb([0x966337,0x855834,0x5e4424,0xa56c26,0x714721,0x83542d,0x91642f][i%7])*hue
            let stem=dir(rng.r(0,tau))
            let side=cross(up,stem)
            let length=rng.r(0.018,0.038)
            let p=dir(a)*(0.145*sqrt(t/27))+up*rng.r(-0.006,0.011)
            let turn=rng.r(0.114,0.336)
            let width=rng.r(0.589,0.674)
            if level==0 && i%3 != 0 {continue}
            m.mapleBlade(max(1,level),stem,side,up,p,color,width,length,turn,false,&dew)
            if level>0 {
                let root=p-stem*(length*0.626)-up*0.008
                let knee=p-(p-root)*0.512+side*0.001
                m.rod(root,knee,0.000263,0.000368,color,66,4)
                m.rod(knee,p,0.000368,0.000512,color,66,4)
            }
        }
        if level==0 {return}
        let span=s.steps(3,3,6,13)
        for i in 0..<118 {
            let a=Float(i)*2.399963+rng.r(-0.43,0.43)
            let at=dir(a)*sqrt(Float(i)/118)*140-up*5.39
            let theta=rng.r(0,tau)
            let d=dir(theta)
            let x=cross(up,d)
            let w=rng.r(3,9.434),h=rng.r(8.17,17.27),l=rng.r(5.95,17.272)
            let color=rgb([0x927453,0x786647,0xb09774,0x84804d][i%4])*rng.r(0.853,1.059)
            s.shellMM(s.steps(3,4,8,15),span,color,280) {j,r in
                let t=Float(j)*Float.pi/Float(span)
                let side=atan2(r.y,r.x)
                let split=1+0.121*sin(4*side+3*t)+0.136*cos(3*side-theta)
                let kink=1+0.218*cos(3*t+theta)
                let q=(x*(r.x*w)+up*(r.y*h))*sin(t)
                return at+q*(split*kink)-d*(l*cos(t))
            }
        }
    }
    static let season=5...9
    static let taxon="Desarmillaria tabescens"
    func visible(_ w:World)->Bool {
        guard Self.season.contains(w.month),
              let i=w.community.taxa.firstIndex(where:{$0.name==Self.taxon}),
              w.community.values.indices.contains(i) else {return false}
        return w.community.values[i]>=0.072
    }
    func place(_ m:Mesh,_ w:World,_ amount:Float) {
        guard Self.season.contains(w.month) else {return}
        let white=V(repeating:1)
        for i in 0...min(2,Int(amount*4.4)) {
            let theta=Float(i)*2.417
            let size:Float=i==0 ? 1:0.628
            let p=Self.bed+P(i==0 ? 0:-0.079,i==0 ? 0:i==1 ? 0.216:-0.211)
            m.pose(pos(p),theta)
            m.fit(.stipes,.zero,east*size,up*size,south*size,white,size:size*0.127,bounds:size*0.137)
            for node in Fruiting.group {
                let scale=size*node.scale
                let shade=0.958+0.056*sin(node.turn)
                let color=V(shade,shade+0.058*cos(node.turn),shade+0.032*sin(node.turn))
                let piece:Piece=node.early ? .honeyButton:.honeyCap
                m.fit(piece,node.p*(size*0.001),node.x*scale,node.y*scale,node.z*scale,color,
                      size:scale*0.052,bounds:scale*0.033)
            }
        }
    }
    func views(_ w:World,_ f:Float)->[Camera] {
        let bed=pos(Self.bed)
        let top=bed+Fruiting.group[0].p*0.001
        let gill=bed+Fruiting.group[2].p*0.001
        return [
            Camera(center:top,yaw:1.844,pitch:0.798,radius:0.091),
            Camera(center:gill,yaw:1.773,pitch:-0.464,radius:0.045),
            Camera(center:bed+up*0.063,yaw:1.221,pitch:0.334,radius:0.242)
        ]
    }
}
