import Foundation

enum SummaryCLI: String, CaseIterable { case claude, codex }

/// Runs one model summary. Calls `done` once, on any thread, with the reply or nil.
protocol SummaryRunner: AnyObject {
    var installed: Set<SummaryCLI> { get }
    func summarize(_ cli: SummaryCLI, digest: String, words: Int, done: @escaping @Sendable (String?) -> Void)
}

/// Asks a small model for a task-level phrase now and then, without ever blocking the poll: results land in a cache.
final class ActivitySummarizer: @unchecked Sendable {
    struct Entry: Equatable {
        var phrase: String?
        /// When the run behind `phrase` started, to tell it apart from an earlier turn's.
        var at: Date?
        var digestHash: Int?
        var lastRun: Date?
        var failedAt: Date?
        var running = false
    }

    static let settle: TimeInterval = 20
    static let backoff: TimeInterval = 5 * 60
    static let maxRunning = 2

    private let runner: SummaryRunner
    private let clock: () -> Date
    private let lock = NSLock()
    private var entries: [String: Entry] = [:]
    private var running = 0

    init(runner: SummaryRunner = ProcessSummaryRunner(), clock: @escaping () -> Date = Date.init) {
        self.runner = runner
        self.clock = clock
    }

    /// `same` uses the agent's own provider, or the other one when its own CLI isn't installed.
    static func cli(for kind: AgentKind, choice: ActivityModel, installed: Set<SummaryCLI>) -> SummaryCLI? {
        let order: [SummaryCLI]
        switch choice {
        case .claude: order = [.claude]
        case .codex: order = [.codex]
        case .same:
            switch kind {
            case .claude: order = [.claude, .codex]
            case .codex: order = [.codex, .claude]
            default: order = []
            }
        }
        return order.first(where: installed.contains)
    }

    /// A turn's first run waits 20 s for something to read; later ones wait `interval` and need the digest to have changed.
    static func due(_ entry: Entry, turnStart: Date?, digestHash: Int, now: Date, interval: TimeInterval) -> Bool {
        if entry.running { return false }
        if let failed = entry.failedAt, now.timeIntervalSince(failed) < backoff { return false }
        if let turnStart, now.timeIntervalSince(turnStart) < settle { return false }
        if entry.digestHash == digestHash { return false }
        guard let last = entry.lastRun else { return true }
        if let turnStart, last < turnStart { return true }
        return now.timeIntervalSince(last) >= interval
    }

    /// Starts a run for a working agent when one is due. False when there's no model to ask.
    @discardableResult
    func request(id: String, kind: AgentKind, digest: String, turnStart: Date?, now: Date, settings: Settings) -> Bool {
        guard let cli = Self.cli(for: kind, choice: settings.activityModel, installed: runner.installed) else { return false }
        let hash = digest.hashValue
        lock.lock()
        var entry = entries[id] ?? Entry()
        guard running < Self.maxRunning,
              Self.due(entry, turnStart: turnStart, digestHash: hash, now: now, interval: settings.activityInterval)
        else {
            lock.unlock()
            return true
        }
        entry.running = true
        entry.lastRun = now
        entry.digestHash = hash
        entries[id] = entry
        running += 1
        lock.unlock()

        runner.summarize(cli, digest: digest, words: settings.activityWords) { [self] reply in
            let phrase = reply.flatMap { ActivityRules.cleanModel($0, words: settings.activityWords) }
            lock.lock()
            defer { lock.unlock() }
            running -= 1
            guard var entry = entries[id] else { return }
            entry.running = false
            if let phrase {
                entry.phrase = phrase
                entry.at = now
                entry.failedAt = nil
            } else {
                entry.failedAt = clock()
                entry.digestHash = nil
            }
            entries[id] = entry
        }
        return true
    }

    func entry(_ id: String) -> Entry? {
        lock.lock()
        defer { lock.unlock() }
        return entries[id]
    }

    /// Forgets agents that have gone.
    func keep(_ ids: Set<String>) {
        lock.lock()
        defer { lock.unlock() }
        entries = entries.filter { ids.contains($0.key) || $0.value.running }
    }
}

/// Runs `claude -p` or `codex exec` with no tools, hooks, MCP servers or saved session, and a 20 s limit.
final class ProcessSummaryRunner: SummaryRunner {
    static let timeout: TimeInterval = 20
    static let codexModel = "gpt-6-luna"

    let paths: [SummaryCLI: String]
    var installed: Set<SummaryCLI> { Set(paths.keys) }
    private let workDir: URL
    private let queue = DispatchQueue(label: "agent-critters.summaries", qos: .utility, attributes: .concurrent)

    init(paths: [SummaryCLI: String]? = nil) {
        self.paths = paths ?? Self.find()
        let caches = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSTemporaryDirectory())
        workDir = caches.appendingPathComponent("net.jamesbrooks.agent-critters/activity")
    }

    /// Finds the CLIs the way `RexSource` finds rex, since launchd's PATH has no `~/.local/bin`.
    static func find(env: [String: String] = ProcessInfo.processInfo.environment,
                     home: String = FileManager.default.homeDirectoryForCurrentUser.path,
                     isExecutable: (String) -> Bool = FileManager.default.isExecutableFile(atPath:)) -> [SummaryCLI: String] {
        let candidates: [SummaryCLI: (env: String, paths: [String])] = [
            .claude: ("CLAUDE_BIN", [home + "/.local/bin/claude", home + "/.claude/local/claude", "/opt/homebrew/bin/claude", "/usr/local/bin/claude"]),
            .codex: ("CODEX_BIN", [home + "/.local/bin/codex", "/opt/homebrew/bin/codex", "/usr/local/bin/codex"]),
        ]
        var out: [SummaryCLI: String] = [:]
        for (cli, c) in candidates {
            let list = env[c.env].flatMap { $0.isEmpty ? nil : [$0] } ?? c.paths
            if let hit = list.first(where: isExecutable) { out[cli] = hit }
        }
        return out
    }

    static func prompt(words: Int) -> String {
        let range = words <= 2 ? "2" : "2 to \(words)"
        return "You label a coding agent's progress for a tiny status line. From the activity below, say what the agent is doing right now in \(range) words, like \"Fixing flaky login tests\", \"Writing CI config\" or \"Reviewing PR feedback\". Name the task, not the tool: avoid words like Bash, command, tool, file path. Reply with only the phrase, no quotes or full stop."
    }

    static func claudeArguments(prompt: String) -> [String] {
        ["-p", "--model", "haiku", "--effort", "low", "--no-session-persistence", "--tools", "", "--setting-sources", "",
         "--strict-mcp-config", "--disable-slash-commands", "--system-prompt", prompt, "--output-format", "json"]
    }

    static func codexArguments(prompt: String, instructions: String, output: String) -> [String] {
        ["exec", "--ephemeral", "--skip-git-repo-check", "--ignore-user-config", "--ignore-rules", "-s", "read-only",
         "-m", codexModel, "-c", #"model_reasoning_effort="low""#, "-c", "model_instructions_file=\"\(instructions)\"",
         "-c", #"web_search="disabled""#, "-o", output, prompt]
    }

    /// The phrase in `claude -p --output-format json` output: one result object, or an array of events ending in one.
    static func claudeReply(_ data: Data) -> String? {
        let parsed = try? JSONSerialization.jsonObject(with: data)
        let events = parsed as? [[String: Any]] ?? (parsed as? [String: Any]).map { [$0] } ?? []
        guard let result = events.last(where: { $0["type"] as? String == "result" }), result["is_error"] as? Bool != true
        else { return nil }
        return result["result"] as? String
    }

    func summarize(_ cli: SummaryCLI, digest: String, words: Int, done: @escaping @Sendable (String?) -> Void) {
        guard let binary = paths[cli] else { return done(nil) }
        queue.async { [workDir] in
            try? FileManager.default.createDirectory(at: workDir, withIntermediateDirectories: true)
            let prompt = Self.prompt(words: words)
            switch cli {
            case .claude:
                let out = Self.run(binary, Self.claudeArguments(prompt: prompt), input: digest, in: workDir)
                done(out.flatMap(Self.claudeReply))
            case .codex:
                let instructions = workDir.appendingPathComponent("instructions-\(words).md")
                let output = workDir.appendingPathComponent("codex-\(UUID().uuidString).txt")
                defer { try? FileManager.default.removeItem(at: output) }
                try? Data(prompt.utf8).write(to: instructions)
                let args = Self.codexArguments(prompt: prompt, instructions: instructions.path, output: output.path)
                guard Self.run(binary, args, input: digest, in: workDir) != nil else { return done(nil) }
                done((try? String(contentsOf: output, encoding: .utf8)))
            }
        }
    }

    /// Stdout of a successful run, or nil when it failed or took too long.
    private static func run(_ binary: String, _ args: [String], input: String, in dir: URL) -> Data? {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: binary)
        process.arguments = args
        process.currentDirectoryURL = dir
        var env = ProcessInfo.processInfo.environment
        for key in ["CLAUDECODE", "CLAUDE_CODE_ENTRYPOINT", "CLAUDE_CODE_SSE_PORT"] { env[key] = nil }
        let binDir = (binary as NSString).deletingLastPathComponent
        env["PATH"] = [binDir, "/opt/homebrew/bin", "/usr/local/bin", env["PATH"] ?? "/usr/bin:/bin:/usr/sbin:/sbin"].joined(separator: ":")
        process.environment = env
        let stdin = Pipe()
        let stdout = Pipe()
        process.standardInput = stdin
        process.standardOutput = stdout
        process.standardError = FileHandle.nullDevice
        do { try process.run() } catch { return nil }
        let timer = DispatchWorkItem { if process.isRunning { process.terminate() } }
        DispatchQueue.global().asyncAfter(deadline: .now() + timeout, execute: timer)
        try? stdin.fileHandleForWriting.write(contentsOf: Data(input.utf8))
        try? stdin.fileHandleForWriting.close()
        let data = stdout.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        timer.cancel()
        return process.terminationReason == .exit && process.terminationStatus == 0 ? data : nil
    }
}
