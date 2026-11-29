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

    /// A name the CLI in `tab` gave its session while it runs: the session's row lists it and the tab shows it, unless
    /// a name given in the app comes first or an automatic title arrives after an explicit CLI rename. A session no
    /// refresh listed yet shows it on the tab alone.
    func applyChosenName(
        _ name: String,
        toSessionID sessionID: String,
        provider: ConversationProvider,
        shownIn tab: TerminalSession,
        isExplicit: Bool = true
    ) {
        let conversationID = Conversation.id(provider: provider, sessionID: sessionID, host: tab.host)
        if !isExplicit, conversationIndex.conversation(withID: conversationID)?.hasExplicitTitle == true {
            return
        }
        applySuggestedTitle(name, toSessionID: sessionID, provider: provider, on: tab.host, isExplicit: isExplicit)
        let matchingConversation = conversationIndex.conversation(withID: conversationID)
        tab.updateDisplayTitle(matchingConversation.map(title(for:)) ?? name)
    }
}
