import Foundation
import Testing
@testable import AgentCritters

struct PacingTests {
    @Test func movingCrittersGetEveryFrame() {
        #expect(Pacing.delay(moving: true, dozing: [0.3]) == Pacing.frame)
    }

    @Test func dozersWakeOnlyWhenTheirZzzChanges() throws {
        let delay = try #require(Pacing.delay(moving: false, dozing: [0.5, 1.7]))
        #expect(abs(delay - 0.3) < 1e-9)
    }

    @Test func dozerDelayNeverDropsBelowAFrame() {
        #expect(Pacing.delay(moving: false, dozing: [0.79999]) == Pacing.frame)
    }

    @Test func nothingOnScreenStopsTheClock() {
        #expect(Pacing.delay(moving: false, dozing: []) == nil)
    }

    @Test func longTicksStepFarEnoughToKeepTheZzzBeat() {
        #expect(Pacing.maxStep(after: Pacing.frame) == 0.1 + Pacing.frame)
        #expect(Pacing.maxStep(after: 0.8) >= 0.8)
    }

    @Test func rexProbesEveryPollWhileThingsChange() {
        var pacing = ProbePacing()
        let t0 = Date(timeIntervalSinceReferenceDate: 0)
        #expect(pacing.due(at: t0, every: 2))
        pacing.probed(at: t0, every: 2, changed: true)
        #expect(pacing.due(at: t0.addingTimeInterval(2), every: 2))
    }

    @Test func rexProbesBackOffToTheCapWhileNothingChanges() {
        var pacing = ProbePacing()
        var now = Date(timeIntervalSinceReferenceDate: 0)
        var gaps: [Double] = []
        var last = now
        pacing.probed(at: now, every: 2, changed: true)
        for _ in 0..<20 {
            now = now.addingTimeInterval(2)
            if pacing.due(at: now, every: 2) {
                gaps.append(now.timeIntervalSince(last))
                last = now
                pacing.probed(at: now, every: 2, changed: false)
            }
        }
        #expect(gaps.prefix(4) == [2, 4, 6, 6])
        #expect(gaps.allSatisfy { $0 <= ProbePacing.cap })
    }

    @Test func aChangeResetsTheBackoff() {
        var pacing = ProbePacing()
        let t0 = Date(timeIntervalSinceReferenceDate: 0)
        pacing.probed(at: t0, every: 2, changed: false)
        pacing.probed(at: t0, every: 2, changed: false)
        pacing.probed(at: t0, every: 2, changed: true)
        #expect(pacing.interval == 2)
    }

    @Test func slowPollsAreNeverStretchedFurther() {
        var pacing = ProbePacing()
        let t0 = Date(timeIntervalSinceReferenceDate: 0)
        pacing.probed(at: t0, every: 10, changed: false)
        #expect(pacing.interval == 10)
        #expect(pacing.due(at: t0.addingTimeInterval(10), every: 10))
    }

    @Test func outlineCoversExactlyTheFilledPixels() {
        let path = Sprites.outline(["B.BB", "...."], filled: ["B"])
        #expect(path.contains(CGPoint(x: 0.5, y: 1.5)))
        #expect(!path.contains(CGPoint(x: 1.5, y: 1.5)))
        #expect(path.contains(CGPoint(x: 3.5, y: 1.5)))
        #expect(!path.contains(CGPoint(x: 0.5, y: 0.5)))
    }
}
