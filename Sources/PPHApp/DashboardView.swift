import Charts
import PPHCore
import SwiftUI

struct DashboardView: View {
    let model: DashboardModel
    let updater: Updater
    private var s: MetricsSnapshot { model.snapshot }

    /// Hovered x positions for the chart tooltips
    @State private var hoveredTrendTime: Date?
    @State private var hoveredBucketTime: Date?

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            header
            statGrid
            trendChart
            periodSection
            sessionList
            Divider()
            footer
        }
        .padding(16)
        .frame(width: 340)
        .environment(\.locale, model.language.locale)
        .onAppear { model.dashboardVisible = true }
        .onDisappear { model.dashboardVisible = false }
    }

    private var header: some View {
        HStack(alignment: .firstTextBaseline) {
            ExplainButton {
                VStack(alignment: .leading, spacing: 0) {
                    Text("PPH").font(.caption).foregroundStyle(.secondary)
                    Text("\(s.pph)")
                        .font(.system(size: 56, weight: .heavy, design: .rounded))
                        .monospacedDigit()
                        .contentTransition(.numericText())
                }
            } explanation: {
                pphExplanation
            }
            Spacer()
            ExplainButton {
                VStack(alignment: .trailing, spacing: 0) {
                    Text("AI Intensity").font(.caption).foregroundStyle(.secondary)
                    Text(String(format: "%.1f", s.score))
                        .font(.system(size: 28, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(.tint)
                }
            } explanation: {
                scoreExplanation
            }
        }
    }

    private var pphExplanation: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("PPH (Prompts Per Hour)").font(.headline)
            Text("Prompts you sent in the last 60 minutes, across all sessions")
            Text("= \(s.pph) prompts").font(.title3.monospacedDigit().weight(.semibold))
            Text("Excludes automated prompts and prompts inside subagents")
                .font(.caption).foregroundStyle(.secondary)
        }
    }

    private var scoreExplanation: some View {
        let c = MetricsConfig()
        let sessions = max(s.avgActiveSessions, 1)
        let sessionBonus = c.sessionWeight * log2(sessions)
        let f = { (v: Double) in String(format: "%.2f", v) }
        return VStack(alignment: .leading, spacing: 6) {
            Text("AI Intensity Score").font(.headline)
            Formula.score(sessionWeight: c.sessionWeight)
            Divider()
            Grid(alignment: .leading, horizontalSpacing: 10, verticalSpacing: 4) {
                GridRow { Text("PPH"); Text("\(s.pph)").monospacedDigit() }
                GridRow { Text("S  Active sessions (60 min avg)"); Text("\(f(sessions)) (now \(s.activeSessions))").monospacedDigit() }
                GridRow { Text("Multi-session bonus"); Text("+\(f(sessionBonus))").monospacedDigit() }
            }
            .font(.callout)
            Divider()
            Text("\(s.pph) × \(f(1 + sessionBonus)) = \(String(format: "%.1f", s.score))")
                .font(.title3.monospacedDigit().weight(.semibold))
            Text("Active session: the agent is working, or you sent a prompt in the last \(Int(c.activeGrace / 60)) minutes. S averages samples over the last 60 minutes, skipping time the app was not running.")
                .font(.caption).foregroundStyle(.secondary)
        }
    }

    private var statGrid: some View {
        Grid(alignment: .topLeading, horizontalSpacing: 12, verticalSpacing: 8) {
            GridRow {
                Stat(title: "Peak PPH", value: "\(s.peakPPH)")
                Stat(title: "Prompts today", value: "\(s.promptsToday)")
                Stat(title: "Active sessions", value: "\(s.activeSessions)")
                Stat(title: "Open sessions", value: "\(s.openSessions)")
            }
        }
    }

    private var trendChart: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("PPH, last \(MetricsConfig().trendMinutes / 60) hours").font(.caption).foregroundStyle(.secondary)
            Chart {
                ForEach(s.trend) { point in
                    AreaMark(x: .value("Time", point.time), y: .value("PPH", point.pph))
                        .foregroundStyle(.tint.opacity(0.15))
                    LineMark(x: .value("Time", point.time), y: .value("PPH", point.pph))
                        .foregroundStyle(.tint)
                }
                if let point = hoveredTrendPoint {
                    RuleMark(x: .value("Time", point.time))
                        .foregroundStyle(.secondary.opacity(0.5))
                    PointMark(x: .value("Time", point.time), y: .value("PPH", point.pph))
                        .foregroundStyle(.tint)
                        .annotation(position: .top, spacing: 4, overflowResolution: .init(x: .fit(to: .chart), y: .fit(to: .chart))) {
                            ChartTooltip {
                                Text(point.time, format: .dateTime.hour().minute())
                            } value: {
                                Text("PPH \(point.pph)")
                            }
                        }
                }
            }
            .chartXSelection(value: $hoveredTrendTime)
            .chartXAxis {
                AxisMarks(values: .stride(by: .minute, count: 30)) { value in
                    AxisGridLine()
                    AxisValueLabel { DateLabel(value: value, format: .dateTime.hour().minute()) }
                }
            }
            .frame(height: 90)
        }
    }

    /// Trend point closest to the hovered time
    private var hoveredTrendPoint: TrendPoint? {
        guard let t = hoveredTrendTime else { return nil }
        return s.trend.min { abs($0.time.timeIntervalSince(t)) < abs($1.time.timeIntervalSince(t)) }
    }

    /// Bucket that contains the hovered time
    private func hoveredBucket(in p: PeriodStats) -> Bucket? {
        guard let t = hoveredBucketTime else { return nil }
        return p.buckets.last { $0.start <= t }
    }

    private var periodSection: some View {
        let p = model.periodStats
        // The live score counts toward the peak when the period includes now
        let isCurrent = p.interval.contains(Date())
        return VStack(alignment: .leading, spacing: 8) {
            Picker("Period", selection: Binding(get: { model.period }, set: { model.period = $0 })) {
                ForEach(StatsPeriod.allCases) { Text(LocalizedStringKey($0.titleKey)).tag($0) }
            }
            .pickerStyle(.segmented)
            .labelsHidden()

            Grid(alignment: .topLeading, horizontalSpacing: 12, verticalSpacing: 8) {
                GridRow {
                    Stat(title: "Prompts", value: "\(p.prompts)")
                    Stat(title: "Peak PPH", value: "\(p.peakPPH)")
                    Stat(title: "Peak Intensity", value: String(format: "%.1f", max(p.peakScore, isCurrent ? s.score : 0)))
                    Stat(title: "Sessions", value: "\(p.sessions)")
                }
            }

            Chart {
                let hovered = hoveredBucket(in: p)
                ForEach(p.buckets) { b in
                    BarMark(
                        x: .value("Period", b.start, unit: p.period.bucketComponent),
                        y: .value("Prompts", b.prompts)
                    )
                    .foregroundStyle(.tint.opacity(hovered == nil || hovered == b ? 1 : 0.45))
                }
                if let b = hovered {
                    RuleMark(x: .value("Period", b.start, unit: p.period.bucketComponent))
                        .foregroundStyle(.clear)
                        .annotation(position: .top, spacing: 0, overflowResolution: .init(x: .fit(to: .chart), y: .fit(to: .chart))) {
                            ChartTooltip {
                                switch p.period {
                                case .day: Text(b.start, format: .dateTime.hour())
                                case .week: Text(b.start, format: .dateTime.weekday(.wide))
                                case .month: Text(b.start, format: .dateTime.month().day())
                                }
                            } value: {
                                Text("Prompts \(b.prompts)")
                            }
                        }
                }
            }
            .chartXSelection(value: $hoveredBucketTime)
            .chartXAxis {
                switch p.period {
                case .day:
                    AxisMarks(values: .stride(by: .hour, count: 6)) { value in
                        AxisValueLabel { DateLabel(value: value, format: .dateTime.hour()) }
                    }
                case .week:
                    AxisMarks(values: .stride(by: .day)) { value in
                        AxisValueLabel { DateLabel(value: value, format: .dateTime.weekday(.narrow)) }
                    }
                case .month:
                    AxisMarks(values: .stride(by: .day, count: 7)) { value in
                        AxisValueLabel { DateLabel(value: value, format: .dateTime.day()) }
                    }
                }
            }
            .frame(height: 80)
        }
    }

    /// Rows reserved in the session list
    private static let sessionRows = 6

    // Fixed height: MenuBarExtra does not resize its window when content height changes
    private var sessionList: some View {
        let shown = s.sessions.filter { $0.isActive || $0.promptsToday > 0 }
        return VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text("Sessions (60 min / today)")
                Spacer()
                LegendDot(color: .green, label: "Working")
                LegendDot(color: .yellow, label: "Recent")
                LegendDot(color: .gray.opacity(0.4), label: "Idle")
            }
            .font(.caption).foregroundStyle(.secondary)
            VStack(alignment: .leading, spacing: 4) {
                if shown.isEmpty {
                    Text("Sessions you prompt today appear here").font(.callout).foregroundStyle(.secondary)
                }
                ForEach(shown.prefix(Self.sessionRows)) { session in
                    HStack {
                        Circle()
                            .fill(session.isWorking ? Color.green : session.isActive ? Color.yellow : Color.gray.opacity(0.4))
                            .frame(width: 7, height: 7)
                        Text(session.name).lineLimit(1).truncationMode(.middle)
                        Spacer()
                        Text("\(session.promptsInWindow) / \(session.promptsToday)")
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                    }
                    .font(.callout)
                }
            }
            .frame(height: CGFloat(Self.sessionRows) * 20 - 4, alignment: .top)
        }
    }

    // One line in every state, so the window height never changes
    private var footer: some View {
        HStack {
            if !model.hookInstalled {
                Label("Hooks not installed", systemImage: "exclamationmark.triangle.fill")
                    .foregroundStyle(.orange)
            } else if updater.state == .updating {
                Label("Updating…", systemImage: "arrow.down.circle")
                    .foregroundStyle(.secondary)
            } else if let release = updater.available {
                Button {
                    updater.install()
                } label: {
                    Label("Update to \(release.version)", systemImage: "arrow.down.circle.fill")
                }
                .buttonStyle(.borderless)
                .foregroundStyle(.tint)
            } else {
                Label("Hooks connected", systemImage: "checkmark.circle.fill")
                    .foregroundStyle(.green)
            }
            Spacer()
            SettingsButton()
            Button("Quit") { NSApplication.shared.terminate(nil) }
        }
        .font(.caption)
    }
}

/// Math-style typesetting: serif face, italic variables, subscript
private enum Formula {
    static let size: CGFloat = 16

    static func v(_ s: String) -> Text {
        Text(s).font(.system(size: size, design: .serif)).italic()
    }

    static func t(_ s: String) -> Text {
        Text(s).font(.system(size: size, design: .serif))
    }

    static var log2: Text {
        let sub = Text("2").font(.system(size: size * 0.65, design: .serif)).baselineOffset(-size * 0.25)
        return Text("\(t("log"))\(sub)")
    }

    static func score(sessionWeight: Double) -> some View {
        let a = t(String(format: "%g", sessionWeight))
        return Text("\(v("Score")) \(t("=")) \(v("PPH")) \(t("× (1 +")) \(a) \(log2) \(v("S"))\(t(")"))")
            .lineLimit(1)
            .minimumScaleFactor(0.6)
    }
}

/// Opens Settings; a menu bar app must activate first or the window stays behind
private struct SettingsButton: View {
    @Environment(\.openSettings) private var openSettings

    var body: some View {
        Button {
            NSApp.activate(ignoringOtherApps: true)
            openSettings()
        } label: {
            Image(systemName: "gearshape")
        }
        .buttonStyle(.borderless)
        .keyboardShortcut(",", modifiers: .command)
        .help(Text("Settings"))
    }
}

/// Axis date label drawn with Text so it follows the in-app language;
/// Charts' built-in date labels use the system language instead
private struct DateLabel: View {
    let value: AxisValue
    let format: Date.FormatStyle

    var body: some View {
        if let date = value.as(Date.self) { Text(date, format: format) }
    }
}

/// Session list legend entry: dot color and its meaning
private struct LegendDot: View {
    let color: Color
    let label: LocalizedStringKey

    var body: some View {
        HStack(spacing: 3) {
            Circle().fill(color).frame(width: 6, height: 6)
            Text(label).font(.caption2)
        }
    }
}

/// Two-line chart tooltip: when on top, value below
private struct ChartTooltip<When: View, Value: View>: View {
    @ViewBuilder let when: When
    @ViewBuilder let value: Value

    var body: some View {
        VStack(alignment: .leading, spacing: 1) {
            when.font(.caption2).foregroundStyle(.secondary)
            value.font(.caption.weight(.semibold)).monospacedDigit()
        }
        .fixedSize()
        .padding(.horizontal, 7)
        .padding(.vertical, 4)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 6))
        .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(.separator))
    }
}

/// Shows the calculation in a popover on click
private struct ExplainButton<Label: View, Explanation: View>: View {
    @ViewBuilder let label: Label
    @ViewBuilder let explanation: Explanation
    @Environment(\.locale) private var locale
    @State private var shown = false

    var body: some View {
        Button { shown.toggle() } label: { label.contentShape(Rectangle()) }
            .buttonStyle(.plain)
            .popover(isPresented: $shown, arrowEdge: .bottom) {
                // Popovers get their own window, so pass the locale again
                explanation.padding(14).frame(width: 300, alignment: .leading)
                    .environment(\.locale, locale)
            }
    }
}

private struct Stat: View {
    let title: LocalizedStringKey
    let value: String

    var body: some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(title).font(.caption2).foregroundStyle(.secondary)
                // One line in every language, so the window height never changes
                .lineLimit(1)
                .minimumScaleFactor(0.85)
            Text(value).font(.title3.weight(.semibold)).monospacedDigit()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
