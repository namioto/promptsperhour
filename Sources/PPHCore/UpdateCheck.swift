import Foundation

/// Latest published release
public struct ReleaseInfo: Equatable, Sendable {
    public var version: String
    public var pageURL: URL

    public init(version: String, pageURL: URL) {
        self.version = version
        self.pageURL = pageURL
    }
}

public enum UpdateCheck {
    /// Web URL that redirects to the newest non-prerelease release; unlike the REST API,
    /// it has no per-IP rate limit, which shared office networks exhaust quickly
    public static let latestReleaseURL = URL(string: "https://github.com/namioto/promptsperhour/releases/latest")!
    public static let caskName = "promptsperhour"

    /// Reads the version from the redirect target ".../releases/tag/v1.2.0"; nil without a release
    public static func parseReleasePage(_ url: URL) -> ReleaseInfo? {
        let parts = url.pathComponents
        guard parts.count >= 2, parts[parts.count - 2] == "tag", let version = normalized(parts[parts.count - 1])
        else { return nil }
        return ReleaseInfo(version: version, pageURL: url)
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
