import AppKit
import Foundation
import Testing
@testable import JustSessions

@MainActor
struct TerminalMaximumWidthTests {
    @Test func validatesAndPersistsMaximumWidthWithBackwardCompatibility() throws {
        let settings = try IsolatedUserDefaults()
        defer { settings.removeSuite() }

        // Old saved JSON without `maximumWidth` decodes cleanly as full width (`nil`).
        let legacyJSON = #"{"colorChoice":"matchAppTheme","mode":"dark","fontFamily":"system","fontSize":16,"colorIntensityPercent":100}"#
        settings.userDefaults.set(Data(legacyJSON.utf8), forKey: TerminalAppearancePreferences.userDefaultsKey)
        #expect(TerminalAppearancePreferences.load(from: settings.userDefaults).maximumWidth == nil)

        let store = TerminalAppearanceStore(userDefaults: settings.userDefaults)
        store.setMaximumWidth(960)
        #expect(store.preferences.maximumWidth == 960)
        #expect(TerminalAppearanceStore(userDefaults: settings.userDefaults).preferences.maximumWidth == 960)

        // Clamps out-of-range values and supports resetting back to full width (`nil`).
        store.setMaximumWidth(200)
        #expect(store.preferences.maximumWidth == TerminalAppearancePreferences.maximumWidthRange.lowerBound)
        store.setMaximumWidth(3000)
        #expect(store.preferences.maximumWidth == TerminalAppearancePreferences.maximumWidthRange.upperBound)
        store.setMaximumWidth(nil)
        #expect(store.preferences.maximumWidth == nil)
    }

    @Test func centersOnWideWindowsKeepsWidthAcrossSidebarToggleAndFillsNarrowSplits() {
        let trailing: CGFloat = 15
        let insets = TerminalInsetView.insets

        // 1. Wide window (sidebar hidden, 1512 pt) with 960 pt cap -> centered at 960 pt.
        let wideFrame = TerminalInsetView.terminalFrame(
            in: NSRect(x: 0, y: 0, width: 1512, height: 800),
            maximumWidth: 960,
            trailingMarginWidth: trailing
        )
        let wideAvailable = 1512 - insets.left - insets.right - trailing
        #expect(wideFrame.width == 960)
        #expect(wideFrame.origin.x == insets.left + floor((wideAvailable - 960) / 2))
        #expect(wideFrame.origin.y == insets.bottom)
        #expect(wideFrame.height == 800 - insets.top - insets.bottom)

        // 2. Sidebar expanded (1220 pt) -> width stays exactly 960 pt (no reflow), only origin.x shifts.
        let sidebarOpenFrame = TerminalInsetView.terminalFrame(
            in: NSRect(x: 0, y: 0, width: 1220, height: 800),
            maximumWidth: 960,
            trailingMarginWidth: trailing
        )
        #expect(sidebarOpenFrame.width == 960)
        #expect(sidebarOpenFrame.origin.x < wideFrame.origin.x)

        // 3. Narrow split pane (640 pt) -> automatically fills available width, never clips or shrinks further.
        let splitFrame = TerminalInsetView.terminalFrame(
            in: NSRect(x: 0, y: 0, width: 640, height: 800),
            maximumWidth: 960,
            trailingMarginWidth: trailing
        )
        #expect(splitFrame.width == 640 - insets.left - insets.right - trailing)
        #expect(splitFrame.origin.x == insets.left)

        // 4. Full width (`nil`) -> fills full available width.
        let fullFrame = TerminalInsetView.terminalFrame(
            in: NSRect(x: 0, y: 0, width: 1512, height: 800),
            maximumWidth: nil,
            trailingMarginWidth: trailing
        )
        #expect(fullFrame.width == wideAvailable)
        #expect(fullFrame.origin.x == insets.left)
    }
}
