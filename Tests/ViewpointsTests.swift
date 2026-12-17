import Foundation
import simd

func viewpointsTests() throws {
    let encoder = JSONEncoder()
    encoder.outputFormatting = .sortedKeys

    func approx(_ a: ViewpointPose, _ b: ViewpointPose, tol: Float = 1e-4) -> Bool {
        distance(a.center, b.center) < tol &&
        abs(atan2(sin(a.yaw - b.yaw), cos(a.yaw - b.yaw))) < tol &&
        abs(a.pitch - b.pitch) < tol &&
        abs(a.radius - b.radius) < tol
    }

    // 1. Setup disposable normal, coastal, and volcanic worlds.
    var archive = Archive(seed: 81)
    for _ in 0..<488 { archive.forward() }
    let world = archive.world
    let worldBefore = try encoder.encode(world)
    let archiveBefore = try encoder.encode(archive)

    let coastRegion = Region.japan(false)
    let coastalArchive = Archive(
        seed: 81,
        setting: Setting(coastline: true, latitude: coastRegion.lat, climate: coastRegion.climate, terrain: 1),
        region: coastRegion
    )
    let volcanoArchive = Archive(
        seed: 81,
        setting: Setting(coastline: true, volcano: true, latitude: coastRegion.lat, climate: coastRegion.climate, terrain: 1),
        region: coastRegion
    )

    // 2. Sanitization of invalid, out-of-bounds, non-finite, and gimbal-lock cameras.
    let nanPose = ViewpointPose(center: V(.nan, 1, 0), yaw: 0, pitch: 0.3, radius: 10)
    Study.require(nanPose.sanitized(for: world) == nil, "NaN center must be rejected")
    let infPose = ViewpointPose(center: V(0, 1, 0), yaw: .infinity, pitch: 0.3, radius: 10)
    Study.require(infPose.sanitized(for: world) == nil, "Infinite yaw must be rejected")
    let negRadius = ViewpointPose(center: V(0, 1, 0), yaw: 0, pitch: 0.3, radius: -5)
    Study.require(negRadius.sanitized(for: world) == nil, "Negative radius must be rejected")
    let zeroRadius = ViewpointPose(center: V(0, 1, 0), yaw: 0, pitch: 0.3, radius: 0)
    Study.require(zeroRadius.sanitized(for: world) == nil, "Zero radius must be rejected")

    let extreme = ViewpointPose(center: V(999, -999, -999), yaw: Float.pi * 5 + 0.4, pitch: Float.pi * 0.5, radius: 9999)
    let cleanNormal = Study.value(extreme.sanitized(for: world), "extreme finite pose should clamp cleanly")
    Study.require(cleanNormal.center.x <= 36 && cleanNormal.center.z >= -36 && cleanNormal.center.y >= -6)
    Study.require(cleanNormal.radius <= 230 && cleanNormal.pitch <= 1.51 && cleanNormal.pitch >= -0.58)
    Study.require(cleanNormal.yaw >= -Float.pi && cleanNormal.yaw <= Float.pi)
    Study.require(cleanNormal.eye.y >= floorY(P(cleanNormal.eye.x, cleanNormal.eye.z)) + 0.17)

    // Coastal world allows harbour Z down to -88; volcano allows wide bounds and tall radius.
    let harbourPose = ViewpointPose(center: V(-11.04, 1.658, -48.73), yaw: 0.583, pitch: 0.219, radius: 9.53)
    let cleanHarbour = Study.value(harbourPose.sanitized(for: coastalArchive.world))
    Study.require(approx(cleanHarbour, harbourPose), "harbour viewpoint must remain intact in coastal world")
    let clampedInland = Study.value(harbourPose.sanitized(for: world))
    Study.require(clampedInland.center.z == -36, "inland world must clamp harbour Z")

    let mountainPose = ViewpointPose(center: V(-500, 180, 200), yaw: 0.23, pitch: 0.69, radius: 3920)
    let cleanMountain = Study.value(mountainPose.sanitized(for: volcanoArchive.world))
    Study.require(approx(cleanMountain, mountainPose), "volcano viewpoint must preserve wide bounds and radius")

    // Underground eye must be lifted above local ground.
    let buried = ViewpointPose(center: V(7, 0.5, 0), yaw: 0.2, pitch: -0.5, radius: 6)
    let lifted = Study.value(buried.sanitized(for: world))
    Study.require(lifted.eye.y >= floorY(P(lifted.eye.x, lifted.eye.z)) + 0.17, "buried eye must be lifted above ground")

    // Idempotence: already-valid pose returns exact same coordinates.
    let poseA = ViewpointPose(center: V(3.4, 1.35, -1.8), yaw: -0.62, pitch: 0.28, radius: 9.2)
    let poseB = ViewpointPose(center: V(8.5, 1.2, 5.1), yaw: 1.15, pitch: 0.42, radius: 6.4)
    let poseC = ViewpointPose(center: V(-6.0, 1.5, -9.0), yaw: -2.1, pitch: 0.55, radius: 14.5)
    let poseD = ViewpointPose(center: V(0, -4, 0), yaw: -0.51, pitch: 0.78, radius: 124)
    Study.require(approx(Study.value(poseA.sanitized(for: world)), poseA, tol: 1e-6))

    // 3. History navigation order: A -> B -> C -> Back -> B -> Back -> A -> Forward -> B -> jump D -> Back -> B.
    var history = ViewpointHistory()
    Study.require(!history.canGoBack && !history.canGoForward)

    // No-op jump to nearly equal pose must not push history.
    history.recordBeforeJump(from: poseA, to: poseA, in: world)
    Study.require(!history.canGoBack, "same-pose jump must not record history")

    history.recordBeforeJump(from: poseA, to: poseB, in: world)
    Study.require(history.canGoBack && !history.canGoForward)
    history.recordBeforeJump(from: poseB, to: poseC, in: world)

    let back1 = Study.value(history.stepBack(from: poseC, in: world))
    Study.require(approx(back1, poseB, tol: 1e-5), "first back must return to B")
    Study.require(history.canGoBack && history.canGoForward)

    let back2 = Study.value(history.stepBack(from: back1, in: world))
    Study.require(approx(back2, poseA, tol: 1e-5), "second back must return to A")
    Study.require(!history.canGoBack && history.canGoForward)
    Study.require(history.stepBack(from: back2, in: world) == nil)

    let fwd1 = Study.value(history.stepForward(from: back2, in: world))
    Study.require(approx(fwd1, poseB, tol: 1e-5), "forward must return to B")

    // New jump from B -> D clears forward stack (C is discarded).
    history.recordBeforeJump(from: fwd1, to: poseD, in: world)
    Study.require(!history.canGoForward, "new jump must clear forward stack")
    let backToB = Study.value(history.stepBack(from: poseD, in: world))
    Study.require(approx(backToB, poseB, tol: 1e-5), "back from D must return to B")

    // History capacity limit (40) drops oldest entries cleanly.
    history.clear()
    for i in 0..<55 {
        let p = ViewpointPose(center: V(Float(i % 10) * 2.5 - 12, 1.2, Float(i / 10) * 3.0 - 9), yaw: Float(i) * 0.17, pitch: 0.3, radius: 5 + Float(i) * 0.4)
        history.recordBeforeJump(from: p, to: nil, in: world)
    }
    Study.require(history.backStack.count == ViewpointHistory.capacity, "history must cap at \(ViewpointHistory.capacity)")

    // 4. Bookmark registration, auto-naming, duplicate guard, recall, overwrite, rename, delete, capacity limit.
    var book = ViewpointBook()
    let r1 = book.register(poseA, in: world)
    guard case .added(let idx1, let bm1) = r1 else { Study.fail("expected first bookmark added") }
    Study.require(idx1 == 0 && !bm1.name.isEmpty)
    Study.require(book.activeIndex(for: poseA, in: world) == 0)

    // Duplicate pose guard.
    let dup = book.register(poseA, in: world)
    guard case .duplicate(let dupIdx, _) = dup else { Study.fail("duplicate pose must be detected") }
    Study.require(dupIdx == 0 && book.bookmarks.count == 1)

    // Invalid pose guard.
    Study.require(book.register(nanPose, in: world) == .invalidPose)

    // Hint naming and automatic disambiguation.
    let r2 = book.register(poseB, hint: "橋のそば", in: world)
    guard case .added(_, let bm2) = r2 else { Study.fail("expected second bookmark added") }
    let r3 = book.register(poseC, hint: "橋のそば", in: world)
    guard case .added(_, let bm3) = r3 else { Study.fail("expected third bookmark added") }
    Study.require(bm2.name != bm3.name, "duplicate auto-names must be disambiguated")

    // Recall exact pose.
    let recalled = Study.value(book.recall(at: 0, in: world))
    Study.require(approx(recalled.pose, poseA, tol: 1e-6))

    // Overwrite preserves ID, order, and name while updating pose.
    let beforeOverwriteID = book.bookmarks[0].id
    let beforeOverwriteName = book.bookmarks[0].name
    let updated = Study.value(book.update(at: 0, pose: poseD, in: world))
    Study.require(updated.id == beforeOverwriteID && updated.name == beforeOverwriteName && approx(updated.pose, poseD, tol: 1e-6))
    Study.require(book.update(at: 0, pose: nanPose, in: world) == nil, "overwrite with NaN must fail safely")
    Study.require(approx(book.bookmarks[0].pose, poseD, tol: 1e-6), "failed overwrite must preserve prior pose")

    // Rename trims whitespace/control chars, caps length, rejects empty.
    Study.require(book.rename(at: 0, to: "   \n\t  ") == nil, "blank rename must fail")
    let renamed = Study.value(book.rename(at: 0, to: "  お気に入りの\n橋の上から眺めるすごく長い景色の名前テスト  "))
    Study.require(renamed.name.count <= ViewpointBookmark.maxNameLength && !renamed.name.contains("\n"))

    // Capacity limit (12) refuses 13th without data loss.
    var filled = ViewpointBook()
    for i in 0..<ViewpointBook.maxBookmarks {
        let p = ViewpointPose(center: V(Float(i) * 2.2 - 12, 1.3, Float(i % 4) * 5 - 7), yaw: Float(i) * 0.35, pitch: 0.35, radius: 6 + Float(i))
        guard case .added = filled.register(p, in: world) else { Study.fail("slot \(i) must register") }
    }
    Study.require(filled.isFull)
    let extra = ViewpointPose(center: V(22, 2, 22), yaw: 0.9, pitch: 0.4, radius: 15)
    Study.require(filled.register(extra, in: world) == .full(limit: ViewpointBook.maxBookmarks))
    Study.require(filled.bookmarks.count == ViewpointBook.maxBookmarks)

    // Delete single frees a slot; removeAll clears all.
    let deleted = Study.value(filled.remove(at: 3))
    Study.require(filled.bookmarks.count == ViewpointBook.maxBookmarks - 1 && !filled.bookmarks.contains(where: { $0.id == deleted.id }))
    guard case .added = filled.register(extra, in: world) else { Study.fail("freed slot must accept new registration") }
    Study.require(filled.removeAll() == ViewpointBook.maxBookmarks && filled.bookmarks.isEmpty)

    // 5. Persistence & isolation across worlds, regions, dev vs play folders, and corrupt files.
    let root = FileManager.default.temporaryDirectory.appendingPathComponent("satoyama-vp-test-" + UUID().uuidString, isDirectory: true)
    defer { try? FileManager.default.removeItem(at: root) }

    let devFolder = root.appendingPathComponent("Satoyama", isDirectory: true)
    let playFolder = root.appendingPathComponent("Satoyama Play", isDirectory: true)
    let devWorldURL = devFolder.appendingPathComponent("world.plist")
    let playWorldURL = playFolder.appendingPathComponent("world.plist")

    let devStore = ViewpointStore(directory: ViewpointStore.folder(beside: devWorldURL))
    let playStore = ViewpointStore(directory: ViewpointStore.folder(beside: playWorldURL))

    Study.require(devStore.save(book.bookmarks, for: archive), "saving bookmarks must succeed")

    // Parent save folder plist scan (like Creation.slots) must NOT see Viewpoints/*.plist!
    let topPlists = ((try? FileManager.default.contentsOfDirectory(at: devFolder, includingPropertiesForKeys: nil)) ?? [])
        .filter { $0.pathExtension == "plist" }
    Study.require(topPlists.isEmpty, "Viewpoints files must stay out of top-level playable slot folder")

    // Restart reload for same archive succeeds identically.
    let reloaded = devStore.load(for: archive)
    Study.require(reloaded.count == book.bookmarks.count)
    for (orig, loaded) in zip(book.bookmarks, reloaded) {
        Study.require(orig.id == loaded.id && orig.name == loaded.name && approx(orig.pose, loaded.pose, tol: 1e-6))
    }

    // Play app folder must NOT see Dev app bookmarks even for identical Archive ID!
    Study.require(playStore.load(for: archive).isEmpty, "Play app must stay isolated from Dev app viewpoints")

    // Another world (new UUID, or another natural world on same land) must NOT load archive's bookmarks!
    let otherWorld = Archive(seed: 81)
    Study.require(otherWorld.id != archive.id)
    Study.require(devStore.load(for: otherWorld).isEmpty, "other world must not inherit bookmarks")

    let sameLandNew = Archive.natural(seed: 99, setting: archive.world.setting, region: archive.region)
    Study.require(devStore.load(for: sameLandNew).isEmpty, "new world on same land must not inherit bookmarks")

    // Mismatched metadata (different region/volcano/coastline/origin with spoofed UUID) must be rejected!
    var mismatchedVolcano = volcanoArchive
    mismatchedVolcano.id = archive.id
    mismatchedVolcano.origin = archive.origin
    Study.require(devStore.load(for: mismatchedVolcano).isEmpty, "mismatched volcano/region metadata must be rejected")

    var mismatchedSeed = archive
    mismatchedSeed.origin = archive.origin &+ 1
    Study.require(devStore.load(for: mismatchedSeed).isEmpty, "mismatched origin seed must be rejected")

    // Corrupt plist and injected NaN bookmark handling.
    let badID = UUID()
    var badArchive = Archive(seed: 13)
    badArchive.id = badID
    let badURL = Study.value(devStore.fileURL(for: badID))
    try Data("not-a-plist".utf8).write(to: badURL, options: .atomic)
    Study.require(devStore.load(for: badArchive).isEmpty, "corrupt plist must fail safely")

    let mixedPayload = ViewpointFile(
        format: 1,
        worldID: badArchive.id,
        origin: badArchive.origin,
        volcano: badArchive.world.setting.volcano,
        coastline: badArchive.world.setting.coastline,
        regionName: badArchive.region?.name,
        bookmarks: [
            ViewpointBookmark(id: UUID(), name: "壊れた視点", pose: nanPose, createdAt: Date()),
            ViewpointBookmark(id: UUID(), name: "   ", pose: poseA, createdAt: Date()),
            ViewpointBookmark(id: UUID(), name: "正常な視点", pose: poseA, createdAt: Date())
        ]
    )
    let plistEnc = PropertyListEncoder()
    plistEnc.outputFormat = .binary
    try plistEnc.encode(mixedPayload).write(to: badURL, options: .atomic)
    let filtered = devStore.load(for: badArchive)
    Study.require(filtered.count == 1 && filtered[0].name == "正常な視点" && approx(filtered[0].pose, poseA, tol: 1e-6),
                  "corrupt/blank entries must be dropped while keeping valid bookmarks")

    // Saving empty list cleans up sidecar file.
    Study.require(devStore.save([], for: archive))
    let archiveURL = Study.value(devStore.fileURL(for: archive.id))
    Study.require(!FileManager.default.fileExists(atPath: archiveURL.path), "empty bookmark save should remove sidecar")

    // Cross-world mutation isolation: register/overwrite/rename/delete/removeAll on World A
    // must NEVER alter World B's file or Play folder's file on disk.
    var bookA = ViewpointBook(), bookB = ViewpointBook(), bookPlay = ViewpointBook()
    _ = bookB.register(poseB, name: "世界Bの橋", in: otherWorld.world)
    _ = bookPlay.register(poseC, name: "遊ぶ用の視点", in: archive.world)
    Study.require(devStore.save(bookB.bookmarks, for: otherWorld))
    Study.require(playStore.save(bookPlay.bookmarks, for: archive))
    let otherURL = Study.value(devStore.fileURL(for: otherWorld.id))
    let playURL = Study.value(playStore.fileURL(for: archive.id))
    let otherBytesBefore = try Data(contentsOf: otherURL)
    let playBytesBefore = try Data(contentsOf: playURL)

    _ = bookA.register(poseA, name: "世界Aの視点", in: archive.world)
    Study.require(devStore.save(bookA.bookmarks, for: archive))
    _ = bookA.rename(at: 0, to: "世界Aの改名")
    _ = bookA.update(at: 0, pose: poseD, in: archive.world)
    Study.require(devStore.save(bookA.bookmarks, for: archive))
    _ = bookA.removeAll()
    Study.require(devStore.save(bookA.bookmarks, for: archive))

    let otherBytesAfter = try Data(contentsOf: otherURL)
    let playBytesAfter = try Data(contentsOf: playURL)
    Study.require(otherBytesAfter == otherBytesBefore, "World A mutations must not alter World B file")
    Study.require(playBytesAfter == playBytesBefore, "Dev mutations must not alter Play file")
    Study.require(devStore.load(for: otherWorld) == bookB.bookmarks)
    Study.require(playStore.load(for: archive) == bookPlay.bookmarks)

    // Continuous Back/Forward alternation & repeated-jump anti-bloat check.
    var chain = ViewpointHistory()
    let stops = [poseA, poseB, poseC, poseD]
    for i in 0..<(stops.count - 1) {
        // Repeated identical jumps from same spot must not stack duplicates.
        for _ in 0..<5 { chain.recordBeforeJump(from: stops[i], to: stops[i + 1], in: world) }
    }
    Study.require(chain.backStack.count == 3, "repeated identical jumps must not bloat history: \(chain.backStack.count)")
    var cur = stops.last!
    for expected in stops.dropLast().reversed() {
        cur = Study.value(chain.stepBack(from: cur, in: world))
        Study.require(approx(cur, expected, tol: 1e-6))
    }
    Study.require(chain.stepBack(from: cur, in: world) == nil)
    for expected in stops.dropFirst() {
        cur = Study.value(chain.stepForward(from: cur, in: world))
        Study.require(approx(cur, expected, tol: 1e-6))
    }
    Study.require(chain.stepForward(from: cur, in: world) == nil)
    // Rapid 10x Back/Forward ping-pong must preserve exact poses and keep stack sizes stable.
    for _ in 0..<10 {
        cur = Study.value(chain.stepBack(from: cur, in: world))
        Study.require(approx(cur, poseC, tol: 1e-6))
        cur = Study.value(chain.stepForward(from: cur, in: world))
        Study.require(approx(cur, poseD, tol: 1e-6))
    }
    Study.require(chain.backStack.count == 3 && chain.forwardStack.isEmpty)

    // Write failure and invalid input/filename safety.
    let blockedPath = root.appendingPathComponent("not-a-directory")
    try Data("blocker".utf8).write(to: blockedPath)
    let brokenStore = ViewpointStore(directory: blockedPath)
    Study.require(!brokenStore.save(bookB.bookmarks, for: otherWorld), "write to non-directory path must fail safely")
    Study.require(brokenStore.load(for: otherWorld).isEmpty, "load from non-directory path must return empty")
    let nastyName = ViewpointBookmark.sanitizeName("../../etc/passwd\u{0000}\r\n\t視点A")
    Study.require(!nastyName.contains("\u{0000}") && !nastyName.contains("\n") && !nastyName.contains("\r") && nastyName.count <= ViewpointBookmark.maxNameLength)
    Study.require(devStore.fileURL(for: archive.id)?.lastPathComponent == archive.id.uuidString + ".plist",
                  "sidecar filename must strictly use UUID, never user-entered bookmark names")

    // 6. Simulation & archive immutability verification.
    let worldAfter = try encoder.encode(world)
    let archiveAfter = try encoder.encode(archive)
    Study.require(worldBefore == worldAfter && archiveBefore == archiveAfter,
                  "viewpoint operations must never alter World or Archive")

    print("viewpoints unit tests OK")
}
