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
        let switching=CommandLine.arguments.contains("--switch-model")
        var ready=0.0,stage=0
        func poll(){
            let t=CACurrentMediaTime()
            if t-base>480 || (ready>0 && t-ready>70) {
                print("timeout",modelStatus,world.tick);NSApp.terminate(nil);return
            }
            switch stage {
            case 0 where t-base>0.6:
                captureOwnWindow("preparing",subject:preferences.window);stage=switching ? 5:1
            case 5 where t-base>1.3:
                preferences.action.performClick(nil)
                precondition(!useTalk && probeTask==nil && partialBytes>0)
                stage=6
            case 6 where t-base>2:
                captureOwnWindow("interrupted",subject:preferences.window);stage=7
            case 7 where t-base>3:
                preferences.action.performClick(nil);stage=8
            case 8 where verifying:
                captureOwnWindow("verifying",subject:preferences.window);stage=1
            case 9 where talkTask != nil:
                chooseModel(.qwen)
                precondition(talkTask==nil && !modelReady)
                frozen=true;stage=10
            case 10 where modelReady:
                precondition(world.council==nil && ResidentEngine.shared.model == .qwen)
                frozen=false;stage=11
            case 11 where talkTask != nil:
                command(8)
                precondition(replay != nil && probeTask==nil && talkTask==nil)
                ready=t;stage=12
            case 12 where t-ready>5:
                precondition(archive.world.council==nil && probeTask==nil && talkTask==nil)
                print("cancel/resume, switch and replay during inference: no stale decision")
                NSApp.terminate(nil);return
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
                stage=switching ? 9:3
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
