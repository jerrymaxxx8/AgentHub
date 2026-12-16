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

    @Test func hidesParentlessDispatchedSessionsEvenWhenNoParentLinksExist() {
        let orphanOnlyLinks = AgentBridgeDispatchLinks(hiddenChildIDs: [codexChild.id, agyChild.id])
        let result = DispatchedSessionNesting.nest(
            ProjectConversationGroup.grouped([parent, codexChild, agyChild, unrelated]),
            links: orphanOnlyLinks
        )

        #expect(result.projects.flatMap { $0.conversations.map(\.id) } == [parent.id, unrelated.id])
        #expect(result.childrenByParentID.isEmpty)
    }

    @Test func dropsAProjectLeftEmptyByHiddenParentlessSessionsUnlessPendingNewSessionsRemain() {
        let silentOnly = Conversation.fixture(provider: .codex, projectPath: "/tmp/justsessions-tests/silent-only", title: "Silent task")
        let pendingProjectPath = "/tmp/justsessions-tests/with-pending"
        let silentWithPending = Conversation.fixture(provider: .antigravity, projectPath: pendingProjectPath, title: "Silent with pending")
        let pending = PendingNewSession(
            terminalID: UUID(),
            provider: .claude,
            projectDirectoryKey: silentWithPending.projectDirectoryKey,
            title: "New Claude session",
            startedAt: .now
        )
        let result = DispatchedSessionNesting.nest(
            ProjectConversationGroup.grouped([parent, silentOnly, silentWithPending], pendingNewSessions: [pending]),
            links: AgentBridgeDispatchLinks(hiddenChildIDs: [silentOnly.id, silentWithPending.id])
        )

        #expect(Set(result.projects.map(\.projectPath)) == [parent.projectDirectoryKey, silentWithPending.projectDirectoryKey])
        let pendingGroup = result.projects.first { $0.projectPath == silentWithPending.projectDirectoryKey }
        #expect(pendingGroup?.conversations.isEmpty == true)
        #expect(pendingGroup?.pendingNewSessions.count == 1)
        #expect(result.childrenByParentID.isEmpty)
    }

    @Test func foldsChildrenUnderCodexAndAntigravityParents() {
        let codexParent = Conversation.fixture(provider: .codex, title: "Codex parent")
        let agyParent = Conversation.fixture(provider: .antigravity, title: "Antigravity parent")
        let result = DispatchedSessionNesting.nest(
            ProjectConversationGroup.grouped([codexParent, agyParent, codexChild, agyChild]),
            links: AgentBridgeDispatchLinks(parentIDByChildID: [
                agyChild.id: codexParent.id,
                codexChild.id: agyParent.id,
            ])
        )

        #expect(result.projects.flatMap { $0.conversations.map(\.id) } == [codexParent.id, agyParent.id])
        #expect(result.childrenByParentID == [
            codexParent.id: [agyChild],
            agyParent.id: [codexChild],
        ])
    }

    @Test func theStoreNestsAfterFilteringHidesParentlessSessionsAndStillCountsParentedChildrenAsListed() throws {
        let isolatedUserDefaults = try IsolatedUserDefaults()
        defer { isolatedUserDefaults.removeSuite() }
        let store = ConversationStore(
            adapters: [],
            userDefaults: isolatedUserDefaults.userDefaults,
            sessionNotifier: RecordingSessionNotifier(),
            startsBackgroundPolling: false
        )
        let hiddenSilentChild = Conversation.fixture(
            provider: .antigravity,
            title: "Silent bridge task",
            updatedAt: .now.addingTimeInterval(-10)
        )
        let combinedLinks = AgentBridgeDispatchLinks(
            parentIDByChildID: [codexChild.id: parent.id],
            hiddenChildIDs: [hiddenSilentChild.id]
        )
        store.replaceConversations(on: .thisMac, with: [parent, codexChild, hiddenSilentChild, unrelated])
        store.replaceDispatchLinks(combinedLinks)

        let all = store.filteredSidebarProjection(providerFilter: .all, recencyFilter: .all, searchText: "")
        #expect(all.projects.flatMap { $0.conversations.map(\.id) } == [parent.id, unrelated.id])
        #expect(all.dispatchedChildrenByParentID == [parent.id: [codexChild]])
        #expect(all.listedConversationIDs.contains(codexChild.id))
        #expect(!all.listedConversationIDs.contains(hiddenSilentChild.id))
        #expect(all.allSessionCount == 3)

        // A search the parent doesn't match lists the parented dispatched session on its own.
        let searched = store.filteredSidebarProjection(providerFilter: .all, recencyFilter: .all, searchText: "Codex task")
        #expect(searched.projects.flatMap { $0.conversations.map(\.id) } == [codexChild.id])
        #expect(searched.dispatchedChildrenByParentID.isEmpty)

        // A search matching a parentless dispatched session still keeps it hidden.
        let searchedSilent = store.filteredSidebarProjection(providerFilter: .all, recencyFilter: .all, searchText: "Silent bridge task")
        #expect(searchedSilent.projects.isEmpty)
        #expect(searchedSilent.dispatchedChildrenByParentID.isEmpty)
        #expect(searchedSilent.listedConversationIDs.isEmpty)

        // Changed links recompute past the cached answer.
        store.replaceDispatchLinks(AgentBridgeDispatchLinks())
        let unlinked = store.filteredSidebarProjection(providerFilter: .all, recencyFilter: .all, searchText: "")
        #expect(Set(unlinked.projects.flatMap { $0.conversations.map(\.id) }) == [parent.id, codexChild.id, hiddenSilentChild.id, unrelated.id])
        #expect(unlinked.dispatchedChildrenByParentID.isEmpty)
        #expect(unlinked.allSessionCount == 4)
    }
}
