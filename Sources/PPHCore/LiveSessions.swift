import Foundation

/// One running Claude Code session
public struct LiveSession: Equatable, Sendable {
    public var sessionId: String
    public var pid: Int32
    public var cwd: String?
    /// Claude Code internal status such as busy or idle
    public var status: String?
    /// User-set title or the name Claude Code derived
    public var name: String?

    public init(sessionId: String, pid: Int32, cwd: String? = nil, status: String? = nil, name: String? = nil) {
        self.sessionId = sessionId
        self.pid = pid
        self.cwd = cwd
        self.status = status
        self.name = name
    }

    public var isBusy: Bool { status == "busy" }
}

/// Reads <config dir>/sessions/<pid>.json that Claude Code keeps per session (undocumented internal format)
public enum LiveSessions {
    public static var defaultDirectory: URL {
        HookInstaller.defaultSettingsURL.deletingLastPathComponent().appendingPathComponent("sessions")
    }

    /// Sessions whose process is alive; empty when the folder or format is missing
    public static func load(directory: URL = defaultDirectory) -> [LiveSession] {
        let files = (try? FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)) ?? []
        return files.filter { $0.pathExtension == "json" }.compactMap { url in
            guard
                let data = try? Data(contentsOf: url),
                let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                let sessionId = obj["sessionId"] as? String,
                let pid = (obj["pid"] as? NSNumber)?.int32Value,
                isAlive(pid)
            else { return nil }
            return LiveSession(
                sessionId: sessionId, pid: pid, cwd: obj["cwd"] as? String, status: obj["status"] as? String,
                name: (obj["name"] as? String).flatMap { $0.isEmpty ? nil : $0 })
        }
    }

    /// Treats EPERM (another user's process) as alive
    static func isAlive(_ pid: Int32) -> Bool {
        pid > 0 && (kill(pid, 0) == 0 || errno == EPERM)
    }
}
