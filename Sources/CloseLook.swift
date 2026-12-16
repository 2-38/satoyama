import Foundation
import simd

// A moving subject can live under either menu. Its framing, close-focus
// limit and presence test use the same species as its rendering path.
// Position and manual orbit are never written into the simulation.
protocol FieldSubject {
    var scenery:Bool {get}
    func visible(_ w:World)->Bool
    func views(_ w:World,_ f:Float)->[Camera]
    func minimumFocus(_ site:Int)->Float
}
extension FieldSubject {
    var scenery:Bool {false}
    func minimumFocus(_ site:Int)->Float {0.048}
}
struct DeerWatch:FieldSubject {
    func visible(_ w:World)->Bool {Sika.present(w)}
    func views(_ w:World,_ f:Float)->[Camera] {Sika.pose(Sika.time(w,f))?.views ?? []}
    func minimumFocus(_ site:Int)->Float {site==0 ? 0.318:0.141}
}
extension FrogBank:FieldSubject {
    func views(_ w:World,_ f:Float)->[Camera] {views}
}
extension Dragon:FieldSubject {
    func minimumFocus(_ site:Int)->Float {
        self == .darner ? (site==1 ? 0.024:0.063):(site==1 ? 0.011:0.019)
    }
}
extension RiverTurtle:FieldSubject {
    func minimumFocus(_ site:Int)->Float {site==1 ? 0.056:0.159}
}
extension SunLizard:FieldSubject {
    func minimumFocus(_ site:Int)->Float {(site==1 ? 0.0135:0.051)*size}
}
extension CoilBank:FieldSubject {
    func minimumFocus(_ site:Int)->Float {site==1 ? 0.045:0.127}
}
extension Crab:FieldSubject {
    func minimumFocus(_ site:Int)->Float {(site==1 ? 0.029:0.046)*size}
}
extension Snail:FieldSubject {
    func minimumFocus(_ site:Int)->Float {marine ? 0.012:0.022}
}
extension Papilio:FieldSubject {
    func minimumFocus(_ site:Int)->Float {(site==1 ? 0.029:0.085)*scale}
}
extension BankFlower:FieldSubject {
    var scenery:Bool {true}
    func minimumFocus(_ site:Int)->Float {iris ? 0.026:0.097}
}

extension BankDaisy:FieldSubject {
    var scenery:Bool {true}
    func minimumFocus(_ site:Int)->Float {0.017}
}

extension Ringless:FieldSubject {
    var scenery:Bool {true}
    func minimumFocus(_ site:Int)->Float {site==1 ? 0.038:0.052}
}

extension BayRay:FieldSubject {
    func minimumFocus(_ site:Int)->Float {site==1 ? 0.026:0.249}
}

extension Isoya:FieldSubject {
    func minimumFocus(_ site:Int)->Float {site==1 ? 0.032:(self == .morid ? 0.145:0.093)}
}

// Read only the placements already used for the current frame. Choosing
// another subject must be reversible in both a live and a replayed garden.
enum CloseLook:Int,CaseIterable {
    case bloom=53,clover,pool,wood,tiles,window,maple
    case waterStone=130,aquatic,pergola,wisteria,balconyPlant,tidal,thatch,doe,pondFrog,wrinkledFrog
    case darner,damsel,reeves,slider,skink,grassLizard,stripedSnake
    case akate,waveHand,bubble,ezoSnail,winkle,maackii,xuthus
    case iris,tigerLily
    case bellis
    case ringless
    case naruto
    case murasoi,chigodara

    var field:(any FieldSubject)? {
        switch self {
        case .doe:return DeerWatch()
        case .pondFrog:return FrogBank.pond
        case .wrinkledFrog:return FrogBank.wrinkled
        case .darner:return Dragon.darner
        case .damsel:return Dragon.damsel
        case .reeves:return RiverTurtle.pond
        case .slider:return RiverTurtle.slider
        case .skink:return SunLizard.skink
        case .grassLizard:return SunLizard.grass
        case .stripedSnake:return CoilBank.stripe
        case .akate:return Crab.red
        case .waveHand:return Crab.fiddler
        case .bubble:return Crab.bubbler
        case .ezoSnail:return Snail.ezo
        case .winkle:return Snail.batillaria
        case .maackii:return Papilio.maackii
        case .xuthus:return Papilio.xuthus
        case .bellis:return BankDaisy()
        case .ringless:return Ringless()
        case .naruto:return BayRay()
        case .murasoi:return Isoya.rockfish
        case .chigodara:return Isoya.morid
        case .iris:return BankFlower.iris
        case .tigerLily:return BankFlower.tigerLily
        case .bloom,.clover,.pool,.wood,.tiles,.window,.maple,.waterStone,
             .aquatic,.pergola,.wisteria,.balconyPlant,.tidal,.thatch:return nil
        }
    }
    var visitor:Bool {field?.scenery == false}
    var follows:Bool {field != nil}
    var title:String {
        switch self {
        case .bellis:return "ヒナギク"
        case .ringless:return "ナラタケモドキ"
        case .naruto:return "ナルトビエイ"
        case .murasoi:return "オウゴンムラソイ"
        case .chigodara:return "チゴダラ"
        case .iris:return "シャガ"
        case .tigerLily:return "オニユリ"
        case .reeves:return "クサガメ"
        case .slider:return "アカミミガメ"
        case .skink:return "ニホントカゲ"
        case .grassLizard:return "ニホンカナヘビ"
        case .stripedSnake:return "シマヘビ"
        case .akate:return "アカテガニ"
        case .waveHand:return "ハクセンシオマネキ"
        case .bubble:return "コメツキガニ"
        case .ezoSnail:return "エゾマイマイ"
        case .winkle:return "ウミニナ"
        case .maackii:return "ミヤマカラスアゲハ"
        case .xuthus:return "ナミアゲハ"
        case .doe:return "ニホンジカ"
        case .darner:return "ギンヤンマ"
        case .damsel:return "クロイトトンボ"
        case .pondFrog:return "トノサマガエル"
        case .wrinkledFrog:return "ツチガエル"
        case .bloom:return "草花"
        case .clover:return "シロツメクサ"
        case .pool:return "水たまり"
        case .wood:return "薪の木口"
        case .tiles:return "軒の瓦"
        case .thatch:return "茅葺きの軒先"
        case .window:return "窓辺"
        case .maple:return "川辺のモミジ"
        case .waterStone:return "橋の手水鉢"
        case .aquatic:return "川底の水草"
        case .tidal:return "波打ち際の貝殻"
        case .pergola:return "屋上の藤棚"
        case .wisteria:return "藤の花"
        case .balconyPlant:return "ベランダの鉢植え"
        }
    }
    var shape:Piece? {
        switch self {
        case .bloom:return .bloom
        case .clover:return .clover
        case .pool,.waterStone,.aquatic,.tidal:return nil
        case .doe,.pondFrog,.wrinkledFrog,.darner,.damsel,.reeves,.slider,.skink,.grassLizard,
             .stripedSnake,.akate,.waveHand,.bubble,.ezoSnail,.winkle,.maackii,.xuthus,.iris,.tigerLily,
             .bellis,
             .ringless,
             .naruto,
             .murasoi,.chigodara:return nil
        case .wood:return .firewood
        case .tiles:return .eaveTile
        case .thatch:return .reedEaves
        case .window:return .pane
        case .maple:return .spray
        case .pergola:return .roofArbor
        case .wisteria:return .raceme
        case .balconyPlant:return .potted
        }
    }
    func camera(_ pose:Placement)->Camera? {
        let start=pose.anchor.xyz
        let z=normalize(pose.z.xyz)
        let toward=atan2(z.x,z.z)
        switch self {
        case .bloom:
            let r=length(pose.y.xyz)
            let n=normalize(pose.y.xyz)
            return Camera(center:start+pose.y.xyz*0.23,
                          yaw:atan2(n.x,n.z)+0.29,pitch:0.94,radius:4.45*r)
        case .clover:
            let h=Trefoil.head
            let head=start+pose.x.xyz*h.x+pose.y.xyz*h.y+pose.z.xyz*h.z
            return Camera(center:head,yaw:1.75,pitch:0.21,radius:0.088)
        case .wood:
            return Camera(center:start+pose.z.xyz*0.985,yaw:toward+0.312,pitch:0.19,radius:0.86)
        case .tiles:
            // Look at the actual boss, including parcels on the far bank.
            let centre=start+pose.x.xyz*0.223+pose.y.xyz*0.057-pose.z.xyz*0.022
            return Camera(center:centre,yaw:toward+Float.pi+0.365,pitch:0.062,radius:0.655)
        case .thatch:
            let edge=start-pose.y.xyz*0.035-pose.z.xyz*0.121
            return Camera(center:edge,yaw:toward+Float.pi+0.841,pitch:0.106,radius:1.183)
        case .window:
            // A side alley can be less than three metres across. Use
            // the street side, looking in above the balcony rail.
            guard abs(z.z)>0.98,z.z*start.z<0,pose.x.w==0 else {return nil}
            let side:Float=pose.y.w<0 ? -1:1
            return Camera(center:start-z*0.191-up*0.047,yaw:toward+side*0.206,pitch:0.073,radius:1.435)
        case .pool,.waterStone,.aquatic,.tidal:return nil
        case .doe,.pondFrog,.wrinkledFrog,.darner,.damsel,.reeves,.slider,.skink,.grassLizard,
             .stripedSnake,.akate,.waveHand,.bubble,.ezoSnail,.winkle,.maackii,.xuthus,.iris,.tigerLily,
             .bellis,
             .ringless,
             .naruto,
             .murasoi,.chigodara:return nil
        case .pergola:
            let side:Float=dot(cross(pose.y.xyz,z),pose.x.xyz)<0 ? -1:1
            return Camera(center:start+z*0.079+up*1.949,yaw:toward+side*0.324,pitch:0.14,radius:3.674)
        case .balconyPlant:
            return Camera(center:start+pose.y.xyz*0.711,yaw:pose.z.w,pitch:0.211,radius:1.722*length(pose.y.xyz))
        case .wisteria:
            guard pose.y.w==1 else {return nil}
            let out:Float=pose.z.w>0 ? 0:.pi
            return Camera(center:start-pose.y.xyz*0.2335,yaw:out+0.286,pitch: -0.036,radius:0.736)
        case .maple:
            guard start.y>2.7,pose.y.y>0.316,abs(start.x)<5 else {return nil}
            let yaw:Float=start.x<0 ? 1.32:-1.29
            let axis=dir(yaw)*cos(0.944)+up*sin(0.944)
            let basis=simd_float3x3(columns:(pose.x.xyz,pose.y.xyz,pose.z.xyz))
            let local=basis.transpose*axis
            guard let choice=Mesh.mapleEyes.max(by:{ a,b in
                func reach(_ m:(V,V,Float))->Float {
                    dot(m.0,local)+0.42*dot(m.1,local)+m.2
                }
                return reach(a)<reach(b)
            }) else {return nil}
            let head=start+basis*choice.0
            let ratio=choice.2*length(pose.z.xyz)
            return Camera(center:head,yaw:yaw,pitch:0.944,radius:min(0.213,max(0.145,ratio*2.26)))
        }
    }
}
extension Renderer {
    func closeLooks(_ w:World,_ entry:CloseLook) -> [Camera] {
        guard !w.setting.volcano else {return []}
        var results=[Camera]()
        if let subject=entry.field {return subject.visible(w) ? subject.views(w,fraction):[]}
        if entry == .tidal {
            guard w.setting.coastline && coast != nil else {return []}
            return Strand.look.indices.map{Strand.at(Strand.look[$0],$0)}
        }
        if entry == .aquatic {return RiverMeadow.pools.indices.map(RiverMeadow.view)}
        if entry == .waterStone {
            if w.hasBridge {
                for x:Float in [-1,1] {
                    for z:Float in [-1,1] {results.append(Shimizu.view(x,z))}
                }
            }
        } else if let shape=entry.shape {
            func gather(_ parts:Parts?) {
                guard let parts,let span=parts.spans.first(where:{$0.2==shape}) else {return}
                // Use a different parcel or patch on each turn. Two cameras
                // fixed to adjacent tiles would have almost identical views.
                let all=parts.items[span.0..<(span.0+span.1)]
                var candidates=[Camera]()
                var best:Float = -.infinity
                for item in all {
                    guard let c=entry.camera(item.transform) else {continue}
                    if entry == .clover {results.append(c);continue}
                    if entry == .window {
                        let a=item.transform
                        guard c.center.y>4 else {continue}
                        let wing=abs(a.y.w)
                        let closed=a.anchor.w>0.517 && a.anchor.w<=0.67 && wing>0
                        let weight:Float=(closed ? -12:0)+(wing==1 ? 4:wing==2 ? 2:0)
                        let score=weight+(a.z.w<0.778 ? 5:0)-0.285*abs(c.center.y-7.56)
                        if score<=best {continue}
                        best=score
                        candidates.removeAll(keepingCapacity:true)
                    }
                    candidates.append(c)
                }
                if entry == .maple {
                    // Select the tips that overhang the water. There is open
                    // space between these leaves and the camera in the stream.
                    for (p,_) in Mesh.riverMaples {
                        let axis=normalize(V(p.x<0 ? 1:-1,0.389,0.36))
                        let group=candidates.filter {($0.center.x<0)==(p.x<0) && abs($0.center.z-p.y)<3.7}
                        if let end=group.max(by:{dot($0.center,axis)<dot($1.center,axis)}) {results.append(end)}
                    }
                } else if entry == .tiles || entry == .thatch {
                    // Pick a central bundle, avoiding the verge boards and
                    // facing into the open street even if the roof is rotated.
                    let side=candidates.filter{cos($0.yaw)*$0.center.z<=0}
                    let row=side.isEmpty ? candidates:side
                    if !row.isEmpty {results.append(row[row.count/2])}
                } else if !candidates.isEmpty {results.append(candidates[candidates.count/2])}
            }
            if entry == .clover {gather(currentGarden)}
            else if entry == .maple {
                // The trees on the bank are the same before and after the
                // bridge is built, including in unsurveyed regions.
                gather(worldBatch.parts)
            }
            else {for i in w.lots.indices {gather(tiles[i]?.1.parts)}}
        } else {
            for point in standingWater(w) {
                results.append(Camera(center:point,yaw:1.29,pitch:0.249,radius:1.174))
            }
        }
        return results.sorted { x,y in
            let dx=length_squared(x.center),dy=length_squared(y.center)
            if dx != dy {return dx<dy}
            if x.center.x != y.center.x {return x.center.x<y.center.x}
            return x.center.z<y.center.z
        }
    }
}
