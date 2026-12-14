import MetalKit
import simd

// Reconstruct recorded replies at their original ticks. The camera is the
// only observer. Keep paths, weather, bystanders and stock at world values.
func exchangeStudy(_ renderer:Renderer) throws {
    let show = !CommandLine.arguments.contains("--still")
    let all:[(UInt64,[(Int,Int,String,Int,Int,String,String)])]=[
    (13,[
        (433,506,"散歩",4,0,"夕方、一緒に散歩しない？","うん、行きたいな。じゃあ17時に橋で会おうね。"),
        (1189,1287,"水",4,5,"水、少しだけ汲んでくれる？","うん、大丈夫だよ。水を汲んでくるね。"),
        (2128,2191,"食事",3,1,"今日、食事を分けてくれる？","うん、いいよ。ご飯持ってくるね。"),
        (3276,3359,"水",9,12,"水を一杯もらえる？","うん、大丈夫だよ。水を汲んでくるね。"),
        (4520,4607,"水",5,1,"のどが渇いたな。水を一杯もらえる？","うん、いいよ。水を汲んでくるね。")]),
    (81,[
        (434,520,"散歩",3,1,"夕方、一緒に散歩しない？","うん、いいよ。じゃあ17時に橋でね。"),
        (2126,2211,"水",2,1,"水一杯もらえる？","うん、いいよ。水を汲んでくるね。"),
        (2890,2950,"水",5,12,"ちょっと、水汲んでくれない？","うん、いいよ。水を汲んでくるね。"),
        (3355,3436,"水",6,2,"のどが渇いたな。水を一杯もらえる？","うん、大丈夫だよ。水汲んでくるね。"),
        (4517,4595,"水",6,9,"のどが渇いたな。水を一杯もらえる？","うん、大丈夫だよ。水汲んでくるね。")]),
    (37,[
        (645,734,"食事",4,0,"もしよかったら、ご飯一人分、分けてくれない？","うん、ご飯を持ってくるよ。"),
        (2710,2801,"散歩",2,5,"夕方、一緒に散歩しない？","うん、いいよ。じゃあ、17時に橋で会おうね。"),
        (3355,3451,"水",1,12,"水を汲んで、一杯もらえる？","うん、大丈夫だよ。水を汲んでくるね。"),
        (4670,4744,"水",17,15,"喉渇いたから水汲んでくれる？","それなら水を汲んでくるね。")])]
    // A contact estimate, measured after all stature and heading changes.
    // Compare skin samples with the closed, rotationally symmetric profile
    // of the vessel. This is not a triangle/triangle collision solver.
    func handDistance(_ mesh:Mesh,_ center:V,_ size:Float,_ food:Bool)->P {
        let profile:[P]=food
            ? [P(0,0),P(0.047,0),P(0.049,0.009),P(0.064,0.014),P(0.083,0.028),
               P(0.094,0.045),P(0.101,0.068),P(0.102,0.079),P(0,0.079)]
            : [P(0,-0.045),P(0.034,-0.045),P(0.048,0.030),P(0.049,0.036),P(0.051,0.044),P(0,0.045)]
        var gap:Float=1,penetration:Float=0
        for v in mesh.v where v.n.w==20 || abs(v.n.w-118)<0.1 {
            let d=(v.p.xyz-center)/size
            if length_squared(d)>0.028 {continue}
            let r=sqrt(d.x*d.x+d.z*d.z)
            let p=P(r,d.y)
            var near:Float=1
            var inside=false
            for (a,b) in zip(profile,profile.dropFirst()) {
                let edge=b-a
                near=min(near,distance(p,a+sat(dot(p-a,edge)/length_squared(edge))*edge))
                if d.y>=a.y && d.y<b.y && r<=a.x+edge.x*(d.y-a.y)/edge.y {inside=true}
            }
            gap=min(gap,near)
            if inside {penetration=max(penetration,near)}
        }
        return P(gap,penetration)*size*1000
    }
    // The saver receives numeric poses only. A round trip must leave one
    // visible dish after advancing from the previous sample by half a tick.
    func checkScene(_ previous:World,_ w:World) throws {
        var frame=Scenery(w)
        frame.motion=[Scenery.Motion(previous,1),Scenery.Motion(w,1.1)]
        let encoded=Study.value(frame.encoded(),"scene encoding failed")
        let decoded=try PropertyListDecoder().decode(Scenery.self,from:encoded)
        var scene=Study.value(decoded.scene(),"invalid scene")
        var copy:Scenery?=decoded
        let player=Scenery.Playback(decoded)
        player.apply(&scene,&copy,3.7)
        let transfer=Study.value(w.council,"no handover")
        let poses=Study.value(copy?.figures,"missing figures").compactMap(\.service)
        Study.require(poses.count==2 && poses.filter(\.showDish).count==1)
        Study.require(poses.allSatisfy{$0.phase==3 && $0.meal==(transfer.meeting.meal==true)})
        let t=Float(w.tick-transfer.at)+0.5
        Study.require(poses.allSatisfy{abs($0.elapsed-t)<0.001})
        Study.require(distance(Study.value(copy?.passing),Study.value(Mesh.passing(w,0.5)))<0.001)
        // No free-form requests, dialogue or reference to the model in
        // the numeric motion samples. A missing service is a legacy export.
        let old=ServicePose(legacy:"水を渡す",point:copy?.passing)
        Study.require(old?.showDish==true && ServicePose(legacy:"水を渡す",point:nil)==nil)
        var bad=decoded
        let k=Study.value(bad.figures?.firstIndex{$0.service != nil})
        bad.figures?[k].service?.elapsed = .infinity
        Study.require(bad.scene()==nil)
        let actor=Study.value(w.people.firstIndex{$0.identity==transfer.meeting.helper})
        var emergency=w
        emergency.people[actor].flee=w.tick+10
        Study.require(ServicePose(emergency,emergency.people[actor],0.5)==nil)
        let cameraMotion=DeliveryMotion()
        _=cameraMotion.sample(w,0.1)
        var reversed=w
        reversed.people[actor].heading+=Float.pi
        let normal=cameraMotion.sample(reversed,0.3)
        let repeated=cameraMotion.sample(reversed,0.3)
        Study.require(normal.people[actor].heading==repeated.people[actor].heading)
        Study.require(abs(normal.people[actor].heading-w.people[actor].heading)<0.1)
        let reset=cameraMotion.sample(reversed,0.2)
        Study.require(reset.people[actor].heading==reversed.people[actor].heading)
        print("scenery",w.tick,poses.count,poses[0].elapsed,encoded.count)
    }
    var rows="seed tick frame phase actor role upper_mm lower_mm wrist_x wrist_y wrist_z ground_x ground_z raw_x raw_z heading pace gait\n"
    var total=0,swaps=0,both=0,pairs=0
    var largest:Float=0
    var prevRim:Float=0,prevCenter=V.zero,maxGap:Float=0,deepest:Float=0
    for (seed,list) in all {
        let motion=DeliveryMotion()
        var prior=[Int:(index:Int,wrist:V)]()
        var a=Archive(seed:seed)
        var previous=a.world
        var active=[World]()
        var replayed=0
        func step() throws {
            previous=a.world
            a.forward()
            guard let c=a.world.council,c.meeting.rendezvous==nil else {return}
            let phase=c.phase,elapsed=a.world.tick-c.at
            guard phase==8 || phase==2 || phase==3 || (phase==4 && elapsed<=32) else {return}
            let moment=a.world.tick
            if phase==3 && elapsed==0 {
                let m=c.meeting
                let helper=Study.value(a.world.people.first{$0.identity==m.helper},"missing participant")
                let receiver=Study.value(a.world.people.first{$0.identity==m.receiver},"missing participant")
                print("pair",seed,m.item,moment,m.helper,m.receiver,distance(helper.p,receiver.p),helper.p,receiver.p)
                fflush(stdout)
            }
            if phase==3 && elapsed==18 {try checkScene(previous,a.world)}
            for j in 0..<3 {
                let fraction=Float(j)/3
                let raw=a.world.interpolated(from:previous,fraction)
                let w=motion.sample(raw,fraction)
                let point=Mesh.passing(w,fraction)
                let time=w.seconds+(fraction-1)*0.1
                for identity in [c.meeting.helper,c.meeting.receiver] {
                    let actor=Study.value(w.people.first{$0.identity==identity},"missing participant")
                    let member=Study.value(w.resident(actor))
                    let size=member.stature(moment)
                    func verify(_ ok:Bool,_ label:String) {
                        if !ok {
                            print("invalid",label,seed,moment,phase,j,actor.intent,identity)
                            fflush(stdout)
                            Study.fail(label)
                        }
                    }
                    verify(member.age(moment)>=18,"adult")
                    let mesh=Mesh()
                    mesh.pose(w.footing(actor.p),actor.heading)
                    let from=identity==c.meeting.helper
                    let role=from ? "giver":"taker"
                    let foot=mesh.base
                    let heading=actor.heading
                    let service=ServicePose(w,actor,fraction)
                    var counted=0
                    var held:V?
                    mesh.handTrace={s,root,elbow,wrist,plate,_,_ in
                        if s<0 {return}
                        let upper=distance(root,elbow)*1000*size,lower=distance(elbow,wrist)*1000*size
                        verify(abs(upper-size*296)<0.002 && abs(lower-size*268)<0.002,"arm-\(upper)-\(lower)")
                        func place(_ q:V)->V {foot+(cross(up,dir(heading))*q.x+up*q.y+dir(heading)*q.z)*size}
                        let p=place(wrist)
                        let index=moment*3+j
                        if let last=prior[identity],last.index+1==index {
                            largest=max(largest,distance(p,last.wrist))
                            pairs+=1
                        }
                        prior[identity]=(index,p)
                        if let plate {
                            // A participant can start drinking independently on
                            // the first tick after the shared action releases.
                            if service != nil || actor.intent != "水飲み" {
                                held=place(plate);counted+=1
                            } else {verify(phase==4 && elapsed>=24,"separate drink")}
                        }
                        let original=Study.value(raw.people.first{$0.identity==identity},"missing participant")
                        if phase==3 && elapsed>=9 {verify(distance(original.p,actor.p)<0.00001,"feet")}
                        let fields=[upper,lower,p.x,p.y,p.z,actor.p.x,actor.p.y,
                                    original.p.x,original.p.y,actor.heading,actor.pace,actor.gait]
                        verify(fields.allSatisfy{$0.isFinite},"coordinates")
                        rows+="\(seed) \(moment) \(j) \(phase) \(identity) \(role) "+fields.map{String($0)}.joined(separator:" ")+"\n"
                    }
                    mesh.human(actor,identity,w.era>=3,time,true,member,moment,
                               point,ConversationPose(w,actor,fraction),fraction,nil,nil,service,motion.readiness(identity))
                    mesh.handTrace=nil
                    verify(counted==(service?.showDish==true ? 1:0),"vessels-\(counted)-\(service?.showDish ?? false)")
                    if let point,let held,let service,service.taking==1,distance(point,held)>0.001 {
                        print("offset",seed,moment,j,role,distance(point,held))
                    }
                    if phase==3 && elapsed>=17 || (phase==4 && elapsed==0 && j==0) {
                        // During the common hold, both skin surfaces must be
                        // near the same bowl or cup, regardless of stature.
                        let gap=handDistance(mesh,Study.value(point),ServicePose.scale,c.meeting.meal==true)
                        if elapsed==18 && j==1 {
                            print("contact",seed,moment,c.meeting.item,role,gap.x,gap.y)
                            fflush(stdout)
                        }
                        maxGap=max(maxGap,gap.x)
                        deepest=max(deepest,gap.y)
                        both+=1
                    }
                    if let held,let service {
                        // Test the actual rendered rim after all scalings,
                        // not just the reference passed to the arm solver.
                        let dye=service.meal ? rgb(0xab4830):rgb(0xf1f1dc)
                        let nominal:Float=(service.meal ? 0.102:0.051)*ServicePose.scale
                        let axis=normalize(up-dir(actor.heading)*(0.70*service.tilt))
                        var outer:Float=0
                        for v in mesh.v where (v.n.w==7 || v.n.w==119) && length_squared(v.c.xyz-dye)<1e-9 {
                            let d=v.p.xyz-held
                            outer=max(outer,length(d-axis*dot(d,axis)))
                        }
                        verify(abs(outer-nominal)<0.00001,"rim-\(outer)-\(nominal)")
                        if phase==3 && elapsed==20 && j==2 {
                            prevRim=outer
                            prevCenter=held
                        }
                        if phase==4 && elapsed==0 && j==0 {
                            Study.require(abs(prevRim-outer)<0.00001)
                            Study.require(distance(prevCenter,held)<0.0001)
                            swaps+=1
                        }
                    }
                    verify(mesh.v.allSatisfy{(length_squared($0.p)+length_squared($0.n)+length_squared($0.c)).isFinite},"mesh")
                }
                if seed==13 && moment<2346 {active.append(raw)}
            }
            if phase==4 && elapsed==0 {
                Study.require(c.amount==0)
                replayed+=1
                print("delivered",seed,moment,c.receipt.replacingOccurrences(of:"\n",with:" "))
            }
            if seed==13 && phase==4 && elapsed==32 && moment<2346 {
                // Use the line between their feet at the transfer itself.
                // One or both people may have walked away when the clip ends.
                let first=Study.value(active.firstIndex{$0.council?.phase==3},"missing transfer")
                Study.require(active.indices.contains(first+123),"transfer recording too short")
                let w=active[first+21]
                let x=w.footing(Study.value(w.people.first{$0.identity==c.meeting.helper},"missing participant").p)
                let y=w.footing(Study.value(w.people.first{$0.identity==c.meeting.receiver},"missing participant").p)
                let target=(x+y)*0.5+up*1.20
                let name=c.meeting.meal==true ? "meal":"water"
                let yaw=atan2(y.x-x.x,y.z-x.z)+Float.pi*0.5
                let back=CommandLine.arguments.contains("--reverse")
                let side:Float=(back != (name=="water")) ? .pi:0
                renderer.camera=Camera(center:target,yaw:yaw+side,pitch:0.155,radius:1.45)
                for i in [0,27,63,94,123] {
                    renderer.fraction=Float(i%3)/3
                    try capture(renderer,active[first+i],"\(name)-\(i).png")
                }
                let frames=active.suffix(from:max(0,first-21))
                if show {
                    try movie(renderer,name,frames.count){index in
                        renderer.fraction=Float(index%3)/3
                        return frames[frames.startIndex+index]
                    }
                }
                active.removeAll()
            }
        }
        for (start,end,kind,x,y,request,reply) in list {
            while a.world.tick<start {try step()}
            let m=Study.value(a.world.nextConversation(ahead:72),"missing conversation")
            Study.require(m.receiver==x && m.helper==y && m.item==kind)
            let meet=m.rendezvous==nil ? nil:((start/2400)*2400+900)
            while a.world.tick<end {try step()}
            let answer=Answer(ask:true,agree:true,request:request,reply:reply,proposed:meet,
                              confirmed:meet==nil ? nil:true,engine:"Gemma 4 E4B")
            Study.require(a.resolve(m,answer))
        }
        while a.world.tick<5384 {try step()}
        print("deliveries",seed,replayed)
        total+=replayed
    }
    print("contact limits mm",maxGap,deepest,both,"swaps",swaps)
    print("wrist pairs",pairs,"peak mm",1000*largest)
    Study.require(pairs==5092 && largest<0.15)
    Study.require(maxGap<2 && deepest<1)
    Study.require(total==9 && swaps==total && both==total*26)
    try rows.write(to:URL(fileURLWithPath:"exchange.txt"),atomically:true,encoding:.utf8)
}
