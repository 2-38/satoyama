import simd
import Foundation

// A straight flight rises from just inside the door towards the back
// wall. Its head lies in the offset upper room, not at the right edge
// of the wider ground floor. All coordinates below are relative to the
// downstairs floor unless expressed via local(_:).
struct HouseStair {
    static let rise:Float=2.70
    static let steps=13
    static let riser=rise/Float(steps)
    static let going:Float=0.166
    static let half:Float=0.381
    static let nosing:Float=0.019
    static let start:Float=0.823
    static let end=start-Float(steps-1)*going
    static let x:Float=1.325
    static let clearance:Float=0.798

    let sign:Float
    let shift:V
    let entry:V
    init(_ s:RoomShell) {
        sign=s.hand
        shift=s.upper ? -V(-0.55*s.hand,Self.rise,-0.29):.zero
        entry=V(s.gate,0,1.02)
    }
    var top:V {V(sign*Self.x,Self.rise,-1.463)}
    var head:V {local(top)}
    func local(_ p:V)->V {p+shift}
    func edge(_ k:Int)->V {
        V(sign*Self.x,Float(k)*Self.riser,Self.start-Float(k-1)*Self.going)
    }
    // A little clearance on the wall side and space for a guard rail
    // at the room side. Use the same void in the slab and the floorboards.
    var well:V {local(V(sign*Self.x,Self.rise,0.5*(Self.start+Self.end)))}
    var back:Float {Self.end+shift.z}
    var front:Float {Self.start+shift.z+0.044}
    func clear(_ o:V,_ size:P)->Bool {
        let a=abs(o.x-well.x)
        return a>=Self.clearance/2+size.x/2+0.006 ||
            o.z-size.y/2>=front+0.055 || o.z+size.y/2<=back-0.042
    }

    // Project alternating flat soles onto the real riser edges. Leaving
    // reverses this trajectory. The ascending toes need the extra depth
    // on the uphill side, descending heels use the reverse offset.
    struct Motion {
        let center:V
        let gait,pace:Float
        let feet:StairSupport
    }
    func motion(_ time:Float,leaving:Bool)->Motion {
        let duration=RoomActivity.corridorTime(1)
        let approach=smooth(0.035,0.61,time)
        let s=sat((time-0.52)/(duration-0.77))*Float(Self.steps+2)
        let k=min(Self.steps+1,Int(s))
        let u=s-Float(k)
        func foot(_ j:Int)->V {
            if j<=0 {return V(sign*Self.x,0,entry.z)}
            if j>Self.steps {return top}
            return edge(j)+south*(leaving ? -0.072:0.048)
        }
        let support=foot(k),prior=foot(k-1),next=foot(k+1)
        var swing=prior+(next-prior)*smooth(0.321,0.969,u)
        // Rise before the first nosing and clear both treads while the
        // foot swings. Keep the heel on the board for the support phase.
        swing.y=prior.y+(next.y-prior.y)*smooth(0.003,0.403,u)
        swing.y+=0.049*sin(.pi*u)
        var o=(support+swing)*0.5
        o.x=entry.x+(o.x-entry.x)*approach
        o.y=min(support.y,swing.y)
        let direction:Float=leaving ? 1:-1
        func localFoot(_ p:V)->P {P((p.z-o.z)*direction,p.y-o.y)}
        let a=localFoot(support),b=localFoot(swing)
        let feet=StairSupport(left:k%2==0 ? a:b,right:k%2==0 ? b:a)
        let weight=smooth(0.14,0.72,s)*smooth(Float(Self.steps+2),Float(Self.steps+1),s)
        return Motion(center:local(o),gait:direction*s*Float.pi,pace:weight*0.72,feet:feet)
    }
}
