#if DETAIL_STUDY
import Foundation
import Metal
import CoreImage
import CryptoKit
import simd

// Standalone, deterministic test camera. No application delegate, preferences,
// screen capture or save files. All subjects use the production rendering path.
class SaverSurface:NSObject {
    let bounds:CGRect
    init(width:Int,height:Int) {bounds=CGRect(x:0,y:0,width:width,height:height);super.init()}
}

@main struct DetailCheck {
    // Put a single speaker at the lens to sample the saved pose channels
    // independently of a partner, speech generation, or stepped world time.
    nonisolated(unsafe) static var portraitPose:ConversationPose?
    static func speech(_ name:String,_ step:Int?) -> ConversationPose? {
        switch name {
        case "mouth","mouthLady","vowelA","vowelI","vowelO","vowelLady","turnSmile","turnSmileLady","talkProfile","speaker","listener","senior","junior","parted":break
        default:return nil
        }
        var turn=ConversationPose()
        turn.engaged=true
        turn.warmth=name.hasPrefix("turnSmile") ? 0.84:0.14
        turn.jaw=["mouth","mouthLady","turnSmile","turnSmileLady","listener"].contains(name) ? 0:1
        turn.round=name=="vowelO" ? 0.92:0
        turn.wide=name=="vowelI" ? 0.87:0
        if name=="parted" {turn.jaw=0.48}
        if let step {
            let t=Float(step)/30
            turn.warmth=0.124+0.629*smooth(1.73,3.43,t)
            let ease=smooth(0.29,0.51,t)*(1-smooth(2.72,3.21,t))
            turn.jaw=(0.33+0.67*abs(sin(13.72*t+0.85*sin(t*7.4))))*ease
            turn.round=0.92*max(0,sin(6.48*t))
            turn.wide=0.87*max(0,-sin(6.48*t))
            turn.pitch=0.047*sin(4.65*t)*ease
            turn.brow=0.002*(1+sin(t*4.14))
        }
        return turn
    }
    static let grassScenes=["pasture","meadowLow","rye","tuft","hareGrass","foxGrass","levee","doorstep"]
    static let earScenes=["earEdge","earInside","panicle","panicleTip","panicleSide","wildGrass","inWind"]
    static let buildScenes=["jobsite","slabStep","skeletonStep","cladStep","finalStep","scaffold","joinPin","plank","treadTop","bracing","nettingEdge","plinths","castPier","slabEdge","capGuard","stubCore","underDeck","bars","screenClose","screenWide","screenSide","sheet"]
    static let curbScenes=["carPass","vanPass","lorryPass","sideMirror","laneLook"]
    static let vistaScenes=["vistaBasin","vistaPeak","vistaHiroshima","vistaHakodate","vistaRiver","vistaBasinWide"]
    static let sitterScenes=["frameM","angleM","sideM","frameF","angleF","sideF","matronF","patronM","vellumM","vellumF","lightRimM","lightRimF","nearM","nearF"]
    static let kinScenes=["kin","kinAngle","kinSide"].flatMap { prefix in
        (0..<12).map{prefix+String($0)}
    }
    static let growing=[0,1,3,4,5,6,8,10,12,15,18,29,45,67,85]
    static let outlines=growing.flatMap {["traceM"+String($0),"traceF"+String($0)]}
    static let straight=growing.flatMap {["ageM"+String($0),"ageF"+String($0)]}
    static let scenes=outlines+straight+kinScenes+sitterScenes+curbScenes+vistaScenes+buildScenes+earScenes+grassScenes+dragonScenes+benthosScenes+moridScenes+batoidScenes+shoalScenes+fungusScenes+daisyScenes+tepalScenes+papilioScenes+helixScenes+flatsScenes+coilScenes+sunningScenes+baskScenes+marshScenes+sikaScenes+["dogNose","dogWing","dogFolds","catNose","catWing","catFolds","foxNose","foxWing","foxFolds","hareNose","hareWing","hareFolds","oak0","oak1","oak2","spruce0","spruce2","plum0","plum2","willow1","willow2","oak3","oak9","oak15","willow0","willow3","willow9","willow15","spruce6","plum6","spruce26","plum26","oak6","oak12","oak26","oak45","oak67","oak82","willow6","willow12","willow26","willow45","willow67","willow82","cheekM","cheekF","jawM","jawF","browM","browF","dogLap","catLap","dogLick","catLick","dogSlurp","catSlurp","porcelain","folded","mosaic","sunScreen","munten","warmStone","afternoon","blueRail","fabric","clothPin","potted","greenJar","frameBay","ribs","outerFin","frontDoor","ledger","sideSpan","screenFoot","drying","whiteCap","skyPath","mainGate","passage","shelfGrille","fuji","windHall","tendril","purple","banner","bud","aqueduct","leafy","wilt","rime","shoot","firstBloom","relax","beamPost","pod","shelter","birch","brace","tapDeck","stopValve","sunCell","flue","cisternTop","serviceDeck","ridgeLine","sunDeck","canopyDeck","planter","roofShade","solarBank","cells","workDeck","motorStack","roofAnnex","eaves","smokestack","brickLip","landing","reading","lampShade","kitchen","curtain","dining","loft","rear","doors","entry","court","corner","second","fourth","laundrette","brick","atrium","highrise","goldHour","hamlet","apartments","factory","boulevard","ribbons","gravelDisk","leafbed","blades","floorBed","riffle","school","pike","fledge","dace","goldline","silt","veil","operculum","shoal","fins","caudal","fry","sidelight","ventral","peering","below","topwave","pools","skimming","stoneNE","stoneSE","stoneNW","stoneSW","spring","bowl","inlay","kakehi","trickle","bambooKnot","mossEdge","washHigh","rill","slosh","lanternwell","rinse","poolLip","nozzle","motor","tailgate","mirrorAuto","sideGlass","tire","brake","hub","rimCam","motorDoor","motorSeat","wipers","motorLamp","bonnet","truck","bed","flatDeck","shuttle","passing","roadCurve","northEdge","eastEnd","seal","poleSide","curbView","lampHead","socket","grating","gutter","road","wetTurn","mouth","mouthLady","vowelA","vowelI","vowelO","vowelLady","turnSmile","turnSmileLady","talkProfile","speaker","listener","senior","junior","parted","byway","wetDog","puddle","rimLow","wetPaws","wetRoad","clover","trefoil","meadow","grit","patina","ford","soil","path","verge","dam","rush","tread","thong","laces","flank","heel","reverse","kidsBoot","tabi","tea","drink","thumb","basin","basinEdge","bucket","dip","floating","liquid","lap","kitten","waterline","lightEye","womanEye","lookAside"]+coastViews+lookouts.keys.sorted()+["wingPlate","moorwing","summerGlow","glowOverWater","fireBelly","batWatch","nightwing","membrane","bankBat","lanternfly","glow","wings","fritillary","catPaws","dogPaws","catClaw","dogClaw","catHeel","dogHeel","catPastern","dogPastern","dogPant","dogGrin","dogJaw","dogLaugh","dogTeeth","dog","cat","dogFront","catFront","dogProfile","catProfile","dogIris","catIris","dogPelt","catPelt","dogBrow","catBrow","dogSide","catSide","fox","hare","foxFace","hareFace","foxProfile","foxFront","hareProfile","fish","heron","wade","strike","plume","sparrow","human","gaze","hat","front","hem","alar","flowMan","earLeaf","helixEar","alarLady","flowLady","earLady","earBack","kasaProfile","knot","chin","cord","templeHat","townsman","resident","woman","child","elder","temple","braid","collar","detailEye","hand","nails","handFront","palm","shirtButton","neck","wovenBand","lapel","back","sashKnot","blouse","summer","sleeve","lining","pocket","shoulder","footwear","sandal","outfit","sash","tunic","elbow","collarDetail","river","bank","rain","maple","mapleDew","mapleAutumn","mapleBend","fan","fork","mapleBud","lobes","stem","cedar","sugi","sprig","bark","grass","field","brook","needles","vine","wall","pot","petal","lantern","span","planks","baluster","crestTile","noseTile","tileSeam","tileGroup","thatchFace","thatchSeam","thatchFar","house","tile","door","lamp","logs","cabin","reeds","terrace","stair","rooftop","tower","urban","village","forest","street","bridge"]
    static func main() {
        Thread.current.qualityOfService = .utility
        Study.run {try run()}
    }
    static func early()->World {
        var setting=Setting()
        setting.origin=CivilOrigin(Date(timeIntervalSince1970:1797224400),TimeZone(secondsFromGMT:32400)!)
        var w=World(seed:81,setting:setting)
        w.season?.camp=0;w.season?.settled=35
        w.lots[0]=Lot(use:.home)
        return w
    }
    static let lookouts:[String:(north:Bool,slot:Int)] = [
        "fisher":(false,0),"fishing":(false,0),"billTips":(false,0),
        "nuthatch":(true,0),"nuthatchCling":(true,0),
        "blacktail":(false,1),"slaty":(true,2),"flightTips":(true,2),
        "duckSide":(false,3),"duck":(false,3),"duckEye":(false,3),"duckBow":(false,3),
        "coalTit":(true,5),"winterBranch":(true,5),"whiteEye":(false,6),
        "boughPerch":(false,6),"swallow":(false,7),
        "piedWagtail":(false,8),"wagtail":(false,9)
    ]
    static func perched(_ w:World,_ t:Float,_ key:String,_ slot:Int)->Camera {
        var c=Watch.view(w,t,slot)
        switch key {
        case "fishing":c.radius=0.287;c.pitch=0.14;c.yaw=0.37
        case "billTips":c.radius=0.186;c.pitch=0.21;c.yaw=1.83
        case "duckEye","duckSide":
            let (p,yaw)=FieldBird.duck.location(w,t)
            c.yaw=yaw+1.34;c.pitch=0.063;c.radius=key=="duckEye" ? 0.403:0.922
            if key=="duckEye" {c.center=p+up*0.126+dir(yaw)*0.22}
        case "duckBow":c.yaw=0.34;c.pitch=0.11;c.radius=0.939
        case "nuthatchCling":c.pitch = -0.077;c.radius=0.26
        case "flightTips":c.pitch = -0.21;c.radius=1.58
        case "winterBranch","boughPerch":c.pitch=0.023;c.radius=0.237;c.yaw=0.46
        default:break
        }
        return c
    }
    static func gripTest() {
        for b:FieldBird in [.tit,.whiteEye,.whiteWagtail,.blackWagtail] {
            var minD:Float=100,maxD:Float = -100,count=0
            let w=World(seed:81)
            for j in 0..<156 {
                let t=Float(j)/30
                let m=Mesh()
                let (point,yaw)=b.location(w,t)
                if !b.wagtail && point.y>b.perch.y+b.height+0.0001 {continue}
                m.pose(point,yaw)
                m.plumage(b,t,0,false)
                let feet=m.v.filter{$0.n.w==0}
                Study.require(!feet.isEmpty && feet.count%2==0)
                for k in 0...1 {
                    let mid=feet.count/2
                    let arr=feet[mid*k..<(mid*(k+1))]
                    let gap=Study.value(arr.map { a -> Float in
                        if b.wagtail {return a.p.y-0.19}
                        let d=a.p.xyz-b.perch
                        return length(P(d.y+0.008,d.z))-0.008
                    }.min())*1000
                    minD=min(gap,minD)
                    maxD=max(gap,maxD)
                    count+=1
                }
            }
            print("grip-mm",b.name,count,minD,maxD)
            Study.require(count>0 && minD > -1.0 && maxD < 0.25)
        }
        for north in [true,false] {
            var minD:Float=99,maxD:Float = -99,count=0
            for j in 0..<(north ? 192:30) {
                let t=Float(j)/30
                let m=Mesh()
                let nm=Watch.nuthatchMotion(t)
                let h=1.53+nm.yOffset
                if north {
                    if nm.airborne>0.0001 {continue}
                    m.pose(V(0,h,-Watch.boleRadius(h)-0.0358),.pi)
                    m.riverBird(true,t,false,barkTurn:nm.pitch,crouch:nm.crouch,airborne:0,
                                headYaw:nm.headYaw,headLift:nm.headLift,height:h)
                } else {
                    m.pose(V(2.68,1.32,5.2),-1.57)
                    m.riverBird(false,t,false)
                }
                let feet=m.v.filter{$0.n.w==0}
                Study.require(!feet.isEmpty && feet.count%2==0)
                for k in 0...1 {
                    let mid=feet.count/2
                    let arr=feet[mid*k..<(mid*(k+1))]
                    let gap=Study.value(arr.map { a -> Float in
                        let p=a.p.xyz
                        if north {return length(P(p.x,p.z))-Watch.boleRadius(p.y)}
                        let r=0.012575-(p.z-5.2)*0.00521
                        return length(P(p.x-2.674,p.y-1.2713))-r
                    }.min())*1000
                    minD=min(gap,minD)
                    maxD=max(gap,maxD)
                    count+=1
                }
            }
            print("grip-mm",Watch.label(north,0),count,minD,maxD)
            Study.require(count>0 && minD > -1.12 && maxD < 0.21)
        }
    }
    static func census() {
        for b in FieldBird.allCases where b != .sparrow {
            let bird=Mesh()
            bird.plumage(b,0,0,true)
            validate(bird)
            let z=bird.v.map{$0.p.z},x=bird.v.map{$0.p.x}
            let total=(Study.value(z.max())-Study.value(z.min()))*1000
            let reach=(Study.value(x.max())-Study.value(x.min()))*1000
            let posed=Mesh()
            posed.plumage(b,0,0,b == .swallow)
            let clearance=(b.height+Study.value(posed.v.map{$0.p.y}.min()))*1000
            print("field-mm",b,total,reach,clearance)
            Study.require(abs(total-b.form.lengthMM)<1 && abs(reach-Study.value(b.form.spanMM))<1)
            if b != .swallow && b != .duck {Study.require(abs(clearance)<1)}
        }
        for slot in [0,1,2,10] {
            let m=Mesh()
            if slot==0 || slot==10 {m.riverBird(slot==10,0,true)} else {m.gull(slot,0,0,0)}
            validate(m)
            let z=m.v.map{$0.p.z},x=m.v.map{$0.p.x}
            let total=(Study.value(z.max())-Study.value(z.min()))*1000
            let reach=(Study.value(x.max())-Study.value(x.min()))*1000
            print("field-mm",Watch.label(slot==10,slot%10),total,reach)
            let form=Study.value(BirdForm.table[Watch.scientific(slot==10,slot%10)])
            Study.require(abs(total-form.lengthMM)<1 && abs(reach-Study.value(form.spanMM))<1)
        }
        for name in lookouts.keys.sorted() {
            guard let (north,slot)=lookouts[name] else {continue}
            let m=Mesh()
            switch slot {
            case 0:m.riverBird(north,0,false)
            case 1,2:m.gull(slot,0,0,0)
            default:m.plumage(Study.value(FieldBird(rawValue:slot)),0,0,slot==7)
            }
            validate(m)
            print("observed",name,"triangles",m.i.count/3)
        }
    }
    static let coastViews=["littoral","valveInside","beachline","valveWash","valveFan","strand","backwash","inshore","dunes","tideline","lappingSea","beachLow","terraceBeach","saltEdge","upbeach","cove","foreshore","cliff","net","cork","basket","tyre","bollard","portFront","openShed","port","sail","hold","wheel","cabinBoat","sailWake","return","lading","mooring","shed","wharf","launch","island","islandNorth","strait","beach","bayside","northHarbor"]
    static func vistaScene(_ name:String,_ r:Renderer)->World {
        switch name {
        case "vistaBasin","vistaPeak","vistaBasinWide":
            let bay=Region.japan(false)
            r.region(bay,2)
            var w=World(seed:2,setting:Setting(coastline:true,volcano:true,latitude:bay.lat,climate:bay.climate,terrain:1))
            for _ in 0..<488 {w.step()}
            w.rain=false
            w.atmosphere=Atmosphere()
            w.atmosphere?.cloud=0.45
            w.atmosphere?.wind=0.52
            r.studySunHour=10.2
            if name=="vistaBasin" {
                r.camera=Camera(center:V(-60,12,0),yaw:1.38,pitch:0.14,radius:135)
            } else if name=="vistaPeak" {
                r.camera=Camera(center:V(-26,7.5,-16),yaw:1.56,pitch:0.08,radius:38)
            } else {
                r.camera=Camera(center:.zero,yaw:0.23,pitch:0.69,radius:3920)
            }
            return w
        case "vistaHiroshima","vistaHakodate":
            let north=name=="vistaHakodate"
            let bay=Region.japan(north)
            r.region(bay,81)
            var w=World(seed:81,setting:Setting(coastline:true,latitude:bay.lat,climate:bay.climate,terrain:north ? 2:1))
            w.tick=165;w.era=2
            w.ferry.phase=w.tick;w.ferry.cargo=3;w.ferry.passengers=2
            w.rain=false
            w.atmosphere=Atmosphere()
            w.atmosphere?.cloud=0.55
            w.atmosphere?.wind=0.48
            r.studySunHour=10.2
            r.camera=Camera(center:V(-2,2.0,-58),yaw:0.14,pitch:0.36,radius:34)
            return w
        default: // vistaRiver
            r.region(nil,81)
            var w=World(seed:81)
            for _ in 0..<488 {w.step()}
            w.rain=false
            w.atmosphere=Atmosphere()
            w.atmosphere?.cloud=0.55
            w.atmosphere?.wind=0.45
            r.studySunHour=10.2
            r.camera=Camera(center:V(-0.2,1.35,-3.5),yaw:0.06,pitch:0.14,radius:11.2)
            return w
        }
    }
    static func moor(_ key:String,_ r:Renderer)->World {
        let north=["cliff","islandNorth","northHarbor"].contains(key)
        let bay=Region.japan(north)
        let setting=Setting(coastline:true,latitude:bay.lat,climate:bay.climate,terrain:north ? 2:1)
        var w=World(seed:81,setting:setting)
        r.region(bay,81)
        let pickup=["mooring","lading","port","launch"].contains(key)
        w.tick=pickup ? 43:key=="return" ? 484:165
        w.era=["wheel","cabinBoat","return","launch","northHarbor"].contains(key) ? 3:2
        w.ferry.phase=w.tick
        w.ferry.cargo=w.era==3 ? 6:3
        w.ferry.passengers=2
        let f=w.ferry.fraction
        let p=V(5-16*f,w.tide,-40-4*f)
        switch key {
        case "port":r.camera=Camera(center:V(4,0.61,-38),yaw:0.74,pitch:0.28,radius:10)
        case "sail","cabinBoat":r.camera=Camera(center:p+up*1.27,yaw:-0.53,pitch:0.136,radius:5.72)
        case "return":r.camera=Camera(center:p+up*1.01,yaw:0.86,pitch:0.17,radius:5.31)
        case "hold":r.camera=Camera(center:p+V(-0.88,0.69,-0.22),yaw:-0.97,pitch:0.42,radius:2.11)
        case "wheel":r.camera=Camera(center:p+V(0.33,1.02,0),yaw:-0.616,pitch:0.17,radius:2.18)
        case "sailWake":r.camera=Camera(center:p+up*0.46,yaw:1.78,pitch:0.36,radius:4.14)
        case "lading","launch":r.camera=Camera(center:p+V(0.87,1.12,0.32),yaw:1.01,pitch:0.236,radius:3.2)
        case "mooring":r.camera=Camera(center:V(4.04,0.515,-37.34),yaw:-0.58,pitch:0.213,radius:2.38)
        case "wharf":r.camera=Camera(center:V(-11,0.87,-48),yaw:0.712,pitch:0.369,radius:9.7)
        case "shed":r.camera=Camera(center:V(-10.91,0.961,-48.2),yaw:0.259,pitch:0.147,radius:3.94)
        case "basket":r.camera=Camera(center:V(-13.37,0.827,-47.826),yaw:-0.488,pitch:0.256,radius:1.69)
        case "tyre":r.camera=Camera(center:V(6.43,0.316,-37.426),yaw:1.114,pitch:0.17,radius:1.02)
        case "net":r.camera=Camera(center:V(-8.672,1.239,-47.84),yaw:0.41,pitch:0.089,radius:1.79)
        case "bollard":r.camera=Camera(center:V(3.724,0.669,-37.423),yaw:0.657,pitch:0.195,radius:1.06)
        case "cork":r.camera=Camera(center:V(-14.27,1.766,-48.142),yaw:0.37,pitch:0.227,radius:1.33)
        case "openShed":r.camera=Camera(center:V(-13.047,1.954,-48.3),yaw:-0.145,pitch:0.09,radius:4.14)
        case "portFront":r.camera=Camera(center:V(-11.181,1.838,-48.1),yaw:0.063,pitch:0.124,radius:6.34)
        case "cove":r.camera=Camera(center:V(-3.9,0.42,-72),yaw:-1.885,pitch:0.391,radius:6.1)
        case "foreshore":r.camera=Camera(center:V(-3.9,0.06,-72),yaw:-1.32,pitch:0.286,radius:2.31)
        case "cliff":r.camera=Camera(center:V(7,2.15,-58),yaw:-1.61,pitch:0.143,radius:12.1)
        case "island","islandNorth":r.camera=Camera(center:V(1,1.72,-63),yaw:0.27,pitch:0.391,radius:27)
        case "strait":r.camera=Camera(center:V(-2,2.64,-53),yaw:-0.263,pitch:0.057,radius:13)
        case "littoral","valveInside","beachline","valveWash","valveFan":
            let id=Study.value(["littoral","valveInside","beachline","valveWash","valveFan"].firstIndex(of:key))
            r.camera=Strand.at(Strand.look[id],id)
        case "strand":r.camera=Camera(center:V(-6,0.14,-33.43),yaw:2.54,pitch:0.214,radius:1.6)
        case "backwash":r.camera=Camera(center:V(-13.68,0.13,-34.025),yaw:-1.987,pitch:0.514,radius:0.768)
        case "inshore":r.camera=Camera(center:V(-17.52,0.14,-32.52),yaw:0.45,pitch:0.608,radius:2.657)
        case "dunes":r.camera=Camera(center:V(-18.8,0.31,-31.54),yaw:3.0,pitch:0.285,radius:2.08)
        case "tideline":r.camera=Camera(center:V(-7.28,0.126,-32.927),yaw:1.75,pitch:0.295,radius:0.174)
        case "lappingSea":r.camera=Camera(center:V(-25.2,0.134,-33.36),yaw:-0.66,pitch:0.759,radius:0.413)
        case "beachLow":r.camera=Camera(center:V(-7.19,0.118,-33.1),yaw:2.44,pitch:0.144,radius:4.25)
        case "terraceBeach":r.camera=Camera(center:V(-12.4,0.14,-33.75),yaw:0.382,pitch:0.783,radius:4.48)
        case "saltEdge":r.camera=Camera(center:V(-6,0.125,-33.431),yaw:0.095,pitch:1.248,radius:1.77)
        case "upbeach":r.camera=Camera(center:V(-12.4,0.13,-33.99),yaw:2.747,pitch:0.44,radius:0.441)
        case "beach":r.camera=Camera(center:V(-4,0.59,-35),yaw:2.82,pitch:0.182,radius:6.73)
        case "northHarbor":r.camera=Camera(center:V(-11,1,-48),yaw:0.07,pitch:0.91,radius:33)
        default:r.camera=coastalView
        }
        return w
    }
    static let carViews=["motor","tailgate","mirrorAuto","sideGlass","tire","brake","hub","rimCam","motorDoor","motorSeat","wipers","motorLamp","bonnet","truck","bed","flatDeck","shuttle"]
    static func laneFor(_ name:String)->Int {
        switch name {
        case "truck","bed","flatDeck":return 6
        case "shuttle":return 11
        default:return 7
        }
    }
    static func earsTest() {
        for ripe in [false,true] {
            var n=0
            for level in 0...3 {
                let m=Mesh()
                m.sward(level,ripe)
                var reach:Float=0
                let g=m.gauze ?? Mesh()
                validate(g)
                Study.require((!g.i.isEmpty)==(ripe && level>=2))
                for v in m.v+g.v {
                    let h=max(0,v.p.y)
                    let gust=0.063*1.35*1.74*h*h
                    let horizontal=length(P(v.p.x,v.p.z))+gust*sqrt(1+0.34*0.34)
                    let vertical=abs(v.p.y)+0.086*gust
                    reach=max(reach,length(P(horizontal,vertical)))
                    Study.require(length(v.p.xyz).isFinite && abs(length(v.n.xyz)-1)<0.0001)
                }
                let count=m.i.count/3
                print("grain",ripe,level,count,"bristles",g.i.count/3,"bounds with rain",reach)
                Study.require(reach<(ripe ? 1.55:1.31) && count>n)
                Study.require(m.i.count==3*count && m.i.allSatisfy{Int($0)<m.v.count})
                n=count
            }
        }
    }

    // Move the same sitter and neutral camera together, under a lamp
    // attached to a completed home in a calendar-driven world.
    static func doorstep(_ world:inout World,_ renderer:Renderer) {
        let home=early(),mesh=Mesh(instanced:true)
        mesh.build(0,home)
        Study.require(world.people.count==1 && world.people[0].species==0)
        let porch=Study.value(mesh.parts.first{$0.shape == .light}).transform
        let across=CommandLine.arguments.contains("--lane")
        let delta=P(home.site(0).x>porch.anchor.x ? 0.86:-0.86,across ? 2.63:-0.21)
        let place=P(porch.anchor.x,porch.anchor.z)+delta
        let before=world.footing(world.people[0].p),now=world.familyTime
        world.setting=home.setting
        world.season=home.season
        world.season?.elapsed=(now*Season.year+yearTicks-1)/yearTicks
        world.lots=home.lots
        world.era=1
        world.people[0].p=place;world.people[0].goal=place
        Study.require(world.familyTime==now)
        renderer.camera.center+=world.footing(place)-before
        if CommandLine.arguments.contains("--toward") {
            let pivot=world.footing(place)
            world.people[0].heading += .pi
            renderer.camera.yaw += .pi
            renderer.camera.center=pivot+(renderer.camera.center-pivot)*V(-1,1,-1)
        }
        print("porch",porch.anchor.xyz,"sitter",place)
    }
    static func setup(_ name:String,_ renderer:Renderer)->World {
        var world=World()
        world.tick=88
        renderer.fraction=1
        renderer.studySunHour=9.45
        renderer.fixedMagnification=CommandLine.arguments.contains("--prime") ? 3.375:CommandLine.arguments.contains("--normal") ? 2.4:1
        renderer.showScale=false
        renderer.camera=overview
        if dragonScenes.contains(name) {return dragonScene(name,renderer)}
        if benthosScenes.contains(name) {return benthosScene(name,renderer)}
        if moridScenes.contains(name) {return moridScene(name,renderer)}
        if batoidScenes.contains(name) {return batoidScene(name,renderer)}
        if shoalScenes.contains(name) {return shoalScene(name,renderer)}
        if fungusScenes.contains(name) {return fungusScene(name,renderer)}
        if daisyScenes.contains(name) {return daisyScene(name,renderer)}
        if tepalScenes.contains(name) {return tepalScene(name,renderer)}
        if papilioScenes.contains(name) {return papilioScene(name,renderer)}
        if helixScenes.contains(name) {return helixScene(name,renderer)}
        if flatsScenes.contains(name) {return flatsScene(name,renderer)}
        if coilScenes.contains(name) {return coilScene(name,renderer)}
        if sunningScenes.contains(name) {return sunningScene(name,renderer)}
        if baskScenes.contains(name) {return baskScene(name,renderer)}
        if marshScenes.contains(name) {return marshScene(name,renderer)}
        if sikaScenes.contains(name) {return sikaScene(name,renderer)}
        if vistaScenes.contains(name) {return vistaScene(name,renderer)}
        let fronts:[String:(Int,V,Float,Float,Float)] = [
            "porcelain":(17,V(0,0.559,0),0.476,0.186,38.84),
            "folded":(17,V(0,0.29,2.94),-0.516,-0.317,8.29),
            "mosaic":(17,V(2.68,0.291,3.677),0.682,0.173,1.337),
            "sunScreen":(14,V(0,0.562,0),-0.556,0.221,38.27),
            "munten":(14,V(1.936,0.155,2.861),0.535,0.147,1.954),
            "warmStone":(14,V(-1.16,0.402,3.34),-0.621,0.083,6.27),
            "afternoon":(23,V(0,0.539,0),0.57,0.202,41.88),
            "blueRail":(23,V(1.862,0.139,3.694),0.636,-0.351,1.714),
            "fabric":(23,V(0.06,0.132,3.705),-0.41,0.076,3.56),
            "clothPin":(23,V(-0.306,0.145,3.692),0.481,0.239,0.408),
            "potted":(14,V(0.061,0.268,3.212),-1.46,0.211,1.617),
            "greenJar":(23,V(2.48,0.136,3.212),-1.479,0.241,1.611),
            "frameBay":(16,V(0,0.554,0),-0.72,0.238,25.44),
            "ribs":(16,V(-3.496,0.426,0.562),-2.77,-0.29,3.77),
            "outerFin":(16,V(0,0.36,-2.806),2.478,0.126,6.27),
            "frontDoor":(16,V(0,0.172,2.928),0.317,-0.286,6.875),
            "ledger":(23,V(3.453,0.292,-0.124),0.387,0.156,2.173),
            "sideSpan":(14,V(3.23,0.257,1.02),2.02,-0.1,5.913),
            "screenFoot":(14,V(2.075,0.109,2.911),0.817,-0.284,0.727),
            "drying":(14,V(-1.12,0.368,3.12),0.593,0.18,3.871),
            "whiteCap":(17,V(-0.52,0.374,3.71),-0.651,0.317,2.275),
            "skyPath":(23,V(0,0.237,3.173),-0.75,-0.587,9.73),
            "mainGate":(23,V(0,0.161,2.794),-0.643,0.143,10.265),
            "passage":(16,V(0.45,0.364,-2.519),-2.413,0.283,8.178),
            "shelfGrille":(23,V(3.55,0.192,1.477),1.963,0.458,0.969),
        ]
        if let (j,q,yaw,pitch,radius)=fronts[name] {
            world.era=4
            world.lots[j]=Lot(use:.tower)
            var rng=RNG(seed:UInt64(j+112))
            let height=Float(Mesh().storeys(.tower,j,&rng))*2.85
            let p=lotCenter(j),s:Float=p.y>0 ? -1:1
            let center=V(p.x+s*q.x,0.56+q.y*height,p.y+s*q.z)
            renderer.camera=Camera(center:center,yaw:yaw+(s>0 ? 0:.pi),pitch:pitch,radius:radius)
            return world
        }
        let roofs:[String:(Int,V,Float,Float,Float)] = [
            "fuji":(1,V(0.331,2.07,1.367),0.324,0.14,3.674),
            "windHall":(1,V(0.341,2.146,1.187),-0.509,-0.298,1.925),
            "tendril":(1,V(-1.115,1.208,0.466),-0.74,0.111,1.028),
            "purple":(1,V(-0.045,2.435,2.498),0.286,-0.036,0.736),
            "banner":(1,V(-0.045,2.574,2.498),-0.442,0.187,0.144),
            "bud":(1,V(-0.045,2.218,2.498),0.214,0.174,0.186),
            "aqueduct":(1,V(-0.045,2.411,2.498),0.13,0.15,1.252),
            "leafy":(1,V(0.107,2.651,1.478),0.341,0.736,2.549),
            "wilt":(1,V(0.107,2.651,1.478),0.341,0.736,2.549),
            "rime":(1,V(0.107,2.651,1.478),0.341,0.736,2.549),
            "shoot":(1,V(0.107,2.651,1.478),0.341,0.736,2.549),
            "firstBloom":(1,V(0.107,2.651,1.478),0.341,0.736,2.549),
            "relax":(1,V(0.312,1.025,1.309),-2.832,0.076,2.33),
            "beamPost":(1,V(-1.126,0.316,0.456),-2.347,0.286,0.916),
            "pod":(1,V(1.93,0.527,0.636),-0.872,0.32,1.425),
            "shelter":(1,V(0.226,1.454,1.387),-2.195,0.113,2.507),
            "birch":(1,V(1.663,2.275,-1.742),-0.692,0.153,1.696),
            "brace":(1,V(0.247,2.059,0.913),-1.65,-0.198,1.478),
            "tapDeck":(0,V(0.203,0.565,0.31),-0.366,0.189,1.641),
            "stopValve":(0,V(-0.68,0.461,-0.325),0.235,0.274,0.738),
            "sunCell":(2,V(1.749,0.448,0.264),-0.171,0.53,1.192),
            "flue":(7,V(-2,4.797,0),-0.814,0.576,1.361),
            "cisternTop":(0,V(0,0.82,-0.42),-0.54,0.654,8.43),
            "serviceDeck":(0,V(0.46,0.89,0.81),-0.101,0.22,2.36),
            "ridgeLine":(1,V(0.13,0.86,0.3),0.519,0.606,8.8),
            "sunDeck":(1,V(0.62,1.07,1.13),-0.625,0.122,3.26),
            "canopyDeck":(1,V(1.14,1.72,1.11),0.192,-0.245,3.2),
            "planter":(1,V(1.91,1.14,-1.22),-0.65,0.214,3.18),
            "roofShade":(1,V(-1.3,1.17,-1.09),-0.482,0.235,3.17),
            "solarBank":(2,V(0.06,1.25,0.05),-0.82,0.654,8.75),
            "cells":(2,V(0.61,0.43,1.11),1.014,0.37,2.46),
            "workDeck":(3,V(0.02,1.12,0.05),0.21,0.654,8.7),
            "motorStack":(3,V(1.63,1.02,-1.04),-0.644,0.225,3.05),
            "roofAnnex":(4,V(0.21,1.02,0.1),0.56,0.534,9.07),
            "eaves":(4,V(0.72,2,0.81),-0.462,0.012,3.31),
            "smokestack":(7,V(0.03,1.731,-0.04),-0.59,0.567,9.36),
            "brickLip":(7,V(1.99,4.61,0.03),0.76,0.326,1.56),
            "landing":(3,V(0.314,0.353,0.888),0.944,0.108,4.23)
        ]
        if let (j,d,yaw,pitch,r)=roofs[name] {
            let calendar=["leafy":6,"wilt":9,"rime":0,"shoot":2]
            if let month=calendar[name] {
                world.tick+=((month-4+12)%12)*4800
            }
            world.era=4
            let use:Use=j==1 ? .flat:j==7 ? .mill:.tower
            world.lots[j].use=use
            var rng=RNG(seed:UInt64(j+112))
            let h=Float(Mesh().storeys(use,j,&rng))*2.85
            let p=lotCenter(j),s:Float=p.y>0 ? -1:1
            renderer.camera=Camera(center:V(p.x+d.x*s,h+0.56+d.y,p.y+d.z*s),
                                   yaw:yaw+(s>0 ? 0:.pi),pitch:pitch,radius:r)
            return world
        }
        if coastViews.contains(name) {return moor(name,renderer)}
        if let (north,slot)=lookouts[name] {
            let bay=Region.japan(north)
            let setting=Setting(coastline:true,latitude:bay.lat,climate:bay.climate,terrain:north ? 2:1)
            world=World(seed:81,setting:setting)
            renderer.region(bay,81)
            world.tick = name=="nuthatchCling" ? 25:0
            Study.require(Watch.slots(world).contains(slot))
            renderer.camera=perched(world,world.seconds,name,slot)
            return world
        }
        if renderer.coast != nil {renderer.region(nil,81)}
        let p=P(6.3,0.04)
        let site=world.footing(p)
        let actor=Person(species:name.hasPrefix("cat") ? 2:1,p:p,goal:p)
        if ["dogLap","catLap","dogLick","catLick","dogSlurp","catSlurp","tea","drink","thumb","basin","basinEdge","bucket","dip","floating","liquid","lap","kitten"].contains(name) {
            let pet=name=="kitten" || name.hasPrefix("cat") ? 2:name=="lap" || name.hasPrefix("dog") ? 1:0
            var family=Lineage(rng:RNG(seed:3522))
            for _ in 0..<4 {_=family.register(world.familyTime,0,"来訪")}
            family.members[0].born=world.familyTime-yearTicks*27
            world.era=1;world.lineage=family
            var person=Person(species:pet,p:p,goal:p,identity:pet==0 ? 0:nil)
            person.intent="水飲み"
            let bowl=p+P(0,person.reach(world.petTime))
            let rest=world.footing(bowl)
            var visit=BowlVisit(key:"sample",slot:p,start:71,cupReturn:true)
            visit.height=0.075+rest.y-site.y
            visit.hold=name=="floating" ? 1:name=="dip" ? 8:name=="tea" || name=="liquid" ? 13:18
            person.atCup=visit
            world.gifts=[Event(tick:71,kind:2,p:bowl,name:"sample",rim:true)]
            world.people=["basin","basinEdge","bucket"].contains(name) ? []:[person]
            world.ecology.animals=[]
            let size=family.members[0].stature(world.familyTime)
            let dock=rest+up*0.097
            var center=rest+up*0.075
            if pet==0 && !world.people.isEmpty {
                let mesh=Mesh()
                mesh.handTrace={s,_,_,_,cup,_,_ in if s>0 {center=site+(cup ?? .zero)*size}}
                mesh.life(world,1,site+up)
            }
            switch name {
            case "dogLap","catLap","dogLick","catLick","dogSlurp","catSlurp":
                let g=LapStroke(pet==2,person.animalScale(world.petTime))
                let front=name.hasSuffix("Lick")
                let wide=name.hasSuffix("Slurp")
                let aim=center+up*(wide ? 0.054:0.012)-south*(wide ? 0.087:0.095-g.foot)
                renderer.camera=Camera(center:aim,yaw:wide ? 0.82:front ? -0.467:1.30,
                    pitch:wide ? 0.165:front ? 0.148:0.159,radius:wide ? 0.309:pet==2 ? 0.071:0.087)
            case "tea":renderer.camera=Camera(center:center,yaw:0.16,pitch:0.16,radius:0.204)
            case "drink":renderer.camera=Camera(center:center,yaw:1.14,pitch:0.046,radius:0.352)
            case "thumb":renderer.camera=Camera(center:center,yaw:-1.14,pitch:0.16,radius:0.35)
            case "liquid":renderer.camera=Camera(center:center,yaw:0.46,pitch:1.08,radius:0.18)
            case "dip":renderer.camera=Camera(center:dock,yaw:0.87,pitch:0.69,radius:0.313)
            case "floating":renderer.camera=Camera(center:dock,yaw:0.22,pitch:0.27,radius:0.227)
            case "bucket":renderer.camera=Camera(center:center-up*0.032,yaw:0.86,pitch:0.12,radius:0.37)
            case "basin":renderer.camera=Camera(center:center,yaw:0.08,pitch:0.98,radius:0.409)
            case "basinEdge":renderer.camera=Camera(center:center+east*0.146,yaw:-0.39,pitch:0.38,radius:0.153)
            default:renderer.camera=Camera(center:center+up*0.044-south*0.061,
                          yaw:1.095,pitch:0.269,radius:pet==1 ? 0.46:0.35)
            }
            return world
        }
        if ["village","street","bridge"].contains(name) {
            world=World()
            for _ in 0..<488 {world.step()}
            renderer.studySunHour=nil
            if name=="street" {renderer.camera=Camera(center:V(4,1.58,0),yaw:1.11,pitch:0.16,radius:5.7)}
            if name=="bridge" {renderer.camera=Camera(center:V(-1.45,1.5,-0.24),yaw:0.87,pitch:0.38,radius:6.7)}
            return world
        }
        if ["school","pike","fledge"].contains(name) {
            var setting=Setting()
            setting.origin=CivilOrigin(Date(timeIntervalSince1970:1797224400),TimeZone(secondsFromGMT:32400)!)
            world=World(seed:81,setting:setting)
            for _ in 0..<154 {world.step()}
            let all=world.ecology.animals.filter{$0.species == .fish}
            let member=Study.value(all.first)
            renderer.studySunHour=nil
            renderer.camera=member.inspection(world,world.seconds)
            if name=="pike" {
                renderer.camera.radius=0.34
                renderer.camera.pitch=0.78
            }
            if name=="fledge" {
                renderer.camera.radius=0.78
                renderer.camera.pitch = -0.062
            }
            print("fish-aim",member.id,member.state,member.p,all.count,world.hour)
            return world
        }
        if ["ribbons","gravelDisk","leafbed","blades","floorBed","riffle"].contains(name) {
            let p=P(stream(20.87)+0.58,20.87)
            let o=V(p.x,ground(p),p.y)
            let bed=V(stream(21.05),ground(P(stream(21.05),21.05)),21.05)
            switch name {
            case "ribbons":renderer.camera=Camera(center:o+V(0,0.156,-0.167),yaw:-1.273,pitch:0.15,radius:0.405)
            case "gravelDisk":renderer.camera=Camera(center:bed+up*0.014,yaw:1.295,pitch:0.561,radius:0.221)
            case "leafbed":renderer.camera=Camera(center:o+V(0,0.112,-0.07),yaw:-1.431,pitch:0.21,radius:0.977)
            case "blades":renderer.camera=Camera(center:o+V(0.014,0.117,-0.065),yaw:-1.626,pitch:0.039,radius:0.113)
            case "floorBed":renderer.camera=Camera(center:bed+up*0.038,yaw:0.051,pitch:0.28,radius:0.599)
            default:renderer.camera=Camera(center:o+V(0,0.183,-0.206),yaw:-1.089,pitch:0.85,radius:0.932)
            }
            world.people=[]
            world.ecology.animals=[]
            return world
        }
        if ["highrise","goldHour","hamlet","apartments","factory","boulevard"].contains(name) {
            world=World()
            if name=="hamlet" || name=="apartments" {
                var setting=Setting()
                setting.origin=CivilOrigin(Date(timeIntervalSince1970:1797224400),TimeZone(secondsFromGMT:32400)!)
                world=World(seed:81,setting:setting)
                world.season?.span=Season.pulse
                for _ in 0..<(80*455) {world.step()}
                world.season?.span=1
            } else if name=="factory" {
                world.era=4
                world.lots[0].use = .mill
            } else {
                for _ in 0..<34200 {world.step()}
            }
            print("district",name,world.people.count,world.lots.map{$0.use.rawValue})
            renderer.studySunHour = name=="goldHour" ? 17.77:9.45
            switch name {
            case "factory":renderer.camera=Camera(center:V(8,3.3,-4.35),yaw:-0.591,pitch:0.33,radius:10.2)
            case "boulevard":renderer.camera=Camera(center:V(9.75,4.28,-2.2),yaw:1.28,pitch:-0.26,radius:8.86)
            case "apartments":
                if let j=world.lots.firstIndex(where:{$0.use == .tower}) {
                    let point=world.site(j)
                    let yaw:Float=point.y<0 ? 0.43:2.71
                    renderer.camera=Camera(center:V(point.x,6.57,point.y),yaw:yaw,pitch:0.09,radius:6.82)
                }
            default:renderer.camera=Camera(center:V(0,6,0),yaw:0.824,pitch:0.655,radius:89)
            }
            return world
        }
        if curbScenes.contains(name) {
            let (seed,frame,person): (UInt64,Int,Int)=name=="vanPass" ? (13,34316,37):name=="lorryPass" ? (13,34216,18):(81,34451,2)
            world=World(seed:seed)
            for _ in 0..<frame {world.step()}
            let a=world.people[person],s:Float=a.p.y>Walkway.row(a.p) ? 1:-1
            let center=V(a.p.x,1.605,a.p.y-s*0.354)
            let angle:Float=s>0 ? 1.666:1.397
            switch name {
            case "sideMirror":renderer.camera=Camera(center:center,yaw:angle,pitch:0.027,radius:0.824)
            case "laneLook":renderer.camera=Camera(center:center+up*0.419,yaw:angle,pitch:0.374,radius:3.38)
            default:renderer.camera=Camera(center:center,yaw:angle,pitch:0.882,radius:2.153)
            }
            print("pedestrian",seed,frame,a.p,a.intent,a.heading)
            renderer.studySunHour=9.45
            return world
        }
        if buildScenes.contains(name) {
            world=buildingWorld(name)
            let p=world.site(0), base=V(p.x,0.56,p.y)
            let lot=world.lots[0]
            var rng=RNG(seed:112)
            let floors=Mesh().storeys(.tower,0,&rng)
            let n=lot.work==0 ? floors:Int(world.constructed(lot,0)*Float(floors+1))
            let top=Float(n)*2.85
            func view(_ x:Float,_ y:Float,_ z:Float,_ yaw:Float,_ pitch:Float,_ r:Float) -> Camera {
                Camera(center:base+V(x,y,z),yaw:yaw,pitch:pitch,radius:r)
            }
            print("building shot",name,floors,n,base,"work",lot.work)
            switch name {
            case "screenClose":renderer.camera=view(1.531,2.51,3.667,0.76,0.394,0.264)
            case "screenWide":renderer.camera=view(0.043,3.331,3.665,-0.466,0.317,6.642)
            case "screenSide":renderer.camera=view(1.026,2.502,3.688,1.179,-0.174,1.462)
            case "sheet":renderer.camera=view(0.572,2.768,3.683,0.119,0.068,0.849)
            case "scaffold":renderer.camera=view(-0.673,3.667,3.74,-0.911,0.336,3.44)
            case "joinPin":renderer.camera=view(0,2.943,3.551,1.041,0.383,0.455)
            case "plank":renderer.camera=view(-0.502,3.497,3.217,0.172,0.824,0.927)
            case "treadTop":renderer.camera=view(-0.247,1.843,3.314,0.593,0.257,0.52)
            case "bracing":renderer.camera=view(-0.762,2.69,3.615,-0.541,0.134,1.521)
            case "nettingEdge":renderer.camera=view(1.526,2.642,3.706,0.137,-0.14,0.534)
            case "plinths":renderer.camera=view(-1.523,0.147,3.49,0.522,0.294,0.583)
            case "castPier":renderer.camera=view(2.97,top-1.716,2.53,1.096,-0.193,1.478)
            case "slabEdge":renderer.camera=view(3.245,top-0.089,1.069,1.914,0.128,0.562)
            case "capGuard":renderer.camera=view(2.964,top+0.94,-2.62,2.742,0.393,1.533)
            case "stubCore":renderer.camera=view(-0.629,top+1,0.521,-1.256,0.71,7.847)
            case "underDeck":renderer.camera=view(-0.562,1.693,3.358,0.231,-0.488,1.212)
            case "bars":renderer.camera=view(-3.032,top+0.513,2.458,-1.802,0.237,0.698)
            case "jobsite":renderer.camera=view(0,top*0.67,0,0.622,0.366,top*1.226+5.718)
            default:renderer.camera=view(0,8.42,0,0.622,0.403,31.52)
            }
            return world
        }
        if earScenes.contains(name) {
            var setting=Setting()
            setting.origin=CivilOrigin(Date(timeIntervalSince1970:1797224400),TimeZone(secondsFromGMT:32400)!)
            world=World(seed:81,setting:setting)
            world.people=[];world.ecology.animals=[]
            let m=Mesh(instanced:true)
            for j in [0,2] {_=m.woodland(j,world,nil,nil)}
            let aim=V(9.82,0.56,0.04)
            let stems=m.parts.filter{$0.shape == .oat && $0.size>0.285}
            let b=Study.value(stems.min{distance_squared($0.transform.anchor.xyz,aim)<distance_squared($1.transform.anchor.xyz,aim)}).transform
            let h=length(b.y.xyz)
            let dip=b.anchor.xyz
            let center=dip+b.y.xyz*1.232+b.z.xyz*0.329
            let yaw=b.anchor.w
            print("panicle",name,"stems",stems.count,"size",h,"foot",dip,"crown",center)
            switch name {
            case "earEdge","earInside":
                // Straddle the 4K switch by less than a tenth of a pixel.
                var camera=Camera(center:center,yaw:yaw-1.38,pitch:0.097,radius:h*3)
                let aim=normalize(camera.center-camera.eye)
                let threshold=Piece.oat.limits.z+(name=="earEdge" ? -0.032:0.032)
                camera.radius=h*2160*1.07/threshold-dot(dip-center,aim)
                renderer.camera=camera
            case "panicle":renderer.camera=Camera(center:center,yaw:yaw+1.25,pitch:0.068,radius:h*0.517)
            case "panicleTip":renderer.camera=Camera(center:center+b.z.xyz*0.023+b.y.xyz*0.016,yaw:yaw+1.65,pitch:0.341,radius:h*0.238)
            case "panicleSide":renderer.camera=Camera(center:center,yaw:yaw-1.176,pitch:0.219,radius:h*0.734)
            case "wildGrass":renderer.camera=Camera(center:dip+b.y.xyz*0.49,yaw:1.338,pitch:0.29,radius:h*0.99)
            default:renderer.camera=Camera(center:dip+b.y.xyz*0.762,yaw:yaw+0.64,pitch:0.184,radius:h*1.843)
            }
            return world
        }
        if grassScenes.contains(name) {
            if name != "doorstep" {
                var setting=Setting()
                setting.origin=CivilOrigin(Date(timeIntervalSince1970:1797224400),TimeZone(secondsFromGMT:32400)!)
                world=World(seed:81,setting:setting)
            }
            let site=P(9.82,0.04)
            let center=pos(site)
            world.people=[];world.ecology.animals=[]
            switch name {
            case "hareGrass","foxGrass":
                let hare=name=="hareGrass"
                let s:Species=hare ? .hare:.fox
                let a=Study.value(World().ecology.animals.first{$0.species==s})
                world.ecology.animals=[Critter(id:a.id,species:s,female:true,p:site,goal:site,born: -s.maturity-800)]
                renderer.camera=Camera(center:center+up*(hare ? 0.18:0.28),yaw:1.098,pitch:0.216,radius:hare ? 0.78:1.32)
            case "pasture":renderer.camera=Camera(center:center,yaw:0.415,pitch:0.84,radius:4.71)
            case "meadowLow":renderer.camera=Camera(center:center+up*0.054,yaw:0.732,pitch:0.23,radius:1.027)
            case "rye":renderer.camera=Camera(center:center+up*0.029,yaw:0.419,pitch:0.306,radius:0.276)
            case "tuft":renderer.camera=Camera(center:center+up*0.043,yaw:0.074,pitch:1.36,radius:0.334)
            case "levee":renderer.camera=Camera(center:pos(P(stream(12)+2.48,12))+up*0.157,yaw:0.11,pitch:0.4,radius:2.16)
            default:renderer.camera=Camera(center:pos(P(7.93,-1.046))+up*0.085,yaw:1.349,pitch:0.231,radius:1.427)
            }
            return world
        }
        if name=="forest" {
            var setting=Setting()
            setting.origin=CivilOrigin(Date(timeIntervalSince1970:1797224400),TimeZone(secondsFromGMT:32400)!)
            world=World(seed:81,setting:setting)
            renderer.camera=Camera(center:V(1,0.8,-2),yaw:0.4,pitch:0.46,radius:18.4)
            return world
        }
        world.people=[]
        world.ecology.animals=[]
        if name.hasSuffix("Nose") || name.hasSuffix("Wing") || name.hasSuffix("Folds") {
            // Centred on the old bind pose. Keep framing fixed even as the
            // new nasal wings move or the width of the silhouette changes.
            let kind=String(name.prefix(while:{ $0.isLowercase }))
            let point:V,span:Float
            if kind=="cat" || kind=="dog" {
                world.people=[actor]
                if kind=="cat" {point=V(6.299035,0.81143105,0.31053331);span=0.020410538}
                else {point=V(6.3135796,0.95779526,0.43030995);span=0.040678024}
            } else {
                let s:Species=kind=="fox" ? .fox:.hare
                let a:Critter=Study.value(World().ecology.animals.first{$0.species==s})
                world.ecology.animals=[Critter(id:a.id,species:s,female:true,p:p,goal:p,born: -s.maturity-800)]
                if kind=="fox" {point=V(6.300359,0.94515294,0.44445628);span=0.028996944}
                else {point=V(6.3092604,0.8071974,0.2990929);span=0.013464451}
            }
            let close=name.hasSuffix("Folds")
            let side=name.hasSuffix("Wing")
            renderer.camera=Camera(center:point,yaw:side ? 1.01:close ? 0.067:0.349,
                                   pitch:side ? -0.039:0.102,radius:max(0.044,span*(close ? 2.29:side ? 3.72:6.1)))
            return world
        }
        switch name {
        case "catPaws","dogPaws","catClaw","dogClaw","catHeel","dogHeel","catPastern","dogPastern","dogPant","dogGrin","dogJaw","dogLaugh","dogTeeth","dog","cat","dogFront","catFront","dogProfile","catProfile","dogIris","catIris","dogPelt","catPelt","dogBrow","catBrow","dogSide","catSide":
            world.people=[actor]
            let dog=actor.species==1
            if ["catPaws","dogPaws","catClaw","dogClaw","catHeel","dogHeel","catPastern","dogPastern",].contains(name) {
                let scale=actor.animalScale(0)
                let lateral:Float=dog ? 0.085:0.068
                let hind=name.hasSuffix("Heel")
                let wide=name.hasSuffix("Paws")
                let back=name.hasSuffix("Pastern")
                let target=V(wide ? 0:lateral,wide ? 0.054:0.042,hind ? -0.231:back ? 0.20:0.258)
                renderer.camera=Camera(center:site+target*scale,yaw:wide ? 0.257:back ? 2.39:hind ? 1.047:0.324,
                    pitch:back ? 0.18:wide ? 0.39:0.187,radius:(wide ? 0.316:0.194)*scale)
            } else if name.hasSuffix("Side") {
                // Retain the same torso mark for both gaits.
                renderer.camera=Camera(center:site+up*(dog ? 0.32:0.244),yaw:1.19,pitch:0.12,radius:dog ? 1.18:0.87)
            } else {
                let head=site+V(0,dog ? 0.616:0.509,dog ? 0.439:0.431)*actor.animalScale(0)
                let scale=actor.animalScale(0)
                if ["dogPant","dogGrin","dogJaw","dogLaugh","dogTeeth"].contains(name) {
                    world.tick=112
                    let at=head+V(0,-0.056,0.052)*scale
                    let angle:Float=name=="dogPant" ? 0.25:name=="dogGrin" ? 0.006:name=="dogLaugh" ? 0.88:1.56
                    if name=="dogTeeth" {
                        renderer.camera=Camera(center:at+V(0.024,-0.046,0.024)*scale,yaw:1.31,pitch:-0.23,radius:0.152)
                    } else {
                        renderer.camera=Camera(center:at,yaw:angle,pitch:0.009,radius:0.387)
                    }
                } else if name.hasSuffix("Front") {
                    renderer.camera=Camera(center:head,yaw:0,pitch:0.04,radius:dog ? 0.443:0.312)
                } else if name.hasSuffix("Profile") {
                    renderer.camera=Camera(center:head,yaw:1.55,pitch:0.012,radius:dog ? 0.469:0.363)
                } else if name.hasSuffix("Iris") {
                    let orbit=head+V(dog ? 0.046:0.043,dog ? -0.017:-0.019,dog ? 0.015:0.02)*scale
                    renderer.camera=Camera(center:orbit,yaw:0.35,pitch:0.016,radius:dog ? 0.161:0.111)
                } else if name.hasSuffix("Brow") {
                    renderer.camera=Camera(center:head+V(0.033,0.045,0)*scale,yaw:0.575,pitch:0.34,radius:dog ? 0.241:0.176)
                } else if name.hasSuffix("Pelt") {
                    renderer.camera=Camera(center:site+up*(dog ? 0.29:0.198),yaw:2.29,pitch:0.16,radius:dog ? 0.93:0.78)
                } else {
                    renderer.camera=Camera(center:head,yaw:0.46,pitch:0.053,radius:dog ? 0.365:0.277)
                }
            }
        case "wingPlate","moorwing","summerGlow","glowOverWater","fireBelly","batWatch","nightwing","membrane","bankBat","lanternfly","glow","wings","fritillary":
            let kind:Species=["wings","fritillary","wingPlate","moorwing"].contains(name) ? .butterfly:
                ["lanternfly","glow","summerGlow","fireBelly","glowOverWater"].contains(name) ? .firefly:.bat
            let id=kind == .bat ? 62:kind == .firefly ? 53:42
            var a=Critter(id:id,species:kind,female:name=="glow",p:p,goal:p,born: -kind.maturity-600)
            a.pace=0.77
            if ["wingPlate","moorwing","glowOverWater","batWatch","summerGlow","fireBelly"].contains(name) {
                a.p=P(stream(0.24),0.24)
                var rng=RNG(seed:name=="wingPlate" ? 227:13)
                a.genes=Inheritance(&rng)
                if name=="wingPlate" {a.state="比較"}
            }
            world.ecology.animals=[a]
            let t=world.seconds
            let o=a.focus(t)
            if kind != .butterfly {renderer.studySunHour=17.42}
            switch name {
            case "wingPlate":renderer.camera=Camera(center:o,yaw:0.023,pitch:1.553,radius:0.105)
            case "moorwing","batWatch","summerGlow":renderer.camera=a.inspection(world,t)
            case "glowOverWater":renderer.camera=Camera(center:o,yaw:0.336,pitch:0.705,radius:0.052)
            case "fireBelly":renderer.camera=Camera(center:o,yaw:2.457,pitch:-0.62,radius:0.047)
            case "nightwing":renderer.camera=Camera(center:o+up*0.022,yaw:0.41,pitch:0.29,radius:0.35)
            case "membrane":renderer.camera=Camera(center:o+up*0.022,yaw:-0.51,pitch:0.98,radius:0.295)
            case "bankBat":renderer.camera=Camera(center:o+up*0.021+south*0.015,yaw:0.97,pitch:-0.11,radius:0.152)
            case "lanternfly":renderer.camera=Camera(center:o,yaw:0.57,pitch:0.84,radius:0.107)
            case "glow":renderer.camera=Camera(center:o,yaw:2.23,pitch:-0.53,radius:0.103)
            case "wings":renderer.camera=Camera(center:o,yaw:0.36,pitch:1.14,radius:0.137)
            default:renderer.camera=Camera(center:o,yaw:1.09,pitch:0.19,radius:0.169)
            }
        case _ where kinScenes.contains(name) || straight.contains(name) || outlines.contains(name):fallthrough
        case "frameM","angleM","sideM","frameF","angleF","sideF","matronF","patronM","vellumM","vellumF","lightRimM","lightRimF","nearM","nearF","oak0","oak1","oak2","spruce0","spruce2","plum0","plum2","willow1","willow2","oak3","oak9","oak15","willow0","willow3","willow9","willow15","spruce6","plum6","spruce26","plum26","oak6","oak12","oak26","oak45","oak67","oak82","willow6","willow12","willow26","willow45","willow67","willow82","cheekM","cheekF","jawM","jawF","browM","browF":
            var family=Lineage(rng:RNG(seed:3522))
            let sitter=kinScenes.contains(name) ? Int(name.filter{$0.isNumber}):nil
            let id=sitter ?? (name.hasPrefix("ageF") || name.hasPrefix("traceF") || name.hasPrefix("plum") || name.hasPrefix("willow") || name.hasSuffix("F") ? 1:0)
            for _ in 0..<max(id+1,2) {_=family.register(world.familyTime,0,"来訪")}
            let plate=sitterScenes.contains(name) || sitter != nil
            if let j=sitter {
                let m=family.members[id]
                print("sitter",j,m.female,m.inherited.genes.prefix(10))
            }
            var age=plate && !(name=="matronF" || name=="patronM") ? 29:Int(name.filter{$0.isNumber}) ?? 78
            if sitter != nil, let option=CommandLine.arguments.first(where:{$0.hasPrefix("--sitter-age=")}) {
                age=Study.value(Int(option.dropFirst("--sitter-age=".count)))
                Study.require((0...96).contains(age))
                print("sitter age",age)
            }
            family.members[id].born=world.familyTime-yearTicks*age
            world.lineage=family
            world.people=[Person(species:0,p:p,goal:p,identity:id)]
            world.era=3
            let scale=family.members[id].stature(world.familyTime)
            let young=1-smooth(0,16,Float(age))
            let shift=Float(id)*4.71
            let bob=0.017*sin(shift+world.seconds*0.27)+0.013*sin(shift+world.seconds*1.3)
            let target=world.footing(p)+V(bob,1.633-0.121*young,0.087)*scale
            let radius=scale*(0.378+0.252*young)
            renderer.camera=Camera(center:target-up*(0.016*scale),yaw:0.312,pitch:0.019,radius:radius)
            if outlines.contains(name) {
                // At the old short distance with the pivot inside the
                // skull the cheek could hide a lip in a profile study.
                let y:Float=0.028+0.022*smooth(0,16,Float(age))
                renderer.camera=Camera(center:target-V(0,y,0.014),yaw:1.509,pitch:0,radius:0.569)
            } else if straight.contains(name) {
                let span:Float=0.30+0.066*smooth(0,3,Float(age))+0.073*smooth(3,19,Float(age))
                let level:Float=0.018*(1-young)-0.003
                renderer.camera=Camera(center:target-V(0,level,0.042),yaw:0,pitch:0,radius:span)
            } else if plate {
                // A longer stand-off than the in-game close-ups: the tip of
                // the nose and the ears are at almost the same image scale.
                let side=name.hasPrefix("side")
                let angle:Float=side ? 1.571:name.hasPrefix("angle") ? 0.785:0
                let offset=V(0,-0.012,-0.060)
                renderer.camera=Camera(center:target+offset,yaw:angle,pitch:0,radius:0.94)
                if name.hasPrefix("near") || sitter != nil {
                    let profile=name.hasPrefix("kinSide")
                    let yaw:Float=profile ? 1.541:name.hasPrefix("kinAngle") ? 0.759:0
                    let center=profile ? target-V(0,0.028,0.024):target+offset
                    renderer.camera=Camera(center:center,yaw:yaw,pitch:0,radius:0.392)
                }
                if name.hasPrefix("vellum") || name.hasPrefix("lightRim") {
                    let rim=name.hasPrefix("lightRim")
                    let axis=V(0.017,-0.052,0.012)
                    renderer.camera=Camera(center:target+axis,yaw:rim ? 1.982:1.47,pitch:-0.067,radius:0.153)
                    renderer.studySunHour=6.91
                }
            } else if name.hasPrefix("spruce") || name.hasPrefix("plum") {
                renderer.camera=Camera(center:target-V(0,0.016,0.066)*scale,yaw:1.48,pitch:0.009,radius:radius)
            } else if name.hasPrefix("cheek") {
                renderer.camera=Camera(center:target+V(0.031,-0.034,0.014)*scale,yaw:0.469,pitch:-0.013,radius:0.156)
            } else if name.hasPrefix("jaw") {
                renderer.camera=Camera(center:target-up*0.038,yaw:1.098,pitch:0.045,radius:0.406)
            } else if name.hasPrefix("brow") {
                renderer.camera=Camera(center:target+V(0.018,0.011,0.013)*scale,yaw:0.09,pitch:0.044,radius:0.137)
            }
        case "mouth","mouthLady","vowelA","vowelI","vowelO","vowelLady","turnSmile","turnSmileLady","talkProfile","speaker","listener","senior","junior","parted","rush","tread","thong","laces","flank","heel","reverse","kidsBoot","tabi","waterline","lightEye","womanEye","lookAside","alar","flowMan","earLeaf","helixEar","alarLady","flowLady","earLady","earBack","kasaProfile","knot","chin","cord","templeHat","townsman","resident","woman","child","elder","temple","braid","collar","detailEye","hand","nails","handFront","palm","shirtButton","neck","wovenBand","lapel","back","sashKnot","blouse","summer","sleeve","lining","pocket","shoulder","footwear","sandal","outfit","sash","tunic","elbow","collarDetail":
            var family=Lineage(rng:RNG(seed:3522))
            for _ in 0..<4 {_=family.register(world.familyTime,0,"来訪")}
            let id=["woman","womanEye","alarLady","flowLady","earLady","earBack","braid","blouse","mouthLady","turnSmileLady","vowelLady","listener"].contains(name) ? 1:["elder","senior"].contains(name) ? 2:["child","junior"].contains(name) ? 3:0
            let age=["child","kidsBoot","tabi","junior"].contains(name) ? 8:["elder","senior"].contains(name) ? 74:27
            family.members[id].born=world.familyTime-yearTicks*age
            world.lineage=family
            world.people=[Person(species:0,p:p,goal:p,identity:id)]
            world.era=["resident","kasaProfile","knot","chin","cord","templeHat","summer","tunic","sash","sandal","lapel","wovenBand","sashKnot","handFront","rush","thong","flank","tabi"].contains(name) ? 1:3
            let standing=family.members[id].stature(world.familyTime)
            let origin=site+V(0,name=="child" ? 1.566:1.631,0.087)*standing
            renderer.camera=Camera(center:origin-up*0.027,yaw:0.222,pitch:0.054,radius:0.461)
            if speech(name,nil) != nil {
                let near=(!["speaker","listener","senior","junior","turnSmileLady","turnSmile"].contains(name))
                let female=family.members[id].female
                let along=V(0,near ? (female ? -0.071:-0.079):-0.024,near ? 0.024:0.006)
                let shift=Float(id)*4.71
                let bob=0.017*sin(shift+world.seconds*0.27)+0.013*sin(shift+world.seconds*1.3)
                let y:Float=age==8 ? 1.569:1.633
                let target=world.footing(p)+(V(bob,y,0.087)+along)*standing
                let yaw:Float=name=="talkProfile" ? 1.056:name=="parted" ? -0.23:near ? 0.016:0.228
                renderer.camera=Camera(center:target,yaw:yaw,pitch:0.002,radius:near ? 0.116:0.349)
                print("phrasing",name,female ? "f":"m",age,standing)
            }
            if ["alar","flowMan","earLeaf","helixEar","alarLady","flowLady","earLady","earBack"].contains(name) {
                let face=world.footing(p)+V(0.017*sin(Float(id)*4.71+world.seconds*0.27)+0.013*sin(Float(id)*4.71+world.seconds*1.3),1.633,0.087)*standing
                let flow=name.hasPrefix("flow")
                if flow || name.hasPrefix("alar") {
                    let target=face+V(0,id==1 ? -0.041:-0.046,0.026)*standing
                    renderer.camera=Camera(center:target,yaw:flow ? 0.601:0.209,pitch:flow ? 0.03:-0.654,radius:flow ? 0.17:0.11)
                } else {
                    let target=face+V(0.077,-0.016,id==1 ? -0.073:-0.084)*standing
                    let back=name=="helixEar" || name=="earBack"
                    renderer.camera=Camera(center:target,yaw:back ? 2.13:1.22,pitch:0.083,radius:0.19)
                }
            }
            let jaw=origin+V(0.012,-0.132,-0.009)*standing
            if name=="chin" {renderer.camera=Camera(center:jaw+up*0.025,yaw:0.611,pitch:-0.253,radius:0.203)}
            if name=="cord" {renderer.camera=Camera(center:jaw+V(0.062,0.078,-0.022),yaw:1.285,pitch:-0.006,radius:0.191)}
            if name=="knot" {renderer.camera=Camera(center:jaw-up*0.015,yaw:0.339,pitch:-0.031,radius:0.119)}
            if name=="templeHat" {renderer.camera=Camera(center:origin+V(-0.082,0.060,-0.028),yaw:-0.836,pitch:-0.406,radius:0.241)}
            if name=="kasaProfile" {renderer.camera=Camera(center:origin-up*0.071,yaw:-1.127,pitch:-0.116,radius:0.497)}
            if name=="temple" {renderer.camera=Camera(center:origin+up*0.047,yaw:1.04,pitch:0.196,radius:0.279)}
            if name=="braid" {renderer.camera=Camera(center:origin-south*0.093,yaw:2.58,pitch:0.164,radius:0.34)}
            if name=="collar" {renderer.camera=Camera(center:origin-up*0.198,yaw:0.548,pitch:0.216,radius:0.431)}
            if name=="detailEye" {renderer.camera=Camera(center:origin+V(0.016,0.001,0.001),yaw:0.106,pitch:0.104,radius:0.119)}
            if ["waterline","lightEye","lookAside","womanEye"].contains(name) {
                let angle:Float=name=="lookAside" ? 1.018:name=="lightEye" ? -0.149:0.097
                let center=origin+V(0.033,0.024,0.012)*standing
                renderer.camera=Camera(center:center,yaw:angle,pitch:0.031,radius:0.103)
            }
            if name=="hand" {renderer.camera=Camera(center:site+V(0.288,0.788,0.082),yaw:1.321,pitch:0.038,radius:0.37)}
            switch name {
            case "nails":renderer.camera=Camera(center:site+V(0.281,0.751,0.124),yaw:1.57,pitch:0.12,radius:0.186)
            case "handFront":renderer.camera=Camera(center:site+V(0.285,0.754,0.129),yaw:2.19,pitch:0.08,radius:0.266)
            case "palm":renderer.camera=Camera(center:site+V(-0.29,0.769,0.117),yaw:-0.49,pitch:0.21,radius:0.351)
            case "sleeve":renderer.camera=Camera(center:site+V(0.28,0.86,0.10),yaw:1.22,pitch:0.12,radius:0.366)
            case "blouse":renderer.camera=Camera(center:origin+V(0,-0.236,0),yaw:-0.23,pitch:0.291,radius:0.568)
            case "summer":renderer.camera=Camera(center:origin+V(0,-0.243,0),yaw:-0.21,pitch:0.344,radius:0.854)
            case "tunic":renderer.camera=Camera(center:site+V(0,1.185,0),yaw:0.39,pitch:0.136,radius:1.142)
            case "sash":renderer.camera=Camera(center:site+V(-0.062,0.964,0.116),yaw:-0.764,pitch:0.234,radius:0.36)
            case "elbow":renderer.camera=Camera(center:site+V(0.216,1.147,0),yaw:1.84,pitch:0.14,radius:0.613)
            case "lining":renderer.camera=Camera(center:origin+V(0,-0.172,-0.074),yaw:2.8,pitch:0.611,radius:0.391)
            case "shoulder":renderer.camera=Camera(center:origin+V(-0.13,-0.25,0),yaw:-0.57,pitch:0.366,radius:0.341)
            case "shirtButton":renderer.camera=Camera(center:site+V(0.007,1.345,0.139)*standing,yaw:-0.223,pitch:0.106,radius:0.126)
            case "neck":renderer.camera=Camera(center:origin+V(0,-0.149,-0.049),yaw:-0.425,pitch:0.921,radius:0.264)
            case "wovenBand":renderer.camera=Camera(center:site+V(0.043,1.047,0.113),yaw:0.17,pitch:0.376,radius:0.317)
            case "sashKnot":renderer.camera=Camera(center:site+V(-0.175,0.984,0.071),yaw:-0.582,pitch:0.026,radius:0.216)
            case "lapel":renderer.camera=Camera(center:origin+V(-0.056,-0.23,0.031),yaw:-0.231,pitch:0.196,radius:0.237)
            case "back":renderer.camera=Camera(center:site+V(0.096,1.264,-0.104),yaw:2.8,pitch:0.142,radius:0.833)
            case "pocket":renderer.camera=Camera(center:site+V(-0.056,1.24,0.121),yaw:-0.512,pitch:0.026,radius:0.344)
            case "rush","tread":renderer.camera=Camera(center:site+V(0.079,0.051,0.077),yaw:0.036,pitch:1.141,radius:0.326)
            case "thong","laces":renderer.camera=Camera(center:site+V(0.086,0.049,0.139),yaw:0.384,pitch:0.667,radius:0.169)
            case "flank","heel":renderer.camera=Camera(center:site+V(0.08,0.058,0.05),yaw:1.67,pitch:0.119,radius:0.276)
            case "reverse":renderer.camera=Camera(center:site+V(0.074,0.082,0.01),yaw:2.97,pitch:0.274,radius:0.259)
            case "kidsBoot","tabi":renderer.camera=Camera(center:site+V(-0.014,0.041,0.048),yaw:-0.56,pitch:0.24,radius:0.317)
            case "footwear","sandal":renderer.camera=Camera(center:site+V(0.076,0.081,0.094),yaw:0.971,pitch:0.307,radius:0.452)
            case "outfit":renderer.camera=Camera(center:site+V(0,1.185,0),yaw:-0.46,pitch:0.093,radius:1.137)
            case "collarDetail":renderer.camera=Camera(center:origin+V(0,-0.19,0.006),yaw:0.17,pitch:0.495,radius:0.258)
            default:break
            }
        case "human","gaze","hat","front","hem":
            world.people=[Person(species:0,p:p,goal:p)]
            renderer.camera=Camera(center:site+up*1.54,yaw:0.29,pitch:0.03,radius:0.69)
            if name=="gaze" {renderer.camera=Camera(center:site+V(0,1.546,0.08),yaw:0.38,pitch:0.014,radius:0.219)}
            if name=="hat" {renderer.camera=Camera(center:site+up*1.7,yaw:0.34,pitch:0.56,radius:0.46)}
            if name=="front" {renderer.camera=Camera(center:site+up*1.437,yaw:-0.024,pitch:0.065,radius:1.08)}
            if name=="hem" {renderer.camera=Camera(center:site+up*0.93,yaw:0.93,pitch:0.39,radius:0.72)}
        case "fox","hare","foxFace","hareFace","foxProfile","foxFront","hareProfile","fish","heron","wade","strike","plume","sparrow":
            let s:Species=name.hasPrefix("fox") ? .fox:name.hasPrefix("hare") ? .hare:name=="fish" ? .fish:name=="sparrow" ? .sparrow:.heron
            let a:Critter=Study.value(World().ecology.animals.first{$0.species==s})
            let wade=name=="wade" || name=="strike"
            let pt=s == .fish ? P(stream(6),6):wade ? P(stream(5)-1.54,5):p
            world.ecology.animals=[Critter(id:a.id,species:s,female:true,p:pt,goal:pt,born: -s.maturity-800)]
            let c=site+up*(s == .fox ? 0.37:s == .hare ? 0.206:s == .heron ? 0.49:0.077)
            let r:Float=s == .fox ? 1.29:s == .hare ? 0.67:s == .heron ? 1.48:0.23
            renderer.camera=Camera(center:c,yaw:0.95,pitch:0.09,radius:r)
            if wade {
                world.ecology.animals[0].heading=1.57
                renderer.camera=Camera(center:V(pt.x+0.742,0.394,pt.y),yaw:0.54,pitch:0.095,radius:1.53)
                if name=="strike" {
                    world.ecology.animals[0].state="捕食"
                    world.ecology.animals[0].next=world.wildTime+33
                }
            }
            if name=="plume" {renderer.camera=Camera(center:site+V(0,0.553,-0.005),yaw:1.67,pitch:0.25,radius:0.539)}
            if name=="foxFace" {renderer.camera=Camera(center:site+V(0,0.432,0.34),yaw:0.48,pitch:0.025,radius:0.39)}
            if name=="foxProfile" {renderer.camera=Camera(center:site+V(0,0.438,0.292),yaw:1.541,pitch:0.023,radius:0.333)}
            if name=="foxFront" {renderer.camera=Camera(center:site+V(0,0.432,0.29),yaw:0.034,pitch:0.045,radius:0.395)}
            if name=="hareProfile" {renderer.camera=Camera(center:site+V(0,0.302,0.191),yaw:1.579,pitch:0.034,radius:0.303)}
            if name=="hareFace" {renderer.camera=Camera(center:site+V(0,0.298,0.206),yaw:0.77,pitch:0.10,radius:0.39)}
            if s == .fish {renderer.camera=Camera(center:V(pt.x,0,pt.y),yaw:1.1,pitch:0.67,radius:0.32)}
        case "byway":
            world=early()
            world.era=1
            for j in [1,2,3] {world.lots[j]=Lot(use:.home)}
            let paths=Footpaths(world,Study.value(Footpaths.Layout(world)))
            var site=pos(P(3.93,0))
            var best=Float.greatestFiniteMagnitude
            for j in -10...10 {
                for k in -18...19 where (k+j) & 1 == 0 {
                    let p=P(Float.pi*(Float(k)*0.5-0.25),Float(j)*Float.pi/1.1)
                    if abs(p.x)<3.54 || bank(p)<2.93 || !paths.removesPlant(p,-0.09){continue}
                    let d=length(p-P(5.5,0))
                    if d<best {site=pos(p);best=d}
                }
            }
            print("byway",site,best)
            renderer.camera=Camera(center:site,yaw:site.x>0 ? 1.116:-0.88,pitch:0.26,radius:1.62)
        case "clover","trefoil","meadow":
            let garden=Roadside(world,nil,Study.value(Roadside.Key(world,nil)),renderer.device)
            let flowers=Study.value(garden.batch.parts).items.filter{$0.shape == .clover}
            let goal=V(6,0,1.3)
            let b=Study.value(flowers.min{distance_squared($0.transform.anchor.xyz,goal)<distance_squared($1.transform.anchor.xyz,goal)}).transform
            let h=Trefoil.head
            let head=b.anchor.xyz+b.x.xyz*h.x+b.y.xyz*h.y+b.z.xyz*h.z
            print("florets",flowers.count,b.anchor,head)
            renderer.camera=Camera(center:head,yaw:1.75,pitch:0.15,radius:0.067)
            if name=="trefoil" {renderer.camera=Camera(center:b.anchor.xyz+up*0.066,yaw:0.87,pitch:0.68,radius:0.184)}
            if name=="meadow" {renderer.camera=Camera(center:b.anchor.xyz+up*0.097,yaw:1.66,pitch:0.261,radius:0.695)}
        case "wetDog","puddle","rimLow","wetPaws","wetRoad":
            let focus=P(1.75*Float.pi,0)
            let actor=Person(species:name=="wetPaws" ? 2:1,p:focus-P(0,0.42),goal:focus)
            if name=="wetPaws" || name=="wetDog" {world.people=[actor]}
            let center=pos(focus)
            renderer.camera=Camera(center:center,yaw:1.77,pitch:0.207,radius:0.92)
            if name=="rimLow" {renderer.camera=Camera(center:center+V(0.185,0,0.02),yaw:1.52,pitch:0.153,radius:0.302)}
            if name=="wetDog" {renderer.camera=Camera(center:center+up*0.109,yaw:0.718,pitch:0.19,radius:0.898)}
            if name=="wetPaws" {renderer.camera=Camera(center:center+up*0.087,yaw:0.53,pitch:0.187,radius:0.658)}
            if name=="wetRoad" {renderer.camera=Camera(center:center,yaw:1.281,pitch:0.61,radius:2.68)}
        case "grit":
            renderer.camera=Camera(center:pos(P(6.32,0.24)),yaw:1.437,pitch:0.232,radius:0.39)
        case "patina":
            renderer.camera=Camera(center:pos(P(6.32,0.24)),yaw:1.437,pitch:1.249,radius:0.75)
        case "ford":
            renderer.camera=Camera(center:pos(P(3.82,0.12)),yaw:1.559,pitch:0.329,radius:0.88)
        case "soil":
            renderer.camera=Camera(center:pos(P(-14.2,-6.46)),yaw:-1.39,pitch:0.37,radius:0.516)
        case "path":
            renderer.camera=Camera(center:pos(P(6.2,0.55)),yaw:1.39,pitch:0.35,radius:2.99)
        case "verge":
            renderer.camera=Camera(center:pos(P(9.6,-1.03)),yaw:1.45,pitch:0.43,radius:0.72)
        case "dam":
            renderer.camera=Camera(center:pos(P(30.45,5.56)),yaw:0.23,pitch:1.08,radius:6.1)
        case "river","bank","rain":
            renderer.camera=Camera(center:V(0,0.09,2.06),yaw:0.26,pitch:0.198,radius:4.43)
            if name=="bank" {renderer.camera=Camera(center:V(0,0.037,5),yaw:1.31,pitch:0.33,radius:2.1)}
            world.rain=name=="rain"
        case "maple":
            renderer.camera=Camera(center:V(-2.58,3.75,-4.26),yaw:1.28,pitch:0.07,radius:2.95)
        case "mapleDew","mapleAutumn","mapleBend":
            let cameras=renderer.closeLooks(world,.maple)
            let k=name=="mapleBend" ? 1:name=="mapleAutumn" ? 2:0
            renderer.camera=Study.value(cameras.dropFirst(k).first)
        case "fan","fork","mapleBud":
            let anchor=V(-1.3,3.72,-4.23)
            let list=Study.value(renderer.worldBatch.parts).items.filter{ item in
                if name=="fork" {return item.shape == .limb && length(item.transform.x.xyz)>0.018}
                return item.shape == .spray && item.transform.y.y>0.31 && item.transform.z.x>0.12
            }
            let branch=Study.value(list.min{
                distance_squared($0.transform.anchor.xyz,anchor)<distance_squared($1.transform.anchor.xyz,anchor)
            }).transform
            var center=branch.anchor.xyz+branch.z.xyz*0.55
            let wind=sin(center.x*1.25+center.z*0.61+world.seconds*2.1)
            center+=V(1,0.16,0.3)*(branch.y.w+branch.x.w*0.55)*wind
            renderer.camera=Camera(center:center,yaw:1.97,pitch:1.007,radius:name=="fan" ? 0.413:0.141)
            if name=="fork" {
                renderer.camera=Camera(center:branch.anchor.xyz,yaw:1.11,pitch:0.09,radius:0.654)
            }
        case "lobes":
            renderer.camera=Camera(center:V(-1.41,3.63,-4.32),yaw:1.28,pitch:0.07,radius:1.17)
        case "stem":
            renderer.camera=Camera(center:V(-1.34,4.56,-4.31),yaw:2.07,pitch:0.34,radius:0.77)
        case "sugi":
            renderer.camera=Camera(center:V(31.75,3.95,1.4),yaw:-1.47,pitch:0.23,radius:3.22)
        case "sprig":
            renderer.camera=Camera(center:V(30.95,3.48,1.51),yaw:-1.38,pitch:0.25,radius:1.04)
        case "bark":
            renderer.camera=Camera(center:pos(P(-3.3,-4.5))+V(0.13,0.61,0),yaw:0.81,pitch:0.31,radius:1.44)
        case "grass":
            renderer.camera=Camera(center:pos(P(-3.07,-2.3))+up*0.19,yaw:1.54,pitch:0.12,radius:0.91)
        case "needles":
            renderer.camera=Camera(center:V(30.77,3.291,1.291),yaw:-1.12,pitch:0.14,radius:0.43)
        case "field":
            renderer.camera=Camera(center:V(7.62,0.937,1.477),yaw:1.007,pitch:0.284,radius:1.448)
        case "brook":
            renderer.camera=Camera(center:pos(P(2.77,13.2))+up*0.189,yaw:-1.63,pitch:0.31,radius:1.24)
        case "cedar":
            renderer.camera=Camera(center:V(32.4,3.6,0.38),yaw:-1.47,pitch:0.2,radius:4.2)
        case "vine":
            renderer.camera=Camera(center:V(stream(-2.86)-1.82,0.39,-2.86),yaw:1.61,pitch:0.21,radius:0.79)
        case "wall":
            renderer.camera=Camera(center:V(stream(-5.2)+2.108,0.51,-5.2),yaw:-0.94,pitch:0.19,radius:2.04)
        case "pot":
            renderer.camera=Camera(center:V(5.64,1.26,-1.981),yaw:0.322,pitch:0.265,radius:1.13)
        case "petal":
            renderer.camera=Camera(center:V(5.44,1.482,-1.944),yaw:-0.119,pitch:0.418,radius:0.366)
        case "lantern":
            renderer.camera=Camera(center:V(4.82,1.603,-2.18),yaw:-0.59,pitch:0.166,radius:1.4)
        case "span":
            renderer.camera=Camera(center:V(0,0.83,1.21),yaw:0.871,pitch:0.19,radius:3.02)
        case "planks":
            renderer.camera=Camera(center:V(1.327,0.64,0.819),yaw:-1.764,pitch:0.438,radius:1.18)
        case "baluster":
            renderer.camera=Camera(center:V(1.055,1.49,1.18),yaw:1.027,pitch:0.26,radius:0.66)
        case "house":
            renderer.camera=Camera(center:V(8,2.55,-5),yaw:-0.71,pitch:0.31,radius:11.8)
        case "crestTile","noseTile","tileSeam","tileGroup","thatchFace","thatchSeam","thatchFar":
            let woven=name.hasPrefix("thatch")
            let pieces=Mesh(instanced:true)
            if woven {
                world=early()
                pieces.build(0,world)
            } else {pieces.plot(0,Lot(use:.home))}
            let edge=pieces.parts.filter{$0.shape==(woven ? Piece.reedEaves:.eaveTile) && $0.transform.z.z<0}
            let index=max(0,edge.count/2-4)
            let a=Study.value(edge.indices.contains(index) ? edge[index].transform:nil)
            let target=woven ? V(0,-0.026,-0.123):V(0.223,0.057,-0.022)
            let head=a.anchor.xyz+a.x.xyz*target.x+a.y.xyz*target.y+a.z.xyz*target.z
            let near=atan2(-a.z.x,-a.z.z)
            let down=asin(-normalize(a.z.xyz).y)
            switch name {
            case "crestTile":renderer.camera=Camera(center:head,yaw:near-0.12,pitch:down+0.02,radius:0.241)
            case "noseTile":renderer.camera=Camera(center:head+up*0.02,yaw:near+0.47,pitch:0.12,radius:0.578)
            case "tileSeam":renderer.camera=Camera(center:head+a.z.xyz*0.56,yaw:near-0.72,pitch:0.72,radius:0.637)
            case "tileGroup":renderer.camera=Camera(center:head+a.z.xyz*0.5,yaw:near+1.01,pitch:0.49,radius:1.493)
            case "thatchFace":renderer.camera=Camera(center:head,yaw:near+0.16,pitch:down+0.11,radius:0.295)
            case "thatchSeam":renderer.camera=Camera(center:head+up*0.193,yaw:near-0.535,pitch:0.42,radius:0.722)
            default:renderer.camera=Camera(center:head,yaw:near+1.03,pitch:0.047,radius:1.325)
            }
        case "tile":
            renderer.camera=Camera(center:V(6.27,4.15,-2.8),yaw:-0.68,pitch:0.41,radius:3.04)
        case "door":
            renderer.camera=Camera(center:V(6.25,2.61,-2.31),yaw:0.52,pitch:0.05,radius:2.61)
        case "lamp":
            renderer.camera=Camera(center:V(5.412,2.784,-1.921),yaw:0.33,pitch:0.041,radius:0.79)
        case "logs":
            renderer.camera=Camera(center:V(9.997,1.323,-1.973),yaw:-0.41,pitch:0.18,radius:1.21)
        case "cabin","reeds":
            world=early()
            let q=world.site(0)
            renderer.camera=Camera(center:pos(q)+up*2.3,yaw:-0.46,pitch:0.29,radius:9.65)
            if name=="reeds" {renderer.camera=Camera(center:pos(q)+V(-1.5,3.06,2.429),yaw:-0.68,pitch:0.19,radius:2.01)}
        case "stoneNE","stoneSE","stoneNW","stoneSW":
            renderer.camera=Shimizu.view(name.hasSuffix("W") ? -1:1,name.contains("N") ? -1:1)
        case "dace","goldline","silt","veil","operculum","shoal","fins","caudal","fry","sidelight","ventral","peering","below","topwave","pools","skimming":
            let a:Critter=Study.value(World().ecology.animals.first{$0.species == .fish})
            let site=P(stream(6),6)
            var fish=Critter(id:a.id,species:.fish,female:true,p:site,goal:site,born: -Species.fish.maturity-800)
            fish.pace=0.61
            world.ecology.animals=[fish]
            let p=V(site.x,-0.038,site.y)
            switch name {
            case "dace":renderer.camera=Camera(center:p,yaw:1.41,pitch:0.039,radius:0.181)
            case "goldline":renderer.camera=Camera(center:p+V(0,0.002,0.019),yaw:1.938,pitch:0.104,radius:0.095)
            case "silt":renderer.camera=Camera(center:p,yaw:0.567,pitch:-0.156,radius:0.243)
            case "veil":renderer.camera=Camera(center:p,yaw:1.072,pitch:-0.259,radius:0.209)
            case "operculum":renderer.camera=Camera(center:p+V(0,0,0.061),yaw:0.978,pitch:0.086,radius:0.068)
            case "fins":renderer.camera=Camera(center:p+V(0,-0.007,0.027),yaw:2.046,pitch:-0.017,radius:0.091)
            case "caudal":renderer.camera=Camera(center:p+V(0,0,-0.061),yaw:-1.35,pitch:0.094,radius:0.088)
            case "ventral":renderer.camera=Camera(center:p,yaw:1.663,pitch:-0.771,radius:0.169)
            case "peering":renderer.camera=Camera(center:p,yaw:0.906,pitch:0.478,radius:0.179)
            case "below":renderer.camera=Camera(center:p,yaw:-0.307,pitch:-0.006,radius:0.131)
            case "topwave":renderer.camera=Camera(center:p,yaw:0.98,pitch:1.227,radius:0.286)
            case "skimming":renderer.camera=Camera(center:p,yaw:1.31,pitch:0.112,radius:0.398)
            default:
                if name=="fry" {world.ecology.animals[0].born=world.wildTime-300}
                for (j,offset) in [P(-0.19,0.066),P(-0.59,0.461),P(-0.34,-0.15),P(0.17,-0.331),P(-0.83,-0.52)].enumerated() {
                    var secondary=fish
                    secondary.p+=offset
                    secondary.goal=secondary.p
                    secondary.id+=j+1
                    secondary.heading=0.52-0.186*Float(j)
                    if j==1 || j==4 {secondary.born=world.wildTime-1905}
                    world.ecology.animals.append(secondary)
                }
                let views=["shoal":V(0.933,-0.055,0.498),"sidelight":V(2.244,-0.122,0.682),
                           "fry":V(1.29,0.081,0.108),"pools":V(0.983,0.642,1.125)]
                let v=Study.value(views[name])
                renderer.camera=Camera(center:p,yaw:v.x,pitch:v.y,radius:v.z)
            }
        case "spring","bowl","inlay","kakehi","trickle","bambooKnot","mossEdge","washHigh","rill","slosh","lanternwell","rinse","poolLip","nozzle":
            let south=name != "lanternwell" && name != "rinse"
            let o=V(3.21,0.59,south ? 1.91:-1.91)
            switch name {
            case "bowl":renderer.camera=Camera(center:o+up*0.326,yaw:2.27,pitch:0.59,radius:0.79)
            case "inlay":renderer.camera=Camera(center:o+V(0.214,0.258,-0.285),yaw:2.275,pitch:0.175,radius:0.286)
            case "kakehi":renderer.camera=Camera(center:o+V(-0.139,0.718,-0.013),yaw:2.398,pitch:0.296,radius:0.355)
            case "trickle":renderer.camera=Camera(center:o+V(0,0.542,0),yaw:2.916,pitch:0.103,radius:0.325)
            case "bambooKnot":renderer.camera=Camera(center:o+V(-0.262,0.738,0),yaw:-2.428,pitch:0.208,radius:0.267)
            case "mossEdge":renderer.camera=Camera(center:o+V(0.302,0.146,-0.179),yaw:1.956,pitch:0.096,radius:0.239)
            case "washHigh":renderer.camera=Camera(center:o+up*0.392,yaw:2.656,pitch:1.282,radius:1.104)
            case "rill":renderer.camera=Camera(center:o+V(0.094,0.376,0.015),yaw:1.183,pitch:0.094,radius:0.543)
            case "slosh":renderer.camera=Camera(center:o+V(0.022,0.365,-0.006),yaw:1.993,pitch:0.324,radius:0.317)
            case "lanternwell":renderer.camera=Camera(center:o+up*0.382,yaw:0.712,pitch:0.217,radius:2.154)
            case "rinse":renderer.camera=Camera(center:o+up*0.441,yaw:-0.883,pitch:0.136,radius:1.329)
            case "poolLip":renderer.camera=Camera(center:o+V(0.244,0.334,0.03),yaw:1.422,pitch:0.363,radius:0.364)
            case "nozzle":renderer.camera=Camera(center:o+V(0,0.637,0),yaw:2.347,pitch:-0.115,radius:0.198)
            default:renderer.camera=Camera(center:o+up*0.39,yaw:2.361,pitch:0.344,radius:1.273)
            }
        case "motor","tailgate","mirrorAuto","sideGlass","tire","brake","hub","rimCam","motorDoor","motorSeat","wipers","motorLamp","bonnet","truck","bed","flatDeck","shuttle","passing","roadCurve","northEdge","eastEnd","seal","poleSide","curbView","lampHead","socket","grating","gutter","road","wetTurn":
            world.era=4
            world.lots[0].use = .tower
            world.lots[1].use = .flat
            let j=Self.laneFor(name)
            let car=Car(j,world.seconds)
            let yaw=car.yaw
            let origin=V(car.p.x,0.597,car.p.y)
            let forward=dir(yaw),right=cross(up,forward)
            func carView(_ x:Float,_ y:Float,_ z:Float,_ a:Float,_ h:Float,_ r:Float)->Camera {
                let center=origin+right*x+up*y+forward*z
                return Camera(center:center,yaw:yaw+a,pitch:h,radius:r)
            }
            switch name {
            case "motor":renderer.camera=carView(0,0.734,0.146,-0.679,0.189,3.28)
            case "tailgate":renderer.camera=carView(0,0.768,-0.19,2.51,0.163,2.891)
            case "mirrorAuto":renderer.camera=carView(0.804,1.022,0.638,2.148,0.11,0.528)
            case "sideGlass":renderer.camera=carView(-0.593,1.121,0.128,-1.77,0.145,1.498)
            case "tire":renderer.camera=carView(0.686,0.308,1.096,1.216,0.175,0.804)
            case "brake":renderer.camera=carView(0.504,0.672,-1.474,2.616,0.24,0.629)
            case "hub":renderer.camera=carView(-0.734,0.281,1.096,-1.444,-0.054,0.399)
            case "rimCam":renderer.camera=carView(-0.711,0.155,-1.14,-1.091,0.307,0.328)
            case "motorDoor":renderer.camera=carView(0.73,0.825,0.043,1.976,0.306,0.523)
            case "motorSeat":renderer.camera=carView(0.252,1.203,0.438,0.512,-0.002,1.607)
            case "wipers":renderer.camera=carView(-0.174,0.913,0.958,-0.482,0.471,0.756)
            case "motorLamp":renderer.camera=carView(-0.492,0.615,1.537,-0.474,0.157,0.539)
            case "bonnet":renderer.camera=carView(-0.051,0.573,1.67,0.318,0.146,1.265)
            case "truck":renderer.camera=carView(0,0.751,0,0.824,0.211,3.44)
            case "bed":renderer.camera=carView(0,0.793,-0.267,2.338,0.328,2.927)
            case "flatDeck":renderer.camera=carView(-0.256,0.879,-0.73,-1.918,0.57,1.487)
            case "shuttle":renderer.camera=carView(0,0.781,0.106,0.958,0.149,3.538)
            case "passing":renderer.camera=Camera(center:V(14,1.23,-0.25),yaw:-1.001,pitch:0.159,radius:3.74)
            case "roadCurve":renderer.camera=Camera(center:V(16,1.89,0),yaw:1.451,pitch:0.384,radius:6.39)
            case "northEdge":renderer.camera=Camera(center:V(-16.583,0.594,-31.46),yaw:-1.12,pitch:0.154,radius:1.517)
            case "eastEnd":renderer.camera=Camera(center:V(22,0.613,31.41),yaw:1.3,pitch:0.319,radius:2.993)
            case "seal":renderer.camera=Camera(center:V(18.5,0.603,0),yaw:0.219,pitch:0.882,radius:0.742)
            case "poleSide":renderer.camera=Camera(center:V(22,2.271,-1.94),yaw:0.79,pitch:0.11,radius:4.93)
            case "curbView":renderer.camera=Camera(center:V(20,0.856,0.24),yaw:1.775,pitch:0.047,radius:4.61)
            case "lampHead":renderer.camera=Camera(center:V(13,4.24,1.164),yaw:-2.303,pitch:-0.323,radius:1.307)
            case "socket":renderer.camera=Camera(center:V(13,0.759,1.937),yaw:-2.392,pitch:0.24,radius:0.501)
            case "gutter":renderer.camera=Camera(center:V(16.58,0.648,1.457),yaw:-2.114,pitch:0.255,radius:1.023)
            case "grating":renderer.camera=Camera(center:V(9.48,0.611,1.461),yaw:2.907,pitch:0.743,radius:0.674)
            case "wetTurn":renderer.camera=Camera(center:V(24.5,0.981,-0.425),yaw:-1.07,pitch:0.038,radius:4.196)
            default:renderer.camera=Camera(center:V(15.723,0.626,-0.88),yaw:-1.084,pitch:0.372,radius:0.894)
            }
        case "reading","lampShade","kitchen","curtain","dining","loft","rear","doors","entry","court","corner","second","fourth","laundrette","brick","atrium":
            world.era=4
            world.lots[0].use = .tower
            world.lots[1].use = .flat
            let south=V(8,0.56+2*2.85,-2.29)
            func lens(_ x:Float,_ y:Float,_ z:Float,_ angle:Float,_ pitch:Float,_ reach:Float)->Camera {
                Camera(center:south+V(x,y,z),yaw:angle,pitch:pitch,radius:reach)
            }
            switch name {
            case "reading":renderer.camera=lens(-1.21,1.42,-0.15,0.26,0.051,0.89)
            case "lampShade":renderer.camera=lens(-2.42,1.61,-0.16,-0.379,-0.09,0.714)
            case "kitchen":renderer.camera=lens(1.21,1.42,-0.17,0.127,0.18,0.819)
            case "curtain":renderer.camera=lens(-0.3,1.55,-0.12,-0.284,0.26,0.73)
            case "dining":renderer.camera=lens(0,1.422,-0.23,-0.11,0.018,1.83)
            case "loft":renderer.camera=lens(1.272,4.13,-0.21,-0.304,0.004,1.95)
            case "rear":renderer.camera=lens(-0.15,1.33,-5.31,-3.47,0.116,4.95)
            case "doors":renderer.camera=lens(0,-4.339,-0.136,0.327,0.097,1.848)
            case "entry":renderer.camera=lens(0,-4.287,-0.051,-0.04,0.052,4.18)
            case "court":renderer.camera=lens(0,1.63,0.38,0.442,0.082,6.43)
            case "corner":renderer.camera=lens(2,5.2,-0.93,1.015,0.356,7.163)
            case "second":renderer.camera=lens(0,-1.25,0.3,-0.48,0.131,4.21)
            case "fourth":renderer.camera=lens(-2.46,4.223,0.46,0.033,0.209,3.34)
            case "laundrette":renderer.camera=lens(-14.84,1.29,0.462,0.52,0.048,1.88)
            case "brick":renderer.camera=lens(-16,0.093,0.013,-0.32,0.15,0.67)
            default:renderer.camera=lens(0,0.67,0.341,0.017,-0.096,12.11)
            }
        case "urban","tower","stair","terrace","rooftop":
            world.era=4
            world.lots[0].use = .tower
            world.lots[1].use = .flat
            if name=="tower" {renderer.camera=Camera(center:V(6.48,8,-2.3),yaw:-0.79,pitch:0.14,radius:6.52)}
            else if name=="stair" {renderer.camera=Camera(center:V(8.1,1.79,-2.1),yaw:0.21,pitch:0.14,radius:4.04)}
            else if name=="terrace" {renderer.camera=Camera(center:V(6.92,7.749,-2.17),yaw:-0.816,pitch:0.117,radius:2.129)}
            else if name=="rooftop" {
                var rng=RNG(seed:112)
                let h=Float(Mesh().storeys(.tower,0,&rng))*2.85+0.56
                renderer.camera=Camera(center:V(7.45,h+1.16,-5),yaw:-0.594,pitch:0.563,radius:8.33)
            }
            else {renderer.camera=Camera(center:V(4,6,-4),yaw:-0.48,pitch:0.41,radius:34)}
        default:Study.fail("unknown scene")
        }
        return world
    }
    static func validate(_ m:Mesh) {
        Study.require(m.i.count%3==0 && m.i.allSatisfy{Int($0)<m.v.count})
        for (j,v) in m.v.enumerated() {
            if !(dot(v.p,v.p).isFinite && dot(v.n,v.n).isFinite && dot(v.c,v.c).isFinite) {
                Study.fail("non-finite vertex \(j) \(v)")
            }
        }
        for p in m.parts {
            let t=p.transform
            Study.require(dot(t.anchor,t.anchor).isFinite && dot(t.tint,t.tint).isFinite)
            for a in [t.x,t.y,t.z] {Study.require(length_squared(a.xyz)>1e-10 && dot(a,a).isFinite)}
            Study.require(p.radius>0 && p.size>0 && (p.radius+p.size).isFinite)
        }
    }
    static func vistaFit() throws {
        // 1. Validate render-only outer coastal apron geometry without disturbing Shelf.tile / heights.
        for region in [Region.japan(false),Region.japan(true)] {
            let site=BayRelief(region)
            let surface=Shelf(site)
            let baseMesh=Mesh(instanced:true)
            surface.tile(baseMesh,81)
            let fullMesh=Mesh(instanced:true)
            surface.tile(fullMesh,81)
            surface.outerShore(fullMesh,81)
            validate(fullMesh)
            let apronVerts=fullMesh.v.dropFirst(baseMesh.v.count)
            Study.require(!apronVerts.isEmpty,"outerShore produced no apron geometry")
            Study.require(apronVerts.allSatisfy{$0.n.w==297},"outerShore vertices must use material 297")
            let apronParts=fullMesh.parts.dropFirst(baseMesh.parts.count)
            Study.require(apronParts.allSatisfy{[Piece.shorePine,.oakCopse,.reef].contains($0.shape)})
            Study.require(apronParts.allSatisfy{
                let p=$0.transform.anchor.xyz
                return abs(p.x)>36.01 || p.z < -84.01 || p.z > -47.99
            },"apron instances must sit strictly outside interior shelf box")
            print("vista-apron",region.name ?? "bay","verts",apronVerts.count,"parts",apronParts.count)
        }
        // 2. Render key vista, weather, tabletop and regression scenes on offscreen Metal.
        let device=Study.value(MTLCreateSystemDefaultDevice(),"Metal required")
        let renderer=try Renderer(device)
        let w=960,h=540
        let desc=MTLTextureDescriptor.texture2DDescriptor(pixelFormat:.bgra8Unorm,width:w,height:h,mipmapped:false)
        desc.usage=[.renderTarget,.shaderRead];desc.storageMode = .shared
        let out=Study.value(device.makeTexture(descriptor:desc))
        func renderFrame(_ key:String,hour:Float?=nil,cloud:Double?=nil,wet:Bool=false,afterRain:Bool=false,dark:Bool=false)->[UInt8] {
            var world=setup(key,renderer)
            if dark {renderer.studySunHour=20.5}
            if let hour {renderer.studySunHour=hour}
            if wet {
                world.rain=true
                var a=world.atmosphere ?? Atmosphere()
                a.cloud=max(a.cloud,5.1);a.wind=max(a.wind,0.82)
                world.atmosphere=a
                world.reservoir.wetTop=max(world.reservoir.wetTop,0.96)
            }
            if afterRain {
                world.rain=false
                var a=world.atmosphere ?? Atmosphere()
                a.cloud=1.9;a.evaporation=0.14;a.wind=0.58
                world.atmosphere=a
                world.reservoir.wetTop=0.95
                world.reservoir.fast=0.18
            }
            if let cloud {
                var a=world.atmosphere ?? Atmosphere()
                a.cloud=cloud
                world.atmosphere=a
            }
            let cmd=Study.value(renderer.draw(world,out))
            cmd.commit();cmd.waitUntilCompleted()
            Study.require(cmd.status == .completed,"metal draw failed for \(key)")
            var px=[UInt8](repeating:0,count:w*h*4)
            out.getBytes(&px,bytesPerRow:w*4,from:MTLRegionMake2D(0,0,w,h),mipmapLevel:0)
            return px
        }
        func boxStats(_ px:[UInt8],_ x0:Int,_ y0:Int,_ x1:Int,_ y1:Int)->(r:Double,g:Double,b:Double,lum:Double) {
            var sr=0.0,sg=0.0,sb=0.0,n=0.0
            for y in y0..<y1 {
                for x in x0..<x1 {
                    let o=(y*w+x)*4
                    sb+=Double(px[o]);sg+=Double(px[o+1]);sr+=Double(px[o+2]);n+=1
                }
            }
            let r=sr/n,g=sg/n,b=sb/n
            return (r,g,b,0.2126*r+0.7152*g+0.0722*b)
        }
        func maxRowStep(_ px:[UInt8],_ x0:Int,_ x1:Int,_ y0:Int,_ y1:Int,_ dy:Int)->Double {
            var best=0.0
            for y in y0..<y1 {
                var diffs=[Double]()
                diffs.reserveCapacity(x1-x0)
                for x in x0..<x1 {
                    let a=(y*w+x)*4,b=((y+dy)*w+x)*4
                    let d=(abs(Double(px[a])-Double(px[b]))+abs(Double(px[a+1])-Double(px[b+1]))+abs(Double(px[a+2])-Double(px[b+2])))/3.0
                    diffs.append(d)
                }
                diffs.sort()
                best=max(best,diffs[diffs.count/2])
            }
            return best
        }
        // High-vantage bay horizon & z=-84 sea-boundary RMS continuity (clear & rain).
        func seamLineRMS(_ px:[UInt8],_ x0:Int,_ x1:Int,_ dy:Int)->Double {
            // Projected z=-84 boundary on island/islandNorth: y_4k = 614 + 0.070 * x_4k (scaled to w×h).
            let sx=Double(w)/3840.0,sy=Double(h)/2160.0
            let band=max(3,Int(round(12.0*sy)))
            var colMax=[Double]()
            for x in x0...x1 {
                let x4k=Double(x)/sx
                let yc=Int(round((614.0+0.070*x4k)*sy))
                var best=0.0
                for y in max(dy,yc-band)...min(h-1-dy,yc+band) {
                    let a=((y-dy)*w+x)*4,b=((y+dy)*w+x)*4
                    let db=Double(px[a])-Double(px[b])
                    let dg=Double(px[a+1])-Double(px[b+1])
                    let dr=Double(px[a+2])-Double(px[b+2])
                    let rms=sqrt((dr*dr+dg*dg+db*db)/3.0)
                    if rms>best {best=rms}
                }
                colMax.append(best)
            }
            colMax.sort()
            return colMax[colMax.count/2]
        }
        for (bay,x0_4k,x1_4k) in [("island",1800,2260),("islandNorth",1300,2400)] {
            let x0=Int(round(Double(x0_4k)*Double(w)/3840.0))
            let x1=Int(round(Double(x1_4k)*Double(w)/3840.0))
            let px=renderFrame(bay)
            let top=boxStats(px,w/4,h/20,3*w/4,h/6)
            let step=maxRowStep(px,w/3,2*w/3,h/8,h/2,4)
            let seam=seamLineRMS(px,x0,x1,2)
            let rainPx=renderFrame(bay,wet:true)
            let rainSeam=seamLineRMS(rainPx,x0,x1,2)
            print("vista-bay",bay,"topLum",String(format:"%.1f",top.lum),
                  "maxMedStep",String(format:"%.1f",step),
                  "seamRMS",String(format:"%.2f",seam),
                  "rainSeamRMS",String(format:"%.2f",rainSeam))
            Study.require(top.lum>160,"\(bay) top sky/horizon should not be dark studio gray")
            Study.require(step<16,"\(bay) sea-to-horizon seam jump too sharp: \(step)")
            Study.require(seam<10.5,"\(bay) clear sea z=-84 boundary line RMS too high: \(seam)")
            Study.require(rainSeam<10.5,"\(bay) rain sea z=-84 boundary line RMS too high: \(rainSeam)")
        }
        // North harbor shallow channel continuity.
        do {
            let px=renderFrame("northHarbor")
            let step=maxRowStep(px,w/4,3*w/4,h/2,3*h/4,4)
            print("vista-harbor northHarbor maxMedStep",String(format:"%.1f",step))
            Study.require(step<12,"northHarbor channel seam jump too sharp: \(step)")
        }
        // Urban inland depth (no blank white void or dark flat studio backdrop behind tall buildings).
        do {
            let px=renderFrame("urban")
            let leftBand=boxStats(px,w/20,h/5,w/4,2*h/5)
            let rightBand=boxStats(px,3*w/4,h/5,19*w/20,2*h/5)
            let midG=(leftBand.g+rightBand.g)*0.5,midR=(leftBand.r+rightBand.r)*0.5,midLum=(leftBand.lum+rightBand.lum)*0.5
            print("vista-urban midLum",String(format:"%.1f",midLum),"gMinusR",String(format:"%.1f",midG-midR))
            Study.require(midLum>85 && midLum<220,"urban mid-background should have wooded valley/ridge depth, not blank white or dark gray")
            Study.require(midG>midR+3.0,"urban distant foothills should carry natural foliage tone")
        }
        // Tabletop diorama overview preservation.
        do {
            let px=renderFrame("bayside")
            let studio=boxStats(px,w/10,h/20,9*w/10,h/6)
            print("vista-diorama bayside studioRGB",String(format:"%.1f/%.1f/%.1f",studio.r,studio.g,studio.b))
            Study.require(studio.lum>85 && studio.lum<155 && abs(studio.r-studio.b)<14,"bayside must preserve tabletop studio backdrop")
        }
        // Weather & time-of-day consistency on vistaBasin.
        let clearPx=renderFrame("vistaBasin",hour:14.5,cloud:0.5)
        let obliquePx=renderFrame("vistaBasin",hour:17.55,cloud:0.6)
        let cloudyPx=renderFrame("vistaBasin",hour:14.5,cloud:4.6)
        let rainPx=renderFrame("vistaBasin",hour:14.5,cloud:4.6,wet:true)
        let afterPx=renderFrame("vistaBasin",hour:16.5,afterRain:true)
        let duskPx=renderFrame("vistaBasin",hour:18.85,cloud:0.6)
        let clearSky=boxStats(clearPx,w/4,h/24,3*w/4,h/5)
        let obliqueSky=boxStats(obliquePx,w/4,h/24,3*w/4,h/5)
        let cloudySky=boxStats(cloudyPx,w/4,h/24,3*w/4,h/5)
        let rainSky=boxStats(rainPx,w/4,h/24,3*w/4,h/5)
        let afterSky=boxStats(afterPx,w/4,h/24,3*w/4,h/5)
        let clearAll=boxStats(clearPx,0,0,w,h)
        let cloudyAll=boxStats(cloudyPx,0,0,w,h)
        let rainAll=boxStats(rainPx,0,0,w,h)
        let duskAll=boxStats(duskPx,0,0,w,h)
        print("vista-weather clearSky",String(format:"%.1f(B-R:%.1f)",clearSky.lum,clearSky.b-clearSky.r),
              "obliqueR-B",String(format:"%.1f",obliqueSky.r-obliqueSky.b),
              "cloudySky",String(format:"%.1f(B-R:%.1f)",cloudySky.lum,cloudySky.b-cloudySky.r),
              "clearAll",String(format:"%.1f",clearAll.lum),"cloudyAll",String(format:"%.1f",cloudyAll.lum),
              "rainAll",String(format:"%.1f",rainAll.lum),"afterSky",String(format:"%.1f",afterSky.lum),
              "duskAll",String(format:"%.1f",duskAll.lum))
        Study.require(clearSky.b>clearSky.r+8.0,"clear sky should be distinctly blue")
        Study.require((obliqueSky.r-obliqueSky.b)>(clearSky.r-clearSky.b)+10.0,"oblique sun should warm the horizon relative to midday")
        Study.require((clearSky.b-clearSky.r)>(cloudySky.b-cloudySky.r)+6.0,"heavy overcast should desaturate sky relative to clear")
        Study.require(cloudyAll.lum<clearAll.lum-8.0,"heavy overcast should reduce basin sunlit brightness relative to clear")
        Study.require(rainAll.lum<clearAll.lum*0.92,"rain should visibly dim the basin relative to clear")
        Study.require(afterSky.lum>rainSky.lum+8.0,"after-rain should brighten above active rain")
        Study.require(duskAll.lum<clearAll.lum*0.65 && duskAll.lum>12.0,"dusk should darken smoothly without crushing to black")
        // Physical boundary continuity guards (1920×1080 so 1..3 px matches 2..6 px at 4K):
        // (1) Oblique sun wide-shadow frustum far-plane & side boundary across foothill canopy & meadow.
        // (2) Dusk volcanic-world moonlight continuity across the ±38 m village perimeter.
        do {
            let bw=1920,bh=1080
            let bDesc=MTLTextureDescriptor.texture2DDescriptor(pixelFormat:.bgra8Unorm,width:bw,height:bh,mipmapped:false)
            bDesc.usage=[.renderTarget,.shaderRead];bDesc.storageMode = .shared
            let bOut=Study.value(device.makeTexture(descriptor:bDesc))
            func renderBoundary(_ hour:Float,_ cloud:Double)->[UInt8] {
                var world=setup("vistaBasin",renderer)
                renderer.studySunHour=hour
                var a=world.atmosphere ?? Atmosphere()
                a.cloud=cloud
                world.atmosphere=a
                let cmd=Study.value(renderer.draw(world,bOut))
                cmd.commit();cmd.waitUntilCompleted()
                Study.require(cmd.status == .completed,"boundary check draw failed")
                var px=[UInt8](repeating:0,count:bw*bh*4)
                bOut.getBytes(&px,bytesPerRow:bw*4,from:MTLRegionMake2D(0,0,bw,bh),mipmapLevel:0)
                return px
            }
            let obCheck=renderBoundary(17.55,1.1)
            let duCheck=renderBoundary(18.85,1.3)
            func lineStep(_ img:[UInt8],_ y0_4k:Int,_ y1_4k:Int,_ xAt4k:(Double)->Double,_ outerRight:Bool)->Double {
                let sx=Double(bw)/3840.0,sy=Double(bh)/2160.0
                let y0=max(0,Int(round(Double(y0_4k)*sy))),y1=min(bh-1,Int(round(Double(y1_4k)*sy)))
                var deltas=[Double]()
                for y in y0...y1 {
                    let y4k=Double(y)/sy
                    let xc=Int(round(xAt4k(y4k)*sx))
                    guard xc>=4 && xc<bw-4 else {continue}
                    func avg(_ lo:Int,_ hi:Int)->Double {
                        var s=0.0,c=0.0
                        for x in lo...hi {
                            let o=(y*bw+x)*4
                            s+=0.2126*Double(img[o+2])+0.7152*Double(img[o+1])+0.0722*Double(img[o]);c+=1
                        }
                        return s/max(1,c)
                    }
                    let left=avg(xc-3,xc-1),right=avg(xc+1,xc+3)
                    deltas.append(outerRight ? (right-left):(left-right))
                }
                deltas.sort()
                return deltas.isEmpty ? 0:deltas[deltas.count/2]
            }
            let obCanopy=lineStep(obCheck,910,959,{2559.0-0.018*($0-900.0)},true)
            let obMeadow=lineStep(obCheck,1000,1051,{2559.0-0.018*($0-900.0)},true)
            let duBorder=lineStep(duCheck,1430,2109,{1210.8-0.395*($0-1407.0)},false)
            print("vista-boundary obliqueCanopyStep",String(format:"%.2f",obCanopy),
                  "obliqueMeadowStep",String(format:"%.2f",obMeadow),
                  "duskBorderStep",String(format:"%.2f",duBorder))
            Study.require(abs(obCanopy)<8.0 && abs(obMeadow)<6.0,"oblique shadow frustum boundary step too sharp: canopy=\(obCanopy) meadow=\(obMeadow)")
            Study.require(abs(duBorder)<4.5,"dusk ±38m village perimeter lighting step too sharp: \(duBorder)")
        }
        // Regression sanity: face, underwater, night bay.
        for check in [("human",false),("below",false),("island",true)] {
            let px=renderFrame(check.0,dark:check.1)
            let s=boxStats(px,w/8,h/8,7*w/8,7*h/8)
            print("vista-guard",check.0,check.1 ? "night":"day","lum",String(format:"%.1f",s.lum))
            if check.1 {
                Study.require(s.lum>10 && s.lum<105,"night \(check.0) luminance out of range: \(s.lum)")
            } else {
                Study.require(s.lum>25 && s.lum<235,"\(check.0) luminance out of range: \(s.lum)")
                if check.0=="below" {
                    func nearBlackRatio(_ img:[UInt8],_ y0:Int,_ y1:Int)->Double {
                        var black=0,total=0
                        for y in y0..<y1 {
                            for x in 0..<w {
                                let o=(y*w+x)*4
                                if max(img[o],max(img[o+1],img[o+2]))<=2 {black+=1}
                                total+=1
                            }
                        }
                        return Double(black)/Double(max(1,total))
                    }
                    let topSurf=boxStats(px,w/8,h/12,7*w/8,h/3)
                    let blackTop=nearBlackRatio(px,0,h/2)
                    print("vista-guard below-surface lum",String(format:"%.1f",topSurf.lum),
                          "topBlack%",String(format:"%.3f",blackTop*100))
                    Study.require(topSurf.lum>35,"underwater total-internal-reflection surface must not be black/NaN: \(topSurf.lum)")
                    Study.require(blackTop<0.005,"underwater upper-half near-black ratio too high: \(blackTop)")
                    // Second slightly tilted underwater vantage covering both TIR and Snell's window.
                    let altWorld=setup("below",renderer)
                    renderer.camera.pitch -= 0.14
                    renderer.camera.yaw += 0.28
                    let altCmd=Study.value(renderer.draw(altWorld,out))
                    altCmd.commit();altCmd.waitUntilCompleted()
                    Study.require(altCmd.status == .completed)
                    var altPx=[UInt8](repeating:0,count:w*h*4)
                    out.getBytes(&altPx,bytesPerRow:w*4,from:MTLRegionMake2D(0,0,w,h),mipmapLevel:0)
                    let altTop=boxStats(altPx,w/8,h/12,7*w/8,h/3)
                    let altBlack=nearBlackRatio(altPx,0,h/2)
                    print("vista-guard below-alt lum",String(format:"%.1f",altTop.lum),
                          "topBlack%",String(format:"%.3f",altBlack*100))
                    Study.require(altTop.lum>35 && altBlack<0.005,"tilted underwater view failed TIR/Snell guard")
                }
            }
        }
        // 3. Fixed-camera real-render rain onset/offset continuity & state-isolation regression check.
        do {
            let rw=480,rh=270
            let rDesc=MTLTextureDescriptor.texture2DDescriptor(pixelFormat:.bgra8Unorm,width:rw,height:rh,mipmapped:false)
            rDesc.usage=[.renderTarget,.shaderRead];rDesc.storageMode = .shared
            let rOut=Study.value(device.makeTexture(descriptor:rDesc))
            func grab(_ world:World,_ fadeStep:Float)->[UInt8] {
                let cmd=Study.value(renderer.draw(world,rOut,weatherFadeStep:fadeStep))
                cmd.commit();cmd.waitUntilCompleted()
                Study.require(cmd.status == .completed,"rain transition draw failed")
                var px=[UInt8](repeating:0,count:rw*rh*4)
                rOut.getBytes(&px,bytesPerRow:rw*4,from:MTLRegionMake2D(0,0,rw,rh),mipmapLevel:0)
                return px
            }
            func frameDelta(_ a:[UInt8],_ b:[UInt8])->(mae:Double,jump16Pct:Double,maxDiff:Int) {
                var sum=0.0,jump=0,peak=0
                let count=rw*rh
                for i in 0..<count {
                    let o=i*4
                    let la=0.2126*Double(a[o+2])+0.7152*Double(a[o+1])+0.0722*Double(a[o])
                    let lb=0.2126*Double(b[o+2])+0.7152*Double(b[o+1])+0.0722*Double(b[o])
                    let d=abs(lb-la)
                    sum+=d
                    if d>=16.0 {jump+=1}
                    let ch=max(abs(Int(b[o])-Int(a[o])),max(abs(Int(b[o+1])-Int(a[o+1])),abs(Int(b[o+2])-Int(a[o+2]))))
                    if ch>peak {peak=ch}
                }
                return (sum/Double(count),Double(jump)*100.0/Double(count),peak)
            }
            func makeRainScene(_ key:String,cloud:Double)->World {
                var w=setup(key,renderer)
                renderer.studySunHour=14.5
                var a=w.atmosphere ?? Atmosphere()
                a.cloud=cloud;a.wind=0.62;a.evaporation=0.08
                w.atmosphere=a
                w.reservoir.wetTop=0.72
                w.rain=false
                return w
            }
            // A. Fixed camera clear -> rain -> clear at 30fps on vistaBasin (sky/mountain/ground) and island (sea/sky).
            for (scene,cloud) in [("vistaBasin",2.8),("island",2.8)] {
                let base=makeRainScene(scene,cloud:cloud)
                let baseCam=renderer.camera
                var wet=base;wet.rain=true
                renderer.resetWeatherBlend()
                let refClear=grab(base,0)
                let refRain=grab(wet,0)
                let endpointGap=frameDelta(refClear,refRain)
                Study.require(endpointGap.mae>12.0,"\(scene) rain/clear endpoints should stay distinct: \(endpointGap.mae)")

                renderer.resetWeatherBlend()
                renderer.camera=baseCam
                var prev=grab(base,0)
                Study.require(frameDelta(prev,refClear).maxDiff==0,"\(scene) initial clear frame must match static clear")
                var onsetMAE=0.0,onsetJump16=0.0
                for k in 1...60 {
                    var w=base;w.rain=true;w.tick=base.tick+k/3
                    renderer.fraction=1+Float(k%3)/3
                    let cur=grab(w,1.0/30.0)
                    let d=frameDelta(prev,cur)
                    onsetMAE=max(onsetMAE,d.mae);onsetJump16=max(onsetJump16,d.jump16Pct)
                    prev=cur
                }
                // Check exact settled rain endpoint at same tick/fraction.
                var endWet=base;endWet.rain=true;endWet.tick=base.tick+20
                renderer.fraction=1
                let settledRain=grab(endWet,1.0/30.0)
                renderer.resetWeatherBlend()
                let staticEndWet=grab(endWet,0)
                let rainEndDiff=frameDelta(settledRain,staticEndWet).maxDiff

                // Continue smoothly from rain -> clear.
                prev=settledRain
                var offsetMAE=0.0,offsetJump16=0.0
                for k in 1...60 {
                    var w=endWet;w.rain=false;w.tick=endWet.tick+k/3
                    renderer.fraction=1+Float(k%3)/3
                    let cur=grab(w,1.0/30.0)
                    let d=frameDelta(prev,cur)
                    offsetMAE=max(offsetMAE,d.mae);offsetJump16=max(offsetJump16,d.jump16Pct)
                    prev=cur
                }
                var endClear=endWet;endClear.rain=false;endClear.tick=endWet.tick+20
                renderer.fraction=1
                let settledClear=grab(endClear,1.0/30.0)
                renderer.resetWeatherBlend()
                let staticEndClear=grab(endClear,0)
                let clearEndDiff=frameDelta(settledClear,staticEndClear).maxDiff

                print("vista-rain-fade",scene,"endpointMAE",String(format:"%.2f",endpointGap.mae),
                      "onsetMaxMAE",String(format:"%.2f",onsetMAE),"onsetMaxJ16%",String(format:"%.2f",onsetJump16),
                      "offsetMaxMAE",String(format:"%.2f",offsetMAE),"offsetMaxJ16%",String(format:"%.2f",offsetJump16),
                      "rainEndMaxDiff",rainEndDiff,"clearEndMaxDiff",clearEndDiff)
                Study.require(onsetMAE<4.0 && onsetJump16<1.5,"\(scene) rain onset jumped: MAE=\(onsetMAE) J16=\(onsetJump16)%")
                Study.require(offsetMAE<4.0 && offsetJump16<1.5,"\(scene) rain offset jumped: MAE=\(offsetMAE) J16=\(offsetJump16)%")
                Study.require(rainEndDiff==0 && clearEndDiff==0,"\(scene) settled endpoints drifted from static clear/rain")
            }

            // B. Brief shower mid-transition reversal (fixed camera + while dragging camera) + slow (60fps) + fast-forward (+120 ticks/frame).
            do {
                let base=makeRainScene("vistaBasin",cloud:2.8)
                let cam0=renderer.camera
                // B1. Pure fixed-camera brief shower reversal (clear -> 18f rain -> 36f clear).
                renderer.camera=cam0
                renderer.resetWeatherBlend()
                var prev=grab(base,0)
                var maxRevFixedMAE=0.0,maxRevFixedJ16=0.0
                for k in 1...54 {
                    var w=base;w.rain = k<=18;w.tick=base.tick+k/3
                    renderer.fraction=1+Float(k%3)/3
                    let cur=grab(w,1.0/30.0)
                    let d=frameDelta(prev,cur)
                    maxRevFixedMAE=max(maxRevFixedMAE,d.mae);maxRevFixedJ16=max(maxRevFixedJ16,d.jump16Pct)
                    prev=cur
                }
                var wFixedEnd=base;wFixedEnd.rain=false;wFixedEnd.tick=base.tick+18
                renderer.fraction=1
                let revFixedSettled=grab(wFixedEnd,1.0/30.0)
                renderer.resetWeatherBlend()
                let revFixedStatic=grab(wFixedEnd,0)
                let revFixedEndDiff=frameDelta(revFixedSettled,revFixedStatic).maxDiff

                // B2. Same brief shower while dragging camera; compare whole-frame mean-luminance step and MAE against steady clear drag.
                func meanLum(_ img:[UInt8])->Double {
                    var s=0.0
                    let n=rw*rh
                    for i in 0..<n {
                        let o=i*4
                        s+=0.2126*Double(img[o+2])+0.7152*Double(img[o+1])+0.0722*Double(img[o])
                    }
                    return s/Double(n)
                }
                renderer.camera=cam0
                renderer.resetWeatherBlend()
                prev=grab(base,0)
                var prevLum=meanLum(prev)
                var steadyDragMAE=0.0
                for k in 1...54 {
                    var w=base;w.rain=false;w.tick=base.tick+k/3
                    renderer.fraction=1+Float(k%3)/3
                    renderer.camera=Camera(center:cam0.center,yaw:cam0.yaw+Float(k)*0.0025,pitch:cam0.pitch+Float(k)*0.0004,radius:cam0.radius)
                    let cur=grab(w,1.0/30.0)
                    steadyDragMAE=max(steadyDragMAE,frameDelta(prev,cur).mae)
                    prev=cur
                }
                renderer.camera=cam0
                renderer.resetWeatherBlend()
                prev=grab(base,0)
                prevLum=meanLum(prev)
                var maxRevDragMAE=0.0,maxRevDragLumStep=0.0
                for k in 1...54 {
                    var w=base;w.rain = k<=18;w.tick=base.tick+k/3
                    renderer.fraction=1+Float(k%3)/3
                    renderer.camera=Camera(center:cam0.center,yaw:cam0.yaw+Float(k)*0.0025,pitch:cam0.pitch+Float(k)*0.0004,radius:cam0.radius)
                    let cur=grab(w,1.0/30.0)
                    let curLum=meanLum(cur)
                    maxRevDragMAE=max(maxRevDragMAE,frameDelta(prev,cur).mae)
                    maxRevDragLumStep=max(maxRevDragLumStep,abs(curLum-prevLum))
                    prev=cur;prevLum=curLum
                }
                var wFinal=base;wFinal.rain=false;wFinal.tick=base.tick+18
                renderer.fraction=1
                let revSettled=grab(wFinal,1.0/30.0)
                renderer.resetWeatherBlend()
                let revStatic=grab(wFinal,0)
                let revEndDiff=frameDelta(revSettled,revStatic).maxDiff

                // B3. Slow 60fps & fast-forward (+120 ticks/frame, fixed hour/cloud).
                renderer.camera=cam0
                renderer.resetWeatherBlend()
                prev=grab(base,0)
                var slowMAE=0.0
                for k in 1...24 {
                    var w=base;w.rain=true;w.tick=base.tick+k/6
                    renderer.fraction=1+Float(k%6)/6
                    let cur=grab(w,1.0/60.0)
                    slowMAE=max(slowMAE,frameDelta(prev,cur).mae)
                    prev=cur
                }
                renderer.resetWeatherBlend()
                prev=grab(base,0)
                var fastMAE=0.0
                for k in 1...24 {
                    var w=base;w.rain=true;w.tick=base.tick+k*120
                    renderer.fraction=1
                    let cur=grab(w,1.0/30.0)
                    fastMAE=max(fastMAE,frameDelta(prev,cur).mae)
                    prev=cur
                }
                print("vista-rain-modes revFixedMAE",String(format:"%.2f",maxRevFixedMAE),
                      "revFixedJ16%",String(format:"%.2f",maxRevFixedJ16),"revFixedEndDiff",revFixedEndDiff,
                      "dragSteadyMAE",String(format:"%.2f",steadyDragMAE),"revDragMAE",String(format:"%.2f",maxRevDragMAE),
                      "revDragLumStep",String(format:"%.2f",maxRevDragLumStep),"revDragEndDiff",revEndDiff,
                      "slow60MaxMAE",String(format:"%.2f",slowMAE),"fastMaxMAE",String(format:"%.2f",fastMAE))
                Study.require(maxRevFixedMAE<4.0 && maxRevFixedJ16<1.5 && revFixedEndDiff==0,"fixed brief shower reversal failed")
                Study.require(maxRevDragLumStep<3.5 && maxRevDragMAE<=steadyDragMAE+3.5 && revEndDiff==0,"brief shower + camera drag failed")
                Study.require(slowMAE<2.5 && fastMAE<4.0,"slow/fast rain fade failed: slow=\(slowMAE) fast=\(fastMAE)")
            }

            // C. Zero stale rain on pause (dt=0), rewind seek (tick decreases), world switch (seed changes), and cut (resetWeatherBlend).
            do {
                let base=makeRainScene("vistaBasin",cloud:2.8)
                let cam0=renderer.camera
                func primeMidFade()->World {
                    renderer.camera=cam0
                    renderer.resetWeatherBlend()
                    _=grab(base,0)
                    var w=base;w.rain=true
                    for k in 1...20 {
                        w.tick=base.tick+k
                        _=grab(w,1.0/30.0)
                    }
                    return w
                }
                // 1) Pause / still (fadeStep=0) snaps immediately with zero stale rain.
                let midPause=primeMidFade()
                var dryPause=midPause;dryPause.rain=false
                let pausedFrame=grab(dryPause,0)
                renderer.resetWeatherBlend()
                let refDryPause=grab(dryPause,0)
                Study.require(frameDelta(pausedFrame,refDryPause).maxDiff==0,"pause left stale rain")

                // 2) Rewind / replay seek (tick moves backward) snaps immediately.
                let midSeek=primeMidFade()
                var rewound=midSeek;rewound.rain=false;rewound.tick=max(0,base.tick-10)
                let seekFrame=grab(rewound,1.0/30.0)
                renderer.resetWeatherBlend()
                let refRewound=grab(rewound,0)
                Study.require(frameDelta(seekFrame,refRewound).maxDiff==0,"rewind seek left stale rain")

                // 3) World switch (seed changes) snaps immediately.
                let midWorld=primeMidFade()
                var otherWorld=midWorld;otherWorld.rain=false;otherWorld.setting.seed=base.setting.seed+1
                let otherFrame=grab(otherWorld,1.0/30.0)
                renderer.resetWeatherBlend()
                let refOther=grab(otherWorld,0)
                Study.require(frameDelta(otherFrame,refOther).maxDiff==0,"world switch left stale rain")

                // 4) Explicit cut / viewpoint reset snaps immediately.
                let midCut=primeMidFade()
                var dryCut=midCut;dryCut.rain=false
                renderer.resetWeatherBlend()
                let cutFrame=grab(dryCut,1.0/30.0)
                renderer.resetWeatherBlend()
                let refCut=grab(dryCut,0)
                Study.require(frameDelta(cutFrame,refCut).maxDiff==0,"cut reset left stale rain")
                print("vista-rain-isolation pause/seek/world/cut OK")
            }
        }
        print("vista-fit OK")
    }
    static func shelfTest() {
        for region in [Region.japan(false),Region.japan(true),
                       Region(lat: -3.2,lon:179.99,width:32,heights:(0..<(288*144)).map{$0%288-145},name:"選択地域")] {
            let site=BayRelief(region)
            let surface=Shelf(site)
            let mult=site.columns==288 ? 2:1
            let offset=site.columns==288 ? 0:180
            let w=World(seed:81,setting:Setting(origin:CivilOrigin(Date(timeIntervalSince1970:1797224400),TimeZone(secondsFromGMT:32400)!),coastline:true))
            let copy=BayRelief(Study.value(Scenery(w,region).region))
            Study.require(copy.cover==site.cover && copy.elevation==site.elevation)
            Study.require(!w.hasHarbour && w.people.isEmpty)
            var center=0,water=0
            for j in 0..<site.rows {
                for k in 0..<site.columns {
                    let old=site.elevation[j*site.columns+k]
                    let value=surface.heights[j*mult*surface.width+k*mult]
                    Study.require((old>=0)==(value>0))
                    if value<0 {water+=1}
                    if (offset..<(offset+288)).contains(k) && j<144 {
                        Study.require(old==Float(region.heights[j*288+k-offset]))
                        center+=1
                    }
                }
            }
            Study.require(center==288*144)
            let mesh=Mesh(instanced:true)
            surface.tile(mesh,81)
            validate(mesh)
            Study.require(mesh.parts.allSatisfy{[Piece.shorePine,.oakCopse,.reef].contains($0.shape)})
            let trees=mesh.parts.filter{$0.shape != .reef}
            print("shelf",site.columns,"center",center,"signs",site.elevation.count,"wet",water,
                  "ground",mesh.i.count/3,"forest",trees.count,"reefs",mesh.parts.count-trees.count)
        }
    }
    static func berthTest() {
        var w=World(seed:81)
        var minSole:Float=2,maxSole:Float=0
        for kind in [Piece.wabune,.motorLaunch] {
            let model=kind.shape(3)
            // Lower extreme in each 1 cm x/z cell. Check the entire hull
            // against conservative full-width rectangles at the two piers.
            var cells=[P:V]()
            for v in model.v {
                let p=v.p.xyz
                if p.y>1.12 {continue}
                let key=P(round(p.x*100),round(p.z*100))
                if cells[key]==nil || p.y < (cells[key]?.y ?? 9) {cells[key]=p}
            }
            let hull=Array(cells.values)
            var clearance:Float=10
            var speed:Float=0,rotation:Float=0
            var prior:Passage?
            var food:Float=450
            var trip=Ferry()
            let modelRider=Person(species:0,p:.zero,goal:.zero)
            for j in 6...7 {
                for detail in [true,false] {
                    let passenger=Mesh(instanced:true,strands:true)
                    passenger.human(modelRider,j,kind == .motorLaunch,7.5,detail,seated:true)
                    validate(passenger)
                    Study.require(passenger.footprints.isEmpty)
                    let sole=passenger.v.reduce(Float(2)){min($0,$1.p.y)}
                    minSole=min(minSole,sole);maxSole=max(maxSole,sole)
                    Study.require(abs(sole)<0.003)
                }
            }
            for frame in 0...2250 {
                w.tick=frame/3
                if frame>0 && frame%3==0 {trip.sail(false,&food,5)}
                w.ferry=trip
                let t=w.seconds+Float(frame%3)/30
                let p=Passage(w,t)
                if let old=prior {
                    speed=max(speed,length(old.center-p.center))
                    rotation=max(rotation,length(dir(p.yaw)-dir(old.yaw)))
                }
                prior=p
                if min(abs(p.center.x-5),abs(p.center.x+11))>4.68 {continue}
                let rot=p.cant*simd_float3x3(simd_quatf(angle:p.yaw,axis:up))
                for v in hull {
                    let q=p.center+rot*v
                    if abs(q.x-5)<1.52 {clearance=min(clearance,-39.113-q.z)}
                    if abs(q.x+11)<1.52 {clearance=min(clearance,q.z+45.169)}
                }
            }
            print("seated soles (m)",minSole,maxSole)
            print("berths",kind,hull.count,"min metres",clearance,"max-step",speed,rotation)
            Study.require(clearance>0.075 && speed<0.110 && rotation<0.053)
        }
    }
    static func constructionProof() {
        var limits=[Piece:(V,V)]()
        for shape in Scaffold.fixtures {
            var lo=V(repeating:99),hi = -lo
            var numbers=[Int]()
            for level in 0...3 {
                let m=shape.shape(level)
                validate(m)
                Study.require(m.i.count>0)
                numbers.append(m.i.count/3)
                for v in m.v {
                    lo=min(lo,v.p.xyz);hi=max(hi,v.p.xyz)
                    Study.require(abs(length(v.n.xyz)-1)<0.0001)
                }
                var bad=0
                for i in stride(from:0,to:m.i.count,by:3) {
                    let a=m.v[Int(m.i[i])].p.xyz, b=m.v[Int(m.i[i+1])].p.xyz, c=m.v[Int(m.i[i+2])].p.xyz
                    if length_squared(cross(b-a,c-a))<1e-21 {bad+=1}
                }
                if bad>0 {print("zero faces",shape,level,bad)}
                Study.require(bad==0)
            }
            print("fixture",shape,numbers,lo,hi)
            limits[shape]=(lo,hi)
        }
        let w0=early()
        var count=0,nodes=0
        var largest=V.zero,margin:Float=10
        let pairs:[(Use,Int)]=[Use.mill,.flat,.tower].flatMap{ use in (0..<36).map{ (use,$0) }}
        for (target,j) in pairs {
            var w=w0
            let days=w.workDays(target,j,0)
            let whereBuilt=w.site(j)
            var rng=RNG(seed:UInt64(j+112))
            let total=Mesh().storeys(target,j,&rng)
            var history=[(vertices:Int,parts:Int)]()
            for day in 0..<(days*2+1) {
                let left=abs(days-day)
                w.lots[j]=left==0 ? Lot(use:target):Lot(plan:target,work:left)
                let m=Mesh(instanced:true)
                m.build(j,w)
                validate(m)
                if day<=days {history.append((m.v.count,m.parts.count))}
                else {
                    let back=history[days-left]
                    Study.require(back.vertices==m.v.count && back.parts==m.parts.count)
                }
                var totals=[Piece:Int]()
                for b in m.parts {
                    guard let (low,high)=limits[b.shape] else {continue}
                    totals[b.shape,default:0]+=1
                    let t=b.transform
                    let center=t.anchor.xyz-V(whereBuilt.x,0.56,whereBuilt.y)
                    var maxCorner=max(abs(low),abs(high))
                    // Absolute envelope of the four sine terms under rain.
                    if b.shape == .screenNet {maxCorner.z=0.124}
                    let reach=length(maxCorner)
                    margin=min(margin,b.radius-reach)
                    if b.radius+0.0001<reach {print("outside",b.shape,b.radius,reach)}
                    Study.require(reach<=b.radius+0.0001)
                    let extent=abs(center)+maxCorner
                    largest=max(largest,extent)
                    Study.require(extent.x<=3.41 && extent.z<=3.907)
                    nodes+=1
                }
                if left==0 {Study.require(totals.isEmpty);continue}
                let progress=w.constructed(w.lots[j],j)
                let built=Int(progress*Float(total+1))
                let height=Float(built)*2.85
                let decks=max(0,Int(ceil((height-Scaffold.base)/Scaffold.lift)))
                Study.require(totals[.starter,default:0]==((progress>0.029 && built<total) ? 10:0))
                Study.require(totals[.archFrame,default:0]==10*decks)
                Study.require(totals[.screenNet,default:0]==7*decks)
                Study.require(totals[.screenHem,default:0]==7*decks)
                Study.require(totals[.bracePair,default:0]==8*decks)
                Study.require(totals[.walkPlate,default:0]==8*decks)
                Study.require(totals[.jack,default:0]==(built>0 ? 20:0))
                Study.require(totals[.guardEnd,default:0]==(built>0 ? 10:0))
                count+=1
            }
        }
        print("building states",count,"placements",nodes,"limits",largest,"sphere margin",margin)
    }

    static func buildingWorld(_ name:String)->World {
        var w=early()
        w.era=4
        w.tick=29412
        let days=w.workDays(.tower,0,0)
        let remaining:Int
        switch name {
        case "slabStep":remaining=days
        case "skeletonStep":remaining=days*8/10
        case "cladStep":remaining=1
        case "finalStep":remaining=0
        default:remaining=days*4/10
        }
        w.lots[0]=remaining==0 ? Lot(use:.tower):Lot(plan:.tower,work:remaining)
        return w
    }

    static let subjects=["jobsite","sika","dog","cat","fox","hare","fish","heron","sparrow","bat","firefly","butterfly","human","cabin","home","tower","cedar","maple","hull","pilot","pier","passage","launch","yunomi","basin"]
    static func sampleModel(_ name:String,_ fine:Bool=false)->Mesh {
        let m=Mesh(instanced:true,strands:true)
        m.fineRoots=fine
        if fine && name=="human" {m.inspectIndex=0;m.closePortrait=true}
        var rng=RNG()
        switch name {
        case "sika":
            let w=sikaWorld(false)
            m.plumageView=ViewCone(sikaCamera("doe",Sika.time(w,1)),3840,2160,.zero)
            m.sika(w,Sika.time(w,1))
        case "yunomi":m.teaCup(.zero,0,0.97)
        case "basin":m.waterBasin(.zero,nil,482,1,true)
        case "pier":m.pier(false)
        case "passage","launch","hull","pilot":
            var w=World()
            let modern=name=="pilot" || name=="launch"
            w.era=modern ? 3:2
            if name=="passage" || name=="launch" {
                w.ferry.cargo=modern ? 6:3
                w.ferry.passengers=2
            }
            m.ferryBoat(w,8.8)
        case "jobsite":m.build(0,buildingWorld(name))
        case "cabin":m.build(0,early())
        case "home","tower":m.plot(0,Lot(use:name=="home" ? .home:.tower))
        case "cedar":m.cedar(.zero,5.7,&rng,false)
        case "maple":m.maple(.zero,1,rgb(0x829d42),&rng)
        case "human":m.human(Person(species:0,p:.zero,goal:.zero),0,false,8.8,true)
        case "fish","heron","sparrow","bat","firefly","butterfly":
            var w=World()
            let species:Species=Study.value(Species.allCases.first {String(describing:$0)==name})
            w.ecology.animals=[Critter(id:3,species:species,female:true,p:.zero,goal:.zero,born: -species.maturity-800)]
            let insect=species == .bat || species == .butterfly || species == .firefly
            if insect {w.ecology.animals[0].pace=0.77}
            m.fauna(w,insect ? w.ecology.animals[0].focus(8.8):.zero,8.8)
        default:m.mammal(name,1,0,0,0,8.8,true)
        }
        validate(m)
        return m
    }

    // Keep the articulated source model and pose constant. Calculate a
    // repeatable framing distance from the level-one rest boxes. Include
    // anchors of parts with no parent mesh (e.g. a complete maple tree).
    static func extent(_ mesh:Mesh,_ boxes:inout [Piece:[V]])->(V,Float) {
        var low=V(repeating:.infinity),high = -low
        func add(_ p:V) {low=simd_min(low,p);high=simd_max(high,p)}
        for v in mesh.v {add(v.p.xyz)}
        for v in mesh.gauze?.v ?? [] {add(v.p.xyz)}
        for f in mesh.parts {
            let t=f.transform
            if boxes[f.shape]==nil {
                let part=f.shape.shape(1)
                var a=V(repeating:.infinity),b = -a
                for v in part.v {a=simd_min(a,v.p.xyz);b=simd_max(b,v.p.xyz)}
                var corners=[V]()
                if !part.v.isEmpty {
                    for x in [a.x,b.x] {
                        for y in [a.y,b.y] {
                            for z in [a.z,b.z] {corners.append(V(x,y,z))}
                        }
                    }
                }
                boxes[f.shape]=corners
            }
            add(t.anchor.xyz)
            for p in boxes[f.shape] ?? [] {
                let q=t.x.xyz*p.x+t.y.xyz*p.y+t.z.xyz*p.z
                add(t.anchor.xyz+q)
            }
        }
        let diagonal=length(high-low)
        Study.require(diagonal.isFinite && diagonal>0)
        return ((high+low)*0.5,diagonal)
    }

    // Primary colour pass only. The ground, water, reflections, post effects,
    // both shadow maps and other actors do not count towards an animal.
    // Draw counts are not the number of fragments passing the depth test.
    // The first sample of a dissolve must still show the outgoing
    // view. Only the new camera moves, keeping gain and drift fixed.
    static func handover(_ r:Renderer,_ out:MTLTexture,_ views:[String]){
        let w=out.width,h=out.height
        func frame(_ world:World,_ phase:Float)->[UInt8]{
            r.saver=F(0.72,17.0,phase,0)
            let cmd=r.draw(world,out)
            cmd.commit();cmd.waitUntilCompleted()
            Study.require(cmd.status == .completed)
            var p=[UInt8](repeating:0,count:w*h*4)
            out.getBytes(&p,bytesPerRow:w*4,from:MTLRegionMake2D(0,0,w,h),mipmapLevel:0)
            return p
        }
        for key in views {
            let world=setup(key,r)
            let first=frame(world,1)
            r.captureTransition=true
            r.camera.yaw+=1.32
            r.camera.radius*=1.69
            let next=frame(world,0)
            var delta=0,changed=0,total=0
            for j in first.indices where first[j] != next[j] {
                let d=abs(Int(first[j])-Int(next[j]))
                delta=max(delta,d)
                total+=d
                if d>2 {changed+=1}
            }
            print("dissolve",key,"max",delta,"channels >2",changed,"sum",total)
            Study.require(changed==0)
        }
    }
    static func eavesLights() {
        let device=Study.value(MTLCreateSystemDefaultDevice(),"Metal required")
        var world=early()
        var count=0
        func verify(_ lot:Lot,_ expected:Int) {
            world.lots[0]=lot
            let mesh=Mesh(instanced:true)
            mesh.build(0,world)
            let fitted=mesh.parts.filter{$0.shape == .light}
            Study.require(fitted.count==expected,"lamp on an unbuilt eave")
            var lanterns=Lanterns()
            if !mesh.parts.isEmpty {
                let parts=Parts(mesh.parts,device)
                lanterns.collect(parts,pos(world.site(0)))
            }
            let (lights,directions)=lanterns.exposure(1)
            Study.require(lanterns.nearby.count==expected)
            for j in 0..<4 {
                if j>=expected {Study.require(lights[j] == .zero);continue}
                let lamp=lights[j]
                let source=Study.value(fitted.first{$0.transform.anchor.xyz==lamp.xyz}).transform
                Study.require(lamp.w>0 && distance(normalize(source.z.xyz),directions[j].xyz)<0.00001)
                count+=1
            }
        }
        verify(Lot(use:.home),1)
        verify(Lot(use:.home,damage:1),0)
        verify(Lot(plan:.home,work:1),0)
        verify(Lot(use:.shop),2)
        verify(Lot(use:.home),1)
        let group=Mesh(instanced:true)
        for x:Float in [-6,-2,0,2,6] {
            group.fit(.light,V(x,2,0),east,up,south,V(repeating:1),size:0.54,bounds:0.42)
        }
        let pieces=Parts(group.parts,device)
        var prior=[Float](repeating:0,count:5)
        var peak:Float=0
        for j in -100...100 {
            var lights=Lanterns()
            lights.collect(pieces,V(Float(j)*0.011,2,0))
            let (lamp,_)=lights.exposure(1)
            var next=[Float](repeating:0,count:5)
            for i in 0..<4 where lamp[i].w>0 {
                let idx=Study.value(group.parts.firstIndex{$0.transform.anchor.xyz==lamp[i].xyz})
                next[idx]=lamp[i].w
            }
            Study.require(next[2]>0.9999)
            if j > -100 {
                for k in next.indices {peak=max(peak,abs(prior[k]-next[k]))}
            }
            prior=next
            let (far,_)=lights.exposure(14)
            for i in 0..<4 {Study.require(far[i].w==0)}
        }
        Study.require(peak<0.02)
        print("lamps",count,"steps",201,"peak",peak)
    }

    static func ledger(_ renderer:Renderer,_ out:MTLTexture,_ selected:[String]) {
        let groom=Study.value(renderer.groom)
        groom.measure=true
        defer {renderer.isolate=nil}
        var boxes=[Piece:[V]]()
        let world=World()
        for name in selected {
            let m=sampleModel(name,true)
            let (target,size)=extent(m,&boxes)
            renderer.isolate=m
            for (tag,scale) in zip(["close","whole","wide"],[Float(0.64),1.52,8]) {
                renderer.camera=Camera(center:target,yaw:0.91,pitch:0.17,radius:size*scale)
                let cmd=renderer.draw(world,out)
                cmd.commit();cmd.waitUntilCompleted()
                Study.require(cmd.status == .completed)
                let meter=groom.scratch.contents().bindMemory(to:UInt32.self,capacity:Groom.counters)
                var generated=0,strands:UInt32=0
                for k in 0..<(Groom.counters/4) where k != 15 {
                    generated+=Int(meter[k*4+1])+Int(meter[k*4+2])
                    if [0,1,2,3,4,5,8,9,16].contains(k) {strands &+= meter[k*4]}
                }
                Study.require(strands==meter[60] && meter[61]==meter[62])
                Study.require(groom.ribbonCount==Int(meter[43]),"incomplete strand draw in ledger")
                let indexed=m.i.count/3-groom.replaced
                let gauze=(m.gauze?.i.count ?? 0)/3
                let fittings=renderer.fittings.submitted.reduce(0,+)
                let total=indexed+gauze+fittings+generated
                for shape in Piece.allCases {
                    let start=shape.rawValue*4
                    let levels=renderer.fittings.submitted[start..<(start+4)]
                    if levels.contains(where:{$0>0}) {print("tier",name,tag,shape,Array(levels))}
                }
                if name=="human" {
                    print("head",name,tag,"skin input",meter[24],"skin generated",meter[25])
                }
                if meter[68]>0 {
                    print("down",name,tag,"hairs",meter[68],"generated",meter[69])
                    Study.require(meter[68]*8==meter[69])
                }
                Study.require(indexed>=0 && total>0)
                print("ledger",name,tag,"diameter",size,"distance",size*scale,
                      "base",indexed,"gauze",gauze,"instances",fittings,
                      "generated",generated,"replaced",groom.replaced,"total",total)
            }
        }
    }
    static func countModels() {
        var counts=[Piece:[Int]]()
        for shape in Piece.allCases {
            counts[shape]=(0..<4).map{ level in
                let model=shape.shape(level)
                validate(model)
                if let fringe=model.gauze {validate(fringe)}
                return (model.i.count+(model.gauze?.i.count ?? 0))/3
            }
            print("assembly",shape,counts[shape] ?? [])
        }
        for name in subjects {
            let m=sampleModel(name)
            if let g=m.gauze {
                validate(g)
                print("diaphanous",name,"triangles",g.i.count/3)
            }
            let expanded=(0..<4).map{ level in
                m.parts.reduce(m.i.count/3){sum,x in sum+(counts[x.shape]?[level] ?? 0)}
            }
            print("subject",name,"vertices",m.v.count,"triangles",m.i.count/3,"parts",m.parts.count,"total",expanded)
        }
    }
    // Check the actual high-resolution front and rear contact, including
    // toe-off, independently of the coarser IK support table.
    static func soleTest() {
        for cat in [true,false] {
            let name=cat ? "cat":"dog"
            let size:Float=cat ? 0.56:0.72
            let model=Surface.get(name+"Near")
            let rig=Study.value(QuadRig.get(name+"Near"))
            let mark:Piece=cat ? .catPads:.dogPads
            var counts=[Int](),highest:Float = -.infinity,lowest:Float = .infinity
            var samples=0,padSteps=0
            for lod in 0..<4 {
                let surface=mark.shape(lod)
                validate(surface)
                let horns=surface.v.filter{$0.n.w==133}.count
                Study.require(!surface.v.isEmpty && (cat ? horns==0:horns>0))
                counts.append(surface.i.count/3)
                for (f,foot) in PawPads.feet.enumerated() {
                    let j=foot.rawValue,bone=rig.bones[j]
                    let sole=PawPads(bone,f<2,cat)
                    let samplesFur=rig.skin.indices.filter{Int(rig.skin[$0].j0)==j && rig.skin[$0].w0>0.5}
                    let fur=samplesFur.map{model.vertices[$0].p.xyz-bone.tail}
                    let base=surface.v.map{sole.sample($0.p.xyz)-bone.tail}
                    for k in -24...84 {
                        let pitch=Float(k)*0.005
                        let up=V(0,cos(pitch),-sin(pitch))
                        let coat=fur.reduce(Float.infinity){min($0,dot($1,up))}
                        let pad=base.reduce(Float.infinity){min($0,dot($1,up))}
                        let gap=(min(coat,pad)+rig.sole(f,pitch))*size*1000
                        highest=max(highest,gap)
                        lowest=min(lowest,gap)
                        samples+=1
                        if pad<=coat {padSteps+=1}
                    }
                }
            }
            let m=Mesh(instanced:true,strands:true)
            m.mammal(name,size,0.43,0.82,0,9.67,true)
            Study.require(m.parts.filter{$0.shape==mark}.count==4)
            Study.require(m.parts.filter{$0.shape == .wristPad}.count==2)
            print("paw-pad",name,"resolution",counts,"samples",samples,"pads",padSteps,"gap mm",lowest,highest)
            Study.require(lowest > -0.18 && highest < 1.5 && padSteps>0)
        }
    }

    static func mouthTest() {
        let rest=Surface.get("dogNear"),head=V(0,0.599,0.352)
        let mask=rest.vertices.indices.filter{rest.vertices[$0].p.w>0}
        let locked=rest.vertices.indices.filter{rest.vertices[$0].p.z>0.425 && rest.vertices[$0].p.y>0.58}
        Study.require(!mask.isEmpty && mask.allSatisfy{rest.vertices[$0].p.w<=1})
        Study.require(locked.allSatisfy{rest.vertices[$0].p.w==0})
        let pivot=Pant.axis
        var worst:Float=0,jump:Float=0,open:Float=0
        var counts=0
        func record(_ size:Float,_ t:Float,_ eat:Float,_ rim:Float?)->Mesh {
            let m=Mesh(instanced:true,strands:true)
            m.mammal("dog",size,0,0.4,eat,t,true,rim,daylight:1)
            return m
        }
        for scale:Float in [0.35,0.48,0.72] {
            var last=rest.vertices.map{$0.p.xyz}
            let skull=CompanionSkull(false,scale)
            for j in 0...444 {
                let t=Float(j)/60+8.2
                let pant=Pant(true,t,1,0,0)
                Study.require(Pant(true,t,1,0.9,1).angle==0)
                Study.require(Pant(false,t,1,0.88,0).angle==0)
                let v=pant.bend(pivot)
                Study.require(distance(v,pivot)<1e-7)
                for a in mask {
                    let q=rest.vertices[a].p.xyz-head,w=rest.vertices[a].p.w
                    let p=q+(pant.bend(q)-q)*w
                    let change=distance(q,p)*scale
                    open=max(open,change)
                    if j>0 {jump=max(jump,distance(skull.local(p),skull.local(last[a]))*scale)}
                    last[a]=p
                }
                if j%16==0 {
                    let a=record(scale,t,0,nil), b=record(scale,t,0,nil)
                    validate(a)
                    Study.require(a.i==b.i && a.v.count==b.v.count)
                    for (u,v) in zip(a.v,b.v) {
                        worst=max(worst,distance(u.p.xyz,v.p.xyz))
                    }
                    let rim=record(scale,t,0.3,0.076)
                    Study.require(!rim.v.contains(where:{$0.n.w==131}))
                    counts+=1
                }
            }
        }
        print("pant",counts,"double samples, weighted vertices",mask.count,"rest to open mm",open*1000,
              "max 60Hz step mm",jump*1000,"pause disagreement mm",worst*1000)
        Study.require(worst==0 && open>0.02 && jump<0.009)
    }
    static func pigmentation() {
        var rng=RNG(seed:478)
        var g=Inheritance(&rng)
        g.genes=[0.18,0.17,0.81,0.84,0.28,0.16,0.4,0.53,0.21,0.4,0.35,0.65,0.48,0.53,0.4,0.7]
        var other=g
        other.genes[0]=0.89
        other.genes[1]=0.94
        for name in ["fox","hare"] {
            for close in [true,false] {
                let asset = Surface.get(name+(close ? "Near":"Far"))
                func sample(_ moving:Bool, _ genes:Inheritance)->[F] {
                    let m=Mesh(strands:true)
                    m.pose(pos(P(6.3,3.1)),moving ? 1.81:-0.3)
                    m.mammal(name,0.55,moving ? 2.7:0,moving ? 1.24:0,0,moving ? 2.4:0,close,genes:genes)
                    validate(m)
                    return m.v.prefix(asset.vertices.count).map(\.c)
                }
                let rest=sample(false,g)
                let different=sample(true,other)
                Study.require(!rest.isEmpty && rest==sample(true,g) && rest != different)
                print("detail",name,close ? "near":"far",rest.count,"bind colors remain fixed across poses and vary by inheritance")
            }
        }
    }
    static func castTest(wildOnly:Bool=false) {
        var world=World(seed:81)
        var count=0
        func bytes<T>(_ a:[T],_ b:[T])->Bool {
            guard a.count==b.count else {return false}
            if a.isEmpty {return true}
            return a.withUnsafeBytes {p in b.withUnsafeBytes {q in
                memcmp(p.baseAddress!,q.baseAddress!,p.count)==0
            }}
        }
        var exercised=Set<Species>()
        if wildOnly {
            world.people=[]
            world.ecology.animals=Array(world.ecology.animals.sorted{$0.id<$1.id})
            for (n,s) in Species.allCases.enumerated() {
                let p=P(Float(n)*0.238-0.82,2.81)
                var a=Critter(id:470+n,species:s,female:n%2==1,p:p,goal:p,born: -s.maturity-10)
                a.pace=0.61
                if s == .heron {a.state="捕食";a.next=27}
                world.ecology.animals.append(a)
            }
        }
        for tick in (wildOnly ? [0,0]:[488,34200]) {
            while world.tick<tick {world.step()}
            let solo=PoseHistory(),group=PoseHistory()
            var cost=[[Double](),[Double]()]
            var far=0,near=0,size=0
            for j in 0..<64 {
                if !wildOnly && j%5==0 {world.step()}
                if wildOnly {
                    // Sub-frame motion, reverse seeking and repeated time.
                    world.tick=j<40 ? j:(j>50 ? 22:55-j)
                    for k in world.ecology.animals.indices {
                        world.ecology.animals[k].phase+=0.21
                        if world.ecology.animals[k].species == .heron {
                            world.ecology.animals[k].state=j<27 ? "捕食":j<50 ? "逃走":"休息"
                        }
                    }
                }
                let subject=(j/4)%max(1,world.people.count)
                let face=j%4>=2 && world.people.indices.contains(subject) ? subject:nil
                var eye=face.map{world.footing(world.people[$0].p)+V(0,1.35,0.8)} ?? (j%4==1 ? V(4,1.5,3):V(40,21,40))
                if wildOnly {
                    let animal=world.ecology.animals.suffix(8)[world.ecology.animals.count-8+(j+count/64)%8]
                    exercised.insert(animal.species)
                    eye=animal.focus(world.seconds,in:world)+V(0.02,0.05,0.07)
                }
                func draw(_ k:Int)->Mesh {
                    let m=Mesh(instanced:true,strands:true)
                    m.inspectIndex=face;m.closePortrait=j%8==3
                    m.poseHistory=k==0 ? solo:group
                    m.fineRoots=j%11 != 0
                    m.serialCast=k==0
                    let start=ProcessInfo.processInfo.systemUptime
                    m.life(world,Float(j%5)*0.2,eye)
                    let ms=1000*(ProcessInfo.processInfo.systemUptime-start)
                    if j>3 {cost[k].append(ms)}
                    return m
                }
                let a=draw(j%2),b=draw(1-j%2)
                Study.require(bytes(a.i,b.i) && bytes(a.v,b.v))
                Study.require(a.gauze?.i==b.gauze?.i && bytes(a.gauze?.v ?? [],b.gauze?.v ?? []))
                Study.require(a.faceCenter==b.faceCenter && a.faceLean==b.faceLean && a.contactMarks==b.contactMarks)
                Study.require(a.occluders.elementsEqual(b.occluders,by:==) && a.passers==b.passers)
                Study.require(a.parts.count==b.parts.count && a.footprints.count==b.footprints.count)
                Study.require(a.pelts.count==b.pelts.count && a.patches.count==b.patches.count)
                for (l,r) in zip(a.parts,b.parts) {
                    let x=l.transform,y=r.transform
                    Study.require(l.shape==r.shape && l.size==r.size && l.radius==r.radius)
                    Study.require(x.anchor==y.anchor && x.x==y.x && x.y==y.y && x.z==y.z && x.tint==y.tint)
                }
                for (l,r) in zip(a.footprints,b.footprints) {
                    Study.require(l.center==r.center && l.direction==r.direction && l.size==r.size && l.owner==r.owner && l.paws==r.paws)
                }
                for (l,r) in zip(a.pelts,b.pelts) {
                    Study.require(l.start==r.start && l.faces==r.faces && l.root==r.root && l.kind==r.kind && l.direction==r.direction)
                }
                for (l,r) in zip(a.patches,b.patches) {
                    Study.require(l.range==r.range && l.center==r.center && l.width==r.width && l.kind==r.kind && l.scale==r.scale)
                    Study.require(l.guideStart==r.guideStart && l.guideCount==r.guideCount && l.roots==r.roots)
                }
                size=max(size,a.v.count*48+a.i.count*4)
                if a.patches.isEmpty {far+=1} else {near+=1}
                count+=1
            }
            print("residents",world.people.filter{$0.species==0}.count,"pets",world.people.filter{$0.species != 0}.count,
                  "ordinary",far,"close",near,"peak bytes",size,"ms serial and joined",cost.map{$0.sorted()[$0.count/2]})
        }
        if wildOnly {
            Study.require(exercised.count==Species.allCases.count)
            print("fauna",exercised.count,"species")
        }
        print("cast",count,"identical poses and indices")
    }
    static func stability() throws {
        pigmentation()
        for animal in ["dog","cat","fox","hare"] {
            for suffix in ["Near","Far"] {
                let name=animal+suffix
                let rig=Study.value(QuadRig.get(name))
                Study.require(rig.skin.count==Surface.get(name).vertices.count)
                let url=Study.value(satoyamaBundle.url(forResource:name,withExtension:"rig",subdirectory:"Assets"))
                let bytes=try Data(contentsOf:url)
                let weights=16+QuadBone.count*32
                for off in [0,4,8,12,16,weights,weights+4] {
                    var altered=bytes
                    altered[off] ^= 0x80
                    Study.require(QuadRig.decode(altered)==nil)
                }
                Study.require(QuadRig.decode(bytes.dropLast())==nil)
                var zero=bytes
                zero[44...47]=Data(repeating:0,count:4)
                Study.require(QuadRig.decode(zero)==nil)
                let view=PoseHistory(),other=PoseHistory()
                let size:Float=animal=="dog" ? 0.72:0.55
                let cat=animal=="cat"
                let coat=CompanionCoat(cat:cat,genes:nil),skull=CompanionSkull(cat,size)
                func pose(_ stream:PoseHistory,_ t:Float,_ gait:Float)->QuadPose {
                    QuadSolver.solve(kind:animal,rig:rig,bodySize:size,size:size,gait:gait,pace:0.78,eat:0,t:t,
                        waterHeight:nil,paved:false,paving:nil,base:V(6.3,0.583,0.78*t),
                        right:east,forward:south,identity:31,skull:skull,coat:coat,cache:stream.mammals)
                }
                for k in 0..<72 {
                    let t=Float(k)*0.2
                    let p=pose(view,t,t*9.8)
                    _=pose(other,t+0.043,t*3.1)
                    let still=pose(view,t,t*9.8)
                    Study.require(p.pos==still.pos && p.tip==still.tip && p.pawWorld==still.pawWorld)
                    Study.require(p.pos.allSatisfy{length_squared($0)<9} && p.tip.allSatisfy{length_squared($0)<9})
                }
                let restart=pose(view,0,0)
                Study.require(restart.tip==pose(PoseHistory(),0,0).tip)
                print("detail",name,"verified skin, malformed rigs, two views and pauses at 4x")
            }
        }
        let a=AvianMotion(),b=AvianMotion()
        for k in 0..<72 {
            let t=Float(k)*0.05
            func posture(_ m:AvianMotion,_ time:Float)->V {
                let p=m.heronMotion(id:2,state:"捕食",target:0,nextTick:36,distanceToGoal:0,pace:0,t:time)
                return V(p.coil,p.strike,p.wing)
            }
            let first=posture(a,t)
            _=posture(b,t+0.12)
            Study.require(first==posture(a,t))
        }
        print("detail heron repeatable pause over the strike")
    }
    // The animated scalp and the collar panel have to meet on the
    // same shared row even when only one side of the neck is taut.
    // Inspect the skin from the jaw to the collar, including the head
    // triangles above the stitch. A clean collar alone misses folds here.
    private struct Facet {
        let a,b,c:Int
        let p,q,r,lo,hi:V
        let check:Bool
        init(_ mesh:Mesh,_ i:Int,_ j:Int,_ k:Int,_ check:Bool) {
            self.check=check
            a=i;b=j;c=k
            p=mesh.v[i].p.xyz;q=mesh.v[j].p.xyz;r=mesh.v[k].p.xyz
            lo=simd_min(p,simd_min(q,r));hi=simd_max(p,simd_max(q,r))
        }
        func shares(_ index:Int)->Bool {index==a || index==b || index==c}
        func pierced(_ origin:V,_ tip:V)->Bool {
            let arm=q-p,leg=r-p,d=tip-origin,s=origin-p
            let h=cross(d,leg),det=dot(arm,h)
            if abs(det)<1e-17 {return false}
            let u=dot(s,h)/det
            if u<0 || u>1 {return false}
            let e=cross(s,arm),v=dot(d,e)/det
            if v<0 || u+v>1 {return false}
            let t=dot(leg,e)/det
            return t>0 && t<1
        }
        func cuts(_ t:Facet)->Bool {
            if !check && !t.check {return false}
            if hi.y<t.lo.y || hi.z<t.lo.z || lo.y>t.hi.y || lo.z>t.hi.z {return false}
            if shares(t.a) || shares(t.b) || shares(t.c) {return false}
            return pierced(t.p,t.q) || pierced(t.q,t.r) || pierced(t.r,t.p)
                || t.pierced(p,q) || t.pierced(q,r) || t.pierced(r,p)
        }
    }
    static func napeTest(_ full:Bool) {
        var kin=Lineage(rng:RNG(seed:3522))
        let tick=World().familyTime
        for _ in 0..<4 {_=kin.register(tick,0,"来訪")}
        var count=0,flipped=0,crossings=0
        for id in 0..<2 {
            for near in [true,false] {
                let m=kin.members[id],name=(m.female ? "female":"male")+(near ? "":"Low")
                let atlas=Neckline.shape(m.female,near)
                let src=Surface.get(name)
                let band=Set(atlas.patch.map{$0.index})
                var region=[(Int,Int,Int,Bool)]()
                for s in stride(from:0,to:src.indices.count,by:3) {
                    let a=Int(src.indices[s]),b=Int(src.indices[s+1]),c=Int(src.indices[s+2])
                    let check=band.contains(a) || band.contains(b) || band.contains(c)
                    if !check && near && [a,b,c].contains(where:{src.vertices[$0].p.y > -0.052}) {continue}
                    region.append((a,b,c,check))
                }
                let yawAngles:[Float]=full ? [0,0.85,-0.85,2.55,-2.55]:[0,0.85,-0.85]
                let nods:[Float]=full ? [0,-0.14,0.14,-0.25,-0.58,-1.38,1.24]:[0,-0.14,0.14]
                var poses=0,checked=0
                var least:Float=1,first=""
                for variant in 0..<(full ? 4:1) {
                    var resident=m
                    if variant != 1 {resident.inherited.genes=Array(repeating:[0.5,0.5,0.0,1.0][variant],count:16)}
                    for age in [0,1,4,8,12,29,74] {
                        resident.born=tick-yearTicks*age
                        let p=Person(species:0,p:.zero,goal:.zero,identity:id)
                        for yaw in yawAngles {
                            for pitch in nods {
                                var turn=ConversationPose()
                                turn.looking=true;turn.yaw=yaw;turn.pitch=pitch
                                if variant>0 && age>=4 {
                                    turn.jaw=variant==1 ? 0.6:1
                                    turn.warmth=variant==3 ? 1:0
                                    turn.engaged=true
                                }
                                let mesh=Mesh(instanced:true,strands:true)
                                mesh.human(p,id,true,8.6,near,resident,tick,nil,turn)
                                let s=mesh.i.count-6*atlas.ring.count*Neckline.rows(near)
                                Study.require(s>0)
                                let offset=Int(mesh.i[s+1])-atlas.ring[0]
                                Study.require(offset>=0 && offset+src.vertices.count<=mesh.v.count)
                                Study.require(Int(mesh.i[s])==offset+atlas.ring[1])
                                var t=region.map{Facet(mesh,offset+$0.0,offset+$0.1,offset+$0.2,$0.3)}
                                for k in stride(from:s,to:mesh.i.count,by:3) {
                                    t.append(Facet(mesh,Int(mesh.i[k]),Int(mesh.i[k+1]),Int(mesh.i[k+2]),true))
                                }
                                t.sort{$0.lo.x<$1.lo.x}
                                let was=flipped+crossings
                                for i in t.indices {
                                    let f=t[i]
                                    if f.check {
                                        let n=mesh.v[f.a].n.xyz+mesh.v[f.b].n.xyz+mesh.v[f.c].n.xyz
                                        let d=dot(normalize(n),normalize(cross(f.q-f.p,f.r-f.p)))
                                        if !d.isFinite || d<=0 {flipped+=1}
                                        least=min(least,d);checked+=1
                                    }
                                    for j in (i+1)..<t.count {
                                        if t[j].lo.x>f.hi.x {break}
                                        if f.cuts(t[j]) {crossings+=1}
                                    }
                                }
                                if was != flipped+crossings && first.isEmpty {
                                    first="variant \(variant) age \(age) yaw \(yaw) pitch \(pitch)"
                                }
                                poses+=1
                            }
                        }
                    }
                }
                print("nape",name,poses,"triangles",checked,"least cosine",least,"first",first)
                count+=poses
            }
        }
        print("checked",count,"reversed",flipped,"intersections",crossings)
        Study.require(count==(full ? 3920:252) && flipped==0 && crossings==0)
    }
    static func collarTest() {
        let w=World()
        var kin=Lineage(rng:RNG(seed:3522))
        for _ in 0..<4 {_=kin.register(w.familyTime,0,"来訪")}
        var trials=0,edges=0,inverted=0
        var least=Float.greatestFiniteMagnitude
        for id in 0..<4 {
            let p=Person(species:0,p:.zero,goal:.zero,identity:id)
            for age in [4,12,28,74] {
                var m=kin.members[id]
                m.born=w.familyTime-yearTicks*age
                let loop=Neckline.shape(m.female,true).ring
                let n=loop.count
                for yaw:Float in [-0.85,-0.47,0,0.47,0.85] {
                    for pitch:Float in [-0.14,0,0.14] {
                        var turn=ConversationPose()
                        turn.yaw=yaw;turn.pitch=pitch;turn.looking=true
                        let mesh=Mesh(instanced:true,strands:true)
                        mesh.human(p,id,true,8.6,true,m,w.familyTime,nil,turn)
                        let skin=mesh.patches.filter{$0.kind==31}
                        Study.require(skin.count==2)
                        let a=skin[0],b=skin[1],s=b.range.lowerBound
                        Study.require(a.center==b.center && a.width==b.width && a.range.upperBound<=s)
                        Study.require(b.range.count==6*n*Neckline.rows(true))
                        let first=Int(mesh.i[s+1])-loop[0]
                        for j in loop.indices {
                            let k=s+j*6
                            Study.require(Int(mesh.i[k])==first+loop[(j+1)%n] && Int(mesh.i[k+1])==first+loop[j])
                            edges+=1
                        }
                        for j in stride(from:s,to:b.range.upperBound,by:3) {
                            let u=mesh.v[Int(mesh.i[j])]
                            let v=mesh.v[Int(mesh.i[j+1])]
                            let q=mesh.v[Int(mesh.i[j+2])]
                            let crossN=cross(v.p.xyz-u.p.xyz,q.p.xyz-u.p.xyz)
                            let norm=u.n.xyz+v.n.xyz+q.n.xyz
                            let area=length(crossN)*500000
                            least=min(least,area)
                            if dot(crossN,norm)<=0 {inverted+=1}
                            Study.require(area.isFinite && length(norm).isFinite)
                            Study.require(Int((u.p.w*4).rounded())==age && Int((v.p.w*4).rounded())==age)
                        }
                        trials+=1
                    }
                }
            }
        }
        print("collar",trials,"shared",edges,"inverted",inverted,"min area mm²",least)
        Study.require(trials==240 && inverted==0 && least>0.1)
    }
    // Orthographic audit of the same posed triangle sets in the primary
    // pass, before GPU skin subdivision. Count enamel exposed at rest,
    // alongside the projected area visible through each open vowel.
    static func speechTest() {
        let a=World()
        var family=Lineage(rng:RNG(seed:3522))
        for _ in 0..<4 {_=family.register(a.familyTime,0,"来訪")}
        let top=Piece.upperTeeth.shape(3),bottom=Piece.lowerTeeth.shape(3)
        validate(top);validate(bottom)
        let wide=440,high=248
        let samples=["mouth","mouthLady","turnSmile","vowelA","vowelI","vowelO","parted"]
        var trials=0,results=[String:[Int]]()
        var inclined=[String:[Int]](),heights=[Int:[Int]]()
        for id in 0..<4 {
            for age in [8,28,74] {
                var resident=family.members[id]
                resident.born=a.familyTime-age*yearTicks
                let p=Person(species:0,p:.zero,goal:.zero,identity:id)
                for name in samples {
                    var turn=Study.value(speech(name,nil))
                    if name=="mouthLady" {turn.warmth=0;turn.concern=0.33}
                    let model=Mesh(instanced:true)
                    model.human(p,id,true,8.8,true,resident,a.familyTime,nil,turn)
                    let rest=name.hasPrefix("mouth")
                    var views:[P]=rest ? [P.zero,P(0.57,0),P(-0.57,0)]:[P.zero]
                    // At eye height, the material over the upper incisors
                    // is closer to the camera. Include both three-quarter
                    // views from slightly above mouth level as well.
                    if ["turnSmile","vowelA","vowelI"].contains(name) {
                        views += [P(-0.228,0.178),P(0.228,0.178)]
                    }
                    for view in views {
                        let angle=view.x
                        var raster=FaceProjection(wide,high)
                        _=raster.mouth(model,top,bottom,view)
                        var topCount=0,bottomCount=0
                        var incisal=[Int](repeating:0,count:wide)
                        for j in raster.layer.indices {
                            if raster.layer[j] == -141 {
                                topCount+=1
                                incisal[j%wide]+=1
                            } else if raster.layer[j]==141 {bottomCount+=1}
                        }
                        let teeth=topCount+bottomCount
                        let middle=incisal[(wide/2-36)...(wide/2+36)].max() ?? 0
                        if view.y>0 {
                            inclined[name,default:[]].append(topCount)
                            continue
                        }
                        if angle==0 {
                            if name=="turnSmile" {heights[age,default:[]].append(middle)}
                            print("display",id,age,name,topCount,bottomCount,middle)
                        }
                        let cavity=raster.layer.filter{$0==143}.count
                        let tongue=raster.layer.filter{$0==142}.count
                        if rest {Study.require(teeth+cavity+tongue==0)}
                        if name=="vowelA" || name=="vowelI" {Study.require(teeth>0)}
                        results[name,default:[]].append(teeth)
                        trials+=1
                    }
                }
            }
        }
        for subject in samples {
            let values=Study.value(results[subject])
            print("enamel",subject,values.count,"views",values.min() ?? -1,values.max() ?? -1)
        }
        let aa=Study.value(results["vowelA"]),ee=Study.value(results["vowelI"]),oh=Study.value(results["vowelO"])
        Study.require(trials==132 && aa.count==12 && ee.count==12 && oh.count==12)
        Study.require(aa.indices.allSatisfy{ee[$0]>aa[$0] && aa[$0]>oh[$0]})
        for key in inclined.keys.sorted() {
            let list=Study.value(inclined[key])
            print("angle",key,list.count,list.min() ?? -1,list.max() ?? -1)
            Study.require(list.count==24 && list.allSatisfy{$0>0})
        }
        let adult=Study.value(heights[28]),elder=Study.value(heights[74])
        Study.require(adult.count==4 && elder.count==4)
        Study.require(adult.indices.allSatisfy{adult[$0]>elder[$0] && elder[$0]>0})
        print("mouth poses",trials,"dental triangles",top.i.count/3,bottom.i.count/3)
    }
    // Compare the previous stride and the restricted one at the same
    // 132 instants. Ray-test actual neighbouring triangles, excluding the
    // observed animal itself, not a cylinder standing in for its neighbours.
    static func trafficTest() {
        for legacy in [true,false] {
            var a=World()
            for _ in 0..<488 {a.step()}
            let id=6,aspect:Float=16/9,observer=PortraitLens()
            observer.begin();observer.elapsed=1/30
            let pivot=Camera.portrait(a,a.people[id])
            var previous=a
            let history=PoseHistory()
            var hidden=0,overlap=0,blocked=0,clearance:Float=1000
            for frame in 0..<132 {
                if frame%3==0 {previous=a;a.step()}
                let f=Float(frame%3)/3
                let w=a.interpolated(from:previous,f)
                let dog=w.people[id],mesh=Mesh(instanced:true)
                mesh.poseHistory=history;mesh.inspectIndex=id;mesh.closePortrait=true
                mesh.priorFooting=legacy
                mesh.life(w,f,pivot.eye)
                var c=pivot
                c.center=Study.value(mesh.faceCenter)
                let camera=observer.view(c,w,id,mesh,w.seconds+(f-1)*0.1)
                let origin=camera.eye,axis=normalize(c.center-origin)
                let clip=observer.clearance(dog,camera.radius)
                let matrix=camera.vp(aspect,clearance:clip)
                let near=max(clip,matrix.columns.3.z/matrix.columns.2.z)
                let points=mesh.contactMarks
                Study.require(points.count==3 && dog.species==1)
                let nose=points[2],probe=points.map{$0-origin}
                var mask=0,close:Float=1
                // Project onto the triangle if inside, otherwise the nearest edge.
                func segment(_ v:V,_ d:V)->Float {
                    length_squared(v+d*sat(-dot(v,d)/max(1e-15,length_squared(d))))
                }
                for range in mesh.passers {
                    for j in stride(from:range.lowerBound,to:range.upperBound,by:3) {
                        let p=mesh.v[Int(mesh.i[j])].p.xyz
                        if distance_squared(p,nose)>0.9 {continue}
                        let e=mesh.v[Int(mesh.i[j+1])].p.xyz-p
                        let g=mesh.v[Int(mesh.i[j+2])].p.xyz-p
                        let d=p-nose
                        let n=cross(e,g),l=length_squared(n)
                        if l<1e-16 {continue}
                        let side=d+e
                        if dot(n,cross(e,d))<=0 && dot(n,cross(d,g))<=0 && dot(n,cross(g-e,side))<=0 {
                            let h=dot(n,d)
                            close=min(close,h*h/l)
                        } else {
                            close=min(close,segment(d,e),segment(d,g),segment(side,g-e))
                        }
                        for k in 0..<3 where (mask & (1<<k))==0 {
                            let line=probe[k],lateral=dot(n,line)
                            if abs(lateral)<1e-10 {continue}
                            let alpha=dot(n,p-origin)/lateral
                            if alpha>=1 || dot(line,axis)*alpha<near {continue}
                            let q=origin+alpha*line-p
                            if dot(n,cross(e,q))>=0 && dot(n,cross(q,g))>=0 && dot(n,cross(g-e,q-e))>=0 {
                                mask |= (1<<k)
                            }
                        }
                    }
                }
                if mask != 0 {hidden+=1}
                if mask==7 {blocked+=1}
                let gap=sqrt(close)-0.025*dog.animalScale(w.petTime)
                if gap<0 {overlap+=1}
                clearance=min(clearance,gap)
            }
            if legacy {Study.require(hidden>0 && overlap>0)}
            else {Study.require(hidden==0 && overlap==0 && clearance>0.020)}
            print("bottleneck prior",legacy,"frames",132,"at least one eye or nose hidden",hidden,
                  "all hidden",blocked,"nose contact",overlap,"gap mm",clearance*1000)
        }
    }
    // Skim water with the fingertips, not with the sleeve. Include both
    // approaches across the rim and the entire hand-opening interval.
    static func textileTest() {
        // Function constants in the mesh pipeline assume every index
        // in a submitted range uses its declared material. The camera
        // can change which of these ranges is substituted at any time.
        var fabric=0,posed=0,buttons=0,linings=0
        for modern in [true,false] {
            var family=Lineage(rng:RNG(seed:3522))
            for id in 0..<6 {
                _=family.register(0,0,"来訪")
                for age in [8,27,74] {
                    var person=family.members[id]
                    person.born = -age*yearTicks
                    for k in 0..<8 {
                        let speed:Float=k==0 ? 0:1.08
                        let step=Float(k)*tau/8
                        var a=Person(species:0,p:.zero,goal:P(1,0),identity:id)
                        a.pace=speed;a.gait=step
                        let m=Mesh(instanced:true,strands:true)
                        m.pose(pos(.zero),step)
                        m.human(a,id,modern,48.8+step,true,person,0)
                        Study.require(m.bolts.isEmpty)
                        let serial=Mesh(instanced:true,strands:true)
                        serial.serialFace=true
                        serial.pose(pos(.zero),step)
                        serial.human(a,id,modern,48.8+step,true,person,0)
                        let same=m.v.withUnsafeBytes { lhs in serial.v.withUnsafeBytes { rhs in
                            lhs.elementsEqual(rhs)
                        }}
                        Study.require(same && m.i==serial.i,"pose changed with the number of face stripes")
                        var previous=0,count=0
                        var tags=Set<Int>()
                        for piece in m.patches {
                            let first=piece.range.lowerBound,last=piece.range.upperBound
                            Study.require(first>=previous && first%3==0 && last%3==0 && last<=m.i.count)
                            previous=last
                            tags.insert(piece.kind)
                            guard piece.kind==33 else {continue}
                            var reach:Float=0
                            for idx in m.i[piece.range] {
                                let v=m.v[Int(idx)]
                                Study.require(Int(v.n.w+0.5)==33 && length_squared(v.n.xyz).isFinite)
                                let d=distance_squared(piece.center,v.p.xyz)
                                Study.require(d.isFinite)
                                reach=max(reach,d)
                            }
                            Study.require(reach<=0.251*piece.width*piece.width)
                            fabric+=piece.range.count/3
                            count+=1
                        }
                        Study.require(count==5 && tags==[30,31,33,118])
                        let eyes=Study.value(m.patches.first{$0.kind==30})
                        Study.require(eyes.range.count==Eyelid.rings*Eyelid.sectors*12)
                        for index in m.i[eyes.range] {
                            let v=m.v[Int(index)]
                            Study.require(v.n.w==30 && length_squared(v.n.xyz)>0.05)
                            Study.require(length_squared(v.c.xyz)>0.05 && distance(eyes.center,v.p.xyz)<eyes.width*0.5)
                        }
                        let studs=m.parts.filter{$0.shape == .fastener}
                        Study.require(studs.count==(modern ? Outfit(id,age,modern,false).worker ? 7:2:0))
                        for piece in studs {
                            let q=piece.transform
                            let volume=dot(cross(q.x.xyz,q.y.xyz),q.z.xyz)
                            Study.require(volume.isFinite && volume>0.02)
                        }
                        buttons+=studs.count
                        linings+=count
                        posed+=1
                    }
                }
            }
        }
        print("stats face-serial",posed,"poses identical")
        print("stats tailoring",posed,"poses",linings,"groups",fabric,"faces",buttons,"buttons")
    }
    static func shoeTest(){
        // Verify performance at the skin rather than by ankle height. A
        // longitudinally moving lab fixture, with the same stride as World.
        for modern in [false,true] {
            let form:Piece=modern ? .leatherBoot:.tabi
            for l in 0...3 {
                let mesh=form.shape(l)
                let p=mesh.v.map{$0.p.xyz}
                Study.require(!p.isEmpty && p.allSatisfy{length_squared($0).isFinite && length($0)<0.226})
                Study.require(mesh.v.allSatisfy{length_squared($0.n.xyz).isFinite && length_squared($0.n.xyz)>0.73})
                let low=p.filter{$0.y<0.05}
                var minGap:Float=1,maxGap:Float = -1
                var slide:Float=0,clear:Float=1
                var landings=0
                let field=P(8.4,0)
                let elevation=Paving.height(field,modern,nil)
                for k in 0...120 {
                    let angle=Float(k)/120*tau+0.25*tau
                    let base=V(field.x,elevation,field.y)
                    let f=ShoeStep(base,east,south,nil,modern,1,0,.zero,1,angle,1,false,true)
                    guard f.phase<0.608 || f.phase>0.653 && f.phase<0.928 else {continue}
                    let offset=f.sole
                    let heading=V(f.lateral.y,f.normal.y,f.forward.y)
                    var lo:Float=1,contact=V.zero
                    for q in low {
                        let height=offset.y+dot(q,heading)
                        if height<lo {lo=height;contact=q}
                    }
                    if f.phase>0.653 {
                        clear=min(clear,lo)
                        continue
                    }
                    minGap=min(minGap,lo);maxGap=max(maxGap,lo)
                    landings+=1
                    let dt:Float=0.001
                    let next=ShoeStep(base,east,south,nil,modern,1,0,.zero,1,angle+5.24*dt,1,false,true)
                    let origin=next.sole.z-offset.z+dt
                    let delta=V(next.lateral.z-f.lateral.z,next.normal.z-f.normal.z,next.forward.z-f.forward.z)
                    slide=max(slide,abs(origin+dot(delta,contact))/dt)
                }
                print("stats shoes",form,l,"triangles",mesh.i.count/3,"stance",landings,"gap mm",minGap*1000,maxGap*1000,
                      "clear mm",clear*1000,"max contact drift %",slide*100)
                let limit:Float=l>=2 ? 0.00005:0.0006
                Study.require(landings>70 && clear>0.012 && minGap > -limit && maxGap<limit)
                Study.require(slide<(l>=2 ? 0.001:0.004))
            }
            // Trace a contact hull along the same lane as --shoe-step.
            // Project low sole vertices into 4 mm longitudinal bins. Keep
            // both edges so rolled toes and crossfall can affect clearance.
            var hull=[V]()
            let surface=form.shape(3).v.map{$0.p.xyz}.filter{$0.y<0.031}
            for b in -21...52 {
                let section=surface.filter{Int(floor($0.z*250))==b}
                if let p=section.min(by:{$0.y<$1.y}) {hull.append(p)}
                if let p=section.min(by:{$0.x+2*$0.y<$1.x+2*$1.y}) {hull.append(p)}
                if let p=section.max(by:{$0.x-2*$0.y<$1.x-2*$1.y}) {hull.append(p)}
            }
            for age in [4,12,27,74] {
                var family=Lineage(rng:RNG(seed:3522))
                let id=family.register(0,0,"来訪")
                family.members[id].born = -age*yearTicks
                let size=family.members[id].stature(0)
                let youth=1-smooth(0,16,Float(age))
                let dims=V(1+youth*0.084,1-youth*0.155,1+youth*0.084)
                let right=south,forward = -east
                var count=0,penetration:Float=1,height:Float = -1
                for frame in 0..<132 {
                    let d=Float(frame)/30*1.08*sqrt(size)
                    let p=P(12.05-d,0.04)
                    let base=V(p.x,Paving.height(p,modern,nil),p.y)
                    for side:Float in [-1,1] {
                        let f=ShoeStep(base,right,forward,nil,modern,size,youth,.zero,side,5.24*d/size,1,false)
                        if f.phase>ShoeStep.leave {continue}
                        var gap:Float=2
                        for q in hull {
                            let a=f.sole+f.lateral*(q.x*side)+f.normal*q.y+f.forward*q.z
                            let v=a*dims*size
                            let pos=base+right*v.x+up*v.y+forward*v.z
                            gap=min(gap,pos.y-Paving.height(P(pos.x,pos.z),modern,nil))
                        }
                        count+=1
                        penetration=min(penetration,gap);height=max(height,gap)
                    }
                }
                Study.require(count>150 && penetration > -0.0008 && height<0.0012)
                print("stats lane",form,age,count,"extremes mm",penetration*1000,height*1000)
            }
        }
    }
    static func cuffTest(){
        let w=World()
        var family=Lineage(rng:RNG(seed:3522))
        for _ in 0..<4 {_=family.register(w.familyTime,0,"来訪")}
        let station=V(0,0.075,0.46)
        for id in [0,1] {for age in [12,27,74] {
            var member=family.members[id];member.born=w.familyTime-yearTicks*age
            var a=Person(species:0,p:.zero,goal:.zero,identity:id)
            a.intent="水飲み"
            var low:Float=10,deep:Float=0,peak:Float=0,worst:Float=0
            var lowFrame=0,deepFrame=0,maxFrame=0,edgeFrame=0
            var garb=V(repeating:1000),when=SIMD3<Int32>(repeating:0)
            for frame in 0...165 {
                let sub=Float(frame%3)/3
                var cup=BowlVisit(key:"cup",slot:.zero,start:0,cupReturn:true)
                cup.hold=min(32,frame/3+1);cup.height=0.075
                if frame>=96 {cup.leaving=(frame-96)/3}
                a.atCup=cup
                let m=Mesh(instanced:true,strands:true)
                var hand=V.zero
                m.handTrace={side,_,_,wrist,_,_,_ in if side>0 {hand=wrist}}
                m.human(a,id,false,48.8+Float(frame)/30,true,member,w.familyTime,nil,ConversationPose(),sub)
                let vessel=Study.value(m.parts.first{$0.shape == .yunomi}).transform
                let finger=Study.value(m.patches.last{$0.kind==118})
                let start=Int(Study.value(m.i[finger.range].min()))
                let s=member.stature(w.familyTime),youth=1-smooth(0,16,Float(age))
                hand.y-=min(hand.y,0.9)*0.155*youth
                hand.x*=1+youth*0.084;hand.z*=1+youth*0.084;hand*=s
                for j in 0..<(start+1669) {
                    let vertex=m.v[j],p=vertex.p.xyz,delta=p-station
                    let r=length(P(delta.x,delta.z))
                    if j<start {
                        if r<0.174 && distance(hand,p)<0.18 && delta.y<low {
                            low=delta.y;lowFrame=frame
                        }
                        let k=vertex.n.w==33 ? 0:(vertex.n.w>33.12 && vertex.n.w<33.16) || vertex.n.w==9 ? 1:2
                        let q=p-vessel.anchor.xyz
                        let h=dot(q,vessel.y.xyz)/length_squared(vessel.y.xyz)
                        let dx=dot(q,vessel.x.xyz)/length_squared(vessel.x.xyz)
                        let dz=dot(q,vessel.z.xyz)/length_squared(vessel.z.xyz)
                        let gap=max(abs(h)-0.045,length(P(dx,dz))-Crockery.radius(min(0.044,max(-0.045,h))))
                        if gap<garb[k] {garb[k]=gap;when[k]=Int32(frame)}
                        continue
                    }
                    if r>0.157 && r<0.174 && 0.012-delta.y>worst {worst=0.012-delta.y;edgeFrame=frame}
                    let d=p-vessel.anchor.xyz
                    let h=dot(d,vessel.y.xyz)/length_squared(vessel.y.xyz)
                    if h > -0.045 && h<0.045 {
                        let dx=dot(d,vessel.x.xyz)/length_squared(vessel.x.xyz)
                        let dz=dot(d,vessel.z.xyz)/length_squared(vessel.z.xyz)
                        let breach=Crockery.radius(h)-length(P(dx,dz))
                        if breach>deep {deep=breach;deepFrame=frame}
                    }
                    if r<0.157 && -delta.y>peak {peak = -delta.y;maxFrame=frame}
                }
            }
            print("separation",id,age,"trousers cuff other mm",garb*1000,when)
            print("cuff",id,age,"low",low*1000,lowFrame,"hand",peak*1000,maxFrame,
                  "ceramic",deep*1000,deepFrame,"wood",worst*1000,edgeFrame)
            Study.require(garb.x>0.002 && garb.y>0.002)
            Study.require(low>0.005 && low<0.12 && deep<0.0005 && worst<0.0001)
        }}
    }
    // Compare skin with the cup profile in the neutral hand scale.
    // One gap per distal pad, separate from contact at the palm and rim.
    static func graspTest() {
        let visit=World()
        var family=Lineage(rng:RNG(seed:3522))
        for _ in 0..<4 {_=family.register(visit.familyTime,0,"来訪")}
        var count=0
        var worst:Float=0,shallow:Float=0
        let reference=Surface.get("maleHand")
        for id in [0,1] {for age in [12,27,74] {
            var person=Person(species:0,p:.zero,goal:.zero,identity:id)
            person.intent="水飲み"
            var member=family.members[id];member.born=visit.familyTime-yearTicks*age
            let scale=member.stature(visit.familyTime),youth=1-smooth(0,16,Float(age))
            let youthScale=V(1+youth*0.084,1-youth*0.155,1+youth*0.084)
            var worstContact:Float=0
            for frame in [26,28,33,38,39,40,42,44,46,48,50,52,61,73,81] {
                let hold=frame/3+1,sub=Float(frame%3)/3
                var cup=BowlVisit(key:"cup",slot:.zero,start:0,cupReturn:true)
                cup.hold=hold
                person.atCup=cup
                let mesh=Mesh(strands:true)
                var center=V.zero,tip:Float=0
                mesh.handTrace={s,_,_,_,o,t,_ in if s>0 {center=Study.value(o);tip=t}}
                mesh.human(person,id,false,48.8+Float(frame)/30,true,member,visit.familyTime,nil,ConversationPose(),sub)
                let axis=normalize(V(0,1,-0.70*tip))
                let hand=Study.value(mesh.patches.last{$0.kind==118})
                let first=Int(Study.value(mesh.i[hand.range].min()))
                var contacts=Array(repeating:Float(100),count:6)
                var deepest:Float=0,deepIndex=0
                for j in 0..<1669 {
                    let vert=mesh.v[j+first]
                    var q=vert.p.xyz/scale
                    q=V(q.x/youthScale.x,min(q.y/youthScale.y,q.y+0.9*youth*0.155),q.z/youthScale.z)
                    let d=q-center
                    let h=dot(d,axis)
                    guard h > -0.045 && h<0.045 else {continue}
                    let r=length(d-h*axis)
                    let wall:Float=h<0.03 ? 0.034+(h+0.045)*(0.014/0.075):h<0.036 ? 0.048+(h-0.03)/6:0.049+(h-0.036)*0.25
                    let gap=(r-wall)*1000
                    if -gap>deepest {deepest = -gap;deepIndex=j}
                    let rest=reference.vertices[j].p.xyz*880
                    var k=j<768 ? j/192:j<890 ? 4:5
                    if k==4 && 0.705*rest.x-0.709*rest.y<=87 {k=5}
                    if k<4 && -rest.y<=Float([129,136,124,109][k]) {k=5}
                    contacts[k]=min(contacts[k],abs(gap))
                }
                count+=1
                let nearest=contacts.prefix(5).max() ?? 300
                worstContact=max(worstContact,nearest);worst=max(worst,deepest)
                if frame==26 || deepest>0.5 || nearest>1 {
                    print("grasp",id,age,frame,deepest,deepIndex,contacts)
                }
            }
            shallow=max(shallow,worstContact)
        }}
        print("grasp summary",count,"penetration mm",worst,"gap mm",shallow)
        Study.require(count==90 && worst<0.5 && shallow<1)
    }
    static func ciliaTest(_ write:Bool,_ varied:Bool=false)throws {
        let now=World().familyTime
        var family=Lineage(rng:RNG(seed:varied ? 6281:3522))
        for _ in 0..<(varied ? 24:12) {_=family.register(now,0,"来訪")}
        // A near-complete blink was flattening the outer corner during
        // a vertical saccade, especially just before the lids meet.
        let sweep=[-120,-78,-61,-49,-42,-33,-28,-17,-9,7,40,69,85,104,132,152]
        let dense=Set(sweep+Array(-24...2)+Array(34...65)).sorted()
        var samples=0,poses=0
        var drift:Float=0,caliber=P(1000,0)
        var areas=[Float](repeating:100,count:4),seen=[Int](repeating:0,count:4)
        var reversed=[Int](repeating:0,count:4),crushed=[Int](repeating:0,count:4)
        for id in family.members.indices {
            let actor=Person(species:0,p:.zero,goal:.zero,identity:id)
            var member=family.members[id]
            let female=member.female
            let bed=female ? LashBed.woman:LashBed.man
            let face=Surface.get(female ? "female":"male")
            var pose=ConversationPose()
            pose.engaged=true
            let blink=Study.value((0...6600).first{EyeMotion(Float($0)*0.001,id,pose,nil).blink>=0.999})
            Study.require(bed.roots.count==(female ? 414:366))
            for age in [4,12,29,74] {
                member.born=now-yearTicks*age
                let steps=varied ? (age==29 ? dense:sweep):[-999,-71,-41,-30,0,40,85]
                for delta in steps {
                    let t=delta == -999 ? 0:Float(blink+delta)*0.001
                    pose.yaw=0.862*sin(t*1.37)
                    pose.pitch=0.181*sin(t*5.234)
                    pose.warmth=delta == 85 ? 0.95:0
                    if varied {
                        pose.warmth=id % 3 == 1 ? 0.97:id % 3 == 0 ? 0.62:0
                        pose.concern=id % 3 == 2 ? 0.87:0
                        pose.brow=0.00079*Float(id % 5)
                        pose.gaze.y=id % 2 == 0 ? 0.0012:-0.0037
                    }
                    let mesh=Mesh(instanced:true,strands:true)
                    mesh.human(actor,id,true,t,true,member,now,nil,pose)
                    let patch=Study.value(mesh.patches.first{$0.guideCount>0})
                    let first=patch.guideStart-face.vertices.count
                    let eye=patch.roots.upperBound
                    let left=mesh.v[eye],right=mesh.v[eye+Eyelid.vertices]
                    let origin=(left.p.xyz+right.p.xyz)*0.5
                    let u=normalize(right.p.xyz-left.p.xyz)
                    let v=normalize(cross(left.c.xyz,u))
                    let axes=simd_float3x3(columns:(u,v,cross(u,v))).transpose
                    // The globe may cover a fold in front view but expose it
                    // as the head turns. Test both rims in triangle space.
                    for t in stride(from:0,to:face.indices.count,by:3) {
                        let i=Int(face.indices[t])
                        let center=face.vertices[i].p.xyz
                        if abs(abs(center.x)-0.032)>0.021 || abs(center.y)>0.014 || center.z<0.003 {continue}
                        let j=Int(face.indices[t+1]),k=Int(face.indices[t+2])
                        let a=face.vertices[i],b=face.vertices[j],c=face.vertices[k]
                        let n=a.n.xyz+b.n.xyz+c.n.xyz
                        if n.z<=0 {continue}
                        let raw=cross(b.p.xyz-a.p.xyz,c.p.xyz-a.p.xyz)
                        let area=length(raw)
                        if area<1e-11 || dot(raw,n)<0.574*area*length(n) {continue}
                        let p=mesh.v[first+i],q=mesh.v[first+j],r=mesh.v[first+k]
                        let normal=p.n.xyz+q.n.xyz+r.n.xyz
                        let posed=cross(q.p.xyz-p.p.xyz,r.p.xyz-p.p.xyz)
                        let factor=length(posed)/area
                        let nasal=abs(a.p.x+b.p.x+c.p.x)<0.0948
                        let cell=(female ? 2:0)+(nasal ? 1:0)
                        areas[cell]=min(areas[cell],factor)
                        if factor<0.07 {crushed[cell]+=1}
                        if dot(posed,normal)<=0 {reversed[cell]+=1}
                        seen[cell]+=1
                    }
                    var points=[F]()
                    Study.require(patch.cilia.count==bed.roots.count*4)
                    let start=patch.guideStart+patch.cilia.lowerBound
                    Study.require(start>eye && start+patch.cilia.count<=mesh.v.count)
                    for (j,site) in bed.roots.enumerated() {
                        let w=site.weights,k=start+j*4
                        let a=mesh.v[first+site.a],b=mesh.v[first+site.b],c=mesh.v[first+site.c]
                        let target=a.p.xyz*w.x+b.p.xyz*w.y+c.p.xyz*w.z
                        let n=normalize(a.n.xyz*w.x+b.n.xyz*w.y+c.n.xyz*w.z)
                        let root=mesh.v[k],width=root.c.w*2000000
                        let tip=mesh.v[k+3].p.xyz
                        let reach=distance(tip,root.p.xyz)*1000
                        Study.require(width.isFinite && reach>1 && reach<11)
                        caliber=P(min(caliber.x,width),max(caliber.y,width))
                        drift=max(drift,distance(target-n*0.000115,root.p.xyz)*1000)
                        if write {
                            for h in 0..<4 {
                                let p=axes*(mesh.v[k+h].p.xyz-origin)*1000
                                points.append(F(p,[width,site.side,site.lower ? Float(1):0,site.x][h]))
                            }
                        }
                        samples+=1
                    }
                    if write && (age==29 && (delta == -999 || id<2)) {
                        // The exposed part of each curve depends on the posed
                        // lid, not just the anchor. Export the two in one frame.
                        let skin=URL(fileURLWithPath:"orbit-\(id)-\(delta).bin")
                        var patchPoints=[F]()
                        for j in face.vertices.indices {
                            let point=mesh.v[first+j]
                            patchPoints.append(F(axes*(point.p.xyz-origin)*1000,0))
                            patchPoints.append(F(axes*point.n.xyz,0))
                        }
                        try patchPoints.withUnsafeBytes{try Data($0).write(to:skin,options:.withoutOverwriting)}
                        let path=URL(fileURLWithPath:"lashes-\(id)-\(delta).bin")
                        try points.withUnsafeBytes{try Data($0).write(to:path,options:.withoutOverwriting)}
                    }
                    poses+=1
                }
            }
        }
        print("skin around lids",seen,"reversed",reversed,"crushed",crushed,"min area fraction",areas)
        Study.require(seen.allSatisfy{$0>300000} && reversed.allSatisfy{$0==0} && crushed.allSatisfy{$0==0})
        print("lid poses",poses,"fibres",samples,"root drift mm",drift,"diameter µm",caliber)
        let expected=varied ? 24*(sweep.count*3+dense.count):336
        Study.require(poses==expected && drift<0.001 && caliber.x>12 && caliber.y<145)
    }
    static func lashTest() {
        let w=World()
        var kin=Lineage(rng:RNG(seed:3522))
        for _ in 0..<4 {_=kin.register(w.familyTime,0,"来訪")}
        var samples=0,views=0
        var low:Float=100,high:Float=0,shortest:Float=100,longest:Float=0
        for id in 0..<4 {
            let first=Study.value((0...6600).first{EyeMotion(Float($0)*0.001,id,ConversationPose(),nil).blink>=0.9999})
            let p=Person(species:0,p:.zero,goal:.zero,identity:id)
            var person=kin.members[id]
            let line=person.female ? LashLine.woman:LashLine.man
            Study.require(line.anchors.count==231)
            for age in [4,12,27,74] {
                person.born=w.familyTime-yearTicks*age
                for delta in [-107,-82,-65,-41,-24,0,12,66,91,119,149,190] {
                    let mesh=Mesh(instanced:true,strands:true)
                    var pose=ConversationPose()
                    pose.looking=true;pose.yaw=0.85*sin(Float(delta)*0.024)
                    pose.pitch=0.143*cos(Float(delta)*0.009)
                    mesh.pose(V(2,0.7,3),0.73)
                    mesh.human(p,id,true,Float(first+delta)*0.001,true,person,w.familyTime,nil,pose)
                    let patch=Study.value(mesh.patches.first{$0.guideCount>0})
                    let firstLid=patch.guideStart,skin=firstLid-line.first
                    func center(_ index:Int)->V {
                        (mesh.v[index].p.xyz+mesh.v[index+1].p.xyz+mesh.v[index+2].p.xyz)/3
                    }
                    let eyebrows=person.female ? BrowLine.woman:BrowLine.man
                    Study.require(eyebrows.anchors.count==263)
                    for (i,b) in eyebrows.anchors.enumerated() {
                        let j=firstLid+12*i,w=b.weights
                        let u=mesh.v[skin+b.a].p.xyz,l=mesh.v[skin+b.b].p.xyz,r=mesh.v[skin+b.c].p.xyz
                        func triplet(_ k:Int)->V {
                            V(mesh.v[k].c.w,mesh.v[k+1].c.w,mesh.v[k+2].c.w)
                        }
                        let point=triplet(j),n=triplet(j+3),axis=triplet(j+6)
                        let target=u*w.x+l*w.y+r*w.z
                        Study.require(distance(point,target)<0.000006)
                        Study.require(abs(dot(n,axis))<0.0001 && abs(length(n)-1)+abs(length(axis)-1)<0.0001)
                        Study.require(abs(mesh.v[j+9].c.w)>7 && abs(mesh.v[j+9].c.w)<56)
                        Study.require(mesh.v[j+10].c.w>0.40 && mesh.v[j+10].c.w<1.28)
                    }
                    for (i,anchor) in line.anchors.enumerated() {
                        let a=mesh.v[skin+anchor.a],b=mesh.v[skin+anchor.b],u=anchor.u
                        let root=center(firstLid+5235+3*i),tip=center(firstLid+3156+9*i+6)
                        let displacement=(a.p.xyz*(1-u)+b.p.xyz*u-root)*1000
                        let n=normalize(a.n.xyz*(1-u)+b.n.xyz*u)
                        let inset=dot(displacement,n)
                        let size=distance(root,tip)*1000
                        Study.require(inset.isFinite && size.isFinite)
                        low=min(low,inset);high=max(inset,high)
                        shortest=min(shortest,size);longest=max(longest,size)
                        samples+=1
                    }
                    views+=1
                }
            }
        }
        print("eyebrows",263*views,"roots on forehead")
        print("eyelashes",views,samples,"root inset mm",low,high,"chord mm",shortest,longest)
        Study.require(views==192 && low>0 && high<0.22 && shortest>0.58 && longest<15)
    }
    static func firstHairTest() {
        let now=World().familyTime
        var family=Lineage(rng:RNG(seed:3522))
        for _ in 0..<12 {_=family.register(now,0,"来訪")}
        var poses=0,roots=0
        var worst:Float=0,maxDrift:Float=0
        for id in family.members.indices {
            var member=family.members[id]
            let name=member.female ? "female":"male"
            let head=Surface.get(name)
            let hair=Surface.get(name+"Down"),distant=Surface.get(name+"DownLow")
            let guides=3680
            Study.require(hair.hairGuides==guides && distant.hairGuides==0)
            Study.require(hair.vertices.count==guides*14 && distant.vertices.count==guides*14/8)
            Study.require(hair.indices.count==36*guides && distant.indices.count==36*guides/8)
            for j in 0..<guides {
                let root=hair.vertices[j*14],tip=hair.vertices[j*14+12]
                Study.require(root.n.w==38 && tip.n.w>38 && tip.n.w<38.016)
            }
            let person=Person(species:0,p:.zero,goal:.zero,identity:id)
            for age in 0..<4 {for k in -1...1 {
                var turn=ConversationPose()
                member.born=now-yearTicks*age
                turn.engaged=true;turn.yaw=Float(k)*0.49;turn.pitch=Float(k)*0.161
                func body(_ near:Bool)->Mesh {
                    let m=Mesh(instanced:true,strands:true)
                    m.fineRoots=true
                    m.human(person,id,true,0,near,member,now,nil,turn)
                    validate(m)
                    return m
                }
                let close=body(true),far=body(false)
                let cm=Study.value(close.v.firstIndex{$0.n.w==38}),fm=Study.value(far.v.firstIndex{$0.n.w==38})
                let patch=Study.value(close.patches.first{$0.guideCount>0})
                Study.require(patch.roots.lowerBound==cm && patch.roots.count==14*guides)
                Study.require(close.v[patch.roots.upperBound].n.w==30 && far.v[fm+distant.vertices.count].n.w==30)
                for j in 0..<(guides/8) {for i in 0..<14 {
                    let p=close.v[cm+8*j*14+i]
                    let q=far.v[fm+j*14+i]
                    Study.require(p.n.w==38 && q.n.w==38 && p.c==q.c)
                    maxDrift=max(maxDrift,distance(p.p.xyz,q.p.xyz))
                    roots+=1
                }}
                poses+=1
                if k != 0 {continue}
                let skin=Study.value(close.v.firstIndex{abs($0.n.w-31)<0.24})
                var nose:Float = -1,lip:Float = -1,brow:Float = -1
                for i in head.vertices.indices {
                    let rest=head.vertices[i].p.xyz
                    if rest.z<0.003 || abs(rest.x)>0.010 {continue}
                    let z=close.v[skin+i].p.z
                    if rest.y > -0.052 && rest.y < -0.019 {nose=max(nose,z)}
                    if rest.y < -0.059 && rest.y > -0.090 {lip=max(lip,z)}
                    if rest.y>0.006 && rest.y<0.026 {brow=max(brow,z)}
                }
                worst=max(worst,lip-nose)
                if id<2 {print("profile",id,age,"mm nose above lip",1000*(nose-lip),"above brow",1000*(nose-brow))}
            }}
        }
        print("first hair",poses,"guide pairs",roots,"max drift mm",1000*maxDrift,"lip excess mm",1000*worst)
        Study.require(maxDrift<0.000006 && worst<0.0002 && poses==144)
    }
    // Cast parallel rays from both sides of the posed head through the
    // bob. Measure the exposed rim, excluding the ear canal and the cheek.
    // Both surfaces are solid triangles, so a handful of opaque fibres
    // crossing a gap cannot make this check pass.
    static func depth(_ target:inout [Float],_ a:V,_ b:V,_ c:V,_ width:Int) {
        let p=P(a.y,a.z),u=P(b.y,b.z)-p,v=P(c.y,c.z)-p
        let area=u.x*v.y-u.y*v.x
        if abs(area)<0.0001 {return}
        let lo=simd_max(P.zero,simd_min(p,simd_min(p+u,p+v)))
        let hi=simd_min(P(repeating:Float(width-1)),simd_max(p,simd_max(p+u,p+v)))
        let x0=Int(ceil(lo.x)),x1=Int(floor(hi.x))
        let y0=Int(ceil(lo.y)),y1=Int(floor(hi.y))
        if x1<x0 || y1<y0 {return}
        for y in y0...y1 {
            for x in x0...x1 {
                let s=P(Float(x),Float(y))-p
                let t=(s.x*v.y-s.y*v.x)/area,r=(s.y*u.x-s.x*u.y)/area
                if t < -0.00001 || r < -0.00001 || t+r>1.00001 {continue}
                let i=x+width*y
                target[i]=max(target[i],a.x+(b.x-a.x)*t+(c.x-a.x)*r)
            }
        }
    }

    static func pinnaTest(_ yaw:Float?=nil) {
        let now=World().familyTime
        var family=Lineage(rng:RNG(seed:3522))
        for _ in 0..<12 {_=family.register(now,0,"来訪")}
        let raw=Surface.get("female")
        let width=288
        var total=0,bad=0,worst:Float=999,frames=0
        for id in [3,5,6,9] {
            let p=Person(species:0,p:.zero,goal:.zero,identity:id)
            var person=family.members[id]
            Study.require(person.female && ((id+(id>>2)) & 2) != 0)
            let hair=Surface.get("femaleComb")
            let count=hair.indices.count-36*hair.hairGuides
            for age in [4,12,29,67,85] {
                person.born=now-yearTicks*age
                for k in 0..<6 {
                    let time=Float(k)*0.719
                    let m=Mesh(instanced:true,strands:true)
                    m.fineRoots=true
                    var turn=ConversationPose()
                    turn.engaged=true
                    turn.yaw=0.95*sin(time*1.7)
                    turn.pitch=0.212*sin(time*3.1)
                    m.human(p,id,true,time,true,person,now,nil,turn)
                    let first=Study.value(m.v.firstIndex{$0.n.w==38})
                    let eye=Study.value(m.v.firstIndex{$0.n.w==30})
                    let pole=m.v[eye],right=m.v[eye+Eyelid.vertices]
                    let pivot=(pole.p.xyz+right.p.xyz)*0.5
                    let horizontal=normalize(right.p.xyz-pole.p.xyz)
                    let upAxis=normalize(cross(pole.c.xyz,horizontal))
                    let toLocal=simd_float3x3(columns:(horizontal,upAxis,cross(horizontal,upAxis))).transpose
                    func local(_ i:Int)->V {
                        let q=toLocal*(m.v[i].p.xyz-pivot)
                        return V(q.x*1000,q.y*2000+164,q.z*2000+302)
                    }
                    let vertices=(first..<(first+hair.vertices.count-14*hair.hairGuides)).map(local)
                    let base=Study.value(m.v.firstIndex{abs($0.n.w-31)<0.24})
                    for sign:Float in [-1,1] {
                        var ear=[Float](repeating:0,count:width*width)
                        var cover=ear
                        let mirror=V(sign,1,1)
                        let s=sin(yaw ?? 0),c=cos(yaw ?? 0)
                        // The existing ear test casts strictly from the
                        // side. A projecting lobe also needs a frontal
                        // and oblique coverage test. Keep half-mm cells.
                        func project(_ a:V)->V {
                            if yaw==nil {return a}
                            let z=(a.z-302)*0.5
                            return V(156+s*a.x+c*z,a.y,16+2*(c*a.x-s*z))
                        }
                        for i in stride(from:0,to:raw.indices.count,by:3) {
                            let a=Int(raw.indices[i]),b=Int(raw.indices[i+1]),c=Int(raw.indices[i+2])
                            if min(sign*raw.vertices[a].p.x,sign*raw.vertices[b].p.x,sign*raw.vertices[c].p.x)<=0.070 {continue}
                            depth(&ear,project(mirror*local(base+a)),project(mirror*local(base+b)),project(mirror*local(base+c)),width)
                        }
                        for i in stride(from:0,to:count,by:3) {
                            let a=vertices[Int(hair.indices[i])]*mirror
                            if a.x<41 {continue}
                            let b=vertices[Int(hair.indices[i+1])]*mirror,c=vertices[Int(hair.indices[i+2])]*mirror
                            depth(&cover,project(a),project(b),project(c),width)
                        }
                        var n=0,clear:Float=999
                        for i in ear.indices where ear[i]>1 {
                            let gap=cover[i]-ear[i]
                            clear=min(clear,gap)
                            n+=1
                            if gap<=0 {
                                bad+=1
                                if bad<50 {
                                    let z0=yaw==nil ? 302:16
                                    print("exposed",id,age,k,sign,ear[i],Float(i%width-164)/2,Float(i/width-z0)/2,cover[i])
                                }
                            }
                        }
                        if clear<=0 || n<100 {print("ear",id,sign,age,k,n,clear)}
                        total+=n
                        frames+=1
                        worst=min(worst,clear)
                    }
                }
            }
        }
        print("bob",frames,"ear projections at 0.5 mm",total,"rays",bad,"visible, clearance mm",worst)
        if let yaw {
            print("front",yaw,frames,total,bad,worst)
            Study.require(frames==240 && total>750000 && bad==0 && worst>1)
            return
        }
        Study.require(frames==240 && total>2200000 && bad==0 && worst>1)
    }
    // All solid locks have the same centreline at both distances.
    // Sample their two boundary curves before and after posing. The
    // small loose strips are only emitted for a close observer.
    static func combTest() {
        let w=World()
        var family=Lineage(rng:RNG(seed:3522))
        for _ in 0..<4 {_=family.register(w.familyTime,0,"来訪")}
        var n=0,poses=0
        var delta:Float=0,bend:Float=0
        for id in 0..<4 {
            let p=Person(species:0,p:.zero,goal:.zero,identity:id)
            var person=family.members[id]
            let spring=id<2
            let name=(person.female ? "female":"male")+(spring ? "Spring":"Comb")
            let tied=spring && person.female
            let crown=spring && !person.female ? 129:114
            let fringe=spring == person.female ? 53:63
            let count=crown+fringe+(person.female ? (spring ? 32:87):24)
            let near=Surface.get(name),far=Surface.get(name+"Low")
            let a=36*192+(tied ? 97*67:0),b=10*57+(tied ? 43*25:0)
            // The bob has an additional underlying layer after the crown.
            let partition=person.female && !spring ? crown+fringe:count
            // Only the chignon scales into a knot at younger ages.
            let solid=near.vertices.dropLast(near.hairGuides*14)
            let guides=near.vertices.suffix(near.hairGuides*14)
            Study.require(solid.filter(Surface.coil).count==(tied ? 97*67:0))
            Study.require(guides.filter(Surface.coil).count==(tied ? 228*14:0))
            Study.require(far.vertices.filter(Surface.coil).count==(tied ? 43*25:0))
            Study.require(near.hairGuides>2000 && far.hairGuides==0)
            Study.require(far.vertices.count==b+count*21+(partition<count ? 19*51:0))
            for age in [4,12,27,74] {
                person.born=w.familyTime-yearTicks*age
                for k in -1...1 {
                    var turn=ConversationPose()
                    turn.looking=true;turn.yaw=Float(k)*0.61;turn.pitch=Float(k)*0.13
                    func body(_ level:Bool,_ roots:Bool)->Mesh {
                        let m=Mesh(instanced:true,strands:true)
                        m.fineRoots=roots
                        m.pose(V(4,0.57,-6),0.82)
                        m.human(p,id,true,2.32+Float(k)*1.02,level,person,w.familyTime,nil,turn)
                        validate(m)
                        return m
                    }
                    let hi=body(true,true),lo=body(false,false)
                    let x=Study.value(hi.v.firstIndex{$0.n.w==38})
                    let y=Study.value(lo.v.firstIndex{$0.n.w==38})
                    let patch=Study.value(hi.patches.first{$0.guideCount>0})
                    Study.require(patch.roots.count==14*near.hairGuides)
                    Study.require(patch.roots.upperBound==x+near.vertices.count)
                    Study.require(hi.v[patch.roots.upperBound].n.w==30)
                    Study.require(lo.v[y+far.vertices.count].n.w==30)
                    for j in 0..<count {
                        let high=x+a+76*j+(j<partition ? 0:19*109)
                        let low=y+b+21*j+(j<partition ? 0:19*51)
                        for r in 0..<7 {
                            for edge in 0...1 {
                                let u=hi.v[high+12*r+3*edge],v=lo.v[low+3*r+2*edge]
                                delta=max(delta,distance(u.p.xyz,v.p.xyz)*1000)
                                n+=1
                            }
                        }
                    }
                    if k==0 {
                        let fallback=body(true,false)
                        Study.require(fallback.v.count==hi.v.count && fallback.i.count==hi.i.count+near.hairGuides*36)
                        for i in patch.roots {
                            bend=max(bend,distance(hi.v[i].p.xyz,fallback.v[i].p.xyz)*1000)
                        }
                    }
                    poses+=1
                }
            }
            print("comb",name,"solids",count,"guide groups",near.hairGuides)
        }
        print("hair poses",poses,"paired points",n,"max mm",delta,"fallback mm",bend)
        Study.require(poses==48 && delta<0.04 && bend<0.005)
    }
    static func eaveTest() {
        let shapes:[Piece]=[.pantile,.eaveTile,.crownTile,.reedBundle,.reedEaves]
        var reach=[Piece:V]()
        for s in shapes {
            var radius=V.zero
            for level in 0...3 {
                let m=s.shape(level)
                validate(m)
                for vertex in m.v {
                    Study.require(abs(1-length(vertex.n.xyz))<1e-4)
                    radius=max(radius,abs(vertex.p.xyz))
                }
                print("eave",s,level,m.v.count,m.i.count/3,radius)
            }
            reach[s]=radius
        }
        var count=0
        var spare:Float=1
        for key in ["cabin","home"] {
            let m=sampleModel(key,true)
            for p in m.parts {
                guard let r=reach[p.shape] else {continue}
                count+=1
                let a=p.transform
                let bend:Float=(p.shape == .reedBundle || p.shape == .reedEaves) ? 0.034:0
                let scale=V(length(a.x.xyz),length(a.y.xyz),length(a.z.xyz))
                let extra=p.radius-(length(r*scale)+bend)
                spare=min(spare,extra)
            }
        }
        Study.require(count>650 && spare>=0)
        var low:Float=100,high:Float=0,forward:Float=1,relief:Float=0
        for level in 1...3 {
            let m=Mesh()
            m.tomoe(level,.zero)
            validate(m)
            for p in m.v {
                low=min(low,-1000*p.p.z)
                high=max(high,-1000*p.p.z)
                forward=min(forward,-p.n.z)
            }
            for k in stride(from:0,to:m.i.count,by:3) {
                let a=m.v[Int(m.i[k])].p.xyz
                let b=m.v[Int(m.i[k+1])].p.xyz
                let c=m.v[Int(m.i[k+2])].p.xyz
                let n=cross(b-a,c-a)
                Study.require(n.z<0)
                relief-=n.z*0.5
            }
        }
        Study.require(low<0 && high>5 && forward>0)
        print("roofs",count,"minimum margin",spare,"stamp mm",low,high,"forward",forward,"projected",relief)
        Study.require(abs(relief/(.pi*0.027*0.027*3)-1)<0.006)
    }

    static func littoralTest() {
        var shapes=[Mesh]()
        for level in 0...3 {
            let m=Piece.valve.shape(level)
            validate(m)
            var lo=V(repeating:Float.infinity),hi = -lo
            for p in m.v {
                lo=min(lo,p.p.xyz);hi=max(hi,p.p.xyz)
                Study.require(abs(length(p.n.xyz)-1)<0.0001 && p.n.w==219)
            }
            var alignment:Float=1
            var edges=[UInt64:Int]()
            func edge(_ a:UInt32,_ b:UInt32) {
                let key=UInt64(min(a,b))<<32 | UInt64(max(a,b))
                edges[key,default:0]+=a<b ? 1:-1
            }
            for j in stride(from:0,to:m.i.count,by:3) {
                let a=m.i[j],b=m.i[j+1],c=m.i[j+2]
                edge(a,b);edge(b,c);edge(c,a)
                let p=m.v[Int(a)].p.xyz
                let f=normalize(cross(m.v[Int(b)].p.xyz-p,m.v[Int(c)].p.xyz-p))
                for k in [a,b,c] {
                    let q=dot(f,m.v[Int(k)].n.xyz)
                    Study.require(q.isFinite)
                    alignment=min(alignment,q)
                }
            }
            print("valve",level,"vertices",m.v.count,"triangles",m.i.count/3,
                  "mm",(hi-lo)*1000,"winding",alignment)
            Study.require(alignment>0.12 && edges.values.allSatisfy{$0==0})
            Study.require(m.v.count+m.i.count/3==edges.count+2)
            Study.require(hi.x-lo.x>0.025 && hi.x-lo.x<0.0262)
            shapes.append(m)
        }
        var low:Float = -.infinity,high:Float = .infinity,edge:Float=0
        var clearance:Float=1,wet=0,empty=0,count=0
        var floor:Float = .infinity
        for seed:UInt64 in [81,111,4237,1822] {
            let m=Mesh(instanced:true)
            m.wrack(seed)
            validate(m)
            Study.require(m.parts.count>400)
            for (k,part) in m.parts.enumerated() {
                let pose=part.transform
                let point=pose.anchor.xyz
                let face=pose.y.y>0
                if point.y<0 {wet+=1}
                if !face {empty+=1}
                if k<Strand.look.count {
                    let loc=Strand.look[k]
                    let look=Strand.at(loc,k)
                    Study.require(distance(look.center,V(point.x,look.center.y,point.z))<0.0007)
                    let view=look.center+(dir(look.yaw)*cos(look.pitch)+up*sin(look.pitch))*look.radius
                    clearance=min(clearance,view.y)
                }
                var above:Float = -.infinity,below:Float = .infinity
                let shape=shapes[k<5 ? 3:face ? 0:2]
                for item in shape.v {
                    let a=item.p.xyz
                    let d=pose.x.xyz*a.x+pose.y.xyz*a.y+pose.z.xyz*a.z
                    let tip=point+d
                    let step=tip.y-Strand.height(P(tip.x,tip.z))
                    below=min(below,step);above=max(above,step)
                    if !face && item.c.z>0.9 {floor=min(floor,step)}
                    edge=max(edge,length(d)+abs(pose.y.w)-part.radius)
                }
                if k<5 {Study.require(below<0 && above>0.0006)}
                low=max(low,below)
                high=min(high,above)
                count+=1
            }
        }
        print("strands",count,"immersed",wet,"inverted",empty,"bound excess mm",edge*1000,
              "highest foot mm",1000*low,"lowest crown mm",1000*high,"lens above datum",clearance,
              "floor mm",1000*floor)
        Study.require(floor>0)
        Study.require(edge<0.0001 && wet>140 && empty>570 && clearance>0.272)
        Study.require(low<0 && high>0)
    }
    static func tieTest() {
        let now=World().familyTime
        var family=Lineage(rng:RNG(seed:3522))
        for _ in 0..<12 {_=family.register(now,0,"来訪")}
        var passed=0,delta:Float=0
        for l in 0...3 {
            let m=Piece.hatCord.shape(l)
            validate(m)
            let r=Study.value(m.v.map{length($0.p.xyz)}.max())
            print("cord",l,"triangles",m.i.count/3,"radius mm",1000*r)
            Study.require(r<0.35 && (l<3 || m.i.count/3>=23400))
        }
        func place(_ t:Placement,_ a:V)->V {
            t.anchor.xyz+t.x.xyz*a.x+t.y.xyz*a.y+t.z.xyz*a.z
        }
        for id in family.members.indices where !family.members[id].female {
            var member=family.members[id]
            for age in [21,41,74,87] {for k in 0..<9 {
                var person=Person(species:0,p:.zero,goal:.zero,identity:id)
                var turn=ConversationPose()
                if k<6 {
                    turn.engaged=true
                    turn.yaw=Float(k%3-1)*0.47;turn.pitch=k<3 ? -0.17:0.20
                    turn.jaw=Float(k)*0.17
                } else {
                    person.intent="水飲み"
                    var cup=BowlVisit(key:"cup",slot:.zero,start:0,cupReturn:true)
                    cup.hold=(k-6)*9+1
                    person.atCup=cup
                }
                member.born=now-yearTicks*age
                let mesh=Mesh(instanced:true)
                mesh.human(person,id,false,Float(k)*0.29,true,member,now,nil,turn)
                validate(mesh)
                let brim=Study.value(mesh.parts.first{$0.shape == .kasa}).transform
                let cord=Study.value(mesh.parts.first{$0.shape == .hatCord}).transform
                Study.require(dot(cord.x.xyz,cross(cord.y.xyz,cord.z.xyz))>0.22)
                for s:Float in [-1,1] {
                    let a=place(brim,Kasa.ear(s)),b=place(cord,Kasa.path(s)[0])
                    delta=max(delta,distance(a,b))
                }
                passed+=1
            }}
        }
        print("cord poses",passed,"brim error mm",1000*delta)
        Study.require(delta<0.00001 && passed>=144)
    }
    // The grip solver's target is not the point touched by the cup.
    // Sample the rounded ceramic profile in the final instance frame
    // against both lips of the posed skin, including blinks and head bob.
    static func lipTest() {
        let now=World().familyTime
        var family=Lineage(rng:RNG(seed:3522))
        let people=32,ages=[12,16,24,41,60,74,86]
        for _ in 0..<people {_=family.register(now,0,"来訪")}
        let ring=[P(50.83,43.32),P(51,44),P(50.89,44.51),P(50.51,44.89),
                  P(49.9,45.09),P(47.32,45.25),P(46.58,45.19),P(46,45)]
        var count=0,worst:Float=0,deepest:Float=0
        for id in 0..<people {for age in ages {
            var member=family.members[id]
            member.born=now-yearTicks*age
            var person=Person(species:0,p:.zero,goal:.zero,identity:id)
            person.intent="水飲み"
            let head=Surface.get(member.female ? "female":"male").vertices
            let centre:Float=member.female ? -0.06865:-0.07676
            var span:Float=0,crossing:Float=0
            for frame in stride(from:51,through:80,by:3) {
                var cup=BowlVisit(key:"cup",slot:.zero,start:0,cupReturn:true)
                cup.hold=frame/3+1;person.atCup=cup
                let mesh=Mesh(instanced:true)
                mesh.human(person,id,true,48.8+Float(frame)/30,true,member,now,nil,ConversationPose(),0)
                let t=Study.value(mesh.parts.first{$0.shape == .yunomi}).transform
                let toCup=simd_float3x3(columns:(t.x.xyz,t.y.xyz,t.z.xyz)).inverse
                let first=Study.value(mesh.v.firstIndex{abs($0.n.w-31)<0.24})
                let size=member.stature(now)
                var at:Float=1000
                for i in head.indices {
                    let p=head[i].p.xyz
                    if p.z < -0.037 || p.y>0.018 {continue}
                    let v=mesh.v[first+i]
                    let q=toCup*(v.p.xyz-t.anchor.xyz)*1000
                    let r=length(P(q.x,q.z))
                    if abs(p.x)<0.012 && p.y<centre && p.y>centre-0.009 && p.z>0.018 {
                        let z=P(r,q.y)
                        for j in 1..<ring.count {
                            let d=ring[j]-ring[j-1],a=z-ring[j-1]
                            at=min(at,size*length(a-d*sat(dot(a,d)/dot(d,d))))
                        }
                    }
                    if q.y>0 && q.y<45.1 && r>40 {
                        let into=min(45.1-q.y,1000*Crockery.radius(min(0.044,q.y/1000))-r)
                        crossing=max(crossing,into*size)
                    }
                }
                Study.require(at.isFinite && at<100)
                count+=1;span=max(span,at)
            }
            worst=max(worst,span);deepest=max(deepest,crossing)
            print("lip-mm",id,member.female ? "F":"M",age,span,crossing)
        }}
        Study.require(count==people*ages.count*10 && worst<0.85 && deepest<0.25)
        print("lower lip",count,"largest closest gap mm",worst,"wall overlap mm",deepest)
    }
    static func albumTest(_ write:Bool)throws {
        let fine:[UInt8]=[255,0,0,85, 0,255,0,170, 255,255,255,0, 0,0,255,0]
        Study.require(FamilyPortrait.downsample(fine,1)==[85,170,0,64])
        let bright:[UInt8]=[255,40,6,91, 255,40,6,90, 255,40,6,49, 255,40,6,25]
        Study.require(FamilyPortrait.downsample(bright,1)==[255,40,6,64])
        let tick=World().familyTime
        var family=Lineage(rng:RNG(seed:3522))
        for _ in 0..<12 {_=family.register(tick,0,"来訪")}
        var cases=0
        let n=FamilyPortrait.side
        for (id,var member) in family.members.enumerated() {
            for age in [0,6,29,74] {
                member.born=tick-yearTicks*age
                let pixels=FamilyPortrait.rgba(member,tick)
                Study.require(pixels.count==n*n*4 && pixels.contains{ $0 != 0 })
                var past=member
                past.died=tick
                let frozen=FamilyPortrait.rgba(past,tick+5*yearTicks)
                Study.require(frozen==pixels)
                if write {
                    let path=URL(fileURLWithPath:"family-\(id)-\(age).rgba")
                    try Data(pixels).write(to:path)
                }
                cases+=1
            }
        }
        print("album",cases,"portraits match at time of death")
    }
    // The eye has to match on both sides of the detail threshold,
    // throughout saccades and after a new generation inherits its pigment.
    static func complexionTest() {
        let encoder=PropertyListEncoder(),decoder=PropertyListDecoder()
        let now=World().familyTime
        var line=Lineage(rng:RNG(seed:3522))
        for _ in 0..<128 {_=line.register(now,0,"来訪")}
        var charts=Set<Int>(),hands=0,faces=0
        var low=V(repeating:100),high=V.zero
        let neutral=Complexion(nil).patch
        Study.require(neutral==F(1,1,1,0))
        for id in line.members.indices {
            let original=line.members[id]
            let bytes=Study.value(try? encoder.encode(original))
            var twin=Study.value(try? decoder.decode(Resident.self,from:bytes))
            for j in 0..<5 {twin.inherited.genes.swapAt(j*2,j*2+1)}
            for j in 10..<16 {twin.inherited.genes[j]=1-twin.inherited.genes[j]}
            let dye=Complexion(original.inherited)
            Study.require(Complexion(twin.inherited).patch==dye.patch)
            low=simd_min(low,dye.tint);high=simd_max(high,dye.tint)
            charts.insert(Int(dye.key))
            for age in [0,4,30,57,89,109] {
                let packed=Float(age)+dye.key/4096
                Study.require(packed.rounded()==Float(age))
                Study.require(((packed-packed.rounded())*4096).rounded()==dye.key)
                if id>=10 {continue}
                twin.born=now-age*yearTicks
                let p=Person(species:0,p:.zero,goal:.zero,identity:id)
                for t:Float in [0,1.353] {
                    let m=Mesh(instanced:true,strands:true)
                    m.fineRoots=true
                    m.human(p,id,true,t,true,twin,now)
                    let patches=m.patches.filter{$0.kind==31 || $0.kind==118}
                    let head=patches.filter{$0.kind==31}
                    Study.require(head.count==2 && patches.allSatisfy{$0.colour==dye.patch})
                    hands+=patches.count-head.count
                    faces+=1
                }
            }
        }
        print("complexion",line.members.count,"residents",charts.count,"charts",faces,"faces",hands,"hands, tint",low,high)
        Study.require(charts.count>=100 && hands==2*faces && low.min()>0.55 && high.max()<1.29)
    }
    static func irisTest() {
        let idle=ConversationPose()
        let encoder=PropertyListEncoder(),decoder=PropertyListDecoder()
        let old=Study.value(try? encoder.encode(idle))
        let original=Study.value(try? decoder.decode(ConversationPose.self,from:old))
        Study.require(original.targetDistance==nil)
        var near=idle
        near.engaged=true
        near.targetDistance=0.31
        let payload=Study.value(try? encoder.encode(near))
        let decoded=Study.value(try? decoder.decode(ConversationPose.self,from:payload))
        Study.require(decoded.targetDistance==near.targetDistance)
        let projected=EyeMotion(2,1,decoded,nil)
        let service=ServicePose(legacy:"水を渡す",point:V.zero)
        let handling=EyeMotion(2,1,idle,service)
        let glancing=EyeMotion(2,1,original,nil)
        Study.require(abs(projected.inward-0.000441/0.44)<1e-7)
        Study.require(abs(handling.inward-0.000964)<1e-7)
        Study.require(projected.inward>handling.inward && handling.inward>glancing.inward)
        let w=World()
        var kin=Lineage(rng:RNG(seed:3522))
        var r=RNG(seed:912)
        for _ in 0..<6 {_=kin.register(w.familyTime,0,"来訪")}
        var groups=Set<Int>(),poses=0,pairs=0
        var worst:Float=0
        for id in 0..<6 {
            var member=kin.members[id]
            if id>=4 {
                member.inherited=Inheritance(&r,kin.members[0].inherited,kin.members[1].inherited)
            }
            let family=member.inherited
            let p=Person(species:0,p:.zero,goal:.zero,identity:id)
            let pigment=Int((31*family[3]).rounded())
            groups.insert(pigment)
            for age in [0,3,5,17,29,72] {
                member.born=w.familyTime-yearTicks*age
                let samples:[(Float,Float?)]=[(0,nil),(1.353,nil),(5.716,nil),(1.353,0.327),(5.716,3.02)]
                for (t,range) in samples {
                    var expression=ConversationPose()
                    // Keep the same clocks, ages and pigments. Check the
                    // near stop, a listener and unconstrained gaze in
                    // both LODs, even when one of the lids is moving.
                    if let range {
                        expression.engaged=true
                        expression.targetDistance=range
                    }
                    let motion=EyeMotion(t,id,expression,nil)
                    for near in [false,true] {
                        let m=Mesh(instanced:true,strands:true)
                        m.fineRoots=true
                        m.human(p,id,true,t,near,member,w.familyTime,nil,expression)
                        let limbus=Study.value(m.v.firstIndex{$0.n.w==30})
                        let rings=near ? Eyelid.rings:6,sectors=near ? Eyelid.sectors:16
                        for eye in 0...1 {
                            let first=limbus+eye*(rings+1)*sectors
                            let code=Int((m.v[first].p.w/16).rounded())
                            Study.require(code/8==pigment && ((code >> 2)&1)==eye)
                            for j in 0..<sectors*(rings+1) {
                                let v=m.v[first+j]
                                let delta=v.p.xyz-m.v[first].p.xyz
                                let axis=normalize(m.v[first].c.xyz)
                                let side=normalize(cross(up,axis))
                                let unit=Eyelid.pigmentRadius(Float(age))
                                let focus:Float=max(0.44,range ?? 1.93)
                                let inward:Float=(eye==0 ? 1:-1)*0.000441/focus
                                let horizontal=dot(delta,side)/unit-(motion.gaze.x+inward)/0.00555
                                let height=dot(delta,cross(axis,side))
                                let vertical=height/unit-(motion.gaze.y+0.00028)/0.00555
                                let local=P(v.p.w,v.c.w)-16*P(Float(code),Float(age))
                                let error=abs(local-P(horizontal,vertical))
                                Study.require(v.n.w==30 && abs(local.x)<5 && abs(local.y)<5)
                                let tile=(v.c.w/16).rounded()
                                Study.require(tile==Float(age) && (v.p.w/16).rounded()==Float(code))
                                worst=max(worst,max(error.x,error.y))
                                pairs+=1
                            }
                        }
                        poses+=1
                    }
                }
            }
        }
        print("iris",poses,"poses",pairs,"vertices",groups.count,"pigments, max UV error",worst)
        Study.require(poses==360 && groups.count>=3 && worst<0.00014)
    }
    // Measure the finished close surface in metres, after all family,
    // age and stature transforms. Use the same unturned rest landmarks
    // for every age, excluding loose hair, neck, ear tips and clothing.
    // A repeatable CPU study, single figure and single thread. The digest
    // compares two builds made with the same architecture and SDK; it is
    // deliberately not a cross-platform golden file. Exclude hashing from
    // each duration, but count all vertices, including clothing and props.
    static func headBenchmark() {
        let now=World().familyTime
        var family=Lineage(rng:RNG(seed:3522))
        for _ in 0..<12 {_=family.register(now,0,"来訪")}
        for detail in [false,true] {
            var count=0
            var digest=CryptoKit.SHA256()
            for age in [0,4,9,15,19,47,72] {
                var durations=[Double]()
                for n in 0..<(detail ? 25:54) {
                    let j=n%12
                    var a=family.members[j]
                    a.born=now-age*yearTicks
                    var turn=ConversationPose()
                    turn.engaged=n%2==0
                    if turn.engaged {turn.yaw=sin(Float(n))*0.205;turn.jaw=sin(Float(n)*0.28)*0.422+0.422}
                    var p=Person(species:0,p:.zero,goal:.zero,heading:Float(n)*0.54,gait:Float(n)*0.484,pace:0.7,identity:j)
                    if !turn.engaged {p.intent=["聞く","返事","散歩"][(n/2)%3]}
                    let m=Mesh(instanced:true,strands:true)
                    m.fineRoots=true
                    m.serialFace=true
                    m.pose(V(6.92,0.588,1.23),p.heading)
                    let start=ProcessInfo.processInfo.systemUptime
                    m.human(p,j,n%3==1,Float(n)/26+8,detail,a,now,nil,turn)
                    let result=ProcessInfo.processInfo.systemUptime-start
                    if n>1 {durations.append(result*1000)}
                    m.v.withUnsafeBytes{digest.update(bufferPointer:$0)}
                    count+=m.v.count
                }
                print("median-ms",detail,age,durations.sorted()[durations.count/2])
            }
            print("geometry",detail,count,digest.finalize())
        }
    }
    static func headScaleTest() {
        let visit=World(),now=visit.familyTime
        var family=Lineage(rng:RNG(seed:3522))
        for _ in 0..<12 {_=family.register(now,0,"来訪")}
        var poses=0,worst:Float=0
        for id in family.members.indices {
            var member=family.members[id]
            let skin=Surface.get(member.female ? "female":"male")
            let person=Person(species:0,p:.zero,goal:.zero,identity:id)
            var turn=ConversationPose()
            turn.engaged=true
            let key=member.female ? "F":"M"
            var previous:[Float]?
            for age in [0,1,2,3,4,5,6,7,8,9,10,11,12,13,14,15,16,17,18,25,46,75,86] {
                member.born=now-yearTicks*age
                let mesh=Mesh(instanced:true)
                mesh.unscaledRims=[]
                mesh.human(person,id,true,0,true,member,now,nil,turn)
                let first=Study.value(mesh.v.firstIndex{abs($0.n.w-31)<0.24})
                let eye=Study.value(mesh.v.firstIndex{$0.n.w==30})
                let left=mesh.v[eye].p.xyz,right=mesh.v[eye+Eyelid.vertices].p.xyz
                var across=SIMD2<Float>(repeating:0),cheek=across
                var crown:Float = -10,chin:Float=10,front:Float = -10,back:Float=10
                for i in skin.vertices.indices {
                    let a=skin.vertices[i].p.xyz
                    let p=mesh.v[first+i].p.xyz
                    Study.require(p.x.isFinite && p.y.isFinite && p.z.isFinite)
                    if a.y>0.012 && a.z < -0.04 {across=simd_max(across,P(p.x,-p.x))}
                    if a.y < -0.007 && a.y > -0.050 && a.z > -0.043 {
                        cheek=simd_max(cheek,P(p.x,-p.x))
                    }
                    if a.z > -0.029 {chin=min(chin,p.y)}
                    crown=max(crown,p.y)
                    back=min(back,p.z);front=max(front,p.z)
                }
                let mm=[across.x+across.y,cheek.x+cheek.y,abs(left.x-right.x),
                        crown-chin,front-back,0.5*(left.y+right.y)-chin].map{$0*1000}
                if id<2 {print("head-mm",key,age,mm.map{String(format:"%.2f",$0)}.joined(separator:" "))}
                if let previous,age<=18 {
                    // Crown width, depth, eye separation and height grow
                    // together. Allow rounding noise in the posed surface.
                    for j in [0,2,3,4] {Study.require(mm[j]>previous[j]-0.08)}
                }
                previous=mm
                if age==6 {Study.require(mm[0]>135 && mm[0]<156)}
                if age==18 {Study.require(mm[0]>143 && mm[0]<170)}
                // Measure the lid silhouette before applying inherited
                // proportions. The coarse open-eye curve no longer
                // describes close skin, especially on a moving cheek.
                let raw=Study.value(mesh.unscaledRims)
                Study.require(raw.count==2*Eyelid.vertices)
                for (j,gap) in raw.enumerated() {
                    let v=mesh.v[eye+j]
                    Study.require(v.n.w==30)
                    let stored=P(length(v.c.xyz)-1,length(v.n.xyz)-1)*32
                    let error=length(gap-stored)
                    worst=max(worst,error)
                    Study.require(error<0.0001)
                }
                poses+=1
                Study.require(mm.allSatisfy{$0>0 && $0<340})
            }
        }
        print("head",poses,"poses, both lid margins intact, max drift mm",worst)
    }
    // A different sibling is not evidence of inherited relief. Check
    // the map with just the order of the two alleles reversed, and
    // with disposition alone changed. Exercise convex and concave
    // patches of the field, including outside the comparison portraits.
    static func inheritedTest() {
        var family=Lineage(rng:RNG(seed:3522))
        let now=World().familyTime
        for _ in 0..<48 {_=family.register(now,0,"来訪")}
        let ages=[2,9,17,43,81]
        var low:Float=1000,high:Float=0,swaps:Float=0
        var poses=0,points=0
        var span=[F]()
        for id in family.members.indices {
            var person=family.members[id]
            if id>=16 {
                // The 32 corners of the five-dimensional box.
                for locus in 0..<5 {
                    let v:Float=(((id-16)>>locus)&1)==0 ? 0:1
                    person.inherited.genes[locus*2]=v
                    person.inherited.genes[locus*2+1]=v
                }
            }
            for age in ages {
                person.born=now-yearTicks*age
                let young=1-smooth(0,16,Float(age))
                let size=person.stature(now)
                let field=HeadProfile(person,now,young,size)
                var other=person
                for j in 0..<5 {other.inherited.genes.swapAt(2*j,2*j+1)}
                for j in 10..<16 {other.inherited.genes[j]=1-other.inherited.genes[j]}
                let twin=HeadProfile(other,now,young,size)
                @inline(__always) func sample(_ a:V,_ f:HeadProfile)->V {
                    var b=a
                    _=f.fit(&b,nil)
                    return b
                }
                // Sample both slopes on either side of the new eyebrow
                // bindings as well as the older, coarser grid.
                let extra=[6,7,8,9,10,11,12,14,15,17,18,21,28,33,36,39,45,51]
                for y in Array(stride(from:-117,through:23,by:7))+extra {
                    for x in stride(from:-67,through:67,by:6) {
                        for z in stride(from:-17,through:35,by:7) {
                            let p=V(Float(x),Float(y),Float(z))*0.001
                            let a=sample(p,field)
                            swaps=max(swaps,length(a-sample(p,twin)))
                            let h:Float=0.0000625
                            let s=size/h
                            let u=(sample(p+east*h,field)-a)*s
                            let v=(sample(p+up*h,field)-a)*s
                            let w=(sample(p+south*h,field)-a)*s
                            let volume=dot(u,cross(v,w))
                            Study.require(volume.isFinite)
                            low=min(low,volume);high=max(high,volume)
                            points+=1
                        }
                    }
                }
                if id<16 && age==43 {
                    let nose=sample(V(0,-0.038,0.035),field)*size
                    let corner=sample(V(0.024,-0.072,0.021),field)*size
                    let jaw=sample(V(0.049,-0.077,-0.026),field)*size
                    let chin=sample(V(0,-0.11,0.021),field)*size
                    span.append(1000*F(nose.x,corner.x,jaw.x,chin.y))
                }
                poses+=1
            }
        }
        let spread=span.reduce(span[0],simd_max)-span.reduce(span[0],simd_min)
        print("inheritance",poses,points,"min/max Jacobian",low,high,"order drift",swaps,"extent mm",spread)
        Study.require(poses==240 && points>1600000 && swaps==0 && low>0.08 && high<4.5)
        Study.require(spread.x>1 && spread.y>2 && spread.z>3 && spread.w>5)
    }
    static func growthTest() {
        var checks=0,triangles=0,border:Float=0,anchor:Float=0
        var least:Float=1,offset:Float=0,personal:Float=0
        for female in [false,true] {
            let kind=female ? "female":"male"
            for age in [6,12,17,19,25,36,50,65,79,84,97] {
                let trial=FacialGrowth(female,age)
                if age>=18 && age<=30 {
                    Study.require(trial==nil)
                    continue
                }
                let map=Study.value(trial)
                for side:Float in [-1,1] {
                    // Eye centres and mouth reference points must remain
                    // fixed, including while the two surfaces have a gap.
                    let origin=V(0,female ? -0.06865:-0.07676,female ? 0.01626:0.01877)
                    for p in [origin,V(0.032*side,0,0.014),V(0.039*side,0.001,0.013)] {
                        let value=Study.value(map.sample(p,true))
                        anchor=max(anchor,length(value.offset))
                    }
                    for y in stride(from:-120,through:35,by:5) {
                        let p=V(0,Float(y)/1000,0.012)
                        border=max(border,abs(Study.value(map.sample(p,false)).offset.x))
                    }
                }
                for lod in ["","Low"] {
                    let surface=Surface.get(kind+lod)
                    let before=surface.vertices.map{$0.p.xyz}
                    var after=before
                    for j in before.indices {
                        let p=before[j]
                        guard let m=map.sample(p,true) else {continue}
                        let d=Study.value(map.sample(p,false))
                        Study.require(d.offset==m.offset)
                        let n=m.transform(surface.vertices[j].n.xyz)
                        Study.require(abs(length(n)-1)<0.0002)
                        after[j]+=d.offset
                        let other=Study.value(map.sample(V(-p.x,p.y,p.z),true))
                        Study.require(distance(d.offset*V(-1,1,1),other.offset)<0.0000003)
                        offset=max(offset,length(d.offset))
                        if age==84 && p.y < -0.027 && p.z > -0.018 {
                            personal=max(personal,length(d.offset))
                        }
                        checks+=1
                    }
                    let ids=surface.indices
                    for j in stride(from:0,to:ids.count,by:3) {
                        let a=Int(ids[j]),b=Int(ids[j+1]),c=Int(ids[j+2])
                        let n=cross(before[b]-before[a],before[c]-before[a])
                        guard length_squared(n)>1e-20 else {continue}
                        let norm=cross(after[b]-after[a],after[c]-after[a])
                        least=min(least,dot(n,norm)/length_squared(n))
                        triangles+=1
                    }
                }
            }
        }
        print("growth vertices",checks,"faces",triangles,"min projected area",least,"max mm",1000*offset,
              "cheek mm",1000*personal,"eye / lip anchor mm",1000*anchor,"symmetry mm",1000*border)
        Study.require(checks>100000 && least>0.25 && personal>0.003 && offset<0.0061)
        Study.require(anchor<0.00001 && border==0)
    }
    // The outer-rim test below starts at 36 mm. Also exercise the
    // contracting strip between the brows, with and without a blink.
    // Hold gaze, inclination and the raised-brow channel constant.
    static func glabellaTest() {
        let now=World().familyTime
        var family=Lineage(rng:RNG(seed:3522))
        for _ in 0..<12 {_=family.register(now,0,"来訪")}
        var pairs=0,triangles=0,least:Float=1,alignment:Float=1
        var smallest:Float=100,largest:Float=0
        for id in family.members.indices {
            var member=family.members[id]
            let skin=Surface.get(member.female ? "female":"male")
            let actor=Person(species:0,p:.zero,goal:.zero,identity:id)
            let blink=Study.value((0...6600).first{EyeMotion(Float($0)*0.001,id,ConversationPose(),nil).blink>=0.9999})
            let use=skin.vertices.map{v in
                let p=v.p.xyz
                return abs(p.x)<0.035 && (0.008...0.039).contains(p.y) && p.z>0.003 && v.n.z>0.30
            }
            for age in [4,12,29,67] {
                member.born=now-yearTicks*age
                for t:Float in [0,Float(blink+12)*0.001] {
                    func pose(_ concern:Float)->[Vertex] {
                        var f=ConversationPose()
                        f.engaged=true;f.brow=0.00128;f.concern=concern
                        let mesh=Mesh(instanced:true)
                        mesh.human(actor,id,true,t,true,member,now,nil,f)
                        let start=Study.value(mesh.v.firstIndex{abs($0.n.w-31)<0.24})
                        return Array(mesh.v[start..<(start+use.count)])
                    }
                    let a=pose(0),b=pose(0.84)
                    var motion=P.zero,count=P.zero
                    for i in use.indices where use[i] {
                        let n=normalize(a[i].n.xyz),m=normalize(b[i].n.xyz)
                        Study.require(dot(n,m).isFinite)
                        alignment=min(alignment,dot(n,m))
                        let p=skin.vertices[i].p.xyz
                        if (0.012...0.020).contains(abs(p.x)),(0.014...0.022).contains(p.y) {
                            let side=p.x<0 ? 0:1
                            motion[side]+=(a[i].p.x-b[i].p.x)*(side==0 ? -1000:1000)
                            count[side]+=1
                        }
                    }
                    for k in stride(from:0,to:skin.indices.count,by:3) {
                        let i=Int(skin.indices[k]),j=Int(skin.indices[k+1]),l=Int(skin.indices[k+2])
                        if !use[i] || !use[j] || !use[l] {continue}
                        func area(_ points:[Vertex])->V {
                            cross(points[j].p.xyz-points[i].p.xyz,points[l].p.xyz-points[i].p.xyz)
                        }
                        let raw=area(a),moved=area(b)
                        if dot(raw,raw)<1e-20 {continue}
                        let ratio=dot(raw,moved)/dot(raw,raw)
                        Study.require(ratio.isFinite)
                        least=min(least,ratio);triangles+=1
                    }
                    Study.require(count.x>0 && count.y>0)
                    let mean=motion/count
                    smallest=min(smallest,mean.x,mean.y)
                    largest=max(largest,mean.x,mean.y)
                    pairs+=1
                }
            }
        }
        print("inner brow pairs",pairs,"triangles",triangles,"min projected area ratio",least,
              "min normal dot",alignment,"inward mm",smallest,largest)
        Study.require(pairs==96 && triangles>0 && least>0.25 && alignment>0.7 && smallest>0 && largest<3.5)
    }
    // Verify that the sub-brow to lateral orbital rim and temple transition
    // remains convex, continuous in both geometric and shaded normals, and
    // free of double-lifted albedo steps across ages, traits, blinks and smiles.
    static func browTransitionTest() {
        let now=World().familyTime
        var family=Lineage(rng:RNG(seed:3522))
        for _ in 0..<12 {_=family.register(now,0,"来訪")}
        var poses=0
        var worstNxDip:Float=0,worstGeomDip:Float=0
        var worstOuterNy:Float = -1,worstRimGeomNx:Float=0
        var worstNormalGap:Float=0,worstAlbedoStep:Float=0
        var nyInfo="",gapInfo=""
        for id in family.members.indices {
            var member=family.members[id]
            let skin=Surface.get(member.female ? "female":"male")
            let rest=skin.vertices,ids=skin.indices
            let person=Person(species:0,p:.zero,goal:.zero,identity:id)
            let blinkIndex=Study.value((0...6600).first{EyeMotion(Float($0)*0.001,id,ConversationPose(),nil).blink>=0.9999})
            let blinkTime=Float(blinkIndex+12)*0.001
            for age in [4,12,29,67] {
                member.born=now-yearTicks*age
                let configs:[(String,Float,Float)]=[("open",0,0),("blink",blinkTime,0),("smile",0,0.84)]
                for (label,t,warmth) in configs {
                    var turn=ConversationPose()
                    turn.engaged=true
                    turn.warmth=warmth
                    let mesh=Mesh(instanced:true)
                    mesh.serialFace=true
                    mesh.human(person,id,true,t,true,member,now,nil,turn)
                    let first=Study.value(mesh.v.firstIndex{abs($0.n.w-31)<0.24})
                    // Recompute geometric vertex normals on the posed head skin.
                    var geom=[V](repeating:.zero,count:rest.count)
                    for k in stride(from:0,to:ids.count,by:3) {
                        let a=Int(ids[k]),b=Int(ids[k+1]),c=Int(ids[k+2])
                        let p0=mesh.v[first+a].p.xyz
                        let cr=cross(mesh.v[first+b].p.xyz-p0,mesh.v[first+c].p.xyz-p0)
                        let r=length_squared(cr)
                        if r<1e-20 {continue}
                        let u=cr/sqrt(r)
                        geom[a]+=u;geom[b]+=u;geom[c]+=u
                    }
                    for j in geom.indices {
                        geom[j]=length_squared(geom[j])>1e-10 ? normalize(geom[j]):mesh.v[first+j].n.xyz
                    }
                    // Bin exterior sub-brow skin from 36..58 mm in 2 mm stations on each side.
                    for side:Float in [-1,1] {
                        let bins=11
                        var sNx=[Float](repeating:0,count:bins),gNx=[Float](repeating:0,count:bins)
                        var sNy=[Float](repeating:0,count:bins),gNy=[Float](repeating:0,count:bins)
                        var cnt=[Int](repeating:0,count:bins)
                        var medialR:Float=0,medialN=0
                        var outerR:Float=0,outerN=0
                        var templeR:Float=0,templeN=0
                        for j in rest.indices {
                            let rp=rest[j].p.xyz,rn=rest[j].n.xyz
                            if rp.x*side<=0 || rn.z<0.25 || rp.z < -0.006 {continue}
                            if rp.y<0.007 || rp.y>0.0135 {continue}
                            let ux=abs(rp.x)*1000
                            let v=mesh.v[first+j]
                            let sn=normalize(v.n.xyz),gn=geom[j]
                            if ux>=32 && ux<38 {medialR+=v.c.x;medialN+=1}
                            else if ux>=42 && ux<50 {outerR+=v.c.x;outerN+=1}
                            else if ux>=50 && ux<56 {templeR+=v.c.x;templeN+=1}
                            guard ux>=36 && ux<58 else {continue}
                            let b=min(bins-1,Int((ux-36)/2))
                            sNx[b]+=sn.x*side;gNx[b]+=gn.x*side
                            sNy[b]+=sn.y;gNy[b]+=gn.y
                            cnt[b]+=1
                            if ux>=44 && ux<54 {
                                worstRimGeomNx=max(worstRimGeomNx,gn.x*side)
                                let g=length(sn-gn)
                                if g>worstNormalGap {
                                    worstNormalGap=g
                                    gapInfo="id=\(id) f=\(member.female) age=\(age) \(label) ux=\(ux) y=\(rp.y*1000)"
                                }
                            }
                        }
                        var peakS:Float = -2,peakG:Float = -2
                        for b in 0..<bins where cnt[b]>0 {
                            let f=Float(cnt[b])
                            let snx=sNx[b]/f,gnx=gNx[b]/f,gny=gNy[b]/f
                            if b>=1 && b<=9 {
                                peakS=max(peakS,snx);peakG=max(peakG,gnx)
                                worstNxDip=max(worstNxDip,peakS-snx)
                                worstGeomDip=max(worstGeomDip,peakG-gnx)
                            }
                            if b>=4 && b<=8 {
                                if gny>worstOuterNy {
                                    worstOuterNy=gny
                                    nyInfo="id=\(id) f=\(member.female) age=\(age) \(label) bin=\(36+2*b)..\(38+2*b)"
                                }
                            }
                        }
                        if medialN>0 && outerN>0 && templeN>0 {
                            let om=outerR/Float(outerN),mm=medialR/Float(medialN),tm=templeR/Float(templeN)
                            worstAlbedoStep=max(worstAlbedoStep,om-min(mm,tm))
                        }
                    }
                    poses+=1
                }
            }
        }
        print("brow-transition poses",poses,"maxNxDip",worstNxDip,"maxGeomDip",worstGeomDip,
              "maxOuterNy",worstOuterNy,"(\(nyInfo))","maxRimGeomNx",worstRimGeomNx,
              "maxNormalGap",worstNormalGap,"(\(gapInfo))","maxAlbedoStep",worstAlbedoStep)
        Study.require(poses==144)
        Study.require(worstNxDip<0.07 && worstGeomDip<0.07)
        Study.require(worstOuterNy<0.28 && worstRimGeomNx<0.90)
        Study.require(worstNormalGap<0.22 && worstAlbedoStep<0.04)
    }
    static func lapFit() {
        var cases=0,lower=0,upper=0,drops=0,translucent=0
        var gap:Float=0,tipError:Float=0,peak=0
        for cat in [false,true] {
            let adult:Float=cat ? 0.56:0.72
            var deepest:Float=0,volume:Float=0
            for size:Float in [0.351,0.461,adult] {
                let g=LapStroke(cat,size)
                for close in [false,true] {
                    for j in -44...98 {
                        let phase=tau*Float(j)*0.01
                        let lip=V(0,0.075+(cat ? 0.016:0.018)+0.002*sin(phase),0)
                        let m=Mesh()
                        let cycle=0.5+0.5*cos(phase)
                        m.lapWater(cat,size,lip,0.075,1,cycle,phase,close)
                        validate(m)
                        let wet=g.geometry(lip,0.075,g.position(phase),phase:phase).wet
                        let row=close ? 64:12
                        let index=2*(close ? 24:4)*row+row/4
                        let actual=m.v[index].p.xyz
                        tipError=max(tipError,distance(actual,wet))
                        var floor=Float.infinity,liquid=0,airborne=0
                        var highest = -Float.infinity
                        for p in m.v {
                            Study.require(abs(length(p.n.xyz)-1)<0.0001)
                            if p.n.w==216 {floor=min(floor,p.p.y)}
                            if p.n.w==217 {
                                highest=max(highest,p.p.y)
                                liquid+=1
                            }
                            if p.n.w==218 {airborne+=1}
                        }
                        Study.require(m.v.allSatisfy{$0.n.w==216 || $0.n.w==217 || $0.n.w==218})
                        if cat || j<=0 {Study.require(airborne==0)}
                        if j<=0 {Study.require(liquid==0)}
                        if j==0 {
                            gap=max(gap,abs(actual.z-g.foot))
                            Study.require(abs(floor-0.075+g.depth)<0.00021)
                        }
                        if j==21 {
                            Study.require(liquid>0)
                            Study.require(highest>=actual.y && highest<actual.y+0.006)
                        }
                        if j>=47 && j<=88 {Study.require(liquid+airborne==0)}
                        // Rebuild through the game's transform and verify the
                        // late, refractive pass against the combined reference.
                        if liquid>0 || airborne>0 {
                            let glass=Mesh(instanced:true)
                            glass.pose(V(-4.2,0.13,6.7),0.429)
                            glass.lapWater(cat,size,lip,0.075,1,cycle,phase,close)
                            let pass=Study.value(glass.gauze)
                            validate(pass)
                            Study.require(pass.v.count==liquid+airborne && glass.i.count+pass.i.count==m.i.count)
                            Study.require(glass.lapCenters==[glass.base+glass.rotate(lip)])
                            for (k,a) in pass.v.enumerated() {
                                let b=m.v[glass.v.count+k]
                                Study.require(a.n.w==b.n.w && distance(a.p.xyz,glass.base+glass.rotate(b.p.xyz))<0.000002)
                                if a.n.w==217 {
                                    Study.require(a.c.w>0 && abs(length(a.c.xyz)-1)<0.0002)
                                } else {Study.require(a.n.w==218 && a.c.x>0)}
                            }
                            translucent+=1
                        }
                        if liquid>0 {
                            if phase/g.rate<g.separation {
                                let around=close ? 32:8
                                let ring=(close ? 21:5)*around
                                let first=m.v.count-liquid-airborne
                                for k in 0..<around {
                                    let v=m.v[first+ring+k], w=m.v[first+ring+around+k]
                                    Study.require(distance(v.p.xyz,w.p.xyz)<0.000001)
                                }
                                lower+=1
                            } else {upper+=1}
                        }
                        if airborne>0 {drops+=1}
                        deepest=max(deepest,0.075-floor)
                        volume=max(volume,highest-0.075)
                        peak=max(peak,m.i.count/3)
                        cases+=1
                    }
                }
            }
            print(cat ? "cat":"dog","immersion mm",deepest*1000,"crown mm",volume*1000)
            if cat {Study.require(deepest<0.0011)} else {Study.require(deepest>0.005 && deepest<0.007)}
        }
        print("lap samples",cases,"tip and foot error mm",tipError*1000,gap*1000,
              "joined",lower,"separated",upper,"spray",drops,"late pass",translucent,"max triangles",peak)
        Study.require(lower>0 && upper>0 && drops>0 && tipError<0.000001 && gap<0.000001)
    }
    static func lensTest() {
        var cases=0,closed=0,uncovered=0,filaments=0
        var residual:Float=0,drift:Float=0
        var worst:Float=0
        // Sample rotations independently of the eyelids, including a
        // downward glance over a water trough and the azimuth seam.
        for i in -180...180 {
            for j in -89...89 {
                let pitch=Float(j)*Float.pi/180
                let z=dir(Float(i)*Float.pi/180)*cos(pitch)+up*sin(pitch)
                let code=AnimalLens.angles(z)
                Study.require(code>=0 && code<16777216 && code==floor(code))
                let a=Int(code)
                let az=(Float(a&4095)/2047.5-1)*Float.pi
                let el=(Float(a>>12)/2047.5-1)*(Float.pi/2)
                worst=max(worst,length(z-(dir(az)*cos(el)+up*sin(el))))
            }
        }
        Study.require(worst<0.00088)
        for kind in ["dog","cat","fox","hare"] {
            let pet=kind=="cat" || kind=="dog"
            let period:Float=kind=="cat" ? 5.76:kind=="hare" ? 6.11:4.38
            for radius:Float in pet ? [0.3,0.78]:[0.94] {
                let skull=CompanionSkull(kind=="cat",radius)
                for near in [true,false] {
                    for eat:Float in [0,1] {
                        let turn=simd_quatf(angle:eat*0.83,axis:east)
                        let nod=simd_float3x3(turn)
                        for beat:Float in [-0.11,-0.05,-0.022,-0.004,0.003,0.019,0.043,0.091] {
                            let q=Mesh(instanced:true,strands:true)
                            q.cornea(kind,skull,.zero,nod,radius,(0.439+beat)*period,1,eat,near)
                            validate(q)
                            var area:Float=0
                            for j in stride(from:0,to:q.i.count,by:3) {
                                let a=q.v[Int(q.i[j])],b=q.v[Int(q.i[j+1])],c=q.v[Int(q.i[j+2])]
                                let lens=a.c.x<0
                                Study.require((b.c.x<0)==lens && (c.c.x<0)==lens)
                                if lens {Study.require(a.c.z==b.c.z && b.c.z==c.c.z)}
                                if lens {area+=length(cross(b.p.xyz-a.p.xyz,c.p.xyz-a.p.xyz))*0.5}
                            }
                            // At every column each edge is exactly shared.
                            let width=near ? 77:15
                            let pitch=q.v.count/width/2
                            let count=near ? 19:5
                            for i in 0..<(width*2) {
                                let a=i*pitch+count,b=(i+1)*pitch-1-count
                                Study.require(q.v[a].p.xyz==q.v[a+1].p.xyz && q.v[b].p.xyz==q.v[b-1].p.xyz)
                                if beat==0.003 {drift=max(drift,length(q.v[a].p.xyz-q.v[b].p.xyz))}
                            }
                            if beat==0.003 {residual=max(residual,area);closed+=1}
                            if beat<=(-0.09) {Study.require(area>0.00002);uncovered+=1}
                            if near {
                                let hair=Study.value(q.gauze)
                                validate(hair)
                                Study.require(hair.i.count%12==0 && !hair.v.isEmpty)
                                for p in hair.v {
                                    Study.require(p.n.w==211 && abs(p.p.w)<0.00011 && abs(length(p.n.xyz)-1)<0.00001)
                                }
                                filaments+=hair.i.count/12
                            } else {Study.require(q.gauze==nil)}
                            cases+=1
                        }
                    }
                }
            }
        }
        print("lens fit",cases,"closed",closed,"open",uncovered,"max angular chord",worst,
              "margin gap mm",drift*1000,"exposed mm2",residual*1e6,"fibres",filaments)
        Study.require(drift==0 && residual==0)
    }
    // Orthographic exposure of the frontal eyeball, in mm. Rasterize
    // skin and globes together after expression, family and age changes.
    static func direction(_ degrees:Float,_ id:Int,_ t:Float)->ConversationPose {
        var action=ConversationPose()
        action.engaged=true
        // Compensate the free look once so every pair gets the same
        // displacement on the 14 mm sphere. No service or partner.
        let motion=EyeMotion(t,id,action,nil)
        action.gaze.y=0.014*sin(degrees*tau/360)-motion.fixation(1).y
        return action
    }
    static func trackingTest(_ full:Bool) {
        var family=Lineage(rng:RNG(seed:3522))
        for _ in 0..<(full ? 32:8) {_=family.register(0,0,"来訪")}
        let width=1620,height=408
        var checked=0
        for id in family.members.indices {
            let person=Person(species:0,p:.zero,goal:.zero,identity:id)
            for age in (full ? [5,29,74]:[29]) {
                var member=family.members[id]
                member.born = -yearTicks*age
                var primary=[P](repeating:.zero,count:2)
                for degree in [0,-10,-20,10] {
                    let m=Mesh(instanced:true,strands:true)
                    let action=direction(Float(degree),id,0)
                    m.human(person,id,true,0,true,member,0,nil,action)
                    let i=Study.value(m.v.firstIndex{$0.n.w==30})
                    let l=m.v[i],r=m.v[i+Eyelid.vertices]
                    let center=(l.p.xyz+r.p.xyz)*0.5
                    let side=normalize(r.p.xyz-l.p.xyz),axis=normalize(l.c.xyz)
                    let vertical=normalize(cross(axis,side))
                    let vertices=m.v.map {v -> V in
                        let p=v.p.xyz-center
                        return V(dot(p,side)*16000+Float(width/2),dot(p,vertical)*16000+Float(height/2),dot(p,axis))
                    }
                    var image=FaceProjection(width,height)
                    image.draw(m,vertices,[20,30,31],lids:true)
                    for root in [i,i+Eyelid.vertices] {
                        let pole=vertices[root]
                        let x=Int(pole.x)
                        let samples=stride(from:x,to:image.layer.count,by:width).filter{image.layer[$0]==30}
                        let hi=Float((samples.last ?? 0)/width)+1-pole.y
                        let low=Float((samples.first ?? 0)/width)-pole.y
                        let offset=m.v[root].c.w-Float(age)*16
                        let centerY = -offset*Eyelid.pigmentRadius(Float(age))*1000
                        let top=(hi/16-centerY),base=centerY-low/16
                        let e=samples.first.map{image.rim[$0].x} ?? 5
                        let g=samples.last.map{image.rim[$0].y} ?? 5
                        let eye=root==i ? 0:1
                        let edges=P(low,hi)/16
                        let travel=edges-primary[eye]
                        print("follow",id,member.female,age,degree,eye,edges.x,edges.y,centerY,top,base,top+base,e,g)
                        Study.require(samples.count>50 && top>1.2 && base>2 && abs(e)<0.15 && abs(g)<0.15)
                        // Both edges follow the pupil, while the opening
                        // narrows on the way down. Allow for growth.
                        switch degree {
                        case 0:primary[eye]=edges
                        case -10:Study.require(travel.x < -1 && travel.y < travel.x-0.4)
                        case -20:Study.require(travel.x < -2 && travel.y < travel.x-1.2)
                        default:Study.require(travel.x>0.75 && travel.y>1)
                        }
                        checked+=1
                    }
                }
            }
        }
        Study.require(checked==family.members.count*(full ? 3:1)*8)
        print("tracked",checked,"eye poses")
    }
    static func orbitTest(_ warmth:Float=0,_ people:Int=8,_ chart:Bool=false,_ degrees:Float?=nil) {
        // At this near-edge sample on the left cheek, Float barycentric
        // tests rejected both faces. Moving the sample slightly across
        // the edge must move it onto the other face with no gap.
        let a=V(303.86029,23.6362305,0),b=V(308.87372,38.242706,0)
        let l=Study.value(PortraitTriangle(a,b,V(278.87823,53.02466,0)))
        let r=Study.value(PortraitTriangle(V(337.5741,14.949219,0),b,a))
        Study.require(l.at(304.5,25.5)==nil && r.at(304.5,25.5) != nil)
        Study.require(l.at(304.499,25.5) != nil && r.at(304.499,25.5)==nil)
        var family=Lineage(rng:RNG(seed:3522))
        for _ in 0..<people {_=family.register(0,0,"来訪")}
        let width=1740,height=352
        var open=0,shut=0
        var rims=[P](),dries=0
        var smallest=P(100,100),largest=P.zero
        var leak:Float=0,drift:Float=0
        for id in family.members.indices {
            let a=Person(species:0,p:.zero,goal:.zero,identity:id)
            let start=Study.value((0...6600).first {EyeMotion(Float($0)*0.001,id,ConversationPose(),nil).blink>=0.9999})
            for age in [5,29,74] {
                var member=family.members[id]
                member.born = -yearTicks*age
                var previous:Float=0
                for (phase,ms) in [-126,-63,-36,13,78,128,179].enumerated() {
                    let m=Mesh(instanced:true,strands:chart)
                    var action=ConversationPose()
                    action.engaged=true
                    action.warmth=warmth
                    let time=Float(start+ms)*0.001
                    if let degrees {action.gaze=direction(degrees,id,time).gaze}
                    m.human(a,id,true,time,true,member,0,nil,action)
                    let i=Study.value(m.v.firstIndex{$0.n.w==30})
                    let l=m.v[i],r=m.v[i+Eyelid.vertices]
                    let center=(l.p.xyz+r.p.xyz)*0.5
                    let side=normalize(r.p.xyz-l.p.xyz),axis=normalize(l.c.xyz)
                    let vertical=normalize(cross(axis,side))
                    let vertices=m.v.map {v -> V in
                        let p=v.p.xyz-center
                        return V(dot(p,side)*16000+Float(width/2),dot(p,vertical)*16000+Float(height/2),dot(p,axis))
                    }
                    var image=FaceProjection(width,height)
                    image.draw(m,vertices,[20,30,31],lids:true)
                    if phase==0 || phase==6 {
                        for root in [i,i+Eyelid.vertices] {
                            for step in -7...7 {
                                // The first/last visible sample at 1 mm stations.
                                // Only the skin and cornea participate in this pass.
                                let x=Int(vertices[root].x)+16*step
                                if x<0 || x>=width {continue}
                                let rows=stride(from:x,to:image.layer.count,by:width)
                                let samples=rows.filter{image.layer[$0]==30}
                                guard let a=samples.first,let b=samples.last,samples.count>18 else {continue}
                                let error=P(image.rim[a].x,image.rim[b].y)-1/32
                                rims.append(abs(error))
                                if error.x>0.26 {dries+=1}
                            }
                        }
                    }
                    var low=[P](repeating:P(1900,1900),count:2),high=[P.zero,P.zero]
                    var area:Float=0
                    for k in image.layer.indices where image.layer[k]==30 {
                        let x=k%width,eye=x<width/2 ? 0:1
                        let p=P(Float(x),Float(k/width))
                        low[eye]=simd_min(low[eye],p);high[eye]=simd_max(high[eye],p)
                        area+=1
                    }
                    area/=256
                    if phase==0 || phase==6 {
                        let pair=(0...1).map{(high[$0]-low[$0]+P(1,1))/16}
                        for extent in pair {
                            smallest=simd_min(smallest,extent);largest=simd_max(largest,extent)
                            open+=1
                        }
                        if phase==0 {
                            // Midpoint of the first few exposed columns at
                            // either end of the opening, in the eye plane.
                            // This is a visible angle, not a prediction
                            // of the hidden insertion of either tendon.
                            for eye in 0...1 {
                                func center(_ t:Int)->Float {
                                    var row:Float=0,count:Float=0
                                    for j in t..<(t+4) {
                                        for k in stride(from:j,to:image.layer.count,by:width) where image.layer[k]==30 {
                                            row+=Float(k/width);count+=1
                                        }
                                    }
                                    Study.require(count>0)
                                    return row/count
                                }
                                let x=Int(low[eye].x),stop=Int(high[eye].x)-3
                                let slope=(center(stop)-center(x))*(eye==1 ? 1:-1)/Float(stop-x)
                                let angle=atan(slope)*360/tau
                                let p=pair[eye]
                                print("opening",id,member.female,age,eye,p.x,p.y,angle)
                                if chart {
                                    // Orthographic samples in the projected eye plane.
                                    // Track the anatomy independently of refractive
                                    // shading and the saccade of the other eye.
                                    let root=i+eye*Eyelid.vertices,pole=m.v[root]
                                    let u=pole.p.w-16*(pole.p.w/16).rounded()
                                    let v=pole.c.w-16*(pole.c.w/16).rounded()
                                    let radius=Eyelid.pigmentRadius(Float(age))*16000
                                    let pupil=P(vertices[root].x,vertices[root].y)-radius*P(u,v)
                                    var lines=[Float]()
                                    // Step toward the temple in quarter-millimetres.
                                    // Interpolate no data across a sealed commissure.
                                    for j in -68...68 {
                                        let step=Int((pupil.x+Float(j*(eye==1 ? 4:-4))).rounded())
                                        let rows=stride(from:step,to:image.layer.count,by:width)
                                        let visible=rows.filter{image.layer[$0]==30}
                                        if let first=visible.first,let last=visible.last {
                                            lines.append((Float(first/width)-pupil.y)/16)
                                            lines.append((Float(last/width+1)-pupil.y)/16)
                                        } else {
                                            lines.append(-99)
                                            lines.append(-99)
                                        }
                                    }
                                    print("contour",id,member.female,age,eye,lines.map{String($0)}.joined(separator:" "))
                                    // Project the moving roots into that same frame.
                                    // Heights of individual hairs may exceed this envelope.
                                    let patch=Study.value(m.patches.first{$0.guideCount>0})
                                    let anchors=member.female ? BrowLine.woman:BrowLine.man
                                    Study.require(anchors.anchors.count==263)
                                    var roots=[Float]()
                                    for k in anchors.anchors.indices {
                                        let g=patch.guideStart+12*k
                                        let w=V(m.v[g].c.w,m.v[g+1].c.w,m.v[g+2].c.w)-(l.p.xyz+r.p.xyz)*0.5
                                        let u=dot(w,side)*1000
                                        if (u>0) != (eye==1) {continue}
                                        let x=u+(Float(width/2)-pupil.x)/16
                                        let y=dot(w,vertical)*1000+(Float(height/2)-pupil.y)/16
                                        roots.append(eye==1 ? x:-x)
                                        roots.append(y)
                                    }
                                    Study.require(roots.count>200 && roots.allSatisfy{$0.isFinite})
                                    print("brow",id,member.female,age,eye,roots.map{String($0)}.joined(separator:" "))
                                }
                            }
                        }
                        if phase==0 && age==29 {print("orbit",id,pair[0],pair[1],"area",area)}
                    }
                    if phase==3 {
                        leak=max(leak,area);shut+=1
                        if area>0 {
                            for eye in 0...1 where high[eye].x>=low[eye].x {
                                let p=vertices[i+eye*Eyelid.vertices]
                                print("exposed",id,member.female,age,eye,area,(low[eye]-P(p.x,p.y))/16,(high[eye]-P(p.x,p.y))/16)
                            }
                        }
                    }
                    if phase>0 {drift=max(drift,phase<=3 ? area-previous:previous-area)}
                    previous=area
                }
            }
        }
        let lower=rims.map{$0.x}.sorted(),upper=rims.map{$0.y}.sorted()
        let n=lower.count
        Study.require(n>156*people)
        for i in [n/2,n*95/100,n-1] {
            print("margin",i,n,"error mm",lower[i],upper[i],"off edge",dries)
        }
        print("orbit",open,"eyes mm",smallest,largest,"closed pairs",shut,"leak mm2",leak,"reversal mm2",drift)
        Study.require(lower[n*95/100]<0.15 && upper[n*95/100]<0.09 && dries==0)
        Study.require(open==12*people && shut==3*people && leak==0 && drift<1)
        Study.require(smallest.x>15 && smallest.y>3 && largest.x<36 && largest.y<12.5)
    }
    static func shutterTest(_ oblique:Bool=false) {
        let count=oblique ? 16:4
        var family=Lineage(rng:RNG(seed:3522))
        for _ in 0..<max(5,count) {_=family.register(0,0,"来訪")}
        for (name,lines) in [("maleComb",1600),("femaleComb",2448),("maleSpring",2070),("femaleSpring",1932)] {
            let comb=Surface.get(name)
            Study.require(comb.hairGuides==168+730+lines && Surface.get(name+"Low").hairGuides==0)
            let start=comb.vertices.count-14*comb.hairGuides
            for i in 0..<comb.hairGuides {
                let first=start+14*i
                for j in 0..<7 {
                    let a=comb.vertices[first+2*j],b=comb.vertices[first+2*j+1]
                    Study.require(a.c.w==b.c.w && length(a.p.xyz-b.p.xyz)<0.003)
                    if j>0 {Study.require(a.c.w>comb.vertices[first+2*j-2].c.w)}
                }
            }
            print("hair",name,comb.hairGuides,"guides",7*comb.hairGuides,"stations")
        }
        var worst:Float=0,checked=0
        for id in 0..<count {
            let first=Study.value((0...6600).first {k in EyeMotion(Float(k)*0.001,id,ConversationPose(),nil).blink>=0.9999})
            let a=Person(species:0,p:.zero,goal:.zero,identity:id)
            for age in [8,27,74] {
                family.members[id].born = -yearTicks*age
                func model(_ t:Float,_ fraction:Float)->Mesh {
                    let m=Mesh()
                    m.human(a,id,true,t,true,family.members[id],0,nil,ConversationPose(),fraction)
                    return m
                }
                let neutral=model(0.14,1),later=model(0.14,6.8)
                Study.require(neutral.v.count==later.v.count && zip(neutral.v,later.v).allSatisfy{$0.p==$1.p})
                let face=model(Float(first+12)*0.001,1)
                let open=FaceProjection.visibleIris(neutral,0)
                Study.require(open>25)
                var areas=[Float]()
                let elevations:[Float]=oblique ? [-0.255,0,0.241]:[0]
                let angles:[Float]=oblique ? [-1.18,-0.94,-0.51,0,0.51,0.94,1.18]:[-0.94,-0.48,0,0.48,0.94]
                for a in elevations {
                    for h in angles {areas.append(FaceProjection.visibleIris(face,h,a))}
                }
                worst=max(worst,areas.max() ?? 0)
                checked+=areas.count
                print("closure",family.members[id].female,id,age,"open mm²",open,"closed",areas)
            }
        }
        Study.require(worst==0)
        print("closure",checked,"directions, max residual mm²",worst)
    }
    // Integrate each plane over its inner 2.13 m. Exclude the few
    // centimetres by the border where rays leave the window.
    static func verifyLight(_ r:Renderer,_ key:String) {
        Study.require(r.patches.active)
        let t=Study.value(r.patches.atlas)
        let side=t.width/2,stride=((t.width*2+255)/256)*256
        let out=Study.value(r.device.makeBuffer(length:stride*t.height,options:.storageModeShared))
        let cmd=Study.value(r.queue.makeCommandBuffer())
        let blit=Study.value(cmd.makeBlitCommandEncoder())
        blit.copy(from:t,sourceSlice:0,sourceLevel:0,sourceOrigin:MTLOrigin(x:0,y:0,z:0),
                  sourceSize:MTLSize(width:t.width,height:t.height,depth:1),to:out,destinationOffset:0,
                  destinationBytesPerRow:stride,destinationBytesPerImage:stride*t.height)
        blit.endEncoding();cmd.commit();cmd.waitUntilCompleted()
        Study.require(cmd.status == .completed)
        let samples=out.contents().bindMemory(to:Float16.self,capacity:out.length/2)
        let inner=(side/6)..<(side-side/6)
        for k in 0..<4 {
            var total:Double=0,sq:Double=0,high:Double=0,dark=0
            for y in inner {
                let base=(y+k/2*side)*(stride/2)+(k%2)*side
                for x in inner {
                    let value=Double(samples[base+x])
                    Study.require(value.isFinite && value>=0)
                    if value==0 {dark+=1}
                    total+=value;sq+=value*value;high=max(high,value)
                }
            }
            let count=Double(inner.count*inner.count),avg=total/count
            let spread=sqrt(max(0,sq/count-avg*avg))
            print("sunpatch",key,k,"mean",avg,"std",spread,"max",high,"zero",dark)
            Study.require(abs(avg-1)<0.1 && Double(dark)<0.001*count)
        }
    }
    static func bufferDepth(_ r:Renderer) -> MTLBuffer {
        let t=Study.value(r.depth)
        let width=t.width,height=t.height
        let out=Study.value(r.device.makeBuffer(length:width*height*4,options:.storageModeShared))
        let cmd=Study.value(r.queue.makeCommandBuffer())
        let blit=Study.value(cmd.makeBlitCommandEncoder())
        blit.copy(from:t,sourceSlice:0,sourceLevel:0,sourceOrigin:MTLOrigin(x:0,y:0,z:0),
                  sourceSize:MTLSize(width:width,height:height,depth:1),to:out,destinationOffset:0,
                  destinationBytesPerRow:width*4,destinationBytesPerImage:width*height*4)
        blit.endEncoding();cmd.commit();cmd.waitUntilCompleted()
        Study.require(cmd.status == .completed)
        return out
    }
    // One isolated sample must not count as a difference in water coverage.
    // Compare AB, BA, AB in that order. All five other values must also
    // agree with the dry render. Reject any repeated difference, a change
    // in depth at the water pass, or a flash of >= 1/16 of the 8-bit range.
    static func offWaterDrift(_ abbaab:[Int],dry:Int,sameDepth:Bool)->Bool {
        guard sameDepth,abbaab.count==6,
              let least=abbaab.min(),let most=abbaab.max(),most-least<16 else {return false}
        for extreme in [least,most] where abs(extreme-dry)>1 {
            let kept=abbaab.filter{$0 != extreme}
            guard kept.count==5 else {continue}
            let low=min(dry,kept.min()!),high=max(dry,kept.max()!)
            if high-low<=1 && max(low-extreme,extreme-high)>1 {return true}
        }
        return false
    }
    static func checkWaterControls() {
        func accepts(_ values:[Int],_ dry:Int=70,_ depth:Bool=true)->Bool {
            offWaterDrift(values,dry:dry,sameDepth:depth)
        }
        for i in 0..<6 {
            var samples=[70,71,70,70,71,70]
            samples[i]=i%2==0 ? 68:74
            Study.require(accepts(samples))
            Study.require(!accepts(samples,70,false))   // surface occupies this pixel
            Study.require(!accepts(samples,64))         // indirect colour change
        }
        Study.require(!accepts([70,72,72,70,70,72]))   // reproducible, even by two
        Study.require(!accepts([72,70,70,72,72,70]))
        Study.require(!accepts([70,73,70,70,70,73]))   // intermittent on B
        Study.require(!accepts([73,70,70,73,70,70]))   // intermittent on A
        Study.require(!accepts([70,255,70,70,70,70]))
    }

    // Inspect every channel that crosses the one-level threshold in any
    // of the three pairs. Only needed when the first full-frame pair differs.
    static func diagnoseWater(_ key:String,_ renderer:Renderer,_ a:[UInt8],_ b:[UInt8],
                              sample:(Bool)->[UInt8])->Bool {
        let b1=sample(true),a1=sample(false)
        let a2=sample(false),za=bufferDepth(renderer)
        let b2=sample(true),zb=bufferDepth(renderer)
        WaterSheet.omitForControl=true
        let dry=sample(false)
        WaterSheet.omitForControl=false
        let zd=bufferDepth(renderer)
        defer {withExtendedLifetime((za,zb,zd)) {}}
        let count=a.count/4
        let ap=za.contents().bindMemory(to:Float.self,capacity:count)
        let bp=zb.contents().bindMemory(to:Float.self,capacity:count)
        let dp=zd.contents().bindMemory(to:Float.self,capacity:count)
        var isolated=0,rejected=0
        for i in a.indices where a[i] != b[i] || a1[i] != b1[i] || a2[i] != b2[i] {
            if abs(Int(a[i])-Int(b[i]))<=1 && abs(Int(a1[i])-Int(b1[i]))<=1 &&
                abs(Int(a2[i])-Int(b2[i]))<=1 {continue}
            let p=i/4
            let same=ap[p]==dp[p] && bp[p]==dp[p]
            let samples=[a[i],b[i],b1[i],a1[i],a2[i],b2[i]].map(Int.init)
            if offWaterDrift(samples,dry:Int(dry[i]),sameDepth:same) {
                isolated+=1
            } else {
                if rejected==0 {print("water-residual",key,"channel",i,"ABBAAB",samples,"dry",dry[i],"depth",ap[p],bp[p],dp[p])}
                rejected+=1
            }
        }
        print("water-control",key,"isolated-off-water",isolated,"rejected",rejected)
        return rejected==0
    }

    static func testBranches() {
        let cap=Mesh()
        cap.mapleSpray(3,beads:true)
        validate(cap)
        let leaf=Piece.spray.shape(3)
        validate(leaf)
        let count=cap.v.count/61
        Study.require(count>70 && count<400 && cap.v.count==count*61)
        print("dew per spray",count,cap.i.count/3)
        var forks=0,leaves=0
        var worst:Float=0
        for seed:UInt64 in [3,7,13,81,491,1204,11925,152701] {
            var a=RNG(seed:seed),b=a
            let plain=Mesh(), tree=Mesh(instanced:true)
            let color=rgb(0x829d42)
            plain.maple(.zero,1,color,&a)
            tree.maple(.zero,1,color,&b)
            Study.require(a.seed==b.seed)
            plain.foliage(V(1.2,0.53,-3.27),V(0.46,0.48,0.44),color,32,&a)
            tree.foliage(V(1.2,0.53,-3.27),V(0.46,0.48,0.44),color,32,&b)
            Study.require(a.seed==b.seed)
            let branches=tree.parts.filter{$0.shape == .limb}
            let sprays=tree.parts.filter{$0.shape == .spray}
            Study.require(sprays.count==4*27*11+32)
            var joins=[V:Int]()
            for item in tree.parts where item.shape == .limb || item.shape == .spray {
                let s=item.transform,q=s.anchor.xyz
                joins[q,default:0]+=1
                Study.require([s.x,s.y,s.z].allSatisfy{
                    let size=length_squared($0.xyz)
                    return size.isFinite && size>1e-13
                })
                if item.shape == .limb {forks+=1}
                else {leaves+=1}
                if item.shape == .limb && s.y.w==0 {continue}
                var delta=Float.greatestFiniteMagnitude
                for stem in branches {
                    let t=stem.transform
                    if t.x.w != s.y.w {continue}
                    delta=min(delta,length_squared(t.anchor.xyz+t.z.xyz-q))
                }
                Study.require(delta<0.00000000002)
                worst=max(worst,sqrt(delta))
            }
            let widest=Study.value(joins.values.max())
            Study.require(widest<=3)
        }
        print("branches",forks,"sprays",leaves,"joint error mm",worst*1000)
    }
    static func testRoadside() {
        let d=Study.value(MTLCreateSystemDefaultDevice())
        for entry:Piece in [.undergrass,.trefoil,.clover] {
            var counts=[Int]()
            for level in 0...3 {
                let mesh=entry.shape(level)
                Study.require(mesh.i.allSatisfy{Int($0)<mesh.v.count})
                Study.require(mesh.v.allSatisfy{
                    let l=length_squared($0.n.xyz)
                    return $0.p.xyz.x.isFinite && length_squared($0.p.xyz).isFinite &&
                           $0.p.w.isFinite && $0.n.w.isFinite && l>0.93 && l<1.08
                })
                counts.append(mesh.i.count/3)
                let radius:Float=entry == .undergrass ? 0.291:0.195
                let reach=mesh.v.map{length($0.p.xyz)}.max() ?? 0
                Study.require(reach*1.25+0.016<radius)
            }
            print("roadside",entry,counts)
        }
        var total=0
        for seed:UInt64 in [13,37,81,204] {
            var w=World(seed:seed)
            let key=Study.value(Roadside.Key(w,nil))
            let patch=Roadside(w,nil,key,d)
            let first=Study.value(patch.batch.parts).items
            let plants=first.filter{$0.shape == .clover}
            Study.require(!plants.isEmpty)
            w.rain=true;w.tick+=438
            Study.require(key==Roadside.Key(w,nil))
            w.lots[3]=Lot(use:.home)
            let next=Study.value(Roadside.Key(w,nil))
            Study.require(next != key)
            let change=Study.value(Roadside(w,nil,next,d).batch.parts)
            let anchors=Set(first.map{$0.transform.anchor})
            Study.require(change.items.allSatisfy{anchors.contains($0.transform.anchor)})
            w.era=3
            Study.require(Roadside.Key(w,nil)==nil)
            total+=plants.count
        }
        print("roadside seeds",4,"heads",total)
    }
    static func testPools(){
        let center=pos(P(1.75 * Float.pi,0))
        let view=ViewCone(Camera(center:center,yaw:1.288,pitch:0.38,radius:2),3840,2160,.zero)
        var w=World(seed:81)
        Study.require(RainPool.pools(w,view,nil).isEmpty)
        w.rain=true
        let low=Study.value(RainPool.pools(w,view,nil).min{distance_squared($0.xyz,center)<distance_squared($1.xyz,center)})
        w.reservoir.wetTop=1;w.reservoir.fast=0.49
        let high=RainPool.pools(w,view,nil)
        let pool=Study.value(high.min{distance_squared($0.xyz,center)<distance_squared($1.xyz,center)})
        Study.require(pool.y>low.y && low.y>0.533 && abs(pool.x-center.x)<0.0001)
        w.rain=false
        let drying=Study.value(RainPool.pools(w,view,nil).min{distance_squared($0.xyz,center)<distance_squared($1.xyz,center)})
        Study.require(drying.y<pool.y && drying.y>0.533)
        w.setting.volcano=true
        Study.require(RainPool.pools(w,view,nil).isEmpty)
        w.setting.volcano=false;w.era=3
        Study.require(RainPool.pools(w,view,nil).isEmpty)
        var civil=early()
        civil.rain=true
        Study.require(RainPool.pools(civil,view,nil).isEmpty)
        civil.lots[0]=Lot();civil.season?.camp=nil;civil.season?.settled=nil
        Study.require(Footpaths.Layout(civil)==nil && RainPool.pools(civil,view,nil).isEmpty)

        var eventCount=0
        for rate:Float in [12,24,30,60,120] {
            var history=PressureWaves()
            func paw(_ h:Float,_ id:Int=4)->Footprint {
                Footprint(center:center,direction:south,size:0.84,paws:[center+up*h],owner:id)
            }
            let dt=1/rate
            Study.require(history.sample(0,[paw(0.03)],high).count==1)
            let hits=history.sample(dt,[paw(0.0001)],high)
            Study.require(hits.count==2 && hits[1].z>0 && hits[1].z<dt && hits[1].x==center.x)
            for _ in 0..<4 {Study.require(history.sample(dt,[paw(0)],high)==hits)}
            for f in 2...Int(rate) {
                let probe=history.sample(Float(f)*dt,[paw(0)],high)
                Study.require(probe.count<=2)
                if f==Int(rate) {Study.require(probe.count==1)}
            }
            Study.require(history.sample(0,[paw(0.03)],high).count==1)
            Study.require(history.sample(dt,[paw(0),paw(0.03,3)],high).count==2)
            Study.require(history.sample(dt*2,[paw(0),paw(0,3)],high).count==3)
            Study.require(history.sample(dt*1.5,[paw(0)],high).count==1)
            Study.require(history.sample(dt*2,[paw(0.035)],high).count==1)
            Study.require(history.sample(dt*2.5,[paw(0,3)],high).count==1)
            Study.require(history.sample(dt*3,[paw(0.03,3)],high).count==1)
            Study.require(history.sample(dt*3+1,[paw(0,3)],high).count==1)
            eventCount+=3
        }
        print("pools height mm",(low.y-center.y)*1000,(pool.y-center.y)*1000,(drying.y-center.y)*1000,
              "landings",eventCount,"paused, held, rewind, switch and seek passed")
    }
    static func seams(_ r:Renderer,_ view:String,_ world:World,_ out:MTLTexture) {
        let bed=r.topsoil
        defer {bed.disabled=false;bed.flat=false}
        let n=out.width*out.height
        func z(_ disabled:Bool)->MTLBuffer {
            bed.disabled=disabled
            bed.flat=true
            let cmd=r.draw(world,out)
            cmd.commit();cmd.waitUntilCompleted()
            Study.require(cmd.status == .completed)
            return bufferDepth(r)
        }
        // Suppress only the displacement, retaining all tessellation edges.
        // Looking straight down through a missing patch would reveal a far
        // background, even if its colour happened to look like the soil.
        let a=z(true),b=z(false)
        var holes=0,jumps=0,isolated=0,maxDelta:Float=0
        withExtendedLifetime((a,b)) {
            let p=a.contents().bindMemory(to:Float.self,capacity:n)
            let q=b.contents().bindMemory(to:Float.self,capacity:n)
            for k in 0..<n where p[k] != q[k] {
                if (p[k]==1) != (q[k]==1) {holes+=1}
                let d=abs(p[k]-q[k])
                if d>0.001 {
                    jumps+=1
                    // A grazing ray across the bank can legitimately see
                    // over its crest when the original coarse diagonal is
                    // re-triangulated. A hole would instead expose a new
                    // layer unrelated to the surrounding depth samples.
                    let x=k%out.width,y=k/out.width
                    var adjacent=false
                    for j in max(0,y-1)...min(out.height-1,y+1) {
                        for i in max(0,x-1)...min(out.width-1,x+1) {
                            let at=j*out.width+i
                            if abs(q[k]-p[at])<0.0006 {adjacent=true}
                        }
                    }
                    if !adjacent {isolated+=1}
                }
                maxDelta=max(maxDelta,d)
            }
        }
        print("soil-check",view,"sky",holes,"above0.001",jumps,"isolated",isolated,"max",maxDelta)
    }
    static func gridRanges(){
        let d=SoilGrid.side*6,end=d*SoilGrid.side+312
        var tested=0
        // Include the first and last clipped row and ranges that neither
        // start nor end on a cell edge, as in the static draw list.
        for (x,z,nx,nz) in [(1,1,84,84),(113,110,85,85),(276,276,83,83),(358,341,1,18)] {
            let first=18+6*x+z*d
            let bed=SoilWindow(first:first,limit:first+d*nz,width:nx*6)
            for count in [3,1536,4443,end] {
                var cursor=0
                for start in stride(from:0,to:end,by:count) {
                    let range=start..<min(end,start+count)
                    bed.remaining(range){part in
                        Study.require(part.lowerBound>=range.lowerBound && part.upperBound<=range.upperBound)
                        for i in stride(from:part.lowerBound,to:part.upperBound,by:3) {
                            if cursor>=first && cursor<bed.limit && (cursor-first)%d==0 {cursor+=bed.width}
                            Study.require(cursor==i,"terrain indices missing or duplicated")
                            cursor+=3
                        }
                    }
                }
                Study.require(cursor==end)
                tested+=1
            }
        }
        print("terrain-ranges",tested)
    }
    static func depthTest(_ r:Renderer,_ scene:String,_ world:World,_ out:MTLTexture) {
        let saved=r.wholeScene,raw=r.fittings.rawLeaves,broad=r.broadPass
        defer {r.wholeScene=saved;r.broadPass=broad;r.fittings.rawLeaves=raw}
        // Same exposure, all static geometry, then all coverage tests and
        // the general foliage shader. Compare depth independently of colour.
        let n=out.width*out.height
        let a=bufferDepth(r)
        for mode in ["same","whole","opaque","broad"] {
            r.wholeScene=mode != "same"
            r.broadPass=mode=="opaque" || mode=="broad"
            r.fittings.rawLeaves=mode=="broad"
            let cmd=r.draw(world,out)
            cmd.commit();cmd.waitUntilCompleted()
            Study.require(cmd.status == .completed)
            let b=bufferDepth(r)
            var changed=0,deep=0,holes=0,maxDelta:Float=0
            withExtendedLifetime((a,b)) {
                let p=a.contents().bindMemory(to:Float.self,capacity:n)
                let q=b.contents().bindMemory(to:Float.self,capacity:n)
                for k in 0..<n where p[k] != q[k] {
                    changed+=1
                    let d=abs(p[k]-q[k])
                    if d>1e-6 {deep+=1}
                    if (p[k]==1) != (q[k]==1) {holes+=1}
                    maxDelta=max(maxDelta,d)
                }
            }
            print("depth-check",scene,mode,"pixels",n,"changed",changed,"above1e-6",deep,
                  "sky",holes,"max",maxDelta)
            if mode=="whole" {Study.require(changed==0,"visible geometry changed under culling") }
        }
    }
    // Reference for a held pose only. Integrate a centred 4x4 subpixel
    // grid in display space, cropping the same central window as Crawl.
    // The baseline and trial paths use the same poses and lens.
    struct Plate {
        var values=[UInt16]()
        let reference:Bool
        init(_ save:Bool){reference=save}
        mutating func sample(_ key:String,_ j:Int,_ tex:MTLTexture) throws {
            let w=min(tex.width/2,tex.height*4/5),h=tex.height/2
            let area=w*h
            var bytes=[UInt8](repeating:0,count:area*4)
            let rect=MTLRegionMake2D((tex.width-w)/2,(tex.height-h)/2,w,h)
            tex.getBytes(&bytes,bytesPerRow:4*w,from:rect,mipmapLevel:0)
            let path=URL(fileURLWithPath:key+"-reference.luma")
            if j==0 {values=[UInt16](repeating:0,count:area)}
            for i in 0..<area {
                let b=Int(bytes[4*i]),g=Int(bytes[4*i+1]),r=Int(bytes[4*i+2])
                values[i]+=UInt16((18*b+183*g+55*r+128)>>8)
            }
            if reference {
                if j==15 {
                    try values.withUnsafeBytes { try Data($0).write(to:path,options:.withoutOverwriting) }
                }
                return
            }
            let src=try Data(contentsOf:path)
            Study.require(src.count==area*2)
            var s=0,energy=0,large=0,near=0,wide=0
            src.withUnsafeBytes { raw in
                let baseline=raw.bindMemory(to:UInt16.self)
                for i in 0..<area {
                    let b=Int(baseline[i])
                    let d=abs(b-16*Int(values[i]))
                    s+=d;energy+=d*d
                    if d>192 {large+=1}
                    if i%w>=8 {
                        near+=abs(b-Int(baseline[i-1]))
                        wide+=abs(b-Int(baseline[i-8]))
                    }
                }
            }
            let n=Double(area),m=Double((w-8)*h)*16
            func x(_ v:Double)->String{String(format:"%.3f",v)}
            print("plate",key,area,"mean",x(Double(s)/(n*16)),"rms",x(sqrt(Double(energy)/n)/16),
                  "over12",large,"one",x(Double(near)/m),"eight",x(Double(wide)/m))
        }
    }
    // Hold the pose, focus, lighting and world clock stationary. Translate
    // the projection a single output pixel to the right in eight steps.
    // For each point in the centre, measure how far its short luminance
    // history escapes the interval bracketed by its two endpoint samples.
    struct Crawl {
        var start=[Int](),low=[Int](),high=[Int]()
        mutating func sample(_ key:String,_ j:Int,_ tex:MTLTexture) {
            let w=min(tex.width/2,tex.height*4/5),h=tex.height/2
            let area=w*h
            var bytes=[UInt8](repeating:0,count:area*4)
            let rect=MTLRegionMake2D((tex.width-w)/2,(tex.height-h)/2,w,h)
            tex.getBytes(&bytes,bytesPerRow:4*w,from:rect,mipmapLevel:0)
            var x=[Int](repeating:0,count:area)
            for i in 0..<area {
                let b=Int(bytes[4*i]),g=Int(bytes[4*i+1]),r=Int(bytes[4*i+2])
                x[i]=(18*b+183*g+55*r+128)>>8
            }
            if j==0 {start=x;low=x;high=x;return}
            if j<8 {
                for i in 0..<area {
                    low[i]=min(low[i],x[i]);high[i]=max(high[i],x[i])
                }
                return
            }
            var sum=0,large=0,energy=0,neighbour=0,contrast=0
            for i in 8..<area {
                let excursion=max(high[i]-max(x[i],start[i]),min(x[i],start[i])-low[i])
                sum+=excursion;energy+=excursion*excursion
                if excursion>12 {large+=1}
                if i%w>=8 {
                    neighbour+=abs(x[i]-x[i-1])
                    contrast+=abs(x[i]-x[i-8])
                }
            }
            let n=Double(area-8),m=Double((w-8)*h)
            func value(_ v:Double)->String {String(format:"%.3f",v)}
            print("crawl",key,area-8,"mean",value(Double(sum)/n),"rms",value(sqrt(Double(energy)/n)),
                  "over12",large,"one",value(Double(neighbour)/m),"eight",value(Double(contrast)/m))
        }
    }
    /// Clip triangles to the full width of each rolling envelope before
    /// projecting onto the wheel plane. Testing just vertices will miss
    /// a floor or a seat base spanning the middle of a moving tyre.
    static func wheelBore(_ body:Mesh,_ model:Int)->Float {
        let truck=model==0
        let axles=MotorPose.axles(model)
        let height=RoadWheel.loaded(truck)
        let radius=height+0.0055
        let reach:Float=truck ? 0.644:0.646
        let half:Float=truck ? 0.079:0.084
        var clearance:Float=20
        var location=V.zero
        var atMaterial:Float=0
        func clip(_ poly:[V],_ dir:Float,_ edge:Float)->[V] {
            guard var last=poly.last else {return []}
            var result=[V]()
            var d=dir*(last.x-edge)
            for p in poly {
                let next=dir*(p.x-edge)
                if (d>0) != (next>0) {
                    result.append(last+(p-last)*(d/(d-next)))
                }
                if next>=0 {result.append(p)}
                last=p;d=next
            }
            return result
        }
        for i in stride(from:0,to:body.i.count,by:3) {
            let first=body.v[Int(body.i[i])]
            let a=first.p.xyz,b=body.v[Int(body.i[i+1])].p.xyz,c=body.v[Int(body.i[i+2])].p.xyz
            let axis=first.n.w
            if axis==160 || min(a.y,b.y,c.y)>height+radius+0.05 {continue}
            let lo=min(a.x,b.x,c.x),hi=max(a.x,b.x,c.x)
            if lo > reach+half || hi < -reach-half || (lo > -reach+half && hi < reach-half) {continue}
            for s:Float in [-1,1] {
                let x=reach*s
                if hi<x-half || lo>x+half {continue}
                let poly=clip(clip([a,b,c],1,x-half),-1,x+half)
                if poly.isEmpty {continue}
                for z in [axles.x,axles.y] {
                    if min(a.z,b.z,c.z)>z+0.41 || max(a.z,b.z,c.z)<z-0.41 {continue}
                    var signs=0,area:Float=0,r:Float=10
                    let center=P(height,z)
                    var u=P(poly.last!.y,poly.last!.z)-center
                    for p in poly {
                        let v=P(p.y,p.z)-center
                        let gap=v-u
                        let t=sat(-dot(u,gap)/max(1e-20,dot(gap,gap)))
                        r=min(r,length(u+t*gap))
                        let wedge=u.x*v.y-u.y*v.x
                        if wedge>1e-9 {signs |= 1}
                        if wedge < -1e-9 {signs |= 2}
                        area+=wedge
                        u=v
                    }
                    if signs != 3 && abs(area)>1e-8 {r=0}
                    if r-radius<clearance {
                        clearance=r-radius;location=a;atMaterial=axis
                    }
                }
            }
        }
        print("wheel well",model,"mm",clearance*1000,"nearest",location,atMaterial)
        return clearance
    }
    // Conservative silhouettes for the lower door, wheel tread, upper
    // cabin and mirror. Negative numbers indicate overlap with that proxy,
    // rather than an exact intersection with the coachwork.
    static func curbDistance(_ point:V,_ car:MotorPose)->Float {
        let x=(point.x-car.p.x)*sin(car.yaw)
        let y=point.y-RoadWheel.floor
        let z=abs(point.z-car.p.y)
        let shell=max(abs(x)-1.686,z-0.762)
        let low=max(shell,0.144-y,y-0.94)
        let truck=car.model==0
        let axles=MotorPose.axles(car.model)
        let axis=min(abs(x-axles.x),abs(x-axles.y))
        let ty=RoadWheel.loaded(truck)
        let tire=max(z-0.768,sqrt(axis*axis+(y-ty)*(y-ty))-ty)
        let end:Float=truck ? 1.69:car.model==2 ? 1.49:1
        let start:Float=truck ? 0.204:-1.61
        let top:Float=truck ? 1.76:car.model==2 ? 1.84:1.57
        let high=max(start-x,x-end,z-0.72,0.94-y,y-top)
        let mirror=max(abs(x-(truck ? 1.2:car.model==2 ? 1.06:0.638))-0.25,abs(y-1.045)-0.16,z-0.942)
        return min(low,tire,high,mirror)
    }
    // Signed distance to the painted cap and its backing flange in the
    // mirror's own tilted coordinate system. Rounded corners and bevels
    // are still filled, so a negative value only denotes a candidate.
    static func passingMirror(_ point:V,_ car:MotorPose)->Float {
        let x=abs(point.z-car.p.y)-0.824
        let y=point.y-RoadWheel.floor-(car.model==0 ? 1.079:car.model==2 ? 1.029:0.988)
        let z=(point.x-car.p.x)*sin(car.yaw)-(car.model==0 ? 1.308:car.model==2 ? 1.133:0.640)
        let lateral=x*0.974727+z*0.223396
        let depth=z*0.974727-x*0.223396
        let paint=max(abs(lateral)-0.0905,abs(y)-0.069,abs(depth)-0.063)
        let backing=max(abs(lateral)-0.0955,abs(y)-0.0685,abs(depth+0.054)-0.0155)
        return min(paint,backing)
    }
    static func passingSurvey(_ reference:Bool) {
        for seed:UInt64 in [81,13,37] {
            var w=World(seed:seed)
            for _ in 0..<34200 {w.step()}
            var samples=[0,0,0],hits=samples,danger=samples,housing=samples
            var closeHits=0,closeTotal=0,nearest:Float=100,nearCap:Float=100
            var closest=[Float](repeating:10,count:3)
            let m=Mesh(instanced:true)
            m.paving=Paving.Layout(w).map(Paving.Plan.init)
            for _ in 0..<338 {
                w.step()
                if w.era != 4 {continue}
                for (j,a) in w.people.enumerated() where a.trip==nil {
                    let row=Int(round(a.p.y/10))
                    if abs(row)>3 || abs(a.p.y-Float(row)*10)>1.83 {continue}
                    let k=(row+3)*2+(a.p.x<0 ? 0:1)
                    if m.paving?.permitsCar(k)==false {continue}
                    let car=MotorPose(k,w.seconds)
                    if abs(a.p.x-car.p.x)>2.72 {continue}
                    let i=a.species
                    if i==0 && abs(a.p.y-car.p.y)>1.61 {continue}
                    samples[i]+=1
                    // Reuse the same main-thread path, with no retained state.
                    let dummy=Mesh(instanced:true)
                    dummy.paving=m.paving
                    dummy.pose(w.footing(a.p,m.paving),a.heading)
                    let free = i==0 && !reference && !ConversationPose(w,a,1).engaged && ServicePose(w,a,1)==nil
                    let giveRoom:Float=free ? MotorPose.room(a,w.seconds,m.paving):0
                    if i==0 {
                        dummy.human(a,a.identity ?? j,true,w.seconds,false,w.resident(a),w.familyTime,aside:giveRoom)
                    } else {
                        dummy.companion(a,j,w,1,false)
                    }
                    var margin:Float=10,part:Float=0,mirror:Float=10
                    for v in dummy.v {
                        let d=curbDistance(v.p.xyz,car)
                        if d<0.18 {mirror=min(mirror,passingMirror(v.p.xyz,car))}
                        if d<margin {margin=d;part=v.n.w}
                    }
                    if i==0 && abs(a.p.x-car.p.x-copysign(car.model==0 ? 1.308:car.model==2 ? 1.133:0.640,car.p.x))<0.624 && a.pace>0.005 {
                        let portrait=Mesh(instanced:true)
                        portrait.paving=m.paving
                        portrait.pose(w.footing(a.p,m.paving),a.heading)
                        portrait.human(a,a.identity ?? j,true,w.seconds,true,w.resident(a),w.familyTime,aside:giveRoom)
                        var d:Float=10,c:Float=10
                        for v in portrait.v where v.p.y>0.634 && v.p.y<2.502 {
                            d=min(d,curbDistance(v.p.xyz,car))
                            c=min(c,passingMirror(v.p.xyz,car))
                        }
                        if c<0 {closeHits+=1}
                        closeTotal+=1
                        if d<nearest || c<nearCap {print("cap",seed,w.tick,j,car.model,d,c,a.p,a.heading)}
                        nearest=min(nearest,d);nearCap=min(nearCap,c)
                    }
                    if mirror<0 {housing[i]+=1}
                    if margin<0 {hits[i]+=1}
                    if margin<0.04 {danger[i]+=1}
                    if margin<closest[i] {
                        closest[i]=margin
                        print("closest",seed,w.tick,"id",j,i,"part",part,"gap",margin,a.p,a.heading,"car",k,car.p,"atCup",a.atCup != nil)
                    }
                }
            }
            print("near",seed,closeTotal,"gap",nearest,"cap",nearCap,"hits",closeHits)
            print("curb",seed,w.era,"sampled",samples,"overlap",hits,"within40mm",danger,"cap",housing,"min",closest)
            Study.require(samples.allSatisfy{$0>100} && closeTotal>100)
            if !reference {
                Study.require(housing==[0,0,0] && closeHits==0)
                Study.require(nearCap>0.016 && closest.allSatisfy{$0>0.015})
            }
        }
    }
    static func vehicleTest() {
        wheelTest()
        var roles=[Piece:Int]()
        for (j,shape) in [Piece.carrier,.hatch,.minibus].enumerated() {
            let truck=j==0
            let wheel:Piece=truck ? .piercedWheel:.castWheel
            let glass=[Piece.carrierGlass,.hatchGlass,.busGlass][j]
            for l in 0...3 {
                let body=shape.shape(l),windshield=glass.shape(l)
                validate(body)
                validate(windshield)
                let w=wheel.shape(l).i.count/3
                let total=(body.i.count+windshield.i.count)/3+w*4
                print("auto",shape,l,"chassis",body.i.count/3,"panes",windshield.i.count/3,"wheel",w,"total",total)
                if l==3 {roles[shape]=total}
                Study.require(windshield.v.allSatisfy{Int($0.n.w+0.5)==152 || Int($0.n.w+0.5)==159})
                let room=wheelBore(body,j)
                Study.require(room>0.002 && room<0.08)
            }
        }
        var peakLag:Float=0,step:Float=0,slip:Float=0
        var count=0
        for j in 0..<14 {
            let loaded=RoadWheel.loaded(j%3==0)
            var previous=MotorPose(j,0)
            for frame in 1...1200 {
                let t=Float(frame)/60
                let p=MotorPose(j,t),q=Car(j,t)
                let move=abs(p.p.x)-abs(previous.p.x)
                slip=max(slip,abs((p.turn-previous.turn)*loaded-move))
                step=max(step,abs(move))
                peakLag=max(peakLag,distance(p.p,q.p))
                Study.require(p.yaw==previous.yaw && p.p.y==q.p.y)
                previous=p
                count+=1
            }
        }
        print("traffic frames",count,"max change mm",step*1000,"lag from archive mm",peakLag*1000,"linear mismatch mm",slip*1000,"full",roles)
        Study.require(step<0.084 && peakLag<0.168 && slip<0.00001)
    }
    static func wheelTest() {
        for kind:Piece in [.castWheel,.piercedWheel] {
            let truck=kind == .piercedWheel
            let scale=RoadWheel.scale(truck)
            for level in 0...3 {
                let m=kind.shape(level)
                validate(m)
                var extent:Float=0,radius:Float=0
                // Convex hull of the *road* surface only. We measure the
                // loaded gap again at 720 alignments, not just the sides.
                var profile=[P]()
                for v in m.v {
                    let p=v.p.xyz*scale
                    let r=length(P(p.y,p.z))
                    extent=max(extent,abs(p.x))
                    radius=max(radius,r)
                    if r>RoadWheel.loaded(truck)-0.005 {profile.append(P(p.y,p.z))}
                }
                Study.require(!profile.isEmpty)
                var gap:Float=0
                for j in 0..<720 {
                    let a=Float(j)*tau/720
                    let dir=P(cos(a),sin(a))
                    var reach:Float=0
                    for v in profile {reach=max(reach,dot(v,dir))}
                    gap=max(gap,RoadWheel.loaded(truck)-reach)
                }
                print("tyre",kind,level,m.i.count/3,"radius",radius,"width",extent*2,"gap mm",1000*gap)
                Study.require(extent<=0.089 && radius<=0.279 && gap<(level==0 ? 0.003:0.0003))
            }
        }
    }
    static func frontageTest() {
        let items:[Piece]=[.potted,.airing,.landingBay,.balustrade,.ceramicGuard,.blueGuard,
                           .shadeColumn,.crownBand,.cedarScreen,.shadeFin,.lightShelf,.stonePier]
        var parts=[Piece:[Int]](),extents=[Piece:(V,V)]()
        for item in items {
            var counts=[Int](),low=V(repeating:50),high = -low
            for level in 0...3 {
                let m=item.shape(level)
                validate(m)
                counts.append(m.i.count/3)
                for v in m.v {
                    let p=v.p.xyz
                    low=min(low,p)
                    high=max(high,p)
                    Study.require(length_squared(v.n.xyz)>0.9)
                    if item == .airing && v.n.w==209 && p.y < -0.153 {
                        // In the strongest inward swing the fabric still
                        // clears the balusters, including the end bolts.
                        let shift=max(-p.y-0.139,0)
                        Study.require(abs(p.z)-0.020*shift*shift>0.046)
                    }
                }
            }
            Study.require(counts.sorted()==counts && counts[0]>0)
            parts[item]=counts;extents[item]=(low,high)
            print("frontage-item",item,counts,low,high)
        }
        var total=0,samples=Set<Int>()
        var landings=0,sheets=0,trees=0,guards=0
        var extent=V.zero,bound:Float=0
        for use in [Use.flat,.tower] {
            for plot in 0..<36 {
                let style=Frontage(use,plot)
                var rng=RNG(seed:UInt64(plot+112))
                let built=Mesh(instanced:true)
                let floors=built.storeys(use,plot,&rng)
                built.modernRooms(use,floors,V(repeating:0.75),plot,&rng)
                validate(built)
                var counts=[Int](repeating:0,count:4)
                var planned=0
                for i in 0..<floors {
                    for back in [true,false] {
                        guard let deck=style.deck(plot,i,back) else {continue}
                        Study.require(i>0 && deck.bays.lowerBound >= -2 && deck.bays.upperBound<=2)
                        let sign:Float=back ? -1:1
                        for k in deck.bays {
                            planned+=1
                            let x=Float(k)*1.21*sign
                            let o=V(x,Float(i)*2.85,2.71*sign)
                            // Every section of balcony has a deck and an
                            // outer guard. Every other bay has a full door.
                            for p in [Piece.landingBay,deck.barrier] {
                                let center=p == .landingBay ? o:o+V(0,0.195,0.981*sign)
                                Study.require(built.parts.contains {
                                    $0.shape==p && distance_squared($0.transform.anchor.xyz,center)<0.0000001
                                })
                                guards+=1
                            }
                            if k%2==0 {
                                let door=o+up*(0.211+2.202*0.5)
                                Study.require(built.parts.contains {
                                    $0.shape == .pane && distance_squared($0.transform.anchor.xyz,door)<0.0000001 &&
                                    abs($0.transform.y.y*1.594-2.202)<0.0001 && $0.transform.x.w==0
                                })
                            }
                        }
                    }
                }
                Study.require(planned==built.parts.filter{$0.shape == .landingBay}.count)
                for p in built.parts {
                    guard let (a,b)=extents[p.shape],let faces=parts[p.shape] else {continue}
                    let t=p.transform
                    var extra:Float=0
                    if p.shape == .potted {extra=0.047;trees+=1}
                    if p.shape == .airing {extra=0.037;sheets+=1}
                    if p.shape == .landingBay {landings+=1}
                    var r:Float=0
                    for x in [a.x,b.x] {
                        for y in [a.y,b.y] {
                            for z in [a.z,b.z] {
                                let q=t.x.xyz*x+t.y.xyz*y+t.z.xyz*z
                                let v=q+t.anchor.xyz
                                let margin=q.y>0 || p.shape == .airing ? extra:0
                                r=max(r,length(q)+margin)
                                let reach=V(abs(v.x),v.y,abs(v.z))+V(repeating:margin)
                                extent=max(extent,reach)
                                Study.require(v.y >= -0.036 && reach.x<3.6 && reach.z<3.891 && reach.y<=Float(floors)*2.85+0.053,
                                              "block \(plot) \(p.shape) outside parcel \(reach)")
                            }
                        }
                    }
                    Study.require(r<p.radius,"\(p.shape) radius \(r) exceeds \(p.radius)")
                    bound=max(bound,r/p.radius)
                    for j in 0...3 {counts[j]+=faces[j]}
                    total+=1
                }
                if samples.insert(style.rawValue).inserted {
                    print("street-side",style,plot,floors,counts,planned)
                }
            }
        }
        print("frontage-fit",total,extent,bound,"bays",landings,guards,"airing",sheets,"potted",trees)
        Study.require(guards==2*landings && landings>0 && sheets>0 && trees>0 && samples.count==5)
    }
    static func vineTest() {
        var w=World(seed:81)
        w.lots[1]=Lot(use:.flat)
        let calendar:[Pergola]=[.dormant,.dormant,.opening,.bloom,.bloom,.foliage,.foliage,.foliage,.foliage,.gold,.gold,.dormant]
        for south in [false,true] {
            w.setting.latitude=south ? -34:34
            for m in 0..<12 {
                w.tick=((m+8)%12)*4800
                Study.require(w.month==m && Pergola.view(w,1)==calendar[(m+(south ? 6:0))%12])
            }
        }
        w.tick=0
        w.setting.latitude=34
        for lot in [Lot(use:.flat,damage:1),Lot(use:.tower,work:8),Lot(use:.home),Lot()] {
            w.lots[1]=lot
            Study.require(Pergola.view(w,1) == .absent)
        }
        for knot in Pergola.knots {
            for p in knot.line.dropFirst() {
                if p.z>=1.13 {continue}
                // Clear of every 114 mm slat, and of the beams running
                // along z=±846 mm. The 2.83 mm stalk is rigid here.
                let gap=abs(p.x-0.162*(p.x/0.162).rounded())-0.057
                Study.require(gap>0.009 && abs(p.z)<0.714)
                Study.require(Pergola.suspended(p).y<=2.4211)
            }
        }
        var counts=[Piece:[Int]](),bounds=[Piece:Float]()
        var lowest:Float=0,spread:Float=0
        for part:Piece in [.vineStock,.pinnae,.raceme] {
            var sizes=[Int](),extent:Float=0
            for level in 0...3 {
                let body=part.shape(level)
                validate(body)
                sizes.append(body.i.count/3)
                for v in body.v {
                    let x=v.p.xyz
                    extent=max(extent,length(x))
                    if part == .raceme {
                        lowest=min(lowest,x.y)
                        spread=max(spread,length(P(x.x,x.z)))
                        let t=max(-x.y,0)
                        // Worst-case horizontal excursion in a gust, with
                        // a margin for vertical movement of the stalk.
                        let push=t*(0.039+0.054*t)*1.62
                        let lift=push*push/max(0.004,2*t)
                        let high=2.421+x.y*0.808+lift
                        let s=length(P(x.x,x.z))*1.06+push
                        Study.require(s<0.066 || high<2.268)
                        Study.require(s<0.01 || high<2.422)
                    }
                }
            }
            Study.require(sizes.sorted()==sizes && sizes[0]>0)
            counts[part]=sizes
            bounds[part]=extent
            print("vine-item",part,sizes,extent)
        }
        var n=0
        var flowers=0
        var gap:Float=9
        for j in w.lots.indices {
            w.lots[j]=Lot(use:.flat)
            let phase=Pergola.view(w,j)
            if phase == .absent {continue}
            Study.require(phase == .bloom)
            let flip:Float=j/5%2==1 ? -1:1
            for month in [Pergola.absent,.dormant,.opening,.bloom,.foliage,.gold] {
                let m=Mesh(instanced:true)
                m.vine(.zero,flip,j,month)
                validate(m)
                let stalks=m.parts.filter{$0.shape == .raceme}
                let leaves=m.parts.filter{$0.shape == .pinnae}
                Study.require(m.parts.isEmpty == (month == .absent))
                Study.require(stalks.isEmpty == (month != .bloom))
                Study.require(leaves.isEmpty == (month == .absent || month == .dormant))
                if month == .bloom {
                    Study.require(stalks.filter{$0.transform.y.w==1}.count==1)
                    flowers+=stalks.count*Mesh.flowersPerStem
                }
                var total=[Int](repeating:m.i.count/3,count:4)
                for p in m.parts {
                    n+=1
                    let a=p.transform
                    let size=Study.value(bounds[p.shape])
                    let width=length(a.x.xyz)
                    let h=length(a.y.xyz)
                    let used:Float
                    if p.shape == .raceme {
                        used=length(P(lowest*h,spread*width))+0.047
                        gap=min(gap,a.anchor.y+h*lowest)
                    } else if p.shape == .pinnae {
                        used=(size+0.019)*h
                    } else {used=size}
                    Study.require(used<=p.radius)
                    let per=Study.value(counts[p.shape])
                    for i in 0...3 {total[i]+=per[i]}
                }
                if j==1 {print("rooftop-vine",month,stalks.count,leaves.count,total)}
            }
        }
        print("checked",n,"florets",flowers,"min-height",gap)
        Study.require(n>0 && gap>1.76 && gap<1.96)
    }
    static func roofTest() {
        let items:[Piece]=[.promenade,.weatherDeck,.guardBay,.stairHead,.teaLoft,.roofArbor,.roofBed,.roofSeat,
                           .roofBirch,.pvModule,.roofVent,.roofStack,.roofPipes,.roofAerial,.cistern,.outdoor]
        var parts=[Piece:[Int]](),reach=[Piece:V](),low=[Piece:V](),high=[Piece:V]()
        for item in items {
            var counts=[Int](),a=V(repeating:50),b = -a
            var size=V.zero
            for level in 0...3 {
                let m=item.shape(level)
                validate(m)
                counts.append(m.i.count/3)
                for q in m.v {
                    let p=q.p.xyz
                    a=min(a,p);b=max(b,p)
                    size=max(size,V(length(p),length(p*V(1.066,1,1)),length(p*V(0.93,0.93,0.93))))
                }
            }
            Study.require(counts.sorted()==counts && counts[0]>0)
            parts[item]=counts;reach[item]=size;low[item]=a;high[item]=b
            print("rooftop-item",item,counts,"radius",size.x,"box",a,b)
        }
        var clips=0,n=0
        for layout in RoofLayout.allCases {
            let m=Mesh(instanced:true)
            m.roof(layout,0,0,V(repeating:1))
            validate(m)
            var output=[Int](repeating:m.i.count/3,count:4)
            for p in m.parts {
                let count=Study.value(parts[p.shape])
                let extent=Study.value(reach[p.shape])
                let scale=length(p.transform.x.xyz)
                let r=scale<0.96 ? extent.z:scale>1.016 ? extent.y:extent.x
                let sway:Float=p.shape == .roofBirch ? 0.236:p.shape == .roofBed ? 0.037:0
                if r+sway>p.radius {clips+=1;print("guard",layout,p.shape,r+sway,p.radius)}
                let foot=Study.value(low[p.shape]).y*p.transform.y.y+p.transform.anchor.y-RoofLayout.floor
                switch p.shape {
                case .cistern:Study.require(abs(foot-0.506)<0.001)
                case .roofAerial:Study.require(abs(foot-2.494)<0.001)
                case .guardBay:Study.require(abs(foot-0.3395)<0.001)
                case .promenade,.weatherDeck:Study.require(abs(foot+0.096)<0.001)
                default:Study.require(foot>=(-0.035) && foot<=0.0006)
                }
                for j in 0..<4 {output[j]+=count[j]}
                n+=1
            }
            print("rooftop",layout,output,"placed",m.parts.count)
        }
        print("rooftop bounds checked",n,"short",clips)
        Study.require(clips==0)
    }
    static func roomTest(_ write:Bool) {
        var radius:Float=0
        let floorPlans:[Piece]=[.suite,.sitting,.lobby,.workroom]
        for piece in floorPlans+[.pane,.windowBay,.blindBay,.drape,.curtain] {
            var counts=[Int]()
            for level in 0...3 {
                let part=piece.shape(level)
                validate(part)
                counts.append(part.i.count/3)
                let flat=floorPlans.contains(piece)
                for v in part.v {
                    let p=v.p.xyz
                    Study.require(length_squared(v.n.xyz)>0.78)
                    let scale=flat ? V(repeating:1):V(1.14/1.118,2.306/1.594,1)
                    let ratio=length(p*scale)/(flat ? 4.731:1.491)
                    radius=max(radius,ratio)
                    if flat {
                        Study.require(v.n.w>=183 && v.n.w<=189)
                        Study.require(abs(p.x)<2.943 && abs(p.z)<2.478 && p.y>0 && p.y<2.685)
                    }
                }
                if flat && level==3 && write {
                    var raw=Data()
                    var sizes=[UInt32(part.v.count),UInt32(part.i.count)]
                    sizes.withUnsafeMutableBytes{raw.append(contentsOf:$0)}
                    part.v.withUnsafeBytes{raw.append(contentsOf:$0)}
                    part.i.withUnsafeBytes{raw.append(contentsOf:$0)}
                    let url=URL(fileURLWithPath:"\(piece).tri")
                    do {try raw.write(to:url,options:.withoutOverwriting)}
                    catch {Study.fail("room export error \(error)")}
                }
            }
            print("floor",piece,counts)
            Study.require(counts.sorted()==counts)
        }
        var floors=0,windows=0
        for lot in [Use.mill,.flat,.tower] {
            for plot in 0..<40 {
                let m=Mesh(instanced:true)
                let h=plot%12+1
                var rng=RNG(seed:13)
                m.modernRooms(lot,h,rgb(0xcccccc),plot,&rng)
                let plans=m.parts.filter{floorPlans.contains($0.shape)}
                let panes=m.parts.filter{$0.shape == .pane}
                let frames=m.parts.filter{$0.shape == .blindBay || $0.shape == .windowBay}
                Study.require(plans.count==h && h*20==frames.count && frames.count==panes.count)
                for (a,b) in zip(frames,panes) {
                    let x=a.transform,y=b.transform
                    Study.require(x.anchor==y.anchor && x.x==y.x && x.y==y.y && x.z==y.z)
                }
                for k in plans.indices {
                    let b=plans[k].transform
                    Study.require(abs(b.anchor.y-Float(k)*2.85)<0.0001)
                    Study.require(dot(b.x.xyz,b.x.xyz)==1 && b.y.y==1 && b.z.z==1)
                    Study.require(b.anchor.w>=0 && b.anchor.w<1)
                    if k==0 {Study.require(plans[k].shape==(lot == .mill ? .workroom:.lobby))}
                }
                floors+=h
                windows+=frames.count
            }
        }
        for axis in [east,-east,south,-south] {
            for j in -20...20 {
                let d=Float(j)*0.61
                let frame=WindowPlane(axis:axis,offset:d)
                let n=frame.reflection
                let p=F(1.394,-8.26,-12.613,1)
                let x=n*p
                Study.require(length(n*x-p)<0.00001)
                Study.require(abs(dot((x.xyz+p.xyz)*0.5,axis)-d)<0.00001)
                let tangent=cross(axis,up)
                Study.require(abs(dot(p.xyz-x.xyz,tangent))<0.00001 && x.y==p.y)
            }
        }
        print("room fit",floors,windows,"max radius ratio",radius)
        Study.require(radius<=1)
    }
    static func channelTest() {
        var cases=0,blocked=0,corrected=0
        var maxHeight:Float = -1,maxWidth:Float=0
        for row in 0..<87 {
            let z:Float=2.3+25.7*Float(row)/86
            for bank:Float in [-1.16,-1.05,-0.94,-0.86,-0.32,0,0.55,0.89,1.16] {
                let center=V(stream(z)+bank,-0.044,z)
                for j in 0..<32 {
                    for pitch:Float in [-0.105,-0.062,0.016,0.029] {
                        for r:Float in [0.093,0.207,0.78,1.35] {
                            let base=Camera(center:center,yaw:Float(j)*tau/32,pitch:pitch,radius:r)
                            let show=base.channelLens(center)
                            Study.require(show.center==center && base.radius==r && show.radius>0.0929)
                            let reduced=base.channelLens(center,slide:false)
                            Study.require(show.yaw.isFinite && reduced.yaw==base.yaw && show.pitch==base.pitch && show.radius<=r)
                            var old:Float=0,new:Float=0
                            for i in 0...12 {
                                let s=Float(i)/12
                                let p=center+(base.eye-center)*s,q=center+(show.eye-center)*s
                                old=max(old,abs(p.x-stream(p.z)))
                                new=max(new,abs(q.x-stream(q.z)))
                            }
                            if old>1.275 {blocked+=1}
                            if new>1.275 {corrected+=1}
                            maxWidth=max(maxWidth,new);maxHeight=max(maxHeight,-show.eye.y)
                            cases+=1
                        }
                    }
                }
            }
        }
        print("stream-lens",cases,"outside corridor",blocked,corrected,"max span",maxWidth,"max depth",maxHeight)
        Study.require(corrected==0 && maxHeight<0.106)
    }

    static func rapidGeometry() {
        let m=Mesh(instanced:true)
        StoneRun.bank(m)
        validate(m)
        let test=World(seed:9)
        let views=RiverView.allCases.map{$0.camera(in:test)}
        for seed in 0..<60 {
            var w=World(seed:UInt64(seed),setting:Setting(coastline:seed%2==0))
            w.tick=seed*197
            for (mode,camera) in zip(RiverView.allCases,views) {
                let actual=mode.camera(in:w)
                let eye=actual.eye,p=P(eye.x,eye.z)
                Study.require(eye==camera.eye && actual.center==camera.center)
                Study.require(eye.y>ground(p)+0.11 && bank(p)<1.21)
                Study.require(mode == .underwater ? eye.y < -0.108:eye.y>0.108)
                Study.require(distance(eye,actual.aboveGround(w).eye)<0.0001)
            }
        }
        var branchRoom:Float=10
        for item in m.parts where item.shape == .spray || item.shape == .limb {
            let c=item.transform.anchor.xyz
            if c.y+item.radius>1.28 {
                branchRoom=min(branchRoom,abs(c.x-stream(c.z))-item.radius*1.12)
            }
        }
        print("rapids flight clearance",branchRoom)
        Study.require(branchRoom>0.65)
        let rocks=m.parts.filter{$0.shape == .pebble}
        let ledges=Set(StoneRun.ledges.map{$0.seat})
        var roof:Float = -1, clearance:Float=2, trail:Float=0, seat:Float = -5
        for level in 0...3 {
            let model=Piece.pebble.shape(level)
            var supported=0
            for rock in rocks {
                let a=rock.transform,c=a.anchor.xyz
                var base:Float=3
                for v in model.v {
                    let q=v.p.xyz
                    let gain=0.92+0.065*sin(a.anchor.w+dot(q,V(3,5,-4)))
                    let p=c+gain*(a.x.xyz*q.x+a.y.xyz*q.y+a.z.xyz*q.z)
                    base=min(base,p.y-ground(P(p.x,p.z)))
                    if abs(p.x-stream(p.z))<1.1 {roof=max(roof,p.y)}
                    trail=max(trail,abs(p.x))
                    for view in views {clearance=min(clearance,distance(p,view.eye))}
                }
                if ledges.contains(c) {supported+=1;seat=max(seat,base)}
            }
            Study.require(supported==ledges.count)
        }
        print("rapids rock support, bird lane, trail extent, lens clearance",seat,roof,trail,clearance)
        Study.require(seat < -0.002 && roof<0.60 && trail<3.60 && clearance>0.035)
        let w=WaterSheet.flowWidth,h=WaterSheet.flowHeight
        var a=[UInt8](repeating:0,count:w*h*4),b=a
        let first=WaterSheet.flowMap(&a),second=WaterSheet.flowMap(&b)
        Study.require(first.count>100 && first==second && a==b)
        for p in first {
            Study.require(p.y < -6.24 && p.y > -16.53 && bank(P(p.x,p.y))<1.74)
            Study.require((0...1).contains(p.z) && (0...1).contains(p.w))
        }
        var plus=0,minus=0
        for i in 0..<(w*h) {
            if a[4*i+2]>158 {plus+=1}
            if a[4*i+2]<98 {minus+=1}
            if i/w>=17*32 {Study.require(a[4*i+2]==128 && a[4*i+3]==128)}
        }
        print("rapids spray sites",first.count,"divergence",plus,minus,"frond triangles",m.i.count/3)
        Study.require(plus>100 && minus>100)
    }

    static func rapidImages() throws {
        rapidGeometry()
        let device=Study.value(MTLCreateSystemDefaultDevice())
        let r=try Renderer(device)
        let w=768,h=432
        let spec=MTLTextureDescriptor.texture2DDescriptor(pixelFormat:.bgra8Unorm,width:w,height:h,mipmapped:false)
        spec.usage=[.renderTarget,.shaderRead];spec.storageMode = .shared
        let out=Study.value(device.makeTexture(descriptor:spec))
        let clock=CivilOrigin(Date(timeIntervalSince1970:1_781_413_200),TimeZone(secondsFromGMT:32400)!)
        var scene=World(seed:9,setting:Setting(origin:clock,coastline:true))
        r.region(Region.japan(false),9)
        r.showScale=false
        for _ in 0..<35 {scene.step()}
        var later=scene
        for _ in 0..<4 {later.step()}
        func frame(_ world:World,_ mode:RiverView,_ full:Bool=false)->[UInt8] {
            WaterSheet.fullMirror=full
            defer {WaterSheet.fullMirror=false}
            r.resetWeatherBlend()
            r.camera=mode.camera(in:world)
            let cmd=r.draw(world,out)
            cmd.commit();cmd.waitUntilCompleted()
            Study.require(cmd.status == .completed && cmd.error==nil)
            var bytes=[UInt8](repeating:0,count:w*h*4)
            out.getBytes(&bytes,bytesPerRow:w*4,from:MTLRegionMake2D(0,0,w,h),mipmapLevel:0)
            return bytes
        }
        for mode in RiverView.allCases {
            let start=frame(scene,mode),next=frame(later,mode),replay=frame(scene,mode)
            let full=frame(scene,mode,true)
            var active=0,repeated=0,error=0
            for i in stride(from:0,to:w*h*4,by:4) {
                if abs(Int(start[i+1])-Int(next[i+1]))>3 {active+=1}
                for c in i...(i+2) {
                    if start[c] != replay[c] {repeated+=1}
                    error=max(error,abs(Int(start[c])-Int(full[c])))
                }
            }
            print("rapids",mode,"changing pixels",active,"replay differences",repeated,"full mirror max",error)
            Study.require(active>w*h/50 && repeated==0 && error<=2)
        }
    }


    static func meadowTest() {
        rapidGeometry()
        let m=Mesh(instanced:true)
        var seeds=RNG(seed:881)
        m.shore(&seeds,unbuilt:true)
        let rocks=m.parts.filter{$0.shape == .pebble}
        Study.require(rocks.count==550 && m.riffles.count==rocks.count)
        for level in 0...3 {
            let model=Piece.pebble.shape(level)
            var highest:Float = -1
            for i in rocks.indices {
                let f=rocks[i].transform
                let o=f.anchor.xyz
                Study.require(o==m.riffles[i].xyz)
                var low:Float=2
                for v in model.v where v.p.y < -0.51 {
                    let q=v.p.xyz
                    let factor=0.92+0.065*sin(f.anchor.w+dot(q,V(3,5,-4)))
                    let p=o+(f.x.xyz*q.x+f.y.xyz*q.y+f.z.xyz*q.z)*factor
                    low=min(low,p.y-ground(P(p.x,p.z)))
                }
                highest=max(highest,low)
            }
            print("river-stones",level,rocks.count,"maximum bed offset mm",highest*1000)
            Study.require(highest < -0.002)
        }
        m.swales()
        validate(m)
        for level in 0...3 {
            var peak:Float = -2,maxRadius:Float=0
            var edge:Float = -2,stone:Float=0
            let shoots=Piece.ribbonWeed.shape(level)
            let rocks=Piece.gravelBar.shape(level)
            validate(shoots)
            validate(rocks)
            let plants=m.parts.filter{$0.shape == .ribbonWeed}
            let bars=m.parts.filter{$0.shape == .gravelBar}
            for plant in plants {
                let f=plant.transform
                for a in shoots.v {
                    let p=f.x.xyz*a.p.x+f.y.xyz*a.p.y+f.z.xyz*a.p.z
                    // Conservative extrema over both waves and the wet
                    // envelope. The elevation of the root never changes.
                    let gain=a.c.w*a.c.w*1.51*length(f.y.xyz)
                    let high=f.anchor.y+p.y+gain*0.024
                    peak=max(peak,high)
                    maxRadius=max(maxRadius,(length(p)+gain*0.054)/plant.radius)
                }
            }
            for patch in bars {
                let f=patch.transform
                for a in rocks.v {
                    let p=f.anchor.xyz+f.x.xyz*a.p.x+f.z.xyz*a.p.z
                    let y=ground(P(p.x,p.z))+a.p.y
                    let q=V(p.x,y,p.z)
                    if abs(p.x-stream(p.z))<1.275 {edge=max(edge,y)}
                    stone=max(stone,distance(f.anchor.xyz,q)/patch.radius)
                }
            }
            print("river-meadow",level,plants.count,"beds",bars.count,"bars",shoots.i.count/3,rocks.i.count/3,
                  "shallowest",peak,edge,"bound use",maxRadius,stone)
            Study.require(!plants.isEmpty && !bars.isEmpty && peak < -0.09 && edge < -0.09)
            Study.require(maxRadius<=1 && stone<=1)
        }
    }
    static func streamTest() {
        var totals=[Int]()
        for level in 0...3 {
            let fish=Piece.dace.shape(level),fins=Piece.finRays.shape(level)
            validate(fish);validate(fins)
            let top=fins.v.map{$0.p.y}.max() ?? 0
            let bottom=fins.v.map{$0.p.y}.min() ?? 0
            let start=fish.v.map{$0.p.z}.max() ?? 0
            let end=fins.v.map{$0.p.z}.min() ?? 0
            let tail=fins.v.filter{$0.p.z < -0.37}
            let scales=fish.v.filter{$0.n.w==176}.count
            let tris=(fish.i.count+fins.i.count)/3
            totals.append(tris)
            print("dace",level,"triangles",tris,"length mm",165*(start-end),
                  "height mm",165*(top-bottom),"scale vertices",scales)
            Study.require(!tail.isEmpty && start-end>0.98 && start-end<1.02)
            Study.require(top>0.124 && bottom < -0.119)
            if level==3 {Study.require(scales>105000 && tris>190000)}
            var weak=0
            for m in [fish,fins] {
                for k in stride(from:0,to:m.i.count,by:3) {
                    let v=m.v[Int(m.i[k])].p.xyz
                    let d=m.v[Int(m.i[k+1])].p.xyz-v
                    let e=m.v[Int(m.i[k+2])].p.xyz-v
                    if length_squared(cross(d,e))<1e-25 {weak+=1}
                }
            }
            print("dace-degenerate",weak)
            Study.require(weak==0)
        }
        Study.require(totals==totals.sorted())
        var hits=0,rockCount=0
        var roof:Float = -2
        for wild in [true,false] {
            let m=Mesh(instanced:true)
            m.nature(wild,false,unbuilt:wild)
            for level in 0...3 {
                let model=Piece.pebble.shape(level)
                for item in m.parts where item.shape == .pebble {
                    let f=item.transform,a=f.anchor.xyz
                    if a.z<1.58 || a.z>28.75 || abs(a.x-stream(a.z))>2 {continue}
                    rockCount+=1
                    for v in model.v {
                        let p=a+f.x.xyz*v.p.x+f.y.xyz*v.p.y+f.z.xyz*v.p.z
                        if p.z<2.2 || p.z>28.1 || abs(p.x-stream(p.z))>1.275 {continue}
                        roof=max(roof,p.y)
                        hits+=1
                    }
                }
            }
        }
        print("stream-clearance",rockCount,"pebbles",hits,"samples, shallowest",roof)
        Study.require(hits>120000 && roof < -0.09)
        var lenses=0
        for seed in 0..<45 {
            let w=World(seed:UInt64(seed))
            for a in w.ecology.animals where a.species == .fish {
                let camera=a.inspection(w,0)
                let scale=a.size(w.wildTime)*a.frameScale
                Study.require(distance(camera.center,a.focus(0,in:w))<0.00001)
                let q=P(camera.eye.x,camera.eye.z)
                let span=abs(a.p.x-stream(a.p.y))
                if span>1.16 || abs(q.x-stream(q.y))>1.26 {print("lens-edge",seed,span,q)}
                Study.require(camera.eye.y < -0.019 && camera.eye.y>ground(q)+0.02)
                Study.require(abs(q.x-stream(q.y))<1.26)
                Study.require(camera.center.y+scale*0.165*0.215 < -0.003)
                lenses+=1
            }
        }
        print("river-lenses",lenses,"camera and focus remain submerged")
        Study.require(lenses>250)
        riverDepths()
    }

    static func riverDepths() {
        var w=World(seed:9)
        let j=Study.value(w.ecology.animals.firstIndex{$0.species == .fish})
        let k=Study.value(w.ecology.animals.firstIndex{$0.species != .fish})
        let id=w.ecology.animals[j].id
        w.ecology.animals[j].p=P(stream(18),18)
        let old=Scenery(w)
        Study.require(Study.value(old.scene()).ecology.animals[j].swimDepth==nil)
        Study.require(Scenery.Motion(w,0).swimDepths==nil)
        w.ecology.animals[j].swimDepth=0.056
        let start=Scenery.Motion(w,1)
        w.ecology.animals[j].swimDepth=0.136
        let fish=w.ecology.animals[j]
        let focus=fish.focus(w.seconds,in:w)
        let base=Camera(center:focus,yaw:0,pitch:0,radius:0.73)
        var down=base;down.pitch = -0.001
        Study.require(focus.y < -0.13 && abs(down.channelLens(focus).radius-base.channelLens(focus).radius)<0.0001)
        var picture=Scenery(w)
        picture.motion=[start,Scenery.Motion(w,1.1)]
        let bytes=Study.value(picture.encoded())
        let scene=Study.value(try? PropertyListDecoder().decode(Scenery.self,from:bytes))
        var sample=Study.value(scene.scene())
        Study.require(sample.ecology.animals[j].swimDepth==fish.swimDepth)
        var rendered:Scenery?=scene
        Scenery.Playback(scene).apply(&sample,&rendered,3.70)
        Study.require(abs(Study.value(sample.ecology.animals[j].swimDepth)-0.096)<0.0001)
        picture.motion?[0].swimDepths?[id] = .nan
        Study.require(picture.scene()==nil)
        picture=scene;picture.wild?[k].swimDepth=0.06
        Study.require(picture.scene()==nil)
        picture=scene;picture.wild?[j].swimDepth=0.16
        Study.require(picture.scene()==nil)
    }
    static func springFit() {
        let pack=Mesh(instanced:true)
        for x:Float in [-1,1] {
            for z:Float in [-1,1] {pack.fountain(V(x*3.21,0.59,z*1.91),x,z)}
        }
        validate(pack)
        Study.require(pack.parts.count==16)
        for k in 0..<4 {
            let bowl=pack.parts[k*4].transform
            let nozzle=pack.parts[k*4+1].transform
            let water=pack.parts[k*4+2].transform
            let jet=pack.parts[k*4+3].transform
            Study.require(nozzle.anchor==jet.anchor)
            Study.require(water.anchor.y==bowl.anchor.y+Shimizu.level)
            let pt=water.anchor.xyz+water.x.xyz*water.x.w
            let q=Shimizu.inlet-Shimizu.lip
            let impact=jet.anchor.xyz+jet.x.xyz*q.x+jet.y.xyz*q.y
            print("spring-contact",k,pt,impact,water.x.w,Shimizu.inlet)
            Study.require(distance(pt,impact)<0.000001)
        }
        let inputs=[Piece.hewnBowl,.kakehi,.springWater,.streamlet]
        var totals=[Int](repeating:0,count:4)
        for (j,kind) in inputs.enumerated() {
            var tris=[Int]()
            for l in 0...3 {
                let m=kind.shape(l)
                validate(m)
                for v in m.v {
                    Study.require(length(v.p.xyz)<pack.parts[j].radius)
                    Study.require(abs(length(v.n.xyz)-1)<0.001)
                }
                if kind == .springWater {
                    let points=m.v.filter{length($0.p.xyz)>Shimizu.reach-1e-6}
                    let minR=Shimizu.reach*cos(Float.pi/Float(points.count))
                    Study.require(minR>Shimizu.bore)
                }
                if kind == .streamlet {
                    let path=m.v.filter{$0.n.w==173}
                    let start=path.map{$0.p.y+Shimizu.lip.y}.max() ?? 0
                    let end=path.map{$0.p.y+Shimizu.lip.y}.min() ?? 1
                    Study.require(start>0.64 && end<Shimizu.level-0.012)
                }
                totals[l]+=m.i.count/3
                tris.append(m.i.count/3)
            }
            print("spring-piece",kind,tris)
        }
        var error:Float=0
        let fall=Shimizu.age(Shimizu.level)
        let input=pow(Shimizu.radius(0),2)*hypot(Shimizu.speed,Shimizu.down)
        for j in 0...120 {
            let t=fall*Float(j)/120
            let speed=hypot(Shimizu.speed,Shimizu.down+Shimizu.gravity*t)
            let area=pow(Shimizu.radius(t),2)
            error=max(error,abs(area*speed/input-1))
        }
        Study.require(error<0.000001)
        print("spring",totals,"time",fall,"distance",Shimizu.inlet.x-Shimizu.start.x,
              "impact",Shimizu.inlet,"radii",Shimizu.radius(0),Shimizu.radius(fall),"flow-error",error)
    }

    static func streetProof() throws {
        guard let device=MTLCreateSystemDefaultDevice() else {Study.fail("missing Metal")}
        let components:[Piece]=[.tarmac,.columnLamp,.accessCover,.channel,.grate]
        for kind in components {
            var levels=[Int]()
            for l in 0...3 {
                let geometry=kind.shape(l)
                validate(geometry)
                if kind == .tarmac {
                    // Exterior walls cap the 27 mm transition even at level zero.
                    for v in geometry.v where v.n.w==161 {Study.require(v.p.y==0)}
                }
                levels.append(geometry.i.count/3)
            }
            print("street-profile",kind,levels)
            Study.require(levels[3]>levels[0])
        }
        func inspect(_ plan:Paving.Plan?) {
            let roads=Mesh(instanced:true)
            roads.streets(4,plan)
            validate(roads)
            var lamps=0
            var covers=0
            var area:Float=0
            var marks=0
            var worst:Float=0
            for item in roads.parts {
                let center=item.transform.anchor.xyz
                if item.shape == .columnLamp {
                    lamps+=1
                } else if item.shape == .accessCover {
                    covers+=1
                } else if item.shape == .tarmac || item.shape == .channel || item.shape == .grate {
                    let asphalt=item.shape == .tarmac
                    let shape=item.transform
                    let height=asphalt ? length(shape.z.xyz):0.22
                    let width=length(shape.x.xyz)
                    area+=width*height
                    let q=P(center.x,center.z)
                    let plane=Paving.height(q,true,plan)
                    // 8.5 mm embed at crossings, 10 mm enamelled stripes.
                    worst=max(worst,abs(plane-center.y))
                    Study.require(plane+0.0001>=center.y)
                }
            }
            let segments=plan?.parts ?? Paving.slabs
            let expected=segments.reduce(Float(0)){$0+($1.stripe ? 0:$1.size.x*$1.size.z)}
            let lights=plan?.lights ?? SIMD4<UInt32>(repeating:0x3fff)
            for k in 0..<4 {marks+=lights[k].nonzeroBitCount*2}
            print("street-check square-metres",area,expected,"lamps",lamps,"of",marks,"covers",covers,"worst mm",worst*1000)
            Study.require(abs(area-expected)<0.082 && marks==lamps && worst<0.0186)
        }
        inspect(nil)
        for coastal in [false,true] {
            let land=Mesh(instanced:true)
            land.terrain(coastal)
            let batch=Batch(land,device)
            let earth=Study.value(Grading(batch,nil,device))
            let grid=earth.modified.contents().assumingMemoryBound(to:Vertex.self)
            let original=earth.source.contents().assumingMemoryBound(to:Vertex.self)
            var checked=0
            var high:Float=0,before:Float=0,after:Float=0
            for j in land.v.indices {
                Study.require(land.v[j].p==original[j].p)
                let q=grid[j].p
                let r=P(q.x,q.z)
                Study.require(q.x==original[j].p.x && q.z==original[j].p.z && length(grid[j].n.xyz).isFinite)
                let travel=Paving.slabs.contains{!$0.stripe && $0.overlaps(r,P(repeating:0.20001))}
                if !travel {continue}
                checked+=1
                high=max(high,q.y)
                before=max(before,land.v[j].p.y)
                after=max(after,q.y+0.02473)
            }
            print("street-grade coastal",coastal,"vertices",checked,"prior",before,"new",high,"including signal",after)
            Study.require(checked>38000 && after<0.569)
        }
        let roots=Mesh(instanced:true)
        roots.nature()
        for j in 0..<16 {roots.plot(j,Lot())}
        let plants=Parts(roots.parts,device)
        let initial=plants.items.count
        var total=0
        var maximum=0
        for seed:UInt64 in [1,81,.max] {
            var w=World(seed:seed,setting:Setting(origin:CivilOrigin(Date(timeIntervalSince1970:1768000000),TimeZone(secondsFromGMT:0)!)))
            w.season?.camp=16
            w.season?.settled=18
            for lot in [0,3,6,9,16,17,28] {w.lots[lot]=Lot(use:.home)}
            for day in [258,273,301,343,366,258,343] {
                w.era=day>=360 ? 4:3
                w.season?.elapsed=day*Season.day
                let layout=Study.value(Paving.Layout(w))
                let plan=Paving.Plan(layout)
                if seed==1 {inspect(plan)}
                let after=Study.value(plants.besideRoad(plan,device))
                Study.require(after===plants.besideRoad(plan,device))
                Study.require(after.items.count==initial-roots.parts.filter{RoadBed.prunes($0,plan)}.count)
                for item in after.items where Parts.verge(item.shape) {
                    let o=item.transform.anchor.xyz
                    let r=item.shape == .sward || item.shape == .oat ? item.size*0.52:0
                    Study.require(!plan.removesPlant(P(o.x,o.z),r))
                }
                maximum=max(maximum,initial-after.items.count)
                total+=1
            }
            let old=Study.value(plants.besideRoad(nil,device))
            Study.require(plants.items.count==initial && old.items.count<initial)
        }
        var beads=0
        var maxBeads=0
        for t in 0...360 {
            let moment=Float(t)/60+6
            let car=MotorPose(7,moment)
            let view=ViewCone(Camera(center:V(car.p.x,0.788,car.p.y+0.631),yaw:1.449,pitch:0.11,radius:1.27),3840,2160,.zero)
            let hits=RainPool.spray(moment,view,nil)
            Study.require(hits.count%2==0 && hits==RainPool.spray(moment,view,nil))
            let revision=RainPool.spray(moment+0.5,view,nil)
            Study.require(revision.count%2==0 && hits==RainPool.spray(moment,view,nil))
            for j in stride(from:0,to:hits.count,by:2) {
                let burst=hits[j],dir=hits[j+1]
                let q=P(burst.x,burst.y)
                Study.require(burst.z<=0.277 && burst.z>=0 && abs(dir.y)==1 && abs(dir.z)==1 && dir.w>0)
                Study.require(abs(Paving.height(q,true)-dir.x)<0.0001)
            }
            beads+=hits.count/2;maxBeads=max(maxBeads,hits.count/2)
        }
        print("street-spray",beads,"emissions, max",maxBeads,"in one pose, time order invariant")
        Study.require(beads>1000)
        print("street-regrowth",total,"layouts","placements",initial,"pruned up to",maximum)
        Study.require(maximum>0 && total==21)
    }
    static func nostrils() {
        // Check closure, face orientation through breathing and growth,
        // and projected opening at the edge of each vestibule.
        for kind in Rhinarium.Kind.allCases {
            for detail in [true,false] {
                let part=Rhinarium.get(kind,detail)
                let indices=part.faces.map(Int.init)
                struct Edge:Hashable {let a,b:Int}
                var edges=Set<Edge>()
                for j in stride(from:0,to:indices.count,by:3) {
                    for k in 0...2 {
                        let a=indices[j+k],b=indices[j+(k+1)%3]
                        Study.require(a != b && edges.insert(Edge(a:a,b:b)).inserted)
                    }
                }
                Study.require(edges.allSatisfy{edges.contains(Edge(a:$0.b,b:$0.a))})
                Study.require(part.nodes.count-edges.count/2+indices.count/3==2)
                let center:V
                switch kind {
                case .cat,.dog: center=CompanionSkull(kind == .cat,1).nose
                case .fox: center=V(0,-0.061,0.214)
                case .hare: center=V(0,-0.047,0.1535)
                }
                var lo=Float.infinity,hi:Float=0,angle:Float=1,metric:Float=1
                var poses=0
                let scales:[Float]=kind == .dog || kind == .cat ? [0.29,0.45,0.54,0.76]:[1]
                for size in scales {
                    let skull=CompanionSkull(kind == .cat,size)
                    var ref=[V]()
                    var area0:Float=0
                    for step in 0...16 {
                        let m=Mesh()
                        let breath=Float(step)/16
                        m.nosePad(kind,center,breath,.zero,matrix_identity_float3x3,skull,size,detail)
                        Study.require(m.v.count==part.nodes.count && m.i==part.faces)
                        var areaVector=V.zero
                        let start=1+(part.lip-1)*part.edges
                        let inside=m.v[0].p.xyz
                        for k in 0..<part.edges {
                            let a=m.v[start+k].p.xyz
                            let b=m.v[start+(k+1)%part.edges].p.xyz
                            areaVector+=cross(a-inside,b-inside)
                        }
                        let area=dot(areaVector,dir(0.54))*500000
                        if step==0 {area0=area}
                        if step==16 {
                            lo=min(lo,area/area0);hi=max(hi,area/area0)
                        }
                        Study.require(area.isFinite && area>0)
                        for i in stride(from:0,to:indices.count,by:3) {
                            let a=m.v[indices[i]],b=m.v[indices[i+1]],c=m.v[indices[i+2]]
                            let n=cross(b.p.xyz-a.p.xyz,c.p.xyz-a.p.xyz)
                            let f=normalize(n)
                            let d=dot(f,normalize(a.n.xyz+b.n.xyz+c.n.xyz))
                            if step==0 {ref.append(f)}
                            let turn=dot(f,ref[i/3])
                            Study.require(d.isFinite && turn.isFinite)
                            angle=min(angle,turn)
                            metric=min(metric,d)
                        }
                        poses+=1
                    }
                }
                print("nostril",kind,detail,part.nodes.count,indices.count/3,"poses",poses,
                      "gain",lo,hi,"direction",angle,"normal",metric)
                Study.require(lo>1.04 && hi<2.25 && angle>0.72 && metric>0.08)
            }
        }
    }
    // Save the final skin in a cornea-relative frame for profile measurements.
    // This includes age, inheritance, posture, lip closure and eyelid travel.

    static func silkStudy(_ write:Bool)throws {
        let now=World().familyTime
        var family=Lineage(rng:RNG(seed:3522))
        for _ in 0..<12 {_=family.register(now,0,"来訪")}
        var contacts=0,samples=0,frames=0,minDepth:Float=999
        for id in family.members.indices {
            let person=Person(species:0,p:.zero,goal:.zero,identity:id)
            var member=family.members[id]
            let name=member.female ? "female":"male"
            let part=((id+(id>>2)) & 2)==0 ? "Spring":"Comb"
            let raw=Surface.get(name), comb=Surface.get(name+part)
            if member.female && part=="Spring" && !write {continue}
            for age in [5,29,67,85] {
                for step in 0..<(write ? 1:6) {
                    member.born=now-yearTicks*age
                    let mesh=Mesh(instanced:true,strands:true)
                    mesh.fineRoots=true
                    var pose=ConversationPose()
                    pose.engaged=true
                    mesh.human(person,id,true,Float(step)*0.719,true,member,now,nil,pose)
                    let first=Study.value(mesh.v.firstIndex{abs($0.n.w-31)<0.24})
                    let eye=Study.value(mesh.v.firstIndex{$0.n.w==30})
                    let left=mesh.v[eye],right=mesh.v[eye+Eyelid.vertices]
                    let origin=(left.p.xyz+right.p.xyz)*0.5
                    let u=normalize(right.p.xyz-left.p.xyz)
                    let v=normalize(cross(left.c.xyz,u))
                    let axes=simd_float3x3(columns:(u,v,cross(u,v))).transpose
                    let start=eye-comb.vertices.count
                    Study.require(start>first && mesh.v[start].n.w==38)
                    func point(_ j:Int)->V {axes*(mesh.v[j].p.xyz-origin)*1000}
                    if write {
                        var points=[F]()
                        for j in Array(first..<first+raw.vertices.count)+Array(start..<eye) {
                            let q=mesh.v[j]
                            points.append(F(point(j),q.p.w))
                            points.append(F(axes*q.n.xyz,q.c.w))
                            points.append(q.c)
                        }
                        print("loom",id,name,part,age,comb.vertices.count,comb.hairGuides)
                        let path=URL(fileURLWithPath:"hair-\(id)-\(age).bin")
                        try points.withUnsafeBytes{try Data($0).write(to:path,options:.withoutOverwriting)}
                        continue
                    }
                    // In the moving eye frame, rasterize the forehead at .25 mm.
                    // The crown, roots, and the side locks are supposed to meet
                    // the skin. Only the free fringe crosses in front of it.
                    let width=404
                    var skin=[Float](repeating:-999,count:width*width)
                    func coord(_ index:Int)->V {
                        let p=point(first+Int(raw.indices[index]))
                        return V(p.z,p.x*4+202,p.y*4+12)
                    }
                    for i in stride(from:0,to:raw.indices.count,by:3) {
                        let a=coord(i),b=coord(i+1),c=coord(i+2)
                        if max(a.x,b.x,c.x) < -40 {continue}
                        depth(&skin,a,b,c,width)
                    }
                    // Last strips in Locks.build after the fringe are either
                    // 2*12 short hems or the 87 longer locks of the bob.
                    let trailing=member.female ? 87*10:24*12
                    let count=part=="Comb" && !member.female ? 53*14:63*16
                    let end=eye-trailing*14,begin=end-count*14
                    Study.require(begin>=eye-comb.hairGuides*14)
                    var least:Float=999
                    for i in stride(from:begin,to:end,by:14) {
                        // Catmull-Rom with end clamping, like lashMS. Check
                        // centrelines only, before splaying individual fibres.
                        func center(_ r:Int)->V {
                            let j=i+2*min(6,max(0,r))
                            return (point(j)+point(j+1))*0.5
                        }
                        for row in 0..<6 {
                            let a=center(row-1),b=center(row),c=center(row+1),d=center(row+2)
                            let r=(c-a)*0.5,s=a-2.5*b+2*c-0.5*d,t=1.5*(b-c)+0.5*(d-a)
                            for j in 0..<(row==5 ? 13:12) {
                                let x=Float(j)/12
                                let p=b+x*(r+x*(s+x*t))
                                Study.require(length_squared(p).isFinite)
                                if p.y<=0.1 || p.y>=46 || abs(p.x)>=49 || p.z <= -34 {continue}
                                let k=Int((p.x*4).rounded())+202+(Int((p.y*4).rounded())+12)*width
                                Study.require(skin[k] > -998)
                                let gap=p.z-skin[k]
                                least=min(least,gap)
                                if gap<=0 {contacts+=1}
                                samples+=1
                            }
                        }
                    }
                    if least<0.5 || least==999 {print("check",id,age,step,least)}
                    frames+=1
                    minDepth=min(least,minDepth)
                }
            }
        }
        if write {return}
        print("fringe",frames,"samples",samples,"contacts",contacts,"min mm",minDepth)
        Study.require(frames==240 && samples>1000000 && contacts==0)
    }
    static func profileStudy(_ write:Bool,_ chart:Bool=false,_ survey:Bool=false)throws {
        let now=World().familyTime
        var family=Lineage(rng:RNG(seed:3522))
        for _ in 0..<(survey ? 32:12) {_=family.register(now,0,"来訪")}
        for id in family.members.indices {
            let person=Person(species:0,p:.zero,goal:.zero,identity:id)
            var member=family.members[id]
            let name=member.female ? "female":"male"
            let raw=Surface.get(name)
            let neutral=member.inherited
            let series=id<2 ? growing.map{"age"+String($0)}:[String]()
            let poses=id<2 ? ["rest","mean","child","senior","smile","sleep","hover","speech"]:["rest"]
            for kind in (survey ? ["rest"]:(chart ? series:poses)) {
                let age=Int(kind.dropFirst(3)) ?? (kind=="child" ? 5:kind=="senior" ? 72:29)
                member.born=now-yearTicks*age
                member.inherited=neutral
                if kind != "rest" {member.inherited.genes=Array(repeating:0.5,count:16)}
                let mesh=Mesh(instanced:true)
                var pose=ConversationPose()
                pose.engaged=true
                if kind=="smile" {pose.warmth=0.95}
                if kind=="speech" {pose.jaw=0.98}
                var time:Float=0
                if kind=="hover" || kind=="sleep" {
                    let limit:Float=kind=="hover" ? 0.5:0.999
                    for step in 0...6600 {
                        time=Float(step)*0.001
                        if EyeMotion(time,id,pose,nil).blink>=limit {break}
                    }
                }
                mesh.human(person,id,true,time,true,member,now,nil,pose)
                let first=Study.value(mesh.v.firstIndex{abs($0.n.w-31)<0.24})
                let eye=Study.value(mesh.v.firstIndex{$0.n.w==30})
                let left=mesh.v[eye],right=mesh.v[eye+Eyelid.vertices]
                let origin=(left.p.xyz+right.p.xyz)*0.5
                let u=normalize(right.p.xyz-left.p.xyz)
                let v=normalize(cross(left.c.xyz,u))
                let axes=simd_float3x3(columns:(u,v,cross(u,v))).transpose
                let count=raw.vertices.count
                var points=[F]()
                var top:Float = -999,lip=top,small:Float=999
                let x0:Float=member.female ? 68.54:76.78
                // Re-use the source row numbers even at the least
                // symmetric smile, as the original pigment chart does.
                for j in 0..<count {
                    let posed=mesh.v[first+j]
                    let p=axes*(posed.p.xyz-origin)*1000
                    let n=axes*posed.n.xyz
                    let a=raw.vertices[j].p.xyz*1000
                    Study.require(p.x.isFinite && p.y.isFinite && p.z.isFinite && dot(n,n).isFinite)
                    if abs(a.x)<8 && abs(a.y+40)<10 {top=max(top,p.z)}
                    if abs(a.x)<10 && abs(a.y+x0)<15 {lip=max(lip,p.z)}
                    if a.z > -16 {small=min(small,p.y)}
                    if write {points.append(F(p,0));points.append(F(n,0))}
                }
                if chart || survey {
                    // Four closest vertices in the neutral scan, weighted
                    // by inverse squared distance. Approximate landmarks
                    // only: measure in the same tilted eye frame at every
                    // age, before the microscopic skin displacement.
                    func sample(_ at:V)->V {
                        let near=raw.vertices.indices.map { j in
                            (j,length_squared(raw.vertices[j].p.xyz*1000-at))
                        }.sorted{$0.1<$1.1}.prefix(4)
                        var total:Float=0,point=V.zero
                        for (j,square) in near {
                            let weight=1/(square+1e-6)
                            point+=(axes*(mesh.v[first+j].p.xyz-origin))*(1000*weight)
                            total+=weight
                        }
                        return point/total
                    }
                    let f=member.female
                    let prn=sample(f ? V(0,-37.6,35.4):V(0,-39.5,37.1))
                    let sn=sample(f ? V(0,-50,24.5):V(0,-54,25.4))
                    let st=sample(f ? V(0,-68.54,23):V(0,-76.78,26))
                    let ch=f ? V(20.54,-68.42,17.47):V(20.65,-76.66,19.42)
                    let mouth=sample(ch).x-sample(ch*V(-1,1,1)).x
                    let nose=distance(prn,sn),philtrum=sn.y-st.y
                    print("mouth-mm",id,age,"Ch-Ch",mouth,"Prn-Sn",nose,"Sn-Sto",philtrum)
                    if age==0 {
                        Study.require((27...34).contains(mouth) && (8.5...12).contains(nose))
                        Study.require((12...16).contains(philtrum))
                    }
                    if age==3 {Study.require((32...39).contains(mouth))}
                    if chart && (4...6).contains(age) {
                        // 3-D chords, not heights on the image plane. The
                        // nearest skin points are only approximate markers.
                        let root=sample(f ? V(0,-2,18.4):V(0,-3,20))
                        let chin=sample(f ? V(0,-96,18):V(0,-107,21))
                        let axis=normalize(chin-root)
                        func profile(_ p:V)->Float {
                            let v=p-root
                            return length(v-axis*dot(v,axis))
                        }
                        print("preschool-mm",id,age,"N-Sn",distance(root,sn),"N-Sto",distance(root,st),
                              "Sn-Pog",distance(sn,chin),"tip",profile(prn),"base",profile(sn))
                        Study.require((32...37).contains(mouth) && (32...40).contains(distance(root,sn)))
                        Study.require((39...45).contains(distance(sn,chin)) && (50...59).contains(distance(root,st)))
                        Study.require((11...17).contains(profile(prn)) && (3...7).contains(profile(sn)))
                    }
                    if survey {
                        let al=f ? V(16.55,-40,22):V(17.35,-43,24.5)
                        let ala=sample(al).x-sample(al*V(-1,1,1)).x
                        let low=sample(f ? V(0,-96,18):V(0,-107,21))
                        let tip=sample(f ? V(0,-2,18.4):V(0,-3,20))
                        print("face-mm",id,name,"al-al",ala,"root-chin",distance(tip,low),
                              "tip-lip",prn.z-st.z,"lip-chin",st.z-low.z)
                        Study.require((33...62).contains(mouth) && (26...51).contains(ala))
                        Study.require(distance(tip,low)>77 && distance(tip,low)<130 && tip.z.isFinite)
                    } else if age>=18 {Study.require((40...55).contains(mouth))}
                }
                print("profile",id,name,kind,"poles",distance(left.p.xyz,right.p.xyz)*1000,
                      "tip",top,"lip",lip,"projection",top-lip,"chin",small)
                if write {
                    let path=URL(fileURLWithPath:"profile-\(id)-\(kind).bin")
                    try points.withUnsafeBytes{try Data($0).write(to:path)}
                }
            }
        }
    }
    // A 60 mm offset marks the eye plane of the framing guide. At
    // each zoom the two lenses must agree there to subpixel precision.
    static func portraitProjectionTest() {
        let subject=Person(species:0,p:.zero,goal:.zero)
        let dog=Person(species:1,p:.zero,goal:.zero)
        let lens=PortraitLens()
        let person=Mesh(instanced:true)
        var world=World()
        world.people=[subject,dog]
        var count=0,err:Float=0,clip:Float=0
        lens.begin()
        for aspect:Float in [16/9,9/16,1] {
            for i in 0...360 {
                let d:Float=0.1+Float(i)*0.005
                let power=lens.magnification(d,subject)
                Study.require(lens.magnification(d,dog)==1 && power>=1 && power<=3.641)
                let old=Camera(center:i%2==0 ? .zero:V(4,1.6,0),yaw:0,pitch:0,radius:d)
                var new=old
                let depth=PortraitLens.plane(d)
                new.radius+=(power-1)*depth
                let a=old.vp(aspect)
                let b=old.vp(aspect,magnification:power)
                let shift=a.columns.3.z/a.columns.2.z+new.radius-d
                clip=max(clip,abs(b.columns.3.z/b.columns.2.z-shift))
                let x=a*F(depth*0.09,depth*0.24,-depth,1)
                let y=b*F(depth*0.09,depth*0.24,d-new.radius-depth,1)
                err=max(err,length(P(x.x,x.y)/x.w-P(y.x,y.y)/y.w)*2160)
                count+=1
            }
        }
        Study.require(err<0.005 && clip<0.00001,"framing \(err) px, near plane \(clip) m")
        let view=Camera(center:V(0,1.65,0),yaw:0,pitch:0,radius:0.64)
        let initial=lens.available(view,world,0,person,1)
        lens.manual()
        Study.require(initial>2 && initial==lens.available(view,world,0,person,1))
        person.occluders=[(index:1,span:0..<1)]
        person.v=[Vertex(p:F(view.center+V(0,0,0.57),0),n:.zero,c:.zero)]
        Study.require(lens.available(view,world,0,person,1.03)==1)
        person.occluders=[]
        let open=lens.available(view,world,0,person,1.06)
        Study.require(open>1 && open<initial)
        lens.end()
        Study.require(lens.available(view,world,0,person,1.09)==1)
        print("framing",count,"max px",err,"near plane drift mm",clip*1000)
    }

    // Intersect the original near plane with each passing figure. The
    // rectangle can grow with focal length, the cutting plane cannot.
    static func portraitTraffic() {
        var start=World()
        for _ in 0..<488 {start.step()}
        for j in [0,1,2,3] {
            var last=start,w=start
            let lens=PortraitLens(),cache=PoseHistory()
            let orbit=Camera.portrait(start,start.people[j])
            lens.begin();lens.elapsed=1/30
            var cuts=0,baseCuts=0,frames=0,step:Float=0,sum:Float=0,lastPower:Float=0
            for i in 0..<132 {
                if i%3==0 {last=w;w.step()}
                let part=Float(i%3)/3
                let frame=w.interpolated(from:last,part)
                let m=Mesh(instanced:true,strands:true)
                m.poseHistory=cache;m.inspectIndex=j;m.closePortrait=true;m.fineRoots=true
                m.life(frame,part,orbit.eye)
                var c=orbit
                c.center=Study.value(m.faceCenter)
                let t=frame.seconds+(part-1)*0.1
                let cam=lens.view(c,frame,j,m,t)
                let f=lens.available(cam,frame,j,m,t)
                let d=cam.radius
                if lastPower>0 {step=max(step,abs(log(f/lastPower)))}
                lastPower=f;sum+=f
                let toward=normalize(cam.eye-cam.center)
                let right=normalize(cross(up,toward)),vertical=cross(toward,right)
                let centre=cam.eye-toward*0.075
                let extent=(0.075+(f-1)*PortraitLens.plane(d))/f
                var cut:Float=100
                func local(_ k:Int)->V {
                    let p=m.v[Int(m.i[k])].p.xyz-centre
                    return V(dot(p,right)*(2.14*9/16),dot(p,vertical)*2.14,dot(p,toward))
                }
                func crossing(_ a:V,_ b:V)->P {
                    let q=a+(b-a)*(a.z/(a.z-b.z))
                    return P(q.x,q.y)
                }
                func visit(_ a:V,_ b:V,_ c:V) {
                    let p=crossing(a,b),q=crossing(a,c)
                    func score(_ point:P)->Float {max(abs(point.x),abs(point.y))}
                    cut=min(cut,score(p),score(q))
                    for sign:Float in [-1,1] {
                        let u=p.x+sign*p.y,v=q.x+sign*q.y
                        if (u<0) != (v<0) {cut=min(cut,score(p+(q-p)*(u/(u-v))))}
                    }
                }
                for (k,other) in m.occluders.enumerated() {
                    let actor=frame.people[other.index],sitter=frame.people[j]
                    if distance(sitter.p,actor.p)>3.4 {continue}
                    let ids=m.passers[k]
                    for n in stride(from:ids.lowerBound,to:ids.upperBound,by:3) {
                        let a=local(n),b=local(n+1),c=local(n+2)
                        let x=a.z<0,y=b.z<0,z=c.z<0
                        if x != y && x != z {visit(a,b,c)}
                        else if y != x && y != z {visit(b,a,c)}
                        else if z != x && z != y {visit(c,a,b)}
                    }
                }
                if cut<extent {cuts+=1}
                if cut<0.075 {baseCuts+=1}
                frames+=1
            }
            Study.require(cuts==0 && step<0.085 && sum>1.55*Float(frames))
            print("street",j,"frames",frames,"cuts",baseCuts,cuts,"mean",sum/Float(frames),"step",step)
        }
    }

    static func run() throws {
        var args=Array(CommandLine.arguments.dropFirst()).filter{$0 != "--lens-only"}
        if args.first=="--domestic-fit" {domesticFit(Array(args.dropFirst()));return}
        if args.first=="--domestic-study" {try domesticStudy(Array(args.dropFirst()));return}
        if args.first=="--portrait-traffic" {portraitTraffic();return}
        if args.first=="--portrait-projection" {portraitProjectionTest();return}
        if args.first=="--album" {try albumTest(args.contains("--write"));return}
        if args.first=="--growth-chart" {try profileStudy(args.contains("--write"),true);return}
        if args.first=="--profile-family" {try profileStudy(args.contains("--write"),false,true);return}
        if args.first=="--profile-fit" {try profileStudy(args.contains("--write"));return}
        if args.first=="--room-fit" {roomTest(args.contains("--write"));return}
        if args==["--channel-fit"] {channelTest();return}
        if args==["--rapids-fit"] {try rapidImages();return}
        if args==["--meadow-fit"] {meadowTest();return}
        if args==["--stream-fit"] {streamTest();return}
        if args==["--spring-fit"] {springFit();return}
        if args==["--street-fit"] {try streetProof();return}
        if args==["--curb-fit"] || args==["--curb-reference"] {passingSurvey(args[0]=="--curb-reference");return}
        if args==["--motor-fit"] {vehicleTest();return}
        if args==["--wheels"] {wheelTest();return}
        if args==["--pinna"] {pinnaTest();return}
        if args==["--ear-window"] {
            for yaw:Float in [0,0.245,0.72,1.16] {pinnaTest(yaw)}
            return
        }
        if args.first=="--loom" {try silkStudy(args.contains("--write"));return}
        if args==["--comb-fit"] {combTest();return}
        if args.first=="--cilia-fit" {
            try ciliaTest(args.contains("--write"))
            if args.contains("--full") {try ciliaTest(false,true)}
            return
        }
        if args==["--lashes"] {lashTest();return}
        if args.first=="--nape" {napeTest(args.contains("--full"));return}
        if args==["--collars"] {collarTest();return}
        if args==["--speech-fit"] {speechTest();return}
        if args==["--branches"] {testBranches();return}
        if args==["--roadside"] {testRoadside();return}
        if args==["--pool-test"] {testPools();return}
        if args==["--pad-test"] {soleTest();return}
        if args==["--pant"] {mouthTest();return}
        if args==["--traffic"] {trafficTest();return}
        if args.contains("--tailor"){textileTest();if args.count==1{return}}
        if args.contains("--shoe-test"){shoeTest();if args.count==1{return}}
        if args.contains("--cuff"){cuffTest();if args.count==1{return}}
        if args.contains("--grasp") {graspTest();if args.count==1{return}}
        if args==["--sniff-fit"] {nostrils();return}
        if args==["--eave-fit"] {eaveTest();return}
        if args==["--littoral-fit"] {littoralTest();return}
        if args==["--first-fit"] {firstHairTest();return}
        if args==["--tie-fit"] {tieTest();return}
        if args==["--lip-fit"] {lipTest();return}
        if args==["--building-fit"] {constructionProof();return}
        if args==["--ear-fit"] {earsTest();return}
        if args==["--pigment-fit"] {complexionTest();return}
        if args==["--iris-fit"] {irisTest();return}
        if args==["--head-bench"] {headBenchmark();return}
        if args==["--head-fit"] {headScaleTest();return}
        if args==["--inherited-fit"] {inheritedTest();return}
        if args==["--growth-fit"] {growthTest();return}
        if args==["--glabella-fit"] {glabellaTest();return}
        if args==["--brow-fit"] {browTransitionTest();return}
        if args==["--lap-fit"] {lapFit();return}
        if args==["--lens-fit"] {lensTest();return}
        if args==["--orbit-family"] {
            orbitTest(0,32);orbitTest(0.84,32);return
        }
        if args==["--lid-chart"] {orbitTest(0,32,true);return}
        if args.first=="--read-fit" {orbitTest(0,args.contains("--full") ? 32:8,false,-20);return}
        if args.first=="--lift-fit" {orbitTest(0,args.contains("--full") ? 32:8,false,10);return}
        if args.first=="--follow-fit" {trackingTest(args.contains("--full"));return}
        if args==["--orbit-fit"] {orbitTest();return}
        if args==["--smiling-fit"] {
            for w:Float in [0.34,0.51,0.693,0.84] {print("warmth",w);orbitTest(w)}
            return
        }
        if args==["--oblique"] {shutterTest(true);return}
        if args.contains("--closure") {shutterTest();if args.count==1 {return}}
        if args.contains("--shelf") {shelfTest();if args.count==1 {return}}
        if args==["--vista-fit"] {try vistaFit();return}
        if args==["--gpu-opt-check"] {try gpuOptCheck();return}
        if args.contains("--berths") {berthTest()}
        if args.contains("--grip") {gripTest()}
        if args==["--frontage-fit"] {frontageTest();return}
        if args==["--vine-fit"] {vineTest();return}
        if args==["--roof-fit"] {roofTest();return}
        if args==["--dragon-fit"] {dragonFit();return}
        if args==["--regional-fit"] {regionalFit();return}
        if args==["--benthos-fit"] {benthosFit();return}
        if args==["--morid-fit"] {moridFit();return}
        if args==["--batoid-fit"] {batoidFit();return}
        if args==["--shoal-fit"] {shoalFit();return}
        if args==["--fungus-fit"] {fungusFit();return}
        if args==["--daisy-fit"] {daisyFit();return}
        if args==["--tepal-fit"] {tepalFit();return}
        if args==["--papilio-fit"] {papilioFit();return}
        if args==["--helix-fit"] {helixFit();return}
        if args==["--flats-fit"] {flatsFit();return}
        if args==["--coil-fit"] {coilFit();return}
        if args==["--sunning-fit"] {sunningFit();return}
        if args==["--bask-fit"] {baskFit();return}
        if args==["--marsh-fit"] {marshFit();return}
        if args==["--sika-fit"] {sikaFit();return}
        if args==["--fauna-fit"] {castTest(wildOnly:true);return}
        if args==["--lamp-fit"] {eavesLights();return}
        if args==["--cast-fit"] {castTest();return}
        if args==["--stability"] {try stability();return}
        let mirrorTest=args.contains("--mirror-test")
        WaterSheet.fullMirror=args.contains("--full-mirror")
        let ebb=args.contains("--ebb"),testSheet=args.contains("--water-test") || mirrorTest
        let waterAudit=args.contains("--water-audit"),depthAudit=args.contains("--depth-test")
        let farOnly=args.contains("--far-sun"),allCasters=args.contains("--all-casters")
        let tiny=args.contains("--tiny"),hd=args.contains("--hd")
        let film=args.contains("--film"),travel=args.contains("--pull")
        let dark=args.contains("--night"),wet=args.contains("--wet"),walk=args.contains("--walk")
        let afterRain=args.contains("--after-rain"),weatherSweep=args.contains("--weather-sweep"),rainStep=args.contains("--rain-step")
        let customHour=args.first{$0.hasPrefix("--hour=")}.flatMap{Float($0.dropFirst(7))}
        let customCloud=args.first{$0.hasPrefix("--cloud=")}.flatMap{Double($0.dropFirst(8))}
        let track=args.first{$0.hasPrefix("--actor")}.flatMap{Int($0.dropFirst(7))}
        let tracking=args.contains("--follow")
        let elevation:Float=args.contains("--below") ? -18:args.contains("--above") ? 8:0
        let fixedPortrait=args.contains("--fixed-portrait")
        let portrait=fixedPortrait || args.contains("--faces") || track != nil
        let angles=args.contains("--lid-sweep")
        let animalBlink=args.contains("--pet-blink")
        let lapSheet=args.contains("--lap-line"),lapSlow=args.contains("--lap-slow")
        let blinkTest=args.contains("--blink") || angles || animalBlink || lapSheet,crawl=args.contains("--crawl")
        let reference=args.contains("--reference"),plate=args.contains("--plate")
        let shoeStep=args.contains("--shoe-step")
        let strideTest=args.contains("--trail"),lapping=args.contains("--lapping")
        let hidePools=args.contains("--dry-pools"),noGlass=args.contains("--cloud-mirror")
        let saturated=args.contains("--runoff"),drying=args.contains("--drying")
        let ribbon=args.contains("--ripple-test"),plain=args.contains("--plain-water")
        let flatSoil=args.contains("--flat-soil"),terrainAudit=args.contains("--terrain-test")
        if terrainAudit {gridRanges()}
        let straight=args.contains("--straight"),sundown=args.contains("--sundown")
        let stages=args.contains("--stages"),broad=args.contains("--broad"),wholeScene=args.contains("--keep"),alwaysClip=args.contains("--clip")
        let measure=args.contains("--cost") || stages,movie=args.contains("--movie") || film
        let count=args.contains("--long") ? 180:args.contains("--short") ? 24:args.contains("--reel") ? 132:90
        let width=tiny ? 960:hd ? 1920:args.contains("--5k") ? 5120:3840,height=width*9/16
        args.removeAll{$0.hasPrefix("--")}
        let lightGrid=CommandLine.arguments.contains("--sun-grid")
        let receipts=CommandLine.arguments.contains("--ledger")
        var failedWaterScenes=[String]()
        let waterControl=CommandLine.arguments.contains("--water-control")
        if testSheet {checkWaterControls()}
        let catalog=receipts ? subjects:scenes
        Study.require(Set(catalog).count==catalog.count,"duplicate scene or model key")
        if args.isEmpty {args=catalog}
        Study.require(args.allSatisfy{catalog.contains($0)})
        let device=Study.value(MTLCreateSystemDefaultDevice(),"Metal required")
        let renderer=try Renderer(device)
        if device.supportsFamily(.apple7) && device.supportsFamily(.metal3) && (renderer.groom==nil || renderer.meadow==nil) {
            Study.fail("Metal mesh pipeline failed to initialize")
        }
        renderer.broadPass=broad;renderer.wholeScene=wholeScene;renderer.alwaysClip=alwaysClip
        renderer.farShadowsOnly=farOnly;renderer.allCasters=allCasters
        renderer.fittings.rawLeaves=broad
        if stages {renderer.stageClock=try StageClock(device)}
        renderer.hidePools=hidePools;renderer.hideLivePool=noGlass
        renderer.noRefraction=straight
        renderer.water.ripples.disabled=plain
        renderer.water.ripples.measure = !measure && !movie
        renderer.meadow?.disabled=flatSoil || CommandLine.arguments.contains("--mown")
        renderer.meadow?.inspect = !measure && !movie
        renderer.meadow?.untouched=CommandLine.arguments.contains("--no-bend")
        renderer.topsoil.disabled=flatSoil
        renderer.topsoil.inspect = !measure && !movie
        renderer.groom?.measure = !measure && !movie
        let context=CIContext(mtlDevice:device)
        let color=Study.value(CGColorSpace(name:CGColorSpace.sRGB))
        let d=MTLTextureDescriptor.texture2DDescriptor(pixelFormat:.bgra8Unorm,width:width,height:height,mipmapped:false)
        d.usage=[.renderTarget,.shaderRead];d.storageMode = .shared
        let out=Study.value(device.makeTexture(descriptor:d))
        print("detail",device.name,width,height)
        if receipts {ledger(renderer,out,args);return}
        if CommandLine.arguments.contains("--dissolve") {handover(renderer,out,args);return}
        if !CommandLine.arguments.contains("--lens-only") {
            countModels()
            census()
        }
        for key in args {
            var base=setup(key,renderer)
            if curbScenes.contains(key) && (CommandLine.arguments.contains("--reel")) {
                var start=World(seed:key=="vanPass" || key=="lorryPass" ? 13:81)
                for _ in 0..<(base.tick-15) {start.step()}
                base=start
            }
            if CommandLine.arguments.contains("--porch") {doorstep(&base,renderer)}
            if dark {renderer.studySunHour=20.5}
            if let customHour {renderer.studySunHour=customHour}
            if wet {
                base.rain=true
                var a=base.atmosphere ?? Atmosphere()
                a.cloud=max(a.cloud,5.1);a.wind=max(a.wind,0.82)
                base.atmosphere=a
                base.reservoir.wetTop=max(base.reservoir.wetTop,0.96)
            }
            if afterRain {
                base.rain=false
                var a=base.atmosphere ?? Atmosphere()
                a.cloud=1.9;a.evaporation=0.14;a.wind=0.58
                base.atmosphere=a
                base.reservoir.wetTop=0.95
                base.reservoir.fast=0.18
            }
            if let customCloud {
                var a=base.atmosphere ?? Atmosphere()
                a.cloud=customCloud
                base.atmosphere=a
            }
            if saturated || drying {
                base.reservoir.wetTop=drying ? 0.986:1
                base.reservoir.fast=drying ? 0.037:0.49
            }
            if ebb {base.tick+=621}
            let member=track ?? 0
            if portrait {
                Study.require(base.people.indices.contains(member))
                renderer.portraitLens.begin()
                renderer.portraitLens.elapsed=1/30
                if fixedPortrait {
                    // The same in-game portrait lens, after a drag to the
                    // exact yaw and pitch chosen for this view. Macro
                    // studies aimed at the lid or mouth are closer than
                    // the orbit about the head. Match Input.closestLens
                    // when asking for a playable portrait of that person.
                    if renderer.camera.radius<0.24 {
                        print("portrait limit",key,renderer.camera.radius,"->",0.24)
                        renderer.camera.radius=0.24
                    }
                    renderer.portraitLens.manual()
                } else {renderer.camera=Camera.portrait(base,base.people[member])}
            }
            var live=base,prev=base
            let cam=renderer.camera
            print("shot",key,"tick",base.tick,"camera",cam.center,cam.radius)
            var gpu=[Double](),cpu=[Double](),wall=[Double]()
            var history=Crawl(),printout=Plate(reference)
            let frames=reference ? 16:crawl ? 9:testSheet ? 1:measure || movie ? count:blinkTest ? 7:1
            var buffer=Data(count:movie ? width*height*4:0)
            let output=URL(fileURLWithPath:key+(film ? ".mp4":movie ? ".bgra":".png"))
            if !measure {Study.require(!FileManager.default.fileExists(atPath:output.path),"use a new folder")}
            let job=Process()
            var raw:FileHandle?
            if film {
                let pipe=Pipe()
                job.executableURL=URL(fileURLWithPath:"/opt/homebrew/bin/ffmpeg")
                job.arguments=["-v","error","-n","-f","rawvideo","-pixel_format","bgra",
                               "-video_size","\(width)x\(height)","-framerate","30","-i","-",
                               "-an","-vf","scale=out_color_matrix=bt709,format=nv12",
                               "-c:v","h264_videotoolbox","-b:v",width>2000 ? "91M":"35M",
                               "-color_primaries","bt709","-color_trc","bt709","-colorspace","bt709",
                               "-movflags","+faststart",output.path]
                job.standardInput=pipe
                try job.run()
                raw=pipe.fileHandleForWriting
            } else if movie {
                Study.require(FileManager.default.createFile(atPath:output.path,contents:nil))
                raw=try FileHandle(forWritingTo:output)
            }
            renderer.resetWeatherBlend()
            for j in (measure ? -12:0)..<frames {
                try autoreleasepool {
                    var w=base
                    if tracking {
                        let t=Float(max(0,j))/30
                        let down=smooth(0.73,1.12,t)*(1-smooth(2.14,2.61,t))
                        let high=smooth(2.87,3.27,t)*(1-smooth(3.96,4.24,t))
                        let angle=movie ? 8*high-18*down:elevation
                        portraitPose=direction(angle,Study.value(w.people.first?.identity),w.seconds+t)
                    } else {
                        portraitPose=speech(key,movie ? j:nil)
                    }
                    if lapSheet && !movie && !measure {
                        Study.require(w.people.count==1 && w.people[0].atCup != nil)
                        w.people[0].atCup?.hold=8
                        renderer.fraction=[0,0.27,0.41,0.54,0.63,0.75,0.91][j]
                    } else if animalBlink && !movie && !measure {
                        Study.require(key.hasPrefix("cat") || key.hasPrefix("dog"))
                        let cat=key.hasPrefix("cat")
                        let phase=Float((w.people[0].pet?.id ?? 0)&127)*0.9314
                        let period:Float=cat ? 5.76:4.38
                        let cycle=ceil((w.seconds+phase)/period-0.439)
                        let samples:[Float]=[-0.125,-0.053,-0.024,0.003,0.027,0.049,0.106]
                        let time=period*(cycle+0.439+samples[j]*(cat ? 1:0.55))-phase
                        w.tick=Int(time*10)
                        renderer.fraction=1+(time-w.seconds)*10
                    } else if blinkTest && !movie && !measure {
                        let id=Study.value(w.people.first?.identity)
                        let time=(0...6600).first {k in EyeMotion(Float(k)*0.001,id,ConversationPose(),nil).blink>=0.9999}
                        let k=Study.value(time)+(angles ? 12:[-110,-68,-41,12,82,140,195][j])
                        if angles {
                            renderer.camera.yaw=[-1.26,-0.84,-0.53,0.115,0.572,1.014,1.274][j]
                            renderer.camera.pitch=[0.28,-0.15,0.105,0.022,-0.21,0.063,-0.172][j]
                            // Use the actual 24 cm limit for a player orbit
                            // here. --blink retains the 10.3 cm study lens.
                            renderer.camera.radius=max(0.24,cam.radius)
                            // Aim at the nearer eye when crossing the nose.
                            // Otherwise the camera can pass into the far
                            // cheek and clip the head at the near plane.
                            if ["waterline","lightEye","lookAside","womanEye"].contains(key),j<3 {
                                let standing=w.resident(w.people[0])?.stature(w.familyTime) ?? 1
                                renderer.camera.center.x=cam.center.x-0.066*standing
                            }
                        }
                        w.tick=k/100
                        renderer.fraction=1+Float(k%100)*0.01
                        let pose=EyeMotion(Float(k)*0.001,id,ConversationPose(),nil)
                        print("shutter",key,id,k,pose.lids,pose.gaze)
                    }
                    if movie || measure {
                        let step=max(0,j)
                        let u=Float(step)/Float(frames)
                        renderer.camera.yaw=cam.yaw+(movie ? (smooth(0,1,u)-0.5)*0.64:0.062*sin(6.28*u))
                        renderer.fraction=1+Float(step%3)/3
                        w.tick+=step/3
                        if baskScenes.contains(key) {
                            renderer.camera=baskCamera(key,w,renderer.fraction)
                            if movie {renderer.camera.yaw+=(smooth(0,1,u)-0.5)*0.46}
                        }
                        if sunningScenes.contains(key) {
                            renderer.camera=sunningCamera(key,w,renderer.fraction)
                            if movie {renderer.camera.yaw+=(smooth(0,1,u)-0.5)*0.46}
                        }
                        if coilScenes.contains(key) {
                            renderer.camera=coilCamera(key,w,renderer.fraction)
                            if movie {renderer.camera.yaw+=(smooth(0,1,u)-0.5)*0.46}
                        }
                        if flatsScenes.contains(key) {
                            renderer.camera=flatsCamera(key,w,renderer.fraction)
                            if movie {renderer.camera.yaw+=(smooth(0,1,u)-0.5)*0.46}
                        }
                        if helixScenes.contains(key) {
                            renderer.camera=helixCamera(key,w,renderer.fraction)
                            if movie {renderer.camera.yaw+=(smooth(0,1,u)-0.5)*0.46}
                        }
                        if papilioScenes.contains(key) {
                            renderer.camera=papilioCamera(key,w,renderer.fraction)
                            if movie {renderer.camera.yaw+=(smooth(0,1,u)-0.5)*0.46}
                        }
                        if tepalScenes.contains(key) {
                            renderer.camera=tepalCamera(key,w,renderer.fraction)
                            if movie {renderer.camera.yaw+=(smooth(0,1,u)-0.5)*0.46}
                        }
                        if daisyScenes.contains(key) {
                            if key=="bellisClose" {
                                let hours:Float=7.239+2.491*u
                                w.season?.elapsed=Int(hours*Float(Season.hour))
                                renderer.studySunHour=w.hour
                            }
                            renderer.camera=daisyCamera(key,w,renderer.fraction)
                            if movie {renderer.camera.yaw+=(smooth(0,1,u)-0.5)*0.46}
                        }
                        if fungusScenes.contains(key) {
                            renderer.camera=fungusCamera(key,w,renderer.fraction)
                            if movie {renderer.camera.yaw+=(smooth(0,1,u)-0.5)*0.46}
                        }
                        if shoalScenes.contains(key) {
                            renderer.camera=shoalCamera(key,w,renderer.fraction)
                            if movie {renderer.camera.yaw+=(smooth(0,1,u)-0.5)*0.46}
                        }
                        if batoidScenes.contains(key) {
                            renderer.camera=batoidCamera(key,w,renderer.fraction)
                            if movie {renderer.camera.yaw+=(smooth(0,1,u)-0.5)*0.46}
                        }
                        if moridScenes.contains(key) {
                            renderer.camera=moridCamera(key,w,renderer.fraction)
                            if movie {renderer.camera.yaw+=(smooth(0,1,u)-0.5)*0.46}
                        }
                        if benthosScenes.contains(key) {
                            renderer.camera=benthosCamera(key,w,renderer.fraction)
                            if movie {renderer.camera.yaw+=(smooth(0,1,u)-0.5)*0.46}
                        }
                        if dragonScenes.contains(key) {
                            renderer.camera=dragonCamera(key,w,renderer.fraction)
                            if movie {renderer.camera.yaw+=(smooth(0,1,u)-0.5)*0.46}
                        }
                        if sikaScenes.contains(key) {renderer.camera=sikaCamera(key,Sika.time(w,renderer.fraction))}
                        if ["sail","cabinBoat","return","sailWake","hold","wheel"].contains(key) {
                            w.ferry.phase+=step/3
                            let x=w.ferry.fraction-base.ferry.fraction
                            renderer.camera.center=cam.center+V(-16*x,w.tide-base.tide,-4*x)
                        }
                        if let point=lookouts[key] {
                            let t=w.seconds+(renderer.fraction-1)*0.1
                            renderer.camera=perched(w,t,key,point.slot)
                        }
                        if let a=base.ecology.animals.first,["wingPlate","moorwing","summerGlow","glowOverWater","fireBelly","batWatch","nightwing","membrane","bankBat","lanternfly","glow","wings","fritillary"].contains(key) {
                            let dt=Float(step)/30
                            renderer.camera.center=cam.center+(a.focus(base.seconds+dt)-a.focus(base.seconds))
                        }
                        if key=="strike" {w.ecology.animals[0].next=base.wildTime+52}
                        if shoeStep {
                            Study.require(w.people.count==1 && w.people[0].species==0)
                            let size=w.resident(w.people[0])?.stature(w.familyTime) ?? 1
                            let speed:Float=1.08*sqrt(size)
                            let t=Float(step)/30,d=t*speed
                            let p=P(12.05-d,0.04)
                            let heading:Float = -.pi*0.5
                            let origin=w.footing(p)
                            w.people[0].p=p;w.people[0].goal=P(4,0.04)
                            w.people[0].heading=heading;w.people[0].pace=speed
                            w.people[0].gait=5.24*d/size
                            let high=["outfit","resident"].contains(key)
                            let aim=origin+up*(high ? 0.937:0.207)*size
                            let angle=high ? 0.818:1.47
                            renderer.camera=Camera(center:aim,yaw:heading+Float(angle)+0.19*sin(1.27*t),
                                pitch:high ? 0.074:0.113,radius:(high ? 2.34:0.821)*size)
                        }
                        if strideTest && (key=="wetPaws" || key=="wetDog") {
                            let t=Float(step)/30, dog=key=="wetDog"
                            let speed:Float=dog ? 0.71:0.643
                            let p=P(1.75*Float.pi,speed*(t-2.18))
                            let lateral:Float=dog ? 0.236:0.173
                            w.people[0].p=p
                            w.people[0].goal=P(p.x,1.91)
                            w.people[0].heading=0
                            w.people[0].pace=speed
                            w.people[0].gait=(dog ? 13.2:17)*t*speed
                            renderer.camera=Camera(center:w.footing(p)+V(0,0.083,lateral),yaw:1.138+0.076*cos(t),pitch:0.226,radius:dog ? 0.662:0.525)
                        } else if strideTest {
                            // Move down an uncrowded section of the path at constant
                            // speed. The lighting, shadows and terrain stay in place.
                            Study.require(["hare","fox","hareGrass","foxGrass","dogSide","catSide","dogPaws","catPaws","dogHeel","catHeel"].contains(key))
                            let speed:Float=key.hasPrefix("hare") ? 0.92:0.85
                            let t=Float(step)/30
                            let x=11.7-speed*t
                            let p=P(x,0.04)
                            let heading:Float = -.pi*0.5
                            let origin=w.footing(p)
                            let yaw=heading+1.49+0.18*cos(1.41*t)
                            if !w.people.isEmpty {
                                w.people[0].p=p;w.people[0].goal=p
                                w.people[0].heading=heading;w.people[0].pace=speed
                                let dog=key.hasPrefix("dog")
                                w.people[0].gait=(dog ? 13.2:17)*t*speed
                                if key.hasSuffix("Side") {
                                    renderer.camera=Camera(center:origin+up*(dog ? 0.294:0.193),yaw:yaw,pitch:0.113,radius:cam.radius*1.27)
                                } else {
                                    let fore=key.hasSuffix("Paws")
                                    let scale=w.people[0].animalScale(0)
                                    let aim=origin+V(fore ? -0.245:0.247,0.079,0.029)*scale
                                    renderer.camera=Camera(center:aim,yaw:yaw+(fore ? -0.41:0.67),pitch:0.072,radius:0.477*scale)
                                }
                            } else {
                                w.ecology.animals[0].p=p;w.ecology.animals[0].goal=p
                                w.ecology.animals[0].heading=heading;w.ecology.animals[0].pace=speed
                                w.ecology.animals[0].phase=7.7*t*speed
                                renderer.camera=Camera(center:origin+up*(key.hasPrefix("hare") ? 0.218:0.274),yaw:yaw,pitch:0.112,radius:cam.radius*1.27)
                            }
                        }
                        if lapping,w.people.count==1,w.people[0].atCup != nil {
                            let person=w.people[0].species==0
                            let offset:Int=person && ["drink","thumb","tea","liquid"].contains(key) ? 26:0
                            let frame=step+offset
                            renderer.fraction=Float(frame%3)/3
                            let elapsed=frame/3+1
                            let limit=person ? 31:39
                            w.people[0].atCup?.hold=min(elapsed,limit)
                            if elapsed>=limit {w.people[0].atCup?.leaving=elapsed-limit}
                            let f=Float(frame)/30
                            if person && ["tea","drink","thumb","liquid"].contains(key) {
                                var center=cam.center
                                let mesh=Mesh(instanced:true)
                                mesh.life(w,renderer.fraction,w.footing(w.people[0].p)+up)
                                if let cup=mesh.parts.first(where:{$0.shape == .yunomi}) {
                                    center=cup.transform.anchor.xyz
                                }
                                let glide=smooth(0.9,1.72,f)*(1-smooth(3.07,4.13,f))
                                let r=cam.radius+(1-glide)*0.118
                                renderer.camera=Camera(center:center,yaw:cam.yaw+(u-0.5)*0.65,
                                    pitch:cam.pitch+0.33*(1-glide),radius:r)
                            }
                        }
                        if carViews.contains(key) {
                            let i=laneFor(key)
                            let q=Car(i,w.seconds+(renderer.fraction-1)*0.1).p
                            let d=q-Car(i,base.seconds).p
                            renderer.camera.center=cam.center+V(d.x,0,d.y)
                        }
                        if sundown {
                            renderer.studySunHour=16.68+2.91*u
                            renderer.camera.yaw=cam.yaw+(u-0.5)*0.218
                        }
                        if weatherSweep {
                            // Sweep time & weather smoothly across clear -> cloudy -> rain -> post-rain -> golden hour -> dusk.
                            renderer.studySunHour=11.5+7.35*u
                            var a=w.atmosphere ?? Atmosphere()
                            let cloudBuild=smooth(0.08,0.34,u)*(1-smooth(0.56,0.84,u))
                            a.cloud=Double(0.35+4.95*cloudBuild+0.9*smooth(0.75,0.98,u))
                            a.evaporation=Double(0.04+0.12*smooth(0.45,0.72,u)*(1-smooth(0.82,1.0,u)))
                            a.wind=Double(0.42+0.44*cloudBuild)
                            w.atmosphere=a
                            w.rain = u>=0.34 && u<0.58
                            w.reservoir.wetTop=smooth(0.32,0.44,u)*(1-0.25*smooth(0.62,0.98,u))
                            renderer.camera.yaw=cam.yaw+(smooth(0,1,u)-0.5)*0.34
                        }
                        if rainStep {
                            // Fixed camera, fixed hour and cloud, toggling world.rain clear -> rain -> clear.
                            renderer.studySunHour=14.5
                            var a=w.atmosphere ?? Atmosphere()
                            a.cloud=2.8;a.wind=0.62;a.evaporation=0.08
                            w.atmosphere=a
                            w.reservoir.wetTop=0.72
                            w.rain = u>=0.20 && u<0.60
                            renderer.camera=cam
                        }
                        if travel {
                            renderer.camera.radius=cam.radius*pow(14,smooth(0,1,u))
                        }
                        if walk {
                            let gait=Float(step)*0.18
                            for index in w.people.indices {
                                w.people[index].pace=0.78
                                w.people[index].gait=gait
                            }
                            for index in w.ecology.animals.indices {
                                w.ecology.animals[index].pace=0.8
                                w.ecology.animals[index].phase=gait
                            }
                        }
                    }
                    if lapSlow && (movie || measure) {
                        let frame=max(0,j)
                        let f=Float(frame)/24
                        w.tick=base.tick+Int(f)
                        w.people[0].atCup?.hold=7+Int(f)
                        renderer.fraction=f-floor(f)
                        renderer.camera=cam
                    }
                    if j>=0 {renderer.stageClock?.begin()}
                    let t=ProcessInfo.processInfo.systemUptime
                    if j>=0 && curbScenes.contains(key) && CommandLine.arguments.contains("--reel") {
                        if j%3==0 {prev=live;live.step()}
                        renderer.fraction=Float(j%3)/3
                        w=live.interpolated(from:prev,renderer.fraction)
                    }
                    if track != nil && j>=0 {
                        if j%3==0 {prev=live;live.step()}
                        renderer.fraction=Float(j%3)/3
                        w=live.interpolated(from:prev,renderer.fraction)
                        Study.require(w.people.indices.contains(member) && w.people[member].actorKey==base.people[member].actorKey)
                        renderer.camera=cam
                    }
                    if ["school","pike","fledge"].contains(key) && j>=0 && (movie || measure) {
                        if j%3==0 {prev=live;live.step()}
                        renderer.fraction=Float(j%3)/3
                        w=live.interpolated(from:prev,renderer.fraction)
                        let first=Study.value(base.ecology.animals.first{$0.species == .fish})
                        let a=Study.value(w.ecology.animals.first{$0.id==first.id})
                        renderer.camera=cam
                        let focus=a.focus(w.seconds+(renderer.fraction-1)*0.1,in:w)
                        renderer.camera.center=focus
                        renderer.camera=renderer.camera.channelLens(focus)
                        if j%30==0 {print("swim",key,j,w.tick,a.id,a.p,a.pace,a.heading)}
                    }
                    if crawl {renderer.rasterPhase=P(Float(j)/8,0)}
                    if reference {renderer.rasterPhase=(P(Float(j%4),Float(j/4))-P(repeating:1.5))*0.25}
                    let original=renderer.camera
                    if let m=renderer.meadow,m.inspect {memset(m.meter.contents(),0,m.meter.length)}
                    let fadeStep:Float=(movie && !measure && j>0) ? (1.0/30.0):0
                    let cmd=renderer.draw(w,out,portrait:portrait ? member:nil,weatherFadeStep:fadeStep)
                    if j==0 && renderer.currentPane.y>0 {print("glass reflect",key,renderer.currentPane)}
                    if portrait {
                        let view=Study.value(renderer.portraitView)
                        Study.require(original.center==renderer.camera.center && original.eye==renderer.camera.eye)
                        Study.require(dot(view.eye,view.eye).isFinite)
                        let power=renderer.lastMagnification
                        Study.require((1...3.641).contains(power) && (w.people[member].species==0 || power==1))
                        let eye=renderer.opticalEye
                        if j==0 || track != nil {print("portrait",key,j,view.center,view.eye,view.radius,view.yaw,view.pitch,power,distance(eye,view.center))}
                    }
                    let encoded=ProcessInfo.processInfo.systemUptime
                    cmd.commit();cmd.waitUntilCompleted()
                    let done=ProcessInfo.processInfo.systemUptime
                    if j>=0 {try renderer.stageClock?.finish()}
                    if strideTest && renderer.poolRings.count>1 {
                        print("press",key,j,renderer.poolRings.count-1,renderer.poolRings.last!)
                    }
                    if let e=cmd.error {throw e}
                    Study.require(cmd.status == .completed)
                    if j==0 {
                        if lightGrid {verifyLight(renderer,key)}
                        print("pools",key,renderer.poolSites.count,"submitted",renderer.poolSites.count*RainPool.count/3,"wetTop",w.reservoir.wetTop,"fast",w.reservoir.fast)
                        if let m=renderer.meadow,m.inspect {
                            let p=m.meter.contents().bindMemory(to:UInt32.self,capacity:8)
                            print("meadow",key,"roots",p[0],"leaves",p[1],"faces",p[5],"pressed",p[2],"hash",p[3])
                            Study.require(p[5]>=p[1]*14 && p[5]<=p[1]*30 && (p[5]-p[1]*14)%16==0)
                            Study.require(p[4]==0 && p[1]<=8*p[0] && p[2]<=p[0],"meadow bounds")
                            if m.disabled || m.untouched {Study.require(p[2]==0)}
                            if m.disabled {Study.require(p[0]==0)}
                            if !m.disabled && grassScenes.contains(key) && !portrait && !travel && !strideTest && !movie {
                                Study.require(p[0]>0 && p[1]>=p[0])
                                if key.hasSuffix("Grass") && !m.untouched {Study.require(p[2]>0,"no paw contact")}
                            }
                        }
                        let bed=renderer.topsoil.summary
                        print("soil",key,bed.patches,"source",bed.original,"estimated",bed.estimated,"max-edge",bed.maximum)
                        if let g=renderer.groom,g.measure {
                            let out=g.scratch.contents().bindMemory(to:UInt32.self,capacity:Groom.counters)
                            let emitted=[0,1,2,3,4,5,8,9,16].reduce(UInt32(0)){$0 &+ out[$1*4]}
                            Study.require(emitted==out[60] && out[61]==out[62],"fibre IDs changed during packing")
                            if emitted>0 {print("packed",key,emitted,out[61])}
                            if g.ribbonCount>0 {print("ribbons",key,"requested",g.ribbonCount,"processed",out[43])}
                            Study.require(g.ribbonCount==Int(out[43]),"incomplete strand draw")
                            for (j,kind) in ["dog","cat","fox","hare","sparrow","locks","complexion","lashes","bat","down","babyHair","fingers","fabric","neck","cornea","control","sika","vellus"].enumerated() where j != 15 && out[j*4]>0 {
                                print("pelt",key,kind,"strands",out[j*4],"body",out[j*4+1],"tail",out[j*4+2])
                            }
                        }
                        print("drops",key,renderer.fittings.rainTriangles)
                        for shape in Piece.allCases {
                            let offset=shape.rawValue*4
                            let levels=Array(renderer.fittings.submitted[offset..<(offset+4)])
                            if levels.max() ?? 0 > 0 {print("extra",key,shape,levels,levels.reduce(0,+))}
                        }
                        let areas=renderer.water.patches(volcano:w.setting.volcano,bay:renderer.coast != nil)
                        let faces=renderer.water.count/3
                        print("reflection-percent",key,renderer.mirrorPercent)
                        print("local-reflection",key,renderer.closeMirror)
                        let crest=renderer.water.ripples.stats
                        print("ripple",key,"tiles",crest.tiles,"patches",crest.patches,"edge",crest.peak,
                              "base",crest.tiles*faces,"estimate",crest.estimate)
                        let regular=(renderer.waterPatches.river+renderer.waterPatches.sea-crest.tiles)*faces
                        print("visible-water",key,"fixed",regular,"plus tessellation estimate",crest.estimate)
                        print("river",areas.river*faces,"sea",areas.sea*faces,"tiles",(renderer.tiles[0]?.1.count ?? 0)/3)
                    }
                    if j>=0 {
                        cpu.append((encoded-t)*1000)
                        gpu.append((cmd.gpuEndTime-cmd.gpuStartTime)*1000)
                        wall.append((done-t)*1000)
                    }
                    if reference || plate {
                        try printout.sample(key,j,out)
                    } else if crawl {
                        history.sample(key,j,out)
                    } else if ribbon {
                        let sheet=renderer.water.ripples
                        func plane(_ coarse:Bool)->MTLBuffer {
                            sheet.flat=true;sheet.disabled=coarse
                            let c=renderer.draw(w,out)
                            c.commit();c.waitUntilCompleted()
                            Study.require(c.status == .completed)
                            sheet.flat=false;sheet.disabled=false
                            return bufferDepth(renderer)
                        }
                        let a=plane(true),b=plane(false),n=width*height
                        var holes=0,gaps=0,peak:Float=0
                        withExtendedLifetime((a,b)) {
                            let v=a.contents().bindMemory(to:Float.self,capacity:n)
                            let q=b.contents().bindMemory(to:Float.self,capacity:n)
                            for i in 0..<n where v[i] != q[i] {
                                if v[i]<1 && q[i]==1 {holes+=1}
                                let delta=abs(q[i]-v[i])
                                peak=max(peak,delta)
                                if delta>0.00001 {gaps+=1}
                            }
                        }
                        print("water-grid",key,"lost",holes,"depth>1e-5",gaps,"peak",peak)
                        Study.require(holes==0 && gaps==0)
                    } else if terrainAudit {
                        seams(renderer,key,w,out)
                    } else if depthAudit {
                        depthTest(renderer,key,w,out)
                    } else if testSheet {
                        func read()->[UInt8] {
                            var values=[UInt8](repeating:0,count:width*height*4)
                            out.getBytes(&values,bytesPerRow:width*4,from:MTLRegionMake2D(0,0,width,height),mipmapLevel:0)
                            return values
                        }
                        let clipped=read()
                        func sample(_ unculled:Bool)->[UInt8] {
                            WaterSheet.wholeSheet=unculled && !mirrorTest
                            WaterSheet.fullMirror=unculled && mirrorTest
                            let reference=renderer.draw(w,out)
                            reference.commit();reference.waitUntilCompleted()
                            Study.require(reference.status == .completed)
                            WaterSheet.wholeSheet=false;WaterSheet.fullMirror=false
                            return read()
                        }
                        if waterAudit {
                            func emit(_ k:Int,_ frame:[UInt8])throws {
                                try Data(frame).write(to:URL(fileURLWithPath:key+"-\(k).bgra"),options:.withoutOverwriting)
                            }
                            try emit(0,clipped)
                            for j in 1...6 {try emit(j,sample(j==2 || j==3 || j==6))}
                        }
                        // Compare steady-state passes with the same sampler state.
                        // Also report the very first render separately.
                        var trimmed=sample(false)
                        var cold=0,coldCount=0
                        for i in trimmed.indices where trimmed[i] != clipped[i] {
                            let d=abs(Int(trimmed[i])-Int(clipped[i]))
                            cold=max(cold,d)
                            if d>1 {coldCount+=1}
                        }
                        print("cold-repeat",key,cold,"changed>1",coldCount)
                        if cold>1 {
                            // A freshly populated sampler can vary for the first two
                            // identical draws. Prime both passes before the comparison.
                            _=sample(true)
                            trimmed=sample(false)
                        }
                        let whole=sample(true)
                        var changed=0,maximum=0
                        for index in whole.indices where trimmed[index] != whole[index] {
                            let d=abs(Int(whole[index])-Int(trimmed[index]))
                            maximum=max(maximum,d)
                            if d>1 {changed+=1}
                        }
                        print("water-check",key,w.tide,"changed>1",changed,"max",maximum)
                        if !waterAudit && (maximum>1 || waterControl) &&
                            !diagnoseWater(key,renderer,trimmed,whole,sample:sample) {
                            failedWaterScenes.append(key)
                        }
                    } else if let raw {
                        buffer.withUnsafeMutableBytes { b in
                            out.getBytes(b.baseAddress!,bytesPerRow:width*4,from:MTLRegionMake2D(0,0,width,height),mipmapLevel:0)
                        }
                        try raw.write(contentsOf:buffer)
                    } else if !measure {
                        let image=Study.value(CIImage(mtlTexture:out,options:[.colorSpace:color])).oriented(.downMirrored)
                        let path=blinkTest ? URL(fileURLWithPath:key+"-"+String(j)+".png"):output
                        try context.writePNGRepresentation(of:image,to:path,format:.RGBA8,colorSpace:color)
                    }
                }
            }
            try raw?.close()
            if film {job.waitUntilExit();Study.require(job.terminationStatus==0,"video encoding failed")}
            func stats(_ a:[Double])->String {
                let sorted=a.sorted()
                return [50,95,99].map{String(format:"%.2f",sorted[($0*sorted.count+99)/100-1])}.joined(separator:"/")
            }
            renderer.stageClock?.report(key)
            if let sun=renderer.currentWindow {print("sun",key,"mm",sun.x*1000,"strength",sun.z)}
            print("time",key,frames,"cpu",stats(cpu),"gpu",stats(gpu),"serial",stats(wall))
            fflush(stdout)
        }
        if testSheet && !waterAudit {
            print("water catalog",args.count,"failed",failedWaterScenes.count)
            Study.require(failedWaterScenes.isEmpty,"water mismatch: "+failedWaterScenes.joined(separator:", "))
        }
    }
}

// Render production garments, faces, rigs and bedding on a level swatch.
// The scene clock is held fixed for reproducible lighting. Animation uses
// the actual subject clock, including sub-tick interpolation.
private struct DomesticStudy {
    var world:World
    let index:Int
    let subject:String
    let anchor=V(8,2,0)
    init(_ name:String,_ modern:Bool=true,_ seed:UInt64=81) {
        var w=World(seed:seed)
        w.pets()
        w.era=modern ? 3:0
        let species=["dog","pup"].contains(name) ? 1:["cat","kitten"].contains(name) ? 2:0
        let female=name=="woman" || name=="kid" || name=="teen" || name=="junior"
        let index=w.people.firstIndex{a in
            a.species==species && (species != 0 || w.resident(a)?.female==female)
        } ?? Study.value(w.people.firstIndex{$0.species==species})
        w.people[index].passage=Doorway(lot:0,step:Doorway.frames)
        self.index=index
        world=w;subject=name
    }
    var id:Int {world.people[index].identity ?? world.people[index].pet?.id ?? index}
    mutating func moment(_ seconds:Double)->Float {
        let tenths=seconds*10
        let tick=Int(tenths.rounded(.up))
        world.tick=tick
        if let i=world.people[index].identity {
            let years=subject=="baby" ? 0:subject=="kid" ? 7:subject=="teen" ? 12:
                      subject=="junior" ? 6:subject=="elder" ? 78:subject=="five" ? 5:
                      subject=="eleven" ? 11:32
            world.lineage?.members[i].born=tick-years*yearTicks
        } else {
            let juvenile=subject=="pup" || subject=="kitten"
            world.people[index].pet?.born=tick-(juvenile ? 1140:25711)
        }
        return Float(tenths-Double(tick)+1)
    }

    func floor(_ mesh:Mesh) {
        mesh.pose(anchor)
        mesh.box(V(0,-0.075,0),V(62,0.052,62),rgb(0xafa88e),9)
        for j in -8...8 {
            for k in -13...13 {
                let center=V(1.58*Float(j)+(k%2==0 ? 0:0.79),-0.023,0.79*Float(k))
                let n=FaceRhythm(j,k).value(7)
                mesh.box(center,V(1.578,0.046,0.788),rgb(0xafa88e)*(0.93+0.087*n),9)
                for side:Float in [-1,1] {
                    let edge=center+V(0,0.0228,0.376*side)
                    mesh.box(edge,V(1.578,0.0007,0.036),rgb(0x596054),9)
                }
            }
        }
        mesh.pose()
    }
}

extension DetailCheck {
    static func domesticFit(_ flags:[String]) {
        if flags.contains("--bench") {domesticCost(flags.contains("--devices"));return}
        if flags.contains("--devices") {domesticDevices(flags);return}
        if flags.contains("--motion") {domesticContinuity(flags);return}
        let full=flags.contains("--full")
        let trace=flags.contains("--trace")
        let subjects=full ? ["man","woman","elder","kid","baby","dog","cat","pup","kitten"]:
                            ["man","woman","kid","baby","dog","cat"]
        let saves=full ? [UInt64(81),13,345]:[UInt64(81)]
        var checks=0,vertexCount=0
        var lowest:Float=0,widest:Float=0,longest:Float=0
        var retained=0,clipped=0,holds=0
        var furthest:Float=0,inside=Float.infinity,highestPaw:Float=0
        var clearance=Float.infinity,pillowMin=Float.infinity,pillowMax = -Float.infinity
        for seed in saves {
            for who in subjects {
                for detail in [false,true] {
                    var data=DomesticStudy(who,detail,seed)
                    let index=data.index
                    let t=DomesticPose.change(data.id,2)
                    let fraction=data.moment(t-6)
                    let w=data.world
                    let size=DomesticPose.footprint(w,index)
                    let support=DomesticPose.support(w,index)
                    let floor=V(5,1.18,1.83),yaw:Float=0.642
                    let vacant=Mesh(instanced:true,strands:detail)
                    vacant.householdBedding(w,index,at:floor,facing:yaw,detail:detail)
                    validate(vacant)
                    let forward=dir(yaw),right=cross(up,forward)
                    func local(_ p:V)->V {
                        let a=p-floor
                        return V(dot(a,right),a.y,dot(a,forward))
                    }
                    for p in vacant.v {
                        let v=local(p.p.xyz)
                        Study.require(abs(v.x)<0.5*size.x+0.0001 && abs(v.z)<0.5*size.y+0.0001,
                                      "bedding exceeds footprint \(who) \(size) \(v)")
                        Study.require(v.y >= -0.0001)
                    }
                    let walker=Mesh(instanced:true,strands:detail)
                    walker.householdWalker(w,index,fraction,at:floor+up*support,facing:yaw,
                                           gait:0,pace:0,detail:detail)
                    validate(walker)
                    let n=full ? 17:5
                    var deep:Float=0,wide:Float=0,long:Float=0
                    var frames=0
                    for k in 0...(3*n) {
                        let phase=Float(k)/Float(n)
                        let s=sat(phase),r=sat(phase-1)
                        let f=data.moment(t-6+12*Double(sat(phase-2)))
                        let w=data.world
                        let mesh=Mesh(instanced:true,strands:detail)
                        mesh.pose(V(1,1,1),1.25)
                        let start=mesh.forward
                        let pose=DomesticPose(w,index,f,s,r),bed=Bedding(pose,detail)
                        mesh.assembleHousehold(w,index,pose,floor,yaw,detail,bed)
                        validate(mesh)
                        Study.require(mesh.footprints.isEmpty && mesh.base==V(1,1,1) && mesh.forward==start)
                        Study.require(!mesh.parts.contains{$0.shape == .tabi || $0.shape == .leatherBoot})
                        let body=mesh.v.dropLast(vacant.v.count)
                        Study.require(!body.isEmpty)
                        if k==0 {
                            Study.require(walker.v.count==body.count)
                            for (a,b) in zip(vacant.v,mesh.v.suffix(vacant.v.count)) {
                                Study.require(a.p==b.p,"standing resident moved bedding \(who)")
                            }
                            for (a,b) in zip(walker.v,body) {
                                Study.require(a.p==b.p && a.c==b.c && a.n==b.n,"walker junction \(who)")
                            }
                        }
                        var low=Float.infinity,high:Float=0,side:Float=0,end:Float=0,tag:Float=0
                        var p=V.zero
                        for v in body {
                            let q=local(v.p.xyz)
                            side=max(side,abs(q.x))
                            end=max(end,abs(q.z))
                            high=max(high,q.y)
                            if q.y<low {p=q;low=q.y;tag=v.n.w}
                        }
                        if trace {
                            print("body",who,detail ? "near":"far",phase,"limits",side,end,low-support,high,"lowest",tag,p)
                        }
                        wide=max(wide,side-size.x*0.5)
                        long=max(long,end-size.y*0.5)
                        deep=min(deep,low-support)
                        let fit=bed.clearance(mesh,body.count,floor,yaw)
                        if detail && !pose.baby && pose.species==0 && r>0.395 && r<0.605 {
                            holds+=1;furthest=max(furthest,length(fit.grab))
                        }
                        if trace && fit.grab.x.isFinite {
                            print("grasp",who,r,"edge mm",fit.grab*1000,"distance",length(fit.grab)*1000)
                        }
                        retained+=fit.tested;clipped+=fit.pierced
                        clearance=min(clearance,fit.minimum);inside=min(inside,fit.back)
                        if fit.head.isFinite && r==1 {
                            pillowMin=min(pillowMin,fit.head);pillowMax=max(pillowMax,fit.head)
                        }
                        if trace && (fit.pierced>0 || r==1 && fit.head.isFinite) {
                            print("clearance",who,detail ? "near":"far",phase,"pierced",fit.pierced,
                                  "of",fit.tested,"mm",fit.minimum*1000,"pillow",fit.head*1000)
                        }
                        if r==1 {
                            Study.require(pose.shut==1)
                            if pose.species != 0 {
                                let eyes=mesh.i.contains { index in
                                    let value=mesh.v[Int(index)].n.w
                                    return value>40.9 && value<42.4
                                }
                                Study.require(!eyes,"open eyes during sleep")
                                if k==2*n {
                                    let family=pose.species==2 ? "cat":"dog"
                                    let rig=Study.value(QuadRig.get(family+(detail ? "Near":"Far")))
                                    var y=Array(repeating:Float.infinity,count:rig.bones.count)
                                    for (j,weights) in rig.skin.enumerated() {
                                        let segment=Int(weights.j0)
                                        let height=1000*(local(mesh.v[j].p.xyz).y-support)
                                        y[segment]=min(y[segment],height)
                                    }
                                    for paw in PawPads.feet {highestPaw=max(highestPaw,y[paw.rawValue])}
                                    Study.require(y[0]<9 && y[2]<11,"floating pelvis or chest \(who)")
                                    if trace {
                                        let joints=y.map{$0.isFinite ? String(format:"%.2f",$0):"-"}
                                        print("joint",who,detail ? "near":"far",joints.joined(separator:" "))
                                    }
                                }
                            } else {
                                Study.require(EyeMotion(pose.time,pose.id,pose.face,nil,shut:pose.shut).lids>0.9999)
                            }
                        }
                        checks+=1;vertexCount+=mesh.v.count;frames+=1
                    }
                    print("domestic",who,detail ? "near":"far","seed",seed,"id",data.id,"frames",frames,
                          "m",size.x,size.y,"surface mm",1000*support,"margin mm",1000*wide,1000*long,1000*deep)
                    lowest=min(lowest,deep);widest=max(widest,wide);longest=max(longest,long)
                }
            }
        }
        Study.require(widest<0.0002 && longest<0.0002,"body exceeds assigned sleeping place")
        Study.require(lowest > -0.012,"body below cushion surface")
        Study.require(holds>0 && furthest<0.012,"fingers missed quilt edge \(furthest)")
        Study.require(highestPaw<5,"floating paw \(highestPaw)")
        Study.require(inside.isFinite && inside > -0.003,"body deeply through quilt backing")
        Study.require(retained>0 && clipped==0 && clearance>0.001,"body through quilt")
        Study.require(pillowMin > -0.019 && pillowMax<0.005 && pillowMax.isFinite,"pillow contact")
        print("domestic checked",checks,"vertices",vertexCount,"excess mm",widest*1000,longest*1000,
              "contact mm",lowest*1000,"coverage",retained,"pierced",clipped,"mm",clearance*1000,
              "pillow min max mm",pillowMin*1000,pillowMax*1000,"holds",holds,"max mm",furthest*1000,
              "inside mm",inside*1000,"highest paw mm",highestPaw)
    }

    // Mesh construction only. No GPU, no scene, no presentation wait.
    static func domesticCost(_ devices:Bool=false) {
        let tasks:[String:DomesticActivity]=["book":.book,"letter":.letter,
                                              "smartphone":.smartphone,"notebook":.notebook]
        let cases=devices ? ["seat","book","letter","smartphone","notebook"]:["empty","walk","seat","rest"]
        let subjects=devices ? ["man"]:["man","dog","cat"]
        for subject in subjects {
            for detail in [false,true] {
                var data=DomesticStudy(subject)
                let t=DomesticPose.change(data.id,2)
                for state in cases {
                    let task=tasks[state] ?? .idle
                    var times=[Double]()
                    var vertices=0
                    for frame in 0..<35 {
                        let f=data.moment(t-0.55+Double(frame)/30)
                        let w=data.world,index=data.index
                        let start=DispatchTime.now().uptimeNanoseconds
                        let mesh=Mesh(instanced:true,strands:detail)
                        switch state {
                        case "empty":
                            mesh.householdBedding(w,index,at:.zero,facing:0,detail:detail)
                        case "walk":
                            mesh.householdWalker(w,index,f,at:.zero,facing:0,gait:f,pace:0.66,detail:detail)
                        default:
                            mesh.householdMember(w,index,f,at:.zero,facing:0,resting:state=="rest" ? 1:0,
                                                 detail:detail,activity:task)
                        }
                        vertices=mesh.v.count
                        let duration=DispatchTime.now().uptimeNanoseconds-start
                        if frame>=4 {times.append(Double(duration)*1e-6)}
                    }
                    times.sort()
                    print("domestic cost",subject,detail ? "near":"far",state,vertices,
                          "vertices, ms median/p95",times[15],times[29])
                }
            }
        }
    }

    static func domesticContinuity(_ flags:[String]) {
        let trace=flags.contains("--trace")
        for who in ["man","woman","baby","dog","cat"] {
            var data=DomesticStudy(who)
            let turn=DomesticPose.change(data.id,2)
            let index=data.index
            let detail = !flags.contains("--far")
            let vacant=Mesh(instanced:true,strands:detail)
            _=data.moment(turn-13)
            vacant.householdBedding(data.world,index,at:.zero,facing:0,detail:detail)
            let edge=vacant.v.count
            var prior=[Vertex]()
            var bodySteps=[Float](),bedSteps=[Float]()
            var low:Float=0,wide:Float=0,long:Float=0
            let span=DomesticPose.footprint(data.world,index)
            let support=DomesticPose.support(data.world,index)
            var minPlate=Float.infinity,maxPlate = -Float.infinity
            var peakStep:Float=0,previousHeight:Float?
            var section=[Int:V]()
            for frame in 0...509 {
                let u=Float(frame)/30
                let s=smooth(0.47,3.7,u),r=smooth(4.31,8.47,u)
                let f=data.moment(turn-13.5+Double(u))
                let w=data.world
                let mesh=Mesh(instanced:true,strands:detail)
                mesh.householdMember(w,index,f,at:.zero,facing:0,resting:r,detail:detail,settled:s)
                let limit=mesh.v.count-edge
                let measure=mesh.v.count==prior.count
                var body:Float=0,bed:Float=0,plate:Float=0,worst=0
                for k in mesh.v.indices {
                    let q=mesh.v[k].p.xyz
                    if k<limit {
                        low=min(low,q.y-support);wide=max(wide,abs(q.x)-span.x/2);long=max(long,abs(q.z)-span.y/2)
                    } else if abs(q.x)<0.029 && abs(q.z+0.186)<0.026 {
                        plate=max(plate,q.y)
                    }
                    if !measure {continue}
                    let step=distance(q,prior[k].p.xyz)
                    if k<limit {
                        if step>body {body=step;worst=k}
                    } else {bed=max(bed,step)}
                }
                if measure {
                    if trace && (body>0.039 || bed>0.075) {
                        print("motion",who,frame,"body",body,"bed",bed,
                              "peak",mesh.v[worst].n.w,prior[worst].p.xyz,mesh.v[worst].p.xyz)
                    }
                    bodySteps.append(body);bedSteps.append(bed)
                }
                if u>8.6 && u<11.8 {
                    minPlate=min(plate,minPlate);maxPlate=max(plate,maxPlate)
                    if let previousHeight {peakStep=max(peakStep,abs(plate-previousHeight))}
                    previousHeight=plate
                    if flags.contains("--traceColumns") {
                        for i in limit..<mesh.v.count {
                            let q=mesh.v[i].p.xyz
                            if abs(q.x)<0.002 && abs(q.z+0.24)<0.182 && q.y>0.22 {
                                let prev=section[i] ?? V(q.z,q.y,q.y)
                                section[i]=V(q.z,min(q.y,prev.y),max(q.y,prev.z))
                            }
                        }
                    }
                }
                prior=mesh.v
            }
            func mm(_ a:[Float])->String {
                let sorted=a.sorted()
                return [50,95,99,100].map{String(format:"%.2f",1000*sorted[(sorted.count-1)*$0/100])}.joined(separator:"/")
            }
            Study.require(bodySteps.count>480)
            Study.require(low > -0.012 && wide<0.001 && long<0.001,"pose outside bedding \(who)")
            Study.require(bodySteps.max()!<0.10 && bedSteps.max()!<0.105,"pose jump \(who)")
            if who=="man" || who=="woman" {
                let travel=maxPlate-minPlate
                if flags.contains("--traceColumns") {
                    print("section",who,minPlate,maxPlate)
                    for i in section.keys.sorted() {
                        let row=section[i]!
                        print("row",row.x,row.y,row.z,(row.z-row.y)*1000)
                    }
                }
                Study.require(travel>0.0005 && travel<0.010 && peakStep<0.001,
                              "breathing displacement \(travel) or step \(peakStep) outside range")
            }
            print("domestic motion",who,"30 fps",bodySteps.count,"mm p50/95/99/max","body",mm(bodySteps),
                  "bed",mm(bedSteps),"support",low*1000,"width/length",wide*1000,long*1000,
                  "surface variation",1000*(maxPlate-minPlate),"step",1000*peakStep)
        }
    }

    private static func deskDevices(_ detail:Bool) {
        let anchor=V(15.3,1.8,-3.2),yaw:Float = -0.831
        let across=cross(up,dir(yaw))
        for kind in [DomesticActivity.notebook,.smartphone] {
            for on in [false,true] {
                for angle:Float in [0,0.283,0.627,1] {
                    let m=Mesh(instanced:true,strands:detail)
                    m.pose(V(1.3,0.4,-0.25),0.971)
                    let old=(m.base,m.right,m.forward)
                    m.householdTerminal(kind,at:anchor,facing:yaw,open:angle,powered:on,
                                        id:1,seconds:0.652,detail:detail)
                    validate(m)
                    Study.require(!m.v.isEmpty && m.base==old.0 && m.right==old.1 && m.forward==old.2)
                    let span:Float=kind == .smartphone ? 0.0365:0.1515
                    var light:Float=0,low=Float.infinity
                    for v in m.v {
                        let p=v.p.xyz-anchor
                        Study.require(abs(dot(p,across))<span)
                        low=min(low,p.y)
                        if v.n.w==330 {light=max(light,length_squared(v.c.xyz))}
                    }
                    Study.require(abs(low)<0.00032)
                    if !on {Study.require(light==0)}
                    if on && angle==1 {Study.require(light>1)}
                }
            }
        }
        print("desktop poses",16)
    }

    // A back vertex and a front vertex can both clear the shell while
    // the edge between them cuts straight through a sheet of paper.
    private static func palmEdges(_ mesh:Mesh,_ starts:[Int],_ count:Int)->[SIMD2<Int32>] {
        var edges=Set<SIMD2<Int32>>()
        for (hand,start) in starts.enumerated() {
            let span=start..<(start+count),offset=hand*count-start
            for i in stride(from:0,to:mesh.i.count,by:3) {
                let a=Int(mesh.i[i])
                if !span.contains(a) {continue}
                let b=Int(mesh.i[i+1]),c=Int(mesh.i[i+2])
                if !span.contains(b) || !span.contains(c) {continue}
                func add(_ a:Int,_ b:Int) {
                    if a==b {return}
                    edges.insert(SIMD2(Int32(min(a,b)+offset),Int32(max(a,b)+offset)))
                }
                add(a,b);add(b,c);add(c,a)
            }
        }
        Study.require(starts.count==2 && edges.count>count*4)
        return Array(edges)
    }

    private static func palmCuts(_ panel:IndoorDevice.Panel,_ size:Float,_ hands:[V],
                                 _ edges:[SIMD2<Int32>])->(Int,Float) {
        let points=hands.map{panel.local($0/size)}
        let cap=panel.t*0.5-0.00002
        var hit=0,through:Float=0
        for id in edges {
            let a=points[Int(id.x)],b=points[Int(id.y)]
            if max(a.z,b.z) <= -cap || min(a.z,b.z)>=cap {continue}
            let delta=b-a
            if abs(delta.z)<0.000001 {continue}
            var depth:Float=0
            func check(_ z:Float) {
                let t=(z-a.z)/delta.z
                if t>0 && t<1 {
                    let p=a+delta*t
                    let inset=min(panel.w*0.5-abs(p.x),panel.h*0.5-abs(p.y))
                    depth=max(depth,inset*size)
                }
            }
            check(-cap);check(0);check(cap)
            if depth>0.00002 {
                hit+=1
                through=max(through,depth)
            }
        }
        return (hit,through)
    }

    static func domesticDevices(_ flags:[String]) {
        let full=flags.contains("--full"),trace=flags.contains("--trace")
        let subjects=full ? ["man","woman","elder","teen","eleven","junior","five","baby","dog","cat"]:
                            ["man","woman"]
        let detail = !flags.contains("--far")
        let n=45
        deskDevices(detail)
        var frames=0,vertices=0
        for who in subjects {
            for activity in [DomesticActivity.smartphone,.notebook,.book,.letter] {
                let electronic=activity == .smartphone || activity == .notebook
                var data=DomesticStudy(who,electronic)
                let t=DomesticPose.change(data.id,2)-9
                _=data.moment(t)
                let idle=Mesh(instanced:true,strands:detail)
                let index=data.index
                idle.householdBedding(data.world,index,at:.zero,facing:0,detail:detail)
                var last=[V]()
                var widest:Float=0,end:Float=0,low:Float=0,jump:Float=0,ankle:Float=0
                var depth:Float=0,step:Float=0,hand:Float=0,second:Float=0
                var angle:Float=0,rounds=0,touches=0,nearest:Float=0
                var upper:Float=0,mean:Float=0,holds=0,probeCount=0,steady=0
                var edges=[SIMD2<Int32>](),rays=0,cuts=0,belowEdge:Float=0
                var shortest=Float.infinity,furthest:Float=0,drape:Float=0,clear:Float=0
                let close=n+(full ? 190:12)
                let lastFrame=close+(full ? n:0)
                let years=electronic ? 12:6
                Study.require(IndoorDevice.minimumAge(activity)==years)
                for (settled,resting) in [(Float(0),Float(0)),(0.715,0),(1,0.19),(1,1)] {
                    let test=DomesticPose(data.world,index,1,settled,resting,activity:activity)
                    Study.require(test.device==nil,"prop carried while walking or sleeping")
                }
                for k in 0...lastFrame {
                    let u=sat(Float(k>close ? lastFrame-k:k)/Float(n))
                    let intensity=smooth(0,1,u)
                    let jumpTo = !full && k>n
                    let seconds=t+Double(k-n+(jumpTo ? 91:0))/30
                    let f=data.moment(seconds)
                    let w=data.world
                    let d=DomesticPose(w,index,f,1,0,activity:activity,intensity:intensity)
                    let m=Mesh(instanced:true,strands:detail)
                    m.householdMember(w,index,f,at:.zero,facing:0,resting:0,detail:detail,
                                      activity:activity,intensity:intensity)
                    validate(m)
                    let active=d.species==0 && d.age>=years && u>0
                    frames+=1;vertices+=m.v.count
                    if !active {
                        Study.require(d.device==nil)
                        let check=Mesh(instanced:true,strands:detail)
                        check.householdMember(w,index,f,at:.zero,facing:0,resting:0,detail:detail)
                        Study.require(check.v.count==m.v.count && check.i==m.i)
                        for (a,b) in zip(check.v,m.v) {Study.require(a.p==b.p && a.n==b.n && a.c==b.c)}
                        if k>0 {break}
                        continue
                    }
                    let device=Study.value(d.device)
                    let object=Mesh()
                    device.draw(object,d,detail)
                    let count=m.v.count-idle.v.count
                    let figure=count-object.v.count
                    let display=object.v.contains{$0.n.w==330}
                    Study.require(display==electronic && figure>0)
                    var palms=[V](),front=Float.infinity,back=Float.infinity,corners=Float.infinity
                    var hit=0,thru:Float=0,hole:Float=0,lift=Float.infinity
                    var kind:Float=0,diff:Float=0,eyes=0,eye:Float=0,excess:Float=0
                    var left=Float.infinity,right=Float.infinity,contact:Float=0
                    let touching=activity == .smartphone && device.motion.touch>0.986
                    let typing=activity == .notebook && device.motion.press>0.925
                    let pressing=typing ? device.motion.stroke:-device.side
                    let handSize=detail ? 1669:190
                    var starts=[Int]()
                    let target=device.touchPoint(pressing)
                    let use=k>=n && k<=close
                    for i in 0..<count {
                        let v=m.v[i]
                        let q=v.p.xyz-up*d.pad
                        excess=max(excess,abs(q.x)-0.5*d.span.x)
                        end=max(end,abs(q.z)-0.5*d.span.y)
                        low=min(low,q.y)
                        guard i<figure else {continue}
                        let handSkin=detail ? abs(v.n.w-118)<0.12:v.n.w==20 && palms.count<380
                        let fabric=v.n.w>=33 && v.n.w<33.5
                        if handSkin {
                            // Index on the hand making the gesture. A thumb
                            // behind the phone cannot satisfy the contact.
                            let id=palms.count
                            let finger=id%handSize
                            if finger==0 {starts.append(i)}
                            Study.require(Study.value(starts.last)+finger==i)
                            let pointing=detail ? finger<192:(40..<70).contains(finger)
                            let sign:Float=id<handSize ? -1:1
                            if use && (touching || typing) && pointing && sign==pressing {
                                lift=min(lift,distance(q,target*d.size))
                            }
                            palms.append(q)
                        }
                        if v.n.w==30 && use {
                            // The axis carries the head rotation. The actual
                            // fixation is in the two pigment coordinates at
                            // the pole, including opposite convergence.
                            if eyes%(detail ? Eyelid.vertices:112)==0 {
                                let forward=normalize(v.c.xyz)
                                let axis=normalize(cross(d.frame*up,forward))
                                let vertical=cross(forward,axis)
                                let x=v.p.w-16*(v.p.w/16).rounded()
                                let y=v.c.w-16*(v.c.w/16).rounded()
                                let uv=P(x,y)*(-0.00555/0.014)
                                let along=sqrt(max(0,1-length_squared(uv)))
                                let gaze=forward*along+axis*uv.x+vertical*uv.y
                                let globe=q-forward*(0.014*d.size)
                                let to=device.lookAt*d.size-globe
                                let deviation=acos(min(1,max(-1,dot(gaze,normalize(to)))))*180/Float.pi
                                eye=max(eye,deviation)
                                mean+=deviation;probeCount+=1
                                shortest=min(shortest,length(to));furthest=max(furthest,length(to))
                            }
                            eyes+=1
                        }
                        guard handSkin || fabric else {continue}
                        let point=q/d.size
                        func test(_ p:IndoorDevice.Panel,_ slab:Bool) {
                            let a=p.local(point)
                            let x=abs(a.x)-0.5*p.w,y=abs(a.y)-0.5*p.h
                            let cap=(abs(a.z)-p.t*0.5)*d.size
                            if handSkin {
                                let along=length(P(max(0,x),max(0,y)))*d.size
                                let dist=length(P(along,max(0,cap)))
                                corners=min(corners,dist)
                                if along<0.002 {
                                    if a.z>=0 {front=min(front,abs(cap))} else {back=min(back,abs(cap))}
                                }
                            }
                            if x < -0.003 && y < -0.003 {
                                if cap<0 {
                                    hit+=1
                                    if -cap>thru {thru = -cap;kind=v.n.w}
                                    if use && handSkin {contact=max(contact,-cap)}
                                }
                                if use && slab && v.n.w==33 {
                                    let height=(a.z+p.t*0.5)*d.size
                                    hole=max(hole,height)
                                    if point.x<0 {left=min(left,-height)} else {right=min(right,-height)}
                                }
                            }
                        }
                        if let left=device.leftLeaf,let right=device.rightLeaf {
                            test(left,false);test(right,false)
                        } else {
                            if let base=device.base {test(base,true)}
                            test(device.canvas,false)
                        }
                    }
                    if palms.count==last.count && (!jumpTo || k>n+1) {
                        for (a,b) in zip(palms,last) {diff=max(diff,distance(a,b))}
                    }
                    last=palms;jump=max(jump,diff)
                    widest=max(widest,excess);depth=max(depth,thru);ankle=max(ankle,hole)
                    if use {
                        steady+=1
                        Study.require(palms.count==(detail ? 3338:380))
                        if edges.isEmpty {edges=palmEdges(m,starts,handSize)}
                        func inspect(_ p:IndoorDevice.Panel) {
                            let (hit,inset)=palmCuts(p,d.size,palms,edges)
                            rays+=edges.count;cuts+=hit;belowEdge=max(belowEdge,inset)
                        }
                        if let first=device.leftLeaf,let other=device.rightLeaf {
                            inspect(first);inspect(other)
                        } else {
                            if let deck=device.base {inspect(deck)}
                            inspect(device.canvas)
                        }
                        hand=max(hand,front);second=max(second,back)
                        if lift.isFinite {touches+=1;nearest=max(nearest,lift)}
                        if k>n {step=max(step,diff)}
                        angle=max(angle,eye)
                        upper=max(upper,thru)
                        if hit>0 {holds+=1}
                        if activity == .notebook {clear=max(clear,left,right)}
                        drape=max(drape,contact)
                        Study.require(eyes==2*(detail ? Eyelid.vertices:112))
                    }
                    if trace {
                        print("item",who,activity,k,"u",u,"edge",1000*corners,"front",1000*front,
                              "back",1000*back,"through",hit,"mm",1000*thru,"mat",kind,
                              "knee",1000*left,1000*right,"step",1000*diff,"aim",eye,
                              "target",1000*lift,"excess",1000*excess)
                    }
                    rounds+=1
                }
                if rounds>0 {
                    print("device",who,activity,rounds,"excess mm",1000*widest,1000*end,1000*low,
                          "peak",1000*jump,"active",1000*step,"grip",1000*hand,1000*second,
                          "depth",1000*depth,"still",holds,steady,1000*upper,"finger",1000*drape,
                          "knee",1000*ankle,1000*clear,"aim",angle,mean/Float(probeCount),
                          "range",shortest,furthest,"touch",touches,1000*nearest,
                          "edges",rays,cuts,belowEdge*1000)
                    let label="\(who) \(activity)"
                    Study.require(widest<0.0002 && end<0.0002 && low > -0.006,"\(label) bedding bounds")
                    Study.require(jump<0.159 && step<0.051,"\(label) discontinuity at 30 fps")
                    Study.require(rays>0 && cuts==0 && drape==0,"\(label) finger through surface")
                    Study.require(upper<0.00025,"\(label) garment through surface")
                    Study.require(angle<8 && shortest>0.21 && furthest<0.52,"\(label) fixation")
                    if activity == .notebook {
                        Study.require(ankle<0.0001 && clear<(detail ? 0.0003:0.0025),"\(label) knee support")
                    } else {
                        Study.require(hand<0.0008 && second<0.0022,"\(label) floating grip")
                    }
                    if full && electronic {
                        Study.require(touches>0 && nearest<(detail ? 0.001:0.003),"\(label) contact")
                    }
                }
            }
        }
        print("devices checked",frames,"vertices",vertices)
    }


    static func domesticStudy(_ flags:[String]) throws {
        let quick=flags.contains("--quick"),hd=flags.contains("--hd")
        let movie=flags.contains("--movie")
        let width=quick ? 1152:hd ? 1920:3840,height=width*9/16
        let device=Study.value(MTLCreateSystemDefaultDevice())
        let renderer=try Renderer(device)
        let d=MTLTextureDescriptor.texture2DDescriptor(pixelFormat:.bgra8Unorm,width:width,height:height,mipmapped:false)
        d.usage=[.renderTarget,.shaderRead];d.storageMode = .shared
        let out=Study.value(device.makeTexture(descriptor:d))
        let context=CIContext(mtlDevice:device)
        let color=Study.value(CGColorSpace(name:CGColorSpace.sRGB))
        let tasks=flags.filter{!$0.hasPrefix("--")}
        let names=tasks.isEmpty ? ["man_seat","woman_rest","dog_rest","cat_rest"]:tasks
        print("domestic study",device.name,width,height,"subjects",names)
        for name in names {
            let words=name.split(separator:"_").map(String.init)
            Study.require(words.count>=2 && !name.contains("/") && !name.contains("."))
            let subject=words[0],action=words[1]
            let objects:[String:DomesticActivity]=["book":.book,"letter":.letter,
                                                   "smartphone":.smartphone,"notebook":.notebook]
            let activity=objects[action] ?? .idle
            var data=DomesticStudy(subject,!words.contains("old"))
            let turn=DomesticPose.change(data.id,2)
            let detail = !words.contains("far")
            let frames=movie ? (action=="settle" ? 330:195):1
            let job=Process()
            var raw:FileHandle?
            var buffer=Data(count:movie ? width*height*4:0)
            let output=URL(fileURLWithPath:name+(movie ? ".mp4":".png"))
            Study.require(!FileManager.default.fileExists(atPath:output.path),"use a new directory")
            if movie {
                let pipe=Pipe()
                job.executableURL=URL(fileURLWithPath:"/opt/homebrew/bin/ffmpeg")
                job.arguments=["-v","error","-n","-f","rawvideo","-pixel_format","bgra",
                               "-video_size","\(width)x\(height)","-framerate","30","-i","-",
                               "-an","-vf","scale=out_color_matrix=bt709,format=nv12",
                               "-c:v","h264_videotoolbox","-b:v",width>2000 ? "91M":"35M",
                               "-color_primaries","bt709","-color_trc","bt709","-colorspace","bt709",
                               "-bsf:v","h264_metadata=colour_primaries=1:transfer_characteristics=1:matrix_coefficients=1",
                               "-movflags","+faststart+write_colr",output.path]
                job.standardInput=pipe
                try job.run()
                raw=pipe.fileHandleForWriting
            }
            for frame in 0..<frames {
                try autoreleasepool {
                    let u=Float(frame)/30
                    let t=turn+Double(u)
                    var seconds=t-9
                    var s:Float=1,r:Float=1,intensity:Float=1
                    if let value=words.first(where:{$0.hasPrefix("p") && Int($0.dropFirst()) != nil}),
                       let percent=Int(value.dropFirst()) {
                        intensity=smooth(0,100,Float(percent))
                    }
                    if let value=words.first(where:{$0.hasPrefix("f") && Int($0.dropFirst()) != nil}),
                       let frames=Int(value.dropFirst()) {
                        seconds+=Double(frames)/30
                    }
                    switch action {
                    case "stand":s=0;r=0
                    case "squat":s=0.535;r=0
                    case "seat":r=0
                    case "book","letter","notebook","smartphone":
                        r=0
                        if movie && !words.contains("steady") {
                            intensity=smooth(0.136,1.636,u)*smooth(6.35,4.85,u)
                        }
                    case "reach":r=0.32
                    case "pull":r=0.425
                    case "lower":r=0.55
                    case "recline":r=0.739
                    case "roll":seconds=t-(movie ? 3.25:0)
                    case "side":seconds=t+4
                    case "settle":
                        seconds=turn+Double(u)-18
                        s=smooth(0.47,3.7,u)
                        r=smooth(4.31,8.47,u)
                    case "vacant","rest","step","plain":break
                    default:Study.fail("unknown domestic pose \(name)")
                    }
                    let f=data.moment(seconds),w=data.world,index=data.index
                    let pose=DomesticPose(w,index,f,s,r,activity:activity,intensity:intensity)
                    let m=Mesh(instanced:true,strands:renderer.groom != nil)
                    m.fineRoots=renderer.groom?.brows != nil && renderer.groom?.portrait != nil
                    data.floor(m)
                    let o=data.anchor
                    if subject=="desk" {
                        let location=o+up*0.276
                        m.box(location-up*0.017,V(0.937,0.034,0.576),rgb(0x806953),2)
                        m.householdTerminal(activity,at:location,facing:0,open:IndoorDevice.progress(intensity),
                                            powered:words.contains("on"),id:pose.id,seconds:seconds,detail:detail)
                    } else if action=="vacant" {
                        m.householdBedding(w,index,at:o,facing:0,detail:detail)
                    } else if action=="step" {
                        m.householdWalker(w,index,f,at:o,facing:0,gait:u*5.2,pace:0.66,detail:detail)
                    } else if action=="plain" {
                        m.uncovered(w,index,pose,o+up*pose.pad,0,detail)
                    } else {
                        m.householdMember(w,index,f,at:o,facing:0,resting:r,detail:detail,settled:s,
                                          activity:activity,intensity:intensity)
                    }
                    let human=pose.species==0,size=pose.size
                    var center=V(0,0.166,0),yaw:Float=1.361,pitch:Float=0.584
                    let turnDirection=DomesticPose.turning(pose.id,turn+4)
                    let turning=action=="side" || action=="roll"
                    let length=pose.span.y/size
                    var distance:Float=max(1.91,0.90*length)
                    if turning && turnDirection<0 {yaw = -yaw}
                    if !human {
                        center=V(0,action=="settle" ? 0.282:0.166,0.036)
                        yaw=(pose.species==2 ? 1.236:0.998)*pose.handed
                        pitch=0.483;distance=max(1.648,1.11*length)
                    } else if action=="settle" {
                        center=V(0,0.683,0);distance=2.96;pitch=0.637
                    } else if r<0.93 {
                        center=V(0,0.23+pose.seat.y*0.67,0.088)
                        yaw=0.906;pitch=0.579;distance=s<0.84 ? 2.98:max(2.47,1.16*length)
                    }
                    if activity != .idle {
                        center=V(0,0.493,0.073)
                        yaw=1.116*pose.handed;pitch=0.508;distance=1.504
                        if words.contains("over") {
                            center=V(0,0.578,0.211)
                            yaw=2.44*pose.handed;pitch=0.536;distance=0.947
                        }
                        if words.contains("screen"),let dev=pose.device {
                            center=dev.canvas.p
                            yaw=(activity == .notebook ? 2.687:2.635)*pose.handed
                            pitch=activity == .notebook ? 0.477:0.723
                            switch activity {
                            case .smartphone:distance=0.238*sqrt(dev.unit)
                            case .notebook:distance=0.407*dev.unit
                            case .book:distance=0.371*min(1.31,dev.unit)
                            default:distance=0.348*min(1.31,dev.unit)
                            }
                        }
                    }
                    if subject=="desk" {
                        let laptop=activity == .notebook
                        center=V(0,0.276-pose.pad+(laptop ? 0.064:0.006),laptop ? 0.043:0)/size
                        yaw=2.637;pitch=laptop ? 0.631:0.951;distance=(laptop ? 0.593:0.284)/size
                    }
                    if words.contains("high") {yaw=1.57;pitch=1.46;distance=max(1.78,0.895*length)}
                    if words.contains("profile") {yaw=1.57;pitch=0.106}
                    if words.contains("front") {yaw=0.25}
                    if words.contains("face") {
                        if human {
                            center=pose.seat+pose.frame*V(0,0.693,0.036)
                            pitch=0.219+0.742*r
                            yaw=0.39+pose.roll*0.744*r;distance=0.454
                            if turning {
                                center=V(0,0.238,-0.681)
                                yaw=turnDirection*0.916
                                pitch=0.771
                            }
                        } else {
                            center=V(0.039*pose.handed,0.17,0.323)
                            yaw=pose.handed*0.84;pitch=0.156;distance=0.665
                        }
                    }
                    if words.contains("hand") {
                        center=V(0.129*pose.handed,0.551,0.108)
                        yaw=pose.handed*1.23;pitch=0.324;distance=0.746
                    }
                    if words.contains("grab") {
                        center=V(-0.171*pose.handed,0.395,pose.hem/size)
                        yaw = -pose.handed*1.72;pitch=0.449;distance=0.486
                    }
                    if words.contains("feet") {
                        center=V(0,0.129,0.026)
                        yaw=1.146;pitch=0.263;distance=0.656
                    }
                    if words.contains("back") {yaw += .pi}
                    renderer.camera=Camera(center:o+up*pose.pad+center*size,yaw:yaw,pitch:pitch,radius:distance*size)
                    renderer.isolate=m
                    var scene=w
                    scene.tick=words.contains("night") ? (activity == .idle ? 978:1244):389
                    let command=renderer.draw(scene,out)
                    command.commit();command.waitUntilCompleted()
                    Study.require(command.status == .completed)
                    if let raw {
                        buffer.withUnsafeMutableBytes { bytes in
                            out.getBytes(bytes.baseAddress!,bytesPerRow:width*4,from:MTLRegionMake2D(0,0,width,height),mipmapLevel:0)
                        }
                        try raw.write(contentsOf:buffer)
                    } else {
                        let image=Study.value(CIImage(mtlTexture:out,options:[.colorSpace:color])).oriented(.downMirrored)
                        try context.writePNGRepresentation(of:image,to:output,format:.RGBA8,colorSpace:color)
                        if !quick {
                            let jpeg=URL(fileURLWithPath:name+".jpg")
                            Study.require(!FileManager.default.fileExists(atPath:jpeg.path))
                            try context.writeJPEGRepresentation(of:image,to:jpeg,colorSpace:color,
                                options:[CIImageRepresentationOption(rawValue:kCGImageDestinationLossyCompressionQuality as String):0.972])
                        }
                    }
                    if frame%60==0 {
                        print("domestic plate",name,frame,"id",pose.id,"tick",w.tick,"fraction",f,
                              "geometry",m.v.count,m.i.count/3,"groom",m.fineRoots)
                        fflush(stdout)
                    }
                }
            }
            try raw?.close()
            if movie {job.waitUntilExit();Study.require(job.terminationStatus==0)}
        }
    }
}
#endif
