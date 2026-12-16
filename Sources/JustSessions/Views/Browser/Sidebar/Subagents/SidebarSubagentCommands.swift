import SwiftUI

/// View → Show Subagents / Hide Subagents, with ⌘., toggling Settings → General → Sidebar's
/// "Show subagents under the sessions that started them".
struct SidebarSubagentCommands: Commands {
    @ObservedObject private var languageStore = AppLanguageStore.shared
    @AppStorage(SidebarSubagentRows.showsSubagentsUserDefaultsKey) private var showsSubagents = false

    var body: some Commands {
        CommandGroup(after: .sidebar) {
            Button(AppLocalization.string(showsSubagents ? "Hide Subagents" : "Show Subagents",
                                          language: languageStore.language)) {
                showsSubagents.toggle()
            }
            .keyboardShortcut(".", modifiers: .command)
        }
    }
}
