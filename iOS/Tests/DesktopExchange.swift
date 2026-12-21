import Foundation

// Compile with the desktop test source list, without MOBILE, UIKit, or any
// iOS helpers. Only pass synthetic files created by the simulator study.
@main
struct DesktopExchange {
    static func identical<T: Encodable>(_ a: T, _ b: T) throws -> Bool {
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        return try encoder.encode(a) == encoder.encode(b)
    }

    enum Failure: Error { case mismatch, unsafeOutput }

    static func main() throws {
        let args = CommandLine.arguments
        guard args.count >= 2 else { throw Failure.unsafeOutput }
        let output = URL(fileURLWithPath: args[1], isDirectory: true)
        guard !FileManager.default.fileExists(atPath: output.path) else { throw Failure.unsafeOutput }
        try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
        let future = args.dropFirst(2).contains("--future")
        for input in args.dropFirst(2) where input != "--future" {
            let url = URL(fileURLWithPath: input)
            let data = try Data(contentsOf: url)
            var loaded = try Store(url: url).load()
            guard loaded.dynamics == 13 else { throw Failure.mismatch }
            loaded.snapshots = []
            let replay = loaded.past(loaded.world.tick)
            guard try identical(loaded.world, replay.world),
                  try Data(contentsOf: url) == data else { throw Failure.mismatch }
            // Advance and save to a *different* file with the Mac implementation.
            loaded.advanceCalendar(Season.day)
            let next = Store(url: output.appendingPathComponent(UUID().uuidString + ".plist"))
            try next.save(&loaded)
            guard try identical(loaded.world, next.load().world), try Data(contentsOf: url) == data else {
                throw Failure.mismatch
            }
            print("MAC_OPENED_MOBILE", loaded.region?.name ?? "-", "restored", replay.world.day,
                  "advanced", loaded.world.day, "unchanged input")
        }

        for north in [false, true] {
            let region = Region.japan(north)
            let zone = TimeZone(secondsFromGMT: 9 * 3600)!
            let date = Date(timeIntervalSince1970: 1_797_220_800)
            var desktop = Archive.natural(seed: 182, setting: region.villageSetting(),
                                          region: region, at: date, zone: zone)
            desktop.advanceCalendar(17 * Season.day)
            desktop.inject(1, P(5, -6))
            guard desktop.inject(2, P(-5.2, 9)) != nil else { throw Failure.mismatch }
            desktop.advanceCalendar(2 * Season.day + 17)
            desktop.inject(5, .zero)
            let file = output.appendingPathComponent(north ? "north.plist" : "south.plist")
            try Store(url: file).save(&desktop)
            print("DESKTOP_FIXTURE_OK", region.name ?? "-", desktop.world.day, desktop.world.tick)
            if future && !north {
                desktop.advanceCalendar(10 * Season.year - (desktop.world.season?.elapsed ?? 0))
                guard desktop.world.day == 3651, desktop.world.horizons.spaceTravel else {
                    throw Failure.mismatch
                }
                try Store(url: output.appendingPathComponent("future.plist")).save(&desktop)
                print("DESKTOP_FUTURE_OK", desktop.world.day, desktop.world.tick, desktop.world.population)
            }
        }
    }
}
