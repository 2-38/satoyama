import Foundation
#if SAVER
let satoyamaBundle=Bundle(for:SatoyamaSaver.self)
#else
let satoyamaBundle=Bundle.main
#endif
struct Policy:Codable {
    let version:Int
    let trip,village:[[Float]]
    static let shared:Policy = {
        let url=satoyamaBundle.url(forResource:"policy",withExtension:"json",subdirectory:"Assets") ?? URL(fileURLWithPath:"Assets/policy.json")
        return try! JSONDecoder().decode(Policy.self,from:Data(contentsOf:url))
    }()
    func sample(_ weights:[[Float]],_ state:[Float],_ rng:inout RNG,_ nature:V?=nil,_ evening:P = .zero)->Int {
        // Offscreen tests first advance a fixture with the game's real policy.
        #if SAVER && !OFFSCREEN_TOUR
        return min(4,Int(rng.r()*5))
        #else
        var scores=weights.map{ row -> Float in
            var s:Float=0
            for j in state.indices { s+=row[j]*state[j] }
            return exp(min(20,s))
        }
        if let v=nature {scores[2]*=0.5+v.x;scores[4]*=0.34+v.y*1.6;scores[3]*=0.42+v.z*1.5}
        if evening != .zero {
            scores[0]*=1+2.2*evening.y
            scores[2]*=1+0.75*evening.x
        }
        var u=rng.r()*scores.reduce(0,+)
        for j in scores.indices { u-=scores[j]; if u<=0 { return j } }
        return scores.count-1
        #endif
    }
}
