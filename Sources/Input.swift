import MetalKit
import simd
final class Overlay:NSView {
    override func hitTest(_ point:NSPoint)->NSView? {
        let v=super.hitTest(point)
        guard bounds.contains(point) else {return nil}
        if v is NSButton || v is NSSlider || v is FamilyChart {return v}
        return subviews.contains(where:{!$0.isHidden && $0.frame.contains(point)}) ? self:nil
    }
    override func mouseDown(with event:NSEvent) {}
    override func mouseUp(with event:NSEvent) {}
    override func mouseDragged(with event:NSEvent) {}
    override func rightMouseDown(with event:NSEvent) {}
    override func rightMouseDragged(with event:NSEvent) {}
    override func scrollWheel(with event:NSEvent) {
    }
}
extension Game {
    private var closestLens:Float {
        if let closestSite {return closestSite}
        guard let id=wildlifeID else {return 0.24}
        return world.ecology.animals.first{$0.id==id}?.closestLens ?? 0.24
    }
    private func zoomGarden(_ factor:Float) {
        let limit:Float=world.setting.volcano ? 6800:230
        renderer.camera.radius=max(closestLens,min(limit,renderer.camera.radius*factor))
        if let floor=sitePitchFloor {renderer.camera.pitch=max(floor,renderer.camera.pitch)}
    }
    override func keyDown(with event:NSEvent){
        if event.modifierFlags.contains([.command,.shift]),event.charactersIgnoringModifiers?.lowercased()=="p" {command(35);return}
        // An unhandled shortcut such as ⌘C must never fall through to C and
        // start a model download, or to the other single-key game commands.
        if !event.modifierFlags.intersection([.command,.control,.option]).isEmpty {return}
        if event.keyCode==53 {back();return}
        let key=event.charactersIgnoringModifiers?.lowercased() ?? ""
        if creation != nil {planetKey(key);return}
        if let n=Int(key), n<=5 { command(n);return }
        switch key {
        case "c":toggleTalk()
        case "a":command(26)
        case "q":if guide {guidePage+=1;renderer.compareLineage=nil;refresh()}
        case "x":if guide,let b=selectedBranch(world),b.kind != .fish {
            renderer.compareLineage=renderer.compareLineage==nil ? b.id:nil
        }
        case "y":command(22)
        case "d":
            if showTalk {command(47);return}
            if guide,let b=selectedBranch(world),let a=world.ecology.animals.first(where:{$0.branch==b.id && $0.canObserve}) {
                renderer.compareLineage=nil
                watchFerry=false;watchBird=false;follow=nil;wildlifeID=a.id
                renderer.camera=renderer.wildlifeLens(a,world)
            }
        case "k":command(23)
        case "\r":if guide {registerName()} else {familyMenu()}
        case "o":command(43)
        case "l":command(event.modifierFlags.contains(.shift) ? 52:42)
        case "w":renderer.showWater.toggle()
        case "u":command(17)
        case "i":command(18)
        case "\t","\u{19}":
            if renderer.underground.mode != 0 {renderer.underground.branch.toggle()}
            else {nextSparrow(reverse:event.modifierFlags.contains(.shift))}
        case "n":presentAtlas()
        case "b":command(19)
        case "v":command(20)
        case " ":command(6)
        case "f":command(7)
        case "t":command(8)
        case "g":command(9)
        case "r":command(10)
        case "j":command(11)
        case "m":command(13)
        case "s":command(14)
        case "h":command(15)
        case "p":stats.toggle()
        case "[":chooseSpeed(max(0,speed-1))
        case "]":chooseSpeed(min(Self.watchRates.count-1,speed+1))
        default: super.keyDown(with:event)
        }
    }
    override func scrollWheel(with event:NSEvent) {
        if renderer.underground.mode==1 {renderer.underground.depth=max(0,min(47,renderer.underground.depth-Float(event.scrollingDeltaY)*0.18));return}
        if renderer.underground.mode==2 {renderer.underground.progress=sat(renderer.underground.progress+Float(event.scrollingDeltaY)*0.004);return}
        if var g=creation {g.zoom=max(0.72,min(7200,g.zoom*exp(event.scrollingDeltaY*0.034)));creation=g;renderer.globe=g;return}
        zoomGarden(exp(-Float(event.scrollingDeltaY)*(event.hasPreciseScrollingDeltas ? 0.008:0.085)))
    }
    override func magnify(with event:NSEvent){ if var g=creation {g.zoom=max(0.72,min(7200,g.zoom*exp(event.magnification)));creation=g;renderer.globe=g;return}; zoomGarden(exp(-Float(event.magnification))) }
    override func mouseDown(with event:NSEvent) { dragged=false;cursor=event.locationInWindow }
    override func mouseDragged(with event:NSEvent){
        if event.modifierFlags.contains(.shift) { rightMouseDragged(with:event);return }
        let d=event.locationInWindow
        if hypot(d.x-cursor.x,d.y-cursor.y)>3 { dragged=true }
        if renderer.underground.mode==1 {renderer.underground.cut=max(-30,min(33,renderer.underground.cut+Float(event.deltaX)*0.09));return}
        if renderer.underground.mode==2 {renderer.underground.yaw-=Float(event.deltaX)*0.006;renderer.underground.pitch+=Float(event.deltaY)*0.006;return}
        if var g=creation {
            let f=128/bounds.height/g.zoom
            g.center(g.lat+event.deltaY*f,g.lon-event.deltaX*f/max(0.06,cos(g.lat*Double.pi/180)))
            creation=g;renderer.globe=g;return
        }
        if follow != nil,renderer.portraitLens.isAutomatic {
            if let pose=renderer.portraitView {
                renderer.camera.yaw=pose.yaw
                renderer.camera.pitch=pose.pitch
                renderer.camera.radius=pose.radius
            }
            renderer.portraitLens.manual()
        }
        renderer.camera.yaw-=Float(event.deltaX)*0.006
        let fish=wildlifeID.map{id in world.ecology.animals.contains{$0.id==id && $0.species == .fish}} ?? false
        let clearance=min(0.214,0.091/max(0.001,renderer.camera.radius))
        let low:Float=sitePitchFloor ?? (fish ? -clearance:portraitMode && renderer.camera.radius<1.24 ? -0.58:0.06)
        renderer.camera.pitch=max(low,min(1.51,renderer.camera.pitch+Float(event.deltaY)*0.006))
    }
    override func rightMouseDragged(with event:NSEvent){
        dragged=true;releaseFollow();watchFerry=false
        let cam=renderer.camera
        let dx=Float(event.deltaX),dz=Float(event.deltaY)
        let change=(cross(up,dir(cam.yaw))*dx+dir(cam.yaw)*dz)*cam.radius/Float(bounds.height)
        if world.setting.volcano {
            let q=cam.center-change
            let p=simd_clamp(P(q.x,q.z),P(repeating:-1496),P(repeating:1496))
            renderer.camera.center=Cone.point(p)+up*1.3
        } else {
            let edge:Float=world.setting.coastline ? -83:-32
            renderer.camera.center=simd_clamp(cam.center-change,V(-32,-4,edge),V(32,32,32))
        }
    }
    func ray(_ e:NSEvent)->(V,V) {
        let p=convert(e.locationInWindow,from:nil)
        let ndc=P(Float(2*p.x/bounds.width-1),Float(2*p.y/bounds.height-1))
        if renderer.lastMagnification>1 {return renderer.portraitRay(ndc)}
        let q=renderer.matrix.inverse*F(ndc.x,ndc.y,1,1)
        let origin=lastView?.eye ?? renderer.camera.eye
        return (origin,normalize(V(q.x,q.y,q.z)/q.w-origin))
    }
    func pick(_ e:NSEvent)->P? {
        let (origin,d)=ray(e)
        var depth:Float=0.1
        while depth<200 {
            let q=origin+d*depth, p=P(q.x,q.z)
            if max(abs(p.x),abs(p.y))<(tool==4 ? 30:31) {
                if q.y<=floorY(p) {return p}
                if tool>=3 {
                    for j in world.lots.indices {
                        let c=world.site(j), a=abs(p-c)
                        if a.x>3.37 || a.y>3.08 { continue }
                        let lot=world.lots[j]
                        var h:Float=0.8
                        switch lot.use {
                        case .home,.shop:h=5.2-a.y*0.55
                        case .mill:h=6.3
                        case .flat:h=9.2
                        case .tower:
                            var rng=RNG(seed:UInt64(j+112))
                            h=Float(Int(rng.r(5,j<12 ? 8:13)))*2.85+0.56
                        case .farm:h=1.1
                        case .vacant:h=lot.work>0 ? 3.5:0.56
                        }
                        if q.y<=h {return p}
                    }
                }
            }
            depth+=0.14
        }
        return nil
    }
    override func mouseMoved(with event:NSEvent){
        if tool>=3,let p=pick(event) { renderer.preview=F(pos(p),tool==3 ? 1.3:5.2) }
        else { renderer.preview = .zero }
    }
    override func mouseUp(with event:NSEvent) {
        if var g=creation {
            if !dragged {
                let p=convert(event.locationInWindow,from:nil)
                if let coord=g.coordinate((p.x-bounds.midX)*2.44/bounds.height,(p.y-bounds.midY)*2.44/bounds.height) {g.center(coord.0,coord.1);creation=g}
            }
            updateAtlas();return
        }
        if dragged || renderer.underground.mode != 0 { return }
        if showTalk && conversationPanel.frame.contains(convert(event.locationInWindow,from:nil)) {return}
        if tool>0 && replay==nil {
            guard let p=pick(event) else {say("集落の中を選んでください");return}
            if archive.inject(tool,p)==nil {say("器を置ける平らな場所を選んでください")}
            if tool>=3 { tool=0;renderer.preview = .zero }
            refresh()
        } else {
            let (o,d)=ray(event)
            var nearest:Float=999
            follow=nil
            for (j,a) in world.people.enumerated() {
                let q=pos(a.p)+up*(a.species==0 ? 0.99:0.34)-o
                let t=dot(q,d)
                if t>0 && length(q-d*t)<max(0.49,t*0.014) && t<nearest { nearest=t;follow=j }
            }
            genealogy=nil;wildlifeID=nil;watchFerry=false;watchBird=false
            if follow != nil {renderer.camera.radius=min(5,renderer.camera.radius);familyToggle()}
        }
    }
}
