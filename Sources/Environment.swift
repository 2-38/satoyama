import Foundation
import simd

struct Climate:Codable {
    var tmax,tmin,ppt:[Float]
    static let normals:[String:Climate] = assetJSON("climate")
}
func assetJSON<T:Decodable>(_ name:String)->T {
    let url=Bundle.main.url(forResource:name,withExtension:"json",subdirectory:"Assets") ?? URL(fileURLWithPath:"Assets/\(name).json")
    return try! JSONDecoder().decode(T.self,from:Data(contentsOf:url))
}
struct Region:Codable {
    var lat,lon,width:Double
    var heights:[Int]
    var name:String?
    var climate:Climate?
    var source:String?
    var waterFraction:Float {Float(heights.filter{$0<0}.count)/Float(heights.count)}
    static func japan(_ north:Bool)->Region {
        let key=north ? "hakodate":"hiroshima"
        var region:Region=assetJSON(key)
        region.climate=Climate.normals[key]
        region.name=north ? "函館湾":"広島湾"
        region.source="GLO-30 / WorldCover 2021 v200 / TerraClimate v1.1 1991–2020"
        return region
    }
}
struct Setting:Codable {
    var version=1
    var seed:UInt64=81
    var coastline=false, volcano=false
    var latitude:Double=34.26
    var climate:Climate?
    var altitude:Float=0
    var terrain=0
}
struct Reservoir:Codable {
    var soil:Double=3, fast:Double=0, slow:Double=1, discharged:Double=0, evaporated:Double=0, flux:Double=0
    var wetTop:Float=0, wetMid:Float=0, wetDeep:Float=0, drops:Float=0
    var total:Double { soil+fast+slow+discharged+evaporated }
    mutating func step(_ rain:Double) {
        soil+=rain
        let loss=min(soil,0.009)
        soil-=loss;evaporated+=loss
        let crack=max(0,soil-4)*0.27
        let seep=min(soil-crack,soil*0.006)
        soil-=crack+seep
        fast+=crack;slow+=seep
        flux=fast*0.22+slow*0.012
        fast*=0.78;slow*=0.988
        discharged+=flux
        wetTop+=(sat(Float(soil/4.4))-wetTop)*0.52
        wetMid+=(wetTop-wetMid)*0.18
        wetDeep+=(wetMid-wetDeep)*0.076
        if flux>0.02 {drops+=min(2.6,0.43+Float(flux)*9)}
    }
}
struct Ferry:Codable {
    var phase=0, completed=0, cancelled=0, passengers=0, visitors=0
    var cargo:Float=0, partner:Float=150
    var people=15, product:Float=36
    var fraction:Float {
        if phase<55 {return 0}
        if phase<330 {return smooth(55,330,Float(phase))}
        if phase<400 {return 1}
        return 1-smooth(400,675,Float(phase))
    }
    mutating func sail(_ storm:Bool,_ food:inout Float,_ residents:Int) {
        if phase==0 && storm {cancelled+=1;return}
        phase+=1
        if phase==35 {
            cargo=min(4,food);food-=cargo
            passengers=min(2,max(0,residents-2))
        }
        if phase==340 {partner+=cargo;cargo=0;visitors=passengers;passengers=0}
        if phase==380 {passengers=visitors;visitors=0;cargo=min(7,partner);partner-=cargo}
        if phase==687 {food+=cargo;cargo=0;passengers=0;completed+=1}
        if phase>=750 {phase=0}
    }
}
struct Hazard:Codable {
    var tick:Int, kind:Int, p:P
    var intensity,depth,wind:Float
    var displacement=false
    func shake(_ q:P)->Float {
        let sediment:Float=bank(q)<4 || q.y < -24 ? 1.4:0.88
        return intensity*sediment/(1+sqrt(distance_squared(p,q)+depth*depth)*0.071)
    }
    func inundation(_ q:P,_ elevation:Float)->Float {
        let d=max(0,q.y+35)
        let channel=bank(q)<2.9 ? 0.028:0.08
        return max(0,intensity*(1+0.2*sin(q.x*0.28))-d*Float(channel)-elevation)
    }
    func ash(_ q:P)->Float {
        let d=q-p
        return max(0,wind*d.x)*exp(-abs(d.y-0.24*d.x)*0.15)*0.026
    }
}
extension World {
    var month:Int { ((day-1)/2+4)%12 }
    var daylight:Float {
        let latitude=Float(setting.latitude)*Float.pi/180
        let dec=0.409*cos(Float(month-5)*tau/12)
        return acos(max(-1,min(1,-tan(latitude)*tan(dec))))*24/Float.pi
    }
    var temperature:Float {
        if let c=setting.climate {return (c.tmax[month]+c.tmin[month])*0.5-setting.altitude*0.005}
        return 14+12*cos(Float(month-6)*tau/12)
    }
    var precipitation:Float { setting.climate?.ppt[month] ?? 110 }
    var tide:Float {0.139*sin(seconds*tau/124.2)+0.041*cos(seconds*tau/120)}
    var activeHazard:Bool { hazards.contains{ tick-$0.tick<275 } }
    mutating func environment(){
        if tick%10==0 {
            reservoir.step(rain ? 0.29:0)
            water=min(220,water+Float(reservoir.flux)*0.16)
            if setting.coastline { ferry.partner=min(180,ferry.partner+0.07) }
        }
        if setting.coastline { ferry.sail(rain || activeHazard,&food,population) }
        if tick%3000==0 {
            let chance=earthRNG.r()
            if setting.volcano && chance<0.25 {
                hazards.append(Hazard(tick:tick,kind:8,p:Cone.vent,intensity:1.4,depth:0,wind:earthRNG.r()<0.5 ? 1:-1))
            } else if chance<(setting.coastline ? 0.59:0.35) {
                let sea=setting.coastline && earthRNG.r()<0.65
                let q=P(earthRNG.r(-24,24),sea ? -41:earthRNG.r(-27,26))
                let displacement=sea && earthRNG.r()<0.57
                hazards.append(Hazard(tick:tick,kind:6,p:q,intensity:earthRNG.r(1.15,2.5),depth:earthRNG.r(3,25),wind:0,displacement:displacement))
            }
        }
        let beginnings=hazards.filter{$0.displacement && tick-$0.tick==78}
        for event in beginnings { hazards.append(Hazard(tick:tick,kind:7,p:event.p,intensity:event.intensity,depth:0,wind:0)) }
        for h in hazards where h.tick==tick || (h.kind==8 && tick-h.tick==150) || (h.kind==7 && [50,132,211].contains(tick-h.tick)) {
            var count=0
            for j in lots.indices where lots[j].use != .vacant {
                let q=lotCenter(j)
                let severity:Float
                switch h.kind {
                case 6:severity=h.shake(q)
                case 7:severity=h.inundation(q,ground(q))*Float(tick-h.tick>0 ? 0.85:0)
                default:severity=tick==h.tick ? h.ash(q)*0.72:(Cone.hits(q) ? 2:0)
                }
                let limit:Float=lots[j].use == .tower ? 1.24:lots[j].use == .farm ? 0.72:0.96
                if severity>limit*earthRNG.r(0.83,1.22) {
                    lots[j]=Lot(plan:lots[j].use,damage:320+Int(earthRNG.r(0,110)))
                    count+=1
                }
            }
            if count>0 {
                food=max(0,food-Float(count)*5);water=max(0,water-Float(count)*4)
                habitat=max(0.06,habitat-Float(count)*0.035)
            }
            for j in people.indices where distance(people[j].p,h.p)<(h.kind==8 ? 91:49) {
                people[j].flee=tick+85;people[j].next=tick
            }
        }
        hazards.removeAll{tick-$0.tick>1250}
    }
}
