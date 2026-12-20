import Foundation
import simd

extension Use {
    // The original architect's stream belongs to the parcel, not the
    // simulation. Planning, construction and cameras must agree on its height.
    func floors(at j:Int,using rng:inout RNG)->Int {
        self == .tower ? Int(rng.r(5,j<12 ? 8:13)):self == .flat ? 3:2
    }

    func floors(at j:Int)->Int {
        var rng=RNG(seed:UInt64(j+112))
        return floors(at:j,using:&rng)
    }

    var beds:Int {
        switch self {
        case .home: return 4
        case .flat: return 10
        case .tower: return 14
        default: return 0
        }
    }
}

extension World {
    mutating func startHousing() {
        guard season?.housingVersion==nil else {return}
        // Older parcels, including work in progress, preserve the exact
        // original building until a real renewal occurs at this address.
        season?.housingVersion=1
    }

    func homeStyle(at j:Int)->HomeStyle {
        guard season != nil,lots.indices.contains(j) else {return .tile}
        var rng=landRandom(216+j)
        return lots[j].resolvedHomeStyle(first:season?.camp==j,rng:&rng)
    }

    func visibleHomeStyle(at j:Int)->HomeStyle {
        if lots.indices.contains(j),let project=lots[j].renewal,project.progress>=0.5 {return project.target}
        return homeStyle(at:j)
    }

    var validHousingState:Bool {
        guard let version=season?.housingVersion else {
            return season?.nextRenewal==nil && season?.crowdedDays==nil
                && lots.allSatisfy{$0.homeStyle==nil && $0.renewal==nil && $0.homeSince==nil}
        }
        guard version==1,let s=season,s.elapsed>=0,lots.count==36,
              (0...30).contains(s.crowdedDays ?? 0),
              (0...s.days+60).contains(s.nextRenewal ?? 0) else {return false}
        var building=false
        for (j,lot) in lots.enumerated() {
            if let built=lot.homeSince {
                guard (0...s.days).contains(built),lot.use.beds>0,lot.plan == .vacant,
                      lot.damage==0,lot.work==0 else {return false}
            }
            if lot.homeStyle != nil {
                let occupied=lot.use == .home && lot.plan == .vacant && lot.work==0 && lot.damage==0
                let planned=lot.use == .vacant && lot.plan == .home && (lot.work>0 || lot.damage>0)
                guard occupied || planned else {return false}
            }
            if let r=lot.renewal {
                guard !building,lot.use == .home,lot.damage==0,lot.work==0,lot.plan == .vacant,
                      j != s.camp,(5...14).contains(r.days),(1...r.days).contains(r.remaining),
                      r.target.rawValue>homeStyle(at:j).rawValue else {return false}
                building=true
            }
        }
        for nest in ecology.nesting?.nests ?? [] {
            guard lots.indices.contains(nest.lot) else {return false}
            let lot=lots[nest.lot]
            if lot.use == .home && (lot.renewal != nil || lot.homeStyle == .modern || lot.homeStyle == .twoStorey) {return false}
        }
        return true
    }

    func newHomeStyle(at j:Int)->HomeStyle {
        if season?.camp==j {return .thatch}
        switch era {
        case 0: return .thatch
        case 1,2: return .tile
        case 3: return .modern
        default: return .twoStorey
        }
    }

    // The same read-only description is used for a live visit and for a
    // historical view. Do not look up the latest state of the archive here.
    func housingLabel(_ j:Int)->String? {
        guard season != nil,lots.indices.contains(j) else {return nil}
        let lot=lots[j], use=lot.use.beds>0 ? lot.use:lot.plan
        guard use.beds>0 else {return nil}
        let style=use == .home ? homeStyle(at:j).label:use == .flat ? "三階建ての集合住宅":"\(use.floors(at:j))階建ての集合住宅"
        let first=season?.camp==j && use == .home ? "最初の家・":""
        let title="区画 #\(j+1)　\(first)\(style)"
        if lot.damage>0 {return title+"　復旧待ち"}
        if lot.work>0 {return title+"　建設中 \(Int(constructed(lot,j)*100))%"}
        let residents=people.filter{resident($0)?.home==j}.count
        let occupancy=residents>0 ? "　\(residents)人が暮らす":"　空き家"
        if let work=lot.renewal {
            let percent=Int((100*work.progress).rounded())
            return title+" → \(work.target.label)　建て替え \(percent)%"+occupancy
        }
        let since=lot.homeSince.map{"　\($0+1)日目に完成"} ?? ""
        return title+since+occupancy
    }

    // New arrivals used to move into a full house under renovation,
    // displacing an established household as soon as the work ended.
    // Look for a bed before registering the newcomer or their first address.
    func newcomerHome(near p:P,preferred:Int,_ line:Lineage,_ homes:[Int])->Int {
        guard builtDoor(preferred) else {return preferred}
        var used=Array(repeating:0,count:lots.count)
        for m in line.members where m.alive && lots.indices.contains(m.home) {used[m.home]+=1}
        if used[preferred]<lots[preferred].use.beds && lots[preferred].renewal==nil {return preferred}
        var chosen=preferred,best=Int.max,near=Float.infinity
        for j in homes where builtDoor(j) && used[j]<lots[j].use.beds {
            let rank=(lots[j].renewal==nil ? 0:2)+(used[j]==0 ? 0:1)
            let d=distance_squared(entrance(j),p)
            if rank<best || (rank==best && d<near) {chosen=j;best=rank;near=d}
        }
        return chosen
    }

    // A marriage can happen between the daily rounds or just before a storm.
    // Choose a home before recording the move. Include dependent children of
    // either parent and count the residents who will stay behind only once.
    mutating func formHousehold(_ head:Int,with spouse:Int?=nil,_ line:inout Lineage,homes:[Int])->Bool {
        let first=line.members[head]
        var members=[head]
        if let spouse {members.append(spouse)}
        let parents=members
        for i in parents {
            let adult=line.members[i]
            for child in adult.children {
                let m=line.members[child]
                if m.alive && m.household==adult.household && m.age(familyTime)<18 && !members.contains(child) {
                    members.append(child)
                }
            }
        }
        // Don't turn a visit to a host into a permanent move. Temporary
        // placement and the return of an evacuated family remain paired.
        guard members.allSatisfy({line.members[$0].life?.lostAddress==nil}) else {return false}
        let old=members.map{line.members[$0].home}
        var stayed=[Int](repeating:0,count:lots.count),guests=Set<Int>()
        for m in line.members where m.alive && !members.contains(m.id) {
            let place=m.life?.lostAddress.flatMap{builtDoor($0) ? $0:nil} ?? m.home
            if lots.indices.contains(place) {
                stayed[place]+=1
                if m.life?.lostAddress != nil {guests.insert(place)}
            }
        }
        // A newly independent adult may move to a vacant dwelling.
        // Newlyweds prefer a home where one already lives. If several fit,
        // minimise moves, then choose by distance and stable lot order.
        let alone=spouse==nil && members.count==1
        let origin=builtDoor(first.home) ? entrance(first.home):P.zero
        var best:(Int,Int,Int,Float,Int)?
        var next=first.home
        for j in homes where builtDoor(j) {
            let shortage=max(0,members.count-max(0,lots[j].use.beds-stayed[j]))
            let remain=old.filter{$0==j}.count
            let vacant=stayed[j]==0 && remain==0
            let avoid=(guests.contains(j) || lots[j].renewal != nil) && remain==0
            let rank:Int
            if avoid {rank=3}
            else if remain>0 {rank=alone && stayed[j]>0 ? 1:0}
            else if vacant {rank=alone ? 0:1}
            else {rank=2}
            let score=(shortage,rank,-remain,distance_squared(origin,entrance(j)),j)
            if let best,score>=best {continue}
            best=score;next=j
        }
        for id in members {
            line.members[id].household=head
            line.members[id].home=next
        }
        for j in people.indices {
            if let keeper=people[j].pet?.keeper,members.contains(keeper) {people[j].pet?.home=next}
        }
        return true
    }

    // Prefer a vacant dwelling to another new foundation. Move one
    // household at a time, or exchange two if a growing family no
    // longer fits in a cottage. Avoid moving anyone during their repairs.
    mutating func shareAvailableHomes(_ homes:[Int],returning:Set<Int> = [])->[Int] {
        var count=Array(repeating:0,count:lots.count)
        guard !homes.isEmpty,var line=lineage else {return count}
        let living=line.members.indices.filter{line.members[$0].alive}
        var hosts=Set<Int>()
        for i in living {
            let address=line.members[i].home
            if lots.indices.contains(address) {
                count[address]+=1
                if socialStart != nil,line.members[i].life?.lostAddress != nil {hosts.insert(address)}
            }
        }
        let open=homes.filter{lots[$0].renewal==nil && count[$0]<lots[$0].use.beds}
        guard !open.isEmpty else {return count}
        let families=Dictionary(grouping:living,by:{line.members[$0].household})
        // Use resident order even when several destinations are equally
        // suitable. Dictionary traversal order must never affect replay.
        let groups=families.keys.sorted().compactMap{families[$0]}.filter{group in
            let home=line.members[group[0]].home
            // Lending a bed must not put the host in the moving queue.
            guard !hosts.contains(home),!returning.contains(home) else {return false}
            return group.allSatisfy{line.members[$0].home==home &&
                    (socialStart==nil || line.members[$0].life?.lostAddress==nil)}
                && (!lots.indices.contains(home) || lots[home].renewal==nil)
        }
        var move:(group:[Int],swap:[Int],from:Int,to:Int,score:Int)?
        for group in groups {
            let old=line.members[group[0]].home,n=group.count
            let housed=homes.contains(old)
            let load=housed ? count[old]:0
            let excess=housed ? max(0,load-lots[old].use.beds):n
            for dest in open where dest != old {
                let room=lots[dest].use.beds-count[dest]
                if n<=room {
                    guard excess>0 || (count[dest]==0 && load>n) else {continue}
                    let score=min(n,excess)*100 + (count[dest]==0 ? 30:0) + load-count[dest]
                    if score>(move?.score ?? -1) {move=(group,[],old,dest,score)}
                } else if housed && excess>0 {
                    // A swap is useful only if it relieves overcrowding
                    // without creating any at the destination.
                    for other in groups where line.members[other[0]].home==dest {
                        let freed=n-other.count
                        guard freed>0 && freed<=room else {continue}
                        let score=min(freed,excess)*100-40
                        if score>(move?.score ?? -1) {move=(group,other,old,dest,score)}
                    }
                }
            }
        }
        // After a birth the only spare beds may be singles in different
        // houses. Make room one day ahead, but only if the next move or
        // exchange can then place an entire family. Never split a household.
        if move==nil && homes.contains(where:{count[$0]>lots[$0].use.beds}) {
            makeRoom: for group in groups {
                let from=line.members[group[0]].home
                guard homes.contains(from),count[from]>lots[from].use.beds else {continue}
                for leaving in groups {
                    let via=line.members[leaving[0]].home
                    guard via != from,homes.contains(via),count[via]<=lots[via].use.beds,
                          let dest=open.first(where:{$0 != via && lots[$0].use.beds-count[$0]>=leaving.count})
                    else {continue}
                    let room=lots[via].use.beds-count[via]+leaving.count
                    if group.count<=room || groups.contains(where:{resident in
                        resident[0] != leaving[0] && line.members[resident[0]].home==via &&
                        group.count>resident.count && group.count-resident.count<=room
                    }) {
                        move=(leaving,[],via,dest,0)
                        break makeRoom
                    }
                }
            }
        }
        if let move {
            for i in move.group {line.members[i].home=move.to}
            for i in move.swap {line.members[i].home=move.from}
            for p in people.indices {
                guard let keeper=people[p].pet?.keeper else {continue}
                if move.group.contains(keeper) {people[p].pet?.home=move.to}
                if move.swap.contains(keeper) {people[p].pet?.home=move.from}
            }
            let moved=move.group.count-move.swap.count
            if count.indices.contains(move.from) {count[move.from]-=moved}
            count[move.to]+=moved
            lineage=line
        }
        return count
    }

    // A minimum nine-day project must not finish before 365 days
    // have elapsed. Reaching the date alone creates no demand.
    mutating func residentialProject(_ s:inout Season,ample:Bool)->Use? {
        // The first night back belongs to the returning households. Do not
        // allocate the repaired home to another group before they can return.
        var returning=Set<Int>()
        if socialStart != nil,let line=lineage {
            for m in line.members where m.alive {
                if let lot=m.life?.lostAddress,builtDoor(lot) {returning.insert(lot)}
            }
        }
        if !returning.isEmpty {updateAddresses()}
        let homes=lots.indices.filter{lots[$0].use.beds>0}
        let living=shareAvailableHomes(homes,returning:returning)
        let hasBlock=homes.contains{lots[$0].use == .flat || lots[$0].use == .tower}
        let pressure=ample && population>=26 && housing-population<=(hasBlock ? 3:2)
            && !homes.isEmpty && homes.allSatisfy{living[$0]>0}
        s.crowdedDays=pressure ? min(30,(s.crowdedDays ?? 0)+1):0
        guard era==4,s.days>=356,(s.crowdedDays ?? 0)>=(hasBlock ? 30:14),
              lots.contains(where:{$0.use == .shop}),lots.contains(where:{$0.use == .mill}) else {return nil}
        let detached=homes.filter{lots[$0].use == .home}
        let modern=detached.filter{homeStyle(at:$0).rawValue>=HomeStyle.modern.rawValue}
        guard modern.count*2>=detached.count,modern.contains(where:{homeStyle(at:$0) == .twoStorey})
        else {return nil}
        if !hasBlock {return .flat}
        guard let first=s.highRise,s.days-first>=90 else {return nil}
        return .tower
    }

    private func worksAt(_ worker:Person,_ front:P)->Bool {
        let delta=worker.goal-front
        // Distinguish the pavement on the opposite side of the same street.
        return worker.intent=="普請" && abs(delta.x)<2.4 && abs(delta.y)<1
    }

    // A small frontage has three separate work positions. Include workers
    // still on their way, not just those who have already reached the site.
    func constructionPost(at j:Int,for worker:Int)->P? {
        let front=entrance(j)
        guard season?.housingVersion==1 else {return front}
        guard hasBridge || people[worker].p.x*front.x>=0 else {return nil}
        var crew=[Float]()
        for i in people.indices where i != worker && worksAt(people[i],front) {
            crew.append(people[i].goal.x)
            if crew.count==3 {return nil}
        }
        for offset in 0..<3 {
            let spot=front+P(Float((worker+offset)%3-1)*1.85,0)
            if crew.allSatisfy({abs($0-spot.x)>1.1}) {return spot}
        }
        return nil
    }

    mutating func finishConstruction(at j:Int) {
        let front=entrance(j)
        for i in people.indices where worksAt(people[i],front) {
            // A pedestrian crossing the bridge will decide on reaching the bank.
            people[i].intent="散歩"
            people[i].next=tick
        }
    }

    // Occupied homes stay in service during construction. Lot.plan is
    // reserved for a vacant lot or recovery after damage.
    mutating func advanceRenewal(_ s:inout Season) {
        guard let j=lots.firstIndex(where:{$0.renewal != nil}),var r=lots[j].renewal else {return}
        r.remaining-=1
        if r.remaining==0 {
            lots[j].homeStyle=r.target
            lots[j].homeSince=s.days
            lots[j].renewal=nil
            finishConstruction(at:j)
            s.nextRenewal=s.days+12
        } else {lots[j].renewal=r}
    }

    // Start with the early roof stock. Later the shopping street and
    // industrial workshops support detached houses, then a second floor.
    // Preserve the founding house and one traditional tiled frontage.
    mutating func beginRenewal(_ s:inout Season) {
        guard era>=2,s.days>=(s.nextRenewal ?? 0),food>8,water>8,
              !lots.contains(where:{$0.renewal != nil || $0.work>0}) else {return}
        let houses=lots.indices.filter{lots[$0].use == .home}
        let tiled=houses.filter{homeStyle(at:$0) == .tile}
        let modern=houses.filter{homeStyle(at:$0).rawValue>=HomeStyle.modern.rawValue}
        let workshop=era>=3 && lots.contains{$0.use == .mill}
        let stores=lots.indices.filter{lots[$0].use == .shop || lots[$0].use == .mill}
        let target:HomeStyle
        let high=modern.filter{homeStyle(at:$0) == .twoStorey}.count
        if !workshop || (tiled.isEmpty && modern.count+1>=houses.count-1) {target = .tile}
        else if modern.count>=2 && high*2<modern.count && (population+3>=housing || s.highRise != nil) {target = .twoStorey}
        else {target = .modern}
        let candidates=houses.filter{j in
            let old=homeStyle(at:j)
            guard j != s.camp,old.rawValue<target.rawValue,
                  old != .modern || (high==0 && modern.count>=houses.count-2),
                  old != .tile || tiled.count>1 else {return false}
            if let built=lots[j].homeSince,s.days-built<35 {return false}
            return ecology.nesting?.nests.contains{$0.lot==j} != true
        }
        func priority(_ j:Int)->Float {
            let distanceToShop=stores.map{distance(site(j),site($0))}.min() ?? 0
            return (homeStyle(at:j) == .thatch ? 0:100)+distanceToShop+abs(site(j).y)*0.2
        }
        guard let j=candidates.min(by:{priority($0)<priority($1)}) else {return}
        let days=target == .tile ? 6:target == .modern ? 8:10
        lots[j].renewal=HomeRenewal(target:target,days:days,remaining:days)
        s.nextProject=max(s.nextProject,s.days+days)
        food-=1
        spendWater(1,kind:.settlement,floor:0)
    }
}

// Keep the original address during a repair. Resident.home is the current
// sleeping place, while the remembered address is the one to return to.
// No evacuation timetable or new random stream is needed.
extension World {
    func awaitingRepair(_ j:Int)->Bool {
        guard lots.indices.contains(j) else {return false}
        let site=lots[j]
        return site.plan.beds>0 && (site.damage>0 || site.work>0)
    }

    mutating func temporaryHomes(_ line:inout Lineage) {
        let living=line.members.indices.filter{line.members[$0].alive}
        let groups=Dictionary(grouping:living,by:{line.members[$0].household})
        var pending=[(home:Int,ids:[Int])]()
        var assigned=[Int:Int]()
        // A household can grow during repairs. Give a newborn the same
        // destination, without assigning it a memory of the disaster.
        for key in groups.keys.sorted() {
            guard let ids=groups[key],let first=ids.first(where:{line.members[$0].life?.lostAddress != nil}),
                  let plot=line.members[first].life?.lostAddress else {continue}
            if builtDoor(plot) {
                for i in ids {assigned[i]=plot}
            } else if awaitingRepair(plot) {
                let current=line.members[first].home
                if builtDoor(current) {
                    for i in ids {assigned[i]=current}
                } else {
                    pending.append((plot,ids))
                }
            }
        }
        // Account for everyone returning from a previous evacuation before
        // matching new arrivals. Place larger groups together first.
        if !pending.isEmpty {
            let available=lots.indices.filter{builtDoor($0)}
            var occupants=Dictionary(grouping:living,by:{assigned[$0] ?? line.members[$0].home})
            pending.sort{$0.ids.count != $1.ids.count ? $0.ids.count>$1.ids.count:$0.ids[0]<$1.ids[0]}
            for family in pending {
                var host = -1,least=Int.max,closest=Float.infinity,best = -1
                for j in available {
                    let staying=occupants[j] ?? []
                    let free=lots[j].use.beds-staying.count
                    let short=max(0,family.ids.count-free)
                    if short>least {continue}
                    var support=0
                    for i in family.ids {
                        let m=line.members[i]
                        for other in staying {
                            let trust=min(m.life?.trust(other) ?? 0,line.members[other].life?.trust(i) ?? 0)
                            if m.familyOf(other) {support=max(support,3)}
                            else if trust>=14 {support=max(support,2)}
                        }
                    }
                    // Ask close relatives or a known household when they
                    // have space. Otherwise prefer a vacant dwelling.
                    if staying.isEmpty {support=1}
                    let d=distance_squared(entrance(j),entrance(family.home))
                    if short<least || support>best || (support==best && d<closest) {
                        host=j;least=short;best=support;closest=d
                    }
                }
                for i in family.ids {assigned[i]=host}
                occupants[host,default:[]].append(contentsOf:family.ids)
            }
        }
        guard !assigned.isEmpty else {return}
        for id in living {
            if let place=assigned[id] {line.members[id].home=place}
        }
        for j in people.indices {
            guard let keeper=people[j].pet?.keeper,let place=assigned[keeper] else {continue}
            people[j].pet?.home=place
        }
    }

    func shelterNote(_ m:Resident)->String? {
        guard socialStart != nil,m.alive,let plot=m.life?.lostAddress,awaitingRepair(plot) else {return nil}
        let whereTo=builtDoor(m.home) ? "一時滞在先は区画 #\(m.home+1)" : "住める家がなく、野営地へ"
        return "自宅の区画 #\(plot+1) は復旧待ち。"+whereTo
    }
}
