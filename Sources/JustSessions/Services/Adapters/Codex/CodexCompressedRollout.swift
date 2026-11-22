import CZstd
import Foundation

/// Codex compresses the rollout file of a thread that has been idle a while, `rollout-<time>-<id>.jsonl`, to
/// `rollout-<time>-<id>.jsonl.zst` (zstd), and reads it back itself when the thread is resumed. Such a session is read
/// here as it streams out of the decompressor, for its listing, its title and model, and its whole text; the transcript
/// reader, which pages through a file at random, gets a decompressed copy kept in the app's caches. Codex's own file is
/// only ever read.
///
/// Codex may keep a long thread in more than one file: the first, named for the thread, and later segments named
/// `rollout-<time>-<thread id>_<segment id>.jsonl.zst`, each going on from the record the one before ended with. A
/// compressed thread's segments are read after its first file, as one; see `threadFiles(startingWith:)`.
enum CodexCompressedRollout {
    /// The decompressed copies kept for the transcript reader stay under this many bytes in all; the least recently read
    /// are removed first.
    static let decompressedCopiesByteLimit: Int64 = 2 << 30

    static func isCompressed(_ file: URL) -> Bool {
        file.pathExtension == "zst" && file.deletingPathExtension().pathExtension == "jsonl"
    }

    /// `rollout-….jsonl` or `rollout-….jsonl.zst`.
    static func isRolloutFile(_ file: URL) -> Bool {
        file.lastPathComponent.hasPrefix("rollout-") && (file.pathExtension == "jsonl" || isCompressed(file))
    }

    /// A later segment of a thread, `rollout-<time>-<thread id>_<segment id>.jsonl[.zst]`.
    static func isSegment(_ file: URL) -> Bool {
        segmentThreadID(of: file) != nil
    }

    /// The thread a segment file goes on with; nil for a thread's first file.
    static func segmentThreadID(of file: URL) -> String? {
        let stem = rolloutStem(of: file)
        guard let underscore = stem.lastIndex(of: "_") else { return nil }
        let segmentID = String(stem[stem.index(after: underscore)...])
        let threadID = String(stem[..<underscore].suffix(36))
        guard ConversationMetadata.isValidSessionID(segmentID), ConversationMetadata.isValidSessionID(threadID) else {
            return nil
        }
        return threadID
    }

    /// The files a thread's first compressed file starts, in order: it, then the thread's later segments. Just `file` for
    /// a plain file, a segment, or a thread kept in one file.
    static func threadFiles(startingWith file: URL) -> [URL] {
        guard isCompressed(file), !isSegment(file) else { return [file] }
        // `sessions/YYYY/MM/DD/rollout-….jsonl.zst`
        let sessionsDirectory = file.deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
        let threadID = String(rolloutStem(of: file).suffix(36))
        guard ConversationMetadata.isValidSessionID(threadID) else { return [file] }
        return [file] + segmentIndex.segments(ofThread: threadID, in: sessionsDirectory)
    }

    private static let segmentIndex = SegmentIndex()

    /// The name without `.jsonl` or `.jsonl.zst`.
    private static func rolloutStem(of file: URL) -> String {
        let withoutZst = isCompressed(file) ? file.deletingPathExtension() : file
        return withoutZst.deletingPathExtension().lastPathComponent
    }

    /// Every segment file under a `sessions` folder by the thread it goes on with, oldest first, scanned again once it is
    /// older than `maximumAge`. Segments are filed under the day they were written, not the thread's.
    private final class SegmentIndex: @unchecked Sendable {
        static let maximumAge: TimeInterval = 30
        private let lock = NSLock()
        private var scanned: (directory: String, at: Date, segmentsByThread: [String: [URL]])?

        func segments(ofThread threadID: String, in sessionsDirectory: URL) -> [URL] {
            lock.withLock {
                if let scanned, scanned.directory == sessionsDirectory.path,
                   Date().timeIntervalSince(scanned.at) < Self.maximumAge {
                    return scanned.segmentsByThread[threadID] ?? []
                }
                let segmentsByThread = Self.scan(sessionsDirectory)
                scanned = (sessionsDirectory.path, Date(), segmentsByThread)
                return segmentsByThread[threadID] ?? []
            }
        }

        private static func scan(_ sessionsDirectory: URL) -> [String: [URL]] {
            var segmentsByThread: [String: [URL]] = [:]
            for year in subdirectories(of: sessionsDirectory) {
                for month in subdirectories(of: year) {
                    for day in subdirectories(of: month) {
                        for name in (try? FileManager.default.contentsOfDirectory(atPath: day.path)) ?? []
                        where name.contains("_") {
                            let file = day.appendingPathComponent(name)
                            guard CodexCompressedRollout.isRolloutFile(file),
                                  let threadID = CodexCompressedRollout.segmentThreadID(of: file) else { continue }
                            segmentsByThread[threadID, default: []].append(file)
                        }
                    }
                }
            }
            // Named `rollout-<time>-…`, so by name is by when each was started.
            return segmentsByThread.mapValues { $0.sorted { $0.lastPathComponent < $1.lastPathComponent } }
        }

        private static func subdirectories(of directory: URL) -> [URL] {
            ((try? FileManager.default.contentsOfDirectory(atPath: directory.path)) ?? [])
                .filter { Int($0) != nil }
                .map { directory.appendingPathComponent($0, isDirectory: true) }
        }
    }

    /// Hands `body` the decompressed content a chunk at a time, oldest first, until it returns false or the file ends.
    /// Throws when the file is not a regular file, can't be read, or is not valid zstd, and between chunks once the
    /// calling task is cancelled.
    static func forEachChunk(of file: URL, _ body: (Data) throws -> Bool) throws {
        // Opened without following a link or waiting on a FIFO, as `ConversationMetadata.firstLine` opens session files.
        let descriptor = open(file.path, O_RDONLY | O_NONBLOCK | O_NOFOLLOW)
        guard descriptor >= 0 else { throw CodexCompressedRolloutError.unreadable }
        var info = stat()
        guard fstat(descriptor, &info) == 0, info.st_mode & S_IFMT == S_IFREG else {
            close(descriptor)
            throw CodexCompressedRolloutError.unreadable
        }
        let handle = FileHandle(fileDescriptor: descriptor, closeOnDealloc: true)
        defer { try? handle.close() }

        guard let stream = ZSTD_createDStream() else { throw CodexCompressedRolloutError.unreadable }
        defer { ZSTD_freeDStream(stream) }
        guard ZSTD_isError(ZSTD_initDStream(stream)) == 0 else { throw CodexCompressedRolloutError.unreadable }
        let output = UnsafeMutableRawBufferPointer.allocate(byteCount: ZSTD_DStreamOutSize(), alignment: 16)
        defer { output.deallocate() }

        // Hands `body` what the input decompresses to; false once `body` asks to stop.
        func decompress(_ input: Data) throws -> Bool {
            try input.withUnsafeBytes { inputBytes -> Bool in
                var inBuffer = ZSTD_inBuffer(src: inputBytes.baseAddress, size: inputBytes.count, pos: 0)
                // zstd keeps the last byte of a frame until it has handed out all of the frame's content, so consuming
                // the input also flushes the output.
                while inBuffer.pos < inBuffer.size {
                    var outBuffer = ZSTD_outBuffer(dst: output.baseAddress, size: output.count, pos: 0)
                    let result = ZSTD_decompressStream(stream, &outBuffer, &inBuffer)
                    guard ZSTD_isError(result) == 0 else { throw CodexCompressedRolloutError.unreadable }
                    if outBuffer.pos > 0, try !body(Data(bytes: output.baseAddress!, count: outBuffer.pos)) { return false }
                }
                return true
            }
        }

        var continues = true
        while continues {
            try Task.checkCancellation()
            // Each read's buffer is autoreleased; without a pool per read, reading every compressed session at the first
            // scan held over a gigabyte until the scan ended.
            continues = try autoreleasepool { () throws -> Bool in
                guard let input = try handle.read(upToCount: ZSTD_DStreamInSize()), !input.isEmpty else { return false }
                return try decompress(input)
            }
        }
    }

    /// The first `maximumByteCount` decompressed bytes, or all of them for a shorter file; nil when it can't be read.
    static func leadingBytes(of file: URL, maximumByteCount: Int) -> Data? {
        var data = Data()
        do {
            try forEachChunk(of: file) { chunk in
                data.append(chunk.prefix(maximumByteCount - data.count))
                return data.count < maximumByteCount
            }
        } catch {
            return nil
        }
        return data
    }

    /// Calls `body` with each non-empty line, as `JSONLinesReader.forEachLine` does for a plain file, through the
    /// thread's later segments too.
    static func forEachLine(in file: URL, _ body: (Data) throws -> Void) throws {
        for part in threadFiles(startingWith: file) {
            if isCompressed(part) {
                try forEachLine(inOneFile: part, body)
            } else {
                try JSONLinesReader.forEachLine(in: part, body)
            }
        }
    }

    private static func forEachLine(inOneFile file: URL, _ body: (Data) throws -> Void) throws {
        var buffer = Data()
        var bytesKnownWithoutNewline = 0
        try forEachChunk(of: file) { chunk in
            buffer.append(chunk)
            var lineStart = buffer.startIndex
            var searchStart = buffer.startIndex + bytesKnownWithoutNewline
            while let newline = buffer[searchStart...].firstIndex(of: UInt8(ascii: "\n")) {
                if newline > lineStart { try body(buffer[lineStart..<newline]) }
                lineStart = newline + 1
                searchStart = lineStart
            }
            buffer.removeSubrange(buffer.startIndex..<lineStart)
            bytesKnownWithoutNewline = buffer.count
            return true
        }
        if !buffer.isEmpty { try body(buffer) }
    }

    /// A plain copy of the compressed file, with the thread's later segments after it, for a reader that seeks through
    /// it. Made once for each version of those files, in the app's caches, and reused while they stay the same.
    static func decompressedCopy(of file: URL) throws -> URL {
        let parts = threadFiles(startingWith: file)
        // FNV-1a over each part's path, size, and modification time: stable from one launch to the next.
        var versionHash: UInt64 = 0xcbf2_9ce4_8422_2325
        for part in parts {
            let attributes = try FileManager.default.attributesOfItem(atPath: part.path)
            let byteCount = (attributes[.size] as? NSNumber)?.int64Value ?? 0
            let modified = Int64(((attributes[.modificationDate] as? Date) ?? .distantPast).timeIntervalSince1970 * 1_000)
            for byte in "\(part.path)|\(byteCount)|\(modified);".utf8 {
                versionHash = (versionHash ^ UInt64(byte)) &* 0x100_0000_01b3
            }
        }
        let directory = decompressedCopiesDirectory
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let copy = directory.appendingPathComponent(
            "\(String(versionHash, radix: 16))-\(file.deletingPathExtension().lastPathComponent)"
        )
        if FileManager.default.fileExists(atPath: copy.path) {
            // Marks it as read just now, for the least-recently-read cleanup.
            try? FileManager.default.setAttributes([.modificationDate: Date()], ofItemAtPath: copy.path)
            return copy
        }

        let partial = directory.appendingPathComponent(".partial-\(UUID().uuidString)")
        guard FileManager.default.createFile(atPath: partial.path, contents: nil),
              let writer = try? FileHandle(forWritingTo: partial) else { throw CodexCompressedRolloutError.unreadable }
        do {
            defer { try? writer.close() }
            var endsWithNewline = true
            for part in parts {
                // Each segment starts on a line of its own.
                if !endsWithNewline { try writer.write(contentsOf: Data([UInt8(ascii: "\n")])) }
                let write: (Data) throws -> Bool = { chunk in
                    try writer.write(contentsOf: chunk)
                    if let last = chunk.last { endsWithNewline = last == UInt8(ascii: "\n") }
                    return true
                }
                if isCompressed(part) {
                    try forEachChunk(of: part, write)
                } else {
                    let reader = try FileHandle(forReadingFrom: part)
                    defer { try? reader.close() }
                    while let chunk = try reader.read(upToCount: 1 << 20), !chunk.isEmpty { _ = try write(chunk) }
                }
            }
        } catch {
            try? FileManager.default.removeItem(at: partial)
            throw error
        }
        // Another read may have made the same copy meanwhile; either is complete.
        if (try? FileManager.default.moveItem(at: partial, to: copy)) == nil {
            try? FileManager.default.removeItem(at: partial)
            guard FileManager.default.fileExists(atPath: copy.path) else { throw CodexCompressedRolloutError.unreadable }
        }
        removeLeastRecentlyReadCopies(keeping: copy)
        return copy
    }

    private static var decompressedCopiesDirectory: URL {
        FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
            .appendingPathComponent(AppIdentity.currentBundleIdentifier)
            .appendingPathComponent("CodexDecompressedRollouts", isDirectory: true)
    }

    /// Removes the copies read longest ago once all of them take more than `decompressedCopiesByteLimit`, and any copy
    /// left half-written for over a day.
    private static func removeLeastRecentlyReadCopies(keeping kept: URL) {
        let keys: Set<URLResourceKey> = [.fileSizeKey, .contentModificationDateKey]
        guard let files = try? FileManager.default.contentsOfDirectory(
            at: decompressedCopiesDirectory, includingPropertiesForKeys: Array(keys), options: []
        ) else { return }
        let dayAgo = Date(timeIntervalSinceNow: -86_400)
        var copies: [(file: URL, size: Int64, readAt: Date)] = []
        for file in files {
            let values = try? file.resourceValues(forKeys: keys)
            let readAt = values?.contentModificationDate ?? .distantPast
            if file.lastPathComponent.hasPrefix(".partial-") {
                if readAt < dayAgo { try? FileManager.default.removeItem(at: file) }
                continue
            }
            copies.append((file, Int64(values?.fileSize ?? 0), readAt))
        }
        var total = copies.reduce(Int64(0)) { $0 + $1.size }
        for copy in copies.sorted(by: { $0.readAt < $1.readAt }) where total > decompressedCopiesByteLimit {
            guard copy.file.standardizedFileURL != kept.standardizedFileURL else { continue }
            if (try? FileManager.default.removeItem(at: copy.file)) != nil { total -= copy.size }
        }
    }
}

enum CodexCompressedRolloutError: LocalizedError {
    case unreadable

    var errorDescription: String? {
        "The compressed Codex session file could not be read."
    }
}
