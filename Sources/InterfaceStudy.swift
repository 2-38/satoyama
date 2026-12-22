import MetalKit

/// Exercise the actual AppKit controls without ordering a window on screen.
/// Optional bitmaps use the solid material path. WindowServer glass optics,
/// VoiceOver audio and the user's preferences are deliberately out of scope.
func interfaceStudy(_ renderer:Renderer) throws {
    let args=CommandLine.arguments
    let output=args.firstIndex(of:"--out").flatMap{args.dropFirst($0+1).first}.map{URL(fileURLWithPath:$0)}
    if let output {try FileManager.default.createDirectory(at:output,withIntermediateDirectories:true)}
    let game=Study.observationGame(renderer,Archive())
    defer {game.sceneryFeed.clearTestPreferences()}
    var checks=0,clicks=0

    func size(_ w:CGFloat,_ h:CGFloat) {
        game.frame=NSRect(x:0,y:0,width:w,height:h)
        game.resize()
        game.refresh()
    }
    func point(_ v:NSView) -> NSPoint {
        game.hud.convert(NSPoint(x:v.bounds.midX,y:v.bounds.midY),from:v)
    }
    func checkHit(_ control:NSControl) {
        let p=point(control)
        let hit=game.hud.hitTest(p)
        Study.require(!control.isHiddenOrHasHiddenAncestor && (hit === control || hit?.isDescendant(of:control)==true),
                      "button \(control.tag) not reachable at \(p) in \(game.frame.size)")
        let frame=game.hud.convert(control.bounds,from:control)
        Study.require(game.bounds.insetBy(dx:-0.1,dy:-0.1).contains(frame),"button \(control.tag) clipped \(frame)")
        clicks+=1
    }
    func press(_ tag:Int) {
        let button=Study.value(game.buttons[tag] ?? game.globeButtons[tag])
        checkHit(button)
        Study.require(button.isEnabled,"disabled \(tag)")
        button.performClick(nil)
        game.refresh()
    }
    func checkLayout(_ name:String) {
        game.hud.layoutSubtreeIfNeeded()
        Study.require(!NSApp.windows.contains(where:\.isVisible))
        let current=game.creation == nil ? game.controls:game.globeBar
        Study.require(current.contentView === current.rail && current.superview === game.hud)
        Study.require((current === game.controls ? game.globeBar : game.controls).superview == nil)
        for group in current.groups {
            Study.require(group.isHidden ? group.superview == nil : group.superview === current.rail)
        }
        Study.require(game.bounds.contains(current.frame),"\(name) controls \(current.frame)")
        var boxes=[NSRect]()
        for group in current.groups where !group.isHidden {
            Study.require(group.contentView===group.body && group.style == .regular)
            Study.require(current.bounds.contains(group.frame))
            Study.require(!boxes.contains{$0.intersects(group.frame)})
            boxes.append(group.frame)
        }
        if boxes.count>1 {
            let gap=NSPoint(x:(boxes[0].maxX+boxes[1].minX)/2,y:boxes[0].midY)
            Study.require(game.hud.hitTest(game.hud.convert(gap,from:current))==nil,"gap ate a scene click")
        }
        for (view,glass) in game.plates {
            Study.require(view.isDescendant(of:glass.body) && glass.contentView===glass.body)
            Study.require(glass.isHidden==view.isHidden)
            Study.require(view.isHidden ? glass.superview == nil : glass.superview === game.hud)
            if view.isHidden {continue}
            let canvas=game.hud.convert(view.bounds,from:view)
            Study.require(game.bounds.insetBy(dx:-0.1,dy:-0.1).contains(glass.frame),"\(name) \(type(of:view)) \(glass.frame) outside \(game.bounds)")
            Study.require(!current.frame.intersects(glass.frame),"\(name) controls overlap \(type(of:view))")
            Study.require(abs(canvas.midX-view.frame.midX)<0.1 && abs(canvas.midY-view.frame.midY)<0.1,"wrong content origin")
        }
        var buttons=[NSRect]()
        for button in Array(game.buttons.values)+Array(game.globeButtons.values) where !button.isHiddenOrHasHiddenAncestor {
            checkHit(button)
            let box=game.hud.convert(button.bounds,from:button)
            Study.require(!buttons.contains{ $0.intersects(box) },"button \(button.tag) overlaps in \(name)")
            Study.require(button.accessibilityLabel()?.isEmpty==false,"button \(button.tag) needs a label")
            Study.require(!button.title.isEmpty || button.image != nil,"button \(button.tag) missing image")
            buttons.append(box)
        }
        if game.showHorizons {
            let panel=game.horizonPanel
            Study.require(panel.routes.count==6 && panel.scroll.contentSize.height>60)
            for item in panel.routes {
                checkHit(item)
                Study.require(item.image != nil && panel.bounds.contains(item.frame))
            }
        }
        checks+=1
    }
    func snapshot(_ name:String) {
        guard let output else {return}
        Study.require(game.window==nil && game.testing)
        game.hud.effectiveAppearance.performAsCurrentDrawingAppearance {
            game.still(output.appendingPathComponent(name).path)
        }
    }
    let light=Study.value(NSAppearance(named:.aqua))
    let dark=Study.value(NSAppearance(named:.darkAqua))
    Study.require(game.hud.appearance==nil)
    let plates=game.plates.map(\.1)+game.controls.groups+game.globeBar.groups
    for style in [light,dark] {
        game.appearance=style
        game.applyMaterial()
        Study.require(game.hud.effectiveAppearance.bestMatch(from:[.aqua,.darkAqua])==style.name)
        let ws=NSWorkspace.shared
        for island in plates {
            Study.require(island.style == .regular && island.contentView===island.body)
            let motion=island.interactive && !game.reduceMotion && !ws.accessibilityDisplayShouldReduceTransparency
            Study.require(island.effectIsInteractive==motion)
        }
        game.applyMaterial(solidTest:true,contrastTest:true)
        Study.require(plates.allSatisfy{$0.body.opaqueMaterial && $0.body.strongEdges && !$0.effectIsInteractive})
    }
    game.appearance=args.contains("--light") ? light:dark
    game.applyMaterial(solidTest:true,contrastTest:args.contains("--contrast"))
    size(1440,810)
    game.command(25)
    press(911)
    checkLayout("globe")
    snapshot("01-globe")
    size(900,520)
    press(912)
    Study.require(game.regionPreview?.name=="函館湾")
    Study.require(game.globeButtons[912]?.state == .on && game.globeButtons[911]?.state == .off)
    press(913)
    Study.require(game.volcanic && game.globeButtons[913]?.state == .on)
    press(913)
    checkLayout("globe compact")
    snapshot("02-globe-north")
    try checkLocationForm(game,output)
    press(916)

    var village=civicVillage()
    game.install(village)
    game.until=0
    size(1440,810)
    Study.press(game,"z")
    checkLayout("day one")
    snapshot("03-timeline")
    press(41)
    village.advanceCalendar(Season.day*365)
    game.install(village)
    game.command(10)
    game.until=0
    let encoder=JSONEncoder()
    encoder.outputFormatting = .sortedKeys
    let original=try encoder.encode(game.archive)
    let allSizes:[(CGFloat,CGFloat)]=[(900,500),(900,538),(1000,610),(1180,590),(1300,715),
                                     (1440,810),(1728,1117),(1920,1080),(2560,1440)]
    for (w,h) in allSizes {
        size(w,h)
        for rate in game.rates.indices {
            game.command(60+rate)
            checkLayout("speed \(rate)")
            let speeds=game.speedChoices().items.filter{!$0.isSeparatorItem}
            Study.require(speeds.count==game.rates.count && speeds[rate].state == .on)
        }
        game.command(60)
        press(1)
        Study.require(game.tool==1)
        checkLayout("feeding")
        press(2)
        Study.require(game.tool==2)
        checkLayout("water")
        press(0)
        Study.require(game.tool==0)
        game.until=0
        press(40)
        checkLayout("summary")
        Study.require(game.hud.hitTest(NSPoint(x:40,y:game.info.frame.midY))==nil)
        press(901)
        press(352)
        checkLayout("timeline")
        press(41)
    }
    size(1440,810)
    let menu=game.observationChoices()
    Study.require(menu.numberOfItems<=18)
    let reachable=menu.items + menu.items.flatMap{$0.submenu?.items ?? []}
    for tag in [9,10,11,19,20,22,23,26,42,43,52,200,201,202,340,341,342,343,344,346,352] {
        Study.require(reachable.contains{$0.tag==tag},"missing observation menu command \(tag)")
    }
    snapshot("04-village")
    press(40)
    snapshot("05-summary")
    press(340)
    checkLayout("water budget")
    let panel=game.waterBudgetPanel
    Study.require(panel.days.filter{!$0.isHidden}.count==7)
    let entry=Study.value(village.world.waterBudgetReport().entries.first)
    let first=panel.days[0]
    checkHit(first)
    snapshot("06-water-budget")
    first.performClick(nil)
    Study.require(first.expanded && panel.breakdown.accessibilityValue() as? String == entry.detail && !panel.breakdown.isHidden)
    for (label,parts) in [(panel.breakdown.incoming,entry.incoming),(panel.breakdown.outgoing,entry.outgoing)] {
        Study.require(parts.allSatisfy{label.stringValue.contains($0.label + "\t" + $0.value)})
    }
    Study.require(panel.breakdown.incoming.frame.maxX < panel.breakdown.outgoing.frame.minX)
    snapshot("07-day-detail")
    first.performClick(nil)
    Study.require(!first.expanded && panel.breakdown.isHidden)
    size(900,500)
    checkLayout("water budget compact")
    let height=panel.scroll.contentSize.height
    Study.require(!panel.scrollHint.isHidden && panel.days.contains { abs($0.frame.maxY-height)<1 })
    let last=Study.value(panel.days.last)
    last.scrollToVisible(last.bounds)
    checkHit(last)
    last.performClick(nil)
    Study.require(last.expanded && !panel.breakdown.isHidden && panel.breakdown.visibleRect.height>0)
    snapshot("07-last-day-compact")
    press(41)
    size(1440,810)
    for (tag,name) in [(11,"08-journal"),(343,"09-life"),(352,"10-transport"),(19,"11-nature"),
                       (23,"12-family"),(26,"13-talk"),(22,"14-lineages")] {
        if game.buttons[tag] != nil {press(tag)} else {game.command(tag)}
        checkLayout(name)
        snapshot(name)
        size(900,500)
        checkLayout(name+" compact")
        if tag==11 {
            let list=game.journalPanel
            let h=list.listScroll.contentSize.height
            Study.require(list.visibleRowButtons.contains{abs($0.frame.maxY-h)<1})
        }
        snapshot(name+"-compact")
        press(41)
        size(1440,810)
    }
    let final=try encoder.encode(game.archive)
    Study.require(original==final,"opening inspectors changed the village")
    game.command(19)
    let animal=Study.value(game.ecologyInspector.species.first{$0.isEnabled})
    checkHit(animal)
    animal.performClick(nil)
    Study.require(!game.census && game.wildlifeID != nil)
    game.command(9)
    game.until=0
    press(8)
    Study.require(game.replay != nil && !game.scrub.isHidden)
    checkLayout("past")
    checkHit(game.scrub)
    snapshot("15-replay")
    press(8)
    Study.require(game.replay==nil && game.scrub.isHidden)
    size(1920,1080)
    game.until=0
    checkLayout("4k")
    snapshot("16-4k")
    try checkVillageToolbar(game,output)
    checkLifeUpdates(game,village)
    let restored=try encoder.encode(game.archive)
    Study.require(restored==original,"study did not restore its test copy")
    Study.require(!NSApp.windows.contains(where:\.isVisible))
    print("INTERFACE_OK","layouts=\(checks)","hits=\(clicks)","editor=ok","toolbar=ok","archive=unchanged","visible=0")
}

private func recordInspector(_ view:NSView,_ output:URL?,_ name:String) throws {
    guard let output else {return}
    view.layoutSubtreeIfNeeded()
    let image=Study.value(view.bitmapImageRepForCachingDisplay(in:view.bounds))
    view.effectiveAppearance.performAsCurrentDrawingAppearance {
        view.cacheDisplay(in:view.bounds,to:image)
    }
    try Study.value(image.representation(using:.png,properties:[:])).write(to:output.appendingPathComponent(name+".png"))
}

private func checkLocationForm(_ game:Game,_ output:URL?) throws {
    let globe=Study.value(game.creation)
    var applied:Globe?
    var calls=0
    let editor=LocationEditor(globe){applied=$0;calls+=1}
    let view=editor.view
    view.appearance=game.effectiveAppearance
    view.wantsLayer=true
    view.effectiveAppearance.performAsCurrentDrawingAppearance {
        view.layer?.backgroundColor=NSColor.windowBackgroundColor.cgColor
    }
    try recordInspector(view,output,"coordinates")
    for (index,text) in [(0,"90.1"),(0,"nan"),(1,"181"),(1,"-inf"),(2,"2.99"),(2,"2801"),(3,"-1"),(3,"18446744073709551616")] {
        let saved=editor.fields[index].stringValue
        editor.fields[index].stringValue=text
        Study.require(editor.update()==nil && !editor.apply.isEnabled && calls==0)
        editor.fields[index].stringValue=saved
    }
    let latitude=editor.fields[0]
    latitude.stringValue="３４．２６１，１３２．４０９，１６，８１"
    editor.controlTextDidChange(Notification(name:NSControl.textDidChangeNotification,object:latitude))
    Study.require(editor.apply.isEnabled)
    editor.apply.performClick(nil)
    Study.require(applied?.preset?.name=="広島湾" && applied?.seed==81 && calls==1)
    editor.cancel.performClick(nil)
    Study.require(applied==nil && calls==2 && game.creation?.lat==globe.lat)
}

private func checkVillageToolbar(_ game:Game,_ output:URL?) throws {
    Study.require(game.isPaused && game.testing && game.window==nil)
    // AppKit computes the command frames on an unordered window, including
    // the toolbar safe area. Do not make the window key or request a screen.
    let host=NSWindow(contentRect:NSRect(x:0,y:0,width:920,height:600),
                      styleMask:[.titled,.closable,.miniaturizable,.resizable,.fullSizeContentView],
                      backing:.buffered,defer:true)
    host.isReleasedWhenClosed=false
    host.title="里山"
    host.appearance=game.effectiveAppearance
    host.contentView=game
    game.installVillageToolbar(in:host)
    defer { host.contentView=nil;host.toolbar=nil }
    let toolbar=Study.value(host.toolbar)
    let defaults=game.toolbarDefaultItemIdentifiers(toolbar)
    let allowed=game.toolbarAllowedItemIdentifiers(toolbar)
    Study.require(toolbar.allowsUserCustomization && !toolbar.autosavesConfiguration)
    Study.require(Set(defaults).isSubset(of:Set(allowed)))
    var actions=[Int:NSToolbarItem]()
    for id in allowed where id != .space && id != .flexibleSpace {
        let item=Study.value(game.toolbar(toolbar,itemForItemIdentifier:id,willBeInsertedIntoToolbar:false))
        Study.require(item.image != nil && !item.label.isEmpty && item.toolTip?.isEmpty==false)
        Study.require(actions[item.tag]==nil)
        actions[item.tag]=item
    }
    let picker=Study.value(actions[16] as? NSMenuToolbarItem)
    let disasters=Study.value(actions[370] as? NSMenuToolbarItem)
    game.menuNeedsUpdate(disasters.menu)
    Study.require(disasters.menu.items.count==3)
    let meteorSizes=Study.value(disasters.menu.items[1].submenu)
    Study.require(meteorSizes.items.map(\.tag)==[DisasterKind.meteor, .heavyMeteor, .giantMeteor].map(\.menuTag))
    Study.require(game.validateToolbarItem(disasters))
    game.menuNeedsUpdate(picker.menu)
    Study.require(picker.menu.items.count==1 && !picker.menu.items[0].isEnabled && !picker.menu.autoenablesItems)
    Study.require(game.validateToolbarItem(Study.value(actions[25])))
    Study.require(game.validateToolbarItem(Study.value(actions[46])))
    game.command(8)
    picker.validate()
    disasters.validate()
    Study.require(!picker.isEnabled && !game.validateToolbarItem(Study.value(actions[25])))
    Study.require(!disasters.isEnabled)
    Study.require(!game.validateToolbarItem(Study.value(actions[202])))
    game.command(8)
    host.setFrame(NSRect(x:0,y:0,width:900,height:560),display:false)
    host.contentView?.superview?.layoutSubtreeIfNeeded()
    game.resize()
    game.command(40)
    game.hud.layoutSubtreeIfNeeded()
    Study.require(host.contentLayoutRect.maxY+0.1 >= game.info.frame.maxY,"summary covered by toolbar")
    if let output {
        let matte = Study.value(host.contentView?.superview)
        matte.layoutSubtreeIfNeeded()
        let clip = NSRect(x:0,y:matte.isFlipped ? 0:host.contentLayoutRect.maxY,
                          width:matte.bounds.width,height:matte.bounds.height-host.contentLayoutRect.maxY)
        if clip.height>1 {
            let rep=Study.value(matte.bitmapImageRepForCachingDisplay(in:clip))
            matte.cacheDisplay(in:clip,to:rep)
            let png=Study.value(rep.representation(using:.png,properties:[:]))
            try png.write(to:output.appendingPathComponent("toolbar.png"))
        }
    }
    let summaryClose=Study.value(game.buttons[901])
    let center=game.hud.convert(NSPoint(x:summaryClose.bounds.midX,y:summaryClose.bounds.midY),from:summaryClose)
    Study.require(game.hud.hitTest(center)===summaryClose)
    game.command(901)
    try checkSurfaceChanges(game,host,output)
    for next in [343,352] {
        game.command(11)
        Study.require(game.journal)
        let field=game.journalPanel.queryField
        Study.require(host.makeFirstResponder(field))
        let editor=Study.value(field.currentEditor() as? NSTextView,"missing field editor")
        editor.setMarkedText("たてもの",selectedRange:NSRange(location:4,length:0),
                             replacementRange:NSRange(location:NSNotFound,length:0))
        game.refresh()
        let button=Study.value(game.buttons[next])
        Study.require(editor.hasMarkedText() && !button.isEnabled && !game.finishedJournalQuery)
        game.choose(button)
        Study.require(game.journal && editor.hasMarkedText() && host.firstResponder===editor)
        editor.unmarkText()
        game.refresh()
        Study.require(button.isEnabled && game.finishedJournalQuery)
        button.performClick(nil)
        Study.require(!game.journal && (next==343 ? game.showLife : game.showHorizons))
        Study.require(host.firstResponder===game)
        game.command(41)
    }
    let wasVisible=toolbar.isVisible
    game.command(15)
    Study.require(game.hud.isHidden && !toolbar.isVisible)
    game.command(15)
    Study.require(!game.hud.isHidden && toolbar.isVisible==wasVisible)
    game.command(352)
    Study.require(game.horizonPanel.routes.allSatisfy{!$0.isHiddenOrHasHiddenAncestor})
    Study.require(game.horizonPanel.frame.maxY<=host.contentLayoutRect.maxY+0.1)
    game.command(41)
    Study.require(!host.isVisible && !host.isKeyWindow && !host.isMainWindow)
    print("TOOLBAR_OK",actions.count,"actions",host.contentLayoutRect,"visible",host.isVisible)
}

/// A hidden layer can still contribute its backdrop when AppKit draws a
/// window-backed view to a bitmap. Exercise the same HUD from both screens.
private func checkSurfaceChanges(_ game: Game, _ host: NSWindow, _ output: URL?) throws {
    let hud=game.hud
    func check(_ active: ControlShelf, _ button: NSButton, _ inactive: ControlShelf) {
        hud.layoutSubtreeIfNeeded()
        Study.require(active.superview === hud && inactive.superview == nil && inactive.isHidden)
        Study.require(!button.isHiddenOrHasHiddenAncestor && button.window === host)
        let point=hud.convert(NSPoint(x:button.bounds.midX,y:button.bounds.midY), from:button)
        Study.require(hud.hitTest(point) === button, "inactive shelf covered \(button.tag)")
        for (view,glass) in game.plates {
            Study.require(view.isHidden ? glass.window == nil : glass.window === host)
        }
    }
    game.command(25)
    game.command(911)
    check(game.globeBar,Study.value(game.globeButtons[912]),game.controls)
    let oldCard=game.info.frame
    Study.require(!game.info.isHidden && oldCard.width>180 && oldCard.height>64)
    Study.value(game.globeButtons[916]).performClick(nil)
    game.until=0
    game.refresh()
    check(game.controls,Study.value(game.buttons[343]),game.globeBar)
    Study.require(game.info.isHidden && !host.isVisible)
    let rep=Study.value(hud.bitmapImageRepForCachingDisplay(in:hud.bounds))
    hud.cacheDisplay(in:hud.bounds,to:rep)
    // The centre of the old region summary now belongs to the scene.
    let x=Int(oldCard.midX*CGFloat(rep.pixelsWide)/hud.bounds.width)
    let y=Int((hud.bounds.maxY-oldCard.midY)*CGFloat(rep.pixelsHigh)/hud.bounds.height)
    let sample=Study.value(rep.colorAt(x:x,y:y))
    Study.require(sample.alphaComponent<0.01,"old summary was drawn after leaving the globe")
    if let output {
        let png=Study.value(rep.representation(using:.png,properties:[:]))
        try png.write(to:output.appendingPathComponent("after-globe.png"))
    }
    print("SURFACES_OK", "oldCardAlpha",sample.alphaComponent,"visible",host.isVisible)
}

/// At this point in the year a person stops field work and later recalls a
/// pet. A change to that memory must not discard the goal a reader is on.
private func checkLifeUpdates(_ game:Game, _ village:Archive) {
    defer { game.install(village) }
    game.install(village)
    game.frame.size=NSSize(width:1440,height:810)
    game.resize()
    game.command(10)
    game.until=0
    Study.press(game,"n")
    let panel=game.lifePanel
    let doc=Study.value(panel.scroll.documentView)
    let person=Study.value(panel.visibleID)
    func purposeRow() -> NSView {
        Study.value(doc.subviews.first { row in
            row.subviews.compactMap{$0 as? NSTextField}.contains{$0.stringValue.hasPrefix("人生の目標")}
        })
    }
    let goal=purposeRow()
    var count=doc.subviews.count
    var changes=0
    game.frozen=false
    for _ in 0..<26 {
        game.advance(0.15)
        game.refresh()
        let rows=doc.subviews
        if count != rows.count { changes+=1; count=rows.count }
        Study.require(panel.visibleID==person && goal===purposeRow())
        Study.require(zip(rows,rows.dropFirst()).allSatisfy{$0.frame.maxY <= $1.frame.minY})
    }
    Study.require(changes>=2,"no change of contextual memories")
    game.frozen=true
    panel.nextButton.performClick(nil)
    Study.require(panel.visibleID != person && goal.superview==nil)
    game.command(41)
    print("LIFE_ROWS_OK",changes,"context changes")
}
