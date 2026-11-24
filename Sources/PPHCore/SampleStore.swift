import Foundation

/// Active session count and AI Intensity at one moment
public struct ActivitySample: Codable, Equatable, Sendable {
    public var ts: Date
    public var active: Int
    /// AI Intensity at sample time, for per-period peaks (nil in samples recorded before scores were stored)
    public var score: Double?

    public init(ts: Date, active: Int, score: Double? = nil) {
        self.ts = ts
        self.active = active
        self.score = score
    }
}

/// Periodic samples written by the app (JSON Lines)
public struct SampleStore: Sendable {
    public let url: URL

    public init(url: URL = EventStore.defaultURL.deletingLastPathComponent().appendingPathComponent("samples.jsonl")) {
        self.url = url
    }

    public func append(_ sample: ActivitySample) {
        guard var line = try? EventStore.encoder.encode(sample) else { return }
        line.append(0x0A)
        try? FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        if let handle = try? FileHandle(forWritingTo: url) {
            defer { try? handle.close() }
            _ = try? handle.seekToEnd()
            try? handle.write(contentsOf: line)
        } else {
            try? line.write(to: url)
        }
    }

    public func load() -> [ActivitySample] {
        guard let data = try? Data(contentsOf: url) else { return [] }
        return data.split(separator: 0x0A).compactMap {
            try? EventStore.decoder.decode(ActivitySample.self, from: Data($0))
        }
    }

    /// Deletes samples before the cutoff and returns the rest
    @discardableResult
    public func prune(before cutoff: Date) -> [ActivitySample] {
        let all = load()
        let kept = all.filter { $0.ts >= cutoff }
        guard kept.count != all.count else { return kept }
        let data = kept.compactMap { try? EventStore.encoder.encode($0) + Data([0x0A]) }.reduce(Data(), +)
        try? data.write(to: url, options: .atomic)
        return kept
    }
}
