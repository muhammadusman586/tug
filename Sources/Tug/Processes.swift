import Foundation

/// What Claude has running. This is the only way to tell that you approved a command before it finishes.
enum Processes {
    /// The arguments of each direct child, joined into one line.
    static func children(of parent: pid_t) -> [String] {
        var pids = [pid_t](repeating: 0, count: 512)
        let count = proc_listchildpids(parent, &pids, Int32(pids.count * MemoryLayout<pid_t>.size))
        return pids.prefix(max(0, Int(count))).compactMap(arguments)
    }

    private static func arguments(of pid: pid_t) -> String? {
        var query = [CTL_KERN, KERN_PROCARGS2, pid], size = 0
        guard sysctl(&query, 3, nil, &size, nil, 0) == 0, size > 4 else { return nil }
        var bytes = [UInt8](repeating: 0, count: size)
        guard sysctl(&query, 3, &bytes, &size, nil, 0) == 0, size > 4 else { return nil }
        // The layout is: argument count, program path, padding, arguments, environment.
        let count = bytes.withUnsafeBytes { Int($0.load(as: Int32.self)) }
        let strings = bytes[4..<size].split(separator: 0, maxSplits: count + 1)
        return strings.dropFirst().prefix(count).map { String(decoding: $0, as: UTF8.self) }.joined(separator: " ")
    }

    /// Claude wraps commands in quotes and escapes, so compare only the letters and digits.
    static func isRunning(_ command: String, in children: [String]) -> Bool {
        let wanted = plain(command)
        return !wanted.isEmpty && children.contains { plain($0).contains(wanted) }
    }

    private static func plain(_ s: String) -> String { String(String.UnicodeScalarView(s.unicodeScalars.filter(CharacterSet.alphanumerics.contains))) }
}
