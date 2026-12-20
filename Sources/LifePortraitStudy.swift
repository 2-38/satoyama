import Foundation
import MetalKit

// Render a controlled comparison of the same resident in the same frame.
// Only the cloned mental state is varied. No event is put in a real village.
func lifePortraitStudy(_ renderer:Renderer)throws {
    let args=CommandLine.arguments
    let output=args.firstIndex(of:"--out").flatMap{args.dropFirst($0+1).first}.map{URL(fileURLWithPath:$0)}
    if let output {try FileManager.default.createDirectory(at:output,withIntermediateDirectories:true)}
    let bay=Region.japan(false)
    var setting=Setting()
    setting.coastline=true;setting.terrain=1;setting.latitude=bay.lat;setting.climate=bay.climate
    setting.altitude=Float(bay.heights.reduce(0){$0+max($1,0)})/Float(bay.heights.count)
    var village=Archive.natural(seed:81,setting:setting,region:bay,
        at:Date(timeIntervalSince1970:1_797_224_400),zone:TimeZone(secondsFromGMT:32400)!)
    if args.contains("--interaction") {
        try faceTimingStudy()
        try interactionStudy(renderer,village,output)
        return
    }
    village.advanceCalendar(365*Season.day)
    // Pick one common exposure between blinks. Never override the eye
    // animation or choose a different instant for a different expression.
    for _ in 0..<14 {
        if EyeMotion(village.world.seconds,11,ConversationPose(),nil).blink<0.01 {break}
        village.forward()
    }
    let world=village.world
    Study.require(EyeMotion(world.seconds,11,ConversationPose(),nil).blink<0.01)
    let encoder=JSONEncoder();encoder.outputFormatting = .sortedKeys
    let before=try encoder.encode(village)
    let member=Study.value(world.lineage?.members.first{$0.id==11})
    let actor=Study.value(world.people.first{$0.identity==member.id})
    var stage=world
    var sitter=actor
    sitter.p=P(7,0);sitter.goal=sitter.p;sitter.pace=0;sitter.heading=0;sitter.next=stage.tick+240
    sitter.passage=nil;sitter.detour=nil;sitter.visitID=nil;sitter.nearSince=nil
    sitter.atCup=nil;sitter.crossing=nil;sitter.flee=0;sitter.trip=nil;sitter.assignment=nil;sitter.intent="休息"
    stage.people=[sitter];stage.council=nil;stage.rain=false
    let center=stage.footing(sitter.p)+up*member.stature(stage.familyTime)*1.61
    let fixed=Camera(center:center,yaw:0.22,pitch:0.026,radius:0.43)
    let focus:Int?=args.contains("--fixed") ? nil:0
    let scenarios:[(String,LifeMood,LifeEvent?)]=[
        ("01-calm",.calm,nil),("02-joy",.joy,.married),("03-worry",.worry,.shortWater),
        ("04-sadness",.sadness,.bereaved),("05-pride",.pride,.achieved),("06-lonely",.lonely,.alone)
    ]
    let audit=args.contains("--mesh-fit") ? InteractionProjection():nil
    var controlled=[World]()
    func pose(_ w:World)->ConversationPose {ConversationPose(w,w.people[0],1)}
    for (tag,mood,reason) in scenarios {
        var test=stage
        var l=Study.value(member.life)
        l.continuity?.other=nil
        l.strength=mood == .calm ? 0:86;l.mood=mood;l.feeling=reason;l.feelingTick=test.tick-30
        test.lineage?.members[member.id].life=l
        let f=pose(test)
        Study.require(!f.engaged && f.jaw==0 && f.gesture==0)
        Study.require((f.concern>0)==([LifeMood.worry,.sadness,.lonely].contains(mood)))
        Study.require((f.warmth>0)==(mood == .joy || mood == .pride))
        var picture=Scenery(test,bay)
        picture.motion=[Scenery.Motion(test,0),Scenery.Motion(test,0.1)]
        let raw=Study.value(picture.encoded())
        let read=try PropertyListDecoder().decode(Scenery.self,from:raw)
        let save=Study.value(read.scene())
        let face=read.figure(0)?.facialPose ?? ConversationPose()
        Study.require(face.warmth==f.warmth && face.concern==f.concern && face.brow==f.brow)
        Study.require(save.lifeStart==nil && save.lineage?.members.allSatisfy{$0.name.isEmpty && $0.life==nil}==true)
        // A different name, set of friendships, memories and ambition must
        // yield the exact same visual data while the same pose is on screen.
        var scrub=test
        l.memories=[];l.bonds=[];l.purpose=l.purpose == .food ? .home:.food
        l.goal=l.goal == .family ? .fields:.family
        scrub.lineage?.members[member.id].name="別の名前"
        scrub.lineage?.members[member.id].life=l
        var variant=Scenery(scrub,bay)
        variant.motion=[Scenery.Motion(scrub,0),Scenery.Motion(scrub,0.1)]
        let p1=try encoder.encode(picture),p2=try encoder.encode(variant)
        Study.require(p1==p2,"personal data leaked into the visual record")
        print("controlled",tag,member.id,member.name,"strength",l.strength,"warmth",f.warmth,"concern",f.concern,"brow",f.brow,"stored",raw.count)
        if let output {
            renderer.picture=nil;renderer.clearPortrait();renderer.fraction=1;renderer.camera=fixed
            try capture(renderer,test,output.appendingPathComponent(tag+".png").path,3840,2160,portrait:focus)
            if mood == .joy || mood == .sadness {
                renderer.picture=read;renderer.clearPortrait();renderer.camera=fixed
                try capture(renderer,save,output.appendingPathComponent(tag+"-shared.png").path,3840,2160,portrait:focus)
                renderer.picture=nil
            }
        }
        audit?.sample(test,sitter,member.id,f,1)
        controlled.append(test)
    }
    if let audit {
        // Sweep the same numerical poses through each other at one
        // instant. No assumption about the underlying simulation.
        var previous:ConversationPose?
        for i in 0...24 {
            let mix=Float(i)/24
            var frame=Scenery.Figure(sitter,stage)
            frame.restingFace=V(0.30*(1-mix),0.84*mix,0.0006-0.00012*mix)
            let pose=Study.value(frame.facialPose)
            let f=pose.performed(stage.seconds,member.id)
            if let previous {
                Study.require(abs(previous.pitch-f.pitch)<0.012 && abs(previous.brow-f.brow)<0.00006)
            }
            audit.sample(stage,sitter,member.id,pose,1)
            previous=f
        }
        // Test near the jaw-release threshold at the largest idle
        // smile in a minute. An added cheek movement alone must not
        // reveal a sliver of the upper row at the corners.
        var peak=stage,high:Float=0
        for i in 0..<600 {
            var w=stage;w.tick+=i
            let smile=EyeMotion(w.seconds,member.id,ConversationPose(),nil).restSmile
            if smile>high {peak=w;high=smile}
        }
        for amount:Float in [0.22,0.26,0.30] {
            var pose=ConversationPose()
            pose.warmth=0.30
            pose.warmth*=amount/pose.performed(peak.seconds,member.id).warmth
            let pressed=pose.performed(peak.seconds,member.id).articulated(member.age(peak.familyTime))
            Study.require(pressed.jaw==0)
            audit.sample(peak,sitter,member.id,pose,1)
        }
        audit.check()
    }
    var bad=Scenery(controlled[1]).figures![0]
    bad.restingFace=V(.infinity,0,0);Study.require(bad.facialPose==nil)
    bad.restingFace=V(1,0,10);Study.require(bad.facialPose==nil)
    var old=controlled[1]
    old.lineage?.members[member.id].life=nil
    Study.require(pose(old).warmth==0 && pose(old).concern==0)
    var rising=controlled[1]
    let now=rising.tick
    rising.lineage?.members[member.id].life?.feelingTick=now
    var prior:Float=0
    for n in 0...10 {
        rising.tick=now+n
        let value=pose(rising).warmth
        Study.require(value>=prior && value-prior<0.06)
        prior=value
    }
    Study.require(prior==pose(controlled[1]).warmth)
    if let output,args.contains("--capture") {
        let name=output.appendingPathComponent("expressions").path
        try movie(renderer,name,270,portrait:focus){ i in
            let segment=i/90
            let f=i%90
            var w=controlled[[0,1,3][segment]]
            if segment>0 {
                let onset=w.tick+segment*30+1
                w.lineage?.members[member.id].life?.feelingTick=onset
            }
            w.tick+=i/3
            renderer.fraction=Float(f%3)/3;renderer.camera=fixed
            return w
        }
    }
    let after=try encoder.encode(village)
    Study.require(before==after)
    print("LIFE_PORTRAITS_OK 6 moods shared numerical poses, zero private record difference")
}

// A real location and two versions of the same afternoon. In one the
// residents go about their business. In the other accept a possible walk
// with the game's own wording. No language model, saved game or UI.
private func interactionStudy(_ renderer:Renderer,_ village:Archive,_ output:URL?)throws {
    let args=CommandLine.arguments
    var base=village
    let day=args.firstIndex(of:"--sample-day").flatMap{args.dropFirst($0+1).first}.flatMap{Int($0)} ?? 323
    Study.require((1...720).contains(day))
    base.advanceCalendar(day*Season.day)
    let agree = !args.contains("--decline")
    func invited(_ a:Archive)->Archive? {
        let w=a.world
        guard !w.rain,let m=w.invitation(ahead:18),let hour=m.rendezvous,
              let q=m.personalLine(first:true,agree:false),let r=m.personalLine(first:false,agree:agree),
              let x=w.people.first(where:{$0.identity==m.receiver}),
              let y=w.people.first(where:{$0.identity==m.helper}),distance(x.p,y.p)>1 else {return nil}
        var copy=a
        let words=Answer(ask:true,agree:agree,request:q,reply:r,
                         proposed:agree ? hour:nil,confirmed:agree ? true:nil)
        return copy.resolve(m,words) ? copy:nil
    }
    let encoder=JSONEncoder();encoder.outputFormatting = .sortedKeys
    var before=try encoder.encode(base.world)
    // A camera fixed to the body position, never re-centred on animated
    // eyes. Leave the other people, terrain, sun and weather in place.
    func frame(_ w:World,_ id:Int)->Camera {
        let p=Study.value(w.people.first{$0.identity==id})
        let size=Study.value(w.resident(p)).stature(w.familyTime)
        return Camera(center:w.footing(p.p)+up*size*1.61+dir(p.heading)*size*0.022,
                      yaw:p.heading+0.175,pitch:0.026,radius:0.434)
    }
    renderer.picture=nil;renderer.clearPortrait()
    defer {renderer.picture=nil;renderer.clearPortrait();renderer.fraction=1}
    var portraits=0
    let audit=args.contains("--mesh-fit") ? InteractionProjection():nil
    func inspect(_ a:Archive,_ tag:String,_ who:[Int],_ length:Int,_ stills:[Int])throws {
        var record=[a.world],copy=a
        for _ in 0..<length {copy.forward();record.append(copy.world)}
        for id in who {
            let name=tag+"-"+String(id)
            let person=Study.value(a.world.people.first{$0.identity==id})
            let member=Study.value(a.world.resident(person))
            print(name,member.name,member.age(a.world.familyTime),person.p,person.intent,
                  member.life?.mood.label ?? "",member.life?.strength ?? 0)
            func sample(_ i:Int)->World {
                let j=i/3
                let sub=Float(i%3+1)/3
                let w=record[j+1].interpolated(from:record[j],sub)
                renderer.camera=frame(w,id);renderer.fraction=sub
                return w
            }
            var lines="frame,tick,sub,x,y,z,yaw,pitch,radius,jaw,round,wide,brow,warmth,concern,headX,headY,irisX,irisY,blink,lids,smile,hinge,shift\n"
            for i in 0..<(length*3) {
                let w=sample(i)
                let p=Study.value(w.people.first{$0.identity==id})
                let pose=ConversationPose(w,p,renderer.fraction)
                let time=w.seconds+(renderer.fraction-1)*0.1
                let f=pose.performed(time,id),view=renderer.camera
                let age=member.age(w.familyTime)
                let shape=HeadProfile(member,w.familyTime,1-smooth(0,16,Float(age)),member.stature(w.familyTime))
                let eye=EyeMotion(time,id,f,ServicePose(w,p,renderer.fraction),shape.upperLid)
                let mouth=f.articulated(age)
                audit?.sample(w,p,id,pose,renderer.fraction)
                if renderer.fraction==1 {
                    let figure=Scenery.Figure(p,w)
                    let saved=figure.facialPose ?? ConversationPose()
                    Study.require(pose==saved,"shared numeric pose differs")
                    if let job=w.council,pose.engaged,tag=="walk" {
                        let action=Study.value(Scenery.Motion.Action(w,p,id))
                        let bytes=try PropertyListEncoder().encode(action)
                        let sample=try PropertyListDecoder().decode(Scenery.Motion.Action.self,from:bytes)
                        Study.require(pose==sample.face)
                        if w.tick-job.at<24 {
                            // A future answer, including a refusal, must
                            // not influence the question or its listener.
                            var alternate=w
                            let other=Answer(ask:true,agree:!agree,request:job.answer.request,
                                             reply:agree ? "また今度。":"橋で会おう。")
                            alternate.council=Agreement(meeting:job.meeting,answer:other,phase:job.phase,at:job.at)
                            let changed=ConversationPose(alternate,p,1)
                            Study.require(pose==changed,"reaction before hearing a reply")
                        }
                        if i==17 {
                            var scene=Scenery(w,village.region)
                            scene.motion=[Scenery.Motion(w,0),Scenery.Motion(w,0.1)]
                            let raw=Study.value(scene.encoded())
                            let view=try PropertyListDecoder().decode(Scenery.self,from:raw)
                            let shared=Study.value(view.scene())
                            let record=Study.value(view.figures?.first{$0.species==0 && $0.serial==id})
                            Study.require(pose==record.facialPose && shared.council==nil)
                            if let output {
                                renderer.picture=view
                                try capture(renderer,shared,output.appendingPathComponent(name+"-17-shared.png").path,3840,2160)
                                renderer.picture=nil
                            }
                        }
                    }
                    portraits+=1
                }
                let row:[Float]=[Float(i),Float(w.tick),renderer.fraction,view.center.x,view.center.y,
                                 view.center.z,view.yaw,view.pitch,view.radius,f.jaw,f.round,f.wide,
                                 f.brow,f.warmth,f.concern,f.yaw+eye.restYaw,f.pitch,eye.gaze.x,eye.gaze.y,eye.blink,eye.lids,
                                 eye.smile(mouth),mouth.lowerArchDrop,pose.blinkShift ?? 0]
                Study.require(row.allSatisfy{$0.isFinite} && (0...1).contains(f.jaw) && (0...1).contains(eye.lids))
                lines+=row.map{String($0)}.joined(separator:",")+"\n"
                if let output,stills.contains(i) {
                    let file=output.appendingPathComponent(name+"-\(i).png").path
                    try capture(renderer,w,file,3840,2160)
                }
            }
            if let output {
                try lines.write(to:output.appendingPathComponent(name+".csv"),atomically:true,encoding:.utf8)
                if args.contains("--capture") {try movie(renderer,output.appendingPathComponent(name).path,length*3,sample)}
            }
        }
    }
    if let region=village.region {renderer.region(region,village.origin)}
    // An explicit subject also allows observation of an unprompted
    // feeling in the ordinary simulation without requiring an invitation.
    if let j=args.firstIndex(of:"--subject") {
        let id=Study.value(args.dropFirst(j+1).first.flatMap{Int($0)})
        try inspect(base,"daily",[id],40,[5,21,39,81])
        let after=try encoder.encode(base.world)
        Study.require(before==after)
        audit?.check()
        print("LIFE_DAILY_OK",portraits,"shared poses")
        return
    }
    // Locations can differ when the rules of settlement change.
    for _ in 0..<90 {
        if invited(base) != nil {break}
        base.advanceCalendar(Season.day)
    }
    before=try encoder.encode(base.world)
    var talk=Study.value(invited(base),"no invitation in this season")
    let job=Study.value(talk.world.council),start=base.world.tick
    let ids=[job.meeting.receiver,job.meeting.helper]
    print("interaction",base.world.day,start,ids,job.answer.request,job.answer.reply,job.finalLine ?? "")
    try inspect(base,"daily",[ids[0]],40,[21,81])
    try inspect(talk,"walk",ids,job.talkTicks-1,[17,54,111,126])
    for _ in 1..<job.talkTicks {talk.forward()}
    let live=try encoder.encode(talk.world),replay=try encoder.encode(talk.past(talk.world.tick).world)
    let after=try encoder.encode(base.world)
    Study.require(live==replay && before==after && talk.world.council?.phase==10)
    audit?.check()
    print("LIFE_INTERACTION_OK",portraits,"shared poses, replay identical")
}

// Exercise the timing curves between the 10 Hz snapshots. This measures
// actual samples and rig travel, not recognition of emotions by viewers.
private func faceTimingStudy()throws {
    var changes=0,closures=0,largest:Float=0,speed:Float=0
    for n in 0..<256 {
        let id=n%23,habit=FaceRhythm(id)
        let start=Float(n)*2.4
        let cue=0.34+1.73*FaceRhythm(id,n).value(22)
        var still=ConversationPose()
        still.engaged=true
        var before=0,after=0,prior:Float=0,last:Float=0
        var adjusted=false
        for step in 0...240 {
            let t=Float(step)*0.01
            var turn=still
            turn.blinkShift=habit.adjustment(start,cue,t)
            if let shift=turn.blinkShift {
                largest=max(largest,abs(shift))
                adjusted=adjusted || abs(shift)>0.001
            }
            let a=EyeMotion(start+t,id,still,nil).blink
            let b=EyeMotion(start+t,id,turn,nil).blink
            if step==0 || step==240 {Study.require(a==b)}
            if step>0 {
                if prior<0.99 && a>=0.99 {before+=1}
                if last<0.99 && b>=0.99 {after+=1}
                speed=max(speed,abs(b-last))
            }
            prior=a;last=b
        }
        Study.require(before==after,"lost or added a blink")
        closures+=before
        if adjusted {changes+=1}
    }
    Study.require(changes>0 && changes<128 && largest<=0.20 && speed<0.21)
    print("listener windows 256, blink peaks",closures,"changed timing",changes,
          "max seconds",largest,"max change per 10ms",speed)
    // Vowels share existing jaw, rounding and spread channels. Audit
    // their combined mandibular excursion after the smile correction.
    let habit=FaceRhythm(13,41)
    var travel=[Float]()
    for kana in ["あ","え","お","い","う"] {
        let phrase=SpeechPhrase(kana,habit)
        let v=phrase.shape((phrase.onset+phrase.end)*0.5)
        var f=ConversationPose()
        f.engaged=true;f.warmth=0.09;f.jaw=v.x;f.round=v.y;f.wide=v.z
        travel.append(f.articulated(28).lowerArchDrop)
    }
    for i in 1..<travel.count {Study.require(travel[i-1]>travel[i])}
    let targets=["あ","た","ま"].map{SpeechPhrase($0,habit)}
    let attack=targets.map{$0.shape($0.onset+0.043).x}
    Study.require(attack[0]>attack[1] && attack[1]>attack[2])
    Study.require(SpeechPhrase("きょ",habit).end==SpeechPhrase("き",habit).end)
    Study.require(SpeechPhrase("コー",habit).end>SpeechPhrase("コ",habit).end)
    let line=SpeechPhrase("あ、また会おう。",habit)
    Study.require(line.shape(Study.value(line.pause)).x==0)
    Study.require(line.shape(0) == .zero && line.shape(2.4) == .zero)
    for text in ["","…","、 ！。","水を、もらえる？",String(repeating:"ま",count:48)] {
        let phrase=SpeechPhrase(text,habit)
        for i in 0...240 {
            let q=phrase.shape(Float(i)*0.01)
            Study.require((0...1).contains(q.x) && q.y>=0 && q.z>=0 && q.y+q.z<=1)
        }
    }
    let old=try JSONEncoder().encode(ConversationPose())
    let plain=try JSONDecoder().decode(ConversationPose.self,from:old)
    Study.require(plain.blinkShift==nil)
    print("jaw travel mm a/e/o/i/u",travel)
}

// Optional CPU projection of exactly the poses sampled for the film.
// Work in a local body frame to keep submillimetre measurements stable.
// Other actors and hats do not mask defects in a lid or mouth.
private final class InteractionProjection {
    let top=Piece.upperTeeth.shape(3),bottom=Piece.lowerTeeth.shape(3)
    var frames=0,still=0,views=0,closed=0,teeth=0,leak=0,overlap=0
    var eyeLeak:Float=0
    func sample(_ w:World,_ p:Person,_ id:Int,_ pose:ConversationPose,_ sub:Float) {
        let member=Study.value(w.resident(p)),time=w.seconds+(sub-1)*0.1
        let model=Mesh(instanced:true)
        model.human(p,id,w.era>=3,time,true,member,w.familyTime,nil,pose,sub,
                    nil,nil,ServicePose(w,p,sub))
        let f=pose.performed(time,id),eyes=EyeMotion(time,id,f,nil)
        let mouth=f.articulated(member.age(w.familyTime))
        let quiet=mouth.jaw==0
        let center=f.yaw+eyes.restYaw
        for side:Float in [-0.47,0,0.47] {
            let angle=center+side
            var image=FaceProjection(440,248)
            let exposed=image.mouth(model,top,bottom,P(angle,f.pitch),check:true)
            let enamel=image.layer.filter{abs($0)==141}.count
            if quiet {
                let cavity=image.layer.filter{$0==143 || $0==142}.count
                leak=max(leak,cavity+enamel)
                still+=1
            } else if enamel>0 {teeth+=1}
            overlap=max(overlap,exposed)
            if eyes.blink>=0.995 {
                eyeLeak=max(eyeLeak,FaceProjection.visibleIris(model,angle,f.pitch))
                closed+=1
            }
            views+=1
        }
        frames+=1
    }
    func check() {
        print("projection frames",frames,"views",views,"rest",still,"max exposed at rest",leak,
              "views with teeth",teeth,"max samples over skin",overlap,"closed",closed,"max mm²",eyeLeak)
        Study.require(views==3*frames && leak==0 && overlap==0 && eyeLeak==0)
    }
}
