import Foundation
import simd

func waterTrials() throws {
    var a=Archive()
    var distinct=Set<String>()
    for _ in 1...4200 {
        a.forward()
        if a.world.tick%30 != 0 {continue}
        let humans=a.world.people.filter{$0.species==0}.sorted{$0.thirst>$1.thirst}
        guard humans.count>=2,humans[0].thirst>humans[1].thirst+0.12,
              let id=humans[0].actorKey,!distinct.contains(id) else {continue}
        var b=a
        b.inject(2,humans[0].p,request:"trial")
        for _ in 0..<38 {b.forward()}
        let took=b.world.sips?.contains{$0.actor==id && $0.selected==true}==true
        print("unique",a.world.tick,id,humans[0].thirst,humans[1].thirst,took)
        if took {distinct.insert(id)}
        try Test.same(b.world,b.past(b.world.tick).world)
    }
    var c=Archive()
    for _ in 0..<363 {c.forward()}
    c.inject(2,c.world.people[0].p,request:"pair",legacy:true)
    for _ in 0..<40 {c.forward()}
    let confirmed=Set((c.world.sips ?? []).filter{$0.selected==true}.map{$0.actor})
    Study.require(confirmed.contains("person:0") && confirmed.contains("person:3"))
    let data=try PropertyListEncoder().encode(c)
    let loaded=try PropertyListDecoder().decode(Archive.self,from:data)
    try Test.same(c.world,loaded.past(c.world.tick).world)
    // A drink beside a newly placed gift, without choosing to go to it.
    var nearby=Archive()
    let p=nearby.world.people[0].p
    nearby.inject(2,p,request:"vicinity",legacy:true)
    nearby.world.people[0].intent="水飲み"
    nearby.world.people[0].next=55
    nearby.world.people[0].goal=p
    nearby.forward()
    Study.require(nearby.world.sips?.first{$0.actor=="person:0"}?.selected==false)
    print("water evidence OK",confirmed.sorted())
}

// Reconstruct the isolated external client run from the event and its fixed
// seed. Compare against the final read-only observation from that process.
func visitorReplay()throws {
    let raw=try Data(contentsOf:URL(fileURLWithPath:"Tests/Fixtures/visit1.json"))
    let observed=try JSONSerialization.jsonObject(with:raw) as! [String:Any]
    // Reconstruct the exact simulation revision that produced visit1.json.
    var legacy=Setting()
    legacy.sparrowVersion=nil
    var a=Archive(setting:legacy)
    a.id=UUID(uuidString:observed["world"] as! String)!
    for _ in 0..<488 {a.forward()}
    let key="kan-pet-drink1",target="pet:4"
    let cat=a.world.people.first{$0.actorKey==target}!
    Study.require(cat.species==2)
    a.inject(2,cat.p,request:key,recipient:target,legacy:true)
    while a.world.tick<592 {
        a.forward()
        if [489,499,585,592].contains(a.world.tick),let e=a.world.sips?.first(where:{$0.actor==target}) {
            print("pet",a.world.tick,e.before,e.after,e.selected==true)
        }
    }
    let file=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer {try? FileManager.default.removeItem(at:file)}
    let store=Store(url:file.appendingPathComponent("visitor.plist"))
    try store.save(&a)
    let loaded=try store.load()
    let w=loaded.past(592).world
    try Test.same(w,a.world)
    Study.require(w.tick==observed["tick"] as! Int && w.era==observed["era"] as! Int && w.rain==observed["rain"] as! Bool)
    func number(_ record:[String:Any],_ field:String)->Float {(record[field] as! NSNumber).floatValue}
    Study.require(w.food==number(observed,"food") && w.water==number(observed,"water"))
    let people=observed["people"] as! [[String:Any]],animals=observed["wildlife"] as! [[String:Any]]
    let lots=observed["lots"] as! [[String:Any]],drinks=observed["drinks"] as! [[String:Any]]
    Study.require(w.people.count==people.count && w.ecology.animals.count==animals.count && w.lots.count==lots.count && w.sips?.count==drinks.count)
    for (a,p) in zip(w.people,people){
        Study.require(a.actorKey==p["id"] as? String && a.thirst==number(p,"thirst") && a.hunger==number(p,"hunger"))
        Study.require(a.p==P(number(p,"x"),number(p,"z")) && a.intent==p["intent"] as! String)
    }
    for (a,p) in zip(w.ecology.animals,animals){
        Study.require("wild:"+String(a.id)==p["id"] as! String && a.energy==number(p,"energy"))
        Study.require(a.p==P(number(p,"x"),number(p,"z")) && a.state==p["state"] as! String)
    }
    for (a,p) in zip(w.lots,lots){
        Study.require(String(describing:a.use)==p["use"] as! String && Float(a.damage)==number(p,"damage"))
    }
    for (e,p) in zip(w.sips!,drinks) {
        Study.require(e.actor==p["actor"] as! String && e.tick==p["tick"] as! Int && e.request==key)
        Study.require(e.before==number(p,"before") && e.after==number(p,"after"))
        Study.require((e.selected==true)==(p["source"] as! String=="selectedGift"))
    }
    print("external observation + disk + replay OK",w.tick,people.count,animals.count,lots.count,drinks.count)
}

func rimTrials()throws {
    // The first lap must coincide with the recorded sip for every identity.
    // Interpolation and rewinding must not change the simulation.
    for species in [1,2] {
        var a=Person(species:species,p:.zero,goal:.zero)
        Study.require(a.drinkingMotion(1).dip==0)
        a.atCup=BowlVisit(key:"rim",slot:.zero,start:0)
        var last:Float=0
        for tick in 1...7 {
            a.atCup?.hold=tick
            Study.require(abs(a.drinkingMotion(0).dip-last)<0.00001)
            last=a.drinkingMotion(1).dip
            if tick<7 {Study.require(a.drinkingMotion(1).lap<1)}
        }
        Study.require(last==1 && a.drinkingMotion(1).lap==1)
        for age in 1...5 {
            a.atCup?.leaving=age
            Study.require(abs(a.drinkingMotion(0).dip-last)<0.00001)
            let next=a.drinkingMotion(1).dip
            Study.require(next<last)
            last=next
        }
        Study.require(last==0)
    }
    try cupTiming()
    try visitorReplay()
    var baseline=Archive()
    for _ in 0..<488 {baseline.forward()}
    for target in ["pet:4","pet:5","person:2"] {
        var a=baseline
        let p=a.world.people.first{$0.actorKey==target}!.p
        guard let bowl=a.inject(2,p,request:"rim",recipient:target) else {Study.fail("placement")}
        print("placed",target,p,bowl)
        var control=a.world
        for i in control.people.indices {control.people[i].flee=control.tick+30}
        for _ in 0..<22 {control.step()}
        Study.require((control.sips ?? []).isEmpty)
        var minDistance:Float=99,minOther:Float=99
        for j in 1...160 {
            a.forward()
            for sip in a.world.sips ?? [] where sip.tick==a.world.tick {
                let actor=a.world.people.first{$0.actorKey==sip.actor}!
                Study.require((actor.atCup?.hold ?? 0)>=(actor.species==0 ? 17:7))
                Study.require(abs(distance(actor.p,bowl)-actor.reach(a.world.tick))<0.026)
            }
            if j==13 {a=try PropertyListDecoder().decode(Archive.self,from:PropertyListEncoder().encode(a))}
            let active=a.world.people.filter{$0.atCup != nil}
            Study.require(active.count<=1)
            for b in a.world.people {
                let d=distance(b.p,bowl)
                minDistance=min(minDistance,d)
                if b.atCup==nil {minOther=min(minOther,d)}
                if j%10==1 && b.actorKey==target {print(j,b.intent,d,b.atCup?.hold ?? -1,b.thirst)}
            }
        }
        print("min",minDistance,minOther,"sips",(a.world.sips ?? []).map{($0.actor,$0.tick,$0.before,$0.after)})
        Study.require(a.world.sips?.first?.actor==target && minOther>=0.36)
        try Test.same(a.world,a.past(a.world.tick).world)
    }
}

// Current commands allow a deliberate cup return. Old records carry no flag.
func cupTiming()throws {
    var base=Archive()
    for _ in 0..<488 {base.forward()}
    let actor=base.world.people.first{$0.identity==2}!
    for current in [false,true] {
        var a=base
        _=a.inject(2,actor.p,request:"timing",recipient:"person:2")
        if !current {
            a.commands[a.commands.count-1].cupReturn=nil
            a.world.gifts[a.world.gifts.count-1].cupReturn=nil
            a.world.effects[a.world.effects.count-1].cupReturn=nil
        }
        var release=0
        var thirst:Float?
        for _ in 1...112 {
            a.forward()
            let subject=a.world.people.first{$0.identity==2}!
            if subject.atCup?.hold==20 {
                var interruption=a.world
                let idx=interruption.people.firstIndex{$0.identity==2}!
                interruption.people[idx].flee=interruption.tick+30
                let prior=interruption.sips?.first?.after
                interruption.step()
                Study.require(interruption.people[idx].atCup==nil && interruption.people[idx].intent != "水飲み")
                Study.require(interruption.sips?.first?.after==prior)
                print("cup interrupted",current,interruption.people[idx].intent)
            }
            if let step=subject.atCup?.leaving {
                release+=1
                if step==0 {thirst=subject.thirst}
                Study.require(abs(subject.thirst-(thirst!+Float(step)*0.00082))<0.00001)
                if step==3 {
                    let copy=try PropertyListDecoder().decode(Archive.self,from:PropertyListEncoder().encode(a))
                    try Test.same(copy.past(copy.world.tick).world,a.world)
                    a=copy
                }
            }
        }
        print("cup return ticks",current,release)
        Study.require(release==(current ? 23:6))
        Study.require(a.world.sips?.filter{$0.actor=="person:2" && $0.request=="timing"}.count==1)
        try Test.same(a.world,a.past(a.world.tick).world)
    }
}

func hydrologyTrials() throws {
    // 1. Closed catchment conservation, non-negativity, finiteness, impervious runoff, and deep groundwater lag.
    do {
        var porousAir=Atmosphere(), porousBed=Reservoir()
        var pavedAir=Atmosphere(), pavedBed=Reservoir()
        let stock0=porousAir.balance(porousBed)
        porousAir.override=80; pavedAir.override=80
        var porousRunoff=0.0, pavedRunoff=0.0
        for p in 1...(80*12) {
            let h=Float(p%80)*24/80
            if p==81 { porousAir.override = -800; pavedAir.override = -800 }
            _=porousAir.stepHydrology(&porousBed,h,24,14,120,Float(p),0.8,0.04)
            _=pavedAir.stepHydrology(&pavedBed,h,24,14,120,Float(p),0.4,0.45)
            porousRunoff+=porousAir.runoffRate ?? 0
            pavedRunoff+=pavedAir.runoffRate ?? 0
            Study.require(abs(porousAir.balance(porousBed)-stock0)<1e-9)
            Study.require(abs(pavedAir.balance(pavedBed)-stock0)<1e-9)
            for v in [porousBed.soil,porousBed.fast,porousBed.slow,porousBed.flux,porousAir.river,porousAir.sea,porousAir.cloud] {
                Study.require(v.isFinite && v>=0)
            }
            for w in [porousBed.wetTop,porousBed.wetMid,porousBed.wetDeep] {
                Study.require(w.isFinite && w>=0 && w<=1)
            }
        }
        // Urbanized impervious surface sheds strictly more runoff than porous woodland.
        Study.require(pavedRunoff>porousRunoff*1.5)
        // After 11 dry days following a storm, topsoil dries faster than deep groundwater.
        Study.require(porousBed.wetTop<porousBed.wetDeep && porousBed.slow>0 && porousBed.flux>0)
        print("hydrology conservation, impervious runoff & groundwater lag OK",
              String(format:"runoff %.2f vs %.2f wetTop %.3f < wetDeep %.3f",porousRunoff,pavedRunoff,porousBed.wetTop,porousBed.wetDeep))
    }

    // 2. Controlled village drought vs normal vs long-rain comparison with identical initial village & explicit water audit.
    let start=Date(timeIntervalSince1970:1_797_224_400)
    let zone=TimeZone(secondsFromGMT:9*3600)!
    let t0=CivilOrigin.instant(start)
    let hiroshima=Region.japan(false)
    var hSetting=Setting()
    hSetting.coastline=true; hSetting.terrain=1; hSetting.latitude=hiroshima.lat; hSetting.climate=hiroshima.climate
    var established=Archive.natural(seed:81,setting:hSetting,region:hiroshima,at:start,zone:zone)
    _=established.resume(at:t0+180*Season.day)
    let initialPop=established.world.population
    let initialFarms=established.world.lots.filter{$0.use == .farm}.count
    Study.require(initialPop>=15 && initialFarms>=3)

    func runScenario(_ override:Int) -> (waterEnd:Float, foodEnd:Float, riverEnd:Double, soilEnd:Double, grassEnd:Float, rainInflow:Double, unbackedInflow:Double, farmWorkPct:Double, shelterPct:Double, lowFarm:Float, upFarm:Float) {
        var a=established
        a.world.food=50; a.world.water=50
        a.world.atmosphere?.override=override
        let bal0=a.world.atmosphere!.balance(a.world.reservoir)
        var rainIn=0.0, unbacked=0.0
        var farmWork=0, shelter=0, samples=0
        for _ in 0..<(15*80) {
            var probe=a.world
            probe.season?.span=Season.pulse
            probe.season?.advance(probe.setting.origin!)
            probe.environment()
            let budget=probe.pulseWaterBudget()
            rainIn+=Double(budget.rainCatchment)
            unbacked+=Double(budget.unbackedInflow)
            a.advanceCalendar(Season.pulse,reset:false)
            let w=a.world
            Study.require(abs(w.atmosphere!.balance(w.reservoir)-bal0)<1e-8)
            Study.require(w.food.isFinite && w.food>=0 && w.food<=180)
            Study.require(w.water.isFinite && w.water>=0 && w.water<=180)
            for p in w.people where p.species==0 {
                samples+=1
                if p.intent=="畑仕事" {farmWork+=1}
                if p.intent=="雨宿り" {shelter+=1}
            }
        }
        let w=a.world
        let farms=w.lots.indices.filter{w.lots[$0].use == .farm}.sorted{bank(w.site($0))<bank(w.site($1))}
        return (w.water,w.food,w.atmosphere!.river,w.reservoir.soil,w.ecology.grass,
                rainIn,unbacked,Double(farmWork)*100/Double(max(1,samples)),Double(shelter)*100/Double(max(1,samples)),
                w.farmMoisture(farms.first!),w.farmMoisture(farms.last!))
    }

    let dry=runScenario(-1200)
    let normal=runScenario(0)
    let wet=runScenario(360)
    Study.require(dry.rainInflow==0 && dry.unbackedInflow==0 && normal.unbackedInflow==0 && wet.unbackedInflow==0)
    // Drought honestly drains village water (no unbacked creation), lowers soil/river/grass, and lowers food yield.
    Study.require(dry.waterEnd<50 && dry.waterEnd<normal.waterEnd && dry.riverEnd<normal.riverEnd && dry.soilEnd<normal.soilEnd)
    Study.require(dry.foodEnd<normal.foodEnd && dry.grassEnd<normal.grassEnd)
    // Prolonged heavy rain gives more village water than normal, but lower harvest than balanced sun+rain due to waterlogging.
    Study.require(wet.waterEnd>normal.waterEnd && wet.foodEnd<normal.foodEnd)
    // Spatial terrain contrast: riverside lowland farm stays moister than upland farm.
    Study.require(normal.lowFarm>normal.upFarm)
    // Villagers work fields more in dry/normal spells and shelter more in long rain.
    Study.require(dry.farmWorkPct>wet.farmWorkPct && wet.shelterPct>dry.shelterPct)
    print("controlled scenarios OK",
          String(format:"pop=%d farms=%d dry(W=%.1f,F=%.1f) norm(W=%.1f,F=%.1f,low=%.3f>up=%.3f) wet(W=%.1f,F=%.1f)",
                 initialPop,initialFarms,dry.waterEnd,dry.foodEnd,normal.waterEnd,normal.foodEnd,normal.lowFarm,normal.upFarm,wet.waterEnd,wet.foodEnd))

    // 3. Extreme conditions: 60-day drought, 30-day deluge, extreme cold/altitude, extreme heat.
    for (label,temp,alt,ov,days) in [
        ("60d-drought",Float(32),Float(0),-4800,60),
        ("30d-deluge",Float(22),Float(0),2400,30),
        ("alpine-cold",Float(-15),Float(2500),0,20),
        ("heatwave",Float(42),Float(0),-1600,20)
    ] {
        var s=hSetting
        s.altitude=alt
        s.climate=Climate(tmax:Array(repeating:temp+3,count:12),tmin:Array(repeating:temp-3,count:12),ppt:Array(repeating:110,count:12))
        var a=Archive.natural(seed:81,setting:s,region:hiroshima,at:start,zone:zone)
        _=a.resume(at:t0+40*Season.day)
        let bal0=a.world.atmosphere!.balance(a.world.reservoir)
        a.world.atmosphere?.override=ov
        for _ in 0..<(days*80) {
            a.advanceCalendar(Season.pulse,reset:false)
            let w=a.world
            Study.require(abs(w.atmosphere!.balance(w.reservoir)-bal0)<1e-8)
            Study.require(w.food.isFinite && w.food>=0 && w.food<=180)
            Study.require(w.water.isFinite && w.water>=0 && w.water<=180)
            Study.require(w.waterInNature.isFinite && w.waterInNature>=0)
            Study.require(w.reservoir.soil.isFinite && w.reservoir.soil>=0)
            Study.require(w.reservoir.wetTop.isFinite && w.reservoir.wetTop>=0 && w.reservoir.wetTop<=1)
            for l in w.lots where l.use == .farm {
                let m=l.moisture ?? 0
                Study.require(m.isFinite && m>=0 && m<=1)
            }
        }
        print("extreme OK",label,"soil",String(format:"%.2f",a.world.reservoir.soil),"water",String(format:"%.1f",a.world.water),"food",String(format:"%.1f",a.world.food))
    }

    // 4. Determinism: same seed, pause/resume split, mid-save reload, and past replay from tick 0.
    do {
        let dir=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at:dir) }
        var a=Archive.natural(seed:81,setting:hSetting,region:hiroshima,at:start,zone:zone)
        var b=Archive.natural(seed:81,setting:hSetting,region:hiroshima,at:start,zone:zone)
        _=a.resume(at:t0+95*Season.day)
        // b pauses at day 30, saves/reloads at day 60, then resumes to day 95.
        _=b.resume(at:t0+30*Season.day)
        _=b.resume(at:t0+60*Season.day)
        let store=Store(url:dir.appendingPathComponent("mid.plist"))
        try store.save(&b)
        b=try store.load()
        _=b.resume(at:t0+95*Season.day)
        try Test.same(a.world,b.world)
        // Replay from tick 0 with zero snapshots must reproduce live world identically.
        var noSnap=b
        noSnap.snapshots=[]
        try Test.same(noSnap.past(b.world.tick).world,b.world)
        // Active-speed steps + manual weather toggle replay cleanly.
        b.inject(5,.zero)
        for _ in 0..<240 { b.forward() }
        var noSnap2=b
        noSnap2.snapshots=[]
        try Test.same(noSnap2.past(b.world.tick).world,b.world)
        print("determinism, pause/resume, mid-save reload & rewind OK")
    }

    // 5. Multi-seed regional development sustainability & seasonal contrast regression.
    do {
        let hakodate=Region.japan(true)
        var kSetting=Setting()
        kSetting.coastline=true; kSetting.terrain=2; kSetting.latitude=hakodate.lat; kSetting.climate=hakodate.climate
        var hiroWinter=0, hiroSummer=0, hakoWinter=0
        for (name,seed,set,reg) in [
            ("hiroshima-81",UInt64(81),hSetting,hiroshima as Region?),
            ("hiroshima-13",UInt64(13),hSetting,hiroshima as Region?),
            ("hakodate-37",UInt64(37),kSetting,hakodate as Region?),
            ("default-81",UInt64(81),Setting(),nil as Region?)
        ] {
            var a=Archive.natural(seed:seed,setting:set,region:reg,at:start,zone:zone)
            var monthly=Array(repeating:0,count:12)
            var foodDryDays=0, waterDryDays=0
            for d in 1...365 {
                var hadRain=false
                for _ in 0..<80 {
                    a.advanceCalendar(Season.pulse,reset:false)
                    if a.world.rain {hadRain=true}
                }
                if hadRain {monthly[a.world.month]+=1}
                if d>=40 && a.world.food<5 {foodDryDays+=1}
                if d>=40 && a.world.water<5 {waterDryDays+=1}
            }
            let w=a.world
            Study.require(w.era>=3 && w.population>=20 && w.lots.filter{$0.use == .farm}.count>=3)
            Study.require(foodDryDays<30 && waterDryDays<30)
            if name=="hiroshima-81" {
                hiroWinter=monthly[0]+monthly[1]+monthly[11]
                hiroSummer=monthly[5]+monthly[6]
            } else if name=="hakodate-37" {
                hakoWinter=monthly[0]+monthly[1]+monthly[11]
            }
            print("regional sustainability OK",name,"era",w.era,"pop",w.population,"farms",w.lots.filter{$0.use == .farm}.count,"rainDays",monthly.reduce(0,+))
        }
        // Hiroshima June-July rainy season exceeds Hiroshima winter; Hakodate winter exceeds Hiroshima winter.
        Study.require(hiroSummer>hiroWinter && hakoWinter>hiroWinter)
        print("seasonal contrast OK hiroWinter=\(hiroWinter) hiroJunJul=\(hiroSummer) hakoWinter=\(hakoWinter)")
    }

    // 6. Per-parcel farm visual state & Japanese observation label checks (continuity, per-lot contrast, legacy preservation).
    do {
        let classic=World(seed:81)
        Study.require(classic.farmVisualState(2)==nil)
        Study.require(classic.farmStatusLabel(2)=="畑 #3　Esc 解除")
        var v8=established.world
        v8.season?.hydrology=nil
        Study.require(v8.lots.indices.allSatisfy{v8.farmVisualState($0)==nil})
        var v9=established.world
        let farms=v9.lots.indices.filter{v9.lots[$0].use == .farm}.sorted{bank(v9.site($0))<bank(v9.site($1))}
        Study.require(farms.count>=2)
        let lowLot=farms.first!, upLot=farms.last!
        // Distinct moisture values on two parcels in the same world yield distinct visual states & labels.
        v9.lots[lowLot].moisture=0.64
        v9.lots[upLot].moisture=0.18
        v9.rain=false
        let lowVis=Study.value(v9.farmVisualState(lowLot))
        let upVis=Study.value(v9.farmVisualState(upLot))
        Study.require(lowVis.w==1 && upVis.w==1 && lowVis.x>upVis.x+0.4 && lowVis.y>upVis.y)
        Study.require(v9.farmStatusLabel(lowLot)?.contains("適湿") == true && v9.farmStatusLabel(lowLot)?.contains("川沿い") == true)
        Study.require(v9.farmStatusLabel(upLot)?.contains("乾燥") == true && v9.farmStatusLabel(upLot)?.contains("高台") == true)
        // Continuity when rain flag flips off: visual moisture & surface wetness do not jump discontinuously.
        v9.lots[lowLot].moisture=0.92
        v9.rain=true
        let duringRain=Study.value(v9.farmVisualState(lowLot))
        v9.rain=false
        let afterRain=Study.value(v9.farmVisualState(lowLot))
        Study.require(duringRain.x==afterRain.x && duringRain.z==afterRain.z)
        Study.require(v9.farmStatusLabel(lowLot)?.contains("過湿") == true)
        print("farm visual state & observation label OK",v9.farmStatusLabel(lowLot) ?? "",v9.farmStatusLabel(upLot) ?? "")
    }

    // 7. Post-rain shelter return in v9 (grace window, anti-thrash, no teleport, state separation, v8 invariance).
    do {
        var a=established
        a.world.atmosphere?.override=240
        for _ in 0..<240 { a.advanceCalendar(Season.pulse,reset:false) }
        let shelterDuringRain=a.world.people.filter{$0.species==0 && $0.intent=="雨宿り"}.count
        Study.require(shelterDuringRain>=8,"expected residents sheltering during rain")
        // Stop rain: brief 1-pulse clearing must not thrash all sheltering residents out immediately.
        a.world.atmosphere?.override = -240
        var maxDisp:Float=0
        func stepAndMeasure(_ arch:inout Archive,_ count:Int,_ span:Int) {
            for _ in 0..<count {
                let prev=arch.world.people
                if span>=Season.pulse { arch.advanceCalendar(Season.pulse,reset:false) }
                else { arch.forward() }
                for i in 0..<min(prev.count,arch.world.people.count) {
                    let before=prev[i],after=arch.world.people[i]
                    let delta=distance(before.p,after.p)
                    if span>=Season.pulse && arch.world.socialStart != nil {
                        // An 18-minute pulse can now integrate multiple strides. Check
                        // displacement against the actual distance walked, including
                        // the rounding cost of accumulating gait in single precision.
                        guard before.passage?.inside != true,after.passage?.inside != true else {continue}
                        let scale=arch.world.resident(after)?.stature(arch.world.familyTime) ?? 1
                        let k:Float=after.species==0 ? 5.24/scale:after.species==1 ? 13.2:17
                        let walked=(after.gait-before.gait+25*after.gait.ulp)/k
                        Study.require(delta<=walked+0.002,"post-rain stride missing \(i): \(delta) m, walked \(walked) m")
                        maxDisp=max(maxDisp,delta/Float(arch.world.footfalls(after)))
                    } else {maxDisp=max(maxDisp,delta)}
                }
            }
        }
        stepAndMeasure(&a,1,Season.pulse)
        Study.require(!a.world.rain)
        let shelterAt1=a.world.people.filter{$0.species==0 && $0.intent=="雨宿り"}.count
        Study.require(shelterAt1>0,"brief 1-pulse clear break should not empty shelter immediately")
        // Within 5 dry pulses (~1.5h) all sheltering residents return smoothly without teleporting.
        stepAndMeasure(&a,4,Season.pulse)
        let shelterAt5=a.world.people.filter{$0.species==0 && $0.intent=="雨宿り"}.count
        Study.require(shelterAt5==0,"all residents should leave 雨宿り within 5 dry pulses, got \(shelterAt5)")
        Study.require(maxDisp<0.65,"post-rain displacement per stride, maxDisp=\(maxDisp)")
        // At +80 pulses (24h dry) shelter remains 0.
        for _ in 0..<75 { a.advanceCalendar(Season.pulse,reset:false) }
        Study.require(a.world.people.filter{$0.species==0 && $0.intent=="雨宿り"}.count==0)

        // Active-speed (1x, span=1) post-rain return: natural 4..9s staggered grace without teleport.
        var act=established
        // 120 pulses after a 14:00 start is 02:00. Test sleep then and
        // keep raining until the following afternoon to test pedestrians.
        act.world.atmosphere?.override=160
        for _ in 0..<120 { act.advanceCalendar(Season.pulse,reset:false) }
        Study.require(act.world.hour>=1.99 && act.world.hour<2.01)
        Study.require(act.world.people.filter{$0.species==0 && $0.passage?.inside==true}.count>=6,
                      "overnight rain should leave sleeping residents inside")
        for _ in 0..<40 { act.advanceCalendar(Season.pulse,reset:false) }
        act.world.season?.span=1
        act.world.atmosphere?.override = -120
        act.world.rain=false
        let activeStart=act.world.people.filter{$0.species==0 && $0.intent=="雨宿り"}.count
        Study.require(activeStart>=6)
        maxDisp=0
        stepAndMeasure(&act,20,1)
        let activeAt2s=act.world.people.filter{$0.species==0 && $0.intent=="雨宿り"}.count
        Study.require(activeAt2s>0,"active-speed clearing should keep short grace at 2s")
        stepAndMeasure(&act,75,1)
        let activeAt95=act.world.people.filter{$0.species==0 && $0.intent=="雨宿り"}.count
        Study.require(activeAt95==0,"active-speed residents should return within 9.5s, got \(activeAt95)")
        Study.require(maxDisp<0.65,"no teleport at active speed, maxDisp=\(maxDisp)")

        // Hazard evacuation ("避難") must remain untouched when rain stops.
        var haz=established.world
        haz.rain=false; haz.season?.dryTicks=20
        haz.people[0].intent="避難"; haz.people[0].flee=haz.tick+60; haz.people[0].next=haz.tick+60
        haz.step()
        Study.require(haz.people[0].intent=="避難")

        // Legacy v8 (hydrology == nil) invariance: dryTicks stays nil and shelter next is untouched.
        var v8=established.world
        v8.season?.hydrology=nil; v8.season?.dryTicks=nil; v8.rain=false
        v8.people[0].intent="雨宿り"; v8.people[0].next=v8.tick+150
        let savedNext=v8.people[0].next
        v8.step()
        Study.require(v8.season?.dryTicks==nil && v8.people[0].next==savedNext && v8.people[0].intent=="雨宿り")
        print("post-rain shelter return OK rain=\(shelterDuringRain) +1p=\(shelterAt1) +5p=\(shelterAt5) active=\(activeStart)->\(activeAt2s)->\(activeAt95) maxDisp=\(String(format:"%.3f",maxDisp))")
    }
}
