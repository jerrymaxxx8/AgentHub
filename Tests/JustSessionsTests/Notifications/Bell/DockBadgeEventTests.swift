import Foundation
import Testing
@testable import JustSessions

@MainActor
struct DockBadgeEventTests {
    @Test func countsDistinctBackgroundSessionsAndClearsOnActivation() {
        var active = true
        var labels: [String?] = []
        let badge = DockBadge(isApplicationActive: { active }, setLabel: { labels.append($0) })
        let a = SessionAttentionSource.tab(id: UUID(), conversationID: "codex-A")
        let b = SessionAttentionSource.detachedTmux(conversationID: "claude-B")
        let finished = SessionAttentionEvent(source: a, reason: .finishedTurn)
        let approval = SessionAttentionEvent(source: b, reason: .needsInput(reason: nil))
        badge.record(events: [finished])
        active = false
        badge.record(events: [])
        #expect(labels.isEmpty)
        badge.record(events: [finished])
        badge.record(events: [finished, approval])
        badge.record(events: [approval])
        badge.ended(b)
        active = true
        badge.clear()
        badge.clear()
        #expect(labels == ["1", "2", "1", nil])
        active = false
        badge.record(events: [])
        #expect(labels.count == 4)
    }

    @Test func migratesTemporaryTabIdentityAndHonorsPreference() {
        var labels: [String?] = []
        let badge = DockBadge(isApplicationActive: { false }, setLabel: { labels.append($0) })
        let tabID = UUID()
        let newTab = SessionAttentionSource.tab(id: tabID, conversationID: nil)
        let linked = SessionAttentionSource.tab(id: tabID, conversationID: "session")
        let detached = SessionAttentionSource.detachedTmux(conversationID: "session")
        badge.record(events: [.init(source: newTab, reason: .finishedTurn)])
        badge.link(tabID: tabID, to: "session")
        badge.record(events: [.init(source: detached, reason: .finishedTurn)])
        badge.ended(detached)
        badge.record(events: [.init(source: linked, reason: .finishedTurn)])
        badge.setEnabled(false)
        badge.record(events: [.init(source: detached, reason: .finishedTurn)])
        badge.setEnabled(true)
        #expect(labels == ["1", nil, "1", nil])
    }
}
