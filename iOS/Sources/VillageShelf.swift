import Foundation

enum MobileLand: String, CaseIterable, Identifiable {
    case hiroshima, hakodate
    var id: Self { self }
    var name: String { self == .hiroshima ? "広島湾" : "函館湾" }
    var area: String { self == .hiroshima ? "瀬戸内海" : "北海道" }
    var region: Region { Region.japan(self == .hakodate) }
    var caption: String {
        self == .hiroshima ? "島に囲まれた穏やかな海と、温暖な森。" : "山と海にはさまれた港と、雪の積もる冬。"
    }

    func start(seed: UInt64, afternoon: Bool, now: Date = Date()) -> Archive {
        // Both maps use Japan's civil calendar, even when the device is abroad.
        // A daylight start changes only the village clock, never the absence cursor.
        let japan = TimeZone(secondsFromGMT: 9 * 3600)!
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = japan
        let date = afternoon ? calendar.startOfDay(for: now).addingTimeInterval(13 * 3600) : now
        let place = region
        var village = Archive.natural(seed: seed, setting: place.villageSetting(),
                                      region: place, at: date, zone: japan)
        village.lastWall = CivilOrigin.instant(now)
        return village
    }
}

// Entries are just summaries. Listing the shelf must never run an absence,
// migrate a save, or rewrite a file whose version we don't understand.
struct VillageCard: Identifiable {
    let id: UUID
    let location: String
    let day, population: Int
    let phase: String
    let saved: Date
    let seed: UInt64

    init(slot: UUID, village: Archive) {
        id = slot
        let world = village.world
        location = village.region?.name ?? "山里"
        day = world.day
        population = world.population
        phase = world.settlement
        saved = village.saved
        seed = village.origin
    }
}

struct VillageShelf {
    let root: URL
    static var local: Self {
        Self(root: URL.applicationSupportDirectory.appending(path: "Villages", directoryHint: .isDirectory))
    }

    func store(for slot: UUID) -> Store {
        Store(url: root.appendingPathComponent(slot.uuidString).appendingPathExtension("plist"))
    }

    struct Listing {
        var cards: [VillageCard] = []
        var unavailable = 0
    }

    func list() throws -> Listing {
        let fm = FileManager.default
        try fm.createDirectory(at: root, withIntermediateDirectories: true)
        let files = try fm.contentsOfDirectory(at: root, includingPropertiesForKeys: nil,
                                               options: [.skipsHiddenFiles])
        var result = Listing()
        for file in files where file.pathExtension == "plist" {
            guard let slot = UUID(uuidString: file.deletingPathExtension().lastPathComponent),
                  let village = try? autoreleasepool(invoking: { try open(slot) }) else {
                result.unavailable += 1
                continue
            }
            result.cards.append(VillageCard(slot: slot, village: village))
        }
        result.cards.sort { $0.saved > $1.saved }
        return result
    }

    func open(_ slot: UUID) throws -> Archive {
        let village = try store(for: slot).load()
        guard village.world.season != nil, village.dynamics == 13 else { throw StoreError.version }
        return village
    }

    // A slot belongs to this device. Distinct copies of the same village can
    // coexist and keep the original lineage, without sharing a save target.
    func insert(_ original: Archive) throws -> (UUID, Archive) {
        guard original.world.season != nil, original.dynamics == 13 else { throw StoreError.version }
        var village = original
        let slot = UUID()
        try store(for: slot).save(&village)
        return (slot, village)
    }
}
