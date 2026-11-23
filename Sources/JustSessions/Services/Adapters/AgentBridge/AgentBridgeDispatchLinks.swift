import Foundation

/// Sessions a Claude Code session dispatched to another CLI through agent-bridge, a Claude Code plugin that runs the
/// Codex and Antigravity CLIs as sub-agents in native, resumable sessions. Each dispatch appends a line to `links.jsonl`
/// in agent-bridge's folder (`AGENT_BRIDGE_HOME`, or `~/.claude/agent-bridge`), naming the session that dispatched it
/// and the session it started:
///
///     {"v":1,"parent":{"cli":"claude","session_id":"…"},"child":{"cli":"codex","session_id":"…"},…}
///
/// `cli` is the CLI's command name (`ConversationProvider.executableName`). The sidebar lists a dispatched session under
/// the session that dispatched it (DSC-58); unlike a subagent's, it stays a session of its own. Sessions on this Mac only.
struct AgentBridgeDispatchLinks: Equatable, Sendable {
    /// The `Conversation.id` of the session that dispatched each session, by the dispatched session's `Conversation.id`.
    let parentIDByChildID: [String: String]

    init(parentIDByChildID: [String: String] = [:]) {
        self.parentIDByChildID = parentIDByChildID
    }

    /// Lines that can't be read are skipped. The first line naming a session wins: the dispatch that started it.
    init(jsonLines data: Data) {
        var parentIDByChildID: [String: String] = [:]
        for line in data.split(separator: UInt8(ascii: "\n")) {
            guard let object = try? JSONSerialization.jsonObject(with: Data(line)) as? [String: Any],
                  let parentID = Self.conversationID(object["parent"]),
                  let childID = Self.conversationID(object["child"]),
                  parentID != childID,
                  parentIDByChildID[childID] == nil else { continue }
            parentIDByChildID[childID] = parentID
        }
        self.init(parentIDByChildID: parentIDByChildID)
    }

    var isEmpty: Bool { parentIDByChildID.isEmpty }

    /// The `id` of the session that dispatched `conversation`, listed or not.
    func parentID(of conversation: Conversation) -> String? {
        parentIDByChildID[conversation.id]
    }

    private static func conversationID(_ endpoint: Any?) -> String? {
        guard let endpoint = endpoint as? [String: Any],
              let cli = endpoint["cli"] as? String,
              let sessionID = endpoint["session_id"] as? String,
              ConversationMetadata.isValidSessionID(sessionID),
              let provider = ConversationProvider.allCases.first(where: { $0.executableName == cli }) else { return nil }
        return Conversation.id(provider: provider, sessionID: sessionID, host: .thisMac)
    }
}

/// agent-bridge's `links.jsonl`, read again only once its size or modification date changes, as every refresh of this
/// Mac asks for it.
struct AgentBridgeDispatchLinksFile {
    let url: URL
    private(set) var links = AgentBridgeDispatchLinks()
    private var readStamp: Stamp?

    init(url: URL = Self.defaultURL()) {
        self.url = url
    }

    static func defaultURL(environment: [String: String] = ProcessInfo.processInfo.environment) -> URL {
        if let home = environment["AGENT_BRIDGE_HOME"], !home.isEmpty {
            return URL(fileURLWithPath: (home as NSString).expandingTildeInPath, isDirectory: true)
                .appending(path: "links.jsonl")
        }
        return FileManager.default.homeDirectoryForCurrentUser.appending(path: ".claude/agent-bridge/links.jsonl")
    }

    /// Whether `links` changed. A missing file has no links.
    mutating func reload() -> Bool {
        // Not `URL.resourceValues`: a URL keeps the values it read, so a file appended to later would look unchanged.
        let attributes = try? FileManager.default.attributesOfItem(atPath: url.path(percentEncoded: false))
        let stamp = attributes.map {
            Stamp(
                size: ($0[.size] as? NSNumber)?.intValue ?? 0,
                modified: $0[.modificationDate] as? Date ?? .distantPast
            )
        }
        guard stamp != readStamp else { return false }
        readStamp = stamp
        let read = stamp == nil
            ? AgentBridgeDispatchLinks()
            : AgentBridgeDispatchLinks(jsonLines: (try? Data(contentsOf: url)) ?? Data())
        guard read != links else { return false }
        links = read
        return true
    }

    private struct Stamp: Equatable {
        let size: Int
        let modified: Date
    }
}
