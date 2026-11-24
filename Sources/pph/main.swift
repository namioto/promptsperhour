import Foundation
import PPHCore

let args = CommandLine.arguments.dropFirst()
let store = EventStore()

func executablePath() -> String {
    Bundle.main.executableURL?.resolvingSymlinksInPath().path ?? CommandLine.arguments[0]
}

func fail(_ message: String) -> Never {
    FileHandle.standardError.write(Data((message + "\n").utf8))
    exit(1)
}

switch args.first {
case "hook":
    // Any stdout is injected into Claude's context, so print nothing and always exit 0
    let input = FileHandle.standardInput.readDataToEndOfFile()
    if var event = HookEvent.fromHookInput(input) {
        if let ref = HookEvent.promptRef(fromHookInput: input) {
            event.origin = HookEvent.lookupOrigin(ref)
        }
        try? store.append(event)
    }
    exit(0)

case "install":
    let installer = HookInstaller(executablePath: executablePath())
    do {
        try installer.install()
        print("Hooks registered: \(installer.settingsURL.path)")
        print("Backup: \(installer.settingsURL.path).pph-backup")
    } catch { fail("Failed to register hooks: \(error)") }

case "uninstall":
    let installer = HookInstaller(executablePath: executablePath())
    do {
        try installer.uninstall()
        print("Hooks removed: \(installer.settingsURL.path)")
    } catch { fail("Failed to remove hooks: \(error)") }

case "stats", nil:
    let s = Metrics.snapshot(events: store.load(), live: LiveSessions.load(), samples: SampleStore().load())
    print("PPH            \(s.pph)")
    print("Score          \(String(format: "%.1f", s.score))")
    print("Peak PPH       \(s.peakPPH)")
    print("Prompts today  \(s.promptsToday)")
    print("Active sessions \(s.activeSessions) (working \(s.workingSessions) / open \(s.openSessions) / 60 min avg \(String(format: "%.1f", s.avgActiveSessions)))")
    for session in s.sessions where session.isActive || session.promptsToday > 0 {
        let mark = session.isWorking ? "●" : (session.isActive ? "○" : " ")
        print("  \(mark) \(session.name)  60 min \(session.promptsInWindow) / today \(session.promptsToday)")
    }
    print("Events file    \(store.url.path)")

default:
    fail("Usage: pph [stats|install|uninstall|hook]")
}
