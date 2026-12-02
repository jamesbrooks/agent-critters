import Foundation
import ImageIO
import Testing
@testable import AgentCritters

@Suite struct WeekReelTests {
    @Test func aCardAndTwelveHoursPerDay() throws {
        let days = ["2026-11-30", "2026-12-01"].map { SampleDays.make(.medium, seed: 2, day: $0) }
        let frames = WeekReel.frames(days) { _ in .summer }
        #expect(frames.count == 2 * (1 + WeekReel.hours.count))
        #expect(frames[0].contentHash == WeekReel.card("2026-11-30", width: frames[1].width).contentHash)
        #expect(frames[1].contentHash != frames[12].contentHash)
        let gif = try #require(WeekReel.gif(frames))
        let source = try #require(CGImageSourceCreateWithData(gif as CFData, nil))
        #expect(CGImageSourceGetCount(source) == frames.count)
    }

    @Test func gifCommandNeedsDays() {
        let store = DayStore(base: FileManager.default.temporaryDirectory.appendingPathComponent("agent-critters-gif-\(UUID().uuidString)"))
        #expect(VillageCLI.run(["gif", "/dev/null"], store: store).status == 1)
        #expect(VillageCLI.run(["gif", "/dev/null", "99"], store: store).status == 2)
    }
}
