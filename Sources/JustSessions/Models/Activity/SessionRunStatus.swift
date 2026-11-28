import Foundation

/// What a session row or terminal tab shows about the CLI behind it. A session that nothing runs shows how long
/// ago it was active instead.
enum SessionRunStatus: Equatable {
    /// A CLI runs the session. `activity` is nil when the CLI does not tell what it is doing.
    case running(CLIActivity?)
    /// A CLI done with a turn that finished while its terminal was off screen, until you look; see
    /// `UnseenFinishedTurns`.
    case finishedUnseen
    /// An input request the user hasn't seen. Reading it reveals the ordinary waiting indicator.
    case needsInputUnseen(reason: String?)
    /// The tab is still open after its CLI ended.
    case ended
    /// A tab reopened at launch that starts its CLI once you select it.
    case waitingToBeShown

    /// What the indicator means, for its tooltip and accessibility label.
    var summary: String {
        switch self {
        case .running(.working): "Working"
        case .running(.needsInput(let reason)), .needsInputUnseen(let reason):
            reason.map { "Needs your input (\($0))" } ?? "Needs your input"
        case .running(.idle): "Idle, waiting for your next prompt"
        case .running(nil): "Running"
        case .finishedUnseen: "Finished its turn, not seen yet"
        case .ended: "Ended"
        case .waitingToBeShown: "Reopened from last time; starts when you select its tab"
        }
    }

    /// Unread is independent of whether the CLI is still waiting for an answer.
    func markingUnseenFinishedTurn(_ isUnread: Bool) -> Self {
        switch self {
        case .running(.idle), .running(nil): return isUnread ? .finishedUnseen : self
        case .running(.needsInput(let reason)): return isUnread ? .needsInputUnseen(reason: reason) : self
        default: return self
        }
    }
}
