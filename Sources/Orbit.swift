import simd
import Foundation

// Ray depths of the neutral cheek, as seen along the optical axis.
// This is a small local height field, not a texture painted on an eye.
// The rim can follow the actual socket even on the low-resolution skin.
private struct Orbit {
    let depths:[Float]
    let center,axis,lateral:V
    static let span=80
    private static let lock=NSLock()
    private static var known=[String:Orbit]()
    static func sample(_ name:String,_ detail:Bool,_ side:Float)->Orbit {
        lock.lock();defer {lock.unlock()}
        let mesh=name+(detail ? "Near":"Far")
        let key=mesh+(side>0 ? ".R":".L")
        if let o=known[key] {return o}
        let o=Orbit(name,Surface.get(mesh),side)
        known[key]=o
        return o
    }
    init(_ kind:String,_ shell:Surface,_ s:Float) {
        let cat=kind=="cat",fox=kind=="fox",hare=kind=="hare"
        let head=V(0,cat ? 0.490:hare ? 0.524:0.599,hare ? 0.306:0.352)
        let origin=hare ? V(0.084*s,0.011,0.056):fox ? V(0.052*s,0.001,0.09):V((cat ? 0.043:0.046)*s,0,0.096)
        let z=normalize(V(s*(hare ? 1.68:fox ? 0.69:cat ? 0.26:0.37),0,1))
        let x=V(s*z.z,0,-s*z.x)
        center=origin;lateral=x;axis=z
        let count=Self.span
        var map=[Float](repeating:-0.055,count:count*count)
        let q=shell.vertices.map { a -> V in
            let d=a.p.xyz-head-origin
            return V(dot(d,x)*1000+40,d.y*1000+40,dot(d,z))
        }
        for i in stride(from:0,to:shell.indices.count,by:3) {
            let a=q[Int(shell.indices[i])]
            if a.x < -30 || a.x>110 || a.y < -30 || a.y>110 || a.z < -0.083 {continue}
            let b=q[Int(shell.indices[i+1])],c=q[Int(shell.indices[i+2])]
            let low=min(a,min(b,c)),high=max(a,max(b,c))
            let x0=max(0,Int(ceil(low.x))),x1=min(count-1,Int(high.x))
            let y0=max(0,Int(ceil(low.y))),y1=min(count-1,Int(high.y))
            if x0>x1 || y0>y1 {continue}
            let e=b-a,f=c-a, det=e.x*f.y-f.x*e.y
            if abs(det)<0.000001 {continue}
            for y in y0...y1 {
                for x in x0...x1 {
                    let dx=Float(x)-a.x,dy=Float(y)-a.y
                    let u=(dx*f.y-dy*f.x)/det,v=(dy*e.x-dx*e.y)/det
                    if min(u,v)>=(-0.00001) && u+v<=1.00001 {
                        map[y*count+x]=max(map[y*count+x],a.z+e.z*u+f.z*v)
                    }
                }
            }
        }
        depths=map
    }
    func skin(_ x:Float,_ y:Float)->Float {
        let n=Self.span
        let a=min(Float(n-1),max(0,40+1000*x)),b=min(Float(n-1),max(0,40+1000*y))
        let i=min(n-2,Int(a)),j=min(n-2,Int(b)), k=j*n+i
        let dx=a-Float(i),dy=b-Float(j)
        let first=depths[k]*(1-dx)+depths[k+1]*dx
        let next=depths[k+n]*(1-dx)+depths[k+n+1]*dx
        return first+(next-first)*dy
    }
}

extension Mesh {
    func cornea(_ kind:String,_ skull:CompanionSkull,_ head:V,_ tilt:simd_float3x3,
                _ size:Float,_ t:Float,_ light:Float,_ feeding:Float,_ close:Bool) {
        let cat=kind=="cat",hare=kind=="hare",fox=kind=="fox",pet = !hare && !fox
        let clock=t/(cat ? 5.76:hare ? 6.11:4.38)
        let beat = (clock-floor(clock))-0.439
        let blink=smooth(cat ? -0.061:-0.029,0,beat)*(1-smooth(0.008,cat ? 0.088:0.046,beat))
        let sun=pet ? light*smooth(-0.36,0.98,sin(t*0.89+2.4))*(cat ? 0.185:0.064):0
        let resting=cat ? smooth(0.31,0.93,sin(t*0.486-0.9))*0.069:0
        let pant=kind=="dog" ? smooth(0.22,0.83,sin(t*0.723-0.47)+0.19*sin(t*1.57))*light*(1-feeding):0
        let lid=max(blink,max(sun+resting+pant*0.18,feeding*0.32))
        let gaze=sin(t*1.46+2.4)*0.49+sin(t*0.79)*0.23
        let aim=P(0.00172*gaze,0.00091*sin(2.04*t)-0.0018*feeding)
        let radius:Float=cat ? 0.0208:hare ? 0.0158:fox ? 0.0174:0.0177
        let globe:Float=cat ? 0.0267:hare ? 0.0215:fox ? 0.0221:0.0246
        let iris:Float=cat ? 0.0179:hare ? 0.0142:fox ? 0.0131:0.0144
        let columns=close ? 62:12, rows=close ? 24:6, folds=close ? 13:4
        let dilate:Float=(cat ? 0.78-0.361*light:fox ? 0.793-0.216*light:hare ? 0.765:0.754-0.126*light)
        let material:Float=(cat ? 42:fox ? 53:hare ? 54:41)+(dilate+0.046*skull.young)*0.31
        let height:Float=cat ? 0.0116:hare ? 0.0116:fox ? 0.0092:0.0096
        for side:Float in [-1,1] {
            let orbit=Orbit.sample(kind,close,side)
            let pole=max(orbit.skin(0,0)+0.009,pet ? 0.0054:hare ? 0.00725:0.00485)
            let lateral=orbit.lateral,axis=orbit.axis
            func point(_ x:Float,_ y:Float,_ z:Float)->V {
                let q=orbit.center+lateral*x+up*y+axis*z
                return (head+tilt*(pet ? skull.local(q):q))*size
            }
            let first=start,span=UInt32(rows+2*folds+1)
            if measuringFace && pet {
                #if DETAIL_STUDY
                contactMarks.append(base+rotate(point(0,0,pole)))
                #endif
                let c=base+rotate(point(0,0,pole)-tilt*south*(cat ? 0.061:0.068)*size)
                faceCenter=side<0 ? c:((faceCenter ?? c)+c)*0.5
            }
            for j in 0...columns {
                let u=sin((Float(j)/Float(columns)-0.5)*Float.pi),x=radius*u
                let arch=pow(max(0,1-u*u),hare ? 0.57:cat ? 0.67:0.75)
                let slant:Float=(hare ? 0.0012:cat ? 0.00255:fox ? 0.0035:0.00192-0.00118*pant)*u
                let top=slant+height*arch*(1+(cat ? 0.25:pet ? 0.12:0.22)*u)
                let bottom=slant-height*arch*(1-(cat ? 0.12:hare ? 0.03:pet ? 0.28:0.2)*u)
                let seam=slant-(cat ? 0.0031:0.0024)*arch
                let high=top+(seam-top)*lid+0.0023*pant*arch,low=bottom+(seam-bottom)*lid+0.0023*pant*arch
                for l in -folds...rows+folds {
                    let t=sat(Float(l)/Float(rows)),y=low+(high-low)*t
                    let z=sqrt(max(0.000005,globe*globe-x*x-y*y))
                    let normal=normalize(lateral*x+up*y+axis*z)
                    let depth=max(pole+z-globe,orbit.skin(x,y)+(hare ? 0.0028:0.00135))
                    let upper=l>rows, sign:Float=upper ? 1:-1
                    let a=Float(max(0,max(-l,l-rows)))/Float(folds)
                    let reach:Float=(upper ? 0.0078:0.0064)*(0.17+0.83*arch)*a
                    let xx=x+u*a*(fox ? 0.0083:0.0062)
                    let base=upper ? top:bottom
                    let yy=y+(base-y)*min(1,a*1.5)+sign*reach
                    let skin=orbit.skin(xx,yy)
                    // Continue the spherical surface over the lip of the
                    // lid. Only the outer fold tracks the scanned skin.
                    // A direct interpolation drops into the tear duct.
                    let outer=smooth(0.18,1,a)
                    let bulge=0.00086*sin(min(1,a*1.92)*Float.pi)
                    let fold=depth*(1-outer)+skin*outer+bulge
                    let thick=max(fold,skin+(hare ? 0.0019:0.00098))-smooth(0.5,1,a)*0.0027
                    let vertex=a>0 ? point(xx,yy,thick):point(x,y,depth)
                    let n=normalize(normal+up*(sign*min(1,a*4)*0.18)+axis*min(1,a*4)*0.85)
                    let correction:Float=hare ? 0.0007:fox ? 0.0029:cat ? 0.0007:0.00034
                    let uv=(P(side*(xx+correction),yy)-aim)/iris
                    add(vertex,tilt*n,V(a,t,abs(u)),material,uv.x,uv.y)
                    if l > -folds && j>0 {
                        let k=start-1
                        if side>0 {face(k-span-1,k-1,k,k-span)}
                        else {face(k-1,k-span-1,k-span,k)}
                    }
                }
            }
            // The two free margins converge at a single pole, but their
            // outside rows diverge. Join those rows around both canthi.
            for j in [0,columns] {
                let lo=first+UInt32(j)*span+UInt32(folds)
                let hi=lo+UInt32(rows)
                for k in 1...folds {
                    let a=lo-UInt32(k),b=hi+UInt32(k)
                    if k==1 {i += [a,lo,b]}
                    else {face(a,a+1,b-1,b)}
                }
            }
        }
    }
}
