import Foundation

// Paired shadow evaluation. No inference and no action application. Compare
// both rankings against the same later state with a fixed response time.
func presenceTrials()throws {
    var tried=[0,0,0,0],ok=tried
    var voices=[[String:Int]](repeating:[:],count:4)
    for seed:UInt64 in [13,81,37,31,72,71] {
        var world=World(seed:seed)
        var queue=[Int:[(Int,Meeting)]]()
        for tick in 0...9600 {
            if let rows=queue.removeValue(forKey:tick) {
                for (j,m) in rows {
                    tried[j]+=1
                    if world.permits(m) {ok[j]+=1}
                    for id in [m.receiver,m.helper] {voices[j]["\(seed)-\(id)",default:0]+=1}
                }
            }
            for j in 0..<4 {
                let delay=j<2 ? 18:72
                if tick%(j<2 ? 20:80) != 0 || tick+delay>9600 {continue}
                let ahead=j%2==0 ? 0:delay
                let before=world
                if let m=world.invitation(ahead:ahead) ?? world.meeting(ahead:ahead) {
                    queue[tick+delay,default:[]].append((j,m))
                }
                if tick%2400==0 {try Test.same(before,world)}
            }
            world.step()
        }
    }
    for j in 0..<4 {
        let total=Double(2*tried[j])
        let shares=voices[j].values.map{Double($0)/total}
        print(j,"tried",tried[j],"permitted",ok[j],"voices",shares.count,"largest",shares.max() ?? 0,"HHI",shares.map{$0*$0}.reduce(0,+))
    }
}
