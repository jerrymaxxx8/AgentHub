import Combine
import Foundation
import IOKit.pwr_mgt

/// Holds at most one macOS `PreventUserIdleSystemSleep` assertion while any session is actively `.working`.
/// Allows the display to sleep normally, releases immediately once no session is working, and performs zero
/// syscalls or timers while the effective state is unchanged.
@MainActor
final class IdleSleepAssertionController {
    static let shared = IdleSleepAssertionController(
        isEnabled: false,
        acquireAssertion: { IdleSleepAssertionController.acquireSystemAssertion() },
        releaseAssertion: { IdleSleepAssertionController.releaseSystemAssertion($0) }
    )

    nonisolated static let assertionReason = "AgentHub has an active session turn"

    private let acquireAssertion: () -> IOPMAssertionID?
    private let releaseAssertion: (IOPMAssertionID) -> Void
    private var isEnabled: Bool
    private var hasWorkingSession = false
    private var activeAssertionID: IOPMAssertionID?
    private var preferenceSubscription: AnyCancellable?

    init(
        isEnabled: Bool = true,
        acquireAssertion: @escaping () -> IOPMAssertionID? = { nil },
        releaseAssertion: @escaping (IOPMAssertionID) -> Void = { _ in }
    ) {
        self.isEnabled = isEnabled
        self.acquireAssertion = acquireAssertion
        self.releaseAssertion = releaseAssertion
    }

    var isHoldingAssertion: Bool {
        activeAssertionID != nil
    }

    func start(settings: IdleSleepPreventionSettingsStore = .shared) {
        guard preferenceSubscription == nil else { return }
        preferenceSubscription = settings.$preventsIdleSleepWhileWorking
            .removeDuplicates()
            .sink { [weak self] enabled in
                self?.setEnabled(enabled)
            }
    }

    func setEnabled(_ enabled: Bool) {
        guard enabled != isEnabled else { return }
        isEnabled = enabled
        reconcile()
    }

    func setHasWorkingSession(_ hasWorking: Bool) {
        guard hasWorking != hasWorkingSession else { return }
        hasWorkingSession = hasWorking
        reconcile()
    }

    func release() {
        hasWorkingSession = false
        releaseIfHeld()
    }

    private func reconcile() {
        let shouldHold = isEnabled && hasWorkingSession
        if shouldHold {
            guard activeAssertionID == nil else { return }
            activeAssertionID = acquireAssertion()
        } else {
            releaseIfHeld()
        }
    }

    private func releaseIfHeld() {
        guard let assertionID = activeAssertionID else { return }
        activeAssertionID = nil
        releaseAssertion(assertionID)
    }

    nonisolated private static func acquireSystemAssertion() -> IOPMAssertionID? {
        var assertionID = IOPMAssertionID(0)
        let status = IOPMAssertionCreateWithName(
            kIOPMAssertionTypePreventUserIdleSystemSleep as CFString,
            IOPMAssertionLevel(kIOPMAssertionLevelOn),
            assertionReason as CFString,
            &assertionID
        )
        return status == kIOReturnSuccess ? assertionID : nil
    }

    nonisolated private static func releaseSystemAssertion(_ assertionID: IOPMAssertionID) {
        _ = IOPMAssertionRelease(assertionID)
    }
}
