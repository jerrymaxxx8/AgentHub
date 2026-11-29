import Foundation

struct Conversation: Identifiable, Sendable, Equatable {
    let provider: ConversationProvider
    let sessionID: String
    let projectPath: String
    private(set) var suggestedTitle: String
    /// Whether the CLI recorded an explicit user-chosen title (such as Claude Code's `custom-title`), so an appended
    /// automatic title (`ai-title`) does not overwrite it before the next refresh.
    private(set) var hasExplicitTitle: Bool
    let updatedAt: Date
    /// For a session on this Mac, the file the CLI wrote. For one on an SSH host, its copy in the local mirror.
    let sourceFile: URL
    private(set) var host: SessionHost
    /// The session that started this one as a subagent, with the same CLI on the same host. Nil for a session
    /// started on its own.
    let parentSessionID: String?
    /// A session on an SSH host adds the host, so the same session id on two hosts stays two sessions.
    private(set) var id: String
    /// Worked out once: on this Mac it resolves symlinks on disk, and the sidebar asks for it for every session.
    private(set) var projectDirectoryKey: String
    /// The model the CLI used last, as its session files record it; nil when they don't, or for a CLI not read yet.
    let model: SessionModel?

    init(
        provider: ConversationProvider,
        sessionID: String,
        projectPath: String,
        suggestedTitle: String,
        updatedAt: Date,
        sourceFile: URL,
        host: SessionHost = .thisMac,
        parentSessionID: String? = nil,
        model: SessionModel? = nil,
        hasExplicitTitle: Bool = false
    ) {
        self.provider = provider
        self.sessionID = sessionID
        self.projectPath = projectPath
        self.suggestedTitle = suggestedTitle
        self.hasExplicitTitle = hasExplicitTitle
        self.updatedAt = updatedAt
        self.sourceFile = sourceFile
        self.host = host
        self.parentSessionID = parentSessionID
        self.model = model
        self.id = Self.id(provider: provider, sessionID: sessionID, host: host)
        self.projectDirectoryKey = ProjectLocation(host: host, path: projectPath).key
    }

    func withSuggestedTitle(_ title: String, hasExplicitTitle: Bool? = nil) -> Conversation {
        var renamed = self
        renamed.suggestedTitle = title
        if let hasExplicitTitle {
            renamed.hasExplicitTitle = hasExplicitTitle
        }
        return renamed
    }
    func onHost(_ host: SessionHost) -> Conversation {
        Conversation(
            provider: provider,
            sessionID: sessionID,
            projectPath: projectPath,
            suggestedTitle: suggestedTitle,
            updatedAt: updatedAt,
            sourceFile: sourceFile,
            host: host,
            parentSessionID: parentSessionID,
            model: model,
            hasExplicitTitle: hasExplicitTitle
        )
    }
    /// A subagent's session, listed under the session that started it and only read, never resumed or deleted on its own.
    var isSubagent: Bool { parentSessionID != nil }
    /// The `id` of the session that started this one.
    var parentID: String? {
        parentSessionID.map { Self.id(provider: provider, sessionID: $0, host: host) }
    }
    var projectLocation: ProjectLocation {
        ProjectLocation(host: host, path: projectPath)
    }
    var isProjectAvailable: Bool { projectLocation.canStartSessions }

    /// The id a session with this provider and session id has on the host; also for a session not listed yet.
    static func id(provider: ConversationProvider, sessionID: String, host: SessionHost) -> String {
        let providerSessionID = "\(provider.rawValue):\(sessionID)"
        guard let sshDestination = host.sshDestination else { return providerSessionID }
        return "\(providerSessionID)@\(sshDestination)"
    }
}
