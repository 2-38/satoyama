import Foundation

struct News:Codable {
    let number,tick,category:Int
    let title:String
    var day:Int?
}
struct Snapshot:Codable { let world:World; let count:Int }
struct Archive:Codable {
    static let disasterFormat = 2
    static let meteorFormat = 3
    static let sculptFormat = 4
    static func supportsFormat(_ format: Int) -> Bool { (1...sculptFormat).contains(format) }

    static func requiredFormat(for disaster: DisasterKind) -> Int {
        disaster.leavesCrater ? meteorFormat : disasterFormat
    }

    var lastWall:Int?
    var dynamics:Int?
    // Several world ticks can share one family timestamp. Record who had
    // already left when lives started, once per archive rather than per cache.
    var lifePriorInactive:[Int]?
    // Two departures can have the same family timestamp on either
    // side of the v13 switch. Keep the exact historical boundary.
    var socialPriorInactive:[Int]?
    var agentRequests:[String]?
    var migration:Snapshot?
    var format=1, policy=Policy.shared.version
    var id=UUID(), revision=UUID(), generation=0, saved=Date()
    var region:Region?
    var origin:UInt64=81
    init(seed:UInt64=81,setting:Setting=Setting(),region:Region?=nil){ dynamics=setting.origin != nil ? 7:setting.sparrowVersion == nil ? 3 : 4;origin=seed;self.region=region;world=World(seed:seed,setting:setting) }
    var world=World(), commands=[Event](), snapshots=[Snapshot]()
    var history=[News](), lastRead=0, serial=0
    var damaged=false
    mutating func record(_ type:Int,_ title:String){
        serial+=1
        history.append(News(number:serial,tick:world.tick,category:type,title:title,day:world.season == nil ? nil:world.day))
        if history.count>200 { history.removeFirst() }
    }
    @discardableResult
    mutating func rename(_ name:String,_ id:Int?=nil)->Bool {
        guard canRecordUserAction() else { return false }
        let e=Event(tick:world.tick,kind:9,p:.zero,name:name,branchID:id)
        commands.append(e);world.act(e)
        return true
    }
    @discardableResult
    mutating func triggerDisaster(_ kind: DisasterKind, at p: P) -> Bool {
        inject(kind.rawValue, p) != nil
    }

    static let perTickActionLimit = 128
    /// Reserves one slot per tick for `setInterval` so calendar advancement / resume never fails.
    static let perTickUserActionLimit = perTickActionLimit - 1

    private static func isUpgradeEventKind(_ kind: Int) -> Bool {
        kind == 11 || kind == 12 || (14...20).contains(kind)
    }

    /// Counts non-upgrade commands recorded at `world.tick` (matching `VillageTransfer.checkActions`).
    func actionsAtCurrentTick() -> Int {
        var count = 0
        for event in commands.reversed() {
            if event.tick != world.tick { break }
            if !Self.isUpgradeEventKind(event.kind) { count += 1 }
        }
        return count
    }

    func canRecordActions(_ count: Int) -> Bool {
        guard count >= 0 else { return false }
        return actionsAtCurrentTick() + count <= Self.perTickUserActionLimit
    }

    func canRecordUserAction() -> Bool {
        canRecordActions(1)
    }

    @discardableResult
    mutating func sculptTerrain(_ op: SculptOp) -> Bool {
        let clamped = op.clamped
        guard clamped.valid else { return false }
        let e = Event(tick: world.tick, kind: World.sculptEventKind, p: clamped.to, sculpt: clamped)
        return applyRecordedAction(e)
    }

    @discardableResult
    mutating func inject(_ kind:Int,_ p:P,request:String?=nil,recipient:String?=nil,legacy:Bool=false)->P? {
        guard canRecordUserAction() else {return nil}
        var e=Event(tick:world.tick,kind:kind,p:p,name:request,recipient:recipient)
        if kind==2 && !legacy {
            guard let place=world.bowlPosition(p,target:recipient) else {return nil}
            e.p=place;e.rim=true;e.cupReturn=true;e.name=request ?? "tap."+String(commands.count)
        }
        return applyRecordedAction(e) ? e.p : nil
    }

    @discardableResult
    mutating func applyRecordedAction(_ e: Event, enforceLimit: Bool = true) -> Bool {
        if enforceLimit && !Self.isUpgradeEventKind(e.kind) {
            let cap = e.kind == 13 ? Self.perTickActionLimit : Self.perTickUserActionLimit
            guard actionsAtCurrentTick() < cap else { return false }
        }
        if e.kind == World.sculptEventKind {
            guard e.tick == world.tick,
                  let op = e.sculpt, op.valid,
                  e.name == nil, e.agreement == nil, e.branchID == nil,
                  e.recipient == nil, e.rim == nil, e.cupReturn == nil, e.span == nil else { return false }
            format = max(format, Self.sculptFormat)
            commands.append(e)
            world.act(e)
            detect()
            return true
        }
        let disaster = DisasterKind(rawValue: e.kind)
        if let disaster {
            guard e.tick == world.tick, disaster.valid(e, coastal: world.setting.coastline) else { return false }
            format = max(format, Self.requiredFormat(for: disaster))
        }
        commands.append(e)
        world.act(e)
        if e.kind == 3 { record(2, "解体が行われました") }
        if let disaster, !disaster.isMeteor { record(2, disaster.newsTitle) }
        detect()
        return true
    }
    mutating func detect(){
        if !damaged && world.lots.contains(where:{$0.damage>0}) { damaged=true }
        if damaged && !world.lots.contains(where:{$0.damage>0 || $0.work>0}) {
            damaged=false; record(4,"復興が完了しました")
        }
    }
    mutating func upgradeSparrows() {
        guard world.setting.sparrowVersion == nil else { return }
        dynamics=max(dynamics ?? 1,4)
        let e = Event(tick: world.tick, kind: 12, p: .zero)
        commands.append(e)
        world.act(e)
    }
    mutating func upgradeStreets(){
        guard world.setting.streetVersion==nil else {return}
        let e=Event(tick:world.tick,kind:11,p:.zero)
        commands.append(e);world.act(e)
    }
    mutating func startHouseholds(){
        guard world.season != nil,world.season?.households==nil else {return}
        let e=Event(tick:world.tick,kind:14,p:.zero)
        commands.append(e);world.act(e);dynamics=max(dynamics ?? 7,8)
    }
    mutating func startHydrology(){
        guard world.season != nil,world.season?.hydrology==nil else {return}
        let e=Event(tick:world.tick,kind:15,p:.zero)
        commands.append(e);world.act(e);dynamics=9
    }
    mutating func startWaterworks(){
        guard world.season != nil,world.season?.waterworks==nil else {return}
        let e=Event(tick:world.tick,kind:16,p:.zero)
        commands.append(e);world.act(e);dynamics=10
    }
    mutating func startSparrowNesting(){
        guard (world.setting.sparrowVersion ?? 0)<2 else {return}
        let e=Event(tick:world.tick,kind:17,p:.zero)
        commands.append(e);world.act(e)
    }
    mutating func startHousing(){
        guard world.season != nil,world.season?.housingVersion==nil else {return}
        let e=Event(tick:world.tick,kind:18,p:.zero)
        commands.append(e);world.act(e);dynamics=11
    }
    mutating func startResidentLives(){
        guard dynamics==11,world.season?.housingVersion==1,world.lifeStart==nil else {return}
        lifePriorInactive=world.lineage?.members.compactMap{$0.alive ? nil:$0.id} ?? []
        let e=Event(tick:world.tick,kind:19,p:.zero)
        commands.append(e);world.act(e);dynamics=12
    }
    mutating func startSocialLife(){
        guard dynamics==12,world.lifeStart != nil,world.socialStart==nil else {return}
        socialPriorInactive=world.lineage?.members.compactMap{$0.alive ? nil:$0.id} ?? []
        let e=Event(tick:world.tick,kind:20,p:.zero)
        commands.append(e);world.act(e);dynamics=13
    }
    static let firstApartment="初めての集合住宅（三階建て）が完成しました"
    static let firstBuilding="初めてのビルが完成しました"
    var firstBuildingNews:News? {
        history.last{$0.category==1 && ($0.title==Self.firstApartment || $0.title==Self.firstBuilding)}
    }

    private mutating func recordHousingChanges(since before:[Lot]){
        for j in before.indices {
            let old=before[j],now=world.lots[j]
            if old.use == .home && now.use == .home {
                if old.renewal==nil,let job=now.renewal {
                    record(1,"区画 #\(j+1) で\(job.target.label)への建て替えが始まりました")
                } else if let job=old.renewal,now.renewal==nil,now.homeStyle==job.target {
                    // A legacy house can still have a seed-derived roof at completion.
                    var previous=world
                    previous.lots=before
                    let from=previous.homeStyle(at:j)
                    record(1,"区画 #\(j+1) で\(from.label)を\(job.target.label)に建て替えました")
                }
            }
            if old.key==0,now.work>0,now.plan == .flat || now.plan == .tower {
                let type=now.plan == .flat ? "三階建ての集合住宅":"\(now.plan.floors(at:j))階建ての集合住宅"
                record(1,"区画 #\(j+1) で\(type)に着工（人口\(world.population)人・定員\(world.housing)人）")
            }
            if old.work>0,old.plan == .tower || old.plan == .flat,now.use==old.plan,
               world.season?.highRise != world.season?.days {
                record(1,"区画 #\(j+1) に\(now.use.floors(at:j))階建ての集合住宅が完成しました")
            }
        }
    }
    mutating func forward(){
        let era=world.era, pop=world.population, dry=world.water<5
        let chronicle=world.socialStart != nil
        let former=world.season
        // Construction is scheduled only when advancing to a new day.
        // A legacy world's first live step still belongs to its old rules.
        let formerLots:[Lot]?=former.flatMap { clock in
            guard clock.housingVersion==1,(clock.elapsed+clock.span)/Season.day != clock.days else {return nil}
            return world.lots
        }
        let adopted=world.kennel?.adoptions ?? 0
        let litters=world.kennel?.births ?? 0
        world.step()
        // Upgrades are recorded after the first live step. Playback runs only
        // the recorded events, so the old timeline stays intact.
        if let s=world.season,s.households==nil {startHouseholds()}
        if let s=world.season,s.hydrology==nil {startHydrology()}
        if let s=world.season,s.waterworks==nil {startWaterworks()}
        if world.season != nil,(world.setting.sparrowVersion ?? 0)<2 {startSparrowNesting()}
        if let s=world.season,s.housingVersion==nil {startHousing()}
        if world.season != nil,world.lifeStart==nil {startResidentLives()}
        if world.season != nil,world.socialStart==nil {startSocialLife()}
        if world.season?.households != nil {
            if (world.kennel?.adoptions ?? 0)>adopted {
                let kind=world.kennel?.lastKind==1 ? "犬":"猫"
                let resident=world.kennel?.host.flatMap {i in world.lineage?.members.first{$0.id==i}?.name}
                record(0,(resident ?? "住民")+"が"+kind+"を迎えました")
            }
            if (world.kennel?.births ?? 0)>litters {
                let types=Set(world.people.filter{$0.pet?.born==world.petTime}.map{$0.species})
                let group=types.count>1 ? "犬と猫":types.contains(1) ? "犬":"猫"
                record(0,group+"に子どもが生まれました")
            }
        }
        // Upgrade only on a live tick after any pending legacy job. Log the
        // boundary so historical playback keeps the former routes and RNG.
        if world.setting.streetVersion==nil && world.council?.complete != false {
            upgradeStreets()
        }
        if let c=world.council,c.at==world.tick,c.complete {record(8,c.meeting.item+"の相談　"+c.description)}
        if (world.season?.changedPulse ?? true) && world.wildTime%1200==0 {for b in world.ecology.lineages where b.born==world.wildTime {record(7,"架空種「"+b.name+"」が"+b.region+"で分岐")}}
        if let current=world.season,let before=former {
            // Only changes seen after the v13 boundary are news. Inherited
            // worlds never acquire fictitious entries for a past century.
            if chronicle,(before.days != current.days || era != world.era),
               let now=world.horizons.chapter,
               Horizons(days:before.days,era:era).chapter != now {
                record(1,now.announcement)
            }
            if before.camp==nil,current.camp != nil {record(0,"初めて人が訪れ、野営を始めました")}
            if before.settled==nil,current.settled != nil {record(1,"最初の家が建ちました")}
            if before.highRise==nil,current.highRise != nil {
                let flat=before.housingVersion==1 && world.lots.contains{$0.use == .flat}
                record(1,flat ? Self.firstApartment:Self.firstBuilding)
            }
            if current.companionWave>before.companionWave {record(0,current.companionWave==1 ? "集落に猫が来ました":"集落に犬が来ました")}
            if current.family/50 != before.family/50 || pop != world.population {
                for event in world.lineage?.news ?? [] {record(event.kind,event.title)}
            }
        } else if world.tick%50==0 {for event in world.lineage?.news ?? [] {record(event.kind,event.title)}}
        for h in world.hazards where h.tick==world.tick { record(2,["地震","津波","火山噴火"][h.kind-6]+" が発生") }
        if era != world.era { record(1,"「"+eras[world.era]+"」の時代へ") }
        if pop<world.population && world.population%5==0 { record(0,"人口が\(world.population)人に達しました") }
        if !dry && world.water<5 { record(3,"深刻な水不足です") }
        if world.effects.contains(where:{$0.kind==4 && $0.tick+19==world.tick}) { record(2,"隕石が落下しました") }
        for e in world.effects where world.tick - e.tick == DisasterKind.meteorImpactTick {
            if let kind = DisasterKind(rawValue: e.kind), kind.isMeteor { record(2, kind.newsTitle) }
        }
        if let formerLots {recordHousingChanges(since:formerLots)}
        detect()
        if world.tick%600==0 {
            snapshots.append(Snapshot(world:world,count:commands.count))
            if snapshots.count>60 {
                if world.season==nil {snapshots.removeFirst()}
                else {thinSnapshots(to:60)}
            }
        }
    }
    // Keep both ends of a long year and distribute checkpoints through
    // the intervening history. They are caches, never the source of events.
    mutating func thinSnapshots(to limit:Int) {
        while snapshots.count>max(2,limit) {
            var victim=1
            var shortest=Int.max
            for i in 1..<(snapshots.count-1) {
                let gap=snapshots[i+1].world.tick-snapshots[i-1].world.tick
                if gap<shortest {shortest=gap;victim=i}
            }
            snapshots.remove(at:victim)
        }
    }
    // A snapshot includes the genealogy of the reserve. Limit how many
    // copies of those records are kept. A personal memory can be decades
    // old: retaining only the two ends made even recent visits replay
    // nearly the entire village. Keep the same ceiling and the legacy
    // storage policy for worlds without a personal timeline.
    static func replayPointLimit(records:Int, lives:Bool)->Int {
        let budget=lives ? 80_000:8_000
        return max(2,min(18,budget/max(1,records)))
    }
    func forStorage()->Archive {
        guard world.season != nil else {return self}
        var disk=self
        let records=world.ecology.stock?.family.count ?? 0
        disk.thinSnapshots(to:Self.replayPointLimit(records:records,lives:world.lifeStart != nil))
        return disk
    }

    mutating func drain(_ enabled:Set<Int>)->[News] {
        defer {lastRead=serial}
        return history.filter{$0.number>lastRead && enabled.contains($0.category)}
    }
    func past(_ target:Int)->Playback {
        var player=beginReplay(target)
        if target >= (migration?.world.tick ?? 0) {player.seek(target,commands)}
        return player
    }
    func beginReplay(_ target:Int)->Playback {
        if let migration,target<migration.world.tick {
            // Older simulators had different random draws and movement. Retain
            // recorded states without re-running those ticks in a newer model.
            let snap=snapshots.last(where:{$0.world.tick<=target}) ?? snapshots.first ?? migration
            return Playback(world:snap.world,index:snap.count)
        }
        let point=snapshots.last(where:{$0.world.tick<=target && $0.world.tick >= (migration?.world.tick ?? 0)}) ?? migration
        var initial=world.setting
        if point==nil && commands.contains(where:{$0.kind==12}) {initial.sparrowVersion=nil}
        else if point==nil && (initial.sparrowVersion ?? 0)>=2 {initial.sparrowVersion=1}
        if point==nil && commands.contains(where:{$0.kind==11}) {initial.streetVersion=nil}
        return Playback(world:point?.world ?? World(seed:origin,setting:initial),index:point?.count ?? 0)
    }
}
struct Playback {
    var world:World
    var index:Int
    mutating func seek(_ tick:Int,_ commands:[Event]){
        while true {
            while index<commands.count && commands[index].tick<=world.tick {
                world.act(commands[index]); index+=1
            }
            if world.tick>=tick { break }
            world.step()
        }
    }
}
// A seek can step a whole village, including nested housing and family
// decisions. Unoptimised builds can exhaust the small stack of a GCD
// worker. Give both timeline seeks and movie exports the main stack budget.
enum ReplayWorker {
    static func run(_ name:String, quality:QualityOfService, _ work:@escaping @Sendable ()->Void) {
        let thread=Thread {autoreleasepool(invoking:work)}
        thread.name="run.kan.satoyama."+name
        thread.qualityOfService=quality
        thread.stackSize=8*1024*1024
        thread.start()
    }
}

// Compute long jumps without blocking drawing, and stop promptly while
// the timeline is dragged. A stale result is never applied to another slot.
final class ReplayJump:@unchecked Sendable {
    private let gate=DispatchGroup()
    private let lock=NSLock()
    private var stopped=false
    private var percent=0
    // Measure only the actual ticks between the selected snapshot and the
    // requested memory. A long-lived village can have years between caches.
    var progressPercent:Int {
        lock.lock();defer {lock.unlock()}
        return percent
    }
    private var answer:Playback?
    let id:UUID
    let target:Int
    let date:String
    let conversation:Bool
    init(_ a:Archive,_ time:Int,conversation:Bool=false) {
        id=a.id
        self.conversation=conversation
        target=max(a.migration?.world.tick ?? 0,min(time,a.world.tick))
        date=SeasonTimeline(a.world,a.commands)?.stamp(target) ?? ""
        gate.enter()
        ReplayWorker.run("replay",quality:.userInitiated) {[self] in
            defer {gate.leave()}
            var player=a.beginReplay(target)
            let start=player.world.tick
            let span=Double(max(1,target-start))
            repeat {
                lock.lock()
                if stopped {lock.unlock();return}
                percent=min(99,Int(100*Double(player.world.tick-start)/span))
                lock.unlock()
                player.seek(min(player.world.tick+180,target),a.commands)
            } while player.world.tick<target
            lock.lock()
            if !stopped {answer=player;percent=100}
            lock.unlock()
        }
    }
    func cancel() {lock.lock();stopped=true;lock.unlock()}
    func result(in slot:UUID,wait:Bool=false)->Playback? {
        guard slot==id,gate.wait(timeout:wait ? .distantFuture:.now()) == .success else {return nil}
        lock.lock();defer {lock.unlock()}
        return stopped ? nil:answer
    }
}

enum StoreError:Error { case conflict,version }
struct Store {
    let url:URL
    func load() throws ->Archive {
        var a=try PropertyListDecoder().decode(Archive.self,from:Data(contentsOf:url))
        guard a.policy==Policy.shared.version, a.validClock else { throw StoreError.version }
        if (a.dynamics ?? 1)<3 {
            if a.world.lineage==nil {a.world.familyLife()}
            a.migration=Snapshot(world:a.world,count:a.commands.count)
            a.dynamics=3
        }
        return a
    }
    // A one-way simulation upgrade keeps the previous disk bytes. Never
    // list these copies as playable slots or overwrite an earlier backup.
    func earlierWorld(_ prior:Archive)->URL {
        url.deletingLastPathComponent().appendingPathComponent("Versions",isDirectory:true)
            .appendingPathComponent(prior.id.uuidString+"-"+prior.revision.uuidString+".plist")
    }
    private func preserve(_ prior:Archive)throws {
        let fm=FileManager.default
        let target=earlierWorld(prior)
        try fm.createDirectory(at:target.deletingLastPathComponent(),withIntermediateDirectories:true)
        if !fm.fileExists(atPath:target.path) {
            let temp=target.deletingLastPathComponent().appendingPathComponent(UUID().uuidString+".copy")
            try fm.copyItem(at:url,to:temp)
            defer{try? fm.removeItem(at:temp)}
            guard fm.contentsEqual(atPath:url.path,andPath:temp.path) else {throw StoreError.conflict}
            try fm.moveItem(at:temp,to:target)
        }
        guard fm.contentsEqual(atPath:url.path,andPath:target.path) else {throw StoreError.conflict}
    }
    func save(_ a:inout Archive) throws {
        guard a.validClock else { throw StoreError.version }
        let fm=FileManager.default
        try fm.createDirectory(at:url.deletingLastPathComponent(),withIntermediateDirectories:true)
        let lock=url.appendingPathExtension("lock")
        let fd=open(lock.path,O_CREAT|O_RDWR,0o600)
        guard fd>=0 else { throw StoreError.conflict }
        defer { close(fd) }
        guard flock(fd,LOCK_EX)==0 else { throw StoreError.conflict }
        if fm.fileExists(atPath:url.path) {
            let prior=try load()
            guard prior.id==a.id && prior.generation==a.generation && prior.revision==a.revision else { throw StoreError.conflict }
            guard prior.format <= a.format else { throw StoreError.version }
            // A valid in-memory archive can still belong to the wrong side
            // of the saved boundary. Never backdate the upgrade or rewind it.
            let old=prior.dynamics ?? 1, new=a.dynamics ?? 1
            if old>=12,prior.lifePriorInactive != a.lifePriorInactive {throw StoreError.version}
            if old>=13,prior.socialPriorInactive != a.socialPriorInactive {throw StoreError.version}
            for (version,kind) in [(11,18),(12,19),(13,20)] {
                if old>=version {
                    guard new>=version,let i=prior.commands.firstIndex(where:{$0.kind==kind}),
                          a.commands.indices.contains(i),a.commands[i].kind==kind,
                          a.commands[i].tick==prior.commands[i].tick else {throw StoreError.version}
                } else if new>=version {
                    guard prior.world.season != nil,
                          let start=a.commands.dropFirst(prior.commands.count).first(where:{$0.kind==kind}),
                          start.tick-1==prior.world.tick else {throw StoreError.version}
                }
            }
            if prior.format < a.format || ((7...12).contains(old) && new > old) {try preserve(prior)}
        }
        var result=a
        result.generation+=1; result.revision=UUID(); result.saved=Date()
        try PropertyListEncoder().encode(result.forStorage()).write(to:url,options:.atomic)
        a=result
    }
}

// The on-disk commit runs off the drawing thread. Only the durable head is
// copied back. All ticks and commands since submission remain in live memory.
final class Checkpoint:@unchecked Sendable {
    private let gate=DispatchGroup()
    private var saved:Archive?
    let worldID:UUID
    let base:UUID
    init(_ archive:Archive,_ store:Store) {
        worldID=archive.id;base=archive.revision
        gate.enter()
        DispatchQueue.global(qos:.utility).async { [self] in
            defer {gate.leave()}
            var copy=archive
            do {try store.save(&copy);saved=copy} catch {saved=nil}
        }
    }
    func finish(_ archive:inout Archive,_ wait:Bool)throws->Bool {
        if gate.wait(timeout:wait ? .distantFuture:.now()) != .success {return false}
        guard let saved,archive.id==worldID,archive.revision==base else {throw StoreError.conflict}
        archive.revision=saved.revision;archive.generation=saved.generation;archive.saved=saved.saved
        return true
    }
}

extension Archive {
    static func natural(seed:UInt64,setting:Setting=Setting(),region:Region?=nil,
                        at date:Date=Date(),zone:TimeZone = .current) -> Archive {
        var fresh=setting
        fresh.origin=CivilOrigin(date,zone)
        fresh.sparrowVersion=1
        fresh.streetVersion=2
        var archive=Archive(seed:seed,setting:fresh,region:region)
        archive.lastWall=CivilOrigin.instant(date)
        archive.startHouseholds()
        archive.startHydrology()
        archive.startWaterworks()
        archive.startSparrowNesting()
        archive.startHousing()
        archive.startResidentLives()
        archive.startSocialLife()
        archive.record(1,"川と森に野生の生き物が暮らしています")
        return archive
    }
    // Structural integrity check for v10 waterworks boundaries, ledger, and physical reservoirs.
    // Rejects missing/duplicate Event.kind==16, missing waterLedger, or non-finite/negative pond/cistern.
    var validWaterworksState:Bool {
        let kind16=commands.filter{$0.kind==16}
        guard let time=world.season else {
            return kind16.isEmpty && world.waterLedger==nil && world.reservoir.pond==nil && world.reservoir.cistern==nil
        }
        if hasWaterworksVersion {
            guard time.waterworks==1,
                  kind16.count==1,
                  kind16[0].tick>=0,kind16[0].tick<=world.tick,
                  let pond=world.reservoir.pond,pond.isFinite,pond>=0,
                  let cistern=world.reservoir.cistern,cistern.isFinite,cistern>=0,
                  cistern<=Double(world.water)/Waterworks.villagePerBasin+0.05,
                  let ledger=world.waterLedger,ledger.isValid(worldDay:world.day) else {
                return false
            }
            return true
        }
        // Pre-v10 (dynamics 7, 8, 9) must not carry v10 boundary events or v10 state.
        return time.waterworks==nil && kind16.isEmpty && world.waterLedger==nil
            && world.reservoir.pond==nil && world.reservoir.cistern==nil
    }
    var validSparrowNestingState:Bool {
        guard world.season != nil else {return true}
        let kind17=commands.enumerated().filter{$0.element.kind==17}
        if !hasWaterworksVersion {
            return kind17.isEmpty && (world.setting.sparrowVersion ?? 0)<2 && world.ecology.nesting==nil
        }
        let kind16=commands.enumerated().filter{$0.element.kind==16}
        guard world.setting.sparrowVersion==2,
              kind16.count==1,kind17.count==1,
              kind16[0].offset<kind17[0].offset,
              kind16[0].element.tick==kind17[0].element.tick,
              kind17[0].element.tick>=0,kind17[0].element.tick<=world.tick,
              let nesting=world.ecology.nesting,
              nesting.serial>=0,
              nesting.nests.count<=world.lots.count else {
            return false
        }
        var seenNestIDs=Set<Int>()
        var seenNestLots=Set<Int>()
        for nest in nesting.nests {
            guard nest.id>0,nest.id<=nesting.serial,
                  seenNestIDs.insert(nest.id).inserted,
                  world.lots.indices.contains(nest.lot),
                  seenNestLots.insert(nest.lot).inserted,
                  nest.mother>0,nest.father>0,nest.mother != nest.father,
                  nest.progress.isFinite,nest.progress>=0,nest.progress<=1.01,
                  (0...8).contains(nest.eggs),
                  (nest.fledgedTotal ?? 0)>=0,
                  nest.startedAt>=0,nest.stageAt>=nest.startedAt,
                  (nest.hatchedAt.map{$0>=nest.startedAt} ?? true),
                  (nest.fledgedAt.map{$0>=nest.startedAt} ?? true),
                  nest.chicks.count<=8,nest.fledgedChicks.count<=8,
                  nest.deliveries>=0,nest.feedings>=0,
                  nest.motherTarget.x.isFinite,nest.motherTarget.y.isFinite,
                  nest.fatherTarget.x.isFinite,nest.fatherTarget.y.isFinite,
                  nest.motherTimer>=0,nest.fatherTimer>=0,
                  nest.sitParent>=0,nest.sitTimer>=0,nest.abandonmentTicks>=0,
                  (nest.feedingChick.map{$0>0} ?? true) else {
                return false
            }
        }
        for a in world.ecology.animals {
            if let role=a.nestRole {
                guard (0...9).contains(role) else {return false}
                // Emergency fledging on house demolition/collapse legitimately has nestID == nil.
                if role != 0 && role != SparrowNestRole.fledging.rawValue && a.nestID==nil {return false}
            }
        }
        return true
    }
    private var hasWaterworksVersion:Bool {(10...13).contains(dynamics ?? 1)}
    // A person who died before the switch cannot acquire memories retroactively.
    // A person who died afterwards keeps them, even at the same family timestamp.
    private func validLifeRoster(_ w:World,since elapsed:Int,social:Bool=false)->Bool {
        guard let start=social ? w.socialStart:w.lifeStart,
              let inactive=social ? socialPriorInactive:lifePriorInactive,
              let now=w.season?.elapsed,(elapsed...Season.year*10_000).contains(now) else {return false}
        let family=elapsed*yearTicks/Season.year
        var next=0
        for member in w.lineage?.members ?? [] {
            let prior=next<inactive.count && inactive[next]==member.id
            let absent=social ? member.life?.continuity==nil:member.life==nil
            guard prior==absent,member.died==nil || member.departed==nil else {return false}
            if let end=member.died ?? member.departed {
                guard end>=0,end<=w.familyTime else {return false}
                if prior {
                    guard end<=family else {return false}
                    next+=1
                } else if end<family || w.tick==start {return false}
            } else if prior {return false}
        }
        return next==inactive.count
    }
    // A fresh world gets all three boundaries. Already recorded boundaries
    // keep their exact positions, even if several commands share a tick.
    // Check each cached world against the prefix it claims to have applied.
    private var validUpgradeHistory:Bool {
        let hasLives=dynamics==12 || dynamics==13
        guard world.validHousingState,world.validResidentLives,
              (lifePriorInactive != nil)==hasLives,
              (socialPriorInactive != nil)==(dynamics==13) else {return false}
        let boundary=commands.firstIndex{$0.kind==18}
        let lives=commands.firstIndex{$0.kind==19}
        let social=commands.firstIndex{$0.kind==20}
        guard (social != nil)==(dynamics==13),world.socialStart==social.map({commands[$0].tick}) else {return false}
        guard dynamics==11 || hasLives else {
            func legacy(_ w:World)->Bool {
                w.season?.housingVersion==nil && w.validHousingState && w.lifeStart==nil && w.socialStart==nil && w.validResidentLives
            }
            return boundary==nil && world.season?.housingVersion==nil && lives==nil && world.lifeStart==nil
                && snapshots.allSatisfy{legacy($0.world)}
                && (migration.map{legacy($0.world)} ?? true)
        }
        guard world.season?.housingVersion==1,let boundary,migration==nil,
              (lives != nil)==hasLives,world.lifeStart==lives.map({commands[$0].tick}) else {return false}
        if let social {
            guard let lives,social>lives,
                  social==lives+1 || commands[social-1].tick<commands[social].tick else {return false}
        }
        var next=14, tick=0
        for event in commands {
            guard event.tick>=tick,event.tick<=world.tick else {return false}
            tick=event.tick
            if (14...20).contains(event.kind) {
                guard event.kind==next else {return false}
                next+=1
            }
            if (18...20).contains(event.kind) {
                guard event.p == .zero,event.name==nil,event.agreement==nil,event.branchID==nil,
                      event.recipient==nil,event.rim==nil,event.cupReturn==nil,event.span==nil else {return false}
            }
        }
        var startElapsed=0,socialElapsed=0
        if let lives {
            guard lives>boundary,lives==boundary+1 || commands[lives-1].tick<commands[lives].tick,
                  commands[lives].tick<=Season.year*10_000,let timeline=SeasonTimeline(world,commands) else {return false}
            // The switch follows the legacy step. A change of speed at the
            // switch tick applies only to subsequent steps.
            startElapsed=timeline.elapsed(at:commands[lives].tick)
            guard startElapsed<=Season.year*10_000,validLifeRoster(world,since:startElapsed) else {return false}
            if let social {
                socialElapsed=timeline.elapsed(at:commands[social].tick)
                guard socialElapsed>=startElapsed,socialElapsed<=Season.year*10_000,
                      validLifeRoster(world,since:socialElapsed,social:true) else {return false}
            }
        }
        return snapshots.allSatisfy { point in
            guard (0...commands.count).contains(point.count),
                  point.count==0 || commands[point.count-1].tick<=point.world.tick,
                  point.count==commands.count || commands[point.count].tick>=point.world.tick else {return false}
            let active=point.world.tick>=commands[boundary].tick
            let remembers=lives.map{point.world.tick>=commands[$0].tick} ?? false
            let followsSocial=social.map{point.world.tick>=commands[$0].tick} ?? false
            return point.world.season != nil && point.world.validHousingState
                && point.world.tick>=0 && point.world.tick<=world.tick
                && (point.count>boundary)==active
                && point.world.season?.housingVersion==(active ? 1:nil)
                && (lives.map{point.count>$0} ?? false)==remembers
                && point.world.lifeStart==(remembers ? world.lifeStart:nil)
                && (social.map{point.count>$0} ?? false)==followsSocial
                && point.world.socialStart==(followsSocial ? world.socialStart:nil)
                && point.world.validResidentLives
                && (!remembers || validLifeRoster(point.world,since:startElapsed))
                && (!followsSocial || validLifeRoster(point.world,since:socialElapsed,social:true))
        }
    }
    private var validDisasterHistory: Bool {
        guard Self.supportsFormat(format) else { return false }
        let disasters = commands.enumerated().compactMap { offset, event -> (Int, Event, DisasterKind)? in
            guard let kind = DisasterKind(rawValue: event.kind) else { return nil }
            return (offset, event, kind)
        }
        let hasSculptCommand = commands.contains { $0.kind == World.sculptEventKind }
        let disasterRequired = disasters.reduce(1) { max($0, Self.requiredFormat(for: $1.2)) }
        let required = hasSculptCommand ? max(disasterRequired, Self.sculptFormat) : disasterRequired
        guard format == required else { return false }
        if hasSculptCommand {
            for event in commands where event.kind == World.sculptEventKind {
                guard let op = event.sculpt, op.valid, event.tick >= 0, event.tick <= world.tick else { return false }
            }
            guard world.terrainSculpt?.isValid == true else { return false }
        } else if world.terrainSculpt != nil {
            return false
        }
        func valid(_ e: Event, in world: World) -> Bool {
            guard let kind = DisasterKind(rawValue: e.kind) else { return true }
            return format >= Self.requiredFormat(for: kind) && e.tick >= 0 && e.tick <= world.tick
                && kind.valid(e, coastal: world.setting.coastline)
        }
        func validWorld(_ point: World, count: Int) -> Bool {
            guard point.effects.allSatisfy({ valid($0, in: point) }) else { return false }
            guard (0...commands.count).contains(count), (0...world.tick).contains(point.tick) else { return false }
            let hasSculptBefore = commands.prefix(count).contains { $0.kind == World.sculptEventKind }
            if hasSculptBefore {
                guard format >= Self.sculptFormat, point.terrainSculpt?.isValid == true else { return false }
            } else if point.terrainSculpt != nil {
                return false
            }
            if format < Self.meteorFormat { return point.impactCraters == nil }
            var expected: [ImpactCrater] = []
            var active: [Event] = []
            for (index, event, kind) in disasters where index < count && kind.leavesCrater {
                guard event.tick <= point.tick else { return false }
                let age = point.tick - event.tick
                if age >= DisasterKind.meteorImpactTick {
                    expected.append(ImpactCrater(center: event.p, kind: kind,
                                                 impactTick: event.tick + DisasterKind.meteorImpactTick))
                }
                if age <= kind.lifetimeTicks { active.append(event) }
            }
            let recorded = point.effects.filter { DisasterKind(rawValue: $0.kind)?.leavesCrater == true }
            return point.impactCraters == (expected.isEmpty ? nil : expected)
                && recorded.count == active.count
                && zip(recorded, active).allSatisfy { $0.tick == $1.tick && $0.kind == $1.kind && $0.p == $1.p }
        }
        guard disasters.allSatisfy({ valid($0.1, in: world) }),
              validWorld(world, count: commands.count) else { return false }
        if let migration, !validWorld(migration.world, count: migration.count) { return false }
        return snapshots.allSatisfy { validWorld($0.world, count: $0.count) }
    }

    var validClock:Bool {
        guard validDisasterHistory,(dynamics ?? 1)<=13,validUpgradeHistory,world.validWagtails,
              migration?.world.validWagtails != false,
              snapshots.allSatisfy({$0.world.validWagtails}) else {return false}
        if world.setting.origin==nil {return world.season==nil && lastWall==nil && validWaterworksState}
        guard let time=world.season,let anchor=lastWall,let date=world.setting.origin else {return false}
        let compatible=(dynamics==7 && time.households==nil && time.hydrology==nil && time.waterworks==nil)
            || (dynamics==8 && time.households==1 && time.hydrology==nil && time.waterworks==nil)
            || (dynamics==9 && time.households==1 && time.hydrology==1 && time.waterworks==nil)
            || (hasWaterworksVersion && time.households==1 && time.hydrology==1 && time.waterworks==1)
        return compatible && validWaterworksState && validSparrowNestingState && (0...99_999_999_999).contains(anchor) &&
            (0...Season.year*10000).contains(time.elapsed) && (1...Season.pulse).contains(time.span)
            && (0..<12).contains(time.month) && (0..<Season.day).contains(date.time)
            && (-100_000...1_000_000).contains(date.midnight)
            && (time.camp.map{world.lots.indices.contains($0)} ?? true)
    }
    // The duration is part of the command stream. Player input at this tick
    // retains its order and remains replayable with no snapshots or wall time.
    @discardableResult
    mutating func setInterval(_ duration:Int)->Bool {
        guard let season=world.season,(1...Season.pulse).contains(duration) else {return false}
        if season.span == duration {return true}
        guard actionsAtCurrentTick() < Self.perTickActionLimit else {return false}
        let e=Event(tick:world.tick,kind:13,p:.zero,span:duration)
        commands.append(e)
        world.act(e)
        return true
    }
    @discardableResult
    mutating func advanceCalendar(_ tenths:Int,reset:Bool=true)->Int {
        guard tenths>0,world.season != nil else {return 0}
        var remaining=tenths
        var advanced=0
        while remaining>0 {
            let amount=world.spanForActions(min(remaining,Season.pulse))
            guard setInterval(amount) else {break}
            forward()
            remaining-=amount
            advanced+=amount
        }
        if reset {setInterval(1)}
        return advanced
    }
    // The cursor is advanced only by the elapsed time actually consumed.
    // Reading the list of worlds, watching a replay and saving a checkpoint
    // never advance the calendar. A backwards clock cannot add time twice.
    @discardableResult
    mutating func resume(at instant:Int,limit:Int=Season.year)->Int {
        guard let cursor=lastWall,world.season != nil,instant>cursor,limit>0 else {return 0}
        let amount=min(limit,instant-cursor)
        let actual=advanceCalendar(amount)
        lastWall=cursor+actual
        return actual
    }
}

// Reconcile wall time once per frame. An actual absence always runs at
// normal speed. A chosen multiplier applies only to time being watched.
struct LiveClock {
    enum Plan:Equatable {case paused, real(Int,Double), speed, catchUp(Int)}
    static func plan(_ now:Double, _ cursor:Int, _ rate:Int, paused:Bool, opened:Int?=nil) -> Plan {
        let whole=Int(floor(now))
        // A pause on the first frame can hold the new session. It cannot
        // erase the remainder of an absence that preceded the session.
        if let opened,opened>cursor {return .catchUp(min(30*Season.day,opened-cursor))}
        guard !paused else {return .paused}
        let gap=max(0,whole-cursor)
        if gap>15 {return .catchUp(min(30*Season.day,gap))}
        if rate==1 {return .real(gap,now-floor(now))}
        return .speed
    }
}

extension Archive {
    @discardableResult
    mutating func reopen(at date:Date=Date())->Int {
        // Keep the first annual construction window (including winter
        // delays and a leap day) in a single visit. Very old saves can keep
        // catching up in 30-day parts when the first frame becomes available.
        let delta=resume(at:CivilOrigin.instant(date),limit:2*Season.year)
        if delta>0 {lastRead=serial}
        return delta
    }
    // Summarise a return once. Keep individual milestones in the journal,
    // without delivering a burst of notifications on the next draw.
    func returnMessage(_ elapsed:Int) -> String {
        let days=elapsed/Season.day,hours=elapsed/Season.hour,minutes=elapsed/600
        let gap=days>0 ? "\(days)日":hours>0 ? "\(hours)時間": "\(minutes)分"
        if let current=world.season, minutes>0 {
            let previous=max(0,current.elapsed-elapsed)/Season.day
            // The journal is intentionally bounded. Its last news item
            // can be a birth even on a visit that saw the first tower.
            let headline:String
            if let day=current.highRise,day>previous {
                headline=firstBuildingNews?.title==Self.firstApartment ? Self.firstApartment:"最初のビルが完成しました"
            }
            else if let day=current.settled,day>previous {headline="最初の家が建ちました"}
            else if current.camp != nil && current.arrival>previous {headline="人が訪れ、野営を始めました"}
            else {
                let recent=history.last { e in (e.day ?? 0)>previous+1 && [0,1,4].contains(e.category) }
                headline=recent?.title ?? world.settlement
            }
            return "\(gap)ぶりの里山　"+headline+"　J でできごと"
        }
        if world.season==nil {return "前の集落から再開　別の世界を自然から始めるには ⇧⌘N"}
        return "前回の続き　"+world.settlement+"　"+world.clockLabel
    }
}

// An update never silently converts a previous city or writes its file.
// Commit a new slot first. The caller only then switches its preferences.
struct Opening {
    let store:Store
    var archive:Archive
    let keptCity:Bool
    let elapsed:Int
}
extension Store {
    func anotherWorld(_ current:Archive,seed:UInt64,at date:Date=Date())throws -> Opening {
        var settings=current.world.setting
        settings.sparrowVersion=1;settings.streetVersion=2
        var fresh=Archive.natural(seed:seed,setting:settings,region:current.region,at:date)
        let next=Store(url:url.deletingLastPathComponent().appendingPathComponent(fresh.id.uuidString+".plist"))
        try next.save(&fresh)
        return Opening(store:next,archive:fresh,keptCity:current.world.season==nil,elapsed:0)
    }
    func openWorld(seed:UInt64,offerNature:Bool,at date:Date=Date())throws -> Opening {
        if FileManager.default.fileExists(atPath:url.path) {
            var old=try load()
            if offerNature && old.world.season==nil {
                return try anotherWorld(old,seed:seed,at:date)
            }
            let elapsed=old.reopen(at:date)
            return Opening(store:self,archive:old,keptCity:false,elapsed:elapsed)
        }
        var fresh=Archive.natural(seed:seed,at:date)
        try save(&fresh)
        return Opening(store:self,archive:fresh,keptCity:false,elapsed:0)
    }
}
