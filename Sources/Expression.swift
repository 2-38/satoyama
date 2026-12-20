import Foundation
import simd

// Sparse positional and normal differences in the neutral head's local frame.

// The two height profiles are measured from the intersection of the posed
// lid and the cornea at 2 mm stations, starting 12 mm nasal to the pupil.
// They remain in the eye socket when the pigment moves in a saccade.
enum Eyelid {
    // The clear zone grows rapidly in infancy, well ahead of the
    // surrounding face. The pigment disc sits behind the refracting
    // surface, so it is a little smaller than the visible ring.
    static func pigmentRadius(_ age:Float)->Float {
        0.004784+0.000734*smooth(0,2,age)+0.000012*smooth(2,14,age)
    }
    static let rings=26,sectors=72
    static let vertices=(rings+1)*sectors
    // Corneal support extends to each canthus. Keep the pigment and
    // the saccade in physical units rather than stretching the iris.
    static func span(_ woman:Bool)->Float {woman ? 1.313:1.356}
    static let male:[P]=[P(-2.9,-2.9),P(-3.2,-1.8),P(-3.8,0.5),P(-4.2,1.6),P(-4.5,2.2),P(-4.7,2.5),
        P(-4.7,2.7),P(-4.7,2.7),P(-4.5,2.5),P(-4.1,2),P(-3.1,1.2),P(-2.3,-0.1),P(-1.6,-1.6)]
    static let female:[P]=[P(-3,-2),P(-3.2,1),P(-3.6,2.3),P(-3.9,3.1),P(-4.2,3.5),P(-4.4,3.7),
        P(-4.4,3.8),P(-4.4,3.8),P(-4.3,3.5),P(-3.7,2.9),P(-3,2),P(-2.1,-0.8),P(-1.68,-1.68)]
    // The lower arc is deepest just inside centre. The upper fold
    // recedes toward both corners, more steeply at the outside.
    static func margin(_ x:Float,_ woman:Bool)->P {
        let rise:Float = -0.33+0.88*smooth(0,10,-x)+1.27*smooth(0.5,11,x)
        let roof:Float=(woman ? 0.79:1.45)+0.19*smooth(0,8,-x)-0.52*smooth(2,10,x)
        let tilt:Float=0.86*smooth(1,11,x)-0.38*smooth(2,10,-x)
        // Redrape the inferior edge across the inner ligament.
        // A rounded trough just medial to centre replaces an
        // angular notch tangent to the visible tear lake.
        let valley:Float=0.117*smooth(4,8,-x)*(1-smooth(9.5,12.8,-x))
        // Rotate both arcs down into the inner commissure. A flatter
        // lateral shoulder returns to the free edge a little above it.
        // Offsets in the unstretched frame, before the family profile.
        let nose=min(1.13,max(0,-x)*0.1)
        let outer=min(1.1,max(0,x)*0.1)
        let inner=nose*nose,temple=outer*outer
        let bridge:Float=(woman ? 0.288:-0.153)*(1-smooth(2,10,abs(x)))
        let peak=bridge-inner*(woman ? 4.16:3.43)-temple*(woman ? 1.727:1.971)
            - 0.343*smooth(1.4,5.9,-x)*(1-smooth(8,11,-x))
        let root:Float = -inner*(woman ? 0.998:1.185)-temple*(woman ? 2.216:1.829)
        let flare=(woman ? Float(0.237):0.116)*smooth(-1.88,4.82,x)*(1-smooth(6.17,9.64,x))
        let crown=(woman ? Float(0.31):0.19)*smooth(4,7.98,x)*(1-smooth(8,10.13,x))
        let taper:Float=(woman ? 0.32:0.29)*smooth(6.46,9.9,-x)-(woman ? 0.384:0.403)*smooth(7.46,10.59,x)
        let soften=(woman ? Float(0.17):0.104)*smooth(0,5,abs(x))*(1-smooth(5.71,8.46,abs(x)))
        // Let the lower lid fall in a shallow arc towards the pupil.
        // The outer fold tightens a few millimetres later so the
        // skin does not kink at the edge of the iris.
        let tear=(woman ? Float(0.682):0.62)*smooth(1.02,11.11,-x)
        let shade=(woman ? Float(1.245):0.577)*smooth(4.93,10.29,x)
        let rest:Float=(woman ? -0.106:0.059)*(1-smooth(0,8,abs(x)))
        let turn=(woman ? Float(0.886):0.754)*smooth(8.03,11.56,x)
        let fall:Float=0.34*smooth(6.52,10.64,-x)
        let medial:Float=0.079*smooth(2,5.91,-x)*(1-smooth(5.91,8.31,-x))
        let arc=(woman ? Float(0.177):0.044)*smooth(1.22,4.44,x)*(1-smooth(6.91,9.18,x))
        // Follow the round of the globe. It sits a little deeper
        // under the pupil and rises earlier towards the nose.
        let seat=(woman ? Float(0.441):0.808)*(1-smooth(1.3,8.83,abs(x-1.31)))
        let lowWing=(woman ? Float(0.271):0.061)*smooth(0.2,4.84,x)*(1-smooth(5.62,8.1,x))
        let nearWing=(woman ? Float(0.218):0.048)*smooth(4.33,7.1,-x)*(1-smooth(7.7,10,-x))
        let nasal=(woman ? Float(1.116):1.269)*smooth(3.67,8.92,-x)
        let innerTuck=(woman ? Float(0.117):0.016)*smooth(0.3,1.34,-x)*(1-smooth(2.28,4.68,-x))
        let lateral=(woman ? Float(0.91):1.093)*smooth(2.38,9.09,x)
        let sill=seat+lowWing+nearWing-innerTuck
        return P(rise+tilt-valley+root+tear-shade+rest-sill,
                 roof+tilt+peak+flare+taper+crown-soften+medial-turn-fall+arc-nasal-lateral)
    }
    static func gap(_ local:P,_ woman:Bool,_ blink:Float)->P {
        let curve=woman ? female:male
        let h=min(12,max(0,local.x*0.5+6))
        let i=min(11,Int(h))
        let p=curve[i]+(curve[i+1]-curve[i])*(h-Float(i))
        let line=margin(local.x,woman)
        let lower=p.x+line.x+blink*(0.43-0.74*smooth(6,10,local.x))
        let upper=p.y+line.y+(lower-p.y-line.y)*min(1,1.077*blink)
        return P(upper-local.y,local.y-lower)
    }
    // Stagger the folds on the two sides of the palpebral fissure.
    // All parameters here use the rest frame in mm. The groove above
    // the lashes opens out as the upper lid descends.
    private static func ridges(_ x:Float,_ y:Float,_ z:Float,_ woman:Bool)->(F,P) {
        let u=x/12
        let gate=smooth(4.8,10.6,z)*(1-smooth(0.76,1.48,abs(u)))
        let upper=(woman ? Float(3.61):2.38)+0.78*u-3.57*u*u
        let lower=(woman ? Float(-4.34):-4.82)+0.17*u+3.99*max(0,u)*max(0,u)
        func bell(_ t:Float,_ radius:Float)->Float {
            let r=t/radius
            return exp(-r*r)
        }
        // Two crease paths. One runs parallel to the lashes. The
        // second merges into the nasal fold. Use the exposed distance
        // above the lashes in primary gaze (doi:10.1038/s41598-017-14829-4, Fig. 1)
        // as a visual guide rather than the height on a closed lid.
        let hem=upper+(woman ? 4.61:4.51)+0.573*u-2.218*u*u
        let tail=1-smooth(0.70,1.12,u)
        let span=smooth(-1.07,-0.42,u)*tail
        func crease(_ t:Float)->P {
            let shelf=0.14*bell(t+1.85,1.75)+0.46*bell(t-2.45,3.05)
            let shade=bell(t,1.28)
            return P(shelf-0.42*bell(t,1.46),shade)
        }
        let free=crease(y-hem)*span
        let slope=1.16+1.58*smooth(0.41,0.8,-u)-0.59*smooth(0,0.71,u)
        let joined=crease(y-hem+slope)*(smooth(-0.725,0.08,u)*tail)
        let height=lower-2.66+0.15*u
        let bag=0.478-0.188*max(0,-u)
        let pouch=0.76*bag*bell(y-height,2.86)-0.082*bell(y-height+2.81,1.57)
        // Turn the inferior rim into the same commissure as the
        // upper lid. Carry the outer fold through a full blink.
        let rim=0.42*bell(x-10.37,3.55)*bell(y+1.73,2.95)
        let q=y+(woman ? 0:1.218)+0.09*(x-12)
        let tailEnd=smooth(8.8,13.0,x)*(1-smooth(14.5,20.8,x))*smooth(1.5,6.8,z)
        let canthus=(woman ? Float(0.32):0.38)*tailEnd*bell(q,2.65)
        // A low fold drapes over the inner corner and fades smoothly
        // into the lateral brow and temple without forming a step.
        // Its crease and the high fold both unroll with the blink.
        let crescent=bell(y-hem-1.32,4.15)
        let turn=bell(y-hem,2.65)
        let hooded=(0.20*crescent+0.11*turn)*bell(x+0.4,11.2)
        let hoodLine=0.14*joined.x*smooth(-0.073,0.843,u)*(1-smooth(0.55,1.08,u))
        let bridge=bell(x+10.32,3.47)*bell(y-0.59,4.96)
        let drape=0.577*bridge+hooded+hoodLine
        let cover=bell(x+10.17,3.24)*bell(y+0.45,5.16)
        // Blend the nasal wall into the upper lid. Expanding the
        // opening leaves a hollow between these surfaces. Its depth
        // peaks at a different location on the two neutral heads.
        let root:Float
        if woman {
            root=1.484*bell(x+18.76,3.69)*bell(y+1.28,8.03)
                - 0.385*bell(x+14.81,2.52)*bell(y-2.08,8.32)
        } else {
            root=1.67*bell(x+17.81,4.06)*bell(y+1.06,8.11)
                - 0.65*bell(x+12.65,2.89)*bell(y+2.57,10.36)
        }
        let soft=(woman ? Float(0.834):0.431)*bell(x+10.76,4.2)*bell(y-7.47,4.85)
        let saddle=(root+soft)*smooth(4.15,8.86,z)*smooth(-25.89,-22.12,x)*(1-smooth(13,17.95,abs(y)))
        let common=(pouch+0.29*cover)*gate+rim*smooth(4,8,z)+saddle+canthus
        return (F(common,free.x*gate,(drape+0.17*cover)*gate,joined.x*gate),P(free.y,joined.y)*gate)
    }
    // Both margins follow vertical gaze. Carry the displacement
    // through the pupil and let it die off at the two attachments.
    static func travel(_ x:Float)->Float {
        let h=min(1,abs(x)/15.47)
        let taper=1-h*h
        return taper*taper*(1+1.106*h*h)
    }
    struct Offset {
        let index:Int
        let spread,lifted,travel,side,open,slide:Float
        let ridge,turn,drape,inner:V
        let pigment:P
    }
    fileprivate static func shape(_ name:String,_ blink:[Expression.Delta],_ vertices:[Vertex])->[Offset] {
        var closing=Array(repeating:Float(0),count:vertices.count)
        let amount:Float=name=="male" ? 615:649
        for d in blink {closing[d.index] = -d.position.y*amount}
        // Round the lower waterline. Close the remaining nasal slit while
        // relieving excess travel on the opposite side. Move the lash
        // guides through the very same field as the surrounding skin.
        var offsets=[Offset]()
        let female=name=="female"
        let mid:Float=female ? 31.5:31.7
        let zRef:Float=female ? 1.19:2.19
        let stretch=span(female)
        // Smooth quadratic lateral orbital/temple recession dz(X) on the
        // neutral skull so widening the eye slides outer skin along the
        // curved temple instead of extruding a forward ledge below the brow.
        let skullB:Float=female ? -0.4472:-0.4643
        let skullC:Float=female ? -0.03456:-0.03564
        func lateralSpread(_ x:Float,_ y:Float,_ z:Float)->(dx:Float,dz:Float) {
            let horizontal:Float
            if x>0 {
                horizontal=smooth(-10,2,z)*(1-smooth(11,32,x))*(1-smooth(5.5,20,abs(y)))
            } else {
                horizontal=smooth(0,6,z)*(1-smooth(11,26,-x))*(1-smooth(6,18,abs(y)))
            }
            let outer=smooth(6.2,10.1,x)*(1-smooth(11.2,15.8,x))
            let gather:Float=0.76*outer*smooth(-2.7,-0.1,y)*(1-smooth(0.3,3.7,y))
            let sweep=(female ? Float(1.08):0.29)*smooth(5.82,13.19,-x)
            let reach=smooth(10.02,18.25,-x)
            let width=(1-0.447*reach)*horizontal
            let dx=((stretch-1)*x+gather+sweep)*width
            guard x>0,dx>0 else {return (dx,0)}
            // Keep the palpebral fissure and lash margins unaffected while
            // carrying skin outside the opening smoothly back onto the temple.
            let rx=x/11.5,ry=y/7.2
            let follow=smooth(0.95,1.85,sqrt(rx*rx+ry*ry))*smooth(3.5,13.5,x)
            let u0=x+mid-40
            let dz=dx*(skullB+skullC*(2*u0+dx))*follow
            return (dx,dz)
        }
        for (i,v) in vertices.enumerated() {
            let x=abs(v.p.x)*1000-mid
            let y=v.p.y*1000-0.15,z=v.p.z*1000-zRef
            if z <= -10 || abs(y)>21 || abs(x)>33 {continue}
            let sx:Float=v.p.x<0 ? -1:1
            let spread=lateralSpread(x,y,z)
            let dx=spread.dx*sx
            let inCore=z>0 && abs(y)<=18 && abs(x)<=26
            let front=inCore ? smooth(5,11,z)*(1-smooth(10.5,14.5,abs(x))):0
            let outer=inCore ? smooth(6.2,10.1,x)*(1-smooth(11.2,15.8,x)):0
            let eyelid=inCore ? smooth(6,11,-x):0
            let low=inCore ? (1-smooth(-5-1.51*eyelid,-2+0.45*eyelid,y))*smooth(-13,-7,y):0
            let rim:Float=inCore ? 0.06+1.38*smooth(1,12,-x)+0.36*smooth(1.5,11,x):0
            let aperture=inCore ? (1-low)*smooth(-3,-1.4,y)*(1-smooth(3,9,y))*(0.59-0.29*smooth(1,9,x)):0
            let seal=inCore ? smooth(0.35,1.7,closing[i])*smooth(5,11,z)*(0.9*smooth(0,7,x)-0.4*smooth(0,10,-x)):0
            // Tuck the inferior margin up toward the lateral corner,
            // with an asymmetric upper arc and a rounded medial taper.
            let line=inCore ? margin(x,female):.zero
            let bottom=line.x,roof=line.y
            let socket=inCore ? smooth(4,10,z)*(1-smooth(11.1,18.4,abs(x)))*smooth(-13,-5.5,y)*(1-smooth(4.4,14,y)):0
            let blend=inCore ? smooth(-4.2-1.21*eyelid,-0.8+2.81*eyelid,y):0
            let hem=inCore ? 0.44*outer*(1-smooth(-2.2,0.34,y)):0
            let open=front*(low*rim+aperture)+socket*(bottom+(roof-bottom)*blend+hem)
            // Close the short lateral seam that opens when seen
            // nearly edge-on. Ease the superior rim onto the lower one.
            let meet=inCore && female ? outer*smooth(0.1,1.55,closing[i])*smooth(3.1,7.7,z):0
            let closed=front*low*(rim+0.43)+seal+socket*bottom-0.628*meet
            // Run the outer crease into the temple without dragging
            // the lash line down to the depth of the old corner.
            let corner=inCore ? smooth(8.46,11.41,x)*(1-smooth(16.8,22.55,x))*smooth(2.46,5.11,z):0
            let feather=corner*(1-smooth(1.24,7.5,abs(y+0.93)))
            let fan=feather*((female ? 0.462:0.807)-1.924*smooth(10.87,17.49,x))
            if abs(open)+abs(closed)+abs(dx)+abs(spread.dz)>0.001 {
                let h:Float=0.16
                let (m,shade)=inCore ? ridges(x,y,z,female):(F.zero,P.zero)
                let xr=inCore ? ridges(x+h,y,z,female):(F.zero,P.zero)
                let xl=inCore ? ridges(x-h,y,z,female):(F.zero,P.zero)
                let ya=inCore ? ridges(x,y+h,z,female):(F.zero,P.zero)
                let yb=inCore ? ridges(x,y-h,z,female):(F.zero,P.zero)
                let sr=lateralSpread(x+h,y,z),sl=lateralSpread(x-h,y,z)
                let sa=lateralSpread(x,y+h,z),sb=lateralSpread(x,y-h,z)
                let dSide=max(0.35,1+(sr.dx-sl.dx)/(2*h))
                let dzx=(sr.dz-sl.dz)*(sx/(2*h)),dzy=(sa.dz-sb.dz)/(2*h)
                let a=(xr.0-xl.0)*(sx/(2*h)),b=(ya.0-yb.0)/(2*h)
                // Normal tilt and depth are a single profile. The lower
                // lid keeps its shape through the upper lid's travel.
                let base=V(a.x+dzx,b.x+dzy,(m.x+spread.dz)*0.001),fold=V(a.y,b.y,m.y*0.001)
                offsets.append(Offset(index:i,spread:dx*0.001,lifted:(open+fan)*0.001,
                    travel:(closed-open)*0.001,side:dSide,
                    open:socket*blend*(1-smooth(3,10,abs(x))),
                    slide:inCore ? travel(x)*smooth(5.2,10.47,z)*(1-smooth(5.87,17.63,abs(y))):0,ridge:base,turn:fold,
                    drape:V(a.z,b.z,m.z*0.001),inner:V(a.w,b.w,m.w*0.001),pigment:shade))
            }
        }
        return offsets
    }
}


// An eyelid masks the globe even where the front of the lid has
// already left the sphere. Find its projected lip after each pose.
// The old coarse clearance still serves the low-resolution head.
struct LacrimalRim {
    private struct Edge { let a,b:Int, lower:Bool }
    private let edges:[Edge]
    static let male=LacrimalRim("male"),female=LacrimalRim("female")
    private init(_ name:String) {
        let skin=Surface.get(name)
        var strokes=[Edge]()
        for j in stride(from:0,to:skin.indices.count,by:3) {
            for k in 0..<3 {
                let i=Int(skin.indices[j+k]),h=Int(skin.indices[j+(k+1)%3])
                if h<=i {continue}
                let a=skin.vertices[i],b=skin.vertices[h]
                if abs(a.p.y)>0.009 || abs(abs(a.p.x)-0.032)>0.016 || a.p.z<0.004 {continue}
                let tilt=a.n.y+b.n.y
                if abs(tilt)<0.68 {continue}
                // A crease on the upper lid can face upward too. Keep
                // it out of the projected profile of the lower lid.
                if tilt>0 && a.p.y+b.p.y>0 {continue}
                strokes.append(Edge(a:i,b:h,lower:tilt>0))
            }
        }
        edges=strokes
    }
    // 0.5 mm sampling across the free margin. Both coordinates in
    // the resulting section are in the same unstretched mm as gap().
    func profile(_ mesh:Mesh,_ start:Int,_ center:V,_ side:Float,
                 _ right:V,_ up:V,_ front:V,_ woman:Bool,_ eyes:EyeMotion)->[P] {
        let count=49,stretch=Eyelid.span(woman)
        let lateral=right*(side/stretch)
        let pole=mesh.base+mesh.rotate(center)
        var bounds=[P](repeating:P(-18,18),count:count)
        let glance=eyes.fixation(side)*1000
        for e in edges {
            let v=(mesh.v[start+e.a].p.xyz-pole)*1000
            let x0=dot(v,lateral)
            if abs(x0)>15 {continue}
            let w=(mesh.v[start+e.b].p.xyz-pole)*1000
            let x1=dot(w,lateral)
            let dx=x1-x0
            if abs(dx)<0.0001 {continue}
            let lo=max(0,Int(ceil(24+2*min(x0,x1))))
            let hi=min(count-1,Int(floor(24+2*max(x0,x1))))
            if hi<lo {continue}
            for j in lo...hi {
                let x=Float(j)*0.5-12
                let p=v+(w-v)*((x-x0)/dx)
                let y=dot(p,up)
                let a=P(x/14.2,y/13.9)
                let local=P(x*(side*stretch),y)-glance
                let sag=sqrt(max(0,1-dot(a,a)))*14.1
                let bulge=(1-smooth(1.11,6.438,length(local)))*0.32
                if dot(p,front)<sag+bulge-0.078 {continue}
                if e.lower {bounds[j].x=max(bounds[j].x,y)}
                else {bounds[j].y=min(bounds[j].y,y)}
            }
        }
        for j in 0..<count {
            let x=Float(j)*0.5-12
            let motion=eyes.glide*1000*Eyelid.travel(x)
            let g=Eyelid.gap(P(x,-motion),woman,eyes.lids)
            // Include the inherited height when picking a fallback.
            // A high crease on a child's face can otherwise put the
            // visible edge beyond the band's expected location.
            let lift=eyes.lift*1000*(1-smooth(3,10,abs(x)))
            let fallback=P(-g.y,g.x+lift)
            for i in 0...1 {
                let diff=abs(bounds[j][i]-fallback[i])
                // At the outer corner a lifted cheek raises the visible
                // lower margin beyond the resting contour. The profile
                // comes from posed skin. Reject only distant outliers.
                let limit:Float=i==0 && bounds[j].x>fallback.x ? 4.46:1.85
                if diff>limit {bounds[j][i]=fallback[i]}
            }
        }
        return bounds
    }
    static func clearance(_ local:P,_ margin:[P])->P {
        let x=min(48,max(0,local.x*2+24)), i=min(47,Int(x))
        let p=margin[i]+(margin[i+1]-margin[i])*(x-Float(i))
        return P(p.y-local.y,local.y-p.x)
    }
}

// Locate each of the 263 eyebrow guides on the neutral forehead once.
// The two derivatives refer to the same triangles as the root, including
// during eye closure, inherited head growth and the last lean of the body.
struct BrowLine {
    struct Binding {
        let a,b,c:Int, weights:V, along:P, x:Float
    }
    static let man=BrowLine("male"),woman=BrowLine("female")
    let anchors:[Binding]
    // Falloff of the resting arch before expression, inherited variation
    // and growth. Keep the arch soft at the head, highest just outside
    // the centre, then turn down towards the fine end of the brow.
    static func height(_ u:Float)->Float {
        0.01575+0.00219*smooth(0.015,0.039,u)-0.00245*smooth(0.041,0.054,u)
    }
    private init(_ name:String) {
        let face=Surface.get(name),lids=Surface.get(name+"Lids")
        guard lids.vertices.count==5928 else {anchors=[];return}
        var candidates=[(Int,Int,Int)]()
        for k in stride(from:0,to:face.indices.count,by:3) {
            let i=Int(face.indices[k])
            let p=face.vertices[i].p.xyz
            if p.z > -0.025 && abs(p.y-0.016)<0.021 && abs(p.x)<0.063 {
                candidates.append((i,Int(face.indices[k+1]),Int(face.indices[k+2])))
            }
        }
        var roots=[Binding]()
        for j in 0..<263 {
            let k=j*12, v=lids.vertices
            let rest=(v[k].p.xyz+v[k+1].p.xyz+v[k+2].p.xyz)/3
            let side:Float=rest.x<0 ? -1:1
            let u=abs(rest.x)
            let reach=smooth(0.013,0.047,u)
            let shift:Float=name=="female" ? 0.00204+0.00214*reach:0.00027+0.00206*reach
            let arch=Self.height(u+shift)
            let old=(name=="female" ? 0.01381:0.0145)-0.00464*(1-smooth(0.014,0.031,u))
                - 0.00212*smooth(0.034,0.048,u)
            let width:Float=name=="female" ? 1.08:1.286
            let spread=1+(width-1)*(1-0.57*reach)
            let p=V(rest.x+side*shift,arch+spread*(rest.y-old),rest.z)
            var front:Float = -.infinity, hit:Binding?
            for (a,b,c) in candidates {
                let origin=face.vertices[a].p.xyz
                let u=face.vertices[b].p.xyz-origin,w=face.vertices[c].p.xyz-origin,d=p-origin
                let det=u.x*w.y-u.y*w.x
                if abs(det)<1e-11 {continue}
                let s=(d.x*w.y-d.y*w.x)/det,t=(u.x*d.y-u.y*d.x)/det
                if min(s,t,1-s-t)<0 {continue}
                let z=origin.z+s*u.z+t*w.z
                if z>front {
                    hit=Binding(a:a,b:b,c:c,weights:V(1-s-t,s,t),along:P(w.y,-u.y)/det,x:p.x*1000)
                    front=z
                }
            }
            guard let hit else {anchors=[];return}
            roots.append(hit)
        }
        anchors=roots
    }
}

extension Mesh {
    // c.w is free on the triangular fallback fibres. Store the moving
    // root, two directions and the signed position along the brow in
    // these twelve scalars. The opaque pass restores unit occlusion.
    func brows(_ first:Int,_ start:Int,_ female:Bool,_ age:Int,_ strength:Float) {
        let line=female ? BrowLine.woman:BrowLine.man
        let youth=1-smooth(1,17,Float(age))
        let gauge:Float=(female ? 0.962:1.234)*(1-0.39*youth)*(0.753+0.494*strength)
        for (i,b) in line.anchors.enumerated() {
            let j=start+i*12,a=v[first+b.a],l=v[first+b.b],r=v[first+b.c],w=b.weights
            let u=l.p.xyz-a.p.xyz,t=r.p.xyz-a.p.xyz
            let root=a.p.xyz+w.y*u+w.z*t
            let normal=w.x*a.n.xyz+w.y*l.n.xyz+w.z*r.n.xyz
            let tangent=u*b.along.x+t*b.along.y
            let n=length_squared(normal)>1e-10 ? normalize(normal):forward
            let axis=tangent-n*dot(tangent,n)
            let x=length_squared(axis)>1e-10 ? normalize(axis):right
            // The album and distant views still draw the old triangular
            // strands. Seat them after the final scale and nod as well.
            let before=(v[j].p.xyz+v[j+1].p.xyz+v[j+2].p.xyz)/3
            let offset=F(root-before-n*0.000096,0)
            for k in j..<j+12 {v[k].p+=offset}
            if !strands {continue}
            v[j].c.w=root.x;v[j+1].c.w=root.y;v[j+2].c.w=root.z
            v[j+3].c.w=n.x;v[j+4].c.w=n.y;v[j+5].c.w=n.z
            v[j+6].c.w=x.x;v[j+7].c.w=x.y;v[j+8].c.w=x.z
            v[j+9].c.w=b.x;v[j+10].c.w=gauge;v[j+11].c.w=youth
        }
    }
}

// Bind the lash roots to edges of the two eyelid rims. Identify an
// edge once on the neutral surface, then use the *moving* endpoints.
// This also follows inherited proportions, smiles and the closing lid.
struct LashLine {
    struct Binding {
        let a,b:Int, u:Float
    }
    static let man=LashLine("male"),woman=LashLine("female")
    let first:Int, anchors:[Binding]
    private init(_ name:String) {
        let face=Surface.get(name),lids=Surface.get(name+"Lids")
        first=face.vertices.count
        guard lids.vertices.count==5928 else {anchors=[];return}
        var edges=[(Int,Int)]()
        func include(_ p:V)->Bool {abs(p.y)<0.01 && abs(abs(p.x)-0.032)<0.015 && p.z>0.007}
        for j in stride(from:0,to:face.indices.count,by:3) {
            for k in 0..<3 {
                let a=Int(face.indices[j+k]),b=Int(face.indices[j+(k+1)%3])
                guard a<b,include(face.vertices[a].p.xyz),include(face.vertices[b].p.xyz) else {continue}
                edges.append((a,b))
            }
        }
        var roots=[Binding]()
        for j in 0..<231 {
            let begin=5235+3*j
            let row=lids.vertices[begin...begin+2]
            let p=row.reduce(V.zero){$0+$1.p.xyz}/3
            let lower=j<40
            var best:Binding?,minimum=Float.infinity
            for (a,b) in edges {
                let left=face.vertices[a],right=face.vertices[b]
                let d=right.p.xyz-left.p.xyz
                guard abs(d.x)>1e-8 else {continue}
                let u=(p.x-left.p.x)/d.x
                if u<0 || u>1 {continue}
                let gap=(left.p.xyz+u*d-p)*1000
                let n=left.n.xyz*(1-u)+right.n.xyz*u
                let distance=abs(gap.y-(lower ? 1.02:0.06))*0.44+abs(gap.z-(lower ? 0.76:1.54))*0.38
                let direction=abs(n.y-(lower ? 0.623:-0.851))*1.56+abs(n.z-(lower ? 0.74:0.517))*1.14
                if distance+direction<minimum {
                    minimum=distance+direction
                    best=Binding(a:a,b:b,u:u)
                }
            }
            guard let best,minimum<3 else {anchors=[];return}
            roots.append(best)
        }
        anchors=roots
    }
}

extension Mesh {
    func lashes(_ first:Int,_ female:Bool,_ young:Float) {
        let line=female ? LashLine.woman:LashLine.man
        let start=first+line.first
        for (j,bind) in line.anchors.enumerated() {
            let k=start+5235+3*j
            let before=(v[k].p.xyz+v[k+1].p.xyz+v[k+2].p.xyz)/3
            let a=v[first+bind.a],b=v[first+bind.b]
            let n=normalize(a.n.xyz*(1-bind.u)+b.n.xyz*bind.u)
            let target=a.p.xyz*(1-bind.u)+b.p.xyz*bind.u-0.000135*n
            let offset=target-before
            let trim:Float=(j<40 ? 0.925:0.856)*(1-0.14*young)
            for i in k..<k+3 {v[i].p+=F(offset,0)}
            let key=start+3156+9*j
            for i in key..<key+9 {
                let p=v[i].p.xyz
                v[i].p+=F(offset+(trim-1)*(p-before),0)
            }
        }
    }
}

// A contour of constant surface tilt follows the rolling edge of the
// lid. Locate it on the neutral skin once, then retain the triangle and
// three weights when the eye closes. These are individual follicles,
// including the lower row. The coarse opaque cage is still the fallback.
struct LashBed {
    struct Root {
        let a,b,c:Int,weights:V
        let side,x,reach,pitch,bend,fan,radius:Float
        let lower:Bool
    }
    static let man=LashBed(false),woman=LashBed(true)
    let roots:[Root]
    private init(_ female:Bool) {
        let face=Surface.get(female ? "female":"male")
        let skin=face.vertices
        let mid:Float=female ? 31.5:31.7
        let upper=female ? 145:123,lower=female ? 62:60
        var out=[Root]()
        var gen=RNG(seed:female ? 617362:837462)
        // A local generator fixes the row through expression, age, LOD
        // and replay. There is no draw from the simulation's RNG.
        for side:Float in [-1,1] {
            func local(_ i:Int)->V {
                let p=skin[i].p.xyz*1000
                return V(side*p.x-mid,p.y,p.z)
            }
            func include(_ v:V)->Bool {
                abs(v.x)<14.8 && abs(v.y)<9.5 && v.z>3
            }
            var triangles=[(Int,Int,Int)]()
            for i in stride(from:0,to:face.indices.count,by:3) {
                let a=Int(face.indices[i])
                if !include(local(a)) {continue}
                let b=Int(face.indices[i+1]),c=Int(face.indices[i+2])
                if include(local(b)) && include(local(c)) {triangles.append((a,b,c))}
            }
            for bottom in [false,true] {
                let count=bottom ? lower:upper
                for j in 0..<count {
                    let lane=Float(j)+gen.r(0.08,0.92)
                    let q=(lane+0.137*sin(lane*1.713))/Float(count)
                    // A denser centre and a shorter medial end.
                    let d=2*q-1
                    let x=0.34+8.87*d*(0.856+0.144*d*d)
                    // Alternate the follicle rows along the rolled edge.
                    // Follow the change of normal instead of stepping in y.
                    let row=bottom ? Float(j%2)-0.5:Float(j%3-1)
                    let fuzz=gen.r(-0.113,0.113)
                    let k=bottom ? 0.724+0.513*row+fuzz:-1.158+0.446*row+fuzz
                    let curve=female ? Eyelid.female:Eyelid.male
                    let u=x*0.5+6,i=Int(u)
                    let z=curve[i]+(curve[i+1]-curve[i])*(u-Float(i))
                    let y=bottom ? z.x-0.74:z.y+0.46
                    func constraint(_ i:Int)->Float {skin[i].n.y-k*skin[i].n.z}
                    var best:(Int,Int,Int,V)?,minimum=Float.infinity
                    for (a,b,c) in triangles {
                        let v=local(a),l=local(b),r=local(c)
                        if x<min(v.x,l.x,r.x) || x>max(v.x,l.x,r.x) {continue}
                        let g=constraint(a),h=constraint(b)-g,m=constraint(c)-g
                        let t=l.x-v.x,s=r.x-v.x
                        let det=t*m-s*h
                        if abs(det)<1e-7 {continue}
                        let j=((x-v.x)*m+s*g)/det,o=(-t*g-h*(x-v.x))/det
                        let w=V(1-j-o,j,o)
                        if min(w.x,w.y,w.z)<0 {continue}
                        if dot(w,V(skin[a].n.z,skin[b].n.z,skin[c].n.z))<0.11 {continue}
                        let p=v*w.x+l*w.y+r*w.z
                        let score=abs(p.y-y)+0.131*(17-p.z)
                        if score<minimum {best=(a,b,c,w);minimum=score}
                    }
                    guard let (a,b,c,w)=best,minimum<4.3 else {continue}
                    // The reference measures the longest exposed shaft in
                    // the central 2 mm. Leave room for a subdermal root.
                    let length:Float=bottom ? (female ? 5.68:5.19):(female ? 7.47:7.33)
                    let nose=smooth(1,9,-x),tail=smooth(4,10,x)
                    let strength=gen.r()
                    let reach=length*(1.023-0.439*nose-0.236*tail)*(0.728+0.286*strength)
                    let pitch=gen.r(-0.078,0.086)-row*0.071+(bottom ? (female ? 0.253:-0.014):(female ? -0.223:-0.507))
                    let bend=bottom ? gen.r(-1.42,-0.643):gen.r(0.128,0.294)+0.051*row
                    let fan=0.185+0.062*x+gen.r(-0.061,0.061)+0.129*sin(x*3.54)
                    let radius:Float=(bottom ? 0.031:0.047)*gen.r(0.72,1.25)*(0.81+0.24*strength)
                    out.append(Root(a:a,b:b,c:c,weights:w,side:side,x:x,reach:reach,
                                    pitch:pitch,bend:bend,fan:fan,radius:radius,lower:bottom))
                }
            }
        }
        roots=out
    }
}

extension Mesh {
    // Rows in the final socket frame in metres. Four points per hair.
    // The range is relative to the same vertex as the eyebrow guides.
    func cilia(_ first:Int,_ reference:Int,_ eye:Int,_ female:Bool,_ closure:Float,
               _ traits:Inheritance?,_ age:Int,_ youth:Float)->Range<Int> {
        let bed=female ? LashBed.woman:LashBed.man
        let begin=v.count
        let axis=normalize(v[eye].c.xyz)
        let line=v[eye+Eyelid.vertices].p.xyz-v[eye].p.xyz
        let vertical=normalize(cross(axis,line))
        let horizontal=cross(vertical,axis)
        let pigment=(traits?[3] ?? 0.5)-0.5
        let spring=(traits?[1] ?? 0.5)-0.5
        let size=(traits?[2] ?? 0.5)-0.5
        let grey=smooth(54,91,Float(age))
        let extent=0.001*(1+0.219*size-0.112*youth-0.049*grey)
        let dark=V(0.151,0.108,0.084)+V(repeating:0.085*pigment+0.066*grey)
        let gauge=0.001*(1-0.127*youth-0.182*grey-0.137*pigment)
        let wave=6.28*(traits?[0] ?? 0.5)
        let curl=1-smooth(female ? 0.031:-0.068,female ? 0.27:0.143,spring)
        for root in bed.roots {
            let a=v[first+root.a],b=v[first+root.b],c=v[first+root.c],w=root.weights
            let skin=a.p.xyz*w.x+b.p.xyz*w.y+c.p.xyz*w.z
            let n=normalize(a.n.xyz*w.x+b.n.xyz*w.y+c.n.xyz*w.z)
            let start=skin-n*0.000115
            let cluster=sin(4.39*root.x+root.side*wave)
            let angle=root.pitch+0.483*spring-closure*(root.lower ? 0.33:0.599)+0.062*cluster
            let bend=root.bend+(root.lower ? -0.345*spring:0.564*curl)+0.031*cluster
            let length=root.reach*extent*(0.936+0.047*cluster)
            let fan=root.fan+0.013*root.x*closure+0.026*cluster
            let side=horizontal*root.side
            func direction(_ f:Float)->V {
                let slope=angle+bend*f
                let spread=fan*(0.72+0.498*f)
                let plane=axis*cos(spread)+side*sin(spread)
                return plane*cos(slope)+vertical*sin(slope)
            }
            let end=start+direction(root.lower ? 0.503:0.408)*length
            let lead=start+direction(0)*(0.351*length)
            let tip=end-direction(1)*(0.349*length)
            let color=F(dark+V(repeating:root.lower ? 0.074:0.009),gauge*root.radius)
            let normal=F(n,32)
            for p in [start,lead,tip,end] {v.append(Vertex(p:F(p,0),n:normal,c:color))}
        }
        return (begin-reference)..<(v.count-reference)
    }
}

private struct Expression {
    struct Delta {
        let index:Int, position:V, normal:V
    }
    let channels:[[Delta]]
    let eyelid:[Eyelid.Offset]
    // A crease is almost flat in some residents, a ridge in others.
    // Reconstruct the tangent frame on the moving surface. Preserve
    // the softer neutral normal away from the free edge and omit the
    // wet inner wall when a blink doubles back across the margin.
    struct Socket {
        struct Link {
            let j:Int,weight:Float
        }
        struct Fold {
            let a,b,c:Int
            let target:Float
        }
        let folds:[Fold]
        let links:[Link],faces:[SIMD3<Int>]
        init(_ name:String) {
            let raw=Surface.get(name)
            var mask=[Float](),use=[Link](),keep=[SIMD3<Int>]()
            for (i,v) in raw.vertices.enumerated() {
                let p=v.p.xyz
                let x=abs(abs(p.x)-0.032)
                let lateral=abs(p.x)>0.032
                let zone=(1-smooth(lateral ? 0.018:0.013,lateral ? 0.029:0.021,x))
                    * (1-smooth(lateral ? 0.012:0.008,lateral ? 0.021:0.014,abs(p.y)))
                let w=zone*smooth(lateral ? -0.006:0.003,lateral ? 0.005:0.010,p.z)
                mask.append(w)
                if w>0 {use.append(Link(j:i,weight:w))}
            }
            for k in stride(from:0,to:raw.indices.count,by:3) {
                let a=Int(raw.indices[k]),b=Int(raw.indices[k+1]),c=Int(raw.indices[k+2])
                if mask[a]+mask[b]+mask[c]>0 {keep.append(SIMD3(a,b,c))}
            }
            links=use
            faces=keep
            var limits=[Fold]()
            for f in keep {
                let a=raw.vertices[f.x],b=raw.vertices[f.y],c=raw.vertices[f.z]
                let p=(a.p.xyz+b.p.xyz+c.p.xyz)/3
                let x=abs(abs(p.x)-0.0316)
                if x<0.007 || x>0.017 || p.z<0.006 || abs(p.y)>0.008 {continue}
                let n=a.n.xyz+b.n.xyz+c.n.xyz
                let area=cross(b.p.xyz-a.p.xyz,c.p.xyz-a.p.xyz)
                let size=length(area)
                if n.z>0 && dot(n,area)>0.56*length(n)*size {
                    limits.append(Fold(a:f.x,b:f.y,c:f.z,target:size*0.29))
                }
            }
            folds=limits
        }
        func drape(_ m:Mesh,_ first:Int,_ count:Int) {
            var sum=[V](repeating:.zero,count:count)
            m.v.withUnsafeMutableBufferPointer { points in
                for f in faces {
                    let a=first+f.x,b=first+f.y,c=first+f.z
                    let q=points[a].p.xyz
                    let n=cross(points[b].p.xyz-q,points[c].p.xyz-q)
                    let r=length_squared(n)
                    if r<1.0e-20 {continue}
                    let d=n/sqrt(r)
                    sum[f.x]+=d
                    sum[f.y]+=d
                    sum[f.z]+=d
                }
                for item in links {
                    let a=first+item.j
                    let prev=points[a].n
                    let N=prev.xyz,w=sum[item.j]
                    if length_squared(w)<1.0e-10 {continue}
                    let normal=normalize(w)
                    let t=0.823*item.weight*smooth(-0.12,0.48,dot(normal,N))
                    let mix=N+(normal-N)*t
                    if length_squared(mix)>1e-12 {points[a].n=F(normalize(mix),prev.w)}
                }
                // Preserve the winding of both lid attachments as they
                // converge. Project only compressed elements onto a small
                // positive signed area in the moving tangent frame.
                // Convergence is slower in the last ten milliseconds of a
                // blink, when several constraints share a narrow patch.
                for _ in 0..<26 {
                    var changed=false
                    for f in folds {
                        let a=first+f.a,b=first+f.b,c=first+f.c
                        let n=points[a].n.xyz+points[b].n.xyz+points[c].n.xyz
                        let u=points[b].p.xyz-points[a].p.xyz
                        let v=points[c].p.xyz-points[a].p.xyz
                        let crossUV=cross(u,v)
                        let miss=max(f.target,0.442*length(crossUV))*length(n)-dot(crossUV,n)
                        if miss<=f.target*0.0001 {continue}
                        // Gradients of the signed double area. The three
                        // offsets sum to zero, preserving the centroid.
                        let x=cross(v,n),y=cross(n,u)
                        let denom=length_squared(x)+length_squared(y)+length_squared(x+y)
                        if denom<1e-16 {continue}
                        let step=miss/denom
                        points[a].p-=F((x+y)*step,0)
                        points[b].p+=F(x*step,0)
                        points[c].p+=F(y*step,0)
                        changed=true
                    }
                    if !changed {break}
                }
            }
        }
    }
    let socket:Socket
    // The A channel follows the lower jaw. Use its travel to tell two
    // coincident rows at the lip seam apart, including in a smile.
    struct Contact {
        let index:Int
        let rest,smile,voice,oh,ee,shadow,raise:Float
    }
    let lips:[Contact]
    // The cheek rolls up beside the nostril. At the lower eyelid its
    // outer part rises farther than the tissue near the tear duct.
    // Precompute the position field and its effect on the tangent plane
    // once per neutral surface. Do not store these in the save.
    struct Malar {
        let index:Int,side:Float,eye:Float,position:V,normal:V
    }
    // The concern channel already lifts the inner ends. Add a small
    // inward pull and gather the tissue between them. Stop above the
    // lid, share the displacement with the attached brow hairs and
    // derive the normal from the same smooth field (mm).
    let brow:[Delta]
    static func gather(_ name:String)->[Delta] {
        func move(_ p:V)->V {
            let x=abs(p.x),side:Float=p.x<0 ? -1:1
            let y=(p.y-18)/11
            let f=(x-6.2-0.12*(p.y-18))/3.2
            let roll=(x-11)/5.5
            let gate=smooth(7.8,14,p.y)*smooth(40,25,p.y)*smooth(0,11,p.z)
            let pull=smooth(0,12,x)*smooth(35,18,x)
            let depth=0.48*exp(-roll*roll)-0.43*exp(-f*f)
            return V(-side*2.14*pull,-1.09*pull,depth)*(gate*exp(-y*y))
        }
        var result=[Delta]()
        for (i,v) in Surface.get(name).vertices.enumerated() {
            let p=v.p.xyz*1000
            if abs(p.x)>35 || p.y<7.8 || p.y>40 || p.z<0 {continue}
            let d=move(p)
            if dot(d,d)<0.000004 {continue}
            let normal=v.n.xyz,h:Float=0.18
            func slope(_ u:V)->Float {dot(normal,move(p+u*h)-move(p-u*h))/(2*h)}
            let n=V(slope(east),slope(up),slope(south))
            result.append(Delta(index:i,position:d*0.001,normal:normal*dot(normal,n)-n))
        }
        return result
    }
    let cheek:[Malar]
    static func relief(_ name:String)->[Malar] {
        let female=name=="female"
        let socket:Float=female ? 31.5:31.7
        let mouth:Float=female ? 68.54:76.78
        func bell(_ t:Float,_ width:Float)->Float {
            let d=t/width
            return exp(-d*d)
        }
        func move(_ point:V)->V {
            let x=abs(point.x),y=point.y,side:Float=point.x<0 ? -1:1
            let below = -y
            let outer=x-socket
            let away=smooth(-16,8,outer)
            let push=bell(outer-6.7,17.8)
            let orbital=bell(y+7.8,9.2)*push
            let lift=(0.63+0.58*away)*orbital
            let twist=bell(outer-10,7)*bell(y-0.41,4.2)
            // The muscular roll is close to the lashes. Keep its crease
            // separate from the lower, slower curve over the cheek.
            let lid=y+0.086*outer-0.024*outer*outer
            let groove=bell(outer-1.38,12.89)*bell(lid+11.86,1.97)
            let pad=bell(outer-2.64,14.6)*bell(lid+8.44,3.64)
            let cheek=bell(x-38,18.3)*bell(below-27.1,17.94)
            let wing=bell(x-48,16.1)*bell(below-11.1,16.5)
            let at=below-(female ? 39:43)
            let t=x-(16.67+0.59*at-0.0063*at*at)
            let length=smooth(-7.61,3.8,at)*(1-smooth(19,42,at))
            let furrow=bell(t,2.95)*length,roll=bell(t-5.8,5.10)*length
            let along=bell(below-mouth+1.3,5.85)
            let dimple=bell(x-24.12,3.35)*along
            let corner=bell(x-24,6.47)*bell(below-mouth+0.24,7.52)
            let wall=bell(x-30.5,12.4)*bell(below-52.8,17.8)
            let high=smooth(-4.4,1.6,y)
            let hood=bell(outer,13.1)*bell(y-3.2,4.49)
            let dx=0.336*cheek+0.763*roll-0.20*furrow+0.465*corner
            let dy=lift*(1-high)+0.36*twist-0.37*hood+1.56*cheek+0.61*wing+0.341*wall
            let dz=2.07*cheek+0.64*wall+1.06*roll-0.56*furrow
                  + (female ? 1.015:0.796)*pad-0.334*groove-0.78*dimple
            let gate=smooth(-23,1,point.z)*smooth(6,13,x)*(1-smooth(56,70,x))
            return V(side*dx,dy,dz)*gate*(1-smooth(12,22,y))*(1-smooth(88,99,below))
        }
        var result=[Malar]()
        let surface=Surface.get(name)
        for (i,v) in surface.vertices.enumerated() {
            let p=v.p.xyz*1000
            if abs(p.x)<6 || abs(p.x)>70 || p.z < -23 || p.y>22 || p.y < -99 {continue}
            let d=move(p)
            if dot(d,d)<0.000004 {continue}
            let normal=v.n.xyz,h:Float=0.18
            func slope(_ u:V)->Float {
                dot(normal,move(p+u*h)-move(p-u*h))/(2*h)
            }
            let n=V(slope(east),slope(up),slope(south))
            let blink=bell(abs(p.x)-socket,22)*(1-smooth(6,17,abs(p.y)))
            result.append(Malar(index:i,side:p.x>0 ? 1:-1,eye:blink,position:d*0.001,
                                 normal:normal*dot(normal,n)-n))
        }
        return result
    }
    static func seal(_ name:String,_ channel:[Delta])->[Contact] {
        let female=name=="female"
        let raw=Surface.get(name).vertices
        var drag=[Float](repeating:0,count:raw.count)
        for d in channel where d.index<raw.count {drag[d.index] = -d.position.y*1000}
        let gap:[Float]=female ? [1,1.1,1.2,1.23,1.2,1.1,1.08,1.12,1.1,1.19,1]:
                                   [0.84,0.83,0.92,1.01,1.12,1.01,0.94,0.94,1,1.17,1]
        var result=[Contact]()
        for (j,v) in raw.enumerated() {
            let x=abs(v.p.x)*1000,z=v.p.z*1000
            let y=v.p.y*1000+(female ? 68.54:76.78)
            if x>=44 || z < -89 || abs(y)>28 {continue}
            let corner=smooth(12,18,x)
            let gravity=smooth(3.4,11.4,drag[j])
            let line:Float=female ? 7.16:6.51
            let pull=gravity+(smooth(line-0.89,line+0.82,drag[j])-gravity)*corner
            let u=min(10,x*0.5)
            let k=min(9,Int(u))
            let distance=gap[k]+(gap[k+1]-gap[k])*(u-Float(k))
            let edge=1-smooth(20.4,24.4,x)
            let pressure=smooth(4,12,z)*edge*(1-smooth(2.1,11.5,abs(y)))
            // The back of the cheek receives almost no sky. Keep that
            // lining dark even when seen from across the dental arch.
            let limit:Float=(female ? 19.5:21.8)-0.0121*x*x
            let depth=1-smooth(limit-2.3,limit+0.6,z)
            let inward=smooth(0.1,0.48,-v.n.x*(v.p.x<0 ? -1:1))*smooth(8,17,x)
            let back=1-smooth(0.08,0.64,v.n.z)
            let height=1-smooth(15,28,abs(y))
            let lining=max(inward*(1-smooth(10,18,z)),back*depth*(1-smooth(33,40,x)))
            let recess=height*(1-smooth(39,44,x))*lining
            if pressure==0 && recess<=0 {continue}
            // A slight compression under the rolled edge keeps light
            // out. Relax this pressure as syllables part the lips.
            let amount=(pull-0.43)*0.001*pressure
            let grin=(1.02+1.07*(1-smooth(0,12,x)))+1.15*(1-smooth(8,19,x))
            let fall=smooth(0,17,x)
            let narrow=pressure*(1-0.72*fall)*(1-0.57*pull)
            let high=pressure*(1-pull)*(1-0.68*fall)
            // Oblique views can see past the commissure during a
            // small, closed smile. Hold an extra 0.20 mm of local
            // contact there and release it on the same jaw curve.
            let contact=0.20*corner
            result.append(Contact(index:j,rest:amount*(distance+0.235+0.12*corner+contact),
                                  smile: -amount*grin,voice: -amount*(distance+0.04+contact),
                                  oh: -narrow*0.00458,ee:high*0.00096,shadow:recess,
                                  raise:pressure*(1-pull)*(1-0.71*fall)))
        }
        return result
    }
    init(_ name:String) {
        let url=satoyamaBundle.url(forResource:name,withExtension:"pose",subdirectory:"Assets")!
        let data=try! Data(contentsOf:url)
        let vertices=Surface.get(name).vertices+Surface.get(name+"Lids").vertices
        channels=data.withUnsafeBytes { bytes in
            let words=bytes.bindMemory(to:Int16.self)
            var i=0
            let result=(0..<7).map{ channel -> [Delta] in
                let count=Int(words[i])
                i+=1
                return (0..<count).map{ _ in
                    defer {i+=7}
                    let p=V(Float(words[i+1]),Float(words[i+2]),Float(words[i+3]))
                    let n=V(Float(words[i+4]),Float(words[i+5]),Float(words[i+6]))
                    let index=Int(words[i])
                    // The tarsal plate travels further than its attachments.
                    // Ease the two ends separately, in neutral millimetres,
                    // including the old lash guides driven by this pose.
                    if channel==0 {
                        let q=vertices[index].p.xyz*1000
                        let x=abs(q.x)-(name=="female" ? 31.5:31.7)
                        let near=smooth(4,8,q.z)*(1-smooth(11,14,q.z))
                        let side=smooth(7.3,10.64,x)*(1-smooth(12,16,x))
                        let edge=near*side*(1-smooth(1,5.51,abs(q.y)))
                        let bridge=smooth(10.32,12.76,-x)*(1-smooth(14.3,18,-x))
                        let root=bridge*(1-smooth(1,3.85,abs(q.y+2.9)))*smooth(3,9,q.z)
                        // The outermost rows on the female head are only
                        // 0.18 mm apart. Let the lid hinge near the canthus
                        // so the blink cannot pull the upper row under them.
                        let w=1-(name=="female" ? 0.534:0.214)*edge-0.38*root
                        return Delta(index:index,position:p*(0.00005*w),normal:n*(w/4096))
                    }
                    // The malar field already raises this corner in a smile.
                    if channel==1 {
                        let p0=vertices[index].p.xyz*1000
                        let u=(abs(p0.x)-42)/7,v=p0.y/6
                        let w=1-0.716*exp(-u*u-v*v)*smooth(1,8,p0.z)
                        return Delta(index:index,position:p*(0.00005*w),normal:n*(w/4096))
                    }
                    return Delta(index:index,position:p*0.00005,normal:n/4096)
                }
            }
            precondition(i==words.count)
            return result
        }
        socket=Socket(name)
        eyelid=Eyelid.shape(name,channels[0],vertices)
        lips=Self.seal(name,channels[3])
        cheek=Self.relief(name)
        brow=Self.gather(name)
    }
    static let male=Expression("male"),female=Expression("female")
}
// Time and identity drive these movements. Revisiting an exchange, or
// looking at a saved scene, does not draw from the simulation's RNG.
struct EyeMotion {
    let gaze:P,blink:Float,lids:Float,shape:P
    let inward,restYaw,restSmile:Float
    // A common rotation and a small, opposite motion towards the
    // fixation point. The same coordinates steer the bulge, the
    // eyelid clearance and the refracted pigment under the lens.
    func fixation(_ side:Float)->P {
        gaze+P(-inward*side,0.00028)
    }
    // Profile photography shows a small, reversible motion into the
    // orbit following lid closure (PMID 8591916). The amplitude is a
    // modelling choice. Translate the whole globe, not its highlights.
    var retraction:Float {0.00046*blink}
    func smile(_ turn:ConversationPose)->Float {
        turn.warmth+(turn.engaged ? 0:restSmile*(1-turn.concern))
    }
    var lift:Float {
        (shape.x+0.000143*smooth(0.0001,0.00238,gaze.y))*(1-lids)
    }
    // Match the direction and approximate size of the changes in
    // margin distance in Arq Bras Oftalmol 72 (2009), 771–5, Fig. 1.
    // The transfer to this 14 mm rig and blink easing are artistic.
    var glide:Float {
        let displacement=fixation(1).y
        let move=displacement*(displacement<0 ? 0.718:0.634)
        return min(0.00243,max(-0.00386,move))*(1-0.87*smooth(0.046,1,blink))
    }
    init(_ t:Float,_ id:Int,_ turn:ConversationPose,_ service:ServicePose?,_ shape:P = .zero,shut:Float=0) {
        self.shape=shape
        let rhythm=FaceRhythm(id)
        let phase=rhythm.phase(t),bin=phase.bin
        func sample(_ i:Int)->Float {rhythm.value(i)}
        let shift=turn.blinkShift ?? 0
        let away=phase.time-(turn.engaged && abs(shift)<=0.20 ? shift:0)
        // Closing is brisk. Rest briefly at the seam and let the
        // lids return more slowly. A smaller second stroke stays small.
        let drop=0.089+0.017*sample(bin*5+3)
        let hold=0.024+0.016*sample(bin*5+4)
        let rise=0.147+0.041*sample(bin*5+5)
        func close(_ q:Float)->Float {
            smooth(-drop,0,q)*smooth(hold+rise,hold,q)
        }
        blink=max(shut,max(close(away),phase.double ? 0.82*close(away-0.39):0))
        // Select a point to fixate before the head starts to move.
        // Express the remaining offset in the moving head frame.
        let interval=1.065+0.124*sample(100)
        let anchor=Int(floor(t/interval))
        func look(_ k:Int)->P {
            P((sample(k*4+11)-0.5)*0.0037,(sample(k*4+12)-0.5)*0.00184)
        }
        let from=look(anchor-1),travel=look(anchor)-from
        let elapsed=t-Float(anchor)*interval-0.093-0.57*sample(anchor*4+13)
        let angle=length(travel)*(180/(0.014*Float.pi))
        let saccade=smooth(0,0.026+0.0028*angle,elapsed)
        var whereTo=from+saccade*travel
        if turn.looking || turn.engaged {
            restYaw=0
            whereTo=turn.gaze+whereTo*(turn.targetDistance==nil ? 0.27:0.042)
        } else {
            let follow=smooth(0.051,0.371,elapsed)
            let aim=from.x+follow*travel.x
            restYaw=aim*(0.21+0.14*sample(-15))/0.014
            whereTo.x-=0.014*sin(restYaw)
            whereTo.y+=turn.gaze.y
        }
        // Keep fixation alive without adding a visible tremor. The
        // simulated drift is band limited at portrait frame rates.
        let step=t/(0.127+0.043*sample(-71))
        let point=Int(floor(step))
        func drift(_ i:Int)->P {
            P(sample(4093+i*2)-0.5,sample(4094+i*2)-0.5)*0.000048
        }
        let weight=smooth(0,1,step-Float(point))
        whereTo+=drift(point)*(1-weight)+drift(point+1)*weight
        restSmile=(0.047+0.036*sample(-31)+0.086*rhythm.pulse(t,0))*(1-shut)
        var down:Float=0
        if let service {
            let u=service.elapsed
            switch service.phase {
            case 8: down=smooth(0,3,u)*(1-smooth(8,12,u))
            case 3: down=smooth(0,6,u)
            case 4: down=1-smooth(0,service.giving ? 9:13,u)
            default: break
            }
        }
        whereTo.y-=0.00062+0.00348*down
        gaze=whereTo*(1-shut)
        // At 63 mm interocular spacing and 14 mm globe radius,
        // the horizontal displacement is about 0.44 mm at 1 m.
        // Ease from free gaze to the nearer bowl as the head lowers.
        let range=turn.targetDistance ?? 1.93
        let target=range.isFinite ? max(0.44,range):1.93
        inward=(1-down)*(0.000441/target)+down*0.000964
        let idle:Float=turn.looking || turn.engaged ? 0:1
        let breath=0.012*sin(0.91*t+3.89*sample(-4))
        let ease:Float=0.027+0.073*smooth(-0.00067,0.00091,shape.x)
        let descent=max(0,-gaze.y)*39.7-0.024*smooth(0.0003,0.00238,gaze.y)
        let rest:Float=0.034+descent+0.076*turn.warmth+idle*(ease+breath)
        lids=rest+(1-rest)*blink
    }
}

extension Mesh {
    func express(_ name:String,_ origin:V,_ basis:simd_float3x3,_ turn:ConversationPose,_ t:Float,_ eyes:EyeMotion,_ age:Int) {
        let head=Surface.get(name), strands=Surface.get(name+"Lids")
        let pose=name=="male" ? Expression.male:Expression.female
        let close=eyes.lids*(name=="male" ? 0.615:0.649)
        let smile=eyes.smile(turn)
        let weights=[close,smile,turn.concern,turn.jaw*(1-turn.round-turn.wide)*0.77,turn.round*turn.jaw,turn.wide*turn.jaw,turn.brow*114]
        let first=start
        asset(name,origin,basis)
        asset(name+"Lids",origin,basis)
        let axes=simd_float3x3(columns:(right,up,forward))*basis
        for (j,w) in weights.enumerated() where w>0.001 {
            for d in pose.channels[j] {
                let k=Int(first)+d.index
                v[k].p+=F(axes*d.position*w,0)
                v[k].n+=F(axes*d.normal*w,0)
            }
        }
        let pullBrows=smooth(0.025,0.70,turn.concern)*(0.57+0.43*smooth(0.00027,0.00096,turn.brow))
        if pullBrows>0.0001 {
            for d in pose.brow {
                let k=Int(first)+d.index
                v[k].p+=F(axes*d.position*pullBrows,0)
                v[k].n+=F(axes*d.normal*pullBrows,0)
            }
        }
        let open=smooth(0,0.46,turn.jaw)
        // The rest smile also moves the cheeks, but cannot release
        // the jaw by itself. Saturate the pressure relief smoothly
        // near contact. Broader smiles still open with the mandible.
        let liftCorners=smile*(0.64+0.36*smooth(0.21,0.64,smile))
        let extra=max(0,liftCorners-0.26)
        let grin=liftCorners-(1-smooth(0,0.095,turn.jaw))*extra*extra/(extra+0.045)
        let mature=smooth(31,76,Float(age))
        let lift=(1-0.54*mature)*0.00114*turn.jaw*(1-0.941*turn.round-0.48*turn.wide)
        for a in pose.lips {
            let drift=(a.oh*turn.round+a.ee*turn.wide)*turn.jaw
            let y=a.rest+a.smile*grin+a.voice*open+drift+a.raise*lift
            let k=Int(first)+a.index
            v[k].p+=F(axes.columns.1*y,0)
            v[k].c*=F(1-0.941*a.shadow,1-0.983*a.shadow,1-0.974*a.shadow,1)
        }
        // Keep the crease attached to the moving lid. The opening
        // relaxes fully into the same closed seam in every family.
        // A low crease can hide behind the roll on opening, appear
        // during downgaze, then flatten again at full closure.
        let liftFold=1-0.841*eyes.lids
        let pull=smooth(0.00018,0.0035,-eyes.glide)
        let crease=smooth(-0.402,0.223,eyes.shape.y)
        let high=smooth(-0.056,0.541,eyes.shape.y)
        let fold=liftFold*high*crease
        let buckle=liftFold*(1-high)*(crease+0.812*(1-crease)*pull)
        let youngHood:Float=0.76+0.24*smooth(4,16,Float(age))
        let hood=liftFold*(1-crease)*(0.99-0.21*eyes.shape.y)*(1-0.36*pull)*youngHood
        let height=eyes.lift
        let slide=eyes.glide
        // In the moving frame, advance along the meridian of the
        // globe. Evaluate the change in its parabolic sag and the
        // matching normal tilt in metres. Lash roots share this field.
        let center=base+rotate(origin)+axes.columns.1*0.00015
        let curvature:Float=1/0.0142
        let creaseSoft:Float=0.52+0.48*smooth(4,18,Float(age))
        for d in pose.eyelid {
            let k=Int(first)+d.index
            let delta=d.ridge+d.turn*fold+d.drape*hood+d.inner*buckle
            let shade=(d.pigment.x*fold+d.pigment.y*buckle)*creaseSoft
            v[k].c*=F(1-0.145*shade,1-0.198*shade,1-0.186*shade,1)
            let y=d.lifted+d.travel*eyes.lids+height*d.open
            let dy=d.slide*slide
            let r=dot(v[k].p.xyz-center,axes.columns.1)+y
            let depth=dy*(r+0.5*dy)*curvature
            v[k].p+=F(axes*V(d.spread,y+dy,delta.z-depth),0)
            if d.index<head.vertices.count {
                let n=axes.transpose*v[k].n.xyz
                let normal=V((n.x-n.z*delta.x)/d.side,n.y-n.z*(delta.y-dy*curvature),n.z)
                v[k].n=F(axes*normalize(normal),v[k].n.w)
            }
        }
        // Delay the two sides slightly differently. Keep the seal made
        // by the blink channel over the last part of lid travel.
        let response=smooth(0.076,0.873,smile)
        if response>0.0001 {
            let phase=0.112*sin(0.82*t+1.18)*response
            let guardEye=smooth(0.38,0.83,eyes.blink)
            for a in pose.cheek {
                let k=Int(first)+a.index
                let w=(response+phase*a.side)*(1-guardEye*a.eye)
                v[k].p+=F(axes*a.position*w,0)
                let n=v[k].n.xyz+axes*a.normal*w
                v[k].n=F(normalize(n),v[k].n.w)
            }
        }
        pose.socket.drape(self,Int(first),head.vertices.count)
        assert(v.count==Int(first)+head.vertices.count+strands.vertices.count)
    }
}
