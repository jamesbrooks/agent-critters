import Foundation
import Testing
@testable import AgentCritters

@Suite struct PeekTests {
    @Test func shortcutsParse() {
        #expect(HotKey.parse("ctrl+opt+v") != nil)
        #expect(HotKey.parse("cmd+shift+P") != nil)
        #expect(HotKey.parse("f13") != nil)
        #expect(HotKey.parse("shift+v") == nil)
        #expect(HotKey.parse("ctrl+opt+") == nil)
        #expect(HotKey.parse("hyper+v") == nil)
        #expect(Settings().villageKey == "ctrl+opt+v")
        #expect(Settings { ["villageKey": "none"][$0] }.villageKey == nil)
        #expect(Settings { ["villageKey": "nonsense"][$0] }.villageKey == "ctrl+opt+v")
        #expect(Settings { ["villageKey": "Cmd + Shift + P"][$0] }.villageKey == "cmd+shift+p")
    }

    @Test func peekWordsComeFromTheVillage() {
        var v = Village(width: 504, day: "2026-12-02")
        v.stock = Stock(timber: 12, stone: 8, grain: 6)
        v.lamps = [Lamp(x: 12, clan: "k3f9a")]
        v.next = NextBuild(blueprint: .civic(.bell), cost: Stock(timber: 10, stone: 28, grain: 0), labour: 88, gate: "5 waits answered")
        v.events = [VillageEvent(minute: 9 * 60, kind: .pitched(clan: "k3f9a"), x: 176),
                    VillageEvent(minute: 25 * 60 + 5, kind: .lamp(clan: "k3f9a"), x: 12)]
        let name = { (_: String) in "Mossbury" }
        #expect(PeekText.chips(v) == "Timber 12 · Stone 8 · Grain 6 · Lamps 1 · Plots 0")
        #expect(PeekText.next(v, name: name) == "Next: Bell tower · 10 timber · 28 stone · needs 5 waits answered")
        #expect(PeekText.log(v, name: name) == ["01:05  Mossbury committed, so a lamp was lit", "09:00  Mossbury pitched a tent"])
    }

    @Test func skyDarkensAtNight() {
        #expect(PeekSky.darkness(12) == 0)
        #expect(PeekSky.darkness(22) == 0.6)
        #expect(PeekSky.height(screen: 982) == 200)
        #expect(PeekSky.height(screen: 1440) == 288)
    }
}
