import Foundation
import Observation
import PPHCore
import ServiceManagement

@MainActor
@Observable
final class DashboardModel {
    private(set) var snapshot = MetricsSnapshot()
    private(set) var hookInstalled = false
    /// Raw error detail; the view localizes the message
    private(set) var hookError: String?
    private(set) var periodStats = Metrics.periodStats(events: [], period: .day)
    private(set) var launchAtLogin = false
    private(set) var loginItemError: String?
    private(set) var loginItemNeedsApproval = false

    /// UI language: system setting or the one picked in the app
    var language: AppLanguage = AppLanguage.stored {
        didSet { language.store() }
    }

    var period: StatsPeriod = .day {
        didSet { periodStats = Metrics.periodStats(events: events, period: period, samples: samples) }
    }

    /// Trend, period stats, and install state refresh only while the dashboard is open
    var dashboardVisible = false {
        didSet {
            guard dashboardVisible, !oldValue else { return }
            refreshStatus()
            refresh()
        }
    }

    private let store = EventStore()
    private let sampleStore = SampleStore()
    private var samples: [ActivitySample] = []
    /// Sampling interval for the active session count
    private let sampleInterval: TimeInterval = 60
    private var events: [HookEvent] = []
    private var loadedModified: Date?
    private var timer: Timer?

    /// Path of the pph CLI bundled with the app
    private var cliPath: String? {
        let url = Bundle.main.bundleURL.appendingPathComponent("Contents/Helpers/pph")
        return FileManager.default.isExecutableFile(atPath: url.path) ? url.path : nil
    }

    var canInstallHooks: Bool { cliPath != nil }

    /// Only a copy in an Applications folder manages hooks and the login item on its own,
    /// so running a build or a downloaded copy elsewhere does not take them over
    private var isInstalledCopy: Bool {
        let path = Bundle.main.bundleURL.resolvingSymlinksInPath().path
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        return path.hasPrefix("/Applications/") || path.hasPrefix(home + "/Applications/")
    }

    /// Set when the user removes the hooks in Settings, so launches stop re-adding them
    private static let hooksRemovedKey = "hooksRemovedByUser"

    init() {
        enableLaunchAtLoginOnFirstRun()
        ensureHooks()
        // Keep enough history for this month's peak Intensity
        samples = sampleStore.prune(before: Date().addingTimeInterval(-40 * 86_400))
        refreshStatus()
        refresh()
        timer = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.refresh() }
        }
    }

    func refresh() {
        // Reload only when the file changed; recompute against the current time every tick
        let modified = (try? FileManager.default.attributesOfItem(atPath: store.url.path))?[.modificationDate] as? Date
        if modified != loadedModified {
            events = store.load()
            loadedModified = modified
        }
        let now = Date()
        // Assign only on change: Observation redraws even when the same value is set
        let next = Metrics.snapshot(
            events: events, live: LiveSessions.load(), samples: samples, now: now, includeTrend: dashboardVisible)
        if next != snapshot { snapshot = next }
        if samples.last.map({ now.timeIntervalSince($0.ts) >= sampleInterval }) ?? true {
            let sample = ActivitySample(ts: now, active: snapshot.activeSessions, score: snapshot.score)
            samples.append(sample)
            sampleStore.append(sample)
        }
        if dashboardVisible {
            let stats = Metrics.periodStats(events: events, period: period, samples: samples, now: now)
            if stats != periodStats { periodStats = stats }
        }
    }

    /// Parses settings.json and queries the login item only at launch, on open, and after changes
    func refreshStatus() {
        updateLoginItemStatus()
        let installed = cliPath.map { HookInstaller(executablePath: $0).isInstalled() } ?? false
        if installed != hookInstalled { hookInstalled = installed }
    }

    /// Registers the hook on first launch and repairs its path after an update or move
    private func ensureHooks() {
        guard let cliPath, isInstalledCopy, !UserDefaults.standard.bool(forKey: Self.hooksRemovedKey) else { return }
        let installer = HookInstaller(executablePath: cliPath)
        guard !installer.isCurrent() else { return }
        do {
            try installer.install()
        } catch {
            hookError = error.localizedDescription
        }
    }

    func installHooks() {
        guard let cliPath else { return }
        do {
            try HookInstaller(executablePath: cliPath).install()
            UserDefaults.standard.set(false, forKey: Self.hooksRemovedKey)
            hookError = nil
        } catch {
            hookError = error.localizedDescription
        }
        refreshStatus()
    }

    func removeHooks() {
        guard let cliPath else { return }
        do {
            try HookInstaller(executablePath: cliPath).uninstall()
            UserDefaults.standard.set(true, forKey: Self.hooksRemovedKey)
            hookError = nil
        } catch {
            hookError = error.localizedDescription
        }
        refreshStatus()
    }

    /// Registers once on the first launch per app path, then respects the user's choice
    private func enableLaunchAtLoginOnFirstRun() {
        let key = "loginItemConfigured:\(Bundle.main.bundlePath)"
        guard cliPath != nil, isInstalledCopy, !UserDefaults.standard.bool(forKey: key) else { return }
        UserDefaults.standard.set(true, forKey: key)
        setLaunchAtLogin(true)
    }

    func setLaunchAtLogin(_ on: Bool) {
        do {
            if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
        } catch {
            loginItemError = error.localizedDescription
        }
        updateLoginItemStatus()
    }

    private func updateLoginItemStatus() {
        let status = SMAppService.mainApp.status
        if launchAtLogin != (status == .enabled) { launchAtLogin = status == .enabled }
        let needsApproval = status == .requiresApproval
        if loginItemNeedsApproval != needsApproval { loginItemNeedsApproval = needsApproval }
        if status == .enabled, loginItemError != nil { loginItemError = nil }
    }
}
