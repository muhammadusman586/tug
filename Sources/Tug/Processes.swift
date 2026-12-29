import Foundation

/// What Claude has running. This is the only way to tell that you approved a command before it finishes.
struct Processes {
    var running: [(parent: pid_t, command: String)] = []

    static func now() -> Processes {
        let ps = Process(), pipe = Pipe()
        ps.executableURL = URL(fileURLWithPath: "/bin/ps")
        ps.arguments = ["-axww", "-o", "ppid=,args="]
        ps.standardOutput = pipe
        ps.standardError = FileHandle.nullDevice
        guard (try? ps.run()) != nil else { return Processes() }
        let text = String(decoding: pipe.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
        ps.waitUntilExit()
        return Processes(running: text.split(separator: "\n").compactMap { line in
            let parts = line.split(separator: " ", maxSplits: 1)
            return parts.count == 2 ? pid_t(parts[0]).map { ($0, String(parts[1])) } : nil
        })
    }

    /// Claude wraps commands in quotes and escapes, so compare only the letters and digits.
    func has(_ command: String, under parent: pid_t) -> Bool {
        let wanted = Self.plain(command)
        return !wanted.isEmpty && running.contains { $0.parent == parent && Self.plain($0.command).contains(wanted) }
    }

    private static func plain(_ s: String) -> String { String(s.unicodeScalars.filter(CharacterSet.alphanumerics.contains)) }
}
