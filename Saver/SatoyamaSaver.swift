import ScreenSaver
import MetalKit

// Use the backing pixels of this view, including a scaled display's
// compositor surface. A portrait display gets the same budget as landscape.
// Never magnify a smaller preview, even if its host is on a Retina screen.
enum SceneryResolution {
    static func drawable(_ pixels:CGSize)->CGSize? {
        let w=pixels.width,h=pixels.height
        guard w.isFinite,h.isFinite,min(w,h)>=2 else {return nil}
        let scale=min(1,5120/max(w,h),2880/min(w,h))
        return CGSize(width:max(2,(w*scale).rounded()),height:max(2,(h*scale).rounded()))
    }
}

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

#if !OFFSCREEN_TOUR
typealias SaverSurface = ScreenSaverView
extension SatoyamaSaver:MTKViewDelegate {}
#endif

#if SAVER
@objc(SatoyamaSaver)
#endif
final class SatoyamaSaver:SaverSurface {
    private var trace:FrameTrace?,frameID=0
    private var view:MTKView?
    private var renderer:Renderer?
    private var state:World?
    private var last=0.0,clock=0.0,lastDrawClock=0.0
    private let gate=DispatchSemaphore(value:2)
    private var lastGPU:MTLCommandBuffer?
    private var samples=[Double]()
    // Coordinates describe a shot, not an orbit about a locked screen centre.
    // Only the visual clock advances. A closed game's saved day and population
    // cannot diverge or produce new events here.
    private var motion:Scenery.Playback?
    private var still:Scenery?
    private var source:Data?
    private var nextRead=0.0, changedAt=0.0
    private var lastShot = -1
    private var cameraStart=overview
    private var isWideShot=false
    private var isCustomViewpoint=false
    private var isEaveCustomViewpoint=false
    private var activeCustomOrder:Int?
    private var customShotUsedFallback=false
    #if OFFSCREEN_TOUR
    var currentShotSummary:(custom:Bool,order:Int?,fallback:Bool) {
        (isCustomViewpoint,activeCustomOrder,customShotUsedFallback)
    }
    var activeTrackingTarget:(species:Int,index:Int,torso:V,head:V)? {
        guard let w=state else {return nil}
        if let old=subject {
            let j=serial.flatMap{motion?.keys.firstIndex(of:$0)} ?? (serial==nil ? old:-1)
            if w.people.indices.contains(j) {
                return (w.people[j].species,j,focus(w,j),facePoint(w,j))
            }
        }
        if let wild,let a=w.ecology.animals.first(where:{$0.id==wild}) {
            let p=a.focus(w.seconds,in:w)
            return (-1,wild,p,p+up*0.25)
        }
        return nil
    }
    func stepCameraOnly(_ r:Renderer,seconds:Double)->Camera {
        guard let w=state else {return overview}
        clock=seconds;lastDrawClock=seconds
        r.picture=still
        r.fraction=1+Float(clock-loadedAt)*10
        tour(r,w)
        return r.camera
    }
    #endif
    private struct Obstacle {
        let center,half:V
        var margin:Float=0
    }
    private struct BuildingVolume {
        let origin,right,forward:V
        let minL,maxL:V
        let radiusXZ:Float
        init(origin:V,angle:Float,minL:V,maxL:V) {
            self.origin=origin
            let f=dir(angle)
            self.forward=f
            self.right=cross(up,f)
            self.minL=minL
            self.maxL=maxL
            self.radiusXZ=hypot(max(abs(minL.x),abs(maxL.x)),max(abs(minL.z),abs(maxL.z)))
        }
        @inline(__always)
        func toLocal(_ p:V)->V {
            let d=p-origin
            return V(dot(right,d),d.y,dot(forward,d))
        }
        @inline(__always)
        func containsPoint(_ p:V,marginXZ:Float=0,marginY:Float=0)->Bool {
            if abs(p.x-origin.x)>radiusXZ+marginXZ || abs(p.z-origin.z)>radiusXZ+marginXZ {return false}
            let q=toLocal(p)
            return q.x>=minL.x-marginXZ && q.x<=maxL.x+marginXZ &&
                   q.y>=minL.y-marginY && q.y<=maxL.y+marginY &&
                   q.z>=minL.z-marginXZ && q.z<=maxL.z+marginXZ
        }
        @inline(__always)
        func blocksSegment(_ a:V,_ b:V,pad:Float=0.02,nearPad:Float=0.08,nearCutoff:Float=0.94)->Bool {
            let midX=(a.x+b.x)*0.5,midZ=(a.z+b.z)*0.5
            let reach=hypot(b.x-a.x,b.z-a.z)*0.5+radiusXZ+max(pad,nearPad)
            if abs(midX-origin.x)>reach || abs(midZ-origin.z)>reach {return false}
            let la=toLocal(a),lb=toLocal(b),d=lb-la
            func hits(_ lo:V,_ hi:V,_ maxT:Float)->Bool {
                var t0:Float=0,t1=maxT
                for axis in 0..<3 {
                    let o=la[axis],v=d[axis],mn=lo[axis],mx=hi[axis]
                    if abs(v)<1e-6 {
                        if o<mn || o>mx {return false}
                    } else {
                        let inv=1/v
                        let p0=(mn-o)*inv,p1=(mx-o)*inv
                        t0=max(t0,min(p0,p1));t1=min(t1,max(p0,p1))
                        if t0>t1 {return false}
                    }
                }
                return true
            }
            if hits(minL-V(repeating:pad),maxL+V(repeating:pad),1) {return true}
            if nearPad>pad && hits(minL-V(repeating:nearPad),maxL+V(repeating:nearPad),nearCutoff) {return true}
            return false
        }
    }
    private var lanes=[Obstacle]()
    private var foreground=[Obstacle]()
    private var buildings=[BuildingVolume]()
    private var fallback:CAGradientLayer?
    #if OFFSCREEN_TOUR
    private let probe:String?=nil
    #elseif SAVER
    private let probe=ProcessInfo.processInfo.environment["SATO_SAVER_TEST"]
    #else
    private let probe:String?=nil
    var previewRecord:(()->(data:Data?,reduced:Bool))?
    var previewScene:((Bool)->Void)?
    var previewSample:(tick:Int?,shot:Int,frames:Int,paused:Bool,reduced:Bool) {
        (still==nil ? nil:state?.tick,lastShot,frameID,!isAnimating,slow)
    }
    #endif
    private var slow=false
    private let testSignal=ProcessInfo.processInfo.environment["SATO_TEST_SIGNAL"]=="1"
    #if OFFSCREEN_TOUR
    func load(_ data:Data,reduced:Bool,renderer:Renderer)->Bool {
        slow=reduced
        apply(data,renderer)
        return still != nil
    }
    #else
    private func updateSource(_ r:Renderer){
        nextRead=clock+0.55
        #if SAVER
        let fixture=probe.flatMap{UUID(uuidString:$0)}
        let record=(probe==nil || fixture != nil) ? Scenery.readShared(fixture):(data:nil,reduced:false)
        #else
        let record=previewRecord?() ?? (data:nil,reduced:false)
        #endif
        let data=record.data
        slow=record.reduced || NSWorkspace.shared.accessibilityDisplayShouldReduceMotion ||
            (probe != nil && ProcessInfo.processInfo.environment["SATO_TEST_SLOW"]=="1")
        apply(data,r)
    }
    #endif
    private func apply(_ data:Data?,_ r:Renderer){
        guard state==nil || data != source else {return}
        let candidate=data.flatMap{$0.count<524288 ? try? PropertyListDecoder().decode(Scenery.self,from:$0):nil}
        let scene=candidate?.scene()
        let picture=scene==nil ? nil:candidate
        #if !SAVER
        if state==nil || (picture==nil) != (still==nil) {previewScene?(picture != nil)}
        #endif
        let w=scene ?? World()
        r.showLandscape=w.season != nil && !w.setting.volcano
        let switched=state?.setting.seed != w.setting.seed || state?.isWilderness != w.isWilderness || state?.setting.volcano != w.setting.volcano ||
            state?.setting.coastline != w.setting.coastline || terrain != picture?.heights ||
            r.picture?.extendedCoast != picture?.extendedCoast
        if switched {
            previousActor.removeAll();previousYaw.removeAll();lastWild.removeAll()
            terrain=picture?.heights
            r.region(scene==nil ? nil:picture?.region,w.setting.seed)
            r.volcanicView=w.setting.volcano
        }
        let oldViewpoints=still?.viewpoints ?? []
        let newViewpoints=picture?.viewpoints ?? []
        let viewpointsChanged=oldViewpoints != newViewpoints
        let discontinuity=switched || scene==nil || state?.era != w.era || abs((state?.tick ?? 0)-w.tick)>40 ||
            (viewpointsChanged && (isCustomViewpoint || newViewpoints.count != oldViewpoints.count))
        still=picture;r.picture=picture
        motion=picture.map{Scenery.Playback($0)}
        // A shot lasts 12 s, longer than a car's full round trip. Keep
        // the entire swept lane clear even when the saved game is paused.
        lanes.removeAll(keepingCapacity:true)
        foreground.removeAll(keepingCapacity:true)
        if w.era>=3 {
            let paving=Paving.Layout(w).map(Paving.Plan.init)
            for i in 0..<14 {
                let mid=Car.position(i,Car.leg*0.5)
                if w.era==4 && paving?.permitsCar(i) != false {
                    lanes.append(Obstacle(center:V(mid.x,1.36,mid.y),
                                          half:V(Car.leg*0.5+1.84,0.87,0.93),margin:0.14))
                }
                for (k,x) in Paving.lampPositions.enumerated() where paving?.lit(i,k) != false {
                    for side:Float in [-1,1] {
                        let center=V(mid.x<0 ? -x:x,2.43,mid.y+side*Walkway.lampOffset)
                        foreground.append(Obstacle(center:center,half:V(0.20,1.87,0.20),margin:0.15))
                    }
                }
            }
        }
        for j in w.lots.indices where w.lots[j].use == .farm && w.lots[j].damage==0 {
            foreground.append(Obstacle(center:pos(w.site(j))+up*0.69,half:V(3.31,0.75,3.21)))
        }
        buildings=buildBuildings(w)
        if state != nil && discontinuity {r.captureTransition=true;r.resetWeatherBlend();changedAt=clock;lastDrawClock=0;cameraStart=shot(max(0,lastShot),w,r)}
        else if state == nil {r.resetWeatherBlend();lastDrawClock=0}
        state=w;source=data;loadedAt=clock
        if probe != nil {print("loaded",scene != nil,w.era,w.tick,w.people.count,"wild",w.ecology.animals.count,"gifts",w.gifts.count,"damage",w.lots.filter{$0.damage>0}.count,"at",clock,"bytes",data?.count ?? 0,"views",picture?.viewpoints?.count ?? 0);fflush(stdout)}
    }
    private var terrain:Data?,loadedAt=0.0
    private var subject:Int?,subjectSpecies:Int?,serial:UInt64?,lastCheck=0.0
    private var bird:Int?,wild:Int?
    private var previousActor=[Int:UInt64]()
    private var previousYaw=[Int:Float]()
    private var isRiver=false
    private let testTour=ProcessInfo.processInfo.environment["SATO_TEST_TOUR"]=="1"
    private func buildBuildings(_ w:World)->[BuildingVolume] {
        var result=[BuildingVolume]()
        result.reserveCapacity(w.lots.count*2)
        for j in w.lots.indices {
            let lot=w.lots[j],p=w.site(j)
            let origin=V(p.x,0.56,p.y)
            let turn:Float=p.y>0 ? .pi:0
            if lot.damage>0 {
                result.append(BuildingVolume(origin:origin,angle:turn,minL:V(-3.55,-0.15,-2.95),maxL:V(3.55,1.35,2.95)))
                continue
            }
            let target=lot.work>0 ? lot.plan:lot.use
            if target == .vacant || target == .farm {continue}
            if still?.windowLight != nil && w.builtDoor(j) && target == .home {
                let door=w.threshold(at:j)
                let half=door.halfWidth+0.09
                let rise=door.height-0.56
                result.append(BuildingVolume(origin:door.sill,angle:door.angle,
                    minL:V(-half,-rise,0),maxL:V(half,0.025,door.platform)))
                result.append(BuildingVolume(origin:door.sill,angle:door.angle,
                    minL:V(-half,-rise,door.platform),maxL:V(half,-0.44*rise,door.lowerStep)))
            }
            if w.season != nil {
                if let house=HomeEnvelope(w,j) {
                    result.append(BuildingVolume(origin:origin,angle:turn,
                        minL:V(-house.halfX,-0.15,-house.halfZ),
                        maxL:V(house.halfX,house.localTop,house.halfZ)))
                    continue
                }
                var rng=w.landRandom(216+j)
                let first=w.season?.camp==j
                // Replay the cottage's original draws before calculating yaw.
                var style=target == .home ? lot.resolvedHomeStyle(first:first,rng:&rng):nil
                if lot.renewal != nil {style=w.visibleHomeStyle(at:j)}
                let cottage=style == .thatch
                if cottage || lot.work>0 {
                    let progress=w.constructed(lot,j)
                    let yaw=cottage ? rng.r(-0.121,0.121):0
                    let angle=turn+yaw
                    if target == .home || target == .shop {
                        let x:Float=cottage ? rng.r(2.18,first ? 2.49:2.81):3
                        let z:Float=cottage ? rng.r(1.81,2.03):2.25
                        let plate:Float=cottage ? rng.r(2.29,2.59):2.83
                        let pitch:Float=cottage ? rng.r(1.89,2.48):1.84
                        let height=plate+pitch
                        let halfWidth=x+(cottage ? 0.47:0.62)
                        let halfDepth:Float=cottage ? 2.88:3.34
                        let edge=plate-0.075
                        if progress<0.13 {
                            result.append(BuildingVolume(origin:origin,angle:angle,
                                minL:V(-(x+0.25),-0.15,-(z+1.05)),
                                maxL:V(x+0.95,1.05,z+0.35)))
                        } else {
                            let sideX=progress>=1 ? (x+0.48):(x+0.30)
                            let backZ=progress<1 ? -(z+1.05):-(z+0.22)
                            let frontZ=progress>=1 ? (z+0.90):max(z+0.95,3.0)
                            result.append(BuildingVolume(origin:origin,angle:angle,
                                minL:V(-sideX,-0.15,backZ),
                                maxL:V(sideX,plate+0.15,frontZ)))
                            if lot.renewal != nil {
                                result.append(BuildingVolume(origin:origin,angle:angle,
                                    minL:V(-2.20,-0.15,-3.03),maxL:V(2.20,2.60,0)))
                            }
                            if progress>0.39 {
                                result.append(BuildingVolume(origin:origin,angle:angle,
                                    minL:V(-(halfWidth+0.20),edge-0.30,-(halfDepth+0.30)),
                                    maxL:V(halfWidth+0.20,height+0.75,halfDepth+0.30)))
                            }
                        }
                    } else {
                        let floors=target.floors(at:j)
                        let h=Float(floors)*2.85
                        result.append(BuildingVolume(origin:origin,angle:angle,
                            minL:V(-3.45,-0.15,-2.95),
                            maxL:V(3.45,h+2.6,3.48)))
                    }
                    continue
                }
            }
            if lot.work>0 {
                result.append(BuildingVolume(origin:origin,angle:turn,
                    minL:V(-3.35,-0.15,-2.85),maxL:V(3.35,3.25,2.85)))
            } else if target == .home || target == .shop {
                result.append(BuildingVolume(origin:origin,angle:turn,
                    minL:V(-3.60,-0.15,-3.12),maxL:V(3.60,2.98,3.32)))
                result.append(BuildingVolume(origin:origin,angle:turn,
                    minL:V(-3.82,2.56,-3.46),maxL:V(3.82,5.15,3.46)))
            } else {
                let floors=target.floors(at:j)
                let h=Float(floors)*2.85
                let fitStreet=still?.windowLight != nil && w.builtDoor(j)
                let entry=ApartmentEntry(p.y,fitStreet:fitStreet)
                for side:Float in [-1,1] {
                    let x=side*0.932,z=2.71+entry.post
                    result.append(BuildingVolume(origin:origin,angle:turn,
                        minL:V(x-0.068,-0.03,z-0.070),maxL:V(x+0.068,2.45,z+0.070)))
                    let planter=side*2.21
                    result.append(BuildingVolume(origin:origin,angle:turn,
                        minL:V(planter-0.69,-0.03,2.71),maxL:V(planter+0.69,0.74,2.71+entry.planterScale*0.68)))
                }
                result.append(BuildingVolume(origin:origin,angle:turn,
                    minL:V(-1.15,-0.03,2.71),maxL:V(1.15,0.145,2.71+entry.depth)))
                result.append(BuildingVolume(origin:origin,angle:turn,
                    minL:V(-1.06,2.40,2.71),maxL:V(1.06,2.59,3.52)))
                result.append(BuildingVolume(origin:origin,angle:turn,
                    minL:V(-3.60,-0.15,-3.16),maxL:V(3.60,2.88,3.16)))
                result.append(BuildingVolume(origin:origin,angle:turn,
                    minL:V(-3.68,2.72,-3.94),maxL:V(3.68,h+5.30,3.94)))
            }
        }
        return result
    }
    private func eyeInsideBuildings(_ eye:V)->Bool {
        for b in buildings where b.containsPoint(eye,marginXZ:0.32,marginY:0.20) {return true}
        return false
    }
    private func blockedByBuildings(eye:V,torso:V,head:V)->Bool {
        for b in buildings {
            if b.containsPoint(eye,marginXZ:0.32,marginY:0.20) ||
               b.blocksSegment(eye,torso) || b.blocksSegment(eye,head) {return true}
        }
        return false
    }
    private func pointInsideBuildings(_ p:V)->Bool {
        for b in buildings where b.containsPoint(p,marginXZ:0.02,marginY:0.02) {return true}
        return false
    }
    private func clearOfGround(eye:V,target:V)->Bool {
        if eye.y<floorY(P(eye.x,eye.z))+0.20 {return false}
        let d=target-eye
        for t:Float in [0.20,0.45,0.70] {
            let q=eye+d*t
            if q.y<floorY(P(q.x,q.z))+0.14 {return false}
        }
        return true
    }
    private func birdView(_ w:World,_ slot:Int,_ time:Float)->Camera {
        var c=Watch.view(w,time,slot)
        // Leave water, foliage and shoreline in view. Give the wing tips
        // breathing room even on a portrait display.
        let duck=slot==FieldBird.duck.rawValue
        c.radius*=duck ? 1.32:slot==0 ? 1.85:1.48
        if bounds.height>bounds.width {c.radius*=min(2.4,Float(bounds.height/bounds.width)*1.2)}
        if duck {
            // Keep the lens above the bend as the duck swims. Looking
            // across the water at this distance puts the eye in the bank.
            c.pitch=bounds.height>bounds.width ? 0.41:0.34
            let reach=c.radius*cos(c.pitch)
            let dx=stream(c.center.z+reach)+0.62-c.center.x
            c.yaw=asin(min(0.66,max(-0.66,dx/reach)))
        }
        return c
    }
    private func focus(_ w:World,_ j:Int)->V {
        let a=w.people[j]
        if a.species==0 {return pos(a.p)+up*(1.10*(w.resident(a)?.stature(w.familyTime) ?? 1))}
        let h=a.animalScale(w.petTime)*(a.species==2 ? 0.39:0.45)
        return pos(a.p)+up*h+dir(a.heading)*h*0.29
    }
    private func facePoint(_ w:World,_ j:Int)->V {
        let a=w.people[j]
        return pos(a.p)+(a.species==0 ? up*1.51*(w.resident(a)?.stature(w.familyTime) ?? 1):
            (up*0.54+dir(a.heading)*0.42)*a.animalScale(w.petTime))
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
    // Score foreground distractions across the entire view, not only the
    // centre ray. Evaluate the actual head height even when the subject is
    // a child. A leg next to a cat can be prominent without covering its face.
    private func framing(_ c:Camera,_ w:World,_ j:Int)->Float {
        let a=w.people[j],eye=c.eye,z=normalize(c.center-eye)
        let x=normalize(cross(z,up)),y=cross(x,z)
        let face=facePoint(w,j)
        func clutter(_ p:V,_ radius:Float)->Float {
            let d=p-eye,depth=dot(d,z)
            if depth<0.03 || depth>c.radius+2.2 {return 0}
            let side=max(0,abs(dot(d,x))-radius)
            let above=max(0,abs(dot(d,y))-radius)
            let edge=max(side*0.83,above)/depth
            let weight=1-smooth(0.06,0.52,edge)
            let front=1-smooth(c.radius-0.08,c.radius+2,depth)
            return weight*(0.12+front)*min(1,radius*8/depth)
        }
        var cost:Float=0
        for k in w.people.indices where k != j {
            let other=w.people[k],p=pos(other.p)
            if distance_squared(p,eye)>pow(c.radius+2.8,2) {continue}
            if other.species==0 {
                let h=w.resident(other)?.stature(w.familyTime) ?? 1
                let legs=clutter(p+up*0.39*h,0.31*h)
                let torso=clutter(p+up*1.14*h,0.36*h)
                let head=clutter(p+up*1.59*h,0.28*h)
                cost+=max(legs,max(torso,head))*(a.species==0 ? 1.4:2.5)
            } else {cost+=clutter(p+up*0.26,0.33)*0.69}
        }
        let ray=face-eye
        for (q,_) in Mesh.riverMaples {
            let tree=pos(q)
            let delta=tree+up*4.1-eye
            let u=sat(dot(delta,ray)/max(0.001,length_squared(ray)))
            let dist=length((delta-ray*u)*V(1,1.5,1))
            cost+=2.4*(1-smooth(1.4,3.45,dist))
            cost+=clutter(tree+up*1.1,0.33)
        }
        for s:Float in [-1,1] {
            for k in -3...3 {
                let p=pos(P(Float(k)*1.03,s*1.2))
                cost+=clutter(p+up*0.52,0.085)*0.54
                cost+=clutter(p+up*0.88,0.075)*0.58
            }
        }
        return cost
    }
    // Test the segment to the subject and leave a little extra space
    // immediately in front of the lens for passing cars or narrow posts.
    private func blocked(_ c:Camera,by boxes:[Obstacle])->Bool {
        if boxes.isEmpty {return false}
        let eye=c.eye,d=c.center-eye
        box: for obstacle in boxes {
            let delta=obstacle.center-eye,half=obstacle.half,margin=obstacle.margin
            if abs(delta.x)>half.x+c.radius+margin || abs(delta.z)>half.z+c.radius+margin {continue}
            if abs(delta.x)<=half.x+margin && abs(delta.y)<=half.y+margin && abs(delta.z)<=half.z+margin {return true}
            var near:Float=0,far:Float=1
            for axis in 0..<3 {
                let p=delta[axis],r=half[axis]
                if abs(d[axis])<0.00001 {
                    if abs(p)>r {continue box}
                } else {
                    let a=(p-r)/d[axis],b=(p+r)/d[axis]
                    near=max(near,min(a,b));far=min(far,max(a,b))
                    if near>far {continue box}
                }
            }
            return true
        }
        return false
    }
    private func actorFrame(_ base:Camera)->Camera {
        var c=base
        if bounds.height>bounds.width {c.radius*=1.14}
        return c
    }
    // A pavement often leaves only a few decimetres for the camera.
    // Keep a slow push-in, reducing the lateral arc along that pavement.
    private var walkPan:Float {lanes.isEmpty ? 1:0.18}
    private func clearView(_ w:World,_ j:Int,_ side:Float,_ pass:Int)->(camera:Camera,cost:Float)? {
        let a=w.people[j],target=focus(w,j),head=facePoint(w,j)
        if pointInsideBuildings(target) || pointInsideBuildings(head) {return nil}
        let radius:Float=a.species==0 ? 3.88:a.species==1 ? 2.05:1.52
        let wanted:Float=side*(0.62+0.34*sin(Float(pass)*1.31))
        let old=previousYaw[a.species]
        var best=Float.infinity,chosen:Camera?
        var bearings=(0..<10).map{wanted+Float($0)*2.40}
        if !lanes.isEmpty {
            for direction:Float in [-1,1] {
                let along=direction*Float.pi/2-a.heading
                bearings.append(contentsOf:[along,along-0.13,along+0.13])
            }
        } else {
            bearings.append(contentsOf:[0-a.heading,Float.pi-a.heading,Float.pi/2-a.heading,-Float.pi/2-a.heading])
        }
        let amount:Float=slow ? 0.26:1
        let pan=walkPan*amount
        for pitch:Float in [0.215,0.46,0.72] {
            for (n,angle) in bearings.enumerated() {
                let yaw=a.heading+angle
                let c=Camera(center:target,yaw:yaw,pitch:pitch,radius:radius)
                let turn=abs(atan2(sin(angle),cos(angle)))
                var cost=0.8*(pitch-0.215)+0.52*abs(turn-0.72)+0.027*Float(n)
                if let old {
                    let swing=abs(atan2(sin(yaw-old),cos(yaw-old)))
                    cost+=1.85*(1-smooth(0.14,1.21,swing))
                }
                let frame=actorFrame(c)
                if cost>=best || blocked(frame,by:lanes) || blocked(frame,by:foreground) ||
                   blockedByBuildings(eye:frame.eye,torso:target,head:head) ||
                   !clearOfGround(eye:frame.eye,target:target) || coverage(frame,w,j)<3 {continue}
                cost+=framing(frame,w,j)
                if cost>=best {continue}
                let sideVec=V(cos(yaw),0,-sin(yaw))
                var safe=true
                for u:Float in [-0.5,-0.25,0,0.25,0.5] {
                    let bobs:[Float]=(u == 0 || u == -0.5 || u == 0.5) ? [-1,0,1]:[0]
                    for bob in bobs {
                        var sample=frame
                        sample.center+=sideVec*(u*sample.radius*0.19*pan)+up*(bob*sample.radius*0.036*amount)
                        sample.yaw+=u*pan*0.16
                        sample.radius*=1-0.12*u*amount
                        let eye=sample.eye
                        if blocked(sample,by:lanes) || blocked(sample,by:foreground) ||
                           blockedByBuildings(eye:eye,torso:target,head:head) ||
                           !clearOfGround(eye:eye,target:target) {safe=false;break}
                        if (u == -0.5 || u == 0.5) && coverage(sample,w,j)<3 {safe=false;break}
                    }
                    if !safe {break}
                }
                if safe {best=cost;chosen=c}
            }
        }
        return chosen.map{($0,best)}
    }
    // When a pet is lost in a crowd, seek a different living subject
    // before falling back to the bridge. Never spawn, move or hide animals.
    private var lastWild=[Species:Int]()
    // Sweep the actual pan, dolly and small rise. Distinguish a shoot
    // meeting the animal from one just behind the animal or over the lens.
    private func undergrowth(_ frame:Camera,_ cover:[F],_ face:V,_ radius:Float)->Float {
        if cover.isEmpty {return 0}
        let amount:Float=slow ? 0.26:1
        let side=V(cos(frame.yaw),0,-sin(frame.yaw))
        var result:Float=0
        for u:Float in [-0.5,0,0.5] {
            let t=Float(lastShot)*12+6+12*u
            let f=u*amount
            var c=frame
            c.center+=side*(f*c.radius*0.19)+up*(c.radius*0.036*sin(t*0.32)*amount)
            c.yaw+=f*0.16
            c.radius*=1-0.12*f
            let eye=c.eye
            func penalty(_ start:V,_ r:Float)->Float {
                let ray=eye-start
                let inv=1/max(0.0001,length_squared(ray))
                var peak:Float=0,sum:Float=0
                for b in cover {
                    let d=b.xyz-start
                    let t=dot(d,ray)*inv
                    if t < -b.w/frame.radius || t>1+b.w/frame.radius {continue}
                    let edge=length(d-ray*sat(t))-b.w
                    let shade=(1-smooth(-0.009,r*(1-sat(t))+0.057,edge))
                    peak=max(peak,shade)
                    sum+=shade
                }
                return peak+min(1.7,sum*0.21)
            }
            result=max(result,penalty(face,radius)*4.2+penalty(frame.center,radius*1.5)*1.7)
        }
        return result
    }
    private func wildView(_ w:World,_ pet:Int,_ pass:Int,_ r:Renderer)->Camera? {
        if w.season==nil && (pet==0 || slow) {return nil}
        let kind:Species = pet==0 ? (pass%2==0 ? .hare:.fox):pet==1 ? .heron:(pass%2==0 ? .fox:.hare)
        let locals=w.ecology.animals.filter{$0.species==kind && $0.size(w.wildTime)>0.73}
        var best=Float.infinity,chosen:Camera?
        let trunks=w.season==nil ? []:r.groveRoots
        for (i,a) in locals.enumerated() {
            if kind == .heron && (abs(a.p.y)<3.4 || abs(a.p.y)>28) {continue}
            let p=a.focus(w.seconds,in:w)
            let radius:Float=kind == .heron ? 2.16:kind == .hare ? 1.24:2.12
            let bearings:[Float] = kind == .heron ? [1.52,1.02,2.04]:[1.06,-1.06,1.52,-1.52]
            let candidates=w.season==nil ? bearings : bearings + [0.54,-0.54,2.57,-2.57,0.03,3.09]
            let viewRadius=radius*(slow ? 1.46:1)
            let scale=a.size(w.wildTime)
            let face:V, span:Float
            let feeding=(a.state=="採食" || a.state=="捕食") && a.pace<0.3
            switch kind {
            case .fox:
                let offset=feeding ? dir(a.heading)*0.385-up*0.173:dir(a.heading)*0.319+up*0.126
                face=p+offset*scale;span=0.14*scale
            case .hare:
                let offset=feeding ? dir(a.heading)*0.185-up*0.08:dir(a.heading)*0.137+up*0.087
                face=p+offset*scale;span=0.096*scale
            default:face=p+(dir(a.heading)*0.167+up*0.304)*scale;span=0.15*scale
            }
            let cover=w.season==nil ? []:r.wildlifeCover(w,p,viewRadius*1.41+0.16)
            if pointInsideBuildings(p) || pointInsideBuildings(face) {continue}
            let turns=w.season==nil ? candidates:candidates+[a.heading+0.93,a.heading-0.96,a.heading+0.43,a.heading-0.44]
            let amount:Float=slow ? 0.26:1
            for yaw in turns {
                // Follow the river's low horizon with a view into the grass.
                let tilt:Float = w.season != nil && pet==0 ? 0.63:kind == .heron ? 0.26:feeding ? 0.48:0.33
                let c=Camera(center:p,yaw:yaw,pitch:tilt,radius:viewRadius)
                let framed=actorFrame(c)
                if blocked(framed,by:lanes) || blocked(framed,by:foreground) ||
                   blockedByBuildings(eye:framed.eye,torso:p,head:face) ||
                   !clearOfGround(eye:framed.eye,target:p) || framed.eye.z>35.87 {continue}
                let sideVec=V(cos(yaw),0,-sin(yaw))
                var sweepSafe=true
                for u:Float in [-0.5,0.5] {
                    for bob:Float in [-1,1] {
                        var sample=framed
                        sample.center+=sideVec*(u*sample.radius*0.19*amount)+up*(bob*sample.radius*0.036*amount)
                        sample.yaw+=u*amount*0.16
                        sample.radius*=1-0.12*u*amount
                        if blocked(sample,by:lanes) || blocked(sample,by:foreground) ||
                           blockedByBuildings(eye:sample.eye,torso:p,head:face) ||
                           !clearOfGround(eye:sample.eye,target:p) {sweepSafe=false;break}
                    }
                    if !sweepSafe {break}
                }
                if !sweepSafe {continue}
                let facing=abs(atan2(sin(yaw-a.heading),cos(yaw-a.heading)))
                var cost=abs(facing-0.95)+0.028*Float((i+pass)%locals.count)
                if kind == .heron {
                    // Reeds start on the banks. Photograph the bird from
                    // over the channel, even on a tall display.
                    let lens=P(framed.eye.x,framed.eye.z)
                    cost+=5*smooth(0.84,1.95,abs(lens.x-stream(lens.y)))
                }
                if w.season != nil {
                    // Use the same trunks actually submitted to Metal, not
                    // guesses about which parcels might still have trees.
                    let lens=P(framed.eye.x,framed.eye.z),ray=lens-a.p
                    let reach=length_squared(ray)
                    for root in trunks where distance_squared(root,a.p)<reach+5 {
                        let t=sat(dot(root-a.p,ray)/max(0.001,reach))
                        let clearance=distance(a.p+t*ray,root+P(0.06,0.03))
                        cost+=(1-smooth(0.31,0.72,clearance))*20
                    }
                }
                if w.season != nil {
                    if lastWild[kind]==a.id {cost+=1.85}
                    if cost>=best {continue}
                    cost+=undergrowth(framed,cover,face,span)
                }
                for k in locals where k.id != a.id {
                    let d=c.eye-p
                    let delta=k.focus(w.seconds)-p
                    cost+=2*(1-smooth(0.15,0.72,length(delta-d*sat(dot(delta,d)/length_squared(d)))))
                }
                if cost<best {chosen=c;wild=a.id;best=cost}
            }
        }
        if let wild {
            lastWild[kind]=wild
            #if OFFSCREEN_TOUR
            print("wild",pass,kind.rawValue,wild,"view",chosen?.yaw ?? 0,"cost",best)
            #else
            if probe != nil {print("wild subject",pass,kind.rawValue,wild)}
            #endif
        }
        return chosen
    }
    private func eyeInside(_ c:Camera,any boxes:[Obstacle])->Bool {
        let eye=c.eye
        for obstacle in boxes {
            let delta=obstacle.center-eye,half=obstacle.half,margin=obstacle.margin+0.25
            if abs(delta.x)<=half.x+margin && abs(delta.y)<=half.y+margin && abs(delta.z)<=half.z+margin {return true}
        }
        return false
    }
    private func customCamera(_ pose:TourPose,_ w:World,_ r:Renderer)->(camera:Camera,adjusted:Bool,isEave:Bool)? {
        let extraRoots=w.season != nil ? r.groveRoots:[]
        func sweepClear(_ candidate:TourPose)->(camera:Camera,isEave:Bool)? {
            let isEave=ViewpointOcclusion.eaveNestLot(for:candidate,in:w) != nil
            var base=Camera(center:candidate.center,yaw:ViewpointOcclusion.normalizedYaw(candidate.yaw),pitch:candidate.pitch,radius:candidate.radius)
            if bounds.height>bounds.width && base.radius<24 {
                let maxR:Float=w.setting.volcano ? 6800:230
                let scale=isEave
                    ? min(1.18,max(1.0,Float(bounds.height/bounds.width)*0.62))
                    : min(1.32,max(1.0,Float(bounds.height/bounds.width)*0.68))
                let adjusted=Camera(center:base.center,yaw:base.yaw,pitch:base.pitch,radius:min(maxR,base.radius*scale))
                let adjPose=TourPose(center:adjusted.center,yaw:adjusted.yaw,pitch:adjusted.pitch,radius:adjusted.radius)
                if ViewpointOcclusion.isClear(adjPose,in:w,extraRoots:extraRoots,minRadius:0.45) &&
                   (!isEave || ViewpointOcclusion.eaveNestLot(for:adjPose,in:w) != nil) {
                    base=adjusted
                }
            }
            let drift:Float=slow ? 0.26:1
            let side=V(cos(base.yaw),0,-sin(base.yaw))
            let trunks=(w.season != nil && base.radius<18) ? extraRoots:[]
            for u:Float in [-0.5,0,0.5] {
                var sample=base
                if isEave {
                    sample.center+=side*(u*sample.radius*0.045*drift)
                    sample.yaw+=u*drift*0.055
                    sample.radius*=1-0.04*u*drift
                } else {
                    sample.center+=side*(u*sample.radius*0.11*drift)
                    sample.yaw+=u*drift*(sample.radius<14 ? 0.10:0.18)
                    sample.radius*=1-0.08*u*drift
                }
                let samplePose=TourPose(center:sample.center,yaw:sample.yaw,pitch:sample.pitch,radius:sample.radius)
                if !ViewpointOcclusion.isClear(samplePose,in:w,extraRoots:extraRoots,minRadius:0.45) {
                    return nil
                }
                if isEave && ViewpointOcclusion.eaveNestLot(for:samplePose,in:w)==nil {
                    return nil
                }
                if sample.radius<14 {
                    if blocked(sample,by:lanes) || eyeInside(sample,any:foreground) {return nil}
                    if !isEave && distance(sample.unobstructed(w).eye,sample.eye)>0.12 {return nil}
                }
                if !trunks.isEmpty {
                    let eye=sample.eye
                    let eye2=P(eye.x,eye.z),target2=P(sample.center.x,sample.center.z)
                    let ray2=target2-eye2,rayLenSq=max(0.001,length_squared(ray2))
                    for root in trunks {
                        if distance(eye2,root)<0.55 {return nil}
                        let proj=sat(dot(root-eye2,ray2)/rayLenSq)
                        let along=proj*sqrt(rayLenSq)
                        if along<2.2 && distance(eye2+ray2*proj,root)<0.36 {return nil}
                    }
                }
            }
            return (base,isEave)
        }
        var chosen:(camera:Camera,isEave:Bool)?
        guard let resolved=ViewpointOcclusion.resolveTourPose(
            pose,
            in:w,
            extraRoots:extraRoots,
            minRadius:0.45,
            extraClear:{ candidate in
                if let hit=sweepClear(candidate) {
                    chosen=hit
                    return true
                }
                return false
            }
        ),let hit=chosen else {return nil}
        return (hit.camera,resolved.adjusted,hit.isEave)
    }
    private func pickActor(_ species:Int,pass:Int,excluding:Int?=nil,_ w:World,_ r:Renderer)->Camera? {
        let side:Float=pass%2==0 ? 1:-1
        let group=w.people.indices.filter{j in
            if j==excluding {return false}
            let a=w.people[j]
            return a.passage==nil && a.species==species && abs(a.p.x)<30 && abs(a.p.y)<30
        }
        var best=Float.infinity,view:Camera?,bestIndex:Int?,bestKey:UInt64?
        for k in group.indices {
            let j=group[(k+pass)%group.count]
            let key=motion.flatMap{j<$0.keys.count ? $0.keys[j]:nil}
            let repeatCost:Float=key != nil && key==previousActor[species] ? 5.2:0
            if repeatCost>=best {continue}
            if let candidate=clearView(w,j,side,pass),candidate.cost+repeatCost<best {
                best=candidate.cost+repeatCost;bestIndex=j;bestKey=key;view=candidate.camera
            }
        }
        if let view,let bestIndex {
            if best>5.85 && species != 0,let alternative=wildView(w,species,pass,r) {
                subject=nil;subjectSpecies=nil;serial=nil
                return alternative
            }
            subject=bestIndex;subjectSpecies=species;serial=bestKey
            previousActor[species]=bestKey;previousYaw[species]=view.yaw
            if probe != nil {print("focus",species,bestIndex,"cost",best)}
            return view
        }
        if let alternative=wildView(w,species,pass,r) {
            subject=nil;subjectSpecies=nil;serial=nil
            return alternative
        }
        return nil
    }
    private func standardShot(_ kind:Int,pass:Int,_ w:World,_ r:Renderer)->Camera {
        subject=nil;subjectSpecies=nil;serial=nil;bird=nil;wild=nil;isRiver=false;isWideShot=(kind==7);lastCheck=clock
        let side:Float=pass%2==0 ? 1:-1
        let angle=Float(pass)*1.618
        func river()->Camera {
            isRiver=true
            // From downstream, keep the lens below the maple on the west bank.
            let target=V(0,side>0 ? 0.78:1.16,-0.82*side)
            // Keep the horizon or a lit shop window out of consecutive
            // shots. The upstream view sits closer to the bridge. The
            // lower streetscape after renewal also opens up a strip of
            // sky behind the bridge. Frame the water below it instead.
            let tilt:Float
            if w.era>=3 {
                let lowRoofs=w.lots.contains { lot in
                    lot.use == .home && (lot.homeStyle == .modern || lot.homeStyle == .twoStorey)
                }
                tilt=side>0 ? (bounds.height>bounds.width || lowRoofs ? 0.51:0.36):0.54
            } else {
                tilt=side>0 ? 0.36:0.137
            }
            return Camera(center:target,yaw:side>0 ? 0:Float.pi-0.13,
                          pitch:tilt,radius:side>0 ? 8.8:6.75)
        }
        func animal(_ species:Int)->Camera {
            if let view=pickActor(species,pass:pass,w,r) {return view}
            if w.isWilderness {
                let edge=Float(species-1)*15
                return Camera(center:V(6*side,0.8,edge),yaw:side*0.89+angle,pitch:0.83,radius:16)
            }
            return river()
        }
        switch kind {
        case 0:return Camera(center:V(-3*side,3,1),yaw:-0.58+angle,pitch:0.81,radius:w.era>=3 ? 61:48)
        case 1:return river()
        case 2:return animal(0)
        case 3:
            if w.isWilderness && w.setting.coastline && (w.hour<5.8 || w.hour>18.5) {
                // Include the mouth of the river and the silhouetted treeline
                // in the night exposure, instead of an unlit strip of ocean.
                return Camera(center:V(3.6*side,0,-25.2),yaw:2.91*side,pitch:0.52,radius:18)
            }
            if w.setting.volcano {return Camera(center:Cone.point(Cone.vent),yaw:0.34+angle,pitch:0.44,radius:980)}
            if w.setting.coastline {
                // Look down the length of the harbour on tall displays. The
                // wider view otherwise leaves bare backdrop above the inlet.
                if bounds.height>bounds.width {
                    if w.isWilderness {
                        // Keep the tide line and dune together; a bare bay
                        // has no jetty or boats at the usual harbour centre.
                        return Camera(center:V(-13.6+5.8*side,0.16,-33.4),yaw:side*1.24+0.44,pitch:0.74,radius:6.9)
                    }
                    return Camera(center:V(-4.8,0,-49.4),yaw:0.31*side,pitch:1.035,radius:38)
                }
                return Camera(center:V(0,0,-57),yaw:0.3*side,pitch:0.61,radius:47)
            }
            return Camera(center:V(8*side,1,5),yaw:-1.75*side,pitch:0.91,radius:w.era>=3 ? 56:22)
        case 4:return animal(2)
        case 5:
            // Separate low viewpoints so a bright sky can't span both shots.
            if pass%2==0 {
                let farms=w.lots.indices.filter{ w.lots[$0].use == .farm && w.lots[$0].damage==0 && w.lots[$0].work==0 }
                if !farms.isEmpty {
                    let p=w.site(farms[(pass/2)%farms.count])
                    let z:Float=p.y>0 ? 1:-1
                    let farmCam=Camera(center:pos(p-P(0,z))+up*0.35,yaw:(z>0 ? Float.pi:0)-0.18,
                                       pitch:bounds.height>bounds.width ? 0.72:0.48,radius:5.25).unobstructed(w)
                    if !blockedByBuildings(eye:farmCam.eye,torso:farmCam.center,head:farmCam.center+up*0.4) {
                        return farmCam
                    }
                }
            }
            return Camera(center:V(2,1,3),yaw:1.15+angle,pitch:0.76,radius:w.era>=3 ? 54:29)
        case 6:
            // Recent events take precedence. Between them visit a bird that
            // this particular world is already rendering, if one is visible.
            if w.gifts.isEmpty,w.effects.isEmpty,w.hour>=6,w.hour<=17.95,!slow {
                let visible=Watch.slots(w)
                let available=[FieldBird.duck.rawValue,2,1,0,FieldBird.tit.rawValue,FieldBird.whiteEye.rawValue].filter{visible.contains($0)}
                if !available.isEmpty {
                    let pick=available[pass%available.count]
                    bird=pick
                    if probe != nil {print("watch",kind,pick,w.tick)}
                    return birdView(w,pick,w.seconds)
                }
            }
            if w.isWilderness && w.gifts.isEmpty && w.effects.isEmpty && (w.hour<5.8 || w.hour>18.5) {
                let insects=w.ecology.animals.filter{$0.species == .firefly && $0.state != "休息"}
                if !insects.isEmpty {
                    let a=insects[pass%insects.count]
                    let light=V(a.p.x,0.75,a.p.y)
                    return Camera(center:light,yaw:side*0.61,pitch:0.29,radius:slow ? 5.8:4.1)
                }
            }
            let p=w.gifts.last?.p ?? w.effects.last?.p ?? P(0.1,1)
            let center=pos(p)
            for yaw:Float in [0.25,-0.25,1.45,-1.45,2.75,-2.75] {
                let c=Camera(center:center,yaw:yaw,pitch:0.68,radius:6.1).unobstructed(w)
                if !blockedByBuildings(eye:c.eye,torso:center,head:center+up*0.4) && !blocked(c,by:lanes) {
                    return c
                }
            }
            return river()
        case 8:return animal(1)
        default:
            if w.setting.volcano {return Camera(center:.zero,yaw:0.36+angle,pitch:0.82,radius:3060)}
            var c=w.setting.coastline ? coastalView:overview
            c.yaw+=angle;c.center.y=w.era>=4 ? 8:0.8
            if w.setting.coastline {
                if bounds.height>bounds.width {
                    c.yaw=side>0 ? 0.064:Float.pi-0.064;c.pitch=1.19
                } else {
                    c.yaw=side*(1.29+0.19*sin(angle*1.86));c.pitch=0.78
                }
            }
            return c
        }
    }
    private func shot(_ index:Int,_ w:World,_ r:Renderer)->Camera {
        let shared=Array((still?.viewpoints ?? []).prefix(SceneryTourSchedule.maxStops))
        switch SceneryTourSchedule.slot(forShotIndex:index,customCount:shared.count) {
        case .standard(let pass,let kind):
            isCustomViewpoint=false;isEaveCustomViewpoint=false;activeCustomOrder=nil;customShotUsedFallback=false
            return standardShot(kind,pass:pass,w,r)
        case .custom(let pass,let order,let fallbackKind):
            if shared.indices.contains(order),let hit=customCamera(shared[order],w,r) {
                subject=nil;subjectSpecies=nil;serial=nil;bird=nil;wild=nil;isRiver=false;isWideShot=false
                isCustomViewpoint=true;isEaveCustomViewpoint=hit.isEave;activeCustomOrder=order;customShotUsedFallback=false;lastCheck=clock
                let tag=hit.adjusted ? "alt":"ok"
                #if OFFSCREEN_TOUR
                print("custom",index,order,tag,hit.camera.radius,hit.isEave ? "eave":"standard")
                #else
                if probe != nil {print("custom",index,order,tag,hit.camera.radius,hit.isEave ? "eave":"standard");fflush(stdout)}
                #endif
                return hit.camera
            }
            isCustomViewpoint=false;isEaveCustomViewpoint=false;activeCustomOrder=nil;customShotUsedFallback=true
            #if OFFSCREEN_TOUR
            print("custom",index,order,"fallback",fallbackKind)
            #else
            if probe != nil {print("custom",index,order,"fallback",fallbackKind);fflush(stdout)}
            #endif
            return standardShot(fallbackKind,pass:pass,w,r)
        }
    }
    // Fit all eight corners of the plinth and village at the current
    // aspect ratio. Long coastal panoramas otherwise leave large static
    // borders, and narrow displays clip the near corners.
    private func fit(_ c:Camera,_ w:World)->Float {
        let coast=w.setting.coastline
        let back=normalize(c.eye-c.center),right=V(cos(c.yaw),0,-sin(c.yaw)),top=cross(back,right)
        let aspect=max(0.22,Float(bounds.width/bounds.height))
        let roof:Float=w.era>=4 ? 37:w.era>=3 ? 17:10
        var required:Float=0
        for x:Float in [-36.6,36.6] {
            for z:Float in [coast ? -84.6:-36.6,36.6] {
                for height:Float in [-3.8,z < -40 ? 8:roof] {
                    let p=V(x,height,z)-c.center
                    let extent=max(abs(dot(p,right))/aspect,abs(dot(p,top)))
                    required=max(required,dot(p,back)+extent*(2.14/0.89))
                }
            }
        }
        return required
    }
    private func tour(_ r:Renderer,_ w:World){
        let index=Int(clock/12)
        if index != lastShot {
            if lastShot>=0 {r.captureTransition=true;changedAt=clock}
            lastShot=index
            cameraStart=shot(index,w,r)
            if probe != nil {print("shot",index,"t",clock,"radius",cameraStart.radius);fflush(stdout)}
        }
        if let slot=bird {
            if Watch.slots(w).contains(slot) {
                cameraStart=birdView(w,slot,w.seconds+(r.fraction-1)*0.1)
            } else {
                r.captureTransition=true;changedAt=clock;isCustomViewpoint=false;cameraStart=standardShot(1,pass:max(0,lastShot)/9,w,r)
            }
        }
        if let wild {
            if let animal=w.ecology.animals.first(where:{$0.id==wild}),
               distance(animal.focus(w.seconds,in:w),cameraStart.center)<1.7 {
                cameraStart.center+=(animal.focus(w.seconds,in:w)-cameraStart.center)*0.39
            } else {
                r.captureTransition=true;changedAt=clock;isCustomViewpoint=false;cameraStart=standardShot(1,pass:max(0,lastShot)/9,w,r)
            }
        }
        var activeSubjectIndex:Int?=nil
        if let old=subject {
            let j=serial.flatMap{motion?.keys.firstIndex(of:$0)} ?? (serial==nil ? old:-1)
            if !w.people.indices.contains(j) || w.people[j].passage != nil {
                subject=nil;subjectSpecies=nil;r.captureTransition=true;changedAt=clock
                isCustomViewpoint=false;cameraStart=standardShot(1,pass:max(0,lastShot)/9,w,r)
            } else {
                activeSubjectIndex=j
                let p=focus(w,j)
                cameraStart.center+=(p-cameraStart.center)*0.36
                if clock-lastCheck>0.38 {
                    lastCheck=clock
                    let frame=actorFrame(cameraStart)
                    if coverage(frame,w,j)<2 {
                        if clock-changedAt>2.6 {
                            r.captureTransition=true;changedAt=clock
                            isCustomViewpoint=false
                            let pass=max(0,lastShot)/9
                            if let alt=pickActor(subjectSpecies ?? w.people[j].species,pass:pass,excluding:j,w,r) {
                                cameraStart=alt
                                activeSubjectIndex=subject
                            } else {
                                cameraStart=standardShot(1,pass:pass,w,r)
                                activeSubjectIndex=nil
                            }
                        }
                    }
                }
            }
        }
        func applyMotion(_ base:Camera)->Camera {
            var c=base
            let wide=isWideShot
            if wide && w.setting.volcano {c.radius*=max(1,1.4*Float(bounds.height/bounds.width))}
            if subject != nil || wild != nil {c=actorFrame(c)}
            let t=Float(clock),u=Float(clock-Double(index*12))/12-0.5
            let amount:Float=slow ? 0.26:1
            let pan=subject==nil ? amount:walkPan*amount
            let side=V(cos(c.yaw),0,-sin(c.yaw))
            if isCustomViewpoint {
                if isEaveCustomViewpoint {
                    c.center+=side*(u*c.radius*0.045*amount)+up*(c.radius*0.010*sin(t*0.32)*amount)
                    c.yaw+=u*amount*0.055
                    c.radius*=1-0.04*u*amount
                } else {
                    c.center+=side*(u*c.radius*0.11*amount)+up*(c.radius*0.028*sin(t*0.32)*amount)
                    c.yaw+=u*amount*(c.radius<14 ? 0.10:0.18)
                    c.radius*=1-0.08*u*amount
                }
            } else {
                c.center+=side*(u*c.radius*(wide ? 0.12:0.19)*pan)+up*(c.radius*0.036*sin(t*0.32)*amount)
                c.yaw+=u*pan*(isRiver || wide && bounds.height>bounds.width ? 0.11:c.radius<14 ? 0.16:0.42)
                if wide && !w.setting.volcano {
                    c.radius=fit(c,w)*(1.035-0.065*u*amount)
                } else {c.radius*=1-0.12*u*amount}
            }
            return c
        }
        var c=applyMotion(cameraStart)
        let t=Float(clock)
        // A live world can move the subject, open a lane, or build into a custom view mid-shot.
        // Dissolve to another clear subject or the river rather than pushing through a vehicle or building.
        let tracking=subject != nil || wild != nil
        let customPose=TourPose(center:c.center,yaw:c.yaw,pitch:c.pitch,radius:c.radius)
        let customBlocked=isCustomViewpoint && (
            !ViewpointOcclusion.isClear(customPose,in:w,extraRoots:w.season != nil ? r.groveRoots:[],minRadius:0.45) ||
            (isEaveCustomViewpoint && ViewpointOcclusion.eaveNestLot(for:customPose,in:w)==nil) ||
            (c.radius<14 && (blocked(c,by:lanes) || eyeInside(c,any:foreground)))
        )
        let subjectBuildingBlocked:Bool = {
            guard let j=activeSubjectIndex,w.people.indices.contains(j) else {return false}
            return blockedByBuildings(eye:c.eye,torso:focus(w,j),head:facePoint(w,j))
        }()
        let wildBuildingBlocked:Bool = {
            guard let wild,let animal=w.ecology.animals.first(where:{$0.id==wild}) else {return false}
            let p=animal.focus(w.seconds,in:w)
            return blockedByBuildings(eye:c.eye,torso:p,head:p+up*0.25)
        }()
        let lowStandardBlocked = !isCustomViewpoint && !isRiver && !tracking && c.radius<14 && eyeInsideBuildings(c.eye)
        if customBlocked || subjectBuildingBlocked || wildBuildingBlocked || lowStandardBlocked ||
           (c.radius<14 && !isRiver && (blocked(c,by:lanes) || (tracking && blocked(c,by:foreground)))) {
            r.captureTransition=true;changedAt=clock
            let pass=max(0,lastShot)/9
            let blockedSpecies=subjectSpecies
            let blockedIndex=activeSubjectIndex
            isCustomViewpoint=false;isEaveCustomViewpoint=false;activeCustomOrder=nil
            if customBlocked {customShotUsedFallback=true}
            if let sp=blockedSpecies,let alt=pickActor(sp,pass:pass,excluding:blockedIndex,w,r) {
                cameraStart=alt
                c=applyMotion(cameraStart)
                var altBlocked=blocked(c,by:lanes) || blocked(c,by:foreground)
                if !altBlocked,let j=subject,w.people.indices.contains(j) {
                    altBlocked=blockedByBuildings(eye:c.eye,torso:focus(w,j),head:facePoint(w,j))
                } else if !altBlocked,let wid=wild,let animal=w.ecology.animals.first(where:{$0.id==wid}) {
                    let wp=animal.focus(w.seconds,in:w)
                    altBlocked=blockedByBuildings(eye:c.eye,torso:wp,head:wp+up*0.25)
                }
                if altBlocked {
                    cameraStart=standardShot(1,pass:pass,w,r)
                    c=applyMotion(cameraStart)
                }
            } else {
                cameraStart=standardShot(1,pass:pass,w,r)
                c=applyMotion(cameraStart)
            }
        }
        r.camera=c
        let gain:Float=0.82-0.22*smooth(15,210,t)
        let noLights=w.season != nil && !w.hasBridge
        r.saver=F(gain,t,Float(smooth(0,slow ? 2.4:1.65,Float(clock-changedAt))),noLights ? 1:0)
    }
    #if OFFSCREEN_TOUR
    // Fixed, paused fixture. The offscreen runner supplies logical seconds
    // directly, with no window, display link, shared suite or screen capture.
    func encode(_ r:Renderer,_ texture:MTLTexture,seconds:Double)->MTLCommandBuffer? {
        guard let w=state else {return nil}
        let step:Float=(lastDrawClock>0 && seconds>lastDrawClock && !r.captureTransition) ? Float(min(0.25,seconds-lastDrawClock)):0
        clock=seconds;lastDrawClock=seconds
        r.picture=still
        r.fraction=1+Float(clock-loadedAt)*10
        tour(r,w)
        return r.draw(w,texture,weatherFadeStep:r.captureTransition ? 0:step)
    }
    #else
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
        if probe != nil && testSignal {surface.framebufferOnly=false}
        addSubview(surface);view=surface;renderer=r
        trace=probe==nil ? nil:FrameTrace();frameID=0
        r.showScale=false
        last=0;clock=0;lastDrawClock=0;lastShot = -1;changedAt=0;isWideShot=false;isCustomViewpoint=false;activeCustomOrder=nil;customShotUsedFallback=false;previousActor.removeAll();previousYaw.removeAll();lastWild.removeAll()
        updateSource(r)
        if probe != nil {print("reduced",slow)}
        animateOneFrame()
    }
    override func stopAnimation(){
        let endTick=state?.tick,endTime=clock
        super.stopAnimation()
        lastGPU?.waitUntilCompleted();lastGPU=nil
        if probe != nil {
            let a=samples.sorted()
            if !a.isEmpty {print("saver",isPreview,view?.drawableSize ?? .zero,"frames",a.count,"seconds",clock,"gpu median",a[a.count/2],"p99",a[(a.count-1)*99/100])}
        }
        trace?.dump(Int(view?.drawableSize.width ?? 0));trace=nil
        samples=[];view?.delegate=nil;view?.releaseDrawables();view?.removeFromSuperview();view=nil;renderer=nil;state=nil;source=nil;terrain=nil;motion=nil;still=nil
        fallback?.removeFromSuperlayer();fallback=nil
        if probe != nil {
            for _ in 0..<30 {animateOneFrame()}
            guard clock==endTime && lastGPU==nil && state==nil && renderer==nil else {
                // Only the dedicated test process decides how to report a failed check.
                NotificationCenter.default.post(name:Notification.Name("run.kan.satoyama.stopFailure"),object:self)
                return
            }
            print("stopped",endTick ?? -1)
        }
    }
    override func animateOneFrame(){
        guard let view,let size=SceneryResolution.drawable(view.convertToBacking(view.bounds).size) else {return}
        if view.drawableSize != size {view.drawableSize=size}
        view.draw()
    }
    func mtkView(_ view:MTKView,drawableSizeWillChange size:CGSize){}
    func draw(in view:MTKView){
        guard let r=renderer,gate.wait(timeout:.now()) == .success else {return}
        guard let drawable=view.currentDrawable else {gate.signal();return}
        let now=CACurrentMediaTime()
        if last==0 {last=now}
        clock=(now-last)*(probe != nil && testTour ? 8:1)
        if clock>=nextRead {updateSource(r)}
        guard var w=state else {gate.signal();return}
        var frame=still
        motion?.apply(&w,&frame,ProcessInfo.processInfo.systemUptime)
        r.picture=frame
        if probe != nil && frameID%10==0,let a=w.people.first {
            print("position",ProcessInfo.processInfo.systemUptime,w.tick,a.p.x,a.p.y,a.gait,a.pace)
        }
        r.fraction=1+Float(clock-loadedAt)*10
        tour(r,w)
        let id=frameID
        frameID+=1
        trace?.add("draw",id,now)
        let fadeDt:Float=(r.captureTransition || lastDrawClock<=0 || clock<=lastDrawClock) ? 0:Float(min(0.25,clock-lastDrawClock))
        lastDrawClock=clock
        let cmd=r.draw(w,drawable.texture,weatherFadeStep:fadeDt)
        if let trace {
            if testSignal {
                NotificationCenter.default.post(name:Notification.Name("run.kan.satoyama.testDrawable"),object:self,
                    userInfo:["clock":clock,"buffer":cmd,"texture":drawable.texture])
            }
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
    #endif
}
