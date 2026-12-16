import Foundation
import simd

// The 12 m shipping channel between both boards is authored, unlike
// the measured coastline behind it. Keep the same rim / bottom slab.
enum BayFloor {
    static let naruto=P(12.68,-41.68),isoya=P(-17.322,-42.86)
    static let y:Float = -0.665
    // Neighbouring resolutions share the metre boundaries. Skirts hide
    // the sub-centimetre vertical difference between their chord samples.
    static func grain(_ m:Mesh,_ level:Int) {
        let n=[4,28,76,208][level]
        let c=rgb(0xc4aa84),d=UInt32(n+1)
        for row in 0...n {
            for col in 0...n {
                let p=V(Float(col)/Float(n)-0.5,0,Float(row)/Float(n)-0.5)
                let i=m.start
                m.add(p,up,c,281)
                if row>0 && col>0 {
                    if (row+col)%2==0 {m.face(i-d-1,i-1,i,i-d)}
                    else {m.face(i-1,i,i-d,i-d-1)}
                }
            }
        }
        for i in 0..<4 {
            let z=V([0,1,0,-1][i],0,[1,0,-1,0][i])
            let x=cross(up,z)
            for j in 0...n {
                let p=z*0.5+x*(Float(j)/Float(n)-0.5)
                let k=m.start
                m.add(p,z,c,281)
                m.add(p-up*0.024,z,c,281)
                if j>0 {m.face(k-2,k-1,k+1,k)}
            }
        }
    }

    static func draw(_ m:Mesh,_ seed:UInt64) {
        guard m.instanced else {return}
        m.pose()
        let white=V(repeating:1)
        for row in 0..<12 {
            for col in 0..<72 {
                let point=V(Float(col)-35.5,y,-47.5+Float(row))
                m.fit(.baySand,point,east,up,south,white,size:0.724,bounds:0.72)
            }
        }
        var rng=RNG(seed:seed ^ 0x8c471fff)
        for center in [naruto,isoya] {
            for j in 0..<152 {
                let d=dir(Float(j)*2.399963)
                let r=sqrt(Float(j))*0.213
                let s=P(d.x,d.z)*r+center
                let p=V(s.x+rng.r(-0.067,0.067),y-0.0023,s.y+rng.r(-0.067,0.067))
                let z=dir(rng.r(0,tau))
                let k=rng.r(0.457,1.315)
                let tone=V(1.12,1.07,0.967)*rng.r(0.826,1.246)
                m.fit(.gravelBar,p,cross(up,z)*k,up*k,z*k,tone,size:0.079*k,bounds:0.431*k,phase:rng.r(0,tau))
            }
        }
    }
}
