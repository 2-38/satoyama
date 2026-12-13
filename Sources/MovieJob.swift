import Foundation
import Darwin

/// Record what the save panel authorized. A long export must not replace a
/// different file that arrived at the same path while the movie was rendering.
struct MovieDestination {
    private struct Version: Equatable {
        let device: dev_t, inode: ino_t, size: off_t
        let seconds, nanoseconds: Int

        static func read(_ url: URL) throws -> Version? {
            var item = stat()
            if lstat(url.path, &item) != 0 {
                if errno == ENOENT { return nil }
                throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO)
            }
            guard (item.st_mode & S_IFMT) == S_IFREG else { throw CocoaError(.fileWriteFileExists) }
            return Version(device: item.st_dev, inode: item.st_ino, size: item.st_size,
                           seconds: item.st_ctimespec.tv_sec, nanoseconds: item.st_ctimespec.tv_nsec)
        }
    }

    let url: URL
    private let version: Version?

    init(_ url: URL) throws {
        guard url.isFileURL, url.pathExtension.lowercased() == "mp4" else {
            throw CocoaError(.fileWriteInvalidFileName)
        }
        self.url = url
        self.version = try Version.read(url)
    }

    func commit(_ movie: URL) throws {
        guard let finished = try Version.read(movie), finished.size > 0 else { throw MovieFailure.encode }
        guard try Version.read(url) == version else { throw CocoaError(.fileWriteFileExists) }
        // The replacement directory and target are on the same volume.
        let flags = version == nil ? UInt32(RENAME_EXCL) : 0
        guard renamex_np(movie.path, url.path, flags) == 0 else {
            throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO)
        }
    }
}

/// The child renders with its own Metal caches. Only the frame-building
/// process receives a copy of the history over stdin. No save file is staged.
final class MovieJob: @unchecked Sendable {
    private let lock = NSLock()
    private var child: Process?
    private var cancelled = false
    private var committed = false

    @discardableResult func cancel() -> Bool {
        lock.lock()
        defer { lock.unlock() }
        if committed { return false }
        cancelled = true
        if let p = child, p.isRunning { p.terminate() }
        return true
    }

    var isCancelled: Bool { lock.withLock { cancelled } }

    func write(_ film: MovieRequest, to destination: MovieDestination,
               progress: @escaping (Int) -> Void) throws {
        guard !isCancelled, let executable = Bundle.main.executableURL else { throw MovieFailure.interrupted }
        let fm = FileManager.default
        let stage = try fm.url(for: .itemReplacementDirectory, in: .userDomainMask,
                               appropriateFor: destination.url, create: true)
        defer { try? fm.removeItem(at: stage) }
        let source = try PropertyListEncoder().encode(film)
        let p = Process(), input = Pipe(), output = Pipe()
        p.executableURL = executable
        p.arguments = ["--movie-frames"]
        p.currentDirectoryURL = stage
        p.qualityOfService = .utility
        p.standardInput = input
        p.standardOutput = output
        let pipe = input.fileHandleForWriting
        _ = fcntl(pipe.fileDescriptor, F_SETNOSIGPIPE, 1)
        try lock.withLock {
            if cancelled { throw MovieFailure.interrupted }
            try p.run()
            child = p
        }
        defer {
            if p.isRunning { p.terminate(); p.waitUntilExit() }
            lock.withLock { child = nil }
        }
        do {
            try pipe.write(contentsOf: source)
            try pipe.close()
        } catch {
            try? pipe.close()
            throw error
        }
        var pending = Data()
        var complete = false
        let t = film.timeline
        var fd = pollfd(fd: output.fileHandleForReading.fileDescriptor, events: Int16(POLLIN), revents: 0)
        while true {
            // Progress is produced throughout the job. An unresponsive codec
            // must not leave the player's panel waiting indefinitely.
            let ready = poll(&fd, 1, 90_000)
            if ready < 0 && errno == EINTR { continue }
            guard ready > 0, fd.revents & Int16(POLLERR | POLLNVAL) == 0 else {
                throw MovieFailure.encode
            }
            let bytes = output.fileHandleForReading.availableData
            if bytes.isEmpty { break }
            pending.append(bytes)
            while let end = pending.firstIndex(of: 10) {
                let line = String(decoding: pending[..<end], as: UTF8.self)
                pending.removeSubrange(...end)
                if line.hasPrefix("progress "), let value = Int(line.dropFirst(9)), (0...99).contains(value) {
                    progress(value)
                }
                if line == "movie \(t.first) \(t.last) \(t.frames)" { complete = true }
            }
        }
        p.waitUntilExit()
        try lock.withLock {
            if cancelled { throw MovieFailure.interrupted }
            guard complete, p.terminationReason == .exit, p.terminationStatus == 0 else {
                throw MovieFailure.encode
            }
            try destination.commit(stage.appendingPathComponent(MovieRender.file))
            committed = true
        }
    }
}
