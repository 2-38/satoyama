import Foundation

// Paired shadow evaluation. No inference and no action application. Compare
// both rankings against the same later state with a fixed response time.
func presenceTrials()throws {
    var tried=[0,0,0,0],ok=tried
    var voices=[[String:Int]](repeating:[:],count:4)
    for seed:UInt64 in [13,81,37,31,72,71] {
        var world=World(seed:seed)
        var queue=[Int:[(Int,Meeting)]]()
        for tick in 0...9600 {
            if let rows=queue.removeValue(forKey:tick) {
                for (j,m) in rows {
                    tried[j]+=1
                    if world.permits(m) {ok[j]+=1}
                    for id in [m.receiver,m.helper] {voices[j]["\(seed)-\(id)",default:0]+=1}
                }
            }
            for j in 0..<4 {
                let delay=j<2 ? 18:72
                if tick%(j<2 ? 20:80) != 0 || tick+delay>9600 {continue}
                let ahead=j%2==0 ? 0:delay
                let before=world
                if let m=world.invitation(ahead:ahead) ?? world.meeting(ahead:ahead) {
                    queue[tick+delay,default:[]].append((j,m))
                }
                if tick%2400==0 {try Test.same(before,world)}
            }
            world.step()
        }
    }
    for j in 0..<4 {
        let total=Double(2*tried[j])
        let shares=voices[j].values.map{Double($0)/total}
        print(j,"tried",tried[j],"permitted",ok[j],"voices",shares.count,"largest",shares.max() ?? 0,"HHI",shares.map{$0*$0}.reduce(0,+))
    }
}

func glanceTrials() throws {
    var a=Archive(seed:13)
    for _ in 0..<530 {a.forward()}
    let g=Glance(a.world.invitation(ahead:72)!,a.world.tick)
    let original=a.world
    Study.require(g.clear(original))
    for _ in 0..<80 {
        _=g.clear(a.world)
        a.forward()
    }
    Study.require(!g.clear(a.world) && a.commands.isEmpty)
    try Test.same(a.world,a.past(a.world.tick).world)
    try Test.same(original,a.past(530).world)
    var copy=original
    copy.rain=true
    Study.require(!g.clear(copy))
    copy=original
    copy.people[0].goal.x = -10
    Study.require(!g.clear(copy))
    copy=original
    copy.people[0].thirst=0.91
    Study.require(!g.clear(copy))
    copy=original
    copy.people[1].p=copy.people[0].p
    Study.require(!g.clear(copy))
    copy=original
    copy.act(Event(tick:copy.tick,kind:4,p:P(8,-1)))
    Study.require(!g.clear(copy))
    print("glance: pass")
}

// Vary just the sky over one ordinary encounter. Resolve no decisions here.
func talkRecoveryTests() throws {
    var scene=Archive(seed:81)
    while scene.world.tick<500 {scene.forward()}
    let saved=scene.world,walk=saved.invitation(ahead:72)!
    var clouded=saved
    clouded.atmosphere!.cloud=Atmosphere.rainThreshold(saved.precipitation)-0.20
    clouded.atmosphere!.evaporation=0.1
    let before=clouded
    let care=clouded.nextConversation(ahead:72)!
    Study.require(care.rendezvous==nil && care.meal==false)
    Study.require(clouded.nextConversation(ahead:18)?.rendezvous==walk.rendezvous)
    try Test.same(before,clouded)
    clouded.atmosphere!.override = -48
    Study.require(clouded.nextConversation(ahead:72)?.rendezvous==walk.rendezvous)
    clouded.atmosphere!.override=0
    clouded.atmosphere!.cloud=0
    Study.require(clouded.nextConversation(ahead:72)?.rendezvous==walk.rendezvous)
    clouded=before
    for i in clouded.people.indices {
        clouded.people[i].hunger=0.31;clouded.people[i].thirst=0.32
    }
    Study.require(clouded.nextConversation(ahead:72)?.rendezvous != nil)
    var clock=TalkRecovery()
    let yes=Answer(ask:true,agree:true,request:"夕方、散歩に行く？",reply:"17時に橋で会おう。")
    let no=Answer(ask:true,agree:false,request:yes.request,reply:"ごめん、行けないよ。")
    let silent=Answer(ask:false,agree:false,request:"",reply:"",silent:true)
    for answer in [no,silent] {
        Study.require(clock.delay(walk,answer,"rain",fast:true,at:40)==8)
    }
    Study.require(clock.delay(walk,nil,"rain",fast:true,at:40)==65)
    Study.require(clock.delay(walk,yes,nil,fast:true,at:40)==8)
    Study.require(clock.delay(walk,yes,"rain",fast:false,at:40)==8)
    for refusal in ["hazard","missing","stock","duplicate","prior-task","expired"] {
        Study.require(clock.delay(walk,yes,refusal,fast:true,at:40)==8)
    }
    Study.require(clock.delay(walk,yes,"rain",fast:true,at:40)==2)
    let flipped=Meeting(started:walk.started+80,helper:walk.receiver,receiver:walk.helper,site:walk.site,text:walk.text,rendezvous:walk.rendezvous)
    Study.require(clock.blocks(walk,at:42) && clock.blocks(flipped,at:42))
    Study.require(!clock.blocks(care,at:42))
    Study.require(clock.delay(care,yes,"helper-left",fast:true,at:44)==8)
    Study.require(!clock.blocks(walk,at:48))
    Study.require(clock.delay(care,yes,"need-met",fast:true,at:52)==2)
    try Test.same(saved,scene.past(500).world)
    print("weather and missed-encounter cooldown OK")
}

// Aligned candidate checks, never calling a model or changing the live world.
// Both options see the same tick, inventory and later conditions. Report
// lost as well as gained matches. Durations are a sensitivity analysis.
func weatherTrials() throws {
    struct Totals {
        var count=0, old=0, next=0, gained=0, lost=0, changed=0
        var walksBefore=0, walksAfter=0
    }
    let times=[18,48,60,72,84,96,120]
    var record=Dictionary(uniqueKeysWithValues:times.map{($0,Totals())})
    for seed:UInt64 in 201...248 {
        var scene=Archive(seed:seed)
        var due=[Int:[(Int, Meeting, Meeting)]]()
        while scene.world.tick<=4800 {
            let tick=scene.world.tick
            if let checks=due.removeValue(forKey:tick) {
                for (delay,before,after) in checks {
                    var r=record[delay]!
                    let l=scene.world.permits(before),v=scene.world.permits(after)
                    r.count+=1
                    if l {r.old+=1;if before.rendezvous != nil {r.walksBefore+=1}}
                    if v {r.next+=1;if after.rendezvous != nil {r.walksAfter+=1}}
                    if !l && v {r.gained+=1}
                    if l && !v {r.lost+=1}
                    if before.item != after.item {r.changed+=1}
                    record[delay]=r
                }
            }
            if tick%10==0 {
                for ahead in [18,72] {
                    let saved=scene.world
                    let before=saved.invitation(ahead:ahead) ?? saved.meeting(ahead:ahead)
                    let after=saved.nextConversation(ahead:ahead)
                    Study.require((before==nil)==(after==nil))
                    guard let l=before,let r=after else {continue}
                    for delay in times where (delay==18)==(ahead==18) {
                        due[tick+delay,default:[]].append((delay,l,r))
                    }
                }
            }
            if tick==4800 { break }
            scene.forward()
        }
    }
    for delay in times {
        let r=record[delay]!
        Study.require(r.count>0 && r.old+r.gained-r.lost==r.next)
        print("weather",delay,r.count,r.changed,r.old,r.next,r.gained,r.lost,r.walksBefore,r.walksAfter)
    }
}
