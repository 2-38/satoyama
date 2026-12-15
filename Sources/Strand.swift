import Foundation
import simd

// Empty valves at the moving edge of the same bathymetry as the
// terrain. Nothing here adds a population or a synthetic survey record.
enum Strand {
    static let valveLength:Float=0.0258
    // Sample the original 20 cm triangle strip with the correct diagonal.
    static func coarse(_ p:P)->Float {
        let grid=P(floor(5*p.x),floor(5*p.y))
        let f=p*5-grid
        let a=grid*0.2
        let b=f.x>f.y ? P(0.2,0):P(0,0.2)
        return beach(a)*(1-max(f.x,f.y))+beach(a+b)*abs(f.x-f.y)+beach(a+P(repeating:0.2))*min(f.x,f.y)
    }

    // Same two wavelengths and phase modulation as sandRipples().
    // Place the rim on the displaced patch, even at negative tides.
    static func height(_ p:P)->Float {
        let x=p.x,z=p.y
        let w=36.3*z+1.53*x+1.46*sin(1.47*x+1.72*z)+0.54*sin(4.61*x-0.92*z)
        let v=29.87*z-4.19*x-0.73*cos(1.21*x-0.78*z)-0.31*cos(7.37*x+0.83*z)
        let h=0.00374*(sin(w)+0.185*sin(w*2+0.54))+0.00159*sin(v)
        let y=beach(p),low=coarse(p)
        let gain=(1-smooth(0.234,0.417,abs(y)))*smooth(31,31.47,-p.y)
        return low+gain*(max(-0.0065,min(0.0065,y-low))+h)
    }
    static func normal(_ p:P)->V {
        let dx=P(0.003,0),dz=P(0,0.003)
        return normalize(V(height(p-dx)-height(p+dx),0.006,height(p-dz)-height(p+dz)))
    }
    static func seek(_ x:Float,_ h:Float)->P {
        var z:Float = -33.25
        for _ in 0..<9 {z+=min(1,max(-1,(h-beach(P(x,z)))*3.84))}
        return P(x,z)
    }
    // Only the convex outside can support an upside-down shell. A
    // set of sections shared between shells covers the possible contact
    // zone, including the crown, even with the largest generated tilt.
    static let sole:[V]={
        let m=Mesh()
        m.valve(1)
        return m.v.compactMap{$0.p.y>0.0041 && $0.c.z==0 ? $0.p.xyz:nil}
    }()
    // These anchors sit outside the pier, trees and estuary. Points in
    // the high wrack line stay above a crest even during a spring tide.
    static let look:[P]=[
        seek(-7.28,0.157),seek(-13.68,0.231),seek(-17.52,0.241),seek(-6,0.123),seek(-23.92,0.199)
    ]
    static func at(_ p:P,_ idx:Int)->Camera {
        let y=height(p)
        let down:Float=idx==3 ? 1.14:idx==2 ? 0.389:idx==0 ? 0.889:idx==4 ? 1.106:0.73
        let yaw:Float=idx==0 ? 2.56:idx==1 ? 0.71:idx==2 ? 2.96:idx==3 ? -0.64:1.83
        let r:Float=idx==0 ? 0.173:idx==1 ? 0.082:idx==2 ? 0.437:idx==3 ? 0.184:0.096
        return Camera(center:V(p.x,y+0.003,p.y),yaw:yaw,pitch:down,radius:r)
    }
}

extension Mesh {
    // Sections run from the crown to the rim, around the edge and
    // back under the same lip. The hinge is displaced from the centre.
    // Angular ribs intersect growth lines radiating from the hinge.
    // Coordinates are in millimetres until written into the shared mesh.
    func valve(_ level:Int) {
        let count=[10,26,96,520][level]
        let steps=[3,9,34,144][level]
        let inner=[2,6,14,41][level]
        let sides=[1,2,4,9][level]
        let first=start
        let begin=i.count
        let one=V(repeating:1)
        let image=[Float(0),0,0.18,1][level]
        func band(_ j:Int)->(Float,Float,Float) {
            if j<=steps {
                let q=Float(j)/Float(steps)*(.pi/2)
                return (sin(q),cos(q)*5.68+0.24,0)
            }
            if j<=steps+sides {
                let q=Float(j-steps)/Float(sides)*Float.pi
                return (0.975+0.025*cos(q),0.24-0.32*sin(q),0.5-0.5*cos(q))
            }
            let q=Float(j-steps-sides)/Float(inner)*(.pi/2)
            return (0.95*cos(q),0.24+4.99*sin(q),1)
        }
        let last=steps+sides+inner
        for j in 0...last {
            let (r,h,inside)=band(j)
            let k=start
            let nr=j==last || j==0 ? 1:count
            for l in 0..<nr {
                let u=tau*Float(l)/Float(count)
                let a=cos(u),b=sin(u)
                let x=r*(a*(1+0.138*b)+0.086*b)-0.12*(1-r)
                let z=r*(b+0.239*a*a+0.059*a)-0.234*(1-r)
                let ridge=0.13*x-0.27*z+0.041*x*z
                var y=0.24+(h-0.24)*(1-0.081*x-0.087*z)+ridge
                if image>0 && inside==0 {
                    let q=P(x+0.218,z+0.965)
                    let radius=length(q),angle=atan2(q.x,q.y)
                    let a=sin(angle*111.7+radius*1.13)+0.24*sin(angle*223.4+radius*2.26)
                    let b=sin(radius*156+1.2*cos(radius*33)+angle*1.53)
                    let fine=(0.032*a+0.017*b)*smooth(0.119,0.39,radius)
                    y+=image*fine*smooth(0.007,0.094,1-r)
                }
                let point=V(12.64*x,y,9.59*z)*0.001
                add(point,up,one,219,x,z)
                v[v.count-1].c.z=inside
            }
            if j==0 {continue}
            for a in 0..<count {
                let b=UInt32(a),c=UInt32((a+1)%count)
                if j==1 {
                    i+=[first,k+c,k+b]
                } else if j==last {
                    let p=k-UInt32(count)
                    i+=[p+b,p+c,k]
                } else {
                    let p=k-UInt32(count)
                    face(p+b,p+c,k+c,k+b)
                }
            }
        }
        // Normalize before accumulating so that the thin rolled edge
        // cannot inherit a normal entirely from the larger inner wall.
        var values=[V](repeating:.zero,count:v.count-Int(first))
        for j in stride(from:begin,to:i.count,by:3) {
            let a=Int(i[j]),b=Int(i[j+1]),c=Int(i[j+2])
            let q=v[a].p.xyz
            let n=normalize(cross(v[b].p.xyz-q,v[c].p.xyz-q))
            values[a-Int(first)]+=n
            values[b-Int(first)]+=n
            values[c-Int(first)]+=n
        }
        for j in values.indices {v[Int(first)+j].n=F(normalize(values[j]),219)}
    }

    func wrack(_ seed:UInt64) {
        var rng=RNG(seed:seed ^ 0x385efcd220d2)
        var prior=[P]()
        func place(_ p:P,_ id:Int) {
            if abs(p.x)<5.87 || abs(p.x)>34.56 || p.y<(-34.78) || p.y > -31.49 {return}
            let y=Strand.height(p)
            if y < -0.177 || y>0.335 || abs(y-beach(p))>0.013 {return}
            if prior.contains(where:{dot($0-p,$0-p)<0.046*0.046}) {return}
            prior.append(p)
            let t:Float=id>=0 ? [0.569,0.21,0.81,0.13,0.91][id]:rng.r()
            let k=id>=0 ? Float(1.14):rng.r(0.66,1.36)
            let tilt=id>=0 ? Float(0.027):rng.r(-0.119,0.119)
            let turn:Float=id>=0 ? [2.18,0.49,0.77,2.39,1.39][id]:rng.r(0,tau)
            let hollow=id>=0 ? id==1:rng.r()<0.32
            // The umbo sits just below the damp sand. Keep the floor
            // of the inverted, 0.7 mm thick shell above the surface.
            let h=(hollow ? 0:rng.r(-0.0019,-0.0006))*k
            let top=normalize(Strand.normal(p)+dir(turn)*tilt)
            let axis=hollow ? -top:top
            let xAxis=normalize(cross(axis,dir(turn)))
            let zAxis=cross(xAxis,axis)
            let z=zAxis*(rng.r(0.936,1.061)*k)
            var xyz=V(p.x,y+h/top.y,p.y)
            if hollow {
                var lift:Float = -.infinity
                for sample in Strand.sole {
                    let d=xAxis*(sample.x*k)+axis*(sample.y*k)+z*sample.z
                    lift=max(lift,Strand.height(p+P(d.x,d.z))-d.y)
                }
                xyz.y=lift-0.000214*k
            }
            fit(.valve,xyz,xAxis*k,axis*k,z,V(repeating:1),
                size:Strand.valveLength*k,bounds:0.017*k+0.011,phase:t,offset:Strand.coarse(p)-y)
        }
        for (j,p) in Strand.look.enumerated() {place(p,j)}
        // Broken concentrations along old high tide lines. Give the
        // five close views neighbours from the same seed as the bay.
        for p in Strand.look {
            for _ in 0..<16 {
                let angle=rng.r(0,tau)
                let d=P(cos(angle),sin(angle))*rng.r(0.034,0.167)
                place(p+d,-1)
            }
        }
        for _ in 0..<102 {
            let x=rng.r(6.37,34.36)*(rng.r()<0.5 ? 1:-1)
            let y:Float=rng.r()<0.6 ? 0.197+0.027*cos(2*x):rng.r(-0.141,0.21)
            let p=Strand.seek(x,y)
            let scale=rng.r(0.09,0.558)
            for _ in 0..<Int(rng.r(3.1,18)) {
                let d=P(rng.r(-1,1)*scale,rng.r(-0.123,0.123))
                place(p+d,-1)
            }
        }
    }
}
