import Foundation
import simd

// Compressed civil clock: 1 family year = 120 seconds at normal speed.
let yearTicks=1200
struct Inheritance:Codable {
    // Two copies per locus. Face (0..4) and disposition (5..7) never share a locus.
    var genes:[Float]
    var mutated=false
    init(_ rng:inout RNG,_ a:Inheritance?=nil,_ b:Inheritance?=nil){
        genes=[]
        for j in 0..<8 {
            for parent in [a,b] {
                if let parent {
                    var allele=parent.genes[2*j+(rng.r()<0.5 ? 0:1)]
                    if rng.r()<0.009 {
                        allele=sat(allele+rng.r(0.12,0.32)*(rng.r()<0.5 ? -1:1))
                        mutated=true
                    }
                    genes.append(allele)
                } else {genes.append(rng.r())}
            }
        }
    }
    subscript(_ i:Int)->Float {(genes[2*i]+genes[2*i+1])*0.5}
    var temperament:V { V(self[5],self[6],self[7]) }
}
struct Marriage:Codable {
    var partner,start:Int
    var end:Int?
}
struct Resident:Codable {
    var id:Int, name:String, female:Bool, born:Int, origin:String, home:Int, household:Int
    var inherited:Inheritance
    var parents=[Int](), children=[Int](), unions=[Marriage]()
    var generation=1, departed:Int?, died:Int?, due:Int?, conceivedWith:Int?, ready=0
    var life:ResidentLife?
    var change=V.zero
    var openToMarriage=true
    var alive:Bool {died==nil && departed==nil}
    var partner:Int? { unions.last?.end==nil ? unions.last?.partner:nil }
    var personality:V {simd_clamp(inherited.temperament+change,V.zero,V(repeating:1))}
    func age(_ tick:Int)->Int { max(0,((died ?? departed ?? tick)-born)/yearTicks) }
    func stature(_ tick:Int)->Float {
        let y=Float(tick-born)/Float(yearTicks)
        return (female ? 0.91:0.974)*(0.37+0.27*smooth(0,6,y)+0.36*smooth(5,18,y)-0.045*smooth(62,91,y))
    }
}
// Play 106 decodes the entire village before checking its dynamics version.
// Its LifeEvent enum cannot decode later events. Keep each full life in one
// slot, including in snapshots on either side of the migration boundary.
extension Resident {
    private enum CodingKeys:String,CodingKey {
        case id,name,female,born,origin,home,household,inherited,parents,children,unions
        case generation,departed,died,due,conceivedWith,ready,change,openToMarriage
        case life,socialLife
    }
    init(from decoder:Decoder)throws {
        let c=try decoder.container(keyedBy:CodingKeys.self)
        id=try c.decode(Int.self,forKey:.id)
        name=try c.decode(String.self,forKey:.name)
        female=try c.decode(Bool.self,forKey:.female)
        born=try c.decode(Int.self,forKey:.born)
        origin=try c.decode(String.self,forKey:.origin)
        home=try c.decode(Int.self,forKey:.home)
        household=try c.decode(Int.self,forKey:.household)
        inherited=try c.decode(Inheritance.self,forKey:.inherited)
        parents=try c.decode([Int].self,forKey:.parents)
        children=try c.decode([Int].self,forKey:.children)
        unions=try c.decode([Marriage].self,forKey:.unions)
        generation=try c.decode(Int.self,forKey:.generation)
        departed=try c.decodeIfPresent(Int.self,forKey:.departed)
        died=try c.decodeIfPresent(Int.self,forKey:.died)
        due=try c.decodeIfPresent(Int.self,forKey:.due)
        conceivedWith=try c.decodeIfPresent(Int.self,forKey:.conceivedWith)
        ready=try c.decode(Int.self,forKey:.ready)
        change=try c.decode(V.self,forKey:.change)
        openToMarriage=try c.decode(Bool.self,forKey:.openToMarriage)
        if c.contains(.socialLife) {
            life=try c.decode(ResidentLife.self,forKey:.socialLife)
            guard !c.contains(.life),life?.continuity != nil else {
                throw DecodingError.dataCorruptedError(forKey:.socialLife,in:c,debugDescription:"Ambiguous resident history")
            }
        } else {
            life=try c.decodeIfPresent(ResidentLife.self,forKey:.life)
            guard life?.continuity==nil else {
                throw DecodingError.dataCorruptedError(forKey:.life,in:c,debugDescription:"New history in legacy field")
            }
        }
    }
    func encode(to encoder:Encoder)throws {
        var c=encoder.container(keyedBy:CodingKeys.self)
        try c.encode(id,forKey:.id)
        try c.encode(name,forKey:.name)
        try c.encode(female,forKey:.female)
        try c.encode(born,forKey:.born)
        try c.encode(origin,forKey:.origin)
        try c.encode(home,forKey:.home)
        try c.encode(household,forKey:.household)
        try c.encode(inherited,forKey:.inherited)
        try c.encode(parents,forKey:.parents)
        try c.encode(children,forKey:.children)
        try c.encode(unions,forKey:.unions)
        try c.encode(generation,forKey:.generation)
        try c.encodeIfPresent(departed,forKey:.departed)
        try c.encodeIfPresent(died,forKey:.died)
        try c.encodeIfPresent(due,forKey:.due)
        try c.encodeIfPresent(conceivedWith,forKey:.conceivedWith)
        try c.encode(ready,forKey:.ready)
        try c.encode(change,forKey:.change)
        try c.encode(openToMarriage,forKey:.openToMarriage)
        try c.encodeIfPresent(life,forKey:life?.continuity==nil ? .life:.socialLife)
    }
}
struct FamilyEvent:Codable { var kind:Int, title:String }
struct Lineage:Codable {
    var members=[Resident]()
    var rng=RNG()
    var visits=[String:Int]()
    var news=[FamilyEvent]()
    func related(_ a:Int,_ b:Int)->Bool {
        func kin(_ id:Int)->Set<Int> {
            var all:Set<Int>=[id],front=[id]
            for _ in 0..<3 {front=front.flatMap{members[$0].parents};all.formUnion(front)}
            return all
        }
        return !kin(a).isDisjoint(with:kin(b))
    }
    mutating func register(_ tick:Int,_ home:Int,_ source:String,_ parents:[Int]=[])->Int {
        let id=members.count
        let surnames=["佐々木","松井","山本","石田","上田","井上","河野","小林","藤原","長谷川","高橋","山口","今井","近藤","平田","森"]
        let female=id<4 ? id%2==1:rng.r()<0.5
        let names=female ? ["美緒","千春","玲","花","彩","葵","志乃","鈴","琴","和","結衣","楓","さよ","澪","夏","朱里"]:["樹","一郎","蒼","涼","太郎","大輔","新","海","駿","遼","秀","拓","明","悠","春人","蓮"]
        let family=parents.isEmpty ? surnames[id%surnames.count]:String(members[parents[0]].name.prefix{$0 != " "})
        let name=family+" "+names[Int(rng.r(0,Float(names.count)))]
        let genes=parents.isEmpty ? Inheritance(&rng):Inheritance(&rng,members[parents[0]].inherited,members[parents[1]].inherited)
        let born=parents.isEmpty ? tick-Int(rng.r(19,33)*Float(yearTicks)):tick
        var r=Resident(id:id,name:name,female:female,born:born,origin:source,home:home,household:id,inherited:genes)
        r.openToMarriage=rng.r()>0.074
        if !parents.isEmpty {
            r.parents=parents;r.household=members[parents[0]].household
            r.generation=1+max(members[parents[0]].generation,members[parents[1]].generation)
            for p in parents {members[p].children.append(id)}
            news.append(FamilyEvent(kind:6,title:name+" が誕生（第"+String(r.generation)+"世代）"))
        }
        members.append(r)
        return id
    }
    mutating func leave(_ id:Int,_ t:Int,_ death:Bool) {
        if death {members[id].died=t} else {members[id].departed=t}
        if let other=members[id].partner {
            for a in [id,other] {
                let index=members[a].unions.count-1
                members[a].unions[index].end=t
                members[a].ready=t+2400
            }
        }
        news.append(FamilyEvent(kind:0,title:members[id].name+(death ? " が生涯を終えました":" が転出")))
    }
}
extension World {
    func resident(_ a:Person)->Resident? {guard let id=a.identity else {return nil};return lineage?.members[id]}
    mutating func familyLife(){
        let tick=familyTime
        var line=lineage ?? Lineage(rng:RNG(seed:setting.seed &+ 3441))
        line.news=[]
        let homes=lots.indices.filter{[Use.home,.flat,.tower].contains(lots[$0].use)}
        for j in people.indices where people[j].species==0 && people[j].identity==nil {
            let slot=homes.isEmpty ? -1:homes[j%homes.count]
            let home=socialStart==nil ? slot:newcomerHome(near:people[j].p,preferred:slot,line,homes)
            let source=tick==0 ? "創始":setting.coastline && hasHarbour && ferry.phase>=687 ? "船で転入":"陸路で転入"
            let id=line.register(tick,home,source)
            people[j].identity=id
            if tick>0 {line.news.append(FamilyEvent(kind:0,title:line.members[id].name+" が"+source))}
        }
        if tick%100==0 && tick>0 {
            for j in people.indices.reversed() {
                guard let id=people[j].identity else {continue}
                let age=line.members[id].age(tick)
                if age>=96 || age>=66 && line.rng.r()<Float(age-65)*0.00048 {
                    line.leave(id,tick,true);people.remove(at:j);population-=1
                }
            }
        }
        let live=people.indices.filter{people[$0].identity != nil}
        var singles=[Int]()
        for j in live {
            let id=people[j].identity!,m=line.members[id],age=m.age(tick)
            let displaced=socialStart != nil && m.life?.lostAddress != nil
            if !displaced && !homes.contains(m.home) {line.members[id].home=homes.isEmpty ? -1:homes[m.household%homes.count]}
            if !displaced && age>=18 && m.partner==nil && m.household != id {
                if socialStart != nil {
                    _=formHousehold(id,&line,homes:homes)
                } else {
                    line.members[id].household=id
                    if !homes.isEmpty {line.members[id].home=homes[id%homes.count]}
                }
            }
            if socialStart == nil && people[j].intent=="交流" {line.members[id].change.y=min(0.24,m.change.y+0.009)}
            if people[j].intent=="お使い" || people[j].trip != nil {line.members[id].change.x=min(0.23,m.change.x+0.005)}
            line.members[id].change.z=activeHazard ? min(0.3,m.change.z+0.04):m.change.z*0.993
            people[j].trait=m.personality.y
            if m.partner==nil && age>=18 && m.openToMarriage && tick>=m.ready && people[j].trip==nil && age<69 {singles.append(j)}
            if m.female,let due=m.due,due<=tick,let father=m.conceivedWith {
                if population<min(36,housing) && food>4 && water>3 && !activeHazard && !homes.isEmpty {
                    let child=line.register(tick,line.members[id].home,"出生",[id,father])
                    let o=people[j].p+P(0.21,0.28)
                    var infant=Person(species:0,p:o,goal:people[j].p,identity:child)
                    placeNewcomer(&infant,at:line.members[id].home)
                    people.append(infant)
                    population+=1;food-=2
                    if hasWaterworks {spendWater(1,kind:.settlement,floor:0)} else {water-=1}
                    line.members[id].due=nil;line.members[id].conceivedWith=nil;line.members[id].ready=tick+2050
                }
            } else if m.female,let spouse=m.partner,age>=18 && age<46 && m.children.count<4 && tick>=m.ready && food>10 && water>9 && population<min(36,housing) && !activeHazard {
                if let mate=live.first(where:{people[$0].identity==spouse}),distance(people[j].p,people[mate].p)<13 && line.rng.r()<0.096 {
                    line.members[id].due=tick+900;line.members[id].conceivedWith=spouse
                }
            }
        }
        for j in singles {
            let a=people[j].identity!,x=line.members[a]
            if x.partner != nil || !x.female {continue}
            for k in singles where j != k && distance_squared(people[j].p,people[k].p)<19 {
                let b=people[k].identity!,y=line.members[b]
                if y.female || y.partner != nil || abs(x.age(tick)-y.age(tick))>16 || line.related(a,b) {continue}
                if socialStart != nil {
                    guard x.life?.lostAddress==nil,y.life?.lostAddress==nil,
                          people[j].passage==nil,people[k].passage==nil,people[k].detour==nil,people[j].detour==nil,
                          people[j].crossing==nil,people[k].crossing==nil,
                          people[j].p.x*people[k].p.x>0,
                          x.life?.acquainted(with:b,on:day)==true,y.life?.acquainted(with:a,on:day)==true else {continue}
                }
                let key="\(a)-\(b)"
                line.visits[key,default:0]+=1
                let affinity=max(0.1,1-distance(x.personality,y.personality)*0.8)
                guard line.visits[key]!>=3 && !activeHazard && !homes.isEmpty else {continue}
                if line.rng.r()<affinity*(0.27+x.personality.y*0.64) && line.rng.r()<affinity*(0.27+y.personality.y*0.64) {
                    if socialStart != nil {
                        guard formHousehold(a,with:b,&line,homes:homes) else {continue}
                    } else {
                        line.members[b].household=a;line.members[b].home=line.members[a].home
                    }
                    line.members[a].unions.append(Marriage(partner:b,start:tick))
                    line.members[b].unions.append(Marriage(partner:a,start:tick))
                    line.news.append(FamilyEvent(kind:5,title:x.name+" と "+y.name+" が結婚"))
                    break
                }
            }
        }
        let old=lifeStart==nil ? nil:lineage
        lineage=line
        if lifeStart != nil {recordFamilyChanges(from:old)}
    }
}
