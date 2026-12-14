import Foundation
import simd

extension Mesh {
    func timberBridge(_ rng:inout RNG) {
        for j in -21...21 {
            let x=Float(j)*0.156
            let y=floorY(P(x,0))
            let span=normalize(east-up*(0.018*x))
            fit(.board,V(x,y,0),span,cross(south,span),south,timber*rng.r(0.78,1.28),
                size:0.221,bounds:1.356,phase:Float(j)*2.717)
        }
        let wood=rgb(0x78472a)
        for sg:Float in [-1,1] {
            for j in -3...3 {
                let x=Float(j)*1.03
                let a=V(x,floorY(P(x,0)),sg*1.2)
                fit(.newel,a,east,up,south,wood,size:0.314,bounds:0.995,phase:x+sg)
                if j<3 {
                    let delta=V(1.03,floorY(P(x+1.03,0))-a.y,0)
                    let along=normalize(delta)
                    let n=cross(south,along)
                    for h:Float in [0.34,0.74] {
                        fit(.handrail,a+up*h,delta,n,south,timber,size:0.197,bounds:1.11,phase:2.6*x+h+sg)
                    }
                }
            }
            // The haunched bearers meet the lower face of the planks along
            // the same crown used by the simulation for foot contact.
            for j in -7..<7 {
                let x=Float(j)*0.48
                let a=V(x,floorY(P(x,0))-0.255,sg*1.056)
                let b=V(x+0.48,floorY(P(x+0.48,0))-0.255,sg*1.056)
                let axis=(b-a)*0.5
                let edge=normalize(cross(south,axis))
                extrusion((a+b)*0.5,axis*1.021,edge*0.13,south*0.103,0.007,wood,81,2)
            }
            for x:Float in [-2.059,0,2.059] {
                let a=V(x,floorY(P(x,0))-0.256,sg*1.046)
                extrusion(a,south*0.238,east*0.103,up*0.121,0.007,wood,81,2)
            }
        }
    }
    func bridgePlank(_ level:Int) {
        let white=V(repeating:1)
        let cuts=[1,4,16,52][level]
        let corners=[1,2,4,9][level]
        let width:Float=0.074,height:Float=0.064
        let radius:Float=0.0051
        let n=4*(corners+1)
        for j in 0...cuts {
            let t=Float(j)/Float(cuts)
            let z=1.277*(t*2-1)
            for k in 0..<n {
                let quadrant=k/(corners+1)
                let s=Float(k%(corners+1))/Float(corners)
                let a=(Float(quadrant)+s)*tau*0.25
                let d=V(cos(a),sin(a),0)
                let center=V(quadrant==0 || quadrant==3 ? 1:-1,quadrant<2 ? 1:-1,0)
                let ends:Float=j==0 || j==cuts ? 0.84:1
                let p=center*V(width-radius,height-radius,0)+d*(radius*ends)
                let k0=start
                add(p+V(0,-0.065,z),d,white,82,p.x,z)
                if j>0 {
                    let last=k0-UInt32(n)
                    let prev=k==0 ? last+UInt32(n-1):last-1
                    face(prev,last,k0,prev+UInt32(n))
                }
            }
        }
        for side:Float in [-1,1] {
            let a=side<0 ? 0:n*cuts
            let end=start
            for j in 0..<n {
                let p=v[a+j].p.xyz
                add(p,south*side,white*0.82,83,p.x,p.y)
            }
            for j in 1..<(n-1) {i += [end,end+UInt32(j),end+UInt32(j+1)]}
        }
        guard level>0 else {return}
        for sg:Float in [-1,1] {
            for x:Float in [-0.0371,0.0371] {
                let p=V(x,-0.0019,sg*(1.0473+x*0.39))
                let brass=V(0.23,0.174,0.111)
                rod(p-up*0.004,p+up*0.0013,0.012,0.01,V(repeating:0.051),84,[4,6,10,18][level])
                oval(p+up*0.001,V(0.0096,0.0028,0.0096),brass,84,[5,6,9,16][level],0.054)
            }
        }
    }
    func bridgeNewel(_ level:Int) {
        let verdigris=V(0.124,0.192,0.147),copper=V(0.446,0.228,0.103)
        let c=[0,1,3,8][level]
        extrusion(up*0.269,up*0.582,east*0.061,south*0.061,0.0078,V(repeating:0.88),85,c)
        for (y,h,r,col):(Float,Float,Float,V) in [
            (0.035,0.036,0.069,verdigris),(0.815,0.012,0.066,verdigris),
            (0.844,0.023,0.069,verdigris),(0.87,0.009,0.072,copper),(0.884,0.009,0.079,verdigris)] {
            extrusion(up*y,up*h,east*r,south*r,0.006,col,84,c)
        }
        let n=[6,10,18,29][level]
        rod(up*0.89,up*0.907,0.078,0.052,verdigris,84,n)
        if level<1 {return}
        oval(up*0.913,V(0.033,0.025,0.033),copper,84,n)
        for j in 0..<4 {
            let d=dir(tau*Float(j)/4),side=cross(up,d)
            for y:Float in [0.034,0.842] {
                for s:Float in [-1,1] {
                    let p=up*y+d*0.069+side*(s*0.038)
                    rod(p-d*0.005,p+d*0.002,0.0074,0.008,copper,84,n)
                    if level>=2 {
                        oval(p+d*0.002,V(repeating:0.006),copper,84,level==3 ? 12:7)
                    }
                }
            }
        }
    }
    func bridgeRail(_ level:Int) {
        let n=[8,16,36,72][level]
        let z=V(repeating:1.08)
        let metal=V(0.16,0.185,0.143)
        rod(east*0.041,east*0.959,0.0498,0.0498,z,81,n)
        for s:Float in [-1,1] {
            let root=east*(0.5+s*0.442)
            let d=east*(-s)
            rod(root-d*0.015,root+d*0.052,0.0577,0.0531,metal,84,n)
            if level>0 {
                for h:Float in [0.008,0.046] {
                    rod(root+d*h,root+d*(h+0.0062),0.0588,0.0588,metal*1.14,84,n)
                }
                for j in 0..<6 {
                    let a=tau*Float(j)/6
                    let p=root+d*0.029+(up*cos(a)+south*sin(a))*0.055
                    oval(p,V(repeating:0.0049),V(0.37,0.223,0.123),84,[4,5,8,13][level])
                }
            }
        }
    }
}
