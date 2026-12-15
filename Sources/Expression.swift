import Foundation
import simd

// Sparse positional and normal differences in the neutral head's local frame.

// The two height profiles are measured from the intersection of the posed
// lid and the cornea at 2 mm stations, starting 12 mm nasal to the pupil.
// They remain in the eye socket when the pigment moves in a saccade.
enum Eyelid {
    static let rings=26,sectors=72
    static let vertices=(rings+1)*sectors
    // Corneal support extends to each canthus. Keep the pigment and
    // the saccade in physical units rather than stretching the iris.
    static func span(_ woman:Bool)->Float {woman ? 1.161:1.224}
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
        return P(rise+tilt,roof+tilt)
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
    private static func ridges(_ x:Float,_ y:Float,_ z:Float,_ woman:Bool)->P {
        let u=x/12
        let gate=smooth(5.8,10.6,z)*(1-smooth(0.83,1.38,abs(u)))
        let upper=(woman ? Float(3.61):2.38)+0.78*u-3.57*u*u
        let lower=(woman ? Float(-4.34):-4.82)+0.17*u+3.99*max(0,u)*max(0,u)
        func bell(_ t:Float,_ radius:Float)->Float {
            let r=t/radius
            return exp(-r*r)
        }
        let hem=upper+(woman ? 3.58:3.27)+0.92*u
        let shelf=0.29*bell(y-hem+1.71,1.18)+0.28*bell(y-hem-2.61,2.34)
        let hood=(shelf-0.422*bell(y-hem,0.96))*smooth(-1.21,-0.228,u)
        let height=lower-2.66+0.15*u
        let bag=0.478-0.188*max(0,-u)
        let pouch=bag*bell(y-height,2.47)-0.157*bell(y-height+2.51,1.38)
        // Turn the inferior rim into the same commissure as the
        // upper lid. Carry the outer fold through a full blink.
        let rim=0.79*bell(x-10.64,2.43)*bell(y+2.14,2.24)
        return P(pouch*gate+rim*smooth(4,8,z),hood*gate)
    }
    struct Offset {
        let index:Int
        let spread,lifted,travel,side:Float
        let ridge,turn:V
    }
    fileprivate static func shape(_ name:String,_ blink:[Expression.Delta])->[Offset] {
        let vertices=Surface.get(name).vertices+Surface.get(name+"Lids").vertices
        var closing=Array(repeating:Float(0),count:vertices.count)
        let amount:Float=name=="male" ? 615:649
        for d in blink {closing[d.index] = -d.position.y*amount}
        // Round the lower waterline. Close the remaining nasal slit while
        // relieving excess travel on the opposite side. Move the lash
        // guides through the very same field as the surrounding skin.
        var offsets=[Offset]()
        for (i,v) in vertices.enumerated() {
            let x=abs(v.p.x)*1000-(name=="male" ? 31.7:31.5)
            let y=v.p.y*1000-0.15,z=v.p.z*1000-(name=="male" ? 2.19:1.19)
            let front=smooth(5,11,z)*(1-smooth(10.5,14.5,abs(x)))
            if z<=0 || abs(y)>18 || abs(x)>26 {continue}
            let horizontal=smooth(0,6,z)*(1-smooth(11,26,abs(x)))*(1-smooth(6,18,abs(y)))
            let outer=smooth(6.2,10.1,x)*(1-smooth(11.2,15.8,x))
            let gather:Float=0.76*outer*smooth(-2.7,-0.1,y)*(1-smooth(0.3,3.7,y))
            let dx=((span(name=="female")-1)*x+gather)*horizontal*(v.p.x<0 ? -1:1)
            let low=(1-smooth(-5,-2,y))*smooth(-13,-7,y)
            let rim:Float=0.06+1.38*smooth(1,12,-x)+0.36*smooth(1.5,11,x)
            let aperture=(1-low)*smooth(-3,-1.4,y)*(1-smooth(3,9,y))*(0.59-0.29*smooth(1,9,x))
            let seal=smooth(0.35,1.7,closing[i])*smooth(5,11,z)*(0.9*smooth(0,7,x)-0.4*smooth(0,10,-x))
            // Tuck the inferior margin up toward the lateral corner,
            // with an asymmetric upper arc and a rounded medial taper.
            let line=margin(x,name=="female")
            let bottom=line.x,roof=line.y
            let socket=front*smooth(-12,-5.5,y)*(1-smooth(4,12,y))
            let blend=smooth(-4.2,-0.8,y)
            let hem=0.44*outer*(1-smooth(-2.2,0.34,y))
            let open=front*(low*rim+aperture)+socket*(bottom+(roof-bottom)*blend+hem)
            let closed=front*low*(rim+0.43)+seal+socket*bottom
            if abs(open)+abs(closed)+abs(dx)>0.001 {
                let f=name=="female"
                let h:Float=0.16
                let m=ridges(x,y,z,f)
                let sx:Float=v.p.x<0 ? -1:1
                let a=(ridges(x+h,y,z,f)-ridges(x-h,y,z,f))*(sx/(2*h))
                let b=(ridges(x,y+h,z,f)-ridges(x,y-h,z,f))/(2*h)
                // Normal tilt and depth are a single profile. The lower
                // lid keeps its shape through the upper lid's travel.
                let base=V(a.x,b.x,m.x*0.001),fold=V(a.y,b.y,m.y*0.001)
                offsets.append(Offset(index:i,spread:dx*0.001,lifted:open*0.001,
                    travel:(closed-open)*0.001,side:1+horizontal*(span(f)-1),ridge:base+fold,turn:fold*(-0.765)))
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
        let glance=eyes.gaze*1000+P(0,0.28)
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
            let g=Eyelid.gap(P(x,0),woman,eyes.lids)
            let fallback=P(-g.y,g.x)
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
    private init(_ name:String) {
        let face=Surface.get(name),lids=Surface.get(name+"Lids")
        guard lids.vertices.count==5928 else {anchors=[];return}
        var candidates=[(Int,Int,Int)]()
        for k in stride(from:0,to:face.indices.count,by:3) {
            let i=Int(face.indices[k])
            let p=face.vertices[i].p.xyz
            if p.z > -0.003 && abs(p.y-0.013)<0.022 && abs(p.x)<0.063 {
                candidates.append((i,Int(face.indices[k+1]),Int(face.indices[k+2])))
            }
        }
        var roots=[Binding]()
        for j in 0..<263 {
            let k=j*12, v=lids.vertices
            let p=(v[k].p.xyz+v[k+1].p.xyz+v[k+2].p.xyz)/3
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
        let gauge:Float=(female ? 0.91:1.04)*(1-0.35*youth)*(0.81+0.38*strength)
        for (i,b) in line.anchors.enumerated() {
            let j=start+i*12,a=v[first+b.a],l=v[first+b.b],r=v[first+b.c],w=b.weights
            let u=l.p.xyz-a.p.xyz,t=r.p.xyz-a.p.xyz
            let root=a.p.xyz+w.y*u+w.z*t
            let normal=w.x*a.n.xyz+w.y*l.n.xyz+w.z*r.n.xyz
            let tangent=u*b.along.x+t*b.along.y
            let n=length_squared(normal)>1e-10 ? normalize(normal):forward
            let axis=tangent-n*dot(tangent,n)
            let x=length_squared(axis)>1e-10 ? normalize(axis):right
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

private struct Expression {
    struct Delta {
        let index:Int, position:V, normal:V
    }
    let channels:[[Delta]]
    let eyelid:[Eyelid.Offset]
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
            let groove=bell(outer-3.8,13.8)*bell(y+11.96+0.21*outer,1.56)
            let pad=bell(outer-1.67,13.7)*bell(y+8.16+0.019*outer,3.69)
            let cheek=bell(x-38,18.3)*bell(below-27.1,17.94)
            let wing=bell(x-48,16.1)*bell(below-11.1,16.5)
            let at=below-(female ? 39:43)
            let t=x-(16.67+0.59*at-0.0063*at*at)
            let length=smooth(-7.61,3.8,at)*(1-smooth(19,42,at))
            let furrow=bell(t,2.04)*length,roll=bell(t-5.5,4.72)*length
            let along=bell(below-mouth+1.3,5.39)
            let dimple=bell(x-24.12,2.44)*along
            let corner=bell(x-24,6.47)*bell(below-mouth+0.24,7.52)
            let wall=bell(x-30.5,12.4)*bell(below-52.8,17.8)
            let high=smooth(-4.4,1.6,y)
            let hood=bell(outer,13.1)*bell(y-3.2,4.49)
            let dx=0.336*cheek+0.763*roll-0.29*furrow+0.465*corner
            let dy=lift*(1-high)+0.36*twist-0.37*hood+1.56*cheek+0.61*wing+0.341*wall
            let dz=2.07*cheek+0.64*wall+1.06*roll-0.782*furrow
                  + 0.641*pad-0.258*groove-1.16*dimple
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
            result.append(Contact(index:j,rest:amount*(distance+0.235+0.12*corner),
                                  smile: -amount*grin,voice: -amount*(distance+0.04),
                                  oh: -narrow*0.00458,ee:high*0.00096,shadow:recess,
                                  raise:pressure*(1-pull)*(1-0.71*fall)))
        }
        return result
    }
    init(_ name:String) {
        let url=satoyamaBundle.url(forResource:name,withExtension:"pose",subdirectory:"Assets")!
        let data=try! Data(contentsOf:url)
        channels=data.withUnsafeBytes { bytes in
            let words=bytes.bindMemory(to:Int16.self)
            var i=0
            let result=(0..<7).map{ _ -> [Delta] in
                let count=Int(words[i])
                i+=1
                return (0..<count).map{ _ in
                    defer {i+=7}
                    let p=V(Float(words[i+1]),Float(words[i+2]),Float(words[i+3]))
                    let n=V(Float(words[i+4]),Float(words[i+5]),Float(words[i+6]))
                    return Delta(index:Int(words[i]),position:p*0.00005,normal:n/4096)
                }
            }
            precondition(i==words.count)
            return result
        }
        eyelid=Eyelid.shape(name,channels[0])
        lips=Self.seal(name,channels[3])
        cheek=Self.relief(name)
    }
    static let male=Expression("male"),female=Expression("female")
}
// Time and identity drive these movements. Revisiting an exchange, or
// looking at a saved scene, does not draw from the simulation's RNG.
struct EyeMotion {
    let gaze:P,blink:Float,lids:Float
    // Profile photography shows a small, reversible motion into the
    // orbit following lid closure (PMID 8591916). The amplitude is a
    // modelling choice. Translate the whole globe, not its highlights.
    var retraction:Float {0.00046*blink}
    init(_ t:Float,_ id:Int,_ turn:ConversationPose,_ service:ServicePose?) {
        func sample(_ i:Int)->Float {
            var k=UInt32(truncatingIfNeeded:id) &* 0x9e3779b1 &+ UInt32(truncatingIfNeeded:i)
            k = (k ^ (k>>16)) &* 0x7feb352d
            k = (k ^ (k>>15)) &* 0x846ca68b
            return Float(k ^ (k>>16)) / Float(UInt32.max)
        }
        let period:Float=3.71+1.84*sample(-9)
        let block=t/period
        let bin=Int(floor(block))
        let time=(block-Float(bin))*period
        let away=time-(0.41+sample(bin*5+2)*(period-1.18))
        func close(_ q:Float)->Float {
            smooth(-0.098,0,q)*(1-smooth(0.036,0.173,q))
        }
        blink=max(close(away),sample(bin*5+1)<0.132 ? 0.82*close(away-0.39):0)
        let shift=t/(1.065+0.124*sample(100))
        let anchor=Int(floor(shift))
        func look(_ k:Int)->P {
            P((sample(k*4+11)-0.5)*0.0037,(sample(k*4+12)-0.5)*0.00184)
        }
        let travel=look(anchor)-look(anchor-1)
        let saccade=smooth(0,0.095,shift-Float(anchor)-(0.14+sample(anchor*4+13)*0.568))
        var whereTo=look(anchor-1)+saccade*travel
        if turn.looking || turn.engaged {whereTo=turn.gaze+whereTo*0.27}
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
        gaze=whereTo
        let rest:Float=0.034+max(0,-gaze.y)*48+0.076*turn.warmth
        lids=rest+(1-rest)*blink
    }
}

extension Mesh {
    func express(_ name:String,_ origin:V,_ basis:simd_float3x3,_ turn:ConversationPose,_ t:Float,_ eyes:EyeMotion,_ age:Int) {
        let head=Surface.get(name), strands=Surface.get(name+"Lids")
        let pose=name=="male" ? Expression.male:Expression.female
        let close=eyes.lids*(name=="male" ? 0.615:0.649)
        let smile=turn.engaged ? turn.warmth:0.13+0.078*sin(t*1.33)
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
        let open=smooth(0,0.46,turn.jaw)
        let grin=smile*(0.64+0.36*smooth(0.21,0.64,smile))
        let mature=smooth(31,76,Float(age))
        let lift=(1-0.54*mature)*0.00114*turn.jaw*(1-0.941*turn.round-0.48*turn.wide)
        for a in pose.lips {
            let drift=(a.oh*turn.round+a.ee*turn.wide)*turn.jaw
            let y=a.rest+a.smile*grin+a.voice*open+drift+a.raise*lift
            let k=Int(first)+a.index
            v[k].p+=F(axes.columns.1*y,0)
            v[k].c*=F(1-0.941*a.shadow,1-0.983*a.shadow,1-0.974*a.shadow,1)
        }
        // Keep the lash line outside a spherical cornea. Applying a full
        // unit of the source blink moves the upper lid past the lower one.
        // Limit the travel and bend it around the globe instead.
        for d in pose.channels[0] where d.position.y < -0.001 {
            let k=Int(first)+d.index
            let q=v[k].p.xyz-(base+rotate(origin))
            let local=axes.transpose*q
            let x=abs(local.x)-(name=="male" ? 0.0317:0.0315)
            let y=local.y-0.00015
            let pad:Float=0.01499
            let cover=pad*pad-x*x-y*y
            if cover>0 && local.z>0.008 {
                let rim=sqrt(cover)+(name=="male" ? 0.00219:0.00119)
                v[k].p+=F(axes.columns.2*max(0,rim-local.z),0)
            }
        }
        for d in pose.eyelid {
            let k=Int(first)+d.index
            let delta=d.ridge+d.turn*eyes.lids
            v[k].p+=F(axes*V(d.spread,d.lifted+d.travel*eyes.lids,delta.z),0)
            if d.index<head.vertices.count {
                let n=axes.transpose*v[k].n.xyz
                let normal=V((n.x-n.z*delta.x)/d.side,n.y-n.z*delta.y,n.z)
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
        assert(v.count==Int(first)+head.vertices.count+strands.vertices.count)
    }
}
