import simd
import Foundation
let overview=Camera(center:V(0,-4,0),yaw:-0.51,pitch:0.78,radius:124)
extension Mesh {
    func diorama(_ coastal:Bool=false,_ basin:Bool=false,recordCedar:((P)->Void)?=nil){
        var rng=RNG(seed:311)
        let walnut=rgb(0xae7849), brass=rgb(0xd4aa68)
        if !basin {
        let first=v.count
        box(V(0,-2.25,0),V(72.72,2.76,72.72),walnut,2)
        dioramaBox=first..<v.count
        for side in 0..<4 {
            pose(.zero,Float(side)*Float.pi/2)
            for (y,w,h,col):(Float,Float,Float,V) in [(-3.58,36.52,0.18,bark),(-3.34,36.39,0.052,brass),(-1.12,36.47,0.075,brass),(-0.93,36.56,0.24,walnut)] {
                box(V(0,y,w-0.42),V(w*2,h,0.84),col,2)
            }
            for x:Float in [-35.6,35.6] {
                box(V(x,-2.22,36.39),V(0.58,2.1,0.063),brass,7)
                for y:Float in [-2.86,-1.56] { oval(V(x,y,36.44),V(0.083,0.083,0.045),bark,7) }
            }
            for j in -144..<144 {
                let x=Float(j)*0.25
                func height(_ x:Float)->Float{
                    let p=rotate(V(x,0,36))
                    return coastal ? beach(P(p.x,p.z)):ground(P(p.x,p.z))
                }
                quad(V(x,-1,36),V(x+0.25,-1,36),V(x+0.25,height(x+0.25),36),V(x,height(x),36),rgb(0x725339),19,south)
                let o=V(x,rng.r(-0.85,0.33),35.95)
                if !(coastal && side==2) && rng.r()<0.48 { oval(o,V(0.27,0.15,0.21)*rng.r(0.62,1.6),stone*rng.r(0.45,0.84),3,7,0.25) }
            }
        }
        }
        pose()
        let mouth=V(31,0.46,7)
        oval(mouth-up*0.23,V(1.41,0.085,1.43),rgb(0x100f0e))
        for j in 0..<22 {
            let d=dir(Float(j)*tau/22)
            oval(mouth+d*1.51,V(0.52,0.54,0.52)*rng.r(0.71,1.4),stone,3,10,0.23)
        }
        if basin {return}
        for _ in 0..<66 {
            let z=rng.r(-34,34), s:Float=rng.r()<0.5 ? -1:1
            let p=P(rng.r(31.7,33.55)*s,z)
            if coastal && p.y < -29 {continue}
            recordCedar?(p)
            cedar(pos(p),rng.r(4.2,9.3),&rng,false)
        }
        for _ in 0..<42 {
            let x=rng.r(-33,33), s:Float=rng.r()<0.5 ? -1:1
            if abs(x)<4.2 {continue}
            let p=P(x,rng.r(32.4,33.47)*s)
            if coastal && p.y < -29 {continue}
            recordCedar?(p)
            cedar(pos(p),rng.r(4,8.5),&rng,false)
        }
        for _ in 0..<1950 {
            var p=P(rng.r(-35.7,35.7),rng.r(30.8,35.7)*(rng.r()<0.5 ? -1:1))
            if rng.r()<0.5 { p=P(p.y,p.x) }
            if coastal && p.y < -29 {continue}
            if bank(p)<2 {continue}
            grasses(p,rng.r(0.16,0.48),&rng)
        }
    }
}
