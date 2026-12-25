import MetalKit
import simd

final class PassiveScrollView:NSScrollView {
    override func mouseDown(with event:NSEvent) {}
    override func mouseUp(with event:NSEvent) {}
    override func mouseDragged(with event:NSEvent) {}
    override func rightMouseDown(with event:NSEvent) {}
    override func rightMouseDragged(with event:NSEvent) {}
}

final class SpeedButton:NSButton {
    var onRightClick:((NSButton)->Void)?
    override func rightMouseDown(with event:NSEvent) {
        onRightClick?(self)
    }
}

final class Overlay:NSView {
    var passthroughViews=[NSView]()
    var scrollContainers=[NSScrollView]()
    var interactiveContainers=[NSView]()
    override func hitTest(_ point:NSPoint)->NSView? {
        guard let hit=super.hitTest(point),hit !== self else {return nil}
        if hit is NSButton || hit is NSSlider || hit is FamilyChart || hit is NSScroller {return hit}
        // The room around a note or statistic remains part of the scene.
        // Test ancestry, not a scroll view's frame in a panel's coordinates.
        if passthroughViews.contains(where:{ hit === $0 || hit.isDescendant(of:$0) }) {return nil}
        if interactiveContainers.contains(where:{ hit === $0 || hit.isDescendant(of:$0) }) {return hit}
        if scrollContainers.contains(where:{ hit === $0 || hit.isDescendant(of:$0) }) {return hit}
        return self
    }
    override func mouseDown(with event:NSEvent) {}
    override func mouseUp(with event:NSEvent) {}
    override func mouseDragged(with event:NSEvent) {}
    override func rightMouseDown(with event:NSEvent) {}
    override func rightMouseDragged(with event:NSEvent) {}
    override func scrollWheel(with event:NSEvent) {}
}

extension Game {
    var isUnderwaterCamera:Bool {
        if let id=wildlifeID,world.ecology.animals.contains(where:{$0.id==id && $0.species == .fish}) {return true}
        if let kind=watchingSite,kind == .aquatic || kind == .naruto || kind == .murasoi || kind == .chigodara {return true}
        return false
    }
    private var closestLens:Float {
        if let closestSite {return closestSite}
        guard let id=wildlifeID else {return 0.24}
        return world.ecology.animals.first{$0.id==id}?.closestLens ?? 0.24
    }
    func zoomGarden(_ factor:Float) {
        if moveExcursion(zoom:factor) {return}
        viewpointTour.stop(keepResume:true)
        clearTourVisualTransition()
        cameraTransition=nil
        let limit:Float=world.setting.volcano ? 6800:230
        let nextRadius=max(closestLens,min(limit,renderer.camera.radius*factor))
        renderer.camera.radius=nextRadius
        // Lift an underground overview pivot (e.g. y = -4) onto local ground as the viewer zooms in.
        if follow==nil && wildlifeID==nil && watchingSite==nil && !watchBird && !watchFerry && !watchTalk && !world.setting.volcano && factor<1 {
            let p=P(renderer.camera.center.x,renderer.camera.center.z)
            let targetY=floorY(p)+min(1.4,max(0.45,nextRadius*0.06))
            if renderer.camera.center.y<targetY {
                let pull=smooth(95,18,nextRadius)*min(1,max(0.12,(1-factor)*3.2))
                renderer.camera.center.y+=(targetY-renderer.camera.center.y)*pull
            }
        }
        if let floor=sitePitchFloor {renderer.camera.pitch=max(floor,renderer.camera.pitch)}
        if follow==nil && wildlifeID==nil && watchingSite==nil && !watchBird && !watchFerry && !watchTalk {
            renderer.camera=renderer.camera.aboveGround(world,underwater:isUnderwaterCamera)
        }
    }
    func panCamera(dx:Float,dy:Float) {
        if moveExcursion(pan:P(dx,dy)) {return}
        guard creation==nil,renderer.underground.mode==0 else {return}
        detachCameraTracking(keepDetails:true)
        let cam=renderer.camera
        let scaleH=(2*cam.radius/2.14)/max(1,Float(bounds.height))
        let pitchFactor=max(0.32,sin(max(0.08,cam.pitch)))
        let scaleV=scaleH/pitchFactor
        let change=cross(up,dir(cam.yaw))*(dx*scaleH)+dir(cam.yaw)*(dy*scaleV)
        if world.setting.volcano {
            let q=cam.center-change
            let p=simd_clamp(P(q.x,q.z),P(repeating:-1496),P(repeating:1496))
            renderer.camera.center=Cone.point(p)+up*1.3
        } else {
            let edge:Float=world.setting.coastline ? -83:-32
            let nx=max(-32,min(32,cam.center.x-change.x))
            let nz=max(edge,min(32,cam.center.z-change.z))
            let groundH=floorY(P(nx,nz))
            let desiredY=groundH+min(1.4,max(0.45,cam.radius*0.06))
            let travel=length(P(change.x,change.z))
            let blend=min(1,0.18+travel*0.35)
            let ny=max(-4,min(32,cam.center.y+(desiredY-cam.center.y)*blend))
            renderer.camera.center=V(nx,ny,nz)
            renderer.camera=renderer.camera.aboveGround(world,underwater:false)
        }
    }
    func updateToolCursor() {
        guard !testing,watchPanel==nil else {return}
        let active=tool>0 && creation==nil && replay==nil && renderer.underground.mode==0
        if active {NSCursor.crosshair.set()} else {NSCursor.arrow.set()}
    }
    override func cursorUpdate(with event:NSEvent) {
        updateToolCursor()
    }
    override func resignFirstResponder()->Bool {
        heldCameraKeys.removeAll()
        return super.resignFirstResponder()
    }
    override func keyUp(with event:NSEvent) {
        heldCameraKeys.remove(event.keyCode)
    }
    override func keyDown(with event:NSEvent){
        if hasActiveTextInput {return}
        if event.modifierFlags.contains([.command,.shift]),event.charactersIgnoringModifiers?.lowercased()=="p" {command(35);return}
        // An unhandled shortcut such as ⌘C must never fall through to C and
        // start a model download, or to the other single-key game commands.
        if !event.modifierFlags.intersection([.command,.control,.option]).isEmpty {return}
        if event.keyCode==53 {back();return}
        let key=event.charactersIgnoringModifiers?.lowercased() ?? ""
        let chars=event.characters ?? ""
        if creation != nil {planetKey(key,characters:chars,keyCode:event.keyCode);return}
        // Give the visible panel its shortcuts before excursions handle E or Return.
        if handleJournalKeyDown(event) {return}
        if handleLineageKeyDown(event) {return}
        if excursion?.town == .railway && (event.keyCode==36 || event.keyCode==76) {
            if !event.isARepeat {toggleRailWindow()}
            return
        }
        if excursion?.river != nil && (event.keyCode==36 || event.keyCode==76) {
            if !event.isARepeat {watchShoal()}
            return
        }
        if excursion?.phone?.channel != nil && (event.keyCode==123 || event.keyCode==124) {
            if !event.isARepeat {changePost(event.keyCode==123 ? -1:1)}
            return
        }
        if excursion?.phone != nil && (event.keyCode==36 || event.keyCode==76) {
            if !event.isARepeat {fromPhone()}
            return
        }
        if excursion?.home != nil && (event.keyCode==36 || event.keyCode==76) {
            if !event.isARepeat {
                if event.modifierFlags.contains(.shift),excursion?.reading != nil,excursion?.monitor==nil {
                    changeReadingView()
                } else {toggleMonitor()}
            }
            return
        }
        if excursion?.town == .spacecraft && (key=="p" || event.keyCode==36 || event.keyCode==76) {
            if !event.isARepeat {
                if key=="p" {excursion?.holdingTrip.toggle()}
                else {advanceTrip(backwards:event.modifierFlags.contains(.shift))}
                refresh()
            }
            return
        }
        if key=="z" {if !event.isARepeat {command(352)};return}
        if key=="e" {
            if !event.isARepeat {command(event.modifierFlags.contains(.shift) ? 345:344)}
            return
        }
        // Arrow keys: pan in garden mode, move forward/back in cave mode.
        if (123...126).contains(event.keyCode) {
            if renderer.underground.mode==2 {
                let delta:Float=event.keyCode==126 ? 0.03:event.keyCode==125 ? -0.03:0
                if delta != 0 {renderer.underground.progress=sat(renderer.underground.progress+delta)}
                return
            }
            if renderer.underground.mode==0 {
                cameraTransition=nil
                if !event.isARepeat {
                    let step=Float(max(24,bounds.height*0.045))
                    let dx:Float=event.keyCode==123 ? step:event.keyCode==124 ? -step:0
                    let dy:Float=event.keyCode==126 ? step:event.keyCode==125 ? -step:0
                    panCamera(dx:dx,dy:dy)
                }
                heldCameraKeys.insert(event.keyCode)
            }
            return
        }
        // Zoom with + / = / - (JIS & US keyboard safe via characters + keyCode).
        if chars=="+" || chars=="=" || event.keyCode==69 {
            if renderer.underground.mode==0 {
                if watchBird || watchTalk {watchBird=false;watchTalk=false}
                zoomGarden(0.84)
            }
            return
        }
        if chars=="-" || event.keyCode==78 {
            if renderer.underground.mode==0 {
                if watchBird || watchTalk {watchBird=false;watchTalk=false}
                zoomGarden(1.19)
            }
            return
        }
        if let n=Int(key), n<=5 { command(n);return }
        if key=="6" { armSculpt(.dig); return }
        if key=="7" { armSculpt(.raise); return }
        if key=="8" { armSculpt(.smooth); return }
        switch key {
        case "c":
            let installed=FileManager.default.fileExists(atPath:residentChoice.file(modelFolder).path)
            if !testing && !useTalk && !modelReady && !installed {
                say("住民会話の初回有効化は「里山 → 設定…」から行えます",5)
                refresh()
            } else {
                toggleTalk()
            }
        case "a":command(26)
        case "q":if guide {guidePage+=1;renderer.compareLineage=nil;refresh()}
        case "x":if guide,let b=selectedBranch(world),b.kind != .fish {
            renderer.compareLineage=renderer.compareLineage==nil ? b.id:nil
        }
        case "y":command(22)
        case "d":
            if showTalk {command(47);return}
            if guide,let b=selectedBranch(world),let a=world.ecology.animals.first(where:{$0.branch==b.id && $0.canObserve}) {
                let target=renderer.wildlifeLens(a,world)
                recordViewpointBeforeJump(to:target)
                renderer.compareLineage=nil
                releaseFollow()
                watchFerry=false;watchBird=false;inspectedLot=nil;wildlifeID=a.id
                transitionCamera(to:target)
            }
        case "k":command(23)
        case "n":if !event.isARepeat {command(343)}
        case "\r":if guide {registerName()} else {familyMenu()}
        case "o":command(43)
        case "l":command(event.modifierFlags.contains(.shift) ? 52:42)
        case "w":command(44)
        case "u":command(17)
        case "i":command(18)
        case "\t","\u{19}":
            if showLife && !hudHidden && excursion?.home != nil && excursion?.phone==nil && excursion?.monitor==nil {
                lifePanel.step(reverse:event.modifierFlags.contains(.shift))
            }
            else if excursion != nil {nextExcursion(backwards:event.modifierFlags.contains(.shift))}
            else if showLife && !hudHidden {lifePanel.step(reverse:event.modifierFlags.contains(.shift))}
            else if renderer.underground.mode != 0 {renderer.underground.branch.toggle()}
            else {nextSparrow(reverse:event.modifierFlags.contains(.shift))}
        case "b":command(19)
        case "v":command(20)
        case " ":command(6)
        case "f":command(7)
        case "t":command(8)
        case "g":command(9)
        case "r":command(event.modifierFlags.contains(.shift) ? 346:10)
        case "j":command(11)
        case "m":command(13)
        case "s":command(14)
        case "h":command(15)
        case "p":command(45)
        case "[":chooseSpeed(max(0,speed-1))
        case "]":chooseSpeed(min(Self.watchRates.count-1,speed+1))
        default: break // Absorb unassigned regular keys cleanly without NSBeep.
        }
    }
    override func scrollWheel(with event:NSEvent) {
        let momentum = !event.momentumPhase.isEmpty
        if renderer.underground.mode==1 {
            let scale:Float=event.hasPreciseScrollingDeltas ? 0.04:0.6
            let damp:Float=momentum ? 0.45:1
            renderer.underground.depth=max(0,min(47,renderer.underground.depth-Float(event.scrollingDeltaY)*scale*damp))
            return
        }
        if renderer.underground.mode==2 {
            let scale:Float=event.hasPreciseScrollingDeltas ? 0.002:0.04
            let damp:Float=momentum ? 0.45:1
            renderer.underground.progress=sat(renderer.underground.progress+Float(event.scrollingDeltaY)*scale*damp)
            return
        }
        if creatingAt != nil {return}
        if var g=creation {
            let scale:Double=event.hasPreciseScrollingDeltas ? 0.008:0.085
            let damp:Double=momentum ? 0.35:1
            let sign:Double=invertZoom ? -1:1
            g.zoom=max(0.72,min(7200,g.zoom*exp(event.scrollingDeltaY*scale*damp*sign)))
            creation=g;renderer.globe=g;return
        }
        cameraTransition=nil
        if watchBird || watchTalk {watchBird=false;watchTalk=false}
        if event.hasPreciseScrollingDeltas && trackpadScrollPans && !event.modifierFlags.contains(.option) {
            let damp:Float=momentum ? 0.45:1
            panCamera(dx:Float(event.scrollingDeltaX)*damp,dy:Float(event.scrollingDeltaY)*damp)
        } else {
            let scale:Float=event.hasPreciseScrollingDeltas ? 0.008:0.085
            let damp:Float=momentum ? 0.35:1
            let sign:Float=invertZoom ? 1:-1
            zoomGarden(exp(sign*Float(event.scrollingDeltaY)*scale*damp))
        }
    }
    override func magnify(with event:NSEvent){
        if creatingAt != nil {return}
        if var g=creation {
            g.zoom=max(0.72,min(7200,g.zoom*exp(event.magnification)))
            creation=g;renderer.globe=g;return
        }
        cameraTransition=nil
        if watchBird || watchTalk {watchBird=false;watchTalk=false}
        zoomGarden(exp(-Float(event.magnification)))
    }
    override func rotate(with event:NSEvent) {
        if moveExcursion(yaw:Float(event.rotation)*(Float.pi/180)) {return}
        guard creation==nil,renderer.underground.mode==0 else {return}
        viewpointTour.stop(keepResume:true)
        clearTourVisualTransition()
        cameraTransition=nil
        if watchBird || watchTalk {watchBird=false;watchTalk=false}
        if follow != nil,renderer.portraitLens.isAutomatic {
            if let pose=renderer.portraitView {
                renderer.camera.yaw=pose.yaw
                renderer.camera.pitch=pose.pitch
                renderer.camera.radius=pose.radius
            }
            renderer.portraitLens.manual()
        }
        lastManualOrbitAt=CACurrentMediaTime()
        renderer.camera.yaw+=Float(event.rotation)*(Float.pi/180)
    }
    override func mouseDown(with event:NSEvent) {
        wasWindowKeyOnMouseDown=window?.isKeyWindow ?? true
        mouseIsDown=true
        dragged=false;cursor=event.locationInWindow
        window?.makeFirstResponder(self)
        if armedSculpt != nil && !event.modifierFlags.contains(.option) && !event.modifierFlags.contains(.shift) {
            if let p=pick(event,allowBuildings:false) {
                lastSculptPoint=applySculptStroke(from:p,to:p)
                dragged=true
            }
        }
    }
    override func mouseDragged(with event:NSEvent){
        if creatingAt != nil {return}
        if event.modifierFlags.contains(.shift) {
            if creation==nil && renderer.underground.mode==0 {rightMouseDragged(with:event)}
            return
        }
        if armedSculpt != nil && !event.modifierFlags.contains(.option) {
            dragged=true
            if let p=pick(event,allowBuildings:false) {
                let start=lastSculptPoint ?? p
                if lastSculptPoint==nil || distance(start,p)>=0.16 {
                    if let reached=applySculptStroke(from:start,to:p) {
                        lastSculptPoint=reached
                    }
                } else {
                    renderer.preview=F(V(p.x,world.impactFloor(p),p.y),sculptRadius)
                }
            }
            return
        }
        let d=event.locationInWindow
        if mouseIsDown && !dragged {
            if hypot(d.x-cursor.x,d.y-cursor.y)<=6 {return}
            dragged=true
        } else if hypot(d.x-cursor.x,d.y-cursor.y)>6 {
            dragged=true
        }
        viewpointTour.stop(keepResume:true)
        clearTourVisualTransition()
        cameraTransition=nil
        if renderer.underground.mode==1 {renderer.underground.cut=max(-30,min(33,renderer.underground.cut+Float(event.deltaX)*0.09));return}
        if renderer.underground.mode==2 {renderer.underground.yaw-=Float(event.deltaX)*0.006;renderer.underground.pitch+=Float(event.deltaY)*0.006;return}
        if var g=creation {
            let f=128/max(1,bounds.height)/g.zoom
            g.center(g.lat+event.deltaY*f,g.lon-event.deltaX*f/max(0.06,cos(g.lat*Double.pi/180)))
            creation=g;renderer.globe=g;return
        }
        if watchBird || watchTalk {watchBird=false;watchTalk=false}
        if follow != nil,renderer.portraitLens.isAutomatic {
            if let pose=renderer.portraitView {
                renderer.camera.yaw=pose.yaw
                renderer.camera.pitch=pose.pitch
                renderer.camera.radius=pose.radius
            }
            renderer.portraitLens.manual()
        }
        if moveExcursion(yaw:-Float(event.deltaX)*0.006,pitch:Float(event.deltaY)*0.006) {return}
        lastManualOrbitAt=CACurrentMediaTime()
        renderer.camera.yaw-=Float(event.deltaX)*0.006
        let fish=wildlifeID.map{id in world.ecology.animals.contains{$0.id==id && $0.species == .fish}} ?? false
        let clearance=min(0.214,0.091/max(0.001,renderer.camera.radius))
        let freeMode = follow==nil && wildlifeID==nil && watchingSite==nil
        let low:Float=sitePitchFloor ?? (fish ? -clearance:portraitMode && renderer.camera.radius<1.24 ? -0.58:freeMode ? -0.35:0.06)
        renderer.camera.pitch=max(low,min(1.51,renderer.camera.pitch+Float(event.deltaY)*0.006))
        if freeMode {
            renderer.camera=renderer.camera.aboveGround(world,underwater:false)
        }
    }
    override func rightMouseDown(with event:NSEvent) {
        rightDragMoved=false;rightCursor=event.locationInWindow
        window?.makeFirstResponder(self)
    }
    override func rightMouseDragged(with event:NSEvent){
        if hypot(event.locationInWindow.x-rightCursor.x,event.locationInWindow.y-rightCursor.y)>4 {rightDragMoved=true}
        dragged=true
        panCamera(dx:Float(event.deltaX),dy:Float(event.deltaY))
    }
    override func rightMouseUp(with event:NSEvent) {
        if !rightDragMoved && (excursion?.phone != nil || excursion?.phoneOrigin != nil) {back();return}
        if !rightDragMoved && excursion?.monitor != nil {monitorBack();return}
        if !rightDragMoved && excursion != nil {finishExcursion();refresh();return}
        if !rightDragMoved && tool != 0 && creation==nil {
            command(0)
        }
    }
    override func otherMouseDragged(with event:NSEvent) {
        dragged=true
        panCamera(dx:Float(event.deltaX),dy:Float(event.deltaY))
    }
    func ray(_ e:NSEvent)->(V,V) {
        let p=convert(e.locationInWindow,from:nil)
        let ndc=P(Float(2*p.x/max(1,bounds.width)-1),Float(2*p.y/max(1,bounds.height)-1))
        if renderer.lastMagnification>1 {return renderer.portraitRay(ndc)}
        let q=renderer.matrix.inverse*F(ndc.x,ndc.y,1,1)
        let origin=lastView?.eye ?? renderer.camera.eye
        return (origin,normalize(V(q.x,q.y,q.z)/q.w-origin))
    }
    private func lotHeight(_ j:Int,_ p:P)->Float? {
        world.roofHeight(j,p)
    }
    func pick(_ e:NSEvent,allowBuildings:Bool?=nil)->P? {
        let (origin,d)=ray(e)
        let current = world
        let buildings=allowBuildings ?? (tool>=3)
        let limit:Float=tool==4 ? 30:31
        let maxDepth=max(240,renderer.camera.radius*2.5)
        // Coarse-to-fine ray march anchored near the ground plane for fast long-range picking.
        var start:Float=0.1
        if d.y < -0.001 && origin.y>6 {
            let approx=(origin.y-42)/(-d.y)
            if approx>0.1 {start=min(maxDepth,approx)}
        }
        let step:Float=max(0.24,min(1.4,renderer.camera.radius*0.012))
        var prev=start
        var depth=start
        func hitAt(_ t:Float)->P? {
            let q=origin+d*t, p=P(q.x,q.z)
            guard max(abs(p.x),abs(p.y))<limit else {return nil}
            if q.y<=current.impactFloor(p) {return p}
            if buildings {
                for j in current.lots.indices {
                    if let h=current.roofHeight(j,p),q.y<=h {return p}
                }
            }
            return nil
        }
        while depth<maxDepth {
            if hitAt(depth) != nil {
                var lo=prev,hi=depth
                for _ in 0..<7 {
                    let mid=(lo+hi)*0.5
                    if hitAt(mid) != nil {hi=mid} else {lo=mid}
                }
                let q=origin+d*hi
                return P(q.x,q.z)
            }
            prev=depth
            depth+=step
        }
        return nil
    }
    func updatePreview(for event:NSEvent) {
        guard creation==nil,replay==nil,renderer.underground.mode==0 else {renderer.preview = .zero;renderer.sculptPreviewMode=0;return}
        if let mode=armedSculpt {
            renderer.sculptPreviewMode=mode.rawValue
            if let p=pick(event,allowBuildings:false) {
                renderer.preview=F(V(p.x,world.impactFloor(p),p.y),sculptRadius)
            } else {renderer.preview = .zero}
            return
        }
        renderer.sculptPreviewMode=0
        if let kind=armedDisaster {
            if let p=pick(event,allowBuildings:kind != .tsunami),world.canTriggerDisaster(kind,at:p) {
                renderer.preview=F(V(p.x,world.impactFloor(p),p.y),kind.previewRadius)
            } else {renderer.preview = .zero}
            return
        }
        switch tool {
        case 1:
            if let p=pick(event,allowBuildings:false) {renderer.preview=F(pos(p),0.65)}
            else {renderer.preview = .zero}
        case 2:
            if let p=pick(event,allowBuildings:false),let place=world.bowlPosition(p,target:nil) {
                renderer.preview=F(pos(place),0.55)
            } else {renderer.preview = .zero}
        case 3,4:
            if let p=pick(event,allowBuildings:true) {renderer.preview=F(pos(p),tool==3 ? 1.3:5.2)}
            else {renderer.preview = .zero}
        default:
            renderer.preview = .zero
        }
    }
    override func mouseMoved(with event:NSEvent){
        updatePreview(for:event)
        updateToolCursor()
    }
    // Vertical capsule distance to ray (origin, dir) returns (rayT, perpDist) if in front.
    private func hitCapsule(_ o:V,_ d:V,_ base:V,_ height:Float,_ radius:Float)->(t:Float,err:Float)? {
        var bestT:Float=Float.infinity,bestErr:Float=Float.infinity
        let samples:[Float]=height>0.6 ? [0.18,0.52,0.88]:[0.5]
        for f in samples {
            let q=base+up*(height*f)-o
            let t=dot(q,d)
            if t<=0 {continue}
            let dist=length(q-d*t)
            let tol=max(radius,t*0.015)
            if dist<tol {
                let err=dist/tol
                if err<bestErr {bestErr=err;bestT=t}
            }
        }
        return bestErr<Float.infinity ? (bestT,bestErr):nil
    }
    override func mouseUp(with event:NSEvent) {
        defer {mouseIsDown=false;lastSculptPoint=nil}
        if armedSculpt != nil {
            return
        }
        if creatingAt != nil {
            if !dragged {finishCreation()}
            return
        }
        if var g=creation {
            if !dragged {
                let p=convert(event.locationInWindow,from:nil)
                if let coord=g.coordinate((p.x-bounds.midX)*2.44/max(1,bounds.height),(p.y-bounds.midY)*2.44/max(1,bounds.height)) {g.center(coord.0,coord.1);creation=g}
            }
            updateAtlas();return
        }
        if dragged || renderer.underground.mode != 0 { return }
        if showTalk && conversationPanel.frame.contains(convert(event.locationInWindow,from:nil)) {return}
        if journal && !journalPanel.isHidden && journalPanel.frame.contains(convert(event.locationInWindow,from:nil)) {return}
        if showHorizons && horizonPanel.frame.contains(convert(event.locationInWindow,from:nil)) {return}
        if showWaterBudget && waterBudgetPanel.frame.contains(convert(event.locationInWindow,from:nil)) {return}
        if guide && !lineagePanel.isHidden && lineagePanel.frame.contains(convert(event.locationInWindow,from:nil)) {return}
        if showLife {
            if jump != nil {return}
            if !hudHidden && !lifePanel.isHidden && lifePanel.frame.contains(convert(event.locationInWindow,from:nil)) {return}
        }
        if let trip=excursion {
            if trip.home != nil {roomClick(event)}
            else if event.clickCount==1 {nextExcursion()}
            return
        }
        if tool==0 && event.clickCount>=2 && canVisitRoom {
            if let surface=pick(event,allowBuildings:true),
               let j=world.lots.indices.first(where:{world.builtDoor($0) && lotHeight($0,surface) != nil}) {
                enterRoom(j);return
            }
            // A zoom triggered by the first click may have displaced the
            // projection of that door before the second click arrives.
            if cameraTransition != nil,let j=inspectedLot,world.builtDoor(j) {
                enterRoom(j);return
            }
        }
        if tool>0 && replay==nil {
            if let kind=armedDisaster {
                guard let p=pick(event,allowBuildings:kind != .tsunami) else {say("集落の中を選んでください");return}
                confirmDisaster(kind,at:p)
                return
            }
            guard let p=pick(event) else {say("集落の中を選んでください");return}
            if !archive.canRecordUserAction() {
                say("一時停止中の操作上限に達しました。再生して少し進めると続けられます",4)
                return
            }
            if archive.inject(tool,p)==nil {say("器を置ける平らな場所を選んでください")}
            if tool>=3 { tool=0;renderer.preview = .zero;updateToolCursor() }
            refresh()
            return
        }
        let (o,d)=ray(event)
        var bestPerson:(index:Int,score:Float)?
        for (j,a) in world.people.enumerated() where a.passage?.inside != true {
            let base=a.passage.map{DoorMotion(a,$0,world,renderer.fraction,nil).point} ?? pos(a.p)
            let h:Float=a.species==0 ? (world.resident(a)?.stature(world.familyTime) ?? 1.0)*1.72 : (a.species==1 ? 0.65:0.50)
            let r:Float=a.species==0 ? 0.42:0.36
            if let hit=hitCapsule(o,d,base,h,r) {
                let score=hit.err+hit.t*0.0025
                if bestPerson==nil || score<bestPerson!.score {bestPerson=(j,score)}
            }
        }
        var bestWild:(animal:Critter,score:Float)?
        if bestPerson==nil {
            let nowT=world.seconds+(renderer.fraction-1)*0.1
            for a in world.ecology.animals where a.canObserve {
                let c=a.focus(nowT,in:world)
                let q=c-o
                let t=dot(q,d)
                if t<=0 {continue}
                let r:Float=a.species == .heron || a.species == .fox ? 0.52:0.38
                let tol=max(r,t*0.018)
                let dist=length(q-d*t)
                if dist<tol {
                    let score=dist/tol+t*0.0025
                    if bestWild==nil || score<bestWild!.score {bestWild=(a,score)}
                }
            }
        }
        if let picked=bestPerson {
            let j=picked.index
            let a=world.people[j]
            let h=world.resident(a)?.stature(world.familyTime) ?? 0.39
            var target=renderer.camera
            target.center=pos(a.p)+up*h
            if target.radius>6.5 {target.radius=5.2}
            if let door=world.entranceView(a) {target=door}
            recordViewpointBeforeJump(to:target)
            detachCameraTracking(keepDetails:true)
            follow=j
            if event.clickCount>=2 {
                if showLife {closeDetails()}
                genealogy=nil
                familyToggle()
            } else {
                // Single click: follow smoothly while keeping the user's viewing angle.
                genealogy=nil
                if showLife {
                    if let id=a.identity {lifePanel.selectClicked(id)}
                    else {closeDetails()}
                }
                transitionCamera(to:target)
                refresh()
            }
        } else if let wild=bestWild {
            if showLife {closeDetails()}
            let target=renderer.wildlifeLens(wild.animal,world)
            recordViewpointBeforeJump(to:target)
            detachCameraTracking(keepDetails:true)
            genealogy=nil
            wildlifeID=wild.animal.id
            transitionCamera(to:target)
            refresh()
        } else {
            // Focus-restoring first click on an inactive window must not drop tracking.
            if !wasWindowKeyOnMouseDown {return}
            let surface=pick(event,allowBuildings:true)
            if let groundP=surface,
               let farmIdx=world.lots.indices.first(where:{world.lots[$0].use == .farm && world.lots[$0].damage==0 && world.lots[$0].work==0 && lotHeight($0,groundP) != nil}) {
                var target=activeSurfaceCamera
                target.center=pos(world.site(farmIdx))+up*0.65
                target.radius=event.clickCount>=2 ? max(3.6,min(target.radius*0.55,6.2)):max(3.6,min(target.radius,9.5))
                target.pitch=max(0.28,target.pitch)
                recordViewpointBeforeJump(to:target)
                detachCameraTracking(keepDetails:true)
                genealogy=nil
                inspectedLot=farmIdx
                transitionCamera(to:target)
                refresh()
                return
            }
            if let surface,let j=world.housingSites.first(where:{lotHeight($0,surface) != nil}) {
                observeHome(j)
                return
            }
            if event.clickCount>=2,let groundP=pick(event,allowBuildings:false) {
                var target=renderer.camera
                target.center=pos(groundP)+up*1.0
                target.radius=max(4.0,min(target.radius*0.55,18.0))
                target.pitch=max(0.22,target.pitch)
                recordViewpointBeforeJump(to:target)
                detachCameraTracking(keepDetails:true)
                genealogy=nil
                transitionCamera(to:target)
                refresh()
                return
            }
            detachCameraTracking(keepDetails:true)
            genealogy=nil
            refresh()
        }
    }
}
