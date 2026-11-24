import Foundation

/// JSON Lines event log
public struct EventStore: Sendable {
    public let url: URL

    public init(url: URL = EventStore.defaultURL) {
        self.url = url
    }

    /// PPH_EVENTS_FILE if set, otherwise a file under Application Support
    public static var defaultURL: URL {
        if let path = ProcessInfo.processInfo.environment["PPH_EVENTS_FILE"], !path.isEmpty {
            return URL(fileURLWithPath: path)
        }
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return base.appendingPathComponent("PPH/events.jsonl")
    }

    static let encoder: JSONEncoder = {
        let e = JSONEncoder()
        e.dateEncodingStrategy = .millisecondsSince1970
        e.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        return e
    }()

    static let decoder: JSONDecoder = {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .millisecondsSince1970
        return d
    }()

    public func append(_ event: HookEvent) throws {
        try FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        var line = try Self.encoder.encode(event)
        line.append(0x0A)
        // Single O_APPEND write, safe for concurrent hooks from several sessions
        let fd = open(url.path, O_WRONLY | O_APPEND | O_CREAT, 0o600)
        guard fd >= 0 else { throw POSIXError(.init(rawValue: errno) ?? .EIO) }
        defer { close(fd) }
        _ = line.withUnsafeBytes { write(fd, $0.baseAddress, $0.count) }
    }

    /// All events, skipping malformed lines
    public func load() -> [HookEvent] {
        guard let data = try? Data(contentsOf: url) else { return [] }
        return data.split(separator: 0x0A).compactMap {
            try? Self.decoder.decode(HookEvent.self, from: Data($0))
        }
    }
}
