import Foundation
import simd

struct Surface {
    let vertices:[Vertex], indices:[UInt32]
    let hairGuides:Int
    let modelled:[Vertex]?

    // Before repacking for the strand shader, only the chignon starts
    // above 0.399 on U (guides) or V (solid coils). The bob lining and
    // loose hair around the nape extend all the way to 0.363.
    static func coil(_ vertex:Vertex)->Bool {
        vertex.c.w>0.38 || vertex.p.w>0.38
    }

    // Keep the neutral coordinates intact for lip adhesion, lashes, skin
    // pigment and growth. Load a second set only for the sculpted surfaces.
    // Each row stores index, xyz micrometres and a signed unit normal.
    private static func relief(_ name:String,_ rest:[Vertex])->[Vertex]? {
        guard name=="male" || name=="female" || name=="maleLow" || name=="femaleLow"
              || name=="maleLids" || name=="femaleLids",
              let file=satoyamaBundle.url(forResource:name,withExtension:"form",subdirectory:"Assets"),
              let data=try? Data(contentsOf:file),data.count>=4,(data.count-4)%14==0 else {return nil}
        return data.withUnsafeBytes { raw in
            let words=raw.bindMemory(to:Int16.self)
            guard Int(words[0])==rest.count,Int(words[1])==(words.count-2)/7 else {return nil}
            var posed=rest
            for i in stride(from:2,to:words.count,by:7) {
                let j=Int(words[i])
                guard rest.indices.contains(j) else {return nil}
                let d=V(Float(words[i+1]),Float(words[i+2]),Float(words[i+3]))
                let n=V(Float(words[i+4]),Float(words[i+5]),Float(words[i+6]))
                posed[j].p+=F(d*0.000001,0)
                if length_squared(n)>0 {posed[j].n=F(normalize(n),rest[j].n.w)}
            }
            if let url=satoyamaBundle.url(forResource:name,withExtension:"shade",subdirectory:"Assets"),
               let samples=try? Data(contentsOf:url),samples.count==2*posed.count {
                // Irradiance lost to nearby folds. Light returned through
                // a thin ear stays warmer than the shadow in the bowl.
                for j in posed.indices {
                    let blocked=Float(samples[j*2])/255
                    let thin=Float(samples[j*2+1])/255
                    let shade=V(repeating:1)-blocked*V(0.287,0.352,0.38)
                    let tint=thin*V(0.042,-0.025,-0.039)*(1-blocked)
                    posed[j].c*=F(shade+tint,1)
                }
            }
            return posed
        }
    }
    private static let surfaceLock=NSLock()
    private static var cache=[String:Surface]()
    static func get(_ name:String)->Surface {
        surfaceLock.lock();defer {surfaceLock.unlock()}
        if let mesh=cache[name] { return mesh }
        let file=satoyamaBundle.url(forResource:name,withExtension:"mesh",subdirectory:"Assets")!
        let data=try! Data(contentsOf:file)
        let count=data.withUnsafeBytes{Int($0.loadUnaligned(as:UInt32.self))}
        let end=8+count*48
        var vertices=data[8..<end].withUnsafeBytes { bytes in
            (0..<count).map{bytes.loadUnaligned(fromByteOffset:$0*48,as:Vertex.self)}
        }
        let indices=data[end...].withUnsafeBytes{Array($0.bindMemory(to:UInt32.self))}
        // The decimator can leave opposite area vectors on a collapsed
        // edge. Never normalize a subnormal there, including on old assets.
        for j in vertices.indices where !(length_squared(vertices[j].n.xyz)>1e-10) {
            var ns=V.zero
            for t in stride(from:0,to:indices.count,by:3) {
                let a=Int(indices[t]),b=Int(indices[t+1]),c=Int(indices[t+2])
                if a==j || b==j || c==j {
                    ns+=vertices[a].n.xyz+vertices[b].n.xyz+vertices[c].n.xyz
                }
            }
            vertices[j].n=F(length_squared(ns)>1e-10 ? normalize(ns):up,vertices[j].n.w)
        }
        // Accept only complete 7-station ribbons at the very end.
        // Previous assets (and any other topology) retain all their faces.
        var guides=0
        if name.hasSuffix("Comb") || name.hasSuffix("Spring") || name.hasSuffix("Down") {
            func guide(_ v:Vertex)->Bool {v.c.w > -0.125 && v.c.w < -0.075}
            if let root=vertices.firstIndex(where:guide) {
                let n=(vertices.count-root)/14
                let faces=n*36
                if n>0,root+14*n==vertices.count,indices.count>=faces,
                   vertices[root...].allSatisfy(guide),
                   indices.dropLast(faces).allSatisfy({$0<root}),
                   indices.suffix(faces).allSatisfy({$0>=root && $0<vertices.count}) {guides=n}
            }
        }
        let result=Surface(vertices:vertices,indices:indices,hairGuides:guides,modelled:relief(name,vertices))
        cache[name]=result
        return result
    }
}
extension SIMD4 where Scalar==Float {
    var xyz:V {V(x,y,z)}
}
extension Mesh {
    // Append the topology in a single copy. Offsets refer to a local
    // vertex span, regardless of previous actors or the reflected part.
    private func faces(_ indices:ArraySlice<UInt32>,_ offset:UInt32,_ mirrored:Bool=false) {
        let first=i.count
        i.append(contentsOf:indices)
        guard offset>0 || mirrored else {return}
        i.withUnsafeMutableBufferPointer { triangles in
            if mirrored {
                for j in stride(from:first,to:triangles.count,by:3) {
                    let middle=triangles[j+1]
                    triangles[j]+=offset
                    triangles[j+1]=triangles[j+2]+offset
                    triangles[j+2]=middle+offset
                }
            } else {
                for j in first..<triangles.count {triangles[j]+=offset}
            }
        }
    }
    func asset(_ name:String,_ origin:V,_ basis:simd_float3x3=matrix_identity_float3x3,_ scale:Float=1){
        let surface=Surface.get(name), k=start
        v.append(contentsOf:surface.modelled ?? surface.vertices)
        v.withUnsafeMutableBufferPointer { points in
            for j in Int(k)..<points.count {
                let a=points[j]
                points[j]=Vertex(p:F(base+rotate(origin+basis*a.p.xyz*scale),0),
                                 n:F(rotate(basis*a.n.xyz),a.n.w),c:F(a.c.xyz,1))
            }
        }
        faces(surface.indices[...],k)
    }
    func portrait(_ female:Bool,_ close:Bool,_ t:Float,_ hat:Bool,_ youth:Float,_ turn:ConversationPose,_ eyes:EyeMotion,_ mirror:Bool,_ part:String,_ traits:Inheritance?,_ age:Int,_ firstCoat:Float)->(Kasa.Mount?,Int) {
        let name=female ? "female":"male"
        let origin=V(0,0.72,0.087)
        let nod=simd_float3x3(simd_quatf(angle:eyes.restYaw,axis:up))
        let lod=close ? "":"Low"
        let headStart=v.count
        if close {express(name,origin,nod,turn,t,eyes,age)}
        else {asset(name+lod,origin,nod)}
        let hair=Surface.get(name+part+lod)
        let offset=start
        let axis=V(0,0.007,female ? -0.074:-0.084)
        let reflection=V(mirror ? -1:1,1,1)
        v.append(contentsOf:hair.vertices)
        v.withUnsafeMutableBufferPointer { points in
            for j in Int(offset)..<points.count {
                let x=points[j]
                var p=x.p.xyz
                if firstCoat>0 {
                    // Shorten the loft, keeping each root where it emerges
                    // and keeping both silhouettes on the same scalp.
                    let h=x.n.w-38
                    if h>0 {p-=normalize(p-axis)*(firstCoat*0.45*h)}
                }
                // The coil uses the high V island. Its fine guides have
                // their own high U island and move with the same knot.
                if youth>0 && Surface.coil(x) {
                    let anchor=V(-0.006,0.036,-0.173)
                    p+=(anchor-p)*(0.46*youth)
                }
                points[j]=Vertex(p:F(base+rotate(origin+nod*(p*reflection)),x.p.w),
                                 n:F(rotate(nod*(x.n.xyz*reflection)),38),c:x.c)
            }
        }
        let strokes=fineRoots && close && strands ? hair.hairGuides:0
        let finish=hair.indices.count-36*strokes
        faces(hair.indices.prefix(finish),offset,mirror)
        let corneas=v.count
        for s:Float in [-1,1] {
            let p=origin+nod*V((female ? 0.0315:0.0317)*s,0.00015,(female ? 0.00119:0.00219)-eyes.retraction)
            let gaze=eyes.fixation(s)
            // Use the family's existing pigment and facial traits. Both
            // eyes retain the same brown, with individual crypt patterns.
            // One UV chart is 16 units; the iris reaches less than four.
            let tint=Int((31*sat(traits?[3] ?? 0.5)).rounded())
            let pattern=Int((3*sat(traits?[1] ?? 0.5)).rounded())
            let band=16*Float(tint*8+pattern+(s>0 ? 4:0))
            let stretch=close ? Eyelid.span(female):1
            var margin=[P]()
            if close {
                let line=female ? LacrimalRim.female:LacrimalRim.male
                margin=line.profile(self,headStart,p,s,rotate(nod*east),rotate(nod*up),rotate(nod*south),female,eyes)
            }
            let rings=close ? Eyelid.rings:6,segments=close ? Eyelid.sectors:16
            let start=v.count
            for ring in 0...rings {
                let theta=Float(ring)*1.49/Float(rings)
                for sector in 0..<segments {
                    let angle=tau*Float(sector)/Float(segments)
                    let offset=P(cos(angle),sin(angle))*sin(theta)
                    let iris=(P(offset.x*stretch,offset.y)*0.014-gaze)/0.00555
                    let lens=1-smooth(0.2,1.16,length(iris))
                    let coord=V(offset.x*0.0142,offset.y*0.0139,0.0141*cos(theta)+lens*0.00032)
                    let normal=normalize(V(offset.x/stretch+iris.x*lens*0.09,offset.y+iris.y*lens*0.09,cos(theta)))
                    let mm=P(coord.x*s,coord.y)*1000
                    let gap=close ? LacrimalRim.clearance(mm,margin):Eyelid.gap(mm,female,eyes.lids)
                    // Store the two lid clearances in the lengths of the
                    // normal and gaze axis. Both undergo rigid rotations.
                    #if DETAIL_STUDY
                    unscaledRims?.append(gap)
                    #endif
                    let axis=rotate(nod*south)*(1+gap.x/32)
                    add(p+nod*(coord*V(stretch,1,1)),nod*normal*(1+gap.y/32),axis,30,iris.x+band,iris.y)
                    if ring>0 {
                        let a=UInt32(start+(ring-1)*segments+sector),b=UInt32(start+(ring-1)*segments+(sector+1)%segments)
                        face(a,a+UInt32(segments),b+UInt32(segments),b)
                    }
                }
            }
        }
        if close {
            // Keep a continuous, non-reflecting space behind the lip rows
            // all the way to the corners, even in the wide I shape.
            let line:Float=female ? -0.0687:-0.0767
            let o=origin+nod*V(0,line-0.002-turn.jaw*0.005,-0.029)
            oval(o,V(0.036,0.019,0.019),rgb(0x4a1820),143,32)
        }
        guard hat else {return (nil,corneas)}
        let shell=v.count
        let cord=sedgeHat(close,nod,origin)
        return (Kasa.Mount(shell:shell,knot:cord),corneas)
    }
    // Keep the shaded iris circular in the tangent plane of the
    // fitted socket. The height of a child's face and the family eye
    // spacing are different scales. Neither measures a cornea.
    func locateIrises(_ start:Int,_ near:Bool,_ motion:EyeMotion,_ age:Int) {
        let ring=near ? Eyelid.vertices:7*16
        let years=Float(min(96,max(0,age)))
        let radius=Eyelid.pigmentRadius(years)
        v.withUnsafeMutableBufferPointer { points in
            for j in [start,start+ring] {
                let move=motion.fixation(j==start ? -1:1)*(radius/0.00555)
                let pole=points[j].p.xyz
                let axis=normalize(points[j].c.xyz)
                let side=normalize(cross(up,axis))
                let vertical=cross(axis,side)
                let sheet=P(16*(points[j].p.w/16).rounded(),years*16)
                for k in j..<(j+ring) {
                    let d=points[k].p.xyz-pole
                    let uv=(P(dot(side,d),dot(vertical,d))-move)/radius
                    let tile=uv+sheet
                    points[k].p.w=tile.x
                    points[k].c.w=tile.y
                }
            }
        }
    }
    // The crown, bound edge and underside share a single profile. Coordinates
    // follow the straw around the head, even as the wearer turns.
    private func sedgeHat(_ detail:Bool,_ nod:simd_float3x3,_ origin:V)->Int? {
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
                let lift=Kasa.lift(angle,d,factor)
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
        let knot=local(Kasa.chin)
        if detail && instanced {
            // This marker goes through the same lean and jaw morph as
            // the skin. Both braided ends meet it after posing.
            let marker=v.count
            add(knot,nod*south,cord,7)
            return marker
        }
        for s:Float in [-1,1] {
            let tie=[V(s*0.112,0.880,0.039),V(s*0.089,0.741,0.047),
                     V(s*0.064,0.653,0.053),V(s*0.047,0.618,0.061),
                     V(s*0.028,0.599,0.071),V(0,0.588,0.079)].map(local)
            for (p,q) in zip(tie,tie.dropFirst()) {rod(p,q,0.0026,0.0026,cord,7,5)}
            if detail {
                rod(knot,local(V(s*0.013,0.562,0.097)),0.0022,0.0018,cord,7,5)
            }
        }
        if detail {oval(knot,V(0.006,0.005,0.006),cord,7,7)}
        return nil
    }
    func mammal(_ type:String,_ bodySize:Float,_ gait:Float,_ pace:Float,_ eat:Float,_ t:Float,_ detail:Bool,_ waterHeight:Float?=nil,lap:Float=0,lapPhase:Float?=nil,paved:Bool=false, daylight:Float=1, identity:Int=0, genes:Inheritance?=nil) {
        let assetName = type + (detail ? "Near" : "Far")
        let surface=Surface.get(assetName)
        if let rig = QuadRig.get(assetName),rig.skin.count==surface.vertices.count {
            mammalRigged(type, rig, surface, bodySize, gait, pace, eat, t, detail,
                         waterHeight, lap: lap, lapPhase:lapPhase, paved: paved, daylight: daylight, identity: identity, genes: genes)
            return
        }
        let cat=type=="cat",hare=type=="hare",fox=type=="fox"
        let k=start
        let h:Float=cat ? 0.344:hare ? 0.347:0.422
        let head=V(0,h+(cat ? 0.146:0.177),hare ? 0.306:0.352)
        let pet = cat || type=="dog"
        let mantle = WoodlandCoat(fox:fox,genes:genes)
        let coat = CompanionCoat(cat:cat,genes:genes)
        let size = bodySize*coat.size
        let skull=CompanionSkull(cat,pet ? bodySize:1)
        let phase = Float(identity & 127)*0.9314
        let drive=sat(pace), bob=0.012*drive*sin(gait*2)
        let feeding=eat*(1-drive)
        let interest:Float = pet ? (1-feeding)*(1-drive*0.7)*0.079*sin(t*1.426+phase) : 0
        let lift:Float = 0.19*skull.young*smooth(0.072,0.130,waterHeight ?? 0)
        let pitch = simd_quatf(angle:feeding*(0.51+lift)+0.04*sin(t*3+phase),axis:east)
        let tilt=simd_float3x3(simd_quatf(angle:interest,axis:up)*pitch)
        let shift=V(0,bob+0.008*sin(t*3)-feeding*(head.y-0.194),feeding*0.117)
        var newHead=head+shift
        let muzzle:Float = cat ? 0.55:0.62
        let lowerLip=skull.lowerLip
        let back = feeding*max(0,0.101-(muzzle-0.396)*bodySize)
        if let height=waterHeight {
            // Keep the lower lip just above the water. The nose remains clear.
            // The reserved slot is in world metres. Correct the IK before
            // scaling, so a small offspring reaches the same surface.
            let lip=tilt*lowerLip
            let clearance:Float=cat ? 0.016 : 0.018
            let target=(height+clearance+0.002*sin(24*t))/size-lip.y
            newHead.y+=(target-newHead.y)*feeding
            newHead.z+=(muzzle/coat.size-lip.z-newHead.z)*feeding
        }
        let foot=[(1 as Float,1 as Float),(-1,1),(1,-1),(-1,-1)].map { s,f -> V in
            let phase=hare ? gait*1.6+(f<0 ? 2.84:0)+0.105*s:gait+(s<0 ? .pi:0)+(f<0 ? (cat ? 2.54:3.02):0)
            let z=(cos(phase)<0 ? asin(sin(phase))*0.105:sin(phase)*0.165)*drive
            let x:Float=hare ? (f>0 ? 0.07:0.103):(cat || fox ? 0.073:0.087)
            let pad:Float=hare ? (f>0 ? 0.222 : -0.138):fox ? (f>0 ? 0.233 : -0.236):(f>0 ? 0.258 : -0.247)
            let q=base+rotate(V(s*x,0,pad+z)*size)
            let height=(Paving.height(P(q.x,q.z),paved,paving)-base.y)/size
            return V(0,height+max(0,cos(phase))*0.092*drive,z)
        }
        if detail {
            let pads=foot.enumerated().map { j,d -> V in
                let x:Float=(hare ? (j<2 ? 0.07:0.103):(cat || fox ? 0.073:0.087))*(j%2==0 ? 1:-1)
                let z:Float=hare ? (j<2 ? 0.222 : -0.138):fox ? (j<2 ? 0.233 : -0.236):(j<2 ? 0.258 : -0.247)
                return base+rotate((V(x,0,z)+d)*size)
            }
            footprints.append(Footprint(center:base,direction:forward,size:size,paws:pads,owner:identity))
        }
        for a in surface.vertices {
            var p=a.p.xyz
            if pet && p.y>head.y+0.065 && p.z>0.246 {
                let ear=pow(smooth(0.062,0.201,p.y-head.y),2)*smooth(0.041,0.086,abs(p.x))
                let flick=0.015*pow(max(0,sin(t*2.52+phase+(p.x>0 ? 0:1.4))),24)
                p.y+=ear*0.105*coat.ear
                p.z+=ear*((cat ? 0.002 : 0.021)-flick)
                p.x+=ear*(p.x>0 ? 1:-1)*(0.041*coat.ear+flick)
            }
            if !pet && p.y>head.y+0.05 {
                let ear=smooth(0.049,0.2,p.y-head.y)
                let s:Float=p.x>0 ? 1:-1
                let flick=0.042*pow(max(0,sin(t*2.78+phase+s*1.9)),19)
                p.x+=s*ear*flick
                p.z-=ear*(flick+drive*(hare ? 0.091:0.034))
                p.y-=ear*(flick+drive*0.061)
            }
            let front=p.z>0, side=p.x<0 ? 1:0
            let leg=foot[side+(front ? 0:2)]
            let limb=smooth(h+0.038,h-0.222,p.y)*(hare ? 1:smooth(0.04,0.15,abs(p.z)))
            let hinge=smooth(hare ? 0.12:0.186,hare ? 0.277:0.34,p.z)*smooth(h-0.092,h+0.063,p.y)
            // The shoulders bend a little on a deep reach. Spread the strain
            // across the length of the neck, not just the last rows of skin.
            let arch:Float=pet ? smooth(0.076,0.345,p.z)*smooth(h-0.182,h+0.058,p.y) : hinge
            let neck=hinge+(arch-hinge)*feeding*0.66
            var body=p+leg*limb
            body.y+=bob*(1-limb)
            body.z+=(front ? -0.055:0.063)*leg.y*10*limb*(1-limb)
            body.x+=0.01*sin(gait+p.z*5)*drive*(1-limb)
            let local=pet ? skull.local(p-head):p-head
            var q=body+(newHead+tilt*local-body)*neck
            if pet, let height=waterHeight, back>0 {
                // Keep the brisket behind the rim when a small animal reaches
                // upwards from a lower spot on the path.
                let chest=smooth(0.093,0.32,p.z)*smooth(0.455,0.394,p.z)
                q.z-=back*chest*smooth(height+0.043,height+0.013,q.y*size)/size
            }
            let normal=normalize(a.n.xyz+(tilt*a.n.xyz-a.n.xyz)*neck)
            if pet {
                // Material fraction carries the third bind-space coordinate.
                // It remains continuous during a head turn and between LODs.
                let rest=a.p.xyz-head
                let z=rest.z+min(0,rest.z+0.061)*(coat.length-1)
                add(q*size,normal,coat.color(a.c.xyz,rest),(cat ? 40 : 39)+0.5*z,rest.x,rest.y)
            } else {
                let rest=a.p.xyz-head
                add(q*size,normal,mantle.color(a.c.xyz,rest),(fox ? 51:52)+0.5*rest.z,rest.x,rest.y)
            }
        }
        let skin=i.count
        for index in surface.indices { i.append(index+k) }
        if detail && strands {
            pelt(skin,type,size)
        } else if detail {
            var rng=RNG(seed:233)
            for j in stride(from:Int(k),to:Int(k)+surface.vertices.count,by:2) {
                let a=v[j], n=a.n.xyz
                let p=a.p.xyz
                let rest=surface.vertices[(j-Int(k))].p.xyz-head
                let cheek=pet ? smooth(-0.079,0.042,rest.z) : 0
                let skirt=pet ? smooth(-0.08,-0.19,rest.y)*smooth(-0.32,-0.15,rest.z) : 0
                let density=1-0.71*cheek+0.51*skirt
                if pet && cheek>0.78 && abs(rest.y)<0.041 && abs(rest.x)<0.075 {continue}
                let r=0.00077*size*min(1,density+0.18)
                let length=rng.r(0.004,0.012)*size*density
                var flow=forward*(-0.7)-up*(0.33+skirt)
                if pet {
                    flow += (right*(rest.x*8)+up*(rest.y*12+0.57))*cheek
                    flow += right*rng.r(-0.21,0.21)
                }
                let out=flow-n*dot(n,flow)
                var tangent=cross(n,out)
                if length_squared(tangent)<0.0001 {tangent=cross(n,abs(n.x)>0.95 ? up:east)}
                let width=normalize(tangent)*r
                let tip=p+(n*0.49+out)*length
                let b=start
                v.append(Vertex(p:F(p-width,a.p.w),n:a.n,c:a.c))
                v.append(Vertex(p:F(p+width,a.p.w),n:a.n,c:a.c))
                v.append(Vertex(p:F(tip,a.p.w),n:a.n,c:F(a.c.xyz*1.12,a.c.w)))
                i.append(b);i.append(b+1);i.append(b+2)
            }
        }
        func mark(_ v:V)->V { (newHead+tilt*v)*size }
        if pet {
            companionFace(cat:cat, skull:skull, head:newHead, tilt:tilt, size:size, t:t+phase,
                          light:sat(daylight), feeding:feeding, detail:detail,coat:coat)
        } else {
            cornea(type,skull,newHead,tilt,size,t+phase,daylight,feeding,detail,mantle:mantle)
            wildMuzzle(hare,newHead,tilt,skull,size,t+phase,detail)
        }
        if pet {
            if let height=waterHeight, feeding>0.86 {
                lapWater(cat,bodySize,mark(lowerLip),height,feeding,lap,lapPhase,detail)
            }
            let first=i.count
            companionTail(cat,coat,size,h,t+phase,detail,drive,gait)
            if detail {pelt(first,type,size,true)}
            return
        }
        var rings=[(V,Float,Float)]()
        let rows=detail ? 41:14,around=detail ? 20:10
        for j in 0...rows {
            let u=Float(j)/Float(rows)
            let q:V
            if fox {
                q=V((0.115+drive*0.068)*sin(t*1.74+u*0.8)*u,
                    h-u*0.493+u*u*0.136+0.225*drive*u, -0.289-u*0.664)
            } else {q=V(0,h-0.086+0.071*u,-0.343-u*0.119)}
            let width:Float=fox ? 0.038+0.046*sin(u*2.94):0.049
            let r=width*size*(1-0.985*smooth(fox ? 0.58:0.52,1,u))
            rings.append((q*size,r,r))
        }
        let first=i.count,root=v.count
        sweep(rings,hare ? rgb(0xe8e0ce):rgb(0xb46327),44,around)
        for j in root..<v.count {
            let u=Float((j-root)/around)/Float(rows)
            v[j].c.w=u;v[j].p.w=Float((j-root)%around)/Float(around)
            if fox {
                v[j].c=F(mantle.tail(u,tau*v[j].p.w),u)
            }
        }
        if detail {pelt(first,type,size,true)}
    }

    // Skeleton-driven quadruped rendering path (used by dog, cat, fox, and hare).
    // Performs analytic limb IK, biological gait synthesis, 4-bone SIMD LBS with rotated normals,
    // bind-space groom preservation, articulated face/drinking contact, and pelvis-locked tail.
    func mammalRigged(
        _ type: String, _ rig: QuadRig, _ surface: Surface,
        _ bodySize: Float, _ gait: Float, _ pace: Float, _ eat: Float, _ t: Float, _ detail: Bool,
        _ waterHeight: Float?, lap: Float, lapPhase:Float?, paved: Bool, daylight: Float, identity: Int, genes: Inheritance?,
        domestic:(pose:QuadPose,shut:Float)?=nil
    ) {
        let isDog = type == "dog"
        let isCat = type == "cat"
        let isFox = type == "fox"
        let isPet = isDog || isCat
        let mantle = WoodlandCoat(fox:isFox,genes:genes)
        let k = start
        let coat = CompanionCoat(cat: isCat, genes: isPet ? genes : nil)
        let wildSizeGene: Float = isPet ? 1.0 : (genes.map { 0.93 + 0.14 * $0[2] } ?? 1.0)
        let wildEarGene: Float = isPet ? 0.0 : (genes.map { ($0[3] - 0.5) * 0.64 } ?? 0.0)
        let size = bodySize * (isPet ? coat.size : wildSizeGene)
        let skull = CompanionSkull(isCat, isPet ? bodySize : 1)
        let phase = Float(identity & 127) * 0.9314

        let pose = domestic?.pose ?? QuadSolver.solve(
            kind: type, rig: rig, bodySize: bodySize, size: size,
            gait: gait, pace: pace, eat: eat, t: t, waterHeight: waterHeight,
            paved: paved, paving: paving, base: base, right: right, forward: forward,
            identity: identity, skull: skull, coat: coat, wildEarGene: wildEarGene, cache: poseHistory?.mammals
        )

        if detail && domestic==nil {
            footprints.append(Footprint(center: base, direction: forward, size: size, paws: pose.pawWorld,owner: identity))
        }

        let jaw=Pant(isDog && detail && waterHeight == nil && domestic==nil,t+phase,sat(daylight),pace,eat)
        let bindHead = rig.bones[QuadBone.head.rawValue].head
        let earLHead = rig.bones[QuadBone.earL.rawValue].head
        let earRHead = rig.bones[QuadBone.earR.rawValue].head
        let earLDir = rig.bones[QuadBone.earL.rawValue].dir
        let earRDir = rig.bones[QuadBone.earR.rawValue].dir
        let earLOrigin = (isPet && skull.young > 0) ? bindHead + skull.local(earLHead - bindHead) : earLHead
        let earROrigin = (isPet && skull.young > 0) ? bindHead + skull.local(earRHead - bindHead) : earRHead
        let applyPuppy = isPet && skull.young > 0.001
        let earScaleDelta = pose.earScale - 1.0
        let applyEarScale = abs(earScaleDelta) > 0.001

        let headIdx = UInt8(QuadBone.head.rawValue)
        let earLIdx = UInt8(QuadBone.earL.rawValue)
        let earRIdx = UInt8(QuadBone.earR.rawValue)
        let rot = pose.rot
        let off = pose.off
        if detail && instanced && isPet {fitPaws(rig,pose,size,isCat)}

        let verts = surface.vertices
        let skin = rig.skin
        let count = min(verts.count, skin.count)
        v.reserveCapacity(v.count + count)

        for idx in 0..<count {
            let a = verts[idx]
            let s = skin[idx]
            var p = a.p.xyz
            var vn = a.n.xyz
            if jaw.angle>0 && a.p.w>0 {
                let rest=p-bindHead
                p+=(jaw.bend(rest)-rest)*a.p.w
                vn+=(jaw.turn*vn-vn)*a.p.w
            }

            if applyPuppy || applyEarScale {
                var wHead: Float = 0
                var wEarL: Float = 0
                var wEarR: Float = 0
                if s.j0 == headIdx { wHead += s.w0 } else if s.j0 == earLIdx { wEarL += s.w0 } else if s.j0 == earRIdx { wEarR += s.w0 }
                if s.w1 > 0 {
                    if s.j1 == headIdx { wHead += s.w1 } else if s.j1 == earLIdx { wEarL += s.w1 } else if s.j1 == earRIdx { wEarR += s.w1 }
                    if s.w2 > 0 {
                        if s.j2 == headIdx { wHead += s.w2 } else if s.j2 == earLIdx { wEarL += s.w2 } else if s.j2 == earRIdx { wEarR += s.w2 }
                        if s.w3 > 0 {
                            if s.j3 == headIdx { wHead += s.w3 } else if s.j3 == earLIdx { wEarL += s.w3 } else if s.j3 == earRIdx { wEarR += s.w3 }
                        }
                    }
                }
                if applyPuppy {
                    let wCranium = wHead + wEarL + wEarR
                    if wCranium > 0.001 {
                        p += (bindHead + skull.local(p - bindHead) - p) * wCranium
                    }
                }
                if applyEarScale {
                    if wEarL > 0.001 {
                        let along = max(0, dot(p - earLOrigin, earLDir))
                        p += earLDir * (along * earScaleDelta * wEarL)
                    }
                    if wEarR > 0.001 {
                        let along = max(0, dot(p - earROrigin, earRDir))
                        p += earRDir * (along * earScaleDelta * wEarR)
                    }
                }
            }

            let i0 = Int(s.j0)
            var q = (rot[i0] * p + off[i0]) * s.w0
            var n = (rot[i0] * vn) * s.w0
            if s.w1 > 0 {
                let i1 = Int(s.j1)
                q += (rot[i1] * p + off[i1]) * s.w1
                n += (rot[i1] * vn) * s.w1
                if s.w2 > 0 {
                    let i2 = Int(s.j2)
                    q += (rot[i2] * p + off[i2]) * s.w2
                    n += (rot[i2] * vn) * s.w2
                    if s.w3 > 0 {
                        let i3 = Int(s.j3)
                        q += (rot[i3] * p + off[i3]) * s.w3
                        n += (rot[i3] * vn) * s.w3
                    }
                }
            }
            let normal = length_squared(n) > 1e-8 ? normalize(n) : vn

            if isPet {
                let rest = a.p.xyz - bindHead
                let z = rest.z + min(0, rest.z + 0.061) * (coat.length - 1)
                add(q * size, normal, coat.color(a.c.xyz, rest), (isCat ? 40 : 39) + 0.5 * z, rest.x, rest.y)
            } else {
                let rest = a.p.xyz - bindHead
                add(q * size, normal, mantle.color(a.c.xyz, rest), (isFox ? 51 : 52) + 0.5 * rest.z, rest.x, rest.y)
            }
        }
        let skinStart = i.count
        for index in surface.indices { i.append(index + k) }

        if detail && strands {
            pelt(skinStart, type, size)
        } else if detail {
            var rng = RNG(seed: 233)
            for j in stride(from: Int(k), to: Int(k) + count, by: 2) {
                let a = v[j], n = a.n.xyz
                let p = a.p.xyz
                let rest = verts[j - Int(k)].p.xyz - bindHead
                let cheek: Float = isPet ? smooth(-0.079, 0.042, rest.z) : 0
                let skirt: Float = isPet ? smooth(-0.08, -0.19, rest.y) * smooth(-0.32, -0.15, rest.z) : 0
                let density = 1 - 0.71 * cheek + 0.51 * skirt
                if isPet && cheek > 0.78 && abs(rest.y) < 0.041 && abs(rest.x) < 0.075 { continue }
                let r = 0.00077 * size * min(1, density + 0.18)
                let length = rng.r(0.004, 0.012) * size * density
                var flow = forward * (-0.7) - up * (0.33 + skirt)
                if isPet {
                    flow += (right * (rest.x * 8) + up * (rest.y * 12 + 0.57)) * cheek
                    flow += right * rng.r(-0.21, 0.21)
                }
                let out = flow - n * dot(n, flow)
                var tangent = cross(n, out)
                if length_squared(tangent) < 0.0001 { tangent = cross(n, abs(n.x) > 0.95 ? up : east) }
                let width = normalize(tangent) * r
                let tip = p + (n * 0.49 + out) * length
                let b = start
                v.append(Vertex(p: F(p - width, a.p.w), n: a.n, c: a.c))
                v.append(Vertex(p: F(p + width, a.p.w), n: a.n, c: a.c))
                v.append(Vertex(p: F(tip, a.p.w), n: a.n, c: F(a.c.xyz * 1.12, a.c.w)))
                i.append(b); i.append(b + 1); i.append(b + 2)
            }
        }

        let driveNorm: Float = isDog ? 0.35 : isCat ? 0.28 : isFox ? 0.36 : 0.28
        let feeding = eat * (1 - sat(pace / driveNorm))
        func mark(_ localPt: V) -> V { (pose.headPos + pose.headRot * localPt) * size }

        if isPet {
            companionFace(cat: isCat, skull: skull, head: pose.headPos, tilt: pose.headRot, size: size,
                          t: t + phase, light: sat(daylight), feeding: feeding, detail: detail,coat:coat,shut:domestic?.shut ?? 0)
            if jaw.angle>0 {panting(jaw,skull,pose.headPos,pose.headRot,size)}
            let lowerLip = skull.lowerLip
            if let height = waterHeight, feeding > 0.86 {
                lapWater(isCat,bodySize,mark(lowerLip),height,feeding,lap,lapPhase,detail)
            }
            let firstTail = i.count
            companionTailRigged(isCat, coat, pose, size, detail,transport:domestic != nil)
            if detail { pelt(firstTail, type, size, true) }
        } else {
            let isHare = !isFox
            // Orbit-sampled cornea eyes, eyelids, nostrils and curved whiskers locked to the posed head bone
            cornea(type, skull, pose.headPos, pose.headRot, size, t + phase, daylight, feeding, detail,mantle:mantle)
            wildMuzzle(isHare,pose.headPos,pose.headRot,skull,size,t+phase,detail)

            // Pelvis-locked 4-bone tail chain (tail0..tail3) with Groom guard-hair pelt support
            let tPts = [
                pose.pos[QuadBone.tail0.rawValue],
                pose.pos[QuadBone.tail1.rawValue],
                pose.pos[QuadBone.tail2.rawValue],
                pose.pos[QuadBone.tail3.rawValue],
                pose.tip[QuadBone.tail3.rawValue]
            ]
            func sampleTail(_ u: Float) -> V {
                let seg = u * Float(tPts.count - 1)
                let idx = min(tPts.count - 2, max(0, Int(floor(seg))))
                let f = seg - Float(idx)
                let p0 = tPts[max(0, idx - 1)]
                let p1 = tPts[idx]
                let p2 = tPts[min(tPts.count - 1, idx + 1)]
                let p3 = tPts[min(tPts.count - 1, idx + 2)]
                let f2 = f * f, f3 = f2 * f
                return 0.5 * ((2 * p1)
                              + (-p0 + p2) * f
                              + (2 * p0 - 5 * p1 + 4 * p2 - p3) * f2
                              + (-p0 + 3 * p1 - 3 * p2 + p3) * f3)
            }
            var rings = [(V, Float, Float)]()
            let rows = detail ? 41 : 14
            let around = detail ? 20 : 10
            for step in 0...rows {
                let u = Float(step) / Float(rows)
                let pt = sampleTail(u)
                let width: Float = isFox ? (0.038 + 0.046 * sin(u * 2.94)) : 0.049
                let r = width * size * (1 - 0.985 * smooth(isFox ? 0.58 : 0.52, 1, u))
                rings.append((pt * size, r, r))
            }
            let firstIdx = i.count, root = v.count
            sweep(rings, isHare ? rgb(0xe8e0ce) : rgb(0xb46327), 44, around)
            for j in root..<v.count {
                let u = Float((j - root) / around) / Float(rows)
                v[j].c.w = u
                v[j].p.w = Float((j - root) % around) / Float(around)
                if isFox {
                    v[j].c = F(mantle.tail(u,tau*v[j].p.w),u)
                }
            }
            if detail { pelt(firstIdx, type, size, true) }
        }
    }
}

// The coat is laid out on the undeformed skin in both LODs. A marking
// should follow a shoulder when the animal crouches. The tail is a
// separate sweep, so it uses arc length from the root instead.
struct WoodlandCoat {
    let fox: Bool
    let pigment: V
    let bib, sable: Float
    init(fox: Bool, genes: Inheritance?) {
        self.fox = fox
        let shade = (genes?[0] ?? 0.5) - 0.5
        bib = (genes?[1] ?? 0.5) - 0.5
        sable = (genes?[4] ?? 0.5) - 0.5
        let warm = fox ? V(0.30,0.49,0.63) : V(0.48,0.57,0.64)
        let cool = fox ? V(0.81,0.58,0.32) : V(0.68,0.61,0.49)
        pigment = V(repeating:1) + (shade < 0 ? cool : warm)*shade
    }

    func color(_ base: V, _ rest: V) -> V {
        let x = abs(rest.x), y = rest.y, z = rest.z
        let pale = smooth(0.36,0.79,base.y)
        let guardHairs = smooth(-0.29,-0.109,y) * smooth(-0.032,-0.22,z)
        let saddle = guardHairs * smooth(0.161,0.047,x)
        let streak = smooth(0.035,-0.06,y) * smooth(-0.217,-0.082,z)
        let width = (fox ? 0.076 : 0.059) + 0.089*bib
        let throat = streak * smooth(width+0.039,width-0.025,x) * smooth(-0.439,-0.296,y)
        let tinted = base * (pigment + (V(repeating:1)-pigment)*pale)
        let dark = fox ? V(0.24,0.18,0.12) : V(0.29,0.25,0.21)
        let coat = tinted * (V(repeating:1) - dark*(sable*saddle*1.54))
        let light = fox ? V(0.942,0.876,0.771) : V(0.883,0.814,0.724)
        return coat + (light-coat)*(throat*max(0,bib)*1.48)
    }
    func tail(_ u: Float, _ angle: Float) -> V {
        let tip = smooth(0.674,0.797,u+0.029*sin(angle*3)+0.20*bib)
        let c = rgb(0xae5d28)*pigment * (1-(0.32+0.24*sable)*smooth(0.1,0.67,u))
        return c + (rgb(0xf3e5c9)-c)*tip
    }
}
