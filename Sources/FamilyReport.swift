import MetalKit
extension Game {
    func portrait(_ id:Int,_ filename:String)throws {
        let w=world
        guard let a=w.people.first(where:{$0.identity==id}),let m=w.resident(a) else {return}
        selectFamily(Selection(group:0,id:id))
        let p=pos(a.p)+up*m.stature(w.tick)*(1.63-0.14*(1-smooth(0,16,Float(m.age(w.tick)))))
        renderer.camera=Camera(center:p,yaw:a.heading,pitch:0.017,radius:0.43)
        if hudHidden {renderer.reportHUD=nil} else {snapshotHUD()}
        try capture(renderer,w,filename+".png")
        if CommandLine.arguments.last=="light" && !filename.hasPrefix("trait") {
            for hour:Float in [8,16] {
                renderer.studySunHour=hour
                try capture(renderer,w,filename+"-sun"+String(Int(hour))+".png",3840,2160)
            }
            renderer.studySunHour=nil
        }
        renderer.camera.yaw+=0.65
        try capture(renderer,w,filename+"Angle.png")
    }
}
func familyReport(_ r:Renderer,_ closeup:Bool=false)throws {
    _=NSApplication.shared
    let g=Game(r,true);g.isPaused=true
    var w=World(seed:81)
    var sample:World?,young=0
    for _ in 0..<17500 {
        w.step()
        if closeup && w.hazards.contains(where:{$0.kind==6 && w.tick-$0.tick<85}) {continue}
        if w.tick%10 != 0 || w.hour<7 || w.hour>15 || w.rain {continue}
        if let a=w.people.first(where:{p in
            guard let m=w.resident(p),m.generation>1,m.age(w.tick)>=3,m.age(w.tick)<9,abs(p.p.x)<12 else {return false}
            let pair=w.people.filter{m.parents.contains($0.identity ?? -1)}
            guard pair.count==2,pair.contains(where:{distance($0.p,p.p)<2.5}) else {return false}
            for a in pair+[p] {
                let eye=a.p+P(sin(a.heading+0.17),cos(a.heading+0.17))*0.42
                if w.people.contains(where:{$0.species==0 && $0.identity != a.identity && distance($0.p,eye)<0.44}) {return false}
            }
            return true
        }) {
            young=a.identity!;sample=w;break
        }
    }
    guard let chosen=sample else {print("missing child");return}
    w=chosen;g.archive.world=w;g.hudHidden=closeup
    let m=w.lineage!.members[young]
    print("family",young,w.tick,m.parents)
    try g.portrait(m.parents[0],"mother");try g.portrait(m.parents[1],"father");try g.portrait(young,"child")
    let p=w.people.first{$0.identity==young}!
    r.camera=Camera(center:pos(p.p)+up*0.9,yaw:1.57,pitch:0.31,radius:3.33).unobstructed(w)
    try capture(r,w,"together.png")
    print("child",young,w.tick)
    // Synthetic endpoint stress tests only. Real portraits above retain their actual genome.
    for endpoint in [0,1] {
        var trial=w
        for index in 0..<10 {
            trial.lineage!.members[young].inherited.genes[index]=Float(endpoint)
        }
        g.archive.world=trial
        try g.portrait(young,"trait"+String(endpoint))
    }
    g.archive.world=w
    if closeup {return}
    try movie(r,"generations",540){i in
        if i<180 {
            if i%3==0 {w.step()}
            let p=w.people.first{$0.identity==young}!
            r.camera=Camera(center:pos(p.p)+up*0.83,yaw:1.54,pitch:0.24,radius:3.04).unobstructed(w)
        } else {
            for _ in 0..<395 {w.step()}
            r.camera=overview
            if i%8==0,let recent=w.lineage?.members.max(by:{$0.generation<$1.generation}) {
                g.genealogy=Selection(group:0,id:recent.id);g.follow=nil
            }
        }
        if i%8==0 {g.archive.world=w;g.snapshotHUD()}
        return w
    }
    g.archive.world=w
    g.snapshotHUD()
    try capture(r,w,"tree.png")
    for group in 1...2 {
        w=World()
        for _ in 0..<19000 {
            w.step()
            if w.hour<7 || w.hour>17 || w.rain {continue}
            if group==1,let a=w.people.first(where:{($0.pet?.mother ?? 0)>0 && abs($0.p.x)<12}) {
                guard let pet=a.pet,let parent=w.people.first(where:{$0.pet?.id==pet.mother}) else {continue}
                if distance(parent.p,a.p)>4 {continue}
                g.archive.world=w
                for (name,b) in [("pet",a),("adult",parent)] {
                    g.selectFamily(Selection(group:1,id:b.pet!.id))
                    r.camera=Camera(center:pos(b.p)+up*0.18,yaw:1.52,pitch:0.48,radius:0.85).unobstructed(w)
                    g.snapshotHUD();try capture(r,w,name+".png")
                }
                break
            }
            if group==2,let a=w.ecology.animals.first(where:{$0.mother>0 && $0.species == .hare}) {
                g.archive.world=w;g.selectFamily(Selection(group:2,id:a.id))
                r.camera=Camera(center:pos(a.p)+up*0.18,yaw:1.34,pitch:0.65,radius:0.78)
                g.snapshotHUD();try capture(r,w,"wildtree.png");break
            }
        }
    }
}
