import ScreenSaver
import MetalKit

// Diagnostics live only in the dedicated test host. A callback may arrive
// after stop, so it retains this separate trace, never the view or world.
private final class FrameTrace: @unchecked Sendable {
    private let lock=NSLock()
    private var rows=[String]()
    func add(_ label:String,_ frame:Int,_ timestamp:Double){
        lock.lock();defer{lock.unlock()}
        if rows.count<24000 {rows.append("\(label) \(frame) \(timestamp)")}
    }
    func dump(_ width:Int){
        lock.lock();defer{lock.unlock()}
        guard rows.count>30 else {return}
        print("trace",width)
        print(rows.joined(separator:"\n"))
        print("endtrace")
    }
}

@objc(SatoyamaSaver)
final class SatoyamaSaver:ScreenSaverView,MTKViewDelegate {
    private var trace:FrameTrace?,frameID=0
    private var view:MTKView?
    private var renderer:Renderer?
    private var state:World?
    private var last=0.0,clock=0.0
    private let gate=DispatchSemaphore(value:2)
    private var lastGPU:MTLCommandBuffer?
    private var samples=[Double]()
    // Coordinates describe a shot, not an orbit about a locked screen centre.
    // Only the visual clock advances. A closed game's saved day and population
    // cannot diverge or produce new events here.
    private var motion:Scenery.Playback?
    private var source:Data?
    private var nextRead=0.0, changedAt=0.0
    private var lastShot = -1
    private var cameraStart=overview
    private var fallback:CAGradientLayer?
    private let probe=ProcessInfo.processInfo.environment["SATO_SAVER_TEST"]
    private var slow=false
    private func updateSource(_ r:Renderer){
        nextRead=clock+0.55
        let fixture=probe.flatMap{UUID(uuidString:$0)}
        let prefs=(probe==nil || fixture != nil) ? Scenery.preferences(fixture):nil
        _=prefs?.synchronize()
        let data=prefs?.data(forKey:Scenery.key)
        guard state==nil || data != source else {return}
        let picture=data.flatMap{$0.count<524288 ? try? PropertyListDecoder().decode(Scenery.self,from:$0):nil}
        let scene=picture?.scene()
        let w=scene ?? World()
        let switched=state?.setting.seed != w.setting.seed || state?.setting.volcano != w.setting.volcano ||
            state?.setting.coastline != w.setting.coastline || terrain != picture?.heights
        if switched {
            terrain=picture?.heights
            r.region(scene==nil ? nil:picture?.region,w.setting.seed)
            r.volcanicView=w.setting.volcano
        }
        let discontinuity=switched || scene==nil || state?.era != w.era || abs((state?.tick ?? 0)-w.tick)>40
        if state != nil && discontinuity {r.captureTransition=true;changedAt=clock;cameraStart=shot(max(0,lastShot),w)}
        motion=picture.map{Scenery.Playback($0)}
        state=w;source=data;loadedAt=clock
        if probe != nil {print("loaded",scene != nil,w.era,w.tick,w.people.count,"wild",w.ecology.animals.count,"gifts",w.gifts.count,"damage",w.lots.filter{$0.damage>0}.count,"at",clock,"bytes",data?.count ?? 0);fflush(stdout)}
    }
    private var terrain:Data?,loadedAt=0.0
    private var subject:Int?,serial:UInt64?,lastCheck=0.0
    private func focus(_ w:World,_ j:Int)->V {
        let a=w.people[j]
        return pos(a.p)+up*(a.species==0 ? (w.resident(a)?.stature(w.tick) ?? 1):a.species==2 ? 0.20:0.31)
    }
    // Test centre and projected silhouette edges against neighbouring body
    // capsules. Prefer a side view. Passing through the edge of the frame
    // is allowed, standing between the lens and the subject isn't.
    private func coverage(_ c:Camera,_ w:World,_ j:Int)->Int {
        let origin=c.eye,aim=focus(w,j),side=V(cos(c.yaw),0,-sin(c.yaw))
        var blocked=0
        for dx:Float in [0,-0.20,0.20] {
            let ray=aim+side*dx-origin
            for k in w.people.indices where k != j {
                let a=w.people[k],base=pos(a.p)
                let u=dot(base+up*(a.species==0 ? 0.88:0.21)-origin,ray)/max(0.001,length_squared(ray))
                if u<0 || u>1.035 {continue}
                let q=origin+ray*u-base
                let r:Float=a.species==0 ? 0.36:0.32
                if length(P(q.x,q.z))<r && q.y > -0.05 && q.y<(a.species==0 ? 1.93:0.64) {
                    blocked+=1;break
                }
            }
        }
        return 3-blocked
    }
    private func clearView(_ w:World,_ j:Int,_ angle:Float)->Camera? {
        let a=w.people[j],target=focus(w,j)
        let radius:Float=a.species==0 ? 4.4:a.species==1 ? 2.55:1.86
        for pitch:Float in [0.34,0.60,0.84] {
            for n in 0..<10 {
                let yaw=a.heading+angle+Float(n)*2.40
                let c=Camera(center:target,yaw:yaw,pitch:pitch,radius:radius)
                guard coverage(c,w,j)==3 else {continue}
                var safe=true
                for u:Float in [0,-1,1] {
                    var sample=c
                    sample.yaw+=u*0.08
                    sample.center+=V(cos(yaw),0,-sin(yaw))*(u*radius*0.10)
                    let tested=sample.unobstructed(w)
                    if distance(tested.eye,sample.eye)>0.1 || coverage(sample,w,j)<2 {safe=false;break}
                }
                if safe {return c}
            }
        }
        return nil
    }
    private func shot(_ index:Int,_ w:World)->Camera {
        subject=nil;serial=nil;lastCheck=clock
        let pass=index/9
        let side:Float=pass%2==0 ? 1:-1
        let angle=Float(pass)*1.618
        let river=Camera(center:V(0,0.65,-4*side),yaw:side>0 ? 0:Float.pi,pitch:0.38,radius:11)
        func animal(_ species:Int)->Camera {
            let group=w.people.indices.filter{j in
                let a=w.people[j]
                return a.species==species && abs(a.p.x)<30 && abs(a.p.y)<30
            }
            for k in group.indices {
                let j=group[(k+pass)%group.count]
                if let c=clearView(w,j,1.18*side+0.45*sin(angle)) {
                    subject=j
                    if let keys=motion?.keys,j<keys.count {serial=keys[j]}
                    return c
                }
            }
            return river
        }
        switch index%9 {
        case 0:return Camera(center:V(-3*side,3,1),yaw:-0.58+angle,pitch:0.81,radius:w.era>=3 ? 61:48)
        case 1:return river
        case 2:return animal(0)
        case 3:
            if w.setting.volcano {return Camera(center:Cone.point(Cone.vent),yaw:0.34+angle,pitch:0.44,radius:980)}
            if w.setting.coastline {return Camera(center:V(0,0,-57),yaw:0.3*side,pitch:0.61,radius:47)}
            return Camera(center:V(8*side,1,5),yaw:-1.75*side,pitch:0.91,radius:w.era>=3 ? 56:22)
        case 4:return animal(2)
        case 5:
            let p=w.gifts.last?.p ?? w.effects.last?.p ?? P(0.1,1)
            return Camera(center:pos(p),yaw:0.25,pitch:0.68,radius:6.1).unobstructed(w)
        case 6:return Camera(center:V(2,1,8),yaw:1.15+angle,pitch:0.76,radius:w.era>=3 ? 54:34)
        case 8:return animal(1)
        default:
            if w.setting.volcano {return Camera(center:.zero,yaw:0.36+angle,pitch:0.82,radius:3060)}
            var c=w.setting.coastline ? coastalView:overview
            c.yaw+=angle;c.radius*=1.10
            return c
        }
    }
    private func tour(_ r:Renderer,_ w:World){
        let index=Int(clock/12)
        if index != lastShot {
            if lastShot>=0 {r.captureTransition=true;changedAt=clock}
            lastShot=index
            cameraStart=shot(index,w)
            if probe != nil {print("shot",index,"t",clock,"radius",cameraStart.radius);fflush(stdout)}
        }
        if let old=subject {
            let j=serial.flatMap{motion?.keys.firstIndex(of:$0)} ?? (serial==nil ? old:-1)
            if !w.people.indices.contains(j) {
                subject=nil;r.captureTransition=true;changedAt=clock
                cameraStart=shot(1,w)
            } else {
                let p=focus(w,j)
                cameraStart.center+=(p-cameraStart.center)*0.36
                if clock-lastCheck>0.38 {
                    lastCheck=clock
                    let checked=cameraStart.unobstructed(w)
                    if coverage(cameraStart,w,j)<2 || distance(checked.eye,cameraStart.eye)>0.18 {
                        if clock-changedAt>2.6 {
                            r.captureTransition=true;changedAt=clock
                            cameraStart=shot(1,w)
                        }
                    }
                }
            }
        }
        var c=cameraStart
        if index%9==7 {c.radius*=max(1,1.4*Float(bounds.height/bounds.width))}
        if subject != nil && bounds.height>bounds.width {c.radius*=1.14}
        let t=Float(clock),u=Float(clock-Double(index*12))/12-0.5
        let amount:Float=slow ? 0.26:1
        let side=V(cos(c.yaw),0,-sin(c.yaw))
        c.center+=side*(u*c.radius*0.19*amount)+up*(c.radius*0.036*sin(t*0.32)*amount)
        c.yaw+=u*amount*(c.radius<14 ? 0.16:0.42)
        c.radius*=1-0.12*u*amount
        r.camera=c
        let gain:Float=0.82-0.22*smooth(15,210,t)
        r.saver=F(gain,t,Float(smooth(0,slow ? 2.4:1.65,Float(clock-changedAt))),0)
    }
    private func gradient(){
        wantsLayer=true
        let g=CAGradientLayer()
        g.frame=bounds;g.autoresizingMask=[.layerWidthSizable,.layerHeightSizable]
        g.colors=[NSColor.black.cgColor,NSColor(calibratedRed:0.07,green:0.18,blue:0.17,alpha:1).cgColor,NSColor.black.cgColor]
        let drift=CABasicAnimation(keyPath:"locations")
        drift.fromValue=[-1,-0.3,1];drift.toValue=[0,1.3,2];drift.duration=12
        drift.autoreverses=true;drift.repeatCount = .infinity;g.add(drift,forKey:"drift")
        layer?.addSublayer(g);fallback=g
    }

    override init?(frame:NSRect,isPreview:Bool){
        super.init(frame:frame,isPreview:isPreview)
        animationTimeInterval=1/(isPreview ? 10.0:20.0)
    }
    required init?(coder:NSCoder){super.init(coder:coder)}
    override func startAnimation(){
        guard view==nil && fallback==nil else {return}
        super.startAnimation()
        guard let device=MTLCreateSystemDefaultDevice(),let r=try? Renderer(device) else {gradient();return}
        let surface=MTKView(frame:bounds,device:device)
        surface.delegate=self
        surface.isPaused=true;surface.enableSetNeedsDisplay=false;surface.autoResizeDrawable=false
        surface.autoresizingMask=[.width,.height]
        surface.colorPixelFormat = .bgra8Unorm
        addSubview(surface);view=surface;renderer=r
        trace=probe==nil ? nil:FrameTrace();frameID=0
        r.showScale=false
        last=0;clock=0;lastShot = -1;changedAt=0
        slow=NSWorkspace.shared.accessibilityDisplayShouldReduceMotion ||
            (probe != nil && ProcessInfo.processInfo.environment["SATO_TEST_SLOW"]=="1")
        if probe != nil {print("reduced",slow)}
        updateSource(r)
        animateOneFrame()
    }
    override func stopAnimation(){
        let endTick=state?.tick,endTime=clock
        super.stopAnimation()
        lastGPU?.waitUntilCompleted();lastGPU=nil
        if ProcessInfo.processInfo.environment["SATO_SAVER_TEST"] != nil {
            let a=samples.sorted()
            if !a.isEmpty {print("saver",isPreview,view?.drawableSize ?? .zero,"frames",a.count,"seconds",clock,"gpu median",a[a.count/2],"p99",a[(a.count-1)*99/100])}
        }
        trace?.dump(Int(view?.drawableSize.width ?? 0));trace=nil
        samples=[];view?.delegate=nil;view?.releaseDrawables();view?.removeFromSuperview();view=nil;renderer=nil;state=nil;source=nil;terrain=nil;motion=nil
        fallback?.removeFromSuperlayer();fallback=nil
        if ProcessInfo.processInfo.environment["SATO_SAVER_TEST"] != nil {
            for _ in 0..<30 {animateOneFrame()}
            precondition(clock==endTime && lastGPU==nil && state==nil && renderer==nil)
            print("stopped",endTick ?? -1)
        }
    }
    override func animateOneFrame(){
        guard let view,bounds.width>2,bounds.height>2 else {return}
        let scale=min(window?.backingScaleFactor ?? 1,(isPreview ? 640:1920)/bounds.width,(isPreview ? 360:1080)/bounds.height)
        let size=CGSize(width:floor(bounds.width*scale),height:floor(bounds.height*scale))
        if view.drawableSize != size {view.drawableSize=size}
        view.draw()
    }
    func mtkView(_ view:MTKView,drawableSizeWillChange size:CGSize){}
    func draw(in view:MTKView){
        guard let r=renderer,gate.wait(timeout:.now()) == .success else {return}
        guard let drawable=view.currentDrawable else {gate.signal();return}
        let now=CACurrentMediaTime()
        if last==0 {last=now}
        clock=now-last
        if clock>=nextRead {updateSource(r)}
        guard var w=state else {gate.signal();return}
        motion?.apply(&w,ProcessInfo.processInfo.systemUptime)
        if probe != nil && frameID%10==0,let a=w.people.first {
            print("position",ProcessInfo.processInfo.systemUptime,w.tick,a.p.x,a.p.y,a.gait,a.pace)
        }
        tour(r,w)
        r.fraction=1+Float(clock-loadedAt)*10
        let id=frameID
        frameID+=1
        trace?.add("draw",id,now)
        let cmd=r.draw(w,drawable.texture)
        if let trace {
            cmd.addCompletedHandler{buffer in
                trace.add("gpu",id,buffer.gpuEndTime)
                trace.add("completed",id,CACurrentMediaTime())
            }
            drawable.addPresentedHandler{frame in trace.add("presented",id,frame.presentedTime)}
        }
        cmd.addCompletedHandler{[gate] _ in gate.signal()}
        if let old=lastGPU,old.status == .completed,trace != nil,samples.count<6000 {samples.append((old.gpuEndTime-old.gpuStartTime)*1000)}
        cmd.present(drawable);cmd.commit();lastGPU=cmd
    }
}
