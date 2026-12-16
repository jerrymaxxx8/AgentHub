import Foundation

/// The projects and filter-bar counts the browser shows for one combination of its tool, recency, status, archive, and search
/// filters, with the sessions a search found in messages. The browser re-renders on every keystroke, click, and poll tick, and filtering a few thousand sessions
/// takes milliseconds, so the store keeps the last answer until one of `Inputs` changes.
struct FilteredSidebarProjection {
    struct Inputs: Equatable {
        let projectionInputs: SidebarProjection.Inputs
        let titleAliases: ConversationTitleAliases
        let providerFilter: ConversationProviderFilter
        let recencyFilter: SessionRecencyFilter
        let statusFilter: SessionStatusFilter
        let archiveFilter: SessionArchiveFilter
        let archived: ArchivedSessions
        /// Kept whatever the status filter, for the filter bar's counts.
        let running: SessionsRunning
        let waiting: SessionsWaitingForYou
        let searchText: String
        /// Sessions whose messages hold the search text, listed along with those whose title or ID does.
        let messageMatchConversationIDs: Set<String>
        /// Which sessions agent-bridge dispatched from which, to list each under its parent (DSC-58).
        var dispatchLinks = AgentBridgeDispatchLinks()
        /// `Date.now` rounded down to the minute. The Recent filter classifies against the current time, so the
        /// time belongs to the inputs; minute precision re-classifies an aging session at most a minute late
        /// without making every render a cache miss.
        let recencyNow: Date
    }

    let inputs: Inputs
    /// Narrowed by the tool, recency, and search filters, in sidebar order. A session dispatched from a listed session
    /// is in `dispatchedChildrenByParentID` instead.
    let projects: [ProjectConversationGroup]
    /// Listed sessions agent-bridge dispatched, by the `id` of the listed session that dispatched them, newest first.
    let dispatchedChildrenByParentID: [String: [Conversation]]
    /// The sessions `projects` and `dispatchedChildrenByParentID` list, so Back and Forward can tell which ones the
    /// sidebar still lists.
    let listedConversationIDs: Set<String>
    /// The tool and archive filters' sessions before the recency filter: the filter bar's "All" count.
    let allSessionCount: Int
    /// The tool filter's archived sessions, listed or not: the filter bar's "Show archived" count.
    let archivedSessionCount: Int
    /// Those of `allSessionCount`'s sessions the Recent filter keeps: the filter bar's "Recent" count.
    let recentSessionCount: Int
    /// Those of `allSessionCount`'s sessions whose CLI runs: the filter bar's "Running" count.
    let runningSessionCount: Int
    /// Those of `allSessionCount`'s sessions whose CLI waits on you: the filter bar's "Waiting for you" count.
    let waitingSessionCount: Int

    init(inputs: Inputs, projection: SidebarProjection, title: (Conversation) -> String) {
        self.inputs = inputs
        let toolConversations = projection.conversations.filter {
            inputs.providerFilter.includes($0.provider) && !inputs.dispatchLinks.isHidden($0)
        }
        archivedSessionCount = toolConversations.filter { inputs.archived.isArchived(conversationID: $0.id) }.count
        let countedConversations = toolConversations.filter { inputs.archiveFilter.includes($0, archived: inputs.archived) }
        allSessionCount = countedConversations.count
        recentSessionCount = countedConversations
            .filter { SessionRecencyFilter.recent.includes($0, now: inputs.recencyNow) }
            .count
        runningSessionCount = countedConversations.filter { inputs.running.conversationIDs.contains($0.id) }.count
        waitingSessionCount = countedConversations.filter { inputs.waiting.conversationIDs.contains($0.id) }.count
        let filteredProjects = SidebarProjectFiltering.projects(
            projection.projectGroups,
            providerFilter: inputs.providerFilter,
            recencyFilter: inputs.recencyFilter,
            statusFilter: inputs.statusFilter,
            archiveFilter: inputs.archiveFilter,
            archived: inputs.archived,
            running: inputs.running,
            waiting: inputs.waiting,
            now: inputs.recencyNow
        )
        let searchedProjects = SidebarProjectFiltering.projects(
            filteredProjects,
            matching: inputs.searchText,
            title: title,
            messageMatchConversationIDs: inputs.messageMatchConversationIDs
        )
        let nesting = DispatchedSessionNesting.nest(searchedProjects, links: inputs.dispatchLinks)
        projects = nesting.projects
        dispatchedChildrenByParentID = nesting.childrenByParentID
        listedConversationIDs = Set(
            searchedProjects.lazy
                .flatMap(\.conversations)
                .filter { !inputs.dispatchLinks.isHidden($0) }
                .map(\.id)
        )
    }
}
