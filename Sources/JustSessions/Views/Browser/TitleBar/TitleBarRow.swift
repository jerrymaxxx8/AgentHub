import SwiftUI

/// The strip along the window's top edge that holds the close, minimize, and zoom buttons, then the sidebar toggle and
/// Back and Forward. The tab bar shares it: while the sidebar is hidden, its tabs start past those controls.
struct TitleBarRow: Equatable {
    /// The title bar's height, or in full screen the height of the strip left for the controls.
    var height: CGFloat
    /// The trailing edge of the sidebar toggle, Back, and Forward, measured from the window's leading edge.
    var controlsTrailingEdge: CGFloat
}

extension EnvironmentValues {
    var titleBarRow: TitleBarRow {
        get { self[__Key_titleBarRow.self] }
        set { self[__Key_titleBarRow.self] = newValue }
    }
    fileprivate struct __Key_titleBarRow: EnvironmentKey {
        static var defaultValue: TitleBarRow { TitleBarRow(height: 28, controlsTrailingEdge: 162) }
    }
}
