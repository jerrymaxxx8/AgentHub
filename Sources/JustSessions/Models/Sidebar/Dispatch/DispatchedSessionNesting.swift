import Foundation

/// Lists each session dispatched through agent-bridge under the session that dispatched it (DSC-58), after the
/// browser's filters and search: a dispatched session with a parent leaves its project's list only while that parent is
/// listed, so a filter or search that leaves the parent out never hides the child. A session dispatched with
/// `"parent": null` is hidden from the sidebar without deleting its files.
enum DispatchedSessionNesting {
    struct Result {
        let projects: [ProjectConversationGroup]
        /// Listed dispatched sessions by the `id` of the listed session that dispatched them, newest first.
        let childrenByParentID: [String: [Conversation]]
    }

    /// A session whose parent is itself listed under another stays in its project's list, so a chain or a loop of
    /// links never hides a session. Hidden parentless dispatches (`parent: null`) are omitted. A project left with no
    /// sessions and no pending new sessions is dropped.
    static func nest(_ projects: [ProjectConversationGroup], links: AgentBridgeDispatchLinks) -> Result {
        guard !links.isEmpty else { return Result(projects: projects, childrenByParentID: [:]) }
        let listedIDs: Set<String>
        let withListedParent: Set<String>
        if links.parentIDByChildID.isEmpty {
            listedIDs = []
            withListedParent = []
        } else {
            let visibleConversations = projects.lazy
                .flatMap(\.conversations)
                .filter { !links.isHidden($0) }
            listedIDs = Set(visibleConversations.map(\.id))
            withListedParent = Set(
                visibleConversations
                    .filter { links.parentID(of: $0).map(listedIDs.contains) == true }
                    .map(\.id)
            )
        }
        func nestedParentID(of conversation: Conversation) -> String? {
            guard let parentID = links.parentID(of: conversation), listedIDs.contains(parentID),
                  !withListedParent.contains(parentID) else { return nil }
            return parentID
        }

        var childrenByParentID: [String: [Conversation]] = [:]
        let nestedProjects: [ProjectConversationGroup] = projects.compactMap { project in
            var kept: [Conversation] = []
            for conversation in project.conversations {
                if links.isHidden(conversation) {
                    continue
                }
                if let parentID = nestedParentID(of: conversation) {
                    childrenByParentID[parentID, default: []].append(conversation)
                } else {
                    kept.append(conversation)
                }
            }
            guard kept.count != project.conversations.count else { return project }
            guard !kept.isEmpty || !project.pendingNewSessions.isEmpty else { return nil }
            return ProjectConversationGroup(
                projectPath: project.projectPath,
                displayName: project.displayName,
                pinnedPlace: project.pinnedPlace,
                conversations: kept,
                pendingNewSessions: project.pendingNewSessions
            )
        }
        for parentID in childrenByParentID.keys {
            childrenByParentID[parentID]?.sort { first, second in
                if first.updatedAt != second.updatedAt { return first.updatedAt > second.updatedAt }
                return first.id < second.id
            }
        }
        return Result(projects: nestedProjects, childrenByParentID: childrenByParentID)
    }
}
