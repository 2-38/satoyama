import Foundation
import simd

let eras=["山里","農村","宿場町","工業・電化","現代都市"]
let actions=["鑑賞","食べ物","水","解体","隕石","天気"]
func stream(_ z:Float)->Float { 1.2*sin(z*0.26)+0.32*sin(z*0.55) }
func bank(_ p:P)->Float { abs(p.x-stream(p.y))+0.13*sin(p.y*1.7) }
func ground(_ p:P)->Float {
    let r=max(abs(p.x),abs(p.y))
    let hill=smooth(30.7,34,r)*(1-smooth(34,36,r))*(0.59+0.38*sin(p.x*0.72)+0.3*cos(p.y*0.59))
    let pond=bank(p)-0.76*smooth(26,29,abs(p.y))+0.45*pow(max(0,abs(p.y)-30),2)
    let w=max(smooth(1.38,2.48,pond),smooth(31.2,33.74,abs(p.y)))
    return -0.42+w*(0.98+hill)+0.026*sin(p.x*2)*cos(p.y*1.1)
}
func bridge(_ p:P)->Bool { abs(p.y)<1.25 && abs(p.x)<3.4 }
func floorY(_ p:P)->Float { max(abs(p.x),abs(p.y))>36 ? Cone.height(p)+0.16:bridge(p) ? 0.68-0.009*p.x*p.x : ground(p) }
func pos(_ p:P)->V { V(p.x,floorY(p),p.y) }
func lotCenter(_ j:Int)->P {
    // The first two blocks straddle the stream, subsequent lots grow outward.
    let k=j%12
    return P((j%2==0 ? 1 : -1)*Float(8+9*(j/12)),Float(5+10*(k/4))*(k%4<2 ? -1:1))
}
enum Use:Int,Codable { case vacant,home,farm,shop,mill,flat,tower }
enum HomeStyle:Int,Codable,CaseIterable {
    case thatch=1, tile, modern, twoStorey
    var label:String {
        switch self {
        case .thatch: return "茅葺きの家"
        case .tile: return "瓦屋根の家"
        case .modern: return "平屋住宅"
        case .twoStorey: return "二階建て住宅"
        }
    }
}
// Residents keep their address and their beds while one part of a house
// is rebuilt. This is separate from construction on an empty parcel.
struct HomeRenewal:Codable,Equatable {
    var target:HomeStyle
    var days:Int
    var remaining:Int
    var progress:Float {sat(1-Float(remaining)/Float(max(1,days)))}
}
struct Lot:Codable {
    var use:Use = .vacant
    var plan:Use = .vacant
    var damage=0
    var work=0
    var moisture:Float?
    var homeStyle:HomeStyle?
    var renewal:HomeRenewal?
    var homeSince:Int? // elapsed day of completion, unknown for inherited stock
    func resolvedHomeStyle(first:Bool,rng:inout RNG)->HomeStyle {
        // Keep the original draw even when a plan now names the roof.
        let cottage=first || rng.r()<0.65
        return homeStyle ?? (cottage ? .thatch:.tile)
    }
    var key:Int { use.rawValue*100+plan.rawValue*10+(damage>0 ? 1:0)+(work>0 ? 2:0) }
}
struct Event:Codable { var tick,kind:Int; var p:P; var name:String?; var agreement:Agreement?; var branchID:Int?; var recipient:String?; var rim:Bool?; var cupReturn:Bool?; var span:Int?; var sculpt:SculptOp? }
struct Person:Codable {
    var species:Int // 0 villagers, 1 dogs, 2 cats
    var p:P
    var goal:P
    var heading:Float=0, gait:Float=0, pace:Float=0, hunger:Float=0.3, thirst:Float=0.2
    var trait:Float=0.5, experience:Float=0
    var next=0, flee=0
    var crossing:Float?
    var trip:Int?, travel:Float?
    var pet:Companion?
    var identity:Int?, assignment:Int?
    var waterSource:String?
    var atCup:BowlVisit?
    var intent="散歩"
    var visitID:Int?,nearSince:Int?
    var passage:Doorway?
    var detour:StreetPass?
}
struct Sip:Codable {
    let request,actor:String
    let tick:Int
    let before:Float
    var after:Float
    var selected:Bool?
}
extension Person {
    var actorKey:String? {
        if let id=identity,species==0 {return "person:"+String(id)}
        if let id=pet?.id,species != 0 {return "pet:"+String(id)}
        return nil
    }
}
struct World:Codable {
    var season:Season?
    var waterLedger:WaterLedger?
    var sips:[Sip]?
    var bonds:[String:Int]?
    var memory:[Agreement]?
    var council:Agreement?
    var districts:[District]?
    var lifeStart:Int?
    // Version 13 changes decisions, routes and river dynamics. On a replay
    // this is set only by the recorded event, never from the current version.
    var socialStart:Int?
    var wagtails:Wagtails?
    var lineage:Lineage?
    var kennel:Kennel?, fisher:Kingfisher?
    var ecology=Ecology()
    var atmosphere:Atmosphere?=Atmosphere()
    var community=Community()
    var setting=Setting(), reservoir=Reservoir(), ferry=Ferry(), earthRNG=RNG(), hazards=[Hazard]()
    var tick=0, rng=RNG(), lots=Array(repeating:Lot(),count:36)
    var food:Float=35, water:Float=38, tech:Float=0
    var era=0, population=4, rain=false
    var habitat:Float=0.8, priority=0
    var people=[Person](), effects=[Event](), gifts=[Event]()
    var impactCraters: [ImpactCrater]?
    var terrainSculpt: TerrainSculpt?
    var hour:Float {
        if let origin=setting.origin,let season {
            return Float((origin.time+season.elapsed)%Season.day)/Float(Season.hour)
        }
        return (Float(tick%2400)/100+8.0).truncatingRemainder(dividingBy:24)
    }
    var day:Int { if let season {return season.days+1};return (tick+800)/2400+1 }
    var seconds:Float { Float(tick)*0.1 }
    var housing:Int { lots.reduce(0){$0+$1.use.beds} }
    init(seed:UInt64=81,setting:Setting=Setting()){
        ecology=Ecology(seed:seed);community=Community(setting.terrain);self.setting=setting;self.setting.seed=seed;earthRNG.seed=seed ^ 1031
        rng.seed=seed
        if setting.sparrowVersion != nil { ecology.startFlightPaths() }
        if (setting.sparrowVersion ?? 0) >= 2 { ecology.enableNesting(seed: setting.seed) }
        if let origin=setting.origin {
            season=Season(origin)
            ecology.openWoodland(seed:seed,coast:setting.coastline)
            population=0;food=0;water=0;habitat=0.96
            return
        }
        lots[0].use = .home; lots[1].use = .home; lots[2].use = .farm
        for j in 0..<9 { spawn(j<4 ? 0 : j%2+1) }
        familyLife()
    }
    mutating func spawn(_ species:Int) {
        let p=P(rng.r(3.5,11),rng.r(-1.45,1.45))*(people.count%3==2 ? -1:1)
        let entry = Walkway.project(p,era)
        // Newcomers are added after the birds have steered this tick.
        let start = tick > 0 && setting.sparrowVersion != nil ? spaceAtEntry(entry) : entry
        people.append(Person(species:species,p:start,goal:p,heading:rng.r(0,tau),hunger:rng.r(0.1,0.7),trait:rng.r()))
    }
    mutating func act(_ e:Event) {
        if e.kind == Self.sculptEventKind { applySculpt(e); return }
        if let kind = DisasterKind(rawValue: e.kind) { startSandboxDisaster(e, kind); return }
        if e.kind==20 {
            beginSocialLife()
            return
        }
        if e.kind==19 {beginResidentLives();return}
        if e.kind==18 {startHousing();return}
        if e.kind==17 {
            setting.sparrowVersion=2
            if ecology.animals.contains(where:{$0.species == .sparrow && $0.flight == nil}) {
                ecology.startFlightPaths(resuming:seconds)
            }
            ecology.enableNesting(seed:setting.seed)
            return
        }
        if e.kind==16 {enableWaterworks();return}
        if e.kind==15 {enableHydrology();return}
        if e.kind==14 {season?.households=1;return}
        if e.kind==13 {
            if let n=e.span,(1...Season.pulse).contains(n) {season?.span=n}
            return
        }
        if e.kind==12 { setting.sparrowVersion=1;ecology.startFlightPaths(resuming:seconds);return }
        if e.kind==11 {setting.streetVersion=2;return}
        if e.kind==10 {council=e.agreement;return}
        if e.kind==9,let n=e.name {
            if e.branchID==nil || e.branchID==ecology.divergence?.branch?.id {ecology.divergence?.branch?.name=n}
            else if e.branchID==ecology.channel?.branch?.id {ecology.channel?.branch?.name=n}
            else if e.branchID==ecology.meadow?.branch?.id {ecology.meadow?.branch?.name=n}
            return
        }
        if e.kind==5 { rain.toggle();atmosphere?.override=rain ? 48:-48; return }
        effects.append(e)
        if e.kind<=2 {
            if e.kind==1 { food+=14 } else { addWater(17,kind:.gift);reservoir.soil+=0.75;atmosphere?.external+=0.75 }
            gifts.append(e)
        }
        if e.kind==3 {
            impact(e)
            // Paused demolition can be saved before the next simulation
            // tick. Resolve a vanished entrance exactly as in a live step.
            clearDamagedEntrances()
        }
        for j in people.indices { people[j].next=tick }
    }
    mutating func impact(_ e:Event) {
        let meteor=e.kind==4
        var lost=0
        for j in lots.indices {
            let q=simd_max(abs(site(j)-e.p)-P(3.45,3.1),P.zero)
            if length(q) <= (meteor ? 5.2:1.3) && (lots[j].use != .vacant || lots[j].work>0) {
                if lots[j].use != .vacant { lots[j].plan=lots[j].use }
                lots[j].renewal=nil
                lots[j].homeSince=nil
                lots[j].use = .vacant; lots[j].work=0; lots[j].damage=meteor ? 360:180
                lost+=1
            }
        }
        food=max(0,food-Float(lost*6+(meteor ? 10:0)))
        spendWater(Float(lost*5+(meteor ? 8:0)),kind:.hazard,floor:0)
        for j in people.indices where distance(people[j].p,e.p)<(meteor ? 13:7) {
            people[j].flee=tick+65; people[j].next=tick
        }
        if lifeStart != nil {updateAddresses();updateSafety()}
    }
    mutating func economy(){
        if tick%100==0 {
            let damage=lots.contains{$0.damage+$0.work>0}
            let x:[Float]=[1,sat(1-food/55),sat(1-water/55),damage ? 1:0,sat(tech/400),Float(population)/32,1-habitat,rain ? 1:0,gifts.contains{$0.kind==1} ? 1:0,gifts.contains{$0.kind==2} ? 1:0,effects.contains{$0.kind==4} ? 1:0,hour>19 ? 1:0]
            let model=Policy.shared
            priority=model.sample(model.village,x,&rng)
            habitat=sat(habitat+(priority==3 ? 0.19:-0.012*Float(era+1)))
            if priority==0 && water>3 { food+=4; water-=2 }
            if priority==1 { water+=6 }
            if priority==4 && food>5 { food-=1; tech+=2 }
        }
        let farms=lots.filter{$0.use == .farm}.count
        let human=Float(population), productive=Float(min(farms,population/2))
        let wet:Float=rain ? 1.45:1
        let labor:Float=hour<6 || hour>20 ? 0.28:1
        let yield=(0.15+0.36*productive+human*0.019)*labor*wet
        food=min(180,max(0,food+(water>1 ? yield:0.1)-human*0.019))
        water=min(180,max(0,water+(0.23+human*0.027)*wet-human*0.016-productive*0.024))
        let surplus=min(food,water)
        if surplus>6 { tech+=min(1.55,0.66+human*0.046)*labor }
        if era<4 && tech >= [38,125,260,440][era] && population >= [5,8,12,17][era] { era+=1 }
        if tick%300==0 && population<min(26,housing) && surplus>15 {
            population+=1; food-=3; water-=2; spawn(0)
        }
        if tick%500==0 && (surplus<1 || population>housing+4) && population>3 {
            population-=1
            if let j=people.lastIndex(where:{$0.species==0}) { if let id=people[j].identity {lineage?.leave(id,tick,false)};people.remove(at:j) }
        }
        for j in lots.indices {
            if lots[j].damage>0 {
                lots[j].damage=max(0,lots[j].damage-10)
                if lots[j].damage==0 {
                    if craterBlocksLot(j) || sculptBlocksLot(j) { lots[j].plan = .vacant } else { lots[j].work=170 }
                }
                continue
            }
            if lots[j].work>0 && surplus>1 {
                lots[j].work=max(0,lots[j].work-(priority==2 ? 20:10))
                if lots[j].work==0 { lots[j].use=lots[j].plan; lots[j].plan = .vacant }
            }
        }
        guard tick%170==0, surplus>5 else { return }
        let order=[3,12,13,4,5,14,15,6,7,16,17,24,25,8,9,18,19,26,27,10,11,20,21,28,29,22,23,30,31,32,33,34,35]
        let limit=[1,5,13,23,33][era]
        let upgrade=era>=3 && tick%340==0
        let old=order.prefix(limit).first { j in
            let l=lots[j]
            return l.damage+l.work==0 && l.use != .vacant && j != 3 && j != 5 &&
                (era==3 ? (l.use == .shop && j%2==0) : (l.use != .flat && l.use != .tower && j != 12 && j != 13))
        }
        let empty=order.prefix(limit).first { lots[$0].key==0 && !craterBlocksLot($0) && !sculptBlocksLot($0) }
        guard let j=(upgrade ? old:nil) ?? empty ?? (era>=3 ? old:nil) else { return }
        let target:Use
        if era==4 { target=j%3==0 || j%5==0 ? .flat:.tower }
        else if era==3 { target=j%2==0 ? .mill:.flat }
        else if housing<=population+2 || j==3 { target = .home }
        else if era<2 || farms<3 { target = .farm }
        else { target = .shop }
        lots[j]=Lot(plan:target,work:140)
        food-=1; water-=1
    }
    func entrance(_ j:Int)->P {
        let c=site(j<0 ? (season?.camp ?? j):j)
        return c-P(0,c.y>0 ? 3.65:-3.65)
    }
    mutating func decide(_ a:inout Person,_ j:Int) {
        a.waterSource=nil
        a.visitID=nil;a.nearSince=nil
        let houses=lots.indices.filter{ [.home,.flat,.tower].contains(lots[$0].use) }
        let human=resident(a)
        let assigned=a.pet?.home.flatMap{houses.contains($0) ? $0:nil}
        var home=human?.home ?? assigned ?? (houses.isEmpty ? 0:houses[j%houses.count])
        // A house under repair after a disaster cannot shelter its family.
        // Use the same open address for the whole household until resettlement.
        if season?.housingVersion==1,!houses.contains(home),let human {
            home=houses.isEmpty ? -1:houses[human.household%houses.count]
        }
        let refuge=entrance(home)+P(rng.r(-2,2),0)
        a.next=tick+Int(rng.r(90,230))
        let gift=gifts.last(where:{$0.rim != true && distance($0.p,a.p)<15})
        let building=lots.firstIndex(where:{$0.work>0 || $0.damage>0 || $0.renewal != nil})
        let x:[Float]=[1,a.hunger,a.thirst,building==nil ? 0:1,a.experience,a.trait,a.species==0 ? 0:1,rain ? 1:0,gift?.kind==1 ? 1:0,gift?.kind==2 ? 1:0,a.flee>tick ? 1:0,(hour<5 || hour>21) ? 1:0]
        let policy=Policy.shared
        let nature=human?.personality ?? a.pet?.genes.map{simd_clamp($0.temperament+V(a.experience*0.1,0,0),.zero,V(repeating:1))}
        let rhythm=city && a.hunger<0.79 && a.thirst<0.79 && gift==nil && a.flee<=tick ? evening(human):.zero
        let choice=policy.sample(policy.trip,x,&rng,nature,rhythm)
        if a.flee>tick {
            let source=sandboxFlightSource(for:a.p) ?? hazards.last?.p ?? effects.last{
                $0.kind>=3 && DisasterKind(rawValue:$0.kind)==nil
            }?.p ?? .zero
            a.intent="避難"
            a.goal=socialStart==nil ? a.p+normalize(a.p-source+P(0.001,0))*9:clearStreet(a,j,source)
        } else if socialStart != nil,let h=householder(a),windingDown(a,h) {
            a.goal=nightDestination(h,h.home)
            a.intent=lots.indices.contains(h.home) && lots[h.home].use.beds>0 ? "帰宅":"野営地で休む"
        } else if let h=human,h.age(familyTime)<12 {
            let parent=people.first{p in
                guard p.identity.map({h.parents.contains($0)})==true else {return false}
                return p.passage==nil && (!city || (!busyWalking(p) && p.crossing==nil && abs(p.p.x)>5.8))
            }
            if socialStart != nil {a.visitID=parent?.identity}
            a.goal=(parent?.p ?? refuge)+P(0.64,0.08);a.next=tick+13;a.intent=h.age(familyTime)<4 ? "親と一緒":"遊び"
        } else if let g=gift, choice==(g.kind-1) || rng.r()<0.64 {
            if g.kind==2 {a.waterSource=g.name}
            a.intent=g.kind==1 ? "ごはん":"水飲み"; let angle=Float(j%9)*tau/9
            let radius:Float=a.species==0 ? 1.74:0.69
            a.goal=g.p+P(sin(angle),cos(angle))*radius
            a.next=g.tick+180
        } else if let h=human,h.life != nil,gift==nil,
                  let (task,stop,peer)=personalErrand(a,j,h,home,choice,building) {
            a.intent=task;a.goal=stop
            if socialStart != nil {a.visitID=peer}
        } else if choice==3 || (rain && rng.r()<0.62) || (hour<5 || hour>21) && a.species != 2 && (socialStart==nil || a.species != 0) {
            a.intent=rain ? "雨宿り":"休息"; a.goal=refuge
        } else if choice==1 || a.thirst>0.95 {
            a.intent="水飲み"; a.goal=city ? localStop(a,j,home):P(a.p.x>0 ? 4.15:-4.15,round(a.p.y/10)*10)
        } else if choice==0 || a.hunger>0.95 {
            a.intent="ごはん"; a.goal=refuge
        } else if season?.hydrology != nil && a.species==0 && !rain && hour>=6 && hour<=19 &&
                  !(council.map{!$0.complete && (a.identity==$0.meeting.helper || a.identity==$0.meeting.receiver)} ?? false) &&
                  water<36 && (atmosphere?.river ?? 0)>0.8 && rng.r()<0.28 {
            a.intent="水飲み"; a.goal=city ? localStop(a,j,home):P(a.p.x>0 ? 4.15:-4.15,round(a.p.y/10)*10)
        } else if season?.hydrology != nil && a.species==0 && !rain && hour>=6 && hour<=19 &&
                  !(council.map{!$0.complete && (a.identity==$0.meeting.helper || a.identity==$0.meeting.receiver)} ?? false) &&
                  people.filter({$0.species==0 && $0.intent=="畑仕事"}).count < max(2,lots.filter({$0.use == .farm}).count*2),
                  let target=lots.indices.filter({lots[$0].use == .farm && farmMoisture($0)<0.48}).min(by:{farmMoisture($0)<farmMoisture($1)}),
                  (choice==2 || rng.r()<0.18) {
            a.intent="畑仕事"; a.goal=entrance(target)+P(rng.r(-2.2,2.2),0)
        } else if season?.hydrology != nil && a.species==0 && !rain && hour>=6 && hour<=19 &&
                  !(council.map{!$0.complete && (a.identity==$0.meeting.helper || a.identity==$0.meeting.receiver)} ?? false) &&
                  people.filter({$0.species==0 && $0.intent=="畑仕事"}).count < max(2,lots.filter({$0.use == .farm}).count*2),
                  let target=lots.indices.filter({lots[$0].use == .farm && farmMoisture($0)>0.82}).max(by:{farmMoisture($0)<farmMoisture($1)}),
                  (choice==2 || rng.r()<0.14) {
            a.intent="畑仕事"; a.goal=entrance(target)+P(rng.r(-2.2,2.2),0)
        } else if a.species==0, let site=building, choice==2 {
            if let spot=constructionPost(at:site,for:j) {
                a.intent="普請"; a.goal=spot
            } else {
                a.intent="休息"; a.goal=refuge
            }
        } else if a.species != 0 && choice==4 {
            a.intent="ついて行く"
            if socialStart != nil {
                if let q=besideKeeper(a) {a.goal=q}
                else {a.intent="散歩";a.goal=refuge}
            } else if let keeper=a.pet?.keeper,let owner=people.first(where:{$0.identity==keeper}),
               owner.passage==nil,!busyWalking(owner),owner.crossing==nil,abs(owner.p.x)>5.5 {
                a.goal=owner.p+P(0.7,0.1)
            } else if city {
                let nearby=people.filter{$0.species==0 && $0.passage==nil && !busyWalking($0) && abs($0.p.x)>6 && $0.p.x*a.p.x>0}
                a.goal=nearby.isEmpty ? refuge:nearby[j%nearby.count].p+P(a.trait-0.5,0)
            } else {a.goal=people.first(where:{$0.species==0 && $0.passage==nil && distance(a.p,$0.p)>1})?.p ?? refuge}
        } else if choice==4 {
            a.intent="交流"
            let peer=people[Int(rng.r(0,Float(people.count)))]
            if let h=human,h.life != nil,let known=companionForVisit(a,h,family:false) {
                if socialStart != nil {a.visitID=known.identity}
                a.goal=known.p+P(known.p.x<a.p.x ? 0.86:-0.86,0)
            } else if socialStart != nil {
                a.intent="ひと休み";a.goal=refuge
            } else {a.goal=city && busyWalking(peer) ? refuge:peer.p}
        } else {
            let farms=season?.hydrology != nil && a.species==0 && !rain ? lots.indices.filter{lots[$0].use == .farm}:[]
            if !farms.isEmpty && (reservoir.wetTop>0.55 || rng.r()<0.45) {
                let f=farms[Int(rng.r(0,Float(farms.count)))]
                a.goal=entrance(f)+P(rng.r(-2.2,2.2),0)
                a.intent="畑仕事"
            } else {
                let ids=lots.indices.filter{lots[$0].use != .vacant}
                let j=ids.isEmpty ? (season?.camp ?? 0):ids[Int(rng.r(0,Float(ids.count)))]
                a.goal=entrance(j)+P(rng.r(-2.5,2.5),0)
                a.intent=a.species==0 ? (lots[j].use == .farm ? "畑仕事":era>1 ? "通勤":"お使い"):"散歩"
            }
        }
        if socialStart != nil,let m=human {
            if hasObligation(m.id) && a.intent=="交流" {
                a.visitID=nil;a.intent="ひと休み";a.goal=refuge
            } else if gift==nil && !hasObligation(m.id) && a.flee<=tick &&
                      a.intent != "帰宅" && a.intent != "夜の休息" {
                a.next=daytimeLimit(a,m)
            }
        }
        if socialStart != nil,a.species != 0,let t=season,t.span>=600,gift==nil,a.flee<=tick,a.intent != "帰宅" {
            a.next=min(a.next,tick+max(4,(2+j%3)*Season.hour/t.span))
        }
        if a.intent=="交流" {planVisit(&a)}
        if !hasBridge && a.p.x*a.goal.x<0 {a.goal.x = -a.goal.x}
        if city {a.goal=sidewalk(a,j,a.goal)}
        a.goal=simd_clamp(a.goal,P(repeating:-30),P(repeating:30))
        if abs(a.goal.x)<4.15 { a.goal.x=a.goal.x<0 ? -4.15:4.15 }
        let row=round(a.goal.y/10)*10
        a.goal.y=row+max(-1.38,min(1.38,a.goal.y-row))
        if era==4 && abs(a.goal.x)>5 {a.goal.y=row+(abs(row)==30 ? (row>0 ? -1.28:1.28):(a.goal.y<row ? -1.28:1.28))}
    }
    // Routes use the nearest lane and a continuous crossing at the bridge.
    mutating func step(){
        tick+=1
        let lastFamily=familyTime,lastPet=petTime
        if let origin=setting.origin {season?.advance(origin)}
        rolloverWaterLedger()
        environment()
        stepSandboxDisasters()
        if season?.hydrology != nil {
            let prevDry = season?.dryTicks ?? 0
            season?.dryTicks = rain ? 0 : min(10_000, prevDry + 1)
        }
        let range=season.map{WildRange(lots:lots,coast:setting.coastline,camp:$0.camp)}
        let soilWet:Float?=season?.hydrology != nil ? reservoir.wetTop:nil
        // A person asleep behind the wall cannot startle wildlife at the
        // gate. The exterior walking anchor is only for the next departure.
        let visible=socialStart == nil ? people:people.filter{$0.passage?.inside != true}
        ecology.step(tick,hour,month,rain,waterInNature,habitat,era,visible,activeHazard || effects.contains{$0.kind==4 && tick-$0.tick<80},gifts,temperature,season?.pulses,season?.changedPulse ?? true,range,soilWet,lots,season?.camp,setting.seed,Float(atmosphere?.wind ?? 0.5),season?.span ?? 1,
                     riverLife:socialStart != nil,riverWater:Float(atmosphere?.river ?? 7))
        if season == nil ? tick%20==0 : (lastPet/20 != petTime/20 && !people.isEmpty) {pets()}
        if setting.terrain==1 {
            var bird=fisher ?? Kingfisher(rng:RNG(seed:setting.seed &+ 91))
            let v=community.taxa.firstIndex{$0.name=="Alcedo atthis"}.map{community.values[$0]} ?? 0
            bird.fish(&ecology,tick,hour>=5.8 && hour<=18 && v>0.09 && !activeHazard,season?.pulses,season?.changedPulse ?? true,
                      riverLife:socialStart != nil,riverWater:Float(atmosphere?.river ?? 7))
            fisher=bird
        }
        if tick%600==0 { for j in people.indices { people[j].next=tick } }
        for e in effects where e.kind==4 && e.tick+19==tick { impact(e) }
        effects.removeAll{ tick-$0.tick>(DisasterKind(rawValue:$0.kind)?.lifetimeTicks ?? ($0.kind==4 ? 1500:120)) }
        gifts.removeAll{ tick-$0.tick>180 }
        if let current=season {
            if current.changedPulse {provisions()}
            if current.changedDay {
                settle()
                let after=WildRange(lots:lots,coast:setting.coastline,camp:season?.camp)
                ecology.leaveBuildingSites(after)
                ecology.disperse(after,wildTime,habitat,waterInNature,temperature,activeHazard,setting.sparrowVersion != nil,
                                 riverLife:socialStart != nil,riverWater:Float(atmosphere?.river ?? 7))
            }
            if people.contains(where:{$0.species>0 && $0.pet==nil}) {pets()}
        } else if tick%10==0 {economy()}
        if season == nil ? (tick%50==0 || lineage==nil) : (lastFamily/50 != familyTime/50 && !people.isEmpty) {familyLife()}
        if lifeStart != nil {
            if season?.changedDay==true {dailyLives()}
            if season?.changedPulse==true || !hazards.isEmpty || !effects.isEmpty {updateSafety()}
        }
        assignmentStep()
        reserveRims()
        if season?.changedDay ?? (tick%120==0) {community.cycle(day,temperature,daylight,rain,setting.coastline,waterInNature,era,habitat,activeHazard,&ecology)}
        for j in people.indices {
            var a=people[j]
            if let clock=season {
                let amount=Float(clock.span)/Float(Season.day)
                a.hunger=min(1,a.hunger+amount*1.65);a.thirst=min(1,a.thirst+amount*2.15)
                if clock.span>=600 {householdMeal(&a,clock)}
            } else {a.hunger=min(1,a.hunger+0.00065);a.thirst=min(1,a.thirst+0.00082)}
            if a.detour != nil {
                finishStreetPass(&a,resident(a)?.stature(familyTime) ?? 1)
                people[j]=a;continue
            }
            if a.passage != nil && atHome(&a) {people[j]=a;continue}
            if visitBowl(&a) {people[j]=a;continue}
            if season?.households != nil && a.intent=="求愛" && a.pet != nil &&
               (activeHazard || a.hunger>0.91 || a.thirst>0.91) {a.next=tick}
            let strideScale=resident(a)?.stature(familyTime) ?? 1
            // Keep both feet planted while the other pedestrians walk around the pair.
            if let job=council,(job.phase==3 || (job.phase==4 && tick-job.at<24)),
               a.identity==job.meeting.helper || a.identity==job.meeting.receiver,
               !activeHazard,a.flee<tick {
                a.pace=0;a.goal=a.p;a.next=tick+1
                people[j]=a;continue
            }
            if commute(&a,j) {people[j]=a;continue}
            clearPromenade(&a)
            if let clock=season, clock.hydrology != nil,
               !rain, !activeHazard, a.intent=="雨宿り",
               a.flee<=tick, a.trip==nil, a.atCup==nil, a.assignment==nil,
               a.crossing==nil || clock.housingVersion==1,
               !(council.map{!$0.complete && (a.identity==$0.meeting.helper || a.identity==$0.meeting.receiver)} ?? false) {
                let grace=clock.span>=600 ? (2+j%3):(40+(j*7)%46)
                if (clock.dryTicks ?? 0)>=grace {
                    // A new address may put the trip home across the river.
                    // Finish crossing in the same lane before choosing a new goal.
                    if a.crossing != nil {a.intent="散歩"}
                    if a.next>tick {a.next=tick}
                } else if socialStart != nil,gifts.isEmpty,a.hunger<0.94,a.thirst<0.94 {
                    // After a return to 1x, a decision scheduled a few
                    // long steps ahead may now be due in under a second.
                    // Keep the dry interval even across that clock change.
                    a.next=max(a.next,tick+grace-(clock.dryTicks ?? 0))
                }
            }
            if socialStart != nil,let clock=season,clock.span>=600,
               a.next>tick+3,a.flee<=tick,a.trip==nil,a.atCup==nil,gifts.isEmpty,
               a.intent != "帰宅",!hasObligation(a.identity ?? -1) {
                // A normal-speed plan made a few seconds before a fast
                // forward must not strand someone on one errand for days.
                a.next=min(a.next,tick+max(3,6*Season.hour/clock.span))
            }
            if let sign=a.crossing {
                if socialStart != nil {
                    for _ in 0..<footfalls(a) {
                        let start=a.p
                        crossBridge(&a,j,sign,strideScale)
                        if a.crossing==nil || a.p==start {break}
                    }
                    people[j]=a
                    continue
                }
                let line=0.51*sign
                let available=people.indices.reduce(Float(5)){ gap,k in
                    let dx=(people[k].p.x-a.p.x)*sign
                    return k != j && dx>0 && people[k].crossing==sign ? min(gap,dx):gap
                }
                let speed=min(1.36*sqrt(strideScale),max(0,(available-0.83)*10))
                a.p.x+=sign*speed*0.1
                a.p.y+=min(0.12,max(-0.12,line-a.p.y))
                a.heading=sign*Float.pi/2;a.pace=speed
                a.gait+=speed*(a.species==0 ? 0.524/strideScale:a.species==1 ? 1.32:1.70)
                if a.p.x*sign>4.72 {a.crossing=nil}
                people[j]=a
                continue
            }
            if (tick>=a.next || a.flee==tick || routineChange(a)) && a.trip==nil {decide(&a,j)}
            if socialStart != nil,a.intent=="ついて行く",a.species != 0,
               a.flee<=tick,a.trip==nil,a.crossing==nil {
                if let q=besideKeeper(a) {a.goal=q}
                else {a.intent="散歩";a.next=min(a.next,tick+10)}
            }
            if a.intent=="帰宅" && arriveHome(&a) {people[j]=a;continue}
            if socialStart != nil && passIfClear(&a,j,strideScale) {people[j]=a;continue}
            let lane:Float=a.p.x>0 ? Walkway.bankX:-Walkway.bankX
            var dest=a.goal
            let heading:Float=a.goal.x>0 ? 1:-1
            let track=heading*0.51
            let stopRadius:Float=gifts.isEmpty ? 0.18:0.29
            var passing=false
            if socialStart != nil {
                var arrived=false
                for _ in 0..<footfalls(a) {
                    let start=a.p
                    if !walkStreet(&a,j,strideScale) {arrived=true;break}
                    if a.crossing != nil || a.p==start {break}
                }
                if a.intent=="帰宅" && arriveHome(&a) {people[j]=a;continue}
                if !arrived {people[j]=a;continue}
                dest=a.p
            } else {
                if a.intent != "二人で散歩" && (abs(a.p.y-round(a.p.y/10)*10)>1.57 || abs(a.p.y-a.goal.y)>2.8 || a.p.x*a.goal.x<0) {
                    let opposite=a.p.x*a.goal.x<0
                    let row=round(a.p.y/10)*10
                    if opposite && abs(a.p.y-track)<0.44 && abs(a.p.x)<4.72 {
                        let occupied=people.contains{ $0.crossing==heading && ($0.p.x-a.p.x)*heading<0.9 }
                        if !occupied {a.crossing=heading}
                        dest=a.p
                    } else if abs(a.p.x-lane)>0.105 && abs(a.p.y-row)<1.40 {
                        dest=P(lane,opposite && row==0 ? track:row)
                        // The lateral alignment tolerance is narrower than
                        // the stopping radius. Once at this intermediate corner
                        // take the next leg rather than working at the corner.
                        if let start=lifeStart,a.species==0,!opposite,a.flee<=tick,a.intent != "避難",
                           abs(a.p.y-a.goal.y)>2.8,abs(a.p.x-lane)<=stopRadius,
                           !(council.map{!$0.complete && $0.meeting.started<start &&
                               (a.identity==$0.meeting.helper || a.identity==$0.meeting.receiver)} ?? false) {
                            // Aim a short distance around the bend. Pointing at
                            // the far end would snap the walker onto the narrow
                            // lane as soon as the wider pavement ends.
                            dest=P(lane,a.p.y+copysign(0.56,a.goal.y-a.p.y))
                        }
                    } else { dest=P(lane,opposite ? track:a.goal.y) }
                }
                // Step around stationary queues on the bridge approach only while
                // the near lane is clear. Merge back before the returning car.
                let onApproach=council.map{job in job.phase==12 && job.meeting.slots != nil &&
                    (a.identity==job.meeting.helper || a.identity==job.meeting.receiver) && a.p.x*job.meeting.site.x>0} ?? false
                if (onApproach || (city && abs(dest.x)<abs(a.p.x)-0.95)),
                   era>=4,abs(a.p.y)<1.4,abs(a.p.x)>5.16 {
                    let car=Car(a.p.x<0 ? 6:7,seconds)
                    let dx=abs(car.p.x-a.p.x)
                    let side:Float=a.p.y<0 ? -1:1
                    let queue=people.contains{ p in
                        p.p.x*a.p.x>0 && abs(p.p.x)<abs(a.p.x) && abs(p.p.x-a.p.x)<1.35 &&
                        abs(p.p.y-1.275*side)<0.39
                    }
                    if dx>5.7 && (queue || abs(a.p.y)<1.21) {
                        passing=true
                        dest=P(a.p.x-copysign(0.48,a.p.x),side*0.48)
                    } else if abs(a.p.y)<1.22 && dx>2.95 {
                        passing=true
                        dest=P(a.p.x,side*1.28)
                    }
                }
                if city && abs(a.p.x)<4.66 && abs(a.p.y-Walkway.row(a.p))>1.30 &&
                   abs(a.goal.x)>4.66 && Walkway.row(a.goal)==Walkway.row(a.p) {
                    dest=P(lane,Walkway.row(a.p))
                }
                if let job=council,job.meeting.plannedWalk==true,job.phase==12 || job.phase==13,
                   a.p.x*job.meeting.site.x>0, abs(a.p.x)<=5.16,abs(a.p.y)<=Walkway.crossLimit,
                   a.identity==job.meeting.receiver || a.identity==job.meeting.helper {
                    // Use the outside of the little plaza to get around the tap
                    // at the bridge entrance, then turn onto the narrower bank.
                    if a.p.y<0.81 && (abs(a.p.x)>4.55 || people.indices.contains(where:{ k in
                        let p=people[k].p
                        return k != j && p.x*a.p.x>0 && abs(p.x)<4.54 && p.y>a.p.y && p.y<1.10
                    })) {
                        dest=P(copysign(5.04,a.p.x),min(1.12,a.p.y+0.43))
                    } else if abs(a.p.x)>Walkway.bankMax {
                        dest=P(copysign(Walkway.bankMin-0.18,a.p.x),1.18)
                    }
                }
            }
            var d=dest-a.p
            if length(d)>stopRadius {
                var motion=normalize(d)
                for k in people.indices where j != k && people[k].passage==nil {
                    let q=a.p-people[k].p, l=length(q)
                    if l<0.56 && l>0.001 { motion += q/l*(0.56-l)*1.65 }
                }
                d=motion/max(0.01,length(motion))
                let target=atan2(d.x,d.y)
                a.heading+=atan2(sin(target-a.heading),cos(target-a.heading))*0.46
                a.pace+=(min(length(dest-a.p)*5,a.flee>tick ? 2.65:a.species==1 ? 1.58:1.08*sqrt(strideScale))-a.pace)*0.55
                a.p+=d*a.pace*0.1
                a.gait+=a.pace*(a.species==0 ? 0.524/strideScale:a.species==1 ? 1.32:1.70)
            } else {
                a.pace=0
                if lifeStart != nil && a.identity != nil {recordPractice(a)}
                if let g=gifts.last, distance(g.p,a.p)<2.4 {
                    let q=g.p-a.p
                    a.heading+=atan2(sin(atan2(q.x,q.y)-a.heading),cos(atan2(q.x,q.y)-a.heading))*0.32
                } else if lifeStart != nil && a.intent=="水場の見回り" && distance(a.p,a.goal)<0.54 {
                    let look:Float=city ? (a.p.y>Walkway.row(a.p) ? 0:.pi) : -copysign(.pi/2,a.p.x)
                    a.heading+=atan2(sin(look-a.heading),cos(look-a.heading))*0.22
                }
                if a.intent=="普請" || a.intent=="散歩" { a.experience=sat(a.experience+0.003) }
                if season?.hydrology != nil && a.species==0 && a.intent=="畑仕事" {
                    a.experience=sat(a.experience+0.002)
                    if let f=lots.indices.first(where:{lots[$0].use == .farm && distance(entrance($0),a.p)<3.5}) {
                        let m=farmMoisture(f)
                        if hasWaterworks {
                            let floor=Waterworks.irrigationFloor
                            if m<0.60 && water>floor {
                                let desiredAdd:Float=0.004
                                let cost=min(water-floor,desiredAdd*3.5)
                                let applied=cost/3.5
                                lots[f].moisture=sat(m+applied)
                                spendWater(cost,kind:.manualIrrigation,floor:floor)
                            } else if m>0.84 {
                                lots[f].moisture=max(0.76,m-0.005)
                            }
                        } else if m<0.60 && water>4.0 {
                            let add:Float=0.004
                            lots[f].moisture=sat(m+add)
                            water=max(4.0,water-add*3.5)
                        } else if m>0.84 {
                            lots[f].moisture=max(0.76,m-0.005)
                        }
                    }
                }
                if (a.intent=="ごはん" || a.intent=="休息") && food>0.1 { a.hunger=max(0,a.hunger-0.04) }
                if (a.intent=="水飲み" || a.intent=="休息") && water>0.1 {
                    let before=a.thirst
                    a.thirst=max(0,a.thirst-0.04)
                    if a.intent=="水飲み",before>a.thirst,let actor=a.actorKey,
                       let gift=gifts.last(where:{$0.rim != true && $0.kind==2 && distance($0.p,a.p)<2.4 && (a.waterSource==nil || $0.name==a.waterSource)}),
                       let request=gift.name {
                        let selected=a.waterSource==request
                        var list=sips ?? []
                        if let i=list.lastIndex(where:{$0.actor==actor && $0.request==request && $0.selected==selected}) {
                            list[i].after=a.thirst
                        } else {
                            list.append(Sip(request:request,actor:actor,tick:tick,before:before,after:a.thirst,selected:selected))
                            if list.count>128 {list.removeFirst()}
                        }
                        sips=list
                    }
                }
            }
            if socialStart != nil {people[j]=a;continue}
            for k in people.indices where j != k && people[k].passage==nil {
                let q=a.p-people[k].p, l=length(q)
                let gap:Float=(a.species==0 && people[k].species==0) ? 0.68:0.62
                if l<gap && l>0.00001 { a.p+=q/l*(gap-l)*0.56 }
            }
            if !passing && era==4 && abs(a.p.x)>5.16 && abs(a.p.x)<28.3 {
                let row=round(a.p.y/10)*10
                a.p.y=row+(abs(row)==30 ? (row>0 ? -1:1):(a.p.y<row ? -1:1))*max(1.275,abs(a.p.y-row))
            }
            a.p=Walkway.project(a.p,passing ? 3:era)
            if council?.meeting.plannedWalk==true {a.p=joinPromenade(j,a.p)}
            avoidRims(&a)
            a.p=simd_clamp(a.p,P(repeating:-30.8),P(repeating:30.8))
            people[j]=a
        }
        keepWalkersOutsideCraters()
        stepTerrainFluid()
        if socialStart != nil {
            settleVisits()
            if season?.changedPulse==true {introduceCompanions()}
            stepWagtails()
            observeEvening()
            exchangeNews()
        }
    }
}

extension World {
    func interpolated(from previous:World,_ t:Float)->World {
        guard previous.tick+1==tick else { return self }
        var copy=self
        if let birds=wagtails,let prior=previous.wagtails,(season?.span ?? 1)<600 {
            copy.wagtails?.scene=prior.scene.between(birds.scene,t)
        }
        for j in people.indices where j<previous.people.count {
            let a=previous.people[j], b=people[j]
            if a.species != b.species || a.identity != b.identity || a.pet?.id != b.pet?.id {continue}
            if (impactCraters == nil && terrainSculpt == nil) || distance_squared(a.p,b.p) < 1 {
                copy.people[j].p=a.p+(b.p-a.p)*t
            }
            copy.people[j].heading=a.heading+atan2(sin(b.heading-a.heading),cos(b.heading-a.heading))*t
            copy.people[j].gait=a.gait+(b.gait-a.gait)*t
            copy.people[j].pace=a.pace+(b.pace-a.pace)*t
        }
        let prior=Dictionary(uniqueKeysWithValues:previous.ecology.animals.map{($0.id,$0)})
        for (j,b) in ecology.animals.enumerated(){
            guard let a=prior[b.id] else {continue}
            copy.ecology.animals[j].p=a.p+(b.p-a.p)*t
            let delta=b.heading-a.heading
            copy.ecology.animals[j].heading=a.heading+atan2(sin(delta),cos(delta))*t
            copy.ecology.animals[j].phase=a.phase+(b.phase-a.phase)*t
            copy.ecology.animals[j].pace=a.pace+(b.pace-a.pace)*t
            if let y=b.validSwimDepth {
                // The first stroke starts at the legacy surface level.
                let x=a.validSwimDepth ?? (0.022+0.021*a.fishScale(previous.wildTime))
                copy.ecology.animals[j].swimDepth=t>0 ? max(0.03,x+(y-x)*t):a.validSwimDepth
            }
            if let from = a.flight, let to = b.flight {
                copy.ecology.animals[j].flight = from.between(to, t)
            }
        }
        return copy
    }
}
