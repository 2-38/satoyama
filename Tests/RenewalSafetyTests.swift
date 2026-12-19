import Foundation
import simd

func renewalSafetyTests() {
    var setting = Setting()
    setting.origin = CivilOrigin(Date(timeIntervalSince1970: 1_797_224_400), TimeZone(secondsFromGMT: 32400)!)
    var w = World(seed: 81, setting: setting)
    w.season?.camp = 0

    // Match the original sequence independently of the saved-style resolver.
    // Forcing thatch on a formerly tiled lot must still consume the lottery draw.
    var cottages = 0
    for j in w.lots.indices {
        w.lots[j] = Lot(use: .home)
        let p = w.site(j)
        var rng = w.landRandom(216 + j)
        let legacyCottage = j == 0 || rng.r() < 0.65
        let yaw = (p.y > 0 ? Float.pi : 0) + rng.r(-0.121, 0.121)
        let x = rng.r(2.18, j == 0 ? 2.49 : 2.81)
        let z = rng.r(1.81, 2.03)
        let plate = rng.r(2.29, 2.59)
        let legacy = Study.value(SparrowEaveSite.locate(in: w, lot: j))
        Study.require(legacy.isCottage == legacyCottage)
        Study.require(w.homeStyle(at: j) == (legacyCottage ? .thatch : .tile))
        if legacyCottage { cottages += 1 }
        w.lots[j].homeStyle = .thatch
        let timber = Study.value(SparrowEaveSite.locate(in: w, lot: j))
        Study.require(timber.isCottage && timber.houseYaw == yaw)
        let beam = timber.nestWorld - timber.houseBase
        Study.require(abs(abs(dot(beam, timber.right)) - 0.5 * x) < 0.00001)
        Study.require(abs(beam.y - (plate + 0.068)) < 0.00001)
        Study.require(abs(dot(beam, timber.forward) - (z + 0.140)) < 0.00001)
        w.lots[j].homeStyle = .tile
        let tiled = Study.value(SparrowEaveSite.locate(in: w, lot: j))
        Study.require(!tiled.isCottage && tiled.nestWorld == tiled.toWorld(V(5 * 0.278, 2.775, 2.706)))
        let original = legacyCottage ? timber : tiled
        Study.require(original.nestWorld == legacy.nestWorld && original.perchWorld == legacy.perchWorld)
        w.lots[j] = Lot()
    }
    Study.require(cottages > 0 && cottages < w.lots.count)

    let j = 24, p = w.site(j)
    w.season?.housingVersion = 1
    w.lots[j] = Lot(use: .home)
    w.lots[j].homeStyle = .tile
    let eave = Study.value(SparrowEaveSite.locate(in: w, lot: j))
    var nest = SparrowNest(id: 1, lot: j, mother: 2, father: 3, startedAt: 0, stageAt: 0)
    nest.progress = 1
    w.ecology.nesting = SparrowNesting(seed: w.setting.seed)
    w.ecology.nesting?.nests = [nest]
    let close = TourPose(center: (eave.nestWorld + eave.perchWorld) * 0.5 + up * 0.056,
                         yaw: eave.outwardYaw + 1.15, pitch: -0.10, radius: 0.31)
    Study.require(ViewpointOcclusion.eaveNestLot(for: close, in: w) == j)
    w.lots[j].renewal = HomeRenewal(target: .modern, days: 8, remaining: 8)
    Study.require(SparrowEaveSite.locate(in: w, lot: j) == nil)
    Study.require(ViewpointOcclusion.eaveNestLot(for: close, in: w) == nil)
    w.ecology.nesting?.nests = []
    w.lots[j].renewal?.remaining = 4
    Study.require(w.visibleHomeStyle(at: j) == .modern && HomeEnvelope(w, j) != nil)
    w.lots[j].homeStyle = .modern
    w.lots[j].renewal = nil
    Study.require(SparrowEaveSite.locate(in: w, lot: j) == nil)

    // This sightline clears a one-storey roof. It crosses the upper floor
    // when the new frame appears, even before the scaffolding comes off.
    let crossing = TourPose(center: V(p.x, 6, p.y - 6.5), yaw: 0, pitch: 0, radius: 13)
    let above = V(p.x, 6, p.y)
    w.lots[j].renewal = HomeRenewal(target: .twoStorey, days: 8, remaining: 5)
    Study.require(ViewpointOcclusion.isClear(crossing, in: w))
    Study.require(ViewpointOcclusion.isPointClearOfObstacles(above, in: w, checkCanopy: false))
    w.lots[j].renewal?.remaining = 4
    Study.require(!ViewpointOcclusion.isClear(crossing, in: w))
    Study.require(!ViewpointOcclusion.isPointClearOfObstacles(above, in: w, checkCanopy: false))
    Study.require(ViewpointOcclusion.isCenterInsideBuilding(above, in: w))
    let upper = Study.value(HomeEnvelope(w, j))
    let hit = Study.value(upper.firstHit(from: crossing.center, to: crossing.eye))
    Study.require(abs(hit - (6.5 - upper.halfZ)) < 0.00001)
    let vertical = Study.value(upper.firstHit(from: above + up * 4, to: above))
    Study.require(abs(vertical - (10 - upper.top)) < 0.00001)
    w.lots[j].homeStyle = .twoStorey
    w.lots[j].renewal = nil
    Study.require(SparrowEaveSite.locate(in: w, lot: j) == nil)
    Study.require(!ViewpointOcclusion.isClear(crossing, in: w))
    Study.require(ViewpointOcclusion.isPointClearOfObstacles(pos(w.entrance(j)) + up, in: w, checkCanopy: false))
    print("housing safety: 36 legacy beams, explicit styles, nest and roof transitions OK")
}
