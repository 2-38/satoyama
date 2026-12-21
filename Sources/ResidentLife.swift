import Foundation
import simd

// Only simulation facts are stored. Labels and personal pronouns are rendered
// against the world being viewed, never against the live world during playback.
enum LifeGoal:Int,Codable,CaseIterable {
    case learn,fields,craft,family,friends,water
    var label:String {
        switch self {
        case .learn:return "家族と村を覚える"
        case .fields:return "畑を任される人になる"
        case .craft:return "家づくりの腕を磨く"
        case .family:return "家族と過ごす時間をつくる"
        case .friends:return "気の合う仲間をつくる"
        case .water:return "村の水場を見守る"
        }
    }
    var detail:String {
        switch self {
        case .learn:return "親のそばで一緒に過ごす"
        case .fields:return "畑へ出て作物の世話をする"
        case .craft:return "工事や復旧の現場で働く"
        case .family:return "家族を訪ね、一緒に過ごす"
        case .friends:return "仲間に会いに行くか、一緒に散歩する"
        case .water:return "水場を見回るか、誰かに水を届ける"
        }
    }
    var unit:String {"日"}
}
// A direction for years of life, independent of which opportunity is
// available this week. An active year needs multiple distinct days of
// participation; time alone can never complete a life goal.
enum LifePurpose:Int,Codable,CaseIterable {
    case village,food,home,neighbours
    init(_ first:LifeGoal) {
        switch first {
        case .craft:self = .village
        case .fields,.water:self = .food
        case .learn,.family:self = .home
        case .friends:self = .neighbours
        }
    }
    var label:String {
        switch self {
        case .village:return "自分の手で村の暮らしを築く"
        case .food:return "水と実りを次の年につなぐ"
        case .home:return "家族や親しい人との暮らしを大切にする"
        case .neighbours:return "近所で頼り合える仲間を増やす"
        }
    }
    var detail:String {
        let work:String
        switch self {
        case .village:work="普請や畑仕事"
        case .food:work="水場の見回りや水の配達、畑仕事"
        case .home:work="家族や親友と過ごす時間"
        case .neighbours:work="仲間との交流や手助け"
        }
        return work+"を年に\(days)日以上、通算3年"
    }
    var days:Int {
        switch self {
        case .village:return 4
        case .food:return 9
        case .home,.neighbours:return 12
        }
    }
    func values(_ aim:LifeGoal)->Bool {
        switch self {
        case .village:return aim == .craft || aim == .fields
        case .food:return aim == .water || aim == .fields
        case .home:return aim == .family || aim == .learn
        case .neighbours:return aim == .friends
        }
    }
}

enum LifeMood:Int,Codable,CaseIterable {
    case calm,joy,worry,sadness,pride,lonely
    var label:String {
        switch self {
        case .calm:return "穏やか"
        case .joy:return "うれしい"
        case .worry:return "心配"
        case .sadness:return "悲しい"
        case .pride:return "誇らしい"
        case .lonely:return "寂しい"
        }
    }
}
enum LifeReason:Int,Codable {
    case child,kin,newChild,loss,waterLow,foodLow,repair,visitor,practice,close,quiet,curious,caution,footing,grown,accomplished
    var label:String {
        switch self {
        case .child:return "まだ知らない場所が多いから"
        case .kin:return "一緒に暮らす家族を大切にしたい"
        case .newChild:return "子どもが生まれたから"
        case .loss:return "大切な人との別れを経験したから"
        case .waterLow:return "水の少ない日を経験したから"
        case .foodLow:return "食べ物が足りない日を経験したから"
        case .repair:return "壊れた家を元に戻したい"
        case .visitor:return "この村で知り合いを増やしたい"
        case .practice:return "これまでの経験が役に立ちそう"
        case .close:return "助け合える人ともっと親しくなりたい"
        case .quiet:return "一人でいる日が続いたから"
        case .curious:return "新しい仕事を覚えたい"
        case .caution:return "いざというときに備えたい"
        case .footing:return "村での暮らしに慣れたい"
        case .grown:return "自分にできることを見つけたい"
        case .accomplished:return "ひとつやり遂げて、次のことに挑みたい"
        }
    }
}

enum LifeEvent:Int,Codable,CaseIterable {
    case arrived,born,continued,married,childBorn,bereaved,moved,firstHouse,rebuilt,adopted
    case lostHome,shortWater,shortFood,storm,safe,alone,met,practiced,achieved,changedGoal
    case gaveWater,receivedWater,gaveMeal,receivedMeal,walked,declined,turnedDown,cancelledWalk,cancelledHelp
    case fulfilled,chosePurpose,entrustedPet,welcomedPet
    case coveredWindows,lampsAgain
    case sentNews,readNews,sentReply,readReply
    var exchange:Bool {
        switch self {
        case .gaveWater,.receivedWater,.gaveMeal,.receivedMeal,.walked,.declined,.turnedDown,.cancelledWalk,.cancelledHelp:return true
        default:return false
        }
    }
    var involvesAnother:Bool {
        correspondence || self == .entrustedPet || self == .welcomedPet || exchange || self == .married || self == .childBorn || self == .bereaved || self == .met
    }
    // Retain a few landmarks alongside recent and ordinary experiences.
    var importance:Int {
        switch self {
        case .arrived,.born,.continued,.fulfilled,.chosePurpose:return 6
        case .married,.childBorn,.bereaved:return 5
        case .achieved,.firstHouse,.lostHome,.adopted,.entrustedPet,.welcomedPet,.coveredWindows,.lampsAgain:return 4
        case .rebuilt,.moved,.walked,.receivedWater,.receivedMeal,.gaveWater,.gaveMeal:return 3
        case .declined,.turnedDown,.cancelledWalk,.cancelledHelp,.met,.practiced,.alone:return 1
        default:return 2
        }
    }
    // The same table describes the initial response and the limits of a
    // saved feeling. Recalling an event must never apply that response again.
    var response:(mood:LifeMood,weight:Int)? {
        switch self {
        case .married,.childBorn:return (.joy,92)
        case .bereaved:return (.sadness,100)
        case .firstHouse,.moved,.rebuilt,.adopted,.welcomedPet:return (.joy,60)
        case .entrustedPet:return nil
        case .coveredWindows:return (.worry,46)
        case .lampsAgain:return (.joy,41)
        case .readNews,.readReply:return (.joy,24)
        case .sentNews,.sentReply:return nil
        case .lostHome:return (.sadness,88)
        case .storm,.shortWater,.shortFood:return (.worry,69)
        case .safe:return (.joy,37)
        case .alone:return (.lonely,48)
        case .met:return (.joy,41)
        case .practiced:return (.pride,38)
        case .achieved:return (.pride,86)
        case .fulfilled:return (.pride,97)
        case .gaveWater,.gaveMeal:return (.pride,64)
        case .receivedWater,.receivedMeal,.walked:return (.joy,73)
        case .declined:return (.worry,35)
        case .turnedDown:return (.sadness,35)
        case .cancelledWalk,.cancelledHelp:return (.worry,47)
        case .changedGoal,.continued,.arrived,.born,.chosePurpose:return nil
        }
    }
    var reason:String {
        switch self {
        case .married:return "家族になった"
        case .childBorn:return "子どもが生まれた"
        case .bereaved:return "大切な人と別れた"
        case .moved:return "新居に移った"
        case .firstHouse:return "家で暮らせるようになった"
        case .rebuilt:return "自宅の工事が終わった"
        case .adopted,.welcomedPet:return "新しい動物を迎えた"
        case .entrustedPet:return "子が暮らす家が決まった"
        case .coveredWindows:return "夜は家の明かりを外に漏らせなくなった"
        case .lampsAgain:return "窓を覆わずに明かりを灯せるようになった"
        case .lostHome:return "家が被害を受けた"
        case .shortWater:return "村の水が心細い"
        case .shortFood:return "食べ物が残り少ない"
        case .storm:return "身の危険を感じた"
        case .safe:return "危険が去ってほっとした"
        case .alone:return "しばらく人と一緒に過ごせていない"
        case .met:return "誰かと一緒に過ごせた"
        case .readNews:return "大切な人から近況が届いた"
        case .readReply:return "送った便りに返事をもらえた"
        case .practiced:return "目標に一歩近づいた"
        case .achieved:return "目標をやり遂げた"
        case .fulfilled:return "長年続けてきたことが実った"
        case .gaveMeal,.gaveWater:return "困っていた相手の役に立てた"
        case .receivedMeal,.receivedWater:return "困ったときに助けてもらえた"
        case .walked:return "一緒に散歩できた"
        case .declined:return "頼みに応えられなかった"
        case .turnedDown:return "頼みを断られた"
        case .cancelledWalk:return "約束の散歩が中止になった"
        case .cancelledHelp:return "受け渡しが中止になった"
        default:return "いつもの暮らし"
        }
    }
}

struct LifeMemory:Codable,Equatable {
    var kind:LifeEvent
    var tick,day:Int
    var other:Int?
    var goal:LifeGoal?
    var lot:Int?
    var purpose:LifePurpose?
    var companion:Int?
    var note:VillageNote?
    func text(in world:World)->String {
        let who=other.flatMap{ id -> String? in
            guard let line=world.lineage,line.members.indices.contains(id) else {return nil}
            return line.members[id].name
        } ?? "相手"
        let place=lot.map{"区画 #\($0+1)"} ?? "家"
        let aim=goal.map{"「"+$0.label+"」"} ?? "目標"
        switch kind {
        case .arrived:return "村にやって来た"
        case .born:return "この村で生まれた"
        case .continued:return "ここから暮らしの記録を始めた"
        case .married:return who+"と結婚した"
        case .childBorn:return "子どもの"+who+"が生まれた"
        case .bereaved:return who+"を見送った"
        case .moved:return place+"に引っ越した"
        case .firstHouse:return place+"で暮らし始めた"
        case .rebuilt:return place+"の自宅が新しくなった"
        case .adopted,.welcomedPet,.entrustedPet:
            guard let id=companion,let a=world.kennel?.stock?.family[id] else {return "わが家に動物を迎えた"}
            let animal=a.kind==1 ? (a.mother>0 ? "子犬":"犬"):(a.mother>0 ? "子猫":"猫")
            let title="\(animal) #\(a.id)"
            if kind == .entrustedPet {return title+"を"+who+"に託した"}
            return (kind == .welcomedPet ? who+"から":"")+title+"を迎えた"
        case .lostHome:return place+"の自宅で暮らせなくなった"
        case .met:return who+"とひとときを過ごした"
        case .practiced:return aim+"に向けて一歩進んだ"
        case .achieved:return aim+"を達成した"
        case .chosePurpose:return aim+"の経験から「"+(purpose?.label ?? "人生の目標")+"」を選んだ"
        case .fulfilled:return "「"+(purpose?.label ?? "人生の目標")+"」に3年分取り組んだ"
        case .changedGoal:return aim+"を目指すことにした"
        case .gaveWater:return who+"に水を届けた"
        case .receivedWater:return who+"から水をもらった"
        case .gaveMeal:return who+"に食事を届けた"
        case .receivedMeal:return who+"から食事をもらった"
        case .walked:return who+"と散歩した"
        case .declined:return who+"の頼みを断った"
        case .turnedDown:return who+"に断られた"
        case .cancelledWalk:return who+"との散歩が中止になった"
        case .cancelledHelp:return who+"との受け渡しが中止になった"
        case .shortFood:return "村の食べ物が残り少なくなった"
        case .shortWater:return "村の水が残り少なくなった"
        case .alone:return "人恋しくなった"
        case .sentNews:return who+"に、"+(note?.subject ?? "近況")+"と知らせた"
        case .readNews:return who+"からの便りを読んだ"
        case .sentReply:return who+"の便りに返事をした"
        case .readReply:return who+"からの返事を読んだ"
        case .coveredWindows:return "戦争中、窓を覆った"+place+"の家で夜を過ごした"
        case .lampsAgain:return "戦争が終わり、"+place+"で窓に明かりの戻った夜を迎えた"
        case .storm:return "身の危険を感じて避難した"
        case .safe:return "危険が去ってほっとした"
        }
    }
}

struct LifeBond:Codable,Equatable {
    var other,trust,tick,day:Int
    var exchange:LifeMemory?
    var shared:SharedDays?
}
struct ResidentLife:Codable,Equatable {
    static let memoryLimit=20, bondLimit=10
    var mood:LifeMood = .calm, strength=0
    var feeling:LifeEvent?
    var moodReason:String {feeling?.reason ?? "いつもの暮らし"}
    var goal:LifeGoal
    var motive:LifeReason
    var goalReason:String {motive.label}
    var progress=0,target:Int,goalSince:Int
    var purpose:LifePurpose
    var purposeSince:Int
    var finalDay:Int?
    var continuity:LifeContinuity?
    var purposeYears=0,yearDays=0,lastContribution=0
    var purposeProgress:String {
        let tally=purposeYears>=3 ? "通算\(purposeYears)年":"\(purposeYears) / 3年"
        return tally+"　今期 \(yearDays) / \(purpose.days)日"
    }
    var purposeFraction:Float {
        var partial=completedYear ? Float(0):Float(yearDays)/Float(purpose.days)
        if !completedYear,yearDays>0,countsQuarters(lastContribution),let c=continuity {
            partial=min(partial,Float(c.quarters.nonzeroBitCount)/3)
        }
        return min(1,(Float(purposeYears)+partial)/3)
    }
    var achieved=0
    var memories=[LifeMemory]()
    var bonds=[LifeBond]()
    var lastContact:Int
    var lastPractice=0
    var changedAt=0,feelingTick=0
    var lastAlarm=0
    var lastWater=0,lastFood=0
    var wasUnsafe=false
    var address:Int?,atHomeSince:Int?,lostAddress:Int?
    var practicedOn=[Int](repeating:0,count:LifeGoal.allCases.count)
    var experience=[Int](repeating:0,count:LifeGoal.allCases.count)
    func trust(_ other:Int)->Int {bonds.first{$0.other==other}?.trust ?? 0}
    func lastExchange(with other:Int)->LifeMemory? {bonds.first{$0.other==other}?.exchange}
    init(goal:LifeGoal,motive:LifeReason,day:Int,target:Int){
        self.goal=goal;self.motive=motive;self.target=target
        purpose=LifePurpose(goal);purposeSince=day
        goalSince=day;lastContact=day;changedAt=day
    }
}

extension Resident {
    func familyOf(_ other:Int)->Bool {
        partner==other || parents.contains(other) || children.contains(other)
    }
}
extension ResidentLife {
    // Reduce ordinary, repeated memories first. Always keep the beginning,
    // at least the newest four entries, and as many distinct landmarks as fit.
    private mutating func append(_ event:LifeMemory) {
        if memories.count>=Self.memoryLimit {
            var drop=1,lowest=Int.max
            for i in 1..<(memories.count-4) {
                let m=memories[i]
                if m.kind == .fulfilled || m.kind == .chosePurpose {continue}
                // An active thread needs up to two receipts on either side.
                if let note=m.note,event.day-note.day<=7 {continue}
                if continuity != nil && ((m.kind==feeling && m.tick==feelingTick) ||
                    (m.kind==otherFeeling?.cause && m.tick==otherFeeling?.tick)) {continue}
                let repeated=memories[(i+1)...].contains{$0.kind==m.kind && $0.other==m.other && $0.goal==m.goal}
                let related=continuity != nil && (m.goal==goal || m.goal.map(purpose.values)==true)
                let score=m.kind.importance*2-(repeated ? 3:0)+(related && !repeated ? 3:0)
                if score<lowest {drop=i;lowest=score}
            }
            memories.remove(at:drop)
        }
        memories.append(event)
    }

    private mutating func feel(_ reason:LifeEvent,_ day:Int) {
        guard let (next,weight)=reason.response else {return}
        // A routine visit or finishing a chore does not erase a recent loss.
        let deep=feeling == .bereaved || feeling == .lostHome
        guard weight>=strength || (!deep && weight+17>=strength) else {return}
        mood=next;strength=weight;feeling=reason;changedAt=day
    }
    mutating func fade(_ day:Int,_ traits:V) {
        if continuity != nil {passDay(day,traits);return}
        guard strength>0,changedAt<day else {return}
        let slow=feeling == .bereaved || feeling == .lostHome
        let pace=slow ? 2:(mood == .worry ? 7-Int(traits.z*4):6+Int(traits.y*3))
        strength=max(0,strength-pace)
        if strength==0 {mood = .calm;feeling=nil}
    }

    private mutating func relate(_ m:LifeMemory,_ amount:Int) {
        guard let id=m.other else {return}
        var bond=LifeBond(other:id,trust:0,tick:m.tick,day:m.day)
        if let j=bonds.firstIndex(where:{$0.other==id}) {
            bond=bonds.remove(at:j)
        } else if bonds.count>=Self.bondLimit {
            // Keep helping relationships even after ordinary acquaintances
            // come and go. Equal scores evict the least recent first.
            func value(_ b:LifeBond)->Int {(b.exchange==nil ? 0:110)+abs(b.trust)-min(100,(m.day-b.day)/7)}
            if let i=bonds.indices.min(by:{value(bonds[$0])<value(bonds[$1])}) {
                if m.kind == .met && value(bonds[i])>amount {return}
                bonds.remove(at:i)
            }
        }
        if m.kind.exchange {bond.exchange=m}
        var increment=amount
        if continuity != nil {
            if [.met,.walked,.receivedMeal,.receivedWater,.gaveMeal,.gaveWater].contains(m.kind) {
                if bond.shared==nil {bond.shared=SharedDays(m.day)} else {bond.shared?.include(m.day)}
            }
            // Keep room for costly help even after many daily greetings.
            if m.kind == .met && bond.trust>=32 {increment=bond.trust<60 ? 1:0}
        }
        bond.trust=max(-100,min(100,bond.trust+increment))
        bond.tick=m.tick;bond.day=m.day
        bonds.append(bond)
    }

    mutating func remember(_ kind:LifeEvent,_ tick:Int,_ day:Int,other:Int?=nil,
                           aim:LifeGoal?=nil,lot:Int?=nil,companion:Int?=nil,note:VillageNote?=nil) {
        let m=LifeMemory(kind:kind,tick:tick,day:day,other:other,goal:aim,lot:lot,
                         purpose:kind == .fulfilled || kind == .chosePurpose ? purpose:nil,companion:companion,note:note)
        let before=feeling
        let oldOther=otherFeeling
        let oldTick=feelingTick
        defer {if continuity==nil && before != feeling {feelingTick=tick}}
        switch kind {
        case .married,.childBorn:
            lastContact=day;relate(m,36)
        case .safe:
            if continuity != nil {appraise(m)}
            else if feeling == .storm {strength=0;feel(kind,day)}
        case .met:
            let known=bonds.first{$0.other==other}
            if known?.day==day && (continuity==nil || known?.shared?.last==day) {return}
            let howLong=day-lastContact
            lastContact=day
            relate(m,known==nil ? 9:3)
            if howLong>4 || known==nil || mood == .lonely || otherFeeling?.mood == .lonely {
                if continuity != nil {appraise(m)} else {feel(kind,day)}
            }
            if before==feeling && oldOther==otherFeeling && oldTick==feelingTick {
                if known != nil && howLong<7 {return}
                if let last=memories.last(where:{$0.kind == .met}),day-last.day<10 {return}
            }
        case .gaveWater,.gaveMeal:
            lastContact=day;relate(m,14)
        case .receivedWater,.receivedMeal,.walked:
            lastContact=day;relate(m,kind == .walked ? 19:24)
        case .declined,.turnedDown:
            lastContact=day;relate(m,kind == .declined ? 0:-4)
        case .cancelledWalk,.cancelledHelp:
            // A storm or a missing participant is not a refusal.
            relate(m,0)
        default:break
        }
        if kind != .met && kind != .safe {
            if continuity != nil {appraise(m)} else {feel(kind,day)}
        }
        append(m)
    }

    mutating func newYear(_ day:Int) {
        if lastContribution>0 && (day-purposeSince)/365 > (lastContribution-purposeSince)/365 {
            yearDays=0;continuity?.quarters=0
        }
    }

    mutating func contribute(_ tick:Int,_ day:Int) {
        guard lastContribution<day else {return}
        newYear(day)
        let alreadyCounted=completedYear
        if countsQuarters(day) {
            let q=(day-purposeSince)%365*4/365
            if yearDays==purpose.days,let c=continuity,c.quarters & (1<<q) != 0 {return}
            continuity?.quarters |= 1<<q
        } else if alreadyCounted {return}
        lastContribution=day
        yearDays=min(purpose.days,yearDays+1)
        if !alreadyCounted && completedYear {
            purposeYears+=1
            if purposeYears==3 {remember(.fulfilled,tick,day)}
        }
    }

    mutating func practice(_ aim:LifeGoal,_ tick:Int,_ day:Int) {
        let i=aim.rawValue
        guard practicedOn[i]<day else {return}
        experience[i]+=1;practicedOn[i]=day
        continuity?.exploration?[i]+=1
        if purpose.values(aim) {contribute(tick,day)}
        guard aim==goal,progress<target else {return}
        progress+=1;lastPractice=day
        if progress==target {
            achieved+=1
            remember(.achieved,tick,day,aim:aim)
        } else if progress==1 || progress==target/2 {
            remember(.practiced,tick,day,aim:aim)
        }
    }
    mutating func pursue(_ next:LifeGoal,_ reason:LifeReason,_ amount:Int,_ tick:Int,_ day:Int) {
        guard goal != next else {return}
        goal=next;motive=reason;goalSince=day;progress=0;target=amount;lastPractice=0
        remember(.changedGoal,tick,day,aim:goal)
    }
}

extension World {
    func lifeMember(_ id: Int?) -> Resident? {
        guard let id, let members = lineage?.members, members.indices.contains(id),
              members[id].id == id else { return nil }
        return members[id]
    }

    // Reject partial or cross-wired state before anyone indexes a relative,
    // seeks into the archive, or advances a damaged life by even one step.
    var validResidentLives:Bool {
        guard validSocialPositions,validRiverDepths else {return false}
        guard let start=lifeStart else {return lineage?.members.allSatisfy{$0.life==nil} ?? true}
        guard start>=0,start<=tick,season?.housingVersion==1,day>0 else {return false}
        guard let line=lineage else {return population==0 && !people.contains{$0.identity != nil || $0.species==0}}
        let ids=line.members.indices
        var current=Set<Int>()
        guard people.allSatisfy({p in
            guard let id=p.identity else {return p.species != 0}
            return p.species==0 && ids.contains(id) && line.members[id].alive && current.insert(id).inserted
        }),current.count==population else {return false}
        var corresponding=Set<Int>()
        for id in ids {
            let r=line.members[id]
            func peer(_ other:Int)->Bool {other != id && ids.contains(other)}
            guard r.id==id,r.alive==current.contains(id),r.parents.allSatisfy(peer),r.children.allSatisfy(peer),
                  r.unions.allSatisfy({peer($0.partner)}) else {return false}
            guard let l=r.life else {
                if r.alive {return false}
                continue
            }
            let lastDay=l.finalDay ?? day
            guard (l.finalDay==nil)==r.alive,lastDay>=1,lastDay<=day else {return false}
            if let event=l.feeling {
                guard let response=event.response,response.mood==l.mood,l.strength<=response.weight else {return false}
            }
            guard !l.memories.isEmpty,l.memories.count<=ResidentLife.memoryLimit,l.bonds.count<=ResidentLife.bondLimit,
                  let first=l.memories.first,[LifeEvent.arrived,.born,.continued].contains(first.kind),
                  first.tick>=start,first.tick<=tick,first.day>=1,first.day<=lastDay,
                  first.kind != .continued || first.tick==start,
                  l.experience.count==LifeGoal.allCases.count,l.practicedOn.count==l.experience.count,
                  l.validDirection(first,lastDay,tick,socialStart,r.alive),
                  (0...100).contains(l.strength), (l.strength==0)==(l.mood == .calm),
                  (l.feeling==nil)==(l.mood == .calm),l.goalSince>=first.day,l.goalSince<=lastDay,
                  l.feelingTick>=0,l.feelingTick<=tick,
                  (1...180).contains(l.target),(0...l.target).contains(l.progress),
                  l.progress<=lastDay-l.goalSince+1,l.progress<=l.experience[l.goal.rawValue],l.achieved>=0,l.achieved<=lastDay,
                  first.day<=l.lastContact,l.lastContact<=lastDay,first.day<=l.changedAt,l.changedAt<=lastDay,
                  (l.progress==0 ? l.lastPractice==0:l.lastPractice>=l.goalSince && l.lastPractice<=lastDay),
                  [l.lastAlarm,l.lastWater,l.lastFood].allSatisfy({$0==0 || ($0>=first.day && $0<=lastDay)}),
                  [l.address,l.lostAddress].compactMap({$0}).allSatisfy({lots.indices.contains($0)}),
                  l.continuity==nil || l.lostAddress==nil || l.lostAddress==l.address ||
                    (l.address==nil && first.kind == .born && !r.parents.isEmpty),
                  l.atHomeSince.map({$0>=0 && $0<lastDay}) ?? true else {return false}
            for (count,last) in zip(l.experience,l.practicedOn) {
                guard count>=0,count<=lastDay-first.day+1,
                      count==0 ? last==0:last>=first.day && last<=lastDay && count<=last-first.day+1 else {return false}
            }
            func valid(_ m:LifeMemory)->Bool {
                guard m.tick>=first.tick,m.tick<=tick,m.day>=first.day,m.day<=lastDay,
                      m.kind.involvesAnother==(m.other != nil),m.other.map(peer) ?? true,
                      m.kind == .fulfilled || m.purpose==(m.kind == .chosePurpose ? l.purpose:nil),
                      (m.goal != nil)==[LifeEvent.achieved,.practiced,.changedGoal,.chosePurpose].contains(m.kind),
                      (m.lot != nil)==[LifeEvent.moved,.firstHouse,.rebuilt,.lostHome,.coveredWindows,.lampsAgain].contains(m.kind),
                      m.lot.map({lots.indices.contains($0)}) ?? true else {return false}
                guard m.kind.correspondence==(m.note != nil) else {return false}
                if let note=m.note {
                    guard let since=l.continuity?.tick,let other=m.other,
                          let peerStart=line.members[other].life?.continuity?.tick,
                          let start=socialStart, note.sent>max(since,peerStart),
                          note.valid(start,m.tick,m.day),
                          m.kind == .sentNews ? (note.sent==m.tick && note.day==m.day):note.sent<m.tick
                    else {return false}
                }
                if m.kind == .coveredWindows || m.kind == .lampsAgain {
                    guard let start=socialStart,m.tick>start else {return false}
                    let h=Horizons(days:m.day-1,era:3)
                    guard m.kind == .coveredWindows ? h.wartime:h.recovery else {return false}
                }
                if let serial=m.companion {
                    guard let since=socialStart,m.tick>=since,serial>0,
                          let animal=kennel?.stock?.family[serial],animal.id==serial,
                          (1...2).contains(animal.kind),
                          (m.kind == .adopted && animal.mother==0) ||
                            ((m.kind == .entrustedPet || m.kind == .welcomedPet) && animal.mother>0)
                    else {return false}
                    // Either witness can forget. An episode still remembered
                    // must agree with the animal's own move while it is alive.
                    if m.kind != .adopted,let pet=people.first(where:{$0.pet?.id==serial})?.pet {
                        let giving=m.kind == .entrustedPet
                        guard let move=pet.placed,move.tick==m.tick,
                              (giving ? move.from:move.to)==r.id,
                              (giving ? move.to:move.from)==m.other else {return false}
                    }
                } else if m.kind == .entrustedPet || m.kind == .welcomedPet {return false}
                if let other=m.other {
                    switch m.kind {
                    case .childBorn:return r.children.contains(other)
                    case .married:return r.unions.contains{$0.partner==other}
                    case .bereaved:return !line.members[other].alive
                    default:break
                    }
                }
                return true
            }
            var t=first.tick,d=first.day
            if let pending=l.continuity?.outgoing {
                guard r.alive,peer(pending.to),line.members[pending.to].alive,
                      let start=socialStart,pending.note.valid(start,tick,day),
                      let recipient=line.members[pending.to].life,let continuity=recipient.continuity,
                      continuity.tick<pending.note.sent,continuity.outgoing==nil,
                      corresponding.insert(id).inserted,corresponding.insert(pending.to).inserted,
                      pending.note.sent<=pending.last,pending.last<=tick,
                      pending.matches(id,l.memories,recipient.memories)
                else {return false}
            }
            for (j,m) in l.memories.enumerated() {
                if j>0 && [LifeEvent.arrived,.born,.continued].contains(m.kind) {return false}
                guard valid(m),m.tick>=t,m.day>=d else {return false}
                t=m.tick;d=m.day
            }
            var seen=Set<Int>()
            for b in l.bonds {
                guard peer(b.other),seen.insert(b.other).inserted,(-100...100).contains(b.trust),
                      b.day>=first.day,b.day<=lastDay,b.tick>=first.tick,b.tick<=tick else {return false}
                if let m=b.exchange {
                    guard valid(m),m.kind.exchange,m.other==b.other,m.tick<=b.tick,m.day<=b.day else {return false}
                }
            }
        }
        return true
    }
}
