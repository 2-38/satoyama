import Foundation
import simd

func riverTests() throws {
    let range=WildRange(lots:Array(repeating:Lot(),count:36),coast:true,camp:nil)
    var reserve=Ecology(seed:9)
    reserve.animals=[];reserve.serial=30;reserve.stock=Stock(81)
    func animal(_ id:Int,_ x:Float,_ z:Float,_ species:Species = .fish)->Critter {
        let p=P(stream(z)+x,z)
        return Critter(id:id,species:species,female:id%2==0,p:p,goal:p,born: -10_000)
    }
    func step(_ e:inout Ecology,_ tick:Int=1,_ river:Float=5,_ enabled:Bool=true,
              hour:Float=12,month:Int=5,temperature:Float=18) {
        e.step(tick,hour,month,false,35,0.90,0,[],false,[],temperature,tick,true,range,0.7,
               nil,nil,9,0.4,Season.pulse,riverLife:enabled,riverWater:river)
    }

    // The same bird approaches the corner from inside the reach. A
    // straight projected escape makes no progress in the legacy model.
    var corner=reserve
    let stranded=animal(1,1.16,28)
    var hunter=animal(2,0.97,27.77,.heron)
    hunter.next=500
    corner.animals=[stranded,hunter]
    var old=corner
    step(&old,1,5,false)
    Study.require(old.animals[0].p==stranded.p && old.animals[0].swimDepth==nil)
    step(&corner)
    let turned=corner.animals[0]
    Study.require(turned.state=="逃走" && turned.p.y<stranded.p.y && turned.goal.y<turned.p.y)
    Study.require((turned.validSwimDepth ?? 0)>0.054 && turned.pace>0)
    Study.require(abs(RiverReach.offset(turned.goal))<=1.161)
    var school=reserve
    school.animals=[animal(1,0,18),animal(2,0,18)]
    for i in 1...12 {step(&school,i,5,true,hour:1)}
    Study.require(distance(school.animals[0].p,school.animals[1].p)>0.1)
    Study.require(school.animals.allSatisfy{$0.state=="休息"})
    // Migration may catch a fish already inside the buffer at a divide.
    var oldBank=animal(1,0,12.98)
    oldBank.patch=0;oldBank.next=100;oldBank.goal=animal(1,0,15).p
    school.animals=[oldBank];step(&school)
    Study.require(distance(school.animals[0].p,oldBank.p)<0.11 && school.animals[0].p.y<=oldBank.p.y)

    // Same total food and share irrespective of the birth order. A dry
    // channel still has no edible ration even if there is stored food.
    var first=animal(1,0,8),second=animal(2,0.42,8)
    first.energy=0.4;second.energy=0.4;first.state="採食";second.state="採食"
    var thin=reserve
    thin.animals=[first,second];thin.plankton=0.079;thin.fertility=0
    var dry=thin
    step(&thin,10)
    let expected:Float=0.4-0.00178*0.83+0.0055
    Study.require(thin.plankton>=0 && thin.plankton<0.000001)
    Study.require(thin.animals.allSatisfy{abs($0.energy-expected)<0.000001})
    var unused=dry;unused.animals=[]
    step(&dry,10,0);step(&unused,10,0)
    Study.require(dry.animals.allSatisfy{$0.energy<0.4})
    Study.require(dry.plankton==unused.plankton && dry.plankton>0 && dry.plankton<0.079)
    Study.require(RiverReach(0).production(1,1,18)==0)
    Study.require(RiverReach(5).production(1,1,18)>RiverReach(5).production(1,1,0))
    var young=animal(1,0.92,19)
    young.born=0
    var spate=reserve
    spate.animals=[young]
    var receding=spate
    step(&spate,1,8);step(&receding,1,0)
    Study.require(spate.animals[0].state=="流れを避ける" && abs(RiverReach.offset(spate.animals[0].goal))>0.6)
    Study.require(receding.animals[0].state=="深みへ" && abs(RiverReach.offset(receding.animals[0].goal))<0.5)

    // A divided reach is accessible from both ends. Individuals keep
    // independent pedigrees and old branches never return by immigration.
    var channels=reserve
    channels.channel=Divergence(kind:.fish)
    var schools=0,ends=Set<Int>()
    for seed:UInt64 in 1...320 {
        var e=channels;e.rng.seed=seed
        var drought=e,storm=e,empty=e
        empty.plankton=0
        drought.disperse(range,80,1,35,18,false,false,riverLife:true,riverWater:0)
        storm.disperse(range,80,1,35,18,true,false,riverLife:true,riverWater:6)
        empty.disperse(range,80,1,35,18,false,false,riverLife:true,riverWater:6)
        Study.require(drought.animals.isEmpty && storm.animals.isEmpty && empty.animals.isEmpty)
        e.disperse(range,80,1,35,18,false,false,riverLife:true,riverWater:5)
        guard !e.animals.isEmpty else {continue}
        schools+=1
        Study.require(e.animals.count<=3 && e.count.arrivals==e.animals.count && e.count.births==0)
        for a in e.animals {
            Study.require(a.species == .fish && a.mother==0 && a.father==0 && a.branch==nil)
            Study.require(e.stock?.family[a.id]?.generation==1)
            Study.require(a.patch==(a.p.y<13 ? 0:1))
            ends.insert(Study.value(a.patch))
        }
    }
    Study.require(schools>0 && schools<320 && ends==[0,1])
    // No minimum viable population is imposed.
    receding.animals[0].energy=0.01
    for t in 2...240 {
        step(&receding,t,0)
        receding.disperse(range,t,1,35,18,false,false,riverLife:true,riverWater:0)
    }
    Study.require(receding.count.starved==1 && receding.animals.isEmpty)
    var spawns=0
    for seed:UInt64 in 1...32 {
        var e=reserve;e.rng.seed=seed
        e.animals=[animal(2,0,10),animal(1,0.24,10)]
        var winter=e
        step(&e);step(&winter,1,5,true,month:1)
        if e.animals[0].due>0 {spawns+=1}
        Study.require(winter.animals[0].due==0)
    }
    Study.require(spawns>0)
    var brood=channels
    var mother=animal(2,1.13,12.34)
    mother.due=1;mother.mate=1;mother.patch=0
    brood.animals=[mother];step(&brood)
    Study.require(brood.count.births==4)
    for a in brood.animals.dropFirst() {
        Study.require(a.mother==2 && a.father==1 && a.patch==0 && a.p.y<=12.35)
        Study.require(abs(RiverReach.offset(a.p))<1.161)
    }

    // Reuse the same random variates to compare strikes, independently
    // of differences in the number of encounters in a long simulation.
    var open=animal(1,0,19),hidden=animal(1,1.05,19)
    open.swimDepth=0.046;hidden.swimDepth=0.098
    func strikes(_ prey:Critter,_ water:Float)->Int {
        var success=0
        for seed:UInt64 in 1...384 {
            var e=reserve;e.rng.seed=seed
            var bird=hunter;bird.p=prey.p+P(0.16,0);bird.target=prey.id
            e.animals=[bird,prey];step(&e,1,water)
            Study.require(e.count.attacks==1)
            success+=e.count.caught
        }
        return success
    }
    let protected=strikes(hidden,5)
    Study.require(protected>0 && protected<strikes(open,5) && protected<strikes(hidden,0))
    open.p=P(1.6,5.2);young.p=open.p+P(0.11,0);young.swimDepth=0.046
    var choices=0
    var small=0,large=0,submerged=0
    for seed:UInt64 in 1...384 {
        var bird=Kingfisher(rng:RNG(seed:seed))
        var e=reserve
        var adult=open;adult.id=2
        e.animals=[adult,young]
        bird.fish(&e,1,true,riverLife:true,riverWater:5)
        if bird.target != 0 {Study.require(bird.target==young.id);choices+=1}
        func dive(_ prey:Critter)->Int {
            var e=reserve;e.animals=[prey]
            var k=Kingfisher(target:prey.id,start:1,point:prey.p,rng:RNG(seed:seed))
            k.fish(&e,12,false,riverLife:true,riverWater:5)
            return k.caught
        }
        var deep=young;deep.swimDepth=0.074
        small+=dive(young);large+=dive(adult);submerged+=dive(deep)
    }
    Study.require(choices>0 && small>large && small>submerged && min(large,submerged)>0)

    // The additional field is optional, finite and attached to fish
    // only. A resumed timeline keeps the same positions and decisions.
    let date=Date(timeIntervalSince1970:1_797_224_400)
    var w=Archive.natural(seed:9,at:date,zone:TimeZone(secondsFromGMT:32400)!).world
    w.socialStart=nil
    w.step()
    Study.require(w.validRiverDepths && w.ecology.animals.allSatisfy{$0.swimDepth==nil})
    let fish=Study.value(w.ecology.animals.firstIndex(where:{$0.species == .fish}))
    let other=Study.value(w.ecology.animals.firstIndex(where:{$0.species != .fish}))
    w.ecology.animals[fish].swimDepth=0.05
    Study.require(!w.validRiverDepths)
    w.ecology.animals[fish].swimDepth=nil
    w.act(Event(tick:w.tick,kind:20,p:.zero))
    w.season?.span=Season.pulse
    let before=w
    w.step()
    Study.require(w.validRiverDepths && w.ecology.animals[fish].validSwimDepth != nil)
    Study.require(w.interpolated(from:before,0).ecology.animals[fish].swimDepth==nil)
    let middle=w.interpolated(from:before,0.5).ecology.animals[fish]
    let surface=0.022+0.021*before.ecology.animals[fish].fishScale(before.wildTime)
    let expectedDepth=(surface+Study.value(w.ecology.animals[fish].swimDepth))*0.5
    Study.require(abs(Study.value(middle.swimDepth)-expectedDepth)<0.0001)
    for value:Float in [-1,0.029,0.151,.nan,.infinity] {
        var bad=w;bad.ecology.animals[fish].swimDepth=value
        Study.require(!bad.validRiverDepths)
    }
    var bad=w;bad.ecology.animals[other].swimDepth=0.05
    Study.require(!bad.validRiverDepths)
    let data=try PropertyListEncoder().encode(w)
    var copy=try PropertyListDecoder().decode(World.self,from:data)
    for _ in 1...180 {
        w.step();copy.step()
        let a=w.ecology,b=copy.ecology
        Study.require(a.rng.seed==b.rng.seed && a.animals.count==b.animals.count)
        Study.require(a.serial==a.animals.count+a.count.starved+a.count.caught+a.count.aged)
        Study.require(w.validRiverDepths && copy.validRiverDepths)
        for (x,y) in zip(a.animals,b.animals) {
            Study.require(x.id==y.id && x.p==y.p && x.swimDepth==y.swimDepth && x.state==y.state)
            if let d=x.validSwimDepth {
                Study.require(abs(RiverReach.offset(x.p))<1.161 && d<=RiverReach.limit(x.p))
            }
        }
    }
}
