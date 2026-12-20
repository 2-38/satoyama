import Foundation
import simd

// Positions use metres. Only the occupant of a single rim slot may drink.
// Each visit stores the approach and contact clock across save/replay.
struct BowlVisit:Codable {
    var key:String
    var slot:P
    var start:Int
    var cupReturn:Bool?
    var hold=0
    var leaving:Int?
    var height:Float=0.075
}
extension Person {
    func animalScale(_ tick:Int)->Float {(species==1 ? 0.72:0.56)*(pet?.growth(tick) ?? 1)}
    func reach(_ tick:Int)->Float {
        if species==0 {return 0.46}
        let muzzle:Float=species==1 ? 0.62:0.55
        return muzzle*animalScale(tick)+0.095
    }
    // Rendering time lies between the last two simulation ticks. The first
    // recorded sip is at hold 7. Draw that lap at the same point for every
    // identity, including on replay. This has no effect on visits or thirst.
    func drinkingMotion(_ fraction:Float) -> (dip:Float, lap:Float, phase:Float, ripple:Float) {
        guard let visit=atCup else {return (0,0,0,0)}
        let sub=sat(fraction)-1
        let down=smooth(0,6,Float(visit.hold)+sub)
        let up=smooth(0,5,Float(visit.leaving ?? 0)+sub)
        let elapsed=Float(visit.hold-7+(visit.leaving ?? 0))+sub
        let phase=elapsed*(species==1 ? 2.34:2.51)
        let lap=0.5+0.5*cos(phase)
        let dip=down*(1-up)
        return (dip,lap*smooth(4.6,6.7,Float(visit.hold)+sub),phase,dip*smooth(-0.6,0.2,elapsed))
    }
}
extension World {
    func safeRim(_ p:P)->Bool {
        max(abs(p.x),abs(p.y))<30.7 && distance(p,Walkway.project(p,era))<0.02 &&
        floorY(p)>0.44 && distance(p,Walkway.gardenLamp)>0.62 &&
        !(abs(abs(p.x)-3.21)<0.58 && abs(abs(p.y)-1.91)<0.55)
    }
    func bowlPosition(_ anchor:P,target:String?)->P? {
        var best:P?,cost=Float.infinity
        let preferred=people.first{$0.actorKey==target && target != nil}
        let root=Walkway.project(anchor,era)
        for m in 0...9 {
            for i in 0..<24 {
                let angle=Float(i)*tau/24
                let p=Walkway.project(root+P(sin(angle),cos(angle))*Float(m)*0.19,era)
                if abs(p.x)<5.34 && abs(p.y)<1.13 {continue} // keep both bridge lanes open
                let d=distance(anchor,p)
                if d>=cost || d>(target==nil ? 4.1:1.8) || !safeRim(p) {continue}
                if gifts.contains(where:{distance($0.p,p)<1.18}) {continue}
                var score=d
                for a in people {
                    let gap=distance(p,a.p)
                    let limit:Float=a.actorKey==preferred?.actorKey ? max(0.43,a.reach(petTime)):0.57
                    if gap<limit {score=100;break}
                    score+=max(0,0.72-gap)*0.22
                }
                if score<cost && score<50 {best=p;cost=score}
            }
        }
        return best
    }
    func rimSlot(_ a:Person,_ p:P)->P? {
        let direction=atan2(a.p.x-p.x,a.p.y-p.y)
        for i in 0..<24 {
            let angle=direction+Float((i+1)/2)*(i%2==0 ? 1:-1)*tau/24
            let q=p+P(sin(angle),cos(angle))*a.reach(petTime)
            if !safeRim(q) || abs(floorY(p)-floorY(q))>0.052 {continue}
            if people.contains(where:{$0.actorKey != a.actorKey && distance($0.p,q)<0.48}) {continue}
            let line=q-a.p
            if length(line)>0.04 {
                let u=sat(dot(p-a.p,line)/length_squared(line))
                if distance(a.p+line*u,p)<min(0.33,a.reach(petTime)-0.02) {continue}
                if (1...6).contains(where:{!safeRim(a.p+line*(Float($0)/6))}) {continue}
            }
            return q
        }
        return nil
    }
    func eligible(_ a:Person)->Bool {
        a.detour==nil && a.passage==nil && a.actorKey != nil && a.crossing==nil && a.trip==nil && a.flee<tick && !busyWalking(a) &&
        (resident(a)?.age(familyTime) ?? 20)>=12 && (a.species==0 || a.animalScale(petTime)>0.35)
    }
    mutating func reserveRims(){
        for g in gifts where g.rim==true {
            guard let key=g.name,water>0.1,!activeHazard,tick-g.tick<149,
                  !people.contains(where:{$0.atCup?.key==key}) else {continue}
            var choice:Int?,slot=P.zero,best:Float=10
            for j in people.indices {
                let a=people[j],d=distance(g.p,a.p)
                if a.atCup != nil || d>2.45 || a.thirst<0.12 || !eligible(a) {continue}
                if sips?.contains(where:{$0.request==key && $0.actor==a.actorKey})==true {continue}
                let score=d-a.thirst+(g.recipient==a.actorKey ? -4:0)
                if score<best,let q=rimSlot(a,g.p) {choice=j;slot=q;best=score}
            }
            if let j=choice {people[j].atCup=BowlVisit(key:key,slot:slot,start:tick,cupReturn:people[j].species==0 ? g.cupReturn:nil)}
        }
    }
    mutating func visitBowl(_ a:inout Person)->Bool {
        guard var visit=a.atCup else {return false}
        guard let gift=gifts.first(where:{$0.rim==true && $0.name==visit.key}),
              let actor=a.actorKey,eligible(a),!activeHazard,tick-visit.start<74 || visit.cupReturn==true && visit.leaving != nil else {
            a.atCup=nil;a.next=tick;return false
        }
        let p=gift.p
        a.intent="水飲み";a.goal=visit.slot;a.next=tick+1
        let resting=distance(a.p,visit.slot)<0.025
        let q=(resting ? p:visit.slot)-a.p
        let delta=atan2(q.x,q.y)-a.heading
        a.heading+=atan2(sin(delta),cos(delta))*0.58
        if !resting {
            let next=a.p+normalize(q)*min(0.10,length(q))
            if !safeRim(next) || people.contains(where:{$0.actorKey != a.actorKey && distance($0.p,next)<0.42}) {
                a.pace=0
            } else {
                a.pace=distance(a.p,next)*10;a.p=next;a.gait+=a.pace*0.55
            }
        } else {
            a.pace=0
            let facing=P(sin(a.heading),cos(a.heading))
            let lip=a.p+facing*(a.reach(petTime)-0.095)
            let height=0.075+floorY(p)-floorY(a.p)
            let contact=distance(lip,p)<0.128 && height>0.02 && height<0.131 &&
                !people.contains(where:{$0.actorKey != a.actorKey && distance($0.p,p)<0.37})
            if let elapsed=visit.leaving {
                visit.leaving=elapsed+1
                if elapsed>=(visit.cupReturn==true ? 22:5) {
                    a.atCup=nil;a.next=tick+19;a.intent="散歩"
                    a.goal=Walkway.project(a.p-facing*1.2,era)
                    return true
                }
            } else if contact {
                visit.hold+=1;visit.height=height
                if visit.hold>=(a.species==0 ? 17:7) && water>0.1 {
                    let before=a.thirst
                    a.thirst=max(0,before-0.04)
                    var list=sips ?? []
                    if let i=list.lastIndex(where:{$0.actor==actor && $0.request==visit.key}) {
                        list[i].after=a.thirst
                    } else {
                        list.append(Sip(request:visit.key,actor:actor,tick:tick,before:before,after:a.thirst,selected:true))
                        if list.count>128 {list.removeFirst()}
                    }
                    sips=list
                    if a.thirst==0 {visit.leaving=0}
                }
            } else {visit.hold=0}
        }
        a.atCup=visit
        return true
    }
    func avoidRims(_ a:inout Person){
        for g in gifts where g.rim==true {
            let q=a.p-g.p
            let gap:Float=a.species==0 ? 0.47:0.53
            if length(q)<gap {
                let away=normalize(q+P(0.0001,0))
                let candidate=Walkway.project(g.p+away*gap,era)
                if distance(candidate,g.p)>gap-0.04 {a.p=candidate}
                else {
                    let edge=P(-away.y,away.x)*gap
                    let p1=Walkway.project(g.p+edge,era),p2=Walkway.project(g.p-edge,era)
                    a.p=distance(p1,g.p)>distance(p2,g.p) ? p1:p2
                }
            }
        }
    }
}
