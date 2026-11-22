import SwiftUI

/// Opens a page of Settings on the workspace window this view is in.
struct ShowAppWideSheetAction {
    let show: @MainActor (AppWideSheet) -> Void

    @MainActor func callAsFunction(_ sheet: AppWideSheet) {
        show(sheet)
    }
}

extension EnvironmentValues {
    var showAppWideSheet: ShowAppWideSheetAction {
        get { self[__Key_showAppWideSheet.self] }
        set { self[__Key_showAppWideSheet.self] = newValue }
    }
    fileprivate struct __Key_showAppWideSheet: EnvironmentKey {
        static var defaultValue: ShowAppWideSheetAction { ShowAppWideSheetAction { _ in } }
    }
}
