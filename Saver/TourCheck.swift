import Foundation
import Metal
import CoreImage
import simd

// Command line only. This build has no ScreenSaverView or application delegate.
class SaverSurface: NSObject {
    let bounds: CGRect
    init(width: Int, height: Int) {
        bounds=CGRect(x:0,y:0,width:width,height:height)
        super.init()
    }
}

@main struct TourCheck {
    static func main() {
        Thread.current.qualityOfService = .utility
        Study.run { try measure() }
    }

    private static func checkResolution() {
        func expect(_ w:Int,_ h:Int,_ x:Int,_ y:Int) {
            Study.require(SceneryResolution.drawable(CGSize(width:w,height:h)) == CGSize(width:x,height:y),
                          "unexpected saver drawable at \(w) × \(h)")
        }
        for (w,h) in [(560,320),(1280,720),(1920,1080),(3456,2234),(3840,2160),(4096,2160),(5120,2880),(5120,1440)] {
            expect(w,h,w,h)
            expect(h,w,h,w)
        }
        expect(7680,4320,5120,2880)
        expect(4320,7680,2880,5120)
        expect(3840,3840,2880,2880)
        Study.require(SceneryResolution.drawable(.zero)==nil)
        Study.require(SceneryResolution.drawable(CGSize(width:CGFloat.infinity,height:2160))==nil)
    }

    private struct BuildingMeshCollider {
        struct LotMesh {
            let lot: Int
            let lo, hi: V
            let verts: [V]
            let mats: [Float]
            let indices: [UInt32]
        }
        let lots: [LotMesh]

        init(_ world: World) {
            var built = [LotMesh]()
            for j in world.lots.indices {
                let lot = world.lots[j]
                let target = lot.work > 0 ? lot.plan : lot.use
                guard lot.key != 0, target != .vacant, target != .farm else { continue }
                let mesh = Mesh(instanced: false)
                if world.season != nil {
                    mesh.build(j, world)
                } else {
                    mesh.plot(j, lot, world.site(j), Pergola.view(world, j))
                }
                guard !mesh.v.isEmpty, mesh.i.count >= 3 else { continue }
                var lo = V(repeating: Float.greatestFiniteMagnitude)
                var hi = V(repeating: -Float.greatestFiniteMagnitude)
                var verts = [V](); verts.reserveCapacity(mesh.v.count)
                var mats = [Float](); mats.reserveCapacity(mesh.v.count)
                for vtx in mesh.v {
                    let p = vtx.p.xyz
                    lo = simd_min(lo, p); hi = simd_max(hi, p)
                    verts.append(p)
                    mats.append(vtx.n.w)
                }
                built.append(LotMesh(lot: j, lo: lo, hi: hi, verts: verts, mats: mats, indices: mesh.i))
            }
            self.lots = built
        }

        func firstHit(from eye: V, to target: V) -> (dist: Float, lot: Int, mat: Float)? {
            let dir = target - eye
            let segLen = length(dir)
            guard segLen > 1e-4 else { return nil }
            let d = dir / segLen
            let maxDist = segLen - 1e-3
            var bestDist = maxDist
            var hitLot = -1
            var hitMat: Float = 0
            for lot in lots {
                // Fast ray-AABB reject.
                var t0: Float = 0, t1 = bestDist
                var hitBox = true
                for axis in 0..<3 {
                    let o = eye[axis], v = d[axis], mn = lot.lo[axis], mx = lot.hi[axis]
                    if abs(v) < 1e-7 {
                        if o < mn || o > mx { hitBox = false; break }
                    } else {
                        let inv = 1 / v
                        let a = (mn - o) * inv, b = (mx - o) * inv
                        t0 = max(t0, min(a, b)); t1 = min(t1, max(a, b))
                        if t0 > t1 { hitBox = false; break }
                    }
                }
                guard hitBox else { continue }
                let idxs = lot.indices, vs = lot.verts, ms = lot.mats
                var k = 0
                while k + 2 < idxs.count {
                    let i0 = Int(idxs[k]), i1 = Int(idxs[k + 1]), i2 = Int(idxs[k + 2])
                    let v0 = vs[i0], e1 = vs[i1] - v0, e2 = vs[i2] - v0
                    let pvec = cross(d, e2)
                    let det = dot(e1, pvec)
                    if abs(det) > 1e-7 {
                        let invDet = 1 / det
                        let tvec = eye - v0
                        let u = dot(tvec, pvec) * invDet
                        if u >= 0 && u <= 1 {
                            let qvec = cross(tvec, e1)
                            let v = dot(d, qvec) * invDet
                            if v >= 0 && u + v <= 1 {
                                let t = dot(e2, qvec) * invDet
                                if t > 1e-4 && t < bestDist {
                                    bestDist = t
                                    hitLot = lot.lot
                                    hitMat = ms[i0]
                                }
                            }
                        }
                    }
                    k += 3
                }
            }
            return hitLot >= 0 ? (bestDist, hitLot, hitMat) : nil
        }
    }

    // Mirror Archive.natural's recorded setup without linking the save store
    // into this offline executable. The original year fixtures remain available.
    private static func enableHousing(_ w: inout World, lives: Bool = false) {
        Study.require(w.season != nil, "--housing requires a calendar fixture")
        for kind in 14...(lives ? 19 : 18) { w.act(Event(tick: 0, kind: kind, p: .zero)) }
    }

    // Exercise the same scene handoff as a real village. The saver must
    // render the numerical expressions with no resident histories loaded.
    private static func checkLifePreview(_ source: World, _ record: Scenery, _ preview: World) {
        Study.require(source.lifeStart == 0 && source.validResidentLives)
        Study.require(preview.lifeStart == nil && preview.council == nil && preview.memory == nil)
        Study.require(preview.lineage?.members.allSatisfy { $0.name.isEmpty && $0.life == nil } ?? true)
        var faces = 0
        for (i, actor) in source.people.enumerated() where actor.species == 0 {
            let figure = Study.value(record.figure(i))
            let live = ConversationPose(source, actor, 1)
            Study.require((figure.restingFace != nil) == (!live.engaged && (live.warmth > 0 || live.concern > 0)))
            guard figure.restingFace != nil else { continue }
            let pose = Study.value(figure.facialPose)
            Study.require(pose.brow == live.brow && pose.warmth == live.warmth && pose.concern == live.concern)
            faces += 1
        }
        print("life-preview population", source.population, "faces", faces, "personal records", 0)
    }

    // The triangle collider uses non-instanced geometry. Also verify the actual
    // fitted parts at each LOD, including netting, roof tiles and the balcony.
    private static func checkConstructionBounds(_ source: World) {
        var w = source
        var pieces = [Piece: [V]](), stages = 0, instances = 0
        for j in [24, 25, 26, 27] {
            let days = w.workDays(.home, j, 0)
            for style in [HomeStyle.modern, .twoStorey] {
                for work in 0...days {
                    w.lots[j] = work == 0 ? Lot(use: .home, homeStyle: style)
                        : Lot(plan: .home, work: work, homeStyle: style)
                    let box = Study.value(HomeEnvelope(w, j))
                    let mesh = Mesh(instanced: true)
                    mesh.build(j, w)
                    func check(_ p: V, _ shape: Piece? = nil) {
                        Study.require(abs(p.x - box.site.x) <= box.halfX && abs(p.z - box.site.y) <= box.halfZ &&
                                      p.y >= box.bottom && p.y <= box.top,
                                      "construction bound \(style) lot \(j) work \(work) \(String(describing: shape)) \(p) at \(box)")
                    }
                    for v in mesh.v { check(v.p.xyz) }
                    for part in mesh.parts {
                        if pieces[part.shape] == nil {
                            pieces[part.shape] = (0...3).flatMap { part.shape.shape($0).v.map { $0.p.xyz } }
                        }
                        let t = part.transform
                        for q in Study.value(pieces[part.shape]) {
                            let p = t.anchor.xyz + t.x.xyz * q.x + t.y.xyz * q.y + t.z.xyz * q.z
                            check(p, part.shape)
                        }
                        instances += 1
                    }
                    stages += 1
                }
            }
        }
        print("detached bounds", stages, "stages", instances, "fittings", pieces.count, "types, four LODs OK")
    }

    private static func checkRenewalPhases(_ renderer: Renderer, fullHz: Bool) throws {
        var setting = Setting()
        setting.origin = CivilOrigin(Date(timeIntervalSince1970: 1_797_224_400), TimeZone(secondsFromGMT: 32400)!)
        var w = World(seed: 81, setting: setting)
        enableHousing(&w)
        w.season?.camp = 0
        w.season?.settled = 7
        w.lots[0] = Lot(use: .home)
        w.ecology.animals = []
        checkConstructionBounds(w)
        var phases = 0, frames = 0, beams = 0
        let hz = fullHz ? 20 : 1
        let styles: [HomeStyle] = [.thatch, .tile, .modern, .twoStorey]
        for j in [24, 26] {
            let p = w.site(j), door = w.entrance(j)
            w.people = [Person(species: 0, p: p, goal: p), Person(species: 0, p: door, goal: door)]
            let high = TourPose(center: V(p.x, 6.0, p.y), yaw: 0, pitch: 0, radius: 1.25)
            // Keep one live view through the instant a second floor appears.
            let live = SatoyamaSaver(width: 960, height: 540)
            for (index, style) in styles.enumerated() {
                for remaining in index == 0 ? [0] : [8, 5, 4, 1, 0] {
                    w.lots[j] = Lot(use: .home, homeStyle: remaining == 0 ? style : styles[index - 1])
                    if remaining > 0 {
                        w.lots[j].renewal = HomeRenewal(target: style, days: 8, remaining: remaining)
                    }
                    let picture = Scenery(w, viewpoints: [high])
                    let data = Study.value(picture.encoded())
                    let record = try PropertyListDecoder().decode(Scenery.self, from: data)
                    let preview = Study.value(record.scene(), "renewal scenery")
                    let expected = remaining > 4 ? styles[index - 1] : style
                    Study.require(preview.visibleHomeStyle(at: j) == expected)
                    Study.require(preview.lots[j].homeStyle == w.lots[j].homeStyle &&
                                  preview.lots[j].renewal == w.lots[j].renewal)
                    let collider = BuildingMeshCollider(preview)
                    let house = Study.value(collider.lots.first { $0.lot == j })
                    if let box = HomeEnvelope(preview, j) {
                        Study.require(house.hi.y <= box.top && house.lo.y >= box.bottom &&
                                      house.hi.x <= p.x + box.halfX && house.lo.x >= p.x - box.halfX &&
                                      house.hi.z <= p.y + box.halfZ && house.lo.z >= p.y - box.halfZ,
                                      "mesh outside camera bounds: \(expected) \(remaining), \(house.lo) ... \(house.hi), site \(p)")
                    }
                    let eave = SparrowEaveSite.locate(in: preview, lot: j)
                    if remaining == 0 && (style == .tile || style == .thatch) {
                        let support = Study.value(eave)
                        for point in [support.nestWorld, support.perchWorld] {
                            let hit = Study.value(collider.firstHit(from: point + up * 0.01, to: point - up * 0.01))
                            Study.require(hit.lot == j && abs(hit.dist - 0.01) < 0.001, "unsupported eave nest")
                            beams += 1
                        }
                    } else { Study.require(eave == nil) }
                    if remaining > 0 {
                        var bad = record
                        bad.plots?[j].renewal?.days = 0
                        Study.require(bad.scene() == nil, "accepted zero-length renewal")
                        bad = record
                        bad.season?.housingVersion = nil
                        Study.require(bad.scene() == nil, "accepted unversioned renewal")
                    }
                    if style == .twoStorey && (remaining == 5 || remaining == 4) {
                        Study.require(live.load(data, reduced: false, renderer: renderer))
                        let time: Double = remaining == 5 ? 37 : 38
                        _ = live.stepCameraOnly(renderer, seconds: time)
                        Study.require(live.currentShotSummary.custom == (remaining == 5),
                                      "mid-shot occlusion after second-storey construction")
                    }
                    for portrait in [false, true] {
                        let scene = SatoyamaSaver(width: portrait ? 540 : 960, height: portrait ? 960 : 540)
                        Study.require(scene.load(data, reduced: portrait, renderer: renderer))
                        for s in 0..<(12 * hz) {
                            let cam = scene.stepCameraOnly(renderer, seconds: 24 + Double(s) / Double(hz))
                            let target = Study.value(scene.activeTrackingTarget, "no entrance shot")
                            Study.require(target.species == 0 && target.index == 1, "indoor resident selected")
                            for point in [target.torso, target.head] {
                                Study.require(collider.firstHit(from: cam.eye, to: point) == nil, "renewal sightline blocked")
                            }
                            frames += 1
                        }
                    }
                    phases += 1
                }
            }
            w.lots[j] = Lot()
        }
        print("renewal-audit phases", phases, "frontFrames", frames, "beamContacts", beams,
              "focusHits 0 headHits 0 invalidSnapshotsRejected midShotFallback OK")
    }

    private static func runBuildingAudit(fullHz: Bool, housing: Bool, lives: Bool) throws {
        let device = Study.value(MTLCreateSystemDefaultDevice(), "Metal required")
        let renderer = try Renderer(device)
        renderer.showScale = false
        if housing { try checkRenewalPhases(renderer, fullHz: fullHz) }
        let seeds: [UInt64] = [81, 13, 37, 2, 18, 43]
        var totalCases = 0, totalTracking = 0, totalResidents = 0, totalPets = 0, totalWild = 0
        var totalFocusHits = 0, totalHeadHits = 0, totalBothHits = 0, casesWithResident = 0
        let stepSeconds = fullHz ? 0.05 : 1.0
        let sampleCount = fullHz ? 216 * 20 : 216

        for north in [false, true] {
            let region = Region.japan(north)
            for night in [false, true] {
                for year in [false, true] where year || !housing {
                    for seed in seeds {
                        var setting = Setting()
                        setting.coastline = true
                        setting.terrain = north ? 2 : 1
                        setting.latitude = region.lat
                        setting.climate = region.climate
                        if year {
                            let date = Date(timeIntervalSince1970: 1_797_224_400 + (night ? 7 * 3600 : 0))
                            setting.origin = CivilOrigin(date, TimeZone(secondsFromGMT: 32400)!)
                        }
                        var world = World(seed: seed, setting: setting)
                        if housing { enableHousing(&world, lives: lives) }
                        if year {
                            world.season?.span = Season.pulse
                            for _ in 0..<(382 * 80) { world.step() }
                            world.season?.span = 1
                        }
                        let tick = night ? 1_180 : 488
                        for _ in 0..<tick { world.step() }
                        let scenery = Scenery(world, region)
                        let data = Study.value(scenery.encoded(), "audit fixture")
                        let record = try PropertyListDecoder().decode(Scenery.self, from: data)
                        let preview = Study.value(record.scene())
                        if lives { checkLifePreview(world, record, preview) }
                        let collider = BuildingMeshCollider(preview)

                        for portrait in [false, true] {
                            totalCases += 1
                            let scene = SatoyamaSaver(width: portrait ? 540 : 960, height: portrait ? 960 : 540)
                            Study.require(scene.load(data, reduced: portrait, renderer: renderer), "audit load")
                            var cTrack = 0, cRes = 0, cFocus = 0, cHead = 0, cBoth = 0
                            for s in 0...sampleCount {
                                let t = Double(s) * stepSeconds
                                let cam = scene.stepCameraOnly(renderer, seconds: t)
                                guard let target = scene.activeTrackingTarget, !scene.currentShotSummary.custom else { continue }
                                cTrack += 1
                                if target.species == 0 { cRes += 1; totalResidents += 1 }
                                else if target.species > 0 { totalPets += 1 }
                                else { totalWild += 1 }
                                let fHit = collider.firstHit(from: cam.eye, to: target.torso)
                                let hHit = collider.firstHit(from: cam.eye, to: target.head)
                                if fHit != nil { cFocus += 1 }
                                if hHit != nil { cHead += 1 }
                                if fHit != nil && hHit != nil {
                                    cBoth += 1
                                    if cBoth <= 3 {
                                        print("AUDIT_HIT", north ? "north" : "south", night ? "night" : "day",
                                              year ? "d383" : "d1", portrait ? "portrait" : "land", "seed", seed,
                                              "t", t, "sp", target.species, "idx", target.index,
                                              "lot", fHit!.lot, "mat", fHit!.mat, "dist", fHit!.dist, hHit!.dist)
                                    }
                                }
                            }
                            totalTracking += cTrack
                            totalFocusHits += cFocus
                            totalHeadHits += cHead
                            totalBothHits += cBoth
                            if cRes > 0 { casesWithResident += 1 }
                        }
                    }
                }
            }
        }

        // Synthetic regression: test both classic tiled house and natural rotated cottage.
        // Put one resident strictly indoors inside a .home lot and one resident outside at
        // the same house's entrance. Saver must reject the indoor resident and frame the
        // outdoor front-of-house resident cleanly with 0 building triangle hits.
        let synRegion = Region.japan(false)
        for naturalSyn in [false, true] {
            var synSetting = Setting()
            synSetting.coastline = true; synSetting.terrain = 1
            synSetting.latitude = synRegion.lat; synSetting.climate = synRegion.climate
            if naturalSyn {
                synSetting.origin = CivilOrigin(Date(timeIntervalSince1970: 1_797_224_400), TimeZone(secondsFromGMT: 32400)!)
            }
            var synWorld = World(seed: 81, setting: synSetting)
            if naturalSyn {
                synWorld.season?.span = Season.pulse
                for _ in 0..<(70 * 80) { synWorld.step() }
                synWorld.season?.span = 1
            }
            for _ in 0..<488 { synWorld.step() }
            let homeLot = Study.value(synWorld.lots.indices.first { synWorld.lots[$0].use == .home && synWorld.lots[$0].damage == 0 && synWorld.lots[$0].work == 0 }, "home lot")
            let lotSite = synWorld.site(homeLot)
            let frontDoor = synWorld.entrance(homeLot)
            let indoorPerson = Person(species: 0, p: lotSite, goal: lotSite, heading: 0)
            let frontPerson = Person(species: 0, p: frontDoor, goal: frontDoor, heading: 0)
            synWorld.people = [indoorPerson, frontPerson]
            let synData = Study.value(Scenery(synWorld, synRegion).encoded(), "synthetic scenery")
            let synPreview = Study.value((try PropertyListDecoder().decode(Scenery.self, from: synData)).scene())
            let synCollider = BuildingMeshCollider(synPreview)
            for portrait in [false, true] {
                let synScene = SatoyamaSaver(width: portrait ? 540 : 960, height: portrait ? 960 : 540)
                Study.require(synScene.load(synData, reduced: portrait, renderer: renderer), "syn load")
                var pickedFront = 0
                for s in 24...35 {
                    let cam = synScene.stepCameraOnly(renderer, seconds: Double(s))
                    let target = Study.value(synScene.activeTrackingTarget, "expected outdoor resident at t=\(s)")
                    Study.require(target.species == 0 && target.index == 1, "must skip indoor resident 0 and pick front-of-house resident 1")
                    Study.require(synCollider.firstHit(from: cam.eye, to: target.torso) == nil, "synthetic front resident focus hit")
                    Study.require(synCollider.firstHit(from: cam.eye, to: target.head) == nil, "synthetic front resident head hit")
                    pickedFront += 1
                }
                Study.require(pickedFront == 12, "expected 12 clear front-of-house frames")
            }
        }

        print("building-audit cases", totalCases, "tracking", totalTracking,
              "resident", totalResidents, "pet", totalPets, "wild", totalWild,
              "casesWithResident", casesWithResident,
              "focusHits", totalFocusHits, "headHits", totalHeadHits, "bothHits", totalBothHits,
              "syntheticIndoorVsFront OK")
        Study.require(totalFocusHits == 0 && totalHeadHits == 0 && totalBothHits == 0,
                      "building-audit found occluded sightlines: focus=\(totalFocusHits) head=\(totalHeadHits) both=\(totalBothHits)")
        Study.require(casesWithResident == totalCases,
                      "expected resident selection in all populated audit cases: \(casesWithResident)/\(totalCases)")
    }

    static func measure() throws {
        checkResolution()
        var args=Array(CommandLine.arguments.dropFirst())
        if args.contains("--building-audit") || args.contains("--renewal-audit") {
            let fullHz = args.contains("--full-hz")
            let lives = args.contains("--lives")
            try runBuildingAudit(fullHz: fullHz, housing: lives || args.contains("--renewal-audit"), lives: lives)
            return
        }
        var seed:UInt64=81
        if let i=args.firstIndex(of:"--seed") {
            Study.require(i+1<args.count,"missing --seed value")
            seed=Study.value(UInt64(args[i+1]),"unsigned seed")
            args.removeSubrange(i...i+1)
        }
        let flags=Set(["--north","--portrait","--reduce","--night","--brief","--stills","--natural","--settled","--year","--housing","--lives","--views","--4k","--5k","--timing","--shared-views","--obstructed-views","--cycle-probe","--building-check"])
        Study.require(args.allSatisfy { flags.contains($0) }, "unknown option")
        let buildingCheck=args.contains("--building-check")
        Study.require(!(buildingCheck && args.contains("--timing")),"do not mix --building-check with --timing")
        let storeStills=args.contains("--stills")
        if storeStills {
            Study.require(!FileManager.default.fileExists(atPath:"stills"), "start in a folder without stills")
            try FileManager.default.createDirectory(atPath:"stills",withIntermediateDirectories:false)
        }
        let portrait=args.contains("--portrait"), north=args.contains("--north")
        let reduced=portrait || args.contains("--reduce")
        let large=args.contains("--5k"),uhd=args.contains("--4k")
        Study.require(!(large && uhd),"select one resolution")
        let width=large ? 5120:uhd ? 3840:1920,height=large ? 2880:uhd ? 2160:1080
        // Retain the legacy 607 × 1080 comparison unless a new size is requested.
        let backing=portrait ? (large || uhd ? CGSize(width:height,height:width):CGSize(width:607,height:1080)):
            CGSize(width:width,height:height)
        let size=Study.value(SceneryResolution.drawable(backing))
        let w=Int(size.width),h=Int(size.height)
        let views=args.contains("--views"),timing=args.contains("--timing"),cycleProbe=args.contains("--cycle-probe")
        Study.require(!timing || (!views && !cycleProbe && !args.contains("--brief")),"timing runs the full route")
        let frames=views ? 35:cycleProbe ? 144*4:args.contains("--brief") ? 40:timing ? 18*40-1:216*20
        print("drawable",w,h)
        var gpu=[Double](),wall=[Double]()
        let tick=args.contains("--night") ? 1_180:488
        let assets=Study.value(satoyamaBundle.resourceURL).appendingPathComponent("Assets")
        for name in ["Scene.msl","Current.msl","Instances.msl","Groom.msl","Soil.msl","Pools.msl","Meadow.msl","Underground.msl","policy.json","HiroshimaSpecies.json","HakodateSpecies.json"] {
            Study.require(FileManager.default.isReadableFile(atPath:assets.appendingPathComponent(name).path),
                          "missing asset \(name)")
        }
        let device=Study.value(MTLCreateSystemDefaultDevice(),"Metal required")
        let pixels=try PixelProbe(device)
        let scene=SatoyamaSaver(width:portrait ? 540:960,height:portrait ? 960:540)
        let renderer=try Renderer(device)
        renderer.showScale=false
        let region=Region.japan(north)
        var setting=Setting()
        setting.coastline=true
        setting.terrain=north ? 2:1
        setting.latitude=region.lat
        setting.climate=region.climate
        let calendar=args.contains("--natural") || args.contains("--settled") || args.contains("--year")
        if calendar {
            let date=Date(timeIntervalSince1970:1_797_224_400+(args.contains("--night") ? 7*3600:0))
            setting.origin=CivilOrigin(date,TimeZone(secondsFromGMT:32400)!)
        }
        var world=World(seed:seed,setting:setting)
        let lives=args.contains("--lives")
        if lives || args.contains("--housing") {enableHousing(&world,lives:lives)}
        if args.contains("--year") || args.contains("--settled") {
            world.season?.span=Season.pulse
            for _ in 0..<((args.contains("--year") ? 382:70)*80) {world.step()}
            world.season?.span=1
        }
        for _ in 0..<tick {world.step()}
        let sharedViews=args.contains("--shared-views")
        let obstructedViews=args.contains("--obstructed-views")
        Study.require(!(sharedViews && obstructedViews),"select one custom viewpoint mode")
        var scenery=Scenery(world,region)
        if sharedViews {
            scenery.viewpoints=[
                TourPose(center:V(0,1.2,-0.8),yaw:0.0,pitch:0.36,radius:8.8),
                TourPose(center:V(8.0,1.35,4.0),yaw:2.96,pitch:0.48,radius:5.25),
                TourPose(center:V(-11.04,1.658,-48.73),yaw:0.583,pitch:0.219,radius:9.53)
            ]
        } else if obstructedViews {
            // Mix: (0) target buried inside an existing building -> standard fallback 0,
            //      (1) foliage-buried farm V(8,1.2,5) yaw=-0.42 pitch=0.44 r=11.5 -> near-target clear alternative,
            //      (2) NaN invalid pose -> standard fallback 1.
            let builtLot=world.lots.indices.first{[.home,.shop,.mill,.flat,.tower].contains(world.lots[$0].use)} ?? 0
            let lotPos=world.site(builtLot)
            scenery.viewpoints=[
                TourPose(center:V(lotPos.x,2.0,lotPos.y),yaw:0.0,pitch:0.12,radius:2.2),
                TourPose(center:V(8.0,1.2,5.0),yaw:-0.42,pitch:0.44,radius:11.5),
                TourPose(center:V(.nan,1,0),yaw:0,pitch:0.3,radius:10)
            ]
        }
        let data=Study.value(scenery.encoded(),"missing fixture")
        let record=try PropertyListDecoder().decode(Scenery.self,from:data)
        let preview=Study.value(record.scene(),"scenery restore")
        if lives {checkLifePreview(world,record,preview)}
        Study.require(preview.clockLabel==world.clockLabel && preview.day==world.day)
        Study.require(preview.hasBridge==world.hasBridge && preview.isWilderness==world.isWilderness)
        Study.require(preview.season?.camp==world.season?.camp && preview.population==world.population)
        Study.require(preview.lots.map{$0.key}==world.lots.map{$0.key})
        Study.require(preview.season?.housingVersion==world.season?.housingVersion)
        Study.require(preview.lots.map(\.homeStyle)==world.lots.map(\.homeStyle))
        Study.require(preview.lots.map(\.renewal)==world.lots.map(\.renewal))
        if calendar {Study.require(record.setting?.origin?.midnight==0)}
        if args.contains("--natural") {Study.require(world.isWilderness && world.people.isEmpty)}
        print("calendar",world.clockLabel,world.day,world.settlement,world.population,world.lots.map{$0.key})
        Study.require(scene.load(data,reduced:reduced,renderer:renderer),"invalid scenery")
        print("fixture",north ? "north":"south",tick,world.people.count,world.ecology.animals.count,
              "reduced",reduced,"bytes",data.count,"views",record.viewpoints?.count ?? 0)
        let desc=MTLTextureDescriptor.texture2DDescriptor(pixelFormat:.bgra8Unorm,
                                                           width:w,height:h,mipmapped:false)
        desc.storageMode = .private
        desc.usage = [.renderTarget,.shaderRead]
        let out=Study.value(device.makeTexture(descriptor:desc))
        let images=storeStills ? CIContext(mtlDevice:device):nil
        // Independent of camera selection. Sample the actual moving car
        // bounds at render time and count clips along each near sightline.
        let road=Paving.Layout(preview).map(Paving.Plan.init)
        let active=(0..<14).filter{preview.era==4 && road?.permitsCar($0) != false}
        let buildingCollider=buildingCheck ? BuildingMeshCollider(preview):nil
        var nearFrames=0,inside=0,blocked=0
        var bTrack=0,bRes=0,bPet=0,bWild=0,bFocusHits=0,bHeadHits=0,bBothHits=0
        // Include the boundary at the end to measure the last hold exactly.
        for i in 0...frames {
            // Yield between submissions. Logical sample times are fixed, so the
            // test can run at low priority without measuring desktop cadence.
            if i>0 {Thread.sleep(forTimeInterval:0.020)}
            autoreleasepool {
                let time=views ? Double(i)*6:cycleProbe ? Double(i)*0.25:timing ? Double(i)*0.3:Double(i)/20
                let start=ProcessInfo.processInfo.systemUptime
                let cmd=Study.value(scene.encode(renderer,out,seconds:time))
                let c=renderer.camera
                if c.radius<14 && !active.isEmpty {
                    nearFrames+=1
                    let t=preview.seconds+(renderer.fraction-1)*0.1
                    for lane in active {
                        let car=Car(lane,t)
                        let origin=c.eye-V(car.p.x,1.36,car.p.y)
                        if abs(origin.z)>c.radius+0.83 || abs(origin.x)>c.radius+1.72 {continue}
                        for step in 0...64 {
                            let q=origin+(c.center-c.eye)*(Float(step)/64)
                            if abs(q.x)<1.72 && abs(q.y)<0.765 && abs(q.z)<0.83 {
                                if step==0 {inside+=1}
                                blocked+=1
                                break
                            }
                        }
                    }
                }
                if let buildingCollider,let target=scene.activeTrackingTarget,!scene.currentShotSummary.custom {
                    bTrack+=1
                    if target.species==0 {bRes+=1}
                    else if target.species>0 {bPet+=1}
                    else {bWild+=1}
                    let fHit=buildingCollider.firstHit(from:c.eye,to:target.torso)
                    let hHit=buildingCollider.firstHit(from:c.eye,to:target.head)
                    if fHit != nil {bFocusHits+=1}
                    if hHit != nil {bHeadHits+=1}
                    if fHit != nil && hHit != nil {
                        bBothHits+=1
                        if bBothHits<=5 {
                            print("BUILDING_HIT t",time,"sp",target.species,"idx",target.index,"lot",fHit!.lot,"mat",fHit!.mat,"dist",fHit!.dist,hHit!.dist)
                        }
                    }
                }
                if !views && !timing {pixels.encode(out,on:cmd,at:time)}
                cmd.commit()
                cmd.waitUntilCompleted()
                Study.require(cmd.status == .completed, "GPU command failed")
                if timing {
                    wall.append(1000*(ProcessInfo.processInfo.systemUptime-start))
                    gpu.append(1000*(cmd.gpuEndTime-cmd.gpuStartTime))
                }
                let stride=views ? 2:cycleProbe ? 48:timing ? 40:240
                if let images, i%stride==stride/2 || (frames==40 && i==20) {
                    let space=Study.value(CGColorSpace(name:CGColorSpace.sRGB))
                    let image=Study.value(CIImage(mtlTexture:out, options:[.colorSpace:space])).oriented(.downMirrored)
                    let url=URL(fileURLWithPath:"stills/shot-\(i/stride).png")
                    Study.run {try images.writePNGRepresentation(of:image,to:url,format:.RGBA8,colorSpace:space)}
                }
                if i%240==0 {print("sample seconds",time);fflush(stdout)}
            }
        }
        if !active.isEmpty {
            print("cars",active.count,"near frames",nearFrames,"lens inside",inside,"sightline hits",blocked)
            Study.require(inside==0 && blocked==0,"camera crossed a car")
        }
        if buildingCheck {
            print("buildings tracking",bTrack,"resident",bRes,"pet",bPet,"wild",bWild,
                  "focusHits",bFocusHits,"headHits",bHeadHits,"bothHits",bBothHits)
            Study.require(bFocusHits==0 && bHeadHits==0 && bBothHits==0,"building occluded tracked subject")
        }
        if timing {
            for (label,samples) in [("gpu-ms",gpu),("encode+complete-ms",wall)] {
                let ordered=samples.sorted(),n=ordered.count-1
                print(label,"n",n+1,"p50",ordered[n/2],"p95",ordered[n*95/100],
                      "p99",ordered[n*99/100],"over-50ms",ordered.filter{$0>50}.count)
            }
        } else if !views {pixels.report(samples:frames+1)}
    }
}
