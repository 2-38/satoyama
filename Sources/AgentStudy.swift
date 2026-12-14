import MetalKit

extension Game {
    func agentStudy(){
        let care=CommandLine.arguments.contains("--care")
        window?.setContentSize(NSSize(width:1280,height:720))
        command(10)
        frozen=true
        if care {
            let start=CommandLine.arguments.contains("--dawn") ? 2250:CommandLine.arguments.contains("--later") ? 570:363
            for _ in 0..<start {archive.forward()}
            previous=world
        }
        localAccess(1)
        Study.require(agentMode==1)
        let q:Object=["op":"water","request":"guard","world":archive.id.uuidString,"x":0,"z":0]
        Study.require(agentRequest(q)["error"] as? String=="permission")
        localAccess(care ? 2:3)
        // Simulate the next occupant taking the departed resident's slot.
        let original=archive
        let id=Study.value(world.people.first?.actorKey,"no agent target")
        archive.world.people.removeFirst()
        let stale:Object=["op":"water","request":"stale","world":archive.id.uuidString,"target":id]
        Study.require(agentRequest(stale)["error"] as? String=="target")
        archive=original
        command(8)
        Study.require(agentRequest(q)["error"] as? String=="inactive")
        command(8);frozen=true
        print("agent ready",care,agentMode);fflush(stdout)
        DispatchQueue.main.asyncAfter(deadline:.now()+(care ? 63:24)){ [self] in
            do {
                let data=try PropertyListEncoder().encode(archive)
                let restored=try PropertyListDecoder().decode(Archive.self,from:data)
                let enc=JSONEncoder();enc.outputFormatting = .sortedKeys
                let replay=restored.past(restored.world.tick)
                let actual=try enc.encode(restored.world),expected=try enc.encode(replay.world)
                Study.require(actual==expected && restored.agentRequests==archive.agentRequests)
                print("agent replay OK",world.tick,archive.agentRequests ?? [],json(observe("people")))
                fflush(stdout)
            } catch {Study.fail("restore")}
            localAccess(0)
            NSApp.terminate(nil)
        }
    }
}
