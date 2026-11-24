import Foundation

/// Metadata of one hook event (never the prompt text)
public struct HookEvent: Codable, Equatable, Sendable {
    public var ts: Date
    public var event: String
    public var session: String
    /// Agent ID for prompts inside a subagent (excluded from PPH)
    public var agent: String?
    public var cwd: String?
    /// User-set session title
    public var title: String?
    /// turnOrigin from the transcript (human, scheduled, peer, sdk, ...); nil when not found
    public var origin: String?

    public init(
        ts: Date, event: String, session: String, agent: String? = nil,
        cwd: String? = nil, title: String? = nil, origin: String? = nil
    ) {
        self.ts = ts
        self.event = event
        self.session = session
        self.agent = agent
        self.cwd = cwd
        self.title = title
        self.origin = origin
    }

    /// Whether the user submitted this prompt (unknown origin counts as user)
    public var isUserPrompt: Bool {
        event == EventName.userPromptSubmit && agent == nil && (origin == nil || origin == "human")
    }
}

public enum EventName {
    public static let userPromptSubmit = "UserPromptSubmit"

    /// Hooks to register (session state comes from LiveSessions)
    public static let collected = [userPromptSubmit]
}

extension HookEvent {
    /// Hook input fields needed to look up a prompt's origin
    public struct PromptRef: Sendable {
        public var promptId: String
        public var transcriptPath: String
    }

    public static func promptRef(fromHookInput data: Data) -> PromptRef? {
        guard
            let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
            obj["hook_event_name"] as? String == EventName.userPromptSubmit,
            let id = obj["prompt_id"] as? String, let path = obj["transcript_path"] as? String
        else { return nil }
        return PromptRef(promptId: id, transcriptPath: path)
    }

    /// Looks up the prompt's turnOrigin near the end of the transcript, retrying up to 10 s before it is written
    /// (queued prompts are written a few seconds after the hook runs)
    public static func lookupOrigin(_ ref: PromptRef, attempts: Int = 100, delay: TimeInterval = 0.1) -> String? {
        let needle = Data(ref.promptId.utf8)
        for i in 0..<attempts {
            if i > 0 { Thread.sleep(forTimeInterval: delay) }
            guard let handle = FileHandle(forReadingAtPath: ref.transcriptPath) else { continue }
            defer { try? handle.close() }
            let size = (try? handle.seekToEnd()) ?? 0
            try? handle.seek(toOffset: size > 262_144 ? size - 262_144 : 0)
            guard let tail = try? handle.readToEnd() else { continue }
            for line in tail.split(separator: 0x0A).reversed() where line.range(of: needle) != nil {
                guard
                    let obj = try? JSONSerialization.jsonObject(with: Data(line)) as? [String: Any],
                    obj["type"] as? String == "user", obj["promptId"] as? String == ref.promptId,
                    // Skip lines with the same promptId but no turnOrigin, such as expanded skill content
                    let origin = obj["turnOrigin"] as? String
                else { continue }
                return origin
            }
        }
        return nil
    }

    /// Extracts metadata from the hook input JSON Claude Code passes on stdin
    public static func fromHookInput(_ data: Data, now: Date = Date()) -> HookEvent? {
        guard
            let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
            let event = obj["hook_event_name"] as? String,
            let session = obj["session_id"] as? String
        else { return nil }
        return HookEvent(
            ts: now, event: event, session: session,
            agent: obj["agent_id"] as? String, cwd: obj["cwd"] as? String,
            title: (obj["session_title"] as? String).flatMap { $0.isEmpty ? nil : $0 }
        )
    }
}
