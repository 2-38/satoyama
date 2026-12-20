import Foundation
import simd

extension World {
    // Two brief turns including the reply. At calendar speed use two
    // separate observations. Decisions, rendering and tests use this
    // same boundary, independent of the order of the people array.
    static func exchangeTicks(_ a:Int,_ b:Int,_ start:Int)->Int {
        // A pair has a typical pace, with a smaller variation on each
        // occasion. The mean is 4.8 s at 1x. No shared RNG is consumed.
        let seed=UInt64(truncatingIfNeeded:min(a,b)) &* 40709 &+ UInt64(truncatingIfNeeded:max(a,b)) &* 72313
        var couple=RNG(seed:seed &+ 314879)
        var occasion=RNG(seed:seed &+ UInt64(truncatingIfNeeded:start) &* 9137)
        return 36+min(14,Int(couple.r()*15))+min(10,Int(occasion.r()*11))
    }
    var contactSamples:Int {(season?.span ?? 1)>=600 ? 1:48}
    func freeForVisit(_ peer:Person,by m:Resident)->Bool {
        guard let other=peer.identity,let r=resident(peer),r.alive,
              peer.atCup==nil,peer.passage==nil,peer.detour==nil,peer.trip==nil,peer.crossing==nil,
              peer.intent != "帰宅",peer.intent != "夜の休息",
              peer.intent != "避難",peer.flee<=tick,!hasObligation(other),
              peer.visitID==nil || peer.visitID==m.id else {return false}
        return r.age(familyTime)>=12 || m.familyOf(other)
    }

    // A brief unscheduled conversation requires reciprocal availability.
    // Someone already on their way to work, on a delivery or looking for a
    // drink does not have to turn around to satisfy a neighbour's goal.
    func willingToTalk(_ peer:Person,by m:Resident)->Bool {
        guard freeForVisit(peer,by:m),peer.thirst<0.85,peer.hunger<0.85 else {return false}
        switch peer.intent {
        case "散歩","休息","ひと休み","交流","遊び","親と一緒","雨宿り":return true
        default:return false
        }
    }
    private mutating func invite(_ i:Int,_ j:Int,_ m:Resident) {
        let a=people[i],b=people[j]
        guard b.visitID==nil,a.intent=="交流",a.detour==nil,a.trip==nil,a.crossing==nil,a.atCup==nil,
              a.p.x*b.p.x>0,min(abs(a.p.x),abs(b.p.x))>5.5,
              Walkway.row(a.p)==Walkway.row(b.p),!rain,willingToTalk(b,by:m),
              distance(a.p,b.p)<3.9,let peer=resident(b),peer.age(familyTime)>=12,
              !windingDown(b,peer),a.thirst<0.85,a.hunger<0.85 else {return}
        let row=Walkway.row(a.p)
        if city && (a.p.y-row)*(b.p.y-row)<=0 {return}
        let mid=(a.p+b.p)*0.5
        let x=copysign(min(29.4,max(6.08,abs(mid.x))),mid.x)
        let z:Float=city ? row+copysign(1.28,b.p.y-row) : mid.y
        let dx:Float=a.p.x<b.p.x ? -0.52:0.52
        let one=P(x+dx,z),two=P(x-dx,z)
        guard Walkway.clear(one),Walkway.clear(two),
              !gifts.contains(where:{$0.rim==true && min(distance($0.p,one),distance($0.p,two))<0.4})
              else {return}
        people[i].goal=one
        people[j].goal=two
        people[j].visitID=m.id
        people[j].nearSince=nil
        people[j].intent="交流"
        let until=tick+(contactSamples==1 ? 6:102)
        people[i].next=until;people[j].next=until
    }

    // This check is for voluntary visits, not for an arranged meeting.
    // A stationary neighbour on the opposite pavement or behind a corner
    // is not a conversation partner. A small child may sit by a parent.
    private func canStop(_ a:Person,_ b:Person,_ m:Resident)->Bool {
        guard a.crossing==nil,a.detour==nil,a.trip==nil,a.atCup==nil,a.flee<=tick,
              a.pace<0.12,b.pace<0.12,!hasObligation(m.id),freeForVisit(b,by:m),
              a.p.x*b.p.x>0,abs(a.p.x)>5.14,abs(b.p.x)>5.14,
              Walkway.row(a.p)==Walkway.row(b.p),distance(a.p,a.goal)<0.55,
              distance(b.p,b.goal)<0.65 else {return false}
        let row=Walkway.row(a.p)
        if city && (a.p.y-row)*(b.p.y-row)<=0 {return false}
        let young=m.age(familyTime)<12
        if young && !m.parents.contains(b.identity ?? -1) {return false}
        guard willingToTalk(b,by:m),a.hunger<0.85,a.thirst<0.85 else {return false}
        if a.intent=="交流" && b.visitID != m.id {return false}
        let d=b.p-a.p
        let span=length_squared(d)
        guard span>0.48*0.48 && span<1.58*1.58 else {return false}
        for p in people where p.identity != a.identity && p.identity != b.identity && p.species==0 && p.passage==nil {
            let t=dot(p.p-a.p,d)/span
            if t>0 && t<1 && distance_squared(a.p+d*t,p.p)<0.3*0.3 {return false}
        }
        return true
    }

    // Evaluate after the pedestrian loop, so the outcome cannot depend on
    // which end of a meeting has yet to walk this tick. A move, interruption
    // or a third party between us breaks the continuous contact interval.
    mutating func settleVisits() {
        guard people.contains(where:{$0.visitID != nil}) else {return}
        var used=Set<Int>()
        for i in people.indices {
            let a=people[i]
            guard let peer=a.visitID,let m=resident(a) else {continue}
            guard !activeHazard,!hasObligation(m.id),a.flee<=tick,a.trip==nil,a.atCup==nil,
                  a.intent=="交流" || a.intent=="親と一緒" || a.intent=="遊び",
                  let j=people.firstIndex(where:{$0.identity==peer}),j != i else {
                people[i].visitID=nil;people[i].nearSince=nil
                continue
            }
            if used.contains(m.id) {
                if people[j].visitID != m.id {people[i].nearSince=nil}
                continue
            }
            if !used.contains(peer),people[j].visitID==nil {invite(i,j,m)}
            let b=people[j]
            let mutual=b.visitID==m.id
            guard !used.contains(peer),canStop(a,b,m) else {
                people[i].nearSince=nil
                // If a friend is occupied, let the visitor move on.
                // A child following a parent has a different routine.
                if a.intent=="交流" && (!willingToTalk(b,by:m) || a.thirst>=0.85 || a.hunger>=0.85) {
                    people[i].visitID=nil
                    people[i].intent="ひと休み"
                    people[i].next=min(people[i].next,tick+1)
                }
                continue
            }
            used.insert(m.id);used.insert(peer)
            let d=b.p-a.p
            let target=atan2(d.x,d.y)
            for (index,angle) in [(i,target),(j,target+Float.pi)] {
                let delta=angle-people[index].heading
                let angle=atan2(sin(delta),cos(delta))
                let turn:Float=contactSamples==1 ? 1:0.32
                let limit:Float=contactSamples==1 ? .pi:0.255
                people[index].heading+=min(limit,max(-limit,angle*turn))
            }
            let v=normalize(d)
            let u=people[i].heading,w=people[j].heading
            guard dot(P(sin(u),cos(u)),v)>0.68 && dot(P(sin(w),cos(w)),v)<(-0.68) else {
                people[i].nearSince=nil
                if mutual {people[j].nearSince=nil}
                continue
            }
            let start=mutual && a.nearSince != b.nearSince ? tick:(a.nearSince ?? tick)
            people[i].nearSince=start
            if mutual {people[j].nearSince=start}
            let duration=contactSamples==1 ? 1:(mutual ? Self.exchangeTicks(m.id,peer,start):8)
            if tick-start<duration {
                if mutual {
                    let due=start+duration+1
                    if duration==1 {
                        people[i].next=min(max(tick+2,people[i].next),tick+4)
                        people[j].next=min(max(tick+2,people[j].next),tick+4)
                    } else {
                        people[i].next=max(due,people[i].next)
                        people[j].next=max(due,people[j].next)
                    }
                }
                continue
            }
            sharedTime(m.id,peer,.met)
            people[i].visitID=nil;people[i].nearSince=nil
            if b.visitID==m.id {
                people[j].visitID=nil;people[j].nearSince=nil
                // Do not trap a pair at a stop for the rest of a shift.
                for k in [i,j] {
                    people[k].intent="ひと休み"
                    people[k].next=min(people[k].next,tick+(duration==1 ? 1:6))
                }
            }
        }
    }
}
