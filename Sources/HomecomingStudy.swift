import MetalKit

// A recorded settlement is allowed to make its own choices. On the final
// approach we switch to 1x and follow a resident through the front door.
// Tests at other styles below use controlled copies of that same approach.
func homecomingStudy(_ renderer:Renderer)throws {
    let args=CommandLine.arguments
    let out=args.firstIndex(of:"--out").flatMap {args.dropFirst($0+1).first}.map{URL(fileURLWithPath:$0)}
    let record=args.contains("--capture")
    Study.require(!record || out != nil,"--capture needs --out")
    if let out {try FileManager.default.createDirectory(at:out,withIntermediateDirectories:true)}
    let bay=Region.japan(false)
    var setting=Setting()
    setting.coastline=true;setting.terrain=1;setting.latitude=bay.lat;setting.climate=bay.climate
    setting.altitude=Float(bay.heights.reduce(0){$0+max($1,0)})/Float(bay.heights.count)
    var village=Archive.natural(seed:81,setting:setting,region:bay,
            at:Date(timeIntervalSince1970:1_797_224_400),zone:TimeZone(secondsFromGMT:32400)!)
    village.advanceCalendar(48*Season.day)
    if let region=village.region {renderer.region(region,village.origin)}
    let prior=renderer.camera
    defer {renderer.camera=prior;renderer.fraction=1;renderer.picture=nil}
    let decoder=PropertyListDecoder()

    func still(_ world:World,_ name:String,_ pose:Camera,_ picture:Scenery?=nil)throws {
        renderer.picture=picture;renderer.camera=pose;renderer.fraction=1
        defer {renderer.picture=nil}
        guard let out else {return}
        try capture(renderer,world,out.appendingPathComponent(name+".png").path,3840,2160)
    }

    func handoff(_ w:World,_ id:Int)throws->(Scenery,World) {
        var picture=Scenery(w,bay)
        picture.motion=[Scenery.Motion(w,0),Scenery.Motion(w,0.1)]
        let bytes=Study.value(picture.encoded())
        let view=try decoder.decode(Scenery.self,from:bytes)
        let copy=Study.value(view.scene(),"cannot restore a residential street")
        let visible=w.people.filter{$0.passage?.inside != true}
        Study.require(copy.people.count==visible.count && copy.lifeStart==nil && copy.socialStart==nil)
        Study.require(view.windowLight==w.windowLight && view.windowLight?.count==36)
        let poses=Study.value(view.motion?.last).decode()
        for p in w.people where p.passage?.inside==true {
            if let serial=p.identity ?? p.pet?.id {
                Study.require(poses[Scenery.Motion.key(p.species,serial)]==nil,"indoor person in motion")
                Study.require(view.figures?.contains{$0.species==p.species && $0.serial==serial}==false)
            }
        }
        for (before,after) in zip(visible,copy.people) {
            Study.require(after.passage?.arrived==nil && after.passage?.lot==before.passage?.lot)
            if let trip=before.passage {
                let left=DoorMotion(before,trip,w,1,nil)
                let right=DoorMotion(after,Study.value(after.passage),copy,1,nil)
                Study.require(left.point==right.point && left.phase==right.phase && left.open==right.open)
            }
        }
        var bad=view
        bad.windowLight?.removeLast()
        Study.require(bad.scene()==nil)
        if let i=view.figures?.firstIndex(where:{$0.serial==id && $0.species==0 && $0.entry != nil}) {
            bad=view
            bad.figures?[i].entry=Scenery.ThresholdView(Doorway(lot:1000,step:9))
            Study.require(bad.scene()==nil)
        }
        return (view,copy)
    }

    var observed=[World](),who = -1,begin=0
    search:for _ in 0..<(80*90) {
        village.advanceCalendar(Season.pulse)
        let w=village.world
        guard w.hour>=18,w.hour<24,!w.rain,!w.activeHazard else {continue}
        for p in w.people where p.intent=="帰宅" && p.crossing==nil && p.detour==nil {
            guard let r=w.resident(p),w.builtDoor(r.home),r.age(w.familyTime)>=18,
                  distance(p.p,w.nightDestination(r,r.home))<3.8 else {continue}
            var take=village
            var frames=[w],start=0
            for _ in 1...(60+Doorway.frames) {
                take.forward()
                let frame=take.world
                guard let a=frame.people.first(where:{$0.identity==r.id}) else {break}
                frames.append(frame)
                if let trip=a.passage {
                    if start==0 {start=frames.count-1}
                    if trip.inside && frames.count==start+Doorway.frames {
                        observed=frames;who=r.id;begin=start
                        break search
                    }
                } else if start>0 {break}
            }
        }
    }
    let final=Study.value(observed.last,"no continuous natural arrival")
    let person=Study.value(final.people.first(where:{$0.identity==who}))
    let index=Study.value(person.passage).lot
    let camera=Study.value(final.entranceView(person))
    let gate=final.threshold(at:index)
    let arriving=observed[begin+28]
    let shared=try handoff(arriving,who)
    let indoors=try handoff(final,who)
    Study.require(final.validResidentLives && final.validSocialPositions)
    print("arrival",final.day,final.hour,"id",who,"lot",index,"style",final.visibleHomeStyle(at:index),
          "tick",final.tick,"steps",observed.count-begin,"lead",begin,"sill",gate.sill,"height",gate.clearHeight)
    var last:V?,stride:Float=0,opening:Float=0
    var rows="tick,step,x,y,z,depth,pace,open\n"
    for w in observed[begin...] {
        let p=Study.value(w.people.first(where:{$0.identity==who}))
        let e=Study.value(p.passage)
        let shot=DoorMotion(p,e,w,1,nil)
        if let last {stride=max(stride,distance(shot.point,last))}
        last=shot.point;opening=max(opening,shot.open)
        let z=gate.depth(shot.point)
        rows+="\(w.tick),\(e.step),\(shot.point.x),\(shot.point.y),\(shot.point.z),\(z),\(shot.pace),\(shot.open)\n"
        Study.require(w.validSocialPositions && (0...1).contains(shot.open))
        if z > -0.25 && z<0.52 {Study.require(shot.open*gate.travel>0.31,"door closed on walker")}
    }
    Study.require(stride<0.26 && opening*gate.travel>0.32)
    try still(observed[max(0,begin-1)],"01-arrive",camera)
    try still(arriving,"02-step",camera)
    try still(shared.1,"02-step-shared",camera,shared.0)
    try still(observed[begin+41],"03-threshold",camera)
    try still(final,"04-home",camera)
    try still(indoors.1,"04-home-shared",camera,indoors.0)
    if let out {
        try rows.write(to:out.appendingPathComponent("steps.csv"),atomically:true,encoding:.utf8)
        if record {
            renderer.camera=camera
            try movie(renderer,out.appendingPathComponent("home").path,observed.count*3+30) { i in
                renderer.fraction=Float(i%3+1)/3
                return observed[min(observed.count-1,i/3)]
            }
            renderer.fraction=1
        }
    }
    // Hold the lens, exposure, light direction, time and material fixed.
    // Change only the numeric room level, never the simulated household.
    let after=Study.value(indoors.0.windowLight)
    var lit=indoors.0,dark=lit
    lit.windowLight?[index]=255;dark.windowLight?[index]=0
    var wide=camera;wide.radius=8.8;wide.pitch=0.215
    try still(indoors.1,"05-light",wide,lit)
    try still(indoors.1,"05-dark",wide,dark)
    if out != nil && args.contains("--styles") {
        try studyEntrances(arriving,who,index,still)
    }
    print("HOMECOMING_OK","peak stride",stride,"brightness",after[index],
          "outdoor",indoors.1.people.count,"of",final.people.count)
}

private func studyEntrances(_ source:World,_ who:Int,_ index:Int,
                            _ save:(World,String,Camera,Scenery?)throws->Void)throws {
    let actor=Study.value(source.people.firstIndex{$0.identity==who})
    for (n,style) in [HomeStyle.thatch,.tile,.modern,.twoStorey,.tile,.tile].enumerated() {
        var w=source
        w.lots[index].renewal=nil
        w.lots[index].use=n==4 ? .flat:n==5 ? .tower:.home
        w.lots[index].homeStyle=n<4 ? style:nil
        w.people[actor].passage?.step=33
        let door=w.threshold(at:index)
        for side:Float in [-1,1] {
            let pull=door.pull(side,1,false)
            Study.require(door.halfWidth-abs(pull.x)-0.013>0.009,
                          "inner handle clips jamb when fully open")
        }
        if n>=4 {
            // The same ground lobby exists below flats and tower blocks.
            let stoop=ApartmentEntry(w.site(index).y,fitStreet:true)
            Study.require(abs(door.height-0.687)<0.001 && door.platform==stoop.platform &&
                          door.lowerStep==stoop.depth && stoop.post-0.048>0.214)
        }
        w.people[actor].p=door.front+door.outward*1.77
        if n<4 {studyPulls(w,actor,n)}
        let camera=Study.value(w.entranceView(w.people[actor]))
        let shift=Int((14-w.hour)*Float(Season.hour))
        w.season?.elapsed+=shift
        try save(w,"style-\(n)-front",camera,nil)
        var side=camera;side.yaw+=0.54;side.pitch=0.33
        try save(w,"style-\(n)-side",side,nil)
    }
}

private func studyPulls(_ w:World,_ actor:Int,_ label:Int) {
    let door=w.threshold(at:Study.value(w.people[actor].passage).lot)
    let resident=Study.value(w.resident(w.people[actor]))
    for out in [false,true] {
        var transit:Float=10
        var n=0,nearest:Float=10,worst:Float=0,wall:Float=10,angle:Float=0
        for k in 1..<Doorway.frames {
            var p=w.people[actor]
            let step=Doorway(lot:resident.home,step:k,leaving:out)
            let d=DoorMotion(p,step,w,1,nil)
            guard d.reach>0 else {continue}
            p.heading=d.heading;p.pace=d.pace;p.gait=d.phase;p.p=P(d.point.x,d.point.z)
            let mesh=Mesh(instanced:true,strands:true)
            mesh.pose(d.point,p.heading)
            mesh.doorTrace={ side,p,k,vertices in
                let depth=door.depth(p)
                var near:Float=10
                for v in vertices {
                    let q=v.p.xyz,rad=length(P(q.x-p.x,q.z-p.z))
                    if abs(q.y-p.y)<0.09 {near=min(near,rad)}
                    let delta=door.depth(q)-depth
                    wall=min(wall,(out ? -delta:delta)+(out ? 0.065:0.064))
                }
                transit=min(transit,near)
                if k>=0.998 {nearest=min(nearest,near);worst=max(worst,near);n+=1}
                angle=max(angle,abs(sin(d.heading-door.angle)))
            }
            mesh.human(p,resident.id,w.era>=3,Float(k)*0.1,true,resident,w.familyTime,
                       stair:door,dip:d.lean,entry:d)
        }
        Study.require(n>10 && nearest>0.01295 && worst<0.0158 && transit>0.01295 && wall>0,
                      "fingers must grasp the pull and stay clear of the panel")
        print("rail",label,out ? "out":"in",n,"mm radial",nearest*1000,worst*1000,
              "transit",transit*1000,"min face clearance",wall*1000,"off-axis",angle)
    }
}
