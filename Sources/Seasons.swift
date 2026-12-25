import Foundation
import simd

// Civil time is persisted as integers, never reconstructed from the current
// machine's clock during playback. A nil origin identifies a classic world.
struct CivilOrigin: Codable {
    var midnight: Int    // local days since 1970 at the instant of creation
    var time: Int        // tenths after local midnight
    init(_ date: Date, _ zone: TimeZone = .current) {
        let local = Self.instant(date) + zone.secondsFromGMT(for: date) * 10
        midnight = Int(floor(Double(local) / Double(Season.day)))
        time = local - midnight * Season.day
    }
    static func instant(_ date: Date) -> Int {
        Int(floor(date.timeIntervalSince1970 * 10))
    }
    // Gregorian calendar without consulting a time zone after creation.
    func month(after elapsed: Int) -> Int {
        let days = midnight + (time + elapsed) / Season.day
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        return calendar.component(.month, from: Date(timeIntervalSince1970: Double(days) * 86400)) - 1
    }
}

struct Season: Codable {
    static let hour = 36_000, day = 24 * hour
    static let pulse = day / 80
    static let year = 365 * day
    // One active step advances the body by a tenth of a second. In long
    // time lapses, step over up to 18 civil minutes at a time. The duration
    // is a replay command and cannot alter the speed of a previous recording.
    static let rates = [1, 4, 16, 48, 120, 3600, 86_400, 604_800]
    static func span(at rate: Int) -> Int {
        switch rate {
        case 48: return 12
        case 120: return 30
        case 3600: return 900
        case 86_400, 604_800: return pulse
        default: return 1
        }
    }

    static func speedLabel(_ rate:Int,short:Bool=false)->String {
        let amount:String
        switch rate {
        case 3600: amount="1時間"
        case 86_400: amount="1日"
        case 604_800: amount="1週間"
        default: return short ? "×\(rate)":"\(rate) 倍"
        }
        if short {return amount+"/秒"}
        return "1秒で"+amount+(rate>=86_400 ? "（昼の景色）":"")
    }

    var elapsed = 0, span = 1
    var month: Int
    var camp: Int?
    var settled: Int?
    var highRise: Int?
    var started = 0, nextProject = 0
    var arrival = 0
    var companionWave = 0
    var households:Int?
    var hydrology:Int?
    var waterworks:Int?
    var housingVersion:Int?
    var nextRenewal:Int?
    var crowdedDays:Int?
    var dryTicks:Int?
    var lastArrival = 0
    var pulses: Int { elapsed / Self.pulse }
    var days: Int { elapsed / Self.day }
    var changedPulse: Bool { pulses != (elapsed - span) / Self.pulse }
    var changedDay: Bool { days != (elapsed - span) / Self.day }
    var family: Int { elapsed * yearTicks / Self.year }
    var companion: Int { elapsed * 24 / Self.day }

    init(_ origin: CivilOrigin) {
        month = origin.month(after: 0)
    }
    mutating func advance(_ date: CivilOrigin) {
        elapsed += span
        if (date.time + elapsed) / Self.day != (date.time + elapsed - span) / Self.day {
            month = date.month(after: elapsed)
        }
    }
}

extension World {
    var localTenths:Int? {
        guard let origin=setting.origin,let season else {return nil}
        return origin.time+season.elapsed
    }
    var clockLabel:String {
        if let time=localTenths {
            let minute=(time % Season.day)/600
            return String(format:"%02d:%02d",minute/60,minute%60)
        }
        return String(format:"%02d:%02d",(tick/100+8)%24,tick%100*60/100)
    }
    var familyTime: Int { season?.family ?? tick }
    var petTime: Int { season?.companion ?? tick }
    var wildTime: Int { season?.pulses ?? tick }
    var settlement: String {
        guard let season else {return eras[era]}
        if season.camp == nil {return "野生の大地"}
        if season.settled == nil {return "野営地"}
        if era == 0 {return "小さな集落"}
        return eras[era]
    }
    var isWilderness: Bool {season != nil && season?.camp == nil}
    var hasBridge: Bool { (season == nil || era >= 1) && !impactBridgeDestroyed }
    var hasHarbour: Bool {season == nil || era >= 2}
    var hasTrails: Bool {season == nil || era >= 2}
    var hasPaths: Bool {season == nil || season?.settled != nil}
    var waterInNature: Float {
        guard season != nil else {return water}
        if season?.hydrology != nil {
            let river=Float(atmosphere?.river ?? 7)
            return max(0,Float(reservoir.soil)*4.5+Float(reservoir.slow)*4.0+river*1.4)
        }
        return max(water, Float(reservoir.soil) + 26)
    }

    // Impervious surface fraction from built non-farm lots and urban paving.
    var imperviousFraction: Float {
        var built:Float=0
        for lot in lots where lot.use != .vacant && lot.use != .farm {
            switch lot.use {
            case .tower,.flat: built+=1.4
            case .mill,.shop: built+=1.0
            default: built+=0.65
            }
        }
        return sat(0.04+built*0.015+Float(era)*0.045)
    }

    // Local terrain hydrology for a parcel: river proximity, slope and solar exposure.
    func farmTerrain(_ j:Int)->(riparian:Float,slope:Float,exposure:Float) {
        let p=site(j)
        let riparian=1-smooth(4.5,19.0,bank(p))
        let dx=ground(p+P(2,0))-ground(p-P(2,0))
        let dz=ground(p+P(0,2))-ground(p-P(0,2))
        let slope=sat(hypot(dx,dz)*0.45)
        let exposure:Float=(p.y>0)==(setting.latitude>0) ? 1.0:0.76
        return (riparian,slope,exposure)
    }

    func initialFarmMoisture(_ j:Int)->Float {
        let t=farmTerrain(j)
        return sat(Float(reservoir.soil/4.2)*0.75+t.riparian*0.22-t.slope*0.10)
    }

    func farmMoisture(_ j:Int)->Float {
        guard lots.indices.contains(j) else {return 0}
        return lots[j].moisture ?? initialFarmMoisture(j)
    }

    func farmYieldFactor(_ moisture:Float,_ j:Int)->Float {
        let m=sat(moisture)
        let dryCurve=0.15+0.85*smooth(0.04,0.48,m)
        let optimalBonus=0.14*smooth(0.42,0.60,m)*(1-smooth(0.76,0.92,m))
        let waterlogPenalty=0.28*smooth(0.82,0.98,m)+(rain ? 0.10:0)
        let moistureScore=max(0.12,dryCurve+optimalBonus-waterlogPenalty)
        let warmth:Float=0.78+0.26*smooth(0,22,temperature)
        let lightMod:Float=0.92+0.12*farmTerrain(j).exposure
        return max(0.12,moistureScore*warmth*lightMod)
    }

    // Continuous per-parcel visual moisture/vigor tuple for v9 farms (nil for legacy/classic).
    func farmVisualState(_ j:Int)->F? {
        guard season?.hydrology != nil, lots.indices.contains(j) else {return nil}
        let lot=lots[j]
        guard lot.damage==0 else {return nil}
        let m:Float
        if lot.use == .farm {
            guard let raw=lot.moisture else {return nil}
            m=sat(raw)
        } else if lot.plan == .farm && lot.work>0 {
            m=sat(initialFarmMoisture(j))
        } else {return nil}
        let yieldNorm=sat((farmYieldFactor(m,j)-0.15)/1.0)
        let surfWet=sat(m*0.78+reservoir.wetTop*0.22+min(0.12,Float(reservoir.fast)*0.40))
        return F(m,yieldNorm,surfWet,1)
    }

    // Short Japanese status line for observing a productive farm lot.
    func farmStatusLabel(_ j:Int)->String? {
        guard lots.indices.contains(j), lots[j].use == .farm, lots[j].damage==0, lots[j].work==0 else {return nil}
        guard season?.hydrology != nil, let raw=lots[j].moisture else {return "畑 #\(j+1)　Esc 解除"}
        let m=sat(raw), pct=Int((m*100).rounded())
        let siteTag=farmTerrain(j).riparian>=0.5 ? "川沿い":"高台"
        let state:String
        if m<0.25 {state="土が乾燥 \(pct)%・収穫低下"}
        else if m<0.45 {state="土がやや乾き \(pct)%・水やり要"}
        else if m<=0.80 {state="土が適湿 \(pct)%・収穫良好"}
        else {state="土が過湿 \(pct)%・湿害気味"}
        return "畑 #\(j+1)（\(siteTag)）　\(state)　Esc 解除"
    }

    mutating func enableHydrology() {
        guard season != nil, season?.hydrology == nil else {return}
        season?.hydrology=1
        if reservoir.wetTop==0 && reservoir.soil>0 {
            reservoir.wetTop=sat(Float(reservoir.soil/4.2))
            reservoir.wetMid=sat(Float(reservoir.soil/4.4)*0.72)
            reservoir.wetDeep=sat(Float(reservoir.slow/2.2)*0.78+reservoir.wetMid*0.22)
        }
        for j in lots.indices where lots[j].use == .farm && lots[j].moisture==nil {
            lots[j].moisture=initialFarmMoisture(j)
        }
    }

    // Auditable per-pulse village water budget separating physical inflows and uses.
    struct WaterBudget {
        var riverSpringIntake:Float=0
        var streamFetch:Float=0
        var rainCatchment:Float=0
        var pondRelease:Float=0
        var unbackedInflow:Float=0
        var domesticUse:Float=0
        var irrigationUse:Float=0
        var storageEvap:Float=0
        var totalInflow:Float {riverSpringIntake+streamFetch+rainCatchment+pondRelease+unbackedInflow}
        var totalOutflow:Float {domesticUse+irrigationUse+storageEvap}
        var net:Float {totalInflow-totalOutflow}
    }

    func pulseWaterBudget(irrigationUse:Float=0,pondRelease:Float=0)->WaterBudget {
        guard !isWilderness else {return WaterBudget()}
        let human=Float(population)
        let companions:Float=season?.households==nil ? 0:Float(people.count-population)
        let domestic=(human*0.37+companions*0.085)/80
        guard season?.hydrology != nil else {
            let rainBonus:Float=rain ? 5.0/80.0:0
            let draw:Float=season?.households != nil && water<48 && !activeHazard ? min(5,human*0.15)/80:0
            return WaterBudget(riverSpringIntake:0,streamFetch:0,rainCatchment:rainBonus,
                               pondRelease:0,unbackedInflow:12.0/80.0+draw,domesticUse:domestic,
                               irrigationUse:0,storageEvap:0)
        }
        let river=Float(max(0,atmosphere?.river ?? 7))
        let riverFactor=sat(river/4.8)
        let springFactor=sat(Float(max(0,reservoir.flux))/0.016)
        let sourceFactor=0.72*riverFactor+0.28*springFactor
        let baseIntake=(9.2+min(8.0,human*0.21))*sourceFactor/80
        let fetch:Float=(water<62 && !activeHazard) ? min(5.8,human*0.20)*riverFactor/80:0
        let rawRain=Float(max(0,atmosphere?.rainfall ?? (rain ? 0.25:0)))
        let pondFrac:Float=hasWaterworks ? Float(waterworksSpec.areaFrac):0
        let rainAmt=rawRain*max(0,1-pondFrac)
        let rainCatch=rainAmt*(0.18+Float(era)*0.03)
        let sun=max(0,cos((hour-12)*Float.pi/max(0.01,daylight)))
        let heat=min(1.45,max(0.22,(temperature+9)/32))
        let evap=(water/180)*(0.65+1.55*heat*(0.35+0.65*sun))*(rain ? 0.15:1.0)/80
        return WaterBudget(riverSpringIntake:baseIntake,streamFetch:fetch,rainCatchment:rainCatch,
                           pondRelease:max(0,pondRelease),unbackedInflow:0,domesticUse:domestic,
                           irrigationUse:max(0,irrigationUse),storageEvap:max(0,evap))
    }

    // The old footprint remains a parcel boundary for walking and impacts.
    // Vary actual building positions, independent of the simulation RNG.
    func site(_ j: Int) -> P {
        let center = lotCenter(j)
        guard season != nil, j >= 0 else {return center}
        var r = landRandom(j)
        let lateral: Float = j < 12 ? 0.45:0.78
        return center + P(r.r(-lateral,lateral),r.r(-0.39,0.39))
    }
    func landRandom(_ j: Int) -> RNG {
        var r = RNG(seed: (setting.seed &* 0x9e3779b97f4a7c15) ^ (UInt64(j+1) &* 0xbf58476d1ce4e5b9))
        _ = r.r(); _ = r.r()
        return r
    }

    // Current occupants, the meandering stream, high ground, nearby vegetation
    // and regional climate influence the next site. No central homes are reserved.
    func chooseLand(_ use: Use, around camp: Int?) -> Int? {
        var best: Int?, score = -Float.infinity
        let fields = lots.indices.filter{ lots[$0].use != .vacant }
        for j in lots.indices where lots[j].key == 0 && !craterBlocksLot(j) && !sculptBlocksLot(j) {
            let p = site(j)
            let shore = bank(p)
            let orchard = use == .farm
            let wet = 1-smooth(4,22,shore)
            let frost = sat((12-temperature)/25)
            let exposure: Float = (p.y>0) == (setting.latitude>0) ? 0.38:0
            let slope = abs(ground(p+P(3,0))-ground(p-P(3,0)))
            let flood = max(0, 6.3-shore)*0.36 + (setting.coastline ? max(0,-p.y-20)*0.12:0)
            var random = landRandom(j)
            _ = random.r(); _ = random.r()
            var value = random.r(0,1.76) + wet * (orchard ? 1.74:1.23)
            value += exposure*(orchard ? 1.1:frost) - slope*0.84 - flood
            if let camp {
                let reach = distance(site(camp),p)
                if !hasBridge && site(camp).x*p.x < 0 {continue}
                value += 1.8*(1-smooth(7,34,reach))
                let near = fields.filter{distance(site($0),p)<12}
                value += min(2,Float(near.count)) * (use == .shop ? 0.8:0.31)
                if use == .tower || use == .flat {
                    value += near.contains{lots[$0].use == .shop} ? 1.4:0
                    value -= Float(near.filter{lots[$0].use == .tower || lots[$0].use == .flat}.count)*1.55
                    if season?.housingVersion==1 {
                        // Infill near jobs and services, away from the first cottage.
                        let access=fields.filter{lots[$0].use == .shop || lots[$0].use == .mill}
                        let walk=access.map{distance(site($0),p)}.min() ?? 35
                        // Grow by a few floors at a time. Do not place an
                        // isolated high-rise next to a traditional cottage.
                        if use == .tower {
                            let besideCottage=near.contains{lots[$0].use == .home && homeStyle(at:$0) == .thatch}
                            if besideCottage || use.floors(at:j)>6 || walk>26 {continue}
                        }
                        value+=3*(1-smooth(9,25,walk))-2*(1-smooth(10,19,reach))
                    }
                } else if !orchard && near.contains(where:{lots[$0].use == .farm}) {
                    value += 0.32
                }
            }
            if value>score {score=value;best=j}
        }
        return best
    }

    mutating func newArrival(_ kind:Int,_ parcel:Int) {
        let p=entrance(parcel)
        let point=Walkway.project(p+P(rng.r(-1.65,1.65),rng.r(-0.29,0.29)),era)
        let whereAt=spaceAtEntry(point)
        var arrival=Person(species:kind,p:whereAt,goal:p,heading:rng.r(0,tau),
                           hunger:rng.r(0.1,0.52),trait:rng.r())
        placeNewcomer(&arrival,at:nil)
        people.append(arrival)
        if kind==0 {population+=1}
    }


    // In a long absence a single motion frame can stand for eighteen
    // minutes. Model meals and drinking at the household scale, using
    // the food and water already charged by provisions(). This never
    // advances a conversation, takes a player gift or records a bowl visit.
    func householdMeal(_ person:inout Person,_ clock:Season) {
        guard clock.households != nil, clock.span>=600,let origin=setting.origin,
              !activeHazard,person.flee<=tick,person.atCup==nil,person.waterSource==nil,
              person.assignment==nil,gifts.isEmpty else {return}
        let keeper = person.species==0 ? person.identity:person.pet?.keeper
        guard let id=keeper,let line=lineage,line.members.indices.contains(id) else {return}
        let resident=line.members[id]
        guard resident.alive else {return}
        if clock.settled != nil {
            guard lots.indices.contains(resident.home),
                  [.home,.tower,.flat].contains(lots[resident.home].use) else {return}
        } else if clock.camp==nil {return}
        if let job=council,!job.complete,job.phase != 11,
           person.identity==job.meeting.helper || person.identity==job.meeting.receiver {return}
        // Breakfast, lunch and supper with a half-hour spread between
        // households. The same time boundaries apply to partial steps.
        let offset=(resident.household*19+Int(setting.seed%61))%61-30
        let now=clock.elapsed+origin.time+Season.day-offset*600
        let before=now-clock.span
        let h=Season.hour
        if food>=0.41 && now/h != before/h {
            let hour=now/h%24
            if hour==7 || hour==12 || hour==19 {person.hunger=min(person.hunger,0.025)}
        }
        if water>=0.37 && (now+h)/(6*h) != (before+h)/(6*h) {
            person.thirst=min(person.thirst,0.04)
        }
    }

    mutating func provisions() {
        guard !isWilderness else {return}
        for j in lots.indices where lots[j].damage>0 {
            lots[j].damage=max(0,lots[j].damage-2)
            if lots[j].damage==0 {
                if craterBlocksLot(j) || sculptBlocksLot(j) {lots[j].plan = .vacant} else {lots[j].work=5}
            }
        }
        let human=Float(population)
        let companions:Float=season?.households==nil ? 0:Float(people.count-population)
        guard season?.hydrology != nil else {
            let farms=lots.filter{$0.use == .farm}.count
            let harvest:Float=(2.2+Float(farms)*3.9)*(rain ? 1.25:1)
            food=min(180,max(0,food+(harvest-human*0.41-companions*0.105)/80))
            // A larger settlement sends people to the stream as its reserves
            // fall. Collection stops during evacuations. The display's water
            // store counts supplies, independent of the rainfall ledger.
            let draw:Float=season?.households != nil && water<48 && !activeHazard ? min(5,human*0.15):0
            water=min(180,max(0,water+((rain ? 17:12)+draw-human*0.37-companions*0.085)/80))
            return
        }
        // v9 coupled soil-moisture agriculture and physical-source village water budget.
        let rainAmt=Float(max(0,atmosphere?.rainfall ?? (rain ? 0.25:0)))
        let sun=max(0,cos((hour-12)*Float.pi/max(0.01,daylight)))
        let heat=min(1.45,max(0.22,(temperature+9)/32))
        let riverNorm=sat(Float(max(0,atmosphere?.river ?? 7))/7.0)
        let gwNorm=sat(Float(max(0,reservoir.slow))/2.2)
        let wetDamp:Float=rain ? 0.25:1.0
        var farmHarvest:Float=0
        var irrigationCost:Float=0
        var availableForIrrigation=max(0,water-8.0)
        let canIrrigate = !rain && !activeHazard && population>0 && (hour>=6 && hour<=19 || (season?.span ?? 1)>=Season.pulse)
        for j in lots.indices where lots[j].use == .farm {
            let t=farmTerrain(j)
            var m=lots[j].moisture ?? initialFarmMoisture(j)
            let rainGain=rainAmt*(0.46-0.16*t.slope)
            let seepGain=(0.0004+0.0048*t.riparian)*(0.55*riverNorm+0.45*gwNorm)*max(0,0.74-m)
            let evapLoss=(0.0020+0.0105*sun)*heat*(0.80+0.30*t.exposure)*wetDamp*sat(m/0.32)*(0.55+0.45*m)
            let drainLoss=max(0,m-0.68)*(0.035+0.14*t.slope+0.07*(1-t.riparian))
            m=sat(m+rainGain+seepGain-evapLoss-drainLoss)
            if canIrrigate && m<0.44 && availableForIrrigation>0.001 {
                let need=0.44-m
                let desiredAdd=min(need*0.075,min(0.014,human*0.00075))
                let cost=min(availableForIrrigation,desiredAdd*4.5)
                let applied=cost/4.5
                m=sat(m+applied)
                availableForIrrigation-=cost
                irrigationCost+=cost
            }
            lots[j].moisture=m
            farmHarvest+=4.15*farmYieldFactor(m,j)
        }
        let farmCount=lots.filter{$0.use == .farm}.count
        let forageBase:Float=farmCount==0 ? 2.65:2.2
        let forage:Float=forageBase*(0.72+0.28*smooth(0.05,0.50,reservoir.wetTop))
        let harvest=forage+farmHarvest
        food=min(180,max(0,food+(harvest-human*0.41-companions*0.105)/80))
        if hasWaterworks {
            let pondDelivered=releasePondViaCanal()
            let budget=pulseWaterBudget(irrigationUse:irrigationCost,pondRelease:pondDelivered)
            let stockBefore=water+budget.totalInflow
            let ovfBefore=waterLedger?.current.overflowClamped ?? 0
            if waterLedger != nil {
                waterLedger?.applyPulseBudget(
                    &water,maxCap:180,
                    riverSpringIn:budget.riverSpringIntake,
                    streamFetchIn:budget.streamFetch,
                    rainCatchIn:budget.rainCatchment,
                    pondReleaseIn:budget.pondRelease,
                    unbackedIn:budget.unbackedInflow,
                    domesticOut:budget.domesticUse,
                    autoIrrigationOut:budget.irrigationUse,
                    storageEvapOut:budget.storageEvap
                )
            } else {
                water=min(180,max(0,water+budget.net))
            }
            let ovfDelta=(waterLedger?.current.overflowClamped ?? 0)-ovfBefore
            settleCisternReturn(
                waterBefore:stockBefore,
                evapVillage:budget.storageEvap,
                irrigationVillage:budget.irrigationUse,
                domesticVillage:budget.domesticUse,
                overflowVillage:ovfDelta
            )
            return
        }
        let budget=pulseWaterBudget(irrigationUse:irrigationCost)
        water=min(180,max(0,water+budget.net))
    }

    // Weather can add time to site preparation, but cannot speed up
    // the sequence of visible building stages or shorten the work.
    func workDays(_ use:Use,_ parcel:Int,_ camp:Int) -> Int {
        let carry=distance(site(parcel),site(camp))
        let travel=Int(max(0,carry-9)/5)
        switch use {
        case .tower: return 10+travel
        case .flat: return 9+travel
        case .farm: return 4+travel/3
        default: return 7+travel/3
        }
    }

    func constructed(_ lot:Lot,_ j:Int) -> Float {
        guard let camp=season?.camp,lot.work>0 else {return 1}
        let days=workDays(lot.plan,j,camp)
        return sat(1-Float(lot.work)/Float(days))
    }

    // Elapsed days open opportunities. Shortages, evacuations and repairs
    // can postpone the next project.
    mutating func settle() {
        guard var s=season else {return}
        let d=s.days
        defer {season=s}
        if s.camp == nil {
            let wait=4+Int(setting.seed%5)
            guard d>=wait, !activeHazard, habitat>0.32, waterInNature>10,
                  let place=chooseLand(.home,around:nil) else {return}
            s.camp=place;s.arrival=d;s.lastArrival=d;s.nextProject=d+4
            food+=18;addWater(21,kind:.settlement)
            for _ in 0..<3 {newArrival(0,place)}
            familyLife()
            return
        }
        guard let camp=s.camp else {return}
        let farms=lots.filter{$0.use == .farm}.count
        let homes=lots.indices.filter{[Use.home,.flat,.tower].contains(lots[$0].use)}
        let ample=food>4 && water>4
        if !activeHazard && ample, let built=s.settled {
            if era==0 && d>=max(55,built+35) && homes.count>=2 {era=1}
            if era==1 && d>=145 && population>=7 && farms>=1 {era=2}
            if era==2 && d>=258 && population>=12 && farms>=2 {era=3}
            if era==3 && d>=355 && population>=16 {era=4}
        }
        let repairs=lots.contains{$0.damage>0}
        habitat=max(0.38,0.94-Float(homes.count)*0.019-Float(era)*0.05-(repairs ? 0.06:0))
        tech=min(650,tech+(ample && !activeHazard ? 1+Float(era)*0.1:0))
        // Only occupied shelters can attract newcomers. Keep a few family
        // places free. Do not conjure new people during evacuations.
        if ample && !activeHazard && !homes.isEmpty {
            let capacity=min(housing, min(28,4+(d-s.arrival)/13))
            if population<capacity && d-s.lastArrival>=11 {
                newArrival(0,homes[(population+camp)%homes.count])
                food-=2;spendWater(1,kind:.settlement,floor:0);s.lastArrival=d;familyLife()
            }
            if s.companionWave==0 && d>=s.arrival+30 {
                newArrival(2,homes[0]);newArrival(2,homes[0]);s.companionWave=1
            }
            if s.companionWave==1 && d>=s.arrival+51 {
                newArrival(1,homes[0]);newArrival(1,homes[0]);s.companionWave=2
            }
            if s.households != nil && s.companionWave==2 && d>s.arrival+225 && d%30==0 {
                welcomePet(homes,d)
            }
        }
        let renewal=s.housingVersion==1
        guard !activeHazard,!repairs else {
            if renewal {s.crowdedDays=0}
            return
        }
        if renewal && ample && !lots.contains(where:{$0.work>0}) {advanceRenewal(&s)}
        for j in lots.indices where lots[j].work>0 {
            // A depleted stockpile must not prevent residents reopening
            // the very fields that can replenish it after a disaster.
            guard ample || (s.households != nil && lots[j].plan == .farm && population>0) else {continue}
            lots[j].work-=1
            if lots[j].work==0 {
                if renewal {finishConstruction(at:j)}
                lots[j].use=lots[j].plan;lots[j].plan = .vacant
                if lots[j].use == .farm && s.hydrology != nil {lots[j].moisture=initialFarmMoisture(j)}
                if renewal && lots[j].use.beds>0 {lots[j].homeSince=d}
                if lots[j].use == .home && s.settled==nil {
                    s.settled=d
                    // The first house replaces the camp on its own parcel.
                    // Give the founding families their address immediately.
                    if renewal, var line=lineage {
                        for i in line.members.indices where line.members[i].alive {line.members[i].home=j}
                        lineage=line
                    }
                }
                if [.tower,.flat].contains(lots[j].use) && s.highRise==nil {s.highRise=d}
            }
        }
        let residential=renewal ? residentialProject(&s,ample:ample):nil
        if renewal && lots.contains(where:{$0.renewal != nil}) {return}
        let needFirstFarm=s.hydrology != nil && farms==0 && !homes.isEmpty && d>=s.arrival+24 && water>4
        guard (ample || needFirstFarm),d>=s.nextProject, !lots.contains(where:{$0.work>0}) else {return}
        var target: Use
        if homes.isEmpty || (housing<min(30, population+4) && d<s.arrival+49) {target = .home}
        else if let residential {target=residential}
        else if !renewal && era==4 && d>=355 && s.highRise==nil {target = .tower}
        else if !renewal && d>=335 && s.highRise==nil {return}
        else if farms<1 && d>=s.arrival+24 || farms<2 && era>=1 || farms<3 && era>=2 {target = .farm}
        else if s.households != nil && farms<4 && s.highRise != nil &&
                    Float(population)*0.41+Float(people.count-population)*0.105>13.6 {target = .farm}
        else if housing<(renewal ? min(28,population+3):min(34,population+5)) {target = .home}
        else if era>=2 && !lots.contains(where:{$0.use == .shop}) {target = .shop}
        else if era>=3 && !lots.contains(where:{$0.use == .mill}) {target = .mill}
        else if let first=s.highRise, d-first>=48 && d-s.started>=48 {
            let tall=lots.filter{[Use.flat,.tower].contains($0.use)}.count
            let shops=lots.filter{$0.use == .shop}.count
            if shops<min(4,tall+1) {target = .shop}
            else if !renewal && tall<6 {target = tall%3==0 ? .tower:.flat}
            else {
                if renewal {beginRenewal(&s)}
                return
            }
        } else {
            if renewal {beginRenewal(&s)}
            return
        }
        var selected=homes.isEmpty && lots[camp].key==0 && !craterBlocksLot(camp) && !sculptBlocksLot(camp) ? camp:chooseLand(target,around:camp)
        if renewal && target == .tower && selected==nil {
            target = .flat
            selected=chooseLand(.flat,around:camp)
        }
        guard let parcel=selected else {return}
        // Larger foundations away from the settlement take longer.
        // A three-storey block needs at least nine full work days.
        let winter=target == .tower || target == .flat ? Int(max(0,6-temperature)/5):0
        let duration=workDays(target,parcel,camp)+winter
        lots[parcel]=Lot(plan:target,work:duration)
        if renewal && target == .home {lots[parcel].homeStyle=newHomeStyle(at:parcel)}
        s.started=d;s.nextProject=d+(target == .tower || target == .flat ? 48:14)
        food-=1;spendWater(1,kind:.settlement,floor:0)
    }
}

// The ledger stores changes of rate, never a sample per frame. This maps
// watched seconds and long absences onto the same reversible timeline.
struct SeasonTimeline: Codable {
    struct Segment: Codable {
        let frame, elapsed, span: Int
    }
    private(set) var segments = [Segment(frame:0,elapsed:0,span:1)]
    let start:Int
    init?(_ world:World,_ commands:[Event]) {
        guard let origin=world.setting.origin else {return nil}
        start=origin.time
        for e in commands where e.kind==13 && e.tick<=world.tick {
            guard let step=e.span,(1...Season.pulse).contains(step),
                  let last=segments.last, e.tick>=last.frame,
                  e.tick<=Season.year*10_000 else {return nil}
            let elapsed=last.elapsed+(e.tick-last.frame)*last.span
            if e.tick==last.frame {segments.removeLast()}
            if segments.last?.span != step {
                segments.append(Segment(frame:e.tick,elapsed:elapsed,span:step))
            }
        }
    }
    private func segment(_ at:Int,_ field:KeyPath<Segment,Int>) -> Segment {
        var lo=0,hi=segments.count
        while hi-lo>1 {
            let mid=(hi+lo)/2
            if segments[mid][keyPath:field]<=at {lo=mid} else {hi=mid}
        }
        return segments[lo]
    }
    func elapsed(at frame:Int)->Int {
        let s=segment(frame,\.frame)
        return s.elapsed+max(0,frame-s.frame)*s.span
    }
    func frame(at elapsed:Int)->Int {
        let s=segment(elapsed,\.elapsed)
        return s.frame+(max(0,elapsed-s.elapsed)+s.span-1)/s.span
    }
    func day(_ frame:Int)->Int {elapsed(at:frame)/Season.day+1}
    func clock(_ frame:Int)->String {
        let minute=((start+elapsed(at:frame))%Season.day)/600
        return String(format:"%02d:%02d",minute/60,minute%60)
    }
    func stamp(_ frame:Int)->String {String(day(frame))+"日目 "+clock(frame)}
}

extension World {
    // Slot ordinals are kept in the same 100-per-hour convention as old
    // conversations and their model prompts. Convert to motion frames only
    // for navigation, using exact tenths rather than rounded hours.
    var appointmentTime:Int {
        guard let time=localTenths else {return tick}
        return (time+16*Season.hour)/360
    }
    func untilAppointment(_ slot:Int)->Int {
        guard let time=localTenths else {return slot-tick}
        return slot*360-(time+16*Season.hour)
    }
    // Near a scheduled interaction we retain individual steps. The rest
    // of a long wait can use coarse pulses without stepping past a meeting.
    func spanForActions(_ maximum:Int)->Int {
        guard maximum>1,season != nil else {return maximum}
        if gifts.contains(where:{tick-$0.tick<180}) || effects.contains(where:{$0.kind==4 && tick-$0.tick<22}) {return 1}
        if effects.contains(where: {
            DisasterKind(rawValue: $0.kind)?.leavesCrater == true && tick - $0.tick < DisasterKind.meteorImpactTick + 23
        }) {return 1}
        guard let job=council,!job.complete else {return maximum}
        if job.phase==11,let slot=job.meeting.rendezvous {
            let until=untilAppointment(slot)
            return max(1,min(maximum,until-960))
        }
        return 1
    }
}
