import Foundation

struct News:Codable {
    let number,tick,category:Int
    let title:String
}
struct Snapshot:Codable { let world:World; let count:Int }
struct Archive:Codable {
    var dynamics:Int?
    var agentRequests:[String]?
    var migration:Snapshot?
    var format=1, policy=Policy.shared.version
    var id=UUID(), revision=UUID(), generation=0, saved=Date()
    var region:Region?
    var origin:UInt64=81
    init(seed:UInt64=81,setting:Setting=Setting(),region:Region?=nil){ dynamics=setting.sparrowVersion == nil ? 3 : 4;origin=seed;self.region=region;world=World(seed:seed,setting:setting) }
    var world=World(), commands=[Event](), snapshots=[Snapshot]()
    var history=[News](), lastRead=0, serial=0
    var damaged=false
    mutating func record(_ type:Int,_ title:String){
        serial+=1
        history.append(News(number:serial,tick:world.tick,category:type,title:title))
        if history.count>200 { history.removeFirst() }
    }
    mutating func rename(_ name:String,_ id:Int?=nil){
        let e=Event(tick:world.tick,kind:9,p:.zero,name:name,branchID:id)
        commands.append(e);world.act(e)
    }
    @discardableResult
    mutating func inject(_ kind:Int,_ p:P,request:String?=nil,recipient:String?=nil,legacy:Bool=false)->P? {
        var e=Event(tick:world.tick,kind:kind,p:p,name:request,recipient:recipient)
        if kind==2 && !legacy {
            guard let place=world.bowlPosition(p,target:recipient) else {return nil}
            e.p=place;e.rim=true;e.cupReturn=true;e.name=request ?? "tap."+String(commands.count)
        }
        commands.append(e); world.act(e)
        if kind==3 { record(2,"解体が行われました") }
        detect()
        return e.p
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
    mutating func forward(){
        let era=world.era, pop=world.population, dry=world.water<5
        world.step()
        // Upgrade only on a live tick after any pending legacy job. Log the
        // boundary so historical playback keeps the former routes and RNG.
        if world.setting.streetVersion==nil && world.council?.complete != false {
            upgradeStreets()
        }
        if let c=world.council,c.at==world.tick,c.complete {record(8,c.meeting.item+"の相談　"+c.description)}
        if world.tick%1200==0 {for b in world.ecology.lineages where b.born==world.tick {record(7,"架空種「"+b.name+"」が"+b.region+"で分岐")}}
        if world.tick%50==0 {for event in world.lineage?.news ?? [] {record(event.kind,event.title)}}
        for h in world.hazards where h.tick==world.tick { record(2,["地震","津波","火山噴火"][h.kind-6]+" が発生") }
        if era != world.era { record(1,"「"+eras[world.era]+"」の時代へ") }
        if pop<world.population && world.population%5==0 { record(0,"人口が\(world.population)人に達しました") }
        if !dry && world.water<5 { record(3,"深刻な水不足です") }
        if world.effects.contains(where:{$0.kind==4 && $0.tick+19==world.tick}) { record(2,"隕石が落下しました") }
        detect()
        if world.tick%600==0 {
            snapshots.append(Snapshot(world:world,count:commands.count))
            if snapshots.count>60 { snapshots.removeFirst() }
        }
    }
    mutating func drain(_ enabled:Set<Int>)->[News] {
        defer {lastRead=serial}
        return history.filter{$0.number>lastRead && enabled.contains($0.category)}
    }
    func past(_ target:Int)->Playback {
        if let migration,target<migration.world.tick {
            // Older simulators had different random draws and movement. Retain
            // recorded states without re-running those ticks in a newer model.
            let snap=snapshots.last(where:{$0.world.tick<=target}) ?? snapshots.first ?? migration
            return Playback(world:snap.world,index:snap.count)
        }
        let point=snapshots.last(where:{$0.world.tick<=target && $0.world.tick >= (migration?.world.tick ?? 0)}) ?? migration
        var initial=world.setting
        if point==nil && commands.contains(where:{$0.kind==12}) {initial.sparrowVersion=nil}
        if point==nil && commands.contains(where:{$0.kind==11}) {initial.streetVersion=nil}
        var player=Playback(world:point?.world ?? World(seed:origin,setting:initial),index:point?.count ?? 0)
        player.seek(target,commands)
        return player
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
enum StoreError:Error { case conflict,version }
struct Store {
    let url:URL
    func load() throws ->Archive {
        var a=try PropertyListDecoder().decode(Archive.self,from:Data(contentsOf:url))
        guard a.format==1 && a.policy==Policy.shared.version && (a.dynamics ?? 1)<=6 else { throw StoreError.version }
        if (a.dynamics ?? 1)<3 {
            if a.world.lineage==nil {a.world.familyLife()}
            a.migration=Snapshot(world:a.world,count:a.commands.count)
            a.dynamics=3
        }
        return a
    }
    func save(_ a:inout Archive) throws {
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
        }
        var result=a
        result.generation+=1; result.revision=UUID(); result.saved=Date()
        try PropertyListEncoder().encode(result).write(to:url,options:.atomic)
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
