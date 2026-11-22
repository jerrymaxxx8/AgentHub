import Foundation

/// What the Antigravity files read as last time each could be read. A conversation file the CLI holds locked past the
/// busy timeout, or the summaries file, reads as nothing for a moment; the conversation is listed as it last read
/// instead of dropping out of the sidebar, and a tab waiting to reopen it at launch is not thrown away. A file that is
/// gone is forgotten, so a deleted conversation is not listed from here.
final class AntigravityLastReads: @unchecked Sendable {
    private let lock = NSLock()
    private var localSessions: [String: AntigravityLocalSession] = [:]
    private var summaries: [String: [String: AntigravityConversationSummary]] = [:]

    /// The conversation file read now, or as it read last time when it cannot be read now.
    func localSession(at file: URL, read: (URL) -> AntigravityLocalSession?) -> AntigravityLocalSession? {
        if let session = read(file) {
            lock.withLock { localSessions[file.path] = session }
            return session
        }
        return lock.withLock { localSessions[file.path] }
    }

    /// The summaries file read now, or as it read last time when it cannot be read to the end now.
    func summaries(
        at file: URL,
        read: (URL) -> [String: AntigravityConversationSummary]?
    ) -> [String: AntigravityConversationSummary] {
        if let fileSummaries = read(file) {
            lock.withLock { summaries[file.path] = fileSummaries }
            return fileSummaries
        }
        return lock.withLock { summaries[file.path] } ?? [:]
    }

    /// Forgets the conversation files in `directory` other than `files`, the ones there now.
    func forgetConversationFiles(in directory: URL, except files: [URL]) {
        let directoryPrefix = directory.standardizedFileURL.path + "/"
        let kept = Set(files.map(\.path))
        lock.withLock {
            localSessions = localSessions.filter { path, _ in
                !URL(fileURLWithPath: path).standardizedFileURL.path.hasPrefix(directoryPrefix) || kept.contains(path)
            }
        }
    }
}
