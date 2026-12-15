import Foundation
import simd

// The neutral head ends in an open loop under the jaw. Use its existing
// vertices for the first ring of the neck. Keep the bone at the collar
// fixed while the chin and the upper neck follow the gaze.
struct Neckline {
    struct Point {
        let index:Int, radial:V, weight:Float, height:Float
    }
    let ring:[Int],patch:[Point],radials:[V]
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
            boundary[index]=a+atan2(sin(b-a),cos(b-a))*0.36
        }
        radials=order.map{dir(boundary[$0]!)}
        var weights=[Point]()
        for (i,item) in src.vertices.enumerated() {
            let p=item.p.xyz
            guard p.y < -0.078 && p.z < -0.019 else {continue}
            let a=boundary[i] ?? angle(p)
            let radial=dir(a)
            let distanceSq=order.reduce(Float.greatestFiniteMagnitude){min($0,distance_squared(p,src.vertices[$1].p.xyz))}
            let d=sqrt(distanceSq)
            let influence:Float=boundary[i] != nil ? 1:(1-smooth(0,0.044,d))*smooth(0.019,0.046,-p.z)
            guard influence>0 else {continue}
            weights.append(Point(index:i,radial:radial,weight:influence,height:0.597+0.72*d))
        }
        precondition(weights.filter{$0.weight==1}.count>=order.count)
        ring=order;patch=weights
    }
}

extension Mesh {
    func neckline(_ first:Int,_ female:Bool,_ near:Bool,_ facial:Bool,_ youth:Float,_ age:Int,_ yaw:Float,_ tint:V) {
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
            let span=width-pinch+t*(0.004+0.021*t)+lift
            let shoulder=depth-pinch*0.68+t*(0.008+0.017*t)+lift
            let z=r.z*shoulder+0.008*t-0.001+throat*thyroid*extensionOfJaw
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
            let rx=width+v*(0.004+0.021*v)+rise
            let rz=depth+v*(0.008+0.017*v)+rise
            let front:Float=0.008*v-0.001
            let n=normalize(V(r.x,0.152+0.36*v,r.z*rx/rz))
            return (V(r.x*rx,h,r.z*rz+front),n)
        }
        for p in profile.patch {
            let k=first+p.index
            let (q,n)=surface(p.radial,p.height)
            let w=p.weight
            let old=v[k]
            let position=old.p.xyz*(1-w)+(base+rotate(q))*w
            let normal=normalize(old.n.xyz*(1-w)+rotate(n)*w)
            if facial && near {
                // Continue the neutral coordinate chart over the ring.
                // The head and lower neck are two independent GPU draws.
                v[k].p=F(position,(1-w)*old.p.w+w*(q.x+ageBand))
                v[k].n=F(normal,(1-w)*old.n.w+w*(31+q.z-0.087))
                v[k].c=F(old.c.xyz*(1-w)+skin*w,(1-w)*old.c.w+w*(q.y-0.72))
            } else {
                v[k].p=F(position,old.p.w)
                v[k].n=F(normal,old.n.w)
                v[k].c=F(old.c.xyz*(1-w)+skin*w,old.c.w)
            }
        }
        var top=profile.ring.map{UInt32(first+$0)}
        let row=near ? profile.radials:top.map{i->V in
            let p=v[Int(i)].p.xyz-base
            return normalize(V(dot(p,right)/width,0,(dot(p,forward)+0.001)/depth))
        }
        let count=Neckline.rows(near)
        for j in 1...count {
            let start=self.start
            let h:Float=0.597-0.084*Float(j)/Float(count)
            for d in row {
                let (p,n)=surface(d,h)
                if facial {add(p,n,skin,31+p.z-0.087,p.x+ageBand,h-0.72)}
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
