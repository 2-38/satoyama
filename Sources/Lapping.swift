import Foundation
import simd

// Render a lap in the head's sagittal plane. The unchanging visit clock
// still owns the first sip and the duration, including in earlier archives.
// Distances are in metres. Signs of z and y follow the posed animal.
struct LapStroke {
    let cat:Bool
    let scale,width,reach,curl:Float
    init(_ cat:Bool,_ size:Float) {
        self.cat=cat
        scale=0.63+0.37*sat(size/(cat ? 0.56:0.72))
        width=(cat ? 0.0061:0.0115)*scale
        reach=(cat ? 0.0151:0.0224)*scale
        curl=(cat ? 0.00368:0.0063)*scale
    }

    var rate:Float {(cat ? 2.51:2.34)*10}
    var foot:Float {reach-curl}
    var depth:Float {(cat ? 0.00076:0.0052)*scale}
    var separation:Float {cat ? 0.062:0.074}

    // The bend touches the water at phase zero. Retraction is much
    // faster than the approach. Leave time to swallow between strokes.
    func position(_ phase:Float) -> Float {
        let x=phase/tau
        let lap=x-floor(x+0.5)
        return smooth(-0.439,-0.002,lap)*(1-smooth(0.001,cat ? 0.29:0.335,lap))
    }
    func distance(_ phase:Float?,_ lap:Float) -> Float {
        guard let p=phase else {return sat(lap)}
        // Preserve the envelope during approach and departure. This
        // factor cancels the cosine of Person.drinkingMotion only while
        // the tongue is visible (well before the cosine reaches zero).
        return position(p)*sat(lap/max(0.01,0.5+0.5*cos(p)))
    }
    func geometry(_ lip:V,_ level:Float,_ amount:Float,phase:Float?=nil,gate:Float=1) -> LapProfile {
        var reach=amount
        if let p=phase {
            // First lift the dorsum, then pull the whole tongue back.
            let lap=p/tau-floor(p/tau+0.5)
            let extend=smooth(-0.441,-0.105,lap)*(1-smooth(0.151,0.427,lap))
            reach=max(amount,extend*gate)
        }
        return LapProfile(self,lip,level,amount,reach)
    }
}

// The dorsum rolls under the lip. Its low point lies on a ring and
// on an angular sample at both detail levels. Use that same vertex as
// the moving end of the water thread.
struct LapProfile {
    let origin,bend:V
    let curl,width,thickness,angle,amount:Float
    init(_ g:LapStroke,_ lip:V,_ level:Float,_ amount:Float,_ extensionZ:Float) {
        self.amount=amount
        let reach=g.reach*extensionZ-0.0039*(1-extensionZ)
        let radius=g.curl*(0.53+0.47*amount)
        width=g.width*(0.69+0.31*amount)
        thickness=(g.cat ? 0.00138:0.00228)*g.scale*(0.56+0.44*amount)
        angle=(g.cat ? 1.913:2.431)+0.102*amount
        curl=radius
        let lowest=(lip.y+0.0021)*(1-amount)+(level-g.depth)*amount
        origin=lip+V(0,0.0081*g.scale,-0.0126*g.scale)
        bend=V(lip.x,lowest+radius+thickness,lip.z+reach)
    }

    var wet:V {bend+V(0,-curl-thickness,-curl)}

    // 0...1 from tongue root to the curl, 1...2 the descending
    // quarter-circle, 2...3 returns toward the lower jaw.
    func frame(_ t:Float) -> (V,V) {
        if t>=1 {
            let theta=(Float.pi*0.5)*min(1,t-1)+(angle-Float.pi*0.5)*max(0,t-2)
            let c=cos(theta),s=sin(theta)
            return (bend+V(0,-curl*s,curl*(c-1)),V(0,-s,c))
        }
        let delta=bend-origin
        // The root initially follows the lip. End vertically with the
        // same tangent as the backward curl.
        let handle=max(0.00014,min(-delta.y*0.44,0.008))
        let p=origin+south*(0.4*delta.z)
        let q=bend+up*handle
        let a=1-t
        let center=(origin*a+p*(3*t))*a*a+(q*(3*a)+bend*t)*t*t
        let tangent=(p-origin)*a*a+(q-p)*(2*t*a)+(bend-q)*t*t
        if length_squared(tangent)<1e-13 {return (center,south)}
        return (center,normalize(cross(tangent,east)))
    }
}

extension Mesh {
    func lapWater(_ cat:Bool,_ size:Float,_ lip:V,_ level:Float,
                  _ feed:Float,_ lap:Float,_ phase:Float?,_ close:Bool) {
        let g=LapStroke(cat,size)
        let strength=smooth(0.86,0.998,feed)
        let motion=g.distance(phase,lap)*strength
        let shape=g.geometry(lip,level,motion,phase:phase,gate:strength)
        // Denser rows around the underside of the curl, where a single
        // millimetre moves the point of attachment of the liquid.
        let first=start
        let steps=close ? 24:4,around=close ? 64:12
        var end=shape.origin
        for j in 0...(3*steps) {
            let t=Float(j)/Float(steps)
            let (p,n)=shape.frame(t)
            let heel=smooth(0.21,1.26,t)
            let edge=max(0,(t-2)*0.9991)
            let taper=sqrt(max(0.0001,1-edge*edge))
            let width=shape.width*taper*(1+0.09*sin(Float.pi*heel))
            let thick=shape.thickness*taper
            let crest=1-smooth(0.53,1.92,t)
            let color=rgb(0x64353c)+(rgb(cat ? 0xcb8782:0xc57473)-rgb(0x64353c))*smooth(0.12,1.36,t)
            for k in 0..<around {
                let f=Float(k)*tau/Float(around)
                let x=cos(f),y=sin(f)
                let groove=exp(-x*x*49)*smooth(0.1,0.88,y)*crest
                let fold=0.165*x*x*crest
                let v=p+east*(width*x)+n*(thick*(y+fold-0.265*groove))
                let normal=normalize(east*(x*thick/width)+n*y)
                let pigment=color*(0.973-0.137*groove+0.028*y)
                add(v,normal,pigment,216,x,t/3)
                if j>0 {
                    let a=first+UInt32(around*(j-1)+k)
                    let b=first+UInt32(around*(j-1)+(k+1)%around)
                    face(a,b,b+UInt32(around),a+UInt32(around))
                }
            }
            end=p
        }
        let count=3*steps
        // Use the actual deformed surface at the centre furrow and
        // around the lip of the curl instead of an ellipsoid normal.
        let cap=start
        add(end,cross(east,shape.frame(3).1),rgb(0xb06e72),216,0,1)
        for k in 0..<around {
            let a=first+UInt32(count*around+k),b=first+UInt32(count*around+(k+1)%around)
            i += [a,b,cap]
        }
        if close {
            v.withUnsafeMutableBufferPointer { pts in
                for j in 0...count {
                    let row=Int(first)+j*around
                    for k in 0..<around {
                        let index=row+k
                        let left=pts[row+(k+around-1)%around].p.xyz
                        let right=pts[row+(k+1)%around].p.xyz
                        let prev=pts[j==0 ? index:index-around].p.xyz
                        let next=pts[j==count ? Int(cap):index+around].p.xyz
                        let n=cross(right-left,next-prev)
                        if length_squared(n)>1e-22 && dot(n,pts[index].n.xyz)>0 {
                            pts[index].n=F(normalize(n),216)
                        }
                    }
                }
            }
        }
        guard let phase else {return}
        if instanced {lapCenters.append(base+rotate(lip))}
        if phase>=0 && strength>0.001 {
            let water:Mesh
            if instanced {
                water=gauze ?? Mesh()
                gauze=water
                water.base=base;water.right=right;water.forward=forward
            } else {water=self}
            water.lapThread(g,lip,level,shape,phase,strength,close)
        }
    }

    // A moving meniscus, an inertial column, then two separate ends.
    // Before detachment both pieces share their neck exactly. After it
    // the lower stump falls under gravity and the upper end is swallowed.
    private func lapThread(_ g:LapStroke,_ lip:V,_ level:Float,_ shape:LapProfile,
                           _ phase:Float,_ strength:Float,_ detail:Bool) {
        let seconds=(phase-floor(phase/tau)*tau)/g.rate
        guard seconds<g.separation+0.064 else {return}
        let source=V(lip.x,level,lip.z+g.foot)
        let baseRadius=(g.cat ? 0.00321:0.00535)*g.scale
        let elapsed=max(0,seconds-g.separation)
        let drawn=sat(seconds/g.separation)
        let tip=shape.wet
        let release=g.separation*g.rate
        let pull=g.geometry(lip,level,g.position(release),phase:release).wet
        let top=elapsed>0 ? pull:tip
        let stretch=top-source
        let rising=smooth(-0.00054,0.00181,stretch.y)
        let opening=(1-smooth(0.36,0.97,drawn))*0.73+0.056
        let radius=baseRadius*strength*rising
        let halfHeight=stretch.y*0.394
        let fall=4.905*elapsed*elapsed
        let lower=halfHeight-fall
        let upper=1-smooth(0,0.026,elapsed)
        let rings=detail ? 21:5,around=detail ? 32:8
        if radius>0.000018 {
            for high in [false,true] {
                if high && upper<0.001 || !high && lower < -0.0011 {continue}
                let neck=source+stretch*0.394
                var split=neck
                if high {
                    split+=(tip-neck)*(1-upper)
                } else {
                    split.y-=fall
                }
                let startPoint=high ? split:source-up*0.00217
                let endPoint=high ? tip+up*0.00062:split
                let line=endPoint-startPoint
                let axis=length_squared(line)>1e-12 ? rotate(normalize(line)):up
                let strength=high ? upper:(elapsed==0 ? 1:smooth(-0.0011,0.0017,lower))
                let separation=smooth(0,0.011,elapsed)
                let root=start
                let curl=shape.curl+shape.thickness
                for j in 0...rings {
                    let u=Float(j)/Float(rings)
                    let h=high ? u:1-u
                    let center=h==0 ? split:startPoint+line*u
                    let angle=sin(u*Float.pi)
                    let foot=high ? 0.53*h*h:1.43*h*h*h
                    let round=sqrt(max(0.0001,h*(2-h)))
                    let swell=opening+(1-opening)*smooth(0,1,h)*0.73+foot
                    let factor=swell*(1-separation)+round*(swell+0.19)*separation
                    let ring=radius*strength*factor
                    for k in 0..<around {
                        let theta=tau*Float(k)/Float(around)
                        let flare=1+angle*(0.055*cos(theta*3+phase)+0.038*sin(theta*2-phase))
                        let v=dir(theta)
                        var offset=v*(ring*flare)
                        if high {
                            // The wet patch wraps around the tongue. An
                            // open horizontal disk protrudes past the tip.
                            let blend=smooth(0.37,1,u)
                            let wetted:Float=g.cat && v.z<0 ? 0.207:0.598
                            let axial=min(ring*0.654,curl*wetted)
                            offset.z*=1+blend*(axial/max(0.000001,ring)-1)
                            let z=offset.z/curl,x=offset.x/shape.width
                            let sag=curl*(1-sqrt(max(0.01,1-z*z)))
                            let crossFall=shape.thickness*(1-sqrt(max(0.01,1-x*x)))
                            offset.y+=(sag+crossFall)*blend
                        }
                        add(center+offset,v,axis,217,high ? 0.394+u*0.606:0.394*u,ring*flare)
                        if j>0 {
                            let a=root+UInt32(around*(j-1)+k),b=root+UInt32(around*(j-1)+(k+1)%around)
                            face(a,b,b+UInt32(around),a+UInt32(around))
                        }
                    }
                }
                lapNormals(Int(root),rings,around)
            }
        }
        // Small ballistic drops leave from the side of the dog's
        // tongue. The cat lifts a much thinner, quieter strand.
        if !g.cat && detail {
            for k in 0..<4 {
                let delay:Float=0.029+0.0076*Float(k)
                let speed:Float=k%2==0 ? 0.297:0.357
                let t=seconds-delay
                if t<0 || t>speed/4.905 {continue}
                let side:Float=k%2==0 ? -1:1
                let d=V(side*(0.083+0.045*Float(k)),0,0.084+0.032*Float(3-k))
                let p=source+V(side*baseRadius,0,0)+d*t+up*(t*(speed-4.905*t))
                let r=0.00086*g.scale*strength*smooth(0,0.0042,t)*(1-0.102*Float(k))
                if r>0.000015 {oval(p,V(r,r*(1+1.12*abs(speed-9.81*t)),r),V(repeating:r),218,16)}
            }
        }
    }

    private func lapNormals(_ first:Int,_ count:Int,_ around:Int) {
        v.withUnsafeMutableBufferPointer { pts in
            for j in 0...count {
                let row=first+j*around
                for k in 0..<around {
                    let i=row+k
                    let a=pts[row+(k+1)%around].p.xyz-pts[row+(k+around-1)%around].p.xyz
                    let b=pts[j==count ? i:i+around].p.xyz-pts[j==0 ? i:i-around].p.xyz
                    let n=cross(a,b)
                    if length_squared(n)>1e-25 {
                        pts[i].n=F(normalize(n),217)
                    }
                }
            }
        }
    }
}
