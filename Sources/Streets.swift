import Foundation
import simd

extension World {
    var updatedStreets:Bool {setting.streetVersion==2}
    var city:Bool {updatedStreets && era>=4}

    // Ratios from Table 7-1, Japan Survey on Time Use 2021. Only a
    // low-amplitude influence on the learned policy, not a person's timetable.
    func evening(_ person:Resident?)->P {
        guard city,let person,person.age(familyTime)>=15,
              (socialStart == nil ? day%7 != 0 && day%7 != 6 : localWeekday != 0 && localWeekday != 6),
              hour>15,hour<19,setting.terrain==1 || setting.terrain==2 else {return .zero}
        let north=setting.terrain==2
        let work:[Float]=north ? [36.48,28.81,15.83]:[37.71,29.76,18.14]
        let meal:[Float]=north ? [1.59,6.42,23.29]:[1.09,5.12,17.64]
        let h=max(0,min(2,hour-16+Float(person.id%7-3)*0.0625))
        let k=min(1,Int(h))
        let blend=h-Float(k)
        let envelope=min(1,min(hour-15,19-hour))
        return (P(work[k],meal[k])*(1-blend)+P(work[k+1],meal[k+1])*blend)*envelope*0.01
    }

    func localStop(_ a:Person,_ index:Int,_ home:Int)->P {
        // Drinking taps at occupied frontages, away from the through lane.
        let r=Walkway.row(a.p)
        let turn=a.identity ?? index
        var nearest=Float.infinity,stop=entrance(home)
        for k in lots.indices where [.home,.tower,.flat,.shop].contains(lots[k].use) {
            let site=entrance(k)
            if site.x*a.p.x<0 {continue}
            let score=abs(r-Walkway.row(site))*1.5+abs(site.x-a.p.x)+Float((k*7+turn*3)%11)*0.45
            if score<nearest {nearest=score;stop=site}
        }
        return stop+P(Float(turn%5-2)*0.81,0)
    }

    // A parent waiting for a friend cannot serve as a moving destination for
    // other walkers. Children wait near another adult or at their own address.
    func busyWalking(_ p:Person)->Bool {
        guard let job=council,!job.complete,job.phase != 11 else {return false}
        return p.identity==job.meeting.helper || p.identity==job.meeting.receiver
    }

    func sidewalk(_ a:Person,_ j:Int,_ goal:P)->P {
        var p=goal
        let r=Walkway.row(goal)
        if a.intent=="避難" {return p}
        if abs(p.x)<5.55 && abs(r)<1.5 && gifts.isEmpty {
            let side:Float=p.x>0 ? 1:-1
            p.x=side*(6.1+Float(j%7)*0.84)
        }
        if abs(p.x)>5.15 {
            let z:Float=abs(r)==30 ? (r>0 ? -1:1):(p.y<r ? -1:1)
            p.y=r+1.28*z
        }
        return p
    }
}

struct WalkLog:Codable {
    var startA,startB,lastA,lastB:P
    var together:Float=0, moving=0, idle=0
    init(_ a:P,_ b:P) {startA=a;lastA=a;startB=b;lastB=b}
    mutating func track(_ a:P,_ b:P) {
        let gap=distance(a,b)
        let common=min(a.y-lastA.y,b.y-lastB.y)
        // Reject overlap, separation, teleports, backward motion and idle time.
        if gap>=0.50 && gap<=1.72 && common>0.016 &&
            max(distance(a,lastA),distance(b,lastB))<0.205 {
            together+=common;moving+=1;idle=0
        } else {idle+=1}
        lastA=a;lastB=b
    }
    var completed:Bool {
        let gap=distance(lastA,lastB)
        return together>=3.55 && moving>=42 && gap>=0.5 && gap<1.7 &&
            min(lastA.y-startA.y,lastB.y-startB.y)>=4.25
    }
}

extension World {
    // Keep the towpath flowing towards the next intersection as a pair approaches.
    func clearPromenade(_ a:inout Person) {
        guard socialStart==nil,let job=council,city || job.meeting.plannedWalk==true,job.phase==12 || job.phase==13,
              a.flee<tick,a.crossing==nil,a.trip==nil,
              a.identity != job.meeting.receiver,a.identity != job.meeting.helper,
              a.p.x*job.meeting.site.x>0,abs(a.p.x)<4.6,a.p.y>0.92,a.p.y<9.15 else {return}
        if job.meeting.plannedWalk==true {
            guard a.p.y>Walkway.crossLimit || abs(a.p.x)<=Walkway.bankMax else {return}
        }
        // A passer-by at the mouth of the towpath can move back to the
        // plaza. Sending them on through a waiting walker pushes the two
        // friends apart. People already on the narrow path keep going.
        let atMouth=job.meeting.bridgeArrival==true && job.phase==12 && a.p.y<=Walkway.crossLimit
        func waitingHere(_ p:Person)->Bool {
            (p.identity==job.meeting.helper || p.identity==job.meeting.receiver) && p.p.x*a.p.x>0
        }
        if a.p.y<=1.15 {
            // Let a casual walker ahead of both residents clear the corner
            // before entering the narrow strip. Leave errands alone.
            guard atMouth,a.intent=="散歩",a.goal.y>=1.70,a.goal.x*a.p.x>0,
                  people.contains(where:{p in
                      waitingHere(p) && abs(p.p.x)<4.77 && p.p.y>0.71 && distance_squared(p.p,a.p)<1.32*1.32
                  }) else {return}
        } else if atMouth,people.count(where:{p in
            waitingHere(p) && abs(p.p.x)<=Walkway.bankMax+0.01 && p.p.y>a.p.y+0.15 && p.p.y<5.1
        })==1 {
            // Only one friend is ahead. Leave the way open for the second.
            // If both are through, nobody needs to reverse into the plaza.
            a.goal=P(copysign(4.78,a.p.x),0.50)
            a.next=tick+5
            a.intent="道を譲る"
            return
        }
        a.goal=P(copysign(Walkway.bankX,a.p.x),9.6)
        a.next=tick+3
        a.intent="道を譲る"
    }
}
