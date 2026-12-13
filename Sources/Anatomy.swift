import Foundation
import simd

struct Surface {
    let vertices:[Vertex], indices:[UInt32]
    private static var cache=[String:Surface]()
    static func get(_ name:String)->Surface {
        if let mesh=cache[name] { return mesh }
        let file=Bundle.main.url(forResource:name,withExtension:"mesh",subdirectory:"Assets")!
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
        asset(name+lod,origin,nod);asset(name+"Hair"+lod,origin,nod)
        for s:Float in [-1,1] {
            let p=origin+nod*V((female ? 0.0315:0.0317)*s,-0.0008,0.003)
            oval(p,V(0.0146,0.0144,0.0144),rgb(0xe0d4c7),22,18)
            let gaze=nod*(turn.engaged ? V(turn.gaze.x,turn.gaze.y,0):V(0.00091*sin(t*1.43),0.0008*sin(t*2.25),0))
            oval(p+gaze+nod*south*0.0134,V(0.0057,0.0057,0.0014),rgb(0x42271b),22,14)
            oval(p+gaze+nod*south*0.0144,V(0.0027,0.0027,0.0008),rgb(0x150f0c),22,10)
            if close {
                oval(p+gaze+nod*V(-0.0018,0.0021,0.0151),V(repeating:0.00073),rgb(0xddddcc),6,8)
            }
        }
        if close {
            // Softly tapered locks lie against the scalp, with a small independent sway.
            for j in -64...64 {
                let x=Float(j)*0.00091
                let y=0.057-0.017*pow(x/0.061,2)+0.002*cos(x*96)
                let z=(female ? 0.016:0.018)-6.2*x*x
                let u=Float(j)*4.48+sin(Float(j)*3.27)*2
                let a=origin+nod*V(x,y+0.017,z-0.002)
                let b=origin+nod*V(x+0.004,y,z+0.003)
                let c=origin+nod*V(x+0.006*sin(x*79)+0.001*sin(t*2+u),y-0.003-0.003*cos(u),z+0.004)
                let col=rgb(0x281e1a)*(1+0.2*cos(u))
                rod(a,b,0.00081,0.00066,col,21,5)
                rod(b,c,0.00066,0.00004,col,21,5)
            }
        }
        if female { oval(origin+V(0,0.048,-0.198),V(0.057,0.054,0.066),rgb(0x251b14),21,16) }
        if hat {
            let straw=rgb(0xc99b53)
            let center=up*0.805
            rod(center,center+up*0.145,0.287,0.047,straw,9,40)
            rod(center-up*0.009,center,0.287,0.287,rgb(0x956531),9,40)
            for j in 1...16 {
                let r=0.287-Float(j)*0.014
                let o=center+up*(Float(j)*0.00845)
                rod(o,o+up*0.002,r,r,straw*0.83,9,32)
            }
            for s:Float in [-1,1] {
                rod(V(s*0.116,0.806,0.051),V(s*0.025,0.609,0.112),0.0028,0.0028,bark)
            }
        }
    }
    func mammal(_ type:String,_ size:Float,_ gait:Float,_ pace:Float,_ eat:Float,_ t:Float,_ detail:Bool) {
        let cat=type=="cat",hare=type=="hare",fox=type=="fox"
        let surface=Surface.get(type+(detail ? "Near":"Far")), k=start
        let h:Float=cat ? 0.344:hare ? 0.347:0.422
        let head=V(0,h+(cat ? 0.146:0.177),hare ? 0.245:0.352)
        let drive=sat(pace), bob=0.012*drive*sin(gait*2)
        let feeding=eat*(1-drive)
        let tilt=simd_float3x3(simd_quatf(angle:feeding*0.51+0.04*sin(t*3),axis:east))
        let shift=V(0,bob+0.008*sin(t*3)-feeding*(head.y-0.194),feeding*0.117)
        let newHead=head+shift
        let foot=[(1 as Float,1 as Float),(-1,1),(1,-1),(-1,-1)].map { s,f -> V in
            let phase=gait+(s<0 ? .pi:0)+(f<0 ? (cat ? 2.54:3.02):0)
            let z=(cos(phase)<0 ? asin(sin(phase))*0.105:sin(phase)*0.165)*drive
            let q=base+rotate(V(s*0.084,0,f*0.236+z)*size)
            let height=(floorY(P(q.x,q.z))-base.y)/size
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
