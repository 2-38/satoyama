import Foundation
import simd

extension Mesh {
    // Insects and very small mammals are modelled in mm in a frame
    // at the joint. Transform into the world exactly once.
    func specimen(_ m:Mesh,_ size:Float,_ frame:simd_float3x3=matrix_identity_float3x3,_ pivot:V = .zero) {
        let k=start
        let metric=0.001*size
        v.reserveCapacity(v.count+m.v.count)
        for a in m.v {
            add((pivot+frame*a.p.xyz)*metric,frame*a.n.xyz,a.c.xyz,a.n.w,a.p.w,a.c.w)
        }
        i.reserveCapacity(i.count+m.i.count)
        for j in m.i {i.append(k+j)}
    }
    func strand(_ points:[V],_ a:Float,_ b:Float,_ tint:V,_ material:Float,_ sides:Int) {
        var axis=normalize(points[1]-points[0])
        var transverse=normalize(cross(axis,abs(axis.y)>0.95 ? east:up))
        let end=points.count-1
        for j in points.indices {
            let dir=points[min(end,j+1)]-points[max(0,j-1)]
            axis=normalize(dir)
            let vertical=normalize(cross(axis,transverse))
            transverse=cross(vertical,axis)
            let h=Float(j)/Float(end),r=a+(b-a)*h
            let slope=(a-b)/max(0.0001,length(dir)*Float(end))*(j==0 || j==end ? 1:2)
            for l in 0..<sides {
                let a=tau*Float(l)/Float(sides)
                let n=cos(a)*transverse+sin(a)*vertical
                let k=start,s=UInt32(sides)
                add(points[j]+n*r,normalize(n+slope*axis),tint,material,0,1)
                if j>0 {
                    let next=k+1-(l==sides-1 ? s:0)
                    face(k-s,next-s,next,k)
                }
            }
        }
    }
    func pipistrelle(_ a:Critter,_ size:Float,_ t:Float,_ dist:Float) {
        let level=dist<0.73*size ? 3:dist<1.8*size ? 2:dist<5.4*size ? 1:0
        let pose=BatStroke(t*2+Float(a.id),level)
        let pivot=V(0,22,0)
        let first=i.count
        specimen(BatStroke.coats[level],size,pose.axis,pivot)
        if level>=2 {pelt(first,"bat",size*0.099)}
        specimen(BatStroke.heads[level],size,pose.axis,pivot)
        let m=Mesh()
        for side:Float in [-1,1] {pose.half(m,side)}
        specimen(m,size,pose.axis,pivot)
    }
}

private struct BatStroke {
    let level:Int,axis:simd_float3x3
    let phase,lift,late,cup:Float
    static let coats=(0...3).map{fleece($0)}
    static let heads=(0...3).map{mask($0)}
    static let umber=rgb(0x604438),leather=rgb(0x493430),rib=rgb(0x57392c)
    init(_ t:Float,_ level:Int) {
        self.level=level
        phase=11*t
        lift=0.056+0.581*sin(phase)
        late=0.023+0.73*sin(phase-0.68)
        cup=1.92-1.34*cos(phase-0.68)
        let pitch=0.06*cos(phase+0.28),bank=0.112*sin(1.53*t)
        let x=east*cos(bank)+up*sin(bank)
        let y=up*cos(bank)-east*sin(bank)
        axis=simd_float3x3(x,y*cos(pitch)-south*sin(pitch),south*cos(pitch)+y*sin(pitch))
    }
    static func fleece(_ level:Int)->Mesh {
        let m=Mesh()
        let n=[8,14,28,40][level]
        let back:[(V,Float,Float)]=[
            (V(0,-0.51,-23),0.14,0.14),(V(0,-0.6,-21),3.3,2.63),
            (V(0,0,-15),5.78,5.39),(V(0,0,-9),7.44,6.95),
            (V(0,0,-2),8.96,7.66),(V(0,0,5),9.29,8.72),
            (V(0,0,10),8.84,8.33),(V(0,0.79,15),6.55,6.26),
            (V(0,1.05,19),2.03,2.7)]
        m.sweep(back,rgb(0x896750),9,n)
        m.oval(V(0,1,17.7),V(7.12,7.01,7.62),rgb(0x996e4d),9,n)
        for i in m.v.indices {
            let v=m.v[i],p=v.p.xyz
            let bib=smooth(-1,5,-p.y)*smooth(-20,5,p.z)
            let mask=smooth(18.5,24,p.z)*(1-smooth(2.89,5.75,p.y))
            let c=v.c.xyz+V(0.218,0.238,0.256)*bib-V(0.102,0.089,0.077)*mask
            m.v[i].c=F(c*(0.89+0.11*cos(1.34*p.x+sin(p.z*0.83))),v.c.w)
        }
        return m
    }
    static func muzzle(_ m:Mesh,_ n:Int) {
        // Cross-sections from cheeks to the cleft below the nostrils.
        let rows:[V]=[V(5.91,3.94,20.43),V(5.67,3.56,22.32),V(4.97,3.04,23.14),
                      V(4.86,2.91,24.23),V(4.53,2.77,25),V(4.29,2.16,26.1),V(3.87,2.11,26.82),
                      V(3.09,1.56,27.47),V(2.19,0.98,27.62),V(1.01,0.39,27.73),V(0.01,0.01,27.79)]
        let first=Int(m.start),cols=2*n
        for (j,s) in rows.enumerated() {
            let t=Float(j)/Float(rows.count-1)
            for k in 0..<cols {
                let a=Float(k)*tau/Float(cols),x=cos(a),y=sin(a)
                let cleft=exp(-x*x*38)*smooth(0.34,0.64,t)
                let f:Float=1+0.013*sin(16.0*a+3*t)
                let offset=0.22+0.18*sin(11*t)
                let p=V(s.x*x*f,s.y*y*f+offset-0.27*cleft,s.z-0.41*cleft)
                let tint=rgb(0x5f4336)*(0.97+0.1*y-0.34*cleft-0.07*sin(7*a+8*t))
                let i=m.start
                m.add(p,south,tint,94,Float(k)/Float(cols),t)
                if j>0 {
                    let q=UInt32(cols),b=i+1-(k==cols-1 ? q:0)
                    m.face(i-q,b-q,b,i)
                }
            }
        }
        for j in rows.indices {
            for k in 0..<cols {
                let i=first+j*cols+k
                let tangent=m.v[i+(k+1<cols ? 1:1-cols)].p.xyz-m.v[i+(k>0 ? -1:cols-1)].p.xyz
                let along=m.v[i+(j+1<rows.count ? cols:0)].p.xyz-m.v[i-(j==0 ? 0:cols)].p.xyz
                m.v[i].n=F(normalize(cross(tangent,along)),94)
            }
        }
        let lip=rgb(0x382019)
        m.sweep([(V(0,-1.84,20),4.46,2.03),(V(0,-2.41,22.51),4.09,1.73),
                 (V(0,-2.49,24.93),3.59,1.16),(V(0,-2.14,26.59),2.89,0.72),
                 (V(0,-2.12,26.84),1.96,0.49),(V(0,-2.12,27.03),0.07,0.04)],rgb(0x694537),9,n)
        for s:Float in [-1,1] {
            var mouth=[V]()
            for k in 0...24 {
                let u=Float(k)/24
                mouth.append(V(4.57*s*sin(u*1.56),-1.61-0.31*sin(5.26*u),27.12-4.39*u*u))
            }
            m.strand(mouth,0.164,0.031,lip,9,7)
            let c=V(s*1.96,1.27,27.09)
            let face=normalize(V(s*0.66,0.31,1))
            let x=normalize(cross(up,face))
            let y=cross(face,x)
            let profile=[P(0.026,-0.022),P(0.37,0.063),P(0.58,0.54),P(0.71,0.76),P(0.84,0.82),
                         P(0.98,0.79),P(1.09,0.59),P(1.28,0.034),P(1.49,-0.54)]
            for (j,r) in profile.enumerated() {
                let d=profile[min(j+1,profile.count-1)]-profile[max(j-1,0)]
                for k in 0..<n {
                    let a=tau*Float(k)/Float(n)
                    let v=cos(a)*x+(0.76*sin(a)-0.29*cos(a)*s)*y
                    let normal=normalize(d.x*face-d.y*v)
                    let tint=j<3 ? rgb(0x150e0c):rgb(0x6e493e)*(0.89+0.12*sin(a))
                    let i=m.start
                    m.add(c+r.x*v*0.76+r.y*face*0.78,normal,tint,94,cos(a)*r.x,sin(a)*r.x)
                    if j>0 {
                        let b=i+1-UInt32(k==n-1 ? n:0)
                        m.face(i-UInt32(n),b-UInt32(n),b,i)
                    }
                }
            }
        }
    }
    static func mask(_ level:Int)->Mesh {
        let m=Mesh()
        let n=[6,12,24,32][level]
        if level<2 {
            m.oval(V(0,-0.36,23.13),V(4.89,3.23,4.92),umber,9,n)
        } else {
            muzzle(m,n)
        }
        for s:Float in [-1,1] {
            let root=V(s*5.76,2.67,17.08)
            let eye=V(s*5.23,1.69,22.37)
            if level<2 {
                m.oval(root+V(2*s,3,0),V(3.1,5.66,1.58),umber,9,n)
                if level>0 {m.oval(eye,V(repeating:1.05),rgb(0x1c120f),22,n)}
                continue
            }
            let start=m.v.count
            m.birdEye(eye,V(s*0.79,0.18,0.74),up,0.876,rgb(0x502f25),rgb(0x492920))
            for j in start..<m.v.count {m.v[j].n.w=88}
            for j in 0..<15 {
                let x=Float(j)*0.22+0.087*sin(8.8*Float(j))
                let start=V(s*(2.37+0.77*sin(x)),-1.31+0.51*x,26.35-0.7*sin(x))
                let delta=V((2.11+2.84*sin(x*1.05))*s,1.56*(x-1.33),1.57+1.38*cos(x))*(0.91+0.29*sin(x*12))
                m.strand([start,start+delta*0.44+up*0.38,start+delta],0.048,0.011,rgb(0x917867),9,5)
            }
            let rows=n,cols=n+8
            let rim=rgb(0x916658)
            var edge=[V]()
            for j in 0...rows {
                let v=Float(j)/Float(rows)
                let width=2.43*(1-v)+3.03*pow(max(0,sin(v*Float.pi)),0.52)+0.157
                let center=root+V(s*(4.36*v-0.56*sin(5.8*v)),8.49*v,-4.18*v*v)
                for k in 0...cols {
                    let u=2*Float(k)/Float(cols)-1
                    let margin=smooth(0.87,1,abs(u))
                    let ripple=sin(v*67+u*3)
                    let fold=2.91*u*u+0.093*ripple-margin*0.44
                    let p=center+V(s*width*u,-0.045*u,fold-0.8*u)
                    let tint=leather+V(0.102,0.068,0.053)*(u*u+0.74*v+ripple*0.47)
                    let normal=normalize(V(-s*1.69*u,0.47-0.46*cos(v*67+u*3),1))
                    let i=m.start
                    m.add(p,normal,tint+(rim-tint)*(margin*0.68),87,0.5+0.5*u,v)
                    if k>0 && j>0 {
                        let d=UInt32(cols+1)
                        m.face(i-d-1,i-d,i,i-1)
                    }
                    if k==cols {edge.append(p)}
                }
            }
            m.strand(edge,0.4,0.17,rim,9,7)
            m.sweep([(root+south,1.11,0.91),(root+V(s*0.68,1.56,2.89),1.36,0.86),
                     (root+V(s*1.27,3.37,2.33),0.78,0.59),
                     (root+V(s*1.86,4.29,1.54),0.43,0.38),(root+V(s*2.41,4.69,1.22),0.04,0.04)],rgb(0xa9674e),9,13)
        }
        return m
    }
}

private extension BatStroke {
    func half(_ m:Mesh,_ s:Float) {
        let shoulder=V(6*s,1.02,10.19)
        let span=V(cos(lift)*s,sin(lift),0)
        let elbow=shoulder+span*18.25-south*12.36
        // Radius from elbow to wrist has a fixed length, independent of the stroke.
        let angle=0.53+0.072*cos(phase)
        let wrist=elbow+(cos(angle)*span+sin(angle)*south)*33.4
        let digit=V(cos(late)*s,sin(late),0)
        let foot=V(s*24.8,-3.44+1.53*sin(phase-1.21),-34.27)
        let hip=V(3.61*s,-0.16,-14.82)
        let root=V(0,-0.73,-19.7)
        let tail=V(0,-5.91+3.1*sin(phase-1.7),-54.32)
        let leg=hip+(foot-hip)*0.52+V(s*2.99,0,1.29)
        let flex=3.1+2.76*cos(phase-0.43)
        // Forefinger shares the leading edge. Digit 3 is the longest.
        let tips=[wrist+digit*29+south*3.5,wrist+digit*61.05-south*(12+flex),
                  wrist+digit*33.58-south*(39.21+flex),wrist+digit*3.1-south*(43+flex)]
        let joint=wrist+V(s*0.9,0.6,0.74)
        let thin=[3,4,8,12][level]
        let bone=Self.rib
        let leading=wrist-(wrist-shoulder)*0.48+V(0,1.06,0.54)
        let palm=wrist+(tips[3]-wrist)*0.485+V(0,0.84,0)
        // Solid borders carry the membrane through each bend. The two
        // sides of the elbow share three knots, as do the radius panels.
        panel(m,[shoulder,leading,wrist],[shoulder,elbow,wrist],0.64,0)
        panel(m,[shoulder,elbow,wrist], [hip,leg,foot],2.48,0)
        panel(m,[wrist,palm,tips[3]], [foot,foot,foot],1.38,3.2)
        panel(m,[root,(root+tail)*0.5,tail],[hip,leg,foot],1.41,3.61)
        var prev=[V]()
        for j in 0...3 {
            let tip=tips[j],q=tip-wrist
            let middle=j==3 ? palm:wrist+q*0.51+south*(j==0 ? 1.75:3.52)-up*(flex*0.16)
            let finger=[wrist,middle,tip]
            if j>0 {panel(m,finger,prev,1.24,j==1 ? 0.74:3.74)}
            if level>0 {
                m.strand(finger,0.81,0.121,bone,87,thin)
                if level>1 {m.oval(middle,V(repeating:0.61),bone,9,thin)}
            }
            prev=finger
        }
        if level==0 {return}
        m.strand([shoulder,elbow,wrist],2.59,0.81,bone,9,thin)
        m.strand([shoulder,leading,wrist],0.85,0.52,bone,9,thin)
        m.strand([hip,leg,foot],1.52,0.53,bone,9,thin)
        m.strand([root,tail],0.74,0.35,bone,9,thin)
        if level<2 {return}
        let claw=joint+digit*1.69+south*4.13
        m.strand([wrist,joint,claw],1.01,0.39,bone,9,thin)
        m.strand([claw,claw+V(0.34*s,0.4,0.94),claw+V(s,1.39,1)],0.51,0.04,rgb(0x9b7866),22,thin)
        for j in -2...2 {
            let end=foot+V(s*Float(j)*0.64,-0.91,-3.68+0.22*abs(Float(j)))
            m.strand([foot,end+up*0.34,end,end-south*0.7+up*0.32],0.31,0.036,bone,9,thin)
        }
    }
    // Rows run along the finger bones, columns span the space between
    // fingers. Constrain camber and fine creases to vanish at the bones.
    func panel(_ m:Mesh,_ left:[V],_ right:[V],_ depth:Float,_ notch:Float) {
        let cols=[2,4,12,32][level],rows=[2,6,14,40][level]
        let root=Int(m.start),step=cols+1
        let strength=cup*depth
        let c=Self.leather
        for j in 0...rows {
            let v=Float(j)/Float(rows)
            let k=j<rows/2 ? 0:1
            let dv=v*2-Float(k)
            let p=left[k]+(left[k+1]-left[k])*dv,q=right[k]+(right[k+1]-right[k])*dv
            let band=min(1,length(q-p)/21)
            for l in 0...cols {
                let u=Float(l)/Float(cols)
                let d=4*u*(1-u)
                let depth=sin(v*Float.pi)*d*band
                let rib=sin(u*48+v*2.6)+0.4*sin(83*u-0.9*v)
                let arch=depth*(strength+rib*0.196)
                let pos=p+(q-p)*u+up*arch+south*(v*v*v*notch*d*band)
                let tint=c*(0.846+0.154*d+0.143*v+0.036*rib*depth)
                m.add(pos,up,tint,87,u,v)
                if l>0 && j>0 {
                    let i=m.start-1,b=i-UInt32(step)
                    if !(j==1 && left[0]==right[0]) && !(l==cols && right[0]==right[1] && right[1]==right[2]) {m.i += [b-1,b,i]}
                    if !(j==rows && left[2]==right[2]) {m.i += [b-1,i,i-1]}
                }
            }
        }
        for j in 0...rows {
            for l in 0...cols {
                let k=root+j*step+l
                // At a shared tip, sample the neighbouring non-zero row.
                let offset=(j==0 && left[0]==right[0]) ? step:(j==rows && left[2]==right[2] ? -step:0)
                let x=m.v[k+offset+(l==cols ? 0:1)].p.xyz-m.v[k+offset-(l==0 ? 0:1)].p.xyz
                let z=m.v[k+(j==rows ? 0:step)].p.xyz-m.v[k-(j==0 ? 0:step)].p.xyz
                let d=cross(z,x)
                let normal=length_squared(d)>1e-13 ? normalize(d):up
                m.v[k].n=F(normal.y<0 ? -normal:normal,87)
            }
        }
    }
}
