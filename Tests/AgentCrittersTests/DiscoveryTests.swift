import Foundation
import SQLite3
import Testing
@testable import AgentCritters

private func tempDir() throws -> URL {
    let url = FileManager.default.temporaryDirectory.appendingPathComponent("agent-critters-\(UUID().uuidString)")
    try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
    return url
}

private func write(_ text: String, to url: URL) throws {
    try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
    try Data(text.utf8).write(to: url)
}

private func append(_ text: String, to url: URL) throws {
    let handle = try FileHandle(forWritingTo: url)
    try handle.seekToEnd()
    try handle.write(contentsOf: Data(text.utf8))
    try handle.close()
}

private func sessionJSON(pid: Int32, id: String, cwd: String, status: String, updated: Double,
                         name: String = "app-a1", nameSource: String = "derived",
                         procStart: String = "Tue Dec  1 00:06:06 2026") -> String {
    """
    {"pid":\(pid),"sessionId":"\(id)","cwd":"\(cwd)","startedAt":1796083595982,"procStart":"\(procStart)",
     "name":"\(name)","nameSource":"\(nameSource)","status":"\(status)","updatedAt":\(updated),"statusUpdatedAt":\(updated)}
    """
}

@Suite struct ClaudeSessionTests {
    let now = Date(timeIntervalSince1970: 1_796_083_600)

    @Test func parsesASessionFile() throws {
        let json = sessionJSON(pid: 40819, id: "abc", cwd: "/Users/me/app", status: "busy", updated: 1_796_083_596_867)
        let session = try #require(ClaudeSession.parse(Data(json.utf8)))
        #expect(session.pid == 40819)
        #expect(session.sessionId == "abc")
        #expect(session.folder == "app")
        #expect(session.status == "busy")
        #expect(session.procStart == Date(timeIntervalSince1970: 1_796_083_566))
        #expect(session.givenName == nil)
        #expect(ClaudeSession.parse(Data("{\"pid\":1}".utf8)) == nil)
        #expect(ClaudeSession.parse(Data("nope".utf8)) == nil)
    }

    @Test func keepsANameTheUserGave() throws {
        let json = sessionJSON(pid: 1, id: "a", cwd: "/x", status: "idle", updated: 0, name: "Auth fix", nameSource: "user")
        #expect(try #require(ClaudeSession.parse(Data(json.utf8))).givenName == "Auth fix")
    }

    @Test func mapsStatuses() {
        let recent = now.addingTimeInterval(-60)
        let old = now.addingTimeInterval(-3600)
        #expect(ClaudeSession.state(status: "busy", updatedAt: old, now: now) == .working)
        #expect(ClaudeSession.state(status: "shell", updatedAt: old, now: now) == .working)
        #expect(ClaudeSession.state(status: "waiting", updatedAt: old, now: now) == .blocked(nil))
        #expect(ClaudeSession.state(status: "idle", updatedAt: recent, now: now) == .done)
        #expect(ClaudeSession.state(status: "idle", updatedAt: old, now: now) == .idle)
        #expect(ClaudeSession.state(status: "idle", updatedAt: nil, now: now) == .idle)
        #expect(ClaudeSession.state(status: "new-thing", updatedAt: recent, now: now) == .idle)
    }

    @Test func rejectsAReusedPid() throws {
        let json = sessionJSON(pid: 7, id: "a", cwd: "/x", status: "busy", updated: 0)
        let session = try #require(ClaudeSession.parse(Data(json.utf8)))
        let start = session.procStart!.timeIntervalSince1970
        #expect(session.isOwned(by: Proc.Info(pid: 7, ppid: 1, name: "claude", started: start + 0.4)))
        #expect(!session.isOwned(by: Proc.Info(pid: 7, ppid: 1, name: "zsh", started: start + 600)))
    }

    @Test func namesProjectFoldersLikeClaudeCode() {
        #expect(ClaudeSessions.projectDir(for: "/Users/me/my_app.v2") == "-Users-me-my-app-v2")
        #expect(ClaudeSessions.projectDir(for: "/private/tmp/claude-501/-Users-me/x") == "-private-tmp-claude-501--Users-me-x")
    }

    @Test func findsLiveSessionsWithTranscriptReader() throws {
        let dir = try tempDir()
        defer { try? FileManager.default.removeItem(at: dir) }
        let start = ClaudeSession.parseProcStart("Tue Dec  1 00:06:06 2026")!.timeIntervalSince1970
        let updated = now.addingTimeInterval(-30).timeIntervalSince1970 * 1000
        try write(sessionJSON(pid: 100, id: "s-live", cwd: "/Users/me/app", status: "idle", updated: updated),
                  to: dir.appendingPathComponent("sessions/100.json"))
        try write(sessionJSON(pid: 200, id: "s-dead", cwd: "/Users/me/app", status: "busy", updated: updated),
                  to: dir.appendingPathComponent("sessions/200.json"))
        try write(sessionJSON(pid: 300, id: "s-reused", cwd: "/Users/me/app", status: "busy", updated: updated),
                  to: dir.appendingPathComponent("sessions/300.json"))
        try write("""
        {"type":"user","message":"hi"}
        {"type":"ai-title","aiTitle":"First guess","sessionId":"s-live"}
        {"type":"ai-title","aiTitle":"Fix the login page","sessionId":"s-live"}

        """, to: dir.appendingPathComponent("projects/-Users-me-app/s-live.jsonl"))

        let processes: [Int32: Proc.Info] = [
            100: Proc.Info(pid: 100, ppid: 1, name: "claude", started: start),
            300: Proc.Info(pid: 300, ppid: 1, name: "vim", started: start + 900),
        ]
        let source = ClaudeSessions(configDirs: [dir.path])
        let agents = source.agents(now: now) { processes[$0] }
        #expect(agents == [Agent(id: "claude:s-live", kind: .claude, state: .done, title: "Fix the login page", folder: "app", pid: 100, path: "/Users/me/app")])
        #expect(agents[0].detail == "Claude · app")
    }

    @Test func fallsBackToTheFolderWithoutATranscript() throws {
        let dir = try tempDir()
        defer { try? FileManager.default.removeItem(at: dir) }
        try write(sessionJSON(pid: 5, id: "s", cwd: "/Users/me/api", status: "busy", updated: 0),
                  to: dir.appendingPathComponent("sessions/5.json"))
        let start = ClaudeSession.parseProcStart("Tue Dec  1 00:06:06 2026")!.timeIntervalSince1970
        let agents = ClaudeSessions(configDirs: [dir.path]).agents(now: now) { Proc.Info(pid: $0, ppid: 1, name: "claude", started: start) }
        #expect(agents.map(\.title) == ["api"])
    }
}

@Suite struct TranscriptTitleTests {
    @Test func readsOnlyNewLinesAndPrefersCustomTitles() throws {
        let dir = try tempDir()
        defer { try? FileManager.default.removeItem(at: dir) }
        let file = dir.appendingPathComponent("t.jsonl")
        try write("{\"type\":\"ai-title\",\"aiTitle\":\"One\"}\n{\"type\":\"user\",\"message\":\"partial", to: file)
        let titles = TranscriptReader()
        #expect(titles.read(file.path)?.title == "One")

        try append("\"}\n{\"type\":\"ai-title\",\"aiTitle\":\"Two\"}\n", to: file)
        #expect(titles.read(file.path)?.title == "Two")

        try append("{\"type\":\"custom-title\",\"customTitle\":\"Mine\"}\n{\"type\":\"ai-title\",\"aiTitle\":\"Three\"}\n", to: file)
        #expect(titles.read(file.path)?.title == "Mine")
    }

    @Test func startsAgainWhenAFileShrinks() throws {
        let dir = try tempDir()
        defer { try? FileManager.default.removeItem(at: dir) }
        let file = dir.appendingPathComponent("t.jsonl")
        try write("{\"type\":\"ai-title\",\"aiTitle\":\"A long first title\"}\n", to: file)
        let titles = TranscriptReader()
        #expect(titles.read(file.path)?.title == "A long first title")
        try write("{\"type\":\"ai-title\",\"aiTitle\":\"B\"}\n", to: file)
        #expect(titles.read(file.path)?.title == "B")
        #expect(titles.read(dir.appendingPathComponent("missing.jsonl").path) == nil)
    }
}

@Suite struct CodexTests {
    let now = Date(timeIntervalSince1970: 1_796_083_600)

    @Test func picksTheNewestStateDatabase() {
        #expect(CodexThreads.pickDB(["state_4.sqlite", "state_12.sqlite", "logs_20.sqlite", "state_x.sqlite"]) == "state_12.sqlite")
        #expect(CodexThreads.pickDB(["config.toml"]) == nil)
    }

    @Test func readsResumeIds() {
        #expect(CodexThreads.resumeID(["codex", "resume", "01a20ff7-ea82-7e40-8294-5a38ffd79f5b"]) == "01a20ff7-ea82-7e40-8294-5a38ffd79f5b")
        #expect(CodexThreads.resumeID(["codex", "resume", "--last"]) == nil)
        #expect(CodexThreads.resumeID(["codex"]) == nil)
    }

    @Test func tellsTuisFromSubcommands() {
        #expect(CodexThreads.isTUI(name: "codex", args: ["codex"]))
        #expect(CodexThreads.isTUI(name: "codex", args: ["codex", "Fix the tests"]))
        #expect(CodexThreads.isTUI(name: "codex", args: ["codex", "resume", "abc"]))
        #expect(!CodexThreads.isTUI(name: "codex", args: ["codex", "app-server", "--listen", "unix://"]))
        #expect(!CodexThreads.isTUI(name: "codex", args: ["codex", "exec", "x"]))
        #expect(!CodexThreads.isTUI(name: "codex-code-mode-host", args: ["codex-code-mode-host"]))
    }

    @Test func readsTheLastTurnEvent() {
        let tail = """
        {"type":"event_msg","payload":{"type":"task_started"}}
        {"type":"event_msg","payload":{"type":"task_complete"}}
        {"type":"event_msg","payload":{"type":"task_started"}}
        {"type":"event_msg","payload":{"type":"token_count"}}
        """
        #expect(CodexThreads.lastTurnEvent(Data(tail.utf8)) == "task_started")
        #expect(CodexThreads.lastTurnEvent(Data("{}".utf8)) == nil)
        #expect(CodexThreads.state(event: "task_started", updatedAt: .distantPast, now: now) == .working)
        #expect(CodexThreads.state(event: "task_complete", updatedAt: now.addingTimeInterval(-60), now: now) == .done)
        #expect(CodexThreads.state(event: "task_complete", updatedAt: now.addingTimeInterval(-3600), now: now) == .idle)
        #expect(CodexThreads.state(event: "turn_aborted", updatedAt: now, now: now) == .idle)
    }

    private func makeState(in dir: URL, rollout: URL) throws {
        var db: OpaquePointer?
        #expect(sqlite3_open(dir.appendingPathComponent("state_5.sqlite").path, &db) == SQLITE_OK)
        defer { sqlite3_close(db) }
        let sql = """
        pragma journal_mode = wal;
        create table threads (id text primary key, rollout_path text, created_at integer, updated_at integer,
          source text, cwd text, name text, archived integer default 0, originator text);
        insert into threads values ('11111111-1111-1111-1111-111111111111', '\(rollout.path)', 1000, 2000, 'cli', '/Users/me/api', 'Speed up search', 0, 'codex-tui');
        insert into threads values ('22222222-2222-2222-2222-222222222222', '\(rollout.path)', 5000, 5100, 'cli', '/Users/me/web', 'Web thread', 0, 'codex-tui');
        insert into threads values ('33333333-3333-3333-3333-333333333333', '\(rollout.path)', 5000, 5100, 'exec', '/Users/me/web', 'An exec run', 0, 'codex_exec');
        insert into threads values ('44444444-4444-4444-4444-444444444444', '\(rollout.path)', 5000, 5100, '{"subagent":1}', '/Users/me/web', 'A subagent', 0, 'codex-tui');
        """
        #expect(sqlite3_exec(db, sql, nil, nil, nil) == SQLITE_OK)
    }

    @Test func findsThreadsForRunningProcesses() throws {
        let dir = try tempDir()
        defer { try? FileManager.default.removeItem(at: dir) }
        let rollout = dir.appendingPathComponent("rollout.jsonl")
        try write("{\"type\":\"event_msg\",\"payload\":{\"type\":\"task_started\"}}\n", to: rollout)
        try makeState(in: dir, rollout: rollout)

        let processes = [
            CodexProcess(pid: 10, ppid: 9, parentName: "node", started: 4990, cwd: "/Users/me/web", args: ["codex"]),
            CodexProcess(pid: 20, ppid: 1, parentName: "zsh", started: 100, cwd: "/Users/me/elsewhere",
                         args: ["codex", "resume", "11111111-1111-1111-1111-111111111111"]),
            CodexProcess(pid: 30, ppid: 1, parentName: "zsh", started: 9000, cwd: "/Users/me/web", args: ["codex"]),
        ]
        let agents = CodexThreads(home: dir.path).agents(now: now, processes: processes)
        #expect(agents.map(\.id) == [
            "codex:22222222-2222-2222-2222-222222222222",
            "codex:11111111-1111-1111-1111-111111111111",
            "codex:pid:30:9000",
        ])
        #expect(agents.map(\.title) == ["Web thread", "Speed up search", "web"])
        #expect(agents.map(\.state) == [.working, .working, .idle])
        #expect(agents[0].parentPid == 9)
        #expect(agents[1].parentPid == nil)
        #expect(agents[1].detail == "Codex · api")
    }

    @Test func noStateDatabaseStillListsTheProcess() throws {
        let dir = try tempDir()
        defer { try? FileManager.default.removeItem(at: dir) }
        let process = CodexProcess(pid: 10, ppid: 1, parentName: "zsh", started: 50, cwd: "/Users/me/web", args: ["codex"])
        let agents = CodexThreads(home: dir.path).agents(now: now, processes: [process])
        #expect(agents.map(\.id) == ["codex:pid:10:50"])
    }
}

@Suite struct MergeTests {
    let claude = Agent(id: "claude:s1", kind: .claude, state: .working, title: "Fix login", folder: "app", pid: 100)
    let codex = Agent(id: "codex:t1", kind: .codex, state: .done, title: "Search", folder: "api", pid: 200, parentPid: 199)

    @Test func withoutRexItIsTheProcessList() {
        #expect(AgentSource.merge([claude, codex], rex: []) == [claude, codex])
        #expect(claude.detail == "Claude · app")
    }

    @Test func rexFillsInMatchingAgentsAndAddsTheRest() {
        let rows = [
            RexRow(id: "block:a", pid: 100, kind: .claude, cwd: "/Users/me/app", title: "Fix login page",
                   state: "blocked", blockedKind: "permission", session: "tidal"),
            RexRow(id: "block:b", pid: 199, kind: .codex, cwd: "/Users/me/api", title: "Codex", session: "tidal"),
            RexRow(id: "block:c", pid: 300, kind: .pi, cwd: "/Users/me/docs", title: "Write docs", state: "working", session: "calm"),
            RexRow(id: "block:d", pid: 400, kind: nil, cwd: "/Users/me", title: "~"),
        ]
        let merged = AgentSource.merge([claude, codex], rex: rows)
        #expect(merged.map(\.id) == ["claude:s1", "codex:t1", "block:c"])
        #expect(merged[0].title == "Fix login page")
        #expect(merged[0].state == .blocked("permission"))
        #expect(merged[0].detail == "Claude · app · tidal")
        #expect(merged[1].title == "Search")
        #expect(merged[1].state == .done)
        #expect(merged[1].detail == "Codex · api · tidal")
        #expect(merged[2].detail == "Pi · docs · calm")
        #expect(merged[2].state == .working)
    }

    @Test func aRexRowWithoutStateKeepsTheProcessState() {
        let rows = [RexRow(id: "block:a", pid: 100, kind: .claude, title: nil, session: "tidal")]
        let merged = AgentSource.merge([claude], rex: rows)
        #expect(merged == [Agent(id: "claude:s1", kind: .claude, state: .working, title: "Fix login", folder: "app", session: "tidal", pid: 100)])
    }

    @Test func anUnmatchedRexAgentKeepsItsBlockId() {
        let rows = [RexRow(id: "block:z", pid: 555, kind: .claude, cwd: "/Users/me/app", title: "Other", state: "done")]
        let merged = AgentSource.merge([claude], rex: rows)
        #expect(merged.map(\.id) == ["claude:s1", "block:z"])
    }

    @Test func parsesThePidFromRexRows() throws {
        let json = #"[{"id":"block:1","pid":4242,"program":"claude","cwd":"/a/b","session":"s","state":"working"}]"#
        let rows = try #require(RexSource.rows(Data(json.utf8)))
        #expect(rows == [RexRow(id: "block:1", pid: 4242, kind: .claude, cwd: "/a/b", state: "working", session: "s")])
    }

    @Test func cleansSpinnersAndCodexFolderSuffixes() {
        #expect(RexRow.cleanTitle("⠏ Investigate deploy cache | webshop", kind: .codex) == "Investigate deploy cache")
        #expect(RexRow.cleanTitle("Fix a | b split", kind: .claude) == "Fix a | b split")
        #expect(RexRow.cleanTitle(" ⠋⠙ ", kind: .claude) == nil)
    }

    @Test func missingRexBinaryGivesNoRows() {
        #expect(RexSource(path: "/nonexistent/rex").rows() == nil)
    }
}

@Suite struct LiveDiscovery {
    @Test(.enabled(if: ProcessInfo.processInfo.environment["AGENT_CRITTERS_LIVE"] != nil))
    func printsWhatThisMacHasRunning() {
        let source = AgentSource()
        let clock = ContinuousClock()
        var agents: [Agent] = []
        let first = clock.measure { agents = source.current() }
        let second = clock.measure { agents = source.current() }
        for agent in agents {
            print("LIVE \(agent.id) | \(agent.state) | \(agent.shortTitle) | \(agent.activity ?? "-") | \(agent.detail) | pid \(agent.pid.map(String.init) ?? "-")")
        }
        print("LIVE count \(agents.count), unique \(Set(agents.map(\.id)).count), first poll \(first), second poll \(second)")
        #expect(agents.count == Set(agents.map(\.id)).count)
    }
}
