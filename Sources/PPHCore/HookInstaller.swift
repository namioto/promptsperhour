import Foundation

/// Registers and removes the collector hook in Claude Code settings.json
public struct HookInstaller {
    public let settingsURL: URL
    public let executablePath: String

    public init(settingsURL: URL = HookInstaller.defaultSettingsURL, executablePath: String) {
        self.settingsURL = settingsURL
        self.executablePath = executablePath
    }

    public static var defaultSettingsURL: URL {
        let env = ProcessInfo.processInfo.environment
        let dir = env["CLAUDE_CONFIG_DIR"].map { URL(fileURLWithPath: $0) }
            ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".claude")
        return dir.appendingPathComponent("settings.json")
    }

    /// Exits 0 without running anything once the app is gone (e.g. moved to the Trash)
    public var command: String { "[ ! -x '\(executablePath)' ] || '\(executablePath)' hook" }

    /// Whether a hook was added by this app, regardless of install path or command form
    static func isOurs(_ hook: Any) -> Bool {
        guard let cmd = (hook as? [String: Any])?["command"] as? String else { return false }
        return cmd.hasSuffix("/pph' hook")
    }

    /// Whether our hook is registered with exactly the current path and command form
    public func isCurrent() -> Bool {
        guard let hooks = (try? loadSettings())?["hooks"] as? [String: Any] else { return false }
        return EventName.collected.allSatisfy { name in
            (hooks[name] as? [Any] ?? []).contains { group in
                ((group as? [String: Any])?["hooks"] as? [Any] ?? []).contains {
                    ($0 as? [String: Any])?["command"] as? String == command
                }
            }
        }
    }

    public func install() throws {
        var root = try loadSettings()
        var hooks = root["hooks"] as? [String: Any] ?? [:]
        // Remove entries left on events no longer collected
        for (name, value) in hooks {
            let groups = Self.removingOurs(value as? [Any] ?? [])
            hooks[name] = groups.isEmpty ? nil : groups
        }
        for name in EventName.collected {
            var groups = hooks[name] as? [Any] ?? []
            groups.append(["hooks": [["type": "command", "command": command, "async": true]]])
            hooks[name] = groups
        }
        root["hooks"] = hooks
        try save(root)
    }

    public func uninstall() throws {
        var root = try loadSettings()
        guard var hooks = root["hooks"] as? [String: Any] else { return }
        for (name, value) in hooks {
            let groups = Self.removingOurs(value as? [Any] ?? [])
            hooks[name] = groups.isEmpty ? nil : groups
        }
        root["hooks"] = hooks.isEmpty ? nil : hooks
        try save(root)
    }

    public func isInstalled() -> Bool {
        guard let hooks = (try? loadSettings())?["hooks"] as? [String: Any] else { return false }
        return EventName.collected.allSatisfy { name in
            (hooks[name] as? [Any] ?? []).contains { group in
                ((group as? [String: Any])?["hooks"] as? [Any] ?? []).contains(where: Self.isOurs)
            }
        }
    }

    /// Removes our hooks from each group and drops groups left empty
    static func removingOurs(_ groups: [Any]) -> [Any] {
        groups.compactMap { group -> Any? in
            guard var g = group as? [String: Any], let inner = g["hooks"] as? [Any] else { return group }
            let kept = inner.filter { !isOurs($0) }
            if kept.isEmpty { return nil }
            g["hooks"] = kept
            return g
        }
    }

    func loadSettings() throws -> [String: Any] {
        guard let data = try? Data(contentsOf: settingsURL), !data.isEmpty else { return [:] }
        guard let obj = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw CocoaError(.fileReadCorruptFile)
        }
        return obj
    }

    /// Keeps the original as settings.json.pph-backup before overwriting
    func save(_ root: [String: Any]) throws {
        let fm = FileManager.default
        try fm.createDirectory(at: settingsURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        if fm.fileExists(atPath: settingsURL.path) {
            let backup = settingsURL.appendingPathExtension("pph-backup")
            try? fm.removeItem(at: backup)
            try fm.copyItem(at: settingsURL, to: backup)
        }
        let data = try JSONSerialization.data(
            withJSONObject: root, options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes])
        try data.write(to: settingsURL, options: .atomic)
    }
}
