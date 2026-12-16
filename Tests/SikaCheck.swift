#if DETAIL_STUDY
import Foundation
import simd

extension DetailCheck {
    static let sikaScenes=["doe","doeSide","doeRear","doeHead","doeIris","doeWinter",
                           "doeWalk","doeTracks","doeHoof","browse","nibble","lift","grazing"]
    static func sikaWorld(_ winter:Bool)->World {
        let bay=Region.japan(false)
        let origin=CivilOrigin(Date(timeIntervalSince1970:winter ? 1767778200:1783416600),
                               Study.value(TimeZone(secondsFromGMT:0)))
        let setting=Setting(origin:origin,coastline:true,latitude:bay.lat,climate:bay.climate,terrain:1)
        return World(seed:81,setting:setting)
    }
    static func sikaScene(_ name:String,_ renderer:Renderer)->World {
        var w=sikaWorld(name=="doeWinter")
        Study.require(Sika.present(w))
        renderer.region(Region.japan(false),81)
        switch name {
        case "doeWalk","doeTracks":w.tick=167
        case "doeHoof":w.tick=78
        case "browse","nibble":w.tick=75
        case "grazing":w.tick=107
        case "lift":w.tick=114
        default:break
        }
        renderer.camera=sikaCamera(name,Sika.time(w,1))
        return w
    }
    static func sikaCamera(_ name:String,_ t:Float)->Camera {
        let pose=Study.value(Sika.pose(t))
        let yaw=pose.route.yaw
        let c=pose.world(V(0,0.676,0.113))
        let head=pose.world(pose.face(V(0,0.013,0.026)))
        switch name {
        case "doeSide":return Camera(center:c,yaw:yaw+1.524,pitch:0.073,radius:1.731)
        case "doeRear":return Camera(center:c,yaw:yaw-2.584,pitch:0.141,radius:1.77)
        case "doeHead":return Camera(center:head,yaw:yaw+0.774,pitch:0.059,radius:0.387)
        case "doeIris":
            let p=pose.world(pose.face(V(0.059,0.009,0.039)))
            return Camera(center:p,yaw:yaw+1.295,pitch:0.034,radius:0.111)
        case "doeWalk":return Camera(center:c,yaw:yaw+1.183,pitch:0.089,radius:1.752)
        case "doeTracks":return Camera(center:pose.world(up*0.24),yaw:yaw+1.527,pitch:0.091,radius:0.89)
        case "doeHoof":return Camera(center:pose.feet[1]+up*0.057,yaw:yaw+0.386,pitch:0.2,radius:0.218)
        case "nibble":return Camera(center:head,yaw:yaw-1.049,pitch:0.088,radius:0.678)
        case "browse","grazing","lift":return Camera(center:c,yaw:yaw-1.244,pitch:0.122,radius:1.876)
        default:return Camera(center:c,yaw:yaw-1.321,pitch:0.073,radius:1.893)
        }
    }

    static func sikaFit() {
        let w=sikaWorld(false)
        Study.require(Sika.summer(w)==1 && Sika.summer(sikaWorld(true))==0)
        var thin=w
        thin.community.values=thin.community.values.map{_ in 0.071}
        Study.require(Sika.present(w) && !Sika.present(thin))
        Study.require(!Sika.present(World(setting:Setting(terrain:2))) && !Sika.present(World()))
        let low=Study.value(QuadRig.get("sikaFar")).bones
        for name in ["sikaNear","sikaFar"] {
            let rig=Study.value(QuadRig.get(name))
            let shape=Surface.get(name)
            Study.require(rig.skin.count==shape.vertices.count)
            Study.require(zip(low,rig.bones).allSatisfy{$0.head==$1.head && $0.tail==$1.tail})
            print(name,"triangles",shape.indices.count/3,"length",rig.skin.count)
        }
        var slides:Float=0,ankle:Float=0,error:Float=0,sole:Float=0
        var minFace=Float.infinity,maxStep:Float=0
        var longest:Float=0,contacts=0,bites=0
        var previous:Sika?
        for frame in 0...4224 {
            let pose=Study.value(Sika.pose(Float(frame)/120))
            for slot in 0..<4 {
                let hoof=pose.feet[slot],start=8+4*slot
                if pose.planted[slot] {
                    contacts+=1
                    let gap=abs(hoof.y-ground(P(hoof.x,hoof.z)))
                    sole=max(sole,gap)
                    if let last=previous,last.planted[slot] {
                        slides=max(slides,distance(hoof,last.feet[slot]))
                    }
                }
                for j in start...start+3 {
                    let a=pose.bone(j,low[j].head),b=pose.bone(j,low[j].tail)
                    error=max(error,abs(distance(a,b)-low[j].length))
                    if j<start+3 {
                        ankle=max(ankle,distance(b,pose.bone(j+1,low[j+1].head)))
                    }
                    if let p=previous {
                        maxStep=max(maxStep,distance(p.world(p.bone(j,low[j].tail)),pose.world(b)))
                    }
                }
            }
            let lips=pose.world(pose.face(V(0,0.006,0.187)))
            let height=lips.y-ground(P(lips.x,lips.z))
            if pose.eating>0.99 {bites+=1;longest=max(longest,height)}
            minFace=min(minFace,height)
            previous=pose
        }
        print("sika 120Hz 4225, ground phases",contacts,"travel",slides,"height",sole,
              "length error",error,"gap",ankle,"largest step",maxStep)
        print("sika grazing",bites,"min",minFace,"max",longest)
        Study.require(contacts>8400 && error<0.00001 && ankle<0.00001 && maxStep<0.05)
        Study.require(slides<0.00003 && sole<0.00001 && bites>300 && minFace>0 && longest<0.08)

        var full=w
        full.tick=Season.year-Season.year%Sika.loop
        let a=Study.value(Sika.pose(Sika.time(full,0.99)))
        let b=Study.value(Sika.pose(Sika.time(w,0.99)))
        Study.require(a.feet==b.feet && a.head==b.head)
        let last=Study.value(Sika.pose(Float(Sika.loop)*0.1-0.001))
        let d=distance(a.world(a.head),last.world(last.head))
        print("sika wrap",d,"head")
        Study.require(d<0.0015 && zip(last.feet,a.feet).allSatisfy{distance($0,$1)<0.0015})

        var lowEdge:Float=0,highEdge:Float=0,heavy=0,light=0
        var nose=Float.infinity
        for frame in 0...220 {
            let t=Float(frame)*0.16
            let pose=Study.value(Sika.pose(t))
            let m=Mesh(instanced:true,strands:true)
            let near=frame%3 != 2
            let key=near ? "doe":"far"
            var cam=sikaCamera(key,t)
            if !near {cam.radius=34}
            m.plumageView=ViewCone(cam,3840,2160,.zero)
            m.sika(w,t)
            validate(m)
            Study.require(m.footprints.count==1 && m.pelts.count==(near ? 1:0))
            if near {heavy=m.i.count/3} else {light=m.i.count/3}
            let n=near ? 28:8
            var h=0
            for p in m.v {
                if p.n.w==223 {
                    let slot=h/(14*n)
                    if p.p.w==0 && pose.planted[slot] {
                        let dh=p.p.y-ground(P(p.p.x,p.p.z))
                        lowEdge=min(lowEdge,dh)
                        highEdge=max(highEdge,dh)
                    }
                    h+=1
                } else if p.n.w==43 {
                    nose=min(nose,p.p.y-ground(P(p.p.x,p.p.z)))
                }
            }
            Study.require(h==56*n)
        }
        print("sika posed",light,heavy,"hoof edges",lowEdge,highEdge,"min rhinarium",nose)
        Study.require(lowEdge > -0.002 && highEdge<0.002 && nose>0.001 && heavy>120000 && light<10000)
    }
}
#endif
