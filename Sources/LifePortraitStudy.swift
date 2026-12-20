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
    sitter.atCup=nil;sitter.crossing=nil;sitter.flee=0;sitter.trip=nil;sitter.assignment=nil;sitter.intent="休息"
    stage.people=[sitter];stage.council=nil;stage.rain=false
    let center=stage.footing(sitter.p)+up*member.stature(stage.familyTime)*1.61
    let fixed=Camera(center:center,yaw:0.22,pitch:0.026,radius:0.43)
    let scenarios:[(String,LifeMood,LifeEvent?)]=[
        ("01-calm",.calm,nil),("02-joy",.joy,.married),("03-worry",.worry,.shortWater),
        ("04-sadness",.sadness,.bereaved),("05-pride",.pride,.achieved),("06-lonely",.lonely,.alone)
    ]
    var controlled=[World]()
    func pose(_ w:World)->ConversationPose {ConversationPose(w,w.people[0],1)}
    for (tag,mood,reason) in scenarios {
        var test=stage
        var l=Study.value(member.life)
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
            try capture(renderer,test,output.appendingPathComponent(tag+".png").path,3840,2160,portrait:0)
            if mood == .joy || mood == .sadness {
                renderer.picture=read;renderer.clearPortrait();renderer.camera=fixed
                try capture(renderer,save,output.appendingPathComponent(tag+"-shared.png").path,3840,2160,portrait:0)
                renderer.picture=nil
            }
        }
        controlled.append(test)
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
        try movie(renderer,name,270,portrait:0){ i in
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
