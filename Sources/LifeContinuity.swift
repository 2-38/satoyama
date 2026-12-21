import Foundation

// New observations start only at the recorded transition. Nothing infers
// shared days, visits or emotion histories from a surname, distance or age.
struct SharedDays:Codable,Equatable {
    var first:Int
    var last:Int
    var count:Int
    init(_ day:Int) {first=day;last=day;count=1}
    mutating func include(_ day:Int) {
        guard day>last else {return}
        last=day;count+=1
    }
    func valid(_ since:Int,_ until:Int)->Bool {
        first>=since && first<=last && last<=until && count>0 && count<=last-first+1 &&
        (first==last)==(count==1)
    }
}

extension LifeMood {
    var positive:Bool {self == .joy || self == .pride}
}

// Two appraisals with distinct causes and time courses. There is no
// positive-minus-negative score that could erase either memory.
struct FeelingTrace:Codable,Equatable {
    var cause:LifeEvent
    var tick,day,strength:Int
    var mood:LifeMood {cause.response?.mood ?? .calm}
    var loss:Bool {cause == .bereaved || cause == .lostHome}
    func valid(_ start:Int,_ end:Int,_ firstDay:Int,_ lastDay:Int)->Bool {
        guard let limit=cause.response?.weight else {return false}
        return tick>=start && tick<=end && day>=firstDay && day<=lastDay && (1...limit).contains(strength)
    }
    mutating func pass(_ date:Int,_ traits:V) {
        guard day<date else {return}
        let pace=loss ? 2:(mood == .worry ? 7-Int(traits.z*4):6+Int(traits.y*3))
        strength=max(0,strength-pace)
    }
}

struct LifeDirection:Codable,Equatable {
    let tick,day:Int
    let previous:LifePurpose
    let began,years:Int
    let experience:LifeGoal
    let days:Int
}

struct LifeContinuity:Codable,Equatable {
    let tick,day:Int
    var other:FeelingTrace?
    var outgoing:PendingNote?
    // One bit per quarter of a personal year, not calendar seasons.
    var quarters:UInt8=0
    // Only people who have not reached adulthood during my observation
    // are eligible. Six counters are kept, never one record per day.
    var exploration:[Int]?
    var direction:LifeDirection?
    init(_ tick:Int,_ day:Int,_ age:Int) {
        self.tick=tick;self.day=day
        if age<18 {exploration=Array(repeating:0,count:LifeGoal.allCases.count)}
    }
}

extension World {
    mutating func beginSocialLife() {
        guard lifeStart != nil,socialStart==nil else {return}
        socialStart=tick
        guard var line=lineage else {return}
        for i in line.members.indices where line.members[i].alive {
            let age=line.members[i].age(familyTime)
            line.members[i].life?.continuity=LifeContinuity(tick,day,age)
        }
        lineage=line
    }
}

extension ResidentLife {
    var foreground:FeelingTrace? {
        guard let feeling,strength>0 else {return nil}
        return FeelingTrace(cause:feeling,tick:feelingTick,day:changedAt,strength:strength)
    }
    var otherFeeling:FeelingTrace? {continuity?.other}
    var needsCompany:Bool {
        mood == .lonely || mood == .sadness ||
        (otherFeeling.map{($0.mood == .lonely || $0.mood == .sadness) && $0.strength>=18} ?? false)
    }

    // Preserve the original tick when the quieter feeling resurfaces.
    private mutating func arrange(_ a:FeelingTrace?,_ b:FeelingTrace?) {
        var first=a,second=b
        if (first?.strength ?? 0)<(second?.strength ?? 0) {swap(&first,&second)}
        if let leading=first,leading.strength>0 {
            mood=leading.mood;strength=leading.strength;feeling=leading.cause
            changedAt=leading.day;feelingTick=leading.tick
        } else {
            mood = .calm;strength=0;feeling=nil
        }
        continuity?.other=(second?.strength ?? 0)>0 ? second:nil
    }
    mutating func passDay(_ date:Int,_ traits:V) {
        var first=foreground,second=otherFeeling
        first?.pass(date,traits)
        second?.pass(date,traits)
        arrange(first,second)
    }

    mutating func appraise(_ event:LifeMemory) {
        guard let (next,weight)=event.kind.response else {return}
        var a=foreground,b=otherFeeling
        if event.kind == .safe {
            guard a?.cause == .storm || b?.cause == .storm else {return}
            if a?.cause == .storm {a=nil}
            if b?.cause == .storm {b=nil}
        }
        // A greeting may ease loneliness. It cannot undo bereavement,
        // and time together does not retroactively fix a water shortage.
        if [.met,.walked,.receivedWater,.receivedMeal,.married,.childBorn].contains(event.kind) {
            let relief=event.kind == .met ? 18:32
            if a?.cause == .alone {a!.strength-=relief}
            if b?.cause == .alone {b!.strength-=relief}
        }
        let offered=FeelingTrace(cause:event.kind,tick:event.tick,day:event.day,strength:weight)
        if let first=a,first.mood.positive != next.positive {swap(&a,&b)}
        if a==nil && b?.mood.positive==next.positive {swap(&a,&b)}
        if let old=a {
            // A minor repeated concern cannot replace grief while it is
            // still intense. A more pressing threat may become dominant.
            let slack=old.loss ? 0:8
            if weight+slack>=old.strength {a=offered}
        } else {a=offered}
        arrange(a,b)
    }

    // The two parties must both remember spending time together on
    // different days. A proposal, a refusal or a queued errand is not a date.
    func acquainted(with other:Int,on day:Int)->Bool {
        guard let b=bonds.first(where:{$0.other==other}),let dates=b.shared else {return false}
        return b.trust>=14 && dates.count>=3 && day-dates.first>=90 && day-dates.last<=90 &&
               !(b.exchange?.kind == .turnedDown && day-b.day<7)
    }

    // Reconsider the childhood direction once, after actual practice.
    // No adult arriving with an unknown past is assigned an invented youth.
    mutating func reflectOnGrowingUp(_ age:Int,_ traits:V,_ tick:Int,_ day:Int) {
        guard let sample=continuity?.exploration,age>=18 else {return}
        continuity?.exploration=nil
        var best:LifeGoal?,high:Float = 0
        for goal in LifeGoal.allCases where goal != .learn {
            let n=sample[goal.rawValue]
            guard n>=12 else {continue}
            let affinity:Float
            switch goal {
            case .fields,.craft:affinity=traits.x
            case .family,.friends:affinity=traits.y
            case .water:affinity=traits.z
            case .learn:continue
            }
            let normalized=Float(n)/Float(LifePurpose(goal).days)
            let score=normalized/(normalized+6)+affinity*0.52+(goal==self.goal ? 0.1:0)
            if score>high {best=goal;high=score}
        }
        guard let practice=best else {return}
        let next=LifePurpose(practice)
        guard next != purpose else {return}
        continuity?.direction=LifeDirection(tick:tick,day:day,previous:purpose,began:purposeSince,
                                             years:purposeYears,experience:practice,days:sample[practice.rawValue])
        purpose=next;purposeSince=day;purposeYears=0;yearDays=0;lastContribution=0
        continuity?.quarters=0
        remember(.chosePurpose,tick,day,aim:practice)
    }
}

extension ResidentLife {
    // Validate before indexing a practice counter, comparing counts or
    // subtracting dates. The original life record stays readable as-is.
    func validDirection(_ first:LifeMemory,_ lastDay:Int,_ tick:Int,_ since:Int?,_ alive:Bool)->Bool {
        let past=continuity?.direction
        let choices=memories.filter{$0.kind == .chosePurpose}
        let milestones=memories.filter{$0.kind == .fulfilled}
        guard purposeSince>=first.day,purposeSince<=lastDay,purposeYears>=0,
              purposeYears<=(lastDay-purposeSince)/365+1,
              (0...purpose.days).contains(yearDays),
              lastContribution==0 || (lastContribution>=purposeSince && lastContribution<=lastDay),
              yearDays==0 || (lastContribution>=purposeSince &&
                            (lastContribution-purposeSince)/365==(lastDay-purposeSince)/365),
              milestones.filter({$0.purpose==purpose}).count==(purposeYears>=3 ? 1:0),
              milestones.allSatisfy({$0.purpose==purpose ? $0.day>=purposeSince:
                  (past != nil && $0.purpose==past?.previous && $0.day<purposeSince)}) else {return false}
        if let old=past {
            guard old.previous != purpose,old.began==first.day,old.day==purposeSince,
                  old.years>=0,old.years<=(old.day-old.began)/365+1,
                  old.experience != .learn,LifePurpose(old.experience)==purpose,
                  old.days>=12,old.days<=experience[old.experience.rawValue],
                  old.tick<=tick,choices.count==1,choices.first?.tick==old.tick,
                  choices.first?.day==old.day,choices.first?.goal==old.experience,
                  milestones.filter({$0.purpose==old.previous}).count==(old.years>=3 ? 1:0)
            else {return false}
        } else if !choices.isEmpty || purposeSince != first.day {return false}
        guard let c=continuity else {
            return (since==nil || !alive) && bonds.allSatisfy{$0.shared==nil}
        }
        guard let since,c.tick==max(since,first.tick),c.tick<=tick,c.day>=first.day,c.day<=lastDay,
              c.tick != first.tick || c.day==first.day else {return false}
        if countsQuarters(lastDay),yearDays>0 {
            let q=(lastContribution-purposeSince)%365*4/365
            guard c.quarters>0,c.quarters.nonzeroBitCount<=yearDays,
                  c.quarters>>q==1,
                  !completedYear || purposeYears>0 else {return false}
        } else if c.quarters != 0 {return false}
        if let old=past {
            guard old.day>=c.day,old.days<=old.day-c.day+1,old.tick>=c.tick,
                  c.exploration==nil else {return false}
        }
        if let sample=c.exploration {
            guard sample.count==experience.count else {return false}
            for (n,all) in zip(sample,experience) {
                guard n>=0,n<=all,n<=lastDay-c.day+1 else {return false}
            }
        }
        if let other=c.other {
            guard let main=foreground,main.mood.positive != other.mood.positive,
                  main.strength>=other.strength,other.valid(first.tick,tick,first.day,lastDay) else {return false}
        }
        for b in bonds {
            if let dates=b.shared,!dates.valid(c.day,b.day) {return false}
        }
        return true
    }
}

extension World {
    var validSocialPositions:Bool {
        if socialStart==nil {
            return people.allSatisfy{$0.visitID==nil && $0.nearSince==nil && $0.passage==nil && $0.detour==nil && $0.pet?.placed==nil}
        }
        guard let start=socialStart,let lives=lifeStart,start>=lives,start<=tick else {return false}
        for p in people {
            if let a=p.pet,let move=a.placed {
                guard move.tick>=start,move.tick<=tick,move.from != move.to,
                      a.mother>0,let line=lineage,line.members.indices.contains(move.from),
                      line.members.indices.contains(move.to),
                      let pedigree=kennel?.stock?.family[a.id],pedigree.mother==a.mother,
                      pedigree.kind==p.species,line.members[move.to].life?.continuity != nil,
                      line.members[move.from].life?.continuity != nil,
                      !line.members[move.to].alive || a.keeper==move.to else {return false}
            }
            if let route=p.detour {
                guard route.began>=start,route.valid(tick,p.p),p.trip==nil,p.passage==nil,
                      p.crossing==nil,p.atCup==nil else {return false}
            }
            if let trip=p.passage {
                if let entry=trip.indoorsSince {
                    guard trip.inside,let started=trip.arrived,let until=season?.elapsed,
                          started>=0,entry>=started,entry<=until,entry-started>=Doorway.frames-1 else {return false}
                }
                guard builtDoor(trip.lot),(1...Doorway.frames).contains(trip.step),
                      let at=trip.arrived,at>=0,let until=season?.elapsed,at<=until,
                      (p.species==0 ? p.identity != nil:p.pet != nil),p.intent=="夜の休息",p.visitID==nil,
                      p.crossing==nil,p.trip==nil,!trip.leaving || !trip.inside else {return false}
            } else if p.intent=="夜の休息" {return false}
            if let peer=p.visitID {
                guard p.identity != nil,p.identity != peer,p.species==0,
                      lineage?.members.indices.contains(peer)==true else {return false}
            }
            if let t=p.nearSince {
                guard p.visitID != nil,t>=start,t<=tick else {return false}
            }
        }
        return true
    }
}

extension ResidentLife {
    // No quarterly history can be inferred from a v12 total. Finish
    // an already running period under its old rule, then count actual
    // dates from the first full personal year. The first period of a
    // new direction is always observed from its beginning.
    func countsQuarters(_ date:Int)->Bool {
        guard let c=continuity,date>=purposeSince else {return false}
        let start=date-(date-purposeSince)%365
        return start>c.day || (start==c.day &&
                (c.tick==memories.first?.tick || c.direction != nil))
    }
    var completedYear:Bool {
        guard yearDays==purpose.days else {return false}
        return !countsQuarters(lastContribution) || (continuity?.quarters.nonzeroBitCount ?? 0)>=3
    }
    func purposeOpportunity(_ today:Int)->Bool {
        if yearDays<purpose.days {return true}
        guard !completedYear,today>=purposeSince,let c=continuity else {return false}
        let q=(today-purposeSince)%365*4/365
        return c.quarters & (1<<q)==0
    }
    func sustainedPractice(_ date:Int)->String? {
        guard countsQuarters(date),let c=continuity else {return nil}
        let q=(date-purposeSince)%365*4/365
        let marks=(0...3).map{ i in c.quarters & (1<<i) != 0 ? "●":i>q ? "─":"○" }
        return marks.joined(separator:" ")+"　今期は"+String(c.quarters.nonzeroBitCount)+" / 4 区間で実践（目標3）"
    }
}

extension World {
    // Match a visible cue against this person's own history at the
    // selected date. Looking at the panel must not rehearse the memory,
    // rewrite a date or let a later event enter a replay.
    func earlierExperience(_ person:Resident)->(cue:String,record:LifeMemory)? {
        guard person.alive,socialStart != nil,let life=person.life,life.continuity != nil,
              let a=people.first(where:{$0.identity==person.id}) else {return nil}
        let memories=life.memories.reversed().filter{
            $0.tick<tick && $0.day<day && $0.tick != life.feelingTick && $0.tick != life.otherFeeling?.tick
        }
        if let other=a.visitID,let start=a.nearSince,
           people.contains(where:{$0.identity==other && $0.visitID==person.id && $0.nearSince==start}),
           let previous=memories.first(where:{$0.other==other}) {
            return ("今、話している相手",previous)
        }
        if a.passage==nil,let previous=memories.first(where:{ memory in
            guard let id=memory.companion,
                  let animal=people.first(where:{$0.pet?.id==id}),animal.passage==nil else {return false}
            return Walkway.visible(a.p,animal.p)
        }) {
            let dog=previous.companion.flatMap{kennel?.stock?.family[$0]?.kind}==1
            return (dog ? "そばの犬":"そばの猫",previous)
        }
        if let home=a.passage?.lot ?? (a.intent=="帰宅" ? person.home:nil),
           let previous=memories.first(where:{$0.lot==home}) {
            return ("帰る家のある場所",previous)
        }
        let aim:LifeGoal
        let reminder:String
        switch a.intent {
        case "畑仕事":aim = .fields;reminder="今の畑仕事"
        case "普請":aim = .craft;reminder="今の普請"
        case "水場の見回り":aim = .water;reminder="今の見回り"
        case "親と一緒":aim = .learn;reminder="親と過ごす時間"
        default:return nil
        }
        if let previous=memories.first(where:{$0.goal==aim &&
            [.practiced,.achieved,.chosePurpose,.changedGoal].contains($0.kind)}) {
            return (reminder,previous)
        }
        return nil
    }
}
