import Foundation
import simd

extension Mesh {
    // Gable facing the harbour, into the -X direction in the shed frame.
    // One sliding door is always open, revealing storage inside.
    func workroom(_ open:Bool,_ rng:inout RNG) {
        let eave:Float=open ? 2.14:2.297
        let rise:Float=open ? 0.71:0.94
        let span:Float=open ? 1.808:1.697
        let plank=rgb(open ? 0x775440:0x554438)
        let post=rgb(0x4f3627), faded=rgb(open ? 0xb2a183:0xad8863)
        let slate=rgb(open ? 0x656062:0x424945)
        let pale=rgb(0xcac4ad)
        ceramicRoof(eave,1.433,span,rise,slate,&rng)
        box(V(0,0.052,0),V(2.666,0.125,3.146),post,2)
        box(V(1.247,1.165,0),V(0.099,2.224,3.123),plank*0.62,2)
        for s:Float in [-1,1] {
            for x:Float in [-1.249,0,1.249] {
                box(V(x,eave/2,1.479*s),V(0.119,eave,0.115),post,2)
            }
            let p=V(-1.292,eave-0.046,0)
            if s<0 {box(p,V(0.113,0.153,3.242),post,2)}
            for j in 0..<16 {
                let x=Float(j)*0.158-1.185
                let q=V(x,eave/2,1.479*s)
                box(q,V(0.157,eave,0.064),plank*rng.r(0.8,1.16),2)
                box(q+V(0.078,0,s*0.036),V(0.014,eave,0.031),plank*0.83,2)
            }
            for j in 0...2 {
                let q=V(0,0.216+Float(j)*0.826,s*1.531)
                box(q,V(2.49,0.065,0.031),post,2)
            }
            // Rafters, sawn trim, soaked black end caps.
            let a=p+south*s*(span-0.063)
            let d=V(0,rise,-s*(span-0.063))
            for x:Float in [-1.407,1.407] {
                block(V(x,a.y,a.z)+d*0.5,east*0.039,d*0.51,normalize(cross(east,d))*0.093,faded,2)
            }
            let purlin=(p+d*0.5)+south*s*span
            box(V(0,purlin.y-0.129,purlin.z),V(2.932,0.126,0.124),post,2)
            for j in 0..<9 {
                let z=s*(Float(j)*0.171+0.086)
                let h=max(0.068,rise*(1-abs(z)/span))
                let center=up*(eave-0.072+h*0.484)+south*z
                for x:Float in [-1.232,1.232] {
                    box(center+east*x,V(0.063,h,0.169),faded*rng.r(0.873,1.09),2)
                }
            }
            for z:Float in [0.68,1.497] {
                box(V(-1.26,eave/2,z*s),V(0.134,eave,0.096),post,2)
            }
            for i in 0...4 {
                let z=s*(0.783+Float(i)*0.147)
                box(V(-1.216,eave*0.497,z),V(0.064,eave*0.987,0.146),plank*rng.r(0.82,1.18),2)
                box(V(-1.267,eave*0.497,z+0.069*s),V(0.041,eave*0.987,0.017),plank,2)
            }
            let offset:Float=open ? 1.008:0.341
            let w=V(-1.351,0.987,s*offset)
            box(w,V(0.035,1.831,0.669),post,2)
            for k in 0...4 {
                let d=V(-0.036,-0.294,Float(k)*0.118-0.236)
                box(w+d,V(0.041,1.16,0.115),plank*rng.r(0.87,1.17),2)
            }
            let glass=w+V(-0.036,0.571,0)
            box(glass,V(0.011,0.541,0.571),open ? rgb(0xd9a45f):rgb(0xd59445),5)
            for j in -2...2 {
                box(glass+V(-0.027,0,Float(j)*0.135),V(0.034,0.566,0.029),post,2)
            }
            for j in -1...1 {
                box(glass+V(-0.029,Float(j)*0.27,0),V(0.035,0.033,0.587),post,2)
            }
            for z:Float in [-0.316,0.316] {
                box(w+V(-0.039,0,z),V(0.041,1.811,0.041),post,2)
            }
            let grip=w+V(-0.077,0,-0.232*s)
            rod(grip,grip+up*0.158,0.011,0.011,rgb(0x302d26),7,9)
            for h:Float in [0.018,0.135] {
                let q=grip+up*h
                rod(q,q+east*0.026,0.011,0.014,rgb(0x332e29),7,7)
            }
        }
        box(V(-1.315,eave+0.275,0),V(0.083,0.692,0.091),post,2)
        box(V(-1.358,1.919,0),V(0.091,0.047,3.178),post,2)
        let lintel=V(-1.416,2.05,0)
        box(lintel,V(0.098,0.131,3.29),plank,2)
        if open {
            // Shade, shelves and fish boxes just inside the open doorway.
            box(V(0.788,0.979,0),V(0.109,1.899,2.866),bark*0.37,2)
            for row in 0...2 {
                let b=V(0.431,0.158+Float(row)*0.568,0)
                box(b,V(0.604,0.064,2.694),post,2)
                for j in -3...3 {
                    let d=b+V(-0.06,0.032,0.334*Float(j))
                    if j==1 && row==0 || j==0 && row==2 {continue}
                    if (j+row)%3 != 0 {
                        fit(.freight,d,south,up,-east,V(repeating:0.71),size:0.299,bounds:0.269)
                    } else {
                        let tint=row==0 ? V(0.346,0.532,0.419):V(0.268,0.511,0.531)
                        fit(.floatBall,d+up*0.167,east,up,south,tint,size:0.316,bounds:0.254)
                    }
                }
            }
            let p=V(-1.657,1.723,0.775)
            rod(p+up*0.212,p+up*0.374,0.005,0.005,bark,7,10)
            box(p+V(0.173,0.375,0),V(0.476,0.061,0.051),post,2)
            fit(.light,p,south*0.661,up*0.661,-east*0.661,rgb(0xf99c5b),size:0.365,bounds:0.29)
            for j in 0...3 {
                let p=V(-1.546,0.803+Float(j)*0.295,-1.224)
                let tint=rgb([0x317965,0x3b5f6b,0x71875d,0x317668][j])
                fit(.floatBall,p,south*0.78,up*0.78,-east*0.78,tint,size:0.268,bounds:0.237)
            }
            rod(V(-1.464,1.937,-1.211),V(-1.546,0.725,-1.224),0.011,0.011,rgb(0xc3a577),107)
        } else {
            for s:Float in [-1,1] {
                let q=V(-1.313,1.412,s*1.06)
                box(q,V(0.035,0.532,0.611),pale*0.85,5)
                for k in -2...2 {
                    box(q+V(-0.034,0,Float(k)*0.15),V(0.053,0.581,0.032),post,2)
                }
                for k in -1...1 {
                    box(q+V(-0.032,Float(k)*0.268,0),V(0.06,0.042,0.644),post,2)
                }
            }
        }
    }
}
