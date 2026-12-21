import Foundation
import simd

// Civil days measure the duration of an experience. A simulation tick is
// the replay address. familyTime is only for age and family transitions.
extension World {
    private func lifeTarget(_ goal:LifeGoal,_ member:Resident)->Int {
        let base:Int
        switch goal {
        case .learn:base=90
        case .fields:base=24
        case .craft:base=10
        case .water:base=25
        case .friends:base=8
        case .family:base=14
        }
        return base+Int(Float(base)*0.42*member.personality.x)
    }
    private func hasKin(_ m:Resident,_ line:Lineage)->Bool {
        if m.partner != nil {return true}
        return m.parents.contains{line.members[$0].alive} || m.children.contains{line.members[$0].alive}
    }

    // A person's own experience and new responsibilities can change their
    // priorities. No sampling here can consume any of the world's RNG streams.
    private func ambition(_ m:Resident,_ line:Lineage,_ life:ResidentLife?)->(LifeGoal,LifeReason) {
        let x=m.personality
        let kin=hasKin(m,line)
        if m.age(familyTime)<12 {
            return kin && m.parents.contains(where:{line.members[$0].alive}) ? (.learn,.child):(.friends,.visitor)
        }
        let curious:LifeReason=m.parents.isEmpty ? .curious:.grown
        var options=[(LifeGoal,LifeReason,Float)]()
        if kin {options.append((.family,.kin,0.8+x.y*0.8))}
        options.append((.friends,life==nil ? .visitor:.close,0.38+x.y*1.45))
        options.append((.water,.caution,0.36+x.z*1.50))
        if lots.contains(where:{$0.use == .farm}) {
            options.append((.fields,curious,0.4+x.x*1.5))
        }
        if day<32 || lots.contains(where:{$0.work>0 || $0.damage>0 || $0.renewal != nil}) {
            options.append((.craft,curious,0.78+x.x))
        }
        var best:Float = -.infinity
        var picked:(LifeGoal,LifeReason)=(.friends,.visitor)
        for (aim,reason,base) in options {
            if aim==life?.goal {continue}
            let done=life?.experience[aim.rawValue] ?? 0
            let familiar=min(0.40,Float(done)*0.014)
            let recent=life?.memories.suffix(10).contains{$0.kind == .achieved && $0.goal==aim} == true
            let vocation:Float=life?.purpose.values(aim)==true ? 0.29:0
            let value=base+familiar+vocation-(recent ? 0.68:0)
            if value>best {
                best=value
                picked=(aim,done>=5 ? .practice:reason)
            }
        }
        return picked
    }

    private func startingLife(_ m:Resident,_ line:Lineage,_ kind:LifeEvent)->ResidentLife {
        let (aim,why)=ambition(m,line,nil)
        var l=ResidentLife(goal:aim,motive:why,day:day,target:lifeTarget(aim,m))
        if socialStart != nil,kind == .born,let parent=m.parents.first,
           let origin=line.members[parent].life?.lostAddress,awaitingRepair(origin) {
            // Follow the household home. The child did not experience the
            // earlier loss, and has not yet lived in the repaired house.
            l.lostAddress=origin
        } else if lots.indices.contains(m.home),lots[m.home].use.beds>0 {
            l.address=m.home;l.atHomeSince=lots[m.home].homeSince
        }
        if socialStart != nil {l.continuity=LifeContinuity(tick,day,m.age(familyTime))}
        l.remember(kind,tick,day)
        return l
    }
    mutating func beginResidentLives() {
        guard season?.housingVersion==1,lifeStart==nil else {return}
        lifeStart=tick
        guard var line=lineage else {return}
        for i in line.members.indices where line.members[i].alive {
            line.members[i].life=startingLife(line.members[i],line,.continued)
        }
        lineage=line
    }

    mutating func recordFamilyChanges(from old:Lineage?) {
        guard var line=lineage else {return}
        let count=old?.members.count ?? 0
        for id in count..<line.members.count {
            let m=line.members[id]
            line.members[id].life=startingLife(m,line,m.parents.isEmpty ? .arrived:.born)
        }
        for id in line.members.indices {
            let member=line.members[id]
            guard let old,id<count else {continue}
            let prior=old.members[id]
            if prior.alive && !member.alive {
                line.members[id].life?.newYear(day)
                line.members[id].life?.finalDay=day
                line.members[id].life?.continuity?.outgoing=nil
                for k in line.members.indices where line.members[k].alive {
                    let r=line.members[k]
                    if r.life?.continuity?.outgoing?.to==id {line.members[k].life?.continuity?.outgoing=nil}
                    guard prior.familyOf(k) || (r.life?.trust(id) ?? 0)>=32 else {continue}
                    line.members[k].life?.remember(.bereaved,tick,day,other:id)
                    if r.age(familyTime)>=12,r.life?.goal != .family,hasKin(r,line) {
                        line.members[k].life?.pursue(.family,.loss,lifeTarget(.family,r),tick,day)
                    }
                }
            }
            guard member.alive else {continue}
            if let mate=member.partner,mate != prior.partner {
                line.members[id].life?.remember(.married,tick,day,other:mate)
            }
            for child in member.children.dropFirst(prior.children.count) {
                line.members[id].life?.remember(.childBorn,tick,day,other:child)
                line.members[id].life?.pursue(.family,.newChild,lifeTarget(.family,member),tick,day)
            }
        }
        lineage=line
        updateAddresses()
    }
    mutating func updateAddresses() {
        guard lifeStart != nil,var line=lineage else {return}
        var displaced=false
        for id in line.members.indices where line.members[id].alive {
            let m=line.members[id]
            guard var l=m.life else {continue}
            if let house=l.address,lots[house].damage>0,l.lostAddress != house {
                l.remember(.lostHome,tick,day,lot:house);l.lostAddress=house
                if m.age(familyTime)>=12 {l.pursue(.craft,.repair,lifeTarget(.craft,m),tick,day)}
                line.members[id].life=l
            }
            if l.lostAddress != nil {displaced=true}
        }
        if socialStart != nil && displaced {temporaryHomes(&line)}
        for id in line.members.indices where line.members[id].alive {
            let m=line.members[id]
            guard var l=m.life else {continue}
            if socialStart != nil,let house=l.lostAddress,awaitingRepair(house) {continue}
            if lots.indices.contains(m.home),lots[m.home].use.beds>0 {
                let stamp=lots[m.home].homeSince
                if l.address != m.home {
                    l.remember(l.address==nil ? .firstHouse:.moved,tick,day,lot:m.home)
                } else if stamp != l.atHomeSince || l.lostAddress==m.home {
                    l.remember(.rebuilt,tick,day,lot:m.home)
                }
                l.address=m.home;l.atHomeSince=stamp;l.lostAddress=nil
            }
            if m.life?.address != l.address || l.atHomeSince != m.life?.atHomeSince || l.lostAddress != m.life?.lostAddress {
                line.members[id].life=l
            }
        }
        lineage=line
    }

    // A threat is experienced, not just a global weather flag. A family
    // outside the affected area will not remember having fled.
    mutating func updateSafety() {
        guard lifeStart != nil else {return}
        let today=day
        for p in people {
            guard let id=p.identity,let l=lineage?.members[id].life else {continue}
            let danger=p.flee>tick
            if danger && !l.wasUnsafe {
                lineage?.members[id].life?.wasUnsafe=true
                lineage?.members[id].life?.remember(.storm,tick,today)
            } else if !danger && l.wasUnsafe && !activeHazard {
                lineage?.members[id].life?.wasUnsafe=false
                lineage?.members[id].life?.remember(.safe,tick,today)
            }
        }
    }
    mutating func dailyLives() {
        updateAddresses()
        guard var line=lineage else {return}
        let farm=lots.contains{$0.use == .farm}
        let works=lots.contains{$0.work>0 || $0.damage>0 || $0.renewal != nil}
        for id in line.members.indices where line.members[id].alive {
            let m=line.members[id]
            guard var l=m.life else {continue}
            let x=m.personality,young=m.age(familyTime)<12
            l.newYear(day)
            l.fade(day,x)
            l.reflectOnGrowingUp(m.age(familyTime),x,tick,day)
            let kin=hasKin(m,line)
            let duration=day-l.goalSince
            let stopped=day-max(l.goalSince,l.lastPractice)
            let finished=l.progress==l.target
            let parent=m.parents.contains{line.members[$0].alive}
            let changed=(l.goal == .learn && (!young || !parent)) || (l.goal == .family && !kin)
            let unavailable=(l.goal == .fields && !farm) || (l.goal == .craft && !works)
            if changed || (!young && ((finished && stopped>=7) || stopped>135 || (unavailable && stopped>=45))) {
                let (next,reason)=ambition(m,line,l)
                l.pursue(next,finished ? .accomplished:reason,lifeTarget(next,m),tick,day)
            }
            // Different thresholds, losses and social needs bring about
            // different responses in people living in the same village.
            if water<6+x.z*12 && (l.lastWater==0 || day-l.lastWater>=30) {
                l.lastWater=day
                l.remember(.shortWater,tick,day)
                if !young && duration>=21 && x.z>0.42 && water<12 && l.goal != .family {
                    l.pursue(.water,.waterLow,lifeTarget(.water,m),tick,day)
                }
            }
            if food<4+x.z*8 && (l.lastFood==0 || day-l.lastFood>=30) {
                l.lastFood=day
                l.remember(.shortFood,tick,day)
                if !young && duration>=21 && food<7 && farm && l.goal != .family {
                    l.pursue(.fields,.foodLow,lifeTarget(.fields,m),tick,day)
                }
            }
            let alone=day-l.lastContact
            if alone>=25-Int(x.y*17) && (l.lastAlarm==0 || day-l.lastAlarm>=21) && !activeHazard {
                l.lastAlarm=day;l.remember(.alone,tick,day)
                if !young && duration>75 && alone>30 && l.goal != .family && l.mood == .lonely {
                    l.pursue(kin ? .family:.friends,.quiet,lifeTarget(kin ? .family:.friends,m),tick,day)
                }
            }
            line.members[id].life=l
        }
        lineage=line
    }
}

extension World {
    func lifeOutlook(_ id:Int)->String? {
        guard let line=lineage,line.members.indices.contains(id),
              let l=line.members[id].life,line.members[id].alive else {return nil}
        if let p=people.first(where:{$0.identity==id}) {
            if p.flee>tick || activeHazard {return "まずは安全な場所へ"}
            if let c=council,!c.complete,c.meeting.helper==id || c.meeting.receiver==id {
                return "今は約束を優先する"
            }
            if p.passage?.inside==true {return "家で休んでいる"}
            if p.intent=="帰宅" || p.passage != nil {return p.passage?.leaving==true ? "家を出るところ":"家で休むために帰るところ"}
            if p.hunger>=0.72 || p.thirst>=0.72 {return "まずは食事と水分をとる"}
        }
        if l.needsCompany {
            return "顔なじみのそばで過ごしたい"
        }
        if l.mood == .worry && l.feeling == .shortWater {return "水場の様子が気になる"}
        if l.goal == .craft && !lots.contains(where:{$0.work>0 || $0.damage>0 || $0.renewal != nil}) {
            return "次の工事が始まるのを待っている"
        }
        if l.progress==l.target {return "やり遂げたことを振り返っている"}
        return l.goal.detail
    }

    // Bias only a free daytime decision. The ordinary policy retains control
    // of hunger, thirst, rest, gifts and appointments. One deterministic
    // fraction of decisions follows a personal priority, never a forced trip.
    func lifePriority(_ a:Person,_ m:Resident,_ choice:Int)->LifeGoal? {
        guard let l=m.life,m.age(familyTime)>=12,!rain,!activeHazard,
              (6...19).contains(hour),a.hunger<0.72,a.thirst<0.72,
              a.trip==nil,a.crossing==nil,a.flee<=tick,a.assignment==nil,
              choice>=2,
              !(council.map{!$0.complete && (m.id==$0.meeting.helper || m.id==$0.meeting.receiver)} ?? false)
        else {return nil}
        let opportunity=(tick &* 37 &+ m.id &* 19 &+ day &* 7) % 101
        if let quiet=l.otherFeeling {
            if quiet.mood == .sadness || quiet.mood == .lonely {
                if opportunity<quiet.strength/3 {return .friends}
            }
            if opportunity<quiet.strength/3 {
                if quiet.cause == .shortWater {return .water}
                if quiet.cause == .shortFood {return .fields}
            }
        }
        switch l.mood {
        case .sadness,.lonely:
            if opportunity<28+l.strength/2 {return .friends}
        case .worry:
            if l.feeling == .shortWater && opportunity<45 {return .water}
            if l.feeling == .shortFood && opportunity<45 {return .fields}
            if opportunity<25 {return nil}
        case .calm,.joy,.pride:break
        }
        guard choice != 3 else {return nil}
        // Even during a change of short-term plans, make time for a lasting
        // commitment. Prefer work that can actually be done in today's village.
        if opportunity>=68 && opportunity<84 && l.purposeOpportunity(day) {
            switch l.purpose {
            case .village:
                return lots.contains(where:{$0.damage>0 || $0.work>0 || $0.renewal != nil}) ? .craft:.fields
            case .food:return .water
            case .home:return m.partner==nil && m.parents.isEmpty && m.children.isEmpty ? .friends:.family
            case .neighbours:return .friends
            }
        }
        guard l.progress<l.target else {return nil}
        let usual=l.mood == .pride ? 63:l.mood == .joy ? 52:40
        return opportunity<usual ? l.goal:nil
    }

    func companionForVisit(_ p:Person,_ m:Resident,family:Bool)->Person? {
        guard let l=m.life else {return nil}
        var best:Person?,score:Float = -.infinity
        let comfort=l.needsCompany
        for peer in people {
            guard let other=peer.identity,other != m.id,peer.trip==nil,peer.crossing==nil,
                  peer.flee<=tick,!busyWalking(peer),!family || m.familyOf(other),
                  abs(peer.p.x)>5.4,hasBridge || p.p.x*peer.p.x>0,
                  !(council.map{!$0.complete && (other==$0.meeting.helper || other==$0.meeting.receiver)} ?? false)
            else {continue}
            if socialStart != nil && !willingToTalk(peer,by:m) {continue}
            let dx=distance(p.p,peer.p)
            if socialStart != nil {
                // A voluntary stop is a local decision. Someone merely
                // passing through cannot know a stranger is waiting on
                // a far street. A close friend or relative can be sought.
                guard !rain,!activeHazard,p.hunger<0.85,p.thirst<0.85,
                      let friend=resident(peer),friend.age(familyTime)>=12,
                      !windingDown(peer,friend) else {continue}
                let familiar=m.familyOf(other) || l.trust(other)>=14
                if !familiar && (dx>6 || p.p.x*peer.p.x<0 || Walkway.row(p.p) != Walkway.row(peer.p)) {
                    continue
                }
                if !familiar && city {
                    let row=Walkway.row(p.p)
                    if (p.p.y-row)*(peer.p.y-row)<0 {continue}
                }
                if !family && l.bonds.contains(where:{$0.other==other && $0.shared?.last==day}) {continue}
                if peer.pace>0.2 && dx>3.9 && !familiar {continue}
            }
            let affinity=Float(l.trust(other))*(comfort ? 0.26:0.09)
            let met=l.bonds.first(where:{$0.other==other})?.day==day
            let warmth:Float=comfort && m.familyOf(other) ? 8:0
            var value=affinity+warmth-min(35,dx)-(met ? 8:0)
            if socialStart != nil {
                if p.p.x*peer.p.x>0 && Walkway.row(peer.p)==Walkway.row(p.p) &&
                   (!city || (p.p.y-Walkway.row(p.p))*(peer.p.y-Walkway.row(p.p))>0) &&
                   dx<3.9 {value+=8}
                if peer.p.x*p.p.x<0 {value-=16}
                if Walkway.row(peer.p) != Walkway.row(p.p) {value-=8}
                if peer.pace>0.1 {value-=2}
                if let bond=l.bonds.first(where:{$0.other==other}),bond.trust>0 {
                    value+=min(5,Float(max(0,day-bond.day))/7)
                }
            }
            if value>score {score=value;best=peer}
        }
        return best
    }
    func personalErrand(_ a:Person,_ j:Int,_ m:Resident,_ home:Int,_ choice:Int,_ site:Int?)->(String,P,Int?)? {
        guard let aim=lifePriority(a,m,choice) else {return nil}
        switch aim {
        case .friends,.family:
            guard let peer=companionForVisit(a,m,family:aim == .family) else {return nil}
            return ("交流",peer.p+P(peer.p.x<a.p.x ? 0.86:-0.86,0),peer.identity)
        case .craft:
            guard let site,let spot=constructionPost(at:site,for:j) else {return nil}
            return ("普請",spot,nil)
        case .fields:
            let options=lots.indices.filter{lots[$0].use == .farm && (hasBridge || entrance($0).x*a.p.x>0)}
            guard !options.isEmpty,people.filter({$0.intent=="畑仕事"}).count<options.count*2 else {return nil}
            guard let plot=options.min(by:{distance(entrance($0),a.p)<distance(entrance($1),a.p)}) else {return nil}
            return ("畑仕事",entrance(plot)+P(Float(m.id%5-2)*0.83,0),nil)
        case .water:
            if city {
                let tap=localStop(a,j,home)
                guard nearVillageTap(tap) && (hasBridge || tap.x*a.p.x>0) else {return nil}
                return ("水場の見回り",tap,nil)
            }
            // Stand back from the narrow north-south path and the drinking
            // spot. Leave room for the next visitor on this bank.
            let r=Walkway.row(a.p)
            let side:Float=abs(r)==30 ? (r>0 ? -1:1):(m.id%2==0 ? 1:-1)
            let bank=P(copysign(4.88+Float(m.id%3)*0.44,a.p.x),r+side*1.06)
            guard !people.contains(where:{$0.intent=="水場の見回り" && $0.identity != m.id && distance($0.goal,bank)<0.72}) else {return nil}
            return ("水場の見回り",bank,nil)
        case .learn:return nil
        }
    }

    private func nearVillageTap(_ point:P)->Bool {
        lots.indices.contains{ i in
            (lots[i].use.beds>0 || lots[i].use == .shop) && distance(entrance(i),point)<3.4
        }
    }

    // Both parties experience a real visit. Approaching someone who has
    // since left, passing by on the bridge or standing in a queue do not count.
    mutating func sharedTime(_ a:Int,_ b:Int,_ kind:LifeEvent) {
        let d=day
        for (id,other) in [(a,b),(b,a)] {
            guard let m=lineage?.members[id],m.alive,var l=m.life else {continue}
            if kind == .met && l.bonds.contains(where:{
                $0.other==other && (l.continuity==nil ? $0.day==d:$0.shared?.last==d)
            }) {continue}
            l.remember(kind,tick,d,other:other)
            if socialStart != nil && kind == .met {
                lineage?.members[id].change.y=min(0.24,m.change.y+0.004)
            }
            if l.purpose == .home && l.trust(other)>=32 {l.contribute(tick,d)}
            if m.parents.contains(other) && m.age(familyTime)<12 {l.practice(.learn,tick,d)}
            if m.familyOf(other) {l.practice(.family,tick,d)}
            if !m.familyOf(other) || kind == .walked {l.practice(.friends,tick,d)}
            lineage?.members[id].life=l
        }
    }

    mutating func recordPractice(_ a:Person) {
        guard let id=a.identity,let m=lineage?.members[id],let l=m.life,
              a.trip==nil,a.crossing==nil,a.flee<=tick,!activeHazard,distance(a.goal,a.p)<0.54 else {return}
        let d=day
        let aim:LifeGoal
        switch a.intent {
        case "畑仕事":
            guard l.practicedOn[LifeGoal.fields.rawValue] != d,
                  lots.indices.contains(where:{lots[$0].use == .farm && distance(entrance($0),a.p)<3.5}) else {return}
            aim = .fields
        case "普請":
            guard l.practicedOn[LifeGoal.craft.rawValue] != d,lots.indices.contains(where:{i in
                (lots[i].work>0 || lots[i].damage>0 || lots[i].renewal != nil) && distance(entrance(i),a.p)<3.2
            }) else {return}
            aim = .craft
        case "水場の見回り":
            guard l.practicedOn[LifeGoal.water.rawValue] != d,a.waterSource==nil,
                  city ? nearVillageTap(a.p) : (4.6...6.0).contains(abs(a.p.x)) else {return}
            aim = .water
        case "交流","親と一緒","遊び":
            if socialStart != nil {return} // Settled once both walkers have moved.
            let child=a.intent != "交流"
            if child && l.practicedOn[LifeGoal.learn.rawValue]==d {return}
            var best:Int?,nearest:Float=2.2
            for p in people {
                guard let peer=p.identity,peer != id,p.trip==nil,p.crossing==nil,p.flee<=tick,
                      !child || m.parents.contains(peer),!busyWalking(p),
                      p.p.x*a.p.x>0,abs(p.p.y-a.p.y)<1.4 else {continue}
                let gap=distance(a.p,p.p)
                if gap<nearest {nearest=gap;best=peer}
            }
            if let peer=best {sharedTime(id,peer,.met)}
            return
        default:return
        }
        lineage?.members[id].life?.practice(aim,tick,d)
    }

    mutating func finishResidentAgreement(_ job:Agreement,from initialPhase:Int) {
        guard lifeStart != nil,job.complete,job.answer.ask,job.answer.silent != true else {return}
        let m=job.meeting,a=m.helper,b=m.receiver,d=day
        guard a != b,lineage?.members.indices.contains(a)==true,lineage?.members.indices.contains(b)==true else {return}
        let pair:(LifeEvent,LifeEvent)
        switch job.phase {
        case 4:pair=m.meal==true ? (.gaveMeal,.receivedMeal):(.gaveWater,.receivedWater)
        case 14:sharedTime(a,b,.walked);return
        case 9,15:pair=job.answer.confirmed==false ? (.turnedDown,.declined):(.declined,.turnedDown)
        case 6:
            guard initialPhase != 0 && initialPhase != 10 else {return}
            if initialPhase==7 {pair=(.declined,.turnedDown)}
            else {pair=m.rendezvous==nil ? (.cancelledHelp,.cancelledHelp):(.cancelledWalk,.cancelledWalk)}
        default:return
        }
        for (id,other,event) in [(a,b,pair.0),(b,a,pair.1)] where lineage?.members[id].alive==true {
            lineage?.members[id].life?.remember(event,tick,d,other:other)
            if event == .gaveWater {lineage?.members[id].life?.practice(.water,tick,d)}
            if (event == .gaveMeal || event == .gaveWater) && lineage?.members[id].life?.purpose == .neighbours {
                lineage?.members[id].life?.contribute(tick,d)
            }
        }
    }
}
