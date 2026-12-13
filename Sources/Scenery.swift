import Foundation
// No names, conversation, notices, file locations or save identifiers.
struct Scenery:Codable {
    let seed:UInt64
    let time,era,terrain:Int
    let rain,coast,mountain:Bool
    let uses:[Use]
    let residents:[P]
    static let suite="run.kan.satoyama.scenery",key="view.v1"
    init(_ w:World){
        seed=w.setting.seed;time=w.tick%2400;era=w.era;terrain=w.setting.terrain
        rain=w.rain;coast=w.setting.coastline;mountain=w.setting.volcano
        uses=w.lots.map{$0.use}
        residents=w.people.filter{$0.species==0 && $0.trip==nil}.map{$0.p}
    }
    func scene()->World? {
        guard (0...4).contains(era),(0..<2400).contains(time),uses.count==36,residents.count<=36,
              residents.allSatisfy({abs($0.x)<32 && abs($0.y)<32}) else {return nil}
        var setting=Setting()
        setting.coastline=coast;setting.volcano=mountain
        setting.terrain=[1,2].contains(terrain) ? terrain:0
        var w=World(seed:seed,setting:setting)
        w.tick=time;w.rain=rain;w.era=era
        for j in uses.indices {w.lots[j].use=uses[j]}
        for (j,p) in residents.enumerated(){
            if j>=4 {w.spawn(0)}
            let index=j<4 ? j:w.people.count-1
            w.people[index].p=p;w.people[index].goal=p
        }
        w.population=max(4,residents.count)
        w.familyLife()
        return w
    }
}

import ScreenSaver
extension Scenery {
    static func preferences(_ test:UUID?=nil)->ScreenSaverDefaults? {
        let module=test.map{suite+".test."+$0.uuidString} ?? suite
        return ScreenSaverDefaults(forModuleWithName:module)
    }
    static func share(_ value:Scenery?,test:UUID?=nil)->Bool {
        guard let prefs=preferences(test) else {return false}
        if let value {
            guard let data=try? PropertyListEncoder().encode(value) else {return false}
            prefs.set(data,forKey:key)
        } else {prefs.removeObject(forKey:key)}
        return prefs.synchronize()
    }
}
