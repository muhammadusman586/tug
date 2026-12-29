import AppKit

/// Where a Claude session lives, down to the tab or thread when that can be found.
struct Place: Equatable {
    var app: String
    var thread: String?
    var tty: String?

    func open() {
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: app) else { return }
        if let link = threadLink(environment: Self.t3Environment) {
            NSWorkspace.shared.open([link], withApplicationAt: url, configuration: NSWorkspace.OpenConfiguration())
            return
        }
        NSWorkspace.shared.openApplication(at: url, configuration: NSWorkspace.OpenConfiguration()) { _, _ in
            guard let tty, let script = Self.tabScripts[app] else { return }
            // Runs outside Tug because macOS may stop here to ask you for permission.
            let osascript = Process()
            osascript.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
            osascript.arguments = ["-e", script, tty]
            osascript.standardError = FileHandle.nullDevice
            try? osascript.run()
        }
    }

    func threadLink(environment: String?) -> URL? {
        guard app.hasPrefix("com.t3tools."), let thread, let environment else { return nil }
        let safe = { (id: String) in !id.isEmpty && id.allSatisfy { $0.isASCII && ($0.isLetter || $0.isNumber || "-_".contains($0)) } }
        return safe(thread) && safe(environment) ? URL(string: "t3code://threads/\(environment)/\(thread)") : nil
    }

    private static var t3Environment: String? {
        let file = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".t3/userdata/environment-id")
        return (try? String(contentsOf: file, encoding: .utf8))?.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    static let tabScripts = [
        "com.apple.Terminal": """
        on run argv
            tell application id "com.apple.Terminal"
                repeat with w in windows
                    repeat with t in tabs of w
                        -- a finished tab keeps its old tty, so skip those with nothing running
                        if tty of t is item 1 of argv and (count of processes of t) > 0 then
                            set selected of t to true
                            set index of w to 1
                            activate -- Terminal ignores the new order without this
                            return
                        end if
                    end repeat
                end repeat
            end tell
        end run
        """,
        "com.googlecode.iterm2": """
        on run argv
            tell application id "com.googlecode.iterm2"
                repeat with w in windows
                    repeat with t in tabs of w
                        repeat with s in sessions of t
                            if tty of s is item 1 of argv then
                                select w
                                select t
                                select s
                                activate
                                return
                            end if
                        end repeat
                    end repeat
                end repeat
            end tell
        end run
        """,
    ]
}
