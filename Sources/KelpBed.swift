import Foundation
import simd

// Small foreground habitat on the display channel, not on the survey
// grid. Each outcrop is a watertight weathered boulder with a scattering
// of little ridged shells fixed in its own, undeformed local frame.
struct KelpBed {
    let s:PanelShop
    init(_ m:Mesh,_ level:Int) {s=PanelShop(m,level)}

    func rock() {
        let sides=s.steps(10,26,62,258),span=s.steps(7,17,42,178)
        func face(_ y:Float,_ p:P)->V {
            let a=y*Float.pi
            let v=V(sin(a)*p.x,-cos(a),-sin(a)*p.y)
            let square=v*v*v*v
            let mass=0.935/pow(square.x+square.y+square.z,0.227)
            let block=v*mass
            let g=dot(block,V(10.46,13.29,-2.47))
            let h=dot(block,V(21.37,30.1,7.94))
            let clast=dot(block,V(4.13,-9.788,7.76))
            let fade=1-smooth(0.81,1,abs(v.y))
            let seam=pow(max(0,0.5+0.5*sin(g+0.343*sin(h*0.79))),5.7)
            let bite=smooth(0.37,0.82,sin(clast)+0.216*cos(h+clast))
            let nick=0.0046*sin(2.34*h+1.91*sin(clast-0.21*h))
            let fracture:Float=0.965-0.047*seam*(0.212+fade*bite)+0.016*sin(h)+nick
            let cut=dot(block,V(-0.439,0.373,0.286))
            let silhouette=fracture-0.386*smooth(0.489,0.931,cut)
            let q=block*silhouette
            let x=q.x+q.y*0.121+sin(3.17*q.z)*0.063
            let f=q.y+0.138*q.x-abs(q.z)*0.127
            return V(x*160,f*154,q.z*184)
        }
        s.shellMM(sides,span,rgb(0x767067),293) {j,p in face(Float(j)/Float(span),p)}
        if s.level<2 {return}
        var rng=RNG(seed:0x594f5a)
        for i in 0..<53 {
            let t=Float(i)*2.399963
            let y=0.966-sqrt(Float(i)/52)*0.411
            let p=face(y,P(cos(t),sin(t)))
            let a=face(y,P(cos(t+0.014),sin(t+0.014)))
            let b=face(y+0.004,P(cos(t),sin(t)))
            let n=normalize(cross(a-p,b-p))
            if dot(n,p)<48 {continue}
            let z=normalize(cross(n,abs(n.z)<0.84 ? south:east))
            let x=cross(n,z)
            let radius=rng.r(5.22,12.27)
            let lift=rng.r(0.68,1.32)*radius
            let rings:[P]=[P(0,-1.16),P(1.11,-0.826),P(1,0.013),P(0.78,0.616),
                           P(0.517,1),P(0.375,0.941),P(0.333,0.599),P(0,0.453)]
            let steps=s.steps(4,8,12,42)
            let surface=rng.r(0.76,1.105)
            s.shellMM(steps,rings.count-1,.zero,294,tint:{q,_ in
                let w=length((q-p)-n*dot(n,q-p))
                let color=w<0.366*radius ? rgb(0x392d23):rgb(0xb1a28b)
                return color*surface
            }) {j,d in
                let a=atan2(d.y,d.x)
                let r=radius*rings[j].x
                let edge=r*(1+0.082*cos(a*6)+0.041*sin(13*a))
                let height=lift*rings[j].y
                let root=p+n*(height+0.162*r*sin(4*a))
                return root+(x*d.x-z*d.y)*edge
            }
        }
    }

    // A young blade of kelp has a puckered margin and a thick flat
    // middle band. Eelgrass has several very narrow leaves, parallel
    // veins and round tips. Arc length is integrated along the midline.
    func canopy(_ kelp:Bool) {
        let m=s.m
        let rows=kelp ? s.steps(18,34,65,168):s.steps(10,23,46,109)
        let cols=kelp ? s.steps(2,7,18,63):s.steps(1,2,6,16)
        let count=kelp ? 4:17
        var rng=RNG(seed:kelp ? 500:131)
        for j in 0..<count {
            let u=Float(j)*2.3988
            let r=rng.r(0.019,kelp ? 0.067:0.051)
            let origin=dir(u)*r
            let azimuth=sin(u)*rng.r(0.41,kelp ? 1.41:1.124)
            let z=dir(azimuth),x=cross(up,z)
            let material:Float=kelp ? 296:295
            let gain=rng.r(0.793,1.053)
            let young=rng.r(0.18,0.849)
            let turn=rng.r(0,tau)
            let slant=rng.r(0.014,0.326)
            let length=rng.r(kelp ? 0.311:0.452,kelp ? 0.491:0.606)
            let half:Float=kelp ? rng.r(0.023,0.052):rng.r(0.00163,0.00243)
            let twist=rng.r(-1.542,1.566)
            let blend=rng.r(-0.391,0.414)
            let tint:V=kelp ? rgb(0x946a27)+V(-0.169,0.082,0.043)*young:
                                   rgb(0x597f2b)+V(0.148,0.142,0.081)*young
            var center=origin
            // Integrate in 256 small intervals, independent of the mesh
            // actually sent to Metal, to keep silhouettes through LODs.
            var points=[center]
            for i in 0..<256 {
                let t=(Float(i)+0.5)/256
                let turnAngle=slant+t*(2.211-0.28*young)+0.079*sin(9.69*t+turn)
                let tangent=z*sin(turnAngle)+up*cos(turnAngle)
                center+=tangent*(length/256)
                points.append(center)
            }
            func position(_ col:Int,_ row:Int)->V {
                let t=Float(row)/Float(rows)
                let f=Float(col)*2/Float(cols)-1
                let i=min(Int(t*256),255)
                let center=points[i]+(points[i+1]-points[i])*(t*256-Float(i))
                let h=normalize(points[i+1]-points[i])
                let phi=t*twist+0.312*sin(t*5.19+turn)
                let side=x*cos(phi)+cross(h,x)*sin(phi)
                let broad=cross(side,h)
                let edge=abs(f)
                let hem=sin(t*48.1+turn+1.87*f)
                let gain:Float=kelp ? smooth(0.028,0.27,t):1
                let tip:Float=kelp ? 1-0.842*smooth(0.749,1,t):1
                let width=half*(0.048+0.952*gain*tip)*(1+(kelp ? blend:0)*t)
                let scallop:Float=kelp ? 0.093*hem*gain:0
                let line=0.19*f*f+0.047*cos(f*7.88)
                let ridge=kelp ? (0.32*hem*pow(edge,2.14)):0.061*cos(f*15.71)
                let curl=line+ridge+0.226*sin(t*9.35+turn)
                let end:Float=kelp ? 0.074*sin(3.29*f):0.721*edge*edge
                return center+side*(f*width*(1+scallop))+broad*(curl*width)-h*(end*width*pow(t,19))
            }
            for i in 0...rows {
                let t=Float(i)/Float(rows)
                for k in 0...cols {
                    let f=Float(k)*2/Float(cols)-1
                    let p=position(k,i)
                    let a=position(min(k+1,cols),i)-position(max(0,k-1),i)
                    let b=position(k,min(i+1,rows))-position(k,max(0,i-1))
                    let n=normalize(cross(a,b))
                    let age=0.31+0.672*smooth(0,0.38,t)+0.157*t
                    let band:Float=kelp ? 1-0.248*smooth(0.19,0.441,abs(f)):1
                    let index=m.start
                    m.add(p,n,tint*(gain*age*band),material,f,t)
                    if k>0 && i>0 {
                        let b=index-UInt32(cols+1)
                        m.face(b-1,b,index,index-1)
                    }
                }
            }
        }
    }
}

// MARK: Habitat

extension KelpBed {
    // The inner and outer lanes are reserved for swimmers. Cluster
    // substrate between them. This random stream has no simulation state.
    static func place(_ m:Mesh,_ seed:UInt64,_ north:Bool) {
        let site=north ? BayFloor.isoya:BayFloor.naruto
        let center=V(site.x,BayFloor.y,site.y)
        var r=RNG(seed:seed ^ 0x4badcfef)
        let white=V(repeating:1)
        func outcrop(_ p:V,_ gain:Float,_ blades:Bool) {
            let z=dir(r.r(0,tau))
            let k=r.r(0.646,1.24)
            let shadow=r.r(0.692,1.04)
            let c=V(shadow,shadow,shadow*r.r(0.841,1.139))
            m.fit(.intertidal,p,cross(up,z)*gain,up*(gain*k),z*gain,c,size:0.214*gain,bounds:0.297*gain,
                  phase:r.r(0,tau))
            if blades {
                let d=dir(r.r(0,tau))
                let s=min(1.11,0.932*gain)
                let root=p+up*(0.079*gain*k)
                m.fit(.kombu,root,cross(up,d)*s,up*s,d*s,white*r.r(0.817,1.074),
                    size:0.267*s,bounds:0.513*s,phase:r.r(0,tau))
            }
        }
        func meadow(_ p:V,_ d:V,_ k:Float) {
            let c=V(r.r(0.841,1.217),1,r.r(0.688,1.22))*r.r(0.791,1.156)
            m.fit(.eelgrass,p-up*0.012,cross(up,d)*k,up*k,d*k,c,
                  size:0.254*k,bounds:0.615*k,phase:r.r(0,tau))
        }
        // Narrow patches leave bare sand to either side of the ray.
        if north {
            outcrop(center,0.896,true)
            for i in 0..<12 {
                let d=dir(2.399963*Float(i))
                let p=center+d*r.r(1.287,1.373)
                outcrop(p,r.r(0.39,0.724),i%4 != 1)
                outcrop(p+cross(up,d)*0.168,r.r(0.267,0.652),false)
            }
        } else {
            for i in 0..<11 {
                let d=dir(2.399963*Float(i))
                let p=center+d*r.r(0.037,0.198)
                let f=dir(1.923+r.r(-0.42,0.31))
                meadow(p,f,r.r(0.963,1.208))
            }
        }
        for i in 0..<15 {
            let phase=Float(i)*2.399963+r.r(-0.06,0.06)
            let d=dir(phase),x=cross(up,d)
            let p=center+d*r.r(2.574,3.331)
            for _ in 0..<9 {
                let pos=p+x*r.r(-0.396,0.396)+d*r.r(-0.072,0.527)
                if !north && i%4 != 3 {
                    meadow(pos,dir(1.75+r.r(-0.51,0.51)),r.r(0.956,1.231))
                } else {
                    outcrop(pos,r.r(0.416,1.367),north && r.r()>0.48)
                }
            }
        }
    }
}
