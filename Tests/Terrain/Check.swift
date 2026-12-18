// Run from repository root (macOS):
// xcrun swiftc -O -D SAVER -parse-as-library Sources/{Math,Seasons,WaterLedger,Waterworks,WaterworksMesh,Traits,Council,Conversation,Walkway,Stroll,Kin,Generations,Relief,Policy,Drinking,Streets,World,Geography,Environment,Community,Divergence,Ecology,Sparrow,SparrowNest,NestMesh,Archive,MovieTimeline,ViewpointTour,Paving,Footpaths,StudyCheck,Geometry,Basin,Details,Nature,Diorama,Coast,Headland,Shelf,BayFloor,KelpBed,BayFish,EagleRay,Meadow,Scaffold,HoneyCap,Bellis,Tepal,Nectar,Swallowtail,Gastropod,Decapod,StripedSnake,Lacertid,Terrapin,Odonate,Anura,FieldGlass,Sika,Rhinarium,Strand,FacialGrowth,Lapping,Balcony,Veranda,Frontage,Raceme,Wisteria,RoofPlant,RoofPark,Roof,Apartment,RiverMeadow,Shimizu,Grading,RoadLantern,RoadBed,Wiper,Flatbed,Cabin,Fascia,Coachwork,RoadWheel,PanelShop,Incisors,CloseLook,Branchwork,Roadside,Trefoil,RainPool,Topsoil,PawPads,Pant,Visibility,Notions,Footwear,Cooper,Pottery,PortraitLens,Boathouse,Fishery,Pier,Launch,Rigging,Shipwright,Crossing,Gull,Bough,RiverPlume,Rookery,Pinions,Riverside,FieldMarks,Coverts,Lepidoptera,Nocturne,Pipistrelle,Kasa,TimberBridge,Granite,Blossom,Sward,Bark,Evergreen,Canopy,Facades,Engawa,Kawara,Egret,Orbit,Groom,RiverLife,Current,Construction,Woodland,Ambience,Anatomy,Architecture,Atlas,AvianSkeleton,Birds,Butterflies,CompanionCoat,CompanionFace,Cloth,Tableware,ConversationPose,Disasters,Effects,Expression,Garden,Leaves,Life,Neckline,Passer,Plumage,Render,Scenery,Skeleton,Species,Town,Underground,Wildlife}.swift Saver/SatoyamaSaver.swift Tests/Terrain/Check.swift -o .build/terrain-check && .build/terrain-check

import Foundation
import Metal
import simd

@main struct TerrainCheck {
    static func main() {
        Study.run { try verifyAll() }
    }

    static func verifyAll() throws {
        verifyRoadCoverageAndSlope()
        verifyMountainAndRoadGrounding()
        verifyHamletFieldsAndHouses()
        verifyMountainTreesAndGrove()
        verifyPerimeterAndBeachMask()
        try verifyMetalShaders()
        print("TERRAIN_CHECK OK")
    }

    static func verifyRoadCoverageAndSlope() {
        for (idx, length) in Trail.lengths.enumerated() {
            let end = Float(Basin.roadEnd(idx))
            Study.require(end >= length + 4, "road \(idx) end \(end) must cover commute length \(length)")
        }
        var maxRoad0Slope: Float = 0
        for k in 38...Basin.roadEnd(0) {
            let p = Trail.path(0, Float(k))
            maxRoad0Slope = max(maxRoad0Slope, Basin.slope(p))
        }
        Study.require(maxRoad0Slope < 0.22, "west road climbs too steeply: \(maxRoad0Slope)")
        print("roads: OK (road0 maxSlope=\(String(format: "%.3f", maxRoad0Slope)), end=\(Basin.roadEnd(0)))")
    }

    static func verifyMountainAndRoadGrounding() {
        let m = Mesh(instanced: true)
        m.mountain(trails: true)

        var roadVerts = 0
        var minRoadClear: Float = 1e6
        var maxRoadClear: Float = -1e6
        var lampCount = 0
        var maxLampSlope: Float = 0
        var minWestLampX: Float = 1e6
        var maxSeamErr: Float = 0
        var seamVerts = 0

        for v in m.v {
            let mat = Int(v.n.w + 0.5)
            let p = P(v.p.x, v.p.z)
            if mat == 29 {
                roadVerts += 1
                // Check road surface vertices (acrossAbs <= 1.0); outer grassy verge skirts tuck below terrain.
                if v.c.x <= 1.0 && max(abs(p.x), abs(p.y)) > 36.2 {
                    let clear = v.p.y - Basin.meshHeight(p)
                    minRoadClear = min(minRoadClear, clear)
                    maxRoadClear = max(maxRoadClear, v.p.y - Basin.surfaceY(p))
                }
            } else if mat == 6 {
                lampCount += 1
                maxLampSlope = max(maxLampSlope, Basin.slope(p))
                if p.x < 0 { minWestLampX = min(minWestLampX, p.x) }
            } else if mat == 27 {
                let border = max(abs(p.x), abs(p.y))
                if abs(border - 36) < 0.01 {
                    seamVerts += 1
                    maxSeamErr = max(maxSeamErr, abs(v.p.y - beach(p)))
                }
            }
        }
        // Verify all 4 rim corner collars (±36..±40) are covered by watertight triangles.
        for sx: Float in [-1, 1] {
            for sz: Float in [-1, 1] {
                let probe = P(sx * 38.5, sz * 38.5)
                var covered = false
                for t in stride(from: 0, to: m.i.count, by: 3) {
                    let a = m.v[Int(m.i[t])], b = m.v[Int(m.i[t + 1])], c = m.v[Int(m.i[t + 2])]
                    if Int(a.n.w + 0.5) != 27 { continue }
                    let p0 = P(a.p.x, a.p.z), p1 = P(b.p.x, b.p.z), p2 = P(c.p.x, c.p.z)
                    if max(max(p0.x, p1.x), p2.x) < probe.x || min(min(p0.x, p1.x), p2.x) > probe.x { continue }
                    if max(max(p0.y, p1.y), p2.y) < probe.y || min(min(p0.y, p1.y), p2.y) > probe.y { continue }
                    let d1 = (probe.x - p1.x) * (p0.y - p1.y) - (p0.x - p1.x) * (probe.y - p1.y)
                    let d2 = (probe.x - p2.x) * (p1.y - p2.y) - (p1.x - p2.x) * (probe.y - p2.y)
                    let d3 = (probe.x - p0.x) * (p2.y - p0.y) - (p2.x - p0.x) * (probe.y - p0.y)
                    let hasNeg = (d1 < 0) || (d2 < 0) || (d3 < 0)
                    let hasPos = (d1 > 0) || (d2 > 0) || (d3 > 0)
                    if !(hasNeg && hasPos) { covered = true; break }
                }
                Study.require(covered, "missing stitch rim corner triangle at \(probe)")
            }
        }
        Study.require(roadVerts > 1000, "expected basin road vertices")
        Study.require(minRoadClear >= 0.08, "road vertex buried too low above mountain mesh: \(minRoadClear)")
        Study.require(maxRoadClear <= 0.22, "road vertex floating too high: \(maxRoadClear)")
        // Verify road never sinks below the 0.2 m village berm crest across k=29..38.
        var minBermClear: Float = 1e6
        for t in stride(from: 0, to: m.i.count, by: 3) {
            let a = m.v[Int(m.i[t])], b = m.v[Int(m.i[t + 1])], c = m.v[Int(m.i[t + 2])]
            if Int(a.n.w + 0.5) != 29 || a.c.x > 1.0 || b.c.x > 1.0 || c.c.x > 1.0 { continue }
            let mid3 = (a.p.xyz + b.p.xyz + c.p.xyz) / 3
            let mid2 = P(mid3.x, mid3.z)
            if max(abs(mid2.x), abs(mid2.y)) <= 38.0 {
                let clear = mid3.y - Basin.surfaceY(mid2)
                minBermClear = min(minBermClear, clear)
            }
        }
        Study.require(minBermClear >= 0.025, "road clips into village berm crest: minBermClear=\(minBermClear)")
        Study.require(lampCount > 0, "expected trail lanterns")
        Study.require(maxLampSlope < 0.35, "lantern placed on steep slope: \(maxLampSlope)")
        Study.require(minWestLampX >= -206, "west lantern extends onto volcano flank: x=\(minWestLampX)")
        Study.require(seamVerts >= 720, "expected stitched rim vertices at ±36, got \(seamVerts)")
        Study.require(maxSeamErr < 0.002, "playable rim height mismatch: \(maxSeamErr)")
        print("mountain: OK (roadClear=[\(String(format: "%.3f", minRoadClear)),\(String(format: "%.3f", maxRoadClear))], bermClear=\(String(format: "%.3f", minBermClear)), lamps=\(lampCount) maxLampSlope=\(String(format: "%.3f", maxLampSlope)) minWestX=\(String(format: "%.1f", minWestLampX)), rimErr=\(String(format: "%.5f", maxSeamErr)))")
    }

    static func verifyHamletFieldsAndHouses() {
        var totalFieldTris = 0
        var minFieldClear: Float = 1e6
        var minRoadMargin: Float = 1e6
        var maxFieldSlope: Float = 0
        var maxFieldHeight: Float = -1e6
        var totalHouses = 0
        var hub0FieldTris = 0

        for idx in Trail.hubs.indices {
            for stage in [0, 3, 5] {
                let sites = Basin.houseSites(idx, stage)
                Study.require(!sites.isEmpty, "hub \(idx) stage \(stage) has no buildable house sites")
                totalHouses += sites.count
                for s in sites {
                    Study.require(s.maxY - s.minY <= 2.45, "house span too steep at hub \(idx): \(s.maxY - s.minY)")
                    Study.require(Basin.slope(s.p) <= 0.35, "house on cliff at hub \(idx): \(Basin.slope(s.p))")
                }

                let m = Mesh()
                m.hamlet(idx, stage, false)
                for t in stride(from: 0, to: m.i.count, by: 3) {
                    let a = m.v[Int(m.i[t])]
                    let b = m.v[Int(m.i[t + 1])]
                    let c = m.v[Int(m.i[t + 2])]
                    let mat = Int(a.n.w + 0.5)
                    // Filter to horizontal/gently-sloped field deck triangles (not vertical walls or house walls).
                    if mat == 3 && a.n.y > 0.72 && b.n.y > 0.72 && c.n.y > 0.72 {
                        let center3 = (a.p.xyz + b.p.xyz + c.p.xyz) / 3
                        let center2 = P(center3.x, center3.z)
                        // Exclude house roof/floor boxes (which sit at house footprints).
                        if sites.contains(where: { distance($0.p, center2) < 5.5 }) { continue }
                        totalFieldTris += 1
                        if idx == 0 && stage == 0 { hub0FieldTris += 1 }
                        let s = Basin.slope(center2)
                        maxFieldSlope = max(maxFieldSlope, s)
                        maxFieldHeight = max(maxFieldHeight, center3.y)
                        Study.require(s <= 0.36, "farmland triangle on steep slope at hub \(idx): \(s) at \(center2)")
                        Study.require(center3.y < 62, "farmland climbs volcano at hub \(idx): y=\(center3.y)")
                        Study.require(!(abs(center2.x) < 39 && abs(center2.y) < 39), "farmland enters playable town")
                        let clear = center3.y - Basin.meshHeight(center2)
                        minFieldClear = min(minFieldClear, clear)
                        Study.require(clear >= 0.02, "farmland z-fights mountain at hub \(idx) \(center2): clear=\(clear)")
                        // Where farmland overlaps an active road, verify the field stays strictly
                        // below the road deck (+0.118 m) so the road is never buried or broken.
                        if Basin.roadClearance(center2) < 2.2 {
                            let roadDeckMin = Basin.surfaceY(center2, lift: 0.130)
                            let margin = roadDeckMin - center3.y
                            minRoadMargin = min(minRoadMargin, margin)
                            Study.require(margin >= 0.008, "farmland buries road at hub \(idx) \(center2): margin=\(margin)")
                        }
                    }
                }
            }
        }
        Study.require(hub0FieldTris >= 120, "hub 0 should keep flat valley farmland, got \(hub0FieldTris) tris")
        print("hamlets: OK (fieldTris=\(totalFieldTris), hub0Tris=\(hub0FieldTris), minClear=\(String(format: "%.3f", minFieldClear)), minRoadMargin=\(String(format: "%.3f", minRoadMargin)), maxSlope=\(String(format: "%.3f", maxFieldSlope)), maxY=\(String(format: "%.1f", maxFieldHeight)), houses=\(totalHouses))")
    }

    static func verifyMountainTreesAndGrove() {
        let budgets = [110, 320, 720, 1450]
        for conifer in [true, false] {
            for level in 0...3 {
                let m = Mesh()
                m.mountainTree(level, conifer)
                let tris = m.i.count / 3
                Study.require(tris >= 24 && tris <= budgets[level],
                              "tree \(conifer ? "cedar" : "broadleaf") L\(level) tris=\(tris) outside [24,\(budgets[level])]")
                let minY = m.v.map { $0.p.y }.min() ?? 0
                let maxY = m.v.map { $0.p.y }.max() ?? 0
                let hasFoliage = m.v.contains { Int($0.n.w + 0.5) == 97 }
                let hasBark = m.v.contains { Int($0.n.w + 0.5) == 98 }
                Study.require(minY <= -0.35, "tree trunk not rooted deeply enough: minY=\(minY)")
                Study.require(maxY >= 0.90, "tree crown height invalid: maxY=\(maxY)")
                Study.require(hasFoliage && hasBark, "tree missing foliage(97) or bark(98)")
                // Verify crown silhouette is non-conical / multi-tiered (multiple distinct Y levels above 0.25).
                let crownY = Set(m.v.filter { Int($0.n.w + 0.5) == 97 }.map { Int(($0.p.y * 20).rounded()) })
                Study.require(crownY.count >= 5, "tree crown lacks vertical layering: \(crownY.count)")
                // Verify closed outward-CW winding (Metal front-face) for backface-culled templates.
                if !conifer || level == 0 {
                    var inward = 0
                    for t in stride(from: 0, to: m.i.count, by: 3) {
                        let a = m.v[Int(m.i[t])], b = m.v[Int(m.i[t + 1])], c = m.v[Int(m.i[t + 2])]
                        let g = cross(b.p.xyz - a.p.xyz, c.p.xyz - a.p.xyz)
                        let avgN = a.n.xyz + b.n.xyz + c.n.xyz
                        if dot(g, avgN) > 0 { inward += 1 }
                    }
                    Study.require(inward == 0, "closed tree \(conifer ? "cedar" : "broadleaf") L\(level) has \(inward) inverted faces")
                }
                print("  tree \(conifer ? "cedar" : "broadleaf") L\(level): \(tris) tris, y=[\(String(format: "%.2f", minY)),\(String(format: "%.2f", maxY))], layers=\(crownY.count)")
            }
            let rm = Mesh()
            rm.mountainTreeReflection(conifer)
            let rTris = rm.i.count / 3
            Study.require(rTris >= 8 && rTris <= 16, "reflection tree tris=\(rTris) outside [8,16]")
            var rInward = 0
            for t in stride(from: 0, to: rm.i.count, by: 3) {
                let a = rm.v[Int(rm.i[t])], b = rm.v[Int(rm.i[t + 1])], c = rm.v[Int(rm.i[t + 2])]
                if dot(cross(b.p.xyz - a.p.xyz, c.p.xyz - a.p.xyz), a.n.xyz + b.n.xyz + c.n.xyz) > 0 { rInward += 1 }
            }
            Study.require(rInward == 0, "reflection tree \(conifer ? "cedar" : "broadleaf") has \(rInward) inverted faces")
        }

        // Verify forest placement on volcano flank behind Hub 0 (formerly carved bald by 148m circle).
        var cedars = 0, broadleaves = 0, volcanoFlankTrees = 0
        for gx in -2...0 {
            for gz in -1...1 {
                let cell = Mesh(instanced: true)
                cell.grove(gx, gz, false)
                for item in cell.parts {
                    let pos = item.transform.anchor.xyz
                    let p = P(pos.x, pos.z)
                    Study.require(item.shape == .mountainCedar || item.shape == .mountainBroadleaf)
                    if item.shape == .mountainCedar { cedars += 1 } else { broadleaves += 1 }
                    Study.require(Cone.height(p) >= 0.35, "tree placed underwater at \(p)")
                    Study.require(Basin.beachFactor(p) <= 0.25, "tree placed on beach at \(p)")
                    Study.require(Basin.roadClearance(p) >= 5.0, "tree blocks trail road at \(p)")
                    Study.require(!(abs(p.x) < 41.5 && abs(p.y) < 41.5), "tree inside playable village at \(p)")
                    if p.x >= -340 && p.x <= -215 && p.y >= -20 && p.y <= 140 && Basin.slope(p) > 0.30 {
                        volcanoFlankTrees += 1
                    }
                }
            }
        }
        Study.require(cedars > 200 && broadleaves > 100, "expected mixed conifer(\(cedars)) & broadleaf(\(broadleaves)) forest")
        Study.require(volcanoFlankTrees >= 25, "expected forested volcano flank behind Hub 0, got \(volcanoFlankTrees)")
        print("grove: OK (cedars=\(cedars), broadleaves=\(broadleaves), volcanoFlankBehindHub0=\(volcanoFlankTrees))")
    }

    static func verifyPerimeterAndBeachMask() {
        for inland in [P(-50, 0), P(-50, 40), P(-100, 40), P(50, 0), P(50, 40), P(0, 50), P(0, 100)] {
            let b = Basin.beachFactor(inland)
            Study.require(b < 0.01, "inland plain \(inland) wrongly shaded as beach: \(b)")
        }
        for shore in [P(-50, -35), P(0, -35), P(50, -35), P(-100, -56)] {
            let b = Basin.beachFactor(shore)
            Study.require(b > 0.75, "coastal shore \(shore) missing beach mask: \(b)")
        }
        print("beachMask: OK")
    }

    static func verifyMetalShaders() throws {
        guard let device = MTLCreateSystemDefaultDevice() else {
            print("metal: skipped (no Metal device)")
            return
        }
        let modules = ["Scene.msl", "Current.msl", "Instances.msl", "Underground.msl", "Soil.msl", "Pools.msl"]
        let source = try modules.map {
            try String(contentsOfFile: "Assets/" + $0, encoding: .utf8)
        }.joined(separator: "\n")
        let lib = try device.makeLibrary(source: source, options: nil)
        Study.require(lib.makeFunction(name: "sceneFS") != nil)
        Study.require(lib.makeFunction(name: "instanceVS") != nil)
        print("metal: OK (compiled \(modules.count) shader modules)")
    }
}
