import Foundation

/// Thresholds and weights, tunable once real usage data exists
public struct MetricsConfig: Sendable {
    public var window: TimeInterval = 60 * 60
    /// How long a session stays active after a user prompt
    public var activeGrace: TimeInterval = 10 * 60
    public var sessionWeight: Double = 0.4
    public var trendMinutes: Int = 120

    public init() {}
}

public struct SessionStat: Identifiable, Equatable, Sendable {
    public var id: String
    public var title: String?
    public var cwd: String?
    public var promptsInWindow: Int
    public var promptsToday: Int
    public var isOpen: Bool
    public var isWorking: Bool
    public var isActive: Bool

    public var name: String {
        title ?? cwd.map { URL(fileURLWithPath: $0).lastPathComponent } ?? String(id.prefix(8))
    }
}

public struct TrendPoint: Identifiable, Equatable, Sendable {
    public var time: Date
    public var pph: Int
    public var id: Date { time }
}

public struct MetricsSnapshot: Equatable, Sendable {
    public var pph = 0
    public var score = 0.0
    public var peakPPH = 0
    public var promptsToday = 0
    public var promptsTotal = 0
    public var openSessions = 0
    public var workingSessions = 0
    public var activeSessions = 0
    /// Mean active sessions over the last 60 minutes of samples plus the current value (S in the score)
    public var avgActiveSessions = 0.0
    public var sessions: [SessionStat] = []
    public var trend: [TrendPoint] = []

    public init() {}
}

public enum Metrics {
    /// Score = PPH × (1 + w_s * log2 S), with S at least 1
    public static func score(pph: Int, sessions: Double, config: MetricsConfig = .init()) -> Double {
        Double(pph) * (1 + config.sessionWeight * log2(max(sessions, 1)))
    }

    /// Active session = running and (agent busy ∪ user prompt within the grace period)
    public static func snapshot(
        events: [HookEvent], live: [LiveSession], samples: [ActivitySample] = [], now: Date = Date(),
        includeTrend: Bool = true, config: MetricsConfig = .init(),
        calendar: Calendar = .current
    ) -> MetricsSnapshot {
        let events = events.filter { $0.ts <= now }.sorted { $0.ts < $1.ts }
        let windowStart = now.addingTimeInterval(-config.window)
        let dayStart = calendar.startOfDay(for: now)
        let prompts = events.filter(\.isUserPrompt)
        let promptTimes = prompts.map(\.ts)

        var snap = MetricsSnapshot()
        snap.promptsTotal = promptTimes.count
        snap.promptsToday = promptTimes.filter { $0 >= dayStart }.count
        snap.pph = countInWindow(promptTimes, end: now, window: config.window)
        snap.peakPPH = max(peak(promptTimes, window: config.window), snap.pph)
        if includeTrend {
            // Minute-aligned so the trend stays identical within a minute
            let minute = Date(timeIntervalSince1970: (now.timeIntervalSince1970 / 60).rounded(.down) * 60)
            snap.trend = (0...config.trendMinutes).reversed().map { m in
                let t = minute.addingTimeInterval(-Double(m) * 60)
                return TrendPoint(time: t, pph: countInWindow(promptTimes, end: t, window: config.window))
            }
        }

        // Session ID → (cwd, latest title, last prompt, prompts in window, prompts today)
        var promptStats: [String: (cwd: String?, title: String?, last: Date, inWindow: Int, today: Int)] = [:]
        for p in prompts {
            var st = promptStats[p.session] ?? (p.cwd, nil, p.ts, 0, 0)
            st.last = p.ts
            st.title = p.title ?? st.title
            if p.ts > windowStart { st.inWindow += 1 }
            if p.ts >= dayStart { st.today += 1 }
            promptStats[p.session] = st
        }

        let liveById = Dictionary(live.map { ($0.sessionId, $0) }, uniquingKeysWith: { a, _ in a })

        let ids = Set(liveById.keys).union(promptStats.filter { $0.value.today > 0 }.keys)
        snap.sessions = ids.map { id in
            let l = liveById[id]
            let p = promptStats[id]
            let working = l?.isBusy ?? false
            let recentInput = p.map { now.timeIntervalSince($0.last) < config.activeGrace } ?? false
            return SessionStat(
                id: id, title: l?.name ?? p?.title, cwd: l?.cwd ?? p?.cwd, promptsInWindow: p?.inWindow ?? 0, promptsToday: p?.today ?? 0,
                isOpen: l != nil, isWorking: working, isActive: l != nil && (working || recentInput)
            )
        }
        .sorted { a, b in
            let ka = (a.isActive ? 1 : 0, a.promptsInWindow, a.promptsToday)
            let kb = (b.isActive ? 1 : 0, b.promptsInWindow, b.promptsToday)
            return ka != kb ? ka > kb : a.name < b.name
        }

        snap.openSessions = live.count
        snap.workingSessions = snap.sessions.filter(\.isWorking).count
        snap.activeSessions = snap.sessions.filter(\.isActive).count
        let recent = samples.filter { $0.ts > windowStart && $0.ts <= now }.map(\.active) + [snap.activeSessions]
        snap.avgActiveSessions = Double(recent.reduce(0, +)) / Double(recent.count)
        snap.score = score(pph: snap.pph, sessions: snap.avgActiveSessions, config: config)
        return snap
    }

    /// Count of sorted timestamps in (end - window, end]
    static func countInWindow(_ sorted: [Date], end: Date, window: TimeInterval) -> Int {
        upperIndex(sorted, after: end) - upperIndex(sorted, after: end.addingTimeInterval(-window))
    }

    /// Index of the first element greater than t
    static func upperIndex(_ sorted: [Date], after t: Date) -> Int {
        var lo = 0, hi = sorted.count
        while lo < hi {
            let mid = (lo + hi) / 2
            if sorted[mid] <= t { lo = mid + 1 } else { hi = mid }
        }
        return lo
    }

    /// Max count over windows ending at each prompt
    static func peak(_ sorted: [Date], window: TimeInterval) -> Int {
        var best = 0, start = 0
        for (i, t) in sorted.enumerated() {
            while sorted[start] <= t.addingTimeInterval(-window) { start += 1 }
            best = max(best, i - start + 1)
        }
        return best
    }
}
