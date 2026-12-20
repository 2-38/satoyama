import Foundation
import simd

enum Species:Int,Codable,CaseIterable {
    case hare,fox,fish,heron,sparrow,butterfly,firefly,bat
    var name:String { ["野ウサギ","キツネ","小魚","サギ","スズメ","蝶","ホタル","コウモリ"][rawValue] }
    var predator:Species? { self == .hare ? .fox:self == .fish ? .heron:nil }
    var prey:Species? { self == .fox ? .hare:self == .heron ? .fish:nil }
    var maturity:Int { [160,310,72,300,140,17,12,280][rawValue]*80 }
    var lifespan:Int { [1180,1720,510,2150,980,320,91,1880][rawValue]*80 }
    var gestation:Int { [44,53,9,26,13,8,18,75][rawValue]*80 }
    var capacity:Int { [21,5,38,5,14,26,18,9][rawValue] }
    var speed:Float { [0.92,1.25,0.54,0.83,1.43,0.69,0.22,2.15][rawValue] }
}
struct Critter:Codable {
    var id:Int,species:Species,female:Bool,p:P,goal:P,born:Int
    var mother=0,father=0,mate=0,due=0,next=0,ready=0
    var energy:Float=0.79, heading:Float=0,pace:Float=0,phase:Float=0
    var fedAt:Int?
    var swimDepth:Float? // metres to the body centre. Absent on old recordings.
    var state="探索"
    var target=0
    var flight:SparrowFlight?
    var perch:Int?
    var nestID:Int?,nestRole:Int?
    var bankID:Int?,branch:Int?,patch:Int?
    var genes:Inheritance?,memory:V?
    var personality:Float=0.5
    func size(_ tick:Int)->Float { 0.38+0.62*smooth(0,Float(species.maturity),Float(tick-born)) }
}
struct Census:Codable {
    var arrivals:Int?
    var births=0,attacks=0,caught=0,starved=0,aged=0,youngParents=0,grandchildren=0
}
// Natural worlds contain usable woodland on both sides of the stream.
// Track the already cleared parcels. At the corner of an occupied cell the
// nearest edge is a path, so walkers can follow it rather than enter a wall.
struct WildRange {
    let lots:[Lot]
    let coast:Bool
    let camp:Int?

    func bankPoint(_ p:P,side:Float)->P {
        let sign:Float=side<0 ? -1:1
        var x=max(4.1,min(31.1,p.x*sign))
        var z=max(coast ? -26.5:-30.2,min(30.5,p.y))
        let row=min(2,Int(abs(z)/10))
        let column=min(2,Int((x-3.5)/9))
        let parcel=column*12+row*4+(z>0 ? 2:0)+(sign<0 ? 1:0)
        let lot=lots[parcel]
        if camp==parcel || lot.key != 0 && lot.use != .farm {
            let center=lotCenter(parcel)
            let dx=x-abs(center.x),dz=z-center.y
            let width:Float=column==0 ? 3.86:4.19
            let inset=width-abs(dx), depth=3.86-abs(dz)
            if inset>0 && depth>0 {
                if inset<depth {x=abs(center.x)+(dx<0 ? -width:width)}
                else {z=center.y+(dz<0 ? -3.86:3.86)}
            }
        }
        return P(sign*x,z)
    }
}

struct Ecology:Codable {
    var animals=[Critter](), rng=RNG(), serial=0, count=Census()
    var grass:Float=66, plankton:Float=80, subsidy:Float=0, fertility:Float=1
    var lastKill:P?, killTick=0, lastBirth=0
    var stock:Stock?
    var nesting:SparrowNesting?
    var substrate:Float?
    var divergence:Divergence?,channel:Divergence?,meadow:Divergence?
    var trends=[[Int]]()
    init(seed:UInt64=81,predators:Bool=true) {
        divergence=Divergence(crossingAt:seed%4==0 ? 0:seed%4==2 ? 8100:Int.max)
        if seed%4==3 {channel=Divergence(kind:.fish)}
        rng.seed=seed &+ 459;stock=Stock(seed)
        for s in Species.allCases {
            if s.prey != nil && !predators { continue }
            for j in 0..<[9,2,17,2,6,12,7,5][s.rawValue] {
                let p=location(s)
                serial+=1
                animals.append(Critter(id:serial,species:s,female:j%2==0,p:p,goal:p,born: -s.maturity-Int(rng.r(1,Float(s.lifespan-s.maturity)*0.32)),personality:rng.r()))
                if s == .fish && channel != nil {animals[animals.count-1].patch=p.y<13 ? 0:1}
                if s == .butterfly {
                    animals[animals.count-1].bankID=j/6
                    let q=P((j>=6 ? -1:1)*3.04,3+p.y*2)
                    animals[animals.count-1].p=q;animals[animals.count-1].goal=q
                }
                let birthday=animals.last!.born
                animals[animals.count-1].genes=stock?.birth(serial,s.rawValue,birthday)
            }
        }
    }
    mutating func openWoodland(seed:UInt64, coast:Bool) {
        var r=RNG(seed:seed ^ 0x5494bfb46c599bf3)
        let side:Float=r.r()<0.5 ? -1:1
        let centers=[P(side*r.r(7,14),r.r(-20,-10)), P(-side*r.r(11,23),r.r(3,22)),
                     P(side*r.r(16,26),r.r(10,22)), P(-side*r.r(7,18),r.r(-22,-7))]
        let meadow=WildRange(lots:Array(repeating:Lot(),count:36),coast:coast,camp:nil)
        for j in animals.indices where animals[j].species == .hare || animals[j].species == .fox {
            let a=animals[j]
            let core=a.species == .fox ? P(side*22,2):centers[((a.id-1)/2)%4]
            let point=meadow.bankPoint(core+P(r.r(-2.6,2.6),r.r(-3.5,3.5)),side:core.x)
            animals[j].p=point
            animals[j].goal=point
        }
    }
    mutating func location(_ s:Species)->P {
        let z=rng.r(3.5,23)
        switch s {
        case .fish:return P(stream(z)+rng.r(-0.88,0.88),z)
        case .heron:return P(stream(z)-1.45,z)
        case .hare,.fox:return P(rng.r(-25,-6),rng.r(32.3,34.4))
        case .bat:return P(rng.r(29,32),rng.r(4,10))
        case .butterfly:return P(rng.r(4.7,11),rng.r(2.3,8))
        case .firefly:return P(stream(z)+rng.r(-2,2),z)
        case .sparrow:return P(rng.r(3.5,13),rng.r(-5,4))
        }
    }
    mutating func step(_ frame:Int,_ day:Float,_ month:Int,_ rain:Bool,_ water:Float,_ habitat:Float,_ era:Int,_ people:[Person],_ danger:Bool,_ gifts:[Event],_ temperature:Float,_ ageTick:Int?=nil,_ elapsed:Bool=true,_ landscape:WildRange?=nil,_ soilWetness:Float?=nil,_ lots:[Lot]?=nil,_ camp:Int?=nil,_ seed:UInt64=0,_ wind:Float=0,_ span:Int=1,
                       riverLife:Bool=false, riverWater:Float=7) {
        let tick=ageTick ?? frame
        if stock==nil {
            stock=Stock(rng.seed)
            for j in animals.indices {
                let a=animals[j]
                animals[j].genes=stock?.birth(a.id,a.species.rawValue,a.born,a.mother,a.father)
            }
        }
        if divergence==nil {divergence=Divergence(crossingAt:0)}
        let isolated=tick<divergence!.crossingAt
        let night=day<5.7 || day>18.4
        let river=riverLife ? RiverReach(riverWater):nil
        let school=river?.shoal(animals) ?? []
        let second=elapsed && tick%10==0
        if second {
            if let wet=soilWetness {
                let moist=0.18+1.12*smooth(0.08,0.72,wet)
                let riverOk=0.25+0.85*sat(water/22)
                let gain=(0.023+habitat*0.06)*moist
                divergence!.nectar=simd_min(P(repeating:16),divergence!.nectar+P(repeating:gain))
                let dryLoss:Float=wet<0.22 ? (0.22-wet)*0.48:0
                grass=max(4,min(90,grass+(0.093+habitat*0.14)*fertility*moist-dryLoss+subsidy))
                if river==nil {plankton=max(4,min(110,plankton+(0.18+habitat*0.13)*fertility*riverOk+subsidy))}
            } else {
                let gain=(0.023+habitat*0.06)*(rain ? 1.2:1)
                divergence!.nectar=simd_min(P(repeating:16),divergence!.nectar+P(repeating:gain))
                grass=min(90,grass+(0.093+habitat*0.14)*fertility*(rain ? 1.35:1)+subsidy)
                if river==nil {plankton=min(110,plankton+(0.18+habitat*0.13)*fertility+subsidy)}
            }
            if let river {
                // Food persists through a short low-water spell, but
                // prolonged disconnection also depletes the existing stock.
                let retained=plankton*(1-0.01*river.dry)
                let growth=river.production(habitat,fertility,temperature)
                plankton=max(0,min(110,retained+growth+subsidy*(1-river.dry)))
            }
        }
        // All active feeders share this pulse's budget. Earlier births
        // do not get first refusal when food runs short.
        var ration:Float=0
        if second,let river {
            let feeders=animals.reduce(0){$0+($1.species == .fish && $1.state=="採食" ? 1:0)}
            ration=min(0.079*river.connected,plankton/Float(max(1,feeders)))
        }
        var deaths=Set<Int>(), newborns=[Critter]()
        for j in animals.indices {
            var a=animals[j]
            if deaths.contains(a.id){ continue }
            let s=a.species, age=tick-a.born
            let groundRange=(s == .hare || s == .fox) ? landscape:nil
            if age>=s.lifespan { deaths.insert(a.id);count.aged+=1;continue }
            if a.energy<=0 { deaths.insert(a.id);count.starved+=1;continue }
            let breeding=riverLife && s == .fish ? (4...7).contains(month) && temperature>8 && riverWater>1.2 :
                month < 10 && month>=1 && temperature>2
            if a.due>0 && tick>=a.due {
                let litter=s == .hare ? (rng.r()<0.58 ? 1:rng.r()<0.75 ? 2:rng.r()<0.75 ? 3:4):s == .fish ? 4:2
                let subdivided=a.patch != nil
                let local=s == .butterfly && isolated || subdivided
                let existing=animals.filter{$0.species==s && (!local || ($0.bankID==a.bankID && $0.patch==a.patch))}.count+newborns.filter{$0.species==s && (!local || ($0.bankID==a.bankID && $0.patch==a.patch))}.count
                let cap = (nesting != nil && s == .sparrow && a.nestID != nil) ? max(s.capacity, 16) : s.capacity
                for _ in 0..<min(litter,max(0,(subdivided ? (s == .fish ? 19:7):local ? 13:cap)-existing)) where a.energy>0.21 && water>0 && (!riverLife || s != .fish || riverWater>0.4) {
                    serial+=1
                    var p=a.p+P(rng.r(-0.21,0.21),rng.r(-0.19,0.19))
                    if let groundRange {p=groundRange.bankPoint(p,side:a.p.x)}
                    if riverLife && s == .fish {p=RiverReach.station(RiverReach.offset(p),p.y,a.patch)}
                    newborns.append(Critter(id:serial,species:s,female:rng.r()<0.5,p:p,goal:a.p,born:tick,mother:a.id,father:a.mate,personality:rng.r()))
                    newborns[newborns.count-1].genes=stock?.birth(serial,s.rawValue,tick,a.id,a.mate)
                    if a.flight != nil {
                        let nested = nesting != nil && s == .sparrow &&
                            hatchIntoNest(chick:&newborns[newborns.count-1],mother:a,lots:lots,camp:camp,seed:seed,isNatural:landscape != nil)
                        if !nested {
                            let others = animals + newborns.dropLast()
                            newborns[newborns.count-1].hatch(by:a, around:others)
                        }
                    }
                    newborns[newborns.count-1].bankID=a.bankID
                    newborns[newborns.count-1].branch=a.branch
                    newborns[newborns.count-1].patch=a.patch
                    count.births+=1;lastBirth=tick
                    if a.mother>0 { count.grandchildren+=1 }
                    if age<s.maturity { count.youngParents+=1 }
                }
                a.energy-=0.11;a.ready=tick+s.gestation;a.due=0
            }
            if second {
                let cost:Float=(s.prey==nil ? 0.00178:0.00086)*(a.pace>0.5 ? 1.2:0.83)
                // Resting through the night, or sheltering in a cold spell,
                // costs less than foraging, particularly in a roost.
                if riverLife && s == .fish {
                    let activity:Float=a.state=="休息" ? 0.37:a.state=="逃走" ? 1.18:1
                    a.energy-=cost*activity*(0.44+0.56*smooth(1,16,temperature))
                } else if landscape != nil && a.state=="休息" {
                    a.energy-=cost*(temperature<4 ? 0.16:0.37)
                } else { a.energy-=cost }
                if a.state=="採食" {
                    a.memory=(a.memory ?? .zero)*0.988
                    if s == .hare && grass>=0.1 {grass-=0.1;a.energy+=0.012}
                    else if s == .fish && riverLife {
                        let meal=min(plankton,ration,max(0,1-a.energy)*(0.079/0.011))
                        plankton-=meal;a.energy+=meal*(0.011/0.079)
                        if a.branch != nil {channel?.branch?.nectar+=meal}
                    }
                    else if s == .fish && plankton>=0.079 {plankton-=0.079;a.energy+=0.011;if a.branch != nil {channel?.branch?.nectar+=0.079}}
                    else if s == .butterfly {
                        let k=a.p.x<0 ? 1:0
                        if divergence!.nectar[k]>=0.012 {
                            divergence!.nectar[k]-=0.012;a.energy+=0.012
                            if let id=a.branch {if id==meadow?.branch?.id {meadow?.branch?.nectar+=0.012} else {divergence!.branch?.nectar+=0.012}}
                        }
                    }
                    else if s.prey==nil && s != .fish && s != .hare {a.energy+=0.013*max(0.21,habitat)}
                }
                if landscape==nil,let g=gifts.last, distance(a.p,g.p)<2.1 { a.energy+=0.1 }
                a.energy=min(1,a.energy)
            }
            // A gift remains visible for seconds. Do not require it to
            // coincide with one of the much sparser feeding/ageing samples.
            if landscape != nil,let g=gifts.last,g.tick != a.fedAt,
               a.state=="採食",distance(a.p,g.p)<0.74 {
                a.fedAt=g.tick;a.energy=min(1,a.energy+0.1)
                a.goal=a.p;a.next=max(a.next,frame+15)
            }
            if nesting != nil && isNestManaged(a) {
                animals[j]=a
                continue
            }
            if let river,s == .fish {
                let peer=river.neighbour(a,school)
                if a.swimDepth==nil || frame>=a.next || (a.state=="休息" && !night) || (night && a.state != "休息" && a.state != "逃走") {
                    let alert=danger || people.contains{distance_squared(a.p,$0.p)<a.alertRadius*a.alertRadius}
                    river.decide(&a,frame,tick,span,night,breeding,temperature<6,alert,habitat,water,gifts.last,
                                 peer,animals,deaths,&rng)
                }
                river.swim(&a,tick,peer)
                animals[j]=a
                continue
            }
            if frame>=a.next || (riverLife && s == .heron && night != (a.state=="休息")) {
                a.next=frame+Int(rng.r(15,49))
                let hidden=(s == .bat || s == .firefly) ? !night:night && s != .fox && s != .hare
                let controls:[Float]=[1,1-a.energy,sat(1-water/20),1-habitat,Float(age)/Float(s.lifespan),a.temper.y,1,rain ? 1:0,gifts.isEmpty ? 0:1,0,danger ? 1:0,night ? 1:0]
                let action=Policy.shared.sample(Policy.shared.trip,controls,&rng,a.temper)
                a.target=0;a.state="探索"
                if let groundRange {
                    let roam:Float=s == .hare ? 6.8:14
                    let offset=P(rng.r(-roam,roam),rng.r(-roam,roam))
                    a.goal=groundRange.bankPoint(a.p+offset,side:a.p.x)
                } else if riverLife && s == .heron {
                    // Search either bank across the full reach, including
                    // the pool beyond the old last patrol point at z=23.
                    let z=rng.r(2.4,27.9)
                    let side:Float=RiverReach.offset(a.p)<0 ? -1:1
                    a.goal=P(stream(z)+side*(rng.r()<0.16 ? -1.45:1.45),z)
                } else {a.goal=location(s)}
                if hidden || (rain && s == .butterfly) || (temperature<4 && s == .bat) {
                    a.state="休息";a.goal=s == .bat ? P(31,7):a.p
                } else if let predator=s.predator, let hunter=animals.first(where:{$0.species==predator && distance(a.p,$0.p)<a.alertRadius}) {
                    a.memory=simd_min(V(repeating:0.27),(a.memory ?? .zero)+V(0,0,0.05));a.state="逃走";a.goal=a.p+normalize(a.p-hunter.p+P(0.001,0))*3
                } else if danger || people.contains(where:{distance(a.p,$0.p)<a.alertRadius}) {
                    a.state="警戒"
                } else if let river,s == .heron,a.energy<0.62 {
                    // Waders search a short stretch or wait at the margin.
                    // A fish hidden in a different bend is not a target.
                    let visible=animals.filter {q in
                        guard q.species == .fish,!deaths.contains(q.id),distance_squared(q.p,a.p)<10 else {return false}
                        return distance(q.p,a.p)<1.1+2.1*river.access(q)
                    }
                    if let q=visible.min(by:{distance_squared($0.p,a.p)<distance_squared($1.p,a.p)}) {
                        a.state="追跡";a.target=q.id;a.goal=q.p
                    } else if rng.r()<0.48 {
                        a.state="待ち伏せ";a.goal=a.p
                    }
                } else if let prey=s.prey,a.energy<0.62, let q=animals.filter({$0.species==prey && (groundRange==nil || $0.p.x*a.p.x>0)}).min(by:{distance($0.p,a.p)<distance($1.p,a.p)}) {
                    a.state="追跡";a.target=q.id;a.goal=q.p
                } else if let g=gifts.last,(groundRange==nil || g.p.x*a.p.x>0),distance(a.p,g.p)<7 {
                    a.goal=g.p;a.state="採食"
                } else if age<s.maturity/3,let mom=animals.first(where:{$0.id==a.mother}) {
                    a.goal=mom.p+P(0.31,0.12);a.state="親を追う"
                } else if a.female && age>=s.maturity && tick>a.ready && a.due==0 && breeding && water>4 && a.energy>0.52 && rng.r()<0.3+0.45*habitat,
                          let mate=animals.first(where:{$0.species==s && !$0.female && tick-$0.born>=s.maturity && $0.energy>0.36 && !deaths.contains($0.id) && (nesting == nil || s != .sparrow || !isNestBusy($0.id)) && (groundRange==nil || $0.p.x*a.p.x>0) && $0.branch==a.branch && $0.patch==a.patch && (s != .butterfly || !isolated || $0.bankID==a.bankID)}) {
                    a.goal=mate.p;a.state="求愛"
                    if distance(a.p,mate.p)<1.35 && ((s != .butterfly && a.patch==nil) || rng.r()<Divergence.compatibility(a,mate)) {
                        a.mate=mate.id;a.due=tick+s.gestation
                    }
                } else if action==0 || a.energy<0.55+0.14*a.temper.x {
                    a.state="採食";a.goal=a.p
                }
                if a.state=="探索" && a.temper.y>0.68,let peer=animals.first(where:{$0.id != a.id && $0.species==s && distance($0.p,a.p)<5}) {a.goal=peer.p+P(0.38,0.31)}
                if s == .butterfly {
                    if a.state=="探索" || a.state=="警戒" {
                        let side:Float=isolated ? (a.bankID==1 ? -1:1):(rng.r()<0.5 ? -1:1)
                        a.goal=P(3*side,rng.r(3,18))
                    }
                    if isolated {a.goal.x=a.bankID==1 ? -3:3}
                }
                if s == .sparrow && era>=3 && habitat<0.45 { a.goal=P(-3,rng.r(6,23)) }
            }
            if a.target>0,let prey=animals.first(where:{$0.id==a.target}),!deaths.contains(prey.id) {
                a.goal=prey.p
                if distance(a.p,prey.p)<(s == .heron ? 0.79:0.48) {
                    count.attacks+=1
                    let cover:Bool
                    if riverLife && s == .heron {cover=false}
                    else if landscape != nil {
                        // Fish shelter along the outer bank, and hares in
                        // thicker ground cover away from open river flats.
                        cover=prey.species == .hare ? abs(prey.p.x)>25.5 || abs(prey.p.y)>24.8
                            : prey.p.y>21 || abs(prey.p.x-stream(prey.p.y))>0.97
                    } else {cover=prey.species == .hare ? (prey.p.x < -17 && prey.p.y>32) : prey.p.y>21}
                    let background=substrate ?? (rain ? 0.29:0.51)
                    let contrast=abs((prey.genes?[0] ?? 0.5)-background)
                    let chance:Float
                    if let river,s == .heron {
                        chance=0.24*(1+0.32*river.low)*river.access(prey)
                    } else {chance=s == .heron ? 0.24:0.09+contrast*0.51}
                    if !cover && rng.r()<chance {
                        deaths.insert(prey.id);a.energy=min(1,a.energy+0.375);count.caught+=1
                        lastKill=prey.p;killTick=frame;a.state="捕食"
                    }
                    a.target=0;a.next=frame+36;a.goal=a.p
                }
            }
            if let patch=a.patch {
                let divide:Float=s == .fish ? 13:10.5
                a.goal.y=patch==0 ? min(divide-0.65,a.goal.y):max(divide+0.65,a.goal.y)
            }
            let startPoint = a.p
            let priorHeading = a.heading
            var seat: Float?
            var obstacle: Float = 0
            if a.flight != nil {
                a.goal = SparrowFlight.landing(a.goal)
                if a.perch == nil && a.state == "休息" && !newborns.isEmpty {
                    seat = a.choosePerch(animals + newborns)
                } else {
                    seat = a.choosePerch(animals)
                }
                obstacle = a.allowSpace(people, animals, seat != nil)
            }
            let targetPoint = a.flight == nil ? a.goal : SparrowFlight.guide(a.p, a.goal)
            let d=targetPoint-a.p
            if length(d) > (targetPoint == a.goal && seat == nil ? 0.14 : 0.001) {
                let target=atan2(d.x,d.y)
                a.heading+=atan2(sin(target-a.heading),cos(target-a.heading))*0.46
                a.pace=s.speed*(a.state=="逃走" || a.state=="追跡" ? 1.6:1)
                if riverLife && s == .heron && a.state=="追跡" {a.pace=0.67}
                a.p+=normalize(d)*min(length(d),a.pace*0.1);a.phase+=a.pace*0.77
            } else {a.pace=0}
            if let groundRange {
                a.p=groundRange.bankPoint(a.p,side:startPoint.x)
                a.goal=groundRange.bankPoint(a.goal,side:startPoint.x)
                if distance_squared(a.p,startPoint)<0.00003 && a.pace>0 {
                    a.pace=0;a.next=min(frame+3,a.next)
                }
            } else if s == .hare || s == .fox { a.p=simd_clamp(a.p,P(-30,32.24),P(-4,34.6)) }
            if s == .fish || s == .heron {
                a.p.y=max(2.3,min(28,a.p.y))
                let edge:Float=s == .fish ? 1.16:1.62
                a.p.x=max(stream(a.p.y)-edge,min(stream(a.p.y)+edge,a.p.x))
            }
            if a.flight != nil {
                let remaining = distance(a.p, targetPoint) + distance(targetPoint, a.goal)
                a.flight?.rise(a.pace > 0, remaining, a.heading - priorHeading, Float(frame) * 0.1, a.id, obstacle, seat)
                a.steer(from:startPoint,people:people,flock:animals)
            }
            a.p=simd_clamp(a.p,P(repeating:-34),P(repeating:34))
            animals[j]=a
        }
        if !deaths.isEmpty { animals.removeAll{deaths.contains($0.id)} }
        animals+=newborns
        if nesting != nil {
            stepNesting(frame:frame,tick:tick,day:day,month:month,rain:rain,wind:wind,
                        water:water,temperature:temperature,danger:danger,people:people,
                        lots:lots,camp:camp,seed:seed,isNatural:landscape != nil,span:span)
        }
        if elapsed && tick%1200==0 {
            surveyHabitats(tick)
            trends.append([tick,count.births,count.caught,count.starved,count.aged]+Species.allCases.map{ species in animals.filter{$0.species==species}.count })
            if trends.count>20 {trends.removeFirst()}
        }
    }
}

// The reserve has permeable edges. A healthy stream may receive a school
// from upstream, mammals disperse through forest margins, and flying
// visitors follow the season. Record immigrants separately from offspring.
// Never assign them IDs, ancestors or extinct branches from local stocks.
extension Ecology {
    mutating func disperse(_ range:WildRange,_ age:Int,_ habitat:Float,_ water:Float,_ heat:Float,
                           _ danger:Bool,_ flights:Bool,riverLife:Bool=false,riverWater:Float=7) {
        guard !danger,habitat>0.23,water>2,age>0,age%80==0 else {return}
        if riverLife {riverArrivals(age,habitat,riverWater,heat)}
        guard age%(80*14)==0 else {return}
        var numbers=Array(repeating:0,count:Species.allCases.count)
        for a in animals {numbers[a.species.rawValue]+=1}
        for s in Species.allCases {
            if riverLife && s == .fish {continue}
            let n=numbers[s.rawValue]
            let threshold=[5,2,9,2,5,8,6,3][s.rawValue]
            guard n<threshold else {continue}
            let suitability:Float
            switch s {
            case .fish: suitability=sat(plankton/40)*sat(water/11)
            case .heron: suitability=sat(Float(numbers[Species.fish.rawValue]-3)/9)
            case .fox: suitability=sat(Float(numbers[Species.hare.rawValue]-2)/9)
            case .hare: suitability=sat(grass/39)
            case .butterfly: suitability=smooth(7,18,heat)*sat((divergence?.nectar.x ?? 0)/6)
            case .firefly: suitability=smooth(13,22,heat)*sat(water/16)
            case .bat: suitability=smooth(1,11,heat)
            case .sparrow: suitability=0.8
            }
            let chance = (0.31+habitat*0.35)*suitability*(1-Float(n)/Float(threshold))
            guard rng.r()<chance else {continue}
            let side:Float=rng.r()<0.5 ? -1:1
            let group = s == .fish ? 5:s == .fox || s == .heron ? 1:3
            for _ in 0..<min(group,s.capacity-n) {
                let p:P
                switch s {
                case .hare,.fox: p=range.bankPoint(P(side*rng.r(29,31),rng.r(-24,27)),side:side)
                case .fish: let z=rng.r(2.4,4.7);p=P(stream(z)+rng.r(-1,1),z)
                case .heron: let z=rng.r(23,27);p=P(stream(z)-1.41,z)
                case .butterfly: p=P(3.04*side,rng.r(15.1,18))
                default: p=location(s)
                }
                serial+=1
                let progress=Int(rng.r(0.55,1.27)*Float(s.maturity))
                var a=Critter(id:serial,species:s,female:rng.r()<0.5,p:p,goal:p,born:age-progress,personality:rng.r())
                if s == .fish && channel != nil {a.patch=0}
                if s == .butterfly {a.bankID=side<0 ? 1:0}
                if s == .sparrow && flights {a.startFlightPath()}
                a.genes=stock?.birth(serial,s.rawValue,a.born)
                animals.append(a)
                count.arrivals=(count.arrivals ?? 0)+1
            }
        }
    }

    // Fish can enter from either end of a connected reach. A divided
    // channel still separates the stocks. No ancestry is inherited here.
    private mutating func riverArrivals(_ age:Int,_ habitat:Float,_ water:Float,_ heat:Float) {
        let river=RiverReach(water)
        guard river.connected>0,plankton>0 else {return}
        let top=rng.r()<0.5
        let patch:Int?=channel==nil ? nil:(top ? 1:0)
        let n=animals.filter{$0.species == .fish && $0.patch==patch}.count
        let cap=patch==nil ? Species.fish.capacity:19
        let space=sat(1-Float(n)/Float(cap))
        let suitable=river.connected*sat(plankton/40)*(0.41+0.59*smooth(1,14,heat))
        // Replace the fortnightly five-fish draw with smaller movements.
        // At full connectivity and low density, conserve expected flux.
        let chance=(0.31+habitat*0.35)*suitable*space*space*(5.0/28)
        guard rng.r()<chance else {return}
        let z:Float=top ? 27.4:2.9
        let edge=rng.r(-0.78,0.78)
        let group=min(cap-n,1+Int(rng.r(0,3)))
        for j in 0..<group {
            let p=RiverReach.station(edge+rng.r(-0.14,0.14),z+Float(j)*(top ? -0.27:0.27),patch)
            let progress=Int(rng.r(0.55,1.27)*Float(Species.fish.maturity))
            serial+=1
            var a=Critter(id:serial,species:.fish,female:rng.r()<0.5,p:p,goal:p,born:age-progress,personality:rng.r())
            a.patch=patch
            a.genes=stock?.birth(serial,Species.fish.rawValue,a.born)
            animals.append(a)
            count.arrivals=(count.arrivals ?? 0)+1
        }
    }

    mutating func leaveBuildingSites(_ range:WildRange) {
        for j in animals.indices where animals[j].species == .hare || animals[j].species == .fox {
            let p=animals[j].p
            let safe=range.bankPoint(p,side:p.x)
            if safe != p {
                animals[j].p=safe;animals[j].goal=safe;animals[j].next=0
            }
        }
    }
}

// The river store in Atmosphere is in basin units. Its outflow increases
// above 6. Here it is an index of connectivity and current, never a depth
// in metres. In the render coordinates water travels towards decreasing z.
struct RiverReach {
    let low,high,connected,dry:Float
    init(_ river:Float) {
        dry=1-smooth(0.4,1.35,river)
        low=1-smooth(0.6,3.8,river)
        high=smooth(6,8,river)
        connected=smooth(0.4,3.8,river)
    }
    // Signed distance from the centreline. The gravel and rock reach ends
    // near z=12. Ribbon weed grows in bands outside the fastest current.
    static func offset(_ p:P)->Float {p.x-stream(p.y)}
    static func station(_ x:Float,_ z:Float,_ patch:Int?)->P {
        let y=max(patch==1 ? 13.65:2.3,min(patch==0 ? 12.35:28,z))
        return P(stream(y)+max(-1.16,min(1.16,x)),y)
    }
    func cover(_ p:P)->Float {
        let fringe=smooth(0.42,0.89,abs(Self.offset(p)))
        let bankShade=smooth(0.58,1.03,bank(p))
        return fringe*(0.52+0.48*bankShade)*(1-smooth(26.2,27.2,p.y))*(1-0.88*low)
    }
    // A low margin offers little protection once the river recedes.
    // There is still some chance of a successful strike in weed or shade.
    func access(_ fish:Critter)->Float {
        let dive=smooth(0.046,0.116,fish.validSwimDepth ?? 0.046)
        return (1-0.71*cover(fish.p))*(1-0.59*dive)*(1-0.16*high)
    }
    func production(_ habitat:Float,_ fertility:Float,_ warmth:Float)->Float {
        let season:Float=0.34+0.66*smooth(1,16,warmth)
        return (0.18+habitat*0.13)*fertility*connected*(1.10-0.24*high)*season
    }
    // Leave room beyond the riffles for a close view along the stream.
    // In the open pool the water column is clear to a greater depth.
    static func limit(_ p:P)->Float {
        let middle=1-smooth(0.18,0.55,abs(offset(p)))
        return 0.064+0.032*middle+smooth(14,15,p.y)*(0.036+0.006*middle)
    }
    struct Neighbour {
        let id:Int,p:P,patch:Int?
    }
    func shoal(_ animals:[Critter])->[Neighbour] {
        animals.compactMap {a in
            a.species == .fish ? Neighbour(id:a.id,p:a.p,patch:a.patch):nil
        }
    }
    // Compare the two reachable turns along the channel. Projecting a
    // straight flight onto the bank otherwise traps whole shoals in corners.
    func escape(_ a:Critter,from hunter:P)->P {
        let side:Float=Self.offset(a.p)>Self.offset(hunter) ? 1:-1
        let margin:Float=side*(0.93-0.64*low)
        let upstream=Self.station(margin,a.p.y+1.46,a.patch)
        let downstream=Self.station(margin,a.p.y-1.46,a.patch)
        func score(_ p:P)->Float {
            let room=min(1,abs(p.y-a.p.y))
            if room<0.18 && distance_squared(p,a.p)<0.09 {return -1}
            return distance(p,hunter)+0.74*room+0.36*cover(p)
        }
        return score(upstream)>score(downstream) ? upstream:downstream
    }
    func neighbour(_ a:Critter,_ school:[Neighbour])->Neighbour? {
        var best:Neighbour?,d:Float=2.56
        for other in school where a.id != other.id && a.patch==other.patch {
            let gap=distance_squared(other.p,a.p)
            if gap<d {best=other;d=gap}
        }
        return best
    }
    func decide(_ a:inout Critter,_ frame:Int,_ tick:Int,_ span:Int,_ night:Bool,_ breeding:Bool,
                _ cold:Bool,_ danger:Bool,_ habitat:Float,_ water:Float,_ gift:Event?,
                _ peer:Neighbour?,_ animals:[Critter],_ deaths:Set<Int>,_ rng:inout RNG) {
        a.next=frame+Int(span>=600 ? rng.r(5,13):rng.r(16,44))
        a.target=0
        let delta=Self.offset(a.p)
        let side:Float=delta<0 ? -1:1
        let refuge=side*(rng.r(0.68,1.04)-low*0.60)
        let size=a.size(tick)
        if night {
            a.state="休息"
            a.goal=Self.station(refuge,a.p.y,a.patch)
            return
        }
        let alert=a.alertRadius*(0.70-0.19*cover(a.p))
        var nearest:P?,radius=alert*alert
        for bird in animals where bird.species == .heron && !deaths.contains(bird.id) {
            let d=distance_squared(bird.p,a.p)
            if d<radius {nearest=bird.p;radius=d}
        }
        if let hunter=nearest {
            a.memory=simd_min(V(repeating:0.27),(a.memory ?? .zero)+V(0,0,0.05))
            a.state="逃走";a.goal=escape(a,from:hunter)
            a.next=min(a.next,frame+13)
        } else if danger || (high>0.36 && rng.r()<high*(1.23-0.47*size)) {
            a.state=danger ? "警戒":"流れを避ける"
            a.goal=Self.station(refuge,a.p.y+rng.r(-0.52,0.42),a.patch)
        } else if low>0.4 && rng.r()<low && abs(delta)>0.38 {
            a.state="深みへ";a.goal=Self.station(refuge,a.p.y+rng.r(-0.7,0.7),a.patch)
        } else if let gift,distance(a.p,gift.p)<7 {
            a.state="採食";a.goal=Self.station(Self.offset(gift.p),gift.p.y,a.patch)
        } else if a.female && breeding && a.due==0 && tick>a.ready && tick-a.born>=Species.fish.maturity,
                  a.energy>0.52 && water>4 && rng.r()<0.3+0.45*habitat,
                  let mate=animals.filter({$0.species == .fish && !$0.female && !deaths.contains($0.id) &&
                      $0.patch==a.patch && $0.branch==a.branch && tick-$0.born>=Species.fish.maturity && $0.energy>0.36})
                    .min(by:{distance_squared($0.p,a.p)<distance_squared($1.p,a.p)}) {
            a.goal=mate.p;a.state="求愛"
            if abs(delta)<0.76 && high<0.8 && distance(a.p,mate.p)<1.35 &&
                (a.patch==nil || rng.r()<Divergence.compatibility(a,mate)) {
                a.mate=mate.id;a.due=tick+Species.fish.gestation
                a.state="産卵"
            }
        } else if a.energy<0.52+0.15*a.temper.x || rng.r()<0.16+0.22*(1-a.energy) {
            // Feed while holding station against the current. Smaller fish
            // and fish in high flow forage nearer the slow margins.
            a.state="採食"
            let x:Float=0.63-0.37*size+0.29*high
            let lane=min(1.06,x+rng.r(-0.13,0.35))*(1-0.62*low)
            a.goal=Self.station(side*lane,a.p.y+rng.r(-0.21,0.21),a.patch)
        } else if cold || high>0.5 {
            a.state=cold ? "深みへ":"流れを避ける"
            a.goal=Self.station(refuge,a.p.y+rng.r(-0.23,0.23),a.patch)
        } else if let peer,rng.r()<0.43+0.30*a.temper.y {
            a.state="群泳"
            let beside:Float=delta<Self.offset(peer.p) ? -1:1
            a.goal=Self.station(Self.offset(peer.p)+beside*0.21,peer.p.y+rng.r(-0.36,0.36),a.patch)
        } else {
            a.state="探索"
            // A short exploratory excursion turns back at the end of
            // the reach. Clamping the destination piles up visits there.
            let x=rng.r(-0.94,0.94)
            let z=a.p.y+rng.r(-2.7,2.7)
            let bound=Self.station(x,z,a.patch).y
            a.goal=Self.station(x,2*bound-z,a.patch)
        }
    }
    func swim(_ a:inout Critter,_ tick:Int,_ peer:Neighbour?) {
        let size=a.size(tick),flight=a.state=="逃走"
        let holding=a.state=="休息" || a.state=="採食"
        let bend=0.312*cos(a.p.y*0.26)+0.176*cos(a.p.y*0.55)
        let dz=a.goal.y-a.p.y
        let dx=Self.offset(a.goal)-Self.offset(a.p)
        let d=P(dx+bend*dz,dz)
        let speed:Float=(flight ? 1.02:holding ? 0.19:0.48)*(0.56+size*0.44)
        let gap=length(d)
        var step=d*min(0.68,speed*0.1/max(gap,0.001))
        // Brake on approach. A legacy shoal may occupy exactly one
        // point on the bank. Fan out according to individual variation
        // until the nearest neighbour gives us a separation direction.
        if let peer {
            let away=a.p-peer.p
            let clearance:Float=0.10+0.082*size
            let other=length(away)
            if other<clearance {
                let axis:P
                if other>0.0001 {axis=away/other}
                else {
                    let angle=tau*a.personality+Float(a.id%360),offset=Self.offset(a.p)
                    var x=sin(angle),z=cos(angle)
                    if abs(offset)>1.1 {x=offset>0 ? -abs(x):abs(x)}
                    if a.p.y<2.4 || a.p.y>27.9 {z=a.p.y>13 ? -abs(z):abs(z)}
                    axis=P(x,z)
                }
                step+=axis*(max(0,-dot(step,axis))+0.29*(clearance-other))
            }
        }
        let move=length(step)
        let next=a.p+step*min(1,speed*0.1/max(move,0.001))
        // Steer away from the divide. At the transition a resident may
        // already be inside its buffer and must swim out at normal speed.
        let z:Float
        switch a.patch {
        case 0:z=min(next.y,max(12.35,a.p.y))
        case 1:z=max(next.y,min(13.65,a.p.y))
        default:z=next.y
        }
        let p=Self.station(Self.offset(next),z,nil)
        let actual=p-a.p
        let heading=length_squared(actual)>0.00001 ? atan2(actual.x,actual.y):atan(bend)
        a.heading+=atan2(sin(heading-a.heading),cos(heading-a.heading))*(flight ? 0.69:0.43)
        a.p=p;a.pace=length(actual)*10
        a.phase+=a.pace*0.77
        let deeper=flight || a.state=="休息" || a.state=="深みへ" || a.state=="流れを避ける"
        let top:Float=0.034+0.020*size
        let maxDepth=Self.limit(p)
        let target:Float=deeper ? maxDepth:top+(maxDepth-top)*(0.12+0.36*a.personality)
        let depth=a.validSwimDepth ?? top
        a.swimDepth=min(maxDepth,depth+(target-depth)*(flight ? 0.38:0.11))
    }
}

extension Critter {
    func fishScale(_ tick:Int)->Float {
        size(tick)*(genes.map{0.93+0.14*$0[2]} ?? 1)
    }
    static func validDepth(_ value:Float)->Bool {value.isFinite && (0.03...0.15).contains(value)}
    var validSwimDepth:Float? {
        guard species == .fish,let swimDepth,Self.validDepth(swimDepth) else {return nil}
        return swimDepth
    }
}
extension World {
    var validRiverDepths:Bool {
        ecology.animals.allSatisfy {a in
            a.swimDepth==nil || (socialStart != nil && a.validSwimDepth != nil)
        }
    }
}
