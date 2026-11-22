import SwiftUI

extension EnvironmentValues {
    var transcriptReadingFontSize: CGFloat {
        get { self[__Key_transcriptReadingFontSize.self] }
        set { self[__Key_transcriptReadingFontSize.self] = newValue }
    }
    fileprivate struct __Key_transcriptReadingFontSize: EnvironmentKey {
        static var defaultValue: CGFloat { 15 }
    }
}
