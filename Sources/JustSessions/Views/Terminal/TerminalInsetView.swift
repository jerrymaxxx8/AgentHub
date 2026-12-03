import AppKit
import Combine

/// Holds a tab's terminal in from the window's edges, in the terminal's own background color, so text never touches
/// the window's edge or the sidebar. The leading inset lines the first column up with the tab bar's labels. SwiftTerm
/// draws from its view's edge and already keeps the scroller's width free on the trailing side; for a terminal that
/// doesn't, the margin keeps that width free; see `TabTerminalView.trailingMarginWidth`.
final class TerminalInsetView: NSView {
    static let insets = NSEdgeInsets(top: 10, left: 20, bottom: 10, right: 6)

    let terminalView: any TabTerminalView
    /// The terminal is on screen in its window: full width or as either half of a split. While it is, and the window
    /// isn't minimized, the terminal draws its output as it comes; otherwise its output is batched, as a hidden tab's
    /// is, and drawing waits. A minimized window's terminals cost as much as ones in sight without this; see
    /// `docs/development/performance.md`.
    var isShown = true {
        didSet { applyWorkspaceActivity() }
    }
    /// Set while the terminal is owed the keyboard but isn't in a window yet; see `takeKeyboard()`.
    var takesKeyboardInWindow = false
    /// Cancelled when the view goes away, so no `deinit` is needed.
    private var windowObservations: Set<AnyCancellable> = []
    private var maximumWidthSubscription: AnyCancellable?
    private var maximumWidth: CGFloat?

    init(terminalView: any TabTerminalView, appearanceStore: TerminalAppearanceStore = .shared) {
        self.terminalView = terminalView
        self.maximumWidth = appearanceStore.terminalPreferences.maximumWidth.map { CGFloat($0) }
        super.init(frame: terminalView.frame)
        wantsLayer = true
        addSubview(terminalView)
        terminalView.frame = terminalFrame
        terminalView.onBackgroundColorChange = { [weak self] in self?.needsDisplay = true }
        maximumWidthSubscription = appearanceStore.$terminalPreferences
            .map(\.maximumWidth)
            .removeDuplicates()
            .dropFirst()
            .sink { [weak self] width in
                guard let self else { return }
                maximumWidth = width.map { CGFloat($0) }
                updateTerminalFrame()
            }
    }

    /// A tab moved to another window follows that window's minimizing instead.
    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        windowObservations.removeAll()
        if let window {
            for name in [NSWindow.didMiniaturizeNotification, NSWindow.didDeminiaturizeNotification] {
                NotificationCenter.default.publisher(for: name, object: window)
                    .sink { [weak self] _ in MainActor.assumeIsolated { self?.applyWorkspaceActivity() } }
                    .store(in: &windowObservations)
            }
        }
        applyWorkspaceActivity()
        if takesKeyboardInWindow, window != nil, terminalView.superview === self { takeKeyboard() }
    }

    /// Puts the keyboard in the terminal, or, while the terminal isn't in a window yet, as soon as this view brings it
    /// into one. SwiftUI can add a new tab's view to its window after the turn of the main queue that selected the tab
    /// gives it the keyboard on, when the app is busy.
    func takeKeyboard() {
        if let window = terminalView.window {
            takesKeyboardInWindow = false
            window.makeFirstResponder(terminalView)
        } else {
            takesKeyboardInWindow = terminalView.superview === self
        }
    }

    private func applyWorkspaceActivity() {
        terminalView.setWorkspaceActive(isShown && window?.isMiniaturized != true)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("TerminalInsetView is created in code") }

    private var terminalFrame: NSRect {
        Self.terminalFrame(
            in: bounds,
            maximumWidth: maximumWidth,
            trailingMarginWidth: terminalView.trailingMarginWidth
        )
    }

    static func terminalFrame(
        in bounds: NSRect,
        maximumWidth: CGFloat?,
        trailingMarginWidth: CGFloat
    ) -> NSRect {
        let insets = Self.insets
        let availableWidth = max(0, bounds.width - insets.left - insets.right - trailingMarginWidth)
        let targetWidth: CGFloat
        if let maximumWidth, maximumWidth > 0, availableWidth > maximumWidth {
            targetWidth = floor(maximumWidth)
        } else {
            targetWidth = availableWidth
        }
        let extraHorizontalSpace = max(0, availableWidth - targetWidth)
        return NSRect(
            x: insets.left + floor(extraHorizontalSpace / 2),
            y: insets.bottom,
            width: targetWidth,
            height: max(0, bounds.height - insets.top - insets.bottom)
        )
    }

    private func updateTerminalFrame() {
        guard terminalView.superview === self else { return }
        let frame = terminalFrame
        guard terminalView.frame != frame else { return }
        terminalView.frame = frame
    }

    override var wantsUpdateLayer: Bool { true }

    override func updateLayer() {
        layer?.backgroundColor = terminalView.marginColor.cgColor
    }

    /// A tab moved to another window takes its terminal into that window's inset view.
    override func resizeSubviews(withOldSize oldSize: NSSize) {
        updateTerminalFrame()
    }

    /// A click in the margin puts the keyboard in the terminal, as a click on its text does.
    override func mouseDown(with event: NSEvent) {
        terminalView.onFocus?()
        window?.makeFirstResponder(terminalView)
    }

    /// Forward scrolling over the breathing margins so the terminal scrolls smoothly anywhere in the pane.
    override func scrollWheel(with event: NSEvent) {
        terminalView.scrollWheel(with: event)
    }

    /// So does a right-click there, which shows the terminal's menu.
    override func menu(for event: NSEvent) -> NSMenu? {
        terminalView.menu(for: event)
    }
}
