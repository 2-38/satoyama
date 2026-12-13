import MetalKit
import simd
final class Overlay:NSView {
    override func hitTest(_ point:NSPoint)->NSView? {
        let v=super.hitTest(point)
        return v is NSControl && !(v is NSTextField) ? v:nil
    }
}
extension Game {
    override func keyDown(with event:NSEvent){
        if event.keyCode==53 { tool=0;follow=nil;renderer.preview = .zero;refresh();return }
        let key=event.charactersIgnoringModifiers?.lowercased() ?? ""
        if let n=Int(key), n<=5 { command(n);return }
        switch key {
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
        case "[":speed=max(0,speed-1)
        case "]":speed=min(rates.count-1,speed+1)
        default: super.keyDown(with:event)
        }
    }
    override func scrollWheel(with event:NSEvent) {
        renderer.camera.radius=max(1.45,min(155,renderer.camera.radius*exp(-Float(event.scrollingDeltaY)*(event.hasPreciseScrollingDeltas ? 0.008:0.085))))
    }
    override func magnify(with event:NSEvent){ renderer.camera.radius=max(1.45,min(155,renderer.camera.radius*exp(-Float(event.magnification)))) }
    override func mouseDown(with event:NSEvent) { dragged=false;cursor=event.locationInWindow }
    override func mouseDragged(with event:NSEvent){
        if event.modifierFlags.contains(.shift) { rightMouseDragged(with:event);return }
        let d=event.locationInWindow
        if hypot(d.x-cursor.x,d.y-cursor.y)>3 { dragged=true }
        renderer.camera.yaw-=Float(event.deltaX)*0.006
        renderer.camera.pitch=max(0.06,min(1.51,renderer.camera.pitch+Float(event.deltaY)*0.006))
    }
    override func rightMouseDragged(with event:NSEvent){
        dragged=true;follow=nil
        let cam=renderer.camera
        let dx=Float(event.deltaX),dz=Float(event.deltaY)
        let change=(cross(up,dir(cam.yaw))*dx+dir(cam.yaw)*dz)*cam.radius/Float(bounds.height)
        renderer.camera.center=simd_clamp(cam.center-change,V(-32,-4,-32),V(32,32,32))
    }
    func ray(_ e:NSEvent)->(V,V) {
        let p=convert(e.locationInWindow,from:nil)
        let q=renderer.matrix.inverse*F(Float(2*p.x/bounds.width-1),Float(2*p.y/bounds.height-1),1,1)
        let origin=renderer.camera.eye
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
                        let c=lotCenter(j), a=abs(p-c)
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
        if dragged { return }
        if tool>0 && replay==nil {
            guard let p=pick(event) else {say("集落の中を選んでください");return}
            archive.inject(tool,p)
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
            if follow != nil { renderer.camera.radius=min(5,renderer.camera.radius) }
        }
    }
}
