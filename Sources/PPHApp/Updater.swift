import AppKit
import Foundation
import Observation
import PPHCore

/// Checks GitHub for a newer release and updates through Homebrew when the app was installed with it
@MainActor
@Observable
final class Updater {
    enum State: Equatable {
        case idle
        case checking
        case upToDate
        case available(ReleaseInfo)
        case updating
        case failed
    }

    private(set) var state: State = .idle
    private(set) var lastChecked: Date?

    var autoCheck: Bool = UserDefaults.standard.object(forKey: Updater.autoCheckKey) as? Bool ?? true {
        didSet {
            UserDefaults.standard.set(autoCheck, forKey: Self.autoCheckKey)
            if autoCheck { checkIfDue() }
        }
    }

    private static let autoCheckKey = "autoCheckUpdates"
    private static let lastCheckedKey = "lastUpdateCheck"
    private static let checkInterval: TimeInterval = 24 * 60 * 60
    private var timer: Timer?

    let currentVersion = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0.0.0"
    var isHomebrew: Bool { UpdateCheck.homebrewExecutable() != nil }

    var available: ReleaseInfo? {
        if case .available(let release) = state { return release }
        return nil
    }

    init() {
        lastChecked = UserDefaults.standard.object(forKey: Self.lastCheckedKey) as? Date
        checkIfDue()
        // Hourly tick; a check runs only once a day
        timer = Timer.scheduledTimer(withTimeInterval: 60 * 60, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.checkIfDue() }
        }
    }

    func checkIfDue() {
        guard autoCheck, lastChecked.map({ Date().timeIntervalSince($0) >= Self.checkInterval }) ?? true else { return }
        Task { await check() }
    }

    func check() async {
        guard state != .checking, state != .updating else { return }
        state = .checking
        var request = URLRequest(url: UpdateCheck.latestReleaseURL)
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        request.timeoutInterval = 15
        guard
            let (data, response) = try? await URLSession.shared.data(for: request),
            (response as? HTTPURLResponse)?.statusCode == 200,
            let release = UpdateCheck.parseLatest(data)
        else {
            state = .failed
            return
        }
        lastChecked = Date()
        UserDefaults.standard.set(lastChecked, forKey: Self.lastCheckedKey)
        state = UpdateCheck.isNewer(release.version, than: currentVersion) ? .available(release) : .upToDate
    }

    /// Homebrew installs: runs `brew upgrade` detached, since the cask quits this app while upgrading,
    /// then reopens the new version. Other installs: opens the release page.
    func install() {
        guard let release = available else { return }
        guard let brew = UpdateCheck.homebrewExecutable() else {
            NSWorkspace.shared.open(release.pageURL)
            return
        }
        let app = Bundle.main.bundlePath
        let log = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Logs/PromptsPerHour-update.log").path
        let script = "('\(brew)' upgrade --cask \(UpdateCheck.caskName); open '\(app)') > '\(log)' 2>&1 &"
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/sh")
        process.arguments = ["-c", script]
        do {
            try process.run()
            state = .updating
        } catch {
            state = .failed
        }
    }
}
