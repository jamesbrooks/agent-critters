import Foundation
import Testing
@testable import AgentCritters

@Suite struct ExtrasTests {
    let now = Date(timeIntervalSinceReferenceDate: 1_000_000)

    @Test func weatherFollowsTheTests() {
        var s = AgentSignals(clan: "k3f9a")
        #expect(Extras.weather(nil, now: now) == nil)
        #expect(Extras.weather(s, now: now) == nil)
        s.testsFailing = true
        #expect(Extras.weather(s, now: now) == .rain)
        s.testsFailing = false
        s.lastPassAt = now.addingTimeInterval(-1)
        #expect(Extras.weather(s, now: now) == .sun)
        s.fixedAt = now.addingTimeInterval(-1)
        #expect(Extras.weather(s, now: now) == .rainbow(fade: 1))
        #expect(Extras.weather(s, now: now.addingTimeInterval(2.5)) == .rainbow(fade: 0.5 / 1.5))
        #expect(Extras.weather(s, now: now.addingTimeInterval(10)) == nil)
    }

    @Test func ducklingsAreCapped() {
        var s = AgentSignals(clan: "k3f9a")
        #expect(Extras.ducklings(s) == 0)
        s.subagents = 3
        #expect(Extras.ducklings(s) == 3)
        s.subagents = 40
        #expect(Extras.ducklings(s) == Extras.maxDucklings)
    }

    @Test func ducklingsTrailBehind() {
        #expect(Extras.ducklingX(0, parentWidth: 30, dir: 1, px: 2) < 0)
        #expect(Extras.ducklingX(1, parentWidth: 30, dir: 1, px: 2) < Extras.ducklingX(0, parentWidth: 30, dir: 1, px: 2))
        #expect(Extras.ducklingX(0, parentWidth: 30, dir: -1, px: 2) > 30)
    }

    @Test func scufflesNeedASharedFile() {
        var a = Agent(id: "a", kind: .claude, state: .working, title: "A", folder: "x")
        var b = Agent(id: "b", kind: .codex, state: .working, title: "B", folder: "x")
        #expect(!Extras.shareFile(a, b))
        a.signals = AgentSignals(clan: "k3f9a", recentFiles: ["f1", "f2"])
        b.signals = AgentSignals(clan: "k3f9a", recentFiles: ["f3"])
        #expect(!Extras.shareFile(a, b))
        b.signals?.recentFiles.insert("f2")
        #expect(Extras.shareFile(a, b))

        let all = Interaction.pairs
        #expect(Extras.pairKind(all, sameFile: true, pick: { $0.first }) == .scuffle)
        #expect(Extras.pairKind(all, sameFile: false, pick: { $0.first }) == .wave)
        #expect(Extras.pairKind([.scuffle], sameFile: false, pick: { $0.first }) == nil)
        #expect(Extras.pairKind([.wave], sameFile: true, pick: { $0.first }) == .wave)
    }

    @Test func propArtHasTheRightShape() {
        let rows = { (g: Extras.Grid) in g.rows }
        var g = Extras.Grid(width: 5, height: 3)
        g.rect(-2, 1, 4, 9, "A")
        #expect(rows(g) == [".....", "AA...", "AA..."])
        g.disc(2, 1, 1, "B")
        #expect(rows(g) == ["..B..", "ABBB.", "AAB.."])
    }
}

@Suite struct DemoAgentsTests {
    @Test func demoIsScriptedAndLoops() {
        let start = Date(timeIntervalSinceReferenceDate: 0)
        let a = DemoAgents.agents(at: 15, start: start)
        #expect(a == DemoAgents.agents(at: 15, start: start))
        #expect(a.allSatisfy { $0.signals != nil })
        #expect(a.map(\.state) == DemoAgents.agents(at: 15 + DemoAgents.loop, start: start).map(\.state))
        #expect(a.contains { $0.signals?.testsFailing == true })
    }
}
