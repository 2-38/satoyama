import Foundation
import simd

// Bellis perennis. A basal rosette and leafless, hairy peduncle; the
// white ligules close over the disc, leaving their pink undersides out.
// https://www.nzflora.info/factsheet/taxon/Bellis-perennis.html
// https://fermanagh.bsbi.org/bellis-perennis-l
struct Bellis {
    let s:PanelShop
    let white=rgb(0xfffbef),disc=rgb(0xe79708),yellow=rgb(0xffc51a)
    let bract=rgb(0x587229),green=rgb(0x498529)
    init(_ mesh:Mesh,_ level:Int) {s=PanelShop(mesh,level)}
    static let crown=V(6.32,106.25,-4.68)

    func rosette(_ flowering:Bool) {
        for j in 0..<13 {
            let i=Float(j),angle=2.399963*i
            let d=dir(angle),x=cross(up,d)
            let len=35.749+10.37*cos(i*6.748)+0.786*i
            let side=4.987+0.052*len
            let knee=0.293+0.063*i
            let color=green*(0.84+0.216*sin(i*3.63))
            s.skin(s.steps(3,7,15,31),s.steps(7,12,26,53),up,color,274) {u,t in
                let h=2*u-1
                let v=t-0.109*h*h*smooth(0.668,1,t)
                let bowl=pow(max(sin(2.756*v),0),0.673)
                let fan=smooth(0.318,0.689,v)*bowl
                let notch=0.976+0.071*sin(52.2*v+i+2*h)
                let w=(0.173+1.029*fan)*side*notch
                let curve=(h*h*1.667-0.589*exp(-34*h*h)+0.482*sin(18*v+h))*fan
                let blade=sin(v*2.619)*knee*13.28+v*2.37+9.527
                let lift=blade-39.413*(1-smooth(0,0.465,v))
                return (up*(lift+curve)+d*(v*len)+x*h*w)*0.001
            }
        }
        if !flowering {return}
        let hub=Bellis.crown
        let path=[F(0,-36,0,0),F(0,-10,0,0.926),F(2.91,39.88,-5.356,0.914),
                  F(6.328,82.83,-6.097,0.866),F(hub-up*3.191,1.086),F(hub,0)]
        s.spindleMM(path,bract,264,n:s.steps(4,8,15,28),per:s.steps(1,4,10,19))
        if s.level>=2 {
            let n=s.steps(0,0,98,531)
            for j in 0..<n {
                let f=0.294+Float(j)/Float(n)*0.642
                let node=PanelShop.interpolate(path,f)
                let d=dir(Float(j)*2.399963)
                let p=node.xyz+d*(node.w*0.944)
                let q=p+up*(0.381+0.096*sin(Float(j)))+d*0.261
                s.spindleMM([F(p-d*0.15,0),F(p,0.032),F(q,0)],rgb(0xb3bb83),266,n:4)
            }
        }
    }
    func ligules() {
        let n=s.steps(4,7,14,22)
        s.lobeMM(-up*1.364,V(3.776,3.784,1.974),bract,264,axis:up,n:n)
        for j in 0..<13 {
            let d=dir(Float(j)*tau/13)
            let x=cross(up,d)
            s.skin(s.steps(2,4,8,16),s.steps(3,6,11,22),-up,bract,274) {u,t in
                let h=2*u-1
                let width=1.091*(1.044-t*t*t)
                let y = -3.321+2.893*t-0.391*h*h-0.392*sin(6*t)
                return (up*y+d*(0.732+3.272*t)+x*h*width)*0.001
            }
        }
        // One complete tier at every distance, then a second offset
        // row. Each blade keeps an exact, binary-representable ordinal.
        for j in 0..<(s.level==0 ? 18:36) {
            let p=(j%18)*2+j/18
            let phi=Float(p)*tau/36
            let d=dir(phi),x=cross(up,d)
            let v=Float(j)
            let len=7.221+0.666*sin(4.216*v)+0.497*cos(7.421*v)
            let sway=0.48*sin(v*0.532)
            let slope:Float=p%2==0 ? -0.281:1.661
            let tone=white*(0.936+0.064*sin(phi*5.454))
            s.skin(s.steps(3,5,11,21),s.steps(4,10,23,47),up,tone,275+Float(p)/128) {u,t in
                let h=2*u-1
                let y=t*(slope+0.841*cos(v*4.117))-0.472*sin(5.617*t)
                let z=0.781*pow(h,4)+0.203*sin(8.563*h+phi)+0.093*cos(16*h)
                let r=3.226+len*t-z*smooth(0.804,1,t)
                let radius=0.23+0.652*pow(sin(t*2.473),0.787)
                let curl=0.173*h*h+0.121*h*sin(t*7.118+v)+0.038*sin(13*h)
                let pos=d*r+up*(y+curl)+x*(radius*h+sway*t*t)
                return pos*0.001
            }
        }
    }
    func head() {
        ligules()
        let count=s.steps(0,55,144,216)
        s.lobeMM(up*0.514,V(3.426,3.426,1.914),disc,266,axis:up,n:s.steps(7,9,16,31))
        for j in 0..<count {
            let i=Float(j),q=(i+0.46)/Float(count)
            let d=dir(i*2.399963),radius=sqrt(q)
            let h=cos(i*5.361)
            let axis=normalize(up+d*radius*1.219)
            let x=cross(up,d),y=cross(axis,x)
            let p=d*(radius*3.227)+up*(1.883-1.026*q)
            let k=0.218+0.031*h
            let span=s.steps(1,3,6,10)
            let tubes=s.steps(4,6,10,22)
            let gold=yellow*(0.873+0.117*sin(i*3.561)+0.099*radius)
            s.shellMM(tubes,span+1,gold,266) {j,f in
                let t=Float(min(j,span))/Float(span)
                let notch=pow(0.5+0.5*cos(5*atan2(f.y,f.x)),2)
                let cone=t*t*(0.486+0.205*notch)
                let w=k*(j==0 || j>span ? 0:0.537+cone)
                let len=t*(1.062+0.064*h)+(j>span ? -0.251:0.203*notch*t*t)
                return p+axis*len+(x*f.x+y*f.y)*w
            }
            if q>0.138 && s.level>1 {
                let tip=p+axis*1.083
                let color=j%3==0 ? rgb(0xdd7408):rgb(0xffdc45)
                s.lobeMM(tip,V(0.071,0.085,0.255),color,266,axis:axis,n:s.steps(4,4,5,9))
                if s.level==3 {
                    for side:Float in [-1,1] {
                        let fillet=normalize(axis+y*(1.532*side))
                        let ball=tip+axis*0.216+fillet*0.064
                        s.lobeMM(ball,V(0.041,0.039,0.126),rgb(0xffd72e),266,axis:fillet,n:5)
                    }
                }
            }
        }
    }
}

// MARK: Habitat

struct BankDaisy {
    static let site=P(stream(-14.571)-2.957,-14.571)
    // Fill the short sward between rosettes. Blades cut the rims of the
    // patches as well; the grass is shorter at the crown of each plant.
    static func turf(_ m:Mesh,_ patch:P,_ spread:Float,_ length:Float=1) {
        var rng=RNG(seed:167203)
        m.pose()
        for j in 0..<464 {
            let i=Float(j)
            let angle=i*2.399963+rng.r(-0.111,0.111)
            let v=sqrt(i/464)*spread
            let p=patch+P(v*sin(angle),v*cos(angle))
            let scale=rng.r(0.347,0.835)
            let roots=0.853+0.154*sin(21*p.y+3.72*p.x)*cos(p.y*23-9.32*p.x)
            let height=rng.r(0.681,1.217)*(0.782+0.356*v/spread)*roots*length
            let stem=dir(angle)
            let color=V(rng.r(0.547,0.939),rng.r(0.771,1.079),rng.r(0.591,0.783))
            let d=V(0.052*cos(2*p.x)*cos(p.y*1.1),0,-0.0286*sin(2*p.x)*sin(p.y*1.1))
            func slope(_ h:V)->V {(h+up*dot(d,h))*scale}
            m.fit(.undergrass,pos(p)-up*0.004,slope(cross(up,stem)),up*height,slope(stem),color,
                  size:0.082*height,bounds:0.276,phase:angle,wind:0.0021)
        }
    }
    static let clump=P(stream(-13.214)-2.99,-13.214)
    static let bloom=3...9
    func visible(_ w:World)->Bool {
        guard let j=w.community.taxa.firstIndex(where:{$0.name=="Bellis perennis"}),
              w.community.values.indices.contains(j) else {return false}
        return w.community.values[j]>=0.072 && Self.bloom.contains(w.month)
    }
    // This is a daylight response, not a fixed extra animation clock.
    // Overcast weather attenuates the response without retiming the world.
    func closure(_ w:World)->Float {
        let left=w.daylight*0.5-abs(12-w.hour)
        let light=smooth(0.294,2.138,left)*(w.rain ? 0.281:1)
        return 1-light
    }
    struct Herb {
        let p:P,yaw,size,phase:Float
        let bloom:Bool
        func frame(_ w:World,_ f:Float)->simd_float3x3 {
            let t=(Float(w.tick%310)+f-1)*(tau/310)
            let k:Float=w.rain ? 0.039:0.024
            let sway=0.751*sin(9*t+phase)+0.241*cos(14*t)
            let lean=0.436*cos(7*t+phase*0.394)
            let d=dir(yaw)
            let y=normalize(up+V(k*sway,0,k*lean))
            let x=normalize(cross(y,d))
            return simd_float3x3(x*size,y*size,cross(x,y)*size)
        }
    }
    static let patch:[Herb]=(0..<22).map {j in
        let i=Float(j)
        let a=2.399963*i+0.219*sin(23.153*i)
        let t=dir(a)*(0.082*sqrt(i)+0.024*sin(i*5.359))
        let k:Float=j==0 ? 1:0.832+0.193*sin(0.519*i)+0.083*cos(1.969*i)
        return Herb(p:site+P(t.x,t.z),yaw:a,size:k,phase:7.78*cos(a),bloom:j%7 != 3)
    }
    func place(_ m:Mesh,_ w:World,_ f:Float,_ value:Float) {
        let bloom=Self.bloom.contains(w.month),fold=closure(w)
        let white=V(repeating:1)
        for herb in Self.patch.prefix(1+Int(value*43)) {
            let roots=herb.frame(w,f)
            let x=roots.columns.0,y=roots.columns.1,z=roots.columns.2
            m.pose(pos(herb.p))
            let tint=white*(0.916+0.084*cos(herb.yaw))
            let v=herb.size
            if bloom && herb.bloom {
                m.fit(.bellisStem,.zero,x,y,z,tint,size:0.079*v,bounds:0.117*v)
                m.fit(.bellisHead,roots*(Bellis.crown*0.001),x,y,z,tint,size:0.021*v,bounds:0.013*v,phase:fold)
            } else {
                m.fit(.bellisLeaves,.zero,x,y,z,tint,size:0.058*v,bounds:0.071*v)
            }
        }
    }
    static func clover(_ m:Mesh,_ w:World,_ value:Float) {
        for (i,herb) in patch.prefix(1+Int(value*34)).enumerated() {
            let p=clump+(herb.p-site)*1.565
            let v=herb.size
            let axis=dir(herb.yaw)
            let flower=i%3 != 2 && (4...9).contains(w.month)
            m.pose(pos(p))
            m.fit(flower ? .clover:.trefoil,.zero,cross(up,axis)*v,up*v,axis*v,V(repeating:0.969),
                  size:0.131*v,bounds:0.209*v,phase:herb.phase,wind:0.0041)
        }
    }
    func views(_ w:World,_ f:Float)->[Camera] {
        let aim=Self.patch[0].frame(w,f)
        let eye=pos(Self.site)+aim*(Bellis.crown*0.001)
        return [
            Camera(center:eye+up*0.002,yaw:1.776,pitch:0.827,radius:0.0341),
            Camera(center:eye+up*0.001,yaw:0.533,pitch:0.033,radius:0.0248),
            Camera(center:eye-up*0.042,yaw:2.063,pitch:0.368,radius:0.373)
        ]
    }
}
