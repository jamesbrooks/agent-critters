import Foundation
import Testing
@testable import AgentCritters

private func data(_ lines: [String]) -> Data { Data((lines.joined(separator: "\n") + "\n").utf8) }

private func bash(_ id: String, _ command: String, at time: String) -> String {
    #"{"type":"assistant","isSidechain":false,"timestamp":"\#(time)","message":{"role":"assistant","content":[{"type":"tool_use","id":"\#(id)","name":"Bash","input":{"command":"\#(command)"}}]}}"#
}

private func tool(_ id: String, _ name: String, _ input: String, at time: String) -> String {
    #"{"type":"assistant","isSidechain":false,"timestamp":"\#(time)","message":{"role":"assistant","content":[{"type":"tool_use","id":"\#(id)","name":"\#(name)","input":\#(input)}]}}"#
}

private func result(_ id: String, error: Bool = false, at time: String) -> String {
    #"{"type":"user","isSidechain":false,"timestamp":"\#(time)","message":{"role":"user","content":[{"tool_use_id":"\#(id)","type":"tool_result","content":"done","is_error":\#(error)}]}}"#
}

private func assistantTokens(_ tokens: Int, at time: String) -> String {
    #"{"type":"assistant","isSidechain":false,"timestamp":"\#(time)","message":{"model":"claude-test","role":"assistant","content":[{"type":"text","text":"ok"}],"usage":{"input_tokens":\#(tokens)}}}"#
}

private func codexItem(_ item: String, at time: String) -> String {
    #"{"timestamp":"\#(time)","type":"event_msg","payload":{"type":"item_completed","item":\#(item)}}"#
}

private func date(_ text: String) -> Date { ActivityParser.date(text)! }

private func tempDir() throws -> URL {
    let dir = FileManager.default.temporaryDirectory.appendingPathComponent("agent-critters-village-\(UUID().uuidString)")
    try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    return dir
}

private let zone = TimeZone(secondsFromGMT: 10 * 3600 + 1800)!

private var calendar: Calendar {
    var c = Calendar(identifier: .gregorian)
    c.timeZone = zone
    return c
}

/// A moment on 2 December 2026 at +10:30, or the next day when `hour` is 24 or more.
private func at(_ hour: Int, _ minute: Int = 0, _ second: Int = 0) -> Date {
    calendar.date(from: DateComponents(year: 2026, month: 12, day: 2 + hour / 24, hour: hour % 24, minute: minute, second: second))!
}

private func iso(_ date: Date) -> String {
    let f = ISO8601DateFormatter()
    f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
    return f.string(from: date)
}

private func agent(_ id: String, _ state: AgentState = .working, path: String? = "/work/mossbury") -> Agent {
    Agent(id: id, kind: .claude, state: state, title: "", folder: "mossbury", path: path)
}

private func log(_ events: [WorkEvent], pending: [String: PendingTool] = [:]) -> ActivityLog {
    var log = ActivityLog()
    log.events = events
    log.pending = pending
    return log
}

@Suite struct WorkRulesTests {
    @Test func spotsTestRunners() {
        for command in ["swift test", "cd app && npm test", "pnpm run test -- --watch=false", "yarn test", "npx vitest run",
                        "npx jest src", "python -m pytest -q", "go test ./...", "cargo test", "bundle exec rspec", "bundle exec rake",
                        "bin/rails test", "mix test", "xcodebuild -scheme App test", "make test", "scripts/test-cli.sh",
                        "./scripts/test.sh"] {
            #expect(WorkRules.isTest(command), "\(command)")
        }
        for command in ["swift build", "npm install", "git commit -m 'run swift test in CI'", "cat test.txt", "make", "go build"] {
            #expect(!WorkRules.isTest(command), "\(command)")
        }
    }

    @Test func spotsCommitsButNotDryRuns() {
        #expect(WorkRules.isCommit(#"git add -A && git commit -m "Add the pond""#))
        #expect(WorkRules.isCommit("git -C /work/mossbury commit -qm x"))
        #expect(!WorkRules.isCommit("git commit --dry-run"))
        #expect(!WorkRules.isCommit("git log --oneline"))
        #expect(!WorkRules.isCommit(#"echo "git commit""#))
    }
}

@Suite struct WorkParserTests {
    @Test func claudeOutcomes() {
        var log = ActivityLog()
        ActivityParser.claude(data([
            bash("t1", "swift test", at: "2026-12-02T00:01:00Z"),
            result("t1", error: true, at: "2026-12-02T00:02:00Z"),
            bash("t2", "swift test", at: "2026-12-02T00:03:00Z"),
            result("t2", at: "2026-12-02T00:04:00Z"),
            bash("t3", "git commit -m 'Fix the pond'", at: "2026-12-02T00:05:00Z"),
            result("t3", at: "2026-12-02T00:06:00Z"),
            bash("t4", "git commit -m 'Nothing to add'", at: "2026-12-02T00:07:00Z"),
            result("t4", error: true, at: "2026-12-02T00:08:00Z"),
            tool("e1", "Edit", #"{"file_path":"/work/mossbury/Pond.swift","old_string":"a","new_string":"b"}"#, at: "2026-12-02T00:09:00Z"),
            tool("r1", "Grep", #"{"pattern":"crab"}"#, at: "2026-12-02T00:10:00Z"),
            tool("a1", "Agent", #"{"description":"Look around"}"#, at: "2026-12-02T00:11:00Z"),
            bash("t5", "sleep 100", at: "2026-12-02T00:12:00Z"),
            #"{"type":"system","subtype":"compact_boundary","timestamp":"2026-12-02T00:13:00Z","content":"Conversation compacted"}"#,
        ]), into: &log, work: true)
        let kinds = log.events.map(\.kind)
        #expect(kinds == [.command, .test(passed: false), .command, .test(passed: true), .command, .commit, .command,
                          .edit, .read, .subagent, .command, .compaction])
        #expect(log.events[1].at == date("2026-12-02T00:02:00Z"))
        #expect(log.events[7].paths == ["/work/mossbury/Pond.swift"])
        #expect(log.subagents == 1)
        #expect(log.commandRunning)
        #expect(log.sawCompactBoundary)

        log.events = []
        ActivityParser.claude(data([result("a1", at: "2026-12-02T00:14:00Z"), result("t5", at: "2026-12-02T00:15:00Z")]), into: &log, work: true)
        #expect(log.events.isEmpty)
        #expect(log.subagents == 0)
        #expect(!log.commandRunning)
    }

    @Test func claudeRecordsNothingExtraInSimpleMode() {
        var log = ActivityLog()
        ActivityParser.claude(data([bash("t1", "swift test", at: "2026-12-02T00:01:00Z"), result("t1", at: "2026-12-02T00:02:00Z")]), into: &log)
        #expect(log.events.isEmpty)
        #expect(log.pending.isEmpty)
    }

    @Test func codexOutcomes() {
        var log = ActivityLog()
        ActivityParser.codex(data([
            #"{"timestamp":"2026-12-02T00:00:30Z","type":"response_item","payload":{"type":"custom_tool_call","status":"completed","call_id":"c1","name":"exec","input":"swift test"}}"#,
            codexItem(#"{"type":"CommandExecution","command":["bash","-lc","swift test"],"status":"failed","exit_code":1}"#, at: "2026-12-02T00:01:00Z"),
            codexItem(#"{"type":"CommandExecution","command":["bash","-lc","swift test"],"status":"completed","exit_code":0}"#, at: "2026-12-02T00:02:00Z"),
            codexItem(#"{"type":"CommandExecution","command":["bash","-lc","git commit -am 'Tidy'"],"status":"completed","exit_code":0}"#, at: "2026-12-02T00:03:00Z"),
            codexItem(#"{"type":"FileChange","changes":{"/work/pebble/a.py":{"type":"update"},"/work/pebble/b.py":{"type":"add"}}}"#, at: "2026-12-02T00:04:00Z"),
            codexItem(#"{"type":"Extension","kind":"web.search","query":"crab facts"}"#, at: "2026-12-02T00:05:00Z"),
            codexItem(#"{"type":"ContextCompaction","id":"x1"}"#, at: "2026-12-02T00:06:00Z"),
        ]), into: &log, work: true)
        #expect(log.events.map(\.kind) == [.command, .test(passed: false), .command, .test(passed: true), .command, .commit,
                                           .edit, .read, .compaction])
        #expect(log.events[6].paths == ["/work/pebble/a.py", "/work/pebble/b.py"])
        #expect(log.commandRunning)
        ActivityParser.codex(data([
            #"{"timestamp":"2026-12-02T00:07:00Z","type":"response_item","payload":{"type":"custom_tool_call_output","call_id":"c1","output":"ok"}}"#,
        ]), into: &log, work: true)
        #expect(!log.commandRunning)
    }

    @Test func aBigContextDropCountsAsACompactionOnce() throws {
        let dir = try tempDir()
        defer { try? FileManager.default.removeItem(at: dir) }
        let file = dir.appendingPathComponent("t.jsonl")
        try data([assistantTokens(150_000, at: "2026-12-02T00:01:00Z")]).write(to: file)
        let reader = TranscriptReader()
        #expect(reader.read(file.path, work: true)?.log.events.isEmpty == true)
        let handle = try FileHandle(forWritingTo: file)
        try handle.seekToEnd()
        try handle.write(contentsOf: data([assistantTokens(30_000, at: "2026-12-02T00:02:00Z")]))
        try handle.close()
        let events = reader.read(file.path, work: true)?.log.events
        #expect(events == [WorkEvent(kind: .compaction, at: date("2026-12-02T00:02:00Z"))])
        #expect(reader.read(file.path, work: true)?.log.events.isEmpty == true)
    }
}

@Suite struct VillageClockTests {
    @Test func slotsAndDayBoundary() {
        let clock = VillageClock(dayEnd: 4, calendar: calendar)
        #expect(clock.slot(at(8, 7)) == ("2026-12-02", 480))
        #expect(clock.slot(at(23, 59)) == ("2026-12-02", 1425))
        #expect(clock.slot(at(25, 20)) == ("2026-12-02", 1515))
        #expect(Bucket(minute: 1515, clan: "k3f9a", counts: Counts()).slot == "25:15")
        #expect(clock.slot(at(28)) == ("2026-12-03", 240))
        #expect(VillageClock(dayEnd: 0, calendar: calendar).slot(at(25, 20)) == ("2026-12-03", 75))
        #expect(clock.zone(at(8)) == "+10:30")
    }
}

@Suite struct ClanTests {
    @Test func idsAreStableAndSalted() {
        let a = Clans(salt: "salt-one")
        #expect(a.id(for: "/work/mossbury") == Clans.id(root: "/work/mossbury", salt: "salt-one"))
        #expect(a.id(for: "/work/mossbury") == Clans(salt: "salt-one").id(for: "/work/mossbury"))
        #expect(a.id(for: "/work/mossbury") != Clans(salt: "salt-two").id(for: "/work/mossbury"))
        #expect(a.id(for: "/work/mossbury").count == 5)
        #expect(a.id(for: "/work/mossbury").hasPrefix("k"))
    }

    @Test func saltIsMadeOnceAndKept() {
        var saved: [String] = []
        let made = Clans.salt(stored: nil) { saved.append($0) }
        #expect(saved == [made])
        #expect(made.count == 32)
        #expect(Clans.salt(stored: made) { saved.append($0) } == made)
        #expect(saved.count == 1)
    }

    @Test func repoRootIsTheFolderWithGit() throws {
        let dir = try tempDir()
        defer { try? FileManager.default.removeItem(at: dir) }
        let repo = dir.appendingPathComponent("mossbury")
        try FileManager.default.createDirectory(at: repo.appendingPathComponent(".git"), withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: repo.appendingPathComponent("Sources/App"), withIntermediateDirectories: true)
        let clans = Clans(salt: "s")
        #expect(clans.root(of: repo.appendingPathComponent("Sources/App").path) == repo.path)
        let loose = dir.appendingPathComponent("loose").path
        #expect(clans.root(of: loose) == loose)
    }

    @Test func hamletsAndHuesAreDeterministic() {
        for id in ["k3f9a", "k81c0", "k0000"] {
            #expect(Clans.hamlet(id) == Clans.hamlet(id))
            #expect(Clans.hue(id) == Clans.hue(id))
            #expect(Clans.hues.contains(Clans.hue(id)))
            #expect(Clans.firsts.contains { Clans.hamlet(id).hasPrefix($0) })
        }
        #expect(Set((0..<40).map { Clans.hamlet("k\($0)") }).count > 20)
    }
}

@Suite struct DayStoreTests {
    @Test func roundTripsWithPrivatePermissions() throws {
        let dir = try tempDir()
        defer { try? FileManager.default.removeItem(at: dir) }
        let store = DayStore(base: dir.appendingPathComponent("village"))
        var counts = Counts()
        counts.edits = 3
        let day = DayFile(day: "2026-12-02", tz: "+10:30", seed: 99, clans: ["k3f9a": ClanInfo(hamlet: "Mossbury", hue: 27)],
                          buckets: [Bucket(minute: 480, clan: "k3f9a", counts: counts)], through: at(9))
        try store.save(day)
        #expect(store.load("2026-12-02") == day)
        let fm = FileManager.default
        func mode(_ url: URL) throws -> Int { try (fm.attributesOfItem(atPath: url.path)[.posixPermissions] as? NSNumber)?.intValue ?? -1 }
        #expect(try mode(store.base) == 0o700)
        #expect(try mode(store.days) == 0o700)
        #expect(try mode(store.url("2026-12-02")) == 0o600)
        #expect(try fm.contentsOfDirectory(atPath: store.days.path) == ["2026-12-02.json"])
        #expect(try store.forget())
        #expect(!fm.fileExists(atPath: store.base.path))
        #expect(try !store.forget())
    }

    @Test func envOverridesTheFolder() {
        #expect(DayStore(environment: [DayStore.envKey: "/work/village"]).base.path == "/work/village")
        #expect(DayStore(environment: [:]).base.path.hasSuffix("Application Support/AgentCritters/village"))
    }
}

@Suite struct VillageLedgerTests {
    private func ledger(_ dir: URL) -> VillageLedger {
        VillageLedger(store: DayStore(base: dir), clans: Clans(salt: "test"), calendar: calendar)
    }

    private func feed(_ ledger: VillageLedger, _ agents: [Agent], logs: [String: ActivityLog] = [:], now: Date) -> [Agent] {
        ledger.feed(agents, logs: logs, pollInterval: 2, dayEnd: 4, now: now)
    }

    private var clan: String { Clans.id(root: "/work/mossbury", salt: "test") }

    @Test func presenceSecondsAreCappedAtTwoPolls() throws {
        let dir = try tempDir()
        defer { try? FileManager.default.removeItem(at: dir) }
        let ledger = ledger(dir)
        _ = feed(ledger, [agent("a")], now: at(8))
        _ = feed(ledger, [agent("a")], now: at(8, 0, 2))
        _ = feed(ledger, [agent("a", .blocked(nil))], now: at(8, 0, 4))
        _ = feed(ledger, [agent("a", .idle)], now: at(8, 30))
        _ = feed(ledger, [agent("a", .done)], now: at(8, 30, 1))
        let day = try #require(ledger.today)
        #expect(day.totals(clan: clan).workSec == 2)
        #expect(day.totals(clan: clan).blockedSec == 2)
        #expect(day.totals(clan: clan).idleSec == 4)
        #expect(day.totals(clan: clan).doneSec == 1)
        #expect(day.totals.waits == 1)
        #expect(day.clans[clan] == Clans.info(clan))
        #expect(ledger.names == [clan: "mossbury"])
    }

    @Test func countsWorkFixesAndSignals() throws {
        let dir = try tempDir()
        defer { try? FileManager.default.removeItem(at: dir) }
        let ledger = ledger(dir)
        let other = Agent(id: "b", kind: .codex, state: .working, title: "", folder: "mossbury", path: "/work/mossbury")
        _ = feed(ledger, [agent("a"), other], now: at(8))
        let logs = [
            "a": log([WorkEvent(kind: .edit, at: at(8, 1), paths: ["/work/mossbury/Pond.swift"]),
                      WorkEvent(kind: .test(passed: false), at: at(8, 2)),
                      WorkEvent(kind: .commit, at: at(8, 4, 30))], pending: ["t9": .command(test: false, commit: false), "a1": .subagent]),
            "b": log([WorkEvent(kind: .edit, at: at(8, 3), paths: ["Pond.swift"]),
                      WorkEvent(kind: .test(passed: true), at: at(8, 4))]),
        ]
        let agents = feed(ledger, [agent("a"), other], logs: logs, now: at(8, 5))
        let a = try #require(agents[0].signals)
        let b = try #require(agents[1].signals)
        #expect(a.clan == clan)
        #expect(!a.recentFiles.isEmpty)
        #expect(a.recentFiles == b.recentFiles)
        #expect(a.testsFailing)
        #expect(a.commandRunning)
        #expect(a.subagents == 1)
        #expect(!b.testsFailing)
        #expect(b.fixedAt == at(8, 4))
        #expect(b.lastPassAt == at(8, 4))
        let day = try #require(ledger.today)
        let early = try #require(day.buckets.first { $0.minute == 480 })
        #expect(early.counts.edits == 2)
        #expect(early.counts.testsFail == 1)
        #expect(early.counts.testsPass == 1)
        #expect(early.counts.fixes == 1)
        #expect(early.counts.agents == 2)
        #expect(early.counts.commits == 1)

        let later = feed(ledger, [agent("a"), other], now: at(8, 16))
        #expect(later[0].signals?.recentFiles.isEmpty == true)
        #expect(later[0].signals?.commandRunning == false)
    }

    @Test func restartsSkipEventsTheDayFileCovers() throws {
        let dir = try tempDir()
        defer { try? FileManager.default.removeItem(at: dir) }
        let first = ledger(dir)
        let events = ["a": log([WorkEvent(kind: .command, at: at(8, 1)), WorkEvent(kind: .command, at: at(8, 2))])]
        _ = feed(first, [agent("a")], logs: events, now: at(8, 3))
        first.flush(now: at(8, 3))
        #expect(DayStore(base: dir).load("2026-12-02")?.through == at(8, 3))

        let second = ledger(dir)
        let reread = ["a": log([WorkEvent(kind: .command, at: at(8, 1)), WorkEvent(kind: .command, at: at(8, 2)),
                                WorkEvent(kind: .command, at: at(8, 4))])]
        _ = feed(second, [agent("a")], logs: reread, now: at(8, 5))
        #expect(second.today?.totals.cmds == 3)
        #expect(second.today?.seed == DayStore(base: dir).load("2026-12-02")?.seed)
    }

    @Test func writesAtMostEveryMinuteAndDropsEventsFromOtherDays() throws {
        let dir = try tempDir()
        defer { try? FileManager.default.removeItem(at: dir) }
        let ledger = ledger(dir)
        let store = DayStore(base: dir)
        _ = feed(ledger, [agent("a")], logs: ["a": log([WorkEvent(kind: .read, at: at(3))])], now: at(8))
        #expect(store.load("2026-12-02")?.totals.reads == 0)
        _ = feed(ledger, [agent("a")], logs: ["a": log([WorkEvent(kind: .read, at: at(8, 0, 10))])], now: at(8, 0, 30))
        #expect(store.load("2026-12-02")?.totals.reads == 0)
        _ = feed(ledger, [agent("a")], now: at(8, 1, 1))
        #expect(store.load("2026-12-02")?.totals.reads == 1)
        let lateAndNew = [WorkEvent(kind: .read, at: at(25)), WorkEvent(kind: .read, at: at(28, 0, 30))]
        _ = feed(ledger, [agent("a")], logs: ["a": log(lateAndNew)], now: at(28, 1))
        #expect(store.load("2026-12-02")?.totals.reads == 1)
        #expect(ledger.today?.day == "2026-12-03")
        #expect(ledger.today?.totals.reads == 1)
    }

    @Test func agentsWithoutAFolderAreLeftAlone() throws {
        let dir = try tempDir()
        defer { try? FileManager.default.removeItem(at: dir) }
        let ledger = ledger(dir)
        let out = feed(ledger, [agent("a", path: nil)], now: at(8))
        #expect(out[0].signals == nil)
        ledger.flush(now: at(8))
        #expect(!FileManager.default.fileExists(atPath: dir.path + "/days"))
    }

    @Test func simpleModeRecordsNothing() throws {
        let dir = try tempDir()
        defer { try? FileManager.default.removeItem(at: dir) }
        let ledger = VillageLedger(store: DayStore(base: dir.appendingPathComponent("village")), clans: Clans(salt: "test"), calendar: calendar)
        let source = AgentSource(claude: ClaudeSessions(configDirs: [dir.path]), codex: CodexThreads(home: dir.path),
                                 rex: RexSource(path: "/nonexistent"), activity: ActivityTracker(summarizer: nil), ledger: ledger)
        _ = source.current(now: at(8), settings: Settings())
        _ = source.current(now: at(8, 1), settings: Settings())
        ledger.flush(now: at(8, 1))
        #expect(ledger.today == nil)
        #expect(!FileManager.default.fileExists(atPath: dir.appendingPathComponent("village").path))
    }

    @Test func ledgerCommandPrintsHamletsAndTotals() throws {
        let dir = try tempDir()
        defer { try? FileManager.default.removeItem(at: dir) }
        let store = DayStore(base: dir)
        #expect(VillageCLI.run(["ledger"], store: store, dayEnd: 4, now: at(9), calendar: calendar).text == "No village ledger for 2026-12-02 yet.")
        var a = Counts()
        a.edits = 4
        a.agents = 2
        a.workSec = 600
        var b = Counts()
        b.commits = 1
        b.agents = 1
        try store.save(DayFile(day: "2026-12-02", tz: "+10:30", seed: 1,
                               clans: ["k3f9a": ClanInfo(hamlet: "Mossbury", hue: 27), "k81c0": ClanInfo(hamlet: "Pebblewick", hue: 174)],
                               buckets: [Bucket(minute: 480, clan: "k3f9a", counts: a), Bucket(minute: 480, clan: "k81c0", counts: b)]))
        let out = VillageCLI.run(["ledger"], store: store, dayEnd: 4, now: at(9), calendar: calendar)
        #expect(out.status == 0)
        #expect(out.text == """
        Village ledger for 2026-12-02
        Mossbury (k3f9a)    edits 4  agents 2  work 10m
        Pebblewick (k81c0)  commits 1  agents 1
        Total               edits 4  commits 1  agents 3  work 10m
        """)
        #expect(VillageCLI.run(["wander"], store: store).status == 2)
        #expect(VillageCLI.run(["forget"], store: store).status == 0)
        #expect(!FileManager.default.fileExists(atPath: dir.path))
    }
}

@Suite struct ClanNamingTests {
    @Test func worktreesCountForTheirMainRepo() throws {
        let base = FileManager.default.temporaryDirectory.appendingPathComponent("agent-critters-clans-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: base) }
        let main = base.appendingPathComponent("pebble-web"), tree = base.appendingPathComponent("pebble-web-fix")
        try FileManager.default.createDirectory(at: main.appendingPathComponent(".git/worktrees/pebble-web-fix"), withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: tree.appendingPathComponent("src"), withIntermediateDirectories: true)
        try Data("gitdir: \(main.path)/.git/worktrees/pebble-web-fix\n".utf8).write(to: tree.appendingPathComponent(".git"))
        let clans = Clans(salt: "s")
        #expect(clans.root(of: tree.appendingPathComponent("src").path) == main.path)
        #expect(clans.id(for: tree.path) == clans.id(for: main.path))
        let sub = base.appendingPathComponent("moss-cli")
        try FileManager.default.createDirectory(at: sub, withIntermediateDirectories: true)
        try Data("gitdir: ../pebble-web/.git/modules/moss-cli\n".utf8).write(to: sub.appendingPathComponent(".git"))
        #expect(clans.root(of: sub.path) == sub.path)
    }

    @Test func hamletsAndHuesStayApartWithinADay() {
        var infos: [ClanInfo] = []
        for i in 0..<40 { infos.append(Clans.info("k\(String(format: "%04x", i))", among: infos)) }
        #expect(Set(infos.map(\.hamlet)).count == 40)
        #expect(Set(infos.prefix(12).map(\.hue)).count == 12)
        #expect(Clans.info("k3f9a") == Clans.info("k3f9a", among: []))
    }
}
