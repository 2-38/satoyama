import Foundation
import simd

// The mountain side of the diorama. Longitudinal coordinates are world x,
// the platform is on +z, distances are metres and the clock is in seconds.
// The timetable, including pauses, can be sampled in either time direction.
enum Railway {
    static let track:Float=45.25
    static let top:Float=5.15
    static let stop:Float = -23
    static let hall=P(-37.75,55.12)
    static let mouth:Float=50
    static let lining:Float=67
    static let bridge:ClosedRange<Float> = -3...17
    static let platform:ClosedRange<Float> = -44 ... -4

    // Same height function for the board and the neighbouring land in an
    // aerial view. Match the 20 cm forest grid exactly at the joint.
    static func creek(_ z:Float)->Float {6.42+1.16*sin(z*0.53)+0.46*cos(z*0.89)}
    static func elevation(_ p:P)->Float {
        let x=p.x,z=p.y,r=abs(x),d=abs(z-track)
        if z<=36 && r<=36 {return ground(p)}
        let ridge=0.37+0.22*sin(0.38*x+0.081*z)+0.12*cos(0.66*z-0.48*x)
        let plain=0.53+0.09*cos(0.19*x+0.53*z)
        let atEdge=(1-smooth(67,72,r))*smooth(36,39,z)*(1-smooth(55,58,z))
        // The abutments hold a short, sheer cut. Beyond their return
        // walls the ground can slope down into the gully on both sides.
        let apron=smooth(2.53,5.52,d)
        let toe=apron*(3.95+0.63*sin(1.301*z))
        let ravine=smooth(-3,-2.5+toe,x)*(1-smooth(16.5-toe,17,x))
        let stream=abs(x-creek(z))
        let wet=smooth(38.12,40.15,z)*(1-smooth(54.19,55.92,z))
        let seep=wet*(1-smooth(0.31+0.156*sin(z*1.38),1.579+0.131*sin(z*1.61),stream))
        let meadow=plain+atEdge*(ridge+smooth(2.5,5.8,d)*ridge*0.73)
        let slope=1-smooth(1.99,8.61,d)
        let yard=smooth(-48,-43,x)*(1-smooth(-5,-3,x))*smooth(45,47,z)*(1-smooth(51.5,58,z))
        let earth=max(slope,yard)*(1-ravine)*(1-smooth(67,72,r))
        let bed=top-0.408
        var y=meadow+(bed-meadow)*earth
        y-=atEdge*ravine*(0.17+seep*(meadow-0.26))
        if r>42 && d<12.42 {
            // Flatten the lip above the arch, with the high point farther
            // back. The retaining walls taper out into a rounded hillside.
            let crag=0.44+0.36*sin(x*0.75+z*0.33)+0.2*cos(x*0.21-z*0.63)
            let summit=14.01+2.52*crag+1.36*sin(x*0.28-z*0.23)
            let lip=12.531+0.914*crag+0.228*cos(d*1.71)
            let crown=lip+(summit-lip)*smooth(mouth,mouth+7.91,r)
            let shoulder=smooth(5.51,8.12,d)
            let cut=49.5-(4.491+1.126*cos(z*1.43+x*0.04))*shoulder
            let rise=smooth(cut,mouth+0.932*shoulder,r)
            let drop=smooth(64.26+1.61*crag,72,r)
            let face=0.321*sin(0.831*x+0.13*z)+0.417*cos(0.513*x+0.234*z)
            let flank=smooth(mouth,mouth+3.6,r)
            let width:Float=p.y>track ? 9.05+flank*(2.29+face):9.05
            let thickness=3.614+flank*face
            let layer=smooth(thickness,width,d)
            let hillside=layer+0.512*sin(x*0.673+z*1.473)*layer*(1-layer)*flank
            let hill=rise*(1-drop)*(1-hillside)
            y+=hill*(crown-y)
        }
        // The only crossing to Yamaai station goes below the running line.
        let path=1-smooth(1.46,1.93,abs(x+30))
        let stair=smooth(-30,-28.5,x)*(1-smooth(-19,-16,x))*smooth(51.4,53,z)
        y+=(0.534-y)*max(path,stair)*(1-smooth(56,58,z))
        let join=(1-smooth(36,40,z))*(1-smooth(36,39,r))
        return y+(ground(P(min(36,max(-36,x)),36))-y)*join
    }

    struct Line:Equatable {
        let kind:Horizons.Rail
        let closed,recovery:Bool
        init(_ horizons:Horizons) {
            kind=horizons.rail
            closed=horizons.wartime
            recovery=horizons.recovery
        }
        var active:Bool {kind != .none}
        var steam:Bool {kind == .steam}
        var express:Bool {kind == .express}
        var powered:Bool {active && !steam}
        var key:Int {kind.rawValue+(closed ? 10:recovery ? 20:0)}
        // Gauge is measured *between* the two inside rail-head faces.
        var gauge:Float {express ? 1.435:1.067}
        var head:Float {express ? 0.065:0.06}
        var rail:Float {(gauge+head)*0.5}
        var floor:Float {steam ? 1.04:express ? 1.12:0.93}
        var halfWidth:Float {steam ? 1.28:express ? 1.465:1.165}
        var lip:Float {halfWidth+0.064}
        var half:Float {steam ? 12.87:express ? 18.87:4.91}
        var focus:Float {steam ? 8.52:express ? 13.45:1.66}
        var entrance:Float {steam ? 2.51:express ? 2.69:3.33}
        var opening:Float {steam ? 0.89:express ? 1.27:1.02}
        var centralPanes:Int {steam ? 5:7}
        var sashPitch:Float {(2*entrance-opening)/Float(centralPanes)}
        var dwell:Float {steam ? 14.6:recovery ? 16.8:express ? 10.8:12.6}
        var interval:Float {recovery ? 4.8:2.3}
        var cruise:Float {steam ? 5.82:recovery ? 3.52:express ? 11.6:6.38}
        var acceleration:Float {steam ? 0.63:recovery ? 0.42:express ? 0.96:0.78}
        var designation:String {
            if recovery {return "復旧列車"}
            return steam ? "蒸気機関車":express ? "高速列車":"電車"
        }
    }

    // Integral of a cubic ease-out. Each service arrives
    // from beyond the board: arrive cruising, brake to a stop, depart.
    // Limit peak acceleration even on the shorter approach from the west.
    struct Leg {
        let length,speed,coast,brake:Float
        var time:Float {coast+brake}
        init(_ distance:Float,_ line:Line) {
            length=distance
            speed=min(line.cruise,sqrt(distance*line.acceleration/0.75))
            brake=1.5*speed/line.acceleration
            coast=max(0,distance/speed-brake*0.5)
        }
        func approaching(_ t:Float)->P {
            if t<=0 {return P(0,speed)}
            if t>=time {return P(length,0)}
            if t<=coast {return P(t*speed,speed)}
            let u=(t-coast)/brake
            let moved=u-u*u*u*(1-0.5*u)
            return P(speed*(coast+brake*moved),speed*(1-u*u*(3-2*u)))
        }
    }

    struct Service {
        let line:Line
        let direction:Float
        let nonStop:Bool
        let inbound,outbound:Leg
        var end:Float {mouth+line.half+0.12}
        var running:Float {nonStop ? 2*end/16.4:inbound.time+line.dwell+outbound.time}
        var duration:Float {running+line.interval}
        init(_ line:Line,_ d:Float,_ fast:Bool=false) {
            self.line=line
            direction=d
            nonStop=fast
            let end=mouth+line.half+0.12
            inbound=Leg(end+d*stop,line)
            outbound=Leg(end-d*stop,line)
        }
        func motion(_ t:Float)->P {
            if t<0 {return P(-end*direction,0)}
            if t>=running {return P(end*direction,0)}
            if nonStop {return P((t*16.4-end)*direction,16.4)}
            if t<inbound.time {
                let a=inbound.approaching(t)
                return P(direction*(a.x-end),a.y)
            }
            if t<=inbound.time+line.dwell {return P(stop,0)}
            let a=outbound.approaching(running-t)
            return P(direction*(end-a.x),a.y)
        }
    }

    struct Run {
        let service:Service
        let time:Float
        let x,speed:Float
        let clock:Double
        let train:Int
        var line:Line {service.line}
        var direction:Float {service.direction}
        var pass:Bool {service.nonStop}
        var stopped:Bool { !pass && dwell>=0 && dwell<=line.dwell && !line.closed }
        var dwell:Float {time-service.inbound.time}
        var door:Float {
            guard stopped else {return 0}
            return smooth(0.56,1.42,dwell)*(1-smooth(line.dwell-1.76,line.dwell-0.87,dwell))
        }
        var distance:Float {x*direction+service.end}
        var light:F {
            if line.closed {return .zero}
            return F(x,active ? direction:0,Float(line.kind.rawValue),door)
        }
        var active:Bool {!line.closed && abs(x)<mouth+line.half+0.1}
        func world(_ local:V)->V {
            V(x+direction*local.x,top+local.y,track+direction*local.z)
        }
        init(_ service:Service,_ t:Float,_ clock:Double=0,_ train:Int=0) {
            self.service=service
            time=t
            self.clock=clock
            self.train=train
            let k=service.motion(t)
            x=k.x;speed=k.y
        }
    }

    // Use the recorded body clock. A whole civil day contributes only a
    // fraction of a second; a change in the fast-forward rate cannot move
    // the train to a different service. Reduce in Double before animation.
    static func stamp(_ w:World,_ fraction:Float)->Double {
        let extra=Double(w.season?.elapsed ?? 0)/Double(Season.day)*0.31
        return max(0,(Double(w.tick)+(Double(sat(fraction))-1))*0.1+extra)
    }
    static func sample(_ line:Line,_ clock:Double)->Run {
        let toEast=Service(line,1),toWest=Service(line,-1)
        let flyEast=Service(line,1,true),flyWest=Service(line,-1,true)
        let period=Double(toEast.duration)+Double(toWest.duration)+(line.express ? Double(flyEast.duration)+Double(flyWest.duration):0)
        var phase=clock.truncatingRemainder(dividingBy:period)
        if phase<0 {phase+=period}
        let number=Int((clock/period).rounded(.down).truncatingRemainder(dividingBy:2048))*(line.express ? 4:2)
        if phase<Double(toEast.duration) {return Run(toEast,Float(phase),clock,number)}
        phase-=Double(toEast.duration)
        if !line.express || phase<Double(toWest.duration) {return Run(toWest,Float(phase),clock,number+1)}
        phase-=Double(toWest.duration)
        if phase<Double(flyEast.duration) {return Run(flyEast,Float(phase),clock,number+2)}
        return Run(flyWest,Float(phase-Double(flyEast.duration)),clock,number+3)
    }
    static func run(_ w:World,_ fraction:Float)->Run? {
        let line=Line(w.horizons)
        return line.active ? sample(line,stamp(w,fraction)):nil
    }
    static func status(_ w:World)->String? {
        guard let r=run(w,1) else {return nil}
        if r.line.closed {return "山あい駅　戦時の旅客運休"}
        if !r.active {return "山あい駅　次の列車を待つ"}
        let state:String
        if r.pass {state="通過"}
        else if r.stopped {
            if r.dwell<1.42 {state="到着"}
            else if r.dwell>r.line.dwell-1.76 {state="発車準備"}
            else {state="乗り降り"}
        } else if bridge.contains(r.x+r.direction*r.line.focus) {state="鉄橋を渡る"}
        else if r.dwell<0 {state="山あい駅へ"}
        else {state="山あい駅を出発"}
        return r.line.designation+"　"+state
    }

    static func view(_ w:World,_ fraction:Float,after previous:Camera?=nil,
                     elapsed:Float=0,reduced:Bool=false)->Camera? {
        guard let run=run(w,fraction) else {return nil}
        return camera(run,after:previous,elapsed:elapsed,reduced:reduced)
    }

    // Keep the eye on the platform side. The station building, overhead-line
    // supports, signals and bridge piers use the other side or the back wall.
    // As a service leaves, let the coaches file into the portal rather than
    // following the driver into a solid mountain. Both successive trips use
    // that same framing while nothing is in sight.
    static func camera(_ run:Run,after previous:Camera?=nil,elapsed:Float=0,reduced:Bool=false)->Camera {
        if run.line.closed {
            return Camera(center:V(-23.4,top+1.62,track+1.9),yaw:-0.35,pitch:0.26,radius:5.04)
        }
        let line=run.line
        let x=run.x,d=run.direction
        let station:Float=run.pass ? 0:1-smooth(0.42,11,abs(x-stop))
        let follow:Float=line.focus+(line.entrance-line.focus)*station
        let window:Float=line.express ? 3.35:2.16
        let near:Float=min(mouth-window,max(window-mouth,x+d*follow))
        let portal:Float=smooth(34,49,abs(x+d*follow))
        let target:Float=max(-47.5,min(47.5,near))-station*0.342
        let facing:Float=target<0 ? 1:-1
        let trackAngle=(line.express ? Float(0.996):line.steam ? 0.726:0.757)*d
        let running:Float=trackAngle*(1-station*0.81)
        // The last cars still need time to pass after the cab is inside.
        // Let the follow shot turn through that interval. A short
        // high-speed pan just before the mouth would reverse too abruptly.
        let leaving:Float=line.express && d*target>0 ? smooth(24,60,abs(x+d*follow)):portal
        let angle:Float=(running+(facing*0.93-running)*leaving)*(reduced ? 0.801:1)
        let speed:Float=line.express ? 10.21:line.steam ? 9.321:8.177
        let pull:Float=station*(speed-6.21)
        let radius:Float=speed-pull+portal*(8.75-speed)+(reduced ? 0.62:0)
        let pitch:Float=0.121+0.383*station+portal*0.104+(reduced ? 0.048:0)
        let moving:Float=line.steam ? 2.541:line.express ? 2.211:2.432
        let aimY:Float=top+moving+(1.468-moving)*station+0.312*portal
        let air:Float=station*1.723
        let center=V(target,aimY,track+air)
        var lens=Camera(center:center,yaw:angle,pitch:pitch,radius:radius)
        if let prior=previous,elapsed>0,distance(prior.center,center)<3.8,abs(prior.yaw-angle)<0.9 {
            let t=min(0.1,elapsed)
            let softness:Float=1-exp(-t*(reduced ? 6:10))
            let offset=prior.center-center
            let retained:Float=min(1,0.91/max(0.001,length(offset)))*(1-softness)
            lens.center=center+offset*retained
            lens.yaw=angle+min(0.31,max(-0.31,prior.yaw-angle))*(1-softness)
            lens.pitch=pitch+(prior.pitch-pitch)*(1-softness)
            lens.radius=radius+min(1.36,max(-1.36,prior.radius-radius))*(1-softness)
        }
        let room:Float=max(4.8,52.46-lens.center.z)
        let depth:Float=cos(lens.yaw)*cos(lens.pitch)
        lens.radius=min(lens.radius,room/max(0.32,depth))
        return lens
    }

    // Straight contact wire with a small alternating stagger on the modern
    // line. Both the train and the fixed copper use these same line segments.
    static let posts:[Int]=[-50,-34,-18,-3,17,33,50]
    static func contact(_ x:Float,_ line:Line)->P {
        let i=min(posts.count-2,max(0,(posts.firstIndex{Float($0)>x} ?? posts.count)-1))
        let a=Float(posts[i]),b=Float(posts[i+1])
        let t=sat((x-a)/(b-a))
        let low=floor(t*10)*0.1
        let u=(t-low)*10
        func sag(_ p:Float)->Float {0.076*p*(1-p)}
        let fall=sag(low)+(sag(low+0.1)-sag(low))*u
        let stagger:Float=line.express ? (i%2==0 ? 0.14:-0.14)*(1-2*t):0
        return P((line.express ? 5.21:5.13)-fall,stagger)
    }
}

extension Mesh {
    static func railwayStaticKey(_ w:World)->Int {
        let horizon=w.horizons
        let extra=horizon.airShuttle ? (w.setting.coastline ? 300:200):horizon.solarStation ? 100:0
        return Railway.Line(horizon).key+extra
    }
    func railwayStatic(_ w:World) {
        let line=Railway.Line(w.horizons)
        guard line.active else {return}
        pose()
        railwayLandscape(line,terminal:w.horizons.airShuttle)
        pose()
        if w.horizons.solarStation {StationPower.build(self)}
        if w.horizons.airShuttle {AirShuttle.deck(self,coast:w.setting.coastline)}
        pose()
    }

    func railway(_ w:World,_ fraction:Float) {
        guard let run=Railway.run(w,fraction) else {return}
        pose()
        railwayPassengers(run,w)
        railwayStock(run,w)
        pose()
    }
}
