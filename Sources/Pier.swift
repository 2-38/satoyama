import Foundation
import simd

extension Mesh {
    func pier(_ wide:Bool) {
        var rng=RNG(seed:124)
        for q in [V(5,0,-31.5),V(-11,0,-48)] {
            if wide && q.z < -40 {continue}
            let d:Float=q.z < -40 ? 1:-1
            let count=d<0 ? 48:18
            let wood=rgb(d<0 ? 0x906344:0x805638)
            let crossbeam=rgb(0x563522)
            let length=Float(count)*0.16
            let center=q+south*d*(length*0.5-0.08)
            for x:Float in [-1.11,0,1.11] {
                let p=center+V(x,0.282,0)
                extrusion(p,south*(length*0.503),up*0.112,east*0.092,0.008,crossbeam,85,2)
            }
            for j in 0..<count {
                let p=q+south*Float(j)*0.16*d
                // All the moving craft can come to within a few inches of
                // these faces. Keep the heavy fittings to the two flanks.
                let o=p+up*(0.518+rng.r(-0.0017,0.0017))
                fit(.board,o,-south*1.054,up,east*1.122,wood*rng.r(0.87,1.11),
                    size:0.296,bounds:1.47,phase:rng.r(0,tau))
                if j%6==1 || j==count-2 {
                    let last=j==count-2
                    let top=p+up*0.132
                    box(top,V(2.719,0.177,0.153),crossbeam,81)
                    for s:Float in [-1,1] {
                        let foot=p+east*1.28*s
                        fit(.mooring,foot,east*s,up,south,V(repeating:1),size:0.651,bounds:1.21,phase:rng.r(0,tau))
                        if j%12==1 && !last && d<0 {
                            fit(.buffer,foot,east*s,up,south,V(repeating:1),size:0.444,bounds:1.12)
                        }
                        if !last {
                            let end=min(Float(count-2-j),6)*0.16
                            let v=south*d*end+up*0.36
                            extrusion(foot+V(0.019*s,-0.031,d*end*0.5),v*0.51,east*0.041,
                                      normalize(cross(east,v))*0.054,0.003,crossbeam,85,1)
                        }
                    }
                }
            }
            if d<0 {cleatCoil(V(4.17,0.52,-37.36),0.78,&rng)}
        }
        guard !wide else {return}
        // The sill at the edge of the inlet has a level top. Dress
        // smaller stone blocks over its faces, including underwater.
        let quay=V(-11,0.507,-49.17)
        box(quay-up*0.719,V(8.462,1.329,3.563),rgb(0x6b6760),3)
        for j in 0..<12 {
            let z = -47.415-Float(j)*0.314
            let odd=j%2==1
            for k in 0..<(odd ? 17:16) {
                let ext=odd && (k==0 || k==16)
                let x:Float
                if ext {x=k==0 ? -15.033:-6.967}
                else {x = -15.163+(Float(k)+(odd ? 0:0.5))*0.5204}
                let p=V(x,0.472+rng.r(-0.002,0.002),z)
                let c=rgb(0x827567)*rng.r(0.879,1.142)
                fit(.quayside,p,east*(ext ? 0.488:1),up,south,c,
                    size:0.508,bounds:0.329,phase:rng.r(0,tau))
            }
        }
        for j in -1...2 {
            let offset:Float=j%2==0 ? 0:0.217
            let y=0.313-0.294*Float(2-j)
            for k in 0..<17 {
                let c=rgb(0x8d8379)*rng.r(0.68,1.14)
                let p=V(-15.17+Float(k)*0.494+offset,y,-47.431+rng.r(-0.022,0.024))
                fit(.quarry,p,east*0.263,up*0.156,south*0.189,c,size:0.467,bounds:0.447,phase:rng.r(0,tau),info:1)
            }
            for s:Float in [-1,1] {
                for k in 0..<7 {
                    let p=V(-11+4.219*s,y,-47.704-Float(k)*0.509-offset)
                    fit(.quarry,p,east*0.15,up*0.158,south*0.268,rgb(0x817567)*rng.r(0.63,1.08),
                        size:0.5,bounds:0.437,phase:rng.r(0,tau),info:1)
                }
            }
        }
        for (x,yaw) in [(Float(-13.042),Float.pi/2),(-8.907,Float.pi/2)] {
            pose(V(x,0.51,-49.66),yaw)
            workroom(x < -11,&rng)
            pose()
        }
        fit(.netting,V(-8.643,1.967,-48.014),east,up,south,V(repeating:1),size:2.26,bounds:2.15)
        for s:Float in [-1,1] {
            let post=V(-8.643+1.122*s,0.502,-48.008)
            rod(post,post+up*1.556,0.043,0.037,bark,85,15)
        }
        for (j,p) in [V(-13.942,0.51,-47.659),V(-13.338,0.51,-47.651),
                      V(-7.589,0.51,-47.568),V(-13.642,0.893,-47.643)].enumerated() {
            let z=dir(1.73*Float(j)+0.231)
            fit(.basket,p,cross(up,z),up,z,V(repeating:1),size:0.65,bounds:0.553,phase:Float(j)*1.354)
        }
        cleatCoil(V(-10.383,0.513,-47.842),1,&rng)
        for j in 0..<3 {
            let p=V(-11.674-0.31*Float(j),0.512,-47.763)
            fit(.freight,p,east,up,south,V(repeating:1),size:0.289,bounds:0.27,phase:Float(j+7))
        }
    }
    func stoneSlab(_ level:Int) {
        let c=V(repeating:Float(1))
        extrusion(.zero,east*0.257,up*0.037,south*0.154,0.008,c,113,[0,1,2,4][level])
    }
    func cleatCoil(_ p:V,_ scale:Float,_ rng:inout RNG) {
        let z=dir(rng.r(0,tau))
        fit(.coil,p,cross(up,z)*scale,up*scale,z*scale,V(repeating:1),
            size:0.654*scale,bounds:0.62*scale,phase:rng.r(0,tau))
    }
    func belayingPin(_ level:Int) {
        let size=[7,12,24,52][level],n=[2,6,15,38][level]
        let wood=rgb(0x6f4c35),iron=rgb(0x382f29)
        for j in 0...n {
            let y=Float(j)/Float(n)*1.883-0.98
            for k in 0..<size {
                let a=Float(k)/Float(size)*tau
                let direction=dir(a)
                let r=0.09+0.0024*sin(a*8+1.524*y)+0.003*cos(a*3-0.042*y)
                let p=up*y+direction*r
                let tide=0.44+0.56*smooth(-0.018,0.226,p.y+0.017*cos(6*a))
                let color=wood*(0.906+0.12*cos(a*13+0.211*y))*tide
                add(p,direction,color,85,a,y)
                if j>0 {
                    let b=start-1,e=b+1-(k+1==size ? UInt32(size):0)
                    face(b-UInt32(size),e-UInt32(size),e,b)
                }
            }
        }
        rod(up*0.893,up*0.907,0.089,0.086,rgb(0x967460),85,size)
        if level==0 {return}
        for h:Float in [0.334,0.84] {
            rod(up*(h-0.023),up*(h+0.023),0.098,0.098,iron,109,size)
            if level>=2 {
                for j in 0..<9 {
                    let a=dir(Float(j)*tau/9)
                    rod(up*h+0.091*a,up*h+0.105*a,0.0085,0.0077,iron,109,8)
                }
            }
        }
        let rope=rgb(0xb09364)
        let helix=(0...80).map { j->V in
            let u=Float(j)/80
            return dir(u*4*tau)*0.104+up*(0.647+0.117*u)
        }
        hawser(helix,0.0144,rope,level)
    }
    func dockRubber(_ level:Int) {
        let c=rgb(0x292621), centers=[8,12,24,40][level]
        let hub=V(0.234,0.267,0)
        deckEye(hub,east,0.218,0.067,c,111,centers,[5,9,12,18][level])
        if level>1 {
            for s:Float in [-1,1] {
                deckEye(hub+east*s*0.049,east,0.209,0.022,c,111,centers,10)
            }
            for j in 0..<(centers*2) {
                let a=Float(j)*tau/Float(centers*2)
                let d=V(0,cos(a),sin(a)), tangent=cross(east,d)
                let t=normalize(east+tangent*0.31)
                block(hub+d*0.28,t*0.038,d*0.006,normalize(cross(d,t))*0.006,c,111)
            }
        }
        for s:Float in [-1,1] {
            let v=south*0.086*s
            let line=[V(0,0.68,0)+v,V(0.176,0.564,0)+v,V(0.32,0.474,0)+v,V(0.284,0.389,0)+v,V(0.158,0.395,0)+v,V(0.116,0.553,0)+v,V(-0.034,0.692,0)+v]
            hawser(line,0.011,rgb(0xa38b6e),level)
        }
    }
    func laidCoil(_ level:Int) {
        let r:Float=0.0145
        let count=[32,79,174,252][level]
        var path=[V]()
        for j in 0...count {
            let u=Float(j)/Float(count),a=7*u*tau
            let radius=0.069+0.219*u
            let d=1+0.056*sin(3*a-0.24*u)
            let x=radius*cos(a)*d*1.13,z=radius*sin(a)*d
            path.append(V(x,r,z))
        }
        path.append(V(0.285,0.015,0.153))
        path.append(V(0.319,0.015,0.294))
        path.append(V(0.399,0.015,0.337))
        hawser(path,r,rgb(0xbb9e71),level)
    }
}
