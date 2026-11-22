import CZstd
import Foundation

/// Codex compresses the rollout file of a thread that has been idle a while, `rollout-<time>-<id>.jsonl`, to
/// `rollout-<time>-<id>.jsonl.zst` (zstd), and reads it back itself when the thread is resumed. Such a session is read
/// here as it streams out of the decompressor, for its listing, its title and model, and its whole text; the transcript
/// reader, which pages through a file at random, gets a decompressed copy kept in the app's caches. Codex's own file is
/// only ever read.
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

        while let input = try handle.read(upToCount: ZSTD_DStreamInSize()), !input.isEmpty {
            try Task.checkCancellation()
            let continues = try input.withUnsafeBytes { inputBytes -> Bool in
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
            if !continues { return }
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

    /// Calls `body` with each non-empty line, as `JSONLinesReader.forEachLine` does for a plain file.
    static func forEachLine(in file: URL, _ body: (Data) throws -> Void) throws {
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

    /// A plain copy of the compressed file, for a reader that seeks through it. Made once for each version of the file,
    /// in the app's caches, and reused while the file stays the same.
    static func decompressedCopy(of file: URL) throws -> URL {
        let attributes = try FileManager.default.attributesOfItem(atPath: file.path)
        let byteCount = (attributes[.size] as? NSNumber)?.int64Value ?? 0
        let modified = Int64(((attributes[.modificationDate] as? Date) ?? .distantPast).timeIntervalSince1970 * 1_000)
        let directory = decompressedCopiesDirectory
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let copy = directory.appendingPathComponent(
            "\(String(byteCount, radix: 16))-\(String(modified, radix: 16))-\(file.deletingPathExtension().lastPathComponent)"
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
            try forEachChunk(of: file) { chunk in
                try writer.write(contentsOf: chunk)
                return true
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
