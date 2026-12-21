import Foundation
import simd

// Values only. Construct on the game thread, never retain a village, a lens,
// a recording, a bird or a pointer to AVAudioEngine in the audio callback.
struct JourneySound {
    var outside:Float=1
    var placement=P.zero
    var bass:Float=0,rolling:Float=0,air:Float=0,narrow:Float=0
    var hz:Float=85,tone:Float=0,second:Float=0,drift:Float=0
    var hasSource:Bool {placement.x>0 || placement.y>0}

    init() {}

    mutating func place(_ source:V,_ camera:Camera,_ reach:Float) {
        let delta=source-camera.eye
        let d=length(delta)
        let lateral=dot(delta,Soundscape.cameraRight(camera))/max(0.8,d)
        let pan=min(0.84,max(-0.84,lateral*0.87))
        let level=1/sqrt(1+(d/reach)*(d/reach))
        placement=P(sqrt(1-pan),sqrt(1+pan))*level
    }

    // The train's crank, the steam leaving the funnel and this pulse
    // all read the same distance. Only the steam engine has exhaust beats.
    init(train:Railway.Run,lens:Camera) {
        outside=0.68
        guard train.active else {return}
        let line=train.line
        let moving=smooth(0,2.1,train.speed)
        let fast=sat(train.speed/16.4)
        let engine=train.world(V(line.steam ? Railway.Tank.center:0,1.12,0))
        let source=V(min(50,max(-50,engine.x)),engine.y,engine.z)
        place(source,lens,line.express ? 17:13)
        placement*=1-smooth(48,54,abs(engine.x))
        // A passing train is heard across its length at close range.
        // Separate the short bogie spacing from the spacing of the joints.
        let phase=train.distance/11.6
        let step=phase-floor(phase)
        let hit=exp(-38*step)+exp(-38*(step<0.161 ? 0.839+step:step-0.161))
        let span=1-smooth(10,14,abs(engine.x-7))
        rolling=moving*(0.014+0.034*fast+0.062*hit)
        bass=moving*(0.069+0.052*span+0.066*fast)
        air=moving*(0.004+0.018*fast)
        if train.stopped {
            let closing=train.dwell-line.dwell
            let doors=smooth(0.45,0.62,train.dwell)*(1-smooth(1.21,1.54,train.dwell)) +
                       smooth(-1.89,-1.67,closing)*(1-smooth(-1.07,-0.81,closing))
            air+=0.028*doors
            rolling+=0.007*doors
        }
        if line.steam {
            let exhaust=0.5+0.5*cos(4*train.distance/Railway.Tank.radius)
            let stroke=moving*exhaust*exhaust
            air+=0.007+0.041*stroke
            bass+=0.149*stroke
            rolling+=0.047*stroke
        } else {
            hz=72+10.4*train.speed
            tone=0.0026+0.006*moving+0.004*fast
            second=0.003*moving
            drift=2.03
        }
    }

    init(drone:SurveyFlight,lens:Camera) {
        outside=0.25
        place(drone.position,lens,3.84)
        // Two blades per rotor at 9.375 revolutions per 100 ms. Two
        // slightly detuned pairs, a harmonic and a little broadband wash.
        hz=187.5+2.1*drone.velocity.y
        tone=0.008;second=0.006;drift=1.012
        narrow=0.003;air=0.012;rolling=0.024
    }

    init(shuttle f:AirShuttle,lens:Camera,cabin:Bool) {
        outside=cabin ? 0.094:0.39
        guard f.thrust>0 else {return}
        place(f.center,lens,9.6)
        let loading=max(0.78,min(1.24,1+f.velocity.y*0.057))
        placement*=f.thrust*loading
        // Two blades at twenty revolutions per second. Inside the canopy
        // the motor whine and passing air lose their high frequencies.
        hz=40*f.thrust;tone=0.017;second=0.009;drift=1.014
        narrow=cabin ? 0.005:0.012
        rolling=cabin ? 0.021:0.056
        bass=cabin ? 0.054:0.099
        air=(cabin ? 0.003:0.011)*(1+0.12*f.speed)
    }

    init(plane:Airliners.Flight,lens:Camera) {
        outside=0.13
        place(plane.center,lens,3*plane.design.length)
        let load=0.88+0.12*plane.flap/0.146
        switch plane.design {
        case .propeller:
            hz=86+2*plane.bank;tone=0.014;second=0.006;drift=1.027
            narrow=0.003;air=0.016;rolling=0.044;bass=0.147
        case .fourJet,.twinJet:
            hz=(plane.design == .fourJet ? 348:245)*load
            tone=0.004;second=0.0016;drift=1.012
            air=0.036*load;rolling=0.044;bass=0.185*load
        case .blended:
            hz=128.4*load;tone=0.003;second=0.001;drift=2.018
            air=0.017*load;rolling=0.024;bass=0.087
        }
    }

    init(voyage:SpaceVoyage) {
        outside=0
        if voyage.cabin {
            // Inside the pressure vessel even in orbit there is a fan.
            // The motor and staging are transmitted through the structure.
            placement=P(repeating:1)
            hz=108;tone=0.002;second=0.001;drift=1.989
            air=0.002;rolling=0.011
            let thump=exp(-13*abs(voyage.time-22))
            bass=0.052+0.145*voyage.motor+0.21*thump
        } else {
            let atmosphere=1-smooth(2100,39000,voyage.altitude)
            let amount=voyage.motor*atmosphere
            placement=P(repeating:amount)
            bass=0.392;rolling=0.086;air=0.033
        }
    }

    // Follow the raised ledges which also disturb the surface in Current.
    // A broad, quiet bed remains between pools. Wet rocks in the current add
    // a local, directional band. No samples or gains are stored in a save.
    init(stream w:World,lens:Camera) {
        let eye=lens.eye
        let here=P(eye.x,eye.z)
        let below=1-smooth(-0.047,0.026,eye.y)
        outside=1-0.92*below
        let reach=RiverReach(Float(w.atmosphere?.river ?? 7))
        let center=1-smooth(0.26,1.2,abs(RiverReach.offset(here)))
        let flow=(0.32+0.45*reach.connected+0.23*reach.high)*(0.72+0.28*center)
        var wake:Float=0,weighted=V.zero
        if eye.z<0 {
            for stone in StoneRun.ledges {
                let through=(0.025-stone.seat.y)/(0.93*stone.size.y)
                if abs(through)>=1.12 {continue}
                let energy=smooth(-0.056,0.017,stone.seat.y+0.93*stone.size.y)
                let p=V(stone.seat.x,0,stone.seat.z-0.46)
                let d2=distance_squared(eye,p)
                let strength=energy*(1-smooth(4,36,d2))*stone.size.z/(0.42+d2)
                weighted+=p*strength
                wake+=strength
            }
        }
        let rush=smooth(0,2.35,wake)
        let dx=weighted/max(0.0001,wake)-eye
        let pan=rush*0.52*dot(dx,Soundscape.cameraRight(lens))/max(0.5,length(dx))
        let gain=flow*(0.96*below+0.64*rush*(1-below))
        placement=P(sqrt(1-pan),sqrt(1+pan))*gain
        bass=0.115+0.015*rush
        rolling=0.027+0.042*rush
        air=0.004+0.028*rush
    }

    #if !MOBILE
    init(_ w:World,_ view:Excursion?,fraction:Float,paused:Bool,rate:Int) {
        self.init()
        guard let v=view else {return}
        if v.river != nil {
            self=Self(stream:w,lens:v.lens)
            return
        }
        if v.home != nil {outside=0.37;return}
        if v.town == .spacecraft {
            outside=0
            if !v.holdingTrip,let trip=v.trip {self=Self(voyage:trip)}
            return
        }
        if case let .town(.shuttle,index)=v.destination,w.horizons.airShuttle {
            if paused || rate>4 {outside=index==1 ? 0.094:0.39}
            else {self=Self(shuttle:AirShuttle(w,fraction),lens:v.lens,cabin:index==1)}
            return
        }
        if let seat=v.trainSeat,let r=Railway.run(w,fraction),seat.riding(r) {
            // The frame and the carriage damp outside air and exhaust.
            // Keep the rumble under the seat even when the locomotive
            // enters a portal with this car still on the bridge.
            if !paused && rate<=4 {
                self=Self(train:r,lens:v.lens)
                placement=P(repeating:0.92)
                rolling*=r.line.express ? 0.66:0.93
                air*=0.28
                tone*=0.49
                second*=0.58
                bass*=0.73
            }
            outside=r.line.express ? 0.13:0.24
            return
        }
        if v.town == .aircraft || v.town == .drone {outside=0.21}
        guard !paused,rate<=4 else {return}
        switch v.town {
        case .railway:
            if let train=Railway.run(w,fraction) {self=Self(train:train,lens:v.lens)}
        case .aircraft:
            if let plane=Airliners.flight(w,fraction) {self=Self(plane:plane,lens:v.lens)}
        case .drone:
            if w.horizons.drone {self=Self(drone:SurveyFlight(w,fraction),lens:v.lens)}
        default:break
        }
    }
    #endif
}

// 48 kHz. Two noise streams share a low frequency source and diverge in
// the air band. Slew the envelopes with no allocations or blocking calls.
// The local RNG cannot change any simulated event, even in a long replay.
struct JourneyMixer {
    private var rng=RNG(seed:0x59776749)
    private var phase:Float=0,other:Float=0
    private var noise=P.zero,mid=P.zero,low=P.zero,dc=P.zero
    private var levels=F.zero,pitch=F.zero,pan=P.zero,hz:Float=85
    private var tail=0
    mutating func sample(_ s:JourneySound)->P {
        if s.hasSource {
            if tail==0 {hz=s.hz;pitch.z=s.drift}
            tail=18000
        } else if tail>0 {
            tail-=1
        } else {return .zero}
        pan+=(s.placement-pan)*0.00125
        levels+=(F(s.bass,s.rolling,s.air,s.narrow)-levels)*0.00112
        pitch+=(F(s.tone,s.second,s.drift,0)-pitch)*0.00074
        hz+=(s.hz-hz)*0.00065
        phase+=hz*(tau/48000);other+=hz*pitch.z*(tau/48000)
        if phase>=tau {phase-=tau}
        if other>=tau {other-=tau}
        let mixed=sin(phase)*pitch.x+sin(other)*pitch.y+sin(phase*2)*levels.w
        let center=rng.r(-1,1)
        let hiss=0.75*P(repeating:center)+0.25*P(rng.r(-1,1),rng.r(-1,1))
        noise+=(hiss-noise)*0.49
        mid+=(noise-mid)*0.176
        low+=(mid-low)*0.035
        dc+=(low-dc)*0.005
        let body=(low-dc)*levels.x+(mid-low)*levels.y
        return (body+(noise-mid)*levels.z+P(repeating:mixed))*pan
    }
}
