import Testing
@testable import JustSessions

@MainActor
struct AttentionVisibilityTests {
    @Test func onlyTheKeyWorkspacesActualContentReadsSessions() throws {
        let windows = try TwoWindowSandbox(sessionCount: 2)
        defer { windows.tearDown() }
        let a = try #require(windows.openTab(of: windows.conversations[0], in: windows.first))
        let b = try #require(windows.openTab(of: windows.conversations[1], in: windows.second))
        let notifiers = try [windows.first, windows.second].map { store in
            try #require(store.sessionNotifier as? RecordingSessionNotifier)
        }
        defer { for notifier in notifiers { notifier.frontmostWindow = nil } }
        windows.first.selectTerminal(a.id)
        windows.second.selectTerminal(b.id)

        for (store, tab) in [(windows.first, a), (windows.second, b)] {
            store.noteUnseenFinishedTurns(after: [.init(source: tab.attentionSource, activity: .idle)],
                                         events: [.init(source: tab.attentionSource, reason: .finishedTurn)])
            #expect(tab.hasUnseenFinishedTurn)
        }

        for notifier in notifiers {
            notifier.isApplicationActive = true
            notifier.frontmostWindow = { nil } // Settings over the workspace.
        }
        windows.windowRegistry.markFrontmostAttentionSourcesRead()
        #expect(a.hasUnseenFinishedTurn && b.hasUnseenFinishedTurn)
        for notifier in notifiers { notifier.frontmostWindow = { .workspace(windows.second) } }
        windows.windowRegistry.markFrontmostAttentionSourcesRead()
        #expect(a.hasUnseenFinishedTurn)
        #expect(!b.hasUnseenFinishedTurn)
        #expect(!windows.first.isAttentionSourceVisible(a.attentionSource))

        // The other window opens a read-only preview of A, which still runs in the first window.
        windows.second.selectTerminal(nil)
        #expect(a.hasUnseenFinishedTurn)
        windows.second.setAttentionPreview(windows.conversations[0].id)
        #expect(!a.hasUnseenFinishedTurn)
        #expect(windows.first.isAttentionSourceVisible(a.attentionSource))
        #expect(!windows.first.isAttentionSourceVisible(b.attentionSource))
        #expect(!windows.first.isAttentionSourceVisible(.tab(id: a.id, conversationID: nil)))

        for notifier in notifiers { notifier.frontmostWindow = { .reader(windows.conversations[1].id) } }
        #expect(windows.second.isAttentionSourceVisible(b.attentionSource))
        #expect(!windows.first.isAttentionSourceVisible(a.attentionSource))
    }
}
