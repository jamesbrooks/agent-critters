import Foundation
import Testing
@testable import AgentCritters

@Suite struct VillageArtTests {
    // MARK: Primitives

    @Test func rectClipsToTheCanvasAndTheClipBox() {
        var c = PixelCanvas(width: 4, height: 3, originX: 10, originY: 20)
        let red = RGBA(hex: 0xff0000)
        c.rect(8, 19, 4, 2, red)
        #expect(c.pixel(0, 0) == red && c.pixel(1, 0) == red && c.pixel(2, 0) == .clear && c.pixel(0, 1) == .clear)
        c.clip = (12, 21, 13, 22)
        c.rect(10, 20, 4, 3, red)
        #expect(c.pixels.filter { $0 == red }.count == 3)
        #expect(c.pixel(2, 1) == red)
        c.clip = nil
        c.rect(10, 20, 0, 3, red)
        c.rect(100, 100, 5, 5, red)
        #expect(c.pixels.filter { $0 == red }.count == 3)
    }

    @Test func discMatchesThePrototypeShape() {
        var c = PixelCanvas(width: 7, height: 7)
        c.disc(3, 3, 2, RGBA(hex: 0xffffff))
        let rows = (0..<7).map { y in (0..<7).filter { c.pixel($0, y).a > 0 }.count }
        #expect(rows == [0, 1, 3, 5, 3, 1, 0])
        var dot = PixelCanvas(width: 3, height: 3)
        dot.disc(1, 1, 0, RGBA(hex: 0xffffff))
        #expect(dot.pixels.filter { $0.a > 0 }.count == 1)
    }

    @Test func mixRoundsLikeThePrototype() {
        #expect(RGBA(hex: 0x000000).mix(RGBA(hex: 0xffffff), 0.5) == RGBA(128, 128, 128))
        #expect(RGBA(hex: 0x9a6a3a).mix(RGBA(hex: 0x141a33), 0.55) == RGBA(80, 62, 54))
        #expect(RGBA(hex: 0x123456).mix(RGBA(hex: 0xabcdef), 0) == RGBA(hex: 0x123456))
    }

    @Test func alphaBlendsAndGlowsAdd() {
        var c = PixelCanvas(width: 1, height: 1, fill: RGBA(hex: 0x000000))
        c.rect(0, 0, 1, 1, RGBA(hex: 0xffffff, alpha: 0.5))
        #expect(c.pixel(0, 0) == RGBA(128, 128, 128, 255))
        var glow = PixelCanvas(width: 9, height: 9)
        glow.glow(4.5, 4.5, 4, RGBA(255, 210, 120), 0.5)
        #expect(glow.pixel(4, 4).a > 100 && glow.pixel(0, 0).a == 0)
        let before = glow.pixel(4, 4)
        glow.glow(4.5, 4.5, 4, RGBA(255, 210, 120), 0.5)
        #expect(glow.pixel(4, 4).a > before.a && glow.pixel(4, 4).r > before.r)
    }

    @Test func outlineFillsOnlyEmptyNeighbours() {
        var c = PixelCanvas(width: 5, height: 5)
        c.rect(2, 2, 1, 1, RGBA(hex: 0xffffff))
        c.outline(VillageArt.outlineColour) { x, y in x == 3 && y == 2 }
        let ring = [(2, 1), (1, 2), (2, 3)].map { c.colour($0.0, $0.1) }
        #expect(ring.allSatisfy { $0.a == 89 && $0.r == 0 })
        #expect(c.pixel(3, 2) == .clear && c.pixel(1, 1) == .clear && c.pixel(2, 2) == RGBA(hex: 0xffffff))
    }

    @Test func imagesUpscaleWithNearestNeighbourAndExportPNG() {
        var c = PixelCanvas(width: 3, height: 2)
        c.rect(0, 0, 1, 1, RGBA(hex: 0xff0000))
        let image = c.cgImage(scale: 4)
        #expect(image.width == 12 && image.height == 8)
        let png = c.png(scale: 2)
        #expect(png.starts(with: [0x89, 0x50, 0x4e, 0x47]))
    }

    @Test func fontMeasuresAndDraws() {
        #expect(PixelFont.width("12") == 7)
        #expect(PixelFont.width("Wed") == 5 + 1 + 3 + 1 + 3)
        var c = PixelCanvas(width: 20, height: 6)
        PixelFont.draw("Hi", into: &c, x: 0, y: 0, colour: RGBA(hex: 0x000000))
        #expect(c.pixels.contains { $0.a == 255 })
    }

    // MARK: Seasons and time of day

    @Test func seasonsFlipInTheSouth() {
        func on(_ y: Int, _ m: Int, _ d: Int, _ zone: String) -> Season {
            let tz = TimeZone(identifier: zone)!
            var cal = Calendar(identifier: .gregorian)
            cal.timeZone = tz
            return Season.current(date: cal.date(from: DateComponents(year: y, month: m, day: d, hour: 12))!, timeZone: tz)
        }
        #expect(on(2026, 12, 2, "Australia/Adelaide") == .summer)
        #expect(on(2026, 12, 2, "Europe/London") == .winter)
        #expect(on(2026, 7, 15, "America/Santiago") == .winter)
        #expect(on(2026, 7, 15, "America/Chicago") == .summer)
        #expect(on(2026, 4, 1, "Pacific/Auckland") == .autumn)
        #expect(on(2026, 4, 1, "Asia/Tokyo") == .spring)
        #expect(on(2026, 10, 1, "America/Argentina/Buenos_Aires") == .spring)
        #expect(on(2026, 10, 1, "Africa/Johannesburg") == .spring)
        #expect(on(2026, 10, 1, "America/Sao_Paulo") == .spring)
        #expect(on(2026, 10, 1, "Europe/Berlin") == .autumn)
        #expect(Season.isSouthern(TimeZone(identifier: "Australia/Perth")!))
        #expect(!Season.isSouthern(TimeZone(identifier: "America/New_York")!))
    }

    @Test func timeOfDayBoundaries() {
        let cases: [(Double, TimeOfDay)] = [
            (0, .night), (5.99, .night), (6, .golden), (7.99, .golden), (8, .day), (16.99, .day), (17, .golden),
            (18.49, .golden), (18.5, .dusk), (19.99, .dusk), (20, .night), (23.5, .night), (25.25, .night), (30.5, .golden),
        ]
        for (hour, want) in cases { #expect(TimeOfDay(hour: hour) == want, "hour \(hour)") }
    }

    @Test func palettesShiftTowardTheTimeOfDay() {
        let day = VillagePalette(time: .day, season: .summer)
        #expect(day.wood == RGBA(hex: 0x9a6a3a) && day.grass == RGBA(hex: 0x5c9e48))
        let golden = VillagePalette(time: .golden, season: .summer)
        #expect(golden.wood == RGBA(hex: 0x9a6a3a).mix(RGBA(hex: 0xff9a3d), 0.15))
        let dusk = VillagePalette(time: .dusk, season: .winter)
        #expect(dusk.grass == RGBA(hex: 0xe4ebf7).mix(RGBA(hex: 0x2a2350), 0.35))
        let night = VillagePalette(time: .night, season: .autumn)
        #expect(night.roof == RGBA(hex: 0xb8483a).mix(RGBA(hex: 0x141a33), 0.55))
        #expect(night.lit == RGBA(hex: 0xffd36b) && night.lampOn == RGBA(hex: 0xfff0b0))
        #expect(!TimeOfDay.day.lampsLit && !TimeOfDay.golden.lampsLit && TimeOfDay.dusk.lampsLit && TimeOfDay.night.lampsLit)
    }

    @Test func clanColoursSpreadAcrossHues() {
        let orange = VillagePalette.clanColour(hue: 30), teal = VillagePalette.clanColour(hue: 174)
        #expect(orange.r > orange.g && orange.g > orange.b)
        #expect(teal.g > teal.r && teal.b > teal.r)
        #expect(VillagePalette.clanColour(hue: 390) == orange && VillagePalette.clanColour(hue: -330) == orange)
        #expect(Set((0..<360).map { VillagePalette.clanColour(hue: $0) }).count > 300)
    }

    // MARK: Scenes, strip and postcard

    @Test func demoSceneMatchesItsGolden() {
        let scene = VillageArt.scene(village: VillageDemo.village, live: VillageDemo.live, hour: 19, season: .autumn, clock: 1)
        #expect(scene.width == 504 && scene.height == VillageArt.sceneHeight)
        #expect(scene.contentHash == 10_112_803_166_357_700_013)
        let noon = VillageArt.scene(village: VillageDemo.village, live: VillageDemo.live, hour: 12, season: .summer, clock: 1)
        #expect(noon.contentHash == 2_585_535_885_125_119_968)
    }

    @Test func stripMatchesItsGoldenAndStaysQuiet() {
        let strip = VillageArt.strip(village: VillageDemo.village, live: VillageDemo.live, hour: 21, season: .winter)
        #expect(strip.image.width == 504 && strip.image.height == VillageArt.stripHeight && strip.ground == VillageArt.stripGround)
        #expect(strip.image.contentHash == 10_769_696_839_821_791_223)
        #expect(strip.flattened().contentHash == 8_001_377_217_538_320_909)
        let active = strip.parts.filter(\.active).map(\.kind)
        #expect(active == [.sails, .smoke, .fire(clan: VillageDemo.pebblewick)])
        #expect(strip.parts.first { $0.kind == .bell }?.frames.count == 1)
        #expect(strip.parts.first { $0.kind == .flag }?.frames.count == 2)
        #expect(strip.parts.filter { if case .lamp = $0.kind { true } else { false } }.count == VillageDemo.village.lamps.count)
        #expect(strip.parts.allSatisfy { p in p.frames.allSatisfy { $0.originX == p.x && $0.originY == p.y } })

        var calm = VillageDemo.live
        calm.working = false; calm.commandRunning = false; calm.fires = []; calm.blocked = true
        let still = VillageArt.strip(village: VillageDemo.village, live: calm, hour: 12, season: .summer)
        #expect(still.parts.filter(\.active).map(\.kind) == [.bell])
        #expect(still.parts.first { $0.kind == .sails }?.frames.count == 1)
        #expect(!still.parts.contains { $0.kind == .smoke })
        #expect(!still.parts.contains { if case .lamp = $0.kind { true } else { false } })
    }

    @Test func stripGroundRunsEdgeToEdge() {
        var v = Village(width: 300, day: "2026-12-02")
        v.districts = [District(clan: "k3f9a", hamlet: "Mossbury", hue: 30, x: 120, fireX: 100, level: .hut)]
        v.buildings = [Building(civic: .well, x: 150)]
        let strip = VillageArt.strip(village: v, live: VillageLive(), hour: 12, season: .summer)
        let g = strip.ground
        #expect(strip.image.pixel(0, 0) == .clear)
        #expect(strip.image.pixel(10, g - 6) == .clear && strip.image.pixel(290, g - 6) == .clear)
        #expect(strip.image.colour(0, g) == RGBA(hex: 0x5c9e48) && strip.image.colour(270, g) == RGBA(hex: 0x5c9e48))
        #expect(strip.image.colour(270, g + 1) == RGBA(hex: 0x6e4c2e))
        #expect(strip.image.colour(130, g) == RGBA(hex: 0x5c9e48))
        #expect(strip.image.colour(130, g + 1) == RGBA(hex: 0x6e4c2e) && strip.image.colour(130, g + 2) == RGBA(hex: 0x4f3520))
        #expect(strip.image.colour(130, g + 3).a == 51 && strip.image.colour(130, g + 3).r == 0)
        // the hut's top roof row is 12 rows up; the row above it is outline
        #expect(strip.image.colour(118, g - 13) == VillageArt.outlineColour)
    }

    @Test func partBuiltSitesAreClipped() {
        var v = Village(width: 120, day: "2026-12-02")
        v.sites = [Site(blueprint: .civic(.bell), x: 60, progress: 0.5)]
        let strip = VillageArt.strip(village: v, live: VillageLive(), hour: 12, season: .summer)
        let g = strip.ground
        #expect(strip.image.colour(60, g - 2) == RGBA(hex: 0x4a2f1a))
        #expect(strip.image.colour(60, g - 20).a < 255)
        #expect(strip.parts.isEmpty)
    }

    @Test func postcardHasMarginSkyAndCaption() {
        let card = VillageArt.postcard(village: VillageDemo.village, season: .summer)
        #expect(card.height == VillageArt.postcardSky + VillageArt.captionHeight)
        #expect(card.width >= 320 && card.width == (503 - 3 + 1) + 24 * 2)
        #expect(card.pixels.allSatisfy { $0.a == 255 })
        #expect(VillageArt.caption(VillageDemo.village) == "Wed 2 Dec · 9 commits · 31 tests passed · 7 lamps lit")
        #expect(card.contentHash == 1_083_337_614_719_564_088)

        var tiny = Village(width: 80, day: "2026-03-01")
        tiny.districts = [District(clan: "k3f9a", hamlet: "Mossbury", hue: 200, x: 40, fireX: 22, level: .tent)]
        tiny.lamps = [Lamp(x: 50, clan: nil)]
        tiny.totals.commits = 1
        let small = VillageArt.postcard(village: tiny, season: .spring)
        #expect(small.width == 320)
        #expect(VillageArt.caption(tiny) == "Sun 1 Mar · 1 commit · 0 tests passed · 1 lamp lit")
    }

    @Test func rendersAreDeterministic() {
        let a = VillageArt.scene(village: VillageDemo.village, live: VillageDemo.live, hour: 21, season: .winter, clock: 3.7)
        let b = VillageArt.scene(village: VillageDemo.village, live: VillageDemo.live, hour: 21, season: .winter, clock: 3.7)
        #expect(a == b)
        let empty = VillageArt.strip(village: Village(width: 200, day: "2026-12-02"), live: VillageLive(), hour: 12, season: .summer)
        #expect(empty.parts.isEmpty)
        #expect((0..<200).allSatisfy { x in (0..<(empty.ground - 1)).allSatisfy { empty.image.pixel(x, $0) == .clear } })
    }

    @Test func lampsGlowOnlyWhileTheirHamletWorks() {
        var v = Village(width: 200, day: "2026-12-02")
        v.lamps = [Lamp(x: 40, clan: "k3f9a"), Lamp(x: 100, clan: "k81c0"), Lamp(x: 160, clan: nil)]
        func halo(_ live: VillageLive, _ x: Int, postcard: Bool = false) -> Int {
            let c = VillageArt.scene(village: v, live: live, hour: 21.5, season: .summer, postcard: postcard)
            return Int(c.colour(x + 3, VillageArt.sceneGround - 9).r)
        }
        let dark = VillageLive(), one = VillageLive(working: true, litClans: ["k3f9a"])
        #expect(halo(one, 40) > halo(dark, 40))
        #expect(halo(one, 100) == halo(dark, 100))
        #expect(halo(one, 160) > halo(dark, 160))
        #expect(halo(VillageLive(working: true), 160) > halo(dark, 160))
        #expect(halo(dark, 40, postcard: true) > halo(dark, 40) && halo(dark, 40, postcard: true) < halo(one, 40))
    }

    @Test func daysGetTheirOwnLooks() {
        let p = VillagePalette(time: .day, season: .summer)
        let days = (1...28).map { String(format: "2026-02-%02d", $0) }
        for civic in [Civic.well, .windmill, .workshop, .bell, .bakery] {
            let looks = Set(days.map { day in
                let q = VillageArt.look(p, civic, day: day)
                return [q.roof, q.plaster, q.iron, q.wood, q.awning].map { "\($0)" }.joined()
            })
            #expect(looks.count >= 2)
        }
        #expect(VillageArt.look(p, .well, day: "2026-02-01").roof == VillageArt.look(p, .well, day: "2026-02-01").roof)
        let huts = Set(days.map { VillageArt.look(p, .hut, clan: "k3f9a", day: $0).thatch })
        #expect(huts.count >= 2)
        let neighbours = Set(["k3f9a", "k81c0", "k5d27", "k1111", "k2222"].map { VillageArt.look(p, .hut, clan: $0, day: "2026-02-01").thatch })
        #expect(neighbours.count >= 2)
        for civic in Civic.allCases where civic.isLandmark {
            let q = VillageArt.look(p, civic, day: "2026-02-03")
            #expect(q.roof == p.roof && q.plaster == p.plaster && q.iron == p.iron)
        }
    }
}
