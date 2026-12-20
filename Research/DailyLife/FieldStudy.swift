import Foundation

// Compare two versions without instrumenting decision-making or touching
// preferences. Count the same 18-minute observations in both versions.
private struct Schedule {
    var adults = 0, tasks = 0, resting = 0, returning = 0

    mutating func observe(_ world: World) {
        for person in world.people where person.species == 0 {
            guard let resident = world.resident(person), resident.age(world.familyTime) >= 18 else { continue }
            adults += 1
            switch person.intent {
            case "普請", "畑仕事", "通勤", "水場の見回り", "お使い":
                tasks += 1
            case "夜の休息", "休息", "ひと休み", "雨宿り", "就寝":
                resting += 1
            case "帰宅":
                returning += 1
            default:
                break
            }
        }
    }
}

private struct VillageSurvey {
    var residents = 0, noContact = 0, noFish = 0, noAddress = 0, overCapacity = 0
    var thirsty = 0, emptyInDay = 0, foodLow = 0

    // Track a residence by physical lot across both versions, even when
    // older residents have already forgotten the original address.
    private var occupied = [Int:Int](), temporarilyAway = [Int:Int]()
    private(set) var displaced = 0, elsewhere = 0, onReopening = 0, returned = 0
    private(set) var vacantOver = 0, insufficientCapacity = 0, dryFarms = 0
    private(set) var peakDisplaced = 0

    mutating func observe(_ world: World, minimumWater: Float) {
        var homes = [Int:Int]()
        var current = [Int:Int]()
        var population = 0
        for m in world.lineage?.members ?? [] where m.alive {
            population += 1
            if let previous = occupied[m.id], temporarilyAway[m.id] == nil {
                let parcel = world.lots[previous]
                if parcel.use.beds == 0 && parcel.plan.beds > 0 && (parcel.damage > 0 || parcel.work > 0) {
                    temporarilyAway[m.id] = previous
                    displaced += 1
                }
            }
            if let home = temporarilyAway[m.id] {
                if world.lots[home].use.beds > 0 {
                    onReopening += 1
                    if m.home == home { returned += 1 }
                    temporarilyAway.removeValue(forKey:m.id)
                } else if world.lots.indices.contains(m.home) && world.lots[m.home].use.beds > 0 {
                    elsewhere += 1
                }
            }
            if let life = m.life {
                residents += 1
                if world.day - life.lastContact >= 30 { noContact += 1 }
            }
            if world.lots.indices.contains(m.home), world.lots[m.home].use.beds > 0 {
                homes[m.home,default:0] += 1
                current[m.id] = m.home
            } else {
                noAddress += 1
            }
        }
        occupied = current
        if !temporarilyAway.isEmpty, let line = world.lineage {
            temporarilyAway = temporarilyAway.filter { line.members[$0.key].alive }
        }
        peakDisplaced = max(peakDisplaced,temporarilyAway.count)
        let excess = homes.reduce(0) { $0 + max(0,$1.value-world.lots[$1.key].use.beds) }
        overCapacity += excess
        if excess > 0 {
            let built = world.lots.indices.filter { world.lots[$0].use.beds > 0 }
            if built.contains(where: { homes[$0] == nil }) { vacantOver += excess }
            if population > built.reduce(0,{ $0+world.lots[$1].use.beds }) { insufficientCapacity += excess }
        }
        dryFarms += world.lots.indices.filter {
            world.lots[$0].use == .farm && world.farmMoisture($0)<0.30
        }.count
        if !world.ecology.animals.contains(where: { $0.species == .fish }) { noFish += 1 }
        if world.water < 10 { thirsty += 1 }
        if minimumWater <= 0 { emptyInDay += 1 }
        if world.food < 10 { foodLow += 1 }
    }
}

@main
private struct FieldStudy {
    static func main() {
        let args = CommandLine.arguments
        let longRun = args.contains("--five-years")
        let seeds: [UInt64] = longRun ? Array(1...12) + [81,13,37] : [81,13,37,5,10]
        let zone = TimeZone(secondsFromGMT:32400)!
        let skip = longRun ? 16 : 65
        let count = longRun ? 1825 : 430
        precondition(80 * Season.pulse == Season.day)
        print("version,north,seed,origin,days,night,nightWork,nightRest,nightGoingHome,daytime,dayWork," +
              "personDays,noContact30,noFish,noAddress,overCapacity,waterBelow10,emptyDuringDay,foodBelow10,endPopulation," +
              "displaced,temporarilyHousedDays,residentsAtReopening,returned,peakDisplaced,overWithVacancy,overWhileShort,dryFarmDays")
        var number = 0
        for north in [false,true] {
            let bay = Region.japan(north)
            var s = Setting()
            s.terrain = north ? 2 : 1
            s.coastline = true
            s.latitude = bay.lat
            s.climate = bay.climate
            s.altitude = Float(bay.heights.reduce(0) { $0 + max(0,$1) }) / Float(bay.heights.count)
            for origin in [1_797_224_400,1_781_413_200] {
                for seed in seeds {
                    defer { number += 1 }
                    if let i = args.firstIndex(of:"--group"),
                       number % Int(args[i+2])! != Int(args[i+1])! { continue }
                    let date = Date(timeIntervalSince1970:Double(origin))
                    var archive = Archive.natural(seed:seed, setting:s, region:bay, at:date, zone:zone)
                    var night = Schedule(), day = Schedule(), census = VillageSurvey()
                    archive.world.season?.span = Season.pulse
                    for elapsed in 1...count {
                        var minimumWater = Float.infinity
                        for _ in 0..<80 {
                            archive.world.step()
                            if elapsed <= skip { continue }
                            let w = archive.world
                            if w.population > 0 { minimumWater = min(minimumWater,w.water) }
                            if !longRun {
                                if w.hour < 5 { night.observe(w) }
                                if w.hour >= 9 && w.hour < 17 { day.observe(w) }
                            }
                        }
                        let w = archive.world
                        precondition(w.day == elapsed+1 && w.validHousingState && w.validResidentLives)
                        if elapsed > skip { census.observe(w,minimumWater:minimumWater) }
                    }
                    let columns = [archive.dynamics ?? 0, north ? 1 : 0, Int(seed), origin, count-skip,
                                   night.adults, night.tasks, night.resting, night.returning, day.adults, day.tasks,
                                   census.residents, census.noContact, census.noFish, census.noAddress, census.overCapacity,
                                   census.thirsty, census.emptyInDay, census.foodLow, archive.world.population,
                                   census.displaced, census.elsewhere, census.onReopening, census.returned,
                                   census.peakDisplaced, census.vacantOver, census.insufficientCapacity, census.dryFarms]
                    print(columns.map(String.init).joined(separator:","))
                    fflush(stdout)
                }
            }
        }
    }
}
