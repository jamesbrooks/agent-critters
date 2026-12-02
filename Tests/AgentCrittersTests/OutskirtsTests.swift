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
        #expect(Settings { ["villageDisplay": "Widest"][$0] }.villageDisplay == .widest)
    }

    @Test func outskirtsMirrorTowardsHome() {
        let v = VillageSim.fold(day: SampleDays.make(.medium, seed: 3, day: "2026-12-02"), lifetime: Lifetime())
        let left = VillageArt.outskirts(village: v, homeIsLeft: true, hour: 13, season: .summer)
        let right = VillageArt.outskirts(village: v, homeIsLeft: false, hour: 13, season: .summer)
        #expect(left.width == VillageArt.outskirtsWidth && left.height == VillageArt.stripHeight)
        #expect(left.isSolid(worldX: 1, worldY: VillageArt.stripGround + 1))
        #expect(right.isSolid(worldX: right.width - 2, worldY: VillageArt.stripGround + 1))
        #expect(VillageArt.outskirts(village: v, homeIsLeft: true, hour: 13, season: .summer, width: 576).width == 576)
        #expect(left.contentHash != right.contentHash)
    }
}
