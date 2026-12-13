import Foundation

struct News:Codable {
    let number,tick,category:Int
    let title:String
}
struct Snapshot:Codable { let world:World; let count:Int }
struct Archive:Codable {
    var format=1, policy=Policy.shared.version
    var id=UUID(), revision=UUID(), generation=0, saved=Date()
    var region:Region?
    var origin:UInt64=81
    init(seed:UInt64=81,setting:Setting=Setting(),region:Region?=nil){ origin=seed;self.region=region;world=World(seed:seed,setting:setting) }
    var world=World(), commands=[Event](), snapshots=[Snapshot]()
    var history=[News](), lastRead=0, serial=0
    var damaged=false
    mutating func record(_ type:Int,_ title:String){
        serial+=1
        history.append(News(number:serial,tick:world.tick,category:type,title:title))
        if history.count>200 { history.removeFirst() }
    }
    mutating func rename(_ name:String){
        let e=Event(tick:world.tick,kind:9,p:.zero,name:name)
        commands.append(e);world.act(e)
    }
    mutating func inject(_ kind:Int,_ p:P) {
        let e=Event(tick:world.tick,kind:kind,p:p)
        commands.append(e); world.act(e)
        if kind==3 { record(2,"解体が行われました") }
        detect()
    }
    mutating func detect(){
        if !damaged && world.lots.contains(where:{$0.damage>0}) { damaged=true }
        if damaged && !world.lots.contains(where:{$0.damage>0 || $0.work>0}) {
            damaged=false; record(4,"復興が完了しました")
        }
    }
    mutating func forward(){
        let era=world.era, pop=world.population, dry=world.water<5
        world.step()
        if let c=world.council,c.at==world.tick,c.complete {record(8,c.meeting.item+"の相談　"+c.description)}
        if let b=world.ecology.divergence?.branch,b.born==world.tick {record(7,"架空種「"+b.name+"」が西岸で分岐")}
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
        let point=snapshots.last(where:{$0.world.tick<=target})
        var player=Playback(world:point?.world ?? World(seed:origin,setting:world.setting),index:point?.count ?? 0)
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
        let a=try PropertyListDecoder().decode(Archive.self,from:Data(contentsOf:url))
        guard a.format==1 && a.policy==Policy.shared.version else { throw StoreError.version }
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
