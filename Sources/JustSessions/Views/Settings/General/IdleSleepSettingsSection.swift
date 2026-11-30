import SwiftUI

/// The power section of the General tab: whether macOS idle system sleep is prevented while a session is actively working.
struct IdleSleepSettingsSection: View {
    @ObservedObject var settingsStore: IdleSleepPreventionSettingsStore = .shared

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Power")
                .font(ThemeFont.heading)
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Toggle("Prevent idle sleep while a session is working", isOn: Binding(
                    get: { settingsStore.preventsIdleSleepWhileWorking },
                    set: { settingsStore.setPreventsIdleSleepWhileWorking($0) }
                ))
                .accessibilityIdentifier("settings.preventIdleSleepWhileWorking")
                HelpPopoverButton(
                    title: "Preventing idle sleep",
                    explanation: "Keeps this Mac awake while a session is actively working, including background tmux sessions. The display still sleeps as usual, and the Mac sleeps normally once all sessions are idle, waiting for input, or closed, or when you close the lid."
                )
                .accessibilityIdentifier("settings.help.preventIdleSleepWhileWorking")
            }
        }
    }
}
