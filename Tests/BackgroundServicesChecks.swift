import AppKit
@testable import Boring_Notch

private struct Failure: Error { var message: String }

@MainActor
private final class RecordingService: BackgroundUpdating {
    private(set) var events: [String] = []
    func startBackgroundUpdates() { events.append("start") }
    func stopBackgroundUpdates() { events.append("stop") }
    func refreshAfterWake() { events.append("wake") }
    func suspendForSleep() { events.append("sleep") }
}

// Relies on the protocol's default sleep behavior, like weather and AI usage.
@MainActor
private final class TimerOnlyService: BackgroundUpdating {
    private(set) var events: [String] = []
    func startBackgroundUpdates() { events.append("start") }
    func stopBackgroundUpdates() { events.append("stop") }
    func refreshAfterWake() { events.append("wake") }
}

@MainActor
private final class BatteryFixture {
    private(set) var requests = 0

    func makeManager() -> DeviceBatteryManager {
        DeviceBatteryManager(fetch: { _ in
            self.requests += 1
            return .init(sources: [.init(source: .airPods, state: .available, devices: [
                .init(id: "fixture", name: "Fixture", kind: .airPods, connectionState: .connected,
                      components: [.init(component: .left, percent: 50, readAt: Date(), provenance: .systemCache)])])])
        }, cancel: { _ in }, now: { Date() }, sleepUntil: { _ in
            try await Task.sleep(for: .seconds(3600))
        })
    }
}

@main
struct BackgroundServicesChecks {
    @MainActor static var checks = 0
    @MainActor static func check(_ condition: Bool, _ message: String) throws {
        guard condition else { throw Failure(message: message) }
        checks += 1
    }

    @MainActor static func wait(_ message: String, until condition: () -> Bool) async throws {
        let deadline = ContinuousClock.now.advanced(by: .seconds(3))
        while !condition() {
            guard ContinuousClock.now < deadline else { throw Failure(message: "timed out: \(message)") }
            try await Task.sleep(for: .milliseconds(2))
        }
        checks += 1
    }

    @MainActor static func main() async throws {
        try lifecycle()
        try await batterySetting()
        try pages()
        print("Passed \(checks) background service checks")
    }

    @MainActor static func pages() throws {
        try check(tabs.map(\.label) == ["Home", "Shelf", "Weather", "AI Usage"], "tab order is unchanged")
        try check(tabs.map(\.icon) == ["house.fill", "tray.fill", "cloud.sun.fill", "chart.bar.xaxis"], "tab icons are unchanged")
        try check(tabs.map(\.view) == [.home, .shelf, .extra(.weather), .extra(.aiUsage)], "each tab opens its own page")
        try check(tabs.map(\.view.isExtra) == [false, false, true, true], "only fork pages count as extra")
    }

    @MainActor static func lifecycle() throws {
        // A private center keeps real sleep/wake events out of the test.
        let center = NotificationCenter()
        let recording = RecordingService(), timerOnly = TimerOnlyService()
        let services = BackgroundServices(services: [recording, timerOnly], workspaceCenter: center)
        try check(recording.events.isEmpty, "creating the coordinator starts nothing")
        center.post(name: NSWorkspace.didWakeNotification, object: nil)
        try check(recording.events.isEmpty, "wake before launch is ignored")

        services.start()
        try check(recording.events == ["start"] && timerOnly.events == ["start"], "start reaches every service once")
        center.post(name: NSWorkspace.willSleepNotification, object: nil)
        try check(recording.events == ["start", "sleep"], "sleep is delivered before the post returns")
        try check(timerOnly.events == ["start"], "sleep is a no-op by default")
        center.post(name: NSWorkspace.didWakeNotification, object: nil)
        try check(recording.events == ["start", "sleep", "wake"] && timerOnly.events == ["start", "wake"],
                  "wake refreshes every service once")

        services.stop()
        try check(recording.events.last == "stop" && timerOnly.events.last == "stop", "stop reaches every service")
        let stopped = recording.events
        center.post(name: NSWorkspace.willSleepNotification, object: nil)
        center.post(name: NSWorkspace.didWakeNotification, object: nil)
        try check(recording.events == stopped, "no events are handled after stopping")
    }

    @MainActor static func batterySetting() async throws {
        // This tool has its own defaults domain, so the app's real setting is never touched.
        let key = "showDeviceBatteries"
        let defaults = UserDefaults.standard
        defer { defaults.removeObject(forKey: key) }

        defaults.set(false, forKey: key)
        let disabled = BatteryFixture()
        let disabledManager = disabled.makeManager()
        let disabledService = DeviceBatteryBackgroundService(manager: disabledManager)
        disabledService.startBackgroundUpdates()
        disabledService.refreshAfterWake()
        try check(!disabledManager.isRunning && disabled.requests == 0, "a disabled setting blocks launch and wake")
        disabledService.stopBackgroundUpdates()

        defaults.set(true, forKey: key)
        let fixture = BatteryFixture()
        let manager = fixture.makeManager()
        let service = DeviceBatteryBackgroundService(manager: manager)
        service.startBackgroundUpdates()
        try check(manager.isRunning, "an enabled setting starts at launch")
        try await wait("first reading") { manager.devices.count == 1 && !manager.isLoading }

        service.suspendForSleep()
        try check(!manager.isRunning, "sleep stops battery work synchronously")
        try check(manager.devices.count == 1, "sleep keeps the last reading")
        service.refreshAfterWake()
        try check(manager.isRunning, "wake resumes battery work")
        try await wait("reading after wake") { fixture.requests == 2 && !manager.isLoading }

        defaults.set(false, forKey: key)
        try await wait("setting off stops and clears") {
            !manager.isRunning && manager.devices.isEmpty
        }
        defaults.set(true, forKey: key)
        try await wait("setting on resumes") { manager.isRunning && manager.devices.count == 1 }

        service.stopBackgroundUpdates()
        try check(!manager.isRunning && manager.devices.count == 1, "quitting stops without clearing")
        defaults.set(false, forKey: key)
        defaults.set(true, forKey: key)
        try await Task.sleep(for: .milliseconds(100))
        try check(!manager.isRunning, "setting changes are ignored after stopping")
    }
}
