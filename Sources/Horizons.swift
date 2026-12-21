import Foundation

// A compressed chronology for an original village, not a second wall clock.
// Keep the same civil clock, weather, generations and stored replay commands.
// A city is not needed to have a railway but there must be infrastructure.
// All decisions are projections, so a jump or visit cannot consume world RNG.
enum DomesticActivity:Int {
    case idle, book, letter, smartphone, notebook
}

struct Horizons:Equatable {
    enum Rail:Int {case none, steam, electric, express}
    enum Air:Int {case none, propeller, jet, future}
    enum Computer:Int {case none, desktop, notebook}
    enum Chapter:Int,CaseIterable {
        case steam=258, electric=272, war=298, recovery=302
        case propeller=305, jet=311, express=313
        case desktop=322, notebook=328, street=336, phone=340, drone=346
        case urban=355, stationPower=730, shuttle=1825, orbit=3650
    }

    let days:Int                 // completed 24-hour days since creation
    let industry:Bool
    let eligible:Bool
    init(days:Int,era:Int,inhabited:Bool=true) {
        self.days=max(0,days)
        eligible=inhabited
        industry=inhabited && era>=3
    }
    init(_ w:World) {
        self.init(days:w.season?.days ?? 0,era:w.era,
                  inhabited:w.season != nil && !w.setting.volcano)
    }

    func reached(_ event:Chapter)->Bool { industry && days>=event.rawValue }
    var chapter:Chapter? {
        guard industry else {return nil}
        return Chapter.allCases.last{days >= $0.rawValue}
    }
    var rail:Rail {
        if reached(.express) {return .express}
        if reached(.electric) {return .electric}
        return reached(.steam) ? .steam:.none
    }
    var wartime:Bool {reached(.war) && !reached(.recovery)}
    var recovery:Bool {reached(.recovery) && !reached(.propeller)}
    var air:Air {
        if reached(.orbit) {return .future}
        if reached(.jet) {return .jet}
        return reached(.propeller) ? .propeller:.none
    }
    var computer:Computer {
        if reached(.notebook) {return .notebook}
        return reached(.desktop) ? .desktop:.none
    }
    var smartphone:Bool {reached(.phone)}
    var streetCamera:Bool {reached(.street)}
    var drone:Bool {reached(.drone)}
    var solarStation:Bool {reached(.stationPower)}
    var airShuttle:Bool {reached(.shuttle)}
    var spaceTravel:Bool {reached(.orbit)}

    // One use per stable time window. Caller checks age and actual posture.
    // Hash identity with the elapsed block, so late arrivals can pick up
    // the same activity and replay at any speed shows the same object.
    static let phoneAge=12
    static let session=12*600
    func indoorActivity(_ person:Person,at elapsed:Int,goal:LifeGoal?=nil)->DomesticActivity {
        guard eligible,person.species==0,let id=person.identity else {return .idle}
        let i=UInt(truncatingIfNeeded:id)
        let block=UInt(max(0,elapsed) / Self.session)
        // Shift the pattern each day. A craftsperson may settle at
        // the keyboard more often, someone who values companionship
        // may pick up a phone or a letter.
        let day=UInt(max(0,elapsed)/Season.day)
        let n=Int((i &* 7 &+ (block &* 5) &+ (day &* 11)) % 12)
        if wartime || recovery {return n<6 ? .letter:n<8 ? .book:.idle}
        if smartphone && (n<4 || (goal == .friends && n==9)) {return .smartphone}
        if streetCamera && ((5...7).contains(n) || (goal == .craft && n==10)) {return .notebook}
        if goal == .family && n==10 {return .letter}
        return n%4==0 ? .book:n%4==1 ? .letter:.idle
    }

    func activityWeight(at elapsed:Int,fraction:Float=1)->Float {
        let t=max(0,Float(max(0,elapsed)%Self.session)+sat(fraction)-1)
        let fade=min(min(t,Float(Self.session)-t)/15,1)
        return fade*fade*(3-2*fade)
    }
}

extension World {
    var horizons:Horizons {Horizons(self)}
}

extension Horizons.Chapter {
    // These are points of reference. They are not dates stamped on the
    // saved clock. Cities and villages can reach them at different times.
    var period:String {
        switch self {
        case .steam: return "1872年ごろ"
        case .electric: return "1895年ごろ"
        case .war: return "1940年代前半"
        case .recovery: return "1945年以降"
        case .propeller: return "1951年ごろ"
        case .jet: return "1960年代初め"
        case .express: return "1964年以降"
        case .desktop: return "1979年ごろ"
        case .notebook: return "1989年ごろ"
        case .street: return "2002年ごろ"
        case .phone: return "2008年ごろ"
        case .drone: return "2015年ごろ"
        case .urban: return "2020年代"
        case .stationPower: return "満2年・未来の村"
        case .shuttle: return "満5年・未来の村"
        case .orbit: return "10年後からの空想"
        }
    }
    var title:String {
        switch self {
        case .steam: return "蒸気鉄道"
        case .electric: return "電車の開通"
        case .war: return "戦時下の暮らし"
        case .recovery: return "復旧の一番列車"
        case .propeller: return "空の定期便"
        case .jet: return "ジェット旅客機"
        case .express: return "高速鉄道"
        case .desktop: return "家庭にパソコン"
        case .notebook: return "ノートパソコン"
        case .street: return "街頭カメラ"
        case .phone: return "スマートフォン"
        case .drone: return "ドローン"
        case .urban: return "今日の暮らし"
        case .stationPower: return "駅の太陽光発電"
        case .shuttle: return "空の連絡便"
        case .orbit: return "宇宙旅行"
        }
    }
    var announcement:String {
        switch self {
        case .steam:return "蒸気機関車が村にやってきました"
        case .electric:return "架線に電気が通り、電車が走り始めました"
        case .war:return "戦争で旅客列車が運休し、夜は窓の明かりを遮ります"
        case .recovery:return "戦争が終わり、鉄道の復旧が始まりました"
        case .propeller:return "プロペラ機が定期便を飛ばし始めました"
        case .jet:return "ジェット旅客機が空を行き交います"
        case .express:return "高速列車が遠くの町と村を結びました"
        case .desktop:return "家庭用のパソコンが登場しました"
        case .notebook:return "持ち運べるノートパソコンが登場しました"
        case .street:return "街頭の様子を固定カメラで見られるようになりました"
        case .phone:return "スマートフォンを使い始めました"
        case .drone:return "ドローンで空から村を見られるようになりました"
        case .urban:return "鉄道、航空、通信が暮らしの一部になりました"
        case .stationPower:return "駅のホームに太陽光パネルの屋根と蓄電池がつきました"
        case .shuttle:return "山あい駅から電動の小さな空の便が飛び始めました"
        case .orbit:return "宇宙船に乗って地球を見に行けます"
        }
    }
}

extension World {
    // A screen saver copies these levels without receiving household state.
    // Reduce the spill through covered windows, not the brightness of the
    // sky or the sun. A lamp under the shade can still light a letter.
    var windowTransmission:Float {
        if horizons.wartime {return 0.035}
        if horizons.recovery {return 0.48}
        return 1
    }
}
extension World {
    var blackout:Bool {
        horizons.wartime && (hour>=18 || hour<5)
    }

    // Record the first night personally experienced at an occupied address.
    // A resident away from home does not inherit another person's account.
    // A village resuming after the war cannot invent lost wartime history.
    mutating func observeEvening() {
        guard let start=socialStart,tick>start,let days=season?.days,
              days>=Horizons.Chapter.war.rawValue,days<Horizons.Chapter.propeller.rawValue,
              era>=3,!setting.volcano,hour>=18 || hour<5 else {return}
        let war=horizons.wartime
        let event:LifeEvent=war ? .coveredWindows:.lampsAgain
        for p in people {
            guard let passage=p.passage,passage.inside,let id=p.identity,
                  let m=lineage?.members[id],m.alive,m.age(familyTime)>=5,
                  let life=m.life,life.continuity != nil,
                  !life.memories.contains(where:{$0.kind==event}),
                  war || life.memories.contains(where:{$0.kind == .coveredWindows}) else {continue}
            lineage?.members[id].life?.remember(event,tick,days+1,lot:passage.lot)
        }
    }
}
