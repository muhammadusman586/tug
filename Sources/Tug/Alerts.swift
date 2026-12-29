import Foundation

struct Alert: Equatable {
    let id = UUID()
    var session: String
    var agent: String?
    var tool: String?
    var reason: Tug.Reason
    var message: String
    /// Bundle id of the app Claude is running in.
    var home: String?
    var thread: String?
    /// A page to open instead of an app.
    var link: URL?
    /// The Claude process, and the full command it wants to run. Never shown.
    var claude: pid_t?
    var command: String?
    var showAfter = Date.distantPast

    static func == (a: Alert, b: Alert) -> Bool { a.id == b.id }

    /// Whether Tug will notice your answer. Without that, reminding you could be a false alarm.
    fileprivate var canRemind: Bool {
        ["Bash", "Edit", "Write", "NotebookEdit", "AskUserQuestion", "ExitPlanMode"].contains(tool)
    }
}

/// Turns Claude Code hook events into the list of things worth interrupting you for.
struct Alerts {
    /// How long you get to answer by yourself once Claude's app is in front.
    static let grace: TimeInterval = 60

    private(set) var waiting: [Alert] = []

    /// Anything blocked on you goes ahead of anything finished.
    func next(at now: Date = Date()) -> Alert? {
        let ready = waiting.filter { $0.showAfter <= now }
        return ready.first { $0.reason == .needsYou } ?? ready.first
    }

    mutating func remove(_ alert: Alert) { waiting.removeAll { $0 == alert } }

    mutating func dropDone() { waiting.removeAll { $0.reason == .done } }

    mutating func say(_ message: String, link: URL? = nil) { waiting.append(Alert(session: "", reason: .done, message: message, link: link)) }

    /// You are looking at the app now. Questions come back later if you leave them unanswered.
    mutating func opened(_ app: String?, now: Date = Date()) {
        guard let app else { return }
        waiting.removeAll { $0.home == app && !$0.canRemind }
        for i in waiting.indices where waiting[i].home == app { waiting[i].showAfter = now + Self.grace }
    }

    /// Clears commands you have already approved.
    mutating func removeStarted(children: (pid_t) -> [String]) {
        waiting.removeAll { alert in
            guard let claude = alert.claude, let command = alert.command else { return false }
            return Processes.isRunning(command, in: children(claude))
        }
    }

    /// Clears sessions that ended without saying so.
    mutating func removeDead(isAlive: (pid_t) -> Bool) {
        waiting.removeAll { alert in alert.claude.map { !isAlive($0) } ?? false }
    }

    mutating func handle(_ event: [String: Any], home: String?, thread: String? = nil, claude: pid_t? = nil, front: String?, now: Date = Date()) {
        guard let session = event["session_id"] as? String, let name = event["hook_event_name"] as? String else { return }
        let agent = event["agent_id"] as? String
        let tool = event["tool_name"] as? String
        let command = tool == "Bash" ? (event["tool_input"] as? [String: Any])?["command"] as? String : nil

        func isSame(_ alert: Alert) -> Bool {
            alert.session == session && alert.agent == agent && alert.tool == tool && alert.command == command
        }
        func add(_ reason: Tug.Reason, _ words: String) {
            waiting.removeAll { reason == .done ? $0.session == session : isSame($0) }
            let folder = ((event["cwd"] as? String ?? "") as NSString).lastPathComponent
            let project = folder.isEmpty ? "Claude" : Self.short(folder, 24)
            var alert = Alert(session: session, agent: agent, tool: tool, reason: reason, message: "\(project): \(words)",
                              home: home, thread: thread, claude: claude, command: command)
            if home != nil && home == front {
                guard alert.canRemind else { return }
                alert.showAfter = now + Self.grace
            }
            waiting.append(alert)
        }

        switch name {
        case "PermissionRequest":
            add(.needsYou, Self.request(tool ?? "", event["tool_input"] as? [String: Any] ?? [:]))
        case "PreToolUse" where tool == "AskUserQuestion":
            add(.needsYou, "I have a question")
        case "PostToolUse", "PostToolUseFailure":
            // Other tools can finish while this one still waits for you, so match the exact one.
            waiting.removeAll(where: isSame)
        case "PostToolBatch":
            // Claude moved on. This is the only sign that you said no.
            waiting.removeAll { $0.session == session && $0.agent == agent && $0.tool != nil }
        case "Stop":
            // With helpers still running Claude is only pausing. A leftover dev server doesn't count.
            let tasks = event["background_tasks"] as? [[String: Any]] ?? []
            if !tasks.contains(where: { ["subagent", "workflow"].contains($0["type"] as? String) }) { add(.done, "done!") }
        case "StopFailure":
            add(.needsYou, "I hit an error")
        case "UserPromptSubmit", "Interrupt", "SessionEnd":
            waiting.removeAll { $0.session == session }
        default: break
        }
    }

    /// Kept vague on purpose: full commands can hold secrets, and this is shown on screen.
    static func request(_ tool: String, _ input: [String: Any]) -> String {
        switch tool {
        case "Bash":
            return "can I run \(Command.summary(input["command"] as? String ?? ""))?"
        case "Edit", "Write", "NotebookEdit":
            let path = (input["file_path"] ?? input["notebook_path"]) as? String ?? "a file"
            return "can I edit \(short((path as NSString).lastPathComponent, 28))?"
        case "AskUserQuestion": return "I have a question"
        case "ExitPlanMode": return "my plan is ready"
        default: return "can I use \(short(tool.components(separatedBy: "__").last ?? tool, 28))?"
        }
    }

    private static func short(_ s: String, _ limit: Int) -> String { s.count > limit ? s.prefix(limit - 1) + "…" : s }
}
