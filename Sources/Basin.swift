import Foundation
import simd

extension Mesh {
    func mountain(){
        box(V(0,-91,0),V(3048,145,3048),rgb(0xa67549),2)
        for j in 0...750 {
            for l in 0...750 {
                let p=P(-1500+Float(l)*4,-1500+Float(j)*4)
                let dx=Cone.height(p+P(2,0))-Cone.height(p-P(2,0))
                let dz=Cone.height(p+P(0,2))-Cone.height(p-P(0,2))
                let q=Cone.point(p),n=normalize(V(-dx,4,-dz))
                let k=start
                let grain=0.92+0.074*sin(p.x*0.14)*cos(p.y*0.074)
                add(q,n,V(grain,0,0),27)
                if l>0 && j>0 && !(p.x > -36 && p.x<=36 && p.y > -36 && p.y<=36) {face(k-752,k-751,k,k-1)}
            }
        }
        for s:Float in [-1,1] {
            for i in 0..<750 {
                let x=Float(i)*4-1500
                for (p,d) in [(P(x,1500*s),P(4,0)),(P(1500*s,x),P(0,4))] {
                    let a=Cone.point(p),b=Cone.point(p+d)
                    quad(a,b,V(b.x,-20,b.z),V(a.x,-20,a.z),stone,19)
                }
            }
            for y:Float in [-35,-136] {
                box(V(s*1524,y,0),V(1,4,3048),rgb(0xd7b574),7)
                box(V(0,y,s*1524),V(3048,4,1),rgb(0xd7b574),7)
            }
        }
        for (j,end) in [(0,202),(1,1326),(2,1137)] {
            for k in 29..<end {
                let p=Trail.path(j,Float(k)),q=Trail.path(j,Float(k+1))
                let d=j==2 ? P(2.06,0):P(0,2.06)
                quad(Cone.point(p-d)+up*0.16,Cone.point(q-d)+up*0.16,Cone.point(q+d)+up*0.16,Cone.point(p+d)+up*0.16,rgb(0xb99a68),3,up)
            }
        }
    }
    func hamlet(_ index:Int,_ stage:Int) {
        let hub=Trail.hubs[index]
        var rng=RNG(seed:UInt64(index*548+989))
        let road:Float=index>0 && index%2==0 ? 1:0
        for a in -4...4 {
            for b in -4...4 {
                let p=hub+P(Float(a)*31,Float(b)*31)
                if distance(p,hub)>120+Float(stage)*7 {continue}
                let col=rgb([0x9eaf49,0xa9a149,0x829a3e,0xb2b353,0x637936][Int(rng.r(0,5))])
                for j in 0...5 {
                    for l in 0...5 {
                        let q=p+P(Float(l)*5.94-14.85,Float(j)*5.94-14.85)
                        let k=start
                        add(Cone.point(q)+up*0.084,up,col*rng.r(0.91,1.03),3)
                        if l>0 && j>0 {face(k-7,k-6,k,k-1)}
                    }
                }
            }
        }
        for l in 0...max(1,stage*6+2) {
            let line=Float(l/2-1)*12
            let d:Float=l%2==0 ? 1:-1
            let q=hub+P(line*(1-road),line*road)
            let p=Trail.path(index,road==1 ? q.y:abs(q.x))+P(road,1-road)*d*10
            let o=Cone.point(p)
            if stage<0 {oval(o,V(4,1.5,3),stone,3,9,0.29);continue}
            let floors=stage>=3 ? 1+Int(rng.r(0,Float(stage))):1
            let h=Float(floors)*2.96
            pose(o,road*1.5708+(d>0 ? .pi:0))
            box(up*(h*0.5-0.9),V(7.1,h+1.8,5.3),rgb(0xd6bd94)*rng.r(0.72,1.08),3)
            for side:Float in [-1,1] {
                let slope=V(0,-1,1.72*side)
                block(up*(h+0.82)+south*1.72*side,east*4,slope,normalize(cross(east,slope))*0.14,rgb(0x515256),7)
                for y in 0..<floors {
                    for j in -2...2 {box(V(Float(j)*1.36,1.58+Float(y)*2.96,side*2.66),V(1.05,1.8,0.06),timber,5)}
                }
            }
            pose()
        }
    }
    func grove(_ x:Int,_ z:Int,_ close:Bool) {
        var rng=RNG(seed:UInt64((x+6)*2093+(z+6)*7683+9182))
        for _ in 0..<648 {
            let p=P(Float(x)*250+rng.r(4,246),Float(z)*250+rng.r(4,246))
            let q=Cone.point(p),h=rng.r(5,15)
            let green=rgb(rng.r()<0.4 ? 0x53683a:0x394e2e)*rng.r(0.72,1.18)
            let a=abs(p.y-37)
            if q.y<0.3 || q.y>133+27*sin(p.x*0.11) || Trail.clearing(p) || sin(p.x*0.017)+cos(p.y*0.021)<(-1.28) || (q.y<6 && a<145 && abs(p.x.truncatingRemainder(dividingBy:49))>2.4) || abs(p.x)<41 && abs(p.y)<41 {continue}
            if close {
                var local=RNG(seed:rng.seed)
                if local.r()<0.08 {maple(q,h*0.149,green,&local)} else {cedar(q,h,&local,true)}
            } else {
                let k=start
                let r=h*(0.31+0.083*sin(p.x))
                for d in [east,south,-east,-south] {add(q+d*r-up,normalize(d+up),green*0.67,4)}
                add(q+up*h,up,green,4)
                for l in 0..<4 {i += [k+UInt32(l),k+UInt32((l+1)%4),k+4]}
            }
        }
    }
}
