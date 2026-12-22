import MetalKit
import simd

func meteorPhysicsStudy(_ renderer: Renderer) throws {
    let args = CommandLine.arguments
    let folder = args.firstIndex(of: "--out").flatMap { args.dropFirst($0 + 1).first } ?? "meteor-study"
    let out = URL(fileURLWithPath: folder, isDirectory: true)
    try FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
    let region = Region.japan(false)
    var city = Archive(setting: Setting(coastline: true, latitude: region.lat, climate: region.climate, terrain: 1), region: region)
    city.world.tick = 500
    city.world.era = 4
    city.world.food = 160
    city.world.water = 160
    for i in city.world.lots.indices {
        city.world.lots[i].use = [.flat, .shop, .tower, .home, .farm, .flat][i % 6]
    }
    renderer.region(region, city.origin)
    renderer.steadyDaylight = true
    renderer.airborne = false
    let point = P(13, -5)
    let overview = Camera.watch(from: V(3, 57, 24), to: V(point.x - 1, 2, point.y))
    let oblique = Camera.watch(from: V(point.x + 13, 9, point.y + 12), to: V(point.x, -0.8, point.y))
    let size = args.contains("--small") ? (1600, 900) : (3840, 2160)

    func image(_ world: World, _ name: String, camera: Camera? = nil) throws {
        renderer.camera = camera ?? overview
        renderer.fraction = 1
        try capture(renderer, world, out.appendingPathComponent(name + ".png").path, size.0, size.1)
    }
    func advance(_ village: inout Archive, _ count: Int) {
        for _ in 0..<count { village.forward() }
    }
    func damage(_ world: World) -> Int { world.lots.filter { $0.damage > 0 }.count }

    try image(city.world, "01-before")
    var standard = city
    Study.require(standard.triggerDisaster(.meteor, at: point))
    advance(&standard, DisasterKind.meteorImpactTick + 9)
    try image(standard.world, "02-standard-impact")

    var heavy = city
    Study.require(heavy.triggerDisaster(.heavyMeteor, at: point))
    advance(&heavy, DisasterKind.meteorImpactTick + 9)
    try image(heavy.world, "03-heavy-impact")

    var giant = city
    Study.require(giant.triggerDisaster(.giantMeteor, at: point))
    advance(&giant, 9)
    Study.require(giant.world.impactCraters?.isEmpty != false && damage(giant.world) == 0)
    try image(giant.world, "04-giant-approach")
    advance(&giant, DisasterKind.meteorImpactTick - 6)
    let footprints = [damage(standard.world), damage(heavy.world), damage(giant.world)]
    Study.require(footprints[0] < footprints[1] && footprints[1] < footprints[2], "damage areas \(footprints)")
    let crater = Study.value(giant.world.impactCraters?.last)
    let lowered = ground(point) - giant.world.impactGround(point)
    Study.require(lowered > 2 && heavy.world.impactGround(point) > giant.world.impactGround(point))
    let debris = MeteorDebris(crater: crater, in: giant.world)
    let moving = debris.fragments.filter {
        length($0.sample(at: 0.65).position - $0.sample(at: 0.15).position) > 0.3
    }
    let contacted = moving.filter { $0.firstContact != nil }
    Study.require(!moving.isEmpty && !contacted.isEmpty, "meteor needs both moving and landing fragments")
    var bounced = 0
    var fellPastEdge = 0
    for fragment in contacted {
        let contact = Study.value(fragment.firstContact)
        if fragment.sample(at: contact + 0.13).position.y > fragment.sample(at: contact).position.y + 0.025 {
            bounced += 1
        }
        let stop = fragment.settledAt
        let pose = fragment.sample(at: stop + 0.5)
        Study.require(length(pose.position - fragment.sample(at: stop + 1.5).position) < 0.001)
        if MeteorFragment.outsideTerrain(P(pose.position.x, pose.position.z), in: giant.world) {
            Study.require(pose.position.y < -3.9, "debris hovered beyond the terrain")
            fellPastEdge += 1
        }
        let rotation = pose.rotation(around: fragment.axis)
        let clearance = fragment.geometry.map { vertex in
            let point = pose.position + rotation.act(vertex)
            return point.y - MeteorFragment.supportHeight(P(point.x, point.z), in: giant.world)
        }.min()
        Study.require(abs(Study.value(clearance)) < 0.02, "settled debris must rest on the deformed terrain")
    }
    Study.require(bounced > 0, "no fragment bounced after ground contact")
    try image(giant.world, "05-giant-impact")
    advance(&giant, 16)
    try image(giant.world, "06-giant-airborne")
    advance(&giant, 93)
    try image(giant.world, "07-giant-crater")
    try image(giant.world, "08-crater-oblique", camera: oblique)
    print("METEOR_PHYSICS_OK", "damage", footprints,
          "craterDepth", lowered, "moving", moving.count, "contacted", contacted.count,
          "bounced", bounced, "fellPastEdge", fellPastEdge)

    if args.contains("--clip") {
        var sequence = city
        renderer.camera = overview
        try movie(renderer, out.appendingPathComponent("giant-meteor").path, 390) { frame in
            if frame == 18 { Study.require(sequence.triggerDisaster(.giantMeteor, at: point)) }
            if frame > 18 && frame % 3 == 0 { sequence.forward() }
            renderer.fraction = frame > 18 ? Float(frame % 3) / 3 : 1
            return sequence.world
        }
    }
}
