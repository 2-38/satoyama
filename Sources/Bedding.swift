import Foundation
import simd

// Bedding is part of the room, even while the resident is away. Build it
// from the same woven cotton as the clothing, with fixed cloth coordinates.
// Heights come from the actual resident's mesh, never from a second dummy.
final class Bedding {
    private let pose:DomesticPose,detail:Bool
    private let half:P
    private let cloth,trim,lining:V
    private let seed:Float
    private let head:Field?,cover:Field?
    private let unfolding,reach:Float
    #if DETAIL_STUDY
    private var quiltTop=0,quiltBack=0,pillowTop=0
    #endif

    // A signed height envelope. For the quilt the occupied side is below
    // the cloth; for the pillow it is above. Accumulate projected contact
    // samples, then extend the support and relax, respecting those samples.
    private final class Field {
        let nx,nz:Int
        let minX,minZ,dx,dz,sign:Float
        var h:[Float]
        init(_ width:Float,_ near:Float,_ far:Float,_ nx:Int,_ nz:Int,_ sign:Float) {
            self.nx=nx;self.nz=nz
            self.minX = -0.5*width;self.minZ=near
            self.dx=width/Float(nx);self.dz=(far-near)/Float(nz)
            self.sign=sign
            h=Array(repeating:0,count:(nx+1)*(nz+1))
        }
        @inline(__always) func sample(_ p:V) {
            let x=(p.x-minX)/dx,z=(p.z-minZ)/dz
            guard x >= -1,x<=Float(nx+1),z<=Float(nz+1) else {return}
            let overlap=max(0,minZ-p.z)
            if sign>0 && p.y<1.75*overlap || sign<0 && overlap>dz {return}
            let j=min(nx-1,max(0,Int(x))),k=min(nz-1,max(0,Int(z)))
            let i=j+(nx+1)*k
            let u=x-Float(j),v=max(0,z-Float(k))
            let a=sign*p.y
            let top=sign>0 ? a-1.75*overlap:max(0,0.244+a)
            let l:Float=0.006*u*u,r:Float=0.006*(1-u)*(1-u)
            let f:Float=0.006*v*v,b:Float=0.006*(1-v)*(1-v)
            h[i]=max(h[i],top-l-f);h[i+1]=max(h[i+1],top-r-f)
            let row=nx+1
            h[i+row]=max(h[i+row],top-l-b);h[i+row+1]=max(h[i+row+1],top-r-b)

            // Keep the departing neighbour until its influence falls below
            // the relaxed slope. A four-corner scatter by itself can jump
            // one whole cell when a hand moves less than a millimetre.
            let column=u<0.5 ? j-1:j+2
            let line=v<0.5 ? k-1:k+2
            let xTail=max(0,min(u,1-u)),zTail=max(0,min(v,1-v))
            let across=0.006+xTail*xTail*max(0.126,9.6*dx)
            let along=0.006+zTail*zTail*max(0.126,9.6*dz)
            if column>=0 && column<=nx {
                let a=k*row+column
                h[a]=max(h[a],top-across-f)
                h[a+row]=max(h[a+row],top-across-b)
                if line>=0 && line<=nz {
                    let c=line*row+column
                    h[c]=max(h[c],top-across-along)
                }
            }
            if line>=0 && line<=nz {
                let a=line*row+j
                h[a]=max(h[a],top-l-along)
                h[a+1]=max(h[a+1],top-r-along)
            }
        }
        func relax(_ slope:Float,_ passes:Int) {
            let occupied=h
            let a=slope*dx,b=slope*dz,c=slope*length(P(dx,dz))
            let row=nx+1
            for q in [1,-1] {
                let last=h.count-1
                for j in 0...last {
                    let i=q>0 ? j:last-j
                    let x=j%row
                    var y=h[i]
                    if x>0 {y=max(y,h[i-q]-a)}
                    if j>=row {
                        y=max(y,h[i-q*row]-b)
                        if x>0 {y=max(y,h[i-q*(row+1)]-c)}
                        if x<nx {y=max(y,h[i-q*(row-1)]-c)}
                    }
                    h[i]=y
                }
            }
            var next=h
            for _ in 0..<passes {
                for i in h.indices {
                    let x=i%row
                    let l=x==0 ? i:i-1,r=x==nx ? i:i+1
                    let f=i<row ? i:i-row,b=i+row>=h.count ? i:i+row
                    let across=h[l]+h[r]
                    let along=h[f]+h[b]
                    next[i]=max(occupied[i],(h[i]*2+across+along)/6)
                }
                swap(&next,&h)
            }
        }
    }

    init(_ d:DomesticPose,_ detail:Bool) {
        pose=d;self.detail=detail
        let size=d.span*0.5
        half=size
        let family=FaceRhythm(d.home,d.modern ? 14:3)
        let choice=FaceRhythm(d.id,31)
        let palette=d.modern ? [0x7e9997,0x909dae,0xd19c83,0x89977d,0xb8a99a]:
                              [0x3e5267,0x75524e,0x75654f,0x465e5a,0x424c61]
        seed=choice.value(6)*tau
        let key=Int((family.value(2)*5).rounded(.down))+Int(2.5*choice.value(7))
        cloth=rgb(palette[key%palette.count])
        trim=rgb(d.modern ? 0xe8e4d9:0xd7c9af)
        lining=rgb(d.modern ? 0xd8d7cd:0xc0b69b)
        let open=d.opened
        unfolding=open
        reach=d.size*(0.142+0.352*smooth(0.138,0.508,d.rest))
        if d.species==0 && !d.baby {
            let center:Float = -0.735*d.size
            let extent=min(size.y*0.223,0.199*d.size+0.016)
            head=Field(size.x*1.222,center-extent,center+extent,
                       detail ? 28:12,detail ? 22:10,-1)
            let near=d.hem
            cover=Field(size.x*1.91,near,size.y*0.968,detail ? 42:18,detail ? 66:26,1)
        } else {
            head=nil;cover=nil
        }
    }

    @inline(__always) func sample(_ p:V,_ material:Float) {
        if p.z < -0.48*pose.size,p.y<0.244 {
            head?.sample(p)
        } else if p.y>0.005 {
            let cloth=material>=33 && material<33.5
            if let cover,cloth || material==9 || abs(material-118)<0.5 {
                // A standing torso cannot push the folded quilt from across
                // the bed. Only nearby feet and hands can start to lift it.
                let gap=cover.minZ-p.z
                if gap<reach {
                    let contact=smooth(reach,0.39*reach,gap)
                    cover.sample(V(p.x,p.y*contact,p.z))
                }
            }
        }
    }

    func draw(_ mesh:Mesh) {
        if pose.species != 0 {
            nest(mesh)
        } else {
            mattress(mesh)
            if let head {pillow(mesh,head)}
            if let cover {quilt(mesh,cover)}
        }
    }

    private struct Sample {
        let p:V,colour:V
        let bottom:Float
        init(_ p:V,_ colour:V,_ bottom:Float) {
            self.p=p;self.colour=colour;self.bottom=bottom
        }
    }

    // Each of the four pieces uses the same turned edge: a full top,
    // a rolled binding, and a returned underside with no open corners.
    private func padded(_ m:Mesh,_ nx:Int,_ nz:Int,_ edging:V,_ backing:Bool,
                        quilt:Bool=false,_ data:(Int,Int,Float,Float)->Sample) {
        let row=nx+1
        var points=[Sample]()
        points.reserveCapacity(row*(nz+1))
        for k in 0...nz {
            for j in 0...nx {
                points.append(data(j,k,Float(j)/Float(nx),Float(k)/Float(nz)))
            }
        }
        let start=m.start
        let dye:Float=quilt && !pose.modern ? 33.069:33.04
        let dy=UInt32(row)
        for k in 0...nz {
            for j in 0...nx {
                let i=k*row+j,s=points[i],p=s.p
                let x=points[j==nx ? i:i+1].p-points[j==0 ? i:i-1].p
                let z=points[k==nz ? i:i+row].p-points[k==0 ? i:i-row].p
                let n=normalize(cross(z,x))
                m.add(p,n,s.colour,dye,p.x,p.z)
                if j<nx,k<nz {
                    let a=start+UInt32(i)
                    m.face(a,a+dy,a+dy+1,a+1)
                }
            }
        }
        var edge=Array(0..<nx)
        for k in 0..<nz {edge.append(k*row+nx)}
        for j in 0..<nx {edge.append(nz*row+nx-j)}
        for k in 0..<nz {edge.append((nz-k)*row)}
        let count=edge.count
        let seam=m.start
        var profile:[V]=detail ?
            [V(0,0,0.79),V(0.16,0.002,0.90),V(0.40,0.002,0.73),
             V(0.49,0.0034,1.0),V(0.57,0.002,0.76),V(0.86,0.001,0.78),V(1,0,0.59)]:
            [V(0,0,0.88),V(0.46,0.002,0.98),V(1,0,0.62)]
        if quilt && detail {
            let folded=1-unfolding
            profile.removeAll(keepingCapacity:true)
            for j in 0...12 {
                let t=Float(j)/12
                let facing=sin(.pi*t)
                let roll=abs(sin(.pi*t*3))
                let delta=0.0032*facing+folded*(0.0043*roll-0.0072*facing)
                let light=0.64+0.26*facing+0.37*(roll-facing)*folded
                profile.append(V(t,delta,light))
            }
        }
        let step=UInt32(profile.count)
        var lengthSoFar:Float=0
        for i in edge.indices {
            let prev=points[edge[(i+count-1)%count]].p,next=points[edge[(i+1)%count]].p
            let a=points[edge[i]]
            let n=normalize(cross(up,next-prev))
            let thickness=a.p.y-a.bottom
            lengthSoFar+=length(a.p-prev)
            for (j,d) in profile.enumerated() {
                let p=a.p+n*d.y-up*(d.x*thickness)
                m.add(p,normalize(n+up*(0.48-d.x)),edging*d.z,33.04,lengthSoFar,d.x*thickness)
                if j==0 {continue}
                let h=seam+UInt32(j)
                let l=h+UInt32(i)*step,r=h+UInt32((i+1)%count)*step
                m.face(l-1,r-1,r,l)
            }
        }
        if backing {
            #if DETAIL_STUDY
            if quilt {quiltBack=m.v.count}
            #endif
            let first=m.start
            for (i,s) in points.enumerated() {
                let p=V(s.p.x,s.bottom,s.p.z)
                m.add(p,-up,lining*0.72,33.04,p.x,p.z)
                if i%row<nx,i/row<nz {
                    let a=first+UInt32(i)
                    m.face(a,a+1,a+dy+1,a+dy)
                }
            }
        }
    }

    // A turned facing lies on the same (possibly steep) quads as the
    // quilt. Offset along the adjacent edges so that the stitches follow
    // the cloth when a knee rises and when the facing is folded away.
    private func binding(_ m:Mesh,_ first:Int,_ grid:Field,_ index:Int,_ along:Bool,
                         _ halfWidth:Float,_ height:Float,_ dye:V) {
        let row=grid.nx+1
        let count=along ? grid.nz:grid.nx
        let step=along ? row:1,across=along ? 1:row
        let origin=first+index*across
        let profile=[P(-1,0.12),P(-0.81,0.78),P(0,1),P(0.81,0.78),P(1,0.12)]
        var arc:Float=0
        for i in 0...count {
            let k=origin+i*step
            let axis=m.v[k].n.xyz
            let p=m.v[k].p.xyz
            if i>0 {arc+=length(p-m.v[k-step].p.xyz)}
            let left=m.v[k-across].p.xyz-p,right=m.v[k+across].p.xyz-p
            let u=normalize(right-left)
            for (j,d) in profile.enumerated() {
                let side=d.x<0 ? left:right
                let offset=min(0.92,halfWidth/length(side))*abs(d.x)
                let q=p+side*offset+axis*(height*d.y)
                let n=normalize(axis+u*d.x*0.36)
                let shade=0.886+0.114*d.y
                m.v.append(Vertex(p:F(q,(1+d.x)*0.023),n:F(n,33.26),c:F(dye*shade,arc)))
                if i>0 && j>0 {
                    let b=m.start-1,a=b-UInt32(profile.count)
                    if along {m.face(a-1,b-1,b,a)}
                    else {m.face(a-1,a,b,b-1)}
                }
            }
        }
    }

    private func ties(_ m:Mesh,_ first:Int,_ grid:Field) {
        let dye=pose.modern ? cloth*0.877:trim*0.831
        let stride=grid.nx+1
        for j in 1...4 {
            for k in 1...2 {
                let i=first+((j*grid.nz+2)/5)*stride+k*grid.nx/3
                let p=m.v[i].p.xyz-m.base
                let tangent=m.v[i+1].p.xyz-m.v[i-1].p.xyz
                let normal=m.v[i].n.xyz
                func local(_ q:V)->V {V(dot(q,m.right),q.y,dot(q,m.forward))}
                let n=local(normal),x=normalize(local(tangent))
                let z=normalize(cross(x,n))
                let at=local(p)+n*0.0021
                let d=(x+0.52*z)*0.0093
                m.rod(at-d,at+d,0.0013,0.0011,dye,9,5,lateral:n)
                let knot=at+n*0.0005
                m.rod(knot-x*0.003+z*0.005,knot+x*0.003-z*0.005,0.0014,0.0012,dye,9,5,lateral:n)
            }
        }
    }


    private func mattress(_ m:Mesh) {
        let width=half.x-0.004,length=half.y-0.004
        let c=lining*1.048
        padded(m,detail ? 20:10,detail ? 40:18,lining,false) { _,_,u,v in
            let x=2*u-1,z=2*v-1
            let edge=min((1-abs(x))*width,(1-abs(z))*length)
            let taper=smooth(0,0.056,edge)
            let corner=smooth(0.84,1,abs(x))*smooth(0.89,1,abs(z))
            let ripple=0.0014*sin(23*z+seed)+0.0008*cos(44*x-6*z)
            let raised=self.pose.baby ? 0:0.002*(1-taper)+ripple
            let h=self.pose.pad*(0.62+0.38*taper)+raised
            let p=V(x*(width-0.011*corner),h,z*(length-0.011*corner))
            let shade=0.923+0.077*taper-0.032*smooth(0.6,0.92,abs(x))
            return Sample(p,c*shade,0.001)
        }
    }

    private func pillow(_ m:Mesh,_ grid:Field) {
        grid.relax(0.61,detail ? 5:2)
        let level=pose.pad
        let volume:Float=0.173*pose.size
        let first=m.v.count
        #if DETAIL_STUDY
        pillowTop=m.v.count
        #endif
        padded(m,grid.nx,grid.nz,trim,true) { j,k,u,v in
            let x=2*u-1,z=2*v-1
            let taper=pow(max(0,(1-x*x)*(1-z*z)),0.516)
            let corner=x*x*z*z
            let crease=sin(24*x+self.seed+4*z)+sin(32*z-2*x)+0.36*sin(67*x+9*z)
            let shell=volume*(0.19+0.81*taper)+0.00142*crease
            let ceiling=0.244-grid.h[k*(grid.nx+1)+j]
            let height=max(0.009,min(ceiling+0.007,shell))
            let stripe=smooth(0.71,0.75,abs(x))*smooth(0.93,0.86,abs(x))
            let c=self.trim+(self.cloth-self.trim)*stripe*0.345
            let p=V((grid.minX+Float(j)*grid.dx)*(1-0.061*corner),level+height,
                    grid.minZ+Float(k)*grid.dz-0.018*z*corner)
            return Sample(p,c*(0.94+0.06*taper),level-0.004)
        }
        if detail {
            let dye=trim*0.82+cloth*0.18
            for side in [3,grid.nx-3] {binding(m,first,grid,side,true,0.0041,0.00138,dye)}
        }
    }

    private func quilt(_ m:Mesh,_ grid:Field) {
        grid.relax(1.46,detail ? 12:3)
        let open=unfolding,pad=pose.pad
        let folded=1-open
        let loft=(pose.modern ? 0.052:0.067)*pose.size
        let first=m.v.count
        let seed=self.seed
        let band=pose.modern ? cloth*0.905:trim*0.953
        #if DETAIL_STUDY
        quiltTop=m.v.count
        #endif
        padded(m,grid.nx,grid.nz,band,true,quilt:true) { j,k,u,v in
            let x=2*u-1,z=2*v-1
            let edge=smooth(0,0.116,min(1-abs(x),1-abs(z)))
            let corners=smooth(0.81,1,abs(x))*smooth(0.84,1,abs(z))
            let row=sin(tau*2.5*v),column=sin(tau*1.5*u)
            let ties=pow(max(0,(1-row*row)*(1-column*column)),2)
            let groove=1-smooth(0,0.23,min(abs(row),abs(column)))
            let quilting=(self.pose.modern ? 0.187:0.059)*groove
            let fill=0.123*(row*row+column*column)-0.256*ties-quilting
            let crease=sin(18*x+seed+3*z)+0.5*sin(32*x-5*z+seed)+0.41*sin(17*z+3*x)
            let rim=smooth(0.0,0.034,v)*smooth(0.157,0.099,v)
            let y=grid.h[k*(grid.nx+1)+j]
            let wrinkle=0.0026*crease+0.0024*rim
            let lofted=loft*(0.81+1.37*folded+fill)*(0.64+0.36*edge)
            let bottom=pad+max(-0.003,y+0.001)
            let thickness=max(0.012,lofted+wrinkle)
            let px=(grid.minX+Float(j)*grid.dx)*(1-0.023*corners)
            let pz=grid.minZ+Float(k)*grid.dz-z*0.008*corners
            let p=V(px,bottom+thickness,pz)
            let fold=smooth(0.127,0.093,v)
            let mark=smooth(0.811,0.897,abs(x))*smooth(0.984,0.941,abs(x))
            var c=self.cloth+(self.trim-self.cloth)*mark*0.237
            c+=(self.trim-c)*fold*(0.91-0.35*mark)
            let shade=0.965-0.113*ties+0.023*crease-0.47*quilting
            return Sample(p,c*shade,bottom)
        }
        if detail {
            let tape=trim*0.89+cloth*0.11
            binding(m,first,grid,7,false,0.011,0.0037,tape)
            binding(m,first,grid,9,false,0.0021,0.0012,cloth*0.75)
            for j in [3,grid.nx-3] {binding(m,first,grid,j,true,0.0035,0.0018,tape*0.913)}
            ties(m,first,grid)
        }
    }

    private func nest(_ m:Mesh) {
        let width=half.x-0.004,length=half.y-0.004
        let cushion=lining*0.76+cloth*0.24
        let rise=pose.pad*1.23
        padded(m,detail ? 28:14,detail ? 34:16,cloth,false) { _,_,u,v in
            let x=2*u-1,z=2*v-1
            let rim=pow(pow(abs(x),6)+pow(abs(z),6),1/6.0)
            let edge=smooth(0.70,0.902,rim)
            let toe=smooth(0.59,0.12,abs(x))*smooth(0.667,0.911,z)
            let corner=1-0.173*x*x*z*z
            let roll=rise*edge*(1-0.86*toe)*(1-0.54*smooth(0.902,1,rim))
            let fold=0.00175*sin(21*x+8*z+self.seed)+0.0012*cos(19*z-2*x)
            let p=V(width*x*corner,self.pose.pad+roll+fold,length*z*corner)
            let c=cushion+(self.cloth-cushion)*smooth(0.70,0.805,rim)
            let piping=exp(-pow((rim-0.736)*31,2))
            let shadow=0.93+0.07*edge-0.037*toe-0.155*piping
            return Sample(p,c*shadow,0.001)
        }
    }
}

#if DETAIL_STUDY
extension Bedding {
    // Interpolate the two triangles which were actually submitted for
    // this cell. Leave the rounded corners out of the measurement.
    func clearance(_ mesh:Mesh,_ count:Int,_ anchor:V,_ yaw:Float)
      -> (minimum:Float,tested:Int,pierced:Int,head:Float,grab:P,back:Float) {
        let forward=dir(yaw),right=cross(up,forward)
        func surface(_ grid:Field,_ first:Int,_ p:P)->Float? {
            let x=(p.x-grid.minX)/grid.dx,z=(p.y-grid.minZ)/grid.dz
            if min(x,z)<0 || x>=Float(grid.nx) || z>=Float(grid.nz) {return nil}
            if abs(x/Float(grid.nx)-0.5)>0.39 && abs(z/Float(grid.nz)-0.5)>0.398 {return nil}
            let j=Int(x),k=Int(z)
            let a=first+k*(grid.nx+1)+j,b=a+grid.nx+1
            let l=x-Float(j),h=z-Float(k)
            let y0=mesh.v[a].p.y,y1=mesh.v[b+1].p.y
            let peak=max(l,h),low=min(l,h)
            let mid=mesh.v[l>h ? a+1:b].p.y
            return y0*(1-peak)+mid*(peak-low)+y1*low
        }
        var tested=0,pierced=0,minimum=Float.infinity,head=Float.infinity
        var grab=P(repeating:Float.infinity),back=Float.infinity
        guard let cover,let pillow=self.head else {return (minimum,0,0,head,grab,back)}
        for i in 0..<count {
            let v=mesh.v[i],q=v.p.xyz-anchor
            let p=P(dot(q,right),dot(q,forward))
            if pose.rest>0.1 && pose.rest<0.8 && p.x*pose.handed<0 && abs(v.n.w-118)<0.1 {
                let x=(p.x-cover.minX)/cover.dx
                let j=min(cover.nx-1,max(0,Int(x)))
                let top=mesh.v[quiltTop+j].p.y
                let next=mesh.v[quiltTop+j+1].p.y
                let y=top+(next-top)*(x-Float(j))
                let bottom=cover.h[j]+(cover.h[j+1]-cover.h[j])*(x-Float(j))
                let base=anchor.y+pose.pad+bottom+0.001
                let offset=P(cover.minZ-p.y,max(base,min(y,v.p.y))-v.p.y)
                if length_squared(offset)<length_squared(grab) {grab=offset}
            }
            if let h=surface(cover,quiltTop,p) {
                tested+=1
                let gap=h-v.p.y
                if gap<0 {pierced+=1}
                minimum=min(minimum,gap)
                if let inner=surface(cover,quiltBack,p) {back=min(back,inner-v.p.y)}
            }
            if v.n.w==38,let h=surface(pillow,pillowTop,p) {head=min(head,v.p.y-h)}
        }
        return (minimum,tested,pierced,head,grab,back)
    }
}
#endif
