/// Eye-comfort low-glare theme: soft slate charcoal with warm parchment gray text in dark mode, and warm paper with
/// muted ink in light mode. Muted ANSI hues keep terminal output calm without harsh white-on-black halation.
extension AppThemeColors {
    static let softSlateLight = AppThemeColors(
        sidebarSurface: 0xE6E2D8,
        tabBarSurface: 0xDFDBD0,
        contentSurface: 0xEFECE4,
        raisedSurface: 0xF7F5EF,
        userMessageSurface: 0xE5E0D5,
        ink: 0x383A40,
        inkForeground: 0xF7F5EF,
        line: 0x383A40,
        terminal: TerminalColorScheme(
            foreground: 0x383A40,
            selectionBackground: 0xD2DCE6,
            selectionForeground: 0x23262C,
            ansiHexColors: [
                0x383A40, 0xA64B4F, 0x3E6E52, 0x876734,
                0x466692, 0x7E5A8F, 0x366E73, 0xB8B4AA,
                0x74767E, 0xB3555A, 0x477A5C, 0x947139,
                0x5072A0, 0x8B669C, 0x3F7B80, 0xEFECE4,
            ]
        )
    )

    static let softSlateDark = AppThemeColors(
        sidebarSurface: 0x202228,
        tabBarSurface: 0x1D1F24,
        contentSurface: 0x26282E,
        raisedSurface: 0x30333B,
        userMessageSurface: 0x2D3038,
        ink: 0xC4C2BA,
        inkForeground: 0x1D1F24,
        line: 0xC4C2BA,
        terminal: TerminalColorScheme(
            foreground: 0xC4C2BA,
            selectionBackground: 0x3E4858,
            selectionForeground: 0xE4E2DA,
            ansiHexColors: [
                0x32353D, 0xC9888B, 0x8FB396, 0xC7B185,
                0x8CA4C9, 0xB396C2, 0x83B2B5, 0xB8B6AE,
                0x7E828E, 0xD4979A, 0x9FC1A5, 0xD3BE95,
                0x9DB4D6, 0xC0A6CE, 0x94C1C4, 0xDBD9D0,
            ]
        )
    )
}
