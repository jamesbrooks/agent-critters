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

    @Test func theStripFollowsTheSun() {
        let c = VillageController(store: store())
        let day = SampleDays.make(.medium, seed: 3, day: "2026-12-02")
        var changes = 0
        c.changed = { _ in changes += 1 }
        c.daylight = { _ in Daylight(sun: .polarDay) }
        let now = Date()
        #expect(c.clock(now) == 12)
        c.update(today: day, agents: [], now: now)
        let dayHash = c.artHash
        c.daylight = { _ in Daylight(sun: .polarNight(noon: (VillageController.hour(now) + 12).truncatingRemainder(dividingBy: 24))) }
        #expect(TimeOfDay(hour: c.clock(now)) == .night)
        c.update(today: day, agents: [], now: now)
        #expect(c.artHash != dayHash && changes == 2)
        c.update(today: day, agents: [], now: now)
        #expect(changes == 2)
    }

    @Test func rendersArtForEveryStripWidth() {
        let c = VillageController(store: store())
        var changes = 0
        c.changed = { _ in changes += 1 }
        c.widths = [576, 853, 576]
        c.update(today: SampleDays.make(.medium, seed: 3, day: "2026-12-02"), agents: [])
        #expect(c.arts.keys.sorted() == [576, 853] && changes == 1)
        #expect(c.arts[576]?.art.image.width == 576 && c.arts[853]?.art.image.width == 853)
        #expect(c.width == 576 && c.art?.image.width == 576 && c.artHash == c.arts[576]?.hash)
        #expect(c.displayed?.width == 576 && c.displayed(width: 853)?.width == 853)
        c.widths = [576]
        #expect(c.arts.keys.sorted() == [576] && changes == 1)
        c.widths = [576, 640]
        #expect(c.arts[640] != nil && changes == 2)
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

    @Test func oldDaysArePrunedButLandmarksStay() throws {
        let s = store()
        defer { try? FileManager.default.removeItem(at: s.base) }
        var built = Lifetime()
        for day in ["2025-01-01", "2025-01-02", "2026-12-01"] {
            let file = SampleDays.make(.high, seed: 2, day: day)
            try s.save(file)
            try s.savePostcard(Data([1]), day: day)
            if day < "2026-12-01" { built = built.adding(file, village: VillageSim.fold(day: file, lifetime: built)) }
        }
        let before = s.lifetime(before: "2026-12-02")
        let c = VillageController(store: s)
        c.update(today: DayFile(day: "2026-12-02", tz: "+10:30", seed: 1), agents: [])
        #expect(s.dayNames() == ["2026-12-01"])
        #expect(s.savedLifetime()?.through == "2025-01-02" && s.savedLifetime()?.life == built)
        #expect(s.lifetime(before: "2026-12-02") == before)
        let cards = try FileManager.default.contentsOfDirectory(atPath: s.postcards.path)
        #expect(cards == ["2026-12-01.png"])
        #expect(DayStore.day("2026-03-01", minus: 400) == "2025-01-25")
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

    @Test func firesOnlyBurnForCrittersWhoCanSitAtThem() {
        let resting = ["a", "b"].map { id in
            var agent = Agent(id: id, kind: .claude, state: .blocked(nil), title: id, folder: "x")
            agent.signals = AgentSignals(clan: "k3f9a")
            return agent
        }
        #expect(VillageLive(resting).fires == ["k3f9a"])
        let apart = VillageLive(resting, fireside: [resting[0]])
        #expect(apart.fires.isEmpty && apart.blocked)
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
        c.widths = [853]
        a.signals?.lastPassAt = Date(timeIntervalSinceReferenceDate: 3)
        c.update(today: cut(16 * 60), agents: [a])
        #expect(flights.last == .stones(agent: "a", x: VillageLayout.storeX))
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

@Suite struct WidenTests {
    @Test func wideningKeepsTheCoreAndShiftsItToTheShore() {
        let v = VillageSim.fold(day: SampleDays.make(.high, seed: 4, day: "2026-12-02"), lifetime: Lifetime())
        let w = v.widened(to: 756)
        #expect(w.width == 756 && w.frontier == 252 && v.frontier == 0)
        #expect(w.buildings.map(\.civic) == v.buildings.map(\.civic))
        #expect(zip(v.buildings, w.buildings).allSatisfy { $1.x == $0.x + 252 })
        #expect(zip(v.districts, w.districts).allSatisfy { $1.x == $0.x + 252 && $1.fireX == $0.fireX + 252 })
        #expect(zip(v.farms, w.farms).allSatisfy { $1.x == $0.x + 252 })
        #expect(zip(v.lamps, w.lamps).allSatisfy { $1.x == $0.x + 252 })
        #expect(w.store == v.store.map { $0 + 252 } && w.stream == v.stream.map { $0 + 252 })
        #expect(zip(v.events, w.events).allSatisfy { $1.x == $0.x + 252 })
        #expect(Village.widen(10, to: 756) == 262 && Village.widen(10, to: 504) == 10)
        #expect(v.widened(to: 504) == v && v.widened(to: 300) == v)
    }

    @Test func theShoreIsAlwaysThere() {
        for width in [504, 576, 853] {
            let empty = Village(width: width, day: "2026-12-02")
            #expect(VillageArt.seaX(empty) == width - VillageArt.shoreWidth)
            let strip = VillageArt.strip(village: empty, live: VillageLive(), hour: 12, season: .summer)
            #expect(strip.image.colour(width - 2, strip.ground) == VillagePalette(time: .day, season: .summer).water)
        }
        var harbour = Village(width: 504, day: "2026-12-02")
        harbour.sites = [Site(blueprint: .civic(.dock), x: VillageLayout.civic(.dock).x, progress: 0.3)]
        #expect(VillageArt.seaX(harbour) == VillageLayout.seaX)
        #expect(VillageArt.seaX(harbour.widened(to: 600)) == VillageLayout.seaX + 96)
    }

    @Test func theTreelineStandsAtTheFrontiersFarEdge() {
        let v = VillageSim.fold(day: SampleDays.make(.medium, seed: 3, day: "2026-12-02"), lifetime: Lifetime())
        #expect(VillageArt.trees(v.widened(to: 576)) == VillageArt.treeline)
        #expect(VillageArt.trees(v).allSatisfy { $0 < VillageArt.core(v)!.lo })
    }

    @Test func wildTreesAndBushesScatterOverTheFrontier() {
        let v = VillageSim.fold(day: SampleDays.make(.medium, seed: 3, day: "2026-12-02"), lifetime: Lifetime())
        let wide = v.widened(to: 853)
        let wild = VillageArt.wild(wide)
        #expect(wild.count >= 7 && wild.contains { $0.tree } && wild.contains { !$0.tree })
        #expect(wild.allSatisfy { $0.x > VillageArt.treeline.last! + 3 && $0.x + 3 < wide.frontier })
        #expect(zip(wild, wild.dropFirst()).allSatisfy { (25...45).contains($1.x - $0.x) })
        #expect(VillageArt.wild(wide).map(\.x) == wild.map(\.x) && VillageArt.wild(v).isEmpty)
    }
}
