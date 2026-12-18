import Foundation

/// Scope tabs for the journal viewer.
enum JournalScope: Int, CaseIterable, Equatable {
    case all = 0
    case milestones = 1
    case recent12 = 2

    var title: String {
        switch self {
        case .all: return "すべて"
        case .milestones: return "節目"
        case .recent12: return "最近12件"
        }
    }
}

/// Date range selector for filtering journal history without leaking future days.
enum JournalDateFilter: Equatable, Hashable {
    case all
    case last7Days
    case last30Days
    case last365Days
    case year(Int)

    var title: String {
        switch self {
        case .all: return "すべての期間"
        case .last7Days: return "直近7日"
        case .last30Days: return "直近30日"
        case .last365Days: return "直近1年"
        case .year(let y): return "\(y)年目"
        }
    }
}

/// Combined filter state for the journal list.
struct JournalFilter: Equatable {
    var scope: JournalScope = .all
    var category: Int? = nil
    var date: JournalDateFilter = .all
    var query: String = ""

    var isDefault: Bool {
        scope == .all && category == nil && date == .all && query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    mutating func reset() {
        scope = .all
        category = nil
        date = .all
        query = ""
    }
}

/// Parsed representation of the journal search/day text box.
enum JournalQueryRule: Equatable {
    case none
    case day(Int)
    case dayRange(min: Int?, max: Int?)
    case year(Int)
    case text(String)

    static func parse(_ raw: String) -> JournalQueryRule {
        let trimmed = normalizeDigitsAndDashes(raw).trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return .none }

        // "1年目" / "2年"
        if trimmed.hasSuffix("年目") || trimmed.hasSuffix("年") {
            let numStr = trimmed.replacingOccurrences(of: "年目", with: "").replacingOccurrences(of: "年", with: "")
            if let y = Int(numStr), y >= 1 {
                return .year(y)
            }
        }

        // Strip optional "日目" / "日" suffixes for day or day-range queries.
        let cleanedDay = trimmed
            .replacingOccurrences(of: "日目", with: "")
            .replacingOccurrences(of: "日", with: "")
            .replacingOccurrences(of: " ", with: "")

        if let single = Int(cleanedDay), single >= 1 {
            return .day(single)
        }

        if let sep = cleanedDay.firstIndex(of: "-") {
            let leftStr = String(cleanedDay[..<sep])
            let rightStr = String(cleanedDay[cleanedDay.index(after: sep)...])
            let leftOK = leftStr.isEmpty || Int(leftStr) != nil
            let rightOK = rightStr.isEmpty || Int(rightStr) != nil
            if leftOK && rightOK && (!leftStr.isEmpty || !rightStr.isEmpty) {
                let lo = Int(leftStr)
                let hi = Int(rightStr)
                if let lo, let hi, lo > hi {
                    return .dayRange(min: hi, max: lo)
                }
                return .dayRange(min: lo, max: hi)
            }
        }

        return .text(trimmed.lowercased())
    }

    private static func normalizeDigitsAndDashes(_ input: String) -> String {
        var out = String()
        out.reserveCapacity(input.count)
        for scalar in input.unicodeScalars {
            switch scalar.value {
            case 0xFF10...0xFF19: // Full-width 0-9
                if let ascii = UnicodeScalar(scalar.value - 0xFF10 + 0x30) {
                    out.unicodeScalars.append(ascii)
                }
            case 0x301C, 0xFF5E, 0x007E, 0x2013, 0x2014, 0x2212, 0xFF0D: // 〜 ～ ~ – — − －
                out.append("-")
            case 0x3000: // Ideographic space
                out.append(" ")
            default:
                out.unicodeScalars.append(scalar)
            }
        }
        return out
    }
}

/// Whether a recorded event can be replayed to its exact tick.
enum JournalReplayability: Equatable {
    case exact
    case beforeMigration(boundaryTick: Int, boundaryDay: Int)
    case beyondLive

    var isReplayable: Bool {
        if case .exact = self { return true }
        return false
    }

    var badgeText: String? {
        switch self {
        case .exact: return nil
        case .beforeMigration: return "旧版・再生不可"
        case .beyondLive: return "未来"
        }
    }

    var explanation: String? {
        switch self {
        case .exact:
            return nil
        case .beforeMigration(_, let boundaryDay):
            return "旧版移行前の記録のため、この時点は正確には再生できません（\(boundaryDay)日目以降のみ再生できます）"
        case .beyondLive:
            return "現在の時点より先のため再生できません"
        }
    }
}

/// A single displayable journal item derived from `News` without guessing location or person IDs.
struct JournalEntry: Equatable {
    let news: News
    let day: Int
    let clock: String
    let year: Int
    let categoryName: String
    let isMilestone: Bool
    let isReturnHeadline: Bool
    let sameTickCount: Int
    let replayability: JournalReplayability

    var number: Int { news.number }
    var tick: Int { news.tick }
    var category: Int { news.category }
    var title: String { news.title }
    var stampLabel: String { "\(day)日目 \(clock)" }

    static func == (lhs: JournalEntry, rhs: JournalEntry) -> Bool {
        lhs.news.number == rhs.news.number &&
        lhs.news.tick == rhs.news.tick &&
        lhs.news.category == rhs.news.category &&
        lhs.news.title == rhs.news.title &&
        lhs.news.day == rhs.news.day &&
        lhs.day == rhs.day &&
        lhs.clock == rhs.clock &&
        lhs.year == rhs.year &&
        lhs.categoryName == rhs.categoryName &&
        lhs.isMilestone == rhs.isMilestone &&
        lhs.isReturnHeadline == rhs.isReturnHeadline &&
        lhs.sameTickCount == rhs.sameTickCount &&
        lhs.replayability == rhs.replayability
    }
}

/// Return-from-absence headline resolved against the retained journal history.
enum JournalHeadline: Equatable {
    case recorded(
        eventNumber: Int,
        tick: Int,
        day: Int,
        title: String,
        gapLabel: String,
        replayability: JournalReplayability
    )
    case evicted(
        title: String,
        day: Int?,
        gapLabel: String
    )

    var title: String {
        switch self {
        case .recorded(_, _, _, let title, _, _): return title
        case .evicted(let title, _, _): return title
        }
    }

    var gapLabel: String {
        switch self {
        case .recorded(_, _, _, _, let gap, _): return gap
        case .evicted(_, _, let gap): return gap
        }
    }

    var eventNumber: Int? {
        if case .recorded(let number, _, _, _, _, _) = self { return number }
        return nil
    }

    var day: Int? {
        switch self {
        case .recorded(_, _, let day, _, _, _): return day
        case .evicted(_, let day, _): return day
        }
    }

    var tick: Int? {
        if case .recorded(_, let tick, _, _, _, _) = self { return tick }
        return nil
    }

    /// Resolve the absence headline matching `Archive.returnMessage(_:)` without altering `Archive.swift`.
    static func resolve(in archive: Archive, elapsed: Int) -> JournalHeadline? {
        guard let current = archive.world.season else { return nil }
        let minutes = elapsed / 600
        guard minutes > 0 else { return nil }
        let days = elapsed / Season.day
        let hours = elapsed / Season.hour
        let gap = days > 0 ? "\(days)日ぶり" : hours > 0 ? "\(hours)時間ぶり" : "\(minutes)分ぶり"
        let previous = max(0, current.elapsed - elapsed) / Season.day
        let timeline = SeasonTimeline(archive.world, archive.commands)

        func makeRecorded(_ e: News) -> JournalHeadline {
            let day = JournalCatalog.day(for: e, timeline: timeline)
            let replay = JournalCatalog.replayability(forTick: e.tick, in: archive, timeline: timeline)
            return .recorded(
                eventNumber: e.number,
                tick: e.tick,
                day: day,
                title: e.title,
                gapLabel: gap,
                replayability: replay
            )
        }

        if let day = current.highRise, day > previous {
            if let match = archive.history.last(where: { $0.title == "初めてのビルが完成しました" }) {
                return makeRecorded(match)
            }
            return .evicted(title: "初めてのビルが完成しました", day: day + 1, gapLabel: gap)
        }
        if let day = current.settled, day > previous {
            if let match = archive.history.last(where: { $0.title == "最初の家が建ちました" }) {
                return makeRecorded(match)
            }
            return .evicted(title: "最初の家が建ちました", day: day + 1, gapLabel: gap)
        }
        if current.camp != nil && current.arrival > previous {
            if let match = archive.history.last(where: { $0.title == "初めて人が訪れ、野営を始めました" }) {
                return makeRecorded(match)
            }
            return .evicted(title: "初めて人が訪れ、野営を始めました", day: current.arrival + 1, gapLabel: gap)
        }
        if let recent = archive.history.last(where: { e in (e.day ?? 0) > previous + 1 && [0, 1, 4].contains(e.category) }) {
            return makeRecorded(recent)
        }
        return nil
    }
}

/// Pure, deterministic view model for the journal list and summary metadata.
struct JournalCatalog: Equatable {
    static let categoryNames = [
        "住民・動物",
        "建築・時代",
        "災害・解体",
        "水不足",
        "復興",
        "結婚",
        "誕生",
        "種分化",
        "住民の相談"
    ]

    let entries: [JournalEntry]
    let totalVisibleCount: Int
    let milestoneVisibleCount: Int
    let evictedCount: Int
    let hasEarlierEvicted: Bool
    let availableYears: [Int]
    let categoryCounts: [Int: Int]
    let horizonTick: Int
    let horizonDay: Int
    let migrationBoundaryTick: Int?
    let migrationBoundaryDay: Int?
    let visibleHeadline: JournalHeadline?

    static func categoryName(for category: Int) -> String {
        categoryNames.indices.contains(category) ? categoryNames[category] : "その他"
    }

    static func isMilestone(_ news: News) -> Bool {
        switch news.category {
        case 1, 4, 7:
            return true
        case 0:
            let t = news.title
            if t == "初めて人が訪れ、野営を始めました" { return true }
            if t == "集落に猫が来ました" || t == "集落に犬が来ました" { return true }
            if t.hasPrefix("人口が") && t.hasSuffix("人に達しました") { return true }
            return false
        default:
            return false
        }
    }

    static func day(forTick tick: Int, timeline: SeasonTimeline?) -> Int {
        if let timeline { return timeline.day(tick) }
        return (tick + 800) / 2400 + 1
    }

    static func clock(forTick tick: Int, timeline: SeasonTimeline?) -> String {
        if let timeline { return timeline.clock(tick) }
        // Match World.clockLabel (Sources/Seasons.swift) verbatim for classic worlds.
        return String(format: "%02d:%02d", (tick / 100 + 8) % 24, tick % 100 * 60 / 100)
    }

    static func day(for news: News, timeline: SeasonTimeline?) -> Int {
        news.day ?? day(forTick: news.tick, timeline: timeline)
    }

    static func replayability(forTick tick: Int, in archive: Archive, timeline: SeasonTimeline? = nil) -> JournalReplayability {
        if tick > archive.world.tick { return .beyondLive }
        if let migration = archive.migration, tick < migration.world.tick {
            let tl = timeline ?? SeasonTimeline(archive.world, archive.commands)
            let boundaryDay = migration.world.season == nil
                ? day(forTick: migration.world.tick, timeline: nil)
                : max(migration.world.day, day(forTick: migration.world.tick, timeline: tl))
            return .beforeMigration(boundaryTick: migration.world.tick, boundaryDay: boundaryDay)
        }
        return .exact
    }

    /// Build the filtered journal list strictly bounded by `horizonTick` to prevent future leaks.
    static func build(
        archive: Archive,
        horizonTick: Int,
        filter: JournalFilter = JournalFilter(),
        headline: JournalHeadline? = nil
    ) -> JournalCatalog {
        let clampedHorizon = max(0, min(horizonTick, archive.world.tick))
        let timeline = SeasonTimeline(archive.world, archive.commands)
        let horizonDay = day(forTick: clampedHorizon, timeline: timeline)

        let migrationTick = archive.migration?.world.tick
        let migrationDay = migrationTick.map { t -> Int in
            if let m = archive.migration, m.world.season != nil { return m.world.day }
            return day(forTick: t, timeline: timeline)
        }

        // Filter strictly by clampedHorizon so future events never leak when opened during T replay.
        let visibleRaw = archive.history.filter { $0.tick <= clampedHorizon }

        // Only surface return headline when it lies within the current visible horizon.
        // An `.evicted` headline has no exact tick, so never show it when browsing earlier than live.
        let visibleHeadline: JournalHeadline? = {
            guard let headline else { return nil }
            switch headline {
            case .recorded(let num, let tick, _, _, _, _):
                guard tick <= clampedHorizon, visibleRaw.contains(where: { $0.number == num }) else { return nil }
                return headline
            case .evicted:
                guard clampedHorizon >= archive.world.tick, archive.serial > archive.history.count else { return nil }
                return headline
            }
        }()
        let headlineNumber = visibleHeadline?.eventNumber

        // Count same-tick siblings among visible events.
        var tickCounts = [Int: Int]()
        for e in visibleRaw {
            tickCounts[e.tick, default: 0] += 1
        }

        var categoryCounts = [Int: Int]()
        var years = Set<Int>()
        var milestoneCount = 0

        let allEntries: [JournalEntry] = visibleRaw
            .sorted { lhs, rhs in
                if lhs.tick != rhs.tick { return lhs.tick > rhs.tick }
                return lhs.number > rhs.number
            }
            .map { e in
                let d = day(for: e, timeline: timeline)
                let c = clock(forTick: e.tick, timeline: timeline)
                let y = max(1, (d - 1) / 365 + 1)
                let milestone = isMilestone(e)
                let isHeadline = e.number == headlineNumber
                if milestone || isHeadline { milestoneCount += 1 }
                categoryCounts[e.category, default: 0] += 1
                years.insert(y)
                return JournalEntry(
                    news: e,
                    day: d,
                    clock: c,
                    year: y,
                    categoryName: categoryName(for: e.category),
                    isMilestone: milestone,
                    isReturnHeadline: isHeadline,
                    sameTickCount: tickCounts[e.tick] ?? 1,
                    replayability: replayability(forTick: e.tick, in: archive, timeline: timeline)
                )
            }

        // Apply scope first (recent12 matches classic J's newest 12 items within horizon).
        let scoped: [JournalEntry]
        switch filter.scope {
        case .all:
            scoped = allEntries
        case .milestones:
            scoped = allEntries.filter { $0.isMilestone || $0.isReturnHeadline }
        case .recent12:
            scoped = Array(allEntries.prefix(12))
        }

        let rule = JournalQueryRule.parse(filter.query)

        let filtered = scoped.filter { entry in
            if let cat = filter.category, entry.category != cat {
                return false
            }
            switch filter.date {
            case .all:
                break
            case .last7Days:
                if entry.day < max(1, horizonDay - 6) { return false }
            case .last30Days:
                if entry.day < max(1, horizonDay - 29) { return false }
            case .last365Days:
                if entry.day < max(1, horizonDay - 364) { return false }
            case .year(let y):
                if entry.year != y { return false }
            }
            switch rule {
            case .none:
                return true
            case .day(let d):
                return entry.day == d
            case .dayRange(let lo, let hi):
                if let lo, entry.day < lo { return false }
                if let hi, entry.day > hi { return false }
                return true
            case .year(let y):
                return entry.year == y
            case .text(let needle):
                let haystack = "\(entry.day)日目 \(entry.clock) \(entry.categoryName) \(entry.title)".lowercased()
                return haystack.contains(needle)
            }
        }

        // Never expose future `archive.serial` counts when browsing an earlier horizon.
        let atLiveHorizon = clampedHorizon >= archive.world.tick
        let evictedCount = atLiveHorizon ? max(0, archive.serial - archive.history.count) : 0
        let hasEarlierEvicted = !atLiveHorizon && (archive.history.first.map { $0.number > 1 } ?? (archive.serial > 0))

        return JournalCatalog(
            entries: filtered,
            totalVisibleCount: allEntries.count,
            milestoneVisibleCount: milestoneCount,
            evictedCount: evictedCount,
            hasEarlierEvicted: hasEarlierEvicted,
            availableYears: years.sorted(),
            categoryCounts: categoryCounts,
            horizonTick: clampedHorizon,
            horizonDay: horizonDay,
            migrationBoundaryTick: migrationTick,
            migrationBoundaryDay: migrationDay,
            visibleHeadline: visibleHeadline
        )
    }
}

// MARK: - Shared Moment Replay Entry Types (reusable by Journal and future Evolution / Lineage replay)

/// Identifies what initiated a read-only past moment inspection.
enum MomentReplayOrigin: Equatable {
    case journal(eventNumber: Int)
    case lineage(branchID: Int)
    case moment(label: String)

    var journalEventNumber: Int? {
        if case .journal(let n) = self { return n }
        return nil
    }
}

/// Camera policy when entering or switching a past moment.
/// Never guesses a location or resident from an event title.
enum MomentReplayCamera: Equatable {
    case keepCurrent
    case bookmark(id: UUID)
    case custom(ViewpointPose)
}

/// Request accepted by `Game.replayMoment(_:)`, shared across Journal and future Evolution features.
struct MomentReplayRequest: Equatable {
    let tick: Int
    let label: String
    let origin: MomentReplayOrigin
    let camera: MomentReplayCamera
    let keepJournalOpen: Bool

    init(
        tick: Int,
        label: String,
        origin: MomentReplayOrigin,
        camera: MomentReplayCamera = .keepCurrent,
        keepJournalOpen: Bool = true
    ) {
        self.tick = tick
        self.label = label
        self.origin = origin
        self.camera = camera
        self.keepJournalOpen = keepJournalOpen
    }
}

/// Active settled past-moment session metadata.
struct MomentReplaySession: Equatable {
    let archiveID: UUID
    let tick: Int
    let label: String
    let origin: MomentReplayOrigin
    let horizonTick: Int
}
