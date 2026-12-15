import Foundation
import simd

// Millimetres on the small animal, metres in the immutable template.
// A pair of single poles closes the seam. Do not emit a whole collapsed
// ring at each end of a finger, gland, antenna or lens.
extension PanelShop {
    static func interpolate(_ path:[F],_ fraction:Float)->F {
        let end=path.count-1,t=sat(fraction)*Float(end)
        let k=min(Int(t),end-1),u=t-Float(k)
        let b=path[k],c=path[k+1]
        let d0=(c-path[max(0,k-1)])*0.5
        let d1=(path[min(k+2,end)]-b)*0.5
        let line=b+(c-b)*smooth(0,1,u)
        return line+(d0*(1-u)-d1*u)*(u*(1-u))
    }

    // Each section is wound around its increasing longitudinal tangent.
    // A default tint is enough for tiny parts. Larger ones can sample
    // pigment and local ambient occlusion in the undeformed rest frame.
    func shellMM(_ sides:Int,_ span:Int,_ color:V,_ material:Float,
                 tint:((V,V)->V)?=nil,ring:(_ row:Int,_ azimuth:P)->V) {
        let first=m.start,last=first+1+UInt32((span-1)*sides)
        let ends=(ring(0,P(1,0)),ring(span,P(1,0)))
        let spoke=(0..<sides).map {j->P in
            let a=Float(j)*tau/Float(sides)
            return P(cos(a),sin(a))
        }
        let n=UInt32(sides)
        var before=[V](repeating:ends.0,count:sides)
        var now=spoke.map{ring(1,$0)}
        func tip(_ p:V,_ row:[V],_ sign:Float) {
            var a=V.zero
            for i in row.indices {a+=cross(row[i]-p,row[(i+1)%sides]-p)}
            let norm=length_squared(a)>1e-18 ? normalize(a)*sign:up
            m.add(p*0.001,norm,tint?(p,norm) ?? color,material)
        }
        tip(ends.0,now,-1)
        for j in 1..<span {
            let row=m.start
            let after=j+1==span ? [V](repeating:ends.1,count:sides):spoke.map{ring(j+1,$0)}
            for k in now.indices {
                let next=(k+1)%sides
                let h=now[next]-now[(k+sides-1)%sides]
                let a=cross(h,after[k]-before[k])
                let p=now[k],normal=length_squared(a)>1e-18 ? normalize(a):up
                m.add(p*0.001,normal,tint?(p,normal) ?? color,material)
                let u=row+UInt32(k),v=row+UInt32(next)
                if j==1 {m.i.append(first);m.i.append(v);m.i.append(u)}
                if j==span-1 {m.i.append(u);m.i.append(v);m.i.append(last)}
                else {m.face(u,v,v+n,u+n)}
            }
            before=now;now=after
        }
        tip(ends.1,before,1)
    }
    func lobeMM(_ center:V,_ r:V,_ color:V,_ material:Float,
                axis:V=south,vertical:V=up,n:Int?=nil,tint:((V,V)->V)?=nil) {
        let count=n ?? steps(5,9,17,33),span=max(3,(count+1)/2)
        let z=normalize(axis)
        let fallback=abs(z.x)<0.901 ? east:south
        let x=normalize(cross(abs(dot(z,vertical))>0.999 ? fallback:vertical,z))
        let y=cross(z,x)
        shellMM(count,span,color,material,tint:tint) {j,p in
            let angle=Float(j)*Float.pi/Float(span)
            let q=x*(p.x*r.x)+y*(p.y*r.y)
            return center-z*(r.z*cos(angle))+q*sin(angle)
        }
    }
    // Cubic centreline, radius in .w. Parallel transport keeps a flattened
    // fold from suddenly turning inside out as a knee bends past vertical.
    func spindleMM(_ knots:[F],_ color:V,_ material:Float,flatten:Float=1,
                   vertical:V=up,n:Int?=nil,per:Int?=nil,tint:((V,V)->V)?=nil) {
        let count=n ?? steps(5,9,17,31)
        let span=max(3,(per ?? steps(1,2,4,9))*(knots.count-1))
        let path=(0...span).map{Self.interpolate(knots,Float($0)/Float(span))}
        var frames=[(V,V)]()
        var side=V.zero
        for i in path.indices {
            let diff=path[min(i+1,span)].xyz-path[max(0,i-1)].xyz
            let z=length_squared(diff)>1e-13 ? normalize(diff):south
            side-=z*dot(side,z)
            if length_squared(side)<1e-9 {
                let dir=abs(dot(z,vertical))<0.99 ? vertical:(abs(z.x)<0.9 ? east:south)
                side=cross(dir,z)
            }
            side=normalize(side)
            let radius=(i==0 || i==span) ? 0:max(0.002,path[i].w)
            frames.append((side*radius,cross(z,side)*(radius*flatten)))
        }
        shellMM(count,span,color,material,tint:tint) {j,p in
            let axis=frames[j]
            return path[j].xyz+axis.0*p.x+axis.1*p.y
        }
    }
}
