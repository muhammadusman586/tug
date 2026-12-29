import Foundation

struct Alert: Equatable {
    var session: String
    var agent: String?
    var tool: String?
    var reason: Tug.Reason
    var message: String
    /// Bundle id of the app Claude is running in.
    var home: String?
}

/// Turns Claude Code hook events into the list of things worth interrupting you for.
struct Alerts {
    private(set) var waiting: [Alert] = []

    /// Anything blocked on you goes ahead of anything finished.
    var next: Alert? { waiting.first { $0.reason == .needsYou } ?? waiting.first }

    mutating func remove(_ alert: Alert) { waiting.removeAll { $0 == alert } }

    /// You are looking at the app now, so nothing from it needs announcing.
    mutating func opened(_ app: String?) {
        if let app { waiting.removeAll { $0.home == app } }
    }

    mutating func handle(_ event: [String: Any], home: String?, front: String?) {
        guard let session = event["session_id"] as? String, let name = event["hook_event_name"] as? String else { return }
        let agent = event["agent_id"] as? String
        let tool = event["tool_name"] as? String

        func add(_ reason: Tug.Reason, _ words: String) {
            waiting.removeAll { $0.session == session && ($0.agent == agent || reason == .done) }
            if home != nil && home == front { return }
            let folder = ((event["cwd"] as? String ?? "") as NSString).lastPathComponent
            let project = folder.isEmpty ? "Claude" : Self.short(folder, 24)
            waiting.append(Alert(session: session, agent: agent, tool: tool, reason: reason, message: "\(project): \(words)", home: home))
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
            let words = (input["command"] as? String ?? "").split(whereSeparator: \.isWhitespace).filter { !$0.contains("=") }
            guard let program = words.first else { return "can I run a command?" }
            let verb = words.dropFirst().first.map(String.init) ?? ""
            let plain = !verb.isEmpty && verb.count <= 12 && verb.allSatisfy { $0.isLetter || $0 == "-" }
            return "can I run \(short((String(program) as NSString).lastPathComponent, 20))\(plain ? " " + verb : "")?"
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
