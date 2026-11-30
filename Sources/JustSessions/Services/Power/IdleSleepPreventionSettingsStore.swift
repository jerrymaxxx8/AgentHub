import Combine
import Foundation

/// The saved choice of whether the app prevents macOS idle system sleep while a session turn is actively working.
/// Defaults to on; only writes to `UserDefaults` when toggled in Settings.
@MainActor
final class IdleSleepPreventionSettingsStore: ObservableObject {
    static let shared = IdleSleepPreventionSettingsStore()
    static let userDefaultsKey = "preventsIdleSleepWhileWorking"

    @Published private(set) var preventsIdleSleepWhileWorking: Bool
    private let userDefaults: UserDefaults

    init(userDefaults: UserDefaults = .standard) {
        self.userDefaults = userDefaults
        preventsIdleSleepWhileWorking = userDefaults.object(forKey: Self.userDefaultsKey) as? Bool ?? true
    }

    func setPreventsIdleSleepWhileWorking(_ isOn: Bool) {
        guard isOn != preventsIdleSleepWhileWorking else { return }
        userDefaults.set(isOn, forKey: Self.userDefaultsKey)
        preventsIdleSleepWhileWorking = isOn
    }
}
