import Foundation
import ScreenSaver

// A render snapshot. No names, dialogue, action IDs, genealogy, model state,
// coordinates on the globe, file references or user-entered strings.
struct Scenery:Codable {
    static let suite="run.kan.satoyama.scenery",key="view.v1"
    struct Figure:Codable {
        var position:P
        var species:Int
        var heading,gait:Float
        var female:Bool
        var born:Int
        var shape:Inheritance?
        var cup:BowlVisit?
        init(_ a:Person,_ w:World){
            position=a.p;species=a.species;heading=a.heading;gait=a.gait
            let r=w.resident(a)
            female=r?.female ?? a.pet?.female ?? false
            born=r?.born ?? a.pet?.born ?? -20000
            shape=r?.inherited ?? a.pet?.genes
            cup=a.atCup;cup?.key=""
        }
    }
    let seed:UInt64
    let time,era,terrain:Int
    let rain,coast,mountain:Bool
    let uses:[Use]
    let residents:[P]
    // Optional fields keep the original manual exports readable.
    var moment:Int?,plots:[Lot]?,figures:[Figure]?,wild:[Critter]?
    var districts:[District]?,hazards:[Hazard]?,ferry:Ferry?,weather:Atmosphere?
    var gifts:[Event]?,effects:[Event]?,heights:Data?,setting:Setting?
    init(_ w:World,_ region:Region?=nil){
        seed=w.setting.seed;time=w.tick%2400;era=w.era;terrain=w.setting.terrain
        rain=w.rain;coast=w.setting.coastline;mountain=w.setting.volcano
        uses=w.lots.map{$0.use};residents=[]
        moment=w.tick;plots=w.lots;districts=w.districts;hazards=w.hazards
        setting=w.setting;setting?.latitude=34.26
        ferry=w.ferry;weather=w.atmosphere
        figures=w.people.map{Figure($0,w)}
        wild=w.ecology.animals.map{var c=$0;c.state="";c.memory=nil;return c}
        func visual(_ e:Event)->Event { Event(tick:e.tick,kind:e.kind,p:e.p,rim:e.rim) }
        gifts=w.gifts.suffix(64).map(visual);effects=w.effects.suffix(64).map(visual)
        if let region {heights=region.heights.map{Int16(clamping:$0)}.withUnsafeBytes{Data($0)}}
    }
    var region:Region? {
        guard coast else {return nil}
        guard let heights,heights.count==288*144*2 else {return Region.japan(terrain==2)}
        let map=heights.withUnsafeBytes{raw in (0..<288*144).map{Int(raw.loadUnaligned(fromByteOffset:$0*2,as:Int16.self))}}
        return Region(lat:0,lon:0,width:1,heights:map)
    }
    func scene()->World? {
        guard (0...4).contains(era),(0..<2400).contains(time),uses.count==36,residents.count<=36,
              residents.allSatisfy({abs($0.x)<32 && abs($0.y)<32}) else {return nil}
        var config=setting ?? Setting()
        config.coastline=coast;config.volcano=mountain
        config.terrain=terrain
        var w=World(seed:seed,setting:config)
        w.tick=moment ?? time;w.rain=rain;w.era=era
        if let figures,let plots,let wild {
            guard plots.count==36,figures.count<=128,wild.count<=256,(0...Int.max/2).contains(w.tick),
                  districts==nil || districts?.count==Trail.hubs.count,
                  wild.allSatisfy({($0.genes?.genes.count ?? 16)==16}) else {return nil}
            w.lots=plots;w.districts=districts;w.hazards=hazards ?? [];w.ferry=ferry ?? Ferry()
            w.atmosphere=weather;w.gifts=gifts ?? [];w.effects=effects ?? []
            w.ecology.animals=wild;w.people=[]
            var line=Lineage()
            for f in figures {
                guard (0...2).contains(f.species),abs(f.position.x)<1700,abs(f.position.y)<1700,
                      (f.shape?.genes.count ?? 16)==16 else {return nil}
                var a=Person(species:f.species,p:f.position,goal:f.position,heading:f.heading,gait:f.gait)
                a.atCup=f.cup
                if f.species==0 {
                    a.identity=line.members.count
                    let dna=f.shape ?? Inheritance(&line.rng)
                    line.members.append(Resident(id:line.members.count,name:"",female:f.female,born:f.born,origin:"",home:0,household:0,inherited:dna))
                } else {a.pet=Companion(id:w.people.count,born:f.born,female:f.female,genes:f.shape)}
                w.people.append(a)
            }
            w.lineage=line;w.population=line.members.count
            return w
        }
        for j in uses.indices {w.lots[j].use=uses[j]}
        for (j,p) in residents.enumerated(){
            if j>=4 {w.spawn(0)}
            let index=j<4 ? j:w.people.count-1
            w.people[index].p=p;w.people[index].goal=p
        }
        w.population=max(4,residents.count);w.familyLife()
        return w
    }
    static func preferences(_ test:UUID?=nil)->ScreenSaverDefaults? {
        let module=test.map{suite+".test."+$0.uuidString} ?? suite
        return ScreenSaverDefaults(forModuleWithName:module)
    }
    static func share(_ value:Scenery?,test:UUID?=nil)->Bool {
        guard let prefs=preferences(test) else {return false}
        if let value {
            guard let data=try? PropertyListEncoder().encode(value),data.count<524288 else {return false}
            prefs.set(data,forKey:key)
        } else {prefs.removeObject(forKey:key)}
        return prefs.synchronize()
    }
}

#if !SAVER
// Serialize normal updates, explicit disable/reset and termination flush.
final class SceneryFeed {
    private let queue=DispatchQueue(label:"run.kan.satoyama.scenery",qos:.utility)
    private let pref="saverSharingDisabled"
    private var last = -100.0,tick = -1,events = -1
    private var seed:UInt64?
    private let test:UUID?
    private let prefs:UserDefaults
    private(set) var enabled:Bool
    init(test:UUID?=nil){
        self.test=test
        prefs=test.map{UserDefaults(suiteName:Scenery.suite+".control."+$0.uuidString)!} ?? .standard
        enabled = !prefs.bool(forKey:"saverSharingDisabled")
    }
    func publish(_ a:Archive,flush:Bool=false) {
        guard enabled else {return}
        let now=ProcessInfo.processInfo.systemUptime
        let changed=events != a.commands.count || seed != a.origin
        if !flush && now-last<(changed ? 0.6:6) {return}
        if !flush && !changed && tick==a.world.tick {return}
        last=now;events=a.commands.count;tick=a.world.tick;seed=a.origin
        let world=a.world,region=a.region,test=self.test
        let write={_ = Scenery.share(Scenery(world,region),test:test)}
        if flush {queue.sync(execute:write)} else {queue.async(execute:write)}
    }
    func set(_ on:Bool,_ a:Archive)->Bool {
        enabled=on;prefs.set(!on,forKey:pref)
        return queue.sync{Scenery.share(on ? Scenery(a.world,a.region):nil,test:test)}
    }
}
#endif
