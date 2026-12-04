import Foundation
import Testing
@testable import PPHCore

private let now = Date(timeIntervalSince1970: 1_800_000_000)

private func at(_ minutesAgo: Double, _ event: String, _ session: String = "s1", agent: String? = nil) -> HookEvent {
    HookEvent(ts: now.addingTimeInterval(-minutesAgo * 60), event: event, session: session, agent: agent)
}

@Test(arguments: [(40, 1, 40.0), (40, 2, 56.0), (40, 4, 72.0), (40, 8, 88.0)])
func scoreAddsLogSessionBonus(pph: Int, sessions: Int, expected: Double) {
    #expect(abs(Metrics.score(pph: pph, sessions: Double(sessions)) - expected) < 0.001)
}

@Test func scoreUsesHourlyAverageOfActiveSessions() {
    let live = [LiveSession(sessionId: "s1", pid: 1, status: "busy")]
    let samples = [
        ActivitySample(ts: now.addingTimeInterval(-90 * 60), active: 9),
        ActivitySample(ts: now.addingTimeInterval(-40 * 60), active: 4),
        ActivitySample(ts: now.addingTimeInterval(-20 * 60), active: 4),
    ]
    let events = (1...10).map { at(Double($0), EventName.userPromptSubmit) }
    let s = Metrics.snapshot(events: events, live: live, samples: samples, now: now)
    #expect(s.activeSessions == 1)
    // Samples outside 60 minutes excluded: (4 + 4 + 1) / 3
    #expect(s.avgActiveSessions == 3)
    #expect(abs(s.score - 10 * (1 + MetricsConfig().sessionWeight * log2(3.0))) < 0.001)
}

@Test func sampleStorePrunesOldSamples() {
    let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".jsonl")
    let store = SampleStore(url: url)
    store.append(ActivitySample(ts: now.addingTimeInterval(-3600 * 48), active: 2))
    store.append(ActivitySample(ts: now, active: 3))
    let kept = store.prune(before: now.addingTimeInterval(-3600 * 24))
    #expect(kept.map(\.active) == [3])
    #expect(store.load().map(\.active) == [3])
}

@Test func pphCountsOnlyUserPromptsInLast60Minutes() {
    let events = [
        at(70, EventName.userPromptSubmit),
        at(50, EventName.userPromptSubmit),
        at(10, EventName.userPromptSubmit, "s2"),
        at(5, EventName.userPromptSubmit, agent: "a1"),
    ]
    let s = Metrics.snapshot(events: events, live: [], now: now)
    #expect(s.pph == 2)
    #expect(s.promptsTotal == 3)
}

@Test func peakUsesSlidingWindow() {
    let burst = (0..<5).map { at(200 - Double($0), EventName.userPromptSubmit) }
    let s = Metrics.snapshot(events: burst + [at(1, EventName.userPromptSubmit)], live: [], now: now)
    #expect(s.peakPPH == 5)
    #expect(s.pph == 1)
}

@Test func activeSessionsUseLiveStatusAndRecentInput() {
    let live = [
        // Busy for three hours, no recent input
        LiveSession(sessionId: "long", pid: 1, status: "busy"),
        LiveSession(sessionId: "recent", pid: 2, status: "idle", name: "PPH work"),
        LiveSession(sessionId: "idle", pid: 3, status: "idle"),
    ]
    let events = [
        at(180, EventName.userPromptSubmit, "long"),
        at(5, EventName.userPromptSubmit, "recent"),
        at(30, EventName.userPromptSubmit, "idle"),
        // Closed session: excluded despite recent input
        HookEvent(ts: now.addingTimeInterval(-180), event: EventName.userPromptSubmit, session: "closed", title: "Closed session"),
    ]
    let s = Metrics.snapshot(events: events, live: live, now: now)
    #expect(Set(s.sessions.filter(\.isActive).map(\.id)) == ["long", "recent"])
    #expect(s.activeSessions == 2)
    #expect(s.workingSessions == 1)
    #expect(s.openSessions == 3)
    #expect(s.sessions.contains { $0.id == "closed" && !$0.isOpen && $0.name == "Closed session" })
    #expect(s.sessions.first { $0.id == "recent" }?.name == "PPH work")
}

@Test func liveSessionsReadsOnlyAliveProcesses() throws {
    let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    let me = ProcessInfo.processInfo.processIdentifier
    try Data(#"{"pid":\#(me),"sessionId":"alive","cwd":"/tmp/a","status":"busy"}"#.utf8)
        .write(to: dir.appendingPathComponent("\(me).json"))
    try Data(#"{"pid":999999,"sessionId":"dead","status":"idle"}"#.utf8)
        .write(to: dir.appendingPathComponent("999999.json"))
    try Data("broken".utf8).write(to: dir.appendingPathComponent("1.json"))
    let live = LiveSessions.load(directory: dir)
    #expect(live.map(\.sessionId) == ["alive"])
    #expect(live.first?.isBusy == true)
}

@Test func hookInputDropsPromptBody() throws {
    let json = #"{"hook_event_name":"UserPromptSubmit","session_id":"abc","cwd":"/tmp/x","prompt":"secret","session_title":"Title"}"#
    let event = try #require(HookEvent.fromHookInput(Data(json.utf8), now: now))
    #expect(event.isUserPrompt)
    #expect(event.title == "Title")
    let encoded = String(decoding: try EventStore.encoder.encode(event), as: UTF8.self)
    #expect(!encoded.contains("secret"))
}

@Test func installerMergesAndRemovesOnlyOwnHooks() throws {
    let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    let url = dir.appendingPathComponent("settings.json")
    let existing = #"{"model":"x","hooks":{"Stop":[{"hooks":[{"type":"command","command":"say done"}]},{"hooks":[{"type":"command","command":"'/old/pph' hook"}]}]}}"#
    try Data(existing.utf8).write(to: url)

    let installer = HookInstaller(settingsURL: url, executablePath: "/opt/bin/pph")
    try installer.install()
    try installer.install()
    #expect(installer.isInstalled())
    var root = try installer.loadSettings()
    let hooksAfter = try #require(root["hooks"] as? [String: Any])
    #expect((hooksAfter["Stop"] as? [Any])?.count == 1)
    #expect((hooksAfter["UserPromptSubmit"] as? [Any])?.count == 1)

    try installer.uninstall()
    root = try installer.loadSettings()
    #expect(root["model"] as? String == "x")
    let hooks = try #require(root["hooks"] as? [String: Any])
    #expect(hooks.keys.sorted() == ["Stop"])
    #expect(!installer.isInstalled())
}

@Test func periodStatsBucketsByHourAndDay() {
    var cal = Calendar(identifier: .gregorian)
    cal.timeZone = TimeZone(identifier: "UTC")!
    // 2027-01-13 (Wed) 12:00 UTC
    let wed = Date(timeIntervalSince1970: 1_799_841_600)
    let events = [
        HookEvent(ts: wed.addingTimeInterval(-30 * 60), event: EventName.userPromptSubmit, session: "a"),
        HookEvent(ts: wed.addingTimeInterval(-20 * 60), event: EventName.userPromptSubmit, session: "b"),
        HookEvent(ts: wed.addingTimeInterval(-86_400), event: EventName.userPromptSubmit, session: "a"),
        HookEvent(ts: wed.addingTimeInterval(-86_400 * 3), event: EventName.userPromptSubmit, session: "c"),
    ]
    let day = Metrics.periodStats(events: events, period: .day, now: wed, calendar: cal)
    #expect(day.prompts == 2)
    #expect(day.sessions == 2)
    #expect(day.buckets.count == 24)
    #expect(day.buckets[11].prompts == 2)

    // Last 7 days ends with today; the prompt 3 days ago falls in the 4th bar from the end
    let week = Metrics.periodStats(events: events, period: .last7, now: wed, calendar: cal)
    #expect(week.prompts == 4)
    #expect(week.buckets.count == 7)
    #expect(week.buckets.map(\.prompts) == [0, 0, 0, 1, 0, 1, 2])

    let month = Metrics.periodStats(events: events, period: .last30, now: wed, calendar: cal)
    #expect(month.prompts == 4)
    #expect(month.buckets.count == 30)
    #expect(month.interval.start == cal.date(byAdding: .day, value: -29, to: cal.startOfDay(for: wed)))
}

@Test func automatedPromptsExcludedFromPPH() {
    var scheduled = at(3, EventName.userPromptSubmit)
    scheduled.origin = "scheduled"
    var human = at(2, EventName.userPromptSubmit)
    human.origin = "human"
    let unknown = at(1, EventName.userPromptSubmit)
    let s = Metrics.snapshot(events: [scheduled, human, unknown], live: [], now: now)
    #expect(s.pph == 2)
}

@Test func lookupOriginFindsPromptInTranscript() throws {
    let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".jsonl")
    let lines = [
        #"{"type":"user","promptId":"p1","turnOrigin":"scheduled"}"#,
        #"{"type":"assistant","promptId":"p2"}"#,
        #"{"type":"user","promptId":"p2","turnOrigin":"human"}"#,
        #"{"type":"user","promptId":"p3","turnOrigin":"scheduled"}"#,
        #"{"type":"user","promptId":"p3","isMeta":true}"#,
    ]
    try Data(lines.joined(separator: "\n").utf8).write(to: url)
    let ref = { HookEvent.PromptRef(promptId: $0, transcriptPath: url.path) }
    #expect(HookEvent.lookupOrigin(ref("p1"), attempts: 1) == "scheduled")
    #expect(HookEvent.lookupOrigin(ref("p2"), attempts: 1) == "human")
    #expect(HookEvent.lookupOrigin(ref("p3"), attempts: 1) == "scheduled")
    #expect(HookEvent.lookupOrigin(ref("none"), attempts: 1) == nil)
}

@Test func periodPeakScoreUsesSamplesAtEachPromptTime() {
    // Burst of 10 prompts 30 minutes ago with an active-session sample of 4 then; no sample now
    let burst = (0..<10).map { at(30 + Double($0) * 0.1, EventName.userPromptSubmit) }
    let samples = [ActivitySample(ts: now.addingTimeInterval(-35 * 60), active: 4)]
    let day = Metrics.periodStats(events: burst, period: .day, samples: samples, now: now)
    #expect(abs(day.peakScore - 10 * (1 + MetricsConfig().sessionWeight * 2)) < 0.001)

    // No samples means S = 1
    let noSamples = Metrics.periodStats(events: burst, period: .day, now: now)
    #expect(noSamples.peakScore == 10)
}

@Test func periodPeakScoreIncludesStoredSampleScores() {
    let prompts = [at(30, EventName.userPromptSubmit)]
    let samples = [
        ActivitySample(ts: now.addingTimeInterval(-20 * 60), active: 3, score: 64),
        ActivitySample(ts: now.addingTimeInterval(-10 * 60), active: 1),
    ]
    let day = Metrics.periodStats(events: prompts, period: .day, samples: samples, now: now)
    #expect(day.peakScore == 64)
}

@Test func hookCommandIsNoOpWhenAppIsGone() throws {
    let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    let marker = dir.appendingPathComponent("ran")
    let pph = dir.appendingPathComponent("pph")
    func run(_ command: String) throws -> Int32 {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/bin/sh")
        p.arguments = ["-c", command]
        try p.run()
        p.waitUntilExit()
        return p.terminationStatus
    }
    let installer = HookInstaller(settingsURL: dir.appendingPathComponent("settings.json"), executablePath: pph.path)

    // Missing binary: succeeds silently
    #expect(try run(installer.command) == 0)
    #expect(!FileManager.default.fileExists(atPath: marker.path))

    // Present binary: runs with the hook argument
    try Data("#!/bin/sh\n[ \"$1\" = hook ] && touch '\(marker.path)'\n".utf8).write(to: pph)
    try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: pph.path)
    #expect(try run(installer.command) == 0)
    #expect(FileManager.default.fileExists(atPath: marker.path))
}

@Test func installerReplacesLegacyCommandAndDetectsCurrent() throws {
    let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    let url = dir.appendingPathComponent("settings.json")
    let legacy = #"{"hooks":{"UserPromptSubmit":[{"hooks":[{"type":"command","command":"'/old/pph' hook","async":true}]}]}}"#
    try Data(legacy.utf8).write(to: url)

    let installer = HookInstaller(settingsURL: url, executablePath: "/new/pph")
    #expect(installer.isInstalled())
    #expect(!installer.isCurrent())
    try installer.install()
    #expect(installer.isCurrent())
    let groups = try #require((try installer.loadSettings()["hooks"] as? [String: Any])?["UserPromptSubmit"] as? [Any])
    #expect(groups.count == 1)
    // A moved app is no longer current
    #expect(!HookInstaller(settingsURL: url, executablePath: "/moved/pph").isCurrent())
}

@Test(arguments: [
    ("0.2.0", "0.1.0", true), ("0.10.0", "0.9.9", true), ("1.0.0", "0.99.0", true),
    ("0.1.0", "0.1.0", false), ("0.1.0", "0.2.0", false),
])
func updateVersionComparison(candidate: String, current: String, newer: Bool) {
    #expect(UpdateCheck.isNewer(candidate, than: current) == newer)
}

@Test func parseReleasePageReadsTagFromRedirect() {
    func url(_ s: String) -> URL { URL(string: "https://github.com/namioto/promptsperhour" + s)! }
    #expect(UpdateCheck.parseReleasePage(url("/releases/tag/v0.2.0"))?.version == "0.2.0")
    #expect(UpdateCheck.parseReleasePage(url("/releases/tag/0.3.1"))?.version == "0.3.1")
    #expect(UpdateCheck.parseReleasePage(url("/releases/tag/v0.2.0-beta.1")) == nil)
    // No release yet: GitHub redirects to the release list
    #expect(UpdateCheck.parseReleasePage(url("/releases")) == nil)
}
