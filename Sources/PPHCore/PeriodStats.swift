import Foundation

public enum StatsPeriod: String, CaseIterable, Identifiable, Sendable {
    case day, week, month

    public var id: String { rawValue }

    /// Localization key (English source text)
    public var titleKey: String {
        switch self {
        case .day: "Today"
        case .week: "This week"
        case .month: "This month"
        }
    }

    var component: Calendar.Component {
        switch self {
        case .day: .day
        case .week: .weekOfYear
        case .month: .month
        }
    }

    /// Bar granularity: hourly for a day, daily for a week or month
    public var bucketComponent: Calendar.Component { self == .day ? .hour : .day }
}

public struct Bucket: Identifiable, Equatable, Sendable {
    public var start: Date
    public var prompts: Int
    public var id: Date { start }
}

public struct PeriodStats: Equatable, Sendable {
    public var period: StatsPeriod
    public var interval: DateInterval
    public var prompts = 0
    public var peakPPH = 0
    public var peakScore = 0.0
    public var sessions = 0
    public var buckets: [Bucket] = []
}

extension Metrics {
    /// Calendar with weeks starting on Monday
    public static var statsCalendar: Calendar {
        var c = Calendar.current
        c.firstWeekday = 2
        return c
    }

    public static func periodStats(
        events: [HookEvent], period: StatsPeriod, samples: [ActivitySample] = [], now: Date = Date(),
        config: MetricsConfig = .init(), calendar: Calendar = statsCalendar
    ) -> PeriodStats {
        let interval = calendar.dateInterval(of: period.component, for: now)
            ?? DateInterval(start: calendar.startOfDay(for: now), duration: 86_400)
        let inPeriod = events.filter { interval.contains($0.ts) && $0.ts <= now }
        let prompts = inPeriod.filter(\.isUserPrompt).sorted { $0.ts < $1.ts }

        var stats = PeriodStats(period: period, interval: interval)
        stats.prompts = prompts.count
        stats.peakPPH = peak(prompts.map(\.ts), window: config.window)
        stats.sessions = Set(prompts.map(\.session)).count
        // Max of scores recomputed at each prompt and scores stored in per-minute samples
        let stored = samples.filter { interval.contains($0.ts) && $0.ts <= now }.compactMap(\.score).max() ?? 0
        stats.peakScore = max(
            peakScore(at: prompts.map(\.ts), events: events, samples: samples, config: config), stored)

        var counts: [Date: Int] = [:]
        for p in prompts {
            if let start = calendar.dateInterval(of: period.bucketComponent, for: p.ts)?.start {
                counts[start, default: 0] += 1
            }
        }
        var t = interval.start
        while t < interval.end {
            stats.buckets.append(Bucket(start: t, prompts: counts[t] ?? 0))
            guard let next = calendar.date(byAdding: period.bucketComponent, value: 1, to: t) else { break }
            t = next
        }
        return stats
    }

    /// Max score at each prompt time; S is the mean of samples in the preceding 60 minutes (1 when there are none)
    static func peakScore(
        at times: [Date], events: [HookEvent], samples: [ActivitySample], config: MetricsConfig
    ) -> Double {
        let promptTimes = events.filter(\.isUserPrompt).map(\.ts).sorted()
        let sorted = samples.sorted { $0.ts < $1.ts }
        let sampleTimes = sorted.map(\.ts)
        // Prefix sums: prefix[i] = active sessions summed over the first i samples
        var prefix = [0]
        for s in sorted { prefix.append(prefix.last! + s.active) }

        return times.map { t in
            let from = t.addingTimeInterval(-config.window)
            let lo = upperIndex(sampleTimes, after: from), hi = upperIndex(sampleTimes, after: t)
            let s = hi > lo ? Double(prefix[hi] - prefix[lo]) / Double(hi - lo) : 1
            return score(
                pph: countInWindow(promptTimes, end: t, window: config.window), sessions: s,
                config: config)
        }.max() ?? 0
    }
}
