import SwiftUI

/// What a session's CLI is doing, as one small glyph: a turning arc while it works, an amber mark while it needs
/// your input and you have not read it, a blue dot once it finished a turn you have not read, nothing while it runs otherwise, a hollow
/// circle once it ended in a tab still open, and a dotted circle on a reopened tab that has not started yet.
struct SessionStatusIndicator: View {
    let status: SessionRunStatus
    /// The tooltip and accessibility label; the status's own summary unless given.
    var description: String?

    /// For a CLI running in tmux with no tab open, which clicking the session reattaches to.
    static func descriptionOfDetachedCLI(_ status: SessionRunStatus, on host: SessionHost) -> String {
        "\(status.summary) · in tmux on \(host.nameInSentence), no tab open; click to reattach"
    }

    var body: some View {
        glyph
            .frame(width: InterfaceScale.points(10), height: InterfaceScale.points(10))
            .help(description ?? status.summary)
            .accessibilityElement()
            .accessibilityLabel(description ?? status.summary)
    }

    @ViewBuilder
    private var glyph: some View {
        switch status {
        case .running(.working):
            WorkingSpinner()
        case .running(.needsInput):
            Image(systemName: "exclamationmark.circle.fill")
                .font(ThemeFont.glyph(.control, weight: .semibold))
                .foregroundStyle(ThemePalette.warning)
        case .finishedUnseen, .needsInputUnseen:
            Image(systemName: "circle.fill")
                .font(ThemeFont.glyph(.statusMark, weight: .semibold))
                .foregroundStyle(ThemePalette.unseenTurn)
        case .running(.idle), .running(nil):
            // Read: no mark, so a mark always means something you have not read.
            Color.clear
        case .ended:
            Image(systemName: "circle")
                .font(ThemeFont.glyph(.statusDot, weight: .semibold))
                .foregroundStyle(ThemePalette.secondaryText)
        case .waitingToBeShown:
            Image(systemName: "circle.dotted")
                .font(ThemeFont.glyph(.statusMark, weight: .semibold))
                .foregroundStyle(ThemePalette.secondaryText)
        }
    }
}
