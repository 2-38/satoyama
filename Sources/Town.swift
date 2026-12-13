import simd
import Foundation

extension Mesh {
    func streets(_ era:Int) {
        let reach:Float=[12,21,21,30,30][era]
        let rows=[0,1,2,3,3][era]
        let asphalt=era>=3
        let paving=asphalt ? rgb(0x58595a):rgb(0xc1a17a)
        for s:Float in [-1,1] {
            for row in -rows...rows {
                let z=Float(row)*10
                let start:Float=row==0 ? 3.27:4
                if era>0 {
                    box(V(s*(reach+start)*0.5,0.564,z),V(reach-start,0.066,asphalt ? 3.16:2.26),paving,3)
                }
                if asphalt {
                    for j in 0..<10 {
                        box(V(s*(5.15+Float(j)*2.54),0.602,z),V(1.26,0.012,0.042),rgb(0xffeab1))
                    }
                    for side:Float in [-1,1] {
                        box(V(s*17,0.601,z+side*1.31),V(25.8,0.012,0.042),rgb(0xd5cfc3))
                        for x:Float in [5,13,22,29] {
                            let root=V(s*x,0.58,z+1.55*side)
                            rod(root,root+up*3.7,0.058,0.034,rgb(0x47494c),7)
                            let o=root+up*3.7
                            rod(o,o-south*side*0.72,0.047,0.035,rgb(0x47494c),7)
                            box(o-south*side*0.74,V(0.22,0.135,0.39),rgb(0xffd48a),6)
                        }
                    }
                }
            }
            if rows>0 {
                for j in 0...min(era,2) {
                    let x:Float=j==0 ? 4:Float(j)*9+3.5
                    box(V(x*s,0.549,0),V(j==0 ? 0.93:1.64,0.079,Float(rows)*20),paving,3)
                }
            }
        }
    }
    func traffic(_ t:Float) {
        for j in 0..<14 {
            let row=Float(j/2-3)*10, side:Float=j%2==0 ? -1:1
            let f=(t*3.7+Float(j)*7.8).truncatingRemainder(dividingBy:49)
            let d:Float=f<24.5 ? 1:-1
            let x=5.05+min(f,49-f)
            pose(V(x*side,0.61,row-0.71*side*d),side*d*Float.pi/2)
            let c=rgb([0x953b2f,0xe0d9ce,0x3b505e,0x97928f][j%4])
            box(V(0,0.39,0),V(1.01,0.42,2.27),c,7)
            box(V(0,0.716,-0.13),V(0.92,0.39,1.31),rgb(0x33485c),7)
            box(V(0,0.942,-0.13),V(0.976,0.069,1.4),c,7)
            for s:Float in [-1,1] {
                box(V(s*0.35,0.46,1.145),V(0.21,0.105,0.04),rgb(0xffe4b2),6)
                box(V(s*0.35,0.46,-1.145),V(0.21,0.105,0.04),rgb(0xe82211),6)
                for k:Float in [-1,1] {
                    let p=V(0.48*s,0.195,k*0.733)
                    rod(p-east*0.086,p+east*0.086,0.193,0.193,rgb(0x1d1e20),0,12)
                    rod(p,p+east*s*0.09,0.111,0.111,stone,7)
                }
            }
        }
        pose()
    }
}
