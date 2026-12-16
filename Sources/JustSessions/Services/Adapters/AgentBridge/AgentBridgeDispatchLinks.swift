import Foundation

/// Sessions dispatched to another CLI through agent-bridge, which runs Codex and Antigravity CLIs as sub-agents in
/// native, resumable sessions. Each dispatch appends a line to `links.jsonl` in agent-bridge's folder
/// (`AGENT_BRIDGE_HOME`, or `~/.agents/bridge` merged with legacy `~/.claude/agent-bridge`), naming the session that
/// dispatched it (`claude`, `codex`, or `agy`) and the session it started:
///
///     {"v":1,"parent":{"cli":"claude","session_id":"…"},"child":{"cli":"codex","session_id":"…"},…}
///
/// A line with `"parent": null` marks a silent dispatch without an AgentHub parent session; the sidebar hides it
/// without deleting its files on disk.
///
/// `cli` is the CLI's command name (`ConversationProvider.executableName`). The sidebar lists a dispatched session under
/// the session that dispatched it (DSC-58); unlike a subagent's, it stays a session of its own. Sessions on this Mac only.
struct AgentBridgeDispatchLinks: Equatable, Sendable {
    /// The `Conversation.id` of the session that dispatched each session, by the dispatched session's `Conversation.id`.
    let parentIDByChildID: [String: String]
    /// Dispatched sessions recorded with `"parent": null` that should be hidden from the sidebar.
    let hiddenChildIDs: Set<String>

    init(parentIDByChildID: [String: String] = [:], hiddenChildIDs: Set<String> = []) {
        self.parentIDByChildID = parentIDByChildID
        self.hiddenChildIDs = parentIDByChildID.isEmpty
            ? hiddenChildIDs
            : hiddenChildIDs.subtracting(parentIDByChildID.keys)
    }

    /// Lines that can't be read are skipped. The first line naming a session wins: the dispatch that started it.
    init(jsonLines data: Data) {
        self.init(jsonLinesData: [data])
    }

    /// Merges multiple `links.jsonl` payloads in priority order while preserving first-line-wins per child session.
    init(jsonLinesData chunks: [Data]) {
        var parentIDByChildID: [String: String] = [:]
        var hiddenChildIDs: Set<String> = []
        for data in chunks {
            for line in data.split(separator: UInt8(ascii: "\n")) {
                guard let object = try? JSONSerialization.jsonObject(with: Data(line)) as? [String: Any],
                      let childID = Self.conversationID(object["child"]),
                      parentIDByChildID[childID] == nil,
                      !hiddenChildIDs.contains(childID) else { continue }
                if object["parent"] is NSNull {
                    hiddenChildIDs.insert(childID)
                } else if let parentID = Self.conversationID(object["parent"]), parentID != childID {
                    parentIDByChildID[childID] = parentID
                }
            }
        }
        self.init(parentIDByChildID: parentIDByChildID, hiddenChildIDs: hiddenChildIDs)
    }

    var isEmpty: Bool { parentIDByChildID.isEmpty && hiddenChildIDs.isEmpty }

    /// The `id` of the session that dispatched `conversation`, listed or not.
    func parentID(of conversation: Conversation) -> String? {
        parentIDByChildID[conversation.id]
    }

    /// Whether `conversation` was dispatched without an AgentHub parent (`"parent": null`) and should stay hidden.
    func isHidden(_ conversation: Conversation) -> Bool {
        hiddenChildIDs.contains(conversation.id)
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

/// agent-bridge's `links.jsonl` files, read again only once any file's size or modification date changes, as every
/// refresh of this Mac asks for them.
struct AgentBridgeDispatchLinksFile {
    let urls: [URL]
    private(set) var links = AgentBridgeDispatchLinks()
    private var readStamps: [Stamp?]

    init(urls: [URL] = Self.defaultURLs()) {
        self.urls = urls
        self.readStamps = Array(repeating: nil, count: urls.count)
    }

    init(url: URL) {
        self.init(urls: [url])
    }

    static func defaultURLs(environment: [String: String] = ProcessInfo.processInfo.environment) -> [URL] {
        if let home = environment["AGENT_BRIDGE_HOME"], !home.isEmpty {
            return [
                URL(fileURLWithPath: (home as NSString).expandingTildeInPath, isDirectory: true)
                    .appending(path: "links.jsonl")
            ]
        }
        let home = FileManager.default.homeDirectoryForCurrentUser
        return [
            home.appending(path: ".agents/bridge/links.jsonl"),
            home.appending(path: ".claude/agent-bridge/links.jsonl"),
        ]
    }

    /// Whether `links` changed. Missing files contribute no links; existing files are merged in `urls` order.
    mutating func reload() -> Bool {
        let stamps = urls.map(Self.stamp(at:))
        guard stamps != readStamps else { return false }
        readStamps = stamps
        let chunks = zip(urls, stamps).compactMap { url, stamp -> Data? in
            guard stamp != nil else { return nil }
            return try? Data(contentsOf: url)
        }
        let read = chunks.isEmpty
            ? AgentBridgeDispatchLinks()
            : AgentBridgeDispatchLinks(jsonLinesData: chunks)
        guard read != links else { return false }
        links = read
        return true
    }

    private static func stamp(at url: URL) -> Stamp? {
        // Not `URL.resourceValues`: a URL keeps the values it read, so a file appended to later would look unchanged.
        guard let attributes = try? FileManager.default.attributesOfItem(atPath: url.path(percentEncoded: false)) else {
            return nil
        }
        return Stamp(
            size: (attributes[.size] as? NSNumber)?.intValue ?? 0,
            modified: attributes[.modificationDate] as? Date ?? .distantPast
        )
    }

    private struct Stamp: Equatable {
        let size: Int
        let modified: Date
    }
}
