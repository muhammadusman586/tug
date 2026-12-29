import Foundation
import JavaScriptCore

/// The link to Claude Code: a small script it runs on each event, and the folder that script writes to.
enum Hooks {
    static let folder = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support/Tug")
    static let inbox = folder.appendingPathComponent("inbox")
    static let pid = folder.appendingPathComponent("pid")
    static let script = folder.appendingPathComponent("hook")

    static var settings: URL {
        let dir = ProcessInfo.processInfo.environment["CLAUDE_CONFIG_DIR"].map { URL(fileURLWithPath: $0) }
            ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".claude")
        return dir.appendingPathComponent("settings.json").resolvingSymlinksInPath()
    }

    // First line is Claude's process id, the app it runs in and the T3 Code thread. The rest is the event. Always exits 0, so it can never block Claude.
    private static let scriptText = """
    #!/bin/sh
    # Passes Claude Code events to Tug. Does nothing when Tug is not running.
    d="$HOME/Library/Application Support/Tug"
    kill -0 "$(cat "$d/pid" 2>/dev/null)" 2>/dev/null || exit 0
    umask 077
    f="$d/inbox/$$"
    { printf '%s %s %s\\n' "$PPID" "${__CFBundleIdentifier:--}" "${T3CODE_THREAD_ID:--}"; cat; } > "$f" 2>/dev/null && mv "$f" "$f.json" 2>/dev/null
    exit 0

    """

    static func prepare() throws {
        let files = FileManager.default
        try files.createDirectory(at: inbox, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        for old in try files.contentsOfDirectory(at: inbox, includingPropertiesForKeys: nil) { try files.removeItem(at: old) }
        try scriptText.write(to: script, atomically: true, encoding: .utf8)
        try files.setAttributes([.posixPermissions: 0o700], ofItemAtPath: script.path)
    }

    static var connected: Bool {
        (try? String(contentsOf: settings, encoding: .utf8))?.contains("/Tug/hook") ?? false
    }

    static func setConnected(_ on: Bool) throws {
        let files = FileManager.default, url = settings
        try files.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        let exists = files.fileExists(atPath: url.path)
        let old = exists ? try String(contentsOf: url, encoding: .utf8) : "{}"
        let new = try edit(old, connect: on)
        guard new != old else { return }
        var mode: Any = 0o600
        if exists {
            mode = try files.attributesOfItem(atPath: url.path)[.posixPermissions] ?? mode
            let stamp = Int(Date().timeIntervalSince1970 * 1000)
            try files.copyItem(at: url, to: url.deletingLastPathComponent().appendingPathComponent("settings.json.before-tug-\(stamp)"))
        }
        try new.write(to: url, atomically: true, encoding: .utf8)
        try files.setAttributes([.posixPermissions: mode], ofItemAtPath: url.path)
    }

    /// Adds or removes only Tug's entries. JavaScript does it because it keeps your keys in order; JSONSerialization does not.
    static func edit(_ json: String, connect: Bool) throws -> String {
        let js = JSContext()!
        let result = js.evaluateScript("""
        (function (text, command, connect) {
          const s = JSON.parse(text.trim() || '{}');
          if (typeof s !== 'object' || s === null || Array.isArray(s)) throw new Error('settings is not an object');
          const hooks = s.hooks || {}, before = JSON.stringify(s), wanted = {};
          const isMine = group => (group.hooks || []).some(h => (h.command || '').includes('/Tug/hook'));
          for (const event of connect ? ['UserPromptSubmit', 'PermissionRequest', 'PreToolUse', 'PostToolUse', 'PostToolUseFailure',
                                         'PostToolBatch', 'Stop', 'StopFailure', 'Interrupt', 'SessionEnd'] : []) {
            const group = { hooks: [{ type: 'command', command, timeout: 5 }] };
            wanted[event] = event === 'PreToolUse' ? { matcher: 'AskUserQuestion', ...group } : group;
          }
          for (const event of Object.keys(hooks)) {
            const had = hooks[event].length;
            hooks[event] = hooks[event].filter(group => !isMine(group) || JSON.stringify(group) === JSON.stringify(wanted[event]));
            if (had && !hooks[event].length) delete hooks[event];
          }
          for (const event of Object.keys(wanted)) {
            if (!(hooks[event] || []).some(isMine)) (hooks[event] = hooks[event] || []).push(wanted[event]);
          }
          if (Object.keys(hooks).length) s.hooks = hooks; else delete s.hooks;
          if (JSON.stringify(s) === before) return text;
          return JSON.stringify(s, null, 2) + '\\n';
        })
        """)?.call(withArguments: [json, "\"\(script.path)\"", connect])
        if let error = js.exception { throw NSError(domain: "Tug", code: 1, userInfo: [NSLocalizedDescriptionKey: "Could not read your Claude settings, so nothing was changed. \(error)"]) }
        return result!.toString()
    }
}
