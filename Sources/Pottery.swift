import Foundation
import simd

// Dimensions below are in the neutral body frame. For two people sharing
// the piece the arm solver supplies the same absolute scale to both.
extension Mesh {
    // Attach rigid items after the joint pose. The same youth proportions
    // and stature transform apply to skin and to each instance basis. Only
    // pieces sewn onto the trunk inherit the extra crouch about the pelvis.
    func dressFittings(_ first:Int,_ torso:Int,_ center:V,_ lean:simd_float3x3,
                       _ youth:Float,_ size:Float) {
        guard first<parts.count else {return}
        let widening=1+0.084*youth
        for j in first..<parts.count {
            let part=parts[j]
            var t=part.transform
            func pitched(_ q:V)->V {
                j<torso ? q:rotate(lean*V(dot(q,right),q.y,dot(q,forward)))
            }
            let q=pitched(t.anchor.xyz-center)+center-base
            let shape=V(widening,q.y<0.9 ? 1-0.155*youth:1,widening)
            func direction(_ d:F)->F {F(pitched(d.xyz)*shape*size,d.w)}
            let h=q.y-min(q.y,0.9)*0.155*youth
            t.anchor=F(base+V(widening*q.x,h,widening*q.z)*size,t.anchor.w)
            t.x=direction(t.x);t.y=direction(t.y);t.z=direction(t.z)
            parts[j]=Fitting(shape:part.shape,transform:t,size:part.size*size,
                             radius:part.radius*size*widening)
        }
    }

    func curbSleeve(_ first:Int,_ center:V,_ sip:Float,_ size:Float) {
        let axis=rotate(normalize(V(0,1,-0.70*sip)))
        let origin=base+rotate(center)
        for j in first..<v.count {
            let d=(v[j].p.xyz-origin)/size
            if length_squared(d)>0.012 {continue}
            let h=dot(d,axis)
            let radial=d-h*axis
            let r=length(radial)
            let shell=Crockery.radius(max(-0.045,min(h,0.044)))+0.004
            if r>=shell || r<0.0001 {continue}
            let margin=(shell-r)*smooth(0.065,0.046,abs(h))
            v[j].p+=F(radial*(size*margin/r),0)
        }
    }

    func teaCup(_ center:V,_ sip:Float,_ fill:Float,_ size:Float=1) {
        let axis=normalize(V(0,1,-0.70*sip)),along=cross(east,axis)
        if instanced {
            let white=V(repeating:1)
            fit(.yunomi,center,east*size,axis*size,along*size,white,
                size:0.102*size,bounds:0.070*size)
            if fill>0.01 {
                fit(.inside,center,east*size,axis*size,along*size,white,
                    size:0.084*size,bounds:0.067*size,phase:sat(fill))
            }
            return
        }
        // Geometry-only inspection and fit tests use the same wheel profile.
        let first=start,shape=Crockery.outer
        let transform=simd_float3x3(columns:(east,axis,along))
        for a in shape.v {
            add(center+(transform*a.p.xyz)*size,transform*a.n.xyz,a.c.xyz,a.n.w,a.p.w,a.c.w)
        }
        for index in shape.i {i.append(first+index)}
    }

    // Turn the whole section, including a concave foot ring and a rounded
    // lip. Positive gradients face the outer wall, negative ones the water.
    func kiln(_ level:Int) {
        let count=[24,56,124,256][level]
        let glaze=rgb(0xf1f1dc),clay=rgb(0xba8a61)
        var profile=[P]()
        func station(_ r:Float,_ h:Float) {profile.append(P(r,h)*0.001)}
        station(0,-45);station(16,-45);station(23,-43.8);station(25,-43.8)
        station(26,-44.6);station(27,-45);station(30,-45);station(31,-44.6)
        station(31.3,-43.6);station(31.3,-42.1);station(32,-41.6)
        station(33.6,-41.1);station(34.6,-40.3)
        let outer=[3,13,31,76][level]
        for k in 0...outer {
            let h:Float = -0.0395+0.0695*Float(k)/Float(outer)
            profile.append(P(Crockery.radius(h),h))
        }
        station(49,36);station(50.83,43.32);station(51,44)
        station(50.89,44.51);station(50.51,44.89);station(49.9,45.09)
        station(47.32,45.25);station(46.58,45.19);station(46,45)
        let edge=profile.count-1
        let inside=[3,11,26,67][level]
        for k in 1...inside {
            let t=Float(k)/Float(inside)
            station(46-15*t,45-84*t)
        }
        station(0,-39)
        func ringPoint(_ row:Int,_ angle:Float)->V {
            let p=profile[row]
            let outer=row<edge
            let engage=smooth(0.028,0.035,p.x)*(1-smooth(0.027,0.042,p.y))
            let uneven=sin(1193*p.y+0.37*cos(3*angle))+0.37*sin(3542*p.y+cos(angle))
            let ridges:Float=outer ? 0.000064*uneven+0.000097*cos(angle*5+64*p.y):0
            return dir(angle)*(p.x+ridges*engage)+up*p.y
        }
        let last=profile.count-1
        for j in 0...last {
            let r=start
            let h=profile[j].y
            let tint=j<9 ? clay:glaze
            let material:Float=j<edge ? 119:119.125
            for k in 0...count {
                let t=Float(k)/Float(count),a=t*tau
                let pos=ringPoint(j,a)
                let normal:V
                if j==0 || j==last {normal=j==0 ? -up:up}
                else {
                    let dh=ringPoint(j+1,a)-ringPoint(j-1,a)
                    let da=ringPoint(j,a+0.001)-ringPoint(j,a-0.001)
                    normal=normalize(cross(da,dh))
                }
                add(pos,normal,tint,material,t,h)
                if k==0 || j==0 {continue}
                let d=r+UInt32(k),b=d-UInt32(count+1)
                if j==1 {i += [b,d,d-1]}
                else if j==last {i += [b-1,b,d]}
                else {face(b-1,b,d,d-1)}
            }
        }
    }

    // A unit disk; the vertex function intersects each spoke with the
    // actual tilted wall, clipping to the bottom on the uphill side.
    func liquidGrid(_ level:Int,_ drinking:Bool) {
        let n=drinking ? [16,48,112,224][level]:[28,84,196,336][level]
        let rows=drinking ? [2,5,15,42][level]:[4,17,48,134][level]
        let mat:Float=drinking ? 120:45
        let root=start
        add(.zero,up,V(repeating:1),mat,0,0)
        for j in 1...rows {
            let first=start
            let fraction=Float(j)/Float(rows)
            let radius=fraction*(1+0.70*(1-fraction))
            for k in 0..<n {
                let d=dir(Float(k)*tau/Float(n))*radius
                add(d,up,V(repeating:1),mat,d.x,d.z)
                let a=first+UInt32(k),b=first+UInt32((k+1)%n)
                if j==1 {i += [root,a,b]}
                else {face(a-UInt32(n),a,b,b-UInt32(n))}
            }
        }
    }
}
