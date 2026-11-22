import Foundation

struct AntigravityAdapter: ConversationAdapter {
    let configurationDirectory: URL
    var provider: ConversationProvider { .antigravity }

    static var defaultConfigurationDirectory: URL {
        URL(fileURLWithPath: NSHomeDirectory() + "/.gemini/antigravity-cli")
    }

    init(configurationDirectory: URL = AntigravityAdapter.defaultConfigurationDirectory) {
        self.configurationDirectory = configurationDirectory
    }

    /// Shared by every Antigravity adapter, this Mac's and each SSH host's mirror, which keep their files apart.
    private static let lastReads = AntigravityLastReads()

    func discover(cancellation: ConversationDiscoveryCancellation) throws -> [Conversation] {
        try cancellation.checkCancellation()
        let conversationsDirectory = configurationDirectory.appendingPathComponent("conversations")
        guard let files = try? FileManager.default.contentsOfDirectory(
            at: conversationsDirectory,
            includingPropertiesForKeys: [.contentModificationDateKey],
            options: [.skipsHiddenFiles]
        ) else { return [] }

        let summaries = Self.lastReads.summaries(
            at: configurationDirectory.appendingPathComponent("conversation_summaries.db"),
            read: AntigravitySQLiteReader.readSummaries(at:)
        )
        let conversations = files.compactMap { file -> Conversation? in
            let fileSessionID = file.deletingPathExtension().lastPathComponent
            guard !cancellation.isCancelled,
                  file.pathExtension == "db",
                  ConversationMetadata.isValidSessionID(fileSessionID),
                  let localSession = Self.lastReads.localSession(at: file, read: { file in
                      AntigravitySQLiteReader.localSession(at: file).flatMap { $0.sessionID == fileSessionID ? $0 : nil }
                  }) else { return nil }

            let summary = summaries[localSession.sessionID]
            let title = ConversationMetadata.cleanTitle(
                summary?.title.flatMap { $0.isEmpty ? nil : $0 }
                    ?? summary?.preview.flatMap { $0.isEmpty ? nil : $0 }
                    ?? localSession.firstPrompt,
                fallback: Self.fallbackTitle(forSessionID: localSession.sessionID)
            )
            let updatedAt = max(
                summary?.updatedAt ?? .distantPast,
                ConversationMetadata.fileModificationDate(file),
                ConversationMetadata.fileModificationDate(URL(fileURLWithPath: file.path + "-wal"))
            )
            return Conversation(
                provider: provider,
                sessionID: localSession.sessionID,
                projectPath: summary?.projectPath ?? localSession.projectPath,
                suggestedTitle: title,
                updatedAt: updatedAt,
                sourceFile: file,
                parentSessionID: summary?.parentConversationID.flatMap { $0 == localSession.sessionID ? nil : $0 }
            )
        }
        try cancellation.checkCancellation()
        Self.lastReads.forgetConversationFiles(in: conversationsDirectory, except: files)
        return conversations
    }

    /// The title of a conversation with no title and no prompt yet, such as one `/clear` just started.
    static func fallbackTitle(forSessionID sessionID: String) -> String {
        "Antigravity session \(sessionID.prefix(8))"
    }

    func arguments(for conversation: Conversation, action: ConversationAction) -> [String] {
        switch action {
        case .new: []
        case .resume, .branch: ["--conversation", conversation.sessionID]
        }
    }

    func delete(_ conversation: Conversation) throws {
        try AntigravityConversationDeletion(configurationDirectory: configurationDirectory).delete(conversation)
    }
}
