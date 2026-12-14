import Foundation
import simd

// The two pattern traits are inherited. All four pieces use the same
// normalized coordinates at every distance, including the lineage plate.
extension Mesh {
    func fritillary(_ a:Critter,_ size:Float,_ phase:Float,_ distance:Float) {
        let d=Divergence.traits(a)
        let amber=rgb(0xc55d0e)*(1-d.x)+rgb(0xd6e9ff)*d.x
        let band=0.52+0.42*d.y
        let fixed=a.state=="比較",rest=a.state=="休息"
        let beat=phase*13
        let view=distance/size
        let sway:Float=fixed || rest ? 0:0.066*sin(phase*1.81)
        let roll:Float=fixed || rest ? 0:0.09*cos(phase*2.43)
        let side=east*cos(roll)+up*sin(roll)
        let norm=up*cos(roll)-east*sin(roll)
        let along=south*cos(sway)+norm*sin(sway)
        let top=norm*cos(sway)-south*sin(sway)
        let basis=simd_float3x3(side,top,along)
        let level=view<0.28 ? 3:view<0.74 ? 2:view<2 ? 1:0
        specimen(Lepidoptera.thoraces[level],size,basis)
        let stretch=size*(0.93+0.14*(a.genes?[2] ?? 0.5))
        let metric=stretch*0.001
        for s:Float in [-1,1] {
            for front in [false,true] {
                let wave=beat-(front ? 0:0.129)
                let flap:Float=fixed ? 0:rest ? 1.21+0.057*sin(phase):0.316+0.89*sin(wave)
                let x=(side*s)*cos(flap)+top*sin(flap)
                let n=top*cos(flap)-side*(s*sin(flap))
                let root=side*(0.71*s)+top*(front ? 0.748:0.46)+along*(front ? 6.64:3.11)
                let length:Float=0.92+0.16*d.z
                let span=front ? x*length:x
                if instanced {
                    fit(front ? .forewing:.hindwing,root*metric,span*metric,n*metric,along*metric,amber,
                        size:stretch*0.041,bounds:stretch*0.058,phase:band)
                } else {
                    // Direct CPU geometry for independent dimensional checks.
                    let m=Mesh()
                    m.scales(front,level)
                    for j in m.v.indices {m.v[j].c=F(m.v[j].c.xyz*amber,band)}
                    specimen(m,stretch,simd_float3x3(span,n,along),root)
                }
            }
        }
    }
    func scales(_ front:Bool,_ level:Int) {
        let wing=Lepidoptera(front:front)
        let cols=[16,42,84,128][level],rows=[3,9,18,30][level]
        let material:Float=front ? 95:96
        let w=UInt32(cols+1)
        for j in 0...rows {
            let v=Float(j)/Float(rows)
            for k in 0...cols {
                let u=Float(k)/Float(cols)
                let a=wing.surface(u,v)
                let i=start
                add(a.p,a.n,V(repeating:0.976),material,u,v)
                if j>0 && k>0 {
                    if j>1 {self.i += [i-w-1,i-w,i]}
                    self.i += [i-w-1,i,i-1]
                }
            }
        }
        guard level>0 else {return}
        let color=rgb(0x3e261f)
        // Raised veins fork outwards from a curved central cell.
        for j in 0...10 {
            var path=[V]()
            for k in 0...rows {
                let v=Float(k)/Float(rows)
                let u=Lepidoptera.ray(Float(j)/10,v)
                let q=wing.surface(u,v)
                path.append(q.p+q.n*0.029)
            }
            strand(path,0.138,0.038,color,9,level==3 ? 7:4)
        }
        guard level==3 else {return}
        // A shingled layer extends from each root toward the wing margin.
        // Even rows are offset so the curved tips cover gaps in the row below.
        var rng=RNG(seed:front ? 153:502)
        let ranks=front ? 122:94
        let perimeter:Float=front ? 83:64
        for row in 6..<ranks {
            let v=Float(row)/Float(ranks)
            let pieces=max(2,Int(perimeter*v/0.241))
            for l in 0..<pieces {
                let stagger:Float=row%2==0 ? 0.23:0.74
                let u=(Float(l)+stagger+rng.r(-0.17,0.17))/Float(pieces)
                let a=wing.surface(u,v)
                let len=min(1-v,rng.r(1.11,1.52)/Float(ranks))
                let w=rng.r(0.438,0.572)/Float(pieces)
                let x=a.x*w,z=a.z*len
                let n=a.n
                let tilt=rng.r(-0.12,0.12)
                let base=a.p+n*0.009
                let center=base+z*0.72+n*0.048
                let crown=base+z+n*rng.r(0.056,0.085)
                let left=normalize(n+a.side*0.18+a.along*tilt)
                let right=normalize(n-a.side*0.18+a.along*tilt)
                let color=V(repeating:rng.r(0.866,1.139))
                let i=start
                add(base-x*0.52,left,color*0.87,material,u-w*0.52,v)
                add(base+x*0.52,right,color*0.87,material,u+w*0.52,v)
                add(center-x,left,color,material,u-w,v+len*0.72)
                add(center+x,right,color,material,u+w,v+len*0.72)
                add(crown-x*0.75,left,color,material,u-w*0.75,v+len)
                add(crown+x*0.75,right,color,material,u+w*0.75,v+len)
                add(crown+z*0.07,n,color*1.04,material,u,v+len*1.04)
                face(i,i+1,i+3,i+2);face(i+2,i+3,i+5,i+4)
                self.i += [i+4,i+5,i+6]
            }
        }
    }
}

private struct Lepidoptera {
    let front:Bool
    static let thoraces=(0...3).map{body($0)}
    static func ray(_ u:Float,_ v:Float)->Float {
        let t=smooth(0.06,0.47,v)
        return u+(0.518-u)*(1-t)*0.68+sin(v*Float.pi)*0.06
    }
    func rim(_ u:Float)->P {
        func arc(_ a:P,_ b:P,_ c:P,_ d:P,_ t:Float)->P {
            let s=1-t
            let p=a*(s*s*s)+d*(t*t*t)
            return p+b*(3*s*s*t)+c*(3*s*t*t)
        }
        // The costa is nearly straight. Round the apex, then curve the
        // trailing margin back under the forewing at the tornus.
        if front {
            if u<0.43 {return arc(P(0,4.2),P(16.1,17.3),P(40.33,24.57),P(40.33,18.61),u/0.43)}
            if u<0.83 {return arc(P(40.33,18.61),P(40.33,13.1),P(31.22,-3.31),P(23.43,-6.67),(u-0.43)/0.4)}
            return arc(P(23.43,-6.67),P(20.62,-8.07),P(6.27,-4.7),P(0,-6.5),(u-0.83)/0.17)
        }
        if u<0.42 {return arc(P(0,3.6),P(11.2,7.1),P(27.81,4.3),P(28.53,-5.23),u/0.42)}
        if u<0.81 {return arc(P(28.53,-5.23),P(29.44,-16.71),P(19.64,-25.51),P(8.91,-24.13),(u-0.42)/0.39)}
        return arc(P(8.91,-24.13),P(3.69,-23.51),P(1.32,-18.5),P(0,-5.9),(u-0.81)/0.19)
    }
    func point(_ u:Float,_ v:Float)->V {
        let contour=rim(u)
        let scallop:Float=(front ? 0.546:0.82)*(1-cos(u*tau*10))*smooth(0.413,0.52,u)
        let w=contour.x
        let x=w*v-scallop*v*v*min(w*0.125,1)
        let z=(contour.y+scallop*smooth(0.56,0.72,u))*v
        let crease=cos((u-0.06*sin(v*Float.pi))*tau*10)
        let bend=(1.05+0.056*crease)*sin(v*Float.pi)+0.06*crease*v
        let camber=(front ? 1.071:-0.38)*v+smooth(0,10,w)*bend
        return V(x,camber,z)
    }
    func surface(_ u:Float,_ v:Float)->(p:V,n:V,x:V,z:V,side:V,along:V) {
        let a=max(0,u-0.001),b=min(1,u+0.001)
        let c=max(0,v-0.001),d=min(1,v+0.001)
        let m=max(v,0.003)
        let x=(point(b,m)-point(a,m))/(b-a)
        let z=(point(u,d)-point(u,c))/(d-c)
        let axis=cross(x,z)
        let n=length_squared(axis)>1e-9 ? normalize(axis):up
        return (point(u,v),n.y<0 ? -n:n,x,z,normalize(x),normalize(z))
    }
}

private extension Lepidoptera {
    static func body(_ level:Int)->Mesh {
        let m=Mesh()
        let soot=rgb(0x2b211e),brass=rgb(0xab7742),pollen=rgb(0xffe4b4)
        let n=[6,12,22,32][level]
        if level==0 {
            m.oval(V(0,0,1.24),V(1.79,1.86,13.5),soot,9,n)
            return m
        }
        m.oval(V(0,0,5.17),V(2.18,2.54,5.71),soot,9,n)
        m.oval(V(0,0,10.67),V(2.23,1.91,2.54),soot,9,n)
        for i in 0...8 {
            let t=Float(i)/8
            let w=1.78-0.32*t-0.63*t*t
            let tint=soot+(brass-soot)*(0.23+0.09*t)
            m.oval(V(0,-0.98*t,0.52-t*13.71),V(w,w*0.92,1.772),tint,9,n)
        }
        for s:Float in [-1,1] {
            m.oval(V(s*1.69,0.02,11.66),V(1.215,1.36,1.41),rgb(0x463226),91,n)
            var path=[V]()
            for j in 0...20 {
                let v=Float(j)/20
                path.append(V(s*(1.04+4.77*v+0.91*v*v),1.31+4.21*v-1.76*v*v,11.66+14.1*v))
            }
            m.strand(path,0.183,0.109,soot,90,level==3 ? 12:6)
            let tip=path[20],axis=normalize(tip-path[19])
            m.strand([path[18],tip,tip+axis*1.27],0.24,0.37,soot,90,10)
            m.oval(tip+axis*1.29,V(repeating:0.371),brass,90,n/2)
            for j in 0...2 {
                let v=Float(j)
                let start=V(s*1.18,-1.36,8.49-v*2.83)
                let knee=start+V(s*(1.53+v*0.33),-1.52-0.46*v,3.64-3.41*v)
                let ankle=knee+V(s*1.66,-3.44+v*0.74,-1.64-0.96*v)
                m.strand([start,knee,ankle,ankle-south*2.17],0.237,0.05,soot,90,9)
                m.oval(knee,V(repeating:0.203),brass,90,n/2)
            }
            if level<2 {continue}
            m.sweep([(V(s*0.51,-0.71,11.15),0.57,0.48),(V(s*0.78,-0.96,13.02),0.59,0.41),
                     (V(s*0.81,-0.13,13.74),0.23,0.19)],pollen,9,n/2)
            for j in 0..<11 {
                let t=Float(j)*0.64
                m.oval(V(s*(1.71+0.46*sin(t)),0.91,2.51+t),V(0.326,0.34,0.31),brass,9,10)
            }
            var coil=[V(0,-0.89,12.1)]
            for i in 0...62 {
                let t=Float(i)/62
                let angle=14.2*t
                let r=1.637-1.41*t
                coil.append(V(s*0.077,-2.71+r*cos(angle),12.17+r*sin(angle)))
            }
            m.strand(coil,0.176,0.051,limbTint(s),90,n/2)
        }
        if level==3 {
            var rng=RNG(seed:911)
            for _ in 0..<1640 {
                let angle=rng.r(0,tau),t=rng.r(-0.93,0.93)
                let y=cos(angle),r=sqrt(1-t*t)
                let p=V(2.17*r*sin(angle),2.49*r*y,5.17+5.71*t)
                let delta=V(p.x*0.19,p.y*0.19,-rng.r(0.34,0.92))
                let h=t<0.2 && y>0 ? brass:soot
                m.strand([p,p+delta],0.055,0.007,h*rng.r(0.74,1.33),9,3)
            }
        }
        return m
    }
    static func limbTint(_ s:Float)->V {s<0 ? rgb(0x85522f):rgb(0x5f3926)}
}
