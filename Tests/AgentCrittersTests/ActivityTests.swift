import AppKit
import Foundation
import Testing
@testable import AgentCritters

private func data(_ lines: [String]) -> Data { Data((lines.joined(separator: "\n") + "\n").utf8) }

private func bash(_ id: String, _ command: String, description: String? = nil, sidechain: Bool = false) -> String {
    let desc = description.map { #","description":"\#($0)""# } ?? ""
    return #"{"type":"assistant","isSidechain":\#(sidechain),"message":{"role":"assistant","content":[{"type":"tool_use","id":"\#(id)","name":"Bash","input":{"command":"\#(command)"\#(desc)}}]}}"#
}

private func tool(_ id: String, _ name: String, _ input: String) -> String {
    #"{"type":"assistant","isSidechain":false,"message":{"role":"assistant","content":[{"type":"tool_use","id":"\#(id)","name":"\#(name)","input":\#(input)}]}}"#
}

private func result(_ id: String) -> String {
    #"{"type":"user","isSidechain":false,"message":{"role":"user","content":[{"tool_use_id":"\#(id)","type":"tool_result","content":"ok"}]}}"#
}

private func prompt(_ text: String, at time: String = "2026-12-01T01:13:04.077Z") -> String {
    #"{"type":"user","isSidechain":false,"message":{"role":"user","content":"\#(text)"},"timestamp":"\#(time)"}"#
}

private func assistantText(_ text: String) -> String {
    #"{"type":"assistant","isSidechain":false,"message":{"role":"assistant","content":[{"type":"text","text":"\#(text)"}]}}"#
}

private func codexItem(_ item: String, at time: String = "2026-11-30T04:38:53.334Z") -> String {
    #"{"timestamp":"\#(time)","type":"event_msg","payload":{"type":"item_completed","item":\#(item)}}"#
}

@Suite struct ActivityRuleTests {
    func phrase(_ name: String, _ input: [String: String], words: Int = 5) -> String {
        ActivityRules.tool(name, input: input, words: words).text
    }

    @Test func bashDescriptionsReadAsTheyAre() {
        #expect(phrase("Bash", ["description": "Run the test suite", "command": "swift test"]) == "Run the test suite")
        #expect(phrase("Bash", ["description": "Compare new build with old build"]) == "Compare new build with old")
        #expect(phrase("Bash", ["description": "Update README, commit, reinstall, and restart"]) == "Update README, commit, reinstall")
        #expect(phrase("Bash", ["description": "Trim trailing stopwords and rerun"]) == "Trim trailing stopwords and rerun")
        #expect(ActivityRules.tool("Bash", input: ["description": "Run the test suite"], words: 5).described)
    }

    @Test func bashWithoutADescriptionNamesTheProgram() {
        #expect(ActivityRules.command("cd ~/app && git merge main") == "Running git merge")
        #expect(ActivityRules.command("swift build -c release 2>&1 | tail") == "Running swift build")
        #expect(ActivityRules.command("FOO=1 yarn jest src") == "Running yarn jest")
        #expect(ActivityRules.command("pnpm run lint") == "Running pnpm lint")
        #expect(ActivityRules.command("sed -n 1,40p PondView.swift") == "Inspecting files")
        #expect(ActivityRules.command("export X=1; python3 -I script.py") == "Running a script")
        #expect(ActivityRules.command("git --no-pager log") == "Running git")
        #expect(ActivityRules.command("/opt/homebrew/bin/rex capture -b x") == "Running rex capture")
        #expect(ActivityRules.command("") == "Running a command")
        #expect(!ActivityRules.tool("Bash", input: ["command": "git show"], words: 5).described)
    }

    @Test func otherToolsGetShortPhrases() {
        #expect(phrase("Edit", ["file_path": "/Users/me/app/Sources/PondView.swift"]) == "Editing PondView.swift")
        #expect(phrase("Read", ["file_path": "/a/LAUNCH_PLAN.md"]) == "Reading LAUNCH_PLAN.md")
        #expect(phrase("Edit", ["file_path": "/t/failures_r_spec_example_groups_orders_refunds_372.png"]) == "Editing failures_r_spec…_372.png")
        #expect(phrase("WebSearch", ["query": "swift testing parameterized tests macOS"]) == "Searching swift testing parameterized")
        #expect(phrase("WebFetch", ["url": "https://www.example.com/docs/a"]) == "Reading example.com")
        #expect(phrase("Agent", ["description": "Review the branch for bugs"]) == "Agent: Review the branch")
        #expect(phrase("AskUserQuestion", [:]) == "Asking you a question")
        #expect(phrase("ToolSearch", ["query": "select:Read"]) == "Loading tools")
        #expect(phrase("Skill", ["skill": "superpowers:brainstorming"]) == "Using skill brainstorming")
        #expect(phrase("mcp__claude-in-chrome__navigate", [:]) == "Using the browser")
        #expect(phrase("mcp__plugin_atlassian_atlassian__search", [:]) == "Using atlassian")
        #expect(phrase("mcp__claude_ai_Slack__slack_send_message", [:]) == "Using Slack")
        #expect(phrase("Artifact", [:]) == "Publishing an artifact")
        #expect(phrase("Frobnicate", [:]) == "Using Frobnicate")
    }

    @Test func trimsAtWordBoundariesWithoutTrailingFiller() {
        #expect(ActivityRules.trim("A/B steady-state CPU with rex", words: 5) == "A/B steady-state CPU with rex")
        #expect(ActivityRules.trim("A/B steady-state CPU with rex", words: 4) == "A/B steady-state CPU")
        #expect(ActivityRules.trim("skip teh lint step, restart the server", words: 4) == "skip teh lint step")
        #expect(ActivityRules.trim("Fix it.", words: 5) == "Fix it")
        #expect(ActivityRules.trim("Run the tests and then deploy everything", words: 6) == "Run the tests and then deploy")
        #expect(ActivityRules.trim("Search all Acme repos for SVG files today", words: 8) == "Search all Acme repos for SVG files today")
        #expect(ActivityRules.trim("   ", words: 5) == "")
        #expect(ActivityRules.trim("supercalifragilisticexpialidocious", words: 2).count <= 14)
    }

    @Test func codexCommentaryDropsTheOpener() {
        #expect(ActivityRules.commentary("I’ll compare the branch diff with the billing batch code, then report.", words: 5) == "Compare the branch diff")
        #expect(ActivityRules.commentary("I'm checking the deploy logs now. Then more.", words: 5) == "Checking the deploy logs now")
        #expect(ActivityRules.commentary("120/450 complete, zero errors so far.", words: 5) == "120/450 complete, zero errors")
        #expect(ActivityRules.commentary("I've traced how shipping fees enter the totals.", words: 6) == "Traced how shipping fees enter")
    }

    @Test func blockedStatesAreAlwaysRules() {
        var log = ActivityLog()
        #expect(ActivityRules.blocked(log, kind: "question", words: 5) == "Asking you a question")
        #expect(ActivityRules.blocked(log, kind: nil, words: 5) == "Waiting on you")
        log.record(.tool(id: "t1", name: "Bash", input: ["description": "Run swift test", "command": "swift test"]))
        #expect(ActivityRules.blocked(log, kind: "permission", words: 5) == "Needs OK: Run swift test")
        log.finished("t1")
        #expect(ActivityRules.blocked(log, kind: nil, words: 5) == "Waiting on you")
        log.record(.tool(id: "t2", name: "AskUserQuestion", input: [:]))
        #expect(ActivityRules.blocked(log, kind: nil, words: 5) == "Asking you a question")
    }

    @Test func cleansModelReplies() {
        #expect(ActivityRules.cleanModel("\"Adding speed settings to crabs.\"\n", words: 5) == "Adding speed settings to crabs")
        #expect(ActivityRules.cleanModel("Collecting subagent reports and closing tabs", words: 5) == "Collecting subagent reports")
        #expect(ActivityRules.cleanModel("Collecting subagent reports and closing tabs", words: 4) == "Collecting subagent reports")
        #expect(ActivityRules.cleanModel("  \n", words: 5) == nil)
    }
}

@Suite struct ActivityHoldTests {
    let t0 = Date(timeIntervalSince1970: 1_000_000)
    let described = ActivityPhrase(text: "Run the test suite", described: true)
    let generic = ActivityPhrase(text: "Inspecting files", described: false)
    let other = ActivityPhrase(text: "Running git show", described: false)

    @Test func holdsEachPhraseForTenSeconds() {
        var hold = ActivityHold()
        #expect(hold.offer(generic, now: t0) == "Inspecting files")
        #expect(hold.offer(other, now: t0.addingTimeInterval(6)) == "Inspecting files")
        #expect(hold.offer(other, now: t0.addingTimeInterval(10)) == "Running git show")
        #expect(hold.offer(nil, now: t0.addingTimeInterval(30)) == "Running git show")
    }

    @Test func aDescribedPhraseBeatsAGenericOneForAMinute() {
        var hold = ActivityHold()
        _ = hold.offer(described, now: t0)
        #expect(hold.offer(generic, now: t0.addingTimeInterval(20)) == "Run the test suite")
        #expect(hold.offer(generic, now: t0.addingTimeInterval(59)) == "Run the test suite")
        #expect(hold.offer(generic, now: t0.addingTimeInterval(60)) == "Inspecting files")
        let next = ActivityPhrase(text: "Compare cold start durations", described: true)
        #expect(hold.offer(next, now: t0.addingTimeInterval(65)) == "Inspecting files")
        #expect(hold.offer(next, now: t0.addingTimeInterval(70)) == "Compare cold start durations")
    }

    @Test func describedReplacesDescribedAfterTheMinimum() {
        var hold = ActivityHold()
        _ = hold.offer(described, now: t0)
        let next = ActivityPhrase(text: "Check retry error handling", described: true)
        #expect(hold.offer(next, now: t0.addingTimeInterval(11)) == "Check retry error handling")
    }
}

@Suite struct ActivityParserTests {
    @Test func claudeKeepsTheLatestMainThreadToolAndItsResult() {
        var log = ActivityLog()
        ActivityParser.claude(data([
            #"{"type":"last-prompt","lastPrompt":"older prompt"}"#,
            prompt("Add speed settings to the crabs"),
            bash("t1", "swift test", description: "Run the test suite"),
            result("t1"),
            tool("t2", "Edit", #"{"file_path":"/x/Sources/Settings.swift","old_string":"a","new_string":"b"}"#),
            bash("s1", "rm -rf /", description: "Sidechain work", sidechain: true),
            #"{"type":"user","isMeta":true,"message":{"role":"user","content":"meta"}}"#,
            #"{"type":"user","message":{"role":"user","content":"<command-name>/clear</command-name>"}}"#,
        ]), into: &log)
        #expect(log.prompt == "Add speed settings to the crabs")
        #expect(log.turnStart == ActivityParser.date("2026-12-01T01:13:04.077Z"))
        #expect(log.latest == .tool(id: "t2", name: "Edit", input: ["file_path": "/x/Sources/Settings.swift"]))
        #expect(!log.latestDone)
        #expect(ActivityRules.phrase(log, words: 5)?.text == "Editing Settings.swift")

        ActivityParser.claude(data([result("t2")]), into: &log)
        #expect(log.latestDone)
    }

    @Test func aNewPromptStartsAFreshTurn() {
        var log = ActivityLog()
        ActivityParser.claude(data([prompt("one"), bash("t1", "ls"), assistantText("Done with one.")]), into: &log)
        #expect(log.steps.count == 1)
        #expect(log.note == "Done with one.")
        ActivityParser.claude(data([prompt("two", at: "2026-12-01T02:00:00Z")]), into: &log)
        #expect(log.steps.isEmpty)
        #expect(log.note == nil)
        #expect(log.latest == nil)
        #expect(log.turnStart == ActivityParser.date("2026-12-01T02:00:00Z"))
    }

    @Test func buildsTheClaudeDigest() {
        var log = ActivityLog()
        ActivityParser.claude(data([
            prompt("restart the dev server on port 3000, then what's next?"),
            tool("t1", "ToolSearch", #"{"query":"select:Monitor"}"#),
            tool("t2", "Monitor", #"{"task_id":"d1"}"#),
            bash("t3", "sleep 2; curl -s -o /dev/null -w '%{http_code}' localhost:3000", description: "Check the dev server answers"),
            assistantText("The dev server is back up and answering on port 3000."),
        ]), into: &log)
        let digest = ActivityDigest.text(title: "Dev server restart", log: log)
        #expect(digest == """
        Session title: Dev server restart
        User asked: restart the dev server on port 3000, then what's next?
        Recent tool calls, oldest first:
         - ToolSearch: select:Monitor
         - Monitor
         - Bash: Check the dev server answers $ sleep 2; curl -s -o /dev/null -w '%{http_code}' localhost:3000
        Latest assistant note: The dev server is back up and answering on port 3000.
        """)
    }

    @Test func digestKeepsTheLastEightSteps() {
        var log = ActivityLog()
        ActivityParser.claude(data([prompt("go")] + (1...12).map { bash("t\($0)", "echo \($0)", description: "Step \($0)") }), into: &log)
        #expect(log.steps.count == 8)
        #expect(log.steps.first == "Bash: Step 5 $ echo 5")
        #expect(ActivityDigest.text(title: "t", log: log).count <= 2000)
    }

    @Test func codexKeepsCommandsFilesAndCommentary() {
        var log = ActivityLog()
        ActivityParser.codex(data([
            codexItem(#"{"type":"UserMessage","content":[{"type":"text","text":"Review PR 42"}]}"#),
            codexItem(#"{"type":"CommandExecution","command":["/opt/homebrew/bin/bash","-lc","git show HEAD"]}"#),
            codexItem(#"{"type":"FileChange","changes":{"/a/service/web.py":{"type":"update"},"/a/service/views.py":{"type":"update"}}}"#),
            codexItem(#"{"type":"Extension","kind":"web.search","query":"sqlite busy timeout"}"#),
            codexItem(#"{"type":"AgentMessage","content":[{"type":"Text","text":"I’ll compare the branch diff with the billing batch code."}],"phase":"commentary"}"#),
            codexItem(#"{"type":"AgentMessage","content":[{"type":"Text","text":"All done."}],"phase":"final_answer"}"#),
            codexItem(#"{"type":"Reasoning","summary_text":[]}"#),
        ]), into: &log)
        #expect(log.prompt == "Review PR 42")
        #expect(log.steps == ["Command: $ git show HEAD", "Edit views.py, web.py", "Web search: sqlite busy timeout"])
        #expect(ActivityRules.phrase(log, words: 5) == ActivityPhrase(text: "Compare the branch diff", described: true))
        #expect(ActivityDigest.text(title: "Review", log: log) == """
        Session title: Review
        User asked: Review PR 42
        Recent tool calls, oldest first:
         - Command: $ git show HEAD
         - Edit views.py, web.py
         - Web search: sqlite busy timeout
        Latest assistant note: I’ll compare the branch diff with the billing batch code.
        """)
        ActivityParser.codex(data([codexItem(#"{"type":"CommandExecution","command":["bash","-lc","rg -n foo"]}"#)]), into: &log)
        #expect(ActivityRules.phrase(log, words: 5) == ActivityPhrase(text: "Inspecting files", described: false))
    }

    @Test func readersKeepTheLogIncrementally() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("agent-critters-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let file = dir.appendingPathComponent("t.jsonl")
        try data([prompt("go"), bash("t1", "swift test", description: "Run the tests")]).write(to: file)
        let reader = TranscriptReader()
        #expect(reader.read(file.path)?.log.latest == .tool(id: "t1", name: "Bash", input: ["command": "swift test", "description": "Run the tests"]))
        let handle = try FileHandle(forWritingTo: file)
        try handle.seekToEnd()
        try handle.write(contentsOf: data([result("t1")]))
        try handle.close()
        let log = try #require(reader.read(file.path)?.log)
        #expect(log.latestDone)
        #expect(log.prompt == "go")

        let rollout = dir.appendingPathComponent("r.jsonl")
        try data([codexItem(#"{"type":"CommandExecution","command":["bash","-lc","swift build"]}"#)]).write(to: rollout)
        let size = try #require(try FileManager.default.attributesOfItem(atPath: rollout.path)[.size] as? UInt64)
        let read = CodexThreads.advance(CodexThreads.Rollout(), path: rollout.path, size: size)
        #expect(read.log.latest == .command("swift build"))
    }
}

@Suite struct ActivitySettingsTests {
    @Test func defaultsKeepEverythingOnTheMac() {
        let s = Settings()
        #expect(s.activity == .off)
        #expect(s.activityModel == .same)
        #expect(s.activityInterval == 300)
        #expect(s.activityWords == 5)
    }

    @Test func parsesAndRejects() {
        let good = Settings { ["activity": "Auto", "activityModel": "codex", "activityInterval": 60, "activityWords": "8"][$0] }
        #expect(good.activity == .auto)
        #expect(good.activityModel == .codex)
        #expect(good.activityInterval == 60)
        #expect(good.activityWords == 8)
        let bad = Settings { ["activity": "loud", "activityModel": "gemini", "activityInterval": 30, "activityWords": 9][$0] }
        #expect(bad == Settings())
        #expect(Settings { ["activity": "off"][$0] }.activity == .off)
        #expect(Settings { ["activityWords": "2"][$0] }.activityWords == 2)
    }
}

private final class FakeRunner: SummaryRunner {
    var installed: Set<SummaryCLI>
    var calls: [(cli: SummaryCLI, digest: String, words: Int, done: (String?) -> Void)] = []
    init(_ installed: Set<SummaryCLI> = [.claude, .codex]) { self.installed = installed }
    func summarize(_ cli: SummaryCLI, digest: String, words: Int, done: @escaping @Sendable (String?) -> Void) {
        calls.append((cli, digest, words, done))
    }
}

@Suite struct SummarizerTests {
    let t0 = Date(timeIntervalSince1970: 2_000_000)

    @Test func picksEachAgentsOwnProvider() {
        let both: Set<SummaryCLI> = [.claude, .codex]
        #expect(ActivitySummarizer.cli(for: .claude, choice: .same, installed: both) == .claude)
        #expect(ActivitySummarizer.cli(for: .codex, choice: .same, installed: both) == .codex)
        #expect(ActivitySummarizer.cli(for: .codex, choice: .same, installed: [.claude]) == .claude)
        #expect(ActivitySummarizer.cli(for: .pi, choice: .same, installed: both) == nil)
        #expect(ActivitySummarizer.cli(for: .codex, choice: .claude, installed: both) == .claude)
        #expect(ActivitySummarizer.cli(for: .claude, choice: .codex, installed: [.claude]) == nil)
    }

    @Test func dueAfterTheSettleThenEveryIntervalWhenChanged() {
        typealias S = ActivitySummarizer
        let turn = t0
        var e = S.Entry()
        #expect(!S.due(e, turnStart: turn, digestHash: 1, now: t0.addingTimeInterval(19), interval: 300))
        #expect(S.due(e, turnStart: turn, digestHash: 1, now: t0.addingTimeInterval(20), interval: 300))
        e.lastRun = t0.addingTimeInterval(20)
        e.digestHash = 1
        #expect(!S.due(e, turnStart: turn, digestHash: 2, now: t0.addingTimeInterval(200), interval: 300))
        #expect(!S.due(e, turnStart: turn, digestHash: 1, now: t0.addingTimeInterval(400), interval: 300))
        #expect(S.due(e, turnStart: turn, digestHash: 2, now: t0.addingTimeInterval(320), interval: 300))
        let next = t0.addingTimeInterval(100)
        #expect(!S.due(e, turnStart: next, digestHash: 3, now: t0.addingTimeInterval(110), interval: 300))
        #expect(S.due(e, turnStart: next, digestHash: 3, now: t0.addingTimeInterval(120), interval: 300))
        e.running = true
        #expect(!S.due(e, turnStart: next, digestHash: 3, now: t0.addingTimeInterval(500), interval: 300))
        e.running = false
        e.failedAt = t0.addingTimeInterval(400)
        #expect(!S.due(e, turnStart: nil, digestHash: 3, now: t0.addingTimeInterval(699), interval: 60))
        #expect(S.due(e, turnStart: nil, digestHash: 3, now: t0.addingTimeInterval(700), interval: 60))
    }

    @Test func runsAtMostTwoAtATimeAndCachesResults() {
        let runner = FakeRunner()
        var clock = t0
        let s = ActivitySummarizer(runner: runner) { clock }
        var settings = Settings()
        settings.activity = .auto
        settings.activityWords = 4
        for id in ["a", "b", "c"] {
            s.request(id: id, kind: .claude, digest: "digest " + id, turnStart: t0.addingTimeInterval(-60), now: clock, settings: settings)
        }
        #expect(runner.calls.count == 2)
        #expect(runner.calls.map(\.words) == [4, 4])
        #expect(s.entry("c") == nil)
        runner.calls[0].done("Adding speed settings to crabs.")
        s.request(id: "c", kind: .codex, digest: "digest c", turnStart: t0.addingTimeInterval(-60), now: clock, settings: settings)
        #expect(runner.calls.count == 3)
        #expect(runner.calls[2].cli == .codex)
        #expect(s.entry("a")?.phrase == "Adding speed settings")
        #expect(s.entry("a")?.at == t0)

        clock = t0.addingTimeInterval(5)
        runner.calls[1].done(nil)
        #expect(s.entry("b")?.failedAt == clock)
        #expect(s.entry("b")?.phrase == nil)
        s.request(id: "b", kind: .claude, digest: "digest b", turnStart: nil, now: t0.addingTimeInterval(60), settings: settings)
        #expect(runner.calls.count == 3)
    }

    @Test func noModelMeansNoRequests() {
        let runner = FakeRunner([])
        let s = ActivitySummarizer(runner: runner)
        #expect(!s.request(id: "a", kind: .claude, digest: "d", turnStart: nil, now: t0, settings: Settings()))
        #expect(runner.calls.isEmpty)
    }

    @Test func autoShowsTheModelPhraseOnlyForTheCurrentTurn() {
        let runner = FakeRunner()
        let tracker = ActivityTracker(summarizer: ActivitySummarizer(runner: runner) { self.t0 })
        var settings = Settings()
        settings.activity = .auto
        var log = ActivityLog()
        log.userPrompt("go", at: t0)
        log.record(.tool(id: "1", name: "Bash", input: ["command": "swift test"]))
        let agent = Agent(id: "claude:x", kind: .claude, state: .working, title: "T", folder: "f")
        let logs = ["claude:x": log]

        #expect(tracker.apply([agent], logs: logs, settings: settings, now: t0.addingTimeInterval(5))[0].activity == "Running swift test")
        #expect(runner.calls.isEmpty)
        _ = tracker.apply([agent], logs: logs, settings: settings, now: t0.addingTimeInterval(21))
        #expect(runner.calls.count == 1)
        runner.calls[0].done("Fixing flaky login tests")
        #expect(tracker.apply([agent], logs: logs, settings: settings, now: t0.addingTimeInterval(23))[0].activity == "Fixing flaky login tests")

        var next = log
        next.userPrompt("again", at: t0.addingTimeInterval(30))
        next.record(.tool(id: "2", name: "Bash", input: ["command": "git push"]))
        #expect(tracker.apply([agent], logs: ["claude:x": next], settings: settings, now: t0.addingTimeInterval(45))[0].activity == "Running git push")

        var done = agent
        done.state = .done
        #expect(tracker.apply([done], logs: ["claude:x": next], settings: settings, now: t0.addingTimeInterval(46))[0].activity == "Running git push")
        var idle = agent
        idle.state = .idle
        #expect(tracker.apply([idle], logs: ["claude:x": next], settings: settings, now: t0.addingTimeInterval(47))[0].activity == nil)
        var blocked = agent
        blocked.state = .blocked("question")
        #expect(tracker.apply([blocked], logs: [:], settings: settings, now: t0.addingTimeInterval(48))[0].activity == "Asking you a question")
    }

    @Test func modelModeFallsBackToRulesWhenTheModelFails() {
        let runner = FakeRunner()
        let tracker = ActivityTracker(summarizer: ActivitySummarizer(runner: runner) { self.t0 })
        var settings = Settings()
        settings.activity = .model
        var log = ActivityLog()
        log.userPrompt("go", at: t0)
        log.record(.tool(id: "1", name: "Bash", input: ["command": "swift test"]))
        let agent = Agent(id: "claude:x", kind: .claude, state: .working, title: "T", folder: "f")
        #expect(tracker.apply([agent], logs: ["claude:x": log], settings: settings, now: t0.addingTimeInterval(21))[0].activity == nil)
        runner.calls[0].done(nil)
        #expect(tracker.apply([agent], logs: ["claude:x": log], settings: settings, now: t0.addingTimeInterval(22))[0].activity == "Running swift test")
    }

    @Test func rulesAndOffNeverAskAModel() {
        let runner = FakeRunner()
        let tracker = ActivityTracker(summarizer: ActivitySummarizer(runner: runner))
        var log = ActivityLog()
        log.record(.tool(id: "1", name: "Bash", input: ["description": "Run the tests"]))
        let agent = Agent(id: "a", kind: .claude, state: .working, title: "T", folder: "f")
        var rules = Settings()
        rules.activity = .rules
        #expect(tracker.apply([agent], logs: ["a": log], settings: rules, now: t0)[0].activity == "Run the tests")
        let off = Settings()
        #expect(tracker.apply([agent], logs: ["a": log], settings: off, now: t0)[0].activity == nil)
        #expect(runner.calls.isEmpty)
    }

    @Test func invocationsMatchTheTestedFlags() {
        let claude = ProcessSummaryRunner.claudeArguments(prompt: "P")
        #expect(claude == ["-p", "--model", "haiku", "--effort", "low", "--no-session-persistence", "--tools", "", "--setting-sources", "",
                           "--strict-mcp-config", "--disable-slash-commands", "--system-prompt", "P", "--output-format", "json"])
        let codex = ProcessSummaryRunner.codexArguments(prompt: "P", instructions: "/w/i.md", output: "/w/o.txt")
        #expect(codex == ["exec", "--ephemeral", "--skip-git-repo-check", "--ignore-user-config", "--ignore-rules", "-s", "read-only",
                          "-m", "gpt-6-luna", "-c", #"model_reasoning_effort="low""#, "-c", #"model_instructions_file="/w/i.md""#,
                          "-c", #"web_search="disabled""#, "-o", "/w/o.txt", "P"])
        #expect(ProcessSummaryRunner.prompt(words: 5).contains("in 2 to 5 words"))
        #expect(ProcessSummaryRunner.prompt(words: 2).contains("in 2 words"))
        #expect(ProcessSummaryRunner.claudeReply(Data(#"{"type":"result","is_error":false,"result":"Fixing tests"}"#.utf8)) == "Fixing tests")
        #expect(ProcessSummaryRunner.claudeReply(Data(#"{"type":"result","is_error":true,"result":"Not logged in"}"#.utf8)) == nil)
        let events = #"[{"type":"system","subtype":"init"},{"type":"assistant"},{"type":"result","is_error":false,"result":"Closing finished subagent tabs"}]"#
        #expect(ProcessSummaryRunner.claudeReply(Data(events.utf8)) == "Closing finished subagent tabs")
        #expect(ProcessSummaryRunner.claudeReply(Data("not json".utf8)) == nil)
    }

    @Test func findsTheCLIsLikeRex() {
        let present: Set<String> = ["/h/.local/bin/claude", "/opt/homebrew/bin/codex", "/custom/codex"]
        let found = ProcessSummaryRunner.find(env: [:], home: "/h", isExecutable: present.contains)
        #expect(found == [.claude: "/h/.local/bin/claude", .codex: "/opt/homebrew/bin/codex"])
        let custom = ProcessSummaryRunner.find(env: ["CODEX_BIN": "/custom/codex", "CLAUDE_BIN": "/nope"], home: "/h", isExecutable: present.contains)
        #expect(custom == [.codex: "/custom/codex"])
    }
}

@Suite struct ChildProcessFilterTests {
    @Test func skipsSessionsTheAppStartedItself() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("agent-critters-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: dir) }
        try FileManager.default.createDirectory(at: dir.appendingPathComponent("sessions"), withIntermediateDirectories: true)
        for pid in [100, 200] {
            let json = #"{"pid":\#(pid),"sessionId":"s\#(pid)","cwd":"/x/app","procStart":"Tue Dec  1 00:06:06 2026","status":"busy"}"#
            try Data(json.utf8).write(to: dir.appendingPathComponent("sessions/\(pid).json"))
        }
        let start = ClaudeSession.parseProcStart("Tue Dec  1 00:06:06 2026")!.timeIntervalSince1970
        let me: Int32 = 4242
        let parents: [Int32: Int32] = [100: 1, 200: me]
        let agents = ClaudeSessions(configDirs: [dir.path]).agents(info: { pid in
            parents[pid].map { Proc.Info(pid: pid, ppid: $0, name: "claude", started: start) }
        }, selfPid: me)
        #expect(agents.map(\.id) == ["claude:s100"])
    }
}

@Suite struct ActivityLabelTests {
    func agent(_ activity: String?) -> Agent {
        var a = Agent(id: "a", kind: .claude, state: .working, title: "Fix login", folder: "app")
        a.activity = activity
        return a
    }

    @Test func showsTheLineInTheRightPlace() {
        let pill = LabelPainter.text(.pill, agent: agent("Running swift test"), detail: "Claude · app", body: .red).string
        #expect(pill == "Fix login\nRunning swift test\nClaude · app")
        #expect(LabelPainter.text(.bubble, agent: agent("Run tests"), detail: "Claude · app", body: .red).string == "Fix login\nRun tests\nClaude · app")
        #expect(LabelPainter.text(.minimal, agent: agent("Run tests"), detail: "Claude · app", body: .red).string == "Fix login\nRun tests")
        #expect(LabelPainter.text(.sign, agent: agent("Run tests"), detail: "Claude · app", body: .red).string == "Fix login\nRun tests")
        #expect(LabelPainter.text(.tag, agent: agent("Run tests"), detail: "Claude · app", body: .red).string == "Fix login")
        #expect(LabelPainter.text(.pill, agent: agent(nil), detail: "Claude · app", body: .red).string == "Fix login\nClaude · app")
    }

    @Test func threeLineLabelsStillStackInsideTheStrip() {
        for style in [LabelStyle.pill, .bubble] {
            let text = LabelPainter.text(style, agent: agent("Comparing bulk request durations"), detail: "Claude · app · ponds · 142k", body: .red)
            let height = ceil(text.size().height) + style.padding.height
            let pitch = LabelLayout.pitch(tallest: height, row: 30)
            #expect(pitch >= height + 2)
            for scale in 2...5 {
                let tallest = CGFloat(Critter.all.map(\.height).max() ?? 16) * CGFloat(scale) * 2
                let base = 4 + tallest + 12
                #expect(base + 2 * pitch + height <= PondView.height(scale: CGFloat(scale)), "\(style) at scale \(scale)")
            }
        }
        #expect(LabelLayout.pitch(tallest: 28, row: 30) == 30)
    }
}
