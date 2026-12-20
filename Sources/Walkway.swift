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
    static let bridgeTurns:[P]=[0,4,-4,9,-9,16,-16,24,-24,36,-36,54,-54,72,-72].map {
        let angle=Float($0)*Float.pi/180
        return P(cos(angle),sin(angle))
    }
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
    static func visible(_ p:P,_ q:P,within limit:Float=0.96)->Bool {
        if distance_squared(p,q)>limit*limit || p.x*q.x<=0 {return false}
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

extension Walkway {
    // Follow a street to its end before changing pavements. A single car
    // turns around between x=7.4 and x=25.9. The apron at each end is
    // outside that sweep. A trip between rows still uses the bank.
    static func waypoint(_ p:P,_ goal:P,_ city:Bool)->P {
        let r=row(p),s:Float=p.x<0 ? -1:1
        let x=abs(p.x),end=abs(goal.x)
        let z=p.y-r
        let nextRow=row(goal)
        let vertical=nextRow != r || (end<=bankMax && abs(goal.y-r)>crossLimit)
        let lane:Float=z<0 ? -1:1
        let targetSide:Float=goal.y<r ? -1:1
        if city && x>5.16 && x<28.3 {
            if !vertical && end>5.16 && lane==targetSide {return goal}
            let around:Float = !vertical && end>5.16 && x+end>33.46 ? 28.55:4.87
            return P(s*around,r+lane*1.28)
        }
        if abs(z)>crossLimit+0.002 {
            let y=vertical ? goal.y : r+copysign(1.17,z)
            return P(s*bankX,y)
        }
        if vertical {
            if x<=bankMax {return P(s*bankX,goal.y)}
            return P(s*bankX,r+copysign(1.22,goal.y-r))
        }
        if city && end>5.16 && end<28.3 && z*targetSide<side {
            return P(x>28.3 ? 28.56*s:4.87*s,r+targetSide*1.28)
        }
        return goal
    }
    // A diagonal between two legal endpoints can still cut through
    // the fence. Check the actual crossing of the bank boundary.
    static func clearsCorner(_ p:P,_ q:P)->Bool {
        let a=abs(p.x),b=abs(q.x)
        if (a<=bankMax)==(b<=bankMax) {return true}
        let y=p.y+(q.y-p.y)*((bankMax-a)/(b-a))
        return abs(y-row(a>b ? p:q))<=crossLimit+0.0001
    }
    static let choices:[P]=[0,32,-32,61,-61,84,-84,97,-97,112,-112,128,-128].map{deg in
        let angle=Float(deg)*Float.pi/180
        return P(cos(angle),sin(angle))
    }
}

extension World {
    // A walker already on the bridge completes that crossing even if the
    // destination changes. Follow a single line and slow for a blocked exit.
    func crossBridge(_ a:inout Person,_ j:Int,_ sign:Float,_ scale:Float) {
        let lateral=0.51*sign-a.p.y
        let speed=0.136*sqrt(scale)
        let toward=normalize(P(sign,max(-0.85,min(0.85,lateral*4.5))))
        func stride(_ direction:P)->P {
            var room=speed
            for k in people.indices where j != k && people[k].passage?.inside != true {
                let other=people[k],dx=(other.p.x-a.p.x)*sign
                guard abs(dx)<1.6 else {continue}
                if other.crossing==sign && dx>0 {room=min(room,dx-0.79)}
                let delta=other.p-a.p
                let along=dot(delta,direction)
                guard along>0 else {continue}
                let dy=length_squared(delta-direction*along)
                let width:Float=a.species==0 && other.species==0 ? 0.52:0.475
                if dy<width*width {room=min(room,along-sqrt(width*width-dy))}
            }
            return direction*max(0,room)
        }
        var step=stride(toward)
        if length_squared(step)<0.02*0.02 && abs(lateral)>0.001 {
            let straight=stride(P(sign,0))
            if abs(straight.x)>abs(step.x) {step=straight}
        }
        // A person waiting beside the exit can overlap the intended line
        // without blocking its whole width. Stay on the same half of the
        // bridge while passing a shoulder at the end of the lane.
        if length_squared(step)<0.04*0.04 && abs(a.p.x)>3.12 {
            // At shoulder contact even a small component towards a
            // neighbour is blocked. Sample the tangent either side of
            // straight ahead, staying in this half of the bridge.
            for turnBy in Walkway.bridgeTurns {
                let turn=stride(turnBy*sign)
                let line=(a.p.y+turn.y)*sign
                if line>=0.125 && line<=0.86 && abs(turn.x)>abs(step.x) {step=turn}
            }
        }
        applyFootstep(&a,step,scale)
        if a.p.x*sign>=Walkway.bankMin {a.crossing=nil}
    }

    // There is room for only one person between the river wall and the
    // fences. Do not enter against a stream already on that section.
    // Resolve inherited conflicts towards the nearer end. Retain the
    // original destination and resume as soon as the mouth is clear.
    private func bankTurn(_ a:Person,_ next:P,_ goal:P)->P {
        let p=a.p
        guard abs(p.x)<5.16,abs(next.x)<=Walkway.bankMax+0.001,abs(p.y-goal.y)>0.15 else {return next}
        let row=Walkway.row(p)
        let travel:Float=goal.y>p.y ? 1:-1
        let inside=abs(p.y-row)>Walkway.crossLimit+0.002
        guard inside || abs(goal.y-row)>Walkway.crossLimit else {return next}
        let mouth=inside ? floor(p.y*0.1)*10+(travel>0 ? 0:10):row
        let start=(p.y-mouth)*travel
        var retreat=false
        for other in people where other.passage?.inside != true {
            let q=other.p
            guard q.x*p.x>0 else {continue}
            let d=(q.y-mouth)*travel
            if !inside && !busyWalking(a) && busyWalking(other) && d>=8.7 && d<11.35 && abs(q.x)<5.55 {
                let stop=other.goal.x*q.x<0 ? 0:other.goal.y
                if (stop-mouth)*travel<8.7 {retreat=true;break}
            }
            guard abs(q.x)<=Walkway.bankMax+0.02 else {continue}
            guard d>max(1.30,start+0.04),d<8.7 else {continue}
            if busyWalking(a) && busyWalking(other) {continue}
            let stop=other.goal.x*q.x<0 ? 0:other.goal.y
            if (stop-q.y)*travel>0.12 {continue}
            let prior=busyWalking(other) && !busyWalking(a)
            if busyWalking(a),council?.phase==12 || council?.phase==13,
                p.x*(council?.meeting.site.x ?? 0)>0,mouth==0,travel>0 {continue}
            if !inside && busyWalking(a) && d>2.4 {continue}
            if !inside || prior || (!busyWalking(a) && start+d<10) {
                retreat=true
                break
            }
        }
        if retreat {
            let x:Float=inside ? 3.96:4.95
            return P(copysign(x,p.x),mouth+travel*0.77)
        }
        return next
    }

    // Give someone already in motion room to turn or leave a narrow
    // passage. Keep the errand and its deadline; re-evaluate after one step.
    private func makeRoom(_ a:Person,_ j:Int)->P? {
        let p=a.p,x=abs(p.x),r=Walkway.row(p)
        guard !busyWalking(a),a.flee<tick else {return nil}
        // Only hold a line on the bank while a carrier cannot walk
        // the last stretch to the intake. Do not stop departing walkers.
        if city,r==0,x<4.48,let job=council,job.phase==1,job.meeting.item=="水",
           job.meeting.site.x*p.x>0,p.y*copysign(1,job.meeting.site.y)>0.58,
           let carrier=people.first(where:{$0.identity==job.meeting.helper}),
           distance_squared(carrier.p,job.meeting.site)<1.5*1.5,carrier.pace<0.36 {
            if abs(p.y)>=Walkway.crossLimit && a.goal.x*p.x>0 && (a.goal.y-p.y)*p.y>0 {return nil}
            let lane=copysign(Walkway.bankX,p.x)
            if x>Walkway.bankMax+0.02 {return P(lane,p.y)}
            return P(lane,copysign(max(2.09,abs(p.y)),p.y))
        }
        guard abs(p.y-r)<=1.302 else {return nil}
        // Wait off the line of the single-file exit, leaving the centre
        // of the junction open to the walker who is already committed.
        if city,x>4.47,x<=5.16,abs(p.y-r)<0.89 {
            for k in people.indices where k != j {
                let b=people[k]
                guard b.passage?.inside != true,p.x*b.p.x>0,abs(b.p.x)>5.16,abs(b.p.x)<5.76,
                      abs(b.p.y-r)<1.31,abs(b.p.y-r)>1.14,(p.y-r)*(b.p.y-r)>0,
                      abs(b.goal.x)<5.16 || b.p.x*b.goal.x<0 || Walkway.row(b.goal) != r else {continue}
                return P(copysign(4.63,p.x),r-copysign(0.16,b.p.y-r))
            }
        }
        for k in people.indices where k != j && people[k].passage?.inside != true {
            let other=people[k],q=other.p
            guard q.x*p.x>0,abs(q.x-p.x)<3.55,abs(q.y-r)<3.25 else {continue}
            let road=city && abs(q.x)>5.16 && abs(q.x)<28.3 && abs(q.y-r)<1.246
            if road && abs(p.x-q.x)<0.6 && (p.y-r)*(q.y-r)>=0 {
                return P(p.x+copysign(0.76,p.x-q.x),r+copysign(1.28,p.y-r))
            }
            guard busyWalking(other),other.crossing==nil,distance_squared(q,other.goal)>0.04 else {continue}
            let stop=other.goal.x*q.x<0 ? P(copysign(3.92,q.x),copysign(0.51,other.goal.x)):other.goal
            let route=Walkway.waypoint(q,stop,city)
            if other.intent=="水場へ" && distance_squared(stop,p)<0.72*0.72 && distance_squared(stop,q)<2.25*2.25 {
                return P(copysign(4.22,p.x),r+copysign(0.29,p.y-r))
            }
            if city && x>5.16 && x<28.3 {
                let side=q.y-r
                let out=abs(stop.x)>5.16 && Walkway.row(stop)==r && (stop.y-r)*(p.y-r)>0
                let dx=abs(out ? stop.x:route.x)-abs(q.x)
                if abs(dx)>0.12 && (x-abs(q.x))*dx>0 && abs(x-abs(out ? stop.x:route.x))<abs(dx)+3.55 &&
                   (out || (p.y-r)*side>0) {
                    return P(copysign(x+copysign(0.73,dx),p.x),r+copysign(1.28,p.y-r))
                }
            } else if x<5.16 && abs(p.y-r)>0.18 && abs(q.x)<7.86 {
                let entering=abs(stop.y-r)>1.30 && (p.y-r)*(stop.y-r)>0
                let leaving=abs(q.y-r)>1.30 && (p.y-r)*(q.y-r)>0
                if city && abs(q.x)>5.16 && (q.y-r)*(p.y-r)>0 && abs(route.x)<abs(q.x) {
                    return P(copysign(4.88,p.x),r-copysign(0.21,q.y-r))
                }
                if (entering || leaving) && abs(q.y-r)>0.2 {
                    return P(copysign(4.88,p.x),r-copysign(0.28,p.y-r))
                }
            }
        }
        return nil
    }

    // A direction takes precedence only while somebody is coming
    // from the narrower pavement. Wait clear of the end, then resume.
    private func pavementTurn(_ a:Person,_ next:P,_ goal:P)->P {
        let p=a.p,x=abs(p.x),r=Walkway.row(p)
        guard city,!busyWalking(a),x<11,abs(goal.x)>5.16,abs(goal.x)>x+0.04,abs(goal.y-r)>1.2,
              abs(p.y-r)<=1.31,Walkway.row(goal)==r,p.x*goal.x>0,
              x<=5.16 || (p.y-r)*(goal.y-r)>0 else {return next}
        let lane:Float=goal.y<r ? -1:1
        let apron=P(copysign(4.52,p.x),r)
        let crowded=people.count{other in
            other.passage?.inside != true && distance_squared(other.p,apron)<1.53*1.53
        }
        // Form a line on the pavement before the road narrows. A short,
        // oblique step at the corner can otherwise be rejected on both
        // sides: one neighbour at the edge and one against the kerb.
        if crowded>=3,x<=5.16,(p.y-r)*lane<Walkway.side {
            return P(copysign(min(4.46,x),p.x),r+lane*1.28)
        }
        if crowded>=7 {return next}
        for other in people where other.passage?.inside != true && p.x*other.p.x>0 && abs(other.p.x)>max(x+0.04,5.13) &&
            abs(other.p.x)<x+4.1 && abs(other.p.y-r-lane*1.28)<0.3 {
            let q=other.p
            let toward=other.goal.x*q.x<0 || abs(other.goal.x)<abs(q.x)-0.22 ||
                Walkway.row(other.goal) != r || (other.goal.y-r)*lane<0
            if !toward || other.atCup != nil {continue}
            // A plan to turn eventually is not an approaching pedestrian.
            // Judge nearby movement before giving up the whole pavement.
            if other.pace<0.03 && abs(q.x)>6.48 {continue}
            if other.pace>=0.03 && sin(other.heading)*q.x>0.15 {continue}
            if abs(q.x)>max(6.78,x+1.94) {continue}
            return P(copysign(4.70,p.x),r+lane*(x>5.16 ? 1.28:0.36))
        }
        return next
    }

    // Leave room for the people clearing the bridge and for a neighbour
    // carrying something through a crowded apron. A sidestep is still
    // subject to the same speed and space tests as a normal step.
    private func yieldAtCorner(_ a:Person,_ j:Int)->P? {
        let p=a.p
        guard abs(p.x)<12.85,abs(p.y-Walkway.row(p))<=1.30,a.flee<tick else {return nil}
        let duty=busyWalking(a)
        if duty && distance_squared(p,a.goal)<0.08*0.08 {return nil}
        for k in people.indices where k != j && people[k].passage?.inside != true && distance_squared(people[k].p,p)<1.22*1.22 {
            let other=people[k],q=other.p
            let toward:P
            if !duty && distance_squared(p,q)<0.45*0.45 {
                let away=p-q
                return Walkway.project(p+normalize(away+P(0.0001,0.0001))*0.68,era)
            }
            if city && abs(p.x)>5.16 {continue}
            if let sign=other.crossing {toward=P(sign,0)}
            else if !duty && busyWalking(other) && distance(q,other.goal)>0.25 {
                let target=q.x*other.goal.x<0 ? P(copysign(3.92,q.x),copysign(0.51,other.goal.x)):other.goal
                let d=Walkway.waypoint(q,target,city)-q
                if length(d)<0.03 {continue}
                toward=normalize(d)
            } else {continue}
            let along=dot(p-q,toward),axis=P(-toward.y,toward.x)
            let lateral=dot(p-q,axis)
            guard along>0,abs(lateral)<0.54 else {continue}
            var side=copysign(0.72,lateral)
            let ahead=q+toward*(along+0.29)
            if distance(Walkway.project(ahead+axis*side,era),ahead+axis*side)>0.18 {side = -side}
            return Walkway.project(ahead+axis*side,era)
        }
        return nil
    }

    // Wait at a distance for the same intake, leaving the junction clear.
    // Being in the queue cannot quench thirst.
    private func tapQueue(_ a:Person,_ j:Int,_ goal:P)->P? {
        guard !city,a.intent=="水飲み",abs(goal.x)<4.32,!busyWalking(a),
            a.p.x*goal.x>0,Walkway.row(a.p)==Walkway.row(goal),gifts.isEmpty else {return nil}
        let d=distance_squared(a.p,goal)
        let r=Walkway.row(goal)
        let sign:Float=goal.y<r ? -1:1
        var queue=0
        for k in people.indices where k != j && people[k].passage?.inside != true {
            let other=people[k]
            let waiting=other.intent=="水飲み" && !busyWalking(other)
            guard waiting || (busyWalking(other) && distance_squared(other.p,goal)<3*3),
                  distance_squared(other.goal,goal)<0.88*0.88 else {continue}
            let near=distance_squared(other.p,goal)
            if !waiting || near<d || (near==d && k<j) {queue+=1}
        }
        if queue==0 {return nil}
        return P(copysign(5.12+0.74*Float(queue),goal.x),r+sign*1.20)
    }

    // Keep the mouth of the single-file section open for a nearby pair.
    // Finish an ongoing passage, or wait on the wider part of the street
    // without acquiring a new goal or credit for the current errand.
    private func besidePromenade(_ a:Person)->P? {
        let p=a.p
        guard a.flee<tick,let job=council,job.phase==12 || job.phase==13,job.meeting.plannedWalk==true,
              abs(p.x)<5.65,p.x*job.meeting.site.x>0,p.y>0.42,p.y<9.35,!busyWalking(a),
              people.contains(where:{other in
                  busyWalking(other) && other.p.x*p.x>0 && abs(other.p.x)<6.8 &&
                  other.p.y>0 && other.p.y<8.85
              }) else {return nil}
        if p.y>1.30 && p.y<8.70 {
            let pairAhead=people.contains{busyWalking($0) && $0.p.x*p.x>0 && abs($0.p.x)<=4.06 && $0.p.y>p.y}
            return P(copysign(Walkway.bankX,p.x),pairAhead ? 0.84:9.20)
        }
        if p.y>=8.70 {return P(copysign(4.95,p.x),9.60)}
        return P(copysign(5.11,p.x),0.14)
    }

    // Require a free step and prefer an unoccupied path a little beyond
    // it. Avoid moving somebody else's feet to make room. Initial overlap
    // from an older save can shrink, but must not get worse.
    private func streetStep(_ a:Person,_ j:Int,_ dest:P,_ stride:Float)->P {
        let p=a.p
        let curb=Walkway.project(p,era)
        let recover=distance_squared(curb,p)>0.001*0.001
        let toward=(recover ? curb:dest)-p,d=length(toward)
        guard d>0.001 else {return .zero}
        let forward=toward/d,side=P(-forward.y,forward.x)
        let step=min(d,stride)
        var close=[Int]()
        var pressure=P.zero
        for k in people.indices where k != j && people[k].passage?.inside != true && distance_squared(p,people[k].p)<1.45*1.45 {
            close.append(k)
            let apart=p-people[k].p,gap=length(apart)
            if gap<0.73 && gap>0.00001 && !busyWalking(a) {
                pressure+=apart*((0.73-gap)/gap)*(busyWalking(people[k]) ? 4.9:2.1)
            }
        }
        var best=P.zero,score:Float = -0.064
        let facing=P(sin(a.heading),cos(a.heading))
        for turn in Walkway.choices {
            let unit=forward*turn.x+side*turn.y
            let raw=p+unit*step
            var q=Walkway.project(raw,era)
            if recover {
                guard turn.x>=0 else {continue}
                q=distance_squared(q,raw)<0.001*0.001 ? q:raw
            }
            let move=q-p,travel=length(move)
            if travel<0.001 || travel>step+0.0003 || max(abs(q.x),abs(q.y))>30.80 {continue}
            if city && !recover && abs(p.x)>5.16 && abs(p.x)<28.3 &&
               abs(move.x)<0.02 && abs(toward.x)>0.20 {continue}
            if !Walkway.clearsCorner(p,q) && Walkway.clear(p) {continue}
            var cost:Float=0,blocked=false
            for k in close {
                let other=people[k],delta=other.p-p,gap=length(delta)
                let size:Float=a.species==0 && other.species==0 ? 0.52:0.475
                let nearest=delta-move*sat(dot(delta,move)/(travel*travel))
                if length(nearest)<min(size,gap)-0.00001 {blocked=true;break}
                let view=move*(min(0.45,d)/travel)
                let along=dot(delta,view)
                if along>0 {
                    let ahead=length(delta-view*min(1,along/max(0.0001,length_squared(view))))
                    cost=max(cost,max(0,size+0.11-ahead)*2.3)
                }
            }
            if blocked {continue}
            if gifts.contains(where:{$0.rim==true && distance(q,$0.p)<min(distance(p,$0.p),a.species==0 ? 0.47:0.53)}) {continue}
            if !clearOfPassers(q,a.species==0) {continue}
            let value=dot(forward+facing*0.025+pressure,move)-step*cost
            if value>score {score=value;best=move}
            if value>step*0.985 {break}
        }
        return best
    }

    // Return false only for an actual stop, where the usual work, meals,
    // and other actions in World.step may proceed.
    func walkStreet(_ a:inout Person,_ j:Int,_ scale:Float)->Bool {
        let p=a.p
        let duty=busyWalking(a)
        if duty && (council?.phase==10 || council?.phase==0) {
            a.pace=0
            return true
        }
        if !duty && a.flee<=tick && gifts.isEmpty && abs(a.goal.x)<5.3 && abs(a.goal.y)<1.05 {
            // Keep both bridge exits clear. Fetch water at the raised
            // edge already used by couriers, then leave the intake.
            let tap=a.intent=="水飲み"
            let lip:Float=a.goal.y==0 ? (p.y<0 ? -1:1):copysign(1,a.goal.y)
            a.goal=P(copysign(tap ? 4.10:5.69+Float(j%6)*0.72,a.goal.x),lip*1.25)
        }
        if !duty && a.flee<=tick && gifts.isEmpty && a.intent=="水飲み" &&
           a.thirst<0.025 && distance(a.goal,p)<0.24 && abs(a.goal.x)<4.32 {
            a.intent="ひと休み"
            a.goal=P(copysign(5.81+Float(j%5)*0.78,p.x),Walkway.row(p)+copysign(1.25,p.y-Walkway.row(p)))
        }
        let crossing=p.x*a.goal.x<0
        if crossing && !hasBridge {a.pace=0;return true}
        let sign:Float=a.goal.x<0 ? -1:1
        let bridgeEntry=P(-sign*3.92,sign*0.51)
        var target=a.goal
        if abs(target.x)>Walkway.bankMax {
            let r=Walkway.row(target)
            target.y=r+min(1.297,max(-1.297,target.y-r))
        }
        var goal=crossing ? bridgeEntry:Walkway.project(target,era)
        var queue=false
        if city && crossing && !duty && abs(p.x)<6.2 && abs(p.y)<1.6 {
            let exit=P(sign*4.52,0)
            let crowded=people.count{other in
                other.passage?.inside != true && (other.crossing==sign || distance_squared(other.p,exit)<1.53*1.53)
            }
            if crowded>=7 {
                queue=true
                goal=P(copysign(6.15,p.x),copysign(1.28,p.y))
            }
        }
        if !queue && crossing && abs(p.x)<=4.04 && p.y*sign>0.27 && p.y*sign<0.84 {
            let occupied=people.contains{$0.crossing==sign && abs($0.p.x-p.x)<0.86}
            // Commit only when the walker can actually take the first
            // step. Otherwise keep queuing and allow a change of plan.
            if !occupied {
                var first=a
                first.crossing=sign
                crossBridge(&first,j,sign,scale)
                if (first.p.x-p.x)*sign>0.012 {a=first;return true}
            }
        }
        let stop:Float=duty ? 0.054:(gifts.isEmpty ? 0.18:0.29)
        var dest=Walkway.waypoint(p,goal,city)
        dest=bankTurn(a,dest,goal)
        dest=pavementTurn(a,dest,goal)
        if let aside=besidePromenade(a) {dest=aside}
        else if let room=makeRoom(a,j) {dest=room}
        else if let yielding=yieldAtCorner(a,j) {dest=yielding}
        else if let queue=tapQueue(a,j,goal) {dest=queue}
        else if !crossing && distance(p,goal)<stop {
            a.pace=0
            return false
        }
        let maxPace:Float=a.flee>tick ? 2.65:a.species==1 ? 1.58:1.08*sqrt(scale)
        let speed=min(maxPace,a.pace+(maxPace-a.pace)*0.55)
        var move=streetStep(a,j,dest,speed*0.1)
        // At a blocked outer turn the fence can rule out every step
        // toward the street. Try one step back into the junction. Keep
        // the destination and use the same swept clearance as usual.
        if length_squared(move)<0.003*0.003,abs(p.x)>Walkway.bankMax,abs(p.x)<5.16,
           abs(p.y-Walkway.row(p))>0.88,abs(dest.x)>5.35,p.x*dest.x>0,dest.y != Walkway.row(p) {
            move=streetStep(a,j,P(copysign(3.90,p.x),Walkway.row(p)),speed*0.1)
        }
        applyFootstep(&a,move,scale)
        return true
    }
}
