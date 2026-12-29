import Foundation

struct Alert: Equatable {
    var session: String
    var agent: String?
    var tool: String?
    var reason: Tug.Reason
    var message: String
    /// Bundle id of the app Claude is running in.
    var home: String?
    /// The Claude process, and the full command it wants to run. Never shown.
    var claude: pid_t?
    var command: String?
}

/// Turns Claude Code hook events into the list of things worth interrupting you for.
struct Alerts {
    private(set) var waiting: [Alert] = []

    /// Anything blocked on you goes ahead of anything finished.
    var next: Alert? { waiting.first { $0.reason == .needsYou } ?? waiting.first }

    mutating func remove(_ alert: Alert) { waiting.removeAll { $0 == alert } }

    mutating func dropDone() { waiting.removeAll { $0.reason == .done } }

    /// You are looking at the app now, so nothing from it needs announcing.
    mutating func opened(_ app: String?) {
        if let app { waiting.removeAll { $0.home == app } }
    }

    /// Clears commands you have already approved.
    mutating func check(_ processes: Processes) {
        waiting.removeAll { alert in
            guard let claude = alert.claude, let command = alert.command else { return false }
            return processes.has(command, under: claude)
        }
    }

    /// Clears sessions that ended without saying so.
    mutating func removeDead(isAlive: (pid_t) -> Bool) {
        waiting.removeAll { alert in alert.claude.map { !isAlive($0) } ?? false }
    }

    mutating func handle(_ event: [String: Any], home: String?, claude: pid_t? = nil, front: String?) {
        guard let session = event["session_id"] as? String, let name = event["hook_event_name"] as? String else { return }
        let agent = event["agent_id"] as? String
        let tool = event["tool_name"] as? String

        func add(_ reason: Tug.Reason, _ words: String) {
            waiting.removeAll { $0.session == session && ($0.agent == agent || reason == .done) }
            if home != nil && home == front { return }
            let folder = ((event["cwd"] as? String ?? "") as NSString).lastPathComponent
            let project = folder.isEmpty ? "Claude" : Self.short(folder, 24)
            let command = name == "PermissionRequest" && tool == "Bash" ? (event["tool_input"] as? [String: Any])?["command"] as? String : nil
            waiting.append(Alert(session: session, agent: agent, tool: tool, reason: reason, message: "\(project): \(words)",
                                 home: home, claude: claude, command: command))
        }

        switch name {
        case "PermissionRequest":
            add(.needsYou, Self.request(tool ?? "", event["tool_input"] as? [String: Any] ?? [:]))
        case "PreToolUse" where tool == "AskUserQuestion":
            add(.needsYou, "I have a question")
        case "PostToolUse", "PostToolUseFailure":
            // Other tools can finish while this one still waits for you, so match the exact one.
            waiting.removeAll { $0.session == session && $0.agent == agent && $0.tool == tool && $0.reason == .needsYou }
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
