import Foundation

/// Where a CLI appends a line naming a session as the name changes, and how to read the name from such lines. Claude
/// Code's `/rename` (`custom-title`), Claude Code's automatic `ai-title`, and Pi's `/name` append to the session's own
/// file; Codex appends to its `session_index.jsonl` whenever it names or renames a thread. Antigravity, Kiro CLI, and
/// OpenCode keep their titles in a database or a file they rewrite, so they have no lines to follow.
enum AppendedSessionNameSource {
    struct AppendedName: Sendable, Equatable {
        let value: String
        /// True for an explicit rename (such as `/rename`, Pi `/name`, or Codex `thread_name`); false for an automatic
        /// title such as Claude Code's `ai-title`, which must not overwrite an existing explicit title.
        let isExplicit: Bool
    }

    /// The file whose new lines may rename `conversation`'s session; nil for a tool that appends no names.
    static func file(for conversation: Conversation, codexDirectory: URL) -> URL? {
        switch conversation.provider {
        case .claude, .pi: conversation.sourceFile
        case .codex: codexDirectory.appendingPathComponent("session_index.jsonl")
        case .antigravity, .kiro, .opencode: nil
        }
    }

    /// The latest name `lines` give `conversation`'s session, cleaned as a listed title is; `lines` are oldest first.
    static func latestName(for conversation: Conversation, amongLines lines: [Data]) -> String? {
        latestAppendedName(for: conversation, amongLines: lines)?.value
    }

    /// The latest name `lines` give `conversation`'s session, together with whether it was an explicit rename.
    static func latestAppendedName(for conversation: Conversation, amongLines lines: [Data]) -> AppendedName? {
        let markers = nameLineMarkers(of: conversation.provider)
        guard !markers.isEmpty else { return nil }
        // Most appended lines are the conversation itself, so only lines that can name the session are parsed.
        let nameLines = lines.filter { line in markers.contains { line.range(of: $0) != nil } }
        guard !nameLines.isEmpty else { return nil }
        let raw: (name: String?, isExplicit: Bool) = switch conversation.provider {
        case .claude:
            {
                let tail = ClaudeTranscriptTail(lines: nameLines)
                if let customTitle = tail.latestCustomTitle {
                    return (customTitle, true)
                }
                return (tail.latestAITitle, false)
            }()
        case .pi: (PiSessionTitle.latestName(amongLines: nameLines), true)
        case .codex: (CodexSessionIndex(lines: nameLines).entry(forSessionID: conversation.sessionID)?.threadName, true)
        case .antigravity, .kiro, .opencode: (nil, false)
        }
        let cleanedName = ConversationMetadata.cleanTitle(raw.name, fallback: "")
        return cleanedName.isEmpty ? nil : AppendedName(value: cleanedName, isExplicit: raw.isExplicit)
    }

    private static let claudeMarkers = [Data("custom-title".utf8), Data("ai-title".utf8)]
    private static let piMarkers = [Data("session_info".utf8)]
    private static let codexMarkers = [Data("thread_name".utf8)]

    private static func nameLineMarkers(of provider: ConversationProvider) -> [Data] {
        switch provider {
        case .claude: claudeMarkers
        case .pi: piMarkers
        case .codex: codexMarkers
        case .antigravity, .kiro, .opencode: []
        }
    }
}
