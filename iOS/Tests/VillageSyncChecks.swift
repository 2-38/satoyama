import Foundation

extension VillageChecks {
    static func syncChecks(in root: URL, at now: Date) throws {
        let fm = FileManager.default
        let shared = root.appendingPathComponent("shared")
        let mac = root.appendingPathComponent("mac")
        let mobile = root.appendingPathComponent("mobile")
        try fm.createDirectory(at: shared, withIntermediateDirectories: true)
        let sync = VillageSync(folder: shared)

        var source = MobileLand.hiroshima.start(seed: 81, afternoon: true, now: now)
        source.advanceCalendar(17 * Season.day)
        let first = try sync.publish(source)
        try expect(sync.publish(source) == first, "retried identical publication")
        let ios = try VillageSync.install(sync.receive(first), in: mobile, at: now)
        var next = ios.archive
        try expect(next.id == source.id && bytes(next.world) == bytes(source.world), "Mac to iPhone")
        let sourceStore = Store(url: mac.appendingPathComponent("world.plist"))
        try sourceStore.save(&source)
        let firstMac = try Data(contentsOf: sourceStore.url)

        next.advanceCalendar(Season.day)
        next.inject(1, P(6, 4))
        try ios.store.save(&next)
        let second = try sync.publish(next)
        try expect(second.parent == first.id, "missing parent")
        do {
            _ = try sync.publish(source)
            throw Failure("stale Mac upload was accepted")
        } catch VillageSync.Problem.newer {}
        try expect(Data(contentsOf: sourceStore.url) == firstMac, "publishing Mac changed its local file")
        let returned = try VillageSync.install(sync.receive(second), in: mac, at: now.addingTimeInterval(80))
        try expect(returned.store.url.resolvingSymlinksInPath() == sourceStore.url.resolvingSymlinksInPath() && !returned.keptLocal &&
                   returned.archive.id == source.id && bytes(returned.archive.world) == bytes(next.world) &&
                   returned.archive.lastWall == CivilOrigin.instant(now.addingTimeInterval(80)), "iPhone to same Mac village")
        try replay(returned.archive)

        var ahead = returned.archive
        ahead.advanceCalendar(Season.day)
        try returned.store.save(&ahead)
        let kept = try VillageSync.install(sync.receive(second), in: mac, at: now.addingTimeInterval(81))
        try expect(kept.keptLocal && bytes(kept.archive.world) == bytes(ahead.world), "pulled an older tick")

        // Act at the same tick on the two sides while offline. Both independent
        // writers see the same parent, then their files arrive separately.
        let offline = root.appendingPathComponent("offline")
        try fm.copyItem(at: shared, to: offline)
        var a = next, b = next
        a.inject(1, P(6, 3))
        b.inject(1, P(-6, -3))
        let left = try sync.publish(a)
        let right = try VillageSync(folder: offline).publish(b)
        try expect(left.parent == second.id && right.parent == second.id && left.id != right.id, "offline leaves")
        let village = VillageSync.directoryName + "/" + next.id.uuidString
        let rightFile = offline.appendingPathComponent(village).appendingPathComponent(right.filename)
        let combined = shared.appendingPathComponent(village)
        let leftBytes = try Data(contentsOf: combined.appendingPathComponent(left.filename))
        try fm.copyItem(at: rightFile, to: combined.appendingPathComponent(right.filename))
        let entries = try sync.listing().entries
        try expect(entries.count == 2 && entries.allSatisfy(\.branched), "hidden offline branch")
        do {
            _ = try sync.receive(left)
            throw Failure("chose one branch silently")
        } catch VillageSync.Problem.conflict {}
        let copy = try VillageSync.install(sync.receive(right, asCopy: true), in: mac, asCopy: true, at: now)
        try expect(copy.archive.id != a.id && bytes(copy.archive.world) == bytes(b.world), "lost branch when opening copy")
        try expect(Data(contentsOf: combined.appendingPathComponent(left.filename)) == leftBytes &&
                   Data(contentsOf: combined.appendingPathComponent(right.filename)) == Data(contentsOf: rightFile),
                   "overwrote a branch")

        let localBefore = try Data(contentsOf: returned.store.url)
        do {
            _ = try VillageSync.install(sync.receive(right, asCopy: true), in: mac, at: now)
            throw Failure("competing local edit accepted")
        } catch VillageSync.Problem.localConflict {}
        try expect(Data(contentsOf: returned.store.url) == localBefore, "conflict changed the Mac")

        let delayed = root.appendingPathComponent("delayed")
        let ancestorFolder = delayed.appendingPathComponent(village)
        try fm.createDirectory(at: ancestorFolder, withIntermediateDirectories: true)
        try fm.copyItem(at: rightFile, to: ancestorFolder.appendingPathComponent(right.filename))
        let pending = try VillageSync(folder: delayed).listing()
        try expect(pending.pending == 1 && pending.entries.isEmpty, "published a leaf without its ancestry")

        let placeholder = root.appendingPathComponent("placeholder")
        let placeholderFolder = placeholder.appendingPathComponent(village)
        try fm.createDirectory(at: placeholderFolder, withIntermediateDirectories: true)
        try Data().write(to: placeholderFolder.appendingPathComponent("." + first.filename + ".icloud"))
        let waiting = VillageSync(folder: placeholder)
        try expect(waiting.listing().entries.map(\.revision) == [first], "placeholder listing")
        do {
            _ = try waiting.receive(first)
            throw Failure("opened missing data")
        } catch VillageSync.Problem.waiting {}

        var other = MobileLand.hakodate.start(seed: 182, afternoon: false, now: now)
        let unrelated = try sync.publish(other)
        try expect(sync.listing().entries.count == 3, "different villages collided")
        other.forward()
        other.world.water += 1
        do {
            _ = try sync.publish(other)
            throw Failure("sent a world that did not replay")
        } catch VillageTransfer.Problem.modified {}
        try expect(sync.listing().entries.contains { $0.revision == unrelated }, "invalid send changed a head")

        var damagedJournal = source
        damagedJournal.id = UUID()
        damagedJournal.serial = Int.max
        do {
            _ = try sync.publish(damagedJournal)
            throw Failure("accepted an overflowing journal counter")
        } catch VillageTransfer.Problem.modified {}
        try expect(sync.listing().entries.count == 3, "bad journal changed the shared folder")

        let empty = root.appendingPathComponent("cancel")
        try fm.createDirectory(at: empty, withIntermediateDirectories: true)
        let cancelled = VillageSync(folder: empty)
        do {
            _ = try cancelled.publish(source) { _ in throw CancellationError() }
            throw Failure("cancelled operation committed")
        } catch is CancellationError {}
        try expect(cancelled.listing().entries.isEmpty, "cancellation left a checkpoint")

        let block = root.appendingPathComponent("blocked")
        try fm.createDirectory(at: block, withIntermediateDirectories: true)
        let unsafe = block.appendingPathComponent(VillageSync.directoryName)
        try fm.createSymbolicLink(at: unsafe, withDestinationURL: shared)
        do {
            _ = try VillageSync(folder: block).publish(source)
            throw Failure("followed a redirected folder")
        } catch VillageSync.Problem.damaged {}
        try expect(sync.listing().entries.count == 3, "failed write changed the original folder")

        // Recreate an older natural timeline as recorded by the Mac app.
        for version in [7, 8, 9, 10, 11, 12] {
            let region = Region.japan(version.isMultiple(of: 2))
            var setting = region.villageSetting()
            setting.origin = CivilOrigin(now, TimeZone(secondsFromGMT: 9 * 3_600)!)
            setting.sparrowVersion = 1
            var legacy = Archive(seed: UInt64(version), setting: setting, region: region)
            legacy.lastWall = CivilOrigin.instant(now)
            if version >= 8 { legacy.startHouseholds() }
            if version >= 9 { legacy.startHydrology() }
            if version >= 10 { legacy.startWaterworks(); legacy.startSparrowNesting() }
            if version >= 11 { legacy.startHousing() }
            if version >= 12 { legacy.startResidentLives() }
            for _ in 0..<80 { legacy.world.step() }
            let old = legacy
            do {
                _ = try sync.publish(old)
                throw Failure("pre-v13 file was accepted")
            } catch VillageSync.Problem.unsupportedVillage {}
            legacy.forward()
            legacy.advanceCalendar(Season.day)
            let migrated = try sync.publish(legacy)
            let read = try sync.receive(migrated)
            try expect(old.dynamics == version && legacy.dynamics == 13 && bytes(read.world) == bytes(legacy.world) &&
                       bytes(read.commands) == bytes(legacy.commands), "migration v\(version)")
        }
        try disasterSyncChecks(in: root.appendingPathComponent("disaster"), at: now)
        print("VILLAGE_SYNC_OK Mac/iPhone round trip, same identity, v7-v12 upgraded, offline branches, stale, pending, cancellation and failed writes")
    }

    private static func disasterSyncChecks(in root: URL, at now: Date) throws {
        let shared = root.appendingPathComponent("shared")
        let local = root.appendingPathComponent("mobile")
        try FileManager.default.createDirectory(at: shared, withIntermediateDirectories: true)
        let sync = VillageSync(folder: shared)
        var source = MobileLand.hiroshima.start(seed: 81, afternoon: true, now: now)
        source.inject(1, P(6, 4))
        let first = try sync.publish(source)
        let ordinary = try VillageSync.install(sync.receive(first), in: local, at: now)
        let priorBytes = try Data(contentsOf: ordinary.store.url)
        try expect(source.format == 1 && ordinary.archive.format == 1 &&
                   bytes(ordinary.archive.world) == bytes(source.world), "ordinary village changed format during sync")

        for kind in [DisasterKind.explosion, .meteor, .tsunami] {
            try expect(source.triggerDisaster(kind, at: P(6, 4)), "could not start \(kind)")
        }
        for _ in 0...DisasterKind.waveArrivalTick { source.forward() }
        let second = try sync.publish(source)
        let rebuilt = try sync.receive(second)
        let installed = try VillageSync.install(rebuilt, in: local, at: now)
        try expect(second.parent == first.id && installed.archive.id == source.id && !installed.keptLocal,
                   "disaster revision is not the next state of the village")
        try expect(installed.store.url.resolvingSymlinksInPath() == ordinary.store.url.resolvingSymlinksInPath(),
                   "disaster sync opened a separate local save")
        try expect(Data(contentsOf: ordinary.store.earlierWorld(ordinary.archive)) == priorBytes,
                   "disaster sync lost the prior file")
        try expect(rebuilt.format == Archive.disasterFormat && installed.archive.format == Archive.disasterFormat &&
                   bytes(installed.archive.world) == bytes(source.world) &&
                   bytes(installed.archive.commands) == bytes(source.commands), "disaster sync changed state or events")
        try replay(installed.archive)
        print("VILLAGE_SYNC_DISASTERS_OK format 1 retained, format 2 synchronized")

        let disasterBytes = try Data(contentsOf: installed.store.url)
        let point = P(17, -5)
        try expect(source.triggerDisaster(.giantMeteor, at: point), "giant meteor could not start")
        for _ in 0..<DisasterKind.meteorImpactTick { source.forward() }
        let third = try sync.publish(source)
        let received = try VillageSync.install(sync.receive(third), in: local, at: now)
        try expect(third.parent == second.id && received.archive.id == source.id && !received.keptLocal,
                   "meteor did not continue the existing village")
        try expect(received.archive.format == Archive.meteorFormat &&
                   received.archive.world.impactGround(point) < ground(point) - 1,
                   "meteor checkpoint did not retain the depression")
        try expect(bytes(received.archive.world) == bytes(source.world) &&
                   Data(contentsOf: installed.store.earlierWorld(installed.archive)) == disasterBytes,
                   "meteor continuation changed state or lost the earlier file")
        try replay(received.archive)
        print("VILLAGE_SYNC_METEOR_OK format 2 retained, crater synchronized")

        let meteorBytes = try Data(contentsOf: received.store.url)
        let sculptPoint = P(5.5, 4.0)
        try expect(source.sculptTerrain(SculptOp(mode: .dig, from: P(stream(4.0), 4.0), to: sculptPoint, radius: 1.8, strength: 1.1)),
                   "sculpt stroke could not be applied")
        for _ in 0..<12 { source.forward() }
        let fourth = try sync.publish(source)
        let sculpted = try VillageSync.install(sync.receive(fourth), in: local, at: now)
        try expect(fourth.parent == third.id && sculpted.archive.id == source.id && !sculpted.keptLocal,
                   "sculpt did not continue the existing village")
        try expect(sculpted.archive.format == Archive.sculptFormat &&
                   sculpted.archive.world.terrainGround(sculptPoint) < ground(sculptPoint) - 0.1,
                   "sculpt checkpoint did not retain terrain carving")
        try expect(bytes(sculpted.archive.world) == bytes(source.world) &&
                   Data(contentsOf: received.store.earlierWorld(received.archive)) == meteorBytes,
                   "sculpt continuation changed state or lost the earlier file")
        try replay(sculpted.archive)
        print("VILLAGE_SYNC_SCULPT_OK format 3 retained, sculpted terrain & fluid synchronized")

        // Verify a legacy-style tick-0 village with 128 actions after the natural prefix replays via VillageTransfer.
        var fullTick0 = MobileLand.hiroshima.start(seed: 93, afternoon: true, now: now)
        for _ in 0..<Archive.perTickUserActionLimit {
            try expect(fullTick0.sculptTerrain(SculptOp(mode: .dig, from: P(5, 5), to: P(5, 5), radius: 1.0, strength: 0.2)),
                       "tick-0 sculpt up to user limit must succeed")
        }
        try expect(fullTick0.setInterval(6), "reserved tick-0 slot must permit setInterval")
        try expect(fullTick0.actionsAtCurrentTick() == Archive.perTickActionLimit, "expected full 128 tick-0 actions")
        let fullData = try VillageTransfer.data(for: fullTick0, now: now)
        let fullRebuilt = try VillageTransfer.rebuild(fullData, now: now)
        try expect(bytes(fullRebuilt.world) == bytes(fullTick0.world), "full 128-action tick-0 village must rebuild cleanly")
    }
}
