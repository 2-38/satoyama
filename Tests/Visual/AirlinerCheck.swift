import Foundation
import MetalKit
import ImageIO
import simd
class SaverSurface:NSObject {
    let bounds:CGRect
    init(width:Int,height:Int) {
        bounds=CGRect(x:0,y:0,width:width,height:height)
        super.init()
    }
}
@main struct AirlinerCheck {
    static func main() {
        Thread.current.qualityOfService = .utility
        Study.run {try run()}
    }

    static func prepared(_ id:String,_ seed:UInt64,_ frame:Int)->World {
        let north=id.contains("north")
        let region=Region.japan(north)
        var setting=Setting()
        setting.terrain=north ? 2:1
        setting.coastline = !id.contains("inland")
        setting.latitude=region.lat
        setting.climate=region.climate
        setting.altitude=Float(region.heights.reduce(0){$0+max($1,0)})/Float(region.heights.count)
        let hour:Double=id.contains("night") ? 21:id.contains("dusk") ? 18.6:id.contains("dawn") ? 6.1:14
        let date=Date(timeIntervalSince1970:1_781_413_200+(hour-14)*3600)
        setting.origin=CivilOrigin(date,TimeZone(secondsFromGMT:32400)!)
        setting.sparrowVersion=1;setting.streetVersion=2
        let day=id.hasPrefix("prop") ? 305:id.hasPrefix("four") ? 311:id.hasPrefix("twin") ? 355:3650
        var w=World(seed:seed,setting:setting)
        for k in 14...20 {w.act(Event(tick:0,kind:k,p:.zero))}
        if id.contains("grown") || id.contains("lived") {
            let end=id.contains("lived") ? day:min(365,day)
            w.season?.span=Season.pulse
            for _ in 0..<(end*80) {w.step()}
            print("natural",id,w.tick,w.season!.days,w.era)
        }
        w.season?.span=1
        if id.contains("lived") {
            Study.require(w.season?.days==day && w.era>=3)
        } else {
            w.season?.elapsed=day*Season.day
            w.era=max(w.era,day<355 ? 3:4)
        }
        for _ in 0..<frame {w.step()}
        w.rain=id.contains("rain")
        w.atmosphere?.cloud=w.rain ? 4.4:0.26
        w.atmosphere?.override=w.rain ? 48:-48
        return w
    }

    static func view(_ key:String,_ w:World,_ t:Float=1)->Camera {
        let f=Study.value(Airliners.flight(w,t))
        func relative(_ x:Float,_ y:Float,_ z:Float,_ aim:V=V.zero)->Camera {
            let center=f.world(aim)
            let v=f.world(V(x,y,z))-center
            return Camera(center:center,yaw:atan2(v.x,v.z),pitch:asin(v.y/length(v)),radius:length(v))
        }
        if key.hasPrefix("a_") {
            let params=key.split(separator:"_").compactMap {Float($0)}
            if params.count==4 {
                let side=normalize(cross(f.forward,up))
                let line=cross(up,side)
                let ray=line*cos(params[0])+side*sin(params[0])
                let center=f.center+f.forward*(params[3]*f.design.length)
                return Camera(center:center,yaw:atan2(ray.x,ray.z),pitch:params[1],radius:params[2]*f.design.length)
            }
        }
        switch key {
        case "close":return Study.value(Airliners.camera(in:w,close:true,fraction:t))
        case "wide":return Study.value(Airliners.camera(in:w,close:false,fraction:t))
        case "right":return relative(0.865,0.192,-0.55)
        case "tail":return relative(-0.53,0.283,1.012)
        case "port":return relative(-1,0.014,-0.092)
        case "low":return relative(0.634,-0.254,-0.824)
        case "nose":return relative(-0.296,0.083,-0.988,V(0,0,-0.233))
        case "motor":return relative(-0.39,-0.027,-0.612,V(-0.124,-0.021,-0.16))
        case "top":return relative(-0.10,1.413,0.312)
        case "overview":return w.setting.coastline ? coastalView:overview
        case "bystander":
            let v=V(-9,2.24,-41)-f.center
            return Camera(center:f.center,yaw:atan2(v.x,v.z),pitch:asin(v.y/length(v)),radius:length(v))
        default:Study.fail("Unknown camera "+key)
        }
    }

    static func png(_ data:Data,_ width:Int,_ height:Int,_ file:String) {
        let url=URL(fileURLWithPath:file)
        let provider=Study.value(CGDataProvider(data:data as CFData))
        let info=CGBitmapInfo.byteOrder32Little.union(CGBitmapInfo(rawValue:CGImageAlphaInfo.noneSkipFirst.rawValue))
        let picture=Study.value(CGImage(width:width,height:height,bitsPerComponent:8,bitsPerPixel:32,bytesPerRow:4*width,space:CGColorSpace(name:CGColorSpace.sRGB)!,bitmapInfo:info,provider:provider,decode:nil,shouldInterpolate:false,intent:.defaultIntent))
        let output=Study.value(CGImageDestinationCreateWithURL(url as CFURL,"public.png" as CFString,1,nil))
        CGImageDestinationAddImage(output,picture,nil)
        Study.require(CGImageDestinationFinalize(output),"PNG")
    }
    static func clearance() -> (Float,Float) {
        // Include the envelope of rooftop equipment, not just the slabs.
        var roof:Float=0
        for j in 0..<36 {
            let m=Mesh(instanced:true)
            m.pose(pos(lotCenter(j)))
            m.roof(RoofLayout.select(.tower,j),j,Float(Use.tower.floors(at:j))*2.85,rgb(0x9a9894))
            for item in m.parts {roof=max(roof,item.transform.anchor.y+item.radius)}
            for x in m.v {roof=max(roof,x.p.y)}
        }
        var island:Float=0
        func bound(_ m:Mesh) {
            for p in m.parts {island=max(island,p.transform.anchor.y+p.radius)}
            for v in m.v {island=max(island,v.p.y)}
        }
        let harbour=Mesh(instanced:true)
        harbour.pier(false)
        bound(harbour)
        for north in [false,true] {
            let shelf=Shelf(BayRelief(Region.japan(north)))
            let mesh=Mesh(instanced:true)
            shelf.tile(mesh,9)
            shelf.outerShore(mesh,9)
            bound(mesh)
        }
        print("roof envelope",roof,"harbour and island envelope",island)
        return (roof,max(16,island))
    }

    // Compare model-space coordinates so that rigid motion of the fuselage
    // cannot make a stationary fan or a frozen control surface pass.
    static func articulation(_ w:World,_ first:Mesh,_ pose:Airliners.Flight) {
        var moving:Int=0,control:Int=0,lamps:Int=0,red=false,green=false
        let span=pose.design.span*0.46
        for j in [1,14,53,233] {
            var other=w
            other.tick+=j
            other.season!.elapsed+=j
            let next=Study.value(Airliners.flight(other))
            let m=Mesh()
            Airliners.draw(m,other,Study.value(Airliners.camera(in:other)))
            Study.require(m.v.count==first.v.count)
            let a=simd_transpose(pose.matrix),b=simd_transpose(next.matrix)
            let scale=pose.design.length
            for (v,u) in zip(first.v,m.v) {
                let q=(a*(v.p.xyz-pose.center))/scale
                let t=(b*(u.p.xyz-next.center))/scale
                if v.n.w==6 {
                    if v.c.x>v.c.y*2 && q.x < -span {red=true}
                    if v.c.y>v.c.x*2 && q.x >  span {green=true}
                    if distance(v.c.xyz,u.c.xyz)>0.05 {lamps+=1}
                }
                if distance(q,t)<0.00009 {continue}
                if j==1 && abs(q.x)<span && (pose.design.future ? q.z<0.19:q.z<0) {
                    moving+=1
                }
                if j>=53 && q.z>(pose.design.future ? 0.176:0.24) {control+=1}
            }
        }
        print("motion",pose.design,"drive",moving,"controls",control,"flashes",lamps,"position",red,green)
        Study.require(moving>25 && control>20 && lamps>5 && red && green)
        var dark=w
        dark.season?.elapsed+=7*Season.hour
        let m=Mesh()
        Airliners.draw(m,dark,Study.value(Airliners.camera(in:dark)))
        let diff=zip(first.v,m.v).filter {a,b in a.n.w==28 && b.n.w==6}
        Study.require(diff.count>40 && dark.hour>20)
        let illuminated=Study.value(m.gauze)
        Study.require(illuminated.v.count > Study.value(first.gauze).v.count)
        Study.require(illuminated.i.allSatisfy {Int($0)<illuminated.v.count})
    }

    static func verify() throws {
        var w=prepared("prop",9,0)
        for (era,days): (Int,Int) in [(4,304),(2,3650),(0,311)] {
            w.era=era;w.season?.elapsed=Season.day*days
            Study.require(Airliners.camera(in:w)==nil)
            let m=Mesh()
            Airliners.draw(m,w,overview)
            Study.require(m.v.isEmpty && m.i.isEmpty && m.gauze==nil)
        }
        w.era=4
        let sequence:[(Int,Airliners.Design?)]=[
            (304,nil),(305,.propeller),(310,.propeller),(311,.fourJet),
            (354,.fourJet),(355,.twinJet),(3649,.twinJet),(3650,.blended)]
        for (day,design) in sequence {
            w.season?.elapsed=day*Season.day
            Study.require(Airliners.design(w)==design)
        }
        w.setting.volcano=true
        Study.require(Airliners.camera(in:w)==nil)
        w.setting.volcano=false
        w.season=nil
        Study.require(Airliners.camera(in:w)==nil)
        let (maxRoof,shoreRoof)=clearance()
        let enc=JSONEncoder()
        enc.outputFormatting = .sortedKeys
        let vpRatio:Float=16.0/9.0
        for (name,design) in zip(["prop","four","twin","future"],Airliners.Design.allCases) {
            var w=prepared(name,9,3)
            Study.require(Airliners.design(w)==design)
            let saved=try enc.encode(w)
            let restored=try JSONDecoder().decode(World.self,from:saved)
            let known=Study.value(Airliners.flight(w))
            let back=Study.value(Airliners.flight(restored))
            Study.require(known.center==back.center && known.top==back.top && known.spin==back.spin)
            let m=Mesh()
            let eye=Study.value(Airliners.camera(in:w))
            Airliners.draw(m,w,eye)
            let after=try enc.encode(w)
            Study.require(saved==after)
            let again=Mesh()
            Airliners.draw(again,restored,eye)
            Study.require(again.i==m.i && again.v.count==m.v.count)
            let trail=Study.value(m.gauze)
            let replayed=Study.value(again.gauze)
            Study.require(trail.i==replayed.i && trail.v.count==replayed.v.count)
            for (a,b) in zip(replayed.v,trail.v) {
                Study.require(a.p==b.p && a.n==b.n && a.c==b.c)
            }
            let paused=Study.value(Airliners.flight(w,.nan))
            Study.require(known.center==paused.center && known.spin==paused.spin)
            for (a,b) in zip(m.v,again.v) {
                Study.require(a.p==b.p && a.n==b.n && a.c==b.c)
            }
            Study.require(m.v.allSatisfy { x in
                let size=length(x.n.xyz)
                return size>0.92 && size<1.09 && x.n.w>=0 && length_squared(x.p).isFinite && length_squared(x.c).isFinite
            })
            Study.require(m.i.count%3==0 && m.i.allSatisfy{Int($0)<m.v.count})
            Study.require(!trail.v.isEmpty && trail.v.allSatisfy{length_squared($0.p).isFinite})
            Study.require(trail.i.allSatisfy{Int($0)<trail.v.count})
            // A moving village already contains vertices and possibly
            // translucent details when the plane enters the scene.
            let shared=Mesh()
            shared.pose(V(7,3,2),2.71)
            shared.v=[m.v[0],m.v[1]]
            shared.gauze=Mesh()
            shared.gauze?.v=[trail.v[0]]
            Airliners.draw(shared,w,eye)
            Study.require(shared.i==m.i.map{$0+2})
            Study.require(shared.gauze?.i==trail.i.map{$0+1})
            Study.require(shared.v[2].p==m.v[0].p)
            var sizes=[Int]()
            for range:Float in [20,5,1] {
                let lens=Camera(center:known.center,radius:range*design.length)
                let craft=Mesh()
                Airliners.draw(craft,w,lens)
                sizes.append(craft.v.count)
                Study.require(craft.v.allSatisfy{length_squared($0.p).isFinite && $0.n.w>=0})
                Study.require(craft.i.allSatisfy{Int($0)<craft.v.count})
            }
            Study.require(sizes[0]<sizes[1] && sizes[1]<sizes[2])
            print("levels",name,sizes)
            print("geometry",name,"vertices",m.v.count,"triangles",m.i.count/3,"wake",trail.i.count/3)
            articulation(w,m,known)
            var lowTown:Float=100,lowBay:Float=100
            var nearQuay:Float=100
            var minY:Float=100,minPort:Float=100,maximumTurn:Float=0
            var maxX=[Float](repeating:0,count:2),maxY=maxX
            var maxSpeed:Float=0,maxTurnRate:Float=0
            var craftY:Float=100
            var separation:Float=100
            for shore in [false,true] {
                w.setting.coastline=shore
                var previous:Airliners.Flight?
                for j in 0...design.period {
                    w.tick=j
                    let f=Study.value(Airliners.flight(w))
                    if let p=previous {
                        maxSpeed=max(maxSpeed,distance(f.center,p.center)*10)
                        let angular=atan2(length(cross(f.forward,p.forward)),dot(f.forward,p.forward))
                        maxTurnRate=max(maxTurnRate,angular*10)
                    }
                    previous=f
                    Study.require(abs(dot(f.right,f.top))<0.00001)
                    Study.require(abs(simd_determinant(f.matrix)-1)<0.0001)
                    if shore {
                        let p=P(f.center.x,f.center.z)
                        minPort=min(minPort,distance(p,P(5,-38.1)))
                        nearQuay=min(nearQuay,distance(p,P(-11,-46.43)))
                    }
                    maximumTurn=max(maximumTurn,abs(f.bank))
                    let craft=Mesh()
                    let close=Study.value(Airliners.camera(in:w))
                    let wide=Study.value(Airliners.camera(in:w,close:false))
                    Airliners.draw(craft,w,close)
                    for (index,lens) in [close,wide].enumerated() {
                        if shore && lens.eye.z < -31.7 {lowBay=min(lowBay,lens.eye.y)}
                        else {lowTown=min(lowTown,lens.eye.y)}
                        if abs(lens.eye.z)<31 {separation=min(separation,lens.eye.y-52.4)}
                        let vp=lens.vp(vpRatio)*look(lens.eye,lens.center)
                        for v in craft.v {
                            let p=vp*F(v.p.xyz,1)
                            Study.require(p.w>0.05 && p.z>0)
                            maxX[index]=max(maxX[index],abs(p.x/p.w))
                            maxY[index]=max(maxY[index],abs(p.y/p.w))
                            minY=min(minY,v.p.y,lens.eye.y)
                            craftY=min(craftY,v.p.y)
                            if abs(v.p.z)<31 {separation=min(separation,v.p.y-52.4)}
                            if shore && v.p.z < -31.7 {lowBay=min(lowBay,v.p.y)}
                            else {lowTown=min(lowTown,v.p.y)}
                        }
                    }
                }
            }
            print("drone corridor vertical separation",separation)
            Study.require(separation>2)
            print("flight",name,"speed",maxSpeed,"direction rad/s",maxTurnRate,"body bottom",craftY)
            print("envelope",name,"bottom",minY,"town clearance",lowTown-maxRoof,"bay clearance",lowBay-shoreRoof,"pier and quay",minPort,nearQuay,
                  "screen",maxX,maxY,"bank",maximumTurn)
            fflush(stdout)
            Study.require(lowTown>maxRoof && lowBay>shoreRoof && max(minPort,nearQuay)<0.20 && maximumTurn<0.75)
            // y is independent of the aspect ratio. 4:3 requires a
            // factor of 4/3 over the 16:9 horizontal projection.
            Study.require(maxY.allSatisfy{$0<0.98})
            Study.require(maxX.allSatisfy{$0*(4.0/3.0)<0.99})
            Study.require(maxSpeed<4 && maxTurnRate<0.6)
            for span in [1,12,30,900,Season.pulse] {
                w.season?.span=span
                let steps=[600,design.period,805307368]
                for tick in steps {
                    w.tick=tick
                    w.season!.elapsed+=span
                    var previous=w
                    previous.tick-=1
                    previous.season!.elapsed-=span
                    let from=Study.value(Airliners.flight(previous))
                    let continuous=Study.value(Airliners.flight(w,0))
                    Study.require(distance(from.center,continuous.center)<0.0001)
                    Study.require(distance(from.forward,continuous.forward)<0.00001)
                    Study.require(abs(cos(from.spin)-cos(continuous.spin))<0.0001)
                    let end=Study.value(Airliners.flight(w))
                    let middle=Study.value(Airliners.flight(w,0.5))
                    Study.require(distance(middle.center,(from.center+end.center)*0.5)<0.0008)
                    var other=w
                    other.season!.span=1
                    let switched=Study.value(Airliners.flight(other))
                    Study.require(switched.center==end.center && switched.spin==end.spin)
                }
            }
        }
        print("Airliner geometry, horizon, save, track and interpolation OK")
    }


    static func run() throws {
        let a=CommandLine.arguments
        if a.count==2 && a[1]=="--check" {try verify();return}
        Study.require(a.count>=9,"mode folder width frame count seed scene camera")
        let mode=a[1],folder=".build/airliners/media/"+a[2]
        Study.require(["still","sequence","movie"].contains(mode))
        guard let w=Int(a[3]),w>=128,w<=8192,w%16==0,
              let start=Int(a[4]),let count=Int(a[5]),let seed=UInt64(a[6]),
              start>=0,count>0 else {Study.fail("invalid frame dimensions or clock")}
        let h=w*9/16
        let scenes=a[7].split(separator:",").map(String.init)
        let poses=a.dropFirst(8)
        for token in [a[2]]+scenes+Array(poses) {
            Study.require(!token.isEmpty && token != "." && token != "..")
            Study.require(token.allSatisfy {$0.isLetter || $0.isNumber || "-_.".contains($0)})
        }
        Study.require(!scenes.isEmpty && !poses.isEmpty)
        try FileManager.default.createDirectory(atPath:folder,withIntermediateDirectories:true)
        let dev=Study.value(MTLCreateSystemDefaultDevice())
        let r=try Renderer(dev)
        r.showScale=false;r.airborne=true
        let desc=MTLTextureDescriptor.texture2DDescriptor(pixelFormat:.bgra8Unorm,width:w,height:h,mipmapped:false)
        desc.storageMode = .shared;desc.usage=[.renderTarget,.shaderRead]
        let tx=Study.value(dev.makeTexture(descriptor:desc))
        var timing=[Double]()
        func pixels(_ world:World,_ cam:Camera,_ fraction:Float=1)->Data {
            r.camera=cam;r.fraction=fraction
            let cmd=r.draw(world,tx)
            cmd.commit();cmd.waitUntilCompleted()
            Study.require(cmd.status == .completed && cmd.error==nil,"Offscreen Metal")
            timing.append((cmd.gpuEndTime-cmd.gpuStartTime)*1000)
            var result=Data(count:w*h*4)
            result.withUnsafeMutableBytes{tx.getBytes($0.baseAddress!,bytesPerRow:w*4,from:MTLRegionMake2D(0,0,w,h),mipmapLevel:0)}
            return result
        }
        var north:Bool?
        for scene in scenes {
            let base=prepared(scene,seed,start)
            if north != scene.contains("north") {
                north=scene.contains("north")
                r.region(Region.japan(north!),seed)
            }
            r.depthOfField = !scene.contains("plain")
            r.picture=nil
            r.saver = .zero
            print("scene",scene,"frame",base.tick,"hour",base.hour,"rain",base.rain,"bridge",base.hasBridge,"seed",base.setting.seed)
            for key in poses {
                let p=folder+"/"+scene+"-"+key
                let cam=view(key,base)
                r.resetWeatherBlend()
                var world=base
                timing=[]
                if mode=="movie" {
                    let name=p+".bgra"
                    Study.require(FileManager.default.createFile(atPath:name,contents:nil))
                    let file=try FileHandle(forWritingTo:URL(fileURLWithPath:name))
                    defer{try? file.close()}
                    for _ in 0..<count {
                        let before=world
                        world.step()
                        for j in 0..<3 {
                            try autoreleasepool {
                                let frac=Float(j)/3
                                let frame=world.interpolated(from:before,frac)
                                try file.write(contentsOf:pixels(frame,view(key,frame,frac),frac))
                            }
                        }
                    }
                } else {
                    for i in 0..<count {
                        autoreleasepool {
                            let data=pixels(world,view(key,world))
                            if i==0 || mode=="sequence" {
                                let suffix=mode=="sequence" ? "-"+String(i):""
                                png(data,w,h,p+suffix+".png")
                            }
                            world.step()
                        }
                    }
                }
                let g=timing.sorted()
                print(key,"cam_\(cam.center.x)_\(cam.center.y)_\(cam.center.z)_\(cam.yaw)_\(cam.pitch)_\(cam.radius)",cam.eye,
                    "gpu_ms",String(format:"%.2f %.2f %.2f",g.first!,g[g.count/2],g.last!))
                fflush(stdout)
            }
        }
    }
}
