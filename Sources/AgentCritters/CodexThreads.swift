import Foundation
import SQLite3

/// A Codex thread row from its state database.
struct CodexThread: Equatable {
    let id: String
    let cwd: String
    let name: String?
    let rolloutPath: String
    let createdAt: Date
    let updatedAt: Date
}

/// A running Codex TUI process.
struct CodexProcess: Equatable {
    let pid: Int32
    let ppid: Int32
    let parentName: String?
    let started: TimeInterval
    let cwd: String?
    let args: [String]
}

/// Finds running Codex sessions the way Rex's codex.lua adapter does, but from the process table instead of a pane.
final class CodexThreads {
    private let home: String
    private var db: (path: String?, checked: Date) = (nil, .distantPast)
    private var rollouts: [String: Rollout] = [:]
    /// What each agent from the last `agents` call is doing, by agent ID.
    private(set) var logs: [String: ActivityLog] = [:]

    /// What the rollout has said so far, and how far it has been read.
    struct Rollout: Equatable {
        var offset: UInt64 = 0
        var event: String?
        var tokens: Int?
        var log = ActivityLog()
    }

    init(home: String? = nil) {
        let env = ProcessInfo.processInfo.environment["CODEX_HOME"].flatMap { $0.isEmpty ? nil : $0 }
        self.home = home ?? env ?? FileManager.default.homeDirectoryForCurrentUser.path + "/.codex"
    }

    static let subcommands: Set<String> = [
        "app-server", "exec", "e", "mcp", "mcp-server", "login", "logout", "apply", "a", "sandbox", "debug",
        "completion", "cloud", "proto", "responses-api-proxy", "generate-ts", "help", "features",
    ]

    /// Interactive Codex processes: the program is `codex` and it isn't running a subcommand.
    static func isTUI(name: String, args: [String]) -> Bool {
        guard name.lowercased() == "codex" else { return false }
        guard args.count > 1 else { return true }
        return !subcommands.contains(args[1]) && !args.contains("--version") && !args.contains("--help")
    }

    static func processes(pids: [Int32] = Proc.all()) -> [CodexProcess] {
        pids.compactMap { pid in
            guard let info = Proc.info(pid), info.name.lowercased() == "codex",
                  let args = Proc.args(pid), isTUI(name: info.name, args: args)
            else { return nil }
            return CodexProcess(
                pid: pid, ppid: info.ppid, parentName: Proc.info(info.ppid)?.name,
                started: info.started, cwd: Proc.cwd(pid), args: args
            )
        }
    }

    /// With `work`, the rollouts' logs also carry what the village ledger counts.
    func agents(now: Date = Date(), processes: [CodexProcess]? = nil, work: Bool = false) -> [Agent] {
        let found = processes ?? Self.processes()
        logs = [:]
        guard !found.isEmpty else {
            rollouts = [:]
            return []
        }
        let database = path(now: now).flatMap(Self.open)
        defer { database.map { _ = sqlite3_close($0) } }
        var used: Set<String> = []
        defer { rollouts = rollouts.filter { used.contains($0.key) } }
        return found.map { process in
            let thread = database.flatMap { Self.thread(for: process, in: $0) }
            if let thread { used.insert(thread.rolloutPath) }
            let rollout = thread.flatMap { read($0, work: work) }
            let cwd = thread?.cwd ?? process.cwd
            let folder = ((cwd ?? "") as NSString).lastPathComponent
            // A Node wrapper's PID is what a terminal sees as its foreground program.
            let wrapper = process.parentName?.lowercased() == "node" ? process.ppid : nil
            let id = thread.map { "codex:" + $0.id } ?? "codex:pid:\(process.pid):\(Int(process.started))"
            logs[id] = rollout?.log
            return Agent(
                id: id,
                kind: .codex,
                state: thread.map { state(of: $0, rollout: rollout, now: now) } ?? .idle,
                title: thread?.name ?? "", folder: folder, pid: process.pid, parentPid: wrapper,
                contextTokens: rollout?.tokens, path: cwd
            )
        }
    }

    /// The newest `state_<n>.sqlite` in a folder listing.
    static func pickDB(_ names: [String]) -> String? {
        names.compactMap { name -> (String, Int)? in
            guard name.hasPrefix("state_"), name.hasSuffix(".sqlite"),
                  let n = Int(name.dropFirst(6).dropLast(7))
            else { return nil }
            return (name, n)
        }.max { $0.1 < $1.1 }?.0
    }

    /// The thread ID in a `codex resume <id>` command line.
    static func resumeID(_ args: [String]) -> String? {
        guard let at = args.firstIndex(of: "resume"), at + 1 < args.count else { return nil }
        let id = args[at + 1]
        let parts = id.split(separator: "-")
        let hex = id.allSatisfy { $0.isHexDigit || $0 == "-" }
        return parts.count == 5 && hex ? id : nil
    }

    /// The last turn event in the end of a rollout: task_started, task_complete or turn_aborted.
    static func lastTurnEvent(_ tail: Data) -> String? {
        let events = ["task_started", "task_complete", "turn_aborted"]
        return events
            .compactMap { event in tail.range(of: Data(#""payload":{"type":"\#(event)""#.utf8), options: .backwards).map { (event, $0.lowerBound) } }
            .max { $0.1 < $1.1 }?.0
    }

    static func state(event: String?, updatedAt: Date, now: Date) -> AgentState {
        switch event {
        case "task_started": return .working
        case "task_complete": return now.timeIntervalSince(updatedAt) < ClaudeSession.doneWindow ? .done : .idle
        default: return .idle
        }
    }

    /// The input of the last turn's model call, which is what's in its context; the running total counts every call.
    static func lastContextTokens(_ chunk: Data) -> Int? {
        let marker = Data(#""payload":{"type":"token_count""#.utf8)
        var before = chunk.endIndex
        while let hit = chunk.range(of: marker, options: .backwards, in: chunk.startIndex..<before) {
            let start = chunk[..<hit.lowerBound].lastIndex(of: UInt8(ascii: "\n")).map { $0 + 1 } ?? chunk.startIndex
            let end = chunk[hit.upperBound...].firstIndex(of: UInt8(ascii: "\n")) ?? chunk.endIndex
            if let json = try? JSONSerialization.jsonObject(with: chunk[start..<end]) as? [String: Any],
               let info = (json["payload"] as? [String: Any])?["info"] as? [String: Any],
               let last = info["last_token_usage"] as? [String: Any],
               let tokens = (last["input_tokens"] as? NSNumber)?.intValue {
                return tokens
            }
            before = hit.lowerBound
        }
        return nil
    }

    /// Reads the lines added since the last look, or the last 64KB of a rollout seen for the first time.
    static func advance(_ rollout: Rollout, path: String, size: UInt64, work: Bool = false) -> Rollout {
        var rollout = size < rollout.offset ? Rollout() : rollout
        rollout.log.events = []
        guard size > rollout.offset, let handle = FileHandle(forReadingAtPath: path) else { return rollout }
        defer { try? handle.close() }
        let from = max(rollout.offset, size > 65536 ? size - 65536 : 0)
        try? handle.seek(toOffset: from)
        guard let data = try? handle.read(upToCount: Int(size - from)),
              let end = data.lastIndex(of: UInt8(ascii: "\n"))
        else { return rollout }
        let chunk = data[data.startIndex...end]
        rollout.event = lastTurnEvent(chunk) ?? rollout.event
        rollout.tokens = lastContextTokens(chunk) ?? rollout.tokens
        ActivityParser.codex(chunk, into: &rollout.log, work: work)
        rollout.offset = from + UInt64(end - data.startIndex + 1)
        return rollout
    }

    private func read(_ thread: CodexThread, work: Bool) -> Rollout? {
        let path = thread.rolloutPath
        guard let size = (try? FileManager.default.attributesOfItem(atPath: path))?[.size] as? UInt64 else {
            rollouts[path] = nil
            return nil
        }
        let rollout = Self.advance(rollouts[path] ?? Rollout(), path: path, size: size, work: work)
        rollouts[path] = rollout
        return rollout
    }

    private func state(of thread: CodexThread, rollout: Rollout?, now: Date) -> AgentState {
        guard let rollout else { return .idle }
        let modified = (try? FileManager.default.attributesOfItem(atPath: thread.rolloutPath))?[.modificationDate] as? Date ?? thread.updatedAt
        return Self.state(event: rollout.event, updatedAt: max(modified, thread.updatedAt), now: now)
    }

    private func path(now: Date) -> String? {
        if db.path == nil, now.timeIntervalSince(db.checked) >= 60 {
            let names = (try? FileManager.default.contentsOfDirectory(atPath: home)) ?? []
            db = (Self.pickDB(names).map { home + "/" + $0 }, now)
        }
        if let path = db.path, !FileManager.default.fileExists(atPath: path) {
            db = (nil, .distantPast)
            return self.path(now: now)
        }
        return db.path
    }

    /// Opens read-only; a WAL database nobody has open has no -shm to share, so fall back to reading it as immutable.
    static func open(_ path: String) -> OpaquePointer? {
        let url = URL(fileURLWithPath: path).absoluteString
        for uri in [url + "?mode=ro", url + "?immutable=1"] {
            var handle: OpaquePointer?
            if sqlite3_open_v2(uri, &handle, SQLITE_OPEN_READONLY | SQLITE_OPEN_URI, nil) == SQLITE_OK,
               sqlite3_exec(handle, "select 1 from threads limit 1", nil, nil, nil) == SQLITE_OK {
                sqlite3_busy_timeout(handle, 200)
                return handle
            }
            sqlite3_close(handle)
        }
        return nil
    }

    private static let topLevel = """
    select id, cwd, name, rollout_path, created_at, updated_at from threads
    where archived = 0 and source not like '{%' and source <> 'exec' and coalesce(originator, '') <> 'codex_exec'
    """

    /// The thread named by `codex resume <id>`, else the only thread in its folder created since it started.
    static func thread(for process: CodexProcess, in db: OpaquePointer) -> CodexThread? {
        if let id = resumeID(process.args),
           let row = query(db, topLevel + " and id = ?1 limit 1", [.text(id)]).first {
            return row
        }
        guard let cwd = process.cwd else { return nil }
        let rows = query(db, topLevel + " and cwd = ?1 and created_at >= ?2 order by updated_at desc limit 2",
                         [.text(cwd), .int(Int64(process.started) - 5)])
        // Two could be this one's or another's started in the same folder, so don't guess.
        return rows.count == 1 ? rows[0] : nil
    }

    enum Value { case text(String), int(Int64) }

    static func query(_ db: OpaquePointer, _ sql: String, _ values: [Value]) -> [CodexThread] {
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &statement, nil) == SQLITE_OK else { return [] }
        defer { sqlite3_finalize(statement) }
        let transient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)
        for (i, value) in values.enumerated() {
            switch value {
            case .text(let s): sqlite3_bind_text(statement, Int32(i + 1), s, -1, transient)
            case .int(let n): sqlite3_bind_int64(statement, Int32(i + 1), n)
            }
        }
        func text(_ column: Int32) -> String? {
            sqlite3_column_text(statement, column).map { String(cString: $0) }
        }
        var out: [CodexThread] = []
        while sqlite3_step(statement) == SQLITE_ROW {
            guard let id = text(0), let cwd = text(1), let rollout = text(3) else { continue }
            let name = text(2).flatMap { $0.isEmpty ? nil : $0 }
            out.append(CodexThread(
                id: id, cwd: cwd, name: name, rolloutPath: rollout,
                createdAt: Date(timeIntervalSince1970: TimeInterval(sqlite3_column_int64(statement, 4))),
                updatedAt: Date(timeIntervalSince1970: TimeInterval(sqlite3_column_int64(statement, 5)))
            ))
        }
        return out
    }
}
