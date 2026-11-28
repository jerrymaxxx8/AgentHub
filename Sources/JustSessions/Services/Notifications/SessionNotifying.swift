import AppKit

/// The window in which a session can actually be read. A sheet, a hidden app, or another window has no content here.
enum AttentionWindowContent {
    case workspace(ConversationStore)
    case reader(String)
}

/// Where the store sends notifications about sessions that want you back. `SessionNotificationCenter` posts them
/// through macOS; tests record them.
@MainActor
protocol SessionNotifying: AnyObject {
    /// Whether the app is in front, where the selected tab is already in view.
    var isApplicationActive: Bool { get }
    func frontmostContent(in registry: WorkspaceWindowRegistry) -> AttentionWindowContent?
    func notify(_ notification: SessionNotification)
}

extension SessionNotifying {
    func frontmostContent(in registry: WorkspaceWindowRegistry) -> AttentionWindowContent? {
        guard isApplicationActive, let window = NSApp?.keyWindow, window.isVisible,
              !window.isMiniaturized, window.attachedSheet == nil else { return nil }
        if let reader = window.windowController as? SessionReadingWindowController {
            return .reader(reader.conversationID)
        }
        return registry.workspace(withWindowNumber: window.windowNumber).map { .workspace($0.store) }
    }
}
