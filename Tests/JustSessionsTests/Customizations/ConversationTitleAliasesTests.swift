import Foundation
import Testing
@testable import JustSessions

struct ConversationTitleAliasesTests {
    @Test func sameSessionIDOnAnotherHostKeepsItsOwnTitle() {
        let sessionID = UUID().uuidString.lowercased()
        let onThisMac = Conversation.fixture(sessionID: sessionID, title: "On this Mac")
        let onDevbox = Conversation.fixture(sessionID: sessionID, title: "On devbox", host: .ssh("devbox"))
        var aliases = ConversationTitleAliases()

        aliases.rename(onThisMac, to: "Renamed")

        #expect(aliases.title(for: onThisMac) == "Renamed")
        #expect(aliases.title(for: onDevbox) == "On devbox")
    }

    @Test func savedTitlesLoadBackUnchanged() throws {
        let isolatedUserDefaults = try IsolatedUserDefaults()
        defer { isolatedUserDefaults.removeSuite() }
        var aliases = ConversationTitleAliases()
        aliases.rename(.fixture(title: "a"), to: "Überarbeitung 🚀")
        aliases.rename(.fixture(title: "b"), to: "two\nlines inside")
        aliases.rename(.fixture(title: "c", host: .ssh("me@devbox")), to: "Remote")

        aliases.save(to: isolatedUserDefaults.userDefaults)

        #expect(ConversationTitleAliases.load(from: isolatedUserDefaults.userDefaults) == aliases)
    }

    @Test func aSettingOfTheWrongShapeLoadsAsNoCustomTitles() throws {
        let isolatedUserDefaults = try IsolatedUserDefaults()
        defer { isolatedUserDefaults.removeSuite() }

        isolatedUserDefaults.userDefaults.set("not a dictionary", forKey: ConversationTitleAliases.userDefaultsKey)
        #expect(ConversationTitleAliases.load(from: isolatedUserDefaults.userDefaults) == ConversationTitleAliases())

        isolatedUserDefaults.userDefaults.set(["claude:1": 42], forKey: ConversationTitleAliases.userDefaultsKey)
        #expect(ConversationTitleAliases.load(from: isolatedUserDefaults.userDefaults) == ConversationTitleAliases())
    }

    /// Random renames and removals over a few conversations. After each step the renamed conversation shows the
    /// trimmed title (or its suggested one), no other conversation's title changes, and no stored title is blank,
    /// padded, or just the suggested title.
    @Test func randomRenamesKeepEveryTitleConsistent() {
        var generator = SeededRandomNumberGenerator(seed: 0xA11A5)
        let conversations = (0..<5).map { Conversation.fixture(title: "Suggested \($0)") }
        let suggestedTitlesByID = Dictionary(uniqueKeysWithValues: conversations.map { ($0.id, $0.suggestedTitle) })
        let proposedTitles = ["", "  ", "\n", "Custom", "  Custom  ", "Other\n", "Suggested 0", " Suggested 1 ", "Suggested 2"]
        var aliases = ConversationTitleAliases()

        for _ in 0..<1_000 {
            let conversation = conversations.randomElement(using: &generator)!
            let titlesBefore = conversations.map { aliases.title(for: $0) }
            if Int.random(in: 0..<5, using: &generator) == 0 {
                aliases.removeTitle(forConversationID: conversation.id)
                #expect(aliases.title(for: conversation) == conversation.suggestedTitle)
            } else {
                let proposedTitle = proposedTitles.randomElement(using: &generator)!
                aliases.rename(conversation, to: proposedTitle)
                let trimmedTitle = proposedTitle.trimmingCharacters(in: .whitespacesAndNewlines)
                #expect(aliases.title(for: conversation) == (trimmedTitle.isEmpty ? conversation.suggestedTitle : trimmedTitle))
            }

            for (index, other) in conversations.enumerated() where other.id != conversation.id {
                #expect(aliases.title(for: other) == titlesBefore[index])
            }
            for (conversationID, customTitle) in aliases.customTitlesByConversationID {
                #expect(!customTitle.isEmpty)
                #expect(customTitle == customTitle.trimmingCharacters(in: .whitespacesAndNewlines))
                #expect(customTitle != suggestedTitlesByID[conversationID])
            }
        }
    }

    @Test func laterCLIRenameSupersedesAppAliasAndCanBeOverriddenBack() {
        var aliases = ConversationTitleAliases()
        let codex = Conversation.fixture(provider: .codex, title: "Original Codex")
        aliases.rename(codex, to: "App Codex Name")
        #expect(aliases.title(for: codex) == "App Codex Name")
        #expect(!aliases.needsReconcile(with: [codex]))

        // Codex renamed externally -> supersedes app alias.
        let codexRenamed = codex.withSuggestedTitle("Renamed In Codex")
        #expect(aliases.needsReconcile(with: [codexRenamed]))
        #expect(aliases.reconcile(with: [codexRenamed]))
        #expect(aliases.title(for: codexRenamed) == "Renamed In Codex")
        #expect(aliases.customTitlesByConversationID[codex.id] == nil)
        #expect(!aliases.needsReconcile(with: [codexRenamed]))

        // Renaming in the app again overrides the new CLI title.
        aliases.rename(codexRenamed, to: "App Name 2")
        #expect(aliases.title(for: codexRenamed) == "App Name 2")
        #expect(!aliases.needsReconcile(with: [codexRenamed]))
    }

    @Test func claudeOnlyExplicitRenameSupersedesAppAliasNotAITitle() {
        var aliases = ConversationTitleAliases()
        let claude = Conversation.fixture(provider: .claude, title: "Auto 1")
        aliases.rename(claude, to: "App Claude Name")

        // Automatic ai-title change (hasExplicitTitle == false) must NOT clear the app alias.
        let claudeAutoUpdated = claude.withSuggestedTitle("Auto 2", hasExplicitTitle: false)
        #expect(!aliases.needsReconcile(with: [claudeAutoUpdated]))
        #expect(!aliases.reconcile(with: [claudeAutoUpdated]))
        #expect(aliases.title(for: claudeAutoUpdated) == "App Claude Name")

        // Explicit /rename (hasExplicitTitle == true) DOES supersede the app alias.
        let claudeExplicitlyRenamed = claude.withSuggestedTitle("Manual /rename", hasExplicitTitle: true)
        #expect(aliases.needsReconcile(with: [claudeExplicitlyRenamed]))
        #expect(aliases.reconcile(with: [claudeExplicitlyRenamed]))
        #expect(aliases.title(for: claudeExplicitlyRenamed) == "Manual /rename")
    }

    @Test func legacyAliasesRecordBaselineLazilyAndRepeatedLiveRegistryNameDoesNotClearAlias() throws {
        let isolatedUserDefaults = try IsolatedUserDefaults()
        defer { isolatedUserDefaults.removeSuite() }
        let claude = Conversation.fixture(provider: .claude, title: "Old /rename", hasExplicitTitle: true)
        isolatedUserDefaults.userDefaults.set([claude.id: "Legacy App Name"], forKey: ConversationTitleAliases.userDefaultsKey)

        var aliases = ConversationTitleAliases.load(from: isolatedUserDefaults.userDefaults)
        #expect(aliases.title(for: claude) == "Legacy App Name")
        // First refresh lazily captures baseline without clearing the legacy alias.
        #expect(aliases.needsReconcile(with: [claude]))
        #expect(aliases.reconcile(with: [claude]))
        #expect(aliases.title(for: claude) == "Legacy App Name")
        #expect(!aliases.needsReconcile(with: [claude]))

        // Repeated poll reporting the same old /rename does not clear the app alias.
        #expect(!aliases.clearAliasIfSuperseded(byExplicitCLITitle: "Old /rename", currentSuggestedTitle: "Old /rename", conversationID: claude.id))
        #expect(aliases.title(for: claude) == "Legacy App Name")

        // A genuinely newer /rename clears the app alias.
        #expect(aliases.clearAliasIfSuperseded(byExplicitCLITitle: "New /rename", currentSuggestedTitle: "Old /rename", conversationID: claude.id))
        #expect(aliases.customTitlesByConversationID[claude.id] == nil)
    }
}
