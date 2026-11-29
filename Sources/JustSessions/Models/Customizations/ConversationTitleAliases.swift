import Foundation

/// Custom session titles chosen in Agent platform, keyed by `Conversation.id`.
/// Sessions without a custom title show the title their CLI suggests. When a CLI later receives a newer title than the
/// one recorded when the app rename was made, the CLI's newer title supersedes the app alias.
struct ConversationTitleAliases: Equatable {
    static let userDefaultsKey = "conversationAliases"
    static let baseSuggestedTitlesUserDefaultsKey = "conversationAliasBaseTitles"

    private(set) var customTitlesByConversationID: [String: String]
    /// Each aliased session's CLI `suggestedTitle` at the moment the app alias was set (or first observed after upgrade).
    private(set) var baseSuggestedTitlesByConversationID: [String: String]

    init(
        customTitlesByConversationID: [String: String] = [:],
        baseSuggestedTitlesByConversationID: [String: String] = [:]
    ) {
        self.customTitlesByConversationID = customTitlesByConversationID
        self.baseSuggestedTitlesByConversationID = baseSuggestedTitlesByConversationID.filter {
            customTitlesByConversationID[$0.key] != nil
        }
    }

    static func load(from userDefaults: UserDefaults) -> ConversationTitleAliases {
        let storedTitles = userDefaults.dictionary(forKey: userDefaultsKey) as? [String: String] ?? [:]
        let storedBases = userDefaults.dictionary(forKey: baseSuggestedTitlesUserDefaultsKey) as? [String: String] ?? [:]
        return ConversationTitleAliases(
            customTitlesByConversationID: storedTitles,
            baseSuggestedTitlesByConversationID: storedBases
        )
    }

    func save(to userDefaults: UserDefaults) {
        userDefaults.set(customTitlesByConversationID, forKey: Self.userDefaultsKey)
        userDefaults.set(baseSuggestedTitlesByConversationID, forKey: Self.baseSuggestedTitlesUserDefaultsKey)
    }

    func title(for conversation: Conversation) -> String {
        customTitlesByConversationID[conversation.id] ?? conversation.suggestedTitle
    }

    /// An empty title, or one equal to the suggested title, clears the custom title.
    mutating func rename(_ conversation: Conversation, to proposedTitle: String) {
        let trimmedTitle = proposedTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmedTitle.isEmpty || trimmedTitle == conversation.suggestedTitle {
            customTitlesByConversationID.removeValue(forKey: conversation.id)
            baseSuggestedTitlesByConversationID.removeValue(forKey: conversation.id)
        } else {
            customTitlesByConversationID[conversation.id] = trimmedTitle
            baseSuggestedTitlesByConversationID[conversation.id] = conversation.suggestedTitle
        }
    }

    mutating func removeTitle(forConversationID conversationID: String) {
        customTitlesByConversationID.removeValue(forKey: conversationID)
        baseSuggestedTitlesByConversationID.removeValue(forKey: conversationID)
    }

    /// Fast read-only check so normal refreshes avoid touching UserDefaults when no alias changed.
    func needsReconcile(with conversations: [Conversation]) -> Bool {
        guard !customTitlesByConversationID.isEmpty else { return false }
        for conversation in conversations where customTitlesByConversationID[conversation.id] != nil {
            guard !conversation.isAwaitingFirstPromptTitle else { continue }
            guard let baseTitle = baseSuggestedTitlesByConversationID[conversation.id] else { return true }
            if conversation.suggestedTitle != baseTitle, Self.canCLITitleSupersedeAlias(for: conversation) {
                return true
            }
        }
        return false
    }

    /// Clears any app alias whose CLI session was subsequently renamed to a different title, and lazily records the
    /// baseline title for legacy aliases created before baseline tracking existed.
    @discardableResult
    mutating func reconcile(with conversations: [Conversation]) -> Bool {
        guard !customTitlesByConversationID.isEmpty else { return false }
        var changed = false
        for conversation in conversations where customTitlesByConversationID[conversation.id] != nil {
            guard !conversation.isAwaitingFirstPromptTitle else { continue }
            guard let baseTitle = baseSuggestedTitlesByConversationID[conversation.id] else {
                baseSuggestedTitlesByConversationID[conversation.id] = conversation.suggestedTitle
                changed = true
                continue
            }
            if conversation.suggestedTitle != baseTitle, Self.canCLITitleSupersedeAlias(for: conversation) {
                removeTitle(forConversationID: conversation.id)
                changed = true
            }
        }
        return changed
    }

    /// Read-only check for live explicit renames (e.g. `/rename` in an open tab).
    func isAliasSuperseded(
        byExplicitCLITitle newTitle: String,
        currentSuggestedTitle: String?,
        conversationID: String
    ) -> Bool {
        guard customTitlesByConversationID[conversationID] != nil else { return false }
        let referenceTitle = baseSuggestedTitlesByConversationID[conversationID] ?? currentSuggestedTitle
        return referenceTitle != newTitle
    }

    @discardableResult
    mutating func clearAliasIfSuperseded(
        byExplicitCLITitle newTitle: String,
        currentSuggestedTitle: String?,
        conversationID: String
    ) -> Bool {
        guard isAliasSuperseded(
            byExplicitCLITitle: newTitle,
            currentSuggestedTitle: currentSuggestedTitle,
            conversationID: conversationID
        ) else { return false }
        removeTitle(forConversationID: conversationID)
        return true
    }

    private static func canCLITitleSupersedeAlias(for conversation: Conversation) -> Bool {
        guard !conversation.isAwaitingFirstPromptTitle else { return false }
        switch conversation.provider {
        case .claude:
            // Automatic `ai-title` updates must not overwrite an app rename; only an explicit `/rename` does.
            return conversation.hasExplicitTitle
        case .codex, .antigravity, .pi, .kiro, .opencode:
            return true
        }
    }
}
