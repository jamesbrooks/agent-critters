import CoreGraphics
import Foundation
import Testing
@testable import AgentCritters

@Suite struct PaceTests {
    @Test func smallestCritterWalksAtTheSetSpeed() {
        #expect(Pace.factor(px: 3, scale: 3, speed: 1, sizeSpeed: true) == 1)
        #expect(Pace.factor(px: 3, scale: 3, speed: 2, sizeSpeed: true) == 2)
    }

    @Test func doubleSizeWalksAtHalfSpeedWithSizeSpeed() {
        #expect(Pace.factor(px: 6, scale: 3, speed: 1, sizeSpeed: true) == 0.5)
    }

    @Test func sizeDoesNotMatterWithoutSizeSpeed() {
        #expect(Pace.factor(px: 6, scale: 3, speed: 1, sizeSpeed: false) == 1)
    }

    @Test func biggerScaleKeepsTheSamePaceRelativeToSize() {
        #expect(Pace.factor(px: 5, scale: 5, speed: 1, sizeSpeed: true) == CGFloat(5) / 3)
    }

    @Test func readsTheSpeedSettings() {
        let s = Settings { ["speed": "1.5", "sizeSpeed": "false"][$0] }
        #expect(s.speed == 1.5)
        #expect(!s.sizeSpeed)
        let d = Settings { ["speed": "9"][$0] }
        #expect(d.speed == 1)
        #expect(d.sizeSpeed)
    }
}
