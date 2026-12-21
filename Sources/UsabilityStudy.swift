import MetalKit

// Headless, offscreen verification for usability fixes (Phase 1 + Phase 2).
// Never opens a visible window or touches player preferences/saves.
func usabilityStudy(_ r:Renderer) throws {
    _=NSApplication.shared
    let g=Game(r,true)
    g.isPaused=true
    g.frame=NSRect(x:0,y:0,width:1440,height:810)
    g.resize()
    for _ in 0..<488 {g.archive.forward()}
    g.previous=g.world
    r.fraction=1

    // Helper: render one offscreen frame to update renderer.matrix & lastView.
    let scratchDesc=MTLTextureDescriptor.texture2DDescriptor(pixelFormat:.bgra8Unorm,width:1440,height:810,mipmapped:false)
    scratchDesc.storageMode = .shared; scratchDesc.usage=[.renderTarget,.shaderRead]
    let scratch=Study.value(r.device.makeTexture(descriptor:scratchDesc),"scratch texture")
    func renderOnce(_ portrait:Int?=nil) {
        let cmd=r.draw(g.world,scratch,portrait:portrait)
        cmd.commit();cmd.waitUntilCompleted()
        g.lastView = r.portraitView ?? r.camera
    }
    func project(_ worldPoint:V)->NSPoint? {
        let clip=r.matrix*F(worldPoint,1)
        guard clip.w>0.01 else {return nil}
        let ndc=P(clip.x/clip.w,clip.y/clip.w)
        guard abs(ndc.x)<0.95 && abs(ndc.y)<0.95 else {return nil}
        return NSPoint(x:CGFloat((ndc.x+1)*0.5)*g.bounds.width,y:CGFloat((ndc.y+1)*0.5)*g.bounds.height)
    }
    func makeKey(_ s:String,chars:String?=nil,mods:NSEvent.ModifierFlags=[],code:UInt16=0)->NSEvent {
        Study.value(NSEvent.keyEvent(with:.keyDown,location:.zero,modifierFlags:mods,timestamp:0,windowNumber:0,context:nil,
                                     characters:chars ?? s,charactersIgnoringModifiers:s,isARepeat:false,keyCode:code),"key event")
    }
    func makeMouse(_ type:NSEvent.EventType,_ pt:NSPoint,clicks:Int=1,mods:NSEvent.ModifierFlags=[])->NSEvent {
        Study.value(NSEvent.mouseEvent(with:type,location:pt,modifierFlags:mods,timestamp:1,windowNumber:0,context:nil,
                                       eventNumber:1,clickCount:clicks,pressure:1),"mouse event")
    }

    // 1. Pan ground-height tracking, low-pitch vertical pan, and creation/underground guards.
    g.command(9) // overview (center.y == -4, radius == 124)
    Study.require(r.camera.center.y < -3.5)
    for _ in 0..<18 {g.zoomGarden(0.87)}
    Study.require(r.camera.radius < 20 && r.camera.center.y > -1.0,"zoom-in should lift underground overview pivot: \(r.camera.center.y)")
    r.camera.pitch=0.14
    let beforePan=r.camera.center
    g.panCamera(dx:0,dy:45)
    let panDist=distance(P(r.camera.center.x,r.camera.center.z),P(beforePan.x,beforePan.z))
    Study.require(panDist>0.8,"low-pitch vertical pan must move meaningfully: \(panDist)")
    let localGround=floorY(P(r.camera.center.x,r.camera.center.z))
    Study.require(r.camera.eye.y >= floorY(P(r.camera.eye.x,r.camera.eye.z))+0.15,"free camera must stay above ground")
    print("pan_ok",String(format:"dist=%.2fm centerY=%.2f ground=%.2f eyeY=%.2f",panDist,r.camera.center.y,localGround,r.camera.eye.y))

    // Guard pan during underground & globe modes
    g.command(17)
    let ugCam=r.camera
    g.panCamera(dx:50,dy:50)
    Study.require(r.camera.center==ugCam.center,"pan must be guarded in underground mode")
    g.command(9)

    // 2. Tracking detachment: wildlife, bird, conversation, genealogy, static CloseLook.
    g.command(20)
    Study.require(g.wildlifeID != nil)
    g.panCamera(dx:20,dy:0)
    Study.require(g.wildlifeID==nil,"pan must detach wildlifeID")

    g.watchBird=true
    g.panCamera(dx:15,dy:0)
    Study.require(!g.watchBird,"pan must detach watchBird")

    g.watchTalk=true
    g.panCamera(dx:15,dy:0)
    Study.require(!g.watchTalk,"pan must detach watchTalk")

    g.command(23) // open genealogy
    Study.require(g.genealogy != nil && g.follow != nil)
    g.panCamera(dx:20,dy:0)
    Study.require(g.follow==nil && g.genealogy != nil,"pan must detach follow while keeping genealogy open")
    g.closeDetails()

    // Static CloseLook: Esc + pan + menu checkmark + note label
    renderOnce()
    let sites=g.cachedCloseLooks(.wood)
    if !sites.isEmpty {
        g.command(CloseLook.wood.rawValue)
        Study.require(g.inspectingSite && g.watchingSite == .wood)
        let menuItem=NSMenuItem(title:"",action:#selector(Game.menuCommand(_:)),keyEquivalent:"")
        menuItem.tag=CloseLook.wood.rawValue
        Study.require(g.validateMenuItem(menuItem) && menuItem.state == .on,"static CloseLook menu item must show checkmark")
        g.refresh()
        Study.require(g.note.stringValue.contains(CloseLook.wood.title),"note must show CloseLook title")
        g.back()
        Study.require(!g.inspectingSite,"Esc must release static CloseLook")
        g.command(CloseLook.wood.rawValue)
        g.panCamera(dx:15,dy:0)
        Study.require(!g.inspectingSite,"pan must release static CloseLook")
    }
    print("detach_ok","wildlife/bird/talk/genealogy/staticCloseLook")

    // 3. Camera.unobstructed must never snap yaw by 26-180 degrees.
    let homeLot=g.world.site(0)
    let nearWall=Camera(center:pos(homeLot)+V(4.2,1.2,0),yaw:Float.pi*0.5,pitch:0.2,radius:4.5)
    let cleared=nearWall.unobstructed(g.world)
    Study.require(abs(cleared.yaw-nearWall.yaw)<0.0001,"unobstructed must not snap yaw: \(cleared.yaw) vs \(nearWall.yaw)")
    Study.require(cleared.radius<=nearWall.radius,"unobstructed must only shorten radius smoothly")
    print("unobstructed_ok",String(format:"yawDelta=%.5f r=%.2f->%.2f",abs(cleared.yaw-nearWall.yaw),nearWall.radius,cleared.radius))

    // 4. 6pt drag deadzone, capsule selection, single-click no family chart & angle preserved, double-click genealogy, wildlife click, inactive-window click.
    g.command(10)
    let targetIdx=Study.value(g.world.people.firstIndex{$0.species==0},"resident")
    let person=g.world.people[targetIdx]
    r.camera=Camera(center:pos(person.p)+up*1.1,yaw:0.45,pitch:0.25,radius:5.2)
    renderOnce()

    // 6pt deadzone
    let startYaw=r.camera.yaw
    g.mouseDown(with:makeMouse(.leftMouseDown,NSPoint(x:200,y:200)))
    g.mouseDragged(with:makeMouse(.leftMouseDragged,NSPoint(x:204,y:203))) // dist = 5.0 <= 6
    Study.require(!g.dragged && r.camera.yaw==startYaw,"drag <= 6pt must stay in deadzone")
    g.mouseDragged(with:makeMouse(.leftMouseDragged,NSPoint(x:210,y:200))) // dist = 10 > 6
    Study.require(g.dragged,"drag > 6pt must engage drag")
    g.mouseUp(with:makeMouse(.leftMouseUp,NSPoint(x:210,y:200)))

    // Reset view and test clicking resident's head
    r.camera=Camera(center:pos(person.p)+up*1.1,yaw:0.45,pitch:0.25,radius:5.2)
    renderOnce()
    let headPt=Study.value(project(pos(person.p)+up*1.55),"head projection")
    let yawBeforeClick=r.camera.yaw
    g.mouseDown(with:makeMouse(.leftMouseDown,headPt))
    g.mouseUp(with:makeMouse(.leftMouseUp,headPt,clicks:1))
    Study.require(g.follow==targetIdx,"clicking resident head must hit capsule")
    Study.require(g.genealogy==nil,"single click must NOT force open family chart")
    Study.require(abs(r.camera.yaw-yawBeforeClick)<0.001,"single click must preserve viewing yaw")

    // Inactive-window focus-restoring click on empty sky must NOT clear follow
    g.mouseDown(with:makeMouse(.leftMouseDown,NSPoint(x:20,y:790)))
    g.wasWindowKeyOnMouseDown=false
    g.mouseUp(with:makeMouse(.leftMouseUp,NSPoint(x:20,y:790)))
    Study.require(g.follow==targetIdx,"focus-restoring click must not drop tracking")

    // Double click opens family chart
    g.mouseDown(with:makeMouse(.leftMouseDown,headPt,clicks:2))
    g.mouseUp(with:makeMouse(.leftMouseUp,headPt,clicks:2))
    Study.require(g.genealogy != nil,"double click on resident must open family chart")
    g.closeDetails();g.detachCameraTracking()

    // Wildlife click selection
    if let wild=g.world.ecology.animals.first(where:{$0.canObserve}) {
        let wp=wild.focus(g.world.seconds,in:g.world)
        r.camera=Camera(center:wp,yaw:0.3,pitch:0.28,radius:4.0)
        renderOnce()
        if let pt=project(wp) {
            g.mouseDown(with:makeMouse(.leftMouseDown,pt))
            g.mouseUp(with:makeMouse(.leftMouseUp,pt))
            Study.require(g.wildlifeID==wild.id || g.follow != nil,"clicking observable wildlife must select it")
        }
    }
    g.detachCameraTracking()
    print("selection_ok","deadzone6pt/capsuleHead/singleClickNoChart/doubleClickChart/wildlifeClick")

    // 5. Food & water preview, far-range pick(), right-click cancel.
    g.command(9) // overview radius=124
    renderOnce()
    let farPt=Study.value(project(pos(P(6,0))),"far ground point")
    let pickedFar=g.pick(makeMouse(.mouseMoved,farPt))
    Study.require(pickedFar != nil && distance(pickedFar!,P(6,0))<1.5,"far overview pick must reach ground: \(String(describing: pickedFar))")

    r.camera=Camera(center:V(2.9,1.45,-2.7),yaw:-0.32,pitch:0.32,radius:11.8)
    renderOnce()
    let nearPt=Study.value(project(pos(P(5.5,-0.5))),"near ground point")
    g.command(1)
    g.updatePreview(for:makeMouse(.mouseMoved,nearPt))
    Study.require(r.preview.w>0.5,"food tool must show preview ring")
    g.refresh()
    Study.require(g.note.stringValue.contains("Esc"),"food tool must show constant note")
    g.still("02-hud-food-preview")

    g.command(2)
    g.updatePreview(for:makeMouse(.mouseMoved,nearPt))
    Study.require(r.preview.w>0.4,"water tool must show snapped bowl preview ring")
    g.refresh()
    g.still("03-hud-water-preview")

    // Right-click without drag cancels active tool
    g.rightMouseDown(with:makeMouse(.rightMouseDown,nearPt))
    g.rightMouseUp(with:makeMouse(.rightMouseUp,nearPt))
    Study.require(g.tool==0,"right-click without drag must cancel active tool")
    print("care_ok","farPick/foodPreview/waterPreview/rightClickCancel")

    // Capture normal HUD & CloseLook HUD
    r.camera=Camera(center:V(2.9,1.45,-2.7),yaw:-0.32,pitch:0.32,radius:11.8)
    g.refresh()
    g.still("01-hud-normal")

    if !sites.isEmpty {
        g.command(CloseLook.wood.rawValue)
        g.refresh()
        g.still("06-hud-closelook")
        g.back()
    }

    // 6. Shortcuts (no bare N, W routed to command(44), L cycles residents), Overlay hitTest.
    g.keyDown(with:makeKey("n"))
    Study.require(g.creation==nil,"bare N must NOT open globe")
    let waterBefore=r.showWater
    g.keyDown(with:makeKey("w"))
    Study.require(r.showWater != waterBefore,"W key must toggle water")
    g.keyDown(with:makeKey("w"))

    g.command(42)
    let firstResident=Study.value(g.follow,"first resident")
    g.command(42)
    let secondResident=Study.value(g.follow,"second resident")
    if g.world.people.filter({$0.species==0}).count>1 {
        Study.require(secondResident != firstResident,"L key must cycle to next resident")
    }
    g.detachCameraTracking()

    // Overlay hitTest passthrough & buttons
    g.command(40) // open summary info
    g.refresh()
    Study.require(g.hud.hitTest(NSPoint(x:40,y:g.info.frame.midY))==nil,"info label must be click-through")
    if let closeInfo=g.buttons[901] {
        let p=g.hud.convert(NSPoint(x:closeInfo.bounds.midX,y:closeInfo.bounds.midY),from:closeInfo)
        Study.require(g.hud.hitTest(p)===closeInfo,"info close button must be clickable")
    }
    if let obs=g.buttons[900] {
        let p=g.hud.convert(NSPoint(x:obs.bounds.midX,y:obs.bounds.midY),from:obs)
        Study.require(g.hud.hitTest(p)===obs,"observe button must be clickable")
    }
    g.command(901)
    Study.require(!g.summaryOpen,"command 901 must close summary info")
    print("hud_shortcuts_ok","noBareN/Lcycle/passthrough/observeBtn")

    // 7. Globe JIS keys (= / + / -), descent guard, Glass globe bar capture.
    g.presentAtlas()
    Study.require(g.creation != nil && !g.globeBar.isHidden)
    let w0=g.creation!.width
    g.planetKey("-",characters:"=",keyCode:27) // JIS Shift+- -> "="
    Study.require(g.creation!.width > w0,"JIS '=' must widen globe span: \(w0) -> \(g.creation!.width)")
    let w1=g.creation!.width
    g.planetKey(";",characters:"+",keyCode:41) // JIS Shift+; -> "+"
    Study.require(g.creation!.width > w1,"JIS '+' must widen globe span: \(w1) -> \(g.creation!.width)")
    g.planetKey("-",characters:"-",keyCode:27)
    Study.require(abs(g.creation!.width - w1) < 0.01,"'-' must narrow globe span")
    g.refresh()
    g.still("04-globe-bar")

    // Descent guard
    g.creatingAt=CACurrentMediaTime()
    let lockedGlobe=g.creation!
    g.mouseDragged(with:makeMouse(.leftMouseDragged,NSPoint(x:400,y:400)))
    Study.require(g.creation!.lat==lockedGlobe.lat && g.creation!.lon==lockedGlobe.lon,"drag during descent must be ignored")
    g.finishCreation()
    print("globe_ok","jisPlusEqual/descentGuard/glassBar")

    // 8. PiP WatchHover: pause icon sync, no terminate button (tag 36), zoom passthrough, offscreen capture.
    g.frozen=true
    let hover=WatchHover(g)
    hover.frame=NSRect(x:0,y:0,width:480,height:270)
    hover.layoutSubtreeIfNeeded()
    hover.plate.isHidden=false
    Study.require(hover.pauseButton?.toolTip=="一時停止・再開" || hover.pauseButton?.toolTip=="再開")
    hover.syncState()
    Study.require(hover.pauseButton?.toolTip=="再開","PiP pause button must sync with frozen==true")
    Study.require(hover.bar.isDescendant(of:hover.plate) && hover.bar.arrangedSubviews.count==5)
    hover.applyMaterial(opaque:true)
    let hasQuit=hover.bar.arrangedSubviews.contains{($0 as? NSButton)?.tag==36}
    Study.require(!hasQuit,"PiP hover bar must NOT contain quit button")

    // Render offscreen PiP frame + hover bar
    g.command(10)
    let pipDesc=MTLTextureDescriptor.texture2DDescriptor(pixelFormat:.bgra8Unorm,width:960,height:540,mipmapped:false)
    pipDesc.storageMode = .shared; pipDesc.usage=[.renderTarget,.shaderRead]
    let pipTex=Study.value(r.device.makeTexture(descriptor:pipDesc),"pip tex")
    let pipCmd=r.draw(g.world,pipTex);pipCmd.commit();pipCmd.waitUntilCompleted()
    let space=Study.value(CGColorSpace(name:CGColorSpace.sRGB))
    let pipBG=Study.value(CIImage(mtlTexture:pipTex,options:[.colorSpace:space])).oriented(.downMirrored)
    if let rep=hover.bitmapImageRepForCachingDisplay(in:hover.bounds) {
        hover.cacheDisplay(in:hover.bounds,to:rep)
        if let cg=rep.cgImage {
            let over=CIImage(cgImage:cg).transformed(by:CGAffineTransform(scaleX:960/CGFloat(rep.pixelsWide),y:540/CGFloat(rep.pixelsHigh)))
            let comp=over.composited(over:pipBG)
            try CIContext(mtlDevice:r.device).writePNGRepresentation(of:comp,to:URL(fileURLWithPath:"05-pip-hover.png"),format:.RGBA8,colorSpace:space)
        }
    }
    g.frozen=false
    // Preferences trackpad & invertZoom toggle check (never opens window)
    g.preferences.sync()
    Study.require(g.preferences.trackpadScroll.indexOfSelectedItem==0 && g.preferences.invertZoom.state == .off)
    g.preferences.trackpadScroll.selectItem(at:1)
    g.preferences.apply(g.preferences.trackpadScroll)
    Study.require(!g.trackpadScrollPans,"preferences must toggle trackpadScrollPans")
    g.preferences.invertZoom.state = .on
    g.preferences.apply(g.preferences.invertZoom)
    Study.require(g.invertZoom,"preferences must toggle invertZoom")
    g.trackpadScrollPans=true;g.invertZoom=false
    print("pip_ok","pauseSync/noQuit/prefsSync/offscreenCapture")

    // 9. Responsiveness metrics: closeLooks cache speedup + non-blocking gate check.
    g.closeLookCache=nil
    let t0=CACurrentMediaTime()
    var totalSites=0
    for s in CloseLook.allCases {totalSites+=g.cachedCloseLooks(s).count}
    let coldMs=(CACurrentMediaTime()-t0)*1000
    let t1=CACurrentMediaTime()
    var cachedTotal=0
    for s in CloseLook.allCases {cachedTotal+=g.cachedCloseLooks(s).count}
    let warmMs=(CACurrentMediaTime()-t1)*1000
    Study.require(totalSites==cachedTotal,"cache count mismatch")
    Study.require(warmMs < max(0.5,coldMs*0.25),"cachedCloseLooks must be dramatically faster: cold=\(coldMs)ms warm=\(warmMs)ms")

    // Non-blocking semaphore test
    for _ in 0..<3 {g.gate.wait()}
    let g0=CACurrentMediaTime()
    let busy=g.gate.wait(timeout:.now()) != .success
    let gateMs=(CACurrentMediaTime()-g0)*1000
    for _ in 0..<3 {g.gate.signal()}
    Study.require(busy && gateMs<1.0,"non-blocking gate check must return immediately: \(gateMs)ms")
    print("perf_ok",String(format:"closeLooks_cold=%.2fms warm=%.4fms gate_nonblock=%.4fms sites=%d",coldMs,warmMs,gateMs,totalSites))
    print("USABILITY_ALL_OK")
}
