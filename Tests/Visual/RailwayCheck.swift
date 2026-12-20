import AppKit
import Foundation
import MetalKit
import simd

#if RAILWAY_CHECK
// Headless stand-in. Never create a window, start a save or issue a command.
final class Application: NSObject, NSApplicationDelegate {
    var window:NSWindow?
}
@main struct CheckRail {
    static func main() throws {
        try RailwayCheck.run(Renderer(Study.value(MTLCreateSystemDefaultDevice())))
    }
}
#endif

enum RailwayCheck {
    static let arguments=CommandLine.arguments
    static var venue:String {
        if let k=arguments.firstIndex(of:"--output"),k+1<arguments.count {return arguments[k+1]}
        return ".build/railway"
    }
    static func origin(_ seed:UInt64=37)->Archive {
        let bay=Region.japan(false)
        var s=Setting()
        s.coastline=true;s.terrain=1;s.latitude=bay.lat;s.climate=bay.climate
        s.altitude=Float(bay.heights.reduce(0){$0+max($1,0)})/Float(bay.heights.count)
        return Archive.natural(seed:seed,setting:s,region:bay,at:Date(timeIntervalSince1970:1_797_224_400),
                         zone:TimeZone(secondsFromGMT:32400)!)
    }
    static func finite(_ v:F)->Bool {
        v.x.isFinite && v.y.isFinite && v.z.isFinite && v.w.isFinite
    }
    static func verifyMesh(_ m:Mesh) {
        Study.require(m.i.count%3==0 && m.i.allSatisfy{Int($0)<m.v.count},"bad railway indices")
        for (j,v) in m.v.enumerated() {
            Study.require(finite(v.p) && finite(v.n) && finite(v.c),"nonfinite railway vertex \(j)")
        }
        if let transparent=m.gauze {verifyMesh(transparent)}
    }

    // Read the actual copper geometry rather than asking contact() the
    // same question twice. Average each pentagonal section of a rod.
    struct Wire {
        let pieces:[(V,V)]
        init(_ fixed:Mesh,_ line:Railway.Line) {
            let copper=rgb(0x615044)
            let p=fixed.v.filter{$0.c.xyz==copper && $0.n.w==7}.map{$0.p.xyz}
            Study.require(p.count==(line.powered ? 620:0),"wire sections")
            var found=[(V,V)]()
            for j in stride(from:0,to:p.count,by:10) {
                var a=V.zero,b=V.zero
                for v in 0..<5 {a+=p[j+2*v];b+=p[j+2*v+1]}
                a*=0.2;b*=0.2
                found.append(a.x<b.x ? (a,b):(b,a))
            }
            pieces=found
        }
        func underside(_ x:Float)->V {
            for (a,b) in pieces where x>=a.x-0.0001 && x<=b.x+0.0001 {
                return a+(b-a)*((x-a.x)/(b.x-a.x))-up*0.012
            }
            Study.fail("wire missing at x=\(x)")
        }
    }

    // Camera tests measure the fixed scenery itself. Index the relevant
    // triangles by metre, then test the lens axis and distance to each
    // triangle's enclosing box, a conservative lower bound on clearance.
    struct Wall {
        let a,e,f,lo,hi:V
        init(_ p:V,_ q:V,_ r:V) {
            a=p;e=q-p;f=r-p
            lo=simd_min(p,simd_min(q,r));hi=simd_max(p,simd_max(q,r))
        }
        func separation(_ p:V)->Float {
            length(simd_max(.zero,simd_max(p-hi,lo-p)))
        }
        func blocks(_ p:V,_ ray:V)->Bool {
            let h=cross(ray,f),det=dot(e,h)
            if abs(det)<0.0000001 {return false}
            let s=p-a,u=dot(s,h)/det
            if u<0 || u>1 {return false}
            let q=cross(s,e),v=dot(ray,q)/det
            if v<0 || u+v>1 {return false}
            let t=dot(f,q)/det
            return t>0.001 && t<0.98
        }
    }
    struct Fixed {
        var bins=Array(repeating:[Wall](),count:160)
        init(_ m:Mesh) {
            for j in stride(from:0,to:m.i.count,by:3) {
                let a=m.v[Int(m.i[j])].p.xyz
                let b=m.v[Int(m.i[j+1])].p.xyz
                let c=m.v[Int(m.i[j+2])].p.xyz
                let wall=Wall(a,b,c)
                if wall.hi.y<6.32 || wall.hi.z<Railway.track || wall.lo.z>54 {continue}
                let lo=Int(floor(wall.lo.x)),hi=Int(floor(wall.hi.x))
                for x in lo...hi {bins[x+80].append(wall)}
            }
        }
        func test(_ camera:Camera)->(Float,Bool) {
            let p=camera.eye,q=camera.center
            let lo=Int(floor(min(p.x-1,q.x))),hi=Int(floor(max(p.x+1,q.x)))
            var d:Float=1,hit=false
            for x in lo...hi {
                for wall in bins[x+80] {
                    d=min(d,wall.separation(p))
                    if !hit && wall.blocks(p,q-p) {hit=true}
                }
            }
            return (d,hit)
        }
    }

    // Include the new land in the shape tests. Read the generated strips
    // and triangle faces directly, also checking a rectangular clear space
    // around the rolling stock throughout each tunnel.
    static func landscape(_ m:Mesh) {
        let sill=m.v.lazy.filter{$0.n.w==1 && $0.p.z==36 && abs($0.p.x)<=36}
        var seam:Float=0
        for v in sill {seam=max(seam,abs(v.p.y-ground(P(v.p.x,36))))}
        Study.require(sill.count==361 && seam<0.00001,"board seam")
        let water=m.v.filter{$0.n.w==109 && $0.p.y<0.4}.map{$0.p.xyz}
        Study.require(water.count>=200 && water.count%2==0,"stream absent")
        var bank:Float=10,deep:Float=10
        var wet=0
        for k in stride(from:0,to:water.count,by:2) {
            let a=water[k],b=water[k+1]
            Study.require(a.x<b.x && a.z==b.z && a.y==b.y)
            if k>0 {
                let step=a.z-water[k-2].z
                Study.require(step>0 && step<0.167,"discontinuous stream")
            }
            for v in [a,b] {
                let y=Railway.elevation(P(v.x,v.z))
                bank=min(bank,y-v.y)
            }
            let center=P(0.5*(a.x+b.x),a.z)
            let depth=a.y-Railway.elevation(center)
            if (40.25...54.0).contains(a.z) {wet+=1;deep=min(deep,depth)}
            if k==0 || k==water.count-2 {Study.require(depth<0,"exposed stream end")}
        }
        Study.require(wet>100 && deep>0.05 && bank>0.03,"stream above bank")
        var rocks=0,grass=0,tests=0
        for i in stride(from:0,to:m.i.count,by:3) {
            let p=m.v[Int(m.i[i])]
            let a=p.p.xyz,b=m.v[Int(m.i[i+1])].p.xyz,c=m.v[Int(m.i[i+2])].p.xyz
            if p.n.w==1 {
                let n=normalize(cross(b-a,c-a))
                Study.require(abs(n.y)>0.325,"grass stretched up a cut")
                grass+=1
            }
            if abs(a.x)<46 && abs(b.x)<46 && abs(c.x)<46 {continue}
            if p.n.w==24 {rocks+=1}
            let wall=Wall(a,b,c)
            if wall.hi.y<Railway.top+0.09 || wall.lo.y>Railway.top+4.23 {continue}
            if wall.hi.z<Railway.track-3.26 || wall.lo.z>Railway.track+3.26 {continue}
            for d:Float in [-1,1] {
                for h:Float in [0.093,1.25,2.51,3.69,4.227] {
                    for z:Float in [-1.65,-1,0,1,1.65] {
                        let eye=V(d*47,Railway.top+h,Railway.track+z)
                        Study.require(!wall.blocks(eye,east*(d*19.081)),"tunnel obstruction")
                        tests+=1
                    }
                }
            }
        }
        print("landscape",sill.count,seam,"stream",wet,deep,bank,"slopes",grass,rocks,"tunnel",tests)
        Study.require(rocks>2000 && grass>10000 && tests>100)
    }

    static func timetable(_ day:Int,_ line:Railway.Line,_ fixed:Mesh) {
        let wire=Wire(fixed,line),walls=Fixed(fixed)
        let order:[Railway.Service]=[Railway.Service(line,1),Railway.Service(line,-1)]
            + (line.express ? [Railway.Service(line,1,true),Railway.Service(line,-1,true)]:[])
        let duration=order.reduce(0.0){$0+Double($1.duration)}
        let frames=Int(ceil(duration*60))
        var follow:Camera?,gentle:Camera?
        var near:Float=10,fastest:Float=0,turn:Float=0,step:Float=0,grab:Float=0
        var closest:Float=20,cabin:Float=20,mechanism:Float=0,accel:Float=0
        var nearestEye=V.zero
        var clips=0,doors=0,alighters=0,boarders=0,seen=0,shots=0
        var lastCamera:Camera?,lastRun:Railway.Run?
        var previous=[Int:Railway.Traveller]()
        var smallestPair="",closestTime:Double=0
        for i in 0...frames {
            let t=Double(i)/60,r=Railway.sample(line,t)
            let c=Railway.camera(r)
            Study.require(r.x.isFinite && abs(r.x)<=r.service.end+0.001)
            Study.require(r.speed>=0 && r.speed<=16.41)
            Study.require(r.door==0 || (r.speed==0 && r.x==Railway.stop && !r.pass))
            Study.require(c.eye.y>Railway.top && c.eye.z<52.48)
            if i%2==0 {
                follow=Railway.camera(r,after:follow,elapsed:1/30)
                gentle=Railway.camera(r,after:gentle,elapsed:1/30,reduced:true)
                for lens in [c,Study.value(follow),Study.value(gentle)] {
                    let (d,hit)=walls.test(lens)
                    if hit {clips+=1}
                    if d<near {near=d;nearestEye=lens.eye}
                }
            }
            if let prior=lastRun,let camera=lastCamera {
                fastest=max(fastest,distance(c.eye,camera.eye)*60)
                turn=max(turn,abs(camera.yaw-c.yaw)*60)
                if r.train==prior.train && prior.active && r.active {
                    step=max(step,abs(prior.x-r.x)*60)
                    if !r.pass {accel=max(accel,abs(prior.speed-r.speed)*60)}
                }
            }
            lastCamera=c;lastRun=r
            if line.closed {
                Study.require(!r.active && r.door==0 && Railway.travellers(r).isEmpty)
                continue
            }
            if line.steam {
                let left=Railway.Tank.crank(r,1),right=Railway.Tank.crank(r,-1)
                Study.require(abs(dot(left,right))<0.00001,"lost quarter phase")
                for side:Float in [-1,1] {
                    let (rear,pin,slide)=Railway.Tank.pins(r,side)
                    let span=Railway.Tank.drivers[1]-Railway.Tank.drivers[0]
                    mechanism=max(mechanism,abs(distance(pin,rear)-span),abs(distance(slide,pin)-Railway.Tank.length))
                    Study.require(abs(slide.y-Railway.Tank.radius)<0.00001,"crosshead lift")
                }
            }
            if line.powered {
                let local=Railway.collector(r)
                if !line.express {
                    let pole=distance(V(0,3.83,0),local-up*0.066)
                    mechanism=max(mechanism,abs(pole-3.355))
                } else {
                    Study.require(abs(local.z)<0.661,"wire beyond collector")
                }
                let p=r.world(local)
                if abs(p.x)<=Railway.mouth {
                    grab=max(grab,distance(p,wire.underside(p.x)))
                }
            }
            let focus=r.world(V(line.focus,2,0))
            if abs(focus.x)<45 && (r.pass || abs(r.x-Railway.stop)>9.95) {
                shots+=1
                let view=ViewCone(c,1600,900,.zero)
                let diff=focus-view.eye
                if view.sees(diff,dot(view.direction,diff),0) {seen+=1}
            }
            let actors=Railway.travellers(r)
            var next=[Int:Railway.Traveller]()
            for (index,current) in actors.enumerated() {
                Study.require(next[current.id]==nil,"duplicate passenger")
                next[current.id]=current
                let foot=current.foot,z=foot.z-Railway.track
                if let earlier=previous[current.id] {
                    let moved=distance(earlier.foot,foot)*60
                    let was=earlier.foot.z-Railway.track
                    if z>line.halfWidth+0.15 && was>line.halfWidth+0.15 {
                        Study.require(moved<1.47,"platform discontinuity, \(day), \(t), \(moved)")
                    }
                    if (z>line.halfWidth) != (was>line.halfWidth) {
                        Study.require(r.door>=0.9999 && r.speed==0,"boarding outside dwell")
                        if current.role == .alight {alighters+=1}
                        else if current.role == .board {boarders+=1}
                        else {Study.fail("crossed the bodywork")}
                    }
                }
                if (current.role == .board || current.role == .alight) && abs(z-line.halfWidth)<0.267 {
                    let atDoor=abs(abs(foot.x-Railway.stop)-line.entrance)
                    Study.require(atDoor<0.091 && r.door>0.999,"passenger not clear of door")
                    doors+=1
                }
                for other in actors[..<index] {
                    let clearance=distance(foot,other.foot)
                    if z>line.halfWidth || other.foot.z>Railway.track+line.halfWidth {
                        if clearance<closest {
                            closest=clearance;closestTime=t
                            smallestPair="\(current.id)/\(other.id)"
                        }
                    } else {
                        cabin=min(cabin,clearance)
                    }
                }
            }
            previous=next
        }
        print("scan",day,"frames",frames,"m/s",step,"accel",accel,"lens speed",fastest,"turn",turn)
        print("clearance",day,"near",near,nearestEye,"blocked",clips,"focus",seen,shots,"wire",grab,"link",mechanism)
        print("passengers",day,"crossed",alighters,boarders,"threshold",doors,"separation",closest,"at",closestTime,"pair",smallestPair,"cabin",cabin)
        Study.require(line.closed ? alighters+boarders==0:alighters==4 && boarders==4)
        Study.require(mechanism<0.00001 && grab<0.00005,"mechanical contact")
        Study.require(accel<=line.acceleration+0.006,"braking")
        Study.require(step<=16.411 && clips==0 && near>0.364,"unsafe camera")
        Study.require(turn<1.41 && seen==shots,"lost focus or abrupt pan")
        Study.require(closest>=0.516 && cabin>=0.491,"people overlapped")
    }

    // All sampled villages and frames below use actual game actions or
    // regular steps, including the approach to the selected service.
    static func next(_ initial:World,_ predicate:(Railway.Run)->Bool)->World {
        var w=initial
        Study.require(w.season?.span==1)
        for _ in 0..<2400 {
            let run=Study.value(Railway.run(w,1))
            if predicate(run) {return w}
            w.step()
        }
        Study.fail("no matching service")
    }
    static func wait(_ w:World,_ age:Float,_ direction:Float=1)->World {
        next(w){!$0.pass && $0.direction==direction && $0.dwell>=age && $0.dwell<age+0.112}
    }
    static func overBridge(_ w:World,_ direction:Float=1,_ passing:Bool=false)->World {
        next(w){r in
            let x=r.x+direction*r.line.focus
            return r.pass==passing && r.direction==direction && x>=6.625 && x<8.325
        }
    }
    static func compare(_ previous:World,_ current:World) {
        Study.require(previous.tick==current.tick && previous.horizons==current.horizons)
        Study.require(previous.rng.seed==current.rng.seed && previous.earthRNG.seed==current.earthRNG.seed)
        Study.require(previous.ecology.rng.seed==current.ecology.rng.seed)
        Study.require(Railway.status(previous)==Railway.status(current))
        for f:Float in [0,0.278,1] {
            let a=Study.value(Railway.run(previous,f))
            let b=Study.value(Railway.run(current,f))
            Study.require(a.clock==b.clock && a.train==b.train && a.x==b.x && a.speed==b.speed && a.door==b.door)
            let pa=Railway.travellers(a),pb=Railway.travellers(b)
            Study.require(pa.count==pb.count)
            for (x,y) in zip(pa,pb) {
                Study.require(x.foot==y.foot && x.heading==y.heading && x.gait==y.gait)
            }
            let x=Railway.camera(a)
            let y=Railway.camera(b)
            Study.require(x.center==y.center && x.eye==y.eye)
        }
    }

    static func clockTests(_ w:World) {
        for rate in Season.rates {
            var next=w
            let step=Season.span(at:rate)
            next.season?.span=step
            let before=Railway.stamp(w,1)
            Study.require(before==Railway.stamp(next,1),"changing speed moved the train")
            next.step()
            let delta=Railway.stamp(next,1)-before
            Study.require(delta>=0.0999999 && delta<0.104,"civil time advanced too far")
            var last=before
            for substep in 0...10 {
                let s=Railway.stamp(next,Float(substep)/10)
                Study.require(s>=last-0.0000001 && s<=before+0.104,"clock not monotone")
                last=s
            }
        }
        var distant=w
        distant.tick=Season.year*10_000-1
        distant.season?.elapsed=distant.tick
        let gap=Railway.stamp(distant,1)-Railway.stamp(distant,0)
        Study.require(abs(gap-0.1)<0.0002,"precision lost for long-lived archive")
    }

    static func continuity(_ archive:Archive,_ checks:[World])throws {
        Study.require(archive.validClock)
        let codec=PropertyListEncoder()
        codec.outputFormat = .binary
        let bytes=try codec.encode(archive.forStorage())
        let disk=try PropertyListDecoder().decode(Archive.self,from:bytes)
        Study.require(disk.validClock)
        compare(archive.world,disk.world)
        for moment in checks {
            let after=disk.past(moment.tick).world
            compare(moment,after)
            print("replay",after.tick,after.day,after.hour,Railway.status(after) ?? "-")
        }
        print("archive",disk.world.tick,disk.commands.count,disk.snapshots.count,bytes.count)
    }

    static func pixels(_ renderer:Renderer,_ world:World,_ camera:Camera)throws->[UInt8] {
        let width=960,height=540
        let config=MTLTextureDescriptor.texture2DDescriptor(pixelFormat:.bgra8Unorm,width:width,height:height,mipmapped:false)
        config.usage=[.renderTarget,.shaderRead];config.storageMode = .shared
        let target=Study.value(renderer.device.makeTexture(descriptor:config))
        renderer.fraction=1
        renderer.camera=camera
        let cmd=renderer.draw(world,target)
        cmd.commit();cmd.waitUntilCompleted()
        if let error=cmd.error {throw error}
        var pixels=[UInt8](repeating:0,count:width*height*4)
        pixels.withUnsafeMutableBytes { data in
            target.getBytes(data.baseAddress!,bytesPerRow:4*width,from:MTLRegionMake2D(0,0,width,height),mipmapLevel:0)
        }
        return pixels
    }
    static func doorTest(_ renderer:Renderer,_ initial:World)throws {
        let closed=wait(initial,0.21),open=wait(closed,2.6)
        let run=Study.value(Railway.run(open,1))
        let lens=Railway.camera(run)
        let a=try pixels(renderer,closed,lens),b=try pixels(renderer,open,lens)
        let door=V(Railway.stop+run.line.entrance,Railway.top+run.line.floor+1.04,Railway.track+run.line.halfWidth)
        let cap=ViewCone(lens,960,540,.zero)
        let ray=door-lens.eye,depth=dot(ray,cap.direction)
        let x=Int(480+cap.scale*dot(ray,cap.across)/depth)
        let y=Int(270-cap.scale*dot(ray,cap.vertical)/depth)
        Study.require((20...939).contains(x) && (30...509).contains(y),"door off screen")
        var changed=0
        for row in y-30..<y+30 {
            for col in x-20..<x+20 {
                let i=4*(row*960+col)
                var diff=0
                for c in i..<(i+3) {diff+=abs(Int(a[c])-Int(b[c]))}
                if diff>45 {changed+=1}
            }
        }
        print("metal",initial.day,x,y,changed,"of",2400)
        Study.require(changed>208,"renderer did not show the door opening")
    }


    // Pass real passenger geometry through both leaves, including clothes,
    // arms and footwear. Test both train directions against the fixed lip.
    static func thresholds(_ world:World,_ line:Railway.Line) {
        var side:Float=2,top:Float=2
        var count=0
        if line.closed {return}
        for direction:Float in [-1,1] {
            let service=Railway.Service(line,direction)
            for i in 0...90 {
                let run=Railway.Run(service,service.inbound.time+Float(i)*0.1,1764+Double(i)*0.1,direction>0 ? 0:1)
                let active=Railway.travellers(run).contains {
                    ($0.role == .alight || $0.role == .board) && abs($0.foot.z-Railway.track-line.halfWidth)<0.56
                }
                if !active {continue}
                let mesh=Mesh()
                mesh.railwayPassengers(run,world)
                for vert in mesh.v {
                    let p=vert.p.xyz
                    if abs(p.z-Railway.track-line.halfWidth+0.071)>0.09 {continue}
                    let offset=abs(abs(p.x-Railway.stop)-line.entrance)
                    if offset>0.95 {continue}
                    side=min(side,0.5*line.opening*run.door-offset)
                    top=min(top,Railway.top+line.floor+2.033-p.y)
                    count+=1
                }
            }
        }
        print("jamb",world.day,count,side,top)
        Study.require(count>8000 && side>0.02 && top>0.019,"passenger clearance")
    }

    // The floor sample is outside the car body. It is checked just after
    // the door opens, before anyone has taken a step. The headlight test
    // compares a fixed point ahead of the train against the same empty line.
    static func night(_ renderer:Renderer,_ source:Archive)throws {
        var archive=source
        archive.advanceCalendar(6*Season.hour+3600)
        let dark=archive.world,line=Railway.Line(dark.horizons)
        if line.closed {
            Study.require(Study.value(Railway.run(dark,1)).light == .zero)
            return
        }
        let waiting=wait(dark,0.21),opening=wait(waiting,1.42)
        let lamp=overBridge(opening)
        let focus=Study.value(Railway.view(waiting,1))
        let f=Railway.top+line.floor-0.019
        let lip=V(Railway.stop+line.entrance,f,Railway.track+line.halfWidth+0.51)
        func brightness(_ w:World,_ p:V,_ camera:Camera)throws->Float {
            let data=try pixels(renderer,w,camera)
            let v=ViewCone(camera,960,540,.zero)
            let ray=p-v.eye
            let x=Int(480+v.scale*dot(ray,v.across)/dot(ray,v.direction))
            let y=Int(270-v.scale*dot(ray,v.vertical)/dot(ray,v.direction))
            Study.require((4...955).contains(x) && (4...535).contains(y))
            var luma:Float=0
            for row in y-4...y+4 {
                for col in x-4...x+4 {
                    let i=4*(row*960+col)
                    luma+=0.213*Float(data[i+2])+0.715*Float(data[i+1])+0.072*Float(data[i])
                }
            }
            return luma/81
        }
        let ambient=try brightness(waiting,lip,focus)
        let spill=try brightness(opening,lip,focus)
        let moving=Study.value(Railway.run(lamp,1))
        let ahead=V(moving.x+line.half+8.533,Railway.top,Railway.track+line.rail)
        let sleeper=Camera(center:ahead,yaw:0.202,pitch:0.715,radius:4.181)
        let idle=try brightness(waiting,ahead,sleeper)
        let lit=try brightness(lamp,ahead,sleeper)
        print("night",dark.day,"door",ambient,spill,"ahead",idle,lit)
        Study.require(lit>idle+7,"headlights did not illuminate the rails")
        Study.require(spill>ambient+7,"door did not light the platform")
    }

    static func drawTest(_ renderer:Renderer,_ w:World)throws {
        let h=w.horizons,line=Railway.Line(h)
        let stationary=line.closed ? w:wait(w,3.58)
        var samples=[stationary]
        if !line.closed {
            samples.append(overBridge(w))
            samples.append(overBridge(w,-1))
            if line.express {samples.append(overBridge(w,1,true))}
            try doorTest(renderer,w)
        }
        for sample in samples {
            let r=Study.value(Railway.run(sample,1))
            for view in [Railway.camera(r),Camera(center:V(0,0,1),yaw:0.193,pitch:0.371,radius:39)] {
                let mesh=Mesh(instanced:true)
                mesh.plumageView=ViewCone(view,1600,900,.zero)
                let start=Date().timeIntervalSinceReferenceDate
                mesh.railway(sample,1)
                let spent=(Date().timeIntervalSinceReferenceDate-start)*1000
                verifyMesh(mesh)
                print("rolling",h.days,sample.tick,view.radius,mesh.v.count,mesh.i.count/3,mesh.gauze?.v.count ?? 0,String(format:"%.2f",spent))
                if !line.closed {
                    Study.require(mesh.v.contains{abs($0.p.y-Railway.top)<0.002},"wheel not at rail height")
                    Study.require(mesh.v.allSatisfy{abs($0.p.x)<Railway.lining},"tail outside tunnel")
                }
            }
        }
    }
    static func picture(_ renderer:Renderer,_ w:World,_ name:String,_ lens:Camera?=nil)throws {
        let camera=Study.value(lens ?? Railway.view(w,1))
        renderer.camera=camera
        renderer.fraction=1
        let run=Study.value(Railway.run(w,1))
        print("picture",name,w.tick,w.hour,run.time,run.x,run.speed,Railway.status(w) ?? "-")
        let big=arguments.contains("--4k")
        try capture(renderer,w,venue+"/"+name+".png",big ? 3840:1600,big ? 2160:900)
    }

    static func stills(_ renderer:Renderer,_ source:Archive)throws {
        let w=source.world,line=Railway.Line(w.horizons)
        let key=String(w.horizons.days)+"-"
        if line.closed {
            try picture(renderer,w,key+"shut")
            try picture(renderer,w,key+"hall",Camera(center:V(-37.7,7.318,53.86),yaw:2.971,pitch:0.193,radius:9.913))
            return
        }
        let bridge=overBridge(w),run=Study.value(Railway.run(bridge,1))
        try picture(renderer,bridge,key+"track")
        let span=Camera(center:V(6.17,5.788,45.328),yaw:0.393,pitch:0.168,radius:line.express ? 31.139:18.727)
        try picture(renderer,bridge,key+"bridge",span)
        let arrival=wait(w,2.798)
        try picture(renderer,arrival,key+"station")
        try picture(renderer,wait(arrival,7.231),key+"board")
        let west=overBridge(w,-1)
        try picture(renderer,west,key+"west")
        if line.steam {
            let wheel=Camera(center:run.world(V(8.678,0.868,0)),yaw:0.179,pitch:0.086,radius:4.184)
            try picture(renderer,bridge,key+"gear",wheel)
            let close=Camera(center:run.world(V(10.959,2.102,0)),yaw:1.034,pitch:0.132,radius:6.825)
            try picture(renderer,bridge,key+"front",close)
            let leaving=wait(w,line.dwell+2.924)
            try picture(renderer,leaving,key+"departure")
            let cab=Study.value(Railway.run(leaving,1))
            let steam=Camera(center:cab.world(V(10.437,1.293,0)),yaw:2.328,pitch:0.133,radius:4.537)
            try picture(renderer,leaving,key+"drain",steam)
            let low=Camera(center:V(7,5.82,Railway.track),yaw:-0.947,pitch:-0.046,radius:11.84)
            try picture(renderer,bridge,key+"below",low)
            let water=Camera(center:V(6.17,1.38,Railway.track+0.81),yaw:-0.379,pitch:0.123,radius:7.027)
            try picture(renderer,bridge,key+"stream",water)
            let hill=Camera(center:V(-50.3,8.63,Railway.track),yaw:1.283,pitch:0.067,radius:14.816)
            let through=next(w){$0.direction>0 && $0.time>1.19 && $0.time<1.302}
            try picture(renderer,through,key+"west-hill",hill)
            try picture(renderer,bridge,key+"hall",Camera(center:V(-37.45,7.685,53.35),yaw:2.941,pitch:0.147,radius:8.625))
            try picture(renderer,bridge,key+"clock",Camera(center:V(-24.217,8.083,42.654),yaw:0.18,pitch:0.081,radius:5.964))
            try picture(renderer,bridge,key+"passage",Camera(center:V(-30,2.08,43),yaw:3.014,pitch:-0.068,radius:5.281))
            try picture(renderer,bridge,key+"mountains",Camera(center:V(0.32,5,27.6),yaw:0.245,pitch:0.612,radius:97.126))
        } else if line.express {
            let nose=Camera(center:run.world(V(16.246,2.058,0)),yaw:1.171,pitch:0.278,radius:6.36)
            try picture(renderer,bridge,key+"nose",nose)
            let pan=Camera(center:run.world(V(-5.378,4.425,0)),yaw:-0.449,pitch:0.357,radius:5.441)
            try picture(renderer,bridge,key+"pan",pan)
            try picture(renderer,overBridge(w,-1,true),key+"pass")
            let hill=Camera(center:V(50.3,8.63,Railway.track),yaw:-1.717,pitch:0.013,radius:14.788)
            let through=next(w){$0.direction<0 && $0.time>0.37 && $0.time<0.482 && $0.pass}
            try picture(renderer,through,key+"east-hill",hill)
            let lens=Camera(center:run.world(V(3.147,2.028,0)),yaw:0.268,pitch:0.086,radius:5.026)
            try picture(renderer,bridge,key+"saloon",lens)
        } else if line.recovery {
            let slow=Camera(center:V(-8.144,7.236,42.1),yaw:0.269,pitch:0.13,radius:5.232)
            try picture(renderer,arrival,key+"limit",slow)
            let entry=next(w){$0.direction>0 && $0.time>1.08 && $0.time<1.19}
            try picture(renderer,entry,key+"portal")
        } else {
            let trolley=Camera(center:run.world(V(-1.201,3.116,0)),yaw:-0.482,pitch:0.524,radius:8.691)
            try picture(renderer,bridge,key+"pole",trolley)
            let nose=Camera(center:run.world(V(2.199,2.139,0)),yaw:1.156,pitch:0.188,radius:6.825)
            try picture(renderer,bridge,key+"front",nose)
        }
        var dusk=source
        dusk.advanceCalendar(6*Season.hour+3600)
        let dark=overBridge(dusk.world)
        try picture(renderer,dark,key+"night")
        try picture(renderer,wait(dark,3.633),key+"night-station")
    }

    // The standard movie helper records 1600x900. For a panel inspection
    // request create the original render target at 3840x2160 instead.
    static func record(_ renderer:Renderer,_ name:String,_ count:Int,_ sample:(Int)->World)throws {
        if !arguments.contains("--4k") {try movie(renderer,name,count,sample);return}
        Study.validateFrames(count)
        let width=3840,height=2160
        let spec=MTLTextureDescriptor.texture2DDescriptor(pixelFormat:.bgra8Unorm,width:width,height:height,mipmapped:false)
        spec.storageMode = .shared;spec.usage=[.renderTarget,.shaderRead]
        let target=Study.value(renderer.device.makeTexture(descriptor:spec))
        let pipe=Pipe(),writer=Process()
        writer.executableURL=URL(fileURLWithPath:"/opt/homebrew/bin/ffmpeg")
        writer.arguments=["-loglevel","error","-y","-f","rawvideo","-pix_fmt","bgra","-s","3840x2160","-r","30",
                          "-i","-","-an","-filter_threads","1","-vf","scale=out_color_matrix=bt709:out_range=tv",
                          "-c:v","h264_videotoolbox","-b:v","46M","-pix_fmt","yuv420p","-colorspace","bt709",
                          "-color_primaries","bt709","-color_trc","bt709","-movflags","+faststart",name+".mp4"]
        writer.standardInput=pipe
        try writer.run()
        let input=pipe.fileHandleForWriting
        var bytes=Data(count:width*height*4)
        do {
            for frame in 0..<count {
                try autoreleasepool {
                    let command=renderer.draw(sample(frame),target)
                    command.commit();command.waitUntilCompleted()
                    if let problem=command.error {throw problem}
                    bytes.withUnsafeMutableBytes { data in
                        target.getBytes(data.baseAddress!,bytesPerRow:width*4,from:MTLRegionMake2D(0,0,width,height),mipmapLevel:0)
                    }
                    try input.write(contentsOf:bytes)
                }
            }
            try input.close()
        } catch {
            try? input.close()
            writer.waitUntilExit()
            throw error
        }
        writer.waitUntilExit()
        Study.require(writer.terminationStatus==0,"4K recording failed")
    }
    static func moving(_ renderer:Renderer,_ first:World,_ name:String,_ seconds:Int,
                       _ alternative:((Railway.Run)->Camera)?=nil)throws {
        if let k=arguments.firstIndex(of:"--clip"),k+1<arguments.count,
           !arguments[k+1].split(separator:",").contains(Substring(name)) {return}
        var before=first,after=first
        after.step()
        var lens=Study.value(Railway.view(first,1))
        let start=Date().timeIntervalSinceReferenceDate
        try record(renderer,venue+"/"+name,seconds*30){frame in
            if frame>0 && frame%3==0 {before=after;after.step()}
            let f=Float(1+frame%3)/3
            let world=after.interpolated(from:before,f)
            let r=Study.value(Railway.run(world,f))
            lens=alternative?(r) ?? Railway.camera(r,after:lens,elapsed:1/30)
            renderer.camera=lens
            renderer.fraction=f
            return world
        }
        print("film",name,"ticks",first.tick,after.tick,"seconds",seconds,
              "elapsed",String(format:"%.2f",Date().timeIntervalSinceReferenceDate-start))
    }
    static func footage(_ renderer:Renderer,_ source:Archive)throws {
        let w=source.world,line=Railway.Line(w.horizons)
        if line.closed {
            try moving(renderer,w,"03-closed",3)
        } else if line.steam {
            let arrival=wait(w,-2.713)
            try moving(renderer,arrival,"01-steam",31)
            let close=wait(w,line.dwell+9.731)
            try moving(renderer,close,"01-gear",4){r in
                Camera(center:r.world(V(8.531,0.977,0)),yaw:0.144,pitch:0.082,radius:4.318)
            }
            try moving(renderer,wait(w,line.dwell+0.831),"01-drain",4){r in
                Camera(center:r.world(V(10.437,1.293,0)),yaw:2.328,pitch:0.133,radius:4.537)
            }
            let crossing=next(w){r in r.direction>0 && r.x+r.line.focus>=0.13 && r.x+r.line.focus<0.89}
            try moving(renderer,crossing,"01-bridge",4){_ in
                Camera(center:V(7,5.82,Railway.track),yaw:-0.947,pitch:-0.046,radius:11.84)
            }
        } else if line.recovery {
            let departure=wait(w,line.dwell-1.615,-1)
            try moving(renderer,departure,"04-repair",10)
        } else if line.express {
            let start=next(w){$0.pass && $0.direction>0 && $0.time<0.112}
            try moving(renderer,start,"05-express",9)
            var dusk=source
            dusk.advanceCalendar(6*Season.hour+3600)
            try moving(renderer,wait(dusk.world,0.155),"06-evening",10)
        } else {
            let start=overBridge(w,-1)
            try moving(renderer,start,"02-electric",15)
        }
    }

    static func run(_ renderer:Renderer)throws {
        let video=arguments.contains("--movie") || arguments.contains("--clip")
        let pictures=arguments.contains("--preview") || (arguments.contains("--4k") && !video)
        if pictures || video {try FileManager.default.createDirectory(atPath:venue,withIntermediateDirectories:true)}
        var a=origin()
        Study.require(!a.world.horizons.reached(.steam))
        Study.require(Railway.status(World())==nil)
        let before=Mesh(instanced:true)
        before.railwayStatic(a.world);before.railway(a.world,1)
        Study.require(before.v.isEmpty && before.parts.isEmpty && before.gauze==nil)
        renderer.region(a.region,a.origin)
        var checks=[World]()
        for day in [258,272,298,302,313] {
            a.advanceCalendar(day*Season.day-Study.value(a.world.season).elapsed)
            let w=a.world
            let line=Railway.Line(w.horizons)
            Study.require(w.horizons.days==day && line.active)
            let fixed=Mesh(instanced:true)
            fixed.railwayStatic(w)
            print("fixed",day,fixed.i.count/3,fixed.v.count,fixed.parts.count)
            verifyMesh(fixed)
            if line.steam {landscape(fixed)}
            timetable(day,line,fixed)
            clockTests(w)
            thresholds(w,line)
            try drawTest(renderer,w)
            try night(renderer,a)
            if pictures {try stills(renderer,a)}
            if video {try footage(renderer,a)}
            for _ in 0..<43 {a.forward()}
            checks.append(a.world)
        }
        try continuity(a,checks)
        print("railway check passed")
    }
}
