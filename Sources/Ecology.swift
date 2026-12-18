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
    mutating func step(_ frame:Int,_ day:Float,_ month:Int,_ rain:Bool,_ water:Float,_ habitat:Float,_ era:Int,_ people:[Person],_ danger:Bool,_ gifts:[Event],_ temperature:Float,_ ageTick:Int?=nil,_ elapsed:Bool=true,_ landscape:WildRange?=nil,_ soilWetness:Float?=nil,_ lots:[Lot]?=nil,_ camp:Int?=nil,_ seed:UInt64=0,_ wind:Float=0,_ span:Int=1) {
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
        let second=elapsed && tick%10==0
        if second {
            if let wet=soilWetness {
                let moist=0.18+1.12*smooth(0.08,0.72,wet)
                let riverOk=0.25+0.85*sat(water/22)
                let gain=(0.023+habitat*0.06)*moist
                divergence!.nectar=simd_min(P(repeating:16),divergence!.nectar+P(repeating:gain))
                let dryLoss:Float=wet<0.22 ? (0.22-wet)*0.48:0
                grass=max(4,min(90,grass+(0.093+habitat*0.14)*fertility*moist-dryLoss+subsidy))
                plankton=max(4,min(110,plankton+(0.18+habitat*0.13)*fertility*riverOk+subsidy))
            } else {
                let gain=(0.023+habitat*0.06)*(rain ? 1.2:1)
                divergence!.nectar=simd_min(P(repeating:16),divergence!.nectar+P(repeating:gain))
                grass=min(90,grass+(0.093+habitat*0.14)*fertility*(rain ? 1.35:1)+subsidy)
                plankton=min(110,plankton+(0.18+habitat*0.13)*fertility+subsidy)
            }
        }
        var deaths=Set<Int>(), newborns=[Critter]()
        for j in animals.indices {
            var a=animals[j]
            if deaths.contains(a.id){ continue }
            let s=a.species, age=tick-a.born
            let groundRange=(s == .hare || s == .fox) ? landscape:nil
            if age>=s.lifespan { deaths.insert(a.id);count.aged+=1;continue }
            if a.energy<=0 { deaths.insert(a.id);count.starved+=1;continue }
            let breeding=month < 10 && month>=1 && temperature>2
            if a.due>0 && tick>=a.due {
                let litter=s == .hare ? (rng.r()<0.58 ? 1:rng.r()<0.75 ? 2:rng.r()<0.75 ? 3:4):s == .fish ? 4:2
                let subdivided=a.patch != nil
                let local=s == .butterfly && isolated || subdivided
                let existing=animals.filter{$0.species==s && (!local || ($0.bankID==a.bankID && $0.patch==a.patch))}.count+newborns.filter{$0.species==s && (!local || ($0.bankID==a.bankID && $0.patch==a.patch))}.count
                let cap = (nesting != nil && s == .sparrow && a.nestID != nil) ? max(s.capacity, 16) : s.capacity
                for _ in 0..<min(litter,max(0,(subdivided ? (s == .fish ? 19:7):local ? 13:cap)-existing)) where a.energy>0.21 && water>0 {
                    serial+=1
                    var p=a.p+P(rng.r(-0.21,0.21),rng.r(-0.19,0.19))
                    if let groundRange {p=groundRange.bankPoint(p,side:a.p.x)}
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
                if landscape != nil && a.state=="休息" {
                    a.energy-=cost*(temperature<4 ? 0.16:0.37)
                } else { a.energy-=cost }
                if a.state=="採食" {
                    a.memory=(a.memory ?? .zero)*0.988
                    if s == .hare && grass>=0.1 {grass-=0.1;a.energy+=0.012}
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
            if frame>=a.next {
                a.next=frame+Int(rng.r(15,49))
                let hidden=(s == .bat || s == .firefly) ? !night:night && s != .fox && s != .hare
                let controls:[Float]=[1,1-a.energy,sat(1-water/20),1-habitat,Float(age)/Float(s.lifespan),a.temper.y,1,rain ? 1:0,gifts.isEmpty ? 0:1,0,danger ? 1:0,night ? 1:0]
                let action=Policy.shared.sample(Policy.shared.trip,controls,&rng,a.temper)
                a.target=0;a.state="探索"
                if let groundRange {
                    let roam:Float=s == .hare ? 6.8:14
                    let offset=P(rng.r(-roam,roam),rng.r(-roam,roam))
                    a.goal=groundRange.bankPoint(a.p+offset,side:a.p.x)
                } else {a.goal=location(s)}
                if hidden || (rain && s == .butterfly) || (temperature<4 && s == .bat) {
                    a.state="休息";a.goal=s == .bat ? P(31,7):a.p
                } else if let predator=s.predator, let hunter=animals.first(where:{$0.species==predator && distance(a.p,$0.p)<a.alertRadius}) {
                    a.memory=simd_min(V(repeating:0.27),(a.memory ?? .zero)+V(0,0,0.05));a.state="逃走";a.goal=a.p+normalize(a.p-hunter.p+P(0.001,0))*3
                } else if danger || people.contains(where:{distance(a.p,$0.p)<a.alertRadius}) {
                    a.state="警戒"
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
                    if landscape != nil {
                        // Fish shelter along the outer bank, and hares in
                        // thicker ground cover away from open river flats.
                        cover=prey.species == .hare ? abs(prey.p.x)>25.5 || abs(prey.p.y)>24.8
                            : prey.p.y>21 || abs(prey.p.x-stream(prey.p.y))>0.97
                    } else {cover=prey.species == .hare ? (prey.p.x < -17 && prey.p.y>32) : prey.p.y>21}
                    let background=substrate ?? (rain ? 0.29:0.51)
                    let contrast=abs((prey.genes?[0] ?? 0.5)-background)
                    let chance:Float=s == .heron ? 0.24:0.09+contrast*0.51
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
                           _ danger:Bool,_ flights:Bool) {
        guard !danger,habitat>0.23,water>2,age>0,age%(80*14)==0 else {return}
        var numbers=Array(repeating:0,count:Species.allCases.count)
        for a in animals {numbers[a.species.rawValue]+=1}
        for s in Species.allCases {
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
