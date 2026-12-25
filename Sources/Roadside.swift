import Foundation
import simd
import Metal

// Below a tall tussock there is a second layer of low, flexible grass.
// Draw a stable prefix at distance. Finer blades grow inside the same
// clump and keep the same crease and bend at the next level.
extension Mesh {
    func lawn(_ level:Int) {
        var r=RNG(seed:8123)
        let count=[8,33,88,167][level]
        let rows=[1,2,4,8][level],folds=level>=2 ? 2:1
        let stride=UInt32(folds+1)
        for j in 0..<count {
            let theta=r.r(-0.8,0.8)+Float(j)*2.39996
            let radius=sqrt(r.r())*0.123
            let origin=dir(theta)*radius-up*0.033
            let bend=theta+r.r(-1.79,2.2)
            let z=dir(bend),x=cross(up,z)
            let curl=r.r(0.015,0.68)
            let height=r.r(0.054,0.119)*(j<8 ? 1.03:j<33 ? 0.92:0.73)
            let wide=r.r(0.0011,0.0027)
            let spread=r.r(0.017,0.054)
            let skew=r.r(-1.12,1.24)
            var color=V(r.r(0.48,0.75),r.r(0.61,0.77),r.r(0.19,0.35))
            if j%11==1 {color=V(0.803,0.649,0.358)}
            if level==0 {
                let k=start
                let n=normalize(up-z*0.13)
                let tip=origin+up*height*(1-curl)+z*spread
                add(origin-x*0.009,n,color*0.54,138,-1,0)
                add(origin+x*0.009,n,color*0.54,138,1,0)
                add(tip,n,color,138,0,1)
                i += [k,k+1,k+2]
                continue
            }
            for row in 0...rows {
                let t=Float(row)/Float(rows)
                let twist=t*skew
                let across=x*cos(twist)+z*sin(twist)
                let tip=origin+up*(height*t*(1-curl*t*t))+z*(spread*t*t)
                let tangent=up*(height*(1-3*curl*t*t))+z*(2*spread*t)
                var n=cross(tangent,across)
                if length_squared(n)<0.0000001 {n=up}
                let plane=normalize(n)
                let w=wide*(0.52+0.79*sin(.pi*t))*(1-0.94*t*t*t)*(level==1 ? 1.53:1)
                for col in 0...folds {
                    let s=2*Float(col)/Float(folds)-1
                    let p=tip+(across*s+plane*(0.25*abs(s)))*w
                    let k=start
                    let normal=normalize(plane+up*0.44-across*(s*0.238))
                    add(p,normal,color*(0.52+0.52*t),138,s,t)
                    if row>0 && col>0 {face(k-stride-1,k-stride,k,k-1)}
                }
            }
        }
    }
}

struct Roadside {
    struct Key:Equatable {
        let age:Int,seed:UInt64
        let layout:Footpaths.Layout?
        let doors:UInt64
        let craters:[ImpactCrater]
        init?(_ w:World,_ path:Footpaths?) {
            guard !w.setting.volcano,w.era<3,w.season==nil || path != nil else {return nil}
            age=w.era;seed=w.setting.seed;layout=path?.layout
            craters=w.impactCraters ?? []
            doors=w.lots.indices.reduce(UInt64(0)){bits,i in
                w.lots[i].key != 0 ? bits | (1<<i):bits
            }
        }
    }
    let batch:Batch
    let key:Key
    init(_ w:World,_ paths:Footpaths?,_ key:Key,_ d:MTLDevice) {
        self.key=key
        let m=Mesh(instanced:true)
        // The path is rebuilt only when its layout changes. Centre a small
        // independent seed in each cell. Cutting a new path through a
        // neighbouring parcel must not move the other plants.
        let seed=key.seed &* 0xd1b54a32d192ed03
        let age=key.age
        let n=Footpaths.edge
        let entrances=w.lots.indices.filter {w.lots[$0].key != 0}.map{w.entrance($0)}
        func margin(_ p:P)->Float {
            if let paths {
                let u=Int((0.5+p.x/72)*Float(n)),v=Int((0.5+p.y/72)*Float(n))
                return 0.62-1.65*Float(paths.distanceField[u+v*n])/255
            }
            let x=abs(p.x),z=abs(p.y),row=10*min(round(z*0.1),Float(age))
            let lateral=max(abs(z-row)-1.01,max(x-(age==0 ? 12:21),(row<1 ? 3.15:4)-x))
            if age==0 {return lateral}
            var lane=min(abs(x-4)-0.35,abs(x-12.5)-0.69)
            if age>=2 {lane=min(lane,abs(x-21.5)-0.69)}
            return min(lateral,max(lane,z-Float(age)*10))
        }
        let extent=paths != nil ? 164:age==0 ? 70:121
        let rows=paths != nil ? 153:age==0 ? 11:114
        for iz in -rows...rows {
            for ix in -extent...extent {
                let center=P(Float(ix),Float(iz))*0.193
                if abs(center.x)<3.51 || margin(center) <= -0.26 {continue}
                let index=(iz+200)*400+ix+200
                var local=RNG(seed:seed ^ (UInt64(index) &* 0x94d049bb133111eb))
                let p=center+P(local.r(-0.077,0.077),local.r(-0.077,0.077))
                if key.craters.contains(where:{distance_squared($0.center,p)<$0.radius*$0.radius*0.89}) {continue}
                let edge=margin(p)
                if edge < -0.121 || edge>=0.618 || abs(p.x)>30 || bank(p)<2.635 {continue}
                if abs(p.x)<3.58 && abs(p.y)<1.57 {continue}
                if entrances.contains(where:{distance_squared($0,p)<0.305}) {continue}
                let biome=0.5+0.26*sin(p.x*2.1-p.y*1.37)+0.25*sin(p.x*4.52+p.y*2.82)
                let broken=smooth(-0.14,0.179,edge)
                let blend=smooth(0.618,0.391,edge)
                let vitality=(0.56+0.44*biome)*broken*blend
                if local.r()>(0.38+vitality)*min(1,broken+0.23)*blend {continue}
                let scale=0.31+0.76*vitality
                m.groundcover(p,scale,biome,&local,edge>0.061)
            }
        }
        batch=Batch(m,d)
    }
}
extension Mesh {
    func groundcover(_ p:P,_ scale:Float,_ moss:Float,_ r:inout RNG,_ flowers:Bool,lift:Float=0) {
        let q=V(p.x,ground(p)+lift,p.y)
        let theta=r.r(0,tau)
        let color=V(r.r(0.61,0.79),r.r(0.74,0.89),r.r(0.68,0.91))*(1.08-0.192*moss)
        let z=dir(theta),x=cross(up,z)
        func inclined(_ d:V)->V {
            let dx=0.052*cos(2*p.x)*cos(1.1*p.y)
            let dz = -0.0286*sin(2*p.x)*sin(1.1*p.y)
            return d+up*(d.x*dx+d.z*dz)
        }
        let y=max(0.72,scale)*r.r(0.788,1.26)
        let size=r.r(0.79,1.18)
        fit(.undergrass,q,inclined(x)*size,up*y,inclined(z)*size,color,
            size:0.112*y,bounds:0.291,phase:theta,wind:0.0061)
        guard flowers,moss>0.37,r.r()<0.53*moss else {return}
        let bloom=r.r()<0.38
        let v=r.r(0.78,1.143)*(0.86+0.14*scale)
        let tone=V(repeating:r.r(0.89,1.03))
        fit(bloom ? .clover:.trefoil,q,x*v,up*v,z*v,tone,
            size:0.131*v,bounds:0.195,phase:theta,wind:0.0041)
    }
}
