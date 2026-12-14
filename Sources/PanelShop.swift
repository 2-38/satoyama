import Foundation
import simd

/// Local frame used to stamp trim, fasteners and lamp reflectors into a
/// template once. All distances are metres. No curve evaluation per frame.
struct PanelShop {
    let m:Mesh, level:Int
    init(_ m:Mesh,_ level:Int) {self.m=m;self.level=level}
    func steps(_ a:Int,_ b:Int,_ c:Int,_ d:Int)->Int {[a,b,c,d][level]}
    func side(_ a:UInt32,_ b:UInt32,_ c:UInt32,_ d:UInt32,_ reverse:Bool) {
        if reverse {m.face(a,d,c,b)} else {m.face(a,b,c,d)}
    }
    func bridge(_ k:UInt32,_ count:Int,_ flipped:Bool=false) {
        let n=UInt32(count)
        for j in 0..<n {
            let a=k+j,b=k+(j+1)%n
            side(a,b,b+n,a+n,flipped)
        }
    }
    /// Turn an open meridian around an axle. The envelope travels from
    /// inside to outside. Bevel normals use both adjacent slopes.
    func spun(_ o:V,_ axis:V,_ line:[P],_ color:V,_ mat:Float,_ n:Int,
              flipped:Bool=false,distance:Float=0) {
        let a=normalize(axis)
        let u=normalize(cross(a,abs(a.z)<0.85 ? south:up)),v=cross(a,u)
        var spokes=[V]()
        for j in 0..<n {
            let t=Float(j)*tau/Float(n)
            spokes.append(u*cos(t)+v*sin(t))
        }
        for (k,s) in line.enumerated() {
            let d0=k==0 ? P.zero:normalize(s-line[k-1])
            let d1=k==line.count-1 ? P.zero:normalize(line[k+1]-s)
            let x=normalize(d0+d1)*(flipped ? -1:1)
            let start=m.start
            for spoke in spokes {
                let p=o+a*s.x+spoke*s.y
                m.add(p,spoke*x.x-a*x.y,color,mat,distance)
            }
            if k>0 {bridge(start-UInt32(n),n,flipped)}
        }
    }

    /// Oriented sheet with shared normals and profile-aligned rim.
    /// Samples are inclusive so mating edges use exactly the same points.
    func skin(_ width:Int,_ height:Int,_ normal:V,_ color:V,_ material:Float,
              _ surface:(Float,Float)->V) {
        var points=[V]()
        let stride=width+1
        for y in 0...height {
            for x in 0...width {points.append(surface(Float(x)/Float(width),Float(y)/Float(height)))}
        }
        let first=m.start
        let flip=dot(cross(points[1]-points[0],points[stride]-points[0]),normal)<0
        for y in 0...height {
            for x in 0...width {
                let i=y*stride+x
                let h=points[i+(x<width ? 1:0)]-points[i-(x==0 ? 0:1)]
                let v=points[i+(y<height ? stride:0)]-points[i-(y==0 ? 0:stride)]
                var f=cross(h,v)
                if dot(f,f)<1e-20 {f=normal} else if flip {f = -f}
                m.add(points[i],normalize(f),color,material,Float(x)/Float(width),Float(y)/Float(height))
                if x<width && y<height {
                    let j=first+UInt32(i),k=j+UInt32(stride)
                    side(j,j+1,k+1,k,flip)
                }
            }
        }
    }

    /// A rolled lip over an arbitrary centreline. Transport the profile
    /// between stations instead of restarting it at each change of slope.
    func cord(_ line:[V],_ radius:Float,_ color:V,_ mat:Float,_ n:Int,
              facet:V?=nil,flat:Float=1,loop:Bool=false) {
        let end=line.count-1
        let k=m.start
        var guide=facet
        for (i,p) in line.enumerated() {
            let a=normalize(line[i==end ? (loop ? 0:end):i+1]-line[i==0 ? (loop ? end:0):i-1])
            var x=guide ?? .zero
            if abs(dot(x,a))>0.998 || dot(x,x)<1e-7 {x=abs(a.y)<0.81 ? up:east}
            let y=normalize(cross(a,x))
            x=cross(y,a)
            guide=facet ?? x
            let s=m.start
            for j in 0..<n {
                let u=Float(j)*tau/Float(n)
                let d=x*(cos(u)*flat)+y*sin(u)
                let norm=normalize(x*(cos(u)/flat)+y*sin(u))
                m.add(p+radius*d,norm,color,mat)
            }
            if i>0 {bridge(s-UInt32(n),n)}
        }
        if loop {
            let s=m.start-UInt32(n)
            for j in 0..<UInt32(n) {
                let next=(j+1)%UInt32(n)
                m.face(s+j,s+next,k+next,k+j)
            }
        }
    }
    func outline(_ w:Float,_ h:Float,_ radius:Float,_ sides:Int)->[P] {
        let r=min(min(w,h)*0.49,radius)
        var list=[P]()
        for corner in 0..<4 {
            let c=P((corner==0 || corner==3 ? 1:-1)*(0.5*w-r),(corner<2 ? 1:-1)*(0.5*h-r))
            for i in 0...sides {
                let a=Float.pi*0.5*(Float(corner)+Float(i)/Float(sides))
                list.append(c+r*P(cos(a),sin(a)))
            }
        }
        return list
    }
    /// Pressed plate with an actual quarter-round fillet and flat caps.
    /// x,y are unit directions, z derives from their cross product.
    func stamp(_ o:V,_ x:V,_ y:V,_ size:V,_ r:Float,_ color:V,_ mat:Float,
               lip:Float=0.003,_ detail:Int?=nil) {
        let z=cross(x,y)
        if level==0 && detail==nil {m.block(o,x*size.x*0.5,y*size.y*0.5,z*size.z*0.5,color,mat);return}
        let corners=detail ?? steps(1,2,4,7)
        let ring=outline(size.x,size.y,r,corners),n=ring.count
        let radius=min(r,min(size.x,size.y)*0.49)
        let bevel=min(lip,min(radius*0.85,size.z*0.48))
        let rows=level>2 && corners>=3 ? 3:1
        for sign:Float in [-1,1] {
            let center=m.start
            m.add(o+z*(sign*size.z*0.5),z*sign,color,mat)
            for row in 0...rows {
                let a=Float.pi*0.5*Float(row)/Float(rows)
                let k=m.start
                for (i,d) in ring.enumerated() {
                    let axis=Float.pi*0.5*(Float(i/(corners+1))+Float(i%(corners+1))/Float(corners))
                    let side=x*cos(axis)+y*sin(axis)
                    let dir=z*sign*cos(a)+side*sin(a)
                    let p=o+x*d.x+y*d.y+z*(sign*(size.z*0.5-bevel))
                    m.add(p+bevel*(dir-side),dir,color,mat)
                    if row==0 {
                        let j=k+UInt32(i),l=k+UInt32((i+1)%n)
                        m.i += sign>0 ? [center,j,l]:[center,l,j]
                    }
                }
                if row>0 {bridge(k-UInt32(n),n,sign>0)}
                if row==rows && sign>0 {
                    let last=center-UInt32(n)
                    for j in 0..<n {
                        let u=UInt32(j),v=UInt32((j+1)%n)
                        m.face(last+u,last+v,k+v,k+u)
                    }
                }
            }
        }
    }
}
