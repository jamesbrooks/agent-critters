import Foundation

/// Tells test runs and commits apart from other shell commands, by the command text alone.
enum WorkRules {
    private static let quoted = try! NSRegularExpression(pattern: #""(?:[^"\\]|\\.)*"|'[^']*'"#)
    private static let test = try! NSRegularExpression(pattern: [
        #"\bswift\s+test\b"#,
        #"\b(npm|pnpm|yarn)\s+(run\s+)?test\b"#,
        #"\bnpx\s+(vitest|jest)\b"#,
        #"\bpytest\b"#,
        #"\bgo\s+test\b"#,
        #"\bcargo\s+test\b"#,
        #"\brspec\b"#,
        #"\bbundle\s+exec\s+rake\b"#,
        #"\brails\s+test\b"#,
        #"\bmix\s+test\b"#,
        #"\bxcodebuild\b[^;&|]*\stest\b"#,
        #"\bmake\s+test\b"#,
        #"(^|[\s/;&|(])scripts/test[\w.-]*\.sh\b"#,
    ].joined(separator: "|"))
    private static let commit = try! NSRegularExpression(pattern: #"\bgit\s+(-C\s+\S+\s+)?commit\b"#)

    /// The command with quoted strings emptied, so a commit message that mentions tests doesn't count.
    static func bare(_ command: String) -> String {
        let range = NSRange(command.startIndex..., in: command)
        return quoted.stringByReplacingMatches(in: command, range: range, withTemplate: "''")
    }

    static func isTest(_ command: String) -> Bool {
        matches(test, bare(command))
    }

    static func isCommit(_ command: String) -> Bool {
        let text = bare(command)
        return matches(commit, text) && !text.contains("--dry-run")
    }

    private static func matches(_ regex: NSRegularExpression, _ text: String) -> Bool {
        regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)) != nil
    }
}
