import simd
import Foundation

extension Mesh {
    func tussock(_ p:V,_ h:Float,_ color:V,_ angle:Float,_ ripe:Bool) {
        let z=dir(angle)
        fit(ripe ? .oat:.sward,p,cross(up,z)*h,up*h,z*h,color,
            size:h,bounds:h*(ripe ? 1.55:1.31),phase:angle,wind:h*0.063)
    }
    func sward(_ level:Int,_ ripe:Bool) {
        var rng=RNG(seed:ripe ? 716:263)
        let count=[7,12,22,31][level]
        for j in 0..<count {
            let theta=rng.r(-0.58,0.51)+Float(j)*2.39996
            let d=dir(theta),width=cross(up,d)
            let spread=rng.r(0.04,0.23)
            let root=d*spread
            let strength:Float=j<7 ? 1:rng.r(0.44,0.85)
            let height=rng.r(0.53,1.008)*strength
            let radius=rng.r(0.11,0.55)
            let flex=rng.r(0.12,0.685)*smooth(0.07,0.52,radius)
            let turn=rng.r(-0.81,0.88)
            let hand=rng.r(-0.136,0.14)
            let half=rng.r(0.013,0.029)*strength
            var c=V(rng.r(0.654,1.014),rng.r(0.804,1.025),rng.r(0.79,1.11))
            if j%9==8 || (ripe && j%9==1) {c=V(1.29,0.898,0.68)}
            if level==0 {
                let k=start
                let n=normalize(up-d*0.21)
                add(root-width*0.031,n,c*0.43,71,-1,0)
                add(root+width*0.031,n,c*0.43,71,1,0)
                add(root+d*radius+up*(height*(1-flex)),n,c,71,0,1)
                i += [k,k+1,k+2]
                continue
            }
            let rows=[0,2,5,9][level]
            let folds:UInt32=level==3 ? 3:2
            for k in 0...rows {
                let f=Float(k)/Float(rows)
                let lift=f*(1-flex*f*f)
                let twist=f*turn
                let center=root+d*(radius*f*f)+up*(height*lift)+width*(hand*f*f)
                let across=width*cos(twist)+d*sin(twist)
                let tangent=(d*radius+width*hand)*(2*f)+up*(height*(1-3*flex*f*f))
                let normal=normalize(cross(tangent,across))
                let span=half*(1.0+f*0.39-f*f*1.34)
                let tint=c*(0.41+0.64*sqrt(f))*(level==1 ? 1.15:1)
                let u=start
                for col in 0..<folds {
                    let a=2*Float(col)/Float(folds-1)-1
                    let pos=center+(across*a+normal*(abs(a)*0.32))*span
                    let n=normalize(normal+up*0.59-across*(0.18*a))
                    add(pos,n,tint,71,a,f)
                    if col>0 && k>0 {
                        let m=u+col
                        face(m-folds-1,m-folds,m,m-1)
                    }
                }
            }
        }
        guard ripe,level>0 else {return}
        let straw=V(1.189,1.031,1.27)
        for j in 0..<(level>1 ? 3:1) {
            let d=dir(Float(j)*2.4)
            let h:Float=1.1-0.179*Float(j)
            let a=d*0.087, b=a+up*h*0.74+d*0.083
            let c=b+up*0.33+d*0.107, tip=c+up*0.178+d*0.103
            let sides=level>1 ? 5:3
            rod(a,b,0.0061,0.0048,straw*0.6,72,sides)
            rod(b,c,0.0048,0.0035,straw*0.9,72,sides)
            rod(c,tip,0.0035,0.0022,straw,72,sides)
            if level==1 {continue}
            for k in 0..<19 {
                let f=Float(k)/19
                let outward=dir(Float(k)*2.4)
                let spread:Float=0.053-0.041*f
                let root=c+(tip-c)*f
                let end=root+outward*spread+(tip-c)*0.256
                let grain=V(1.39,1.01,1.23)*(0.82+f*0.4)
                if level==3 {
                    let center=root+(end-root)*0.51
                    rod(root,center,0.0023,0.0097,grain*0.72,72,4)
                    rod(center,end,0.0097,0.0019,grain,72,4)
                    rod(end,end+(end-root)*0.81,0.0014,0.00041,grain,72,3)
                } else {
                    let k=start
                    let w=cross(outward,up)*0.012
                    add(root-w,outward,grain*0.78,72)
                    add(root+w,outward,grain*0.78,72)
                    add(end,outward,grain,72)
                    i += [k,k+1,k+2]
                }
            }
        }
    }
}
