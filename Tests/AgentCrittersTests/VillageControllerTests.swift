import Foundation
import Testing
@testable import AgentCritters

@MainActor @Suite struct VillageControllerTests {
    func store() -> DayStore {
        DayStore(base: FileManager.default.temporaryDirectory.appendingPathComponent("agent-critters-test-\(UUID().uuidString)"))
    }

    func cut(_ day: DayFile, through minute: Int) -> DayFile {
        var out = day
        out.buckets = day.buckets.filter { $0.minute <= minute }
        return out
    }

    @Test func foldsTodayAndRendersArt() {
        let c = VillageController(store: store())
        var changes = 0
        c.changed = { _ in changes += 1 }
        let day = SampleDays.make(.medium, seed: 3, day: "2026-12-02")
        c.update(today: day, agents: [])
        #expect(c.village == VillageSim.fold(day: day, lifetime: Lifetime()))
        #expect(c.shown == c.village && c.art != nil && changes == 1)
        c.update(today: day, agents: [])
        #expect(changes == 1)
        c.update(today: nil, agents: [])
        #expect(c.village == nil && c.art == nil)
    }

    @Test func revealsWhatHappenedWhileHidden() {
        let c = VillageController(store: store())
        var puffs: [Int] = []
        c.changed = { if let x = $0 { puffs.append(x) } }
        let day = SampleDays.make(.medium, seed: 3, day: "2026-12-02")
        let t0 = Date(timeIntervalSinceReferenceDate: 0)
        c.update(today: cut(day, through: 9 * 60), agents: [], now: t0)
        let before = c.village!.events.count
        c.hidden(at: t0)
        c.update(today: cut(day, through: 12 * 60), agents: [], now: t0)
        let missed = c.village!.events.count - before
        #expect(missed > 0)
        #expect(c.shown == c.village)
        c.visible(at: t0.addingTimeInterval(400))
        #expect(c.isRevealing && c.shown != c.village)
        for _ in 0..<20 where c.isRevealing { c.step() }
        #expect(!c.isRevealing && c.shown == c.village)
        #expect(!puffs.isEmpty && puffs.count <= 12)
    }

    @Test func aShortGlanceAwayRevealsNothing() {
        let c = VillageController(store: store())
        let day = SampleDays.make(.medium, seed: 3, day: "2026-12-02")
        let t0 = Date(timeIntervalSinceReferenceDate: 0)
        c.update(today: cut(day, through: 9 * 60), agents: [], now: t0)
        c.hidden(at: t0)
        c.update(today: cut(day, through: 12 * 60), agents: [], now: t0)
        c.visible(at: t0.addingTimeInterval(60))
        #expect(!c.isRevealing)
    }

    @Test func writesYesterdaysPostcardAtRollover() throws {
        let s = store()
        defer { try? FileManager.default.removeItem(at: s.base) }
        let yesterday = SampleDays.make(.medium, seed: 3, day: "2026-12-01")
        try s.save(yesterday)
        let c = VillageController(store: s)
        c.update(today: yesterday, agents: [])
        c.update(today: DayFile(day: "2026-12-02", tz: "+10:30", seed: 1), agents: [])
        let png = s.postcards.appendingPathComponent("2026-12-01.png")
        #expect(FileManager.default.fileExists(atPath: png.path))
        let mode = try FileManager.default.attributesOfItem(atPath: png.path)[.posixPermissions] as? Int
        #expect(mode == 0o600)
        #expect(s.dayNames() == ["2026-12-01"])
        #expect(s.lifetime(before: "2026-12-02").days == 1)
    }

    @Test func liveSignalsComeFromTheAgents() {
        var a = Agent(id: "a", kind: .claude, state: .working, title: "A", folder: "x")
        a.signals = AgentSignals(clan: "k3f9a", commandRunning: true)
        var b = Agent(id: "b", kind: .codex, state: .blocked(nil), title: "B", folder: "y")
        b.signals = AgentSignals(clan: "k81c0", testsFailing: true)
        let live = VillageLive([a, b])
        #expect(live.working && live.blocked && live.commandRunning)
        #expect(live.lastTest == false && live.litClans == ["k3f9a"] && live.fires.isEmpty)
    }
}
