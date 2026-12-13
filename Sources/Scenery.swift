import Foundation
import simd
import ScreenSaver

// A render snapshot. No names, dialogue, action IDs, genealogy, model state,
// coordinates on the globe, file references or user-entered strings.
struct Scenery:Codable {
    static let suite="run.kan.satoyama.scenery",key="view.v1"
    // Bounded, identity-matched visual history. Only sample normal-speed
    // changes. Never invent a straight path through hours of fast-forward.
    struct Motion:Codable {
        let time:Double
        let tick:Int
        let values:Data
        init(_ w:World,_ now:Double){
            time=now;tick=w.tick
            var floats=[Float]()
            floats.reserveCapacity(7*(w.people.count+w.ecology.animals.count))
            for a in w.people {
                guard let id=a.identity ?? a.pet?.id else {continue}
                floats += [Float(a.species),Float(bitPattern:UInt32(truncatingIfNeeded:id)),a.p.x,a.p.y,a.heading,a.gait,a.pace]
            }
            for a in w.ecology.animals {
                floats += [3,Float(bitPattern:UInt32(truncatingIfNeeded:a.id)),a.p.x,a.p.y,a.heading,a.phase,a.pace]
            }
            values=floats.withUnsafeBytes{Data($0)}
        }
        struct Pose {
            let p:P,heading,gait,pace:Float
        }
        func decode()->[UInt64:Pose] {
            var table=[UInt64:Pose]()
            values.withUnsafeBytes{bytes in
                func f(_ index:Int)->Float {bytes.loadUnaligned(fromByteOffset:index*4,as:Float.self)}
                for i in stride(from:0,to:bytes.count/28*7,by:7) {
                    let key=UInt64(f(i).bitPattern)<<32 | UInt64(f(i+1).bitPattern)
                    if !(2...6).allSatisfy({f(i+$0).isFinite}) {continue}
                    table[key]=Pose(p:P(f(i+2),f(i+3)),heading:f(i+4),gait:f(i+5),pace:f(i+6))
                }
            }
            return table
        }
        static func key(_ kind:Int,_ id:Int)->UInt64 {
            UInt64(Float(kind).bitPattern)<<32 | UInt64(UInt32(truncatingIfNeeded:id))
        }
    }
    var motion:[Motion]?
    struct Playback {
        var samples=[(Double,[UInt64:Motion.Pose])]()
        var keys=[UInt64?]()
        init(_ scene:Scenery){
            keys=(scene.figures ?? []).map{a in a.serial.map{Motion.key(a.species,$0)}}
            for item in (scene.motion ?? []).suffix(36) {samples.append((item.time,item.decode()))}
        }
        func apply(_ w:inout World,_ now:Double) {
            guard let start=samples.first?.0,now>=start else {return}
            let cursor=max(start+0.000001,now-2.65)
            guard let j=samples.firstIndex(where:{$0.0>=cursor}),j>0 else {return}
            let (t0,a)=samples[j-1],(t1,b)=samples[j]
            guard t1>t0,t1-t0<0.45 else {return}
            let u=Float((cursor-t0)/(t1-t0))
            func pose(_ id:UInt64)->Motion.Pose? {
                guard let x=a[id],let y=b[id],distance(x.p,y.p)<0.7 else {return nil}
                let d=y.heading-x.heading
                return Motion.Pose(p:x.p+(y.p-x.p)*u,heading:x.heading+atan2(sin(d),cos(d))*u,
                                   gait:x.gait+(y.gait-x.gait)*u,pace:x.pace+(y.pace-x.pace)*u)
            }
            for i in w.people.indices where i<keys.count {
                guard let key=keys[i],let p=pose(key) else {continue}
                w.people[i].p=p.p;w.people[i].heading=p.heading;w.people[i].gait=p.gait;w.people[i].pace=p.pace
            }
            for i in w.ecology.animals.indices {
                guard let p=pose(Motion.key(3,w.ecology.animals[i].id)) else {continue}
                w.ecology.animals[i].p=p.p;w.ecology.animals[i].heading=p.heading
                w.ecology.animals[i].phase=p.gait;w.ecology.animals[i].pace=p.pace
            }
        }
    }
    struct Figure:Codable {
        var serial:Int?
        var position:P
        var species:Int
        var heading,gait:Float
        var female:Bool
        var born:Int
        var shape:Inheritance?
        var cup:BowlVisit?
        init(_ a:Person,_ w:World){
            serial=a.identity ?? a.pet?.id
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
        wild=w.ecology.animals.map{var c=$0;c.state=["休息","採食","捕食"].contains(c.state) ? c.state:"";c.memory=nil;return c}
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
                a.atCup=f.cup;if a.atCup != nil {a.intent="水飲み"}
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
    private var worldID:UUID?
    private var motion=[Scenery.Motion]()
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
        if worldID != a.id {motion=[];worldID=a.id;last = -100;tick = -1}
        if motion.last?.tick != a.world.tick {
            if let p=motion.last,now-p.time>0.45 || a.world.tick-p.tick>3 || a.world.tick<p.tick {motion=[]}
            if now-(motion.last?.time ?? -1)>=0.08 {
                motion.append(Scenery.Motion(a.world,now))
                if motion.count>36 {motion.removeFirst()}
            }
        }
        let changed=events != a.commands.count || seed != a.origin
        if !flush && now-last<(changed ? 0.6:1.8) {return}
        if !flush && !changed && tick==a.world.tick {return}
        last=now;events=a.commands.count;tick=a.world.tick;seed=a.origin
        let world=a.world,region=a.region,test=self.test
        let trail=motion
        let write={
            var scene=Scenery(world,region)
            if trail.count>1 {scene.motion=trail}
            _=Scenery.share(scene,test:test)
        }
        if flush {queue.sync(execute:write)} else {queue.async(execute:write)}
    }
    func set(_ on:Bool,_ a:Archive)->Bool {
        motion=[];enabled=on;prefs.set(!on,forKey:pref)
        return queue.sync{Scenery.share(on ? Scenery(a.world,a.region):nil,test:test)}
    }
}
#endif
