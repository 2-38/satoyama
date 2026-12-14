import MetalKit
extension Game {
    func portrait(_ id:Int,_ filename:String)throws {
        let w=world
        guard let a=w.people.first(where:{$0.identity==id}),let m=w.resident(a) else {return}
        selectFamily(Selection(group:0,id:id))
        let p=pos(a.p)+up*m.stature(w.familyTime)*(1.63-0.14*(1-smooth(0,16,Float(m.age(w.familyTime)))))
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
            guard let m=w.resident(p),m.generation>1,m.age(w.familyTime)>=3,m.age(w.familyTime)<9,abs(p.p.x)<12 else {return false}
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
    print("family",young,w.tick,m.parents,"age",m.age(w.familyTime))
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

// Expression inspection. Borrow the village's people and light, keeping one
// subject still and clear of bystanders. Do not save these staging choices.
func faceStudy(_ renderer:Renderer) throws {
    var village=World(seed:81)
    while village.tick<488 {village.step()}
    village.era=3
    village.rain=false
    let show = !CommandLine.arguments.contains("--still")
    func subject(_ n:Int,_ frame:Int,_ age:Int,_ yaw:Float,_ radius:Float=0.40)->World {
        var w=village
        w.tick+=frame/3
        var a=w.people.first{$0.identity==n}!
        a.p=P(7,0);a.goal=a.p;a.heading=0;a.pace=0;a.intent="休息"
        a.atCup=nil
        w.people=[a]
        w.lineage!.members[n].born=w.tick-yearTicks*age
        let m=w.resident(a)!
        let youth=1-smooth(0,16,Float(m.age(w.familyTime)))
        renderer.fraction=Float(frame%3)/3
        let focus=w.footing(a.p)+up*m.stature(w.familyTime)*(1.61-0.12*youth)
        renderer.camera=Camera(center:focus,yaw:yaw,pitch:0.026,radius:radius)
        return w
    }
    // Exercise both levels of detail at the handoff between the neck
    // and the original neutral head, including the strongest street glance.
    var poses=0, joins=0, folded=0
    var minArea=Float.greatestFiniteMagnitude
    for n in 0...1 {
        for age in [4,12,28,74] {
            let w=subject(n,12,age,0)
            let a=w.people[0]
            let m=w.resident(a)!
            for detail in [true,false] {
                let boundary=Neckline.shape(m.female,detail).ring
                let span=boundary.count
                let rows=detail ? 5:3
                for yaw:Float in [-0.85,-0.47,0,0.47,0.85] {
                    for pitch:Float in [-0.14,0,0.14] {
                        var pose=ConversationPose()
                        pose.yaw=yaw;pose.pitch=pitch;pose.looking=true
                        let mesh=Mesh()
                        mesh.human(a,n,true,w.seconds,detail,m,w.tick,nil,pose,0.4)
                        Study.require(mesh.v.allSatisfy{dot($0.p,$0.p).isFinite && dot($0.n,$0.n).isFinite && dot($0.c,$0.c).isFinite})
                        let lower=mesh.v.count-span*rows
                        for u in mesh.v[..<lower] where u.n.w>30.5 && u.n.w<31.5 {
                            Study.require(Int((u.p.w*4).rounded())==age)
                        }
                        let j=mesh.i.count-6*span*rows
                        let start=Int(mesh.i[j+1])-boundary[0]
                        for k in 0..<span {
                            let p=j+k*6
                            Study.require(Int(mesh.i[p])==start+boundary[(k+1)%span] && Int(mesh.i[p+1])==start+boundary[k])
                            Study.require(Int(mesh.i[p+2])==lower+k && Int(mesh.i[p+5])==lower+(k+1)%span)
                            joins+=1
                        }
                        for k in stride(from:j,to:mesh.i.count,by:3) {
                            let u=mesh.v[Int(mesh.i[k])]
                            let v=mesh.v[Int(mesh.i[k+1])]
                            let r=mesh.v[Int(mesh.i[k+2])]
                            let normal=cross(v.p.xyz-u.p.xyz,r.p.xyz-u.p.xyz)
                            minArea=min(minArea,length(normal)*500000)
                            if dot(normal,u.n.xyz+v.n.xyz+r.n.xyz)<=0 {folded+=1}
                        }
                        poses+=1
                    }
                }
            }
        }
    }
    Study.require(poses==240 && folded==0 && minArea>0.1)
    print("neck poses",poses,"shared edges",joins,"smallest mm2",minArea,"folded",folded)
    var total=0,counts=[Int](),same=0
    for n in 0..<12 {
        var previous:Float=0
        var count=0
        for k in 0..<1800 {
            let t=Float(k)/30
            let one=EyeMotion(t,n,ConversationPose(),nil)
            let two=EyeMotion(t,n,ConversationPose(),nil)
            Study.require(one.gaze==two.gaze && one.lids==two.lids && one.blink==two.blink)
            Study.require((0...1).contains(one.lids) && length(one.gaze)<0.004)
            if previous<=0.92 && one.blink>0.92 {count+=1}
            if one.gaze==EyeMotion(t,n+1,ConversationPose(),nil).gaze {same+=1}
            previous=one.blink
            total+=1
        }
        counts.append(count)
    }
    Study.require(counts.allSatisfy{(9...17).contains($0)} && Set(counts).count>1 && same==0)
    print("eyes samples",total,"closures per minute",counts,"identical between neighbours",same)
    for (n,age) in [(0,28),(1,28),(0,4),(1,4),(0,74),(1,74)] {
        for (index,yaw) in [Float(0),0.94,1.7,2.86].enumerated() {
            let w=subject(n,43,age,yaw,index>1 ? 0.61:0.437)
            try capture(renderer,w,"head-\(n)-\(age)-\(index).png")
        }
    }
    if show {
        for n in 0...1 {
            try movie(renderer,"still-\(n)",180){i in subject(n,i,28,0.12,0.376)}
        }
    }
}
