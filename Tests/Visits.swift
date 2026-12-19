import Foundation

// Round trip the same file through distinct processes using the ordinary
// Store opener. Only the first visit can be backdated. A returning process
// takes the actual host date. No app bundle, user preferences or window.
enum VisitTest {
    static func child(_ args:[String]) throws {
        guard args.count==2,let id=UUID(uuidString:args[0]) else {Study.fail("visit arguments")}
        let dir=FileManager.default.temporaryDirectory.appendingPathComponent("satoyama-visits-"+id.uuidString)
        let store=Store(url:dir.appendingPathComponent("calendar.plist"))
        let seed:UInt64=81
        let previous=FileManager.default.fileExists(atPath:store.url.path)
        let action=args[1]
        if !previous {
            let birth=Date().addingTimeInterval(action=="birth" ? 0:-375*86400)
            Study.require(action=="birth" || action=="autumn")
            var a=Archive.natural(seed:seed,at:birth)
            if action=="birth" {
                // Close while fast-forwarding. Readjust the anchor just as
                // liveFrame did at the end of the last watched frame.
                a.advanceCalendar(7*Season.day,reset:false)
                Study.require(a.world.season?.span==Season.pulse)
                a.lastWall=CivilOrigin.instant(Date())
            }
            try store.save(&a)
            print("seeded",action,a.world.day,"pid",ProcessInfo.processInfo.processIdentifier)
            return
        }
        Study.require(action=="open")
        let prior=try store.load()
        let old=Study.value(prior.world.season)
        let start=Study.value(prior.lastWall)
        let lower=CivilOrigin.instant(Date())
        var next=try store.openWorld(seed:27,offerNature:true)
        let upper=CivilOrigin.instant(Date())
        let cursor=Study.value(next.archive.lastWall)
        let active=Study.value(next.archive.world.season)
        Study.require(lower<=cursor && cursor<=upper)
        Study.require(active.elapsed-old.elapsed==cursor-start && next.elapsed==cursor-start)
        Study.require(next.archive.world.setting.seed==seed && next.archive.id==prior.id)
        Study.require(next.archive.validClock && next.archive.resume(at:cursor)==0)
        if old.elapsed==0 {
            Study.require(active.highRise != nil && active.days>=375)
            Study.require(next.archive.returnMessage(next.elapsed).contains(Archive.firstApartment))
        } else {
            Study.require(old.span==Season.pulse && active.span==1)
            Study.require(next.elapsed>0 && next.elapsed<Season.hour)
        }
        try store.save(&next.archive)
        let head=try store.load()
        try Test.same(head.world,next.archive.world)
        var replay=head
        replay.snapshots=[]
        try Test.same(replay.past(head.world.tick).world,head.world)
        print("returned","pid",ProcessInfo.processInfo.processIdentifier,"days",active.days,
              "absence",Double(next.elapsed)*0.1,"seconds","clock",head.world.clockLabel,
              "tower",active.highRise ?? -1,"replay and anti-duplication OK")
    }

    static func run()throws {
        let first=UUID(),second=UUID()
        let fm=FileManager.default
        let exe=URL(fileURLWithPath:CommandLine.arguments[0])
        let root=fm.temporaryDirectory
        for id in [first,second] {
            let dir=root.appendingPathComponent("satoyama-visits-"+id.uuidString)
            try fm.createDirectory(at:dir,withIntermediateDirectories:false)
        }
        defer {
            for id in [first,second] {
                try? fm.removeItem(at:root.appendingPathComponent("satoyama-visits-"+id.uuidString))
            }
        }
        func visit(_ id:UUID,_ action:String)throws {
            let process=Process()
            process.executableURL=exe
            process.arguments=["--visit",id.uuidString,action]
            try process.run()
            process.waitUntilExit()
            Study.require(process.terminationReason == .exit && process.terminationStatus==0)
        }
        try visit(first,"birth")
        try visit(second,"autumn")
        try visit(second,"open")
        try visit(first,"open")
    }
}
