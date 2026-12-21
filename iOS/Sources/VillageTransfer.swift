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

    private static let byteLimit = 32 * 1024 * 1024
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
    private struct Record: Decodable {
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

    private static func canonical<T: Encodable>(_ value: T) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        return try encoder.encode(value)
    }

    static func rebuild(_ data: Data, now: Date = Date(),
                        progress: (Int) throws -> Void = { _ in }) throws -> Archive {
        guard data.count <= byteLimit else { throw Problem.size }
        guard data.starts(with: "bplist00".utf8),
              let entry = try? PropertyListDecoder().decode(Record.self, from: data) else {
            throw Problem.unreadable
        }
        let stop = entry.world.tick
        guard (0...tickLimit).contains(stop), entry.commands.count <= commandLimit else { throw Problem.size }
        guard entry.format == 1, entry.dynamics == 13, entry.policy == Policy.shared.version,
              let origin = entry.world.setting.origin,
              (-25_568...84_005).contains(origin.midnight), (0..<Season.day).contains(origin.time),
              entry.lifePriorInactive == [], entry.socialPriorInactive == [],
              let land = MobileLand.allCases.first(where: { $0.name == entry.region?.name }) else {
            throw Problem.incompatible
        }
        let date = Date(timeIntervalSince1970: Double(origin.midnight * Season.day + origin.time) / 10 + 0.01)
        let region = land.region
        var copy = Archive.natural(seed: entry.origin, setting: region.villageSetting(), region: region,
                                   at: date, zone: TimeZone(secondsFromGMT: 0)!)
        let prefix = copy.commands.count
        guard try canonical(copy.world.setting) == canonical(entry.world.setting),
              try canonical(region) == canonical(entry.region),
              try canonical(copy.commands) == canonical(Array(entry.commands.prefix(prefix))) else {
            throw Problem.incompatible
        }
        var last = 0
        var perTick = 0
        for action in entry.commands.dropFirst(prefix) {
            guard (last...stop).contains(action.tick), action.p.x.isFinite, action.p.y.isFinite,
                  abs(action.p.x) < 32, abs(action.p.y) < 32 else { throw Problem.modified }
            perTick = action.tick == last ? perTick + 1 : 1
            guard perTick <= 128 else { throw Problem.size }
            guard [1, 2, 3, 4, 5, 9, 13].contains(action.kind),
                  action.agreement == nil, (action.name?.utf8.count ?? 0) <= 256,
                  (action.recipient?.utf8.count ?? 0) <= 128 else { throw Problem.incompatible }
            if action.kind == 13 {
                guard let span = action.span, (1...Season.pulse).contains(span) else { throw Problem.modified }
            } else if action.kind == 9 && action.name == nil {
                throw Problem.modified
            }
            last = action.tick
        }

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
                copy.commands.append(action)
                copy.world.act(action)
                if action.kind == 3 { copy.record(2, "解体が行われました") }
                copy.detect()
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
