import Foundation
import simd

// The frontages share an orthogonal path network. The narrowest strip is the
// space left between the bank masonry and stone fences. Coordinates below are
// body-centre clearances for a 52 cm diameter walker, including nearby props.
enum Walkway {
    static let lampOffset:Float=1.94
    static let gardenLamp=P(-3.18,2.82)
    static let stepOffset:Float=3.21
    static let crossLimit:Float=1.30
    static let side:Float=1.257
    static let bankX:Float=3.96
    static let bankMin:Float=3.87,bankMax:Float=4.036
    static func row(_ p:P)->Float {round(p.y/10)*10}
    static func project(_ p:P,_ era:Int)->P {
        let r=row(p)
        let s:Float=p.x<0 ? -1:1
        let x=abs(p.x),z=p.y-r
        var edge=min(crossLimit,max(-crossLimit,z))
        if era>=4 && x>5.16 && x<28.3 {
            edge=(abs(r)==30 ? (r>0 ? -1:1):(z<0 ? -1:1))*max(side,abs(edge))
        }
        if abs(z)>crossLimit && x<=bankMax+0.61 {
            return P(s*max(bankMin,min(x,bankMax)),p.y)
        }
        return P(s*max(bankMin,x),r+edge)
    }
    static func clear(_ p:P)->Bool {
        let x=abs(p.x)
        return x>=bankMin-0.002 && (x<=bankMax+0.002 || abs(p.y-row(p))<=crossLimit+0.002)
    }
    static func visible(_ p:P,_ q:P)->Bool {
        if distance_squared(p,q)>0.96*0.96 || p.x*q.x<=0 {return false}
        for k in 0...8 {
            if !clear(p+(q-p)*Float(k)*0.125) {return false}
        }
        return true
    }
}
extension World {
    func faceToFace(_ i:Int,_ j:Int)->Bool {
        let a=people[i],b=people[j]
        guard Walkway.visible(a.p,b.p),distance(a.p,b.p)>0.49 else {return false}
        let d=normalize(b.p-a.p)
        return dot(P(sin(a.heading),cos(a.heading)),d)>0.95 && dot(P(sin(b.heading),cos(b.heading)),d)<(-0.95)
    }
}
