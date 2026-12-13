import MetalKit

extension Game {
    func residentStudy(){
        precondition(testing)
        let base=CACurrentMediaTime()
        archive=Archive(seed:13)
        speed=0;watchTalk=true;previous=world
        command(24)
        preferences.conversation.performClick(nil)
        precondition(useTalk)
        var ready=0.0,stage=0
        func poll(){
            let t=CACurrentMediaTime()
            if t-base>480 || (ready>0 && t-ready>70) {
                print("timeout",modelStatus,world.tick);NSApp.terminate(nil);return
            }
            switch stage {
            case 0 where t-base>1:
                captureOwnWindow("preparing",subject:preferences.window);stage=1
            case 1 where modelReady:
                ready=t
                print("hash ready",world.tick,t-base)
                preferences.sync();captureOwnWindow("model",subject:preferences.window)
                stage=2
            case 2 where t-ready>1:
                preferences.window.close()
                while world.tick<2530 {archive.forward()}
                previous=world;measurements=Measurements()
                print("reached",world.tick,world.era,drawableSize)
                stage=3
            case 3 where world.council != nil:
                measurements?.summarize("first inference")
                measurements=nil
                print("decision",world.council!.answer)
                captureOwnWindow("consult",movie:true);ready=t;stage=4
            case 4 where t-ready>12:
                frozen=true
                for _ in 0..<1800 where !archive.world.council!.complete {archive.forward()}
                let save=Store(url:URL(fileURLWithPath:"native.plist"))
                try! save.save(&archive)
                let copy=try! save.load(),past=copy.past(copy.world.tick)
                let encoder=JSONEncoder();encoder.outputFormatting = .sortedKeys
                let data=try! encoder.encode(archive.world)
                precondition(data == (try! encoder.encode(copy.world)) && data == (try! encoder.encode(past.world)))
                print("outcome",archive.world.tick,archive.world.council!.phase,archive.world.council!.receipt,"save/replay matched")
                let tick=archive.world.tick
                command(8);consider(t+300)
                precondition(replay != nil && !modelReady && probeTask==nil && talkTask==nil && archive.world.tick==tick)
                NSApp.terminate(nil);return
            default:break
            }
            DispatchQueue.main.asyncAfter(deadline:.now()+0.1){poll()}
        }
        poll()
    }
}
