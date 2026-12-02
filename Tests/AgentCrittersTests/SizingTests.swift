import Foundation
import Testing
@testable import AgentCritters

private func tempFile(_ text: String) throws -> URL {
    let url = FileManager.default.temporaryDirectory.appendingPathComponent("agent-critters-\(UUID().uuidString).jsonl")
    try Data(text.utf8).write(to: url)
    return url
}

private func append(_ text: String, to url: URL) throws {
    let handle = try FileHandle(forWritingTo: url)
    try handle.seekToEnd()
    try handle.write(contentsOf: Data(text.utf8))
    try handle.close()
}

private func assistant(input: Int, read: Int, created: Int, sidechain: Bool = false, model: String = "claude-opus-5-5") -> String {
    #"{"type":"assistant","isSidechain":\#(sidechain),"message":{"model":"\#(model)","role":"assistant","usage":{"input_tokens":\#(input),"cache_read_input_tokens":\#(read),"cache_creation_input_tokens":\#(created),"output_tokens":226}}}"#
}

private func tokenCount(last: Int, total: Int) -> String {
    #"{"type":"event_msg","payload":{"type":"token_count","info":{"total_token_usage":{"input_tokens":\#(total),"cached_input_tokens":0,"output_tokens":9,"total_tokens":\#(total + 9)},"last_token_usage":{"input_tokens":\#(last),"cached_input_tokens":0,"output_tokens":3,"total_tokens":\#(last + 3)},"model_context_window":475000}}}"#
}

@Suite struct SizeMathTests {
    @Test func roundsToHalfPoints() {
        #expect(Sizing.pixelSize(scale: 3, .context, tokens: 10_000, sizeTokens: 200_000, random: 0) == 3)
        #expect(Sizing.pixelSize(scale: 3, .context, tokens: 20_000, sizeTokens: 200_000, random: 0) == 3.5)
        #expect(Sizing.pixelSize(scale: 3, .context, tokens: 100_000, sizeTokens: 200_000, random: 0) == 4.5)
        #expect(Sizing.pixelSize(scale: 2, .context, tokens: 130_000, sizeTokens: 200_000, random: 0) == 3.5)
    }

    @Test func contextDoublesAtSizeTokensAndStopsThere() {
        #expect(Sizing.pixelSize(scale: 3, .context, tokens: 200_000, sizeTokens: 200_000, random: 0) == 6)
        #expect(Sizing.pixelSize(scale: 3, .context, tokens: 900_000, sizeTokens: 200_000, random: 0) == 6)
        #expect(Sizing.pixelSize(scale: 3, .context, tokens: 50_000, sizeTokens: 50_000, random: 0) == 6)
        #expect(Sizing.pixelSize(scale: 3, .context, tokens: -5, sizeTokens: 200_000, random: 0) == 3)
        #expect(Sizing.pixelSize(scale: 3, .context, tokens: nil, sizeTokens: 200_000, random: 0.9) == 3)
        #expect(Sizing.pixelSize(scale: 3, .context, tokens: nil, sizeTokens: 200_000, random: 0, village: true) == 2.5)
        #expect(Sizing.pixelSize(scale: 3, .context, tokens: 900_000, sizeTokens: 200_000, random: 0, village: true) == 4)
        #expect(Sizing.pixelSize(scale: 3, .random, tokens: nil, sizeTokens: 200_000, random: 1, village: true) == 4)
        #expect(Sizing.pixelSize(scale: 3, .fixed, tokens: 900_000, sizeTokens: 200_000, random: 1, village: true) == 2.5)
    }

    @Test func fixedAndRandomIgnoreTokens() {
        #expect(Sizing.pixelSize(scale: 4, .fixed, tokens: 500_000, sizeTokens: 200_000, random: 0.9) == 4)
        #expect(Sizing.pixelSize(scale: 3, .random, tokens: nil, sizeTokens: 200_000, random: 0.5) == 4.5)
        #expect(Sizing.pixelSize(scale: 3, .random, tokens: 500_000, sizeTokens: 200_000, random: 0.999) == 6)
    }

    @Test func randomSizeIsStableAndSpread() {
        #expect(Personality(id: "claude:abc").randomSize == Personality(id: "claude:abc").randomSize)
        #expect(Personality(id: "claude:abc", critters: Critter.all).randomSize == Personality(id: "claude:abc").randomSize)
        let sizes = (0..<200).map { Personality(id: "agent:\($0)").randomSize }
        #expect(sizes.allSatisfy { (0..<1).contains($0) })
        #expect(sizes.min()! < 0.2 && sizes.max()! > 0.8)
    }

    @Test func squashesAndEasesBack() {
        let start = Sizing.squash(remaining: Sizing.squash)
        #expect(abs(start.x - 1.12) < 1e-9 && abs(start.y - 0.82) < 1e-9)
        #expect(Sizing.squash(remaining: 0) == (x: 1, y: 1))
    }

    @Test func formatsTokens() {
        #expect(Sizing.tokenText(0) == "0")
        #expect(Sizing.tokenText(950) == "950")
        #expect(Sizing.tokenText(142_400) == "142k")
        #expect(Sizing.tokenText(1_260_000) == "1.3M")
    }

    @Test func settingsReadAndClamp() {
        let defaults = Settings()
        #expect(defaults.size == .context && defaults.sizeTokens == 200_000 && defaults.labelTokens)
        let s = Settings { ["size": "Random", "sizeTokens": NSNumber(value: 50_000), "labelTokens": "false"][$0] }
        #expect(s.size == .random && s.sizeTokens == 50_000 && !s.labelTokens)
        let bad = Settings { ["size": "huge", "sizeTokens": "5000"][$0] }
        #expect(bad.size == .context && bad.sizeTokens == 200_000)
        #expect(Settings { ["sizeTokens": "3000000"][$0] }.sizeTokens == 200_000)
        #expect(Settings { ["size": "fixed"][$0] }.size == .fixed)
    }

    @Test func labelDetailEndsWithKnownTokens() {
        var agent = Agent(id: "a", kind: .claude, state: .working, title: "T", folder: "api", session: "main")
        #expect(agent.detail(tokens: true) == "Claude · api · main")
        agent.contextTokens = 142_000
        #expect(agent.detail(tokens: true) == "Claude · api · main · 142k")
        #expect(agent.detail(tokens: false) == "Claude · api · main")
        #expect(agent.detail == "Claude · api · main")
    }

    @Test func stripFitsTheBiggestCritter() {
        let row = String(repeating: "B", count: 40), eyes = "E" + String(repeating: "B", count: 39)
        let rows = ([eyes] + Array(repeating: row, count: 43)).map { "\"\($0)\"" }.joined(separator: ",")
        let big = #"{"id":"giant","group":"giant","eyeRow":0,"rows":[\#(rows)],"walk":[["\#(row)"],["\#(row)"]]}"#
        let critters = Critter.builtIn + Critter.load(Data("[\(big)]".utf8), source: "pack.json").critters
        #expect(critters.count == Critter.builtIn.count + 1)
        let tallest = CGFloat(critters.map { Double($0.height) / $0.density }.max()!) * 3 * 2
        #expect(PondView.height(scale: 3, critters: critters) >= 4 + tallest * (Motion.dropHeight + 1))
    }
}

@Suite struct TokenParsingTests {
    @Test func claudeAddsInputAndCacheTokens() {
        let json = try! JSONSerialization.jsonObject(with: Data(assistant(input: 2, read: 117_848, created: 1002).utf8)) as! [String: Any]
        #expect(TranscriptReader.contextTokens(json) == 118_852)
    }

    @Test func claudeTakesTheLatestMainAssistantMessage() throws {
        let file = try tempFile([
            assistant(input: 10, read: 1000, created: 0),
            #"{"type":"user","message":{"role":"user","content":"hi"}}"#,
            assistant(input: 5, read: 2000, created: 100),
            assistant(input: 1, read: 99_000, created: 0, sidechain: true),
            assistant(input: 0, read: 0, created: 0, model: "<synthetic>"),
        ].joined(separator: "\n") + "\n")
        defer { try? FileManager.default.removeItem(at: file) }
        let reader = TranscriptReader()
        #expect(reader.read(file.path)?.contextTokens == 2105)

        try append(#"{"type":"ai-title","aiTitle":"Later"}"# + "\n", to: file)
        let read = reader.read(file.path)
        #expect(read?.title == "Later")
        #expect(read?.contextTokens == 2105)

        try append(assistant(input: 3, read: 150_000, created: 500) + "\n" + #"{"type":"assistant","message":{"usage":{"input_tok"#, to: file)
        #expect(reader.read(file.path)?.contextTokens == 150_503)
    }

    @Test func claudeWithoutUsageIsUnknown() throws {
        let file = try tempFile(#"{"type":"ai-title","aiTitle":"T"}"# + "\n")
        defer { try? FileManager.default.removeItem(at: file) }
        #expect(TranscriptReader().read(file.path) == Transcript(title: "T", contextTokens: nil))
    }

    @Test func codexTakesTheLastTurnInputNotTheTotal() {
        let tail = [
            #"{"type":"event_msg","payload":{"type":"token_count","info":null}}"#,
            tokenCount(last: 73_173, total: 482_565),
            #"{"type":"event_msg","payload":{"type":"task_started"}}"#,
            tokenCount(last: 75_143, total: 557_708),
            #"{"type":"event_msg","payload":{"type":"token_count","info":null}}"#,
        ].joined(separator: "\n")
        #expect(CodexThreads.lastContextTokens(Data(tail.utf8)) == 75_143)
        #expect(CodexThreads.lastContextTokens(Data("{}".utf8)) == nil)
    }

    @Test func codexReadsOnlyNewLinesAndKeepsWhatItKnew() throws {
        let file = try tempFile(tokenCount(last: 1000, total: 1000) + "\n" + #"{"type":"event_msg","payload":{"type":"task_started"}}"# + "\n")
        defer { try? FileManager.default.removeItem(at: file) }
        func size() -> UInt64 { (try! FileManager.default.attributesOfItem(atPath: file.path))[.size] as! UInt64 }
        var rollout = CodexThreads.advance(CodexThreads.Rollout(), path: file.path, size: size())
        #expect(rollout.tokens == 1000 && rollout.event == "task_started" && rollout.offset == size())

        try append(#"{"type":"response_item","payload":{"type":"message"}}"# + "\n", to: file)
        rollout = CodexThreads.advance(rollout, path: file.path, size: size())
        #expect(rollout.tokens == 1000 && rollout.event == "task_started")

        try append(tokenCount(last: 64_000, total: 70_000) + "\n" + #"{"type":"event_msg","payload":{"type":"task_complete"}}"# + "\n" + "{\"partial", to: file)
        rollout = CodexThreads.advance(rollout, path: file.path, size: size())
        #expect(rollout.tokens == 64_000 && rollout.event == "task_complete" && rollout.offset == size() - 9)
    }
}

@Suite struct TokenMergeTests {
    @Test func rexKeepsTheProcessTokens() {
        let claude = Agent(id: "claude:s1", kind: .claude, state: .working, title: "Fix", folder: "app", pid: 100, contextTokens: 42_000)
        let rows = [
            RexRow(id: "block:a", pid: 100, kind: .claude, title: "Fix login", state: "done", session: "tidal"),
            RexRow(id: "block:b", pid: 300, kind: .pi, cwd: "/Users/me/docs", title: "Docs", state: "working"),
        ]
        let merged = AgentSource.merge([claude], rex: rows)
        #expect(merged[0].contextTokens == 42_000)
        #expect(merged[0].title == "Fix login")
        #expect(merged[1].contextTokens == nil)
    }

    @Test func densePixelsLandOnWholeScreenPixels() {
        #expect(Sizing.dot(px: 3.5, density: 1, backing: 1) == 3.5)
        #expect(Sizing.dot(px: 3, density: 1.5, backing: 2) == 2)
        #expect(Sizing.dot(px: 3, density: 1.5, backing: 1) == 2)
        #expect(Sizing.dot(px: 3, density: 2, backing: 1) == 1)
        #expect(Sizing.dot(px: 3, density: 2, backing: 2) == 1.5)
        #expect(Sizing.dot(px: 2, density: 2, backing: 1) == 1)
        #expect(Sizing.dot(px: 2, density: 1.9, backing: 1) == 1)
    }
}
