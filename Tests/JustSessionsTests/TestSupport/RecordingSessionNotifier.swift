import Foundation
@testable import JustSessions

/// Stands in for macOS notifications: keeps what the store would post.
@MainActor
final class RecordingSessionNotifier: SessionNotifying {
    var isApplicationActive = false
    /// An unset window presents the first workspace. Set the closure to simulate another workspace, reader or sheet.
    var frontmostWindow: (() -> AttentionWindowContent?)?
    private(set) var notifications: [SessionNotification] = []

    func frontmostContent(in registry: WorkspaceWindowRegistry) -> AttentionWindowContent? {
        guard isApplicationActive else { return nil }
        if let frontmostWindow { return frontmostWindow() }
        return registry.stores.first.map(AttentionWindowContent.workspace)
    }

    func notify(_ notification: SessionNotification) {
        notifications.append(notification)
    }
}
