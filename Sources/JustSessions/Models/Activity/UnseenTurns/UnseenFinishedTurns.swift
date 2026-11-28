import Foundation

/// Unread turn completions and input requests, for the lifetime of the running CLI.
struct UnseenFinishedTurns: Equatable {
    /// Every key each unseen CLI goes by, so a tab stays unseen once it learns its session, and after it closes with
    /// its CLI left running in tmux; see `SessionAttentionSource.activityKeys`.
    private var unseenKeys: Set<String> = []

    var isEmpty: Bool { unseenKeys.isEmpty }

    func contains(_ source: SessionAttentionSource) -> Bool {
        source.activityKeys.contains(where: unseenKeys.contains)
    }

    /// An unread mark lasts until the terminal is seen, the CLI starts working again, or the CLI ends.
    /// A momentary unknown activity keeps the mark. Merely finding an idle or waiting CLI does not create one.
    mutating func update(
        after observations: [SessionActivityObservation],
        events: [SessionAttentionEvent],
        isInView: (SessionAttentionSource) -> Bool
    ) {
        guard !unseenKeys.isEmpty || !events.isEmpty else { return }
        let justWantsYou = Set(events.map(\.source))
        var nextKeys: Set<String> = []
        for observation in observations {
            let source = observation.source
            guard observation.activity != .working else { continue }
            if justWantsYou.contains(source) {
                guard !isInView(source) else { continue }
            } else if !contains(source) { continue }
            nextKeys.formUnion(source.activityKeys)
        }
        unseenKeys = nextKeys
    }

    /// You looked at the CLI's terminal.
    mutating func markSeen(_ source: SessionAttentionSource) {
        unseenKeys.subtract(source.activityKeys)
    }

    mutating func markUnseen(_ source: SessionAttentionSource) {
        unseenKeys.formUnion(source.activityKeys)
    }
}
