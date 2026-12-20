import Foundation
import simd

// The two existing field-bird slots in the Hiroshima survey. They are
// visitors, not members of a local breeding cohort. Each is one individual.
enum Wagtail:Int, CaseIterable {
    case white=8, black=9
    var other:Self { self == .white ? .black:.white }
    var name:String { self == .white ? "ハクセキレイ":"セグロセキレイ" }
    var home:Int { self == .white ? 0:1 }
    private static let alba=Taxon.south.firstIndex{$0.name=="Motacilla alba"}
    private static let grandis=Taxon.south.firstIndex{$0.name=="Motacilla grandis"}
    func present(_ w:World)->Bool {
        guard w.setting.terrain==1,!w.community.north,w.hour>=5.8,w.hour<=18,
              let i=self == .white ? Self.alba:Self.grandis,
              w.community.values.indices.contains(i) else {return false}
        return w.community.values[i]>=0.072
    }
}

// One small feeding ground per rock or stretch of short verge. The outer
// perches are the original two field observation sites. Never move a rock
// along with its former occupant. Ground stations share the paving surface.
struct WagtailSite {
    var p:P
    var wet:Bool
    init(_ z:Float,_ offset:Float) {p=P(stream(z)+offset,z);wet=true}
    init(verge:Float,_ z:Float) {p=P(verge,z);wet=false}
    static let all=[
        Self(16,1.05),Self(-21,1.05),Self(3.35,-1.55),Self(-3.38,1.16),
        Self(verge:4.09,-2.52),Self(verge:-4.09,2.52),
        Self(verge:4.09,2.68),Self(verge:-4.09,-1.94)
    ]
    static let capacity=3
    var facing:Float {wet ? -1.12:p.y<0 ? 0:.pi}
    func feet(_ food:Int)->P {
        if wet {return p-P(sin(facing),cos(facing))*0.025}
        return p+P(0,(p.y<0 ? 1:-1)*0.104*Float(2-max(1,food)))
    }
    func heading(_ food:Int)->Float {
        wet ? facing+0.47*Float(food-2):facing
    }
    func insect(_ food:Int)->P {
        let yaw=heading(food)
        return feet(food)+P(sin(yaw),cos(yaw))*0.05
    }
    func level(_ p:P,_ w:World)->Float {wet ? 0.19:w.footing(p).y}
}

// Only these measured poses and the visible insects enter Scenery.
// No identities of villagers, encounters, future goals or learned values.
struct WagtailPose:Codable,Equatable {
    var p:P
    var level:Float=0.19
    var yaw:Float = -1.12
    var spread:Float=0
    var bank:Float=0
    var stride:Float=0
    var pace:Float=0
    var peck:Float=0
    var valid:Bool {
        abs(p.x)<=4.16 && abs(p.y)<=21.1 && (0.16...3.2).contains(level) &&
        abs(yaw)<=3.142 && (0...1).contains(spread) && abs(bank)<=0.6 &&
        (0...tau).contains(stride) && (0...0.31).contains(pace) && (0...1).contains(peck)
    }
    func between(_ b:Self,_ u:Float)->Self {
        if u<=0 {return self}
        if u>=1 {return b}
        func angle(_ d:Float)->Float {atan2(sin(d),cos(d))}
        var q=self
        q.p += (b.p-p)*u
        q.level += (b.level-level)*u
        q.yaw=angle(yaw+angle(b.yaw-yaw)*u)
        q.spread += (b.spread-spread)*u
        q.bank += (b.bank-bank)*u
        q.stride += (b.stride-stride+(b.stride<stride ? tau:0))*u
        if q.stride>=tau {q.stride-=tau}
        q.pace += (b.pace-pace)*u
        q.peck += (b.peck-peck)*u
        return q
    }
    // A bird can see a neighbour touching down or heading toward the
    // same patch. It cannot read a neighbour's unexecuted flight plan.
    func approaching(_ target:P)->Bool {
        let d=target-p
        if length_squared(d)<0.36 {return true}
        return spread>0.25 && dot(d,P(sin(yaw),cos(yaw)))>0.91*length(d)
    }
    mutating func turn(_ angle:Float,_ limit:Float) {
        let d=angle-yaw
        let change=max(-limit,min(limit,atan2(sin(d),cos(d))))
        yaw=atan2(sin(yaw+change),cos(yaw+change))
        bank += 0.48*(spread*change-bank)
    }
}

struct WagtailScene:Codable,Equatable {
    var white=WagtailPose(p:WagtailSite.all[0].feet(2))
    var black=WagtailPose(p:WagtailSite.all[1].feet(2))
    var insects=Array(repeating:WagtailSite.capacity,count:WagtailSite.all.count)
    subscript(_ id:Wagtail)->WagtailPose {
        get {id == .white ? white:black}
        set {if id == .white {white=newValue} else {black=newValue}}
    }
    var valid:Bool {
        white.valid && black.valid && insects.count==WagtailSite.all.count &&
            insects.allSatisfy{(0...WagtailSite.capacity).contains($0)}
    }
    func between(_ next:Self,_ fraction:Float)->Self {
        Self(white:white.between(next.white,fraction),black:black.between(next.black,fraction),
             insects:fraction<0.5 ? insects:next.insects)
    }
}

// A bounded association between the silhouette of a particular passer-by
// and what happened last time. There is no need to copy a name or dialogue.
struct BankVisitor:Codable,Equatable {
    enum Kind:Int,Codable {
        case person, dog, cat, fox, hare, sparrow
        var label:String {
            switch self {
            case .person:return "人"
            case .dog:return "犬"
            case .cat:return "猫"
            case .fox:return "キツネ"
            case .hare:return "野ウサギ"
            case .sparrow:return "スズメ"
            }
        }
    }
    let kind:Kind,id:Int
    init?(_ a:Person) {
        guard let species=Kind(rawValue:a.species),let key=a.identity ?? a.pet?.id else {return nil}
        kind=species;id=key
    }
    init?(_ a:Critter) {
        switch a.species {
        case .fox:kind = .fox
        case .hare:kind = .hare
        case .sparrow:kind = .sparrow
        default:return nil
        }
        id=a.id
    }
    func exists(_ w:World)->Bool {
        switch kind {
        case .person,.cat,.dog:return w.people.contains{BankVisitor($0)==self}
        case .fox,.hare,.sparrow:return w.ecology.animals.contains{BankVisitor($0)==self}
        }
    }
}

struct BankEncounter:Codable,Equatable {
    let actor:BankVisitor
    var at:Int
    var fear:Float
}

struct GroundExperience:Codable,Equatable {
    var reward:Float=0
    var risk:Float=0
    var displaced:Float=0
    var depleted:Int?
    var valid:Bool {abs(reward)<=1 && (0...1).contains(risk) && (0...1).contains(displaced)}
}

enum BankAction:Int,Codable {
    case roost, search, returnForFood, stalk, catchFly, empty, rest
    case wary, tolerate, flush, alarmed, shelter, yield, chase, avoid, waryPlace
}

struct WagtailMind:Codable,Equatable {
    var site:Int
    var airborne=false
    var hunger:Float=0.48
    var pause=0
    var strike=0
    var action=BankAction.search
    var subject:BankVisitor?
    var at:Int
    var encounters=[BankEncounter]()
    var learned=Array(repeating:GroundExperience(),count:WagtailSite.all.count)
    var source:BankEncounter? {
        guard let subject else {return nil}
        return encounters.first{$0.actor==subject}
    }

    mutating func notice(_ what:BankAction,_ tick:Int,_ who:BankVisitor?=nil) {
        action=what;subject=who;at=tick
    }
    func valid(_ w:World,_ start:Int,_ pose:WagtailPose)->Bool {
        guard learned.count==WagtailSite.all.count,learned.indices.contains(site),
              learned.allSatisfy({m in m.valid && (m.depleted.map{$0>=start && $0<=w.tick} ?? true)}),
              (0...1).contains(hunger),(0...80).contains(pause),(0...8).contains(strike),
              at>=start,at<=w.tick,encounters.count<=6,!airborne || (strike==0 && pose.peck==0),
              action == .catchFly || (subject != nil)==[BankAction.wary,.tolerate,.flush].contains(action) else {return false}
        if let subject,!subject.exists(w) {return false}
        if action == .catchFly,let subject {
            guard subject.kind == .person || subject.kind == .dog,(source?.fear ?? 0)<0 else {return false}
        }
        if (action == .flush || action == .tolerate) && source==nil {return false}
        if !airborne {
            let station=WagtailSite.all[site]
            let center=station.feet(2)
            // Validation must not construct a road plan from a record
            // whose lots and street geometry may themselves be invalid.
            let heightOK=station.wet ? abs(pose.level-0.19)<0.001:(0.51...0.61).contains(pose.level)
            guard pose.spread==0,abs(pose.peck-sin(Float(strike)*Float.pi/8))<0.0001,
                  abs(center.x-pose.p.x)<0.001,abs(center.y-pose.p.y)<(station.wet ? 0.001:0.105),
                  heightOK else {return false}
        }
        return encounters.indices.allSatisfy{i in
            let e=encounters[i]
            return e.at>=start && e.at<=w.tick && abs(e.fear)<=1 && (i==0 || encounters[i-1].at<e.at) &&
                !encounters[..<i].contains{$0.actor==e.actor} && e.actor.exists(w)
        }
    }
}

struct WagtailLives:Codable,Equatable {
    var white:WagtailMind,black:WagtailMind
    var renewal=Array(repeating:Float(0),count:WagtailSite.all.count)
    subscript(_ id:Wagtail)->WagtailMind {
        get {id == .white ? white:black}
        set {if id == .white {white=newValue} else {black=newValue}}
    }
}

struct Wagtails:Codable,Equatable {
    var scene:WagtailScene
    var lives:WagtailLives?
    init(start:Int) {
        scene=WagtailScene()
        lives=WagtailLives(white:WagtailMind(site:0,at:start),black:WagtailMind(site:1,at:start))
    }
    init(view:WagtailScene) {scene=view}
}

extension World {
    var validWagtails:Bool {
        // The first live step after the social boundary wakes the visitors.
        guard let start=socialStart,tick>start,setting.terrain==1,season != nil else {return wagtails==nil}
        guard let pair=wagtails,pair.scene.valid,let minds=pair.lives,
              minds.renewal.count==WagtailSite.all.count,minds.renewal.allSatisfy({(0..<1).contains($0)}) else {return false}
        return Wagtail.allCases.allSatisfy {minds[$0].valid(self,start,pair.scene[$0])}
    }

    mutating func stepWagtails() {
        guard let start=socialStart,setting.terrain==1,let clock=season else {return}
        var pair=wagtails ?? Wagtails(start:start)
        pair.advance(self,clock)
        wagtails=pair
    }
}

// The same silhouettes the birds can encounter on this bank, sampled
// before either bird acts. Nobody gets the other bird's private memory.
private struct BankSight {
    let actor:BankVisitor
    let point:P
    let heading:Float
    let pace:Float
    let rising:Bool

    static func around(_ w:World,_ scene:WagtailScene)->[Self] {
        func near(_ p:P)->Bool {
            distance_squared(p,scene.white.p)<16 || distance_squared(p,scene.black.p)<16
        }
        var result=[Self]()
        for a in w.people where a.trip==nil && a.passage==nil && near(a.p) {
            guard let actor=BankVisitor(a) else {continue}
            result.append(Self(actor:actor,point:a.p,heading:a.heading,pace:a.pace,rising:false))
        }
        for a in w.ecology.animals where near(a.p) {
            guard let actor=BankVisitor(a),a.nestID==nil,(a.flight?.height ?? 0)<1.15 else {continue}
            result.append(Self(actor:actor,point:a.p,heading:a.heading,pace:a.pace,rising:(a.flight?.vertical ?? 0)>0.56))
        }
        return result
    }

    func towards(_ p:P)->Float {
        dot(p-point,P(sin(heading),cos(heading)))/max(0.01,distance(p,point))
    }
    func reach(_ p:P,_ memory:Float)->Float {
        let looking=sat(towards(p)),closing=looking*sat(pace)
        let radius:Float
        switch actor.kind {
        case .cat:radius=1.28+0.58*looking+0.66*closing
        case .fox:radius=1.75+0.57*closing
        case .dog:radius=0.97+0.65*closing
        case .person:radius=0.84+0.21*looking+0.65*closing
        case .hare:radius=0.34+0.2*closing
        case .sparrow:radius=rising ? 1.61:0.25
        }
        return max(0.22,radius*(1+0.44*memory))
    }
}

private extension WagtailMind {
    mutating func retain(_ w:World,_ newDay:Bool) {
        if let subject,!subject.exists(w) {
            if action == .catchFly {self.subject=nil}
            else {notice(.search,w.tick)}
        }
        encounters.removeAll{!$0.actor.exists(w)}
        if newDay {
            for i in encounters.indices {encounters[i].fear*=0.86}
            for i in learned.indices {
                learned[i].risk*=0.75
                learned[i].displaced*=0.76
                learned[i].reward*=0.89
            }
        }
    }

    // The survey does not follow the birds to a sleeping tree. Choose
    // where each one will rejoin the river at first light. A productive
    // stretch nearby need not be abandoned every evening. Keep to this
    // bird's own reach of the river and never wait on a road overnight.
    func firstLight(_ id:Wagtail,_ p:P)->Int {
        let home=WagtailSite.all[id.home].p
        var closest=id.home,cost=distance(p,home)
        for (i,q) in WagtailSite.all.enumerated() where q.wet && home.y*q.p.y>0 {
            let m=learned[i]
            guard m.reward>0.1,m.risk<0.28,m.displaced<0.42 else {continue}
            let score=distance(p,q.p)+8*m.risk+5*m.displaced-1.5*m.reward
            if score<cost {closest=i;cost=score}
        }
        return closest
    }
    func fear(_ who:BankVisitor)->Float {
        encounters.first{$0.actor==who}?.fear ?? 0
    }

    // One update per encounter. A passer-by already receding from the
    // feeding site need not cost the bird another meal. An actual flush
    // always carries new information, including about a familiar person.
    mutating func remember(_ who:BankVisitor,_ tick:Int,_ fled:Bool) {
        var value:Float=0
        if let i=encounters.firstIndex(where:{$0.actor==who}) {
            if !fled && tick-encounters[i].at<90 {return}
            value=encounters.remove(at:i).fear
        }
        if encounters.count>=6 {
            let lost=encounters.removeFirst()
            if lost.actor==subject {
                if action == .catchFly {subject=nil}
                else if action == .tolerate {notice(.search,tick)}
            }
        }
        value += fled ? (1-value)*0.49:(-1-value)*0.29
        encounters.append(BankEncounter(actor:who,at:tick,fear:value))
    }

    func nearest(_ all:[BankSight],at p:P)->(BankSight,Float)? {
        var winner:BankSight?
        var closest:Float=1.86
        for a in all {
            let gap=distance(p,a.point)
            guard gap<3.55 else {continue}
            let urgency=gap/a.reach(p,fear(a.actor))
            if urgency<closest {closest=urgency;winner=a}
        }
        return winner.map{($0,closest)}
    }

    // No census of distant food. Nearby insects or a bird feeding in
    // sight give direct evidence. Further away, use the bird's own visits.
    mutating func depart(_ id:Wagtail,_ p:P,_ context:BankContext,_ action:BankAction,
                         _ rng:inout RNG,_ subject:BankVisitor?=nil) {
        let peer=context.other(id)
        let local=context.contacts.filter{distance_squared($0.point,p)<16}
        var best:Float = -.infinity
        var destination=site
        var reason=action
        var neutral:Float = -.infinity
        var unfamiliar=site
        func shortage(_ i:Int)->Float {
            guard let last=learned[i].depleted,distance(WagtailSite.all[i].p,p)>=3.85 else {return 0}
            return 0.91*(1-smooth(25,164,Float(context.tick-last)))
        }
        for (i,q) in WagtailSite.all.enumerated() where i != site {
            let d=distance(q.p,p)
            let memory=learned[i]
            let water:Float=id == .black ? 0.34:-0.22
            let visible=d<3.85
            let known:Float=visible ? (context.scene.insects[i]>0 ? 0.36:-1.65):0
            var value=known+rng.r(-0.37,0.37)+(q.wet ? water:0)-min(1.45,d*(0.052+0.042*hunger))
            if let peer,distance(p,peer.p)<5.4,distance(q.p,peer.p)<0.72 {
                value += id == .black && peer.peck>0 ? 0.53:-1.95
            }
            if let (_,urgency)=nearest(local,at:q.p),urgency<1.28 {value-=2.8}
            if action == .shelter {value+=i==id.home ? 2.7:0}
            if let subject,let a=local.first(where:{$0.actor==subject}) {
                let threat=a.point-p
                value-=1.82*max(0,dot(q.p-p,threat)/max(0.01,d*length(threat)))
            }
            if value>neutral {neutral=value;unfamiliar=i}
            value+=memory.reward*(0.88+0.41*hunger)-memory.risk*1.83-memory.displaced*1.41
            value-=shortage(i)
            if value>best {best=value;destination=i}
        }
        // Attribute the choice to experience only if it actually changed
        // the winning ground with the same exploration draws.
        if (action == .search || action == .empty) && unfamiliar != destination {
            let prior=learned[unfamiliar],next=learned[destination]
            let displaced=(prior.displaced-next.displaced)*1.41
            let wary=(prior.risk-next.risk)*1.83
            let gain=(next.reward-prior.reward)*(0.88+0.41*hunger)
            let lack=shortage(unfamiliar)-shortage(destination)
            let strongest=max(0.05,displaced,wary,gain,lack)
            if displaced==strongest {reason = .avoid}
            else if wary==strongest {reason = .waryPlace}
            else if gain==strongest && next.reward>0.05 {reason = .returnForFood}
        }
        notice(reason,context.tick,subject)
        site=destination;airborne=true;strike=0;pause=0
    }
}

// The next bird reads the preceding step, including the position of a
// neighbour's take-off. Only a direct alarm can be passed on.
private struct BankContext {
    let scene:WagtailScene
    let whiteAlarm,blackAlarm:Bool
    let contacts:[BankSight]
    let white,black:Bool
    let tick:Int
    let beats:Int
    let danger:Bool
    func other(_ id:Wagtail)->WagtailPose? {
        (id == .white ? black:white) ? scene[id.other]:nil
    }
}

private extension WagtailMind {
    mutating func react(_ bird:inout WagtailPose,_ id:Wagtail,_ context:BankContext,
                        _ rng:inout RNG)->Bool {
        let now=context.tick
        let atRisk=nearest(context.contacts,at:bird.p)
        if context.danger {
            if site != id.home {depart(id,bird.p,context,.shelter,&rng)}
            else {notice(.shelter,now);strike=0;pause=10}
            return true
        }
        if let (a,r)=atRisk,r<1 {
            remember(a.actor,now,true)
            learned[site].risk+=0.62*(1-learned[site].risk)
            depart(id,bird.p,context,.flush,&rng,a.actor)
            return true
        }
        if let other=context.other(id) {
            let gap=distance(other.p,bird.p)
            let heard=id == .white ? context.blackAlarm:context.whiteAlarm
            if heard,gap<4.75,other.spread>0.1 {
                // Do not relay a chase or a return to a feeding ground.
                // A hungry bird farther away may simply look up.
                if gap<2.95 || hunger<0.64 {
                    depart(id,bird.p,context,.alarmed,&rng)
                } else {
                    pause=9;strike=0
                    bird.turn(atan2(other.p.x-bird.p.x,other.p.y-bird.p.y),0.45)
                    notice(.alarmed,now)
                }
                return true
            }
            if id == .white,gap<2.74,other.approaching(bird.p) {
                learned[site].displaced+=0.72*(1-learned[site].displaced)
                depart(id,bird.p,context,.yield,&rng)
                return true
            }
        }
        if let (a,r)=atRisk {
            let receding=a.towards(bird.p)<(-0.12) && a.pace>0.18
            let neutral=a.reach(bird.p,0)
            let known=encounters.contains{
                $0.actor==a.actor && $0.fear<(-0.14) && (now-$0.at>=90 || subject==a.actor && action == .tolerate)
            }
            let passed=receding && (a.actor.kind == .person || a.actor.kind == .dog)
            // Show the effect on a second encounter even if the walker
            // is still coming closer. A direct flush takes priority.
            if known && (passed || distance(bird.p,a.point)<neutral),
               action != .tolerate || subject != a.actor {
                notice(.tolerate,now,a.actor)
            }
            if passed {remember(a.actor,now,false)}
            else if r<1.23 && strike==0 && hunger<0.81 && a.actor.kind != .sparrow && !known {
                if subject != a.actor || action != .wary {notice(.wary,now,a.actor)}
                bird.turn(atan2(a.point.x-bird.p.x,a.point.y-bird.p.y),0.39)
                return true
            }
        }
        return false
    }

    mutating func landStep(_ b:inout WagtailPose,_ id:Wagtail,_ context:BankContext,
                           _ w:World,_ count:inout Int,_ rng:inout RNG) {
        let station=WagtailSite.all[site]
        let tick=context.tick
        b.pace=0;b.spread=0;b.peck=0;b.bank*=0.38
        b.level=station.level(b.p,w)
        if react(&b,id,context,&rng) {return}
        if pause>0 {pause=max(0,pause-context.beats);return}
        if strike>0 {
            // The bird has committed to a particular insect. It is still
            // available if danger interrupts the stroke before contact.
            let prior=strike
            strike=max(prior>4 ? 4:0,strike-context.beats)
            b.peck=sin(Float(strike)*Float.pi/8)
            if prior>4 && strike<=4 && count>0 {
                count-=1
                learned[site].depleted=count==0 ? tick:nil
                hunger=max(0,hunger-0.21)
                learned[site].reward+=0.42*(1-learned[site].reward)
                learned[site].risk*=0.64
                learned[site].displaced*=0.76
                // A previous uneventful pass can make this exact
                // contact possible. Mention that individual only when
                // a first encounter this close would have interrupted it.
                let familiar=context.contacts.first {a in
                    fear(a.actor)<0 && distance(a.point,b.p)<a.reach(b.p,0)
                }
                notice(.catchFly,tick,familiar?.actor)
            }
            if strike==0 {pause=Int(rng.r(5,15))}
            return
        }
        if hunger<0.12 {
            pause=Int(rng.r(14,25));notice(.rest,tick)
            return
        }
        if id == .black,let other=context.other(id),other.peck>0.14,
           distance(b.p,other.p)<4.9,
           let occupied=WagtailSite.all.firstIndex(where:{distance_squared($0.p,other.p)<0.02}),
           occupied != site,count<=1 && rng.r()<0.67 {
            // The other bird's catch is visible evidence, not a read of
            // its destination. Head to the place it currently occupies.
            if learned[occupied].risk<0.48 {
                site=occupied;airborne=true;notice(.chase,tick);return
            }
        }
        if count==0 {
            // Finding an empty patch on arrival is different from
            // taking the last insect oneself.
            if action != .catchFly && action != .rest {
                learned[site].reward+=0.33*(-1-learned[site].reward)
            }
            learned[site].depleted=tick
            depart(id,b.p,context,.empty,&rng)
            return
        }
        let point=station.feet(count)
        let gap=distance(b.p,point)
        let yaw=station.heading(count)
        b.turn(yaw,0.38)
        if gap>0.002 {
            guard cos(yaw-b.yaw)>0.97 else {return}
            let step=min(gap,0.021)
            b.p+=(point-b.p)*(step/gap)
            b.level=station.level(b.p,w)
            b.pace=step*10
            b.stride=(b.stride+tau*step/0.084).truncatingRemainder(dividingBy:tau)
            if action != .stalk {notice(.stalk,tick)}
        } else if cos(b.yaw-yaw)>0.9995 {
            strike=8
        }
    }
}

private extension WagtailMind {
    // Long trips follow the open channel, within sight of the next bend.
    // Leave the two roadside corridors perpendicular to the bank first.
    func guide(_ p:P,_ end:P,_ lane:Float)->P {
        let d=end.y-p.y
        if abs(p.y)>4.6 && abs(d)>1.48 {
            let z=p.y+copysign(1.34,d)
            return P(stream(z)+lane,z)
        }
        if abs(end.y)>6 && abs(d)>1.48 {
            let z=copysign(4.9,end.y)
            if abs(p.y)<=4.6 {return P(stream(z)+lane,z)}
        }
        return end
    }

    mutating func fly(_ b:inout WagtailPose,_ id:Wagtail,_ context:BankContext,
                      _ w:World,_ rng:inout RNG) {
        b.peck=0;b.pace=0
        let station=WagtailSite.all[site]
        // On the first part of a flight aim for the patch, not for prey
        // that would still be invisible from across the river.
        let near=distance(station.p,b.p)<1.42
        let count=context.scene.insects[site]
        let end=near ? station.feet(count):station.p
        let gap=distance(b.p,end)
        let perched=station.level(end,w)
        // A converging neighbour can occupy the same landing spot before
        // either bird is at ground level. Yield on approach, never by
        // moving the neighbour or snapping the bird to another rock.
        if id == .white,!context.danger,let peer=context.other(id),
           distance(peer.p,b.p)<4.8,distance(peer.p,end)<2.6,
           peer.approaching(end) {
            learned[site].displaced+=0.62*(1-learned[site].displaced)
            depart(id,b.p,context,.yield,&rng)
            return
        }
        if near,!context.danger {
            if let (visitor,r)=nearest(context.contacts,at:end),r<1.09 {
                // Finding the landing place occupied is evidence too.
                // Without it a bird can shuttle between two unsafe banks.
                learned[site].risk+=0.53*(1-learned[site].risk)
                depart(id,b.p,context,.wary,&rng,visitor.actor)
                return
            }
        }
        var target=guide(b.p,end,id == .white ? -0.34:0.34)
        // Leave across the approaching bird's path, not vertically into
        // its descending wings. Choose the side leading toward the next
        // feeding ground. This is still a single bounded flight step.
        var veer=false
        if id == .white,let peer=context.other(id) {
            let from=peer.p-b.p
            let nearby=length_squared(from)
            let height=abs(peer.level-b.level)
            let yielding=action == .yield && context.tick-at<8 && nearby<8.5 && height<2.55
            // On a direct alarm the bird can lift into the path of a
            // neighbour descending at that very place.
            let crossing=nearby<1.85 && height<1.46 && peer.spread>0.2 && peer.approaching(b.p)
            if nearby>0.0001 && (yielding || crossing) {
                let across=normalize(P(from.y,-from.x))
                let side:Float=dot(across,target-b.p)>0 ? 1:-1
                for sign in [side,-side] {
                    let alternate=b.p+across*(0.8*sign)
                    if abs(alternate.x)<4.15 && abs(alternate.y)<21 {
                        target=alternate;veer=true
                        break
                    }
                }
            }
        }
        let delta=target-b.p
        let turn=atan2(delta.x,delta.y)
        if length_squared(delta)>0.004 {b.turn(turn,0.59)}
        else {b.turn(station.heading(count),0.36)}
        let cruise:Float=id == .white ? 3.14:2.76
        let launch=b.level<1.25 && gap>0.65
        let height=launch ? cruise:min(cruise,perched+1.75*gap)
        b.level+=min(0.34,max(-0.26,height-b.level))
        let aligned=max(0.18,cos(turn-b.yaw))
        let departing=abs(b.p.y)>1.4 && b.p.y*end.y<0 && abs(b.p.y)<3.55 && b.level<2.37
        let speed:Float=veer ? 0.268:launch || departing ? 0.045:min(0.49,max(0.08,gap*0.47))
        let step=min(length(delta),(veer ? max(0.82,aligned):aligned)*speed)
        b.p+=delta*(step/max(0.001,length(delta)))
        b.spread=min(1,b.spread+0.56)
        if !veer && gap<=0.025 && abs(b.level-perched)<0.04 {
            b.p=end;b.level=perched;b.spread=0;b.bank=0
            airborne=false
            pause=Int(rng.r(5,11))
        }
    }
}

extension Wagtails {
    mutating func advance(_ w:World,_ clock:Season) {
        guard var minds=lives else {return}
        let white=Wagtail.white.present(w),black=Wagtail.black.present(w)
        let now=w.tick
        minds.white.retain(w,clock.changedDay)
        minds.black.retain(w,clock.changedDay)
        let active=white || black
        // At 18 minutes per tick a single wing beat cannot reach the
        // next bank before dusk. Use a bounded series of ordinary flight
        // steps. One reaction and at most one catch per clock tick.
        let beats=clock.span>=Season.pulse/2 ? 4:clock.span>=600 ? 2:1
        // Insects are a separate, finite local resource. The community
        // abundance is an index, not an inventory to withdraw individuals from.
        let danger=w.activeHazard || w.effects.contains{$0.kind==4 && now-$0.tick<80}
        let insects=smooth(2,22,w.temperature)*(w.rain ? 0.67:1)
        let renewal:Float=(0.0036+0.0051*insects)*(0.56+w.habitat*0.55)
        for i in scene.insects.indices where scene.insects[i]<WagtailSite.capacity {
            if white && minds.white.site==i && !minds.white.airborne || black && minds.black.site==i && !minds.black.airborne {continue}
            let wet=WagtailSite.all[i].wet
            let water=wet ? sat(w.waterInNature/8):1
            minds.renewal[i]+=renewal*(0.51+0.49*water)*Float(beats)
            if minds.renewal[i]>=1 {
                minds.renewal[i]-=1
                scene.insects[i]+=1
            }
        }
        let contacts=active ? BankSight.around(w,scene):[]
        let context=BankContext(scene:scene,
            whiteAlarm:minds.white.action == .flush && minds.white.at==now-1,
            blackAlarm:minds.black.action == .flush && minds.black.at==now-1,
            contacts:contacts,white:white,black:black,tick:now,beats:beats,danger:danger)
        for id in Wagtail.allCases {
            var b=scene[id],m=minds[id]
            let present=id == .white ? white:black
            // Random exploration is keyed to the observer and tick. No
            // sequence is shared with the village, a nest or the other bird.
            let stream=UInt64(id.rawValue) &* 0x99a7c1a3cc75f0d9
            var r=RNG(seed:w.setting.seed ^ stream ^ (UInt64(now) &* 0x9e3779b97f4a7c15))
            if !present {
                // Withdraw out of sight as the survey window closes.
                // Do not suspend a flight in mid-air until dawn.
                if m.action != .roost {
                    m.notice(.roost,now)
                    m.strike=0;m.pause=0;b.peck=0;b.pace=0
                    let target=danger ? id.home:m.firstLight(id,b.p)
                    if m.site != target {m.site=target;m.airborne=true}
                }
                if m.airborne {
                    let night=BankContext(scene:scene,whiteAlarm:false,blackAlarm:false,
                                          contacts:[],white:false,black:false,tick:now,beats:beats,danger:true)
                    for _ in 0..<beats where m.airborne {m.fly(&b,id,night,w,&r)}
                }
                m.hunger=min(1,m.hunger+Float(beats)*0.00025)
                scene[id]=b;minds[id]=m
                continue
            }
            if w.socialStart==now-1 || m.action == .roost {
                m.notice(.search,now)
                m.pause=Int(r.r(2,13))
                if w.socialStart==now-1 {m.hunger=r.r(0.28,0.58)}
            }
            if danger && m.airborne && m.site != id.home {m.site=id.home;m.notice(.shelter,now)}
            m.hunger=sat(m.hunger+(m.airborne ? 0.0026:0.0017)*Float(beats))
            for i in m.learned.indices {
                m.learned[i].risk*=0.995
                m.learned[i].displaced*=0.996
            }
            if !m.airborne {
                let location=m.site
                m.landStep(&b,id,context,w,&scene.insects[location],&r)
            }
            for _ in 0..<beats where m.airborne {m.fly(&b,id,context,w,&r)}
            scene[id]=b;minds[id]=m
        }
        lives=minds
    }
}

extension World {
    func fieldReaction(slot:Int)->String? {
        guard let id=Wagtail(rawValue:slot),id.present(self),
              let pair=wagtails,let mind=pair.lives?[id] else {return nil}
        let ground=WagtailSite.all[mind.site].wet ? "水際":"岸辺"
        let partner=id.other.name
        let who=mind.subject?.kind.label ?? ""
        if tick-mind.at<28 || mind.airborne {
            switch mind.action {
            case .shelter:return "危険を避けて川の奥へ"
            case .flush:return (mind.source?.fear ?? 0)>0.57 ? "前にも驚いた"+who+"から離れる":who+"に驚いて飛び立つ"
            case .wary:return who+(mind.airborne ? "を見て着地点を変える":"を警戒して様子を見る")
            case .tolerate:return "見慣れた"+who+"のそばに残る"
            case .alarmed:return partner+(mind.airborne ? "につられて飛ぶ":"に気づいて顔を上げる")
            case .yield:return partner+"に場所を譲る"
            case .chase:return partner+"を追って餌場へ"
            case .avoid:return "前に追われた餌場を避ける"
            case .waryPlace:return "警戒した餌場を避ける"
            case .returnForFood:return "虫のいた"+ground+"へ戻る"
            case .empty:return "虫を探して別の餌場へ"
            case .rest:return ground+"でひと休み"
            case .stalk:return "虫を見つけて小走り"
            case .catchFly:return who.isEmpty ? ground+"の虫を捕らえた":who+"のそばでも虫を捕らえた"
            case .roost,.search:break
            }
        }
        return ground+(mind.airborne ? "へ飛ぶ":"で虫を探す")
    }

    private func bankReaction(_ who:BankVisitor?)->String? {
        guard let who,let pair=wagtails,let lives=pair.lives else {return nil}
        for id in Wagtail.allCases where id.present(self) {
            let m=lives[id]
            if m.subject==who,tick-m.at<26 {
                switch m.action {
                case .flush:return id.name+"が飛び立った"
                case .wary:return id.name+"がこちらを警戒"
                case .tolerate:return id.name+"が見送る"
                case .catchFly:return id.name+"がそばで虫を捕らえた"
                default:break
                }
            }
        }
        return nil
    }
    func fieldWitness(_ a:Person)->String? {bankReaction(BankVisitor(a))}
    func fieldWitness(_ a:Critter)->String? {bankReaction(BankVisitor(a))}
}
