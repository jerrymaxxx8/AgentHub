import AppKit
import Carbon.HIToolbox
import Testing
@testable import JustSessions

struct SidebarSubagentShortcutTests {
    private static func keyEvent(
        type: NSEvent.EventType = .keyDown,
        keyCode: Int,
        characters: String,
        modifierFlags: NSEvent.ModifierFlags
    ) throws -> NSEvent {
        try #require(
            NSEvent.keyEvent(
                with: type,
                location: .zero,
                modifierFlags: modifierFlags,
                timestamp: 0,
                windowNumber: 0,
                context: nil,
                characters: characters,
                charactersIgnoringModifiers: characters,
                isARepeat: false,
                keyCode: UInt16(keyCode)
            )
        )
    }

    @Test func matchesPureCommandUpAndCommandDownIncludingArrowFunctionFlags() throws {
        let upArrow = String(UnicodeScalar(UInt32(NSUpArrowFunctionKey))!)
        let downArrow = String(UnicodeScalar(UInt32(NSDownArrowFunctionKey))!)

        let commandUp = try Self.keyEvent(keyCode: kVK_UpArrow, characters: upArrow, modifierFlags: [.command, .numericPad, .function])
        let commandDown = try Self.keyEvent(keyCode: kVK_DownArrow, characters: downArrow, modifierFlags: [.command, .numericPad, .function])

        #expect(SidebarSubagentShortcut(commandUp) == .show)
        #expect(SidebarSubagentShortcut(commandUp)?.showsSubagents == true)
        #expect(SidebarSubagentShortcut.matches(commandUp))

        #expect(SidebarSubagentShortcut(commandDown) == .hide)
        #expect(SidebarSubagentShortcut(commandDown)?.showsSubagents == false)
        #expect(SidebarSubagentShortcut.matches(commandDown))
    }

    @Test func ignoresOtherModifiersOtherKeysAndKeyUpEvents() throws {
        let upArrow = String(UnicodeScalar(UInt32(NSUpArrowFunctionKey))!)
        let leftArrow = String(UnicodeScalar(UInt32(NSLeftArrowFunctionKey))!)

        let samples: [NSEvent] = [
            try Self.keyEvent(keyCode: kVK_UpArrow, characters: upArrow, modifierFlags: [.numericPad, .function]),
            try Self.keyEvent(keyCode: kVK_UpArrow, characters: upArrow, modifierFlags: [.command, .shift, .numericPad, .function]),
            try Self.keyEvent(keyCode: kVK_UpArrow, characters: upArrow, modifierFlags: [.command, .option, .numericPad, .function]),
            try Self.keyEvent(keyCode: kVK_UpArrow, characters: upArrow, modifierFlags: [.command, .control, .numericPad, .function]),
            try Self.keyEvent(keyCode: kVK_LeftArrow, characters: leftArrow, modifierFlags: [.command, .numericPad, .function]),
            try Self.keyEvent(type: .keyUp, keyCode: kVK_UpArrow, characters: upArrow, modifierFlags: [.command, .numericPad, .function]),
        ]

        for event in samples {
            #expect(SidebarSubagentShortcut(event) == nil)
            #expect(!SidebarSubagentShortcut.matches(event))
        }
    }
}
