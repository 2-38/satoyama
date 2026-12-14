import Foundation

/// Only for command-line studies and tests. A failed measurement is an
/// unsuccessful command, not a reason to crash the app running the study.
/// This does not handle signals or change how real crashes are reported.
enum Study {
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
