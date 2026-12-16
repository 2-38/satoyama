#if DETAIL_STUDY
import Foundation
import simd

extension DetailCheck {
    static let marshScenes=["marsh","spotted","marshProfile","spottedProfile","marshIris","spottedIris",
                            "marshBack","spottedBack","lowerLid","marshWide","bankAnimals"]
    static func marshScene(_ name:String,_ renderer:Renderer)->World {
        var w=sikaWorld(false)
        renderer.region(Region.japan(false),81)
        let frog:FrogBank=name.hasPrefix("spotted") ? .wrinkled:.pond
        Study.require(frog.visible(w))
        let scale=frog.size
        let center=frog.at+up*0.013*scale
        let yaw=frog.yaw
        renderer.camera=frog.views[0]
        switch name {
        case "bankAnimals":renderer.camera=Camera(center:V(3,0.125,4.231),yaw: -1.434,pitch:0.26,radius:1.49)
        case "marshWide":renderer.camera=Camera(center:center,yaw:yaw-0.289,pitch:0.17,radius:0.276)
        case "marshProfile","spottedProfile":
            renderer.camera=Camera(center:center,yaw:yaw+1.43,pitch:0.143,radius:0.074*scale)
        case "lowerLid","marshIris","spottedIris":
            renderer.camera=frog.views[1]
            if name=="lowerLid" {w.tick=18;renderer.fraction=0.58}
        case "marshBack","spottedBack":renderer.camera=frog.views[2]
        default:break
        }
        return w
    }

    static func shellCheck(_ piece:Piece,_ level:Int,_ limit:Float)->Mesh {
        let shape=piece.shape(level)
        Study.require(!shape.v.isEmpty && !shape.i.isEmpty && shape.i.count%3==0)
        Study.require(shape.i.allSatisfy{$0<shape.v.count})
        var far:Float=0
        for v in shape.v {
            Study.require(length(v.c.xyz).isFinite && v.p.w.isFinite && v.c.w.isFinite)
            Study.require(length(v.p.xyz).isFinite && abs(length(v.n.xyz)-1)<0.0002)
            far=max(far,length(v.p.xyz))
        }
        print("shell",piece,level,"vertices",shape.v.count,"triangles",shape.i.count/3,"radius mm",far*1000)
        Study.require(far<=limit)
        return shape
    }
    static func marshFit() {
        let w=sikaWorld(false)
        var future=w
        future.tick=315360001
        var hidden=w;hidden.community.values=hidden.community.values.map{_ in 0}
        let set=Mesh(instanced:true)
        set.regional(hidden,0)
        Study.require(set.parts.filter{$0.shape == .graniteShelf}.count==2)
        for level in 0...3 {
            let rock=shellCheck(.graniteShelf,level,0.476)
            let top=rock.v.map{$0.p.y}.max() ?? 1
            Study.require(top<=0.00001)
            // Include the longitudinal change of the stream centre and
            // the yaw of the perch before checking the swimming channel.
            for frog in FrogBank.allCases {
                let z=dir(frog.yaw),x=cross(up,z)
                for v in rock.v {
                    let p=frog.at+x*v.p.x+z*v.p.z
                    Study.require(p.x-stream(p.z)>1.28)
                }
            }
        }
        for frog in FrogBank.allCases {
            let here=Mesh(instanced:true)
            here.regional(w,0)
            Study.require(frog.visible(w) && !frog.visible(hidden))
            Study.require(!set.parts.contains{$0.shape==frog.piece})
            let placement=Study.value(here.parts.first{$0.shape==frog.piece})
            Study.require(placement.transform.anchor.xyz==frog.at)
            Study.require(set.parts.allSatisfy{$0.shape != .graniteShelf || $0.transform.anchor.w==0})
            Study.require(here.parts.allSatisfy{$0.shape != .graniteShelf || $0.transform.anchor.w==1})
            let floor=ground(P(frog.at.x,frog.at.z))
            Study.require(frog.at.y-0.446<floor && frog.at.y>floor && frog.at.y>0.035)
            var count=0
            for level in 0...3 {
                let m=shellCheck(frog.piece,level,0.052)
                Study.require(m.i.count>count)
                count=m.i.count
                var lo=V(repeating:1),hi = -lo
                var touched=0
                for v in m.v {
                    let p=v.p.xyz
                    lo=min(lo,p);hi=max(hi,p)
                    if p.y<0.0001 {
                        touched+=1
                        Study.require(length(P(p.x,p.z/0.837))<0.048 && p.y > -0.0001)
                    }
                    if v.n.w==226 {
                        Study.require(abs(v.p.w)<1.15 && abs(p.x)>0.002)
                        Study.require(v.c.w>=0 && v.c.w<=1)
                    }
                }
                if level==3 {
                    Study.require(touched>90 && count/3>100000)
                    print("anura",frog,"body mm",frog.size*64,"triangles",count/3,
                          "extent mm",(hi-lo)*(1000*frog.size),"sole mm",lo.y*1000,"contact",touched)
                }
            }
            var shut=0,open=0,lowest:Float=1,highest:Float=0
            for j in 0..<2400 {
                var last=w;last.tick=j/12
                let piece=Mesh(instanced:true)
                frog.place(piece,last,Float(j%12)/12,true)
                let p=piece.parts[1].transform
                if p.anchor.w>0.99 {shut+=1}
                if p.anchor.w<0.01 {open+=1}
                lowest=min(lowest,p.x.w);highest=max(highest,p.x.w)
            }
            print("eyelids",frog,"closed",shut,"open",open,"pump",lowest,highest)
            Study.require(shut>12 && open>2100 && lowest<0.01 && highest>0.91)
            let a=Mesh(),b=Mesh()
            var before=future;before.tick-=3600
            frog.place(a,before,0.7,true);frog.place(b,future,0.7,true)
            Study.require(a.parts[1].transform.anchor==b.parts[1].transform.anchor)
            Study.require(a.parts[1].transform.x==b.parts[1].transform.x)
        }
    }
}

extension DetailCheck {
    static let dragonScenes=["anax","anaxFace","anaxDorsal","anaxWake","anaxNear",
                             "jewel","jewelFace","jewelDorsal","jewelWide","jewelWing"]
    static func dragonWorld(_ north:Bool)->World {
        let bay=Region.japan(north)
        let origin=CivilOrigin(Date(timeIntervalSince1970:1783416600),Study.value(TimeZone(secondsFromGMT:0)))
        let setting=Setting(origin:origin,coastline:true,latitude:bay.lat,climate:bay.climate,terrain:north ? 2:1)
        return World(seed:81,setting:setting)
    }
    static func dragonCamera(_ name:String,_ w:World,_ f:Float)->Camera {
        let insect:Dragon=name.hasPrefix("anax") ? .darner:.damsel
        let views=insect.views(w,f)
        if name.hasSuffix("Face") {return views[1]}
        if name.hasSuffix("Dorsal") {return views[2]}
        let (p,a)=insect.rest(insect.phase(w,f))
        switch name {
        case "anaxWake":return Camera(center:p,yaw:2.54,pitch:0.285,radius:0.488)
        case "anaxNear":return Camera(center:p,yaw:a+1.4,pitch:0.361,radius:0.068)
        case "jewelWide":return Camera(center:p-up*0.026,yaw:a-1.35,pitch:0.35,radius:0.15)
        case "jewelWing":return Camera(center:p-dir(a)*0.013,yaw:a+1.398,pitch:0.12,radius:0.024)
        default:return views[0]
        }
    }
    static func dragonScene(_ name:String,_ renderer:Renderer)->World {
        let north=name.hasPrefix("jewel")
        let w=dragonWorld(north)
        let insect:Dragon=north ? .damsel:.darner
        renderer.region(Region.japan(north),81)
        renderer.camera=dragonCamera(name,w,renderer.fraction)
        print("present",name,w.hour,w.rain,insect.visible(w))
        Study.require(insect.visible(w))
        return w
    }


    static func reedSeat(_ body:Mesh,_ level:Int) {
        let leaf=Piece.dragonReed.shape(level)
        let size=Dragon.damsel.size
        var minDepth:Float=10,maxDepth:Float = -10
        for j in 0..<3 {
            let x=2.449+Float(j)*0.247
            let z=6.989-Float(j)*7.097
            for side:Float in [1,-1] {
                var foot=V(repeating:100)
                for v in body.v {
                    let q=v.p.xyz*1000
                    if abs(q.x-side*x)<0.526 && abs(q.z-z)<0.73 && q.y<foot.y {foot=q}
                }
                let site=(foot+up*7.123)*size
                var touch:Float?
                for i in stride(from:0,to:leaf.i.count,by:3) {
                    let a=leaf.v[Int(leaf.i[i])].p.xyz*1000
                    let b=leaf.v[Int(leaf.i[i+1])].p.xyz*1000-a
                    let c=leaf.v[Int(leaf.i[i+2])].p.xyz*1000-a
                    let d=site-a,area=cross(b,c).y
                    if abs(area)<1e-8 {continue}
                    let u=cross(d,c).y/area,v=cross(b,d).y/area
                    if min(u,v)>=0 && u+v<=1 {touch=d.y-u*b.y-v*c.y;break}
                }
                let h=Study.value(touch)
                minDepth=min(h,minDepth);maxDepth=max(h,maxDepth)
            }
        }
        print("reed-seat",level,"six feet min/max mm",minDepth,maxDepth)
        if level>1 {Study.require(minDepth > -0.16 && maxDepth<0.08)}
    }
    static func dragonFit() {
        for n in 0...3 {_=shellCheck(.dragonReed,n,0.66)}
        for bug in Dragon.allCases {
            let w=dragonWorld(bug == .damsel)
            var hidden=w
            hidden.community.values=hidden.community.values.map{_ in 0}
            var wet=w;wet.rain=true
            print("insect",bug,w.hour,w.rain,bug.visible(w))
            Study.require(bug.visible(w) && !bug.visible(hidden) && !bug.visible(wet))
            Study.require(!bug.visible(dragonWorld(bug == .darner)))
            for q in [w,hidden,wet] {
                let mesh=Mesh(instanced:true)
                mesh.regional(q,0)
                Study.require(mesh.parts.contains{$0.shape==bug.piece}==bug.visible(q))
                let films=mesh.parts.filter{$0.shape.wingFilm}
                Study.require(films.count==(bug.visible(q) ? 4:0))
            }
            var previous=0
            for level in 0...3 {
                let torso=shellCheck(bug.piece,level,0.067)
                if bug == .damsel {reedSeat(torso,level)}
                var count=torso.i.count/3
                let minZ=Study.value(torso.v.map{$0.p.z}.min())
                let maxZ=Study.value(torso.v.map{$0.p.z}.max())
                for fore in [true,false] {
                    let (rib,skin)=bug.pair(fore)
                    for kind in [rib,skin] {
                        let wing=shellCheck(kind,level,0.058)
                        count+=wing.i.count/3*2
                        if kind==skin {
                            let span=Study.value(wing.v.map{$0.p.x}.max())*bug.size*1000
                            print("wing",kind,level,"mm",span)
                            if bug == .darner && !fore {Study.require(span>50 && span<55)}
                        }
                    }
                }
                print("insect",bug,"lod",level,"body mm",(maxZ-minZ)*1000*bug.size,"triangles",count)
                Study.require(count>previous);previous=count
            }
            var prior=V.zero
            var maxTravel:Float=0
            for j in 0...1440 {
                var t=w;t.tick=315360000+j/12
                let mesh=Mesh()
                bug.place(mesh,t,1+Float(j%12)/12,true)
                let body=Study.value(mesh.parts.first{$0.shape==bug.piece}).transform
                if j>0 {maxTravel=max(maxTravel,length(body.anchor.xyz-prior))}
                prior=body.anchor.xyz
                for fore in [true,false] {
                    let (rib,skin)=bug.pair(fore)
                    let a=mesh.parts.filter{$0.shape==rib},b=mesh.parts.filter{$0.shape==skin}
                    Study.require(a.count==2 && b.count==2)
                    for l in 0...1 {
                        let p=a[l].transform,q=b[l].transform
                        Study.require(p.anchor==q.anchor && p.x==q.x && p.y==q.y && p.z==q.z)
                        Study.require(length(p.anchor.xyz-body.anchor.xyz)<0.009*bug.size)
                        let x=p.x.xyz/bug.size,y=p.y.xyz/bug.size,z=p.z.xyz/bug.size
                        Study.require(abs(length(x)-1)<0.0001 && abs(length(y)-1)<0.0001 && abs(length(z)-1)<0.0001)
                        Study.require(abs(dot(x,y))+abs(dot(y,z))+abs(dot(z,x))<0.0001)
                    }
                }
            }
            print("placement",bug,"1441 poses max step mm",maxTravel*1000)
            Study.require(maxTravel<0.007)
        }
    }

    static let baskScenes=["slider","sliderFace","sliderBack","sliderSide","reeves","reevesFace","reevesBack","reevesSide","shelf"]
    static func baskCamera(_ key:String,_ world:World,_ f:Float)->Camera {
        let turtle:RiverTurtle=key.hasPrefix("slider") ? .slider:.pond
        let views=turtle.views(world,f)
        if key.hasSuffix("Back") {return views[2]}
        if key.hasSuffix("Face") {return views[1]}
        if key.hasSuffix("Side") {
            return Camera(center:turtle.at+up*0.034,yaw:turtle.yaw+1.513,pitch:0.083,radius:0.297)
        }
        if key=="shelf" {
            return Camera(center:(RiverTurtle.pond.at+RiverTurtle.slider.at)*0.5,
                          yaw:-1.456,pitch:0.428,radius:3.171)
        }
        return views[0]
    }
    static func baskScene(_ key:String,_ renderer:Renderer)->World {
        let w=dragonWorld(true)
        renderer.region(Region.japan(true),81)
        renderer.camera=baskCamera(key,w,renderer.fraction)
        return w
    }
    static func baskFit() {
        var w=dragonWorld(true)
        let objects=Mesh(instanced:true)
        objects.regional(w,0)
        var hidden=w
        hidden.community.values=hidden.community.values.map{_ in 0}
        let vacant=Mesh(instanced:true)
        vacant.regional(hidden,0)
        for turtle in RiverTurtle.allCases {
            print("present",turtle,turtle.visible(w),"at",turtle.at)
            Study.require(turtle.visible(w) && !turtle.visible(hidden))
            let ledge=Study.value(objects.parts.first{$0.shape == .graniteShelf && $0.transform.anchor.xyz==turtle.at})
            for part in [turtle.head,turtle.body] {
                Study.require(objects.parts.filter{$0.shape==part}.count==1)
                Study.require(!vacant.parts.contains{$0.shape==part})
            }
            let level=ground(P(turtle.at.x,turtle.at.z))
            print("secure",turtle,level)
            Study.require(level>turtle.at.y-0.661 && level<turtle.at.y)
            var nearest:Float=1.99
            for n in 0...3 {
                let ledgeMesh=Piece.graniteShelf.shape(n)
                let tr=ledge.transform
                for v in ledgeMesh.v {
                    let p=tr.anchor.xyz+v.p.x*tr.x.xyz+v.p.z*tr.z.xyz
                    nearest=min(nearest,p.x-stream(p.z))
                }
                let shell=shellCheck(turtle.body,n,0.159)
                let head=shellCheck(turtle.head,n,0.102)
                var pads=[Float](repeating:1,count:4)
                for v in shell.v where abs(v.p.x)>0.059 {
                    let k=(v.p.x>0 ? 1:0)+(v.p.z>0 ? 2:0)
                    pads[k]=min(pads[k],v.p.y)
                }
                print("pads",turtle,n,pads.map{$0*turtle.size*1000},"channel",nearest,
                      "triangles",(shell.i.count+head.i.count)/3)
                Study.require(pads.allSatisfy{abs($0)<0.00062})
                Study.require(nearest>1.28)
            }
            let shape=turtle.head.shape(3)
            let throat=shape.v.filter{$0.p.z>0.010 && $0.p.z<0.062}.map{$0.p.xyz}
            var shut=0,blinks=0,furthest:Float=0,clearance:Float=1
            var last:V?
            for j in 0...1440 {
                w.tick=j/12
                let phase=turtle.phase(w,1+Float(j%12)/12)
                let (p,x,y,z,blink)=turtle.gaze(phase)
                if blink>0.97 {shut+=1}
                if blink==0 {blinks+=1}
                Study.require(abs(dot(x,cross(y,z))-1)<0.00001)
                let nose=p+z*0.0947+y*0.021
                if let prev=last {furthest=max(furthest,length(nose-prev))}
                last=nose
                if j%12==0 {
                    for v in throat {
                        let q=p+x*v.x+y*v.y+z*v.z
                        if q.z>0.083 && q.z<0.101 {
                            let edge=q.z<0.093 ? Float(0.0301):0.0315
                            clearance=min(clearance,edge-q.y)
                        }
                    }
                }
            }
            print("bask",turtle,"peak step mm",furthest*1000,"lower lip margin mm",clearance*1000,
                  "open",blinks,"shut",shut)
            Study.require(shut>0 && blinks>1200 && furthest<0.002 && clearance>0)
        }
    }

    static let sunningScenes=["skink","skinkFace","skinkSide","skinkPost","skinkTop","grassLizard","grassFace","grassSide","grassPost","grassTop"]
    static func sunningCamera(_ key:String,_ w:World,_ f:Float)->Camera {
        let kind:SunLizard=key.hasPrefix("skink") ? .skink:.grass
        let views=kind.views(w,f)
        if key.hasSuffix("Face") {return views[1]}
        if key.hasSuffix("Side") {return views[2]}
        if key.hasSuffix("Post") {return Camera(center:kind.at-up*0.102,yaw:-1.161,pitch:0.291,radius:1.133)}
        if key.hasSuffix("Top") {
            return Camera(center:views[0].center,yaw:kind.yaw+1.571,pitch:1.462,radius:0.201*kind.size)
        }
        return views[0]
    }
    static func sunningScene(_ key:String,_ renderer:Renderer)->World {
        let north=key.hasPrefix("grass")
        let w=dragonWorld(north)
        renderer.region(Region.japan(north),81)
        renderer.camera=sunningCamera(key,w,renderer.fraction)
        return w
    }
    static func sunningFit() {
        for n in 0...3 {
            let log=shellCheck(.driftwood,n,0.707)
            let top=log.v.filter{abs($0.p.x)<0.039 && abs($0.p.z)<0.135 && $0.p.y > -0.084}
            let depth=top.map{abs($0.p.y)}.max() ?? 0
            print("branch",n,"near pads",top.count,"deviation mm",depth*1000)
            Study.require(depth<0.00021)
        }
        for k in SunLizard.allCases {
            var w=dragonWorld(k == .grass)
            var hidden=w
            hidden.community.values=hidden.community.values.map{_ in 0}
            let clear=Mesh(instanced:true),full=Mesh(instanced:true)
            clear.regional(hidden,0)
            full.regional(w,0)
            print("lizard",k,k.at,"visible",k.visible(w))
            Study.require(k.visible(w) && !k.visible(hidden) && !k.visible(dragonWorld(k == .skink)))
            Study.require(full.parts.filter{$0.shape==k.piece}.count==1)
            Study.require(!clear.parts.contains{$0.shape==k.piece})
            var snout=V.zero
            for n in 0...3 {
                let form=shellCheck(k.piece,n,0.136)
                var pads=[Float](repeating:1,count:4)
                for v in form.v where v.n.w==242 {
                    let j=(v.p.x>0 ? 1:0)+(v.p.z>0.018 ? 2:0)
                    pads[j]=min(pads[j],v.p.y)
                }
                print("toes",k,n,pads.map{$0*1000*k.size})
                Study.require(pads.allSatisfy{abs($0)<0.000067})
                if n==3 {
                    let axes=form.v.filter{$0.n.w<238}.map{$0.p.xyz}
                    snout=Study.value(axes.max{$0.z<$1.z})
                    print("extent mm",k,snout*1000*k.size)
                }
            }
            var last:V?,noseStep:Float=0,shut=0,open=0
            var furthest:Float=0
            for j in 0...2160 {
                w.tick=j/12
                let motion=k.pose(w,1+Float(j%12)/12)
                let p=k.point(motion,snout)
                let eye=V(0.003921,0.011937,0.058586)
                let q=k.point(motion,eye)
                if motion.w>0.97 {shut+=1}
                if motion.w==0 {open+=1}
                if let v=last {noseStep=max(noseStep,distance(v,p))}
                last=p
                furthest=max(furthest,length(p))
                Study.require(abs(distance(p,q)-distance(snout,eye))<0.000001)
            }
            print("sunning",k,"step mm",noseStep*1000*k.size,"shut",shut,"open",open)
            Study.require(shut>0 && open>1980 && noseStep<0.00044 && furthest<0.08)
        }
    }

    static let coilScenes=["snake","snakeFace","snakeBack","snakeTop","snakeWide","snakeFlick"]
    static func coilCamera(_ key:String,_ w:World,_ f:Float)->Camera {
        let snake=CoilBank.stripe
        let views=snake.views(w,f)
        if key=="snakeFace" || key=="snakeFlick" {return views[1]}
        if key=="snakeBack" {return views[2]}
        if key=="snakeWide" {return Camera(center:snake.at-up*0.087,yaw:1.54,pitch:0.35,radius:1.219)}
        if key=="snakeTop" {return Camera(center:snake.at,yaw:0.52,pitch:1.412,radius:0.499)}
        return views[0]
    }
    static func coilScene(_ key:String,_ renderer:Renderer)->World {
        var w=dragonWorld(false)
        if key=="snakeFlick" {w.tick=8}
        renderer.region(Region.japan(false),81)
        renderer.camera=coilCamera(key,w,renderer.fraction)
        return w
    }
    static func coilFit() {
        let snake=CoilBank.stripe
        var w=dragonWorld(false)
        var hidden=w
        hidden.community.values=hidden.community.values.map{_ in 0}
        print("stripe available",snake.visible(w),snake.visible(hidden),snake.visible(dragonWorld(true)))
        Study.require(snake.visible(w) && !snake.visible(hidden) && !snake.visible(dragonWorld(true)))
        let clear=Mesh(instanced:true),full=Mesh(instanced:true)
        clear.regional(hidden,0)
        full.regional(w,0)
        Study.require(full.parts.filter{$0.shape == .stripe}.count==1)
        Study.require(!clear.parts.contains{$0.shape == .stripe})
        for n in 0...3 {
            let bank=shellCheck(.snakeBank,n,0.75)
            let top=bank.v.filter{length(P($0.p.x,$0.p.z))<0.231 && $0.p.y > -0.042}
            let deviation=top.map{abs($0.p.y)}.max() ?? 0
            let body=shellCheck(.stripe,n,0.292)
            let bottom=body.v.filter{$0.n.w==244}.map{$0.p.y}.min() ?? 1
            print("substrate mm",n,deviation*1000,bottom*1000)
            Study.require(deviation<0.001 && abs(bottom)<0.00083)
        }
        var arrival:Float=0,lowest:Float=1,highest:Float=0
        var error:Float=0
        for frame in 0..<540 {
            w.tick=frame/3
            let f=Float(frame%3)/3
            let pose=snake.pose(w,f),target=snake.views(w,f)[1].center
            var a=V(0,0.008483,0)
            var sum:Float=0
            for i in 1...168 {
                let next=snake.point(pose,V(0,0.008483,Float(i)*0.001))
                sum+=length(next-a)
                a=next
            }
            error=max(error,abs(sum-0.168))
            arrival=max(arrival,pose.z)
            let height=target.y-snake.at.y
            highest=max(height,highest)
            lowest=min(height,lowest)
            Study.require(length(target).isFinite && height>0.012 && height<0.094)
        }
        print("nose range mm",lowest*1000,highest*1000,"flick",arrival,"length error mm",error*1000)
        Study.require(error<0.000031 && arrival>0.991)
    }

    static let flatsScenes=["redCrab","redCrabFace","redCrabSand","redCrabTop","redCrabSide","whiteCrab","whiteCrabFace","whiteCrabSand","whiteCrabTop","whiteCrabSide","sandCrab","sandCrabFace","sandCrabSand","sandCrabTop","sandCrabSide"]
    static func flatsCamera(_ key:String,_ w:World,_ f:Float)->Camera {
        let k:Crab=key.hasPrefix("red") ? .red:(key.hasPrefix("white") ? .fiddler:.bubbler)
        let views=k.views(w,f)
        if key.hasSuffix("Face") {return views[1]}
        if key.hasSuffix("Sand") {return views[2]}
        if key.hasSuffix("Top") {return Camera(center:views[0].center,yaw:k.yaw,pitch:1.471,radius:0.081*k.size)}
        if key.hasSuffix("Side") {return Camera(center:views[0].center,yaw:k.yaw+1.06,pitch:0.117,radius:0.066*k.size)}
        return views[0]
    }
    static func flatsScene(_ key:String,_ renderer:Renderer)->World {
        let w=dragonWorld(false)
        renderer.region(Region.japan(false),81)
        renderer.camera=flatsCamera(key,w,renderer.fraction)
        return w
    }
    // Intersect the actual sand triangles at the eight dactyl tips. A
    // radial envelope includes the burrow, so a lowest-vertex comparison
    // alone cannot prove that a foot is still on sand.
    static func substrate(_ bed:Mesh,_ m:Float,_ tips:[V])->[Float] {
        var heights=[Float](repeating:-1,count:tips.count)
        for j in stride(from:0,to:bed.i.count,by:3) {
            let corner=bed.v[Int(bed.i[j])]
            if corner.n.w != m {continue}
            let a=corner.p.xyz,b=bed.v[Int(bed.i[j+1])].p.xyz-a
            let c=bed.v[Int(bed.i[j+2])].p.xyz-a
            let det=b.x*c.z-b.z*c.x
            if abs(det)<1e-13 {continue}
            for (k,p) in tips.enumerated() {
                let d=p-a
                let u=(d.x*c.z-d.z*c.x)/det
                let v=(d.z*b.x-d.x*b.z)/det
                if min(u,v)>=(-0.0001) && u+v<=1.0001 {
                    heights[k]=max(heights[k],a.y+u*b.y+v*c.y)
                }
            }
        }
        return zip(tips,heights).map{$0.0.y-$0.1}
    }
    static func flatsFit() {
        var w=dragonWorld(false)
        var hidden=w
        hidden.community.values=hidden.community.values.map{_ in 0}
        let full=Mesh(instanced:true),clear=Mesh(instanced:true)
        full.regional(w,0)
        clear.regional(hidden,0)
        for k in Crab.allCases {
            let (a,x,y,z)=k.frame
            print("flats",k,"station",a,"incline",y,"present",k.visible(w),k.visible(dragonWorld(true)))
            Study.require(k.visible(w) && !k.visible(hidden) && !k.visible(dragonWorld(true)))
            Study.require(full.parts.filter{$0.shape==k.plate}.count==1)
            Study.require(!clear.parts.contains{$0.shape==k.plate})
            Study.require(clear.parts.contains{$0.shape==k.bed})
            Study.require(abs(dot(x,y))+abs(dot(y,z))+abs(dot(x,z))<0.0001)
            for n in 0...3 {
                let soil=shellCheck(k.bed,n,0.281)
                let body=shellCheck(k.plate,n,0.059)
                var tips=[V](repeating:up,count:8)
                var tall:Float=0
                for v in body.v {
                    if v.n.w==249 && v.p.y<0.001 {
                        let row=v.p.z>0.01 ? 0:(v.p.z>0 ? 1:(v.p.z > -0.021 ? 2:3))
                        let slot=row+(v.p.x>0 ? 4:0)
                        if tips[slot].y>v.p.y {tips[slot]=v.p.xyz}
                    }
                    if v.n.w==248 {tall=max(tall,abs(v.p.x))}
                }
                let gaps=substrate(soil,252,tips)
                let width=tall*2000*k.size
                print("toes",k,n,gaps.map{$0*1000*k.size},"width mm",width)
                Study.require(gaps.allSatisfy{$0<0 && $0 > -0.00041})
                Study.require(abs(width/k.size-30)<0.151)
            }
            var peak:Float=0
            for j in 0..<1080 {
                w.tick=j/3
                let f=Float(j%3)/3
                let b=k.pose(w,f)
                peak=max(peak,b.y)
                Study.require(k.views(w,f).allSatisfy{length($0.center).isFinite && $0.radius>0.011})
            }
            print("major lift",k,peak)
            Study.require((peak>0.79)==(k == .fiddler))
        }
    }

    static let helixScenes=["snail","snailFace","snailWhorl","snailTop","snailSide","snailHabitat","winkle","winkleFace","winkleWhorl","winkleTop","winkleSide","winkleHabitat"]
    static func helixCamera(_ key:String,_ w:World,_ f:Float)->Camera {
        let k:Snail=key.hasPrefix("winkle") ? .batillaria:.ezo
        let sites=k.views(w,f)
        if key.hasSuffix("Face") {return sites[1]}
        if key.hasSuffix("Whorl") {return sites[2]}
        if key.hasSuffix("Top") {return Camera(center:sites[0].center,yaw:1.63,pitch:1.473,radius:k.marine ? 0.042:0.074)}
        if key.hasSuffix("Side") {return Camera(center:sites[0].center,yaw:sites[0].yaw+Float.pi,pitch:0.214,radius:sites[0].radius)}
        if key.hasSuffix("Habitat") {return Camera(center:k.bed.origin,yaw:0.94,pitch:0.651,radius:k.marine ? 0.318:0.945)}
        return sites[0]
    }
    static func helixScene(_ key:String,_ renderer:Renderer)->World {
        let north=key.hasPrefix("snail")
        let w=dragonWorld(north)
        renderer.region(Region.japan(north),81)
        renderer.camera=helixCamera(key,w,renderer.fraction)
        return w
    }
    static func helixFit() {
        for k in Snail.allCases {
            var w=dragonWorld(!k.marine)
            var hidden=w
            hidden.community.values=hidden.community.values.map{_ in 0}
            let full=Mesh(instanced:true),clear=Mesh(instanced:true)
            full.regional(w,0)
            clear.regional(hidden,0)
            print("helix",k,k.bed.origin,k.visible(w),k.visible(hidden),k.visible(dragonWorld(k.marine)))
            Study.require(k.visible(w) && !k.visible(hidden) && !k.visible(dragonWorld(k.marine)))
            Study.require(full.parts.filter{$0.shape==k.shape}.count==1)
            Study.require(!clear.parts.contains{$0.shape==k.shape})
            let axis=normalize(k.marine ? V(0.086,-0.147,-1):V(0.696,0.673,-0.311))
            let side=normalize(cross(axis,up)),top=cross(axis,side)
            for n in 0...3 {
                let body=shellCheck(k.shape,n,k.marine ? 0.031:0.053)
                var span=[Float](repeating:0,count:36)
                var bottom:Float=1,minZ:Float=1,maxZ:Float = -1
                var minShell:Float=1
                let coils=body.v.filter{$0.n.w<255}.map{$0.p.xyz}
                for p in coils {
                    minShell=min(minShell,p.y)
                    minZ=min(minZ,dot(p,axis))
                    maxZ=max(maxZ,dot(p,axis))
                }
                for j in 0..<span.count {
                    let angle=Float(j)*Float.pi/Float(span.count)
                    let a=side*cos(angle)+top*sin(angle)
                    var lo:Float=1,hi:Float = -1
                    for p in coils {
                        let d=dot(a,p)
                        lo=min(lo,d);hi=max(hi,d)
                    }
                    span[j]=hi-lo
                }
                for v in body.v {bottom=min(bottom,v.p.y)}
                let across=(span.max() ?? 0)*1000,lengthMM=(maxZ-minZ)*1000
                print("helix mm",k,n,lengthMM,across,"bottom",bottom*1000,"shell",minShell*1000)
                Study.require(bottom >= -0.000081 && bottom<=0.00025 && minShell>0)
                if n==3 {
                    Study.require(k.marine ? abs(across-13.2)<0.15 && abs(lengthMM-31)<0.235:abs(across-34.3)<0.51)
                }
            }
            let base=k.bed
            var past:V?
            var nearWater:Float=1,movement:Float=0,edge:Float=0
            for j in 0...3*k.duration {
                w.tick=j/3
                let f=Float(j%3)/3
                let b=k.pose(w,f)
                let (p,x,z)=base.site(k.angle(w,f),k.radius)
                if let prev=past {
                    let d=length(p-prev)
                    movement+=d
                    Study.require(d<0.000111)
                }
                if k.marine {nearWater=min(nearWater,p.y-w.tide)}
                // Follow both tentacles through a complete orbit, including the
                // slope of the sand bar. Test the 16:9 framing and near plane.
                let focus=k.views(w,f)[1]
                let vp=focus.vp(16.0/9.0)*look(focus.eye,focus.center)
                for d:Float in [-1,1] {
                    let a=k.marine ? V(d*4.991,4.821,16.427):V(d*9.263,20.453,36.278)
                    let pivot:Float=k.marine ? 5:12
                    let u=cos(b.x),v=sin(b.x),reach=b.y*0.62+b.z*d*0.366
                    let t=V(u*a.x+v*(a.z-pivot),a.y,u*(a.z-pivot)-v*a.x+pivot)
                    let g=t+V(0.7*b.z-0.24*d*reach,reach,-0.718*reach)*(k.marine ? 1.04:3.29)
                    let point=p+(x*g.x+base.y*g.y+z*g.z)*0.001
                    let clip=vp*F(point,1)
                    Study.require(clip.z>0 && clip.z<clip.w)
                    edge=max(edge,max(abs(clip.x),abs(clip.y))/clip.w)
                }
                past=p
                Study.require(dot(z,cross(x,base.y))>0.9999 && b.x.isFinite)
                Study.require(k.views(w,f).allSatisfy{length($0.center).isFinite && $0.radius>0.011})
            }
            print("orbit",k,"mm",1000*movement,"min mean water mm",1000*nearWater,"max projected tip",edge)
            Study.require(edge<0.919)
            Study.require(movement>k.radius*5.99 && movement<k.radius*6.53 && nearWater>0)
        }
    }

    static let papilioScenes=["maackii","maackiiFace","maackiiTop","maackiiSide","maackiiFlight","maackiiWide","xuthus","xuthusFace","xuthusTop","xuthusSide","xuthusFlight","xuthusWide"]
    static func papilioCamera(_ key:String,_ w:World,_ f:Float)->Camera {
        let k:Papilio=key.hasPrefix("xuthus") ? .xuthus:.maackii
        let views=k.views(w,f)
        if key.hasSuffix("Top") {return views[2]}
        if key.hasSuffix("Face") {return views[1]}
        let a=k.flight(w,f)
        if key.hasSuffix("Wide") {
            return Camera(center:k.bloom(w,f)-up*0.105,yaw:k.heading-0.27,pitch:0.518,radius:0.764)
        }
        if key.hasSuffix("Side") {
            return Camera(center:views[0].center,yaw:a.yaw+1.516,pitch:0.082,radius:0.122*k.scale)
        }
        if key.hasSuffix("Flight") {return Camera(center:a.p,yaw:a.yaw+2.371,pitch:0.454,radius:0.241*k.scale)}
        return views[0]
    }
    static func papilioScene(_ key:String,_ renderer:Renderer)->World {
        let north=key.hasPrefix("xuthus")
        var w=dragonWorld(north)
        if !north {w.season?.month=3}
        if key.hasSuffix("Flight") {w.tick=91}
        if key.hasSuffix("Side") {w.tick=9}
        renderer.region(Region.japan(north),81)
        renderer.camera=papilioCamera(key,w,renderer.fraction)
        return w
    }
    static func pollinationFit(_ k:Papilio,_ w:World) {
        let stand=k.stand
        // Cast through the native triangles, in the flower's own frame.
        // Sub-millimetre offsets are easily lost in world coordinates.
        let petals=stand.flower.shape(3)
        let body=PapilioBody(Mesh(),3,k)
        let front=dir(k.heading-stand.cluster[0].angle)
        let side=cross(up,front)
        for d:Float in [-1,1] {
            for j in 0...1 {
                let toe=body.landing(d,j)
                let point=(side*toe.x+up*(toe.y+11.4)+front*(toe.z-14))*k.scale
                var best:Float = -100
                for i in stride(from:0,to:petals.i.count,by:3) {
                    let a=petals.v[Int(petals.i[i])].p.xyz*1000
                    let b=petals.v[Int(petals.i[i+1])].p.xyz*1000-a
                    let c=petals.v[Int(petals.i[i+2])].p.xyz*1000-a
                    let q=point-a
                    let determinant=b.x*c.z-b.z*c.x
                    if abs(determinant)<1e-11 {continue}
                    let u=(q.x*c.z-q.z*c.x)/determinant
                    let v=(b.x*q.z-b.z*q.x)/determinant
                    if u>=0 && v>=0 && u+v<=1 {
                        best=max(best,a.y+u*b.y+v*c.y)
                    }
                }
                let overlap=best-point.y
                print("petal contact",k,d,j,"mm",overlap)
                Study.require(overlap>0.02 && overlap<0.06)
            }
        }
        for n in 0...3 {
            _=shellCheck(stand.branches,n,stand.bush ? 1.335:0.446)
            _=shellCheck(stand.leaf,n,stand.bush ? 0.082:0.158)
            _=shellCheck(stand.flower,n,stand.bush ? 0.027:0.018)
            if !stand.bush {_=shellCheck(stand.bud,n,0.018)}
        }
        for month in 0..<12 {
            var copy=w
            copy.season?.month=month
            Study.require(k.feeding(copy)==stand.season.contains(month))
            let m=Mesh(instanced:true)
            stand.place(m,copy,0.5,0.33)
            let flowers=m.parts.filter{$0.shape==stand.flower}
            Study.require(flowers.isEmpty != stand.season.contains(month))
            if let f=flowers.first {
                Study.require(distance(f.transform.anchor.xyz,k.bloom(copy,0.5))<0.000005)
            }
        }
    }
    static func papilioFit() {
        for kind in Papilio.allCases {
            var w=dragonWorld(!kind.green)
            w.season?.month=kind.green ? 3:6
            Study.require(kind.visible(w) && !kind.visible(dragonWorld(kind.green)) && kind.feeding(w))
            pollinationFit(kind,w)
            var absent=w;absent.rain=true
            Study.require(!kind.visible(absent))
            let clear=Mesh(instanced:true)
            clear.regional(absent,0)
            Study.require(!clear.parts.contains{$0.shape==kind.thorax})
            absent.rain=false
            absent.community.values=absent.community.values.map{_ in 0}
            Study.require(!kind.visible(absent) && !kind.feeding(absent))
            let all=Mesh(instanced:true)
            all.regional(w,0)
            Study.require(all.parts.filter{$0.shape==kind.wing(true)}.count==2)
            for level in 0...3 {
                let head=shellCheck(kind.thorax,level,0.036)
                let fore=shellCheck(kind.wing(true),level,0.055)
                let back=shellCheck(kind.wing(false),level,0.055)
                let lengthMM=fore.v.map{length($0.p.xyz)}.max() ?? 0
                let count=head.i.count+2*(fore.i.count+back.i.count)
                let span=2*(1.161+(fore.v.map{$0.p.x}.max() ?? 0)*1000)*kind.scale
                print("papilio",kind,"level",level,"triangles",count/3,"fore",lengthMM*kind.scale*1000,"span",span)
                Study.require(abs(lengthMM*1000-50)<2 && span>=83 && span<=109)
                // The tail has a distinct material and normals, and shares
                // its entire hinge with the scalloped margin at all LODs.
                let end=back.v.filter{Int($0.n.w)==260 && $0.c.w==0}
                let edge=Set(back.v.filter{Int($0.n.w)==259 && $0.c.w==1}.map{$0.p.xyz})
                Study.require(end.count>=3 && end.allSatisfy{edge.contains($0.p.xyz)})
            }
            var gap:Float=0,peak:Float=0,travel:Float=0,last:V?,contacts=0
            for j in 0...1800 {
                w.tick=j/6
                let f=1+Float(j%6)/6
                let m=Mesh(instanced:true)
                kind.place(m,w,f,true)
                Study.require(m.parts.count==5)
                let a=kind.flight(w,f)
                let pivot=m.parts[0].transform
                if let p=last {
                    let span=distance(a.p,p)
                    travel+=span;peak=max(peak,span)
                }
                last=a.p
                for wing in m.parts.dropFirst() {
                    let t=wing.transform
                    let r=t.anchor.xyz-pivot.anchor.xyz
                    let x=abs(dot(r,a.x))/kind.scale
                    let y=dot(r,a.y)/kind.scale
                    let z=dot(r,a.z)/kind.scale
                    let fore=wing.shape==kind.wing(true)
                    let home=V(1.161,fore ? 1.357:0.951,fore ? 5.431:2.156)
                    gap=max(gap,distance(home,V(x,y,z)*1000))
                    let cross=dot(t.x.xyz,t.y.xyz)
                    Study.require(abs(cross)<0.0001 && abs(dot(t.y.xyz,t.z.xyz))<0.0001)
                    Study.require(abs(length(t.x.xyz)-kind.scale)<0.0001)
                }
                if a.sip==1 {
                    contacts+=1
                    let shaft=kind.stand.frame(w,f)
                    let local=shaft.transpose*(a.p-kind.bloom(w,f))/kind.scale
                    Study.require(distance(local,up*0.0114-dir(kind.heading)*0.014)<0.00001)
                    Study.require(distance(a.y,shaft.columns.1)<0.00001 && a.tuck==0)
                }
            }
            print("papilio",kind,"1801 poses contact",contacts,"m",travel,"max step mm",peak*1000,"hinge mm",gap)
            Study.require(travel>4 && peak<0.05 && gap<0.004 && contacts>100)
        }
    }

    static let tepalScenes=["shaga","shagaSide","shagaWide","shagaBack","oni","oniSide","oniWide","oniBack"]
    static func tepalCamera(_ name:String,_ w:World,_ f:Float)->Camera {
        let flower:BankFlower=name.hasPrefix("shaga") ? .iris:.tigerLily
        let v=flower.views(w,f)
        if name.hasSuffix("Side") {return v[1]}
        if name.hasSuffix("Wide") {return v[2]}
        if name.hasSuffix("Back") {
            return Camera(center:v[0].center,yaw:1.398,pitch:flower.iris ? 0.732:0.572,
                          radius:flower.iris ? 0.183:0.312)
        }
        return v[0]
    }
    static func tepalScene(_ key:String,_ renderer:Renderer)->World {
        let north=key.hasPrefix("oni")
        var w=dragonWorld(north)
        if !north {w.season?.month=3}
        renderer.region(Region.japan(north),81)
        renderer.camera=tepalCamera(key,w,renderer.fraction)
        return w
    }
    static func tepalFit() {
        for kind in BankFlower.allCases {
            var w=dragonWorld(!kind.iris)
            for month in 0..<12 {
                w.season?.month=month
                let m=Mesh(instanced:true)
                m.regional(w,0)
                let open=kind.season.contains(month)
                Study.require(kind.visible(w)==open)
                Study.require(m.parts.contains{$0.shape==kind.flower}==open)
                Study.require(m.parts.contains{$0.shape==kind.sprout}==open)
                Study.require(m.parts.contains{$0.shape == .irisFan}==kind.iris)
            }
            for n in 0...3 {
                let stem=shellCheck(kind.sprout,n,kind.iris ? 0.642:1.324)
                let petals=shellCheck(kind.flower,n,kind.iris ? 0.028:0.089)
                if kind.iris {_=shellCheck(.irisFan,n,0.682)}
                print("tepal",kind,n,"stem",stem.i.count/3,"flower",petals.i.count/3)
            }
            w.season?.month=kind.season.lowerBound
            var gap:Float=0
            for tick in 0..<790 {
                w.tick=tick
                w.rain=tick%3==0
                let f=Float(tick%7)/6
                let m=Mesh(instanced:true)
                kind.place(m,w,f,0.461)
                let posed=m.parts.filter{$0.shape==kind.flower}
                Study.require(posed.count==16)
                let open=kind.plumes.filter{$0.open}
                for (i,item) in posed.enumerated() {
                    let stem=m.parts.filter{$0.shape==kind.sprout}[i/4].transform
                    let joint=open[i%4]
                    let wind=simd_float3x3(stem.x.xyz,stem.y.xyz,stem.z.xyz)
                    let axis=wind*joint.axis
                    let start=stem.anchor.xyz+wind*(joint.tip*0.001)
                    let tip=item.transform
                    let delta=distance(start,tip.anchor.xyz)
                    gap=max(gap,delta)
                    Study.require(distance(tip.y.xyz,axis*joint.scale)<0.0001)
                    Study.require(abs(dot(tip.x.xyz,tip.z.xyz))<0.0001)
                }
            }
            print("tepal",kind,"flower disconnection mm",gap*1000)
            Study.require(gap<0.000005)
        }
    }

    static let daisyScenes=["bellis","bellisSide","bellisWide","bellisNoon","bellisEvening","bellisRain","bellisNight","bellisClose","clump"]
    static func daisyCamera(_ key:String,_ w:World,_ f:Float)->Camera {
        let cameras=BankDaisy().views(w,f)
        if key=="clump" {return Camera(center:pos(BankDaisy.clump)+Trefoil.head,yaw:1.891,pitch:0.221,radius:0.083)}
        if key=="bellisWide" {return cameras[2]}
        if key=="bellisSide" || key=="bellisEvening" {return cameras[1]}
        if key=="bellisClose" {
            var c=cameras[0]
            c.pitch=0.391
            return c
        }
        if key=="bellisNoon" {
            var c=cameras[0]
            c.pitch=1.388
            return c
        }
        return cameras[0]
    }
    static func daisyScene(_ key:String,_ renderer:Renderer)->World {
        var w=dragonWorld(true)
        if key=="bellisRain" {w.rain=true}
        if key=="bellisEvening" {w.season?.elapsed=9*Season.hour}
        if key=="bellisNight" {w.season?.elapsed=13*Season.hour}
        renderer.region(Region.japan(true),81)
        renderer.camera=daisyCamera(key,w,renderer.fraction)
        if key=="bellisNoon" {w.season?.elapsed=150*Season.hour/60}
        renderer.studySunHour=nil
        return w
    }
    static func daisyFit() {
        let plant=BankDaisy()
        var w=dragonWorld(true)
        Study.require(plant.visible(w) && !plant.visible(dragonWorld(false)))
        for n in 0...3 {
            let petals=shellCheck(.bellisHead,n,0.013)
            _=shellCheck(.bellisStem,n,0.117)
            _=shellCheck(.bellisLeaves,n,0.071)
            let rays=Set(petals.v.filter{Int($0.n.w)==275}.map{$0.n.w})
            Study.require(rays.count==(n==0 ? 18:36))
        }
        var low:Float=1,high:Float=0,diff:Float=0,prev:Float?
        for i in 0...1440 {
            w.season?.elapsed=Season.hour*i/60
            let fold=plant.closure(w)
            if let p=prev {diff=max(diff,abs(fold-p))}
            prev=fold
            low=min(low,fold);high=max(high,fold)
            let m=Mesh(instanced:true)
            w.tick=i
            let f=Float(i%4)/4
            plant.place(m,w,f,0.361)
            let placed=Study.value(m.parts.first{$0.shape == .bellisHead}).transform
            let q=plant.views(w,f)[0].center-up*0.002
            Study.require(placed.anchor.w==fold && distance(q,placed.anchor.xyz)<0.000005)
        }
        print("bellis",low,high,"max step per minute",diff)
        Study.require(low==0 && high==1 && diff<0.018)
        for month in 0..<12 {
            w.season?.month=month
            let all=Mesh(instanced:true)
            all.regional(w,0)
            Study.require(all.parts.contains{$0.shape == .bellisHead} == plant.visible(w))
            Study.require(all.parts.contains{$0.shape == .clover} == (4...9).contains(month))
        }
    }

    static let fungusScenes=["mushroom","mushroomGills","mushroomWide","mushroomLow","mushroomTop","mushroomDeep"]
    static func fungusCamera(_ key:String,_ w:World,_ f:Float)->Camera {
        let c=Ringless().views(w,f)
        if key=="mushroomGills" {return c[1]}
        if key=="mushroomWide" {return c[2]}
        if key=="mushroomLow" {return Camera(center:c[1].center,yaw:1.183,pitch:-0.333,radius:0.054)}
        if key=="mushroomTop" {return Camera(center:c[2].center,yaw:1.365,pitch:1.421,radius:0.291)}
        if key=="mushroomDeep" {return Camera(center:c[0].center+up*0.005,yaw:1.554,pitch:1.253,radius:0.042)}
        return c[0]
    }
    static func fungusScene(_ key:String,_ renderer:Renderer)->World {
        let w=dragonWorld(false)
        renderer.region(Region.japan(false),81)
        renderer.camera=fungusCamera(key,w,renderer.fraction)
        return w
    }
    static func fungusFit() {
        let fruit=Ringless()
        var w=dragonWorld(false)
        Study.require(fruit.visible(w) && !fruit.visible(dragonWorld(true)))
        for i in 0...3 {
            _=shellCheck(.stipes,i,0.137)
            _=shellCheck(.leafMould,i,0.218)
            for p in [Piece.honeyCap,.honeyButton] {
                let cap=shellCheck(p,i,p == .honeyCap ? 0.03141:0.025)
                if i>0 {
                    Study.require(cap.v.contains{Int($0.n.w)==277})
                }
            }
        }
        let items=Fruiting.group
        var space:Float=1e3
        for j in items.indices {
            let node=items[j]
            Study.require(node.tip.y>node.knee.y)
            Study.require(abs(length(node.y)-1)<0.0001)
            Study.require(abs(dot(node.x,node.z))<0.0001)
            let floor=HoneyCap(Mesh(),3,node.early).spot(0,0,-1)
            let roof=HoneyCap(Mesh(),3,node.early).spot(0,0,1)
            let h=dot(node.y,node.tip-node.p)/node.scale
            Study.require(h>floor.y && h<roof.y)
            for prev in items.prefix(j) {
                space=min(space,distance(node.p,prev.p)-node.capRadius-prev.capRadius)
            }
        }
        print("ringless caps",items.count,"min internal clearance mm",space)
        Study.require(space>0)
        for month in 0..<12 {
            w.season?.month=month
            let all=Mesh(instanced:true); all.regional(w,0)
            Study.require(all.parts.contains{$0.shape == .stipes} == fruit.visible(w))
            let m=Mesh(instanced:true)
            fruit.place(m,w,0.81)
            Study.require(m.parts.count==(fruit.visible(w) ? (items.count+1)*3:0))
            if !fruit.visible(w) {continue}
            for (j,a) in m.parts.enumerated() where a.shape != .stipes {
                let k=(j/(items.count+1))*(items.count+1)
                let stem=m.parts[k].transform
                let p=items[j-k-1].p*0.001
                let top=stem.anchor.xyz+simd_float3x3(stem.x.xyz,stem.y.xyz,stem.z.xyz)*p
                Study.require(distance(a.transform.anchor.xyz,top)<0.000003)
            }
        }
    }

    static let shoalScenes=["lagoon","lagoonBed","lagoonSurface","lagoonHigh","lagoonLow","lagoonWide"]
    static func shoalCamera(_ key:String,_ w:World,_ f:Float)->Camera {
        let p=BayFloor.naruto
        var cam=Camera(center:V(p.x,-0.313,p.y),yaw:0.43,pitch:0.116,radius:0.513)
        switch key {
        case "lagoonBed":cam.center.y = -0.643;cam.pitch=0.581;cam.radius=0.321
        case "lagoonSurface":cam.pitch = -0.681;cam.radius=0.316
        case "lagoonHigh","lagoonLow":cam.pitch = -0.32
        case "lagoonWide":cam.radius=0.616;cam.pitch = -0.091
        default:break
        }
        return cam
    }
    static func shoalScene(_ key:String,_ renderer:Renderer)->World {
        var w=dragonWorld(false)
        if key=="lagoonLow" {w.tick=980}
        if key=="lagoonHigh" {w.tick=280}
        renderer.region(Region.japan(false),81)
        renderer.camera=shoalCamera(key,w,renderer.fraction)
        return w
    }
    static func shoalFit() {
        for level in 0...3 {_=shellCheck(.baySand,level,0.72)}
        var w=dragonWorld(false)
        for i in 0...1302 {
            w.tick=i
            for key in shoalScenes {
                let cam=shoalCamera(key,w,1)
                Study.require(cam.eye.y<w.tide-0.041 && cam.eye.y>BayFloor.y+0.093)
            }
        }
        print("wet orbits",1303*shoalScenes.count)
    }

    static let batoidScenes=["manta","eagleFace","eagleTop","eagleBank","eagleSide","eagleJaw","eagleTail","rayBack","raySwing"]
    static func batoidCamera(_ key:String,_ w:World,_ f:Float)->Camera {
        let a=BayRay.Cruise(w,f)
        let c=a.eyes()
        switch key {
        case "eagleFace":return c[1]
        case "eagleBank":return c[2]
        case "eagleTop":return Camera(center:a.center,yaw:a.angle+1.62,pitch:1.428,radius:0.263)
        case "eagleSide":return Camera(center:a.center,yaw:a.angle+1.482,pitch:0.104,radius:0.373)
        case "eagleJaw":return Camera(center:a.world(V(0,-0.019,0.084)),yaw:a.angle+0.414,pitch:-1.232,radius:0.166)
        case "eagleTail":return Camera(center:a.world(V(0,0,-0.147)),yaw:a.angle-1.951,pitch:0.278,radius:0.256)
        case "rayBack":return Camera(center:a.center,yaw:a.angle+3.177,pitch:0.036,radius:0.853)
        case "raySwing":return Camera(center:a.center,yaw:a.angle+0.082,pitch:-0.137,radius:0.517)
        default:return c[0]
        }
    }
    static func batoidScene(_ key:String,_ renderer:Renderer)->World {
        var w=dragonWorld(false)
        if key=="eagleBank" || key=="eagleTop" {w.tick=81}
        if key=="rayBack" || key=="raySwing" {w.tick=54}
        renderer.region(Region.japan(false),81)
        renderer.camera=batoidCamera(key,w,renderer.fraction)
        return w
    }
    // Mirror the five-point sweep to measure the moving distal arc as
    // well as the bent tail. Both are evaluated in millimetres in the log.
    static func wavePoint(_ q:V,_ a:BayRay.Cruise)->V {
        var p=q
        let l=max(0,abs(p.x)-0.042)
        if l>0 {
            let k=l/0.216
            let t=a.phase+6.1*p.z
            let u=a.sweep*k,base:Float=0.015+0.112*k
            let angles=[base*0.14+u*sin(t-0.305*k)*0.473,base*0.46+u*sin(t-0.610*k)*0.797,
                        base*0.76+u*sin(t-0.915*k)*0.958,base+u*sin(t-1.22*k)*1.143]
            let weights:[Float]=[4,2,4,1]
            var c:Float=1,s:Float=0
            for j in 0..<4 {
                c+=weights[j]*cos(angles[j])
                s+=weights[j]*sin(angles[j])
            }
            p.x=(p.x<0 ? -1:1)*(0.042+l*c/12-p.y*sin(angles[3]))
            p.y=l*s/12+p.y*cos(angles[3])
        }
        if p.z < -0.16 {
            let l:Float = -0.16-p.z
            let k=l/1.45
            let x=p.x
            p.x=1.45*(1-cos(k))+cos(k)*x
            p.z = -0.16-sin(k)*(1.45-x)
            p.y+=0.021*l*l*sin(a.phase-0.72-4.54*l)
        }
        return a.world(p)
    }
    static func batoidFit() {
        var w=dragonWorld(false)
        let ray=BayRay()
        Study.require(ray.visible(w) && !ray.visible(dragonWorld(true)))
        for level in 0...3 {
            let shape=shellCheck(.eagleRay,level,1.08)
            var low=V(repeating:1.2),high = -low
            for v in shape.v {
                low=simd_min(low,v.p.xyz)
                high=simd_max(high,v.p.xyz)
            }
            let span=(high-low)*1000
            print("eagle-ray",level,span)
            Study.require(abs(span.x-516)<0.02 && abs(span.z-1223)<0.02)
        }
        let tips:[V]=[V(0.258,0.002,-0.025),V(-0.258,0.002,-0.025),V(0,0,-1.05),
                      V(0,0.036,0.017),V(0,-0.034,0.016)]
        var dry:Float=1,bed:Float=1,minEye:Float=1
        for j in 0...9000 {
            w.tick=j
            let a=BayRay.Cruise(w,1)
            for q in tips {
                let t=wavePoint(q,a)
                dry=min(dry,w.tide-t.y)
                bed=min(bed,t.y-BayFloor.y)
                Study.require(distance(t,a.center)<1.08)
            }
            for cam in a.eyes() {
                minEye=min(minEye,w.tide-cam.eye.y,cam.eye.y-BayFloor.y)
            }
        }
        print("eagle orbit",9001,"air bed lens mm",dry*1000,bed*1000,minEye*1000)
        Study.require(min(dry,bed,minEye)>0.057)
    }

    static let moridScenes=["murasoi","rockHead","rockBed","rockSide","rockTop","chigo","codHead","codBed","codSide","codBelly"]
    static func moridKind(_ name:String)->Isoya {
        name.hasPrefix("cod") || name=="chigo" ? .morid:.rockfish
    }
    static func moridCamera(_ name:String,_ w:World,_ f:Float)->Camera {
        let kind=moridKind(name),a=Isoya.Drift(w,f,kind)
        let views=a.views()
        switch name {
        case "codHead","rockHead":return views[1]
        case "codBed","rockBed":return views[2]
        case "codSide","rockSide":
            return Camera(center:views[0].center,yaw:a.angle+1.624,pitch:0.021,radius:a.cod ? 0.231:0.151)
        case "rockTop":return Camera(center:views[0].center,yaw:a.angle+1.429,pitch:1.147,radius:0.145)
        case "codBelly":
            return Camera(center:a.world(V(0,-0.017,0.037)),yaw:a.angle+1.349,pitch:-1.026,radius:0.137)
        default:return views[0]
        }
    }
    static func moridScene(_ key:String,_ renderer:Renderer)->World {
        let w=dragonWorld(true)
        renderer.region(Region.japan(true),81)
        Study.require(moridKind(key).visible(w))
        renderer.camera=moridCamera(key,w,renderer.fraction)
        return w
    }
    static func moridFit() {
        var w=dragonWorld(true)
        for kind:Isoya in [.rockfish,.morid] {
            let cod=kind == .morid
            Study.require(kind.visible(w))
            Study.require(!kind.visible(dragonWorld(false)))
            for k in 0...3 {
                var n=0
                var low=V(repeating:.infinity),high = -low
                for piece in [kind.flesh,kind.web] {
                    let m=shellCheck(piece,k,cod ? 0.209:0.133)
                    n+=m.i.count/3
                    for v in m.v {low=min(low,v.p.xyz);high=max(high,v.p.xyz)}
                    for j in stride(from:0,to:m.i.count,by:3) {
                        let a=m.v[Int(m.i[j])].p.xyz,b=m.v[Int(m.i[j+1])].p.xyz,c=m.v[Int(m.i[j+2])].p.xyz
                        Study.require(length_squared(cross(b-a,c-a))>1e-30)
                    }
                }
                let span=(high-low)*1000
                Study.require(abs(span.z-(cod ? 301.8:172.37))<1.72)
                print("fish",kind,k,span,n)
            }
            var water:Float=1,floor:Float=1,gap:Float=1
            for i in 0...5301 {
                w.tick=i
                let a=Isoya.Drift(w,1,kind)
                let d=cod ? V(0.063,0.063,0.176):V(0.042,0.051,0.107)
                let reach=dot(abs(V(a.x.y,a.y.y,a.z.y)),d)
                water=min(water,w.tide-a.center.y-reach)
                floor=min(floor,a.center.y-reach-BayFloor.y)
                for view in a.views() {
                    gap=min(gap,w.tide-view.eye.y,view.eye.y-BayFloor.y)
                }
            }
            print("swimming",kind,"samples",5302,"water, bottom, lens margins mm",V(water,floor,gap)*1000)
            Study.require(water>0.047 && floor>0.051 && gap>0.032)
        }
    }

    static let benthosScenes=["eelSeeds","eelFlow","eelBed","kelpBlade","kelpShell","kelpBed"]
    static func benthosCamera(_ key:String,_ w:World,_ f:Float)->Camera {
        let north=key.hasPrefix("kelp"),p=north ? BayFloor.isoya:BayFloor.naruto
        let center=V(p.x,BayFloor.y,p.y)
        switch key {
        case "kelpBlade":return Camera(center:center+up*0.162,yaw:1.253,pitch:0.13,radius:0.282)
        case "kelpShell":return Camera(center:center+V(0.089,0.062,0.067),yaw:0.835,pitch:0.312,radius:0.154)
        case "eelSeeds":return Camera(center:center+V(0.131,0.156,0.031),yaw:2.758,pitch:0.037,radius:0.419)
        case "eelFlow":return Camera(center:center+V(0.293,0.223,-0.121),yaw:1.988,pitch:0.046,radius:0.437)
        default:return Camera(center:center+up*0.167,yaw:1.221,pitch:-0.074,radius:0.522)
        }
    }
    static func benthosScene(_ key:String,_ renderer:Renderer)->World {
        let north=key.hasPrefix("kelp")
        let w=dragonWorld(north)
        renderer.region(Region.japan(north),81)
        renderer.camera=benthosCamera(key,w,renderer.fraction)
        return w
    }
    // Compare the submitted geometry across changes in the observation
    // catalogue. Only hash initialized SIMD lanes, never enum padding,
    // Swift Hasher seeds or allocator-dependent object representations.
    static func regionalFit() {
        for north in [false,true] {
            var digest:UInt64=0xcbf29ce484222325
            func add(_ n:UInt32) {digest=(digest ^ UInt64(n)) &* 0x100000001b3}
            func lane(_ p:F) {
                Study.require(p.x.isFinite && p.y.isFinite && p.z.isFinite && p.w.isFinite)
                add(p.x.bitPattern);add(p.y.bitPattern);add(p.z.bitPattern);add(p.w.bitPattern)
            }
            var count=0,least=Int.max,most=0
            let original=dragonWorld(north)
            var times=[Double]()
            for j in 0..<42 {
                var w=original
                w.tick=34*j
                w.season?.elapsed=(j*37*Season.day)/3
                w.rain=j%3==2
                for i in w.community.values.indices {
                    let table:[Float]=[0,0.071999,0.072,0.08999,0.09,0.213,0.529]
                    if j%7 != 0 {w.community.values[i]=table[(j+i)%table.count]}
                    if j==41 {w.community.values[i]=0}
                }
                for slot in Watch.slots(w) {add(UInt32(slot))}
                let f=Float(j%4)*0.25+0.125
                let m=Mesh(instanced:true,strands:true)
                let a=ProcessInfo.processInfo.systemUptime
                m.regional(w,w.seconds+(f-1)*0.1,f)
                times.append(ProcessInfo.processInfo.systemUptime-a)
                for b in [m,m.gauze].compactMap({$0}) {
                    for v in b.v {lane(v.p);lane(v.n);lane(v.c)}
                    for u in b.i {add(u)}
                    for r in b.parts {
                        let x=r.transform
                        add(UInt32(r.shape.rawValue))
                        lane(x.anchor);lane(x.x);lane(x.y);lane(x.z);lane(x.tint)
                        add(r.size.bitPattern);add(r.radius.bitPattern)
                    }
                    count+=b.i.count/3
                }
                let size=m.v.count+m.parts.count
                least=min(least,size);most=max(most,size)
            }
            Study.require(most>least && count>0)
            print("habitat",north ? "north":"south",times.count,least,most,count,String(digest,radix:16))
            print("median regional us",times.sorted()[times.count/2]*1e6)
        }
    }
    static func benthosFit() {
        var properties=[Piece:(Float,Float,Float)]()
        for shape:Piece in [.intertidal,.kombu,.eelgrass] {
            var h:Float=0,r:Float=0,lo:Float=1
            for l in 0...3 {
                let m=shellCheck(shape,l,shape == .intertidal ? 0.258:0.602)
                for v in m.v {
                    let p=v.p.xyz
                    let turn:Float=shape == .intertidal ? 0:0.10521*v.c.w
                    h=max(h,p.y+turn*abs(p.z))
                    lo=min(lo,p.y)
                    r=max(r,length(P(p.x,abs(p.z)+turn*abs(p.y))))
                }
            }
            print("blade bounds mm",shape,V(lo,h,r)*1000)
            properties[shape]=(lo,h,r)
        }
        for north in [false,true] {
            let site=north ? BayFloor.isoya:BayFloor.naruto
            let margin:Float=north ? 0.052:0.267
            var air:Float=1,clearance:Float=1,interval:Float=1
            for seed:UInt64 in [81,13,17,1023,738,5231,0,UInt64.max] {
                let m=Mesh(instanced:true)
                KelpBed.place(m,seed,north)
                for item in m.parts {
                    let t=item.transform
                    let p=t.anchor.xyz
                    let g=Study.value(properties[item.shape])
                    let reach=length(t.x.xyz)*g.2
                    let radius=length(P(p.x,p.z)-site)
                    let lane=north ? min(abs(radius-0.813),abs(radius-1.874)):abs(radius-1.45)
                    let maxY=length(t.y.xyz)*g.1+p.y
                    interval=min(interval,item.radius-sqrt(pow(length(t.y.xyz)*max(-g.0,g.1),2)+reach*reach))
                    air=min(air,-0.181-maxY)
                    clearance=min(clearance,lane-reach-margin)
                }
            }
            print("lane",north ? "north":"south","air,side,box margins mm",V(air,clearance,interval)*1000)
            Study.require(air>0.014 && clearance>0.001 && interval>0)
        }
    }
}
#endif
