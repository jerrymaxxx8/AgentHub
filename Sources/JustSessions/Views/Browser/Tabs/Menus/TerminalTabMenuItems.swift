import SwiftUI

/// A tab's menu, from a right-click on it in the tab bar or on its row in Open tabs. A session's tab starts with
/// Rename, then sharing and finding its session, in the order its sidebar row's menu has them; then the split view
/// entries; then closing it. New session is about the tab's project, so it is in the group's menu instead. Pinning is
/// left to the session's row: a pinned session stays at the top of the sidebar, which a tab has nothing to do with. A
/// tab's terminal offers the same items after its text's; see `TerminalContextMenu`.
struct TerminalTabMenuItems: View {
    let store: ConversationStore
    @ObservedObject var tab: TerminalSession
    let onRename: (Conversation) -> Void
    /// Asks what to do with a tab's CLI, as its × does; also for the split entries that close one of its views.
    let onCloseTab: (UUID) -> Void
    /// Asks to delete the tab's session, as its row's Close and delete session… does.
    let onDelete: (Conversation) -> Void

    var body: some View {
        if tab.hasUnseenFinishedTurn {
            Button("Mark as Read", systemImage: "envelope.open") {
                store.markRead(tab)
            }
            Divider()
        }
        if !tab.isPlainTerminal {
            sessionItems
            Divider()
        }
        TerminalTabSplitMenuItems(splitMenu: store.splitMenu(forTab: tab.id)) { action in
            store.performSplitAction(action, fromTab: tab.id, closeTab: onCloseTab)
        }
        if store.deletesSessionWhenClosed(tab) {
            closingDeletingSessionItems
        } else {
            Button(tab.isPlainTerminal ? "Close terminal…" : "Close Tab…", systemImage: "xmark", role: .destructive) {
                onCloseTab(tab.id)
            }
            closingWithSessionItems
        }
    }

    /// A session started with Delete the session when its tab closes goes with its tab, without asking, unless Keep
    /// session takes that back.
    @ViewBuilder private var closingDeletingSessionItems: some View {
        Button("Keep session", systemImage: "tray.and.arrow.down") {
            store.keepSessionAfterClosing(tab)
        }
        Button("Close and delete session", systemImage: "trash", role: .destructive) {
            onCloseTab(tab.id)
        }
    }

    /// A new session's tab can't be renamed or shared until it is linked to the session its CLI writes.
    @ViewBuilder private var sessionItems: some View {
        Button("Rename", systemImage: "pencil") {
            if let conversation = store.conversationToRename(fromTab: tab) { onRename(conversation) }
        }
        .disabled(tab.conversation == nil)
        if let conversation = tab.conversation {
            Divider()
            ConversationSharingMenuItems(selections: [ConversationExportSelection(conversation: conversation, title: tab.displayTitle)])
            Button("Copy session ID", systemImage: "doc.on.doc") {
                SessionLocationActions.copySessionID(conversation)
            }
            if conversation.host == .thisMac {
                Button("Reveal session file in Finder", systemImage: "doc.text.magnifyingglass") {
                    SessionLocationActions.revealSessionFile(conversation)
                }
            }
        }
    }

    /// Close and end session stops the CLI without asking, as End session does from the session's row: choosing it is
    /// already deliberate, and the session can be resumed. Deleting still asks first.
    @ViewBuilder private var closingWithSessionItems: some View {
        if tab.closingNeed.hasRunningCLI {
            Button("Close and end session", systemImage: "stop.circle", role: .destructive) {
                store.closeTerminalEndingSession(tab.id)
            }
        }
        if let conversation = tab.conversation {
            Button("Close and delete session…", systemImage: "trash", role: .destructive) {
                onDelete(conversation)
            }
            .disabled(store.isDeletionPending(for: conversation))
        }
    }
}
