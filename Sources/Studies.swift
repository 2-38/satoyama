import MetalKit
func studies(_ r:Renderer,_ mode:String)throws ->Bool {
    if ["recall","choices","dialogue","council","meal","decline","natural","stroll","postpone","record","late","again"].contains(mode) {try ResidentEngine.shared.loadStudy()}
    if mode=="portraits" || mode=="light" {try familyReport(r,true);return true}
    if mode=="late" {try lateAppointment(r);return true}
    if mode=="streets" {try streetComparison(r);return true}
    if mode=="reroute" {try replayAppointment(r);return true}
    if mode=="again" {try laterInvitation(r);return true}
    if ["encounter","fourth","schedule","turns","opening","later"].contains(mode) {try encounter(r,mode);return true}
    if mode=="coverage" {coverageStudy();return true}
    if mode=="recall" {try recallStudy();return true}
    if mode=="choices" {try choiceStudy();return true}
    if mode=="dialogue" {try dialogueStudy();return true}
    if mode=="resident-failures" {try failureStudy(r);return true}
    if mode=="offline" {missingService(r);return true}
    if ["council","meal","decline","natural","stroll","postpone"].contains(mode) {try consultation(r,mode);return true}
    if mode=="speciation" {try branchFilm(r);return true}
    if mode=="startup" || mode=="dawn" {try firstConversations(r,mode);return true}
    if mode=="relatives" {try familyReport(r);return true}
    if mode=="record" || mode=="relaunch" {try memoryStudy(r,mode=="record");return true}
    if mode=="arrival" {try arrivals(r);return true}
    if mode=="network" {try networkReport(r);return true}
    if mode=="small" || mode=="large" {try rangeReport(r,mode=="large");return true}
    if mode=="scale" || mode=="dimensions" {try scaleStudy(r,mode=="scale");return true}
    if mode=="gulls" {
        precondition(Watch.slots(World(setting:Setting(coastline:true))) == [0])
        for kind in 1...2 {
            let m=Mesh()
            m.gull(kind,0,0,0)
            let x=m.v.map{$0.p.x},z=m.v.map{$0.p.z}
            let length=z.max()!-z.min()!,span=x.max()!-x.min()!
            print("gull metres",kind,length,span)
            precondition(abs(length-(kind==1 ? 0.47:0.61))<0.001)
            precondition(abs(span-(kind==1 ? 1.20:1.35))<0.001)
        }
        for north in [false,true] {
            let region=Region.japan(north)
            var w=World(seed:81,setting:Setting(coastline:true,latitude:region.lat,climate:region.climate,terrain:north ? 2:1))
            r.region(region,81)
            precondition(Watch.slots(w) == (north ? [0,1,2]:[0,1]))
            let slot=north ? 2:1
            r.caption=Watch.title(w,slot)
            try movie(r,north ? "slaty":"blacktail",210){i in
                if i%3==0 {w.step()}
                r.fraction=Float(i%3)/3
                r.camera=Watch.view(w,w.seconds+(r.fraction-1)*0.1,slot)
                return w
            }
        }
        return true
    }
    if mode=="watch" {
        var w=World()
        try movie(r,"watch",420){i in
            if i%210==0 {
                let north=i>=210
                let region=Region.japan(north)
                w=World(setting:Setting(coastline:true,latitude:region.lat,climate:region.climate,terrain:north ? 2:1))
                r.region(region,81)
                r.caption=Watch.title(w)
            }
            if i%3==0 {w.step()}
            r.fraction=Float(i%3)/3
            r.camera=Watch.view(w,w.seconds+(r.fraction-1)*0.1)
            return w
        }
        return true
    }
    if mode=="quality" {
        var w=World()
        for _ in 0..<16 {w.step()}
        for (name,c) in [("full",overview),("settlement",Camera()),("residents",Camera(center:V(7,1.37,-0.17),yaw:0.026,pitch:0.167,radius:4.21)),("river",Camera(center:V(-0.61,0.68,-5.5),yaw:0.03,pitch:0.12,radius:3.58))] {
            r.camera=c
            try capture(r,w,name+".png")
        }
        for _ in 16..<7610 {w.step()}
        r.camera=Camera(center:V(0,4,0),yaw:-0.25,pitch:0.81,radius:78)
        try capture(r,w,"towers.png")
        r.underground=Subsurface(mode:2,progress:0.57)
        r.camera=r.underground.camera
        try capture(r,w,"tunnel.png")
        r.underground.mode=0
        w=World()
        var prev=w
        try movie(r,"quality",300){i in
            r.camera=Camera(center:V(4.7,1.45,-1.2),yaw:-0.95+Float(i)*0.0042,pitch:0.22,radius:8.45)
            if i%3==0 {prev=w;w.step()}
            r.fraction=Float(i%3)/3
            return w.interpolated(from:prev,r.fraction)
        }
        return true
    }
    if mode=="cycle" {
        var w=World()
        r.underground=Subsurface(mode:1,cut:2,depth:1)
        r.camera=Camera(center:V(4,-0.3,2),yaw:0,pitch:0.01,radius:27);r.showWater=true
        try movie(r,"cycle",480){i in
            for _ in 0..<4 {w.step()}
            return w
        }
        print("sea",w.atmosphere!.fromSea,"returned",w.atmosphere!.returned)
        return true
    }
    if mode=="rain" {
        var w=World()
        r.underground=Subsurface(mode:1,cut:2,depth:4.5)
        r.camera=Camera(center:V(4,-3.65,2),yaw:0,pitch:0.01,radius:14.8);r.showWater=true
        try movie(r,"rain",660){i in
            if i%330==0 {w=World();w.reservoir=Reservoir(soil:i==0 ? 0:3.95,slow:0)}
            w.rain=i%330<225
            w.tick+=1
            if w.tick%10==0 {w.reservoir.step(w.rain ? 0.29:0)}
            return w
        }
        return true
    }
    if mode=="biomes" {
        var w=World()
        try movie(r,"biomes",480){i in
            let j=i%240
            if j==0 {
                let north=i>=240
                let region=Region.japan(north)
                w=World(setting:Setting(coastline:true,latitude:region.lat,climate:region.climate,terrain:north ? 2:1))
                r.region(region,81)
            }
            if j<120 {r.camera=Camera(center:V(-8,1.73,31),yaw:3.14,pitch:0.3,radius:5)}
            else {r.camera=Camera(center:V(5.38+Float(j-120)*0.028,0.87,1.7),yaw:3.14,pitch:0.37,radius:1.47)}
            if i%3==0 {w.step()}
            return w
        }
        return true
    }
    if mode=="family" {
        var w=World(), hunt:World?,birth:World?,baby:Critter?
        for seed:UInt64 in 1...45 {
            w=World(seed:seed,setting:Setting(volcano:true))
            var ring=[World]()
            for _ in 0..<10400 {
                ring.append(w)
                if ring.count>32 { ring.removeFirst() }
                w.step()
                if w.hour<6.15 || w.hour>17.25 {continue}
                if birth==nil,let a=w.ecology.animals.first(where:{$0.species == .hare && $0.mother>0 && w.tick-$0.born<1250 && $0.p.y<34.2}) {
                    birth=w;baby=a
                }
                if hunt==nil && w.ecology.killTick==w.tick && (w.ecology.lastKill?.y ?? 0)>30 && (w.ecology.lastKill?.y ?? 0)<34.5 {
                    hunt=ring[0]
                }
                if birth != nil && hunt != nil {break}
            }
            if birth != nil && hunt != nil {break}
        }
        guard let birth,let hunt,let baby else {print("no sample",birth?.tick ?? -1,hunt?.tick ?? -1);return true}
        var future=hunt
        for _ in 0..<32 {future.step()}
        let victim=future.ecology.lastKill!
        print("birth",birth.tick,baby.p,baby.id,baby.mother,"hunt",hunt.tick,victim)
        w=birth
        var previous=w
        try movie(r,"family",420){i in
            if i==210 {w=hunt}
            if i%3==0 {previous=w;w.step()}
            r.fraction=Float(i%3)/3
            let view=w.interpolated(from:previous,r.fraction)
            let young=view.ecology.animals.first{$0.id==baby.id}?.p ?? baby.p
            let o=i<210 ? young:victim
            r.camera=Camera(center:pos(o)+up*0.21,yaw:0.08,pitch:0.69,radius:i<210 ? 2.17:3.16)
            return view
        }
        return true
    }
    return false
}
