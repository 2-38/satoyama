import Foundation
@main struct Test {
    static func same(_ a:World,_ b:World,file:StaticString=#fileID,line:UInt=#line) throws {
        let encoder=JSONEncoder(); encoder.outputFormatting = .sortedKeys
        let left=try encoder.encode(a), right=try encoder.encode(b)
        Study.require(left==right,"world mismatch at ticks \(a.tick) and \(b.tick)",file:file,line:line)
    }
    static func main() {
        Study.run { try runTests() }
    }
    static func runTests() throws {
        if CommandLine.arguments.dropFirst().first == "--probe-frames" {
            let frames = Study.value(CommandLine.arguments.last.flatMap { Int($0) })
            Study.validateFrames(frames)
            print("frames",frames)
            return
        }
        if CommandLine.arguments.dropFirst().first == "--probe-launch" {
            let mode = Study.launch(Array(CommandLine.arguments.dropFirst(2)))
            print("route", mode)
            return
        }
        Study.validateFrames(1)
        Study.validateFrames(216 * 20)
        let fixtureID = UUID()
        Study.require(Study.launch([]) == .application)
        Study.require(Study.launch(["--smoke"]) == .application)
        Study.require(Study.launch(["--benchmark", "--days", "13"]) == .application)
        Study.require(Study.launch(["--movie-frames"]) == .movieFrames)
        Study.require(Study.launch(["--saver-fixture",fixtureID.uuidString,"south"]) == .fixture(fixtureID,"south"))
        Study.require(Study.launch(["--qwen","--report","choices"]) == .report("choices"))
        if CommandLine.arguments.dropFirst().first=="--visit" {
            try VisitTest.child(Array(CommandLine.arguments.dropFirst(2)))
            return
        }
        if CommandLine.arguments.contains("--visits") {try VisitTest.run();return}
        if CommandLine.arguments.contains("--care-years") {
            guard let years=Int(CommandLine.arguments.last ?? ""),(1...50).contains(years) else {
                Study.fail("--care-years 1-50")
            }
            try careYears(years)
            return
        }
        if let i=CommandLine.arguments.firstIndex(of:"--calendar-v7") {
            guard CommandLine.arguments.indices.contains(i+1) else {Study.fail("expected a fixture directory")}
            try formerCalendar(URL(fileURLWithPath:CommandLine.arguments[i+1]))
            return
        }
        if let i=CommandLine.arguments.firstIndex(of:"--calendar-v8") {
            guard CommandLine.arguments.indices.contains(i+1) else {Study.fail("expected a fixture directory")}
            try formerHydrology(URL(fileURLWithPath:CommandLine.arguments[i+1]))
            return
        }
        if let i=CommandLine.arguments.firstIndex(of:"--calendar-v9") {
            guard CommandLine.arguments.indices.contains(i+1) else {Study.fail("expected a fixture directory")}
            try formerWaterworks(URL(fileURLWithPath:CommandLine.arguments[i+1]))
            return
        }
        if let i=CommandLine.arguments.firstIndex(of:"--lifetimes") {
            let args=CommandLine.arguments.dropFirst(i+1).filter{$0 != "--from-zero"}
            guard args.count==2,let seed=UInt64(args.first ?? ""),let years=Int(args.last ?? ""),(1...200).contains(years)
            else {Study.fail("--lifetimes seed 1-200")}
            try lifetimes(seed,years)
            return
        }
        if CommandLine.arguments.contains("--letters") {try letterTests();return}
        if CommandLine.arguments.contains("--horizons") {try horizonsTests(long:CommandLine.arguments.contains("--many"));return}
        if CommandLine.arguments.contains("--daily-life") {try dailyLifeTests();return}
        if CommandLine.arguments.contains("--river-life") {try riverTests();return}
        if CommandLine.arguments.contains("--meeting-routes") {try meetingRouteTests();return}
        if CommandLine.arguments.contains("--wagtails") {try wagtailTests();return}
        if CommandLine.arguments.contains("--life") {try residentLifeTests();return}
        if CommandLine.arguments.contains("--life-years") {try lifeYears();return}
        if CommandLine.arguments.contains("--life-migration") {try lifeMigrationTests();return}
        if CommandLine.arguments.contains("--life-talk") {try lifeTalkTests();return}
        if CommandLine.arguments.contains("--housing") {
            try testHousingMigration()
            renewalSafetyTests()
            try housingTests()
            return
        }
        if CommandLine.arguments.contains("--year") {try yearTest(CommandLine.arguments.contains("--many"));return}
        if CommandLine.arguments.contains("--speech") {try speechCases(CommandLine.arguments.last!);return}
        if CommandLine.arguments.contains("--visitor-replay") {try visitorReplay();return}
        if CommandLine.arguments.contains("--weather-talk") {try talkRecoveryTests();try weatherTrials();return}
        if CommandLine.arguments.contains("--presence") {try presenceTrials();return}
        if CommandLine.arguments.contains("--glance") {try glanceTrials();return}
        if CommandLine.arguments.contains("--rim") {try rimTrials();return}
        if CommandLine.arguments.contains("--hydrology") {try hydrologyTrials();try waterworksTrials();return}
        if CommandLine.arguments.contains("--waterworks") {try waterworksTrials();return}
        if CommandLine.arguments.contains("--water") {try waterTrials();try hydrologyTrials();try waterworksTrials();return}
        if let i=CommandLine.arguments.firstIndex(of:"--promenade") {
            let args=CommandLine.arguments
            guard i+2<args.count,let first=Int(args[i+1]), let total=Int(args[i+2]) else {
                Study.fail("usage: --promenade firstSeed count")
            }
            compareWalks(first,total,fromPrevious:CommandLine.arguments.contains("--from-94"));return
        }
        if CommandLine.arguments.contains("--transcript") {try conversationTests();return}
        if CommandLine.arguments.contains("--return-trip") {try returnTripTests();compareArrivalTimes();return}
        if CommandLine.arguments.contains("--streets") {try streetTests();return}
        if CommandLine.arguments.contains("--genetics") {try geneticTrial();return}
        if CommandLine.arguments.contains("--lineages") {try lineageTrial();return}
        if CommandLine.arguments.contains("--paths") {pathTests();return}
        if CommandLine.arguments.contains("--sparrows") {try sparrowTrials();return}
        if let i=CommandLine.arguments.firstIndex(of:"--nesting") {
            let dir = (i + 1 < CommandLine.arguments.count && !CommandLine.arguments[i + 1].hasPrefix("-"))
                ? URL(fileURLWithPath: CommandLine.arguments[i + 1]) : nil
            try sparrowNestTrials(auditDir: dir); return
        }
        if CommandLine.arguments.contains("--viewpoints") {try viewpointsTests();try viewpointTourTests();return}
        if CommandLine.arguments.contains("--journal") {try journalTests();return}
        if CommandLine.arguments.contains("--disasters") {try disasterTests();try meteorTests();return}
        if CommandLine.arguments.contains("--meteors") {try meteorTests();return}
        if CommandLine.arguments.contains("--sculpt") {try terrainSculptTests();return}
        if CommandLine.arguments.contains("--summer-stream") {try summerStreamTests();return}
        if CommandLine.arguments.contains("--observe-integrate") {try observeIntegrationTests();return}
        if CommandLine.arguments.contains("--lineage") {
            let auditDir: URL? = {
                guard let i = CommandLine.arguments.firstIndex(of: "--audit-dir"), i + 1 < CommandLine.arguments.count else { return nil }
                return URL(fileURLWithPath: CommandLine.arguments[i + 1], isDirectory: true)
            }()
            try lineageTests(auditDir: auditDir)
            return
        }
        try residentLifeTests()
        try meetingRouteTests()
        try dailyLifeTests()
        try horizonsTests()
        try riverTests()
        try lifeMigrationTests()
        try lifeTalkTests()
        movieTimelineTests()
        try testHousingMigration()
        renewalSafetyTests()
        try housingTests()
        try viewpointsTests()
        try viewpointTourTests()
        try journalTests()
        try disasterTests()
        try meteorTests()
        try terrainSculptTests()
        try summerStreamTests()
        try lineageTests()
        try sparrowTrials()
        try sparrowNestTrials()
        try observeIntegrationTests()
        try talkRecoveryTests()
        try councilTests()
        try strollTests()
        try returnTripTests()
        try conversationTests()
        predatorTrial();try splitRecovery()
        let path=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at:path) }
        let mac=Store(url:path.appendingPathComponent("mac")), other=Store(url:path.appendingPathComponent("other"))
        try olderArchive(path.appendingPathComponent("autosave"))
        pathTests()
        var a=Archive()
        let start=Date()
        for _ in 0..<18000 {
            let era=a.world.era
            a.forward()
            if a.world.era != era { print("era",a.world.era,a.world.tick,a.world.population) }
        }
        print("time",Date().timeIntervalSince(start),"era",a.world.era,a.world.tech,a.world.population,a.world.food,a.world.water)
        Study.require(a.world.era==4)
        Study.require(a.world.lots.contains{$0.use == .tower})
        let target=lotCenter(14)
        a.inject(3,target); Study.require(a.world.lots[14].damage>0)
        a.inject(4,lotCenter(0))
        for _ in 0..<20 { a.forward() }
        Study.require(a.world.lots[0].damage>0)
        let f=a.world.food, w=a.world.water
        a.inject(1,.zero); a.inject(2,.zero)
        Study.require(a.world.food>f && a.world.water>w)
        try mac.save(&a)
        try FileManager.default.copyItem(at:mac.url,to:other.url)
        var b=try other.load()
        let old=b.world
        try same(b.past(old.tick).world,old)
        try same(b.world,old)
        for _ in 0..<800 { a.forward(); b.forward() }
        try same(a.world,b.world)
        Study.require(a.world.lots[0].use == .home && a.world.lots[14].use != .vacant)
        Study.require(!a.drain([2,4]).isEmpty && a.drain([2,4]).isEmpty)
        var stale=try mac.load()
        try mac.save(&a)
        do {try mac.save(&stale); Study.fail()} catch StoreError.conflict {}
        print("OK",try Data(contentsOf:mac.url).count)
        var seeds=Set<UInt64>()
        for seed:UInt64 in [1,2,5,7,13,29,79,101,321,887] {
            var trial=Archive(seed:seed)
            for _ in 0..<10000 { trial.forward() }
            print("seed",seed,"era",trial.world.era,"population",trial.world.population,"towers",trial.world.lots.filter{$0.use == .tower}.count)
            Study.require(trial.world.era==4)
            seeds.insert(trial.world.rng.seed)
            try same(trial.past(10000).world,trial.world)
        }
        Study.require(seeds.count==10)
        var stress=Archive(seed:61)
        for _ in 0..<10 { stress.inject(4,lotCenter(0)) }
        for _ in 0..<800 { stress.forward() }
        Study.require(stress.history.contains{$0.category==3})
        Study.require(stress.drain([0]).allSatisfy{$0.category==0})
        let serial=stress.lastRead
        var playback=stress.past(0)
        playback.seek(stress.world.tick,stress.commands)
        try same(playback.world,stress.world)
        Study.require(stress.lastRead==serial && stress.drain([3]).isEmpty)
        for _ in 0..<12000 { stress.forward() }
        Study.require(stress.world.era==4)
        print("Stress, replay and notification filters OK")
        try familyTests()
        try hydrologyTrials()
        try waterworksTrials()
        try researchTests()
    }
}
