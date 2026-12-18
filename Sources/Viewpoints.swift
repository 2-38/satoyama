import Foundation
import simd

/// World-space camera framing stored independently of simulation state.
struct ViewpointPose: Codable, Equatable {
    var center: V
    var yaw: Float
    var pitch: Float
    var radius: Float

    var eye: V { center + (dir(yaw) * cos(pitch) + up * sin(pitch)) * radius }

    var tourPose: TourPose { TourPose(center: center, yaw: yaw, pitch: pitch, radius: radius) }

    init(center: V, yaw: Float, pitch: Float, radius: Float) {
        self.center = center
        self.yaw = yaw
        self.pitch = pitch
        self.radius = radius
    }

    init(_ pose: TourPose) {
        self.init(center: pose.center, yaw: pose.yaw, pitch: pose.pitch, radius: pose.radius)
    }

    var isFinite: Bool {
        center.x.isFinite && center.y.isFinite && center.z.isFinite &&
        yaw.isFinite && pitch.isFinite && radius.isFinite && radius > 0
    }

    static func normalizeAngle(_ angle: Float) -> Float {
        guard angle.isFinite else { return 0 }
        if angle > -Float.pi && angle <= Float.pi { return angle }
        let normalized = atan2(sin(angle), cos(angle))
        return normalized.isFinite ? normalized : 0
    }

    /// Reject non-finite or non-positive radii, normalize yaw, clamp pitch away
    /// from gimbal lock, clamp to world bounds, and keep the eye above ground.
    func sanitized(for world: World) -> ViewpointPose? {
        guard isFinite else { return nil }
        let volcano = world.setting.volcano
        let xLimit: Float = volcano ? 1496 : 36
        let zMin: Float = volcano ? -1496 : (world.setting.coastline ? -88 : -36)
        let zMax: Float = volcano ? 1496 : 36
        let yMin: Float = volcano ? -10 : -6
        let yMax: Float = volcano ? 420 : 48
        let maxRadius: Float = volcano ? 6800 : 230
        let minRadius: Float = 0.01

        var out = ViewpointPose(
            center: V(
                max(-xLimit, min(xLimit, center.x)),
                max(yMin, min(yMax, center.y)),
                max(zMin, min(zMax, center.z))
            ),
            yaw: Self.normalizeAngle(yaw),
            pitch: max(-0.58, min(1.51, pitch)),
            radius: max(minRadius, min(maxRadius, radius))
        )
        let e = out.eye
        let margin: Float = volcano ? 0.45 : min(0.18, max(0.01, out.radius * 0.35))
        let minY: Float = volcano ? Cone.height(P(e.x, e.z)) + margin : floorY(P(e.x, e.z)) + margin
        if e.y < minY && out.radius > 0.05 {
            let ratio = max(-0.98, min(0.98, (minY - out.center.y) / out.radius))
            let needed = asin(ratio)
            if needed.isFinite {
                out.pitch = max(out.pitch, min(1.51, needed))
            }
        }
        return out.isFinite ? out : nil
    }

    func isNearlyEqual(_ other: ViewpointPose) -> Bool {
        guard isFinite && other.isFinite else { return false }
        let posTol = max(0.12, min(radius, other.radius) * 0.015)
        let dPos = distance(center, other.center)
        let dYaw = abs(atan2(sin(yaw - other.yaw), cos(yaw - other.yaw)))
        let dPitch = abs(pitch - other.pitch)
        let rRatio = abs(radius - other.radius) / max(0.01, max(radius, other.radius))
        return dPos <= posTol && dYaw <= 0.03 && dPitch <= 0.03 && rRatio <= 0.04
    }
}

struct ViewpointBookmark: Codable, Equatable {
    static let maxNameLength = 24
    let id: UUID
    var name: String
    var pose: ViewpointPose
    let createdAt: Date

    static func sanitizeName(_ raw: String) -> String {
        let cleaned = raw.unicodeScalars.map { scalar -> Character in
            CharacterSet.controlCharacters.contains(scalar) ? " " : Character(scalar)
        }
        let collapsed = String(cleaned)
            .split(whereSeparator: { $0.isWhitespace })
            .joined(separator: " ")
        return String(collapsed.prefix(maxNameLength))
    }
}

struct ViewpointHistory {
    static let capacity = 40
    private(set) var backStack = [ViewpointPose]()
    private(set) var forwardStack = [ViewpointPose]()

    var canGoBack: Bool { !backStack.isEmpty }
    var canGoForward: Bool { !forwardStack.isEmpty }

    mutating func clear() {
        backStack.removeAll()
        forwardStack.removeAll()
    }

    mutating func recordBeforeJump(from current: ViewpointPose, to destination: ViewpointPose?, in world: World) {
        guard let from = current.sanitized(for: world) else { return }
        if let dest = destination?.sanitized(for: world), from.isNearlyEqual(dest) { return }
        if let last = backStack.last, last.isNearlyEqual(from) {
            forwardStack.removeAll()
            return
        }
        backStack.append(from)
        if backStack.count > Self.capacity {
            backStack.removeFirst(backStack.count - Self.capacity)
        }
        forwardStack.removeAll()
    }

    mutating func stepBack(from current: ViewpointPose?, in world: World) -> ViewpointPose? {
        let currentClean = current?.sanitized(for: world)
        while let candidate = backStack.popLast() {
            guard let target = candidate.sanitized(for: world) else { continue }
            if let cur = currentClean, target.isNearlyEqual(cur) { continue }
            if let cur = currentClean, forwardStack.last?.isNearlyEqual(cur) != true {
                forwardStack.append(cur)
                if forwardStack.count > Self.capacity {
                    forwardStack.removeFirst(forwardStack.count - Self.capacity)
                }
            }
            return target
        }
        return nil
    }

    mutating func stepForward(from current: ViewpointPose?, in world: World) -> ViewpointPose? {
        let currentClean = current?.sanitized(for: world)
        while let candidate = forwardStack.popLast() {
            guard let target = candidate.sanitized(for: world) else { continue }
            if let cur = currentClean, target.isNearlyEqual(cur) { continue }
            if let cur = currentClean, backStack.last?.isNearlyEqual(cur) != true {
                backStack.append(cur)
                if backStack.count > Self.capacity {
                    backStack.removeFirst(backStack.count - Self.capacity)
                }
            }
            return target
        }
        return nil
    }
}

enum ViewpointSaveResult: Equatable {
    case added(index: Int, bookmark: ViewpointBookmark)
    case duplicate(index: Int, bookmark: ViewpointBookmark)
    case full(limit: Int)
    case invalidPose
}

struct ViewpointBook {
    static let maxBookmarks = 12
    private(set) var bookmarks = [ViewpointBookmark]()
    private(set) var tourIDs = [UUID]()
    private(set) var shareTourWithSaver = false
    var history = ViewpointHistory()

    enum TourSelectionChange: Equatable {
        case added(order: Int)
        case removed
        case full(limit: Int)
        case missing
    }

    var isFull: Bool { bookmarks.count >= Self.maxBookmarks }

    var snapshot: ViewpointSnapshot {
        ViewpointSnapshot(bookmarks: bookmarks, tourIDs: tourIDs, shareTourWithSaver: shareTourWithSaver).sanitized()
    }

    func activeIndex(for pose: ViewpointPose, in world: World) -> Int? {
        guard let clean = pose.sanitized(for: world) else { return nil }
        return bookmarks.firstIndex { $0.pose.isNearlyEqual(clean) }
    }

    func tourOrder(of id: UUID) -> Int? {
        tourIDs.firstIndex(of: id)
    }

    func tourBookmarks() -> [ViewpointBookmark] {
        tourIDs.compactMap { id in bookmarks.first(where: { $0.id == id }) }
    }

    func tourPoses(in world: World) -> [TourPose] {
        tourBookmarks().compactMap { $0.pose.sanitized(for: world)?.tourPose }
    }

    mutating func applySnapshot(_ next: ViewpointSnapshot) {
        let clean = next.sanitized()
        bookmarks = clean.bookmarks
        tourIDs = clean.tourIDs
        shareTourWithSaver = clean.shareTourWithSaver
    }

    private mutating func reconcileTourSelection() {
        let validIDs = Set(bookmarks.map(\.id))
        var seen = Set<UUID>()
        tourIDs = tourIDs.filter { validIDs.contains($0) && seen.insert($0).inserted }
        if tourIDs.count > SceneryTourSchedule.maxStops {
            tourIDs = Array(tourIDs.prefix(SceneryTourSchedule.maxStops))
        }
        if tourIDs.isEmpty {
            shareTourWithSaver = false
        }
    }

    mutating func replaceBookmarks(_ loaded: [ViewpointBookmark]) {
        bookmarks = Array(loaded.prefix(Self.maxBookmarks))
        reconcileTourSelection()
    }

    mutating func toggleTourStop(at index: Int) -> TourSelectionChange {
        guard bookmarks.indices.contains(index) else { return .missing }
        let id = bookmarks[index].id
        if let existing = tourIDs.firstIndex(of: id) {
            tourIDs.remove(at: existing)
            if tourIDs.isEmpty { shareTourWithSaver = false }
            return .removed
        }
        guard tourIDs.count < SceneryTourSchedule.maxStops else {
            return .full(limit: SceneryTourSchedule.maxStops)
        }
        tourIDs.append(id)
        return .added(order: tourIDs.count - 1)
    }

    mutating func clearTourSelection() {
        tourIDs.removeAll()
        shareTourWithSaver = false
    }

    @discardableResult
    mutating func setShareTourWithSaver(_ enabled: Bool) -> Bool {
        shareTourWithSaver = enabled && !tourIDs.isEmpty
        return shareTourWithSaver
    }

    mutating func register(_ pose: ViewpointPose, name: String? = nil, hint: String? = nil,
                           in world: World, at date: Date = Date()) -> ViewpointSaveResult {
        guard let clean = pose.sanitized(for: world) else { return .invalidPose }
        if let index = bookmarks.firstIndex(where: { $0.pose.isNearlyEqual(clean) }) {
            return .duplicate(index: index, bookmark: bookmarks[index])
        }
        guard bookmarks.count < Self.maxBookmarks else {
            return .full(limit: Self.maxBookmarks)
        }
        let existing = bookmarks.map(\.name)
        let preferred = name.map(ViewpointBookmark.sanitizeName) ?? ""
        let finalName = preferred.isEmpty
            ? Self.suggestedName(for: clean, hint: hint, in: world, existing: existing)
            : Self.disambiguate(preferred, existing: existing)
        let entry = ViewpointBookmark(id: UUID(), name: finalName, pose: clean, createdAt: date)
        bookmarks.append(entry)
        return .added(index: bookmarks.count - 1, bookmark: entry)
    }

    mutating func update(at index: Int, pose: ViewpointPose, in world: World) -> ViewpointBookmark? {
        guard bookmarks.indices.contains(index), let clean = pose.sanitized(for: world) else { return nil }
        bookmarks[index].pose = clean
        return bookmarks[index]
    }

    mutating func rename(at index: Int, to rawName: String) -> ViewpointBookmark? {
        guard bookmarks.indices.contains(index) else { return nil }
        let clean = ViewpointBookmark.sanitizeName(rawName)
        guard !clean.isEmpty else { return nil }
        bookmarks[index].name = clean
        return bookmarks[index]
    }

    mutating func remove(at index: Int) -> ViewpointBookmark? {
        guard bookmarks.indices.contains(index) else { return nil }
        let removed = bookmarks.remove(at: index)
        reconcileTourSelection()
        return removed
    }

    @discardableResult
    mutating func removeAll() -> Int {
        let count = bookmarks.count
        bookmarks.removeAll()
        tourIDs.removeAll()
        shareTourWithSaver = false
        return count
    }

    func recall(at index: Int, in world: World) -> (bookmark: ViewpointBookmark, pose: ViewpointPose)? {
        guard bookmarks.indices.contains(index) else { return nil }
        guard let clean = bookmarks[index].pose.sanitized(for: world) else { return nil }
        return (bookmarks[index], clean)
    }

    static func disambiguate(_ base: String, existing: [String]) -> String {
        let trimmed = ViewpointBookmark.sanitizeName(base)
        let root = trimmed.isEmpty ? "視点" : trimmed
        if !existing.contains(root) { return root }
        var n = 2
        while true {
            let suffix = " \(n)"
            let maxRoot = max(1, ViewpointBookmark.maxNameLength - suffix.count)
            let candidate = String(root.prefix(maxRoot)) + suffix
            if !existing.contains(candidate) { return candidate }
            n += 1
        }
    }

    static func suggestedName(for pose: ViewpointPose, hint: String? = nil,
                              in world: World, existing: [String]) -> String {
        if let hint {
            let clean = ViewpointBookmark.sanitizeName(hint)
            if !clean.isEmpty { return disambiguate(clean, existing: existing) }
        }
        let base: String
        let p = P(pose.center.x, pose.center.z)
        if world.setting.volcano && pose.radius >= 1200 {
            base = "火山の全景"
        } else if world.setting.volcano && max(abs(p.x), abs(p.y)) > 48 {
            base = "火山のふもと"
        } else if !world.setting.volcano && pose.radius >= 90 {
            base = world.setting.coastline ? "湾の全景" : "里山の全景"
        } else if world.setting.coastline && world.hasHarbour && distance(p, P(-11.04, -48.73)) < 6.5 {
            base = "対岸の作業場"
        } else if world.setting.coastline && p.y < -26 {
            base = world.hasHarbour ? "港のあたり" : "海辺"
        } else if world.hasBridge && (distance(p, .zero) < 6.5 || distance(p, P(2.9, -2.7)) < 3.2) {
            base = "橋のそば"
        } else if let lotBase = nearestLotLabel(to: p, in: world) {
            base = lotBase
        } else if abs(p.x - stream(p.y)) < 5.0 && abs(p.y) <= 32 {
            base = p.y > 10 ? "川の上流" : p.y < -10 ? "川の下流" : "川辺"
        } else if p.x > 10 {
            base = "東のあたり"
        } else if p.x < -10 {
            base = "西のあたり"
        } else if p.y > 10 {
            base = "南のあたり"
        } else if p.y < -10 {
            base = "北のあたり"
        } else {
            base = world.isWilderness ? "森のあたり" : "集落のあたり"
        }
        return disambiguate(base, existing: existing)
    }

    private static func nearestLotLabel(to point: P, in world: World) -> String? {
        var bestDist: Float = 5.5
        var bestUse: Use?
        for j in world.lots.indices {
            let use = world.lots[j].use
            if use == .vacant { continue }
            let d = distance(point, world.site(j))
            if d < bestDist {
                bestDist = d
                bestUse = use
            }
        }
        guard let use = bestUse else { return nil }
        switch use {
        case .farm: return "畑のそば"
        case .home: return "家のそば"
        case .shop: return "店のそば"
        case .mill: return "作業場のそば"
        case .flat: return "集合住宅のそば"
        case .tower: return "ビルのそば"
        case .vacant: return nil
        }
    }
}

/// Per-world sidecar file kept in a sibling Viewpoints/ directory so camera
/// bookmarks never alter simulation archives, replay logs, or playable slot lists.
struct ViewpointFile: Codable {
    var format = 1
    var worldID: UUID
    var origin: UInt64
    var volcano: Bool
    var coastline: Bool
    var regionName: String?
    var bookmarks: [ViewpointBookmark]
    var tourIDs: [UUID]?
    var shareTourWithSaver: Bool?
}

struct ViewpointStore {
    let directory: URL?

    static func folder(beside worldStoreURL: URL) -> URL {
        worldStoreURL.deletingLastPathComponent().appendingPathComponent("Viewpoints", isDirectory: true)
    }

    func fileURL(for worldID: UUID) -> URL? {
        directory?.appendingPathComponent(worldID.uuidString + ".plist")
    }

    func loadState(for archive: Archive) -> ViewpointSnapshot {
        guard let url = fileURL(for: archive.id),
              FileManager.default.fileExists(atPath: url.path),
              let data = try? Data(contentsOf: url),
              let file = try? PropertyListDecoder().decode(ViewpointFile.self, from: data) else {
            return .empty
        }
        guard file.format == 1,
              file.worldID == archive.id,
              file.origin == archive.origin,
              file.volcano == archive.world.setting.volcano,
              file.coastline == archive.world.setting.coastline,
              file.regionName == archive.region?.name else {
            return .empty
        }
        var seenIDs = Set<UUID>()
        var result = [ViewpointBookmark]()
        for item in file.bookmarks {
            guard seenIDs.insert(item.id).inserted else { continue }
            guard let cleanPose = item.pose.sanitized(for: archive.world) else { continue }
            let cleanName = ViewpointBookmark.sanitizeName(item.name)
            guard !cleanName.isEmpty else { continue }
            result.append(ViewpointBookmark(id: item.id, name: cleanName, pose: cleanPose, createdAt: item.createdAt))
            if result.count >= ViewpointBook.maxBookmarks { break }
        }
        return ViewpointSnapshot(
            bookmarks: result,
            tourIDs: file.tourIDs ?? [],
            shareTourWithSaver: file.shareTourWithSaver ?? false
        ).sanitized()
    }

    func load(for archive: Archive) -> [ViewpointBookmark] {
        loadState(for: archive).bookmarks
    }

    @discardableResult
    func save(_ state: ViewpointSnapshot, for archive: Archive) -> Bool {
        let clean = state.sanitized()
        guard let url = fileURL(for: archive.id) else { return true }
        let fm = FileManager.default
        if clean.bookmarks.isEmpty {
            let folder = url.deletingLastPathComponent()
            var isDir: ObjCBool = false
            if fm.fileExists(atPath: folder.path, isDirectory: &isDir) {
                guard isDir.boolValue else { return false }
                if fm.fileExists(atPath: url.path) {
                    return (try? fm.removeItem(at: url)) != nil
                }
            }
            return true
        }
        do {
            try fm.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            let payload = ViewpointFile(
                format: 1,
                worldID: archive.id,
                origin: archive.origin,
                volcano: archive.world.setting.volcano,
                coastline: archive.world.setting.coastline,
                regionName: archive.region?.name,
                bookmarks: Array(clean.bookmarks.prefix(ViewpointBook.maxBookmarks)),
                tourIDs: clean.tourIDs.isEmpty ? nil : clean.tourIDs,
                shareTourWithSaver: clean.shareTourWithSaver ? true : nil
            )
            let encoder = PropertyListEncoder()
            encoder.outputFormat = .binary
            let data = try encoder.encode(payload)
            try data.write(to: url, options: .atomic)
            return true
        } catch {
            return false
        }
    }

    @discardableResult
    func save(_ bookmarks: [ViewpointBookmark], for archive: Archive) -> Bool {
        save(ViewpointSnapshot(bookmarks: bookmarks, tourIDs: [], shareTourWithSaver: false), for: archive)
    }
}
