import Foundation

// Headless, private, network-independent trial. No run loop, player slot,
// preferences or animation. Advance by the *measured* response delay at the
// chosen game speed. Record all answers, including missed opportunities.
func responseStudy() throws {
    let args=CommandLine.arguments
    let fast = !args.contains("--normal")
    let hz=fast ? 40:10
    let seeds:[UInt64]=args.contains("--extended") ? [22,45,57,101,106,142,177,218,226,238,247,287]:[13,81,37]
    let days=args.contains("--brief") ? [70]:[70,155,385]
    let engine=ResidentEngine.shared
    try engine.loadStudy()
    defer {engine.stop()}
    let ready=DispatchSemaphore(value:0),prime=TalkHandle()
    var primed=false
    engine.run(LocalTalk.prefix(ResidentModel.study),9,prime){value in
        primed=value?["primed"] as? Bool==true
        ready.signal()
    }
    Study.require(ready.wait(timeout:.now()+35) == .success && primed, "could not prime resident model")
    let start=Date(timeIntervalSince1970:1_797_224_400)
    let zone=Study.value(TimeZone(secondsFromGMT:9*3600))
    let folder=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer{try? FileManager.default.removeItem(at:folder)}
    var total=0,applied=0,finished=0,spoken=0
    for daysAway in days {
        for seed in seeds {
            var setting=Setting()
            setting.coastline=true;setting.terrain=seed==37 ? 2:1
            if seed==37 {setting.latitude=41.775}
            var village=Archive.natural(seed:seed,setting:setting,at:start,zone:zone)
            var schedule=TalkRecovery()
            let opened=CivilOrigin.instant(start)+daysAway*Season.day
            let first=village.resume(at:opened)
            let rest=village.resume(at:opened)
            Study.require(first+rest==daysAway*Season.day)
            Study.require(village.lastWall==opened && village.world.day==daysAway+1)
            let begin=village.world.tick
            let limit=begin+hz*90
            var attempts=0,recorded=false
            func move(_ steps:Int)->Bool {
                var hazard=false
                for _ in 0..<steps {
                    village.forward()
                    hazard = hazard || village.world.activeHazard
                }
                return hazard
            }
            while village.world.tick<limit && !recorded && attempts<4 {
                let now=Double(village.world.tick-begin)/Double(hz)
                guard !village.world.activeHazard,
                      let m=schedule.candidate(village.world,fast:fast,at:now) else {
                    _=move(min(hz*(fast ? 1:2),limit-village.world.tick));continue
                }
                total+=1;attempts+=1
                let finished=DispatchSemaphore(value:0)
                var generated:Answer?,seconds=0.0
                let task=LocalTalk.shared.request(m){ a,elapsed in
                    generated=a;seconds=elapsed;finished.signal()
                }
                guard finished.wait(timeout:.now()+50) == .success, let answer=generated else {
                    task.cancel();Study.fail("inference timeout or malformed response")
                }
                let hazard=move(max(1,Int(ceil(seconds*Double(hz)))))
                var check=m
                if let chosen=answer.proposed {check.rendezvous=chosen}
                let reason=hazard ? "hazard":village.world.refusal(check)
                recorded = !hazard && village.resolve(m,answer)
                let outcome=recorded ? "recorded":(reason ?? "invalid-output")
                let choice = !answer.ask ? "silent":answer.agree ? "accepted":"declined"
                print("opportunity",daysAway,seed,m.started,village.world.tick,m.receiver,m.helper,
                      m.item,seconds,choice,outcome,answer.fullLines ?? 0,answer.request,answer.reply)
                fflush(stdout)
                if recorded {
                    applied+=1;spoken+=answer.fullLines ?? 0
                } else {
                    let at=Double(village.world.tick-begin)/Double(hz)
                    let interval=schedule.delay(m,answer,reason,fast:fast,at:at)
                    _=move(max(0,min(limit-village.world.tick,Int(interval*Double(hz)))))
                }
            }
            // Exit before either the meeting or the delivery. Resume from
            // exactly those bytes in the evening. No model runs in the gap.
            let close=opened+(village.world.tick-begin)*10/hz
            village.lastWall=close
            let path=folder.appendingPathComponent(village.id.uuidString+".plist")
            let store=Store(url:path)
            try store.save(&village)
            let time=Date(timeIntervalSince1970:Double(close)/10+6*3600)
            let back=try store.openWorld(seed:seed,offerNature:false,at:time)
            Study.require(back.elapsed==6*Season.hour)
            var result=back.archive
            Study.require(result.validClock && result.reopen(at:time)==0)
            let phase=result.world.council?.phase ?? -1
            if let event=result.world.council {
                Study.require(recorded && event.complete)
                if [4,9,14].contains(phase) {finished+=1}
                if args.contains("--save-replay") {
                    let file=URL(fileURLWithPath:"return-\(seed)-\(daysAway)-\(hz).plist")
                    try PropertyListEncoder().encode(result.forStorage()).write(to:file,options:.withoutOverwriting)
                }
            }
            let noMore=result.commands.filter{$0.kind==10}.count
            Study.require(noMore==(recorded ? 1:0))
            result.snapshots=[]
            let enc=JSONEncoder();enc.outputFormatting = .sortedKeys
            let state=try enc.encode(result.world)
            let replay=try enc.encode(result.past(result.world.tick).world)
            Study.require(state==replay,"return replay diverged")
            print("day",daysAway,seed,hz,"tries",attempts,"phase",phase,
                  result.world.council?.receipt ?? "-",result.world.clockLabel,"replay OK")
            fflush(stdout)
        }
    }
    print("summary",hz,"scenarios",days.count*seeds.count,"asked",total,"recorded",applied,
          "lines",spoken,"executed",finished)
}
