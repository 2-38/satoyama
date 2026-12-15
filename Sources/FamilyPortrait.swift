import Foundation
import simd

// The off-screen family album uses the same fitted face as the world,
// without requiring a simulation actor, renderer or Metal command queue.
enum FamilyPortrait {
    static let side=112
    static func rgba(_ person:Resident,_ tick:Int)->[UInt8] {
        let m=Mesh()
        let t=person.died ?? person.departed ?? tick
        let a=Person(species:0,p:.zero,goal:.zero,identity:person.id)
        // Choose an open-eyed instant before the earliest blink.
        // A portrait has no ground plane in the village. Sampling
        // the terrain at (0, 0) lifted small children's feet past
        // their ears, leaving a trouser leg on either side of the head.
        m.human(a,person.id,true,0.18,true,person,t,levelGround:true)
        // Sample each pixel on a 2 by 2 grid. Hair tips and the rim
        // of the iris can both be narrower than one output pixel.
        let n=2*side
        var z=[Float](repeating:-10,count:n*n)
        #if DETAIL_STUDY
        var visible=[Int8](repeating:-1,count:n*n)
        #endif
        var pixels=[UInt8](repeating:0,count:4*n*n)
        let growth=person.stature(t),young=1-smooth(0,16,Float(person.age(t)))
        let frame=HeadProfile(person,t,young,growth)
        let scale=780/frame.apparent
        let origin=growth*(1.63-0.14*young)
        let light=normalize(V(-0.54,0.71,0.9))
        let points=m.v.map { q in V(q.p.x*scale+111.5,111.5-(q.p.y-origin)*scale,q.p.z) }
        for j in stride(from:0,to:m.i.count,by:3) {
            let i=Int(m.i[j]),k=Int(m.i[j+1]),l=Int(m.i[j+2])
            let p=points[i],q=points[k],r=points[l]
            let lo=simd_min(p,simd_min(q,r)),hi=simd_max(p,simd_max(q,r))
            if lo.y>=Float(n) || hi.y<0 || lo.x>=Float(n) || hi.x<0 || !lo.x.isFinite || !lo.y.isFinite {continue}
            let u=q-p,v=r-p,det=u.x*v.y-u.y*v.x
            if abs(det)<0.0001 {continue}
            for y in max(0,Int(lo.y))...min(n-1,Int(hi.y)) {
                for x in max(0,Int(lo.x))...min(n-1,Int(hi.x)) {
                    let dx=Float(x)-p.x,dy=Float(y)-p.y
                    let b=(dx*v.y-dy*v.x)/det,c=(dy*u.x-dx*u.y)/det,a=1-b-c
                    if min(a,b,c)<0 {continue}
                    let index=y*n+x,depth=a*p.z+b*q.z+c*r.z
                    if z[index]>=depth {continue}
                    z[index]=depth
                    #if DETAIL_STUDY
                    visible[index] = -1
                    #endif
                    let q0=m.v[i],q1=m.v[k],q2=m.v[l]
                    let normal=q0.n.xyz*a+q1.n.xyz*b+q2.n.xyz*c
                    let lightness=0.64+0.54*max(0,dot(normal,light))
                    var value=(q0.c.xyz*a+q1.c.xyz*b+q2.c.xyz*c)*lightness
                    if q0.n.w==30 {
                        // For eyes, RGB stores a viewing axis. Use the same
                        // iris coordinates as Metal, even for deceased kin.
                        // Each eye occupies a different 16-unit tile.
                        // Remove the integer offset before interpolation.
                        let code=(q0.p.w/16).rounded()
                        let tile=P(code*16,(q0.c.w/16).rounded()*16)
                        let uv=(P(q0.p.w,q0.c.w)-tile)*a+(P(q1.p.w,q1.c.w)-tile)*b+(P(q2.p.w,q2.c.w)-tile)*c
                        let radius=length(uv)
                        #if DETAIL_STUDY
                        if radius<0.85 {visible[index]=Int8((Int(code)/4)&1)}
                        #endif
                        let sclera=smooth(0.94,1.15,radius)
                        let tone=0.61+0.56*floor(code/8)/31
                        let pigment=V(0.042,0.032,0.029)+V(0.242,0.141,0.072)*tone*smooth(0.3,0.735,radius)
                        let white=V(0.81,0.75,0.68)*(1-0.22*smooth(1.1,2.1,abs(uv.x)))
                        value=(pigment*(1-sclera)+white*sclera)*(0.72+0.18*sat(normal.z))
                        value+=V(repeating:0.45*(1-smooth(0.10,0.33,length(uv-P(-0.30,0.25)))))
                    } else if q0.n.w>30.5 && q0.n.w<31.5 {
                        let x=q0.p.w*a+q1.p.w*b+q2.p.w*c
                        let d=abs(x-(x*4).rounded()*0.25)
                        let y=q0.c.w*a+q1.c.w*b+q2.c.w*c
                        let brow=(d-0.033)*52
                        let y0:Float=0.014-0.00415*brow*brow+0.00042*brow
                        let density=(1-smooth(0.0,0.0034,abs(y-y0)))*(1-smooth(0.66,1.1,abs(brow)))
                        value*=1-0.49*density
                    } else if q0.n.w==38 {
                        let grain=q0.p.w*a+q1.p.w*b+q2.p.w*c
                        value*=1.17+0.12*sin(grain*2.45)
                    }
                    for h in 0...2 {pixels[index*4+h]=UInt8(sat(value[h])*255)}
                    pixels[index*4+3]=255
                }
            }
        }
        #if DETAIL_STUDY
        for eye:Int8 in [0,1] {
            var dark=0
            for k in visible.indices where visible[k]==eye && pixels[k*4]<113 {dark+=1}
            Study.require(dark>=10,"iris missing from album")
        }
        #endif
        // Reduce to straight-alpha RGBA as expected by the image
        // provider. Transparent samples cannot darken a fine strand.
        var result=[UInt8](repeating:0,count:4*side*side)
        for y in 0..<side {
            for x in 0..<side {
                let src=8*(y*n+x),dst=4*(y*side+x)
                let next=src+n*4
                func sum(_ i:Int)->Int {
                    Int(pixels[src+i])+Int(pixels[src+4+i])+Int(pixels[next+i])+Int(pixels[next+4+i])
                }
                let count=sum(3)/255
                if count==0 {continue}
                for c in 0..<3 {result[dst+c]=UInt8((sum(c)+count/2)/count)}
                result[dst+3]=UInt8((255*count+2)/4)
            }
        }
        return result
    }
}
