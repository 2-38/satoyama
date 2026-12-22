import Foundation
import simd

struct Climate:Codable {
    var tmax,tmin,ppt:[Float]
    static let normals:[String:Climate] = assetJSON("climate")
}
func assetJSON<T:Decodable>(_ name:String)->T {
    let url=satoyamaBundle.url(forResource:name,withExtension:"json",subdirectory:"Assets") ?? URL(fileURLWithPath:"Assets/\(name).json")
    return try! JSONDecoder().decode(T.self,from:Data(contentsOf:url))
}
struct Region:Codable {
    var lat,lon,width:Double
    var heights:[Int]
    var name:String?
    var climate:Climate?
    var source:String?
    var waterFraction:Float {Float(heights.filter{$0<0}.count)/Float(heights.count)}
    // Keep the climate, coastline and elevation identical on both platforms.
    func villageSetting(volcanic:Bool=false)->Setting {
        var setting=Setting()
        setting.coastline=waterFraction>0.025 && waterFraction<0.998
        setting.volcano=volcanic
        setting.terrain=name=="広島湾" ? 1:name=="函館湾" ? 2:0
        setting.latitude=lat;setting.climate=climate
        setting.altitude=Float(heights.reduce(0){$0+max($1,0)})/Float(heights.count)
        return setting
    }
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
    var origin:CivilOrigin?
    var version=1
    var seed:UInt64=81
    var coastline=false, volcano=false
    var latitude:Double=34.26
    var climate:Climate?
    var altitude:Float=0
    var terrain=0
    var streetVersion:Int?=2
    var sparrowVersion:Int?=1
}
struct Reservoir:Codable {
    var soil:Double=3, fast:Double=0, slow:Double=1, discharged:Double=0, evaporated:Double=0, flux:Double=0
    var wetTop:Float=0, wetMid:Float=0, wetDeep:Float=0, drops:Float=0
    var pond:Double?
    var cistern:Double?
    var pondStored:Double { pond ?? 0 }
    var cisternStored:Double { cistern ?? 0 }
    var total:Double { soil+fast+slow+discharged+evaporated+pondStored+cisternStored }
    mutating func step(_ rain:Double,_ demand:Double=0.009) {
        soil+=rain
        let loss=min(soil,demand)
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
    // Coupled infiltration, interflow and multi-day groundwater baseflow (v9 hydrology).
    // Preserves exact mass conservation: soil + fast + slow + discharged + evaporated.
    mutating func stepHydrology(_ rain:Double,_ demand:Double=0.009) {
        let input=max(0,rain)
        let evapReq=max(0,demand)
        soil+=input
        let loss=min(soil,evapReq)
        soil-=loss;evaporated+=loss
        let crack=max(0,soil-3.8)*0.24
        let avail=max(0,soil-crack-0.40)
        let seep=min(soil-crack,avail*0.0075)
        soil-=crack+seep
        fast+=crack;slow+=seep
        let fastFlow=fast*0.20
        let slowFlow=slow*0.0022
        flux=fastFlow+slowFlow
        fast-=fastFlow;slow-=slowFlow
        discharged+=flux
        let topTarget=sat(Float(soil/4.2)+Float(min(0.18,input*0.55)))
        wetTop+=(topTarget-wetTop)*(input>0 ? 0.46:0.14)
        let midTarget=sat(Float(soil/4.4)*0.72+Float(min(1.0,fast/0.8))*0.28)
        wetMid+=(midTarget-wetMid)*0.10
        let deepTarget=sat(Float(slow/2.2)*0.78+wetMid*0.22)
        wetDeep+=(deepTarget-wetDeep)*0.045
        if flux>0.015 {drops+=min(2.6,0.35+Float(flux)*9)}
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
        return max(0,wind*d.x)*exp(-abs(d.y-0.035*d.x)*0.012)*0.0023
    }
}
extension World {
    var month:Int { season?.month ?? (((day-1)/2+4)%12) }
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
    var activeHazard:Bool { hazards.contains{ tick-$0.tick<275 } || activeSandboxDisaster != nil }
    mutating func environment(){
        if let areas=districts {
            for k in areas.indices where areas[k].repair>0 {districts![k].repair-=1}
        }
        if season?.changedPulse ?? (tick%10==0) {
            var air=atmosphere ?? Atmosphere()
            if season?.hydrology != nil {
                let pondSpec=hasWaterworks ? waterworksSpec:nil
                rain=air.stepHydrology(&reservoir,hour,temperature,daylight,precipitation,Float(wildTime),habitat,imperviousFraction,pondSpec:pondSpec)
                if hasWaterworks {
                    waterLedger?.recordPondCatchment(
                        rainIn:Float(air.pondRain ?? 0),
                        slopeIn:Float(air.pondSlope ?? 0),
                        evapOut:Float(air.pondEvap ?? 0),
                        seepOut:Float(air.pondSeep ?? 0),
                        spillOut:Float(air.pondSpill ?? 0),
                        pondAfter:Float(reservoir.pondStored),
                        pondCapacity:Float(pondSpec?.capacity ?? 0)
                    )
                }
            } else {
                rain=air.step(&reservoir,hour,temperature,daylight,precipitation,season == nil ? seconds:Float(wildTime),habitat)
                if !isWilderness {water=min(220,water+Float(reservoir.flux)*0.16)}
            }
            atmosphere=air
            if setting.coastline && hasHarbour { ferry.partner=min(180,ferry.partner+0.07) }
        }
        if setting.coastline && hasHarbour && (season?.changedPulse ?? true) { ferry.sail(rain || activeHazard,&food,population) }
        if (season?.changedPulse ?? true) && wildTime%3000==0 {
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
        for h in hazards where h.tick==tick || (h.kind==8 && tick-h.tick==180) || (h.kind==7 && [50,132,211].contains(tick-h.tick)) {
            if let areas=districts {
                for k in areas.indices {
                    let p=Trail.hubs[k]
                    if (h.kind==8 && (Cone.hits(p) || h.ash(p)>0.95)) || (h.kind==6 && h.shake(p)>0.84) {
                        districts![k].repair=610
                    }
                }
            }
            var count=0
            for j in lots.indices where lots[j].use != .vacant {
                let q=site(j)
                let severity:Float
                switch h.kind {
                case 6:severity=h.shake(q)
                case 7:severity=h.inundation(q,ground(q))*Float(tick-h.tick>0 ? 0.85:0)
                default:severity=tick==h.tick ? h.ash(q)*0.72:(Cone.hits(q) ? 2:0)
                }
                let limit:Float=lots[j].use == .tower ? 1.24:lots[j].use == .farm ? 0.72:0.96
                if severity>limit*earthRNG.r(0.83,1.22) {
                    lots[j]=Lot(plan:lots[j].use,damage:320+Int(earthRNG.r(0,110)),homeStyle:lots[j].homeStyle)
                    count+=1
                }
            }
            if count>0 {
                if lifeStart != nil {updateAddresses()}
                food=max(0,food-Float(count)*5)
                spendWater(Float(count)*4,kind:.hazard,floor:0)
                habitat=max(0.06,habitat-Float(count)*0.035)
            }
            for j in people.indices where distance(people[j].p,h.p)<(h.kind==8 ? 778:49) {
                people[j].flee=tick+85;people[j].next=tick
            }
        }
        hazards.removeAll{tick-$0.tick>1250}
    }
}

// Closed model catchment. One model unit is a basin-equivalent water depth.
// Drinking stocks are economic inventory, not a second physical reservoir.
struct Atmosphere:Codable {
    static func rainThreshold(_ precipitation:Float)->Double {
        max(3.7,6.1-Double(precipitation)*0.01)
    }
    // Evaporation is recorded per ten ticks. Beyond four readings it is
    // a poor proxy for what will condense. A forced clear spell has priority.
    func nearRain(_ precipitation:Float,_ ticks:Int)->Bool {
        guard override==0,!downpour,evaporation>0,ticks>0 else {return false}
        return Self.rainThreshold(precipitation)-cloud <= evaporation*min(4,Double(ticks)/10)
    }
    var sea=100.0, river=12.0, low=0.0, high=0.0, cloud=0.0
    var returned=0.0, external=0.0, transpiration=0.0
    var evaporation=0.0, wind=0.0, downpour=false, override=0
    var taggedLow=0.0, taggedHigh=0.0, taggedCloud=0.0, fromSea=0.0
    var rainfall:Double?, runoffRate:Double?
    var pondRain:Double?, pondSlope:Double?, pondEvap:Double?, pondSeep:Double?, pondSpill:Double?
    var pondRelease:Double?, canalLoss:Double?
    func balance(_ r:Reservoir)->Double {sea+river+low+high+cloud+r.soil+r.fast+r.slow+r.pondStored+r.cisternStored-external}
    mutating func step(_ r:inout Reservoir,_ hour:Float,_ temp:Float,_ daylight:Float,_ ppt:Float,_ t:Float,_ green:Float)->Bool {
        let sun=max(0,cos((Double(hour)-12)*Double.pi/max(0.01,Double(daylight))))
        let heat=min(1.45,max(0.2,(Double(temp)+9)/32))
        wind=0.5+0.27*sin(Double(t)*0.093)+0.2*cos(Double(t)*0.017)
        let capacity=1.14+heat*1.84
        let humidity=min(1,low/capacity)
        let demand=(0.027+0.097*sun)*heat*(1-humidity*0.81)*(0.66+wind)
        let marine=min(sea,demand*0.83),inland=min(river,demand*0.17)
        sea-=marine;river-=inland
        let plant=min(r.soil,demand*0.12*Double(green)*sun)
        transpiration+=plant
        let land=min(r.soil,plant+demand*0.09)
        evaporation=marine+inland+land
        low+=evaporation;taggedLow+=marine
        let lift=low*(0.061+wind*0.14)
        let tag=taggedLow*lift/max(low,1e-12)
        low-=lift;taggedLow-=tag;high+=lift;taggedHigh+=tag
        let cold=capacity*(0.81-0.37*wind-0.18*sun)
        let condense=min(high,max(-cloud*0.13,(high-cold)*0.37))
        let fraction=condense>0 ? taggedHigh/max(high,1e-12):taggedCloud/max(cloud,1e-12)
        high-=condense;cloud+=condense;taggedHigh-=condense*fraction;taggedCloud+=condense*fraction
        let threshold=Self.rainThreshold(ppt)
        if cloud>threshold { downpour=true }
        if cloud<0.14 { downpour=false }
        let natural=override==0 && downpour ? min(cloud,0.29):0
        let manual=override>0 ? 0.29:0
        if override != 0 {override+=override>0 ? -1:1}
        let marker=taggedCloud*natural/max(cloud,1e-12)
        taggedCloud-=marker;fromSea+=marker
        returned+=natural;cloud-=natural;external+=manual
        let rain=manual+natural
        let runoff=rain*max(0,min(0.26,(r.soil-4)*0.22))
        r.step(rain-runoff,land)
        river+=r.flux+runoff
        let out=max(0,river-7)*0.051
        river-=out;sea+=out
        return rain>0
    }
    // Synoptic wet/dry spells, regional precipitation scaling, water-limited
    // evapotranspiration, and impervious + saturation-excess runoff (v9 hydrology).
    // When pondSpec is provided (v10 waterworks), direct rainfall and hillside slope
    // runoff enter the irrigation pond without double-counting; evaporation returns to
    // atmosphere.low, seepage to reservoir.slow, and spillway overflow to river.
    mutating func stepHydrology(_ r:inout Reservoir,_ hour:Float,_ temp:Float,_ daylight:Float,_ ppt:Float,_ t:Float,_ green:Float,_ impervious:Float=0.05,pondSpec:Waterworks.Spec?=nil)->Bool {
        let sun=max(0,cos((Double(hour)-12)*Double.pi/max(0.01,Double(daylight))))
        let heat=min(1.45,max(0.22,(Double(temp)+9)/32))
        wind=0.5+0.27*sin(Double(t)*0.093)+0.2*cos(Double(t)*0.017)
        // Multi-day synoptic regime: negative = clear high pressure, positive = wet front.
        let synoptic=0.58*sin(Double(t)*0.0095+0.4)+0.42*cos(Double(t)*0.0041-0.8)
        let pptNorm=max(0.22,min(2.40,Double(ppt)/110.0))
        let capacity=1.14+heat*1.84
        let humidity=min(1,low/capacity)
        let wetSuppress=(downpour || override>0) ? 0.28:1.0
        let sunBoost=1.0+max(0,-synoptic)*0.32
        let demand=(0.025+0.095*sun)*heat*(1-humidity*0.78)*(0.66+wind)*wetSuppress*sunBoost
        let frontalPull=0.58+0.42*max(-0.6,synoptic)
        let winterSea=(temp<7 && ppt>60) ? 0.008*max(0,(7-Double(temp))/10.0)*pptNorm:0
        let marineBase=(0.013+0.022*heat*(0.35+0.65*sun)+winterSea)*(0.36+0.84*pptNorm)*(1-humidity*0.72)*(0.65+0.65*wind)*frontalPull
        let marine=min(sea,max(0,marineBase))
        let riverExposure=min(1.0,max(0.0,river/6.0))
        let inland=min(river,demand*0.14*riverExposure)
        sea-=marine;river-=inland
        let soilFactor=min(1.0,max(0.0,r.soil/3.2))
        let rootFactor=Double(smooth(0.18,2.4,Float(r.soil)))
        let bareEvap=demand*0.085*soilFactor
        let plant=min(max(0,r.soil-bareEvap),demand*0.13*Double(green)*(0.18+0.82*sun)*rootFactor)
        transpiration+=plant
        let land=min(r.soil,bareEvap+plant)
        evaporation=marine+inland+land
        low+=evaporation;taggedLow+=marine
        let liftRate=max(0.016,(0.048+wind*0.12)*(1.0+0.48*synoptic))
        let lift=low*liftRate
        let tag=taggedLow*lift/max(low,1e-12)
        low-=lift;taggedLow-=tag;high+=lift;taggedHigh+=tag
        // High-pressure subsidence warms/dries upper air and suppresses condensation,
        // creating real multi-day sunny breaks even in warm summer months.
        let cold=capacity*max(0.16,0.92-0.28*wind-0.14*sun-0.46*synoptic)
        let condense=min(high,max(-cloud*0.18,(high-cold)*0.34))
        let fraction=condense>0 ? taggedHigh/max(high,1e-12):taggedCloud/max(cloud,1e-12)
        high-=condense;cloud+=condense;taggedHigh-=condense*fraction;taggedCloud+=condense*fraction
        let baseThreshold=Self.rainThreshold(ppt)
        // Cold maritime fronts (e.g. northern Japan winters) precipitate at lower cloud column water.
        let coldFront=(temp<7 && ppt>55) ? max(0,(7-Double(temp))/10.0)*2.15:0
        let ridgeBlock=synoptic < -0.05 ? (-synoptic-0.05)*6.8:0
        let threshold=max(1.9,baseThreshold+0.45-coldFront-max(0,synoptic)*2.4+ridgeBlock)
        if cloud>threshold { downpour=true }
        if cloud<0.28 || (synoptic < -0.25 && cloud<threshold*0.65) { downpour=false }
        let naturalRate=min(cloud,0.24+0.12*max(0,synoptic))
        let natural=override==0 && downpour ? naturalRate:0
        let manual=override>0 ? 0.29:0
        if override != 0 {override+=override>0 ? -1:1}
        let marker=taggedCloud*natural/max(cloud,1e-12)
        taggedCloud-=marker;fromSea+=marker
        returned+=natural;cloud-=natural;external+=manual
        let rain=manual+natural
        let imp=max(0.0,min(0.65,Double(impervious)))
        if let spec=pondSpec {
            let pRain=spec.active ? rain*spec.areaFrac:0
            let landRain=rain-pRain
            let directRunoff=landRain*imp*0.72
            let perviousRain=landRain-directRunoff
            let satFrac=max(0.0,min(0.58,(r.soil-3.6)*0.30))
            let landRunoff=directRunoff+perviousRain*satFrac
            let pSlope=spec.active ? landRunoff*spec.slopeFrac:0
            let riverRunoff=landRunoff-pSlope
            rainfall=rain
            runoffRate=landRunoff
            r.stepHydrology(landRain-landRunoff,land)
            var stored=r.pondStored+pRain+pSlope
            let pEvap:Double
            let pSeep:Double
            let pSpill:Double
            if spec.active && stored>0 {
                let fillRatio=min(1.0,max(0.0,stored/spec.capacity))
                let exposure=pow(fillRatio,0.6)
                pEvap=min(stored,demand*0.018*(spec.areaFrac/0.016)*exposure)
                stored-=pEvap
                low+=pEvap
                pSeep=min(stored,stored*spec.seepRate)
                stored-=pSeep
                r.slow+=pSeep
                if stored>spec.capacity {
                    pSpill=stored-spec.capacity
                    stored=spec.capacity
                } else {
                    pSpill=0
                }
            } else {
                pEvap=0;pSeep=0
                pSpill=stored
                stored=0
            }
            r.pond=stored
            pondRain=pRain;pondSlope=pSlope;pondEvap=pEvap;pondSeep=pSeep;pondSpill=pSpill
            river+=r.flux+riverRunoff+pSpill
            let out=river*0.0022+max(0,river-6.0)*0.048
            river-=out;sea+=out
            return rain>0
        }
        let directRunoff=rain*imp*0.72
        let perviousRain=rain-directRunoff
        let satFrac=max(0.0,min(0.58,(r.soil-3.6)*0.30))
        let runoff=directRunoff+perviousRain*satFrac
        rainfall=rain
        runoffRate=runoff
        r.stepHydrology(rain-runoff,land)
        river+=r.flux+runoff
        let out=river*0.0022+max(0,river-6.0)*0.048
        river-=out;sea+=out
        return rain>0
    }
}
