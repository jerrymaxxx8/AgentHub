import Foundation
import Testing
@testable import JustSessions

struct AgentBridgeDispatchLinksTests {
    private let claudeSession = "4ed55fda-a233-4028-b178-06fde1b6c429"
    private let otherClaudeSession = "9a1b2c3d-0000-4000-8000-000000000001"
    private let codexThread = "01a206bd-5fe0-73a1-bd71-746bdff1214d"
    private let agyConversation = "630e3f4d-f918-496c-b06a-54993590ead8"

    private var claudeParentID: String { Conversation.id(provider: .claude, sessionID: claudeSession, host: .thisMac) }

    private func line(parent: String, parentCLI: String = "claude", child: String, childCLI: String) -> String {
        #"{"v":1,"parent":{"cli":"\#(parentCLI)","session_id":"\#(parent)"},"child":{"cli":"\#(childCLI)","session_id":"\#(child)"},"cwd":"/tmp"}"#
    }

    @Test func namesTheClaudeSessionThatDispatchedEachCodexOrAntigravitySession() {
        let links = AgentBridgeDispatchLinks(jsonLines: Data([
            line(parent: claudeSession, child: codexThread, childCLI: "codex"),
            line(parent: claudeSession, child: agyConversation, childCLI: "agy"),
        ].joined(separator: "\n").utf8))

        #expect(links.parentID(of: .fixture(provider: .codex, sessionID: codexThread)) == claudeParentID)
        #expect(links.parentID(of: .fixture(provider: .antigravity, sessionID: agyConversation)) == claudeParentID)
        #expect(links.parentID(of: .fixture(provider: .codex)) == nil)
        // The same session ID under another CLI is another session.
        #expect(links.parentID(of: .fixture(provider: .antigravity, sessionID: codexThread)) == nil)
    }

    @Test func keepsTheFirstDispatchAndSkipsLinesItCannotRead() {
        let links = AgentBridgeDispatchLinks(jsonLines: Data([
            "not json",
            line(parent: claudeSession, child: codexThread, childCLI: "codex"),
            line(parent: otherClaudeSession, child: codexThread, childCLI: "codex"),
            line(parent: claudeSession, child: agyConversation, childCLI: "gemini"),
            line(parent: claudeSession, child: "not-a-uuid", childCLI: "codex"),
            line(parent: codexThread, parentCLI: "codex", child: codexThread, childCLI: "codex"),
            "",
        ].joined(separator: "\n").utf8))

        #expect(links.parentIDByChildID == [
            Conversation.id(provider: .codex, sessionID: codexThread, host: .thisMac): claudeParentID,
        ])
    }

    @Test func appliesOnlyToSessionsOnThisMac() {
        let links = AgentBridgeDispatchLinks(jsonLines: Data(line(parent: claudeSession, child: codexThread, childCLI: "codex").utf8))

        #expect(links.parentID(of: .fixture(provider: .codex, sessionID: codexThread, host: .ssh("devbox"))) == nil)
    }

    @Test func readsTheFileAgainOnlyOnceItChanges() throws {
        let directory = FileManager.default.temporaryDirectory.appending(path: "agent-bridge-links-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appending(path: "links.jsonl")
        var file = AgentBridgeDispatchLinksFile(url: url)

        let changedWithoutFile = file.reload()
        #expect(!changedWithoutFile)
        #expect(file.links.isEmpty)

        try Data((line(parent: claudeSession, child: codexThread, childCLI: "codex") + "\n").utf8).write(to: url)
        let changedOnFirstLine = file.reload()
        #expect(changedOnFirstLine)
        #expect(file.links.parentIDByChildID.count == 1)
        let changedUnmodified = file.reload()
        #expect(!changedUnmodified)

        let handle = try FileHandle(forWritingTo: url)
        try handle.seekToEnd()
        try handle.write(contentsOf: Data((line(parent: claudeSession, child: agyConversation, childCLI: "agy") + "\n").utf8))
        try handle.close()
        let changedOnAppend = file.reload()
        #expect(changedOnAppend)
        #expect(file.links.parentIDByChildID.count == 2)

        try FileManager.default.removeItem(at: url)
        let changedOnRemoval = file.reload()
        #expect(changedOnRemoval)
        #expect(file.links.isEmpty)
    }

    @Test func defaultsToAgentBridgesFolderUnlessItsHomeIsSet() {
        #expect(AgentBridgeDispatchLinksFile.defaultURL(environment: [:]).path().hasSuffix("/.claude/agent-bridge/links.jsonl"))
        #expect(AgentBridgeDispatchLinksFile.defaultURL(environment: ["AGENT_BRIDGE_HOME": "/tmp/bridge"]).path() == "/tmp/bridge/links.jsonl")
    }
}
