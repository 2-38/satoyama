import MetalKit
extension Game {
    func portrait(_ id:Int,_ filename:String)throws {
        let w=world
        guard let a=w.people.first(where:{$0.identity==id}),let m=w.resident(a) else {return}
        selectFamily(Selection(group:0,id:id))
        let p=pos(a.p)+up*m.stature(w.tick)*1.63
        renderer.camera=Camera(center:p,yaw:a.heading+0.17,pitch:0.017,radius:0.59)
        snapshotHUD()
        try capture(renderer,w,filename+".png")
    }
}
func familyReport(_ r:Renderer)throws {
    _=NSApplication.shared
    let g=Game(r,true);g.isPaused=true
    var w=World(seed:81)
    var sample:World?,young=0
    for _ in 0..<17500 {
        w.step()
        if w.tick%10 != 0 || w.hour<7 || w.hour>15 || w.rain {continue}
        if let a=w.people.first(where:{p in
            guard let m=w.resident(p),m.generation>1,m.age(w.tick)>=3,m.age(w.tick)<9,abs(p.p.x)<10 else {return false}
            return w.people.contains{ x in x.identity==m.parents.first && distance(x.p,p.p)<1.87 }
        }) {
            young=a.identity!;sample=w;break
        }
    }
    guard let chosen=sample else {print("missing child");return}
    w=chosen;g.archive.world=w
    let m=w.lineage!.members[young]
    try g.portrait(m.parents[0],"mother");try g.portrait(m.parents[1],"father");try g.portrait(young,"child")
    let p=w.people.first{$0.identity==young}!
    r.camera=Camera(center:pos(p.p)+up*0.9,yaw:p.heading,pitch:0.36,radius:3.33)
    try capture(r,w,"together.png")
    print("child",young,w.tick)
    try movie(r,"generations",540){i in
        if i<180 {
            if i%3==0 {w.step()}
            let p=w.people.first{$0.identity==young}!
            r.camera=Camera(center:pos(p.p)+up*0.83,yaw:0.12,pitch:0.73,radius:3.94)
        } else {
            for _ in 0..<395 {w.step()}
            r.camera=overview
            if i%8==0,let recent=w.lineage?.members.max(by:{$0.generation<$1.generation}) {
                g.genealogy=Selection(group:0,id:recent.id)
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
                    r.camera=Camera(center:pos(b.p)+up*0.18,yaw:b.heading+0.68,pitch:0.35,radius:1.31)
                    g.snapshotHUD();try capture(r,w,name+".png")
                }
                break
            }
            if group==2,let a=w.ecology.animals.first(where:{$0.mother>0 && $0.species == .hare}) {
                g.archive.world=w;g.selectFamily(Selection(group:2,id:a.id))
                r.camera=Camera(center:pos(a.p)+up*0.18,yaw:3.14,pitch:0.72,radius:1.46)
                g.snapshotHUD();try capture(r,w,"wildtree.png");break
            }
        }
    }
}
