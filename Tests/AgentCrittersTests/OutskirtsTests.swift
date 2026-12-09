import Foundation
import Testing
@testable import AgentCritters

@Suite struct OutskirtsTests {
    @MainActor @Test func homeStripFollowsTheSetting() {
        let frames = [CGRect(x: -1080, y: 0, width: 1080, height: 1920), CGRect(x: 0, y: 0, width: 1512, height: 982), CGRect(x: 1512, y: 0, width: 2560, height: 1440)]
        #expect(AppDelegate.home(frames, main: frames[1], choice: .main) == 1)
        #expect(AppDelegate.home(frames, main: frames[1], choice: .widest) == 2)
        #expect(AppDelegate.home(frames, main: nil, choice: .main) == 0)
        #expect(Settings().villageDisplay == .main)
        #expect(!Settings().villageExtras && Settings { ["villageExtras": "true"][$0] }.villageExtras)
        #expect(Settings { ["villageDisplay": "Widest"][$0] }.villageDisplay == .widest)
    }

    @Test func theVillageFollowsTheSpread() {
        #expect((0..<3).allSatisfy { Strips.holdsVillage($0, home: 1, spread: .mirror) })
        #expect((0..<3).filter { Strips.holdsVillage($0, home: 1, spread: .split) } == [1])
    }

    @Test func outskirtsMirrorTowardsHome() {
        let v = VillageSim.fold(day: SampleDays.make(.medium, seed: 3, day: "2026-12-02"), lifetime: Lifetime())
        let left = VillageArt.outskirts(village: v, homeIsLeft: true, hour: 13, season: .summer)
        let right = VillageArt.outskirts(village: v, homeIsLeft: false, hour: 13, season: .summer)
        #expect(right.width == VillageArt.outskirtsWidth && left.height == VillageArt.stripHeight)
        #expect(left.width == VillageArt.outskirtsWidth + VillageArt.outskirtsSea + VillageArt.outskirtsSand)
        #expect(left.isSolid(worldX: 1, worldY: VillageArt.stripGround + 1))
        #expect(right.isSolid(worldX: right.width - 2, worldY: VillageArt.stripGround + 1))
        #expect(VillageArt.outskirts(village: v, homeIsLeft: true, hour: 13, season: .summer, width: 576).width == 576)
        #expect(left.contentHash != right.contentHash)
    }

    @Test func theSeaSideCarriesTheWaterOnFromHome() {
        let v = VillageSim.fold(day: SampleDays.make(.medium, seed: 3, day: "2026-12-02"), lifetime: Lifetime())
        let sea = VillageArt.outskirts(village: v, homeIsLeft: true, hour: 13, season: .summer, width: 576)
        let land = VillageArt.outskirts(village: v, homeIsLeft: false, hour: 13, season: .summer, width: 576)
        let g = VillageArt.stripGround, p = VillagePalette(time: TimeOfDay(hour: 13), season: .summer)
        let shore = VillageArt.outskirtsSea + VillageArt.outskirtsSand
        #expect(sea.colour(2, g) == p.water && sea.colour(VillageArt.outskirtsSea - 2, g + 1) == p.waterD)
        #expect(sea.colour(VillageArt.outskirtsSea + 2, g + 1) == p.sand)
        #expect(sea.colour(shore + 2, g) == p.grass && sea.colour(shore + 37, g - 1) == p.dirt)
        #expect(![2, 573].contains { land.colour($0, g) == p.water })
        #expect(land.colour(575 - 37, g - 1) == p.dirt)
    }
}
