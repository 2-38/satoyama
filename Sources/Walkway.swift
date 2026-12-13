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

extension Walkway {
    // Two corridors meet at a right angle. Clamping directly to the towpath
    // from the main street can shift the feet sideways by the width of a curb.
    static func turn(_ from:P,_ to:P)->P {
        let step:Float=0.156
        guard distance_squared(from,to)>step*step else {return to}
        let d=to-from
        let q=from+d*(step/length(d))
        if clear(q) {return q}
        let rowY=row(from)
        let corner=P(copysign(bankMax-0.012,from.x),rowY+copysign(crossLimit-0.012,abs(from.x)>bankMax ? to.y-rowY:from.y-rowY))
        let delta=corner-from
        return from + delta * min(1,step/max(length(delta),0.001))
    }
}

extension World {
    func joinPromenade(_ i:Int,_ next:P)->P {
        guard let c=council,c.meeting.plannedWalk==true,
              c.phase==12 || c.phase==13 || (c.complete && c.at==tick),
              people[i].flee<tick && !activeHazard else {return next}
        let m=c.meeting
        let walker=people[i].identity==m.helper || people[i].identity==m.receiver
        let old=people[i].p
        var q=walker ? Walkway.turn(old,next):next
        let inLane=city && abs(old.x)>5.16 && abs(old.x)<28.3 && abs(old.y)<1.15
        let leaving=inLane && abs(Car(old.x>0 ? 7:6,seconds).p.x-old.x)<5.45
        // A car can close the gap in a few steps. Leave a passing lane
        // early, while there is room for the whole return to the sidewalk.
        if leaving && walker {
            let side:Float=old.y<0 ? -1:1
            q.y=side*min(1.275,abs(old.y)+0.14)
            q.x=old.x+min(0.065,max(-0.065,q.x-old.x))
        }
        for k in people.indices where k != i && people[k].trip==nil {
            if !walker && people[k].identity != m.helper && people[k].identity != m.receiver {continue}
            let other=people[k].p
            if distance_squared(q,other)>=0.48*0.48 {continue}
            let gap=distance(old,other)
            if gap<0.01 || gap<=distance(q,other) {continue}
            let side=(old-other)/gap
            let edge=other+side*min(0.48,gap)
            let alt=q+side*max(0,dot(edge-q,side))
            if Walkway.clear(alt),distance_squared(alt,old)<=0.16*0.16,
               abs(alt.x)<5.16 || abs(alt.y)>=1.16 || !city {q=alt}
            else if !leaving && (abs(q.x)<5.16 || abs(old.y)>=1.16 || !city) {q=old}
        }
        if city && abs(q.x)>5.16 && abs(q.x)<28.3 && abs(q.y)<1.15 &&
            abs(Car(q.x>0 ? 7:6,seconds).p.x-q.x)<1.93 {return next}
        return q
    }
}
