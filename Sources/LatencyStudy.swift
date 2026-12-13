import MetalKit

extension Game {
    // Replay a recorded pose with a stationary camera. Send only the original
    // candidate, never apply its answer. No user preferences or save-slot writes.
    func latencyStudy() {
        do {try ResidentEngine.shared.loadStudy()} catch {print(error);NSApp.terminate(nil);return}
        let file=URL(fileURLWithPath:"encounter.plist")
        guard testing,let saved=try? Store(url:file).load(),
              let event=saved.commands.last(where:{$0.kind==10}),let job=event.agreement else {
            print("Missing study recording");NSApp.terminate(nil);return
        }
        frozen=true
        modelReady=true
        useTalk=false
        archive.world=saved.past(event.tick+14).world
        previous=world
        showTalk=true
        for _ in 0..<100 {renderer.camera=followConversation(world,renderer.camera,1.0/30)}
        print("fixed",drawableSize,world.tick,renderer.camera.eye)
        func begin() {measurements=Measurements()}
        func end(_ label:String) {
            let samples=measurements
            measurements=nil
            DispatchQueue.main.asyncAfter(deadline:.now()+0.25) {samples?.summarize(label)}
        }
        func trial(_ index:Int) {
            guard index<=3 else {NSApp.terminate(nil);return}
            let tag="trial-\(index)"
            begin()
            DispatchQueue.main.asyncAfter(deadline:.now()+3) { [self] in
                end(tag+"-off")
                useTalk=true
                begin()
                talkTask=LocalTalk.shared.request(job.meeting){ answer,elapsed in
                    DispatchQueue.main.async { [self] in
                        end(tag+"-infer")
                        print(tag,"local",elapsed,answer?.request ?? "-",answer?.reply ?? "-",answer?.fullLines ?? -1)
                        talkTask=nil
                        begin()
                        DispatchQueue.main.asyncAfter(deadline:.now()+3) { [self] in
                            end(tag+"-after")
                            useTalk=false
                            DispatchQueue.main.asyncAfter(deadline:.now()+0.5){trial(index+1)}
                        }
                    }
                }
            }
        }
        DispatchQueue.main.asyncAfter(deadline:.now()+2){trial(1)}
    }
}
