import Foundation
import Testing
@testable import JustSessions

@MainActor
struct DispatchedSessionNestingTests {
    private let parent = Conversation.fixture(provider: .claude, title: "Claude session")
    private let codexChild = Conversation.fixture(provider: .codex, title: "Codex task", updatedAt: .now.addingTimeInterval(-60))
    private let agyChild = Conversation.fixture(provider: .antigravity, title: "Antigravity task", updatedAt: .now.addingTimeInterval(-30))
    private let unrelated = Conversation.fixture(provider: .codex, title: "Unrelated", updatedAt: .now.addingTimeInterval(-120))

    private var links: AgentBridgeDispatchLinks {
        AgentBridgeDispatchLinks(parentIDByChildID: [codexChild.id: parent.id, agyChild.id: parent.id])
    }

    @Test func listsDispatchedSessionsUnderTheirParentNewestFirst() {
        let result = DispatchedSessionNesting.nest(
            ProjectConversationGroup.grouped([parent, codexChild, agyChild, unrelated]),
            links: links
        )

        #expect(result.projects.flatMap { $0.conversations.map(\.id) } == [parent.id, unrelated.id])
        #expect(result.childrenByParentID == [parent.id: [agyChild, codexChild]])
    }

    @Test func keepsADispatchedSessionInItsProjectWhileItsParentIsNotListed() {
        let result = DispatchedSessionNesting.nest(ProjectConversationGroup.grouped([codexChild, unrelated]), links: links)

        #expect(result.projects.flatMap { $0.conversations.map(\.id) } == [codexChild.id, unrelated.id])
        #expect(result.childrenByParentID.isEmpty)
    }

    @Test func dropsAProjectLeftWithOnlyDispatchedSessions() {
        let elsewhere = Conversation.fixture(provider: .codex, projectPath: "/tmp/justsessions-tests/worktree", title: "Worktree task")
        let result = DispatchedSessionNesting.nest(
            ProjectConversationGroup.grouped([parent, elsewhere]),
            links: AgentBridgeDispatchLinks(parentIDByChildID: [elsewhere.id: parent.id])
        )

        #expect(result.projects.map(\.projectPath) == [parent.projectDirectoryKey])
        #expect(result.childrenByParentID == [parent.id: [elsewhere]])
    }

    @Test func neverHidesSessionsThatNameEachOther() {
        let result = DispatchedSessionNesting.nest(
            ProjectConversationGroup.grouped([codexChild, agyChild]),
            links: AgentBridgeDispatchLinks(parentIDByChildID: [codexChild.id: agyChild.id, agyChild.id: codexChild.id])
        )

        #expect(Set(result.projects.flatMap { $0.conversations.map(\.id) }) == [codexChild.id, agyChild.id])
        #expect(result.childrenByParentID.isEmpty)
    }

    @Test func theStoreNestsAfterFilteringAndStillCountsTheChildAsListed() throws {
        let isolatedUserDefaults = try IsolatedUserDefaults()
        defer { isolatedUserDefaults.removeSuite() }
        let store = ConversationStore(
            adapters: [],
            userDefaults: isolatedUserDefaults.userDefaults,
            sessionNotifier: RecordingSessionNotifier(),
            startsBackgroundPolling: false
        )
        store.replaceConversations(on: .thisMac, with: [parent, codexChild, unrelated])
        store.replaceDispatchLinks(links)

        let all = store.filteredSidebarProjection(providerFilter: .all, recencyFilter: .all, searchText: "")
        #expect(all.projects.flatMap { $0.conversations.map(\.id) } == [parent.id, unrelated.id])
        #expect(all.dispatchedChildrenByParentID == [parent.id: [codexChild]])
        #expect(all.listedConversationIDs.contains(codexChild.id))
        #expect(all.allSessionCount == 3)

        // A search the parent doesn't match lists the dispatched session on its own.
        let searched = store.filteredSidebarProjection(providerFilter: .all, recencyFilter: .all, searchText: "Codex task")
        #expect(searched.projects.flatMap { $0.conversations.map(\.id) } == [codexChild.id])
        #expect(searched.dispatchedChildrenByParentID.isEmpty)

        // Changed links recompute past the cached answer.
        store.replaceDispatchLinks(AgentBridgeDispatchLinks())
        let unlinked = store.filteredSidebarProjection(providerFilter: .all, recencyFilter: .all, searchText: "")
        #expect(unlinked.projects.flatMap { $0.conversations.map(\.id) } == [parent.id, codexChild.id, unrelated.id])
        #expect(unlinked.dispatchedChildrenByParentID.isEmpty)
    }
}
