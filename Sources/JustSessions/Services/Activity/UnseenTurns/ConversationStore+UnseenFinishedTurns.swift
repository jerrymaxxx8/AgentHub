import Foundation

/// Marks a session whose CLI on this Mac finished a turn while you were not looking, until you look: select its tab,
/// show it in a split, or bring the app to the front with it selected. See `UnseenFinishedTurns`. Each tab carries its
/// own mark for the views that show it, set from the store's.
extension ConversationStore {
    /// Applies new attention events to the same visibility rule used when the displayed panes change.
    func noteUnseenFinishedTurns(after observations: [SessionActivityObservation], events: [SessionAttentionEvent]) {
        var next = unseenFinishedTurns
        next.update(after: observations, events: events, isInView: isAttentionSourceVisible)
        applyUnseenFinishedTurns(next)
    }

    /// A fresh CLI resuming the same history must not inherit an outstanding sample or unread event.
    func forgetAttentionForEndedCLI(_ source: SessionAttentionSource) {
        windowRegistry.dockBadge.ended(source)
        var clearedDetachedActivity = false
        for store in [self] + otherWindowStores {
            store.cliActivityTopologyVersion &+= 1
            store.sessionAttentionTracker.setKnownActivity(nil, for: source)
            var next = store.unseenFinishedTurns
            next.markSeen(source)
            store.applyUnseenFinishedTurns(next)
            if let id = source.conversationID, store.detachedCLIActivities[id] != nil {
                store.detachedCLIActivities[id] = nil
                clearedDetachedActivity = true
            }
        }
        if clearedDetachedActivity { windowRegistry.updateIdleSleepAssertion() }
    }

    func adoptAttentionForLinkedOrMovedTab(_ tab: TerminalSession) {
        sessionAttentionTracker.setKnownActivity(tab.cliActivity, for: tab.attentionSource)
        if tab.hasUnseenFinishedTurn {
            var next = unseenFinishedTurns
            next.markUnseen(tab.attentionSource)
            applyUnseenFinishedTurns(next)
        }
    }

    /// Mark as Read in a tab's menu, or a click on the row of the tab already shown.
    func markRead(_ tab: TerminalSession) {
        guard !unseenFinishedTurns.isEmpty else { return }
        var next = unseenFinishedTurns
        next.markSeen(tab.attentionSource)
        applyUnseenFinishedTurns(next)
    }

    func markRead(tabID: UUID) {
        guard let tab = terminalSessions.first(where: { $0.id == tabID }) else { return }
        markRead(tab)
    }

    /// Whether the session has a mark you have not read, from its tab in any window or its CLI in tmux with no tab.
    func isUnread(conversationID: String) -> Bool {
        ([self] + otherWindowStores).contains { store in
            store.hasUnseenFinishedTurn(detachedConversationID: conversationID)
                || store.terminalSessions.contains { $0.conversation?.id == conversationID && $0.hasUnseenFinishedTurn }
        }
    }

    /// Mark as Read in a session row's menu, or a click on the row: reads the session in every window, without
    /// switching to it.
    func markRead(conversationID: String) {
        for store in [self] + otherWindowStores where !store.unseenFinishedTurns.isEmpty {
            var next = store.unseenFinishedTurns
            next.markSeen(.detachedTmux(conversationID: conversationID))
            for tab in store.terminalSessions where tab.conversation?.id == conversationID {
                next.markSeen(tab.attentionSource)
            }
            store.applyUnseenFinishedTurns(next)
        }
    }

    /// For a session whose CLI runs in tmux on this Mac with no tab open.
    func hasUnseenFinishedTurn(detachedConversationID conversationID: String) -> Bool {
        unseenFinishedTurns.contains(.detachedTmux(conversationID: conversationID))
    }

    /// What a session's row shows for its CLI running in tmux with no tab open.
    func detachedCLIStatus(of conversation: Conversation) -> SessionRunStatus {
        SessionRunStatus.running(detachedCLIActivities[conversation.id])
            .markingUnseenFinishedTurn(hasUnseenFinishedTurn(detachedConversationID: conversation.id))
    }

    /// Every session whose CLI waits on you, in a tab of any window or in tmux with no tab open. Only this window's
    /// tabs are listed by id.
    var sessionsWaitingForYou: SessionsWaitingForYou {
        var waiting = SessionsWaitingForYou()
        for tab in terminalSessions where tab.isWaitingForYou {
            waiting.terminalIDs.insert(tab.id)
            if let conversationID = tab.conversation?.id { waiting.conversationIDs.insert(conversationID) }
        }
        for (conversationID, tab) in runningTerminalsInOtherWindows where tab.isWaitingForYou {
            waiting.conversationIDs.insert(conversationID)
        }
        for (conversationID, activity) in detachedCLIActivities where WaitingForYou.includes(
            activity: activity,
            hasUnseenFinishedTurn: hasUnseenFinishedTurn(detachedConversationID: conversationID)
        ) {
            waiting.conversationIDs.insert(conversationID)
        }
        return waiting
    }

    private func applyUnseenFinishedTurns(_ next: UnseenFinishedTurns) {
        guard next != unseenFinishedTurns else { return }
        unseenFinishedTurns = next
        for tab in terminalSessions {
            tab.updateHasUnseenFinishedTurn(next.contains(tab.attentionSource))
        }
        // Other windows' Waiting for you filter counts these tabs' sessions too.
        windowRegistry.tabsChanged(in: self)
    }
}

extension TerminalSession {
    /// The tab's CLI, as the activity sync and its notifications know it.
    var attentionSource: SessionAttentionSource {
        .tab(id: id, conversationID: conversation?.id)
    }
}
