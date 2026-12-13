import ScreenSaver
import MetalKit

@objc(SatoyamaSaver)
final class SatoyamaSaver:ScreenSaverView,MTKViewDelegate {
    private var view:MTKView?
    private var renderer:Renderer?
    private var state:World?
    private var previous:World?
    private var last=0.0,clock=0.0,carry=0.0
    private let gate=DispatchSemaphore(value:2)
    private var lastGPU:MTLCommandBuffer?
    private var samples=[Double]()
    private var overviewCamera=overview
    override init?(frame:NSRect,isPreview:Bool){
        super.init(frame:frame,isPreview:isPreview)
        animationTimeInterval=1/(isPreview ? 10.0:20.0)
    }
    required init?(coder:NSCoder){super.init(coder:coder)}
    override func startAnimation(){
        guard view==nil,let device=MTLCreateSystemDefaultDevice(),let r=try? Renderer(device) else {return}
        super.startAnimation()
        let surface=MTKView(frame:bounds,device:device)
        surface.delegate=self
        surface.isPaused=true;surface.enableSetNeedsDisplay=false;surface.autoResizeDrawable=false
        surface.autoresizingMask=[.width,.height]
        surface.colorPixelFormat = .bgra8Unorm
        addSubview(surface);view=surface;renderer=r
        var scene:World?
        let probe=ProcessInfo.processInfo.environment["SATO_SAVER_TEST"]
        let fixture=probe.flatMap{UUID(uuidString:$0)}
        if (probe==nil || fixture != nil),let data=Scenery.preferences(fixture)?.data(forKey:Scenery.key),data.count<65536 {
            scene=(try? PropertyListDecoder().decode(Scenery.self,from:data))?.scene()
        }
        let w=scene ?? World()
        if probe != nil {print("loaded",scene != nil,w.era,w.tick,w.people.count);fflush(stdout)}
        state=w;previous=w;last=0;clock=0;carry=0
        r.showScale=false;r.volcanicView=w.setting.volcano
        if w.setting.coastline {r.region(Region.japan(w.setting.terrain==2),w.setting.seed)}
        overviewCamera=w.setting.volcano ? Camera(center:.zero,yaw:0.23,pitch:0.69,radius:3920):w.setting.coastline ? coastalView:overview
        r.camera=overviewCamera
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
        samples=[];view?.delegate=nil;view?.releaseDrawables();view?.removeFromSuperview();view=nil;renderer=nil;state=nil;previous=nil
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
        guard let r=renderer,var w=state,gate.wait(timeout:.now()) == .success else {return}
        guard let drawable=view.currentDrawable else {gate.signal();return}
        let now=CACurrentMediaTime()
        let dt=last>0 ? min(0.16,now-last):0
        last=now;clock+=dt;carry+=dt*10
        while carry>=1 {previous=w;w.step();carry-=1}
        state=w
        let t=Float(clock),frame=w.interpolated(from:previous ?? w,Float(carry))
        r.fraction=Float(carry)
        let phase=t.truncatingRemainder(dividingBy:72)
        var destination=overviewCamera
        if !isPreview && phase>=18 && phase<54 {
            let subject=frame.people.first{$0.species==(phase<36 ? 0:1) && $0.trip==nil}
            if let p=subject {
                destination=Camera(center:pos(p.p)+up*(p.species==0 ? 1.1:0.5),yaw:p.p.x<0 ? 1.57:-1.57,pitch:0.46,radius:p.species==0 ? 6:4)
            }
        }
        destination.yaw+=sin(t*0.064)*0.33
        let k=Float(1-exp(-dt*0.6))
        r.camera.center+=(destination.center-r.camera.center)*k
        r.camera.yaw+=atan2(sin(destination.yaw-r.camera.yaw),cos(destination.yaw-r.camera.yaw))*k
        r.camera.pitch+=(destination.pitch-r.camera.pitch)*k
        r.camera.radius=exp(log(r.camera.radius)*(1-k)+log(destination.radius)*k)
        let saved=r.camera;r.camera=saved.unobstructed(w)
        let cmd=r.draw(frame,drawable.texture);r.camera=saved
        cmd.addCompletedHandler{[gate] _ in gate.signal()}
        if let old=lastGPU,old.status == .completed,samples.count<3600 {samples.append((old.gpuEndTime-old.gpuStartTime)*1000)}
        cmd.present(drawable);cmd.commit();lastGPU=cmd
    }
}
