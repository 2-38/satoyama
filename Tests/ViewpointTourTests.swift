import Foundation
import simd

func viewpointTourTests() throws {
    let encoder = JSONEncoder()
    encoder.outputFormatting = .sortedKeys

    let coastRegion = Region.japan(false)
    var bayArchive = Archive(
        seed: 81,
        setting: Setting(coastline: true, latitude: coastRegion.lat, climate: coastRegion.climate, terrain: 1),
        region: coastRegion
    )
    for _ in 0..<488 { bayArchive.forward() }
    let world = bayArchive.world
    let worldBefore = try encoder.encode(world)
    let archiveBefore = try encoder.encode(bayArchive)

    let poseA = ViewpointPose(center: V(0, 1.2, -0.8), yaw: 0.0, pitch: 0.36, radius: 8.8)
    let poseB = ViewpointPose(center: V(8.0, 1.35, 4.0), yaw: 2.96, pitch: 0.48, radius: 5.25)
    let poseC = ViewpointPose(center: V(-11.04, 1.658, -48.73), yaw: 0.583, pitch: 0.219, radius: 9.53)
    let poseD = ViewpointPose(center: V(-3.0, 3.0, 1.0), yaw: -0.58, pitch: 0.81, radius: 48.0)

    // 1. Tour stop selection (1..3 max, ordered) and default-OFF saver sharing.
    var book = ViewpointBook()
    guard case .added(_, let bmA) = book.register(poseA, name: "橋のそば", in: world),
          case .added(_, let bmB) = book.register(poseB, name: "畑のそば", in: world),
          case .added(_, let bmC) = book.register(poseC, name: "港のあたり", in: world),
          case .added(_, let bmD) = book.register(poseD, name: "湾の全景", in: world) else {
        Study.fail("failed to register test bookmarks")
    }
    Study.require(book.tourIDs.isEmpty && !book.shareTourWithSaver, "tour and sharing must default empty/OFF")
    Study.require(!book.setShareTourWithSaver(true), "sharing must refuse ON when no tour stops selected")

    Study.require(book.toggleTourStop(at: 2) == .added(order: 0)) // C
    Study.require(book.toggleTourStop(at: 0) == .added(order: 1)) // A
    Study.require(book.toggleTourStop(at: 1) == .added(order: 2)) // B
    Study.require(book.toggleTourStop(at: 3) == .full(limit: 3), "must cap tour at 3 stops")
    Study.require(book.tourIDs == [bmC.id, bmA.id, bmB.id], "tour order must match user selection order")
    Study.require(book.tourBookmarks().map(\.name) == ["港のあたり", "橋のそば", "畑のそば"])
    Study.require(book.setShareTourWithSaver(true) && book.shareTourWithSaver)

    // Removing middle stop compacts order without shuffling remaining stops.
    Study.require(book.toggleTourStop(at: 0) == .removed)
    Study.require(book.tourIDs == [bmC.id, bmB.id] && book.shareTourWithSaver)
    Study.require(book.toggleTourStop(at: 3) == .added(order: 2))
    Study.require(book.tourIDs == [bmC.id, bmB.id, bmD.id])

    // Deleting a bookmark removes it from tourIDs cleanly.
    _ = book.remove(at: 1) // remove B
    Study.require(book.tourIDs == [bmC.id, bmD.id] && book.shareTourWithSaver)

    // Clearing tour selection turns off sharing cleanly.
    book.clearTourSelection()
    Study.require(book.tourIDs.isEmpty && !book.shareTourWithSaver)

    // 2. Undo/Redo stack invariants: explicit share OFF never resurrected, unrelated tour reorder never unwound.
    var stack = ViewpointEditStack()
    var workBook = ViewpointBook()
    guard case .added(_, let wA) = workBook.register(poseA, name: "地点A", in: world),
          case .added(_, let wB) = workBook.register(poseB, name: "地点B", in: world),
          case .added(_, let wC) = workBook.register(poseC, name: "地点C", in: world) else {
        Study.fail("setup workBook failed")
    }
    _ = workBook.toggleTourStop(at: 0) // [A]
    _ = workBook.toggleTourStop(at: 1) // [A, B]
    stack.markTourSelectionChanged()
    _ = workBook.setShareTourWithSaver(true)
    Study.require(workBook.shareTourWithSaver)

    // 2a. Share ON -> Rename A -> Explicitly Share OFF -> Undo & Redo must NEVER resurrect sharing!
    let beforeRename = workBook.snapshot
    _ = workBook.rename(at: 0, to: "改名A")
    let afterRename = workBook.snapshot
    stack.record(kind: .rename, before: beforeRename, after: afterRename)
    Study.require(stack.nextUndo?.kind.undoMenuTitle == "視点名の変更を取り消す")
    Study.require(workBook.setShareTourWithSaver(false) == false)

    let undoRenameTarget = Study.value(stack.commitUndo())
        .resolvedUndoTarget(from: workBook.snapshot, currentTourGeneration: stack.tourSelectionGeneration)
    workBook.applySnapshot(undoRenameTarget)
    Study.require(workBook.bookmarks[0].name == "地点A", "undo must restore name")
    Study.require(!workBook.shareTourWithSaver, "undo after explicit share OFF must NOT re-enable sharing")
    Study.require(workBook.tourIDs == [wA.id, wB.id])

    let redoRenameTarget = Study.value(stack.commitRedo())
        .resolvedRedoTarget(from: workBook.snapshot, currentTourGeneration: stack.tourSelectionGeneration)
    workBook.applySnapshot(redoRenameTarget)
    Study.require(workBook.bookmarks[0].name == "改名A")
    Study.require(!workBook.shareTourWithSaver, "redo after explicit share OFF must NOT re-enable sharing")

    // 2b. Share ON -> Delete B -> Explicitly Share OFF -> Undo Delete restores B & order but NOT sharing!
    _ = workBook.setShareTourWithSaver(true)
    let beforeDeleteB = workBook.snapshot
    _ = workBook.remove(at: 1) // deletes B -> tourIDs becomes [A], share still true
    let afterDeleteB = workBook.snapshot
    Study.require(afterDeleteB.tourIDs == [wA.id] && afterDeleteB.shareTourWithSaver)
    stack.record(kind: .remove, before: beforeDeleteB, after: afterDeleteB)
    _ = workBook.setShareTourWithSaver(false) // explicit OFF!

    let undoDelTarget = Study.value(stack.commitUndo())
        .resolvedUndoTarget(from: workBook.snapshot, currentTourGeneration: stack.tourSelectionGeneration)
    workBook.applySnapshot(undoDelTarget)
    Study.require(workBook.bookmarks.count == 3 && workBook.bookmarks[1].id == wB.id)
    Study.require(workBook.tourIDs == [wA.id, wB.id], "same tour generation restores deleted stop position")
    Study.require(!workBook.shareTourWithSaver, "undo delete after explicit share OFF must NOT resurrect sharing")

    // 2c. Tour order changed AFTER an unrelated edit -> Undo must NOT rewind newer tour order!
    let beforeOverwrite = workBook.snapshot
    _ = workBook.update(at: 0, pose: poseD, in: world)
    stack.record(kind: .overwrite, before: beforeOverwrite, after: workBook.snapshot)
    // User explicitly reorders tour to [C, A]
    workBook.clearTourSelection()
    _ = workBook.toggleTourStop(at: 2) // C
    _ = workBook.toggleTourStop(at: 0) // A
    stack.markTourSelectionChanged()
    Study.require(workBook.tourIDs == [wC.id, wA.id])

    let undoOvTarget = Study.value(stack.commitUndo())
        .resolvedUndoTarget(from: workBook.snapshot, currentTourGeneration: stack.tourSelectionGeneration)
    workBook.applySnapshot(undoOvTarget)
    Study.require(workBook.bookmarks[0].pose.isNearlyEqual(poseA), "overwrite undo restores pose")
    Study.require(workBook.tourIDs == [wC.id, wA.id], "unrelated overwrite undo must NOT rewind newer tour order")

    // 2d. Register D -> add D to tour -> Undo Register D -> drops D cleanly from tourIDs without dangling UUID!
    let beforeRegD = workBook.snapshot
    guard case .added(let idxD, let wD) = workBook.register(poseD, name: "地点D", in: world) else {
        Study.fail("register D failed")
    }
    stack.record(kind: .register, before: beforeRegD, after: workBook.snapshot)
    _ = workBook.toggleTourStop(at: idxD) // [C, A, D]
    stack.markTourSelectionChanged()
    Study.require(workBook.tourIDs == [wC.id, wA.id, wD.id])

    let undoRegTarget = Study.value(stack.commitUndo())
        .resolvedUndoTarget(from: workBook.snapshot, currentTourGeneration: stack.tourSelectionGeneration)
    workBook.applySnapshot(undoRegTarget)
    Study.require(workBook.bookmarks.count == 3 && !workBook.bookmarks.contains(where: { $0.id == wD.id }))
    Study.require(workBook.tourIDs == [wC.id, wA.id], "undo register must drop removed ID while preserving [C, A]")

    // 2e. All 5 edit kinds have specific Japanese HIG titles.
    for (kind, uTitle, rTitle) in [
        (ViewpointEditKind.register, "視点の登録を取り消す", "視点の登録をやり直す"),
        (.overwrite, "視点の上書きを取り消す", "視点の上書きをやり直す"),
        (.rename, "視点名の変更を取り消す", "視点名の変更をやり直す"),
        (.remove, "視点の削除を取り消す", "視点の削除をやり直す"),
        (.removeAll, "視点の全削除を取り消す", "視点の全削除をやり直す")
    ] {
        Study.require(kind.undoMenuTitle == uTitle && kind.redoMenuTitle == rTitle)
    }

    // 3. Persistence round-trip, legacy v1 compatibility, and corrupt tourIDs sanitization.
    let root = FileManager.default.temporaryDirectory
        .appendingPathComponent("satoyama-vptour-test-" + UUID().uuidString, isDirectory: true)
    defer { try? FileManager.default.removeItem(at: root) }
    let store = ViewpointStore(directory: root.appendingPathComponent("Viewpoints", isDirectory: true))

    _ = workBook.setShareTourWithSaver(true)
    let savedSnap = workBook.snapshot
    Study.require(store.save(savedSnap, for: bayArchive))
    let loadedSnap = store.loadState(for: bayArchive)
    Study.require(loadedSnap == savedSnap, "round-trip snapshot must match bookmarks, tourIDs, and share flag")

    // Legacy v1 file (no tourIDs / shareTourWithSaver keys) decodes cleanly with tour=[], share=false.
    let legacyArchive = Archive(seed: 13)
    let legacyFile = ViewpointFile(
        format: 1,
        worldID: legacyArchive.id,
        origin: legacyArchive.origin,
        volcano: legacyArchive.world.setting.volcano,
        coastline: legacyArchive.world.setting.coastline,
        regionName: legacyArchive.region?.name,
        bookmarks: [ViewpointBookmark(id: UUID(), name: "旧視点", pose: poseA, createdAt: Date())],
        tourIDs: nil,
        shareTourWithSaver: nil
    )
    let plistEnc = PropertyListEncoder()
    plistEnc.outputFormat = .binary
    try plistEnc.encode(legacyFile).write(to: Study.value(store.fileURL(for: legacyArchive.id)), options: .atomic)
    let legacyLoaded = store.loadState(for: legacyArchive)
    Study.require(legacyLoaded.bookmarks.count == 1 && legacyLoaded.tourIDs.isEmpty && !legacyLoaded.shareTourWithSaver)

    // Corrupt tourIDs (dangling UUIDs, duplicates, >3) are sanitized cleanly on load.
    let bogusID = UUID()
    let dirtyFile = ViewpointFile(
        format: 1,
        worldID: bayArchive.id,
        origin: bayArchive.origin,
        volcano: bayArchive.world.setting.volcano,
        coastline: bayArchive.world.setting.coastline,
        regionName: bayArchive.region?.name,
        bookmarks: workBook.bookmarks,
        tourIDs: [bogusID, wC.id, wC.id, wA.id, wB.id, UUID()],
        shareTourWithSaver: true
    )
    try plistEnc.encode(dirtyFile).write(to: Study.value(store.fileURL(for: bayArchive.id)), options: .atomic)
    let cleanedLoaded = store.loadState(for: bayArchive)
    Study.require(cleanedLoaded.tourIDs == [wC.id, wA.id, wB.id] && cleanedLoaded.shareTourWithSaver)

    // 4. SceneryTourSchedule interleaving across K = 0, 1, 2, 3.
    for shotIdx in 0..<27 {
        Study.require(SceneryTourSchedule.slot(forShotIndex: shotIdx, customCount: 0) == .standard(pass: shotIdx / 9, kind: shotIdx % 9))
    }
    for k in 1...3 {
        let cycle = 9 + k
        var stdSeen = [Int]()
        var customSeen = [Int]()
        var lastKind = -1
        for i in 0..<cycle {
            switch SceneryTourSchedule.slot(forShotIndex: i, customCount: k) {
            case .standard(let pass, let kind):
                Study.require(pass == 0)
                stdSeen.append(kind)
                lastKind = kind
            case .custom(let pass, let order, let fallback):
                Study.require(pass == 0)
                Study.require(fallback != lastKind, "fallback must not duplicate preceding standard shot")
                customSeen.append(order)
                lastKind = -1
            }
        }
        Study.require(stdSeen == Array(0..<9), "all 9 standard shots must appear in order for k=\(k)")
        Study.require(customSeen == Array(0..<k), "all \(k) custom stops must appear in exact user order")
        // Verify second pass wraps cleanly.
        Study.require(SceneryTourSchedule.slot(forShotIndex: cycle, customCount: k) == .standard(pass: 1, kind: 0))
        Study.require(SceneryTourSchedule.slot(forShotIndex: cycle + 3, customCount: k) == .custom(pass: 1, order: 0, fallbackKind: 0))
    }

    // 5. ViewpointOcclusion: clear views, foliage canopy detection + near-target alternative,
    // close-up / panorama preservation, invalid values, buried views, and building-growth occlusion.
    Study.require(ViewpointOcclusion.isClear(poseA.tourPose, in: world), "bridge pose must be clear")
    Study.require(ViewpointOcclusion.isClear(poseB.tourPose, in: world), "clear farm pose must be clear")
    Study.require(ViewpointOcclusion.isClear(poseC.tourPose, in: world), "harbour pose must be clear")
    Study.require(ViewpointOcclusion.isClear(poseD.tourPose, in: world), "overview pose must be clear")
    // Intentional close-up (< 3.5m) near a river maple branch must NOT be falsely rejected by canopy check.
    let mapleCloseUp = TourPose(center: V(3.4, 4.2, 9.4), yaw: 0.3, pitch: 0.15, radius: 1.8)
    Study.require(ViewpointOcclusion.isClear(mapleCloseUp, in: world), "intentional branch close-up must remain clear")
    // Problematic farm pose buried inside Lot 6 / river maple crown must be detected and shifted to a clear near-target view!
    let foliageBuriedFarm = TourPose(center: V(8.0, 1.2, 5.0), yaw: -0.42, pitch: 0.44, radius: 11.5)
    Study.require(!ViewpointOcclusion.isClear(foliageBuriedFarm, in: world), "maple-buried farm pose must be detected as obstructed")
    let resolvedFarm = Study.value(ViewpointOcclusion.resolveTourPose(foliageBuriedFarm, in: world),
                                   "maple-buried farm pose must resolve to a clear near-target angle")
    Study.require(resolvedFarm.adjusted && distance(resolvedFarm.pose.center, foliageBuriedFarm.center) < 1e-4,
                  "near-target alternative must keep the target center while avoiding foliage")
    Study.require(ViewpointOcclusion.isClear(resolvedFarm.pose, in: world))
    // Clear pose resolves with adjusted == false.
    let exactFarm = Study.value(ViewpointOcclusion.resolveTourPose(poseB.tourPose, in: world))
    Study.require(!exactFarm.adjusted && distance(exactFarm.pose.center, poseB.center) < 1e-4)
    // Target buried directly inside a building resolves to nil (standard fallback).
    var buriedTargetWorld = world
    let targetLot = Study.value(buriedTargetWorld.lots.indices.first { buriedTargetWorld.lots[$0].use == .vacant })
    let targetLotSite = buriedTargetWorld.site(targetLot)
    buriedTargetWorld.lots[targetLot].use = .tower
    let towerTargetPose = TourPose(center: V(targetLotSite.x, 3.0, targetLotSite.y), yaw: 0.0, pitch: 0.3, radius: 8.0)
    Study.require(ViewpointOcclusion.resolveTourPose(towerTargetPose, in: buriedTargetWorld) == nil,
                  "target buried inside a tower must fall back to standard composition")
    Study.require(!ViewpointOcclusion.isClear(TourPose(center: V(.nan, 1, 0), yaw: 0, pitch: 0.3, radius: 10), in: world))
    Study.require(!ViewpointOcclusion.isClear(TourPose(center: V(0, 1, 0), yaw: 0, pitch: 0.3, radius: -1), in: world))
    Study.require(!ViewpointOcclusion.isClear(TourPose(center: V(0, 1, 0), yaw: 0, pitch: 0.3, radius: 0.1), in: world, minRadius: 0.45))
    Study.require(!ViewpointOcclusion.isClear(TourPose(center: V(200, 1, 0), yaw: 0, pitch: 0.3, radius: 10), in: world))
    // Eye buried underground.
    Study.require(!ViewpointOcclusion.isClear(TourPose(center: V(0, 0.2, 0), yaw: 0, pitch: -0.5, radius: 6), in: world))

    // Building growth blocking a previously clear viewpoint:
    var growingWorld = world
    let testLot = Study.value(growingWorld.lots.indices.first { growingWorld.lots[$0].use == .vacant }, "need a vacant lot")
    let lotSite = growingWorld.site(testLot)
    let acrossLotPose = TourPose(
        center: V(lotSite.x, floorY(lotSite) + 2.0, lotSite.y - 7.5),
        yaw: 0.0,
        pitch: 0.12,
        radius: 15.0
    )
    let eyeForLot = acrossLotPose.eye
    Study.require(abs(eyeForLot.x - lotSite.x) < 1.0 && eyeForLot.z > lotSite.y + 3.0)
    // Ensure clear while vacant (skip if another lot stands on eye, pick a clear sightline).
    let inLotEyePose = TourPose(
        center: V(lotSite.x, floorY(lotSite) + 2.2, lotSite.y + 8.0),
        yaw: Float.pi,
        pitch: 0.05,
        radius: 8.0
    )
    // Eye of inLotEyePose is directly on lotSite!
    Study.require(distance(P(inLotEyePose.eye.x, inLotEyePose.eye.z), lotSite) < 0.2)
    Study.require(ViewpointOcclusion.isClear(inLotEyePose, in: growingWorld), "viewpoint should be clear before building")
    growingWorld.lots[testLot].use = .tower
    Study.require(!ViewpointOcclusion.isClear(inLotEyePose, in: growingWorld), "new tower engulfing eye must be detected as obstructed")

    // Also test a building growing strictly BETWEEN eye and center.
    var midBlockWorld = World(seed: 81)
    for idx in midBlockWorld.lots.indices { midBlockWorld.lots[idx].use = .vacant }
    let blockerSite = midBlockWorld.site(0)
    let sightlinePose = TourPose(
        center: V(blockerSite.x, floorY(blockerSite) + 2.0, blockerSite.y - 6.5),
        yaw: 0.0,
        pitch: 0.10,
        radius: 13.0
    )
    Study.require(ViewpointOcclusion.isClear(sightlinePose, in: midBlockWorld), "open sightline must be clear when lots are vacant")
    midBlockWorld.lots[0].use = .home
    Study.require(!ViewpointOcclusion.isClear(sightlinePose, in: midBlockWorld), "building between eye and center must be detected as obstructed")

    // 6. Tour path evaluation: clear short flight vs long/building/foliage/close-up dissolve.
    let bridgeNearA = TourPose(center: V(0.0, 1.2, -0.8), yaw: 0.0, pitch: 0.36, radius: 8.8)
    let bridgeNearB = TourPose(center: V(-0.6, 1.2, -0.4), yaw: -0.14, pitch: 0.40, radius: 8.2)
    let bridgeNearMaple = TourPose(center: V(1.6, 1.2, 0.2), yaw: 0.22, pitch: 0.40, radius: 8.2)
    Study.require(
        ViewpointOcclusion.evaluateTourTransition(from: bridgeNearA, to: bridgeNearB, in: world) == .smoothFlight,
        "clear short unobstructed leg must use smooth flight"
    )
    for step in 1..<24 {
        let mid = ViewpointTourSession.interpolatedPose(from: bridgeNearA, to: bridgeNearB, progress: Float(step) / 24.0)
        Study.require(ViewpointOcclusion.isClear(mid, in: world), "every intermediate sample of smooth flight must be clear")
    }
    Study.require(
        ViewpointOcclusion.evaluateTourTransition(from: bridgeNearA, to: bridgeNearMaple, in: world) == .dissolve,
        "short leg clipping east-bank river maple P(3.4, 9.4) must switch to dissolve"
    )
    Study.require(
        ViewpointOcclusion.evaluateTourTransition(from: poseB.tourPose, to: poseC.tourPose, in: world) == .dissolve,
        "long Farm->Harbour leg across houses must dissolve instead of flying through roofs"
    )
    Study.require(
        ViewpointOcclusion.evaluateTourTransition(from: poseC.tourPose, to: poseA.tourPose, in: world) == .dissolve,
        "long Harbour->Bridge leg across river maples must dissolve instead of flying through leaves"
    )
    // Short leg whose straight path cuts right across a building on lot 0 (8, -5) must dissolve.
    let houseSite = world.site(0)
    let southOfHouse = TourPose(center: V(houseSite.x, 1.5, houseSite.y + 5.5), yaw: 0.0, pitch: 0.22, radius: 5.0)
    let northOfHouse = TourPose(center: V(houseSite.x, 1.5, houseSite.y - 5.5), yaw: Float.pi, pitch: 0.22, radius: 5.0)
    Study.require(
        ViewpointOcclusion.evaluateTourTransition(from: southOfHouse, to: northOfHouse, in: world) == .dissolve,
        "short leg crossing a house roof/wall must use dissolve"
    )
    // Close-up/under-eaves exit (> 6m eye jump with radius < 3.5) must dissolve.
    let closeEave = TourPose(center: V(0.0, 1.2, -0.8), yaw: 0.0, pitch: 0.25, radius: 2.0)
    Study.require(
        ViewpointOcclusion.evaluateTourTransition(from: closeEave, to: poseA.tourPose, in: world) == .dissolve,
        "close-up to mid-range jump must use dissolve"
    )
    // High overview dive to street-level stop (large eye jump across village) must dissolve.
    let overviewPose = TourPose(center: V(-3.0, 3.0, 1.0), yaw: -0.58, pitch: 0.81, radius: 52.0)
    Study.require(
        ViewpointOcclusion.evaluateTourTransition(from: overviewPose, to: poseA.tourPose, in: world) == .dissolve,
        "high overview to street-level dive must use dissolve"
    )

    // 7. ViewpointTourSession start / ordered step / dissolve / stop / resume / reconcile / reset.
    var session = ViewpointTourSession()
    let ids = [wC.id, wA.id, wB.id]
    Study.require(session.begin(tourIDs: ids, resume: false, preTourPose: poseD.tourPose, now: 100.0) == wC.id)
    Study.require(session.isRunning && session.activeOrderIndex == 0 && session.preTourPose == poseD.tourPose)
    session.beginDissolve(at: 100.0, duration: 1.0)
    Study.require((session.dissolveProgress(at: 100.5) ?? -1) > 0.4 && (session.dissolveProgress(at: 100.5) ?? 2) < 0.6)
    Study.require((session.dissolveProgress(at: 101.2) ?? 0) >= 1.0)
    session.clearDissolve()
    Study.require(session.dissolveProgress(at: 100.5) == nil)
    Study.require(session.step(now: 109.5, tourIDs: ids, reduceMotion: false) == nil)
    Study.require(session.step(now: 110.1, tourIDs: ids, reduceMotion: false) == wA.id)
    Study.require(session.activeOrderIndex == 1)
    // Reduce motion uses longer hold (12s).
    Study.require(session.step(now: 120.5, tourIDs: ids, reduceMotion: true) == nil)
    Study.require(session.step(now: 122.2, tourIDs: ids, reduceMotion: true) == wB.id)
    Study.require(session.activeOrderIndex == 2)
    // Stop and resume from stop #3 (wB).
    session.stop(keepResume: true)
    Study.require(!session.isRunning && session.canResume(in: ids) && session.resumeIndex(in: ids) == 2 && session.dissolveStartedAt == nil)
    Study.require(session.begin(tourIDs: ids, resume: true, preTourPose: nil, now: 200.0) == wB.id)
    Study.require(session.step(now: 210.1, tourIDs: ids, reduceMotion: false) == wC.id, "must wrap back to first stop")
    // Reconcile when active stop is removed stops tour cleanly.
    Study.require(session.reconcile(with: [wA.id, wB.id]) == true && !session.isRunning)
    session.reset()
    Study.require(!session.isRunning && session.preTourPose == nil && !session.canResume(in: ids) && session.dissolveStartedAt == nil)

    // 8. World & Archive immutability.
    let worldAfter = try encoder.encode(world)
    let archiveAfter = try encoder.encode(bayArchive)
    Study.require(worldAfter == worldBefore && archiveAfter == archiveBefore)

    print("viewpoint tour and undo unit tests OK")
}
