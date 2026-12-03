import SwiftUI

/// The terminal part of the Appearance tab: the engine new tabs open with, the color scheme, which matches the app
/// theme unless set here, its light or dark version, how strongly its colors show, the font, and a preview. Rows of
/// the tab's grid.
struct TerminalAppearanceSection: View {
    @ObservedObject var appearanceStore: TerminalAppearanceStore
    @ObservedObject var engineStore: TerminalEngineStore
    /// For the preview, which can show the theme's terminal colors.
    let themeStore: AppThemeStore

    var body: some View {
        GridRow {
            SettingsSectionHeading("Terminal") {
                Button("Restore Defaults") { appearanceStore.restoreDefaults() }
                    .buttonStyle(QuietBorderedButtonStyle())
                    .controlSize(.small)
                    .disabled(appearanceStore.preferences == TerminalAppearancePreferences())
                    .help("Restores the terminal colors, font, and size.")
            }
        }
        GridRow {
            Text("Engine")
            HStack(spacing: 4) {
                ThemeSegmentedPicker("Engine", selection: Binding(
                    get: { engineStore.engine },
                    set: { engineStore.setEngine($0) }
                ), segments: TerminalEngine.allCases.map { engine in
                    ThemeSegment(value: engine, title: Text(verbatim: engine.displayName))
                })
                .fixedSize()
                HelpPopoverButton(
                    title: "Terminal engine",
                    explanation: "Applies to tabs opened after you change it."
                )
                .accessibilityIdentifier("settings.help.terminalEngine")
            }
        }
        GridRow {
            Text("Colors")
            TerminalColorSchemePicker(appearanceStore: appearanceStore)
        }
        GridRow {
            Text("Light or dark")
            ThemeSegmentedPicker("Light or dark", selection: Binding(
                get: { appearanceStore.preferences.mode },
                set: { appearanceStore.setMode($0) }
            ), segments: TerminalAppearanceMode.allCases.map { mode in
                ThemeSegment(value: mode, title: Text(mode.localizedDisplayName))
            })
            // The theme only matters here for whether the scheme has both versions, and every app theme does.
            .disabled(!appearanceStore.preferences.colorVariants(appTheme: themeStore.resolvedTheme).hasLightAndDarkVersions)
            .help("Picks the light or dark version of color schemes that have both.")
        }
        GridRow {
            Text("Color intensity")
            TerminalColorIntensitySlider(appearanceStore: appearanceStore)
        }
        GridRow {
            Text("Font")
            TerminalFontPicker(appearanceStore: appearanceStore)
        }
        GridRow {
            Text("Size")
            HStack(spacing: 12) {
                Slider(value: Binding(
                    get: { appearanceStore.preferences.fontSize },
                    set: { appearanceStore.setFontSize($0) }
                ), in: TerminalAppearancePreferences.fontSizeRange, step: 1)
                .accessibilityLabel("Font size")
                Text("\(Int(appearanceStore.preferences.fontSize)) pt")
                    .monospacedDigit()
                    .frame(width: 42, alignment: .trailing)
            }
        }
        GridRow {
            Text("Width")
            HStack(spacing: 8) {
                Slider(value: Binding(
                    get: {
                        appearanceStore.preferences.maximumWidth
                            ?? TerminalAppearancePreferences.fullWidthSliderValue
                    },
                    set: { newValue in
                        let isFull = newValue >= TerminalAppearancePreferences.fullWidthSliderValue
                        appearanceStore.setMaximumWidth(isFull ? nil : newValue)
                    }
                ),
                in: TerminalAppearancePreferences.maximumWidthRange.lowerBound...TerminalAppearancePreferences.fullWidthSliderValue,
                step: TerminalAppearancePreferences.maximumWidthStep)
                .accessibilityLabel("Terminal width")
                Group {
                    if let width = appearanceStore.preferences.maximumWidth {
                        Text("\(Int(width)) pt")
                            .monospacedDigit()
                    } else {
                        Text("Full")
                    }
                }
                .frame(width: 50, alignment: .trailing)
                HelpPopoverButton(
                    title: "Terminal width",
                    explanation: "Limits how wide terminal text grows and centers it with symmetric margins. Narrow windows and split views automatically fill their available space. Drag all the way right for full width."
                )
                .accessibilityIdentifier("settings.help.terminalWidth")
            }
        }
        GridRow(alignment: .top) {
            Text("Preview")
            TerminalAppearancePreview(engine: engineStore.engine, appearanceStore: appearanceStore, themeStore: themeStore)
                // A new terminal, drawn by the newly chosen engine.
                .id(engineStore.engine)
                // A fixed height, so a bigger font shows fewer lines instead of making the tab taller.
                .frame(height: 130)
                .clipShape(RoundedRectangle(.card))
                .overlay(RoundedRectangle(.card).strokeBorder(ThemePalette.hairline))
                .allowsHitTesting(false)
                .accessibilityLabel("Terminal appearance preview")
        }
    }
}
