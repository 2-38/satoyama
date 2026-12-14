import simd
import Foundation

extension Mesh {
    // A bay tree is a cluster of branches in miniature. The crown width,
    // height and yaw are varied independently at each rooted occurrence.
    func headlandTree(_ level:Int,_ pine:Bool) {
        let lobes=pine ? 7:9
        let sides=[6,5,8,14][level]
        let rings=[3,3,5,7][level]
        let core=V(repeating:1)
        rod(-up*0.094,up*0.881,0.067,0.02,rgb(0x675142),117,level==0 ? 3:4+level*2)
        func crown(_ o:V,_ h:V,_ a:Float,_ gain:Float) {
            for r in 0...rings {
                let u=Float(r)/Float(rings)
                let y=2*u-1
                let width:Float
                if pine {width=r==0 ? 0:(level==0 ? 1.16:1.43)*pow(1-u,0.95)}
                else {width=pow(max(0,1-y*y),0.455)}
                for k in 0..<sides {
                    let angle=Float(k)*tau/Float(sides)+a
                    let d=dir(angle)
                    let uneven=1+0.148*sin(angle*3+a*2+u)+0.063*cos(9*angle+4*u)
                    let slope=0.143*sin(5*angle+2*a)
                    let p=o+h*(d*(width*uneven)+up*(y+slope*width))
                    let normal=normalize(d*(0.067+width)+up*(pine && y > -0.5 ? 0.629:y))
                    let n=start
                    let shade=(0.623+0.463*u)*(1+0.142*sin(16.12*angle+3.1*a))
                    add(p,normal,core*(shade*gain),115,angle,u)
                    if r>0 {
                        let b=n+1-(k==sides-1 ? UInt32(sides):0)
                        let c=UInt32(sides)
                        if r>1 {i+=[n-c,b-c,b]}
                        if r<rings {i+=[b,n,n-c]}
                    }
                }
            }
        }
        func sprays(_ center:V,_ span:V,_ turn:Float,_ n:Int) {
            // Low, overlapping fans project out of the sunlit side of the
            // bough. Units are relative to each bough, not to the bay.
            var rng=RNG(seed:24918+UInt64(turn*1000))
            for j in 0..<n {
                let a=turn+2.39996*Float(j)
                let d=dir(a),l=cross(up,d)
                let q=rng.r(-0.54,0.958)
                let horizon:Float=pine ? pow(0.5-0.5*q,0.88)*1.284:sqrt(1-q*q)
                let tip=d*horizon+up*q
                let vein=d*0.94+up*(pine ? -0.164:0.423)
                let end=center+span*(tip+vein*rng.r(0.036,0.273))
                let origin=center+span*(tip*0.55-up*0.12)
                let side=span*l*rng.r(0.122,0.291)
                let normal=normalize(up*rng.r(0.33,0.93)+d*0.449+l*rng.r(-0.41,0.41))
                let tint=V(1.036,1.029,0.921)*rng.r(0.738,1.31)*(1.047+0.233*q)
                let k=start
                let mid=origin+(end-origin)*0.61
                add(origin,normal,tint*0.56,115,0.18,0.34)
                add(mid-side,normal,tint*0.86,115,0.063,0.48)
                add(end,normalize(normal+d*0.45),tint,115,1,1)
                add(mid+side,normalize(normal+l*0.45),tint*0.895,115,0.844,0.7)
                face(k,k+1,k+2,k+3)
                if level==3 {
                    for sign:Float in [-1,1] {
                        for h in 0..<4 {
                            let advance=Float(h)*0.203+rng.r(0.036,0.198)
                            let startPoint=origin+(end-origin)*advance
                            let branch=startPoint+span*vein*rng.r(0.093,0.214)+side*(1.15-advance)*sign
                            let lift=normal*span*0.038
                            let k=start
                            add(startPoint,normal,tint*0.712,115,0.2,0.59)
                            add(branch,normal,tint*rng.r(0.891,1.13),115,0.571,1)
                            add(startPoint+span*vein*0.17+lift,normal,tint,115,1,0.93)
                            i+=[k,k+1,k+2]
                        }
                    }
                }
            }
        }
        if level==0 {
            let radius:Float=pine ? 1.218:1
            crown(up*0.563,V(radius,0.46,radius),0,0.966)
            return
        }
        crown(up*0.598,V(0.786,0.396,0.766),1.32,0.934)
        sprays(up*0.598,V(0.786,0.396,0.766),1.32,[0,2,50,164][level])
        for j in 0..<lobes {
            let v=Float(j)/Float(lobes)
            let angle=2.399*Float(j)
            let origin=up*(0.324+v*0.527)
            let q=origin+dir(angle)*(pine ? 0.514-0.346*v:0.572-0.158*v)+up*0.052
            let spread=pine ? 0.445-v*0.183:0.49-v*0.103
            if level>=2 {rod(origin,q,0.035,0.012,rgb(0x564933),117,4)}
            let size=V(spread,pine ? 0.155:0.197,spread*0.942)
            crown(q,size,angle,0.972+0.134*v)
            sprays(q,size,angle,[0,2,38,118][level])
            if level==3 {
                // Layered secondary tufts break up the skyline at the edge.
                for s:Float in [-1,1] {
                    let side=dir(angle+s*0.922)*spread*0.701
                    crown(q+side+up*0.035,size*0.583,angle+1.197*s,1.147)
                }
            }
        }
    }
    func strandRock(_ level:Int) {
        let n=[4,7,13,23][level],rows=[2,4,11,24][level]
        for j in 0...rows {
            let u=Float(j)/Float(rows),y=(u-0.5)*2
            let radius=pow(max(0.036,1-pow(abs(y),5)),0.157)*(1.031-0.103*y)
            for k in 0..<n {
                let a=tau*Float(k)/Float(n)
                let r=radius*(0.882+0.091*cos(4*a+0.143*y)+0.114*sin(7*a-0.324*y))
                let d=dir(a)
                let q=d*r
                let fracture=0.118*sin(16.814*y+2*q.z-q.x)
                let p=V(q.x-0.211*y+0.02*fracture,y+0.092*q.x+0.166*q.z,q.z+0.081*y)
                let grad=normalize(d+up*(0.232*d.x+y*pow(abs(y),6)*3+fracture))
                let base=start
                add(p,grad,V(repeating:0.854+u*0.172+fracture),116)
                if j>0 {
                    let b=base+1-(k==n-1 ? UInt32(n):0)
                    face(base-UInt32(n),b-UInt32(n),b,base)
                }
            }
        }
        for j in [0,rows] {
            let a=UInt32(n*j),top=start
            let h:Float=j>0 ? 1:-1
            add(V(-0.211*h,h,0.081*h),up*h,V(repeating:1),116)
            for k in 0..<n {i+=[top,a+UInt32(k),a+UInt32((k+1)%n)]}
        }
    }
}
