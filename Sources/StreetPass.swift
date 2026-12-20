import Foundation
import simd

// There is room for a single file on a town pavement. Agree on a
// continuous path back onto the pavement before stepping away from it.
struct StreetPass:Codable,Equatable {
    let start,end:P
    let began:Int
    private var row:Float {Walkway.row(start)}
    private var crossing:Bool {(start.y-row)*(end.y-row)<0}
    private var along:Int {max(1,Int(ceil(abs(start.x-end.x)/0.119)))}
    var duration:Int {crossing ? 25:14+along}
    var lane:Int {Paving.lane(start.x,Int(row/10))}
    func point(_ step:Int)->P {
        if step<=0 {return start}
        if step>=duration {return end}
        let t=Float(step)
        if crossing {return start+(end-start)*(t/25)}
        let offset=row+copysign(0.60,start.y-row)
        if step<7 {return P(start.x,start.y+(offset-start.y)*t/7)}
        if step<=7+along {
            return P(start.x+(end.x-start.x)*(t-7)/Float(along),offset)
        }
        return P(end.x,end.y+(offset-end.y)*Float(duration-step)/7)
    }
    // Keep the exit clear even while the walker is still at the far end.
    func near(_ p:P,_ margin:Float)->Bool {
        let lo=min(start.x,end.x),hi=max(start.x,end.x)
        if p.x<lo-margin || p.x>hi+margin || abs(p.y-row)>1.31+margin {return false}
        let lip=row+copysign(0.60,start.y-row)
        let lateral=crossing ? end.y:lip
        let q=P(start.x,min(max(p.y,min(start.y,lateral)),max(start.y,lateral)))
        if distance_squared(p,q)<margin*margin {return true}
        if crossing {return false}
        let finish=P(end.x,min(max(p.y,min(end.y,lip)),max(end.y,lip)))
        return distance_squared(p,finish)<margin*margin ||
               distance_squared(p,P(min(hi,max(lo,p.x)),lip))<margin*margin
    }
    func openToTraffic()->Bool {
        // Check the whole excursion, including a reversing vehicle.
        // Margin includes the C1 correction in MotorPose, the width of
        // shoulders and a complete step between two rendered frames.
        let j=lane
        for i in 0...duration+3 {
            let vehicle=Car(j,Float(began+i)*0.1)
            let q=point(min(i,duration))
            if abs(q.y-row)<1.225 && abs(q.x-vehicle.p.x)<3.15 {return false}
        }
        return true
    }
    func valid(_ now:Int,_ p:P)->Bool {
        guard began>=0,began<=now,began<=Int.max-64,abs(start.x)<=28.4,abs(end.x)<=28.4,
              abs(start.y)<=31.31,abs(end.y)<=31.31,start.x*end.x>0,
              abs(start.x)>5.13,abs(end.x)>5.13,Walkway.row(end)==row,
              (1.24...1.31).contains(abs(start.y-row)),(1.24...1.31).contains(abs(end.y-row)),
              abs(start.x-end.x)<4.3,!crossing || start.x==end.x,now-began<duration else {return false}
        return point(now-began+1)==p && openToTraffic()
    }
}

extension World {
    // Pick a reachable open part of the current street. Projecting a radial
    // escape vector onto a distant parallel street used to route the whole
    // population through the same single-file gap by the bridge.
    func clearStreet(_ a:Person,_ index:Int,_ source:P)->P {
        let row=Walkway.row(a.p)
        let side:Float=abs(row)==30 ? (row<0 ? 1:-1):(a.p.y<row ? -1:1)
        let margin=city ? side*1.28:side*0.96
        let origin=distance(source,a.p)
        var pick=P(copysign(7,a.p.x),row+margin)
        var best = -Float.infinity
        let n=a.identity ?? a.pet?.id ?? index
        for j in 0..<26 {
            let x=6.15+Float((n+j)%26)*0.86
            let point=P(copysign(x,a.p.x),row+margin)
            let walk=distance(point,a.p)
            let clearance=distance(point,source)-origin
            var value=min(6,clearance)-0.31*abs(walk-7)
            if clearance < -0.5 {value-=4}
            if abs(walk)<1.4 {value-=2}
            if value<=best {continue}
            for k in people.indices where index != k {
                let b=people[k]
                if distance_squared(b.p,point)<0.72*0.72 {value-=2}
                if b.flee>tick && distance_squared(b.goal,point)<0.79*0.79 {value-=5}
            }
            if value>best {pick=point;best=value}
        }
        return pick
    }

    func applyFootstep(_ a:inout Person,_ step:P,_ scale:Float) {
        a.pace=length(step)*10
        if a.pace<0.0001 {a.pace=0;return}
        let turn=atan2(step.x,step.y)-a.heading
        a.heading+=atan2(sin(turn),cos(turn))*0.46
        a.p+=step
        a.gait+=a.pace*(a.species==0 ? 0.524/scale:a.species==1 ? 1.32:1.70)
    }
    func finishStreetPass(_ a:inout Person,_ scale:Float) {
        guard let path=a.detour else {return}
        let frame=tick-path.began+1
        // In time lapse, integrate the same checked path to completion.
        // A pass already in flight at a speed change retains its own clock.
        let until=frame==1 && (season?.span ?? 1)>=600 ? path.duration:frame
        for f in frame...until {applyFootstep(&a,path.point(f)-a.p,scale)}
        a.p=path.point(until)
        if until>=path.duration {a.detour=nil}
    }
    func clearOfPassers(_ target:P,_ human:Bool)->Bool {
        for p in people {
            guard let route=p.detour else {continue}
            let d:Float=p.species==0 && human ? 0.52:0.475
            if route.near(target,d) {return false}
        }
        return true
    }

    func passIfClear(_ a:inout Person,_ j:Int,_ scale:Float)->Bool {
        let p=a.p,x=abs(p.x),r=Walkway.row(p)
        guard city,x>=5.24,x<=28.21,abs(p.y-r)>=1.25,abs(p.y-r)<=1.304,
              a.trip==nil,!busyWalking(a),a.atCup==nil,a.crossing==nil,a.flee<=tick,
              !activeHazard,gifts.isEmpty,a.intent != "二人で散歩",
              a.identity.map({!hasObligation($0)}) ?? true else {return false}
        let same=Walkway.row(a.goal)==r && p.x*a.goal.x>0
        let opposite=same && abs(a.goal.x)>5.16 && (p.y-r)*(a.goal.y-r)<0
        let sign:Float=(same && !opposite ? a.goal.x-p.x:-p.x)>0 ? 1:-1
        var blocked=false,nearby=[Int]()
        for k in people.indices where k != j {
            let b=people[k]
            if b.passage?.inside==true || Walkway.row(b.p) != r || b.p.x*p.x<0 {continue}
            if b.detour != nil {return false}
            let dx=(b.p.x-p.x)*sign
            if dx>(-0.65) && dx<4.81 {nearby.append(k)}
            if dx>0 && dx<1.13 && abs(b.p.y-p.y)<0.43 {blocked=true}
        }
        guard opposite || blocked else {return false}
        func available(_ route:StreetPass)->Bool {
            for k in nearby {
                let b=people[k]
                let gap:Float=a.species==0 && b.species==0 ? 0.52:0.475
                // Use the same margin for initial reservation and for every
                // subsequent step. Even a small discrepancy can make a
                // neighbour at the boundary walk into the reserved exit.
                if route.near(b.p,gap) {return false}
            }
            return route.openToTraffic()
        }
        if opposite,abs(r)<29.9 {
            let cross=StreetPass(start:p,end:P(p.x,r-copysign(1.28,p.y-r)),began:tick)
            if available(cross) {
                a.detour=cross;finishStreetPass(&a,scale);return true
            }
        }
        guard blocked,(!same || opposite || abs(a.goal.x-p.x)>0.79) else {return false}
        for i in 0...12 {
            let length:Float=1.13+Float(i)*0.25
            if same && !opposite && length>abs(a.goal.x-p.x)+0.47 {break}
            let end=P(p.x+length*sign,r+copysign(1.28,p.y-r))
            guard abs(end.x)>5.16,abs(end.x)<28.3 else {break}
            let arc=StreetPass(start:p,end:end,began:tick)
            if available(arc) {
                a.detour=arc;finishStreetPass(&a,scale);return true
            }
        }
        return false
    }
}
