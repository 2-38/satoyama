import simd
import Foundation

// Both uppers and soles are cut on a single right last, in millimetres.
// The medial edge is at -X. Reflect the basis for the left foot, leaving
// the ankle, the rounded heel and the two contact patches in place.
private struct Last {
    let boot:Bool
    func ends(_ t:Float)->P {
        let h=max(0,1-t/0.187)
        let k=max(0,(t-0.777)/0.223)
        // C1 join to the waist. Spend more sections in the rounded cap.
        return P(h*(1+0.571*h),k*(1+0.571*k))
    }
    func outline(_ t:Float,_ x:Float)->P {
        let a=ends(t)
        let back=sin(a.x),front=sin(a.y)
        let waist=smooth(0.212,0.46,t)*(1-smooth(0.465,0.724,t))
        let spread=smooth(0.33,0.735,t)
        let width:Float=(45.6-7.8*waist+10.3*spread)*max(0.008,cos(a.x+a.y))
        let medial:Float=1.2+4.1*waist-4.9*spread-8*front*front
        let roll:Float=6.21*x*front*front*cos(a.y)
        let z:Float=271*(min(0.777,max(0.187,t))-0.187*back+0.223*front)-78-roll
        return P(medial+width*x,z)
    }
    func sole(_ t:Float)->Float {
        let a=ends(t)
        let rise:Float=boot ? 10:5
        return rise*pow(sin(a.y),2.24)+3.1*pow(sin(a.x),3)
    }
    func bottom(_ t:Float,_ x:Float,_ d:Float=0)->V {
        let p=outline(t,x)
        return V(p.x,sole(t)+d,p.y)
    }
    var floor:Float {boot ? 19:12.84}
    func top(_ t:Float,_ x:Float)->V {
        let a=ends(t)
        let f=smooth(0.046,0.217,t),front=smooth(0.77,0.97,t)
        let end=smooth(0.836,0.988,t)
        let sock:Float=boot ? 0:1
        let tuck=x*0.913*(1-0.054*f*(1-smooth(0.56,0.71,t)))
        let q=outline(t,tuck)
        // Inset the hallux seam after converting width to mm to keep
        // the end of the fork open as the outline tapers to the toe.
        let cleft=exp(-pow((q.x+17-5*front)*0.287,2))*front*sock
        let base:Float=boot ? 41:31
        let instep:Float=(boot ? 74:69)*exp(-pow((t-0.277)*4.21,2))
        let toe:Float=(boot ? 0:5)*smooth(0.68,0.85,t)*(1-smooth(-0.34,-0.24,x))
        let small:Float=sock*(3+3*x)*smooth(0.61,0.88,t)
        let height=base+instep+toe-small
        let loose:Float=sin(91*t-2.7*x)*exp(-pow((t-0.659-0.061*x)*14,2))
        let seam:Float=1.53*loose+0.346*sin(113*t+8*x)
        let shape=pow(max(0,1-x*x),boot ? 0.32:0.415)
        let cap=pow(max(0,cos(a.x)),0.41)*pow(max(0,cos(a.y)),boot ? 0.715:0.61)
        let rise=height+seam-(boot ? 0:16)*cleft
        let h=floor+sole(t)-1.55+rise*shape*cap
        let z=q.y+5.77*(sin(a.x)-sin(a.y))-11*cleft*end
        return V(q.x,h,z)
    }
}

extension Mesh {
    // Bake in millimetres, then convert once on the way to the shared GPU
    // template. The coarse shoe uses the same last and grounding as the close one.
    func footwear(_ level:Int,_ boot:Bool) {
        let m=Mesh(),last=Last(boot:boot)
        m.vamp(last,level)
        if boot {m.walkingSole(last,level)}
        else {m.wovenSole(last,level)}
        specimen(m,1)
    }

    // Surface coordinates are physical mm and stay attached during gait.
    private func leather(_ rows:Int,_ cuts:Int,_ color:V,_ mat:Float,
                         _ extent:P,_ surface:(Float,Float)->V) {
        let pitch=cuts+1
        let begin=start
        for j in 0...rows {
            let t=Float(j)/Float(rows)
            for k in 0...cuts {
                let s=Float(k)/Float(cuts)
                add(surface(t,s),up,color,mat,t*extent.x,s*extent.y)
                if k==0 || j==0 {continue}
                let b=start-1,a=b-UInt32(pitch)
                face(a-1,b-1,b,a)
            }
        }
        for j in 0...rows {
            for k in 0...cuts {
                let b=Int(begin)+pitch*j+k
                let along=v[b+(j==rows ? 0:pitch)].p.xyz-v[b-(j==0 ? 0:pitch)].p.xyz
                let side=v[b+(k==cuts ? 0:1)].p.xyz-v[b-(k==0 ? 0:1)].p.xyz
                let axis=cross(along,side)
                if length_squared(axis)>1e-10 {v[b].n=F(normalize(axis),mat)}
            }
        }
    }

    private func vamp(_ last:Last,_ level:Int) {
        let shoe=last.boot
        let width=[8,18,44,86][level],count=[13,29,68,125][level]
        let skin=shoe ? rgb(0x4d3227):rgb(0xe5dfd0)
        leather(count,width,skin,shoe ? 125:123,P(271,153)) {t,u in
            last.top(t,sin((u-0.5)*Float.pi))
        }
        // The outer sole wraps up at the heel and toe.
        let edge=shoe ? rgb(0x332923):rgb(0xb59857)
        let top=last.floor
        let steps=[1,2,5,8][level]
        for s:Float in [-1,1] {
            leather(count,steps,edge,shoe ? 126:124,P(271,top)) {t,u in
                let f=s>0 ? 1-u:u
                let shape=0.96+0.041*sin(f * .pi)
                return last.bottom(t,s*shape,top*f)
            }
            leather(width,steps,edge,shoe ? 126:124,P(84,top)) {u,f in
                let x=(u*2-1)*(0.96+0.041*sin(f * .pi))
                return last.bottom(s>0 ? 1:0,x,top*(s>0 ? f:1-f))
            }
        }
        leather(count,width/2,edge,shoe ? 126:124,P(271,108)) {t,u in
            last.bottom(t,(2*u-1)*0.96,top)
        }
        leather(count,width/2,edge*0.61,126,P(271,108)) {t,u in
            last.bottom(t,(1-2*u)*0.96)
        }
    }

    // Parallel transport around each turn, including the fork between
    // the toes. The near silhouette consists of twisted strands of rice straw.
    private func thong(_ level:Int,_ cord:[V],_ radius:Float,_ tint:V,_ straw:Bool=true) {
        guard cord.count>=2 else {return}
        var centers=[cord[0]],lengths=[Float(0)]
        let span=radius*(straw ? 6.6:4.5)
        let stop=cord.count-1
        for j in 0..<stop {
            let a=cord[max(0,j-1)],b=cord[j],c=cord[j+1],d=cord[min(stop,j+2)]
            let length=distance(b,c)
            if length<0.001 {continue}
            let n=level<2 ? 1:max(1,Int(ceil(length/(span*(level==2 ? 0.24:0.105)))))
            let t1=(c-a)*(length/max(0.001,distance(a,b)+length))
            let t2=(d-b)*(length/max(0.001,distance(d,c)+length))
            for k in 1...n {
                let v=Float(k)/Float(n),u=1-v
                let s=b*u*u*(1+2*v)+c*v*v*(1+2*u)
                let p=s+t1*(u*u*v)-t2*(v*v*u)
                let delta=distance(p,centers.last!)
                if delta>0.001 {
                    lengths.append(lengths.last!+delta)
                    centers.append(p)
                }
            }
        }
        if centers.count<2 {return}
        let sides=[4,6,5,7][level]
        let tag:Float=straw ? 124:127
        if level<2 {
            strand(centers,radius,radius,tint,tag,sides)
            return
        }
        let count=straw ? 3:2
        var paths=Array(repeating:[V](),count:count)
        var axis=south
        for j in centers.indices {
            let delta=centers[min(j+1,centers.count-1)]-centers[max(0,j-1)]
            let tangent=length_squared(delta)>1e-8 ? normalize(delta):up
            if abs(dot(axis,tangent))>0.985 {
                axis=normalize(cross(tangent,abs(tangent.y)>0.68 ? east:up))
            }
            let normal=normalize(cross(tangent,axis))
            axis=cross(normal,tangent)
            for k in 0..<count {
                let a=tau*(Float(k)/Float(count)+lengths[j]/span)
                paths[k].append(centers[j]+(cos(a)*axis+sin(a)*normal)*(0.496*radius))
            }
        }
        for (l,path) in paths.enumerated() {
            strand(path,radius*0.56,radius*0.56,tint*(1-0.101*Float(l)),tag,sides)
        }
    }

    private func wovenSole(_ last:Last,_ level:Int) {
        let straw=rgb(0xd2ae66),wrap=rgb(0xc49c5d)
        let rows=[8,14,36,68][level]
        if level>=1 {
            for side:Float in [-1,1] {
                var cord=[V]()
                for k in 0...rows {
                    cord.append(last.bottom(Float(k)/Float(rows),side*0.99,6.81))
                }
                thong(level,cord,4.79,straw)
                thong(level,cord.map{$0+V(-2*side,4.3,0)},2.69,wrap)
            }
        }
        if level>1 {
            // Each weft turns at the border. Alternate the over/under
            // phase. Stop just outside the sock to limit hidden geometry.
            let count=level==2 ? 31:60
            var rng=RNG(seed:4431)
            for k in 0..<count {
                let t=(Float(k)+0.5)/Float(count)
                let dye=straw*rng.r(0.78,1.11)
                for sign:Float in [-1,1] {
                    let edge=last.bottom(t,sign,7.943)
                    let a2=last.ends(t)
                    let lateral=V(sign*cos(a2.x+a2.y),0,sin(a2.y)-sin(a2.x))
                    let a=last.bottom(t,sign*0.78,11.2)
                    var p=[a,last.bottom(t,sign*0.91,13.2)]
                    for j in 0...9 {
                        let angle=Float(j)*Float.pi/9
                        let r:Float=5.97
                        p.append(edge+lateral*(sin(angle)*r)+up*(r*cos(angle))-south*(3.29*lateral.z))
                    }
                    p.append(last.bottom(t,sign*0.76,1.91))
                    strand(p,1.48,1.61,dye,124,level==3 ? 7:4)
                }
            }
        }
        // Split-toed tabi. The thong emerges through the actual cleft in
        // the upper. The two returns cross the instep and join the edge.
        let anchor=last.top(0.818,-0.281)
        let stem=last.bottom(0.953,-0.25,9)
        thong(level,[stem,stem+V(0,21,-5),anchor+up*2],3.26,straw)
        for sign:Float in [-1,1] {
            var line=[V]()
            let samples=[6,13,21,34][level]
            for j in 0...samples {
                let q=Float(j)/Float(samples)
                let x = -0.281+(sign+0.281)*sin(q*Float.pi/2)
                line.append(last.top(0.818-0.294*q,x)+up*2+east*(sign*q*q*3.36))
            }
            let sole=last.bottom(0.519,sign*1.05,8.3)
            line.append(sole)
            thong(level,line,3.67,straw)
            if level==0 {continue}
            let tie=last.bottom(0.207,sign*1.02,6.8)
            let loopStart=last.top(0.361,sign*0.921)+V(4*sign,0,0)
            thong(level,[last.bottom(0.538,sign*0.96,6.5),line[samples*3/4],loopStart,
                         tie+V(2*sign,32,1),tie],3.68,wrap)
            // The cords pass behind the heel and cross over the instep.
            // Pin each return to the upper rather than a flat ring.
            var loop=[V]()
            for k in 0...samples {
                let a=Float(k)/Float(samples)
                let t=0.361-0.314*a
                let x=0.921-0.92*pow(smooth(0.152,0.048,t),2)
                let p=last.top(t,x*sign)
                loop.append(p+V(4*x*sign,2.6*(1-x),-2.7*a))
            }
            thong(level,loop,3.06,straw)
            var bridge=[loopStart]
            for k in 0...samples {
                let a=Float(k)/Float(samples)
                let t=0.361+0.163*sin(1.571*a)
                let x=0.921*(1-a)
                bridge.append(last.top(t,x*sign)+V(3.98*x*sign,3.97-2.32*x,0))
            }
            thong(level,bridge,3.08,straw)
        }
        if level>0 {
            let knot=last.top(0.361,0.921)+V(5.49,0,0)
            for j:Float in [-1,1] {
                let tip=knot+V(8,-17-j*4,15*j)
                thong(level,[knot-up*(4*j),knot+V(5,4*j,5),knot+V(9,5*j,-6),
                             knot+V(7,0,-12),knot+V(4,-7*j,-7),tip],3.43,wrap)
                if level==3 {
                    for k in -4...4 {
                        let x=Float(k)
                        let q=tip+V(0.65*x,0,sin(2.7*x))
                        strand([tip,q+V(0,-6,5*j),q+V(0.45*x,-9-1.3*x,(8+0.75*x)*j)],0.67,0.14,wrap,124,4)
                    }
                }
            }
        }
    }

    private func walkingSole(_ last:Last,_ level:Int) {
        let leatherDye=rgb(0x59382a)
        let thread=rgb(0xa48766)
        let laces=rgb(0x776249)
        let welt=rgb(0x9b6645)
        let sections=[4,12,29,51][level]
        let fine=[4,6,9,12][level]
        func at(_ t:Float,_ x:Float,_ relief:Float)->V {
            let p=last.top(t,x)
            let n=normalize(cross(last.top(t+0.0008,x)-last.top(t-0.0008,x),
                                  last.top(t,min(1,x+0.0007))-last.top(t,max(-1,x-0.0007))))
            return p+n*relief
        }
        // Quarter, cut-away throat and tongue on a low walking boot.
        leather(sections,2*fine,rgb(0x4c322a),125.08,P(89,45)) {t,u in
            at(0.374+t*0.341,(2*u-1)*0.56,2.68+1.55*sin(.pi*u))
        }
        for sign:Float in [-1,1] {
            func patch(_ t:Float,_ u:Float,_ rise:Float)->V {
                let x=0.32+0.643*u
                let along=0.365-0.159*u+t*(0.316+0.069*u)
                let h=0.81+6.2*(1-u)+0.96*sin(.pi*u)
                return at(along,sign*x,h+rise)
            }
            leather(sections,fine,leatherDye,125,P(116,57)) {t,u in
                patch(t,sign>0 ? u:1-u,0)
            }
            // Bind each edge of the quarters back to the tongue.
            for side:Float in [0,1] {
                leather(sections,2,leatherDye*0.77,125,P(121,7)) {t,u in
                    let z=(side==0) == (sign>0) ? u:1-u
                    return patch(t,side,-8.1*z)
                }
            }
            for t:Float in [0,1] {
                leather(fine,2,leatherDye*0.81,125,P(54,7)) {u,w in
                    let z=(t==0) == (sign<0) ? w:1-w
                    return patch(t,u,-8.1*z)
                }
            }
            if level>0 {
                for side:Float in [0.126,0.913] {
                    for j in 0..<20 {
                        let a=Float(j)*0.05
                        let p=patch(a,side,0.178),q=patch(a+0.032,side,0.178)
                        strand([p,q],0.58,0.53,thread,127,level+3)
                    }
                }
            }
            for j in 0..<5 {
                let k=Float(j)
                let t=0.454+0.048*k
                let x=sign*0.459
                let pos=at(t,x,6.99)
                let axis=normalize(at(t,x,9)-pos)
                let lateral=normalize(cross(axis,south))
                let lengthwise=cross(lateral,axis)
                if level>0 {
                    let count=2*fine
                    var ring=[V]()
                    for k in 0...count {
                        let a=tau*Float(k)/Float(count)
                        ring.append(pos+(cos(a)*lateral+sin(a)*lengthwise)*3.52)
                    }
                    strand(ring,0.92,0.92,rgb(0xc1a576),128,fine)
                    rod(pos-1.57*axis,pos+0.5*axis,2.91,2.53,rgb(0x29241e),126,count)
                }
                if j<4 {
                    var path=[pos]
                    for l in 0...sections {
                        let u=Float(l)/Float(sections)
                        let raise:Float=sign>0 ? 2.72:0
                        path.append(at(t+0.048*u,sign*0.459*(1-2*u),9.68+raise*sin(.pi*u)))
                    }
                    path.append(at(t+0.048,-x,6.72))
                    thong(level,path,1.71,laces,false)
                }
                if j==4 || j==0 {
                    var path=[pos]
                    for l in 0...sections {
                        let u=Float(l)/Float(sections)
                        path.append(at(t,x*(1-u),j==4 ? 7.02:10.678))
                    }
                    thong(level,path,1.89,laces,false)
                }
            }
            // Two ridges on the welt, plus small stitches down both edges.
            let rows=sections*2+4
            for h:Float in [5.21,16.63] {
                let c=h>10 ? welt:rgb(0x2c2523)
                var line=[V]()
                for j in 0...rows {line.append(last.bottom(Float(j)/Float(rows),sign*0.998,h))}
                strand(line,1.65,1.66,c,126,fine)
            }
            if level>0 {
                for j in 0..<34 {
                    let t=Float(j)/34
                    let a=last.bottom(t,sign*1.004,12.06),b=last.bottom(t+0.018,sign*1.004,12.06)
                    strand([a,b],0.47,0.49,thread,127,fine)
                }
                // Tread corners project at the edge. Do not float the sole
                // above the paved path or drop a lug below the ground.
                for j in 0..<18 {
                    let t=Float(j+1)/19
                    let h=last.ends(t)
                    let spread=max(0.02,cos(h.x+h.y))
                    let rise:Float=0.13+0.7*(1-spread)
                    let lug=rgb(j%2==0 ? 0x302d28:0x292420)
                    leather(fine,8,lug,126,P(13,12)) {r,u in
                        let l=sign>0 ? u:1-u
                        let f=0.0224*pow(0.76+0.24*sin(l*Float.pi),0.68)
                        let lip:Float=0.974+0.072*pow(max(0,sin(.pi*l)),0.48)
                        return last.bottom(t+f*(r*2-1),sign*lip,rise+6.71*l)
                    }
                }
            }
        }
        if level>0 {
            var ridge=[V]()
            for j in 0...sections {
                let x=(2*Float(j)/Float(sections)-1)*0.96
                ridge.append(at(0.731+0.044*(1-x*x)+x*0.039,x,0.86))
            }
            strand(ridge,1.36,1.36,leatherDye*0.78,125,fine)
            for j in 0..<30 {
                let x=Float(j)*0.061-0.926
                let t:Float=0.741+0.044*(1-x*x)+x*0.039
                let p=at(t,x,1.07),q=at(t+0.039*0.041,x+0.039,1.07)
                strand([p,q],0.44,0.47,thread,127,fine)
            }
            let knot=at(0.454,0,12.1)
            oval(knot,V(5.18,3.62,4.63),laces,127,fine)
            for k:Float in [-1,1] {
                var bow=[knot]
                for j in 1...sections {
                    let u=Float(j)/Float(sections)
                    let x=k*(sin(.pi*u)*0.608+0.08)
                    bow.append(at(0.454+0.038*sin(u*tau)+0.016*k,x,11.7+3.14*u))
                }
                bow += [knot,knot+V(k*5.2,4.9,4.5),at(0.515,k*0.39,13.81),at(0.592,k*0.716,8)]
                thong(level,bow,1.831,laces,false)
                let z=bow.last!
                rod(z,z+normalize(z-bow[bow.count-2])*8.5,1.58,1.57,rgb(0x453321),126,8)
            }
        }
    }
}

// The stance path cancels the displacement integrated by World.step
// (5.24 radians per metre at unit stature). Swings advance one complete
// stride. No walking or clock state is added to the archive.
struct ShoeStep {
    let ankle:V
    let lateral,normal,forward:V
    let phase:Float
    var sole:V {ankle-normal*0.084}
    static let leave:Float=0.608
    // Support function of the sole in the sagittal plane. Integrate its
    // height to get the rolling distance. Holding one fixed point on the
    // heel for the whole roll makes the rounded outsole slip on the road.
    private static func rollTable(_ boot:Bool)->[P] {
        let form=Last(boot:boot)
        var points=[P]()
        for k in 0...128 {
            let t=Float(k)/128
            for x:Float in [-0.96,0.96] {
                let p=form.bottom(t,x)
                points.append(P(p.z,p.y)*0.001)
            }
        }
        let increment:Float=0.004
        var result=[P]()
        var arc:Float=0,previous:Float=0
        for k in -112...270 {
            let a=Float(k)*increment
            let direction=P(sin(a),-cos(a))
            var h:Float=0
            for p in points {h=max(h,dot(p,direction))}
            arc+=(previous+h)*0.5*increment
            result.append(P(arc,h))
            previous=h
        }
        let origin=result[112].x
        return result.map{P($0.x-origin,$0.y)}
    }
    private static let boot=rollTable(true)
    private static let straw=rollTable(false)
    private static func roll(_ a:Float,_ modern:Bool)->P {
        let table=modern ? boot:straw
        let p=min(Float(table.count-2),max(0,a*250+112))
        let j=Int(p)
        return table[j]+(table[j+1]-table[j])*(p-Float(j))
    }

    init(_ base:V,_ right:V,_ front:V,_ paving:Paving.Plan?,_ modern:Bool,_ size:Float,
         _ youth:Float,_ pivot:P,_ side:Float,_ gait:Float,_ effort:Float,_ seated:Bool,_ flat:Bool=false,_ stair:Threshold?=nil) {
        let u=gait/tau-0.25+(side>0 ? 0:0.5)
        let t=u-floor(u)
        phase=t
        let wide=1+0.084*youth,high=1-0.155*youth
        let contact:Float = -0.314*(1-smooth(0,0.092,t))
        let departure:Float=0.884*pow(smooth(0.363,0.647,t),1.66)
        let lower:Float=1-smooth(0.647,0.897,t)
        let rise:Float = -0.314*smooth(0.793,0.954,t)
        let angle=seated ? 0:(contact+departure*lower+rise)*effort
        let swing=smooth(Self.leave,1,t)
        // Early toe clearance, lower mid swing and a smaller heel pass.
        let release=sin(.pi*sat((t-Self.leave)/(1-Self.leave)))
        let h:Float=0.015+0.054*pow(cos(.pi*(t-0.649)/0.317),2)
        let lift=max(0,release)*(h+(stair==nil ? 0:0.082))*effort
        let z=(tau/5.24)*(0.255-t+swing)*effort/wide
        let q=Self.roll(angle,modern)
        let c=cos(angle),s=sin(angle)
        let r=V(cos(pivot.x),0,-sin(pivot.x)),f=V(-r.z,0,r.x)
        let dx=seated ? side*0.116:0.088*r.x*side
        let dz=seated ? 0.468+0.026*side:z+0.088*r.z*side
        let axis=V(dx,0,dz)+f*q.x
        let at=(right*axis.x+front*axis.z)*size*wide+base
        let span=size*wide
        func level(_ x:Float,_ z:Float)->Float {
            if flat {return 0}
            if seated {return 0.001}
            let p=(r*x+f*z)*span
            let v=at+right*p.x+front*p.z
            let road=Paving.height(P(v.x,v.z),modern,paving)
            let y=stair.map{$0.groundHeight($0.depth(v),road,0.035)} ?? road
            return (y-base.y)/(size*high)
        }
        let heel=level(0,-0.053),toe=level(0,0.145)
        let slope=min(0.138,max(-0.138,(toe-heel)/0.198))
        let grade=min(0.132,max(-0.132,(level(0.044,0)-level(-0.044,0))/0.088))
        let ground=max(level(0,0),max(heel+slope*0.053,toe-slope*0.145))
        let a=normalize(r+up*grade)
        let b=normalize(cross(f+up*slope,a))
        let d=cross(a,b)
        lateral=a
        forward=d*c-b*s
        normal=b*c+d*s
        let p=axis+up*(ground+lift+pivot.y)+b*q.y
        ankle=p+normal*0.084
    }
}
