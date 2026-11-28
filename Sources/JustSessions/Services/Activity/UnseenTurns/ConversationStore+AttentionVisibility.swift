import Foundation

extension ConversationStore {
    /// A new event asks this only once it qualifies for attention. Hidden tabs stay mounted in the view hierarchy.
    func isAttentionSourceVisible(_ source: SessionAttentionSource) -> Bool {
        switch sessionNotifier.frontmostContent(in: windowRegistry) {
        case .reader(let conversationID):
            return source.conversationID == conversationID
        case .workspace(let front):
            if front.selectedTerminalID == nil {
                return source.conversationID.map { $0 == front.attentionPreviewConversationID } ?? false
            }
            let visibleIDs = front.terminalIDsOnScreen
            if let tabID = source.tabID, visibleIDs.contains(tabID) { return true }
            guard let conversationID = source.conversationID else { return false }
            return front.terminalSessions.contains {
                visibleIDs.contains($0.id) && $0.conversation?.id == conversationID
            }
        case nil:
            return false
        }
    }

    func setAttentionPreview(_ conversationID: String?) {
        guard attentionPreviewConversationID != conversationID else { return }
        attentionPreviewConversationID = conversationID
        if conversationID != nil { markVisibleAttentionSourcesRead() }
    }

    /// Called on app/window activation, selection, a split changing or a reader appearing. Only currently visible
    /// content is read; it never selects or raises anything. Manual sidebar clicks still mark their own row directly.
    func markVisibleAttentionSourcesRead() {
        guard windowRegistry.stores.contains(where: { !$0.unseenFinishedTurns.isEmpty }) else { return }
        switch sessionNotifier.frontmostContent(in: windowRegistry) {
        case .reader(let conversationID):
            markRead(conversationID: conversationID)
        case .workspace(let front):
            if front.selectedTerminalID == nil {
                if let id = front.attentionPreviewConversationID { front.markRead(conversationID: id) }
                return
            }
            let visibleIDs = front.terminalIDsOnScreen
            for tab in front.terminalSessions where visibleIDs.contains(tab.id) {
                if let id = tab.conversation?.id {
                    front.markRead(conversationID: id)
                } else {
                    front.markRead(tab)
                }
            }
        case nil:
            break
        }
    }
}

extension WorkspaceWindowRegistry {
    /// App activation can keep the same key window. Reconcile its content even with no window or tab switch.
    func markFrontmostAttentionSourcesRead() {
        stores.first?.markVisibleAttentionSourcesRead()
    }
}
