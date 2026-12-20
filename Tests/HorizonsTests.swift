import Foundation

func horizonsTests(long:Bool=false)throws {
    typealias Gate=Horizons.Chapter
    let gates=Gate.allCases
    for i in gates.indices {
        let g=gates[i],d=g.rawValue
        let lower=Horizons(days:d-1,era:4)
        let present=Horizons(days:d,era:4)
        Study.require(!lower.reached(g) && present.reached(g) && present.chapter==g)
        Study.require(lower.chapter==(i==0 ? nil:gates[i-1]))
        Study.require(!Horizons(days:36500,era:2).reached(g))
        Study.require(!Horizons(days:36500,era:4,inhabited:false).reached(g))
        Study.require(!g.announcement.isEmpty && !g.title.isEmpty && !g.period.isEmpty)
    }
    for d in 0...3660 {
        let h=Horizons(days:d,era:4)
        Study.require((h.rail == .none) == (d<258))
        Study.require((h.rail == .steam) == ((258..<272).contains(d)))
        Study.require((h.rail == .electric) == ((272..<313).contains(d)))
        Study.require((h.rail == .express) == (d>=313))
        Study.require(h.wartime == ((298...301).contains(d)))
        Study.require(h.recovery == ((302...304).contains(d)))
        Study.require((h.air == .none) == (d<305))
        Study.require((h.air == .propeller) == ((305..<311).contains(d)))
        Study.require((h.air == .jet) == ((311..<3650).contains(d)))
        Study.require((h.air == .future) == (d>=3650))
        Study.require((h.computer == .none) == (d<322))
        Study.require((h.computer == .desktop) == ((322..<328).contains(d)))
        Study.require((h.computer == .notebook) == (d>=328))
        Study.require(h.streetCamera == (d>=336))
        Study.require(h.smartphone == (d>=340))
        Study.require(h.drone == (d>=346))
        Study.require(h.solarStation == (d>=730))
        Study.require(h.airShuttle == (d>=1825))
        Study.require(h.spaceTravel == (d>=3650))
    }
    Study.require(World().horizons.chapter==nil)
    let p=Person(species:0,p:.zero,goal:.zero,identity:7)
    for d in [1,285,299,305,324,328,340,4000] {
        let clock=Horizons(days:d,era:4)
        let uses=(0..<12).map{clock.indoorActivity(p,at:$0*Horizons.session)}
        Study.require(uses.contains(.smartphone)==clock.smartphone)
        Study.require(uses.contains(.notebook)==clock.streetCamera)
        Study.require(clock.activityWeight(at:Horizons.session)==0 && clock.activityWeight(at:30)==1)
    }
    if long {
        for north in [false,true] {
            let bay=Region.japan(north)
            var setting=Setting()
            setting.coastline=true;setting.terrain=north ? 2:1
            setting.latitude=bay.lat;setting.climate=bay.climate
            setting.altitude=Float(bay.heights.reduce(0){$0+max($1,0)})/Float(bay.heights.count)
            var a=Archive.natural(seed:81,setting:setting,region:bay,
                at:Date(timeIntervalSince1970:1_797_224_400),zone:TimeZone(secondsFromGMT:32400)!)
            var last:Gate?
            var events=0
            for day in 1...3650 {
                a.advanceCalendar(Season.day,reset:false)
                let h=a.world.horizons
                Study.require(h.days==day && h.spaceTravel==(day>=3650))
                if let now=h.chapter,now != last {
                    let news=a.history.filter{$0.title==now.announcement}
                    Study.require(news.count==1 && news[0].day==day+1 && news[0].tick==a.world.tick)
                    let past=a.past(news[0].tick-1).world
                    Study.require(past.horizons.chapter==last)
                    Study.require(a.past(news[0].tick).world.horizons==h)
                    print("civic",setting.terrain,day,now.title,a.world.era,news[0].tick)
                    last=now;events+=1
                }
                if day==302 || day==305 {
                    let line=Study.value(a.world.lineage)
                    var first=0,second=0
                    var tested=[LifeEvent:Bool]()
                    for m in line.members {
                        let memories=m.life?.memories ?? []
                        let covered=memories.filter{$0.kind == .coveredWindows}
                        let lit=memories.filter{$0.kind == .lampsAgain}
                        Study.require(covered.count<=1 && lit.count<=1)
                        if !lit.isEmpty {Study.require(day==305)}
                        for entry in covered+lit {
                            let blackout=entry.kind == .coveredWindows
                            if blackout {first+=1} else {second+=1}
                            guard tested[entry.kind]==nil else {continue}
                            let w=a.past(entry.tick).world
                            let actor=Study.value(w.people.first{$0.identity==m.id})
                            Study.require(actor.passage?.inside==true && actor.passage?.lot==entry.lot)
                            Study.require(w.hour>=18 || w.hour<5)
                            Study.require(w.blackout==blackout && w.validResidentLives)
                            Study.require(w.lineage?.members[m.id].life?.memories.contains(entry)==true)
                            var next=w
                            next.observeEvening()
                            Study.require(w.lineage?.members[m.id].life==next.lineage?.members[m.id].life)
                            next.lineage?.members[m.id].life?.remember(entry.kind,w.tick,w.day)
                            Study.require(!next.validResidentLives)
                            tested[entry.kind]=true
                        }
                    }
                    Study.require(first>0 && (day==302 ? second==0:second>0))
                    print("evenings",setting.terrain,day,first,second)
                }
                if day==365 || day==3650 {
                    let data=try PropertyListEncoder().encode(a)
                    let decoded=try PropertyListDecoder().decode(Archive.self,from:data)
                    Study.require(decoded.world.horizons==h && decoded.validClock)
                    Study.require(decoded.past(a.world.tick-1).world.horizons.days==day-1)
                }
            }
            Study.require(events>=8 && last == .orbit)
        }
    }
    print("HORIZONS_OK",long ? "10 years both bays":"3661 boundaries")
}
