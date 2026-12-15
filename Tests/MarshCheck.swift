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
#endif
