import Foundation

enum ActivityMode: String { case off, rules, model, auto }
enum ActivityModel: String { case same, claude, codex }

/// One thing an agent did, as its transcript or rollout records it.
enum ActivityStep: Equatable {
    case tool(id: String, name: String, input: [String: String])
    case command(String)
    case files([String])
    case search(String)
    case commentary(String)
}

/// Work the village ledger counts, with when it happened. Paths stay in RAM.
struct WorkEvent: Equatable {
    enum Kind: Equatable { case edit, read, command, test(passed: Bool), commit, compaction, subagent }

    var kind: Kind
    var at: Date
    var paths: [String] = []
}

/// A tool call still waiting for its result: a command, and whether it runs tests or commits, or a subagent.
enum PendingTool: Equatable {
    case command(test: Bool, commit: Bool)
    case subagent
}

/// A phrase for the activity line, and whether it says what the step is for rather than just which tool ran.
struct ActivityPhrase: Equatable {
    var text: String
    var described: Bool
}

/// What a transcript or rollout says the agent is up to, kept current as lines arrive.
struct ActivityLog: Equatable {
    static let maxSteps = 8

    var prompt: String?
    var turnStart: Date?
    var steps: [String] = []
    var note: String?
    var latest: ActivityStep?
    var latestDone = false
    /// Village mode only: work found in the latest read, for the ledger to take.
    var events: [WorkEvent] = []
    /// Village mode only: tool calls with no result yet, by tool or call ID.
    var pending: [String: PendingTool] = [:]
    var sawCompactBoundary = false

    var commandRunning: Bool { pending.values.contains { if case .command = $0 { true } else { false } } }
    var subagents: Int { pending.values.filter { $0 == .subagent }.count }

    mutating func userPrompt(_ text: String, at time: Date?) {
        prompt = text
        turnStart = time ?? turnStart
        steps = []
        note = nil
        latest = nil
        latestDone = false
        pending = [:]
    }

    mutating func start(_ id: String, _ tool: PendingTool) {
        guard !id.isEmpty else { return }
        if pending.count >= 64 { pending = [:] }
        pending[id] = tool
    }

    mutating func work(_ kind: WorkEvent.Kind, at time: Date?, paths: [String] = []) {
        guard let time else { return }
        events.append(WorkEvent(kind: kind, at: time, paths: paths))
    }

    mutating func record(_ step: ActivityStep) {
        latest = step
        latestDone = false
        if case .commentary(let text) = step {
            note = text
            return
        }
        steps.append(ActivityDigest.line(step))
        if steps.count > Self.maxSteps { steps.removeFirst(steps.count - Self.maxSteps) }
    }

    mutating func finished(_ toolID: String) {
        if case .tool(let id, _, _) = latest, id == toolID { latestDone = true }
    }
}

/// Turns tool calls, commands and notes into short phrases. Pure string in, string out.
enum ActivityRules {
    static let stopwords: Set<String> = [
        "and", "to", "the", "for", "of", "on", "a", "an", "with", "in", "from", "into", "at", "is", "or", "by", "then", "so",
        "every", "some", "any", "its", "their", "this", "that", "these", "those", "my", "your", "our",
        "as", "about", "over", "via", "per", "than", "but", "are", "was", "be",
    ]
    private static let verbs = ["Read": "Reading", "Edit": "Editing", "Write": "Writing", "MultiEdit": "Editing", "NotebookEdit": "Editing"]
    private static let subcommands: Set<String> = [
        "git", "swift", "npm", "pnpm", "yarn", "bundle", "cargo", "go", "make", "docker", "gh", "rex", "mise",
        "xcodebuild", "kubectl", "terraform", "rails", "uv",
    ]
    private static let quiet: Set<String> = [
        "cd", "export", "eval", "set", "source", ".", "sleep", "echo", "printf", "true", "time", "env", "exec",
    ]
    private static let textTools: Set<String> = ["cat", "sed", "grep", "rg", "head", "tail", "ls", "find", "awk", "wc", "sort", "jq", "nl"]
    private static let scripts: Set<String> = ["perl", "python3", "python", "node", "ruby", "bash", "sh", "zsh", "for", "while", "if"]

    /// At most `words` words and about 7 characters a word, cut at a word boundary, without a trailing "and" or comma.
    static func trim(_ text: String, words: Int) -> String {
        let limit = max(words, 1)
        let chars = max(limit * 7, 14)
        var out: [String] = []
        for word in text.split(whereSeparator: \.isWhitespace).prefix(limit) {
            let next = out.isEmpty ? word.count : out.joined(separator: " ").count + 1 + word.count
            if !out.isEmpty && next > chars { break }
            out.append(String(word))
        }
        if out.count == 1, out[0].count > chars { out[0] = shorten(out[0], to: chars) }
        while let last = out.last {
            let stripped = last.trimmingCharacters(in: CharacterSet(charactersIn: ".,;:!?…-—–\"'`()[]"))
            if stripped.isEmpty || (out.count > 1 && stopwords.contains(stripped.lowercased())) {
                out.removeLast()
            } else {
                out[out.count - 1] = stripped
                break
            }
        }
        return out.joined(separator: " ")
    }

    private static func shorten(_ text: String, to chars: Int) -> String {
        guard text.count > chars else { return text }
        let tail = max(chars / 3, 4)
        return String(text.prefix(chars - tail - 1)) + "…" + String(text.suffix(tail))
    }

    /// A file's name, with the middle of a very long one cut out.
    static func fileName(_ path: String) -> String {
        let name = (path.hasSuffix("/") ? String(path.dropLast()) : path).split(separator: "/").last.map(String.init) ?? path
        return shorten(name, to: 24)
    }

    /// The first real program in a shell command, such as "Running git merge"; text tools and scripts are lumped together.
    static func command(_ command: String) -> String {
        let parts = command
            .replacingOccurrences(of: "&&", with: "\n")
            .replacingOccurrences(of: "||", with: "\n")
            .split(whereSeparator: { $0 == "\n" || $0 == ";" || $0 == "|" })
        for part in parts {
            let tokens = part.split(whereSeparator: \.isWhitespace).map(String.init).filter { !isAssignment($0) }
            guard let first = tokens.first, !quiet.contains(first),
                  !["$", "#", "(", "{"].contains(where: first.hasPrefix)
            else { continue }
            let program = (first as NSString).lastPathComponent
            if textTools.contains(program) { return "Inspecting files" }
            if scripts.contains(program) { return "Running a script" }
            if subcommands.contains(program), tokens.count > 1, !tokens[1].hasPrefix("-") {
                if ["pnpm", "npm", "yarn", "bundle", "uv"].contains(program), ["exec", "run", "x"].contains(tokens[1]), tokens.count > 2 {
                    return "Running \(program) \(tokens[2])"
                }
                return "Running \(program) \(tokens[1])"
            }
            return "Running \(program)"
        }
        return "Running a command"
    }

    private static func isAssignment(_ token: String) -> Bool {
        guard let eq = token.firstIndex(of: "="), eq != token.startIndex else { return false }
        let name = token[..<eq]
        return name.first.map { $0.isLetter || $0 == "_" } == true && name.allSatisfy { $0.isLetter || $0.isNumber || $0 == "_" }
    }

    /// A Claude Code tool call as a phrase.
    static func tool(_ name: String, input: [String: String], words: Int) -> ActivityPhrase {
        func described(_ text: String) -> ActivityPhrase { ActivityPhrase(text: text, described: true) }
        func generic(_ text: String) -> ActivityPhrase { ActivityPhrase(text: text, described: false) }
        func some(_ key: String, _ n: Int) -> String { trim(input[key] ?? "", words: n) }
        switch name {
        case "Bash":
            if let d = input["description"], !d.isEmpty { return described(trim(d, words: words)) }
            return generic(command(input["command"] ?? ""))
        case _ where verbs[name] != nil:
            let file = fileName(input["file_path"] ?? input["notebook_path"] ?? "")
            return ActivityPhrase(text: "\(verbs[name]!) \(file)", described: name != "Read")
        case "Grep", "Glob": return generic("Searching " + some("pattern", 3))
        case "WebSearch": return described("Searching " + some("query", max(words - 1, 1)))
        case "WebFetch":
            let host = (input["url"] ?? "").replacingOccurrences(of: #"^https?://(www\.)?"#, with: "", options: .regularExpression)
            return generic("Reading " + (host.split(separator: "/").first.map(String.init) ?? "a page"))
        case "Agent", "Task": return described("Agent: " + some("description", max(words - 1, 1)))
        case "AskUserQuestion": return described("Asking you a question")
        case "Skill": return generic("Using skill " + (input["skill"] ?? "").split(separator: ":").last.map(String.init).orEmpty)
        case "Monitor": return described("Waiting on " + (input["description"].map { trim($0, words: max(words - 2, 1)) } ?? "a task"))
        case "Artifact": return generic("Publishing an artifact")
        case "ToolSearch": return generic("Loading tools")
        default:
            if name.hasPrefix("mcp__") {
                let parts = name.components(separatedBy: "__")
                let server = (parts.count > 1 ? parts[1] : name)
                    .replacingOccurrences(of: "claude_ai_", with: "")
                    .replacingOccurrences(of: "plugin_", with: "")
                    .split(separator: "_").first.map(String.init) ?? name
                if ["chrome", "playwright", "camofox"].contains(where: server.contains) { return generic("Using the browser") }
                return generic("Using \(server)")
            }
            return generic("Using \(name)")
        }
    }

    /// The first sentence of a Codex progress note, with "I'll" or "I'm" dropped: "Compare the branch diff".
    static func commentary(_ text: String, words: Int) -> String {
        let flat = text.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        var sentence = flat
        if let end = flat.range(of: #"[.!?:](\s|$)"#, options: .regularExpression) {
            sentence = String(flat[..<end.lowerBound])
        }
        let normal = sentence.replacingOccurrences(of: "’", with: "'")
        for lead in ["I'll ", "I'm ", "I've ", "I will ", "I am ", "Now I'll ", "Next I'll ", "Next, I'll "] where normal.hasPrefix(lead) {
            sentence = String(normal.dropFirst(lead.count))
            break
        }
        let trimmed = trim(sentence, words: words)
        return trimmed.prefix(1).uppercased() + trimmed.dropFirst()
    }

    /// What the latest step says, as a phrase for a working agent.
    static func phrase(_ log: ActivityLog?, words: Int) -> ActivityPhrase? {
        guard let latest = log?.latest else { return nil }
        switch latest {
        case .tool(_, let name, let input): return tool(name, input: input, words: words)
        case .command(let cmd): return ActivityPhrase(text: command(cmd), described: false)
        case .files(let paths):
            let first = paths.first.map(fileName) ?? "files"
            return ActivityPhrase(text: "Editing " + (paths.count > 1 ? "\(first) +\(paths.count - 1)" : first), described: true)
        case .search(let query): return ActivityPhrase(text: "Searching " + trim(query, words: max(words - 1, 1)), described: true)
        case .commentary(let text):
            let phrase = commentary(text, words: words)
            return phrase.isEmpty ? nil : ActivityPhrase(text: phrase, described: true)
        }
    }

    /// What a blocked agent is waiting for. Always from rules, as it's instant and a model adds nothing.
    static func blocked(_ log: ActivityLog?, kind: String?, words: Int) -> String {
        if kind == "question" { return "Asking you a question" }
        if case .tool(_, "AskUserQuestion", _)? = log?.latest { return "Asking you a question" }
        if let log, case .tool? = log.latest, !log.latestDone, let phrase = phrase(log, words: words) {
            return "Needs OK: " + phrase.text
        }
        return "Waiting on you"
    }

    /// A model's reply cleaned up for the line: one line, no quotes or full stop, at most `words` words.
    static func cleanModel(_ reply: String, words: Int) -> String? {
        let line = reply.split(whereSeparator: \.isNewline).first.map(String.init) ?? ""
        let text = trim(line.trimmingCharacters(in: CharacterSet(charactersIn: " \"'“”*`")), words: words)
        return text.isEmpty ? nil : text
    }
}

/// Keeps a rules phrase up long enough to read: at least 10 s, and a described one over a generic one for up to a minute.
struct ActivityHold: Equatable {
    static let minimum: TimeInterval = 10
    static let preferDescribed: TimeInterval = 60

    private(set) var phrase: ActivityPhrase?
    private(set) var since = Date.distantPast

    mutating func offer(_ next: ActivityPhrase?, now: Date) -> String? {
        guard let next else { return phrase?.text }
        guard let current = phrase, current.text != next.text else {
            if phrase == nil { since = now }
            phrase = next
            return next.text
        }
        let age = now.timeIntervalSince(since)
        if age < Self.minimum || (current.described && !next.described && age < Self.preferDescribed) {
            return current.text
        }
        phrase = next
        since = now
        return next.text
    }
}

/// The small text excerpt a model gets: the task, the last few steps and the latest note.
enum ActivityDigest {
    static func clip(_ text: String, _ n: Int) -> String {
        let flat = text.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        return flat.count <= n ? flat : String(flat.prefix(n - 1)) + "…"
    }

    static func line(_ step: ActivityStep) -> String {
        switch step {
        case .tool(_, let name, let input):
            if name == "Bash" { return "Bash: \(input["description"] ?? "") $ \(clip(input["command"] ?? "", 90))" }
            for key in ["file_path", "notebook_path"] {
                if let path = input[key] { return "\(name) \(ActivityRules.fileName(path))" }
            }
            for key in ["description", "pattern", "query", "url", "skill", "prompt"] {
                if let value = input[key] { return "\(name): \(clip(value, 90))" }
            }
            return name
        case .command(let cmd): return "Command: $ \(clip(cmd, 90))"
        case .files(let paths): return "Edit " + paths.prefix(3).map(ActivityRules.fileName).joined(separator: ", ")
        case .search(let query): return "Web search: \(clip(query, 90))"
        case .commentary(let text): return "Note: \(clip(text, 90))"
        }
    }

    static func text(title: String, log: ActivityLog) -> String {
        var out = ["Session title: \(title)", "User asked: \(clip(log.prompt ?? "", 400))", "Recent tool calls, oldest first:"]
        out += log.steps.map { " - " + $0 }
        if let note = log.note { out.append("Latest assistant note: \(clip(note, 300))") }
        return String(out.joined(separator: "\n").prefix(2000))
    }
}

/// Reads the lines a Claude Code transcript or Codex rollout adds into an `ActivityLog`.
enum ActivityParser {
    /// Only the end of a big first read matters for what's happening now.
    static let window = 256 * 1024
    private static let inputKeys = ["description", "command", "file_path", "notebook_path", "pattern", "query", "url", "skill", "prompt"]
    nonisolated(unsafe) private static let isoFractional: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f
    }()
    nonisolated(unsafe) private static let isoPlain = ISO8601DateFormatter()

    static func date(_ value: Any?) -> Date? {
        guard let text = value as? String else { return nil }
        return isoFractional.date(from: text) ?? isoPlain.date(from: text)
    }

    private static func lines(_ chunk: Data) -> [Data] {
        let start = chunk.count > window ? chunk.index(chunk.endIndex, offsetBy: -window) : chunk.startIndex
        return chunk[start...].split(separator: UInt8(ascii: "\n"), omittingEmptySubsequences: true).map { Data($0) }
    }

    private static func has(_ line: Data, _ marker: String) -> Bool {
        line.range(of: Data(marker.utf8)) != nil
    }

    private static func json(_ line: Data) -> [String: Any]? {
        try? JSONSerialization.jsonObject(with: line) as? [String: Any]
    }

    private static func realPrompt(_ text: String) -> String? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty || trimmed.hasPrefix("<") ? nil : trimmed
    }

    /// Claude Code: main-thread tool calls and their results, real user prompts and assistant notes; with `work`, also what the ledger counts.
    static func claude(_ chunk: Data, into log: inout ActivityLog, work: Bool = false) {
        for line in lines(chunk) {
            if has(line, #""isSidechain":true"#) { continue }
            if has(line, #""type":"last-prompt""#) {
                if log.prompt == nil, let text = (json(line)?["lastPrompt"] as? String).flatMap(realPrompt) { log.prompt = text }
            } else if has(line, #""type":"user""#) {
                if has(line, #""tool_result""#) {
                    let ids = toolResultIDs(line)
                    for id in ids { log.finished(id) }
                    if work { results(ids, line: line, into: &log) }
                    continue
                }
                guard let row = json(line), row["type"] as? String == "user", row["isMeta"] as? Bool != true,
                      let message = row["message"] as? [String: Any]
                else { continue }
                var text: String?
                if let s = message["content"] as? String {
                    text = realPrompt(s)
                } else if let items = message["content"] as? [[String: Any]] {
                    text = items.compactMap { $0["type"] as? String == "text" ? ($0["text"] as? String).flatMap(realPrompt) : nil }.last
                }
                if let text { log.userPrompt(text, at: date(row["timestamp"])) }
            } else if has(line, #""type":"assistant""#), has(line, #""tool_use""#) || has(line, #""type":"text""#) {
                guard let row = json(line), row["type"] as? String == "assistant",
                      let items = (row["message"] as? [String: Any])?["content"] as? [[String: Any]]
                else { continue }
                for item in items {
                    switch item["type"] as? String {
                    case "tool_use":
                        guard let name = item["name"] as? String else { continue }
                        let raw = item["input"] as? [String: Any] ?? [:]
                        var input: [String: String] = [:]
                        for key in inputKeys { if let v = raw[key] as? String { input[key] = String(v.prefix(400)) } }
                        let id = item["id"] as? String ?? ""
                        log.record(.tool(id: id, name: name, input: input))
                        if work { tool(name, id: id, input: raw, at: date(row["timestamp"]), into: &log) }
                    case "text":
                        if let text = item["text"] as? String, !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                            log.note = String(text.prefix(1000))
                        }
                    default: continue
                    }
                }
            } else if work, has(line, #""subtype":"compact_boundary""#), let row = json(line), row["type"] as? String == "system" {
                log.sawCompactBoundary = true
                log.work(.compaction, at: date(row["timestamp"]))
            }
        }
    }

    private static func tool(_ name: String, id: String, input: [String: Any], at time: Date?, into log: inout ActivityLog) {
        switch name {
        case "Edit", "Write", "MultiEdit", "NotebookEdit":
            let path = input["file_path"] as? String ?? input["notebook_path"] as? String
            log.work(.edit, at: time, paths: path.map { [$0] } ?? [])
        case "Read", "Grep", "Glob", "WebSearch", "WebFetch":
            log.work(.read, at: time)
        case "Bash":
            let command = input["command"] as? String ?? ""
            log.start(id, .command(test: WorkRules.isTest(command), commit: WorkRules.isCommit(command)))
            log.work(.command, at: time)
        case "Agent", "Task":
            log.start(id, .subagent)
            log.work(.subagent, at: time)
        default: break
        }
    }

    /// Test runs and commits need `is_error`, so only their results get parsed.
    private static func results(_ ids: [String], line: Data, into log: inout ActivityLog) {
        var outcomes: [(test: Bool, commit: Bool, id: String)] = []
        for id in ids {
            if case .command(let test, let commit)? = log.pending.removeValue(forKey: id), test || commit {
                outcomes.append((test, commit, id))
            } else {
                log.pending[id] = nil
            }
        }
        guard !outcomes.isEmpty, let row = json(line),
              let items = (row["message"] as? [String: Any])?["content"] as? [[String: Any]]
        else { return }
        let time = date(row["timestamp"])
        for outcome in outcomes {
            let item = items.first { $0["tool_use_id"] as? String == outcome.id }
            let failed = item?["is_error"] as? Bool ?? false
            if outcome.test { log.work(.test(passed: !failed), at: time) }
            if outcome.commit && !failed { log.work(.commit, at: time) }
        }
    }

    private static func toolResultIDs(_ line: Data) -> [String] {
        let marker = Data(#""tool_use_id":""#.utf8)
        var ids: [String] = []
        var from = line.startIndex
        while let hit = line.range(of: marker, in: from..<line.endIndex) {
            guard let end = line[hit.upperBound...].firstIndex(of: UInt8(ascii: "\"")) else { break }
            ids.append(String(decoding: line[hit.upperBound..<end], as: UTF8.self))
            from = end
        }
        return ids
    }

    /// Codex: completed commands, file changes and web searches, user messages and commentary; with `work`, also what the ledger counts.
    static func codex(_ chunk: Data, into log: inout ActivityLog, work: Bool = false) {
        for line in lines(chunk) {
            if work, has(line, #""type":"custom_tool_call""#) || has(line, #""type":"custom_tool_call_output""#) {
                calls(line, into: &log)
                continue
            }
            guard has(line, #""item_completed""#),
                  has(line, #""type":"CommandExecution""#) || has(line, #""type":"FileChange""#) || has(line, #""type":"UserMessage""#)
                    || has(line, #""type":"AgentMessage""#) || has(line, #""type":"Extension""#)
                    || (work && has(line, #""type":"ContextCompaction""#)),
                  let row = json(line), let payload = row["payload"] as? [String: Any],
                  let item = payload["item"] as? [String: Any]
            else { continue }
            let time = date(row["timestamp"])
            switch item["type"] as? String {
            case "CommandExecution":
                let command = (item["command"] as? [String])?.last ?? item["command"] as? String
                if let command { log.record(.command(String(command.prefix(400)))) }
                if work, let command {
                    log.work(.command, at: time)
                    let code = (item["exit_code"] as? NSNumber)?.intValue
                    let passed = code.map { $0 == 0 } ?? (item["status"] as? String == "completed")
                    if WorkRules.isTest(command) { log.work(.test(passed: passed), at: time) }
                    if passed && WorkRules.isCommit(command) { log.work(.commit, at: time) }
                }
            case "FileChange":
                var paths: [String] = []
                if let changes = item["changes"] as? [String: Any] {
                    paths = changes.keys.sorted()
                } else if let changes = item["changes"] as? [[String: Any]] {
                    paths = changes.compactMap { $0["path"] as? String }
                }
                log.record(.files(paths))
                if work { log.work(.edit, at: time, paths: paths) }
            case "Extension":
                if let query = item["query"] as? String { log.record(.search(String(query.prefix(200)))) }
                if work { log.work(.read, at: time) }
            case "ContextCompaction":
                log.work(.compaction, at: time)
            case "UserMessage":
                let items = item["content"] as? [[String: Any]] ?? []
                if let text = items.compactMap({ ($0["text"] as? String).flatMap(realPrompt) }).last {
                    log.userPrompt(text, at: time)
                }
            case "AgentMessage":
                guard item["phase"] as? String == "commentary" else { continue }
                let text = (item["content"] as? [[String: Any]] ?? []).compactMap { $0["text"] as? String }.joined(separator: " ")
                if !text.isEmpty { log.record(.commentary(String(text.prefix(1000)))) }
            default: continue
            }
        }
    }

    /// A Codex `exec` call starts a command and its output ends it; read by substring, as outputs can be big.
    private static func calls(_ line: Data, into log: inout ActivityLog) {
        let marker = Data(#""call_id":""#.utf8)
        guard let hit = line.range(of: marker),
              let end = line[hit.upperBound...].firstIndex(of: UInt8(ascii: "\""))
        else { return }
        let id = String(decoding: line[hit.upperBound..<end], as: UTF8.self)
        if has(line, #""type":"custom_tool_call_output""#) {
            log.pending[id] = nil
        } else if has(line, #""name":"exec""#) {
            log.start(id, .command(test: false, commit: false))
        }
    }
}

private extension Optional where Wrapped == String {
    var orEmpty: String { self ?? "" }
}

/// Picks each agent's activity line from the rules and, when enabled, the model summaries.
final class ActivityTracker {
    private var holds: [String: ActivityHold] = [:]
    private var shown: [String: String] = [:]
    private let summarizer: ActivitySummarizer?

    init(summarizer: ActivitySummarizer? = ActivitySummarizer()) {
        self.summarizer = summarizer
    }

    func apply(_ agents: [Agent], logs: [String: ActivityLog], settings: Settings, now: Date) -> [Agent] {
        let ids = Set(agents.map(\.id))
        holds = holds.filter { ids.contains($0.key) }
        shown = shown.filter { ids.contains($0.key) }
        summarizer?.keep(ids)
        guard settings.activity != .off else { return agents }
        return agents.map { agent in
            var agent = agent
            agent.activity = line(for: agent, log: logs[agent.id], settings: settings, now: now)
            return agent
        }
    }

    private func line(for agent: Agent, log: ActivityLog?, settings: Settings, now: Date) -> String? {
        let words = settings.activityWords
        switch agent.state {
        case .idle:
            shown[agent.id] = nil
            return nil
        case .done, .error:
            return shown[agent.id]
        case .blocked(let kind):
            return ActivityRules.blocked(log, kind: kind, words: words)
        case .working:
            var hold = holds[agent.id] ?? ActivityHold()
            let rules = hold.offer(ActivityRules.phrase(log, words: words), now: now)
            holds[agent.id] = hold
            var text = rules
            if settings.activity != .rules, let log, let summarizer {
                let digest = ActivityDigest.text(title: agent.title, log: log)
                let available = summarizer.request(id: agent.id, kind: agent.kind, digest: digest,
                                                   turnStart: log.turnStart, now: now, settings: settings)
                let entry = summarizer.entry(agent.id)
                if settings.activity == .auto {
                    let current = entry?.at.map { at in log.turnStart.map { at >= $0 } ?? true } ?? false
                    text = (current ? entry?.phrase : nil) ?? rules
                } else {
                    let fallback = !available || entry?.failedAt != nil
                    text = entry?.phrase ?? (fallback ? rules : nil)
                }
            }
            if let text { shown[agent.id] = text }
            return text
        }
    }
}
