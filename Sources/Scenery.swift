import Foundation
import simd
#if !MOBILE
import ScreenSaver
#endif

// A render snapshot. No names, dialogue, action IDs, genealogy, model state,
// coordinates on the globe, file references or user-entered strings.
struct Scenery:Codable {
    static let suite="run.kan.satoyama.scenery",key="view.v1"
    // Bounded, identity-matched visual history. Only sample normal-speed
    // changes. Never invent a straight path through hours of fast-forward.
    // Only an in-progress crossing can appear on screen. A person who
    // has gone indoors has neither a figure nor a motion record.
    struct ThresholdView:Codable {
        let lot,step:Int
        let leaving:Bool
        init?(_ trip:Doorway?) {
            guard let trip,!trip.inside else {return nil}
            lot=trip.lot;step=trip.step;leaving=trip.leaving
        }
        var valid:Bool {(0..<36).contains(lot) && (1..<Doorway.frames).contains(step)}
        func visual(_ w:World)->Doorway? {
            guard valid,w.builtDoor(lot) else {return nil}
            return Doorway(lot:lot,step:step,leaving:leaving)
        }
    }
    struct Motion:Codable {
        let time:Double
        let tick:Int
        let values:Data
        // Sparse, numeric action samples use the same key and clock as the
        // interpolated positions. No request IDs, speech or agreements.
        struct Action:Codable {
            let actor:UInt64,pose:Int
            var cup:BowlVisit?,face:ConversationPose?,service:ServicePose?
            var entry:ThresholdView?
            init?(_ w:World,_ a:Person,_ id:Int) {
                let pose=Figure.poses.firstIndex(of:a.intent) ?? 0
                entry=ThresholdView(a.passage)
                if pose==0 && entry==nil && a.atCup==nil && w.council==nil && a.nearSince==nil {return nil}
                if a.species==0 && (w.council != nil || a.nearSince != nil) {
                    service=ServicePose(w,a,1)
                    let f=ConversationPose(w,a,1)
                    if f.engaged {face=f}
                }
                guard entry != nil || pose != 0 || a.atCup != nil || face != nil || service != nil else {return nil}
                actor=Motion.key(a.species,id)
                self.pose=pose;cup=a.atCup;cup?.key=""
            }
        }
        var actions:[Action]?,passing:V?
        var flights: [Int: SparrowFlight]?
        var swimDepths:[Int:Float]?
        var wagtails:WagtailScene?
        init(_ w:World,_ now:Double){
            time=now;tick=w.tick
            wagtails=w.wagtails?.scene
            var floats=[Float](),gestures=[Action]()
            floats.reserveCapacity(7*(w.people.count+w.ecology.animals.count))
            for a in w.people where a.passage?.inside != true {
                guard let id=a.identity ?? a.pet?.id else {continue}
                if let item=Action(w,a,id) {gestures.append(item)}
                floats += [Float(a.species),Float(bitPattern:UInt32(truncatingIfNeeded:id)),a.p.x,a.p.y,a.heading,a.gait,a.pace]
            }
            for a in w.ecology.animals {
                floats += [3,Float(bitPattern:UInt32(truncatingIfNeeded:a.id)),a.p.x,a.p.y,a.heading,a.phase,a.pace]
            }
            let birds = w.ecology.animals.compactMap { a in a.flight.map { (a.id, $0) } }
            // Use the same last-sample convention as the position table,
            // including in dense test scenes which reuse actor IDs.
            if !birds.isEmpty { flights = Dictionary(birds, uniquingKeysWith: { _, last in last }) }
            let depths=w.ecology.animals.compactMap{a in a.validSwimDepth.map{(a.id,$0)}}
            if !depths.isEmpty {swimDepths=Dictionary(depths,uniquingKeysWith:{_,last in last})}
            actions=gestures;passing=Mesh.passing(w,1)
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
        var samples=[(Double,[UInt64:Motion.Pose],Motion)]()
        var keys=[UInt64?]()
        init(_ scene:Scenery){
            keys=(scene.figures ?? []).map{a in a.serial.map{Motion.key(a.species,$0)}}
            for item in (scene.motion ?? []).suffix(36) {samples.append((item.time,item.decode(),item))}
        }
        func apply(_ w:inout World,_ picture:inout Scenery?,_ now:Double) {
            guard let start=samples.first?.0,now>=start else {return}
            let cursor=max(start+0.000001,now-2.65)
            guard let j=samples.firstIndex(where:{$0.0>=cursor}),j>0 else {return}
            let (t0,a,first)=samples[j-1],(t1,b,second)=samples[j]
            guard t1>t0,t1-t0<0.45 else {return}
            let u=Float((cursor-t0)/(t1-t0))
            let sample=u<0.5 ? first:second
            if let x=first.wagtails,let y=second.wagtails,
               distance(x.white.p,y.white.p)<0.7,distance(x.black.p,y.black.p)<0.7 {
                w.wagtails?.scene=x.between(y,u)
            }
            if sample.actions != nil {
                if let x=first.passing,let y=second.passing {picture?.passing=x+(y-x)*u}
                else {picture?.passing=sample.passing}
            }
            func pose(_ id:UInt64)->Motion.Pose? {
                guard let x=a[id],let y=b[id],distance(x.p,y.p)<0.7 else {return nil}
                let d=y.heading-x.heading
                return Motion.Pose(p:x.p+(y.p-x.p)*u,heading:x.heading+atan2(sin(d),cos(d))*u,
                                   gait:x.gait+(y.gait-x.gait)*u,pace:x.pace+(y.pace-x.pace)*u)
            }
            for i in w.people.indices where i<keys.count {
                guard let key=keys[i],let p=pose(key) else {continue}
                w.people[i].p=p.p;w.people[i].heading=p.heading;w.people[i].gait=p.gait;w.people[i].pace=p.pace
                if let actions=sample.actions {
                    let action=actions.first{$0.actor==key}
                    let k=action?.pose ?? 0
                    w.people[i].intent=Figure.poses.indices.contains(k) ? Figure.poses[k]:"散歩"
                    w.people[i].atCup=action?.cup
                    let entry=picture?.windowLight != nil ? action?.entry?.visual(w):nil
                    w.people[i].passage=entry
                    if action?.service != nil || picture?.figures?[i].service != nil {
                        var serving=action?.service
                        if let l=first.actions?.first(where:{$0.actor==key})?.service,
                           let r=second.actions?.first(where:{$0.actor==key})?.service,
                           l.phase==r.phase && l.meal==r.meal && l.giving==r.giving && l.valid && r.valid {
                            serving?.elapsed=l.elapsed+(r.elapsed-l.elapsed)*u
                        }
                        picture?.figures?[i].service=serving?.valid==true ? serving:nil
                    }
                    if picture?.figures?[i].expression != nil || action?.face != nil {
                        picture?.figures?[i].expression=action?.face
                    }
                }
            }
            for i in w.ecology.animals.indices {
                guard let p=pose(Motion.key(3,w.ecology.animals[i].id)) else {continue}
                w.ecology.animals[i].p=p.p;w.ecology.animals[i].heading=p.heading
                w.ecology.animals[i].phase=p.gait;w.ecology.animals[i].pace=p.pace
                let id = w.ecology.animals[i].id
                if w.ecology.animals[i].validSwimDepth != nil,
                   let x=first.swimDepths?[id],let y=second.swimDepths?[id],
                   Critter.validDepth(x),Critter.validDepth(y) {
                    w.ecology.animals[i].swimDepth=x+(y-x)*u
                }
                if let a = first.flights?[id], let b = second.flights?[id], a.validPose, b.validPose {
                    w.ecology.animals[i].flight = a.between(b, u)
                }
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
        var entry:ThresholdView?
        // Only hard-coded gestures are exported. Never copy free-form text.
        static let poses=["散歩","普請","ごはん","水飲み","水を運ぶ","食事を運ぶ","取り分け",
                          "頼む","返事","聞く","水を渡す","食事を渡す","受け取る","食事を味わう","水を飲む","帰宅","夜の休息","野営地で休む"]
        var pose:Int?,pace:Float?,working:Bool?,expression:ConversationPose?,service:ServicePose?
        // Visual coefficients only. In particular do not export the resident,
        // the cause, the strength of a feeling, or any words in its history.
        var restingFace:V?
        var facialPose:ConversationPose? {
            if let expression {return expression}
            guard let v=restingFace,(0...0.31).contains(v.x),(0...0.85).contains(v.y),
                  (0...0.0013).contains(v.z) else {return nil}
            var pose=ConversationPose()
            pose.warmth=v.x;pose.concern=v.y;pose.brow=v.z
            return pose
        }
        init(_ a:Person,_ w:World){
            serial=a.identity ?? a.pet?.id
            position=a.p;species=a.species;heading=a.heading;gait=a.gait
            let r=w.resident(a)
            female=r?.female ?? a.pet?.female ?? false
            born=r?.born ?? a.pet?.born ?? -20000
            shape=r?.inherited ?? a.pet?.genes
            cup=a.atCup;cup?.key=""
            entry=ThresholdView(a.passage)
            pace=a.pace;pose=Self.poses.firstIndex(of:a.intent)
            if a.species==0 {
                working=a.assignment != nil
                service=ServicePose(w,a,1)
                let face=ConversationPose(w,a,1)
                if face.engaged {expression=face}
                else if face.warmth>0 || face.concern>0 {
                    restingFace=V(face.warmth,face.concern,face.brow)
                }
            }
        }
    }
    // The compact lineage uses dense indices, but clothing, hair, and
    // idle animation are keyed by the original person's serial number.
    func figure(_ index:Int)->Figure? {
        guard let figures,figures.indices.contains(index) else {return nil}
        return figures[index]
    }
    struct Diver:Codable {
        var point:P
        var diving:Bool
        var start,lastMeal:Int
        init(_ f:Kingfisher) {
            point=f.point;diving=f.target != 0;start=f.start;lastMeal=f.lastMeal
        }
        var renderBird:Kingfisher {
            Kingfisher(target:diving ? 1:0,start:start,point:point,lastMeal:lastMeal)
        }
    }
    var diver:Diver?,abundance:[Float]?,groundWater:Reservoir?
    var sunlight:Float?,extendedCoast:Bool?,passing:V?
    let seed:UInt64
    let time,era,terrain:Int
    let rain,coast,mountain:Bool
    let uses:[Use]
    let residents:[P]
    // Optional fields keep the original manual exports readable.
    var season:Season?
    var moment:Int?,plots:[Lot]?,figures:[Figure]?,wild:[Critter]?
    var districts:[District]?,hazards:[Hazard]?,ferry:Ferry?,weather:Atmosphere?
    var gifts:[Event]?,effects:[Event]?,heights:Data?,setting:Setting?
    var impactCraters: [ImpactCrater]?
    var terrainSculpt: TerrainSculpt?
    // Local numeric-only tour viewpoints explicitly opted in for this world (max 3).
    // No names, UUIDs, geographic coordinates, person info, or history.
    var viewpoints:[TourPose]?
    var sparrowNests:[SparrowNestView]?
    var wagtails:WagtailScene?
    var windowLight:[UInt8]?
    init(_ w:World,_ region:Region?=nil,viewpoints:[TourPose]?=nil){
        seed=w.setting.seed;time=w.tick%2400;era=w.era;terrain=w.setting.terrain
        rain=w.rain;coast=w.setting.coastline;mountain=w.setting.volcano
        uses=w.lots.map{$0.use};residents=[]
        moment=w.tick;plots=w.lots;districts=w.districts;hazards=w.hazards
        setting=w.setting;setting?.latitude=34.26;setting?.climate=nil
        setting?.origin?.midnight=0;season=w.season
        // Preserve the light, not the selected globe coordinates or monthly record.
        sunlight=terrain==0 ? (w.daylight*4).rounded()/4:w.daylight
        extendedCoast=region?.hasHiroshimaHinterland
        passing=Mesh.passing(w,1)
        diver=w.fisher.map(Diver.init)
        wagtails=w.wagtails?.scene
        abundance=w.community.values;groundWater=w.reservoir
        ferry=w.ferry;weather=w.atmosphere
        windowLight=w.windowLight
        figures=w.people.filter{$0.passage?.inside != true}.map{Figure($0,w)}
        wild=w.ecology.animals.map{ a in
            // No parents, mates, destinations, memory, or future decisions.
            var c=Critter(id:a.id,species:a.species,female:a.female,p:a.p,goal:a.p,born:a.born)
            c.heading=a.heading;c.pace=a.pace;c.phase=a.phase;c.genes=a.genes;c.flight=a.flight
            c.nestID=a.nestID;c.nestRole=a.nestRole
            c.swimDepth=a.validSwimDepth
            c.state=["休息","採食","捕食","追跡","親にねだる"].contains(a.state) ? a.state:""
            return c
        }
        if let list=w.ecology.nesting?.visualNests(),!list.isEmpty {sparrowNests=list}
        func visual(_ e:Event)->Event { Event(tick:e.tick,kind:e.kind,p:e.p,rim:e.rim) }
        gifts=w.gifts.suffix(64).map(visual);effects=w.effects.suffix(64).map(visual)
        impactCraters=w.impactCraters
        terrainSculpt=w.terrainSculpt
        if let region {heights=region.heights.map{Int16(clamping:$0)}.withUnsafeBytes{Data($0)}}
        if let viewpoints {
            let valid = viewpoints.filter {
                ViewpointOcclusion.isValidForWorld(
                    center: $0.center,
                    yaw: $0.yaw,
                    pitch: $0.pitch,
                    radius: $0.radius,
                    in: w,
                    minRadius: 0.45
                ) || ViewpointOcclusion.eaveNestLot(for: $0, in: w) != nil
            }.prefix(SceneryTourSchedule.maxStops).map {
                TourPose(
                    center: $0.center,
                    yaw: ViewpointOcclusion.normalizedYaw($0.yaw),
                    pitch: $0.pitch,
                    radius: $0.radius
                )
            }
            self.viewpoints = valid.isEmpty ? nil : valid
        }
    }
    var region:Region? {
        guard coast else {return nil}
        guard let heights,heights.count==288*144*2 else {return Region.japan(terrain==2)}
        let map=heights.withUnsafeBytes{raw in (0..<288*144).map{Int(raw.loadUnaligned(fromByteOffset:$0*2,as:Int16.self))}}
        if extendedCoast==true {
            var preset=Region.japan(false)
            preset.heights=map
            return preset
        }
        return Region(lat:0,lon:0,width:1,heights:map)
    }
    func scene()->World? {
        guard (0...4).contains(era),(0..<2400).contains(time),uses.count==36,residents.count<=36,
              residents.allSatisfy({abs($0.x)<32 && abs($0.y)<32}) else {return nil}
        guard (0...2).contains(terrain),(0...24).contains(sunlight ?? 12) else {return nil}
        if let passing,!(length(passing)<4000) {return nil}
        var config=setting ?? Setting()
        config.coastline=coast;config.volcano=mountain
        config.climate=nil;config.latitude=34.26
        config.terrain=terrain
        if let season {
            guard let origin=config.origin,(0..<Season.day).contains(origin.time),
                  (0...Season.year*10_000).contains(season.elapsed),(0..<12).contains(season.month),
                  (1...Season.pulse).contains(season.span),season.camp.map({uses.indices.contains($0)}) ?? true,
                  figures != nil,plots != nil,wild != nil else {return nil}
            config.origin?.midnight=0
        } else if config.origin != nil {return nil}
        var w=World(seed:seed,setting:config)
        w.season=season
        w.tick=moment ?? time;w.rain=rain;w.era=era
        if let impactCraters {
            guard w.tick >= DisasterKind.meteorImpactTick,
                  impactCraters.allSatisfy({ crater in
                      crater.kind.leavesCrater && crater.kind.permits(crater.center, coastal: coast)
                          && (DisasterKind.meteorImpactTick...w.tick).contains(crater.impactTick)
                  }) else { return nil }
            w.impactCraters=impactCraters
        }
        if let terrainSculpt {
            guard terrainSculpt.isValid else { return nil }
            w.terrainSculpt=terrainSculpt
        }
        if let wagtails {
            guard terrain==1,season != nil,wagtails.valid else {return nil}
            w.wagtails=Wagtails(view:wagtails)
        }
        if let lights=windowLight {
            guard lights.count==36,plots != nil,figures != nil,wild != nil,season != nil else {return nil}
        }
        if let figures,let plots,let wild {
            guard plots.count==36,plots.allSatisfy({$0.moisture.map{$0.isFinite && $0>=0 && $0<=1} ?? true}),
                  figures.count<=128,figures.allSatisfy({$0.service?.valid != false}),wild.count<=256,(0...Int.max/2).contains(w.tick),
                  districts==nil || districts?.count==Trail.hubs.count,
                  wild.allSatisfy({($0.swimDepth==nil || $0.validSwimDepth != nil) && ($0.genes?.genes.count ?? 16)==16 && ($0.flight?.validPose ?? true) && ($0.nestRole.map{(0...9).contains($0)} ?? true)}) else {return nil}
            // Samples may predate a death. A known non-fish can never
            // be the subject of a dive, even in the numeric history.
            if let motion {
                let other=Set(wild.lazy.filter{$0.species != .fish}.map{$0.id})
                for sample in motion.suffix(36) {
                    if let view=sample.wagtails {
                        guard wagtails != nil,view.valid else {return nil}
                    }
                    if let actions=sample.actions {
                        guard actions.count<=128,actions.allSatisfy({$0.entry?.valid != false}) else {return nil}
                    }
                    if let d=sample.swimDepths {
                        guard d.count<=256,d.allSatisfy({!other.contains($0.key) && Critter.validDepth($0.value)}) else {return nil}
                    }
                }
            }
            w.lots=plots;w.districts=districts;w.hazards=hazards ?? [];w.ferry=ferry ?? Ferry()
            w.atmosphere=weather;w.gifts=gifts ?? [];w.effects=effects ?? []
            if let abundance {
                guard abundance.count==w.community.values.count,
                      abundance.allSatisfy({(0...1).contains($0)}) else {return nil}
                w.community.values=abundance
            }
            if let groundWater {
                guard [groundWater.wetTop,groundWater.wetMid,groundWater.wetDeep,groundWater.drops].allSatisfy({$0.isFinite}),
                      [groundWater.flux,groundWater.fast,groundWater.slow].allSatisfy({Float($0).isFinite}),
                      groundWater.pond.map({$0.isFinite && $0>=0}) ?? true,
                      groundWater.cistern.map({$0.isFinite && $0>=0}) ?? true else {return nil}
                w.reservoir=groundWater
            }
            if let diver {
                guard abs(diver.point.x)<100,abs(diver.point.y)<100,
                      (0...w.tick).contains(diver.start),(-100...w.tick).contains(diver.lastMeal) else {return nil}
                w.fisher=diver.renderBird
            }
            if let sparrowNests {
                guard sparrowNests.count<=4,sparrowNests.allSatisfy(\.valid) else {return nil}
                var state=SparrowNesting(seed:seed)
                state.nests=sparrowNests.map(\.renderNest)
                w.ecology.nesting=state
            }
            // Check the persisted construction phase before a mesh or a camera
            // reads it. Snapshots without the housing version retain their layout.
            guard w.validHousingState else {return nil}
            w.ecology.animals=wild;w.people=[]
            var line=Lineage()
            var doors=Set<Int>()
            for f in figures {
                guard (0...2).contains(f.species),abs(f.position.x)<1700,abs(f.position.y)<1700,
                      (0...Int.max/32).contains(f.serial ?? 0),(-1_000_000...(f.species==0 ? w.familyTime:w.petTime)).contains(f.born),
                      (f.shape?.genes.count ?? 16)==16,f.heading.isFinite,f.gait.isFinite,
                      (f.pace ?? 0).isFinite else {return nil}
                var a=Person(species:f.species,p:f.position,goal:f.position,heading:f.heading,gait:f.gait)
                a.pace=f.pace ?? 0
                a.atCup=f.cup
                if let e=f.entry {
                    guard windowLight != nil,f.cup==nil,let trip=e.visual(w),
                          doors.insert(trip.lot).inserted,
                          distance_squared(f.position,w.site(e.lot))<64 else {return nil}
                    a.passage=trip
                }
                if let pose=f.pose,Figure.poses.indices.contains(pose) {a.intent=Figure.poses[pose]}
                else if a.atCup != nil {a.intent="水飲み"}
                if f.species==0 {
                    a.identity=line.members.count
                    let dna=f.shape ?? Inheritance(&line.rng)
                    line.members.append(Resident(id:line.members.count,name:"",female:f.female,born:f.born,origin:"",home:0,household:0,inherited:dna))
                } else {a.pet=Companion(id:f.serial ?? w.people.count,born:f.born,female:f.female,genes:f.shape)}
                w.people.append(a)
            }
            w.lineage=line;w.population=line.members.count
            return w
        }
        // The original uses-only format cannot represent a construction phase.
        if plots?.contains(where:{$0.homeStyle != nil || $0.renewal != nil || $0.homeSince != nil}) == true {return nil}
        for j in uses.indices {w.lots[j].use=uses[j]}
        for (j,p) in residents.enumerated(){
            if j>=4 {w.spawn(0)}
            let index=j<4 ? j:w.people.count-1
            w.people[index].p=p;w.people[index].goal=p
        }
        w.population=max(4,residents.count);w.familyLife()
        return w
    }
    #if !MOBILE
    static func preferences(_ test:UUID?=nil)->ScreenSaverDefaults? {
        let module=test.map{suite+".test."+$0.uuidString} ?? suite
        return ScreenSaverDefaults(forModuleWithName:module)
    }
    // Keep the motion setting independent of the shared village. It must
    // apply to the built-in view, too, even after a full scenery reset.
    static let motionKey="reduceTravel.v1"
    static func readShared(_ test:UUID?=nil)->(data:Data?,reduced:Bool) {
        let prefs=preferences(test)
        _=prefs?.synchronize()
        return (prefs?.data(forKey:key),prefs?.bool(forKey:motionKey) ?? false)
    }
    #endif
    func encoded()->Data? {
        // Never leave an old village on screen just because the 36 motion
        // samples for a large population no longer fit the preferences budget.
        var picture=self
        if let path=motion {picture.motion=Array(path.suffix(36))}
        if let views=viewpoints {
            let clean=Array(views.prefix(SceneryTourSchedule.maxStops))
            picture.viewpoints=clean.isEmpty ? nil:clean
        }
        let encoder=PropertyListEncoder()
        guard let data=try? encoder.encode(picture) else {return nil}
        if data.count<524288 {return data}
        picture.motion=nil
        if let smaller=try? encoder.encode(picture),smaller.count<524288 {return smaller}
        picture.viewpoints=nil
        guard let minimal=try? encoder.encode(picture),minimal.count<524288 else {return nil}
        return minimal
    }
}

#if !SAVER && !MOBILE
// Single-process studies must not create ByHost files in the user's
// preferences. Only an explicit --saver-fixture UUID needs persistence
// across processes. All three destinations use the same writer below.
private protocol SceneryPreferences: AnyObject {
    func set(_ value:Any?,forKey key:String)
    func removeObject(forKey key:String)
    func data(forKey key:String)->Data?
    func bool(forKey key:String)->Bool
    func synchronize()->Bool
}
extension UserDefaults:SceneryPreferences {}

private final class StudyPreferences:SceneryPreferences {
    private let lock=NSLock()
    private var values=[String:Any]()
    func set(_ value:Any?,forKey key:String) {
        lock.lock();defer{lock.unlock()}
        values[key]=value
    }
    func removeObject(forKey key:String) {set(nil,forKey:key)}
    func data(forKey key:String)->Data? {
        lock.lock();defer{lock.unlock()}
        return values[key] as? Data
    }
    func bool(forKey key:String)->Bool {
        lock.lock();defer{lock.unlock()}
        return values[key] as? Bool ?? false
    }
    func synchronize()->Bool {true}
}

// Serialize normal updates, explicit disable/reset and termination flush.
final class SceneryFeed {
    private let queue=DispatchQueue(label:"run.kan.satoyama.scenery",qos:.utility)
    private let pref="saverSharingDisabled"
    private var last = -100.0,tick = -1,events = -1
    private var worldID:UUID?
    private var motion=[Scenery.Motion]()
    private var seed:UInt64?
    private var sharedViewpoints:(worldID:UUID,stops:[TourPose])?
    private var publishedViewpoints=[TourPose]()
    private let stateLock=NSLock()
    private var writeGeneration:UInt64=0
    private let test:UUID?
    private func bumpGeneration()->UInt64 {
        stateLock.lock();defer{stateLock.unlock()}
        writeGeneration &+= 1
        return writeGeneration
    }
    private func isCurrentGeneration(_ token:UInt64)->Bool {
        stateLock.lock();defer{stateLock.unlock()}
        return writeGeneration==token
    }
    private let memory:StudyPreferences?
    var inMemory:Bool {memory != nil}
    var isolated:Bool {inMemory || test != nil}
    private var destination:SceneryPreferences? {
        if let memory {return memory}
        return Scenery.preferences(test)
    }
    private func write(_ value:Scenery?)->Bool {
        guard let prefs=destination else {return false}
        let data=value?.encoded()
        if let data {prefs.set(data,forKey:Scenery.key)}
        else {prefs.removeObject(forKey:Scenery.key)}
        // An oversized record must erase its predecessor even on failure.
        let stored=prefs.synchronize()
        return stored && (value == nil || data != nil)
    }
    func writeForStudy(_ value:Scenery?)->Bool {
        guard inMemory else {return false}
        return queue.sync {write(value)}
    }
    private(set) var reduceTravel:Bool
    func setTravel(_ reduced:Bool){
        reduceTravel=reduced
        queue.sync {
            guard let prefs=destination else {return}
            if reduced {prefs.set(true,forKey:Scenery.motionKey)}
            else {prefs.removeObject(forKey:Scenery.motionKey)}
            _=prefs.synchronize()
        }
    }
    func previewRecord()->(data:Data?,reduced:Bool) {
        if let memory {return (enabled ? memory.data(forKey:Scenery.key):nil,reduceTravel)}
        return (enabled ? Scenery.readShared(test).data:nil,reduceTravel)
    }
    private let prefs:SceneryPreferences
    private(set) var enabled:Bool
    init(test:UUID?=nil,inMemory:Bool=false){
        precondition(!inMemory || test==nil)
        self.test=test
        if inMemory {
            let storage=StudyPreferences()
            memory=storage
            prefs=storage
            enabled=true
            reduceTravel=false
            return
        }
        memory=nil
        prefs=test.map{UserDefaults(suiteName:Scenery.suite+".control."+$0.uuidString)!} ?? UserDefaults.standard
        enabled = !prefs.bool(forKey:"saverSharingDisabled")
        reduceTravel=Scenery.preferences(test)?.bool(forKey:Scenery.motionKey) ?? false
    }
    func clearTestPreferences(){
        if let memory {
            _=bumpGeneration()
            queue.sync {
                memory.removeObject(forKey:Scenery.key)
                memory.removeObject(forKey:Scenery.motionKey)
                memory.removeObject(forKey:pref)
            }
            return
        }
        guard let test else {return}
        UserDefaults.standard.removePersistentDomain(forName:Scenery.suite+".control."+test.uuidString)
    }
    func setViewpoints(_ stops:[TourPose],for id:UUID){
        let clean=Array(stops.filter(\.isFinite).prefix(SceneryTourSchedule.maxStops))
        let next:(worldID:UUID,stops:[TourPose])?=clean.isEmpty ? nil:(id,clean)
        if sharedViewpoints?.worldID != next?.worldID || sharedViewpoints?.stops != next?.stops {
            _=bumpGeneration()
        }
        sharedViewpoints=next
    }
    func clearViewpoints(){
        if sharedViewpoints != nil { _=bumpGeneration() }
        sharedViewpoints=nil
    }
    func flushPendingWrites(){
        queue.sync {}
    }
    func publish(_ a:Archive,flush:Bool=false) {
        guard enabled else {return}
        let now=ProcessInfo.processInfo.systemUptime
        let switchedWorld = worldID != a.id
        if switchedWorld {
            motion=[];worldID=a.id;last = -100;tick = -1
            if sharedViewpoints?.worldID != a.id {sharedViewpoints=nil}
        }
        if motion.last?.tick != a.world.tick {
            if let p=motion.last,now-p.time>0.45 || a.world.tick-p.tick>3 || a.world.tick<p.tick {motion=[]}
            if now-(motion.last?.time ?? -1)>=0.08 {
                motion.append(Scenery.Motion(a.world,now))
                if motion.count>36 {motion.removeFirst()}
            }
        }
        let stops=sharedViewpoints?.worldID == a.id ? sharedViewpoints!.stops:[]
        let viewsChanged=stops != publishedViewpoints
        let changed=switchedWorld || events != a.commands.count || seed != a.origin || viewsChanged
        let urgent=flush || switchedWorld || viewsChanged
        if !urgent && now-last<(changed ? 0.6:1.8) {return}
        if !urgent && !changed && tick==a.world.tick {return}
        last=now;events=a.commands.count;tick=a.world.tick;seed=a.origin;publishedViewpoints=stops
        let token=bumpGeneration()
        let world=a.world,region=a.region
        let trail=motion
        let write={ [weak self] in
            guard let self,self.isCurrentGeneration(token) else {return}
            var scene=Scenery(world,region,viewpoints:stops.isEmpty ? nil:stops)
            if trail.count>1 {scene.motion=trail}
            guard self.isCurrentGeneration(token) else {return}
            _=self.write(scene)
        }
        if flush {queue.sync(execute:write)} else {queue.async(execute:write)}
    }
    func set(_ on:Bool,_ a:Archive)->Bool {
        motion=[];enabled=on;prefs.set(!on,forKey:pref)
        if !on {sharedViewpoints=nil;publishedViewpoints=[]}
        let stops=(on && sharedViewpoints?.worldID == a.id) ? sharedViewpoints!.stops:[]
        publishedViewpoints=stops
        worldID=on ? a.id:nil;tick=on ? a.world.tick:-1;seed=on ? a.origin:nil;events=on ? a.commands.count:-1
        let token=bumpGeneration()
        return queue.sync{
            guard self.isCurrentGeneration(token) else {return true}
            return self.write(on ? Scenery(a.world,a.region,viewpoints:stops.isEmpty ? nil:stops):nil)
        }
    }
}
#endif
