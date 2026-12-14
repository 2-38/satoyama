import Foundation
import simd

struct Surface {
    let vertices:[Vertex], indices:[UInt32]
    private static var cache=[String:Surface]()
    static func get(_ name:String)->Surface {
        if let mesh=cache[name] { return mesh }
        let file=satoyamaBundle.url(forResource:name,withExtension:"mesh",subdirectory:"Assets")!
        let data=try! Data(contentsOf:file)
        let count=data.withUnsafeBytes{Int($0.loadUnaligned(as:UInt32.self))}
        let end=8+count*48
        let vertices=data[8..<end].withUnsafeBytes { bytes in
            (0..<count).map{bytes.loadUnaligned(fromByteOffset:$0*48,as:Vertex.self)}
        }
        let indices=data[end...].withUnsafeBytes{Array($0.bindMemory(to:UInt32.self))}
        let result=Surface(vertices:vertices,indices:indices)
        cache[name]=result
        return result
    }
}
extension SIMD4 where Scalar==Float {
    var xyz:V {V(x,y,z)}
}
extension Mesh {
    func asset(_ name:String,_ origin:V,_ basis:simd_float3x3=matrix_identity_float3x3,_ scale:Float=1){
        let surface=Surface.get(name), k=start
        for a in surface.vertices { add(origin+basis*a.p.xyz*scale,basis*a.n.xyz,a.c.xyz,a.n.w) }
        for index in surface.indices { i.append(index+k) }
    }
    func portrait(_ female:Bool,_ close:Bool,_ t:Float,_ hat:Bool,_ youth:Float=0,_ turn:ConversationPose=ConversationPose()){
        let name=female ? "female":"male"
        let origin=V(0,0.72,0.087)
        let nod=simd_float3x3(simd_quatf(angle:turn.engaged ? 0:0.053*sin(t*1.4),axis:up))
        let lod=close ? "":"Low"
        if close {express(name,origin,nod,turn,t)}
        else {asset(name+lod,origin,nod)}
        asset(name+"Hair"+lod,origin,nod)
        for s:Float in [-1,1] {
            let p=origin+nod*V((female ? 0.0315:0.0317)*s,0.00015,female ? 0.00119:0.00219)
            let gaze=turn.engaged || turn.looking ? turn.gaze:P(0.0005*sin(t*1.43),0.00044*sin(t*2.25)-0.00043)
            let rings=close ? 12:6,segments=close ? 32:16
            let start=v.count
            for ring in 0...rings {
                let theta=Float(ring)*1.49/Float(rings)
                for sector in 0..<segments {
                    let angle=tau*Float(sector)/Float(segments)
                    let offset=P(cos(angle),sin(angle))*sin(theta)
                    let iris=(offset*0.014-gaze-P(0,0.00054))/0.00543
                    let lens=1-smooth(0.2,1.16,length(iris))
                    let coord=V(offset.x*0.0142,offset.y*0.0139,0.0141*cos(theta)+lens*0.00032)
                    let normal=normalize(V(offset.x+iris.x*lens*0.09,offset.y+iris.y*lens*0.09,cos(theta)))
                    add(p+nod*coord,nod*normal,rotate(nod*south),30,iris.x,iris.y)
                    if ring>0 {
                        let a=UInt32(start+(ring-1)*segments+sector),b=UInt32(start+(ring-1)*segments+(sector+1)%segments)
                        face(a,a+UInt32(segments),b+UInt32(segments),b)
                    }
                }
            }
        }
        if close {
            // Behind the lip loop. The recessed arch holds its shape as the jaw opens.
            let line:Float=female ? -0.069:-0.076
            oval(origin+nod*V(0,line-0.003-turn.jaw*0.004,0.006),V(0.024,0.013,0.008),rgb(0x391318),0,18)
            for tooth in -3...3 {
                let u=Float(tooth)
                let h=line+0.0045+abs(u)*0.0005
                let z=Float(0.015)-u*u*0.00061
                oval(origin+nod*V(u*0.0058,h,z),V(0.0034,0.0037,0.0016),rgb(0x958475),0,10)
            }
        }
        if close && !hat {
            // Root strip conforms to the forehead. Taper individual tufts over it.
            let curl=0.0007*sin(t*1.7)
            func fringe(_ x:Float,_ u:Float)->V {
                let w=x*15
                let edge=smooth(0.040,0.063,abs(x))
                let part:Float=female ? 0.032:-0.019
                let sweep=sin(38*(x-part))
                let root:Float=(female ? 0.052:0.049)+0.0048*sweep+0.0018*cos(123*x)
                let start=root-0.023*w*w+0.014*edge+0.00071*sin(x*519)
                let y=start+u*0.042
                let side=x+u*(0.019*sweep+0.003*sin(62*x))+curl*u
                let z:Float=(female ? 0.024:0.027)-5.85*side*side-4.4*(y-0.026)*(y-0.026)
                let layer=z+0.0022*sin(u*3.14)+0.00065*cos(x*348)
                return origin+nod*V(side,y,layer-0.018*edge)
            }
            let first=v.count
            for j in 0...7 {
                for k in 0...92 {
                    let x=Float(k-46)*0.00134
                    let p=fringe(x,Float(j)/7)
                    let n=normalize(V(x*11,0.33+0.067*Float(j),1))
                    add(p,n,rgb(0x312221)*(0.85+0.15*sin(335*x)),21)
                    if j>0 && k>0 {
                        let a=UInt32(first+j*93+k)
                        face(a-94,a-93,a,a-1)
                    }
                }
            }
            // Unequal spacing and lengths at the hairline avoid a sawtooth silhouette.
            for j in -77...77 {
                let id=Float(j),r=sin(id*8.76+cos(0.37*id))
                let x=id*0.00064+r*0.00045
                let col=rgb(0x392624)*(0.88+0.25*sin(x*374)+0.1*r)
                let root=fringe(x,0.34+0.18*r)+south*0.0009
                let mid=fringe(x,0.04)+south*(0.00051+0.00032*r)
                let end=fringe(x-0.003+0.0028*r,-0.013-0.046*r)+south*0.00031
                rod(root,mid,0.00016,0.00017,col,21,3)
                rod(mid,end,0.00017,0.000018,col,21,3)
            }
        }
        if female { oval(origin+V(0,0.048,-0.198),V(0.057,0.054,0.066),rgb(0x251b14),21,16) }
        if hat {sedgeHat(close,nod,origin)}
    }
    // The crown, bound edge and underside share a single profile. Coordinates
    // follow the straw around the head, even as the wearer turns.
    private func sedgeHat(_ detail:Bool,_ nod:simd_float3x3,_ origin:V) {
        let straw=rgb(0xb2925f)
        let edge=rgb(0x997341)
        let inner=rgb(0xba9d6c)
        let n=detail ? 72:24
        let rows:[(Float,Float,V)]=[
            (0.022,0.946,edge),(0.033,0.941,straw),(0.051,0.932,straw),
            (0.109,0.896,straw),(0.178,0.853,straw),(0.241,0.817,straw),
            (0.251,0.812,straw),(0.253,0.812,edge),(0.255,0.811,straw),
            (0.270,0.803,straw),(0.274,0.803,edge),(0.276,0.800,edge),
            (0.274,0.796,edge),(0.270,0.796,inner),(0.239,0.809,inner),
            (0.175,0.844,inner),(0.106,0.887,inner*0.85),(0.028,0.929,inner*0.72)]
        func local(_ p:V)->V {origin+nod*(p-origin)}
        let k=start
        for (i,(r,y,col)) in rows.enumerated() {
            let prev=rows[max(i-1,0)],next=rows[min(i+1,rows.count-1)]
            let slope=next.0-prev.0,radial=prev.1-next.1
            let factor=r/0.276
            for j in 0...n {
                let angle=tau*Float(j)/Float(n)
                let d=dir(angle)
                let ripple=0.004*sin(2*angle+0.18)+0.0015*cos(5*angle)+0.002*sin(3*angle+0.45)
                let lift:Float=0.012*d.z+0.004*d.x+ripple*factor
                let h=y+lift*factor
                let p=local(V(d.x*r,h,d.z*r*1.025-0.012))
                let normal=normalize(d*(radial-lift*slope/0.276)+up*slope)
                let shade=0.988+0.029*sin(angle*17.0+factor)+0.014*cos(angle*9.0)
                add(p,nod*normal,col*shade,37,Float(j)/Float(n),r)
                if i>0 && j>0 {
                    let a=k+UInt32(i*(n+1)+j),s=UInt32(n+1)
                    face(a-s-1,a-s,a,a-1)
                }
            }
        }
        let apex=local(V(0,0.946,-0.012))
        rod(apex-up*0.011,apex+up*0.003,0.035,0.019,edge,7,detail ? 28:12)
        // Tie both ends under the chin, leaving the mouth and cup clear.
        let cord=rgb(0x795838)
        let knot=local(V(0,0.588,0.079))
        for s:Float in [-1,1] {
            let tie=[V(s*0.112,0.892,0.039),V(s*0.089,0.741,0.047),
                     V(s*0.064,0.653,0.053),V(s*0.047,0.618,0.061),
                     V(s*0.028,0.599,0.071),V(0,0.588,0.079)].map(local)
            for (p,q) in zip(tie,tie.dropFirst()) {rod(p,q,0.0026,0.0026,cord,7,5)}
            if detail {
                rod(knot,local(V(s*0.013,0.562,0.097)),0.0022,0.0018,cord,7,5)
            }
        }
        if detail {oval(knot,V(0.006,0.005,0.006),cord,7,7)}
    }
    func mammal(_ type:String,_ size:Float,_ gait:Float,_ pace:Float,_ eat:Float,_ t:Float,_ detail:Bool,_ waterHeight:Float?=nil,paved:Bool=false) {
        let cat=type=="cat",hare=type=="hare",fox=type=="fox"
        let surface=Surface.get(type+(detail ? "Near":"Far")), k=start
        let h:Float=cat ? 0.344:hare ? 0.347:0.422
        let head=V(0,h+(cat ? 0.146:0.177),hare ? 0.245:0.352)
        let drive=sat(pace), bob=0.012*drive*sin(gait*2)
        let feeding=eat*(1-drive)
        let tilt=simd_float3x3(simd_quatf(angle:feeding*0.51+0.04*sin(t*3),axis:east))
        let shift=V(0,bob+0.008*sin(t*3)-feeding*(head.y-0.194),feeding*0.117)
        var newHead=head+shift
        if let height=waterHeight {
            // Keep the lower lip just above the water. The nose remains clear.
            let lip=tilt*V(0,-0.095,cat ? 0.111:0.195)
            let target=(height+0.006+0.003*sin(24*t))/size-lip.y
            newHead.y+=(target-newHead.y)*feeding
            newHead.z+=((cat ? 0.55:0.62)-lip.z-newHead.z)*feeding
        }
        let foot=[(1 as Float,1 as Float),(-1,1),(1,-1),(-1,-1)].map { s,f -> V in
            let phase=gait+(s<0 ? .pi:0)+(f<0 ? (cat ? 2.54:3.02):0)
            let z=(cos(phase)<0 ? asin(sin(phase))*0.105:sin(phase)*0.165)*drive
            let q=base+rotate(V(s*0.084,0,f*0.236+z)*size)
            let height=(Paving.height(P(q.x,q.z),paved)-base.y)/size
            return V(0,height+max(0,cos(phase))*0.092*drive,z)
        }
        for a in surface.vertices {
            let p=a.p.xyz
            let front=p.z>0, side=p.x<0 ? 1:0
            let leg=foot[side+(front ? 0:2)]
            let limb=smooth(h+0.038,h-0.222,p.y)*smooth(0.04,0.15,abs(p.z))
            let neck=smooth(0.186,0.34,p.z)*smooth(h-0.092,h+0.063,p.y)
            var body=p+leg*limb
            body.y+=bob*(1-limb)
            body.z+=(front ? -0.055:0.063)*leg.y*10*limb*(1-limb)
            body.x+=0.01*sin(gait+p.z*5)*drive*(1-limb)
            let q=body+(newHead+tilt*(p-head)-body)*neck
            let normal=normalize(a.n.xyz+(tilt*a.n.xyz-a.n.xyz)*neck)
            add(q*size,normal,a.c.xyz,15)
        }
        for index in surface.indices { i.append(index+k) }
        if detail {
            var rng=RNG(seed:233)
            for j in stride(from:Int(k),to:Int(k)+surface.vertices.count,by:2) {
                let a=v[j], n=a.n.xyz
                let p=a.p.xyz, r=0.00082*size
                let tangent=normalize(cross(n,abs(n.x)>0.95 ? up:east))
                let length=rng.r(0.004,0.012)*size
                let flow=forward*(-0.7)-up*0.33
                let tip=p+(n*0.63+flow-n*dot(n,flow))*length
                let b=start
                v.append(Vertex(p:F(p-tangent*r,0),n:a.n,c:a.c))
                v.append(Vertex(p:F(p+tangent*r,0),n:a.n,c:a.c))
                v.append(Vertex(p:F(tip,0),n:a.n,c:F(a.c.xyz*1.1,1)))
                i += [b,b+1,b+2]
            }
        }
        func mark(_ v:V)->V { (newHead+tilt*v)*size }
        let iris=cat ? rgb(0x8c9b57):rgb(0x583119),dark=rgb(0x1c1411)
        let muzzle:Float=cat || hare ? 0.121:fox ? 0.238:0.205
        for s:Float in [-1,1] {
            let eye=V(s*0.047,0.001,0.096)
            oval(mark(eye),V(0.019,0.014,0.017)*size,dark,22,14)
            oval(mark(eye+V(s*0.003,0,0.009)),V(0.012,0.012,0.011)*size,iris,22,14)
            oval(mark(eye+V(s*0.003,0,0.018)),V(cat ? 0.003:0.009,0.011,0.005)*size,dark,22,12)
            oval(mark(eye+V(-0.002,0.005,0.022)),V(repeating:0.0018*size),rgb(0xeee6d5),6,8)
            for l in -2...2 {
                let q=V(s*0.05,-0.068+Float(l)*0.003,muzzle-0.014)
                rod(mark(q),mark(q+V(s*(cat ? 0.097:0.064),0.013*Float(l),0.016)),0.00085*size,0.00012*size,rgb(0xdccab7),0,3)
            }
            let mouth=V(0,-0.095,muzzle-0.01)
            rod(mark(mouth),mark(V(0.052*s,-0.084,muzzle-0.066)),0.0027*size,0.0012*size,dark,0,5)
        }
        oval(mark(V(0,-0.058,muzzle)),V(0.025,0.015,0.014)*size*(cat ? 0.72:1),cat ? rgb(0xbc7369):dark,22,14)
        if waterHeight != nil && feeding>0.97 {
            let tip=mark(V(0,-0.095,cat ? 0.111:0.195))
            oval(tip+V(0,-0.004,0.004),V(0.006,0.004,0.006),rgb(0xb5685b),15,7)
        }
        var rings=[(V,Float,Float)]()
        for i in 0...18 {
            let u=Float(i)/18
            let q:V
            if cat {q=V(0.075*sin(t*2+u*4)*u,h+0.53*u,-0.285-0.224*sin(u*2.6))}
            else if fox {q=V(0.11*sin(t*2)*u,h-u*0.24,-0.31-u*0.54)}
            else if hare {q=V(0,h+0.054*u,-0.281-u*0.155)}
            else { q=V(0.07*sin(t*3)*u,h+0.151*(1-cos(u*5.5)),-0.284-0.172*sin(u*5.5)) }
            let r:Float=(cat ? 0.032:fox ? 0.084:0.058)*size*(1-smooth(0.76,1.04,u))
            rings.append((q*size,r,r))
        }
        sweep(rings,hare ? rgb(0xe8e0ce):cat ? rgb(0x695a47):rgb(0xb46327),15,12,0.001)
    }
}

extension Mesh {
    func markings(_ first:Int,_ genes:Inheritance?,_ fur:Bool,_ fox:Bool=false) {
        guard let g=genes else {return}
        let tone=0.65+0.61*g[0],spot=0.21+g[1]*0.47
        let size=0.93+0.14*g[2],ear=(g[3]-0.5)*0.32
        let scale=26+g[4]*27
        for j in first..<v.count {
            let d=v[j].p.xyz-base
            var q=V(dot(d,right),d.y,dot(d,forward))
            if fur && q.z>0.08 {
                q.y+=ear*max(0,q.y-0.41)*smooth(0.09,0.24,q.z)
            }
            v[j].p=F(base+rotate(q*size),v[j].p.w)
            if v[j].n.w==22 || v[j].n.w==12 {continue}
            let patch=sin(q.z*scale+q.y*11)*cos(q.x*scale+q.y*19)
            let factor=tone*(1-0.36*smooth(spot,spot+0.18,patch))
            var c=v[j].c.xyz*factor
            if fox {
                let bib=(1-smooth(0.13,0.34,q.y))*smooth(0.1,0.28,q.z)
                c=c*V(0.74,0.89,1.14)+V(repeating:0.105)*bib
            }
            v[j].c=F(c,v[j].c.w)
        }
    }
}
