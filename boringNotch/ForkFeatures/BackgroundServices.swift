import AppKit

/// Work that runs for the whole app lifetime, independent of any notch window.
@MainActor
protocol BackgroundUpdating: AnyObject {
    func startBackgroundUpdates()
    func stopBackgroundUpdates()
    func refreshAfterWake()
    func suspendForSleep()
}

extension BackgroundUpdating {
    // Most sources only wait on a timer, so sleeping needs no action.
    func suspendForSleep() {}
}

/// Starts, stops and forwards sleep/wake to every background source this fork adds.
/// Register a new source here instead of wiring it into AppDelegate.
@MainActor
final class BackgroundServices: NSObject {
    private let services: [any BackgroundUpdating]
    private let workspaceCenter: NotificationCenter

    init(services: [any BackgroundUpdating] = [
             WeatherManager.shared,
             CodexUsageManager.shared,
             ClaudeUsageManager.shared,
             DeviceBatteryBackgroundService(),
         ], workspaceCenter: NotificationCenter = NSWorkspace.shared.notificationCenter) {
        self.services = services
        self.workspaceCenter = workspaceCenter
        super.init()
    }

    func start() {
        services.forEach { $0.startBackgroundUpdates() }
        // Selector observers run before the post returns, so work stops before the Mac sleeps.
        workspaceCenter.addObserver(self, selector: #selector(systemWillSleep),
                                    name: NSWorkspace.willSleepNotification, object: nil)
        workspaceCenter.addObserver(self, selector: #selector(systemDidWake),
                                    name: NSWorkspace.didWakeNotification, object: nil)
    }

    func stop() {
        workspaceCenter.removeObserver(self)
        services.forEach { $0.stopBackgroundUpdates() }
    }

    @objc private func systemWillSleep(_ notification: Notification) {
        services.forEach { $0.suspendForSleep() }
    }

    @objc private func systemDidWake(_ notification: Notification) {
        services.forEach { $0.refreshAfterWake() }
    }
}

// loadIfNeeded() keeps each manager's own rate limit and never opens a permission prompt.
extension WeatherManager: BackgroundUpdating {
    func refreshAfterWake() { loadIfNeeded() }
}

extension CodexUsageManager: BackgroundUpdating {
    func refreshAfterWake() { loadIfNeeded() }
}

extension ClaudeUsageManager: BackgroundUpdating {
    func refreshAfterWake() { loadIfNeeded() }
}
