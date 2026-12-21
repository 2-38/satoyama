import Foundation

/// The selected folder is usually in iCloud Drive. File coordination protects
/// local access. Across devices, immutable checkpoints preserve both writes
/// even when a provider delivers them late or out of order.
struct VillageSync {
    static let preference = "satoyama-village-sync-folder"
    static let directoryName = "Satoyama Villages"

    enum Problem: Error, LocalizedError {
        case folder, waiting, damaged, changed, newer, conflict, localConflict, unsupportedVillage

        var errorDescription: String? {
            switch self {
            case .folder: return "同期フォルダを選び直してください。"
            case .waiting: return "まだ届いていない記録があります。ファイルがそろってから更新してください。"
            case .damaged: return "同期フォルダに読み取れない記録があります。元の村はそのままです。"
            case .changed: return "同期フォルダが更新されました。もう一度開いてください。"
            case .newer: return "別の端末に続きがあります。「同期した村を開く」で再開してください。"
            case .conflict: return "この村には別々に進んだ記録があります。どちらも残しています。"
            case .localConflict: return "この端末にも別の続きがあります。どちらも残すには写しとして開いてください。"
            case .unsupportedVillage: return "標準の広島湾・函館湾でv13まで進んだ村に対応しています。相談の記録を含む村は取り込めません。"
            }
        }
    }

    struct Revision: Equatable, Hashable, Identifiable {
        let village, id: UUID
        let parent: UUID?
        let north: Bool
        let day: Int

        var region: String { north ? "函館湾" : "広島湾" }
        var label: String { "\(region)・\(day)日目" }
        var filename: String {
            "\(id.uuidString)_\(parent?.uuidString ?? "root")_\(north ? "hakodate" : "hiroshima")_\(day).plist"
        }

        init(village: UUID, id: UUID, parent: UUID?, north: Bool, day: Int) {
            self.village = village
            self.id = id
            self.parent = parent
            self.north = north
            self.day = day
        }

        init?(village: UUID, filename: String) {
            let name = filename.hasPrefix(".") && filename.hasSuffix(".icloud")
                ? String(filename.dropFirst().dropLast(".icloud".count)) : filename
            guard name.hasSuffix(".plist") else { return nil }
            let parts = name.dropLast(".plist".count).split(separator: "_", omittingEmptySubsequences: false)
            guard parts.count == 4,
                  let id = UUID(uuidString: String(parts[0])),
                  parts[1] == "root" || UUID(uuidString: String(parts[1])) != nil,
                  parts[2] == "hakodate" || parts[2] == "hiroshima",
                  let day = Int(parts[3]), (1...3_650_001).contains(day) else { return nil }
            self.init(village: village, id: id, parent: UUID(uuidString: String(parts[1])),
                      north: parts[2] == "hakodate", day: day)
            guard self.filename == name else { return nil }
        }
    }

    struct Entry: Identifiable {
        let revision: Revision
        let branched: Bool
        var id: UUID { revision.id }
        var title: String {
            branched ? revision.label + "・別の続き " + String(id.uuidString.prefix(6)) : revision.label
        }
    }

    struct Library {
        var entries: [Entry] = []
        var pending = 0
        var damaged = 0
    }

    struct Received {
        let store: Store
        let archive: Archive
        let keptLocal: Bool
    }

    private enum Relation { case same, earlier, later, different }
    private static let attributes: Set<URLResourceKey> = [.isDirectoryKey, .isSymbolicLinkKey]
    let folder: URL

    // The user chooses the folder in the system picker. Remember the grant
    // without looking up a private iCloud container or a fixed location.
    static func remember(_ url: URL) throws -> Data {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        guard try isDirectory(url) else { throw Problem.folder }
        return try url.bookmarkData(options: .minimalBookmark, includingResourceValuesForKeys: nil, relativeTo: nil)
    }

    init(folder: URL) { self.folder = folder }

    init(bookmark: Data) throws {
        var stale = false
        let url = try URL(resolvingBookmarkData: bookmark, options: [.withoutUI], relativeTo: nil,
                          bookmarkDataIsStale: &stale)
        guard !stale else { throw Problem.folder }
        folder = url
    }

    static func configured() throws -> VillageSync {
        guard let bookmark = UserDefaults.standard.data(forKey: preference) else { throw Problem.folder }
        return try VillageSync(bookmark: bookmark)
    }

    static var hasFolder: Bool { UserDefaults.standard.data(forKey: preference) != nil }

    private static func isDirectory(_ url: URL) throws -> Bool {
        let values = try url.resourceValues(forKeys: attributes)
        return values.isDirectory == true && values.isSymbolicLink != true
    }

    private func access<T>(_ body: () throws -> T) throws -> T {
        let scoped = folder.startAccessingSecurityScopedResource()
        defer { if scoped { folder.stopAccessingSecurityScopedResource() } }
        guard try Self.isDirectory(folder) else { throw Problem.folder }
        return try body()
    }

    private func coordinated<T>(_ url: URL, writing: Bool = false,
                                _ use: (URL) throws -> T) throws -> T {
        var error: NSError?
        var result: Result<T, Error>?
        let coordinator = NSFileCoordinator(filePresenter: nil)
        if writing {
            coordinator.coordinate(writingItemAt: url, options: [], error: &error) { path in
                result = Result { try use(path) }
            }
        } else {
            coordinator.coordinate(readingItemAt: url, options: .withoutChanges, error: &error) { path in
                result = Result { try use(path) }
            }
        }
        if let error { throw error }
        guard let result else { throw Problem.folder }
        return try result.get()
    }

    private func directory(in root: URL, for village: UUID? = nil) -> URL {
        let data = root.appendingPathComponent(Self.directoryName, isDirectory: true)
        guard let village else { return data }
        return data.appendingPathComponent(village.uuidString, isDirectory: true)
    }

    private static func children(_ url: URL) throws -> [URL] {
        do { return try FileManager.default.contentsOfDirectory(at: url, includingPropertiesForKeys: nil) }
        catch let error as CocoaError where error.code == .fileReadNoSuchFile || error.code == .fileNoSuchFile {
            return []
        }
    }

    // Walk from all roots. A missing parent indicates a partially delivered
    // folder. Two leaves remain visible regardless of their dates or sizes.
    static func heads(_ revisions: [Revision]) throws -> [Revision] {
        var byID = [UUID: Revision]()
        for item in revisions {
            if let first = byID.updateValue(item, forKey: item.id), first != item { throw Problem.damaged }
        }
        var children = [UUID: [Revision]]()
        var walk = byID.values.filter { $0.parent == nil }
        for item in byID.values {
            if let parent = item.parent {
                guard let ancestor = byID[parent] else { throw Problem.waiting }
                guard ancestor.day <= item.day && ancestor.north == item.north else { throw Problem.damaged }
                children[parent, default: []].append(item)
            }
        }
        var leaves = [Revision]()
        var visited = 0
        while let item = walk.popLast() {
            visited += 1
            if let descendants = children[item.id] { walk.append(contentsOf: descendants) }
            else { leaves.append(item) }
        }
        guard visited == byID.count else { throw Problem.damaged }
        return leaves.sorted { ($0.day, $0.id.uuidString) > ($1.day, $1.id.uuidString) }
    }

    private func heads(in root: URL, village: UUID) throws -> [Revision] {
        let data = directory(in: root)
        let subfolder = directory(in: root, for: village)
        let fm = FileManager.default
        let dirs = [data, subfolder]
        for dir in dirs {
            guard fm.fileExists(atPath: dir.path) else { return [] }
            guard try Self.isDirectory(dir) else { throw Problem.damaged }
        }
        var entries = [Revision]()
        for file in try Self.children(subfolder) {
            let name = file.lastPathComponent
            if let item = Revision(village: village, filename: name) { entries.append(item) }
            else if name.hasSuffix(".plist") || name.hasSuffix(".plist.icloud") { throw Problem.damaged }
        }
        // An existing empty directory can have been created on a different
        // device before any of its checkpoints arrived. A root written here
        // still has a unique name, so a delayed root becomes a second leaf.
        return try Self.heads(entries)
    }

    func listing() throws -> Library {
        try access {
            try coordinated(folder) { root in
                var library = Library()
                let dir = directory(in: root)
                guard FileManager.default.fileExists(atPath: dir.path) else { return library }
                guard try Self.isDirectory(dir) else { throw Problem.damaged }
                for subfolder in try Self.children(dir) {
                    guard let village = UUID(uuidString: subfolder.lastPathComponent),
                          subfolder.lastPathComponent == village.uuidString else { continue }
                    do {
                        let heads = try heads(in: root, village: village)
                        library.entries += heads.map { Entry(revision: $0, branched: heads.count > 1) }
                    } catch Problem.waiting { library.pending += 1 }
                    catch Problem.damaged { library.damaged += 1 }
                }
                library.entries.sort {
                    ($0.revision.region, -$0.revision.day, $0.id.uuidString) <
                    ($1.revision.region, -$1.revision.day, $1.id.uuidString)
                }
                return library
            }
        }
    }

    private func read(_ entry: Revision, asCopy: Bool,
                      progress: (Int) throws -> Void) throws -> Archive {
        let file = try coordinated(folder) { root in
            let current = try heads(in: root, village: entry.village)
            guard current.contains(entry) else { throw Problem.changed }
            guard asCopy || current.count == 1 else { throw Problem.conflict }
            return directory(in: root, for: entry.village).appendingPathComponent(entry.filename)
        }
        if !FileManager.default.fileExists(atPath: file.path) {
            try? FileManager.default.startDownloadingUbiquitousItem(at: file)
            throw Problem.waiting
        }
        let state = try file.resourceValues(forKeys: [.ubiquitousItemDownloadingStatusKey])
        if state.ubiquitousItemDownloadingStatus == .notDownloaded {
            try FileManager.default.startDownloadingUbiquitousItem(at: file)
            throw Problem.waiting
        }
        let data = try coordinated(file) { try VillageTransfer.read($0) }
        let archive = try VillageTransfer.restoreShared(data, village: entry.village,
                                                        revision: entry.id, progress: progress)
        guard archive.world.day == entry.day, archive.region?.name == entry.region else { throw Problem.damaged }
        return archive
    }

    func receive(_ entry: Revision, asCopy: Bool = false,
                 progress: (Int) throws -> Void = { _ in }) throws -> Archive {
        try access {
            let archive = try read(entry, asCopy: asCopy, progress: progress)
            try coordinated(folder) { root in
                let current = try heads(in: root, village: entry.village)
                guard current.contains(entry) else { throw Problem.changed }
                guard asCopy || current.count == 1 else { throw Problem.conflict }
            }
            return archive
        }
    }

    /// The local Store revision is unrelated to the shared checkpoint UUID.
    /// Compare histories up to the earlier tick, never file dates or counters
    /// incremented by autosave. Extra commands at the same tick are ordered.
    private static func relation(_ a: Archive, to b: Archive) throws -> Relation {
        guard a.dynamics == b.dynamics, a.id == b.id, a.origin == b.origin,
              try VillageTransfer.canonical(a.world.setting) == VillageTransfer.canonical(b.world.setting),
              try VillageTransfer.canonical(a.region) == VillageTransfer.canonical(b.region) else { return .different }
        let n = min(a.commands.count, b.commands.count)
        guard try VillageTransfer.canonical(Array(a.commands.prefix(n))) ==
                VillageTransfer.canonical(Array(b.commands.prefix(n))) else { return .different }
        if a.world.tick == b.world.tick && a.commands.count == b.commands.count {
            return try VillageTransfer.canonical(a.world) == VillageTransfer.canonical(b.world) ? .same : .different
        }
        func extends(_ after: Archive, _ before: Archive) -> Bool {
            after.world.tick >= before.world.tick && after.commands.count >= before.commands.count &&
                (after.commands.count == before.commands.count ||
                 after.commands[before.commands.count].tick >= before.world.tick)
        }
        if extends(a, b) { return .later }
        if extends(b, a) { return .earlier }
        return .different
    }

    /// Publish at a deliberate transfer point. If two devices publish before
    /// either sees the other's file, both UUID-named files still survive.
    @discardableResult
    func publish(_ archive: Archive, progress: (Int) throws -> Void = { _ in }) throws -> Revision {
        guard archive.dynamics == 13, archive.migration == nil, archive.world.season != nil,
              let name = archive.region?.name, ["広島湾", "函館湾"].contains(name),
              !archive.commands.contains(where: { $0.kind == 10 || $0.agreement != nil }) else {
            throw Problem.unsupportedVillage
        }
        return try access {
            let current = try coordinated(folder) { try heads(in: $0, village: archive.id) }
            guard current.count <= 1 else { throw Problem.conflict }
            if let head = current.first {
                let older = try read(head, asCopy: false) { try progress($0 / 2) }
                switch try Self.relation(archive, to: older) {
                case .same:
                    try progress(100)
                    return head
                case .earlier: throw Problem.newer
                case .different: throw Problem.conflict
                case .later: break
                }
            }
            let entry = Revision(village: archive.id, id: UUID(), parent: current.first?.id,
                                 north: name == "函館湾", day: archive.world.day)
            var wire = archive
            wire.revision = entry.id
            wire.snapshots = []
            wire.agentRequests = nil
            let data = try PropertyListEncoder().encode(wire)
            _ = try VillageTransfer.restoreShared(data, village: entry.village, revision: entry.id) {
                try progress(current.isEmpty ? $0 : 50 + $0 / 2)
            }
            // Recheck after replay and coordinate the directory change as a
            // unit. A file provider may still publish another leaf later.
            try coordinated(folder, writing: true) { root in
                try progress(100)
                guard try heads(in: root, village: archive.id) == current else { throw Problem.changed }
                let dir = directory(in: root, for: archive.id)
                let fm = FileManager.default
                try fm.createDirectory(at: dir, withIntermediateDirectories: true)
                guard try Self.isDirectory(dir) else { throw Problem.damaged }
                let temp = dir.appendingPathComponent(".\(entry.id.uuidString).pending")
                defer { try? fm.removeItem(at: temp) }
                try data.write(to: temp, options: .withoutOverwriting)
                try fm.moveItem(at: temp, to: dir.appendingPathComponent(entry.filename))
            }
            return entry
        }
    }

    /// Install the verified archive in the ordinary local save directory.
    /// Replace only a known earlier record and use Store's revision check.
    static func install(_ remote: Archive, in directory: URL, asCopy: Bool = false,
                        at date: Date = Date()) throws -> Received {
        var next = remote
        if asCopy { next.id = UUID() }
        let fm = FileManager.default
        if !asCopy {
            var matches = [(Store, Archive)]()
            for file in try children(directory) where file.pathExtension == "plist" {
                let store = Store(url: file)
                if let local = try? store.load(), local.id == next.id { matches.append((store, local)) }
            }
            guard matches.count <= 1 else { throw Problem.localConflict }
            if let (store, local) = matches.first {
                switch try relation(local, to: next) {
                case .same, .later:
                    next = local
                    let previous = next.lastWall
                    next.lastWall = max(next.lastWall ?? 0, CivilOrigin.instant(date))
                    if next.lastWall != previous { try store.save(&next) }
                    return Received(store: store, archive: next, keptLocal: true)
                case .different:
                    throw Problem.localConflict
                case .earlier:
                    next.generation = local.generation
                    next.revision = local.revision
                    next.agentRequests = local.agentRequests
                    next.lastWall = max(local.lastWall ?? 0, next.lastWall ?? 0, CivilOrigin.instant(date))
                    try store.save(&next)
                    return Received(store: store, archive: next, keptLocal: false)
                }
            }
        }
        next.generation = 0
        next.revision = UUID()
        next.lastWall = max(next.lastWall ?? 0, CivilOrigin.instant(date))
        let store = Store(url: directory.appendingPathComponent(UUID().uuidString + ".plist"))
        guard !fm.fileExists(atPath: store.url.path) else { throw StoreError.conflict }
        try store.save(&next)
        return Received(store: store, archive: next, keptLocal: false)
    }

    static func work<T>(_ operation: @escaping @Sendable () throws -> T) async throws -> T {
        try await withCheckedThrowingContinuation { result in
            ReplayWorker.run("village.sync", quality: .userInitiated) {
                result.resume(with: Result { try operation() })
            }
        }
    }
}
