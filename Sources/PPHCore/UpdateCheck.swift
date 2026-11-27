import Foundation

/// Latest release as reported by the GitHub API
public struct ReleaseInfo: Equatable, Sendable {
    public var version: String
    public var pageURL: URL

    public init(version: String, pageURL: URL) {
        self.version = version
        self.pageURL = pageURL
    }
}

public enum UpdateCheck {
    public static let latestReleaseURL = URL(string: "https://api.github.com/repos/namioto/promptsperhour/releases/latest")!
    public static let caskName = "promptsperhour"

    /// Parses `tag_name` (e.g. "v1.2.0") and `html_url`; nil for drafts, prereleases, or other tags
    public static func parseLatest(_ data: Data) -> ReleaseInfo? {
        guard
            let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
            let tag = obj["tag_name"] as? String,
            let page = (obj["html_url"] as? String).flatMap(URL.init(string:)),
            obj["draft"] as? Bool != true, obj["prerelease"] as? Bool != true,
            let version = normalized(tag)
        else { return nil }
        return ReleaseInfo(version: version, pageURL: page)
    }

    /// "v1.2.3" or "1.2.3" → "1.2.3"; nil unless it is plain MAJOR.MINOR.PATCH
    static func normalized(_ tag: String) -> String? {
        let v = tag.hasPrefix("v") ? String(tag.dropFirst()) : tag
        let parts = v.split(separator: ".", omittingEmptySubsequences: false)
        guard parts.count == 3, parts.allSatisfy({ !$0.isEmpty && $0.allSatisfy(\.isNumber) }) else { return nil }
        return v
    }

    public static func isNewer(_ candidate: String, than current: String) -> Bool {
        let a = candidate.split(separator: ".").map { Int($0) ?? 0 }
        let b = current.split(separator: ".").map { Int($0) ?? 0 }
        for i in 0..<max(a.count, b.count) {
            let x = i < a.count ? a[i] : 0, y = i < b.count ? b[i] : 0
            if x != y { return x > y }
        }
        return false
    }

    /// Homebrew executable when this app was installed with `brew install --cask`
    public static func homebrewExecutable(fileManager: FileManager = .default) -> String? {
        for prefix in ["/opt/homebrew", "/usr/local"] {
            let brew = prefix + "/bin/brew"
            if fileManager.fileExists(atPath: prefix + "/Caskroom/" + caskName),
                fileManager.isExecutableFile(atPath: brew)
            {
                return brew
            }
        }
        return nil
    }
}
