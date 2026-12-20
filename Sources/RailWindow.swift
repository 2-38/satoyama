import Foundation
import simd

// An observation seat in the passenger car. The platform always lies on
// the +z side, even when the next service reverses direction. Between
// services, watch the same station rather than entering the portal mesh.
struct RailWindow {
    var platform=false
    // Only the automatic change between overview and compartment should
    // dissolve. A deliberate window change immediately shows the new view.
    private(set) var inCar:Bool?
    private(set) var capture=false
    private(set) var blend:Float=1
    init(platform:Bool=false) {self.platform=platform}
    mutating func step(_ r:Railway.Run,_ dt:Double) {
        let next=riding(r)
        capture=inCar != nil && next != inCar
        blend=capture ? 0:min(1,blend+Float(max(0,min(0.1,dt)))/0.36)
        inCar=next
    }
    var title:String {platform ? "ホーム側":"村側"}
    var side:Float {platform ? 1:-1}

    struct Seat {
        let local:V
        let half:Float
        let distance:Float
        let glass:V
    }
    func seat(_ r:Railway.Run)->Seat {
        let l=r.line,side=self.side*r.direction
        let pitch:Float,center:Float,high:Float,half:Float
        if l.express {
            let left=l.entrance+l.opening*0.5
            pitch=(12.844-left)/7
            center=left+2.5*pitch
            half=pitch*0.373-0.051
            high=2.4975
        } else {
            pitch=l.sashPitch
            // Look past, never through the riders on the longitudinal
            // bench. The boarded-up pane of the returning tram is on -z.
            center=0
            half=(pitch-0.11)/2-0.019
            high=l.floor+1.316
        }
        let depth=l.halfWidth-(l.express ? 0.039:0.036)
        let d:Float=l.express ? 0.658:0.524
        let local=V(center-(l.express ? 0.049:0),high-(l.express ? 0.074:0.068),(depth-d)*side)
        return Seat(local:local,half:half,distance:d,glass:V(center,high,depth*side))
    }

    func riding(_ r:Railway.Run)->Bool {
        if !r.active {return false}
        let x=r.x+seat(r).local.x*r.direction
        return abs(x)<Railway.mouth-2.72
    }

    func lens(_ r:Railway.Run,reduced:Bool,angle:Float=0,tilt:Float=0,zoom:Float=1)->Camera {
        guard riding(r) else {
            // The observer can join either direction at the tunnel mouth.
            return Camera(center:V(-6.06,4.08,45.5),yaw:0.32,pitch:0.585,radius:65.34)
        }
        let bay=seat(r)
        let step=r.distance/11.6
        let phase=step-floor(step)
        let rolling=smooth(0.21,4.1,r.speed)
        let response:Float=reduced ? 0:rolling*(r.line.express ? 0.0017:0.0038)
        let kick=sin(phase*tau*6)*exp(-phase*12)
        let lift=response*(0.49*sin(step*tau*2)+0.88*kick)
        let lean=response*0.81*sin(step*tau)
        let approach=bay.distance*min(0.42,max(-0.18,zoom-1))
        // When at rest face the station name below the small transom.
        // Smoothly look back down the river before crossing the bridge.
        let board:Float=platform || r.line.express || r.pass || reduced ? 0:
            1-smooth(0.05,4.77,abs(r.x-Railway.stop))
        let eye=r.world(bay.local)+V(lean,lift-board*0.088,side*approach)
        let yaw=(platform ? Float(0):Float.pi)+angle+(1-board)*0.083*side*r.direction
        let pitch:Float=(platform ? 0.077:0.143)+tilt-0.417*board
        let forward=dir(yaw)*cos(pitch)-up*sin(pitch)
        // Clamp the point being looked at in the plane of the glass.
        // Dragging and leaning away must not move the sightline onto a
        // mullion, the catch or a rounded corner of the reveal.
        let middle=r.world(bay.glass)
        let onGlass=eye+forward*((middle.z-eye.z)/forward.z)
        let w=bay.half-(r.line.express ? 0.067:0.043)
        let high:Float=r.line.express ? 0.303:0.136
        let low:Float=r.line.express ? -0.298:-0.323
        let h=min(high,max(low,onGlass.y-middle.y))
        let x=min(w,max(-w,onGlass.x-middle.x))
        let ray=normalize(middle+V(x,h,0)-eye)
        return Camera.watch(from:eye,to:eye+ray*6.2)
    }
}

extension Game {
    func toggleRailWindow() {
        guard var view=excursion,view.town == .railway,
              let r=Railway.run(world,renderer.fraction) else {return}
        if r.line.closed {
            say("戦時の運休中です。旅客列車の再開後に車窓を見られます")
            return
        }
        if case let .town(_,index)=view.destination,view.trainSeat != nil {
            showTown(.railway,index)
        } else {
            let seat=RailWindow()
            view.trainSeat=seat
            view.lens=seat.lens(r,reduced:reduceMotion)
            view.angle=0;view.tilt=0;view.magnification=1
            excursion=view
            renderer.resetWeatherBlend()
            refresh()
        }
    }

    func crossCarriage() {
        guard var v=excursion,let old=v.trainSeat,
              let r=Railway.run(world,renderer.fraction) else {return}
        renderer.outgoing=nil
        let seat=RailWindow(platform:!old.platform)
        v.trainSeat=seat
        v.angle=0;v.tilt=0;v.magnification=1
        v.lens=seat.lens(r,reduced:reduceMotion)
        excursion=v
        renderer.resetWeatherBlend()
        refresh()
    }
}
