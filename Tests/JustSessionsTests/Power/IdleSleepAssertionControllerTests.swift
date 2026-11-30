import Foundation
import IOKit.pwr_mgt
import Testing
@testable import JustSessions

@MainActor
struct IdleSleepAssertionControllerTests {
    @Test func acquiresOnceOnWorkingEdgeAndReleasesWhenIdle() {
        var nextID: IOPMAssertionID = 100
        var acquiredIDs: [IOPMAssertionID] = []
        var releasedIDs: [IOPMAssertionID] = []
        let controller = IdleSleepAssertionController(
            isEnabled: true,
            acquireAssertion: {
                nextID += 1
                acquiredIDs.append(nextID)
                return nextID
            },
            releaseAssertion: { releasedIDs.append($0) }
        )

        controller.setHasWorkingSession(false)
        #expect(!controller.isHoldingAssertion)
        #expect(acquiredIDs.isEmpty)

        controller.setHasWorkingSession(true)
        controller.setHasWorkingSession(true)
        #expect(controller.isHoldingAssertion)
        #expect(acquiredIDs == [101])
        #expect(releasedIDs.isEmpty)

        controller.setHasWorkingSession(false)
        controller.setHasWorkingSession(false)
        #expect(!controller.isHoldingAssertion)
        #expect(releasedIDs == [101])

        controller.setHasWorkingSession(true)
        controller.release()
        controller.release()
        #expect(!controller.isHoldingAssertion)
        #expect(acquiredIDs == [101, 102])
        #expect(releasedIDs == [101, 102])
    }

    @Test func honorsSettingsStorePreferenceAndPersistsChoice() throws {
        let settings = try IsolatedUserDefaults()
        defer { settings.removeSuite() }

        let store = IdleSleepPreventionSettingsStore(userDefaults: settings.userDefaults)
        #expect(store.preventsIdleSleepWhileWorking)

        var nextID: IOPMAssertionID = 200
        var acquiredCount = 0
        var releasedCount = 0
        let controller = IdleSleepAssertionController(
            isEnabled: false,
            acquireAssertion: {
                nextID += 1
                acquiredCount += 1
                return nextID
            },
            releaseAssertion: { _ in releasedCount += 1 }
        )

        // Working reported before `start` still takes effect once the preference loads.
        controller.setHasWorkingSession(true)
        #expect(!controller.isHoldingAssertion)

        controller.start(settings: store)
        #expect(controller.isHoldingAssertion)
        #expect(acquiredCount == 1)
        #expect(releasedCount == 0)

        store.setPreventsIdleSleepWhileWorking(false)
        #expect(!controller.isHoldingAssertion)
        #expect(releasedCount == 1)
        #expect(!IdleSleepPreventionSettingsStore(userDefaults: settings.userDefaults).preventsIdleSleepWhileWorking)

        store.setPreventsIdleSleepWhileWorking(true)
        #expect(controller.isHoldingAssertion)
        #expect(acquiredCount == 2)
    }

    @Test func handlesFailedAssertionAcquisitionCleanly() {
        var shouldFail = true
        var releasedCount = 0
        let controller = IdleSleepAssertionController(
            isEnabled: true,
            acquireAssertion: { shouldFail ? nil : 42 },
            releaseAssertion: { _ in releasedCount += 1 }
        )

        controller.setHasWorkingSession(true)
        #expect(!controller.isHoldingAssertion)

        controller.setHasWorkingSession(false)
        #expect(releasedCount == 0)

        shouldFail = false
        controller.setHasWorkingSession(true)
        #expect(controller.isHoldingAssertion)

        controller.release()
        #expect(!controller.isHoldingAssertion)
        #expect(releasedCount == 1)
    }
}
