import Foundation
import simd

extension MomentReplayOrigin {
    var lineageBranchID: Int? {
        if case .lineage(let id) = self { return id }
        return nil
    }
}

/// Whether a branch's divergence moment can be replayed cleanly in the active archive and horizon.
enum LineageDivergenceAvailability: Equatable {
    case exact(tick: Int, day: Int, clock: String)
    case beforeMigration(tick: Int, boundaryTick: Int, boundaryDay: Int)
    case beyondHorizon(tick: Int)
    case unavailable(reason: String)

    var isReplayable: Bool {
        if case .exact = self { return true }
        return false
    }

    var targetTick: Int? {
        switch self {
        case .exact(let tick, _, _): return tick
        case .beforeMigration(let tick, _, _): return tick
        case .beyondHorizon(let tick): return tick
        case .unavailable: return nil
        }
    }

    var explanation: String? {
        switch self {
        case .exact:
            return nil
        case .beforeMigration(_, _, let boundaryDay):
            return "旧版移行前（\(boundaryDay)日目以前）に分岐した系統のため、分岐当時は正確には再生できません"
        case .beyondHorizon:
            return "現在の表示時点より先の分岐のため再生できません"
        case .unavailable(let reason):
            return reason
        }
    }
}

/// Complete, world-scoped snapshot for displaying a selected branch in `Y` (系統樹).
struct LineageMomentSummary {
    let archiveID: UUID
    let branchID: Int
    let species: Species
    let referenceBranch: Branch
    let displayedBranch: Branch?
    let parentName: String?
    let parentID: Int?
    let divergenceTick: Int?
    let divergenceDay: Int
    let divergenceClock: String?
    let divergenceStamp: String
    let availability: LineageDivergenceAvailability
    let isReplay: Bool
    let isLiveHorizon: Bool
    let isAtDivergenceMoment: Bool
    let liveDay: Int
    let displayedDay: Int
    let displayedClock: String
    let liveExtinctDay: Int?
    let displayedExtinctDay: Int?
    let livePopulation: Int
    let displayedPopulation: Int
    let displayedAncestorTotal: Int
    let displayedAncestorAdults: Int
    let displayedDescendantAdults: Int
    let comparison: LineageComparison.Status
    let observableTrackTargetID: Int?
    let newsEvicted: Bool

    var hasNameChangedSinceDisplayed: Bool {
        guard let shown = displayedBranch else { return false }
        return shown.name != referenceBranch.name
    }
}

/// Pure lineage timeline resolution, catalog filtering, and unambiguous J-to-Y matching.
/// Never guesses across worlds (`archive.id`) or across ambiguous same-name/same-tick records.
enum LineageCatalog {
    /// Resolve the exact replay frame (`World.tick`) at which `branch` diverged in `archive`.
    /// Works even after the category-7 news record has been evicted from `archive.history` (200-item cap).
    static func divergenceTick(
        for branch: Branch,
        in archive: Archive,
        timeline: SeasonTimeline? = nil
    ) -> Int? {
        if archive.world.season == nil {
            return branch.born
        }
        guard let tl = timeline ?? SeasonTimeline(archive.world, archive.commands) else {
            return nil
        }
        return tl.frame(at: branch.born * Season.pulse)
    }

    /// Resolve the day number of a `wildTime` stamp (such as `branch.born` or `branch.extinct`).
    static func day(
        forWildTime wildTime: Int,
        in archive: Archive,
        timeline: SeasonTimeline? = nil
    ) -> Int {
        if archive.world.season == nil {
            return (wildTime + 800) / 2400 + 1
        }
        if let tl = timeline ?? SeasonTimeline(archive.world, archive.commands) {
            return tl.day(tl.frame(at: wildTime * Season.pulse))
        }
        return wildTime / 80 + 1
    }

    /// Determine whether `branch`'s divergence moment can be replayed under `horizonTick` and migration rules.
    static func availability(
        for branch: Branch,
        in archive: Archive,
        horizonTick: Int,
        timeline: SeasonTimeline? = nil
    ) -> LineageDivergenceAvailability {
        let tl = timeline ?? SeasonTimeline(archive.world, archive.commands)
        guard let tick = divergenceTick(for: branch, in: archive, timeline: tl) else {
            return .unavailable(reason: "時間の履歴が不足しているため分岐時点を特定できません")
        }
        if tick > archive.world.tick || tick > horizonTick {
            return .beyondHorizon(tick: tick)
        }
        let replayability = JournalCatalog.replayability(forTick: tick, in: archive, timeline: tl)
        switch replayability {
        case .exact:
            let d = JournalCatalog.day(forTick: tick, timeline: tl)
            let c = JournalCatalog.clock(forTick: tick, timeline: tl)
            return .exact(tick: tick, day: d, clock: c)
        case .beforeMigration(_, let boundaryDay):
            return .beforeMigration(
                tick: tick,
                boundaryTick: archive.migration?.world.tick ?? tick,
                boundaryDay: boundaryDay
            )
        case .beyondLive:
            return .beyondHorizon(tick: tick)
        }
    }

    /// Return the branches visible without ever leaking future branches past `horizonTick`.
    /// - Live or moment replay started from live (`horizonTick >= archive.world.tick`): live branches.
    /// - `T` scrubbing at an earlier tick: branches present in `displayedWorld` (no future extinction/name leaks).
    static func visibleBranches(
        in archive: Archive,
        displayedWorld: World,
        horizonTick: Int,
        isReplay: Bool,
        timeline: SeasonTimeline? = nil
    ) -> [Branch] {
        if !isReplay || horizonTick >= archive.world.tick {
            return archive.world.ecology.lineages
        }
        // During T replay at an earlier horizon, only expose lineages that existed at or before horizonTick.
        if displayedWorld.tick <= horizonTick {
            return displayedWorld.ecology.lineages
        }
        let tl = timeline ?? SeasonTimeline(archive.world, archive.commands)
        return archive.world.ecology.lineages.filter { branch in
            guard let tick = divergenceTick(for: branch, in: archive, timeline: tl) else { return false }
            return tick <= horizonTick
        }
    }

    /// Pick an observable real animal for `branchID` and `species` in `world`, preferring mature adults.
    static func observableAnimal(in world: World, branchID: Int, species: Species) -> Critter? {
        let candidates = world.ecology.animals.filter {
            $0.species == species && $0.branch == branchID && ($0.state != "休息" || ($0.species != .firefly && $0.species != .bat))
        }
        if let adult = candidates.first(where: { $0.size(world.wildTime) > 0.99 }) {
            return adult
        }
        return candidates.first
    }

    /// Unambiguously resolve a category-7 speciation `News` item to a single `Branch` in `archive`.
    /// Returns `nil` whenever multiple branches or multiple same-tick / same-title records make matching ambiguous.
    static func uniqueBranch(
        for news: News,
        in archive: Archive,
        horizonTick: Int,
        displayedWorld: World? = nil,
        isReplay: Bool = false,
        timeline: SeasonTimeline? = nil
    ) -> Branch? {
        guard news.category == 7, news.tick <= horizonTick else { return nil }
        let tl = timeline ?? SeasonTimeline(archive.world, archive.commands)
        let branches = visibleBranches(
            in: archive,
            displayedWorld: displayedWorld ?? archive.world,
            horizonTick: horizonTick,
            isReplay: isReplay,
            timeline: tl
        )
        guard !branches.isEmpty else { return nil }

        let atTick = branches.filter { divergenceTick(for: $0, in: archive, timeline: tl) == news.tick }
        guard !atTick.isEmpty else { return nil }

        // Reject duplicate identical-title speciation records on the same tick.
        let sameTickCat7 = archive.history.filter {
            $0.category == 7 && $0.tick == news.tick && $0.tick <= horizonTick
        }
        if sameTickCat7.filter({ $0.title == news.title }).count > 1 {
            return nil
        }

        // `Branch.region` is immutable after speciation (unlike `name`, which can be renamed later).
        // Match the standard record suffix `"が<region>で分岐"` to confirm exact correspondence.
        let regionMatches = atTick.filter { news.title.hasSuffix("が\($0.region)で分岐") }
        guard regionMatches.count == 1 else { return nil }
        let matched = regionMatches[0]

        // If multiple category-7 records share this tick, ensure no other record also targets the same region.
        let sameRegionNews = sameTickCat7.filter { $0.title.hasSuffix("が\(matched.region)で分岐") }
        guard sameRegionNews.count <= 1 else { return nil }

        return matched
    }

    /// Build the full view model for `branchID` given the current archive, displayed world, and horizon.
    static func summary(
        for branchID: Int,
        in archive: Archive,
        displayedWorld: World,
        horizonTick: Int,
        isReplay: Bool,
        timeline: SeasonTimeline? = nil
    ) -> LineageMomentSummary? {
        let tl = timeline ?? SeasonTimeline(archive.world, archive.commands)
        let branches = visibleBranches(
            in: archive,
            displayedWorld: displayedWorld,
            horizonTick: horizonTick,
            isReplay: isReplay,
            timeline: tl
        )
        guard let reference = branches.first(where: { $0.id == branchID }) else {
            return nil
        }
        let kind = reference.kind ?? .butterfly
        let displayed = displayedWorld.ecology.lineages.first(where: { $0.id == branchID })
        let parent = reference.ancestor.flatMap { ancID in
            branches.first(where: { $0.id == ancID })
        }

        let avail = availability(for: reference, in: archive, horizonTick: horizonTick, timeline: tl)
        let divTick = avail.targetTick
        let divDay: Int
        let divClock: String?
        if let tick = divTick {
            divDay = JournalCatalog.day(forTick: tick, timeline: tl)
            divClock = JournalCatalog.clock(forTick: tick, timeline: tl)
        } else {
            divDay = day(forWildTime: reference.born, in: archive, timeline: tl)
            divClock = nil
        }
        let divStamp = divClock.map { "\(divDay)日目 \($0)" } ?? "\(divDay)日目"

        let isLiveHorizon = !isReplay || horizonTick >= archive.world.tick
        let isAtDivergence = isReplay
            && divTick != nil
            && displayedWorld.tick == divTick
            && displayed != nil
            && displayedWorld.wildTime == reference.born

        let liveExtinctDay = reference.extinct.map { day(forWildTime: $0, in: archive, timeline: tl) }
        let displayedExtinctDay = displayed?.extinct.map { day(forWildTime: $0, in: archive, timeline: tl) }

        let livePop = isLiveHorizon
            ? archive.world.ecology.animals.filter { $0.species == kind && $0.branch == branchID }.count
            : reference.population
        let displayedPop = displayedWorld.ecology.animals.filter {
            $0.species == kind && $0.branch == branchID
        }.count
        let displayedAncestorTotal = displayedWorld.ecology.animals.filter {
            $0.species == kind && $0.branch == reference.ancestor
        }.count
        let displayedAncestorAdults = displayedWorld.ecology.animals.filter {
            $0.species == kind && $0.branch == reference.ancestor && $0.size(displayedWorld.wildTime) > 0.99
        }.count
        let displayedDescendantAdults = displayedWorld.ecology.animals.filter {
            $0.species == kind && $0.branch == branchID && $0.size(displayedWorld.wildTime) > 0.99
        }.count

        let comparison = LineageComparison.evaluate(
            in: displayedWorld,
            branchID: branchID,
            fallbackBranch: reference
        )
        let trackTarget = observableAnimal(in: displayedWorld, branchID: branchID, species: kind)?.id

        let hasRecordedNews = divTick.map { tick in
            archive.history.contains { $0.category == 7 && $0.tick == tick }
        } ?? false
        let newsEvicted = isLiveHorizon && !hasRecordedNews && archive.serial > archive.history.count

        return LineageMomentSummary(
            archiveID: archive.id,
            branchID: branchID,
            species: kind,
            referenceBranch: reference,
            displayedBranch: displayed,
            parentName: parent?.name,
            parentID: parent?.id,
            divergenceTick: divTick,
            divergenceDay: divDay,
            divergenceClock: divClock,
            divergenceStamp: divStamp,
            availability: avail,
            isReplay: isReplay,
            isLiveHorizon: isLiveHorizon,
            isAtDivergenceMoment: isAtDivergence,
            liveDay: archive.world.day,
            displayedDay: displayedWorld.day,
            displayedClock: displayedWorld.clockLabel,
            liveExtinctDay: liveExtinctDay,
            displayedExtinctDay: displayedExtinctDay,
            livePopulation: livePop,
            displayedPopulation: displayedPop,
            displayedAncestorTotal: displayedAncestorTotal,
            displayedAncestorAdults: displayedAncestorAdults,
            displayedDescendantAdults: displayedDescendantAdults,
            comparison: comparison,
            observableTrackTargetID: trackTarget,
            newsEvicted: newsEvicted
        )
    }
}
