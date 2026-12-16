import AppKit
import Carbon.HIToolbox

/// ⌘↑ and ⌘↓ turn Settings → General → Sidebar's "Show subagents under the sessions that started them" on and off.
/// Pure Command-arrow presses (no Shift, Control, or Option) are let through by `GhosttyTabTerminalView` so the main
/// menu's `SidebarSubagentCommands` receives them even while a Ghostty terminal has focus.
enum SidebarSubagentShortcut: Equatable, Sendable {
    case show
    case hide

    init?(_ event: NSEvent) {
        guard event.type == .keyDown,
              event.modifierFlags.intersection([.shift, .control, .option, .command]) == .command
        else { return nil }
        switch Int(event.keyCode) {
        case kVK_UpArrow: self = .show
        case kVK_DownArrow: self = .hide
        default: return nil
        }
    }

    var showsSubagents: Bool {
        switch self {
        case .show: true
        case .hide: false
        }
    }

    static func matches(_ event: NSEvent) -> Bool {
        Self(event) != nil
    }
}
