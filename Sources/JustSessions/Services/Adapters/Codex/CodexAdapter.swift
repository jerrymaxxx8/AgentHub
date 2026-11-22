import Foundation

struct CodexAdapter: ConversationAdapter {
    let codexDirectory: URL
    let deletionExecutableURL: URL?
    var provider: ConversationProvider { .codex }

    static var defaultCodexDirectory: URL {
        standardCodexDirectory()
    }

    /// `CODEX_HOME`, or `~/.codex`. An SSH host's is found with the host's environment and home.
    static func standardCodexDirectory(
        environment: [String: String] = ProcessInfo.processInfo.environment,
        homeDirectory: String = NSHomeDirectory()
    ) -> URL {
        URL(fileURLWithPath: environment["CODEX_HOME"] ?? homeDirectory + "/.codex")
    }

    init(codexDirectory: URL = CodexAdapter.defaultCodexDirectory, deletionExecutableURL: URL? = nil) {
        self.codexDirectory = codexDirectory
        self.deletionExecutableURL = deletionExecutableURL
    }

    /// Shared by every Codex adapter, this Mac's and each SSH host's mirror, which keep their files apart.
    /// Named for the version of the head it keeps: heads kept before spawned threads were read would list them as
    /// sessions of their own, and heads kept before Guardian reviews were recognized would list those.
    private static let rolloutHeads = SessionFileSummaryCache<CodexRolloutHead>(persistenceFile: SessionSummaryCacheLocation.file(named: "codex-heads-3"))
    private static let firstUserPrompts = SessionFileSummaryCache<String>(persistenceFile: SessionSummaryCacheLocation.file(named: "codex-prompts"))
    private static let models = SessionFileSummaryCache<SessionModel>(persistenceFile: SessionSummaryCacheLocation.file(named: "codex-models"))

    func discover(cancellation: ConversationDiscoveryCancellation) throws -> [Conversation] {
        try cancellation.checkCancellation()
        let index = CodexSessionIndex(codexDirectory: codexDirectory)
        let sessionsDirectory = codexDirectory.appendingPathComponent("sessions")
        guard let enumerator = FileManager.default.enumerator(
            at: sessionsDirectory,
            includingPropertiesForKeys: [.contentModificationDateKey, .fileSizeKey, .isRegularFileKey],
            options: [.skipsHiddenFiles]
        ) else { return [] }

        var rolloutFiles: [URL] = []
        var conversations: [Conversation] = []
        let threadStates = CodexThreadStates(codexDirectory: codexDirectory)
        for case let file as URL in enumerator where CodexCompressedRollout.isRolloutFile(file) {
            try cancellation.checkCancellation()
            guard (try? file.resourceValues(forKeys: [.isRegularFileKey]))?.isRegularFile == true else { continue }
            rolloutFiles.append(file)
            guard let head = Self.rolloutHeads.summary(of: file, read: CodexRolloutHead.init(file:)),
                  !head.isGuardianReview else { continue }
            // Codex compresses only idle threads, so its database has settled on whether it still lists one.
            if CodexCompressedRollout.isCompressed(file), let threadStates,
               !threadStates.listsUnarchived(sessionID: head.sessionID) { continue }
            let indexEntry = index.entry(forSessionID: head.sessionID)
            let title = ConversationMetadata.cleanTitle(
                indexEntry?.threadName
                    ?? head.spawnedAgentTitle
                    ?? Self.firstUserPrompts.summary(of: file, read: CodexFirstUserPrompt.find(in:)),
                fallback: ConversationMetadata.untitledConversationTitle
            )
            let fileUpdatedAt = CodexCompressedRollout.threadFiles(startingWith: file)
                .map(ConversationMetadata.fileModificationDate).max() ?? .distantPast
            let updatedAt = max(indexEntry?.updatedAt ?? .distantPast, fileUpdatedAt)
            conversations.append(Conversation(
                provider: provider,
                sessionID: head.sessionID,
                projectPath: head.projectPath,
                suggestedTitle: title,
                updatedAt: updatedAt,
                sourceFile: file,
                parentSessionID: head.spawn?.parentThreadID,
                model: Self.models.summary(of: file, read: CodexRolloutModel.latest(in:))
            ))
        }
        try cancellation.checkCancellation()
        Self.rolloutHeads.forgetFiles(in: sessionsDirectory, except: rolloutFiles)
        Self.firstUserPrompts.forgetFiles(in: sessionsDirectory, except: rolloutFiles)
        Self.models.forgetFiles(in: sessionsDirectory, except: rolloutFiles)
        // A thread's later segment is read with the thread's first file; see `CodexCompressedRollout.threadFiles`.
        let threadsWithFirstFile = Set(conversations.filter { !CodexCompressedRollout.isSegment($0.sourceFile) }.map(\.sessionID))
        conversations.removeAll { CodexCompressedRollout.isSegment($0.sourceFile) && threadsWithFirstFile.contains($0.sessionID) }
        return Self.oneFilePerSession(conversations)
    }

    /// A thread whose rollout is there both plain and compressed, as while Codex compresses or resumes it, is listed
    /// once, from the plain file Codex writes to, or else from the newer one.
    static func oneFilePerSession(_ conversations: [Conversation]) -> [Conversation] {
        var kept: [String: Conversation] = [:]
        for conversation in conversations {
            guard let other = kept[conversation.sessionID] else {
                kept[conversation.sessionID] = conversation
                continue
            }
            let isCompressed = CodexCompressedRollout.isCompressed(conversation.sourceFile)
            let otherIsCompressed = CodexCompressedRollout.isCompressed(other.sourceFile)
            if (isCompressed != otherIsCompressed) ? otherIsCompressed : (conversation.updatedAt > other.updatedAt) {
                kept[conversation.sessionID] = conversation
            }
        }
        return conversations.filter { kept[$0.sessionID]?.sourceFile == $0.sourceFile }
    }

    func arguments(for conversation: Conversation, action: ConversationAction) -> [String] {
        switch action {
        case .new: []
        case .resume: ["resume", conversation.sessionID]
        case .branch: ["fork", conversation.sessionID]
        }
    }

    func delete(_ conversation: Conversation) throws {
        try CodexConversationDeletion(
            codexDirectory: codexDirectory,
            executableURL: deletionExecutableURL
        ).delete(conversation)
    }
}
