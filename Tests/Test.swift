import Foundation
@main struct Test {
    static func same(_ a:World,_ b:World) throws {
        let encoder=JSONEncoder(); encoder.outputFormatting = .sortedKeys
        let left=try encoder.encode(a), right=try encoder.encode(b)
        precondition(left==right)
    }
    static func main() throws {
        let path=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at:path) }
        let mac=Store(url:path.appendingPathComponent("mac")), other=Store(url:path.appendingPathComponent("other"))
        var a=Archive()
        let start=Date()
        for _ in 0..<18000 {
            let era=a.world.era
            a.forward()
            if a.world.era != era { print("era",a.world.era,a.world.tick,a.world.population) }
        }
        print("time",Date().timeIntervalSince(start),"era",a.world.era,a.world.tech,a.world.population,a.world.food,a.world.water)
        precondition(a.world.era==4)
        precondition(a.world.lots.contains{$0.use == .tower})
        let target=lotCenter(14)
        a.inject(3,target); precondition(a.world.lots[14].damage>0)
        a.inject(4,lotCenter(0))
        for _ in 0..<20 { a.forward() }
        precondition(a.world.lots[0].damage>0)
        let f=a.world.food, w=a.world.water
        a.inject(1,.zero); a.inject(2,.zero)
        precondition(a.world.food>f && a.world.water>w)
        try mac.save(&a)
        try FileManager.default.copyItem(at:mac.url,to:other.url)
        var b=try other.load()
        let old=b.world
        try same(b.past(old.tick).world,old)
        try same(b.world,old)
        for _ in 0..<800 { a.forward(); b.forward() }
        try same(a.world,b.world)
        precondition(a.world.lots[0].use == .home && a.world.lots[14].use != .vacant)
        precondition(!a.drain([2,4]).isEmpty && a.drain([2,4]).isEmpty)
        var stale=try mac.load()
        try mac.save(&a)
        do {try mac.save(&stale); fatalError()} catch StoreError.conflict {}
        print("OK",try Data(contentsOf:mac.url).count)
    }
}
