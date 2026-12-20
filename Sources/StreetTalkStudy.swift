import MetalKit

// Let a new village run with no appointments from the player. Start
// observing at 1x before a possible encounter. Never reposition a pedestrian,
// substitute a relative or move the date forward while an exchange is filmed.
func streetTalkStudy(_ renderer:Renderer)throws {
    let args=CommandLine.arguments
    let dir=args.firstIndex(of:"--out").flatMap{args.dropFirst($0+1).first}.map{URL(fileURLWithPath:$0)}
    let record=args.contains("--capture")
    Study.require(!record || dir != nil,"--capture needs --out")
    if let dir {try FileManager.default.createDirectory(at:dir,withIntermediateDirectories:true)}
    let bay=Region.japan(false)
    var setting=Setting()
    setting.coastline=true;setting.terrain=1;setting.latitude=bay.lat;setting.climate=bay.climate
    setting.altitude=Float(bay.heights.reduce(0){$0+max($1,0)})/Float(bay.heights.count)
    var live=Archive.natural(seed:81,setting:setting,region:bay,
        at:Date(timeIntervalSince1970:1_797_224_400),zone:TimeZone(secondsFromGMT:32400)!)
    live.advanceCalendar(46*Season.day)
    if let r=live.region {renderer.region(r,live.origin)}
    let prior=renderer.camera
    defer {renderer.camera=prior;renderer.fraction=1;renderer.picture=nil}

    var frames=[World](),left = -1,right = -1,start = -1,duration=0
    search:for _ in 0..<(80*120) {
        live.advanceCalendar(Season.pulse)
        let w=live.world
        guard (9...15).contains(w.hour),!w.rain,!w.activeHazard else {continue}
        for p in w.people where p.visitID != nil && p.nearSince==nil && p.intent=="交流" {
            guard let m=w.resident(p),let id=p.visitID,m.age(w.familyTime)>=18,
                  let b=w.people.first(where:{$0.identity==id}),
                  let n=w.resident(b),n.age(w.familyTime)>=18,distance(p.p,b.p)<4.6,
                  m.life?.bonds.first(where:{$0.other==id})?.shared?.last != w.day else {continue}
            var sample=[w],take=live
            var ready:Int?
            for _ in 1...140 {
                take.forward()
                let world=take.world
                sample.append(world)
                guard let a=world.people.first(where:{$0.identity==m.id}),
                      let c=world.people.first(where:{$0.identity==id}) else {break}
                if let at=a.nearSince,c.nearSince==at,ready==nil {
                    if abs(a.p.x-c.p.x)<0.79 || distance(a.p,c.p)>1.35 {break}
                    ready=sample.count-1;duration=World.exchangeTicks(m.id,id,at)
                }
                if let f=ready,sample.count-1==f+duration {
                    guard a.visitID==nil,c.visitID==nil,
                          world.resident(a)?.life?.bonds.first(where:{$0.other==id})?.shared?.last==world.day,
                          world.resident(c)?.life?.bonds.first(where:{$0.other==m.id})?.shared?.last==world.day
                    else {break}
                    // Keep the original world intact. If someone else
                    // walked in front of this angle, wait for another
                    // encounter instead of erasing or relocating them.
                    let mid=(a.p+c.p)*0.5
                    let side=mid.y-Walkway.row(mid)
                    let blocked=sample[f...].contains{ scene in
                        scene.people.contains{ other in
                            other.identity != m.id && other.identity != id && other.species==0 &&
                            other.passage==nil && (other.p.y-mid.y)*side<0 &&
                            abs(other.p.y-mid.y)<1.80 && abs(other.p.x-mid.x)<1.26
                        }
                    }
                    if blocked {break}
                    let skip=max(0,f-14)
                    for _ in 0..<10 {take.forward();sample.append(take.world)}
                    frames=Array(sample.dropFirst(skip));start=f-skip;left=m.id;right=id
                    break search
                }
                if a.visitID != id || (ready != nil && a.nearSince==nil) {break}
            }
        }
    }
    Study.require(start>=0,"no voluntary street conversation")
    let w=frames[start+10]
    func person(_ w:World,_ id:Int)->Person {Study.value(w.people.first(where:{$0.identity==id}))}
    let a=person(w,left),b=person(w,right)
    func point(_ p:Person)->V {
        let r=Study.value(w.resident(p))
        return w.footing(p.p)+up*(1.344*r.stature(w.familyTime))
    }
    let center=(point(a)+point(b))*0.5
    let line=b.p-a.p
    let axis=P(line.y,-line.x)
    let front=(a.p.y-Walkway.row(a.p))*axis.y>0 ? -axis:axis
    let camera=Camera(center:center,yaw:atan2(front.x,front.y)+0.095,pitch:0.066,
                      radius:max(1.29,1.11*length(line)))
    renderer.camera=camera
    print("exchange",left,right,"at",a.p,b.p,"day",w.day,"hour",w.hour,
          "ticks",frames[start].tick,w.tick+duration-10,"lead",start,"camera",camera)
    var counts=[0,0],nod=[0,0]
    var series="tick,who,jaw,pitch,yaw,gazeX,gazeY,gesture,warmth,concern\n"
    for f in 1..<duration {
        let scene=frames[start+f]
        var voices=0
        for (index,id) in [left,right].enumerated() {
            let p=person(scene,id)
            let pose=ConversationPose(scene,p,1)
            Study.require(p.nearSince==frames[start].tick && pose.engaged && pose.targetDistance != nil)
            if pose.jaw>0.002 {counts[index]+=1;voices+=1}
            if pose.gesture==0 && pose.pitch < -0.055 {nod[index]+=1}
            series+="\(scene.tick),\(id),\(pose.jaw),\(pose.pitch),\(pose.yaw),\(pose.gaze.x),\(pose.gaze.y),\(pose.gesture),\(pose.warmth),\(pose.concern)\n"
        }
        Study.require(voices<=1,"both speaking")
    }
    Study.require(counts.min() ?? 0 > 5)
    var picture=Scenery(w,bay)
    picture.motion=[Scenery.Motion(w,0),Scenery.Motion(w,0.1)]
    let copy=try PropertyListDecoder().decode(Scenery.self,from:Study.value(picture.encoded()))
    let restored=Study.value(copy.scene())
    for id in [left,right] {
        let figure=Study.value(copy.figures?.first(where:{$0.species==0 && $0.serial==id}))
        Study.require(figure.facialPose==ConversationPose(w,person(w,id),1))
        Study.require(restored.people.allSatisfy{$0.visitID==nil && $0.nearSince==nil})
    }
    if let dir {
        try series.write(to:dir.appendingPathComponent("motion.csv"),atomically:true,encoding:.utf8)
        for f in [10,duration*3/8,duration*7/10,duration*7/8] {
            try capture(renderer,frames[start+f],dir.appendingPathComponent("pair\(f).png").path,3840,2160)
        }
        renderer.picture=copy
        try capture(renderer,restored,dir.appendingPathComponent("pair10-scenery.png").path,3840,2160)
        renderer.picture=nil
        if record {
            try movie(renderer,dir.appendingPathComponent("exchange").path,frames.count*3) { i in
                renderer.fraction=Float(i%3+1)/3
                return frames[i/3]
            }
        }
    }
    print("STREET_TALK_OK","jaw motion",counts,"pitch lower than -0.055",nod)
}
