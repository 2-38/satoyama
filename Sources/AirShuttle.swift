import Foundation
import simd

// Local sightseeing and transfer service on a compressed scale. One
// rotorcraft, two equal legs, a reversible clock. A screen saver can
// reproduce it from the same public scene with no rider manifest.
struct AirShuttle {
    static let station=V(-10.13,10.38,53.82)
    static let harbour=V(18.13,1.46,-41.15)
    static let overlook=V(7.91,37.2,-19.7)
    static let leg:Float=72
    static let cruise:Float=41.45

    let base,velocity,nose,axis,right:V
    let speed,turn,thrust,spin,night,doors,seconds:Float
    let coast,returning:Bool
    var orientation:simd_float3x3 {simd_float3x3(columns:(right,axis,-nose))}
    // Cabin coordinates are right, up and aft, relative to the skid plane.
    func world(_ p:V)->V {base+orientation*p}
    var center:V {base+axis*1.21}
    var status:String {
        let port=coast ? "浜のりば":"上空"
        if seconds<=12.5 {return returning ? (coast ? "浜のりば・駅行き":"折り返し"):"山あい駅・"+(coast ? "浜行き":"周遊")}
        if seconds>67 {return returning ? "山あい駅":port}
        if seconds<25 {return returning && !coast ? "周遊":"上昇"}
        if seconds>54 {return !returning && !coast ? "村の上空":(returning ? "山あい駅":"浜のりば")+"へ降下"}
        return returning ? "山あい駅へ":coast ? "浜のりばへ":"周遊"
    }
    static func clock(_ w:World,_ fraction:Float)->Float {
        Float(Railway.stamp(w,fraction).truncatingRemainder(dividingBy:Double(2*leg)))
    }
    init(_ w:World,_ fraction:Float) {
        self.init(Self.clock(w,fraction),coast:w.setting.coastline,
                  night:smooth(-0.5,0.51,abs(w.hour-12)-w.daylight*0.5))
    }

    // Value, velocity and acceleration of the same quintic ease.
    // Both derivatives vanish at the two ends of a segment.
    private static func glide(_ a:Float,_ b:Float,_ t:Float)->V {
        let dt=b-a,x=sat((t-a)/dt),u=x*(1-x)
        return V(x*x*x*(10+x*(6*x-15)),30*u*u/dt,60*u*(1-2*x)/(dt*dt))
    }
    // Integral of smoothstep. A rotor is motionless during boarding.
    private static func powered(_ start:Float,_ stop:Float,_ t:Float)->Float {
        let d=stop-start,x=sat((t-start)/d)
        return d*x*x*x*(1-0.5*x)+max(0,t-stop)
    }
    init(_ stamp:Float,coast:Bool,night:Float) {
        let half=Self.leg
        let sample=stamp.truncatingRemainder(dividingBy:2*half)
        let clock=sample<0 ? sample+2*half:sample
        let back=clock>=half
        let t=back ? clock-half:clock
        let end=coast ? Self.harbour:Self.overlook
        let from=back ? end:Self.station,to=back ? Self.station:end
        let sea=end-Self.station
        let outward=normalize(V(sea.x,0,sea.z))
        let route=V(to.x-from.x,0,to.z-from.z)
        let direction=normalize(route),normal=cross(direction,up)
        let climb=Self.glide(12.5,32.25,t)
        let approach=Self.glide(48.4,67,t)
        let s=Self.glide(23.5,55,t)
        let path=Self.cruise-from.y,descent=to.y-Self.cruise
        let lift=climb*path+approach*descent
        // Outbound and return flights make a shallow loop. End points
        // and tangents of both curves meet the vertical part of each leg.
        let bend:Float=coast ? 8.75:14
        let side=bend*(1-cos(tau*s.x))*0.5
        let slope=bend*tau*0.5*sin(tau*s.x)
        let curvature=bend*tau*tau*0.5*cos(tau*s.x)
        let tangent=route+normal*slope
        base=from+route*s.x+normal*side+up*lift.x
        let v=tangent*s.y+up*lift.y
        let a=tangent*s.z+normal*(curvature*s.y*s.y)+up*lift.z
        let head=atan2(outward.x,outward.z)
        let pivot=Self.glide(52.8,66.8,t)
        let drift=atan2(slope,length(route))
        let heading=head+(back ? Float.pi:0)+Float.pi*pivot.x-drift
        let load=up*9.81+a+V(v.x,0,v.z)*0.075
        let top=normalize(load)
        let span=normalize(cross(dir(heading),top))
        right=span;axis=top;nose=normalize(cross(top,span))
        velocity=v
        speed=length(v)
        turn=Float.pi*pivot.y
        let offFrom=back && !coast
        let offTo = !back && !coast
        let start=offFrom ? 1:smooth(8,12.25,t)
        let stop=offTo ? 0:smooth(67.42,70.83,t)
        thrust=start*(1-stop)
        // Complete an integer number of rotor turns on the ground.
        let energised=Self.powered(8,12.25,t)
        let limit=Self.powered(67.42,70.83,t)
        let running=(offFrom ? t:energised)-(offTo ? 0:limit)
        let cycle:Float=coast ? 59:131
        let offset:Float=offFrom ? half-10.125:0
        let hz:Float=coast ? 1180/cycle:2620/cycle
        spin=((running+offset)*hz).truncatingRemainder(dividingBy:1)*tau
        let atStart=offFrom ? 0:1-smooth(5.14,7.24,t)
        let atEnd=offTo ? 0:smooth(70.98,72,t)
        doors=max(atStart,atEnd)
        returning=back;self.coast=coast;seconds=t;self.night=night
    }

    // The passenger's eye is inside the forward glazing. Sweep the head
    // around this point rather than orbiting through the canopy.
    func camera(_ index:Int,aspect:Float,angle:Float=0,tilt:Float=0,
                zoom:Float=1,reduced:Bool=false)->Camera {
        if index==1 {
            let high=smooth(13,39,base.y)
            // In a 16:10 window the passenger sits slightly farther back.
            // At more extreme portrait ratios the side gauges leave the
            // framing rather than pulling the eye through the second seat.
            let inset=min(0.105,max(0,0.86*(1.778/aspect-1)))
            let eye=world(V(0,1.589+0.038*high,-0.897-0.041*high+inset+0.381*(zoom-1)))
            let down:Float=0.271+0.167*high+tilt
            let heading=atan2(nose.x,nose.z)-angle
            let ray=dir(heading)*cos(down)-up*sin(down)
            return Camera.watch(from:eye,to:eye+ray*8.1)
        }
        let wide=max(1,min(2.4,1.37/max(0.4,aspect)))
        if index==2 || reduced {
            let eye=V(80.9,69.2,23.94)
            let focus=V(2.1,17.3,coast ? 6:14.6)
            return Camera.watch(from:focus+(eye-focus)*wide,to:focus)
        }
        // Keep the eye on the open side of each terminal. Avoid following
        // the half-turn at touchdown with a sudden swing around the cabin.
        let mix=smooth(-27,45,base.z)
        let a:Float=0.98+angle+mix*1.32
        let r:Float=(8.45+0.5*mix)*wide*zoom
        let pitch=max(0.16,min(1.32,0.33+0.24*smooth(8,39,base.y)+tilt))
        return Camera(center:center,yaw:a,pitch:pitch,radius:r)
    }
}
