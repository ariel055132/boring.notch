import Combine
import Defaults

/// Applies the AirPods battery setting to the manager, which itself stays unaware of Defaults.
@MainActor
final class DeviceBatteryBackgroundService: BackgroundUpdating {
    private let manager: DeviceBatteryManager
    private var settingObserver: AnyCancellable?

    init(manager: DeviceBatteryManager = .shared) {
        self.manager = manager
    }

    func startBackgroundUpdates() {
        startIfEnabled()
        settingObserver = Defaults.publisher(.showDeviceBatteries)
            .dropFirst()
            .sink { [weak self] _ in
                Task { @MainActor [weak self] in self?.applySetting() }
            }
    }

    func stopBackgroundUpdates() {
        manager.stopBackgroundUpdates()
        settingObserver = nil
    }

    func refreshAfterWake() { startIfEnabled() }

    func suspendForSleep() { manager.stopBackgroundUpdates() }

    private func startIfEnabled() {
        if Defaults[.showDeviceBatteries] { manager.startBackgroundUpdates() }
    }

    private func applySetting() {
        if Defaults[.showDeviceBatteries] { manager.startBackgroundUpdates() }
        else { manager.stopBackgroundUpdates(clear: true) }
    }
}
