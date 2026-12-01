import Foundation
import Testing
@testable import AgentCritters

struct PacingTests {
    private let frame = 1.0 / 30

    @Test func fpsDefaultsTo30AndStaysInRange() {
        #expect(Settings().fps == 30)
        #expect(Settings { $0 == "fps" ? "60" : nil }.fps == 60)
        #expect(Settings { $0 == "fps" ? "500" : nil }.fps == 30)
        #expect(Settings { $0 == "fps" ? "fast" : nil }.fps == 30)
    }

    @Test func movingCrittersGetEveryFrame() {
        #expect(Pacing.delay(moving: true, dozing: [0.3], frame: frame) == frame)
    }

    @Test func dozersWakeOnlyWhenTheirZzzChanges() throws {
        let delay = try #require(Pacing.delay(moving: false, dozing: [0.5, 1.7], frame: frame))
        #expect(abs(delay - 0.3) < 1e-9)
    }

    @Test func dozerDelayNeverDropsBelowAFrame() {
        #expect(Pacing.delay(moving: false, dozing: [0.79999], frame: frame) == frame)
    }

    @Test func nothingOnScreenStopsTheClock() {
        #expect(Pacing.delay(moving: false, dozing: [], frame: frame) == nil)
    }

    @Test func longTicksStepFarEnoughToKeepTheZzzBeat() {
        #expect(Pacing.maxStep(after: frame) == 0.1 + frame)
        #expect(Pacing.maxStep(after: 0.8) >= 0.8)
    }

    private func agent(_ id: String, _ state: AgentState) -> Agent {
        Agent(id: id, kind: .claude, state: state, title: id, folder: "f")
    }

    @Test func rexIsProbedEveryFewSecondsWhileNothingHappens() {
        var pacing = ProbePacing()
        let t0 = Date(timeIntervalSinceReferenceDate: 0)
        let local = [agent("a", .working)]
        #expect(pacing.due(at: t0, every: 2, local: local))
        pacing.probed(at: t0, local: local)
        let due = stride(from: 2.0, through: 12, by: 2).filter { pacing.due(at: t0.addingTimeInterval($0), every: 2, local: local) }
        #expect(due.first == 6)
    }

    @Test func aNewOrGoneAgentProbesAtOnce() {
        var pacing = ProbePacing()
        let t0 = Date(timeIntervalSinceReferenceDate: 0)
        pacing.probed(at: t0, local: [agent("a", .working)])
        let soon = t0.addingTimeInterval(2)
        #expect(pacing.due(at: soon, every: 2, local: [agent("a", .working), agent("b", .idle)]))
        #expect(pacing.due(at: soon, every: 2, local: []))
        #expect(!pacing.due(at: soon, every: 2, local: [agent("a", .done)]))
    }

    @Test func gettingBlockedProbesAtOnceForTheQuestionOrPermissionBadge() {
        var pacing = ProbePacing()
        let t0 = Date(timeIntervalSinceReferenceDate: 0)
        pacing.probed(at: t0, local: [agent("a", .working)])
        #expect(pacing.due(at: t0.addingTimeInterval(2), every: 2, local: [agent("a", .blocked(nil))]))
        pacing.probed(at: t0.addingTimeInterval(2), local: [agent("a", .blocked(nil))])
        #expect(!pacing.due(at: t0.addingTimeInterval(4), every: 2, local: [agent("a", .blocked(nil))]))
    }

    @Test func rexStateHoldsOnlyUntilTheLocalStateMovesOn() {
        var pacing = ProbePacing()
        pacing.probed(at: Date(), local: [agent("a", .working)])
        #expect(pacing.trustsRex(agent("a", .working)))
        #expect(!pacing.trustsRex(agent("a", .done)))
    }

    @Test func mergeKeepsTheLocalStateWhenRexIsStale() {
        let local = [Agent(id: "claude:1", kind: .claude, state: .done, title: "t", folder: "f", pid: 42)]
        let row = RexRow(id: "b", pid: 42, kind: .claude, state: "working", session: "s")
        let merged = AgentSource.merge(local, rex: [row], trust: { _ in false })
        #expect(merged.count == 1)
        #expect(merged[0].state == .done)
        #expect(merged[0].session == "s")
    }

    @Test func slowPollsAreNeverStretchedFurther() {
        var pacing = ProbePacing()
        let t0 = Date(timeIntervalSinceReferenceDate: 0)
        pacing.probed(at: t0, local: [])
        #expect(pacing.due(at: t0.addingTimeInterval(10), every: 10, local: []))
    }

    @Test func outlineCoversExactlyTheFilledPixels() {
        let path = Sprites.outline(["B.BB", "...."], filled: ["B"])
        #expect(path.contains(CGPoint(x: 0.5, y: 1.5)))
        #expect(!path.contains(CGPoint(x: 1.5, y: 1.5)))
        #expect(path.contains(CGPoint(x: 3.5, y: 1.5)))
        #expect(!path.contains(CGPoint(x: 0.5, y: 0.5)))
    }
}
