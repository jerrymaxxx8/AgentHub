import AppKit
import Combine

/// Sessions that called for attention since the app last became active. The sidebar maintains its own unread marks.
@MainActor
final class DockBadge {
    static let shared = DockBadge(
        isApplicationActive: { NSApp?.isActive ?? false },
        setLabel: { NSApp?.dockTile.badgeLabel = $0 }
    )

    private let isApplicationActive: () -> Bool
    private let setLabel: (String?) -> Void
    private var enabled = true
    private var preferenceSubscription: AnyCancellable?
    private var conversations: Set<String> = []
    private var unlinkedTabs: Set<UUID> = []
    private var shownCount = 0

    init(isApplicationActive: @escaping () -> Bool = { true }, setLabel: @escaping (String?) -> Void = { _ in }) {
        self.isApplicationActive = isApplicationActive
        self.setLabel = setLabel
    }

    func start(settings: SessionNotificationSettingsStore = .shared) {
        guard preferenceSubscription == nil else { return }
        setLabel(nil)
        preferenceSubscription = settings.$preferences.map(\.showsDockBadge).removeDuplicates().sink { [weak self] enabled in
            self?.setEnabled(enabled)
        }
    }

    func setEnabled(_ enabled: Bool) {
        self.enabled = enabled
        if !enabled { clear() }
    }

    func clear() {
        guard shownCount > 0 else { return }
        conversations.removeAll()
        unlinkedTabs.removeAll()
        publishCount()
    }

    /// A new CLI may report a turn before the tab learns its saved conversation ID.
    func link(tabID: UUID, to conversationID: String) {
        guard unlinkedTabs.remove(tabID) != nil else { return }
        conversations.insert(conversationID)
        publishCount()
    }

    func record(events: [SessionAttentionEvent]) {
        guard !events.isEmpty, enabled, !isApplicationActive() else { return }
        for event in events {
            if let conversationID = event.source.conversationID {
                if let tabID = event.source.tabID { unlinkedTabs.remove(tabID) }
                conversations.insert(conversationID)
            } else if let tabID = event.source.tabID {
                unlinkedTabs.insert(tabID)
            }
        }
        publishCount()
    }

    func ended(_ source: SessionAttentionSource) {
        guard shownCount > 0 else { return }
        if let id = source.conversationID { conversations.remove(id) }
        if let id = source.tabID { unlinkedTabs.remove(id) }
        publishCount()
    }

    private func publishCount() {
        let count = conversations.count + unlinkedTabs.count
        guard count != shownCount else { return }
        shownCount = count
        setLabel(count > 0 ? String(count) : nil)
    }
}
