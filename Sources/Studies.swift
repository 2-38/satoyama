import MetalKit
func studies(_ r:Renderer,_ mode:String)throws ->Bool {
    if mode=="scale" || mode=="dimensions" {try scaleStudy(r,mode=="scale");return true}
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
    if mode=="rain" {
        var w=World()
        r.underground=Subsurface(mode:1,cut:2,depth:4.5)
        r.camera=r.underground.camera;r.showWater=true
        try movie(r,"rain",660){i in
            if i%330==0 {w=World();w.reservoir=Reservoir(soil:i==0 ? 0:3.95,slow:0)}
            w.rain=i%330<225
            w.step()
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
            if j<120 {r.camera=Camera(center:V(-8,1.73,31),yaw:0.33,pitch:0.34,radius:6)}
            else {r.camera=Camera(center:V(7.12,1.02,1.74),yaw:0.1+Float(j-120)*0.002,pitch:0.38,radius:3.76)}
            if i%3==0 {w.step()}
            return w
        }
        return true
    }
    if mode=="family" {
        var w=World(), sample=[World](),birth=false,hunt=false
        for _ in 0..<14500 {
            sample.append(w)
            if sample.count>36 { sample.removeFirst() }
            w.step()
            if w.ecology.animals.contains(where:{$0.species == .hare && $0.born==w.tick}) {birth=true;break}
        }
        guard birth,let baby=w.ecology.animals.last(where:{$0.species == .hare && $0.born==w.tick}) else {print("no birth");return true}
        let start=w
        var huntSample=[World]()
        var predator=World()
        for _ in 0..<11000 {
            huntSample.append(predator);if huntSample.count>38 {huntSample.removeFirst()}
            predator.step()
            if predator.ecology.killTick==predator.tick {hunt=true;break}
        }
        print("parent",baby.mother,"child",baby.id,"birth",start.tick,"hunt",hunt,predator.tick)
        let victim=predator.ecology.lastKill ?? P(0,3)
        var current=start
        try movie(r,"family",420){i in
            if i==210 { current=huntSample[0] }
            if i%3==0 {current.step()}
            let o=i<210 ? baby.p:victim
            r.camera=Camera(center:pos(o)+up*0.31,yaw:0.62,pitch:0.55,radius:i<210 ? 3.2:4.1)
            return current
        }
        return true
    }
    return false
}
