import Foundation
import Testing
@testable import JustSessions

struct AgentBridgeDispatchLinksTests {
    private let claudeSession = "4ed55fda-a233-4028-b178-06fde1b6c429"
    private let otherClaudeSession = "9a1b2c3d-0000-4000-8000-000000000001"
    private let codexParentSession = "7f3c9d1a-0000-4000-8000-000000000002"
    private let agyParentSession = "8b4e1f2c-0000-4000-8000-000000000003"
    private let codexThread = "01a206bd-5fe0-73a1-bd71-746bdff1214d"
    private let otherCodexThread = "01a206bd-5fe0-73a1-bd71-746bdff1214e"
    private let agyConversation = "630e3f4d-f918-496c-b06a-54993590ead8"
    private let otherAgyConversation = "630e3f4d-f918-496c-b06a-54993590ead9"

    private var claudeParentID: String { Conversation.id(provider: .claude, sessionID: claudeSession, host: .thisMac) }
    private var codexParentID: String { Conversation.id(provider: .codex, sessionID: codexParentSession, host: .thisMac) }
    private var agyParentID: String { Conversation.id(provider: .antigravity, sessionID: agyParentSession, host: .thisMac) }

    private func line(parent: String, parentCLI: String = "claude", child: String, childCLI: String) -> String {
        #"{"v":1,"parent":{"cli":"\#(parentCLI)","session_id":"\#(parent)"},"child":{"cli":"\#(childCLI)","session_id":"\#(child)"},"cwd":"/tmp"}"#
    }

    private func parentlessLine(child: String, childCLI: String) -> String {
        #"{"v":1,"parent":null,"child":{"cli":"\#(childCLI)","session_id":"\#(child)"},"cwd":"/tmp"}"#
    }

    @Test func namesTheParentSessionAcrossClaudeCodexAndAntigravity() {
        let links = AgentBridgeDispatchLinks(jsonLines: Data([
            line(parent: claudeSession, parentCLI: "claude", child: codexThread, childCLI: "codex"),
            line(parent: codexParentSession, parentCLI: "codex", child: agyConversation, childCLI: "agy"),
            line(parent: agyParentSession, parentCLI: "agy", child: otherCodexThread, childCLI: "codex"),
        ].joined(separator: "\n").utf8))

        #expect(links.parentID(of: .fixture(provider: .codex, sessionID: codexThread)) == claudeParentID)
        #expect(links.parentID(of: .fixture(provider: .antigravity, sessionID: agyConversation)) == codexParentID)
        #expect(links.parentID(of: .fixture(provider: .codex, sessionID: otherCodexThread)) == agyParentID)
        #expect(links.parentID(of: .fixture(provider: .codex)) == nil)
        // The same session ID under another CLI is another session.
        #expect(links.parentID(of: .fixture(provider: .antigravity, sessionID: codexThread)) == nil)
        #expect(links.hiddenChildIDs.isEmpty)
    }

    @Test func recordsParentlessDispatchesAsHiddenAndNonEmpty() {
        let links = AgentBridgeDispatchLinks(jsonLines: Data([
            parentlessLine(child: codexThread, childCLI: "codex"),
            parentlessLine(child: agyConversation, childCLI: "agy"),
            // Missing or malformed parent objects are skipped rather than treated as parent: null.
            #"{"v":1,"child":{"cli":"codex","session_id":"\#(otherCodexThread)"}}"#,
            #"{"v":1,"parent":{"cli":"gemini","session_id":"\#(claudeSession)"},"child":{"cli":"agy","session_id":"\#(otherAgyConversation)"}}"#,
        ].joined(separator: "\n").utf8))

        #expect(!links.isEmpty)
        #expect(links.parentIDByChildID.isEmpty)
        #expect(links.isHidden(.fixture(provider: .codex, sessionID: codexThread)))
        #expect(links.isHidden(.fixture(provider: .antigravity, sessionID: agyConversation)))
        #expect(!links.isHidden(.fixture(provider: .codex, sessionID: otherCodexThread)))
        #expect(!links.isHidden(.fixture(provider: .antigravity, sessionID: otherAgyConversation)))
    }

    @Test func keepsTheFirstDispatchAcrossParentedAndParentlessLinesAndSkipsUnreadableLines() {
        let links = AgentBridgeDispatchLinks(jsonLines: Data([
            "not json",
            line(parent: claudeSession, child: codexThread, childCLI: "codex"),
            line(parent: otherClaudeSession, child: codexThread, childCLI: "codex"),
            parentlessLine(child: codexThread, childCLI: "codex"),
            parentlessLine(child: agyConversation, childCLI: "agy"),
            line(parent: claudeSession, child: agyConversation, childCLI: "agy"),
            line(parent: claudeSession, child: otherAgyConversation, childCLI: "gemini"),
            line(parent: claudeSession, child: "not-a-uuid", childCLI: "codex"),
            line(parent: otherCodexThread, parentCLI: "codex", child: otherCodexThread, childCLI: "codex"),
            "",
        ].joined(separator: "\n").utf8))

        let codexChildID = Conversation.id(provider: .codex, sessionID: codexThread, host: .thisMac)
        let agyChildID = Conversation.id(provider: .antigravity, sessionID: agyConversation, host: .thisMac)
        #expect(links.parentIDByChildID == [codexChildID: claudeParentID])
        #expect(links.hiddenChildIDs == [agyChildID])
    }

    @Test func appliesOnlyToSessionsOnThisMac() {
        let links = AgentBridgeDispatchLinks(jsonLines: Data([
            line(parent: claudeSession, child: codexThread, childCLI: "codex"),
            parentlessLine(child: agyConversation, childCLI: "agy"),
        ].joined(separator: "\n").utf8))

        #expect(links.parentID(of: .fixture(provider: .codex, sessionID: codexThread, host: .ssh("devbox"))) == nil)
        #expect(!links.isHidden(.fixture(provider: .antigravity, sessionID: agyConversation, host: .ssh("devbox"))))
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

    @Test func mergesPrimaryAndLegacyFilesWithPrimaryWinningAndReloadsWhenEitherChanges() throws {
        let directory = FileManager.default.temporaryDirectory.appending(path: "agent-bridge-dual-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let primaryURL = directory.appending(path: "primary-links.jsonl")
        let legacyURL = directory.appending(path: "legacy-links.jsonl")
        var file = AgentBridgeDispatchLinksFile(urls: [primaryURL, legacyURL])

        #expect(!file.reload())
        #expect(file.links.isEmpty)

        // Legacy file alone works.
        try Data([
            line(parent: claudeSession, child: codexThread, childCLI: "codex"),
            line(parent: claudeSession, child: otherCodexThread, childCLI: "codex"),
        ].joined(separator: "\n").utf8).write(to: legacyURL)
        #expect(file.reload())
        #expect(file.links.parentID(of: .fixture(provider: .codex, sessionID: codexThread)) == claudeParentID)
        #expect(file.links.parentID(of: .fixture(provider: .codex, sessionID: otherCodexThread)) == claudeParentID)
        #expect(!file.reload())

        // Primary file takes precedence for overlapping children while preserving legacy-only entries.
        try Data([
            parentlessLine(child: codexThread, childCLI: "codex"),
            line(parent: codexParentSession, parentCLI: "codex", child: agyConversation, childCLI: "agy"),
        ].joined(separator: "\n").utf8).write(to: primaryURL)
        #expect(file.reload())
        #expect(file.links.isHidden(.fixture(provider: .codex, sessionID: codexThread)))
        #expect(file.links.parentID(of: .fixture(provider: .codex, sessionID: codexThread)) == nil)
        #expect(file.links.parentID(of: .fixture(provider: .antigravity, sessionID: agyConversation)) == codexParentID)
        #expect(file.links.parentID(of: .fixture(provider: .codex, sessionID: otherCodexThread)) == claudeParentID)
        #expect(!file.reload())

        // Updating legacy file alone triggers reload.
        let handle = try FileHandle(forWritingTo: legacyURL)
        try handle.seekToEnd()
        try handle.write(contentsOf: Data(("\n" + line(parent: agyParentSession, parentCLI: "agy", child: otherAgyConversation, childCLI: "agy") + "\n").utf8))
        try handle.close()
        #expect(file.reload())
        #expect(file.links.parentID(of: .fixture(provider: .antigravity, sessionID: otherAgyConversation)) == agyParentID)

        // Removing primary falls back cleanly to legacy.
        try FileManager.default.removeItem(at: primaryURL)
        #expect(file.reload())
        #expect(!file.links.isHidden(.fixture(provider: .codex, sessionID: codexThread)))
        #expect(file.links.parentID(of: .fixture(provider: .codex, sessionID: codexThread)) == claudeParentID)
    }

    @Test func defaultsToPrimaryAndLegacyFoldersUnlessAgentBridgeHomeIsSet() {
        let defaults = AgentBridgeDispatchLinksFile.defaultURLs(environment: [:])
        #expect(defaults.count == 2)
        #expect(defaults[0].path().hasSuffix("/.agents/bridge/links.jsonl"))
        #expect(defaults[1].path().hasSuffix("/.claude/agent-bridge/links.jsonl"))

        let custom = AgentBridgeDispatchLinksFile.defaultURLs(environment: ["AGENT_BRIDGE_HOME": "/tmp/bridge"])
        #expect(custom.map { $0.path() } == ["/tmp/bridge/links.jsonl"])
    }
}
