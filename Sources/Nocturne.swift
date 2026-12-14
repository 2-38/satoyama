import Foundation
import simd

// A beetle in flight. Each wing pair has its own shoulder and motion.
// The lantern is on the ventral surface. A dim spot at distance keeps
// the pulse readable where the thorax projects onto less than one pixel.
extension Mesh {
    func lampyrid(_ a:Critter,_ size:Float,_ phase:Float,_ dist:Float) {
        let scale=size*(a.female ? 1.16:1)
        let d=dist/scale
        let flash=0.05+0.95*pow(0.5+0.5*sin(phase),2.4)
        let pitch=0.44+0.13*cos(phase*1.213)
        let y=up*cos(pitch)-south*sin(pitch),z=up*sin(pitch)+south*cos(pitch)
        let frame=simd_float3x3(east,y,z)
        if d>1.93 {
            if d<7 {oval(z*0.002*scale,V(0.0022,0.0023,0.0059)*scale,rgb(0x1f1d1e),9,6)}
            let diameter:Float=min(0.006,0.00196+d*0.00032)
            let end=z*(-0.005*scale)
            oval(end,V(repeating:diameter*scale),rgb(0xbedf46)*flash,12,6)
            return
        }
        let level=d<0.18 ? 3:d<0.46 ? 2:d<0.97 ? 1:0
        let m=Mesh(),h=Mesh()
        let first=a.female ? 4:3
        Beetle.abdomen(m,level,first,flash)
        for side:Float in [-1,1] {
            Beetle.wing(m,h,side,level,phase)
        }
        specimen(Beetle.chests[level],scale,frame)
        specimen(m,scale,frame)
        if !h.i.isEmpty {
            if gauze==nil {
                let g=Mesh()
                g.base=base;g.right=right;g.forward=forward
                gauze=g
            }
            gauze?.base=base;gauze?.right=right;gauze?.forward=forward
            gauze?.specimen(h,scale*(0.93+0.14*(a.genes?[2] ?? 0.5)),frame)
        }
    }
}
private enum Beetle {
    static let chests=(0...3).map{chest($0)}
    static let shell=rgb(0x282326),limb=rgb(0x392f29)
    static func chest(_ level:Int)->Mesh {
        let m=Mesh()
        let n=[6,10,20,28][level]
        m.oval(V(0,0,1.69),V(1.79,1.39,2.76),shell,90,n)
        m.oval(V(0,-0.11,6.04),V(1.42,0.99,1.46),shell,90,n)
        // Pronotum. A rounded lip follows the same profile as the dark cross.
        let rows=n+2,cols=n*2
        let pigment=rgb(0xd35448)
        for j in 0...rows {
            let v=Float(j)/Float(rows),a=v*Float.pi
            let width=1.74*pow(max(0,sin(a)),0.47)+0.246
            let z=2.86+3.11*v
            for k in 0..<cols {
                let angle=tau*Float(k)/Float(cols),x=cos(angle),y=sin(angle)
                let p=V(x*width,0.17+y*(0.43+1.07*sin(a))+x*x*0.21,z)
                let norm=normalize(V(x,y*1.18,-cos(a)*0.67))
                let mask=abs(x)<0.171+0.086*sin(a) || (v>0.38 && v<0.57 && abs(x)<0.72-1.45*abs(v-0.465))
                let color=mask || y < -0.15 ? shell:pigment*(1.08-0.15*x*x)
                let i=m.start,w=UInt32(cols)
                m.add(p,norm,color,90,Float(k)/Float(cols),v)
                if j>0 {
                    let next=i+1-(k+1==cols ? w:0)
                    m.face(i-w,next-w,next,i)
                }
            }
        }
        if level==0 {return m}
        for s:Float in [-1,1] {
            m.oval(V(s*1.05,-0.118,6.55),V(0.78,0.87,0.93),rgb(0x24252b),91,n)
            m.strand([V(s*0.52,-0.15,7),V(s*0.8,-0.44,7.62),V(s*0.25,-0.65,7.82)],0.204,0.015,limb,90,8)
            let cl=[6,6,10,14][level]
            for j in 0..<11 {
                func segment(_ j:Int)->V {
                    let u=Float(j)/11
                    let p=V(0.54+u*3.67,0.18+sin(3.5*u)*0.92+u*1.19,6.84+u*3.79)
                    return p*V(s,1,1)
                }
                let a=segment(j),b=segment(j+1),c=a+(b-a)*0.79
                let r=0.122-Float(j)*0.0029
                m.strand([a,c,b],r*1.12,r*0.77,limb,90,cl)
                if level>1 {m.oval(c,V(repeating:r*1.04),shell,90,cl)}
            }
            for j in 0..<3 {
                let t=Float(j)
                let shoulder=V(s*(0.71+0.1*t),-0.67,3.57-1.61*t)
                let knee=shoulder+V(s*(1.84+0.37*t),-0.55-0.18*t,1.02-0.84*t)
                let ankle=knee+V(s*(0.46-0.26*t),-1.33-0.66*t,-1-0.91*t)
                let toe=ankle+V(s*0.51,-0.32-0.68*t,0.89-0.76*t)
                m.strand([shoulder,knee],0.22,0.168,limb,90,cl)
                m.strand([knee,ankle],0.144,0.083,shell,90,cl)
                m.strand([ankle,toe,toe+V(0,-0.32,-0.12)],0.084,0.029,limb,90,cl)
                for q in [knee,ankle] {m.oval(q,V(repeating:q==knee ? 0.176:0.093),shell,90,cl)}
            }
        }
        return m
    }
    static func abdomen(_ m:Mesh,_ level:Int,_ first:Int,_ flash:Float) {
        let angular=[6,10,24,48][level],rows=[2,3,5,7][level]
        let top=rgb(0x4b3d32)
        let power=rgb(0xddfb60)*(0.085+0.915*flash)
        let sizes:[Float]=[1.61,1.79,1.88,1.8,1.66,1.44,0.95,0.04]
        for j in 0..<7 {
            let lit=(first...4).contains(j)
            for k in 0...rows {
                let v=Float(k)/Float(rows)
                let w=sizes[j]+(sizes[j+1]-sizes[j])*v
                let r=w*(0.921+0.093*sin(v*Float.pi))
                let t=Float(j)+v
                let z=0.54-1.148*t
                for l in 0..<angular {
                    let a=tau*Float(l)/Float(angular),x=cos(a),y=sin(a)
                    let p=V(x*r,-0.18-0.016*t*t+y*r*0.711,z)
                    let i=m.start,d=UInt32(angular)
                    let vent=lit && y < 0.32 && k<rows
                    let n=normalize(V(x,y*1.3,0.146*cos(v*Float.pi)-0.014*t*t))
                    m.add(p,n,vent ? power:top*(0.67+0.166*y+0.142*sin(v*Float.pi)),vent ? 89:90,Float(l)/Float(angular),v)
                    if k>0 {
                        let b=i+1-(l+1==angular ? d:0)
                        m.face(i-d,b-d,b,i)
                    }
                }
            }
        }
    }
}

private extension Beetle {
    static func wing(_ m:Mesh,_ h:Mesh,_ side:Float,_ level:Int,_ phase:Float) {
        let beat=phase*23.4
        let shoulder=V(1.19*side,0.74,2.56)
        // Elytra stay lifted, leaving room for the downstroke.
        let hinge=0.49+0.065*sin(phase*2.6)
        let span=V(side*sin(hinge),0.57,-cos(hinge))*9.64
        let transverse=V(side*cos(hinge),0,sin(hinge))
        let rows=[4,10,24,38][level],cols=[3,6,18,26][level]
        for j in 0...rows {
            let v=Float(j)/Float(rows)
            let width=1.12*pow(max(0,sin(v*Float.pi)),0.32)+0.32*(1-v)+0.014
            for k in 0...cols {
                let x=Float(k)/Float(cols),u=x*2-1
                let rib=cos((u*4.1+0.13*v)*Float.pi)
                let p=shoulder+v*span+transverse*(width*u)+up*((1-u*u+0.068*rib)*width*0.59)
                let n=normalize(transverse*(u+0.37*sin(u*12.88))+up+south*0.47)
                let i=m.start,w=UInt32(cols+1)
                m.add(p,n,shell*(0.99+rib*0.16+0.21*u*u),90,x,v)
                if j>0 && k>0 {m.face(i-w-1,i-w,i,i-1)}
            }
        }
        if level==0 {return}
        let hinge2=V(1.28*side,0.31,1.97)
        func point(_ u:Float,_ v:Float)->V {
            let f=0.18+0.92*sin(beat-0.54*v+0.2*u)
            let ray=V(side*cos(f),sin(f),0)
            let width=3.62*pow(max(0,sin(Float.pi*v)),0.63)+0.075
            let arch=(0.37+0.31*cos(beat))*sin(Float.pi*u)*width
            let z=(0.38-u)*width-v*v*2.61
            return hinge2+ray*(11.92*v)+up*arch+south*z
        }
        for j in 0...rows {
            let v=Float(j)/Float(rows)
            for k in 0...cols {
                let u=Float(k)/Float(cols)
                let du=point(min(u+0.004,1),v)-point(max(0,u-0.004),v)
                let dv=point(u,min(v+0.004,1))-point(u,max(0,v-0.004))
                let n=normalize(side*cross(dv,du))
                let i=h.start,w=UInt32(cols+1)
                h.add(point(u,v),n,shell,92,u,v)
                if j>0 && k>0 {h.face(i-w-1,i-w,i,i-1)}
            }
        }
        let samples=rows/2
        for b in 0...6 {
            if level<2 && b%3 != 0 {continue}
            var path=[V]()
            for j in 0...samples {
                let u=Float(j)/Float(samples)
                let t=Float(b)/6
                let v=u*(1-0.42*t*t)
                let offset=t*(0.17+0.83*smooth(0.21,1,u))
                path.append(point(offset,v))
            }
            m.strand(path,b==0 ? 0.084:0.031,b==0 ? 0.032:0.01,rgb(0x716456),90,level==3 ? 7:4)
        }
    }
}
