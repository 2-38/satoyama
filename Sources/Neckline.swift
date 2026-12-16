import Foundation
import simd

// The neutral head ends in an open loop under the jaw. Use its existing
// vertices for the first ring of the neck. Keep the bone at the collar
// fixed while the chin and the upper neck follow the gaze.
struct Neckline {
    // Solve a discrete harmonic extension between the underside of the
    // jaw and the first row on the neck. One factorization per topology.
    // Mean-value weights are positive even on obtuse, skinny triangles.
    struct Influence {
        let source:Int
        let amount:Float
    }
    struct Row {
        let index:Int
        let gain:Float
        let from,boundary:Int
        let split:Int
        let end:Int
    }
    struct Attachment {
        let index:Int,blend:Float
        let fans:Range<Int>
    }
    struct Pair {
        let a,b:Int
    }
    let ring:[Int],angles:[Float],drop:[Float]
    let patch:[Attachment],corners:[Pair]
    let plan:[Row],terms:[Influence]
    static func rows(_ near:Bool)->Int {near ? 9:3}
    static let man=Neckline("male"),woman=Neckline("female")
    static let manFar=Neckline("maleLow"),womanFar=Neckline("femaleLow")
    static func shape(_ female:Bool,_ near:Bool)->Neckline {
        if near {return female ? woman:man}
        return female ? womanFar:manFar
    }
    private init(_ name:String) {
        let src=Surface.get(name)
        var seam=[UInt64:(Int,Int)]()
        for i in stride(from:0,to:src.indices.count,by:3) {
            let a=Int(src.indices[i]),b=Int(src.indices[i+1]),c=Int(src.indices[i+2])
            func edge(_ x:Int,_ y:Int) {
                if src.vertices[x].p.y > -0.12 || src.vertices[y].p.y > -0.12 {return}
                let key=UInt64(min(x,y))<<32 | UInt64(max(x,y))
                if seam.removeValue(forKey:key)==nil {seam[key]=(x,y)}
            }
            edge(a,b);edge(b,c);edge(c,a)
        }
        let next=Dictionary(uniqueKeysWithValues:seam.values)
        let start=next.keys.min()!
        var order=[start]
        while order.count<next.count {order.append(next[order.last!]!)}
        precondition(order.count>=6 && Set(order).count==next.count && next[order.last!]==start)
        // Arc length preserves order at the larynx where two vertices
        // overlap in azimuth. The blend limits twisting elsewhere.
        var offsets=[Float](repeating:0,count:order.count+1)
        func at(_ i:Int)->V {src.vertices[order[i%order.count]].p.xyz}
        for i in order.indices {
            offsets[i+1]=offsets[i]+distance(at(i),at(i+1))
        }
        func angle(_ p:V)->Float {atan2(p.x,p.z+0.089)}
        let begin=angle(at(0))
        var boundary=[Int:Float]()
        for (j,index) in order.enumerated() {
            let a=angle(at(j)),b=begin+tau*offsets[j]/offsets.last!
            boundary[index]=a+atan2(sin(b-a),cos(b-a))*0.66
        }
        let coarse=name.hasSuffix("Low")
        let count=src.vertices.count
        let rest=src.vertices.map{$0.p.xyz}
        var fans=Array(repeating:[Pair](),count:count)
        for j in stride(from:0,to:src.indices.count,by:3) {
            let a=Int(src.indices[j]),b=Int(src.indices[j+1]),c=Int(src.indices[j+2])
            fans[a].append(Pair(a:b,b:c))
            fans[b].append(Pair(a:c,b:a))
            fans[c].append(Pair(a:a,b:b))
        }
        // An entire ear of a triangle can lie on the open edge. Keep
        // its middle point slightly lower to preserve the outward normal.
        let trim=order.map { i -> Float in
            fans[i].count==1 ? 0.00082:0
        }
        // Follow the surface from the ring. A distance ball alone can
        // jump across the jaw and pull the inside of the mouth into it.
        var ids=order
        var local=Array(repeating:-1,count:count)
        for (j,i) in order.enumerated() {local[i]=j}
        var active=[Float](repeating:1,count:order.count)
        var tint=active
        var head=0
        while head<ids.count {
            let i=ids[head]
            head+=1
            for edge in fans[i] {
                for j in [edge.a,edge.b] where local[j] == -1 {
                    local[j] = -2
                    let p=rest[j]
                    guard p.y < -0.066 && p.z < -0.003 else {continue}
                    var nearest=Float.greatestFiniteMagnitude
                    for k in order {nearest=min(nearest,distance_squared(rest[k],p))}
                    let radius:Float=coarse ? 0.053:0.051+0.018*smooth(0.030,0.105,-p.z)
                    let d=min(radius-sqrt(nearest),min(-0.066-p.y,-0.003-p.z))
                    guard d>0 else {continue}
                    local[j]=ids.count
                    ids.append(j)
                    active.append(smooth(0,coarse ? 0.009:0.015,d))
                    tint.append(smooth(0,radius,d))
                }
            }
        }

        let m=ids.count,first=order.count
        var matrix=Array(repeating:[Int:Double](),count:m)
        var diagonal=[Double](repeating:1,count:m)
        var fixed=Array(repeating:[Influence](),count:m)
        var paths=[Pair](),surface=[Attachment]()
        for (j,i) in ids.enumerated() {
            let from=paths.count
            paths.append(contentsOf:fans[i])
            surface.append(Attachment(index:i,blend:tint[j],fans:from..<paths.count))
            if j<first {continue}
            var weights=[Int:Double]()
            for pair in fans[i] {
                let x=rest[pair.a]-rest[i],y=rest[pair.b]-rest[i]
                let a=length(x),b=length(y)
                let t=Double(length(cross(x,y)))/max(1e-17,Double(a*b+dot(x,y)))
                weights[pair.a,default:0]+=t/max(1e-11,Double(a))
                weights[pair.b,default:0]+=t/max(1e-11,Double(b))
            }
            let row=weights.sorted{$0.key<$1.key}
            let sum=row.reduce(0.0){$0+$1.value}
            if active[j]<1 {fixed[j].append(Influence(source:i,amount:1-active[j]))}
            for (k,value) in row {
                let w=Double(active[j])*value/max(1e-15,sum)
                let index=local[k]
                if index<first {fixed[j].append(Influence(source:k,amount:Float(w)))}
                else {matrix[j][index]=w}
            }
        }

        let boundaryCount=fixed.map{$0.count}
        // Eliminate the sparsest remaining row first. The graph and all
        // coefficients are constant. A pose only substitutes positions.
        var done=Array(repeating:false,count:m)
        var rows=[Row](),links=[Influence]()
        for _ in first..<m {
            var j=first,degree=Int.max
            for k in first..<m where !done[k] && matrix[k].count<degree {
                j=k
                degree=matrix[k].count
            }
            done[j]=true
            let row=matrix[j].sorted{$0.key<$1.key}
            let divisor=1/max(1e-13,diagonal[j])
            let start=links.count
            links.append(contentsOf:fixed[j])
            let split=links.count
            for (k,w) in row {
                links.append(Influence(source:ids[k],amount:Float(w*divisor)))
                let rhs=(matrix[k].removeValue(forKey:j) ?? 0)*divisor
                fixed[k].append(Influence(source:ids[j],amount:Float(rhs)))
                for (h,v) in row {
                    if h==k {diagonal[k]-=rhs*v}
                    else {matrix[k][h,default:0]+=rhs*v}
                }
            }
            rows.append(Row(index:ids[j],gain:Float(divisor),from:start,
                            boundary:start+boundaryCount[j],split:split,end:links.count))
        }
        ring=order
        angles=order.map{boundary[$0]!}
        drop=trim
        patch=surface
        corners=paths
        plan=rows
        terms=links
    }
}

extension Mesh {
    func neckline(_ first:Int,_ female:Bool,_ near:Bool,_ facial:Bool,_ youth:Float,_ age:Int,_ yaw:Float,_ pitch:Float,_ tint:V) {
        let profile=Neckline.shape(female,near)
        let skin=V(0.82,0.602,0.474)*tint
        let width:Float=(female ? 0.052:0.056)*(1+0.06*youth)
        let depth:Float=female ? 0.047:0.052
        let ageBand=0.25*Float(min(age,110))
        let maturity=smooth(12,24,Float(age))
        let extensionOfJaw=maturity*(female ? 0.00137:0.00396)
        let tilt=max(-1,min(1,yaw))
        func bump(_ x:Float)->Float {exp(-x*x)}
        // The two heads of the sternocleidomastoid separate at the
        // collar. Their common upper attachment follows the jaw. The
        // opposite side tightens slightly on a turn.
        // Shorten the upper span on a deep nod and keep the base
        // attached to the coat. The chin itself never gets clamped.
        let drop=min(0.52,max(0,-pitch-0.055))
        let anchor:Float=near ? 0.576+0.012*youth:0.579
        let join=anchor-0.099*drop
        let rearShift:Float=near ? -0.0053*youth:0
        let squeeze:Float=near ? 0.836:0.83
        func section(_ h:Float)->Float {
            1-(1-squeeze)*smooth(0.534,0.588,h)
        }
        func contour(_ r:V,_ h:Float)->V {
            let u=sat((0.647-h)/0.133),x=abs(r.x)
            let line=1.038-u*(0.631+0.206*u)
            let split=smooth(0.31,0.94,u)
            let sternum=bump((x-line)*(5.77+2.15*split))
            let clavicle=bump((x-line-0.246*split)*7.19)
            let turn=0.959-0.389*r.x*tilt
            let muscle=(sternum+0.556*split*clavicle)*smooth(-0.22,0.383,r.z)
            let form=smooth(0,0.28,u)*(1-smooth(0.72,1,u))
            let throat=bump(x*4.48)*smooth(0.78,0.99,r.z)
            let thyroid=bump((h-0.6015+0.008*x)*111)-0.284*bump((h-0.592)*212)
            let lift=(0.00228+0.00141*maturity)*muscle*turn*form
            let pinch=form*(0.0031-0.0012*youth)
            let t=sat((0.603-h)/0.09)
            let span=(width-0.003*smooth(0.536,0.570,h))*section(h)-pinch+t*(0.004+0.021*t)+lift
            let shoulder=depth*section(h)-pinch*0.68+t*(0.008+0.017*t)+lift
            let z=r.z*shoulder+rearShift*(1-smooth(0.01,0.68,t))+0.008*t-0.001+throat*thyroid*extensionOfJaw
            return V(r.x*span-0.0032*tilt*(1-u),h,z)
        }
        func surface(_ r:V,_ h:Float)->(V,V) {
            if near {
                let e=V(r.z,0,-r.x)*0.0118
                let da=contour(r+e,h)-contour(r-e,h)
                let dh=contour(r,h+0.00073)-contour(r,h-0.00073)
                return (contour(r,h),normalize(cross(da,dh)))
            }
            let v=sat((0.601-h)/0.076)
            // Paired ridges running from below the ears to the collar.
            let line=abs(r.x)-0.83+0.44*v
            let rise=0.0025*exp(-line*line*37)*smooth(-0.18,0.36,r.z)
            let rx=width*section(h)+v*(0.004+0.021*v)+rise
            let rz=depth*section(h)+v*(0.008+0.017*v)+rise
            let front:Float=0.008*v-0.001
            let n=normalize(V(r.x,0.152+0.36*v-0.13*smooth(0,0.31,v)*(1-smooth(0.33,0.87,v)),r.z*rx/rz))
            return (V(r.x*rx,h,r.z*rz+front),n)
        }
        // Turn part way through the upper neck, with the shoulder end
        // at rest. Preserve the original collar footprint at the bottom.
        let roll=tilt*(near ? 0.62:0.79)
        for (j,i) in profile.ring.enumerated() {
            let normal=dir(profile.angles[j]+roll)
            let seat=V(normal.x*(width-(near ? 0.004:0.001))*squeeze,join-profile.drop[j],rearShift+normal.z*(depth-0.002)*squeeze)
            let k=first+i
            v[k].p=F(base+rotate(seat),v[k].p.w)
        }
        let links=profile.terms
        // Read each pinned value in model space once. The following
        // rows read only already eliminated interior values. Reuse the
        // mesh as scratch until back substitution is complete.
        for row in profile.plan {
            var rhs=V.zero
            for j in row.from..<row.boundary {
                let bond=links[j]
                rhs+=(v[first+bond.source].p.xyz-base)*bond.amount
            }
            for j in row.boundary..<row.split {
                let bond=links[j]
                rhs+=v[first+bond.source].p.xyz*bond.amount
            }
            let k=first+row.index
            v[k].p=F(rhs,v[k].p.w)
        }
        for row in profile.plan.reversed() {
            let k=first+row.index
            var point=v[k].p.xyz*row.gain
            for j in row.split..<row.end {
                let bond=links[j]
                point+=v[first+bond.source].p.xyz*bond.amount
            }
            v[k].p=F(point,v[k].p.w)
        }
        for row in profile.plan {
            let k=first+row.index
            v[k].p=F(base+v[k].p.xyz,v[k].p.w)
        }
        // Build the area normals from this pose. A radial estimate can
        // face the wrong way below the chin, even in a neutral pose.
        for (j,p) in profile.patch.enumerated() {
            let k=first+p.index
            let old=v[k],center=old.p.xyz
            var sum=V.zero
            for t in p.fans {
                let pair=profile.corners[t]
                sum+=cross(v[first+pair.a].p.xyz-center,v[first+pair.b].p.xyz-center)
            }
            let w=p.blend
            var normal=length_squared(sum)>1e-22 ? normalize(sum):old.n.xyz
            if j<profile.ring.count {
                normal=normalize(normal+rotate(dir(profile.angles[j]+roll)))
            }
            if facial && near {
                let d=center-base
                let q=V(dot(right,d),d.y,dot(forward,d))
                v[k].p.w=(1-w)*old.p.w+w*(q.x+ageBand)
                v[k].n=F(normal,(1-w)*old.n.w+w*(31+q.z-0.087))
                v[k].c=F(old.c.xyz*(1-w)+skin*w,(1-w)*old.c.w+w*(q.y-0.72))
            } else {
                v[k].n=F(normal,old.n.w)
                v[k].c=F(old.c.xyz*(1-w)+skin*w,old.c.w)
            }
        }
        var top=profile.ring.map{UInt32(first+$0)}
        let count=Neckline.rows(near)
        for j in 1...count {
            let start=self.start
            let t=Float(j)/Float(count)
            let y=join+(0.513-join)*t
            let h:Float=near ? anchor+(0.513-anchor)*t:0.597-0.084*t
            let arc=roll*(1-smooth(0,1,t))
            for azimuth in profile.angles {
                let (point,n)=surface(dir(azimuth+arc),h)
                let p=V(point.x,y,point.z)
                if facial {add(p,n,skin,31+p.z-0.087,p.x+ageBand,y-0.72)}
                else {add(p,n,skin,20,0,0.74)}
            }
            for a in top.indices {
                let b=(a+1)%top.count
                face(top[b],top[a],start+UInt32(a),start+UInt32(b))
            }
            for k in top.indices {top[k]=start+UInt32(k)}
        }
    }
}
