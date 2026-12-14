import Foundation

/// Only for command-line studies and tests. A failed measurement is an
/// unsuccessful command, not a reason to crash the app running the study.
/// This does not handle signals or change how real crashes are reported.
enum Study {
    enum Launch: Equatable {
        case application
        case movieFrames
        case fixture(UUID, String)
        case report(String)
    }

    // Never turn a malformed command into a normal launch of the player's world.
    // Validate before NSApplication, Metal or any preferences are initialized.
    static func launch(_ args: [String]) -> Launch {
        if args.contains("--movie-frames") {
            require(args == ["--movie-frames"], "unexpected movie helper arguments")
            return .movieFrames
        }
        if args.contains("--saver-fixture") {
            guard args.count == 3, args[0] == "--saver-fixture",
                  let id = UUID(uuidString: args[1]), !args[2].isEmpty, !args[2].hasPrefix("-") else {
                fail("expected --saver-fixture UUID action")
            }
            return .fixture(id, args[2])
        }
        if let i = args.firstIndex(of: "--report") {
            require(i+1 < args.count && !args[i+1].isEmpty && !args[i+1].hasPrefix("-")
                    && args.lastIndex(of: "--report") == i, "expected --report name")
            return .report(args[i+1])
        }
        if args.contains("--benchmark") && args.contains("--days") {
            require(args.last.flatMap { UInt64($0) } != nil, "expected --days and a numeric seed")
        }
        return .application
    }

    static func validateFrames(_ frames: Int, file: StaticString = #fileID, line: UInt = #line) {
        require(frames > 0 && frames <= Int.max / 1600, "invalid movie frame count", file: file, line: line)
    }

    static func fail(_ reason: String = "check failed",
                     file: StaticString = #fileID, line: UInt = #line) -> Never {
        let message = "\(file):\(line): study failed: \(reason)\n"
        try? FileHandle.standardError.write(contentsOf: Data(message.utf8))
        exit(EXIT_FAILURE)
    }

    static func require(_ condition: @autoclosure () -> Bool,
                        _ reason: @autoclosure () -> String = "check failed",
                        file: StaticString = #fileID, line: UInt = #line) {
        if !condition() { fail(reason(), file: file, line: line) }
    }

    static func value<T>(_ item: T?, _ reason: String = "missing value",
                         file: StaticString = #fileID, line: UInt = #line) -> T {
        guard let item else { fail(reason, file: file, line: line) }
        return item
    }

    static func run<T>(file: StaticString = #fileID, line: UInt = #line,
                       _ body: () throws -> T) -> T {
        do { return try body() }
        catch { fail(String(describing: error), file: file, line: line) }
    }
}
