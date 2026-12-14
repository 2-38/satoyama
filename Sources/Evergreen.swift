import Foundation
import simd

// The same 897 shoot curves as the distant optical mask. Keep two variants
// because the primary laterals droop, while young shoots grow towards light.
// Only the relative attachment points and lengths are shared between levels.
private enum SugiCrown {
    static let branches:[[Float]]=assetJSON("sugiShoots")
}
extension Mesh {
    func branchFan(_ level:Int,_ curved:Bool) {
        let white=V(repeating:1)
        let card=curved ? Sugi.near:Sugi.distant
        if level<2 {
            let base=start
            for a in card.vertices {
                add(V(a[0],a[1],a[2]),V(a[3],a[4],a[5]),white*(0.73+a[2]*0.37),18+a[6]*0.4,a[8],a[7])
            }
            for index in card.indices {i.append(base+index)}
            if level==0 {return}
        }
        // Linear interpolation to the first joint is shared with Nature.cedar,
        // so even a small secondary shoot stays attached during a gust.
        func sag(_ z:Float)->Float {
            if !curved {return z*0.048}
            if z<=0.34 {return z*(-0.040176129/0.34)}
            if z<=0.72 {return -0.040176129+(z-0.34)*(0.021107397/0.38)}
            return -0.019068732+(z-0.72)*(0.067068732/0.28)
        }
        func bent(_ v:V)->V {
            let z=v.z
            let fold=v.x*(0.075+0.18*z)-abs(v.x)*(0.10+0.19*sin(Float.pi*z+0.23))
            return V(v.x,0.75*(v.y-0.0347*z*z)+sag(z)+fold,z)
        }
        var rng=RNG(seed:1593)
        let close=level==3
        for (j,d) in SugiCrown.branches.enumerated() {
            let root=V(d[0],d[1],d[2]),mid=V(d[3],d[4],d[5]),tip=V(d[6],d[7],d[8])
            let a=bent(root),b=bent(tip)
            let r=d[9],s=d[10],lum=d[11]
            let main=j==0,wood=r>0.0025
            if level==1 && !main {continue}
            let delta=mid-(root+tip)*0.5
            func at(_ t:Float)->V {bent(root+(tip-root)*t+delta*(4*t*(1-t)))}
            let axis=normalize(b-a)
            let side=normalize(cross(abs(axis.y)<0.9 ? up:east,axis))
            let top=cross(axis,side)
            let l=length(b-a)
            let pale=(r>0.0016 ? 2.12:1.66)*lum*(0.84+0.36*mid.z)
            if main || (wood && close) {
                let segments=main ? (level==1 ? 3:12):4
                let col=V(0.32,0.24,0.15)*(0.43+lum)
                for k in 0..<segments {
                    let t=Float(k)/Float(segments),u=Float(k+1)/Float(segments)
                    let h:Float=main ? 1.32:1.11
                    rod(at(t),at(u),h*(r+(s-r)*t),h*(r+(s-r)*u),col,68,main ? 6:4)
                }
            }
            if level==1 {continue}
            let w:Float=close ? (wood ? 0.0021:0.0029):0.0078
            let light=V(1.16,1.056,0.94)*pale
            var angle=rng.r(0,tau)
            let lengthwise=2
            if !main {
                let crosswise=close ? 2:1
                for h in 0..<crosswise {
                    let theta=angle+Float(h)*1.57079633
                    let edge=top*sin(theta)+side*cos(theta)
                    let n=normalize(top+up*0.64+edge*0.34)
                    for row in 0...lengthwise {
                        let f=Float(row)/Float(lengthwise)
                        let spine=at(f), k=start
                        let span:Float=close ? 0.76+1.26*f-1.83*f*f:0.57+2.81*f-3.31*f*f
                        let shift=edge*(w*span)
                        let tint=light*(0.73+0.52*f)
                        add(spine-shift,n,tint,67,0,0.93)
                        add(spine+shift,n,tint,67,0,0.93)
                        if row>0 {face(k-2,k-1,k+1,k)}
                    }
                }
            }
            // In the nearest level narrow bundles resolve into independent
            // twisted, recurved blades with bright new tips.
            if !close {
                // The coarse leaves taper to the same silhouette. Four lifts
                // stop a medium-distance shoot reading as a flat triangle.
                for h in 0..<4 {
                    angle+=2.39996323
                    let f=0.155+0.162*Float(h)
                    let n=top*sin(angle)+side*cos(angle)
                    let off=cross(n,axis)*(0.0035+0.0014*sin(angle))
                    let p=at(f)
                    let tip=at(min(1,f+0.19))+n*0.0095+axis*0.0018
                    let k=start
                    let normal=normalize(n+up*0.43)
                    add(p-off,normal,light*0.89,67,0,0.95)
                    add(p+off,normal,light*0.83,67,0,0.95)
                    add(tip,normal,light*1.31,67,0,1)
                    i += [k,k+1,k+2]
                }
                continue
            }
            let count=max(3,Int(l*222))
            for k in 0..<count {
                angle+=2.39996323+rng.r(-0.15,0.15)
                let t=(Float(k)+rng.r(0.1,0.91))/Float(count)
                if (wood && t<0.23) || (main && t<0.16) {continue}
                let n=side*cos(angle)+top*sin(angle)
                let root=at(t)
                let rad=(1-0.34*smooth(0.83,1,t))*rng.r(0.77,1.21)
                let curl=rng.r(0.51,0.86)
                let blade=root+(axis*0.0066+n*(0.0095*curl))*rad
                let tip=blade+(axis*0.0053+n*(0.0032*curl))*rad
                let width=cross(n,axis)*(rng.r(0.0012,0.00207)*rad)
                let tone=light*(rng.r(0.81,1.28)*(1+0.18*n.y+0.12*t))
                let base=start
                let normal=normalize(n+top*0.43+up*0.32+axis*0.24)
                add(root-width,normal,tone*0.65,67,0,0.75)
                add(root+width,normal,tone*0.65,67,0,0.75)
                add(blade+width*0.69,normal,tone,67,0,0.96)
                add(blade-width*0.69,normal,tone,67,0,0.96)
                add(tip,normalize(normal+axis*0.52),tone*1.28,67,0,1)
                face(base,base+1,base+2,base+3)
                i += [base+2,base+3,base+4]
            }
        }
    }
}
