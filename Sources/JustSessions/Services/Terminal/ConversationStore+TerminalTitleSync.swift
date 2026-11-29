import Foundation

extension ConversationStore {
    /// Each tab takes its session as the list now has it, and a tab waiting for the session its CLI moved to keeps the
    /// name the CLI gave that one (see `followClaudeSessionSwitch`). Through the index, so a list of thousands costs
    /// nothing beyond the tabs (PERF-88).
    func synchronizeTerminalTitles() {
        for session in terminalSessions {
            if let conversation = session.conversation,
               let current = conversationIndex.conversation(withID: conversation.id) {
                session.synchronize(
                    conversation: current,
                    displayTitle: titleWhileWaitingForUnlistedSession(of: session) ?? title(for: current)
                )
            }
        }
    }

    /// A name the CLI in `tab` gave its session while it runs: the session's row lists it and the tab shows it.
    /// An explicit CLI rename newer than the baseline of an app alias supersedes the app alias; an automatic title
    /// (`isExplicit == false`) never overwrites an explicit CLI rename or an app alias. A session no refresh listed
    /// yet shows it on the tab alone.
    func applyChosenName(
        _ name: String,
        toSessionID sessionID: String,
        provider: ConversationProvider,
        shownIn tab: TerminalSession,
        isExplicit: Bool = true
    ) {
        let conversationID = Conversation.id(provider: provider, sessionID: sessionID, host: tab.host)
        let existingConversation = conversationIndex.conversation(withID: conversationID)
        if !isExplicit, existingConversation?.hasExplicitTitle == true {
            return
        }
        if isExplicit {
            clearTitleAliasIfSuperseded(
                byExplicitCLITitle: name,
                currentSuggestedTitle: existingConversation?.suggestedTitle,
                conversationID: conversationID
            )
        }
        applySuggestedTitle(name, toSessionID: sessionID, provider: provider, on: tab.host, isExplicit: isExplicit)
        let matchingConversation = conversationIndex.conversation(withID: conversationID)
        tab.updateDisplayTitle(matchingConversation.map(title(for:)) ?? name)
    }
}
