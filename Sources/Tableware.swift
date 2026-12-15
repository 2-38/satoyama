import Foundation
import simd

// A rendering sample of the accepted job, independent of the transcript.
// The saver can display it without knowing any words the two people used.
struct ServicePose:Codable {
    let phase:Int
    let meal:Bool
    let giving:Bool
    var elapsed:Float
    var valid:Bool {
        (((phase==8 || phase==2) && giving) || phase==3 || phase==4) && (0...500).contains(elapsed)
    }
    init?(_ w:World,_ a:Person,_ fraction:Float) {
        guard let c=w.council,c.meeting.rendezvous==nil,
              c.phase==2 || c.phase==3 || c.phase==8 || (c.phase==4 && w.tick-c.at<24),
              let id=a.identity,id==c.meeting.helper || id==c.meeting.receiver,
              !w.activeHazard,a.flee<w.tick else {return nil}
        giving=id==c.meeting.helper
        if (c.phase==2 || c.phase==8) && !giving {return nil}
        phase=c.phase
        meal=c.meeting.meal==true
        elapsed=max(0,Float(w.tick-c.at)+fraction)
    }

    // Older scenery exports kept only a numeric pose and one point in space.
    // They have no timing data. Do not keep showing a finished delivery.
    init?(legacy intent:String,point:V?) {
        switch intent {
        case "水を運ぶ","食事を運ぶ":phase=2;giving=true
        case "水を渡す","食事を渡す":phase=3;giving=true
        case "受け取る":phase=3;giving=false
        case "水を飲む","食事を味わう":phase=4;giving=false
        default:return nil
        }
        if phase != 2 && point==nil { return nil }
        elapsed=12
        meal=intent.hasPrefix("食事")
    }

    var showDish:Bool {giving ? (phase==2 || phase==3):phase==4}
    var taking:Float {
        if phase==8 {return smooth(0,5,elapsed)}
        if phase==3 && !giving {return smooth(1,11,elapsed)}
        if phase==4 {
            if giving {return 1-smooth(0,7.5,elapsed)}
            return 1-smooth(20,24,elapsed)
        }
        return 1
    }
    var grip:Float {
        if phase==8 {return smooth(6,11,elapsed)}
        if phase==3 && !giving {return smooth(9,17,elapsed)}
        if phase==4 {
            if giving {return 1-smooth(0,5,elapsed)}
            return 1-smooth(20,24,elapsed)
        }
        return 1
    }
    var tilt:Float {
        guard !meal && !giving && phase==4 else {return 0}
        return smooth(7,11,elapsed)*(1-smooth(15,19,elapsed))
    }
    // Wrist-to-rim offsets are in the pre-stature frame. The bowl is
    // supported from below and the cup is held against the outer wall.
    // Use a fixed physical size rather than resizing on the transfer frame.
    static let scale:Float=0.94
    func offset(_ relative:Float)->V {
        meal ? V(0.082,-0.0229,-0.075):V(0.068,-0.033,-0.018)*relative
    }
    static let carrying=V(0.116,1.13,0.265)
    static func localHold(_ a:Person,_ w:World)->V {
        let d=dir(a.heading)
        let p=carrying
        return w.footing(a.p)+(cross(up,d)*p.x+up*p.y+d*p.z)*(w.resident(a)?.stature(w.familyTime) ?? 1)
    }
}

// The walk solver can reverse a heading in a single tick at a counter.
// Ease only the two participants while rendering a delivery. No extra
// simulation ticks, changes to paths, or new state in saved games.
final class DeliveryMotion {
    private struct Focus {
        var heading:Float
        var position:P
        var pace:Float
        var nextAction:Double?
    }
    private var pair=[Int:Focus]()
    private var seed:UInt64?
    private var start:Int?
    private var clock:Double=0

    func readiness(_ id:Int)->Float {
        guard let began=pair[id]?.nextAction else {return 1}
        return smooth(0,6,Float(clock-began))
    }

    func sample(_ input:World,_ fraction:Float)->World {
        guard let c=input.council,c.meeting.rendezvous==nil,
              [1,8,2,3].contains(c.phase) || (c.phase==4 && input.tick-c.at<48),
              !input.activeHazard else {
            if !pair.isEmpty {pair.removeAll(keepingCapacity:true)}
            return input
        }
        let t=Double(input.tick)+Double(fraction)
        let dt=Float(t-clock)
        if dt<0 || dt>2.5 || seed != input.setting.seed || start != c.meeting.started {
            pair.removeAll(keepingCapacity:true)
        }
        clock=t;seed=input.setting.seed;start=c.meeting.started
        var output=input
        for (i,a) in input.people.enumerated() where a.species==0 {
            guard let id=a.identity,id==c.meeting.helper || id==c.meeting.receiver else {continue}
            guard a.atCup==nil,a.flee<input.tick,a.trip==nil else {pair[id]=nil;continue}
            var focus=Focus(heading:a.heading,position:a.p,pace:a.pace)
            if let last=pair[id],distance(last.position,a.p)<0.6 {
                let difference=a.heading-last.heading
                let angle=atan2(sin(difference),cos(difference))
                // Smooth turns across ±π.
                // Finish even a half-turn before the common hold.
                let step=0.42*dt
                if abs(angle)>step {
                    focus.heading=last.heading+copysign(step,angle)
                    output.people[i].heading=focus.heading
                }
                // The street can be projected sideways by up to a curb
                // when it becomes a city. Walk this short segment on
                // screen. Never interpolate a trip, hazard or teleport.
                let change=a.p-last.position
                let stride:Float=0.156*dt
                if length_squared(change)>stride*stride && Walkway.visible(last.position,a.p) {
                    focus.position=last.position+normalize(change)*stride
                    output.people[i].p=focus.position
                }
                // Let a walk swing settle as the actor turns to scoop.
                if (c.phase==8 || c.phase==3) && a.pace<last.pace-0.42*dt {
                    focus.pace=last.pace-0.42*dt
                    output.people[i].pace=focus.pace
                }
                if (a.intent=="ごはん" || a.intent=="水飲み") && a.pace<0.08 && distance(a.p,a.goal)<0.30 {
                    focus.nextAction=last.nextAction ?? t
                }
            }
            pair[id]=focus
        }
        return output
    }
}

extension Mesh {
    // The lower foot of the bowl is at 'o'. Turned profile rings make the
    // lacquer lip and foot read at both eye height and the table viewpoint.
    func servingDish(_ o:V,_ serving:ServicePose,_ relative:Float) {
        let first=v.count
        if !serving.meal {teaCup(o,serving.tilt,0.77,relative);return}
        riceBowl(o,serving)
        let center=base+rotate(o)
        for j in first..<v.count {v[j].p=F(center+(v[j].p.xyz-center)*relative,v[j].p.w)}
    }
    private func riceBowl(_ o:V,_ serving:ServicePose) {
        let old=base
        base+=rotate(o)
        let wood=rgb(0x7c3523)
        let inside=rgb(0xab4830)
        let n=28
        let rings:[(Float,Float,Float)]=[(0,0.047,0.047),(0.009,0.049,0.049),
            (0.014,0.064,0.064),(0.028,0.083,0.083),(0.045,0.094,0.094),
            (0.068,0.101,0.101),(0.079,0.102,0.102)]
        loft(rings.map{($0.0,$0.1,$0.2,0)},wood,7,n)
        rod(up*0.077,up*0.080,0.102,0.101,inside,7,n)
        let remaining:Float=serving.phase==4 ? 1-0.58*smooth(9,17,serving.elapsed):1
        oval(up*0.079,V(0.095,0.032*remaining,0.095),rgb(0xfcf0d2),9,18)
        for j in 0...6 {
            let d=dir(Float(j)*2.394)
            let h:Float=0.076+0.031*remaining
            let r:Float=0.025+0.008*Float(j)
            let garnish=rgb([0x9c4f2c,0x628343,0xda853b][j%3])
            oval(up*(h-0.005*Float(j)/6)+r*d,V(0.017,0.013,0.022)*remaining,garnish,4,8)
        }
        base=old
    }
}

extension Mesh {
    // An open coopered vessel. A solid cylinder capped at the water line
    // intersects the disk and leaves alternating wedges of wood and water.
    func waterBasin(_ o:V, _ guest:Person?, _ tick:Int, _ fraction:Float, _ detail:Bool) {
        if instanced {tubSurface(o,guest,tick,fraction);return}
        let count=detail ? 56:24
        let rings:[(r:Float,h:Float)] = [
            (0.108,0),(0.122,0.002),(0.125,0.01),(0.157,0.052),(0.171,0.078),
            (0.172,0.083),(0.168,0.087),(0.162,0.087),(0.159,0.084),(0.158,0.075),
            (0.137,0.045),(0.112,0.014)]
        for j in 1..<rings.count {
            let a=rings[j-1], b=rings[j]
            let k=start
            let tint=j<5 ? rgb(0x986339):j<9 ? rgb(0xcc985c):rgb(0x795136)
            for l in 0...count {
                let d=dir(Float(l)*tau/Float(count))
                let n=normalize(d*(b.h-a.h)-up*(b.r-a.r))
                let angle=Float(l)/Float(count)
                add(o+d*a.r+up*a.h,n,tint,46,angle,a.h)
                add(o+d*b.r+up*b.h,n,tint,46,angle,b.h)
                if l>0 {
                    let e=k+UInt32(2*l)
                    face(e-2,e,e+1,e-1)
                }
            }
        }
        var signal=V.zero
        var m:Float=45
        if let a=guest, a.species>0 {
            let motion=a.drinkingMotion(fraction)
            let tongue=LapStroke(a.species==2,a.animalScale(tick))
            let lip=a.p-P(o.x,o.z)+P(sin(a.heading),cos(a.heading))*(a.reach(tick)-0.095+tongue.foot)
            signal=V(lip.x,lip.y,motion.phase)
            m+=0.25*motion.ripple*(a.species==2 ? 0.57:1)
        }
        let disk=start
        let plane=o+up*0.075
        add(plane,up,signal,m,0,0)
        for l in 0..<count {
            let q=dir(Float(l)*tau/Float(count))*0.1581
            add(plane+q,up,signal,m,q.x,q.z)
            i += [disk,disk+1+UInt32(l),disk+1+UInt32((l+1)%count)]
        }
    }
}
