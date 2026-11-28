import AppKit

/// The Dock icon's badge shows how many sessions the sidebar's notification bell lists, so a glance at the Dock tells
/// how many CLIs finished a turn or asked you something that you have not read, without banners. It counts every
/// unread mark, the tab on screen included; see `UnseenFinishedTurns`.
///
/// Tabs are `ObservableObject`s while the store is `@Observable`, so no single observation covers every input of the
/// bell's list; the badge re-reads it once a second instead, which costs a handful of comparisons.
@MainActor
final class DockBadge {
    static let shared = DockBadge()

    private var timer: Timer?
    private var shownCount = 0

    func start() {
        guard timer == nil else { return }
        refresh()
        let timer = Timer(timeInterval: 1, repeats: true) { _ in
            MainActor.assumeIsolated { DockBadge.shared.refresh() }
        }
        timer.tolerance = 0.5
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    private func refresh() {
        // Each window's list already includes every other window's tabs and this Mac's detached tmux CLIs.
        let count = if SessionNotificationSettingsStore.shared.preferences.showsDockBadge {
            WorkspaceWindowRegistry.shared.stores.first?.notificationBellEntries.count ?? 0
        } else {
            0
        }
        guard count != shownCount else { return }
        shownCount = count
        NSApp.dockTile.badgeLabel = count > 0 ? String(count) : nil
    }
}
