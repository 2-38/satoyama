import Foundation
import simd

/// A transfer is always an independent copy. Only the seed, standard bay,
/// civil origin and a bounded set of actions are replayed. In particular the
/// renderer never receives decoded third-party positions, indices or caches.
enum VillageTransfer {
    enum Problem: Error, LocalizedError {
        case incompatible, modified, size, unreadable

        var errorDescription: String? {
            switch self {
            case .incompatible:
                return "広島湾か函館湾で、最初からv13で始めた標準の村を選んでください。旧版から移した村や、相談の記録を含む村にはまだ対応していません。"
            case .modified:
                return "村の記録を最初から再現できませんでした。元のファイルはそのままです。"
            case .size:
                return "この記録は大きすぎて取り込めません。32 MB、40万刻み、操作1万件までに対応しています。"
            case .unreadable:
                return "里山の記録を読み取れません。自分で保存した村の .plist を選んでください。"
            }
        }
    }

    static let byteLimit = 32 * 1024 * 1024
    private static let tickLimit = 400_000
    private static let commandLimit = 10_000

    // The same format used by Store on Mac. A fresh lineage and revision keep
    // bookmarks, optional sidecars and subsequent saves independent.
    static func data(for village: Archive, now: Date = Date()) throws -> Data {
        guard village.dynamics == 13, village.validClock, village.world.season != nil else {
            throw Problem.incompatible
        }
        var copy = village
        copy.id = UUID()
        copy.revision = UUID()
        copy.generation = 1
        copy.saved = now
        copy.lastWall = CivilOrigin.instant(now)
        copy.snapshots.removeAll()
        copy.agentRequests = nil
        return try PropertyListEncoder().encode(copy)
    }

    // Do not decode the migration/snapshot trees or use the supplied list of
    // news items. Recreate those from the local, known simulation instead.
    private struct MigrationMarker: Decodable {}
    private struct Record: Decodable {
        let id, revision: UUID
        let lastWall: Int?
        let migration: MigrationMarker?
        let history: [News]
        let lastRead, serial: Int
        let damaged: Bool
        let origin: UInt64
        let format, policy: Int
        let dynamics: Int?
        let region: Region?
        let commands: [Event]
        let world: World
        let lifePriorInactive, socialPriorInactive: [Int]?
    }

    static func read(_ url: URL) throws -> Data {
        guard url.isFileURL else { throw Problem.unreadable }
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        let info = try url.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey, .fileSizeKey])
        guard info.isRegularFile == true, info.isSymbolicLink != true else { throw Problem.unreadable }
        guard let count = info.fileSize, count <= byteLimit else { throw Problem.size }
        let file = try FileHandle(forReadingFrom: url)
        defer { try? file.close() }
        let data = try file.read(upToCount: byteLimit + 1) ?? Data()
        guard data.count <= byteLimit else { throw Problem.size }
        return data
    }

    static func canonical<T: Encodable>(_ value: T) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        return try encoder.encode(value)
    }

    private static func standardRegion(_ name: String?) -> Region? {
        switch name {
        case "広島湾": return .japan(false)
        case "函館湾": return .japan(true)
        default: return nil
        }
    }

    /// Rebuild a shared checkpoint without using any decoded world state or caches.
    /// Natural v7–v12 worlds are supported after their recorded upgrade to v13.
    /// Caller supplies the expected identity from the checkpoint's directory entry.
    static func restoreShared(_ data: Data, village: UUID, revision: UUID,
                              progress: (Int) throws -> Void = { _ in }) throws -> Archive {
        let entry = try decode(data)
        guard entry.id == village, entry.revision == revision,
              entry.migration == nil, Archive.supportsFormat(entry.format), entry.dynamics == 13,
              entry.policy == Policy.shared.version, let region = standardRegion(entry.region?.name),
              let civil = entry.world.setting.origin,
              (-25_568...84_005).contains(civil.midnight), (0..<Season.day).contains(civil.time),
              let anchor = entry.lastWall, (0...99_999_999_999).contains(anchor) else {
            throw VillageSync.Problem.unsupportedVillage
        }
        let stop = entry.world.tick
        guard (0...tickLimit).contains(stop), entry.commands.count <= commandLimit else { throw Problem.size }
        let date = Date(timeIntervalSince1970: Double(civil.midnight * Season.day + civil.time) / 10 + 0.01)
        var archive = Archive.natural(seed: entry.origin, setting: region.villageSetting(), region: region,
                                      at: date, zone: TimeZone(secondsFromGMT: 0)!)
        guard try canonical(archive.world.setting) == canonical(entry.world.setting),
              try canonical(region) == canonical(entry.region) else {
            throw VillageSync.Problem.unsupportedVillage
        }
        try checkActions(entry.commands[...], stop: stop, format: entry.format,
                         coastal: archive.world.setting.coastline, withUpgrades: true)

        // Use the desktop's initial sparrow and street rules and replay the
        // actual version boundaries, including a move from an older natural village.
        archive.commands = entry.commands
        var playback = archive.beginReplay(0)
        var lives: [Int]?, social: [Int]?
        while true {
            let tick = playback.world.tick
            if tick % 512 == 0 { try progress(tick * 100 / max(1, stop)) }
            while playback.index < entry.commands.count, entry.commands[playback.index].tick == tick {
                let action = entry.commands[playback.index]
                if action.kind == 19 || action.kind == 20 {
                    let inactive = playback.world.lineage?.members.filter { !$0.alive }.map(\.id) ?? []
                    if action.kind == 19 { lives = inactive } else { social = inactive }
                }
                playback.world.act(action)
                playback.index += 1
            }
            if tick == stop { break }
            playback.world.step()
        }
        guard playback.index == entry.commands.count,
              lives == entry.lifePriorInactive, social == entry.socialPriorInactive,
              try canonical(playback.world) == canonical(entry.world),
              entry.history.count <= 200, (0..<Int.max / 2).contains(entry.serial),
              (0...entry.serial).contains(entry.lastRead) else {
            throw Problem.modified
        }
        var previousNews = 0
        var previousTick = 0
        for item in entry.history {
            guard item.number > previousNews, item.number <= entry.serial,
                  (previousTick...stop).contains(item.tick),
                  item.title.utf8.count <= 2_048, (0...8).contains(item.category),
                  item.day.map({ (1...playback.world.day).contains($0) }) ?? true else { throw Problem.modified }
            previousNews = item.number
            previousTick = item.tick
        }
        archive.id = entry.id
        archive.revision = entry.revision
        archive.format = entry.format
        archive.world = playback.world
        archive.lastWall = anchor
        archive.lifePriorInactive = lives
        archive.socialPriorInactive = social
        archive.snapshots = []
        archive.history = entry.history
        archive.lastRead = entry.lastRead
        archive.serial = entry.serial
        archive.damaged = entry.damaged
        guard archive.validClock else { throw Problem.modified }
        try progress(100)
        return archive
    }

    private static func decode(_ data: Data) throws -> Record {
        guard data.count <= byteLimit else { throw Problem.size }
        guard data.starts(with: "bplist00".utf8),
              let entry = try? PropertyListDecoder().decode(Record.self, from: data) else {
            throw Problem.unreadable
        }
        return entry
    }

    private static func checkActions(_ actions: ArraySlice<Event>, stop: Int, format: Int,
                                     coastal: Bool, withUpgrades: Bool = false) throws {
        var last = 0
        var perTick = 0
        var upgrade = 14
        var streetAndSparrow = Set<Int>()
        for action in actions {
            guard (last...stop).contains(action.tick), action.p.x.isFinite, action.p.y.isFinite,
                  abs(action.p.x) < 32, abs(action.p.y) < 32 else { throw Problem.modified }
            perTick = action.tick == last ? perTick + 1 : 1
            guard perTick <= Archive.perTickActionLimit else { throw Problem.size }
            guard action.agreement == nil, (action.name?.utf8.count ?? 0) <= 256,
                  (action.recipient?.utf8.count ?? 0) <= 128 else { throw Problem.incompatible }
            switch action.kind {
            case 1...5: break
            case 9:
                guard action.name != nil else { throw Problem.modified }
            case 13:
                guard let span = action.span, (1...Season.pulse).contains(span) else { throw Problem.modified }
            case 11, 12, 14...20:
                guard withUpgrades, action.p == .zero, action.name == nil, action.branchID == nil,
                      action.recipient == nil, action.rim == nil, action.cupReturn == nil, action.span == nil else {
                    throw Problem.modified
                }
                if action.kind >= 14 {
                    guard action.kind == upgrade else { throw Problem.modified }
                    upgrade += 1
                } else {
                    guard streetAndSparrow.insert(action.kind).inserted else { throw Problem.modified }
                }
            case World.sculptEventKind:
                guard format >= Archive.sculptFormat, let op = action.sculpt, op.valid,
                      action.name == nil, action.agreement == nil, action.branchID == nil,
                      action.recipient == nil, action.rim == nil, action.cupReturn == nil, action.span == nil else {
                    throw Problem.modified
                }
            default:
                guard let kind = DisasterKind(rawValue: action.kind), format >= Archive.requiredFormat(for: kind)
                else { throw Problem.incompatible }
                guard kind.valid(action, coastal: coastal) else { throw Problem.modified }
            }
            last = action.tick
        }
        guard !withUpgrades || upgrade == 21 else { throw Problem.modified }
    }

    static func rebuild(_ data: Data, now: Date = Date(),
                        progress: (Int) throws -> Void = { _ in }) throws -> Archive {
        let entry = try decode(data)
        let stop = entry.world.tick
        guard (0...tickLimit).contains(stop), entry.commands.count <= commandLimit else { throw Problem.size }
        guard Archive.supportsFormat(entry.format), entry.dynamics == 13, entry.policy == Policy.shared.version,
              let origin = entry.world.setting.origin,
              (-25_568...84_005).contains(origin.midnight), (0..<Season.day).contains(origin.time),
              entry.lifePriorInactive == [], entry.socialPriorInactive == [],
              let region = standardRegion(entry.region?.name) else {
            throw Problem.incompatible
        }
        let date = Date(timeIntervalSince1970: Double(origin.midnight * Season.day + origin.time) / 10 + 0.01)
        var copy = Archive.natural(seed: entry.origin, setting: region.villageSetting(), region: region,
                                   at: date, zone: TimeZone(secondsFromGMT: 0)!)
        let prefix = copy.commands.count
        guard try canonical(copy.world.setting) == canonical(entry.world.setting),
              try canonical(region) == canonical(entry.region),
              try canonical(copy.commands) == canonical(Array(entry.commands.prefix(prefix))) else {
            throw Problem.incompatible
        }
        try checkActions(entry.commands.dropFirst(prefix), stop: stop, format: entry.format,
                         coastal: copy.world.setting.coastline)
        copy.format = entry.format

        var index = prefix
        var lastPercent = -1
        while true {
            let tick = copy.world.tick
            if tick % 128 == 0 {
                let percent = tick * 100 / max(1, stop)
                if percent != lastPercent { try progress(percent); lastPercent = percent }
            }
            while index < entry.commands.count && entry.commands[index].tick == tick {
                let action = entry.commands[index]
                guard copy.applyRecordedAction(action, enforceLimit: false) else { throw Problem.modified }
                index += 1
            }
            if tick == stop { break }
            copy.forward()
        }
        copy.lastWall = CivilOrigin.instant(now)
        guard copy.validClock, index == entry.commands.count,
              try canonical(copy.world) == canonical(entry.world) else { throw Problem.modified }
        try progress(100)
        return copy
    }
}
