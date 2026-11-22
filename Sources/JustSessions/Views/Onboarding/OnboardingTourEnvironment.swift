import SwiftUI

extension EnvironmentValues {
    /// The onboarding tour of the workspace window a view is in; nil outside one.
    var onboardingTour: OnboardingTour? {
        get { self[__Key_onboardingTour.self] }
        set { self[__Key_onboardingTour.self] = newValue }
    }
    fileprivate struct __Key_onboardingTour: EnvironmentKey {
        static var defaultValue: OnboardingTour? { nil }
    }
    /// Starts that window's tour from its first stop, as Help does.
    var startOnboardingTour: StartOnboardingTourAction {
        get { self[__Key_startOnboardingTour.self] }
        set { self[__Key_startOnboardingTour.self] = newValue }
    }
    fileprivate struct __Key_startOnboardingTour: EnvironmentKey {
        static var defaultValue: StartOnboardingTourAction { StartOnboardingTourAction {} }
    }
}

/// Starts the onboarding tour of the workspace window this view is in.
struct StartOnboardingTourAction {
    let start: @MainActor () -> Void

    @MainActor func callAsFunction() {
        start()
    }
}
