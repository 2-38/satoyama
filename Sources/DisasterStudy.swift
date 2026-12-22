import MetalKit

func disasterStudy(_ renderer: Renderer) throws {
    let args=CommandLine.arguments
    let folder=args.firstIndex(of:"--out").flatMap{args.dropFirst($0+1).first} ?? "disaster-study"
    let out=URL(fileURLWithPath:folder,isDirectory:true)
    try FileManager.default.createDirectory(at:out,withIntermediateDirectories:true)
    let small=args.contains("--small")
    let region=Region.japan(false)
    var city=Archive(setting:Setting(coastline:true,latitude:region.lat,climate:region.climate,terrain:1),region:region)
    city.world.tick=500
    city.world.era=4
    city.world.food=160
    city.world.water=160
    for j in city.world.lots.indices {
        city.world.lots[j].use=[.flat,.shop,.tower,.home,.farm,.flat][j%6]
    }
    renderer.region(region,city.origin)
    renderer.steadyDaylight=true
    renderer.airborne=false
    let inland=Camera.watch(from:V(1,45,17),to:V(7,2,-6))
    let water=Camera.watch(from:V(6,49,-59),to:V(7,1,-25))
    let impact=city.world.site(0)
    let coastLot=8
    let target=P(city.world.site(coastLot).x,-16)

    func save(_ archive: Archive,_ name: String,_ camera: Camera) throws {
        renderer.camera=camera
        try capture(renderer,archive.world,out.appendingPathComponent(name+".png").path,
                    small ? 1600:3840,small ? 900:2160)
    }
    func advance(_ archive: inout Archive,_ ticks: Int) {
        for _ in 0..<ticks { archive.forward() }
    }
    func damaged(_ archive: Archive) -> Int {
        archive.world.lots.filter{$0.damage>0}.count
    }
    func crest(_ archive: Archive) -> (front: Float,height: Float) {
        let mesh=Mesh()
        _=mesh.disasterEffects(archive.world,archive.world.seconds,water.eye)
        let wave=mesh.v.filter{$0.n.w==26 && $0.c.z==1}
        var surfaceVertices=Set<UInt32>()
        for start in stride(from:0,to:mesh.i.count,by:3) {
            let face=mesh.i[start ..< start+3]
            let water=face.filter{mesh.v[Int($0)].n.w==26}
            Study.require(water.isEmpty || water.count==3,"wave triangles must use water vertices")
            surfaceVertices.formUnion(water)
        }
        Study.require(surfaceVertices.count==wave.count,"unconnected wave vertices")
        let front=wave.map{$0.p.z}.max() ?? -.infinity
        let height=wave.map{$0.p.y}.max() ?? -.infinity
        return (front,height)
    }

    try save(city,"01-city-before",inland)
    var blast=city
    Study.require(blast.triggerDisaster(.explosion,at:impact))
    Study.require(blast.world.lots[0].damage>0)
    advance(&blast,3)
    try save(blast,"02-explosion",inland)
    advance(&blast,23)
    try save(blast,"03-explosion-dust",inland)

    var meteor=city
    Study.require(meteor.triggerDisaster(.meteor,at:impact))
    advance(&meteor,11)
    Study.require(damaged(meteor)==0)
    try save(meteor,"04-meteor-approach",inland)
    advance(&meteor,12)
    Study.require(meteor.world.lots[0].damage>0)
    try save(meteor,"05-meteor-impact",inland)
    advance(&meteor,86)
    try save(meteor,"06-meteor-aftermath",inland)

    try save(city,"07-coast-before",water)
    var flood=city
    Study.require(flood.triggerDisaster(.tsunami,at:target))
    advance(&flood,33)
    Study.require(damaged(flood)==0)
    let approach=crest(flood)
    Study.require(abs(approach.front-DisasterKind.waveFront(at:target,age:33))<0.5 && approach.height>1.1)
    try save(flood,"08-tsunami-approach",water)
    advance(&flood,20)
    let landfall=crest(flood)
    Study.require(landfall.front-approach.front>7 && landfall.height>1.1 && flood.world.lots[coastLot].damage>0)
    try save(flood,"09-tsunami-inundation",water)
    advance(&flood,75)
    Study.require(crest(flood).front == -.infinity && flood.world.lots[coastLot].damage>0)
    try save(flood,"10-tsunami-aftermath",water)
    print("DISASTERS_OK",damaged(blast),damaged(meteor),damaged(flood))

    if args.contains("--clip") {
        for kind in [DisasterKind.explosion, .meteor, .tsunami] {
            var sequence=city
            renderer.camera=kind == .tsunami ? water : inland
            let frames=kind == .tsunami ? 414 : 162
            let point=kind == .tsunami ? target : impact
            try movie(renderer,out.appendingPathComponent(String(describing:kind)).path,frames) { frame in
                let elapsed=frame-18
                if elapsed==0 { Study.require(sequence.triggerDisaster(kind,at:point)) }
                if elapsed>0 && elapsed%3==0 { sequence.forward() }
                renderer.fraction=elapsed>0 ? Float(elapsed%3)/3 : 1
                return sequence.world
            }
        }
    }
}
