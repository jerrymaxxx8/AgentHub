import SwiftUI

/// View → Show Subagents (⌘↑) and Hide Subagents (⌘↓), mirroring Settings → General → Sidebar's
/// "Show subagents under the sessions that started them". Kept enabled in both states so repeating either
/// shortcut stays a quiet no-op instead of beeping or reaching a terminal, and only writes to `UserDefaults`
/// when the setting actually changes.
struct SidebarSubagentCommands: Commands {
    @ObservedObject private var languageStore = AppLanguageStore.shared
    @AppStorage(SidebarSubagentRows.showsSubagentsUserDefaultsKey) private var showsSubagents = false

    var body: some Commands {
        CommandGroup(after: .sidebar) {
            Button(AppLocalization.string("Show Subagents", language: languageStore.language)) {
                if !showsSubagents { showsSubagents = true }
            }
            .keyboardShortcut(.upArrow, modifiers: .command)

            Button(AppLocalization.string("Hide Subagents", language: languageStore.language)) {
                if showsSubagents { showsSubagents = false }
            }
            .keyboardShortcut(.downArrow, modifiers: .command)
        }
    }
}
