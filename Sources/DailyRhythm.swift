import Foundation
import simd

// One evening and the following morning in *local* minutes from the same
// midnight. A 00:30 bedtime is 1470, not the start of the previous night.
struct DailyRhythm: Equatable {
    let evening:Int, bed:Int, wake:Int
    func resting(at minute:Int)->Bool { minute>=bed && minute<wake }
    static func weekday(_ day:Int)->Int { ((day%7+4)%7+7)%7 } // Unix day zero was a Thursday.
    static func group(_ day:Int)->Int {
        switch weekday(day) {
        case 6:return 1
        case 0:return 2
        default:return 0
        }
    }
    // Derived from Statistics Bureau of Japan, 2021 Survey on Time Use,
    // tables 1-1 and 22-3. Japan, all sexes and device-use groups, age 10+.
    // First bin at 10/25/50/75/90 percent, in quarter hours. Weekday,
    // Saturday, Sunday waking followed by weekday, Saturday, Sunday bedtime.
    // These are two marginal distributions, not individual sleep records.
    private static let quarterHours:[[Int]]=[
        [24,25,26,28,29, 24,26,30,33,38, 24,28,31,34,40, 84,86,88,92,95, 84,87,89,92,96, 84,86,88,92,94], // 10–14
        [24,25,27,30,34, 24,28,32,37,44, 25,28,34,40,44, 88,92,94,96,102, 88,92,94,98,104, 88,90,94,96,101], // 15–19
        [24,26,30,36,44, 24,28,33,40,48, 26,30,36,40,48, 88,92,96,100,108, 88,92,96,100,106, 88,92,96,98,104], // 20–24
        [22,25,28,32,38, 24,27,32,38,45, 24,28,32,39,46, 88,92,94,96,104, 88,92,95,98,108, 88,91,94,96,104], // 25–29
        [22,24,28,30,36, 23,26,30,34,40, 24,28,32,36,42, 86,90,94,96,104, 85,88,92,96,104, 86,88,93,96,104], // 30–34
        [22,24,26,29,34, 22,25,28,32,38, 24,26,30,34,40, 85,88,92,96,102, 84,88,92,96,104, 84,88,92,96,100], // 35–39
        [20,24,26,28,32, 22,24,28,32,36, 23,26,29,32,38, 86,88,92,96,100, 84,88,92,96,102, 86,88,92,96,102], // 40–44
        [20,22,25,28,32, 21,24,28,32,36, 22,24,28,32,38, 86,90,92,96,100, 86,89,92,96,101, 86,88,92,96,100], // 45–49
        [20,22,24,28,31, 20,24,27,31,36, 20,24,28,32,36, 86,90,92,96,100, 87,89,92,96,102, 86,88,92,96,100], // 50–54
        [20,22,24,27,30, 20,24,26,30,34, 20,24,28,30,34, 86,88,92,96,100, 86,88,92,96,100, 85,88,92,96,100], // 55–59
        [20,22,24,28,30, 20,23,26,28,32, 20,24,26,30,34, 85,88,92,95,98, 84,88,92,95,98, 84,88,92,94,97], // 60–64
        [20,22,24,28,30, 20,22,26,28,31, 20,23,26,28,32, 84,88,91,94,96, 84,88,91,94,96, 84,88,90,94,96], // 65–69
        [20,22,25,28,30, 20,22,26,28,32, 20,23,26,28,32, 84,87,90,93,96, 84,87,90,93,96, 84,88,90,93,96], // 70–74
        [20,23,25,28,30, 20,23,26,28,30, 20,23,26,28,32, 84,86,88,92,95, 82,85,88,92,95, 84,86,88,92,94], // 75–79
        [20,23,26,28,31, 20,24,26,28,32, 20,24,26,28,32, 81,84,88,92,94, 82,84,88,92,95, 81,84,88,91,94], // 80–84
        [21,24,26,29,32, 21,24,26,30,32, 22,24,28,30,32, 80,84,86,90,94, 80,84,87,90,93, 80,84,87,90,93], // 85+
    ]
    private static func time(_ age:Int,_ day:Int,_ rank:Int,waking:Bool)->Int {
        let row=quarterHours[min(15,max(0,age/5-2))]
        let i=(waking ? 0:15)+group(day)*5
        let r=max(10,min(90,rank))
        let j=r<25 ? 0:r<50 ? 1:r<75 ? 2:3
        let start=j==0 ? 10:j*25
        let span=j==0 || j==3 ? 15:25
        let delta=(row[i+j+1]-row[i+j])*15
        return row[i+j]*15+(r-start)*delta/span
    }
    init(seed:UInt64,resident m:Resident,age:Int,evening:Int) {
        self.evening=evening
        // Separate streams. A new address, a menu open or an extra render
        // cannot perturb simulation RNG. The rank is shared across the two
        // marginals, with a smaller household component and a nightly shift.
        var person=RNG(seed:seed &+ UInt64(truncatingIfNeeded:m.id) &* 44893 &+ 3779)
        var family=RNG(seed:seed &+ UInt64(truncatingIfNeeded:m.household) &* 5087 &+ 61043)
        var date=RNG(seed:seed &+ UInt64(truncatingIfNeeded:evening) &* 10973 &+ UInt64(truncatingIfNeeded:m.id) &* 263)
        let rank=50+Int(person.r(-38,39))+Int(family.r(-10,11))+Int(date.r(-6,7))
        var start=Self.time(age,evening,rank,waking:false)+Int(date.r(-7,8))
        var end=Self.time(age,evening+1,rank,waking:true)+1440+Int(date.r(-7,8))
        // Under-tens were outside the survey. Younger children follow an
        // earlier household wind-down, not an extrapolated survey percentile.
        if age<10 {
            start-=min(95,11*(10-age))
            end=max(end,start+540)
        }
        bed=start
        wake=min(start+720,max(start+330,end))
    }
}

extension World {
    var localWeekday:Int {
        guard let s=season,let origin=setting.origin else {return day%7}
        return DailyRhythm.weekday(origin.midnight+(origin.time+s.elapsed)/Season.day)
    }
    func night(_ m:Resident)->(schedule:DailyRhythm,minute:Int)? {
        guard socialStart != nil,let origin=setting.origin,let t=localTenths else {return nil}
        let hour=t%Season.day/600
        let prior=hour<720
        let evening=origin.midnight+t/Season.day-(prior ? 1:0)
        return (DailyRhythm(seed:setting.seed,resident:m,age:m.age(familyTime),evening:evening),hour+(prior ? 1440:0))
    }

    func hasObligation(_ id:Int)->Bool {
        guard let c=council,!c.complete else {return false}
        return c.meeting.helper==id || c.meeting.receiver==id
    }

    // Returning is a real trip. A walker still on the bridge or following
    // an errand does not get counted as resting in their house.
    func householder(_ p:Person)->Resident? {
        if let m=resident(p) {return m}
        guard let id=p.pet?.keeper,let line=lineage,line.members.indices.contains(id),
              line.members[id].alive else {return nil}
        return line.members[id]
    }
    func windingDown(_ a:Person,_ m:Resident)->Bool {
        guard a.flee<=tick,a.trip==nil,a.crossing==nil,a.atCup==nil,
              !activeHazard,(a.species != 0 || !hasObligation(m.id)),
              !gifts.contains(where:{$0.rim != true && distance($0.p,a.p)<15}),
              a.thirst<0.94,a.hunger<0.94,
              let (schedule,minute)=night(m) else {return false}
        // The long lead gives walkers enough strides at coarse speeds.
        // A household that came in early can finish its evening indoors
        // even when the player switches back to real time. Keep emergency
        // exits, thirst, hunger and wake times independent of this choice.
        let lead=(season?.span ?? 1)>=Season.pulse || a.passage != nil ? 90:18
        if let pet=a.pet {
            guard lots.indices.contains(m.home),lots[m.home].use.beds>0 else {return false}
            var clock=RNG(seed:setting.seed &+ UInt64(truncatingIfNeeded:pet.id) &* 80713)
            let shift=Int(clock.r(-57,58))
            let local=minute%1440
            // Rest in the house as well as on the street. Vary the length,
            // phase and number of quiet spells by animal. Keep a broad
            // morning and evening window to accompany the household.
            if a.intent != "求愛" {
                let lunch=Int(clock.r(606,735))+shift
                let nap=Int(clock.r(92,a.species==2 ? 249:192))
                if local>=lunch && local<lunch+nap {return true}
                if a.species==2,clock.r()<0.73 {
                    let early=Int(clock.r(434,513))+shift
                    if local>=early && local<early+Int(clock.r(44,116)) {return true}
                }
            }
            if a.species==2 {
                // Leave a window of activity around civil dawn and dusk.
                let rise=Int(720-30*daylight)+1440
                return minute>=max(1230,schedule.bed-lead+shift) &&
                       minute<min(rise+shift, schedule.wake)
            }
            return minute>=schedule.bed-lead+shift/2 && minute<schedule.wake+shift/2
        }
        return minute>=schedule.bed-lead && minute<schedule.wake
    }

    func nightDestination(_ m:Resident,_ home:Int)->P {
        let index=home<0 ? season?.camp ?? home:home
        let p=entrance(index)
        let side:Float=p.y<Walkway.row(p) ? -1:1
        let door=lots.indices.contains(index) && lots[index].use.beds>0 ? threshold(at:index).front.x
            : p.x+Float((m.id*3+m.household)%5-2)*0.79
        return P(door,Walkway.row(p)+side*1.28)
    }
    func routineChange(_ a:Person)->Bool {
        guard socialStart != nil,a.flee<=tick,a.atCup==nil,a.trip==nil,
              let s=season,let t=localTenths,let m=householder(a),
              a.species != 0 || !hasObligation(m.id) else {return false}
        let returning=a.intent=="帰宅" || a.intent=="夜の休息" || a.intent=="野営地で休む"
        if returning && (a.thirst>=0.94 || a.hunger>=0.94 || activeHazard) {return true}
        guard t/600 != (t-s.span)/600 || socialStart==tick-1 else {return false}
        return windingDown(a,m) != returning
    }

    func daytimeLimit(_ a:Person,_ m:Resident)->Int {
        guard let clock=season,clock.span>=600 else {return a.next}
        let hours=m.age(familyTime)<12 ? 2:3+(m.id+day)%4
        let interval=hours*Season.hour/clock.span
        return min(a.next,tick+max(3,interval))
    }
}

// The public path stops at the gate. The last metre and the steps are a
// separate transition, not another lane on which two passers-by can meet.
// Keep routing positions on the connected street graph for the trip back.
struct Doorway: Codable, Equatable {
    static let frames=68
    var lot:Int,step:Int
    var leaving=false
    var arrived:Int?
    // The clock above starts on the street. Only an observed crossing
    // continues with a walk inside. Newborns and a whole evening folded
    // into a single calendar step are already in their room.
    var indoorsSince:Int?
    var inside:Bool {step==Self.frames}
}
// A building faces the street on the village-centre side. A house
// set 39 cm further back still faces that street, not the next one.
enum EntranceClearance {
    static func usable(_ siteZ:Float)->Float {
        abs(siteZ).truncatingRemainder(dividingBy:10)-Walkway.crossLimit-0.30
    }
    // Include both corners of the tread when a roof is turned to the lane.
    static func cottage(_ siteZ:Float,_ width:Float,_ wall:Float,_ sine:Float)->Float {
        min(1.20,usable(siteZ)-wall-(0.5*width+0.10)*abs(sine))
    }
}

struct VerandaEntry {
    let depth:Float,platform:Float
    var edge:Float {min(0.976,depth)}
    init(_ siteZ:Float) {
        depth=min(1.29,EntranceClearance.usable(siteZ)-2.25)
        platform=depth-min(0.328,0.28+max(0,depth-0.85)*0.12)
    }
}

// The road centre is fixed. The setback of an individual parcel varies
// by 39 cm either way. Fit the landing to the space up to the pedestrian
// lane, preserving 30 cm for a shoulder or a flank. Use one 13 cm rise
// when two separate treads would be too short for a foot.
struct ApartmentEntry {
    let depth:Float,platform:Float
    var post:Float {max(0.268,min(0.631,depth-0.074))}
    var planterScale:Float {min(1,depth/0.68)}
    init(_ siteZ:Float,fitStreet:Bool) {
        depth=fitStreet ? min(0.82,max(0.30,EntranceClearance.usable(siteZ)-2.71)):0.82
        platform=depth<0.58 ? depth:depth-0.32
    }
}

struct Threshold {
    var front:P
    var height:Float
    var angle:Float
    var halfWidth:Float=0.5
    var clearHeight:Float=2.02
    var lowerStep:Float=0.70
    var platform:Float=0.40
    var outward:P {P(sin(angle),cos(angle))}
    var across:P {P(cos(angle),-sin(angle))}
    // Share the entrance hand with the detached house mesh.
    static func hand(_ site:P,_ seed:RNG)->Float {
        var r=seed
        var side:Float=r.r()<0.5 ? 1:-1
        let street:Float=site.y>0 ? -1:1
        for lamp in Paving.lampPositions {
            let dx=(copysign(lamp,site.x)-site.x)*street
            if abs(dx)<2.87 {side=dx<0 ? 1:-1}
        }
        return side
    }
}

extension World {
    func threshold(at i:Int)->Threshold {
        let p=site(i),lot=lots[i]
        var angle:Float=p.y>0 ? .pi:0
        var local=P(0,2.71),floor:Float=0.127
        let stoop=ApartmentEntry(p.y,fitStreet:true)
        var wide:Float=0.534,tall:Float=2.09,step=stoop.depth,landing=stoop.platform
        if lot.use == .home {
            var random=landRandom(216+i)
            let first=season?.camp==i
            _=lot.resolvedHomeStyle(first:first,rng:&random)
            switch visibleHomeStyle(at:i) {
            case .thatch:
                angle+=random.r(-0.121,0.121)
                let x=random.r(2.18,first ? 2.49:2.81),z=random.r(1.81,2.03)
                let plate=random.r(2.29,2.59)
                // pitch and three palette choices before doorSide
                for _ in 0..<4 {_=random.r()}
                local=P((random.r()>0.5 ? 0.25:-0.25)*x,z)
                floor=0.375
                wide=x*0.25-0.068;tall=plate-0.47
                step=EntranceClearance.cottage(p.y,x,z,sin(angle))
                landing=min(0.825,step-0.288)
            case .tile:
                // The left bay has a noren, the right end a wood pile.
                local=P(0.57,2.25);floor=0.39;wide=0.466;tall=1.95
                let porch=VerandaEntry(p.y)
                step=porch.depth;landing=porch.platform
            case .modern,.twoStorey:
                local=P(1.69*Threshold.hand(p,random),1.94)
                floor=0.338
                wide=visibleHomeStyle(at:i) == .modern ? 0.683:0.518
                tall=2.026;step=0.73;landing=0.442
            }
        }
        let outward=P(sin(angle),cos(angle))
        return Threshold(front:p+outward*local.y+P(outward.y,-outward.x)*local.x,
                         height:0.56+floor,angle:angle,halfWidth:wide,
                         clearHeight:tall,lowerStep:step,platform:landing)
    }

    func builtDoor(_ lot:Int)->Bool {
        guard lots.indices.contains(lot) else {return false}
        let l=lots[lot]
        return l.use.beds>0 && l.damage==0 && l.work==0
    }

    private func pathOutside(_ a:Person,_ lot:Int)->P? {
        guard !people.contains(where:{$0.passage?.lot==lot && $0.passage?.inside==false}) else {return nil}
        let x=threshold(at:lot).front.x
        let center=site(lot).x
        let origin=entrance(lot)
        let row=Walkway.row(origin)
        let side:Float=origin.y<row ? -1:1
        // A passer-by may be standing on the old entry point at dawn.
        // Choose a free side of the gate while still indoors, before taking
        // the first step down. Never push someone else onto the roadway.
        for k in 0...96 {
            let dx=Float((k+1)/2)*(k%2==0 ? 0.11:-0.11)
            let test=P(x+dx,row+side*1.28)
            guard abs(test.x)>=5.32,abs(test.x-center)<3.38,Walkway.clear(test),
                  !people.contains(where:{ b in
                      let space:Float=a.species==0 && b.species==0 ? 0.52:0.475
                      return b.passage?.inside != true && (distance_squared(test,b.p)<space*space || b.detour?.near(test,space)==true)
                  }),
                  !gifts.contains(where:{$0.rim==true && distance_squared($0.p,test)<0.4*0.4})
            else {continue}
            return test
        }
        return nil
    }
    func arriveHome(_ a:inout Person)->Bool {
        guard socialStart != nil,a.trip==nil,a.crossing==nil,a.atCup==nil,
              a.flee<=tick,!activeHazard,let m=householder(a),
              a.species != 0 || !hasObligation(m.id),
              builtDoor(m.home) else {return false}
        let gate=nightDestination(m,m.home)
        let offset=a.p-gate
        guard abs(offset.y)<0.54,abs(offset.x)<1.32,abs(a.p.x)>5.22,
              abs(a.p.x-site(m.home).x)<3.25 else {return false}
        guard !people.contains(where:{$0.passage?.lot==m.home && $0.passage?.inside==false}) else {return false}
        a.intent="夜の休息";a.pace=0;a.goal=a.p
        a.visitID=nil;a.nearSince=nil
        let step=(season?.span ?? 1)>=600 ? Doorway.frames:1
        a.passage=Doorway(lot:m.home,step:step,arrived:season?.elapsed)
        return true
    }

    func atHome(_ a:inout Person)->Bool {
        guard var passage=a.passage else {return false}
        let m=householder(a)
        let lot=passage.lot
        // Even in an emergency, only one resident can use a narrow
        // doorway at a time. If it has collapsed there is no entrance left.
        if !builtDoor(lot) {
            if passage.inside {placeNewcomer(&a,at:nil)}
            a.passage=nil;a.next=tick;a.intent="避難"
            return false
        }
        if !passage.leaving && !(m.map{$0.home==lot && windingDown(a,$0)} ?? false) {
            if passage.inside {
                guard let outside=pathOutside(a,lot) else {return true}
                a.p=outside;a.goal=outside
            }
            passage.indoorsSince=nil
            passage.leaving=true
        }
        let entering = !passage.inside && !passage.leaving
        let delta=(season?.span ?? 1)>=600 ? Doorway.frames:1
        passage.step=min(Doorway.frames,passage.step+(passage.leaving ? -delta:delta))
        if entering && passage.inside && delta==1 {passage.indoorsSince=season?.elapsed}
        if passage.step<=0 {
            a.passage=nil;a.next=tick
            a.heading=threshold(at:lot).angle
            a.intent="ひと休み"
            return false
        }
        a.passage=passage
        return true
    }
}

extension World {
    // Births used to offset the parent by a fixed vector. On the towpath
    // this could put two young animals outside both legal edges; neither
    // could get back and everyone behind them waited indefinitely.
    func placeNewcomer(_ a:inout Person,at home:Int?,others:[Person]=[]) {
        guard socialStart != nil else {return}
        if let lot=home,builtDoor(lot),!activeHazard {
            a.p=Walkway.project(entrance(lot),era);a.goal=a.p
            a.passage=Doorway(lot:lot,step:Doorway.frames,arrived:season?.elapsed)
            a.intent="夜の休息"
            return
        }
        let row=Walkway.row(a.p)
        let edge:Float=abs(row)==30 ? (row>0 ? -1:1):(a.p.y<row ? -1:1)
        let x=max(5.4,abs(a.p.x))
        for k in 0...72 {
            let dx=Float((k+1)/2)*(k%2==0 ? -0.62:0.62)
            guard (5.3...29.8).contains(x+dx) else {continue}
            let q=P(copysign(x+dx,a.p.x),row+edge*1.28)
            func blocks(_ b:Person)->Bool {
                b.passage?.inside != true && (distance_squared(b.p,q)<0.58*0.58 || b.detour?.near(q,0.58)==true)
            }
            if people.contains(where:blocks) || others.contains(where:blocks) {continue}
            if ecology.animals.contains(where:{ ($0.flight?.height ?? 2)<1.94 && distance_squared(q,$0.p)<0.34 }) {continue}
            a.p=q;return
        }
        a.p=Walkway.project(a.p,era)
    }
}

extension World {
    // Integrate several bounded footfalls, not several meetings, meals or
    // work credits. Appointments and player interaction keep their clocks.
    func footfalls(_ a:Person)->Int {
        guard let dt=season?.span,dt>=600,a.trip==nil,a.atCup==nil,
              gifts.isEmpty,!hasObligation(a.identity ?? -1) else {return 1}
        // On the bridge both lanes are off the motor road. In a long
        // calendar step allow up to 4.8 seconds of actual walking here.
        // Never skip a stride, a shoulder check or a moving queue.
        if a.crossing != nil {return min(48,(dt+224)/225)}
        let quantum=a.intent=="帰宅" ? 450:1350
        return min(24,(dt+quantum-1)/quantum)
    }
}
