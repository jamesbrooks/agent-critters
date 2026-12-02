import Foundation
import Testing
@testable import AgentCritters

@Suite struct VillageModelTests {
    @Test func modeIsSimpleUnlessVillage() {
        #expect(Settings().mode == .simple)
        #expect(Settings { ["mode": "Village"][$0] }.mode == .village)
        #expect(Settings { ["mode": "town"][$0] }.mode == .simple)
        #expect(Settings().villageDayEnd == 4)
        #expect(Settings { ["villageDayEnd": "6"][$0] }.villageDayEnd == 6)
        #expect(Settings { ["villageDayEnd": "13"][$0] }.villageDayEnd == 4)
    }

    @Test func dayFileRoundTripsAndKeepsColumnsByName() throws {
        var counts = Counts()
        counts.edits = 14
        counts.commits = 1
        counts.workSec = 780
        let day = DayFile(day: "2026-12-02", tz: "+10:30", seed: 314_159,
                          clans: ["k3f9a": ClanInfo(hamlet: "Mossbury", hue: 27)],
                          buckets: [Bucket(minute: 25 * 60 + 15, clan: "k3f9a", counts: counts),
                                    Bucket(minute: 8 * 60, clan: "k3f9a", counts: counts)])
        let data = try JSONEncoder().encode(day)
        let back = try JSONDecoder().decode(DayFile.self, from: data)
        #expect(back.sorted == day.sorted)
        #expect(back.sorted.map(\.slot) == ["08:00", "25:15"])
        #expect(back.totals.edits == 28)

        let older = #"{"v":1,"day":"2026-12-01","tz":"+10:30","seed":7,"clans":{},"cols":["slot","clan","commits","edits","later"],"b":[["09:30","k81c0",2,5,99]]}"#
        let read = try JSONDecoder().decode(DayFile.self, from: Data(older.utf8))
        #expect(read.buckets == [Bucket(minute: 570, clan: "k81c0", counts: { var c = Counts(); c.commits = 2; c.edits = 5; return c }())])
    }
}
