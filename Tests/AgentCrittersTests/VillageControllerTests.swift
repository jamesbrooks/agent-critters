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

@MainActor @Suite struct FlightTests {
    @Test func newLampsAndPassesThrowThings() {
        let c = VillageController(store: DayStore(base: FileManager.default.temporaryDirectory.appendingPathComponent("agent-critters-fly-\(UUID().uuidString)")))
        var flights: [VillageController.Flight] = []
        c.flew = { flights.append($0) }
        let day = SampleDays.make(.medium, seed: 3, day: "2026-12-02")
        func cut(_ m: Int) -> DayFile { var d = day; d.buckets = day.buckets.filter { $0.minute <= m }; return d }
        c.update(today: cut(10 * 60), agents: [])
        #expect(flights.isEmpty)
        let before = c.village!.lamps.count
        c.update(today: cut(16 * 60), agents: [])
        let lamps = flights.filter { if case .lamp = $0 { true } else { false } }
        #expect(lamps.count == c.village!.lamps.count - before && !lamps.isEmpty)

        var a = Agent(id: "a", kind: .claude, state: .working, title: "A", folder: "x")
        a.signals = AgentSignals(clan: "k3f9a", lastPassAt: Date(timeIntervalSinceReferenceDate: 1))
        flights = []
        c.update(today: cut(16 * 60), agents: [a])
        #expect(flights.isEmpty)
        a.signals?.lastPassAt = Date(timeIntervalSinceReferenceDate: 2)
        c.update(today: cut(16 * 60), agents: [a])
        #expect(flights == [.stones(agent: "a", x: VillageLayout.storeX)])
    }

    @Test func flyersArcAndLand() {
        var f = Flyer(kind: .lamp, from: CGPoint(x: 0, y: 10), to: CGPoint(x: 120, y: 4), t: 0)
        #expect(f.position() == CGPoint(x: 0, y: 10))
        f.t = Flyer.duration / 2
        #expect(f.position().y > 10 && !f.landed)
        f.t = Flyer.duration
        #expect(f.position() == CGPoint(x: 120, y: 4) && f.landed)
    }
}

@Suite struct StretchTests {
    @Test func stretchingWidensGapsNotBuildings() {
        let v = VillageSim.fold(day: SampleDays.make(.high, seed: 4, day: "2026-12-02"), lifetime: Lifetime())
        let w = v.stretched(to: 756)
        #expect(w.width == 756 && w.districts.count == v.districts.count)
        #expect(w.buildings.map(\.civic) == v.buildings.map(\.civic))
        #expect(zip(v.buildings, w.buildings).allSatisfy { $1.x >= $0.x && $1.x <= $0.x * 3 / 2 + 1 })
        #expect(zip(v.districts, w.districts).allSatisfy { $1.x - $1.fireX == $0.x - $0.fireX })
        let gaps = zip(w.farms, w.farms.dropFirst()).map { $1.x - $0.x }
        #expect(gaps == zip(v.farms, v.farms.dropFirst()).map { $1.x - $0.x })
        #expect(v.stretched(to: 300) == v)
    }
}
