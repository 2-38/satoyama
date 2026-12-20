import MetalKit

// Start on the first day. Drive the same panel actions as the player,
// including the cut to the final tenth of a second. Never touch the live save.
func decadeStudy(_ r:Renderer)throws {
    let args=CommandLine.arguments
    let initial=civicVillage(args.contains("--north"))
    let g=Study.observationGame(r,initial)
    let panel=g.horizonPanel
    Study.press(g,"z")
    let doc=Study.value(panel.scroll.documentView)
    let chapter=Horizons.Chapter.orbit
    let button=Study.value(doc.subviews.compactMap{$0 as? NSButton}.first{$0.tag==chapter.rawValue})
    let express=args.contains("--express")
    if express {
        Study.value(panel.routes.last).performClick(nil)
        Study.require(g.archive.world.tick==0 && g.targetEra==nil)
    } else {button.performClick(nil)}
    panel.primary.performClick(nil)
    Study.require(!g.frozen && g.targetEra == chapter)
    if express {
        Study.require(!panel.pace.isHidden && !panel.progress.isHidden && panel.pace.isEnabled)
        panel.pace.performClick(nil)
        Study.require(g.expressCalendar && panel.progress.doubleValue==0)
    }
    var durations=[Double](),dt=0.0
    let t=CACurrentMediaTime()
    var years=0,painted=t
    while g.targetEra != nil && durations.count<100_000 {
        let start=CACurrentMediaTime()
        let part=1.0/30
        g.advance(part)
        durations.append(CACurrentMediaTime()-start)
        if express {
            if start-painted>0.15 {
                autoreleasepool {g.refresh()}
                Study.require(panel.progress.isHidden || (0...1).contains(panel.progress.doubleValue))
                painted=start
            }
            // Simulate a 30 Hz display polling the worker. Do not pass a
            // synthetic long frame duration to skip intermediate calculations.
            if args.contains("--draw") {try autoreleasepool {try Study.frame(g,1920,1080)}}
            let left=part-(CACurrentMediaTime()-start)
            if left>0 {usleep(useconds_t(left*1e6))}
        }
        dt+=part
        if years != g.world.horizons.days/365 {
            years=g.world.horizons.days/365
            print("DECADE_YEAR",years,g.world.tick,g.world.people.count,g.archive.history.count,
                  g.world.era,String(format:"%.2f seconds",CACurrentMediaTime()-t))
            fflush(stdout)
        }
    }
    let elapsed=CACurrentMediaTime()-t
    print("DECADE_WALL",express,elapsed)
    g.refresh()
    Study.require(!g.expressCalendar && panel.progress.isHidden && panel.pace.isHidden)
    let end=chapter.rawValue*Season.day
    Study.require(g.frozen && g.targetEra==nil && g.speed==0 && g.world.season?.elapsed==end)
    Study.require(g.world.horizons.spaceTravel && g.archive.validClock)
    durations.sort()
    let timing=[0.5,0.95,0.99,1.0].map{f in String(format:"%.2f",durations[Int(Double(durations.count-1)*f)]*1000)}
    print("DECADE_BENCH",durations.count,"frames",dt,"virtual seconds",durations.reduce(0,+),"CPU seconds",timing,"ms")
    fflush(stdout)
    var reference=initial
    for _ in 0..<(end/Season.pulse) {reference.advanceCalendar(Season.pulse,reset:false)}
    let encoder=JSONEncoder()
    encoder.outputFormatting = .sortedKeys
    let direct=try encoder.encode(reference)
    let controlled=try encoder.encode(g.archive)
    Study.require(direct==controlled,"Calendar steps must produce the same entire archive")
    print("DECADE_MATCH",direct.count,g.world.tick)
}
