import simd
import Foundation

// Ray depths of the neutral cheek, as seen along the optical axis.
// This is a small local height field, not a texture painted on an eye.
// The rim can follow the actual socket even on the low-resolution skin.
private struct Orbit {
    let depths:[Float]
    let pigments,normals:[V]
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
        let doe=kind=="sika"
        let head=doe ? V(0,1.128,0.568):V(0,cat ? 0.490:hare ? 0.524:0.599,hare ? 0.306:0.352)
        let origin=doe ? V(0.059*s,0.009,0.035):hare ? V(0.084*s,0.011,0.056):fox ? V(0.052*s,0.001,0.09):V((cat ? 0.043:0.046)*s,0,0.096)
        let z=normalize(V(s*(doe ? 2.39:hare ? 1.68:fox ? 0.69:cat ? 0.26:0.37),0,1))
        let x=V(s*z.z,0,-s*z.x)
        center=origin;lateral=x;axis=z
        let count=Self.span
        var map=[Float](repeating:-0.055,count:count*count)
        var dyes=[V](repeating:V(repeating:0.52),count:map.count)
        var directions=[V](repeating:z,count:map.count)
        let neutral=QuadSolver.rotX(-0.45)
        let q=shell.vertices.map { a -> V in
            let d=(doe ? neutral*(a.p.xyz-head):a.p.xyz-head)-origin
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
                        let j=y*count+x
                        let near=a.z+e.z*u+f.z*v
                        if near<=map[j] {continue}
                        let A=shell.vertices[Int(shell.indices[i])]
                        let B=shell.vertices[Int(shell.indices[i+1])]
                        let C=shell.vertices[Int(shell.indices[i+2])]
                        map[j]=near
                        dyes[j]=A.c.xyz*(1-u-v)+B.c.xyz*u+C.c.xyz*v
                        let direction=A.n.xyz*(1-u-v)+B.n.xyz*u+C.n.xyz*v
                        directions[j]=doe ? neutral*direction:direction
                    }
                }
            }
        }
        depths=map; pigments=dyes; normals=directions
    }
    func sample(_ x:Float,_ y:Float,_ table:[V])->V {
        let n=Self.span
        let a=min(Float(n-1),max(0,40+1000*x)),b=min(Float(n-1),max(0,40+1000*y))
        let i=min(n-2,Int(a)),j=min(n-2,Int(b)), k=j*n+i
        let dx=a-Float(i),dy=b-Float(j)
        let first=table[k]*(1-dx)+table[k+1]*dx
        let next=table[k+n]*(1-dx)+table[k+n+1]*dx
        return first+(next-first)*dy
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

// Carry a single, constant optical axis per eye. Both angles fit in
// the integer precision of a Float. Scene decodes them in the vertex
// stage, before interpolation. UV stays in units of the iris radius.
enum AnimalLens {
    static func angles(_ z:V)->Float {
        let azimuth=atan2(z.x,z.z)/Float.pi
        let elevation=asin(min(1,max(-1,z.y)))*(2/Float.pi)
        return round((azimuth+1)*2047.5)+4096*round((elevation+1)*2047.5)
    }
}

extension Mesh {
    func cornea(_ kind:String,_ skull:CompanionSkull,_ head:V,_ tilt:simd_float3x3,
                _ size:Float,_ t:Float,_ light:Float,_ feeding:Float,_ close:Bool,
                coat:CompanionCoat?=nil,mantle:WoodlandCoat?=nil,shut:Float=0) {
        let cat=kind=="cat",hare=kind=="hare",fox=kind=="fox",doe=kind=="sika"
        let pet = !hare && !fox && !doe
        let fur=coat ?? CompanionCoat(cat:cat,genes:nil)
        let wild=mantle ?? WoodlandCoat(fox:fox,genes:nil)
        let eyelid:Float=doe ? 222:cat ? 213:fox ? 214:hare ? 215:212
        let clock=doe ? t/(Float(Sika.loop)*0.1/426):t/(cat ? 5.76:hare ? 6.11:4.38)
        let beat = (clock-floor(clock))-0.439
        let blink=smooth(cat ? -0.061:-0.029,0,beat)*(1-smooth(0.008,cat ? 0.088:0.046,beat))
        let sun=pet ? light*smooth(-0.36,0.98,sin(t*0.89+2.4))*(cat ? 0.185:0.064):0
        let resting=cat ? smooth(0.31,0.93,sin(t*0.486-0.9))*0.069:0
        let pant=kind=="dog" ? smooth(0.22,0.83,sin(t*0.723-0.47)+0.19*sin(t*1.57))*light*(1-feeding):0
        let lid=max(shut,max(blink,max(sun+resting+pant*0.18,feeding*0.32)))
        let gaze=sin(t*1.46+2.4)*0.49+sin(t*0.79)*0.23
        let aim=doe ? P(0.0013*sin(Sika.angle(t,1.33)),0.0009*sin(Sika.angle(t,2.03))-0.0018*feeding)
                    :P(0.00172*gaze,0.00091*sin(2.04*t)-0.0018*feeding)
        let radius:Float=cat ? 0.0208:hare ? 0.0158:fox ? 0.0174:0.0177
        let globe:Float=cat ? 0.0267:hare ? 0.0215:fox ? 0.0221:0.0246
        let iris:Float=cat ? 0.0179:hare ? 0.0142:fox ? 0.0131:0.0144
        let columns=close ? 76:14, rows=close ? 26:6, folds=close ? 19:5
        let dilate:Float=(cat ? 0.78-0.361*light:fox ? 0.793-0.216*light:hare ? 0.765:0.754-0.126*light)
        let material:Float=doe ? 221.112:(cat ? 42:fox ? 53:hare ? 54:41)+(dilate+0.046*skull.young)*0.31
        let height:Float=cat ? 0.01181:hare ? 0.0116:fox ? 0.0092:0.0093
        for side:Float in [-1,1] {
            let orbit=Orbit.sample(kind,close,side)
            let pole=max(orbit.skin(0,0)+0.009,pet ? 0.0032:hare ? 0.0059:0.00421)
            let lateral=orbit.lateral,axis=orbit.axis
            func point(_ x:Float,_ y:Float,_ z:Float)->V {
                let q=orbit.center+lateral*x+up*y+axis*z
                return (head+tilt*(pet ? skull.local(q):q))*size
            }
            let angles=AnimalLens.angles(normalize(rotate(tilt*axis)))
            let first=start,span=UInt32(rows+2*folds+3)
            if measuringFace && pet {
                #if DETAIL_STUDY
                contactMarks.append(base+rotate(point(0,0,pole)))
                #endif
                let c=base+rotate(point(0,0,pole)-tilt*south*(cat ? 0.061:0.068)*size)
                faceCenter=side<0 ? c:((faceCenter ?? c)+c)*0.5
            }
            let width:Float=doe ? 0.0111:hare ? 0.0153:fox ? 0.0113:cat ? 0.0097:0.0084
            func edge(_ u:Float,_ arch:Float,_ x:Float,_ base:Float,_ sign:Float) -> V {
                let xx=x+u*width
                let dy:Float=kind=="dog" ? 0.01195:0.01324
                let yy=base+sign*(0.084+0.916*arch)*dy
                return V(xx,yy,orbit.skin(xx,yy))
            }
            // Match the slope at the shoulder of the socket, outside
            // the indentation baked into the skull.
            func slope(_ point:V,_ dx:Float,_ dy:Float) -> Float {
                let scale=0.002/max(0.001,length(P(dx,dy)))
                let z=orbit.skin(point.x+dx*scale,point.y+dy*scale)
                return max(-0.005,min(0.0095,(z-point.z)/scale))
            }
            for j in 0...columns {
                let u=sin((Float(j)/Float(columns)-0.5)*Float.pi),x=radius*u
                let arch=pow(max(0,1-u*u),hare ? 0.57:cat ? 0.67:0.75)
                let slant:Float=(hare ? 0.0012:cat ? 0.00255:fox ? 0.0035:0.00267-0.00136*pant)*u
                let crown:Float=pet && !cat ? 1.051-0.31*u-0.175*abs(u):1+(cat ? 0.188:0.22)*u
                let lower:Float=pet && !cat ? 0.854-0.053*u:1-(cat ? 0.088:hare ? 0.03:0.2)*u
                let top=slant+height*arch*crown
                let bottom=slant-height*arch*lower
                let seam=slant-(cat ? 0.0031:0.0024)*arch
                let shift:Float=0.0023*pant*arch
                let high=(lid>=0.99999 ? seam:top+(seam-top)*lid)+shift
                let low=(lid>=0.99999 ? seam:bottom+(seam-bottom)*lid)+shift
                let above=edge(u,arch,x,top,1),below=edge(u,arch,x,bottom,-1)
                let brow=slope(above,above.x-x,above.y-high)
                let socket=slope(below,below.x-x,below.y-low)
                // Independent edge vertices on the globe and the two lids
                // meet at identical positions. A closed eye has no triangles
                // interpolating from the iris material into a skin fold.
                for l in (-folds-1)...(rows+folds+1) {
                    let t=sat(Float(l)/Float(rows)),y=low+(high-low)*t
                    let z=sqrt(max(0.000005,globe*globe-x*x-y*y))
                    let normal=normalize(lateral*x+up*y+axis*z)
                    let depth=max(pole+z-globe,orbit.skin(x,y)+(hare ? 0.0028:0.00135))
                    let upper=l>rows, sign:Float=upper ? 1:-1
                    let cover=l<0 || upper
                    let a=Float(max(0,max(-l-1,l-rows-1)))/Float(folds)
                    let cheek=upper ? above:below
                    let xx=x+(cheek.x-x)*a
                    let yy=y+(cheek.y-y)*a
                    let skin=orbit.skin(xx,yy)
                    // A cubic Hermite arc bridges the recess at the
                    // bottom of each socket. Matching the cheek slope
                    // prevents a moving hollow under the lower lid.
                    if cover {
                        let m1=upper ? brow:socket
                        let m0=min(0,(cheek.z-depth)*0.43)-0.00132
                        let arc=depth+(cheek.z-depth)*a*a*(3-2*a)
                        let z=arc+a*(1-a)*(m0*(1-a)-m1*a)
                        let bead=0.00031*sin(min(1,a*4.13)*Float.pi)
                        let fold=z+bead+0.00071*sin(a*Float.pi)
                        let thick=max(fold,skin+0.00041)-smooth(0.731,1,a)*0.00121
                        let vertex=a>0 ? point(xx,yy,thick):point(x,y,depth)
                        let n=normalize(normal+up*(sign*min(1,a*4)*0.18)+axis*min(1,a*4)*0.85)
                        let shell=orbit.sample(xx,yy,orbit.normals)
                        let fade=smooth(0.256,0.848,a)
                        let shape=n*(1-fade)+shell*fade
                        let sn=length_squared(shape)<0.00001 ? n:normalize(shape)
                        let rest=orbit.center+lateral*xx+up*yy+axis*skin
                        let tone=orbit.sample(xx,yy,orbit.pigments)
                        let pigment=doe ? tone:pet ? fur.color(tone,rest):wild.color(tone,rest)
                        let band=length(P(xx-x,yy-y))*188
                        // Carry distance from the lashes in the unused
                        // length of the normal, as with the human eyelids.
                        add(vertex,(tilt*sn)*(1+sign*band/32),pigment,eyelid+rest.z*0.5,rest.x,rest.y)
                    } else {
                        let correction:Float=hare ? 0.0007:fox ? 0.0029:cat ? 0.0007:0.00034
                        let uv=(P(side*(x+correction),y)-aim)/iris
                        add(point(x,y,depth),tilt*normal,V(-1,t,angles),material,uv.x,uv.y)
                    }
                    if l > -folds-1 && l != 0 && l != rows+1 && j>0 && (cover || lid<0.99999) {
                        let k=start-1
                        if side>0 {face(k-span-1,k-1,k,k-span)}
                        else {face(k-1,k-span-1,k-span,k)}
                    }
                }
            }
            if close && instanced {
                fitLids(Int(first),Int(span),folds,columns,side)
                let crest=rotate(tilt*up)
                let fan=rotate(tilt*lateral)
                velvet(first,Int(span),folds,columns,crest,fan,size,side,kind)
            }
            // The two free margins converge at a single pole, but their
            // outside rows diverge. Join those rows around both canthi.
            for j in [0,columns] {
                let lo=first+UInt32(j)*span+UInt32(folds)
                let hi=lo+UInt32(rows+2)
                for k in 1...folds {
                    let a=lo-UInt32(k),b=hi+UInt32(k)
                    if k==1 {i += [a,lo,b]}
                    else {face(a,a+1,b-1,b)}
                }
            }
        }
    }

    private func fitLids(_ first:Int,_ stride:Int,_ folds:Int,_ columns:Int,_ side:Float) {
        v.withUnsafeMutableBufferPointer { pts in
            for j in 0...columns {
                for h in [1,-1] {
                    let end=first+stride*j+(h==1 ? 0:stride-1)
                    for k in 1..<folds {
                        let p=end+h*k
                        let dx=pts[p+(j==columns ? 0:stride)].p.xyz-pts[p-(j==0 ? 0:stride)].p.xyz
                        let dy=pts[p+1].p.xyz-pts[p-1].p.xyz
                        let n=side*cross(dx,dy)
                        let prior=pts[p].n
                        if length_squared(n)<1.0e-25 || dot(prior.xyz,n)<=0 {continue}
                        let blend=Float(min(3,min(k,folds-k)))*0.235*smooth(0.113,0.48,Float(k)/Float(folds))
                        let adjusted=normalize(prior.xyz*(1-blend)+normalize(n)*blend)
                        pts[p].n=F(adjusted*length(prior.xyz),prior.w)
                    }
                }
            }
        }
    }

    // Extend the cheek coat over the outer lid, keeping the wet inner
    // margin free. Each root is attached to one of the moving facets,
    // with stable barycentric coordinates throughout a blink. Write in
    // world space because both neighbours already include the head tilt.
    private func velvet(_ first:UInt32,_ stride:Int,_ folds:Int,_ columns:Int,
                        _ crest:V,_ fan:V,_ size:Float,_ side:Float,_ kind:String) {
        let g=gauze ?? Mesh()
        gauze=g
        let cat=kind=="cat",dog=kind=="dog"
        let pigment=rgb(cat ? 0x746960:dog ? 0x93532b:kind=="hare" ? 0x775e4c:0x804021)
        let cream=rgb(cat ? 0xc7bfb8:dog ? 0xd49a61:kind=="hare" ? 0xb49d87:0xba7742)
        var rng=RNG(seed:side<0 ? 2851:9103)
        let end=Int(first)+stride-1
        for upper in [false,true] {
            let rise=upper ? crest:-crest
            let sign=upper ? -1:1
            for j in 1..<(columns-1) {
                let u=sin((Float(j)/Float(columns)-0.5)*Float.pi)
                let d=Int(first)+stride*j
                let row=upper ? end+stride*j:d
                let limit=upper ? 17:14
                for k in 0..<limit {
                    let a=rng.r(0.102,0.976)
                    let n=Int((1-a)*Float(folds))
                    let q=row+sign*n
                    let a0=v[q],b=v[q+stride]
                    // Share the same diagonal as the actual lid strip.
                    let right=upper ? side<0:side>0
                    let c=v[q+sign+(right ? stride:0)]
                    var w1=rng.r(),w2=rng.r()
                    if w1+w2>1 {w1=1-w1;w2=1-w2}
                    let w0=1-w1-w2
                    let anchor=a0.p.xyz*w0+b.p.xyz*w1+c.p.xyz*w2
                    let normal=normalize(a0.n.xyz*w0+b.n.xyz*w1+c.n.xyz*w2)
                    let nap=rise*(rng.r(0.62,1.11)-0.48*abs(u))+fan*(u*0.96+rng.r(-0.16,0.66))
                    let fuzzy=normalize(nap-normal*dot(nap,normal)+normal*rng.r(0.136,0.44))
                    let tuft=(0.00165+0.00329*a)*rng.r(0.58,1.189)*(cat ? 0.83:1)*size
                    let start=anchor-normal*size*0.000038
                    let mid=anchor+(fuzzy+normal*0.155)*tuft*0.48
                    let tip=anchor+(fuzzy-normal*0.064)*tuft
                    let shade=k%3==0 ? cream:pigment
                    let actual=a0.c.xyz*w0+b.c.xyz*w1+c.c.xyz*w2
                    let dye=shade+(actual-shade)*smooth(0.09,0.67,a)
                    let tint=dye*(0.316+0.671*smooth(0.131,0.603,a))*rng.r(0.729,1.185)
                    let radius=rng.r(0.000033,0.000081)*size
                    let p=g.start
                    for l in 0...2 {
                        let o=l==0 ? start:l==1 ? mid:tip
                        let tangent=normalize(l==0 ? mid-start:l==1 ? tip-start:tip-mid)
                        let width=radius*(l==0 ? 1:l==1 ? 0.742:0.073)
                        let normal=F(tangent,211),ink=F(tint,Float(l)*0.5)
                        g.v.append(Vertex(p:F(o,-width),n:normal,c:ink))
                        g.v.append(Vertex(p:F(o,width),n:normal,c:ink))
                    }
                    g.face(p,p+1,p+3,p+2)
                    g.face(p+2,p+3,p+5,p+4)
                }
            }
        }
    }
}
