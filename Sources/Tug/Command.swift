import Foundation

/// Names a shell command in a few words, without showing anything that could be a secret.
enum Command {
    /// "git push", or "npm test and 2 more".
    static func summary(_ command: String) -> String {
        let parts = split(command).map(program).filter { !$0.isEmpty && !setup.contains($0[0]) }
        let real = parts.filter { !filters.contains($0[0]) }
        guard let main = real.first ?? parts.first else { return "a command" }
        let extra = real.count - 1
        return name(main) + (extra > 0 ? " and \(extra) more" : "")
    }

    private static let setup: Set = ["cd", "pushd", "popd", "export", "unset", "set", "source", ".", "local", "read", "wait", "true",
                                     "for", "case", "esac", "done", "fi", "}", "[", "[[", "test"]
    private static let filters: Set = ["echo", "printf", "cat", "head", "tail", "grep", "sort", "uniq", "wc", "cut", "tr", "sleep"]
    private static let wrappers: Set = ["do", "then", "else", "elif", "if", "while", "until", "time", "exec", "command", "env", "nohup", "!", "{"]
    /// Tools whose second word is an action. For anything else it could be a password.
    private static let withVerbs: Set = ["git", "gh", "npm", "pnpm", "yarn", "bun", "deno", "docker", "kubectl", "cargo", "go", "swift", "brew",
                                         "pip", "pip3", "uv", "make", "terraform", "vercel", "railway", "supabase", "prisma"]

    private static func program(_ words: [String]) -> [String] {
        Array(words.drop { $0.contains("=") || wrappers.contains($0) })
    }

    private static func name(_ words: [String]) -> String {
        if words[0] == "sudo" {
            let rest = Array(words.dropFirst())
            return rest.first.map { $0.hasPrefix("-") } ?? true ? "sudo" : "sudo " + name(rest)
        }
        let tool = (words[0] as NSString).lastPathComponent
        guard !tool.isEmpty, tool.count <= 24, tool.allSatisfy({ $0.isLetter || $0.isNumber || "._+-".contains($0) }) else { return "a command" }
        guard withVerbs.contains(tool) else { return tool }
        // A word straight after an option may be that option's value.
        for (before, word) in zip(words, words.dropFirst()) where !word.hasPrefix("-") && !before.hasPrefix("-") {
            if word.count <= 14, word.allSatisfy({ $0.isLetter || $0 == "-" }) { return "\(tool) \(word)" }
        }
        return tool
    }

    /// Splits at `&&`, `||`, `;`, `|`, newlines and brackets, leaving quoted text alone. Stops at a heredoc, whose body is data.
    private static func split(_ text: String) -> [[String]] {
        var parts: [[String]] = [], words: [String] = [], word = ""
        var quote: Character?, comment = false
        func endWord() { if !word.isEmpty { words.append(word); word = "" } }
        func endPart() { endWord(); if !words.isEmpty { parts.append(words); words = [] } }
        let all = Array(text)
        var i = 0
        while i < all.count {
            let c = all[i], next = i + 1 < all.count ? all[i + 1] : " "
            i += 1
            if comment { if c.isNewline { comment = false; endPart() }; continue }
            if let q = quote {
                if c == q { quote = nil } else if c == "\\" && q == "\"" { word.append(next); i += 1 } else { word.append(c) }
                continue
            }
            switch c {
            case "'", "\"": quote = c
            case "\\": if !next.isNewline { word.append(next) }; i += 1
            case "#" where word.isEmpty: comment = true
            case "<" where next == "<": endPart(); return parts
            case "&" where word.hasSuffix(">") || next == ">": word.append(c) // 2>&1
            case ";", "|", "&", "(", ")", "`": endPart()
            case _ where c.isNewline: endPart()
            case _ where c.isWhitespace: endWord()
            default: word.append(c)
            }
        }
        endPart()
        return parts
    }
}
