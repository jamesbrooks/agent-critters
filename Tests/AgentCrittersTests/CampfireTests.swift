import AppKit
import Testing
@testable import AgentCritters

@Suite struct CampfireTests {
    func agent(_ id: String, _ state: AgentState, clan: String?) -> Agent {
        var a = Agent(id: id, kind: .claude, state: state, title: id, folder: "x")
        a.signals = clan.map { AgentSignals(clan: $0) }
        return a
    }

    @Test func twoRestingCrittersOfAClanLightItsFire() {
        let agents = [
            agent("b", .blocked(nil), clan: "k3f9a"), agent("a", .done, clan: "k3f9a"), agent("c", .working, clan: "k3f9a"),
            agent("d", .done, clan: "k81c0"), agent("e", .idle, clan: "k81c0"), agent("f", .done, clan: nil),
        ]
        #expect(Campfire.seats(agents) == ["a": 0, "b": 1])
        #expect(Campfire.burning(agents) == ["k3f9a"])
        #expect(Campfire.seats(Array(agents.suffix(3))).isEmpty)
    }

    @Test func marshmallowBrownsWithTheWait() {
        #expect(Campfire.toast(minutes: 0) == 0xFBF6EE)
        #expect(Campfire.toast(minutes: 5) == 0xF3D18A)
        #expect(Campfire.toast(minutes: 12) == 0xC98A3E)
        #expect(Campfire.toast(minutes: 20) == 0x6B3B1D)
        #expect(Campfire.toast(minutes: 30) == 0x2A1A12)
        #expect(!Campfire.onFire(minutes: 25.9) && Campfire.onFire(minutes: 26))
    }

    @MainActor @Test func villageFillsTheStripAtTheCrittersPixel() {
        var settings = Settings()
        settings.mode = .village
        let pond = PondView(frame: NSRect(x: 0, y: 0, width: 1512, height: 239), settings: settings, launch: Date())
        #expect(pond.villageDot == 3 && pond.propDot == 1.5)
        #expect(pond.villageWidth == 504)
        let wide = PondView(frame: NSRect(x: 0, y: 0, width: 1728, height: 239), settings: settings, launch: Date())
        #expect(wide.villageWidth == 576)
        let village = SampleDays.make(.medium, seed: 3, day: "2026-12-02")
        let folded = VillageSim.fold(day: village, lifetime: Lifetime()).stretched(to: wide.villageWidth)
        #expect(folded.width == 576)
        #expect(wide.villageOrigin(folded) == 0)
        #expect(wide.stripX(10, in: folded) == 10 * wide.villageDot)
        let narrow = PondView(frame: NSRect(x: 0, y: 0, width: 600, height: 239), settings: settings, launch: Date())
        #expect(narrow.villageOrigin(Village(width: 504, day: "2026-12-02")) == 0)
    }
}

@Suite struct SeatingTests {
    @MainActor @Test func restingClanmatesGetSeatsBesideTheFire() {
        var settings = Settings()
        settings.mode = .village
        let pond = PondView(frame: NSRect(x: 0, y: 0, width: 1512, height: 239), settings: settings, launch: Date())
        let village = Village(width: 504, day: "2026-12-02", districts: [
            District(clan: "k3f9a", hamlet: "Mossbury", hue: 27, x: 176, fireX: 156, level: .hut),
            District(clan: "k81c0", hamlet: "Pebblewick", hue: 174, x: 330, fireX: 310, level: .tent),
        ])
        pond.village = village
        let agents = DemoAgents.agents(at: 45, start: Date())
        pond.update(agents, settings: settings)
        for avatar in pond.avatars.values { avatar.stage = .walking }
        pond.seat()
        let fire = pond.stripX(156, in: village)
        let one = pond.avatars["demo-1"]!, two = pond.avatars["demo-2"]!
        #expect(one.target != nil && two.target != nil)
        #expect(one.target! + one.width <= fire && two.target! >= fire)
        #expect(pond.avatars["demo-3"]!.target == nil)
    }
}
