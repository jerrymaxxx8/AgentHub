import Foundation
import Testing
@testable import JustSessions

@MainActor
@Suite(.serialized, .oneHeldThreadAtATime)
struct AppendedSessionNameFollowingTests {
    @Test func aBusyFilesReadLeavesTheMainActorFreeAndAppliesItsName() async throws {
        let fixture = try Fixture()
        defer { fixture.close() }
        let gate = NameReadGate()
        let readers = AppendedSessionNameReaders(readLines: { gate.read(&$0) })
        await fixture.store.followAppendedSessionNames(readers: readers, codexDirectory: fixture.folder)
        try fixture.appendName()
        gate.arm()
        let following = Task { await fixture.store.followAppendedSessionNames(readers: readers, codexDirectory: fixture.folder) }
        do {
            // This runs on the main actor while the file reader is still blocked.
            try await expectEventually { gate.hasStarted }
            let readOnMainThread = gate.readOnMainThread
            #expect(!readOnMainThread)
        } catch {
            gate.release()
            await following.value
            throw error
        }
        gate.release()
        await following.value
        #expect(fixture.tab.displayTitle == "background-name")
        let current = try #require(fixture.store.conversation(withID: fixture.conversation.id))
        #expect(fixture.store.title(for: current) == "background-name")
    }

    enum Change: CaseIterable, Sendable { case closed, ended, relinked }

    @Test(arguments: Change.allCases)
    func aNameReadBeforeTheTabChangedCannotRenameItsNewSession(_ change: Change) async throws {
        let fixture = try Fixture()
        defer { fixture.close() }
        let gate = NameReadGate()
        let readers = AppendedSessionNameReaders(readLines: { gate.read(&$0) })
        await fixture.store.followAppendedSessionNames(readers: readers, codexDirectory: fixture.folder)
        try fixture.appendName()
        gate.arm()
        let following = Task { await fixture.store.followAppendedSessionNames(readers: readers, codexDirectory: fixture.folder) }
        do {
            try await expectEventually { gate.hasStarted }
            switch change {
            case .closed: fixture.store.closeTerminal(fixture.tab.id)
            case .ended: fixture.tab.processFinished(exitCode: 0)
            case .relinked:
                let other = Conversation.fixture(provider: .pi, title: "Other", sourceFile: fixture.folder.appendingPathComponent("other.jsonl"))
                fixture.tab.synchronize(conversation: other, displayTitle: "Other")
            }
        } catch {
            gate.release()
            await following.value
            throw error
        }
        gate.release()
        await following.value
        #expect(fixture.tab.displayTitle == (change == .relinked ? "Other" : "Session"))
        #expect(fixture.store.conversation(withID: fixture.conversation.id)?.suggestedTitle == "Session")
    }

    @Test func claudeAITitleUpdatesLiveButNeverOverwritesCustomTitleOrAppRename() async throws {
        let folder = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: folder) }
        let settings = try IsolatedUserDefaults()
        defer { settings.removeSuite() }
        let file = folder.appendingPathComponent("\(UUID().uuidString).jsonl")
        try Data("{}\n".utf8).write(to: file)
        let conversation = Conversation.fixture(provider: .claude, title: "Initial", projectPath: folder.path, sourceFile: file)
        let store = ConversationStore(adapters: [], userDefaults: settings.userDefaults, startsBackgroundPolling: false)
        defer { store.closeAllTerminals() }
        store.replaceConversations(on: .thisMac, with: [conversation])
        let tab = TerminalSession(
            engine: .swiftTerm, conversation: conversation, provider: .claude, projectPath: folder.path,
            action: .resume, displayTitle: "Initial",
            command: NativeCLICommand(executablePath: "/usr/bin/true", arguments: [], workingDirectory: folder.path, environment: [])
        )
        store.openTerminal(tab)
        let readers = AppendedSessionNameReaders()
        await store.followAppendedSessionNames(readers: readers, codexDirectory: folder)

        func append(_ line: String) throws {
            let handle = try FileHandle(forWritingTo: file)
            defer { try? handle.close() }
            try handle.seekToEnd()
            try handle.write(contentsOf: Data((line + "\n").utf8))
        }

        // 1. Auto ai-title updates live.
        try append(#"{"type":"ai-title","aiTitle":"Auto title 1","sessionId":"\#(conversation.sessionID)"}"#)
        await store.followAppendedSessionNames(readers: readers, codexDirectory: folder)
        #expect(tab.displayTitle == "Auto title 1")
        #expect(store.conversation(withID: conversation.id)?.suggestedTitle == "Auto title 1")
        #expect(store.conversation(withID: conversation.id)?.hasExplicitTitle == false)

        // 2. Manual /rename custom-title overrides ai-title.
        try append(#"{"type":"custom-title","customTitle":"Manual /rename","sessionId":"\#(conversation.sessionID)"}"#)
        await store.followAppendedSessionNames(readers: readers, codexDirectory: folder)
        #expect(tab.displayTitle == "Manual /rename")
        #expect(store.conversation(withID: conversation.id)?.suggestedTitle == "Manual /rename")
        #expect(store.conversation(withID: conversation.id)?.hasExplicitTitle == true)

        // 3. Repeated ai-title appended afterwards must NOT overwrite manual /rename.
        try append(#"{"type":"ai-title","aiTitle":"Auto title 2","sessionId":"\#(conversation.sessionID)"}"#)
        await store.followAppendedSessionNames(readers: readers, codexDirectory: folder)
        #expect(tab.displayTitle == "Manual /rename")
        #expect(store.conversation(withID: conversation.id)?.suggestedTitle == "Manual /rename")

        // 4. App-side rename overrides CLI name, ignores subsequent ai-title, and yields to a newer explicit /rename.
        let latest = try #require(store.conversation(withID: conversation.id))
        store.rename(latest, to: "App alias")
        try append(#"{"type":"ai-title","aiTitle":"Auto title 3","sessionId":"\#(conversation.sessionID)"}"#)
        await store.followAppendedSessionNames(readers: readers, codexDirectory: folder)
        #expect(tab.displayTitle == "App alias")

        try append(#"{"type":"custom-title","customTitle":"Second /rename","sessionId":"\#(conversation.sessionID)"}"#)
        await store.followAppendedSessionNames(readers: readers, codexDirectory: folder)
        #expect(tab.displayTitle == "Second /rename")
        let afterSecondRename = try #require(store.conversation(withID: conversation.id))
        #expect(store.title(for: afterSecondRename) == "Second /rename")
        #expect(afterSecondRename.suggestedTitle == "Second /rename")

        // 5. Renaming in the app again overrides back.
        store.rename(afterSecondRename, to: "App alias 2")
        #expect(tab.displayTitle == "App alias 2")
        #expect(store.title(for: afterSecondRename) == "App alias 2")
    }

    @MainActor
    private struct Fixture {
        let folder: URL
        let settings: IsolatedUserDefaults
        let conversation: Conversation
        let store: ConversationStore
        let tab: TerminalSession

        init() throws {
            folder = try makeTemporaryDirectory()
            settings = try IsolatedUserDefaults()
            let file = folder.appendingPathComponent("session.jsonl")
            try Data("{}\n".utf8).write(to: file)
            conversation = .fixture(provider: .pi, projectPath: folder.path, sourceFile: file)
            store = ConversationStore(adapters: [], userDefaults: settings.userDefaults, startsBackgroundPolling: false)
            store.replaceConversations(on: .thisMac, with: [conversation])
            tab = TerminalSession(engine: .swiftTerm, conversation: conversation, provider: .pi, projectPath: folder.path,
                                  action: .resume, displayTitle: "Session",
                                  command: NativeCLICommand(executablePath: "/usr/bin/true", arguments: [],
                                                            workingDirectory: folder.path, environment: []))
            store.openTerminal(tab)
        }

        func appendName() throws {
            let handle = try FileHandle(forWritingTo: conversation.sourceFile)
            defer { try? handle.close() }
            try handle.seekToEnd()
            try handle.write(contentsOf: Data("{\"type\":\"session_info\",\"name\":\"background-name\"}\n".utf8))
        }

        func close() {
            store.closeAllTerminals()
            settings.removeSuite()
            try? FileManager.default.removeItem(at: folder)
        }
    }
}

private final class NameReadGate: @unchecked Sendable {
    private let lock = NSLock()
    private let semaphore = DispatchSemaphore(value: 0)
    private var armed = false
    private var started = false
    private var onMainThread = false

    var hasStarted: Bool { lock.withLock { started } }
    var readOnMainThread: Bool { lock.withLock { onMainThread } }
    func arm() { lock.withLock { armed = true } }
    func release() { semaphore.signal() }

    func read(_ reader: inout AppendedJSONLinesReader) -> [Data] {
        let shouldWait = lock.withLock {
            guard armed else { return false }
            armed = false
            started = true
            onMainThread = Thread.isMainThread
            return true
        }
        // Only the test releases this read; a busy main actor can take longer than a wall-clock timeout.
        if shouldWait { semaphore.wait() }
        return reader.newLines()
    }
}
