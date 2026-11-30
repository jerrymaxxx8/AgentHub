import AppKit
import SwiftUI

/// The app mark shown in the sidebar header and empty preview state.
/// Loaded once from `AppMark.png` in the app bundle so redraws do no disk I/O or vector tessellation.
struct JustSessionsMark: View {
    @MainActor
    private static let markImage: NSImage = {
        if let url = Bundle.main.url(forResource: "AppMark", withExtension: "png"),
           let image = NSImage(contentsOf: url) {
            return image
        }
        return NSApplication.shared.applicationIconImage
    }()

    var body: some View {
        Image(nsImage: Self.markImage)
            .resizable()
            .interpolation(.high)
            .aspectRatio(1, contentMode: .fit)
            .accessibilityHidden(true)
    }
}
