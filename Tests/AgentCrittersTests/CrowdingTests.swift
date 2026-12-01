import CoreGraphics
import Testing
@testable import AgentCritters

@Suite struct CrowdingTests {
    func at(_ centre: CGFloat, dir: CGFloat = 1) -> Walker {
        Walker(x: centre - 20, width: 40, dir: dir, speed: 10)
    }

    @Test func crittersAheadPushBackMoreThanOne() {
        let one = Crowding.pressure(at(100), among: [at(140)])
        let two = Crowding.pressure(at(100), among: [at(140), at(180)])
        #expect(one > 0 && one < two && two < 1)
    }

    @Test func evenSidesCancelOut() {
        #expect(Crowding.pressure(at(100), among: [at(60), at(140)]) == 0)
    }

    @Test func aCrowdBehindPullsTheOtherWay() {
        #expect(Crowding.pressure(at(100, dir: -1), among: [at(140), at(180)]) < 0)
        #expect(Crowding.pressure(at(100), among: [at(60), at(20)]) < 0)
    }

    @Test func farAwayCrittersDontCount() {
        #expect(Crowding.pressure(at(100), among: [at(400), at(500), at(-200)]) == 0)
    }

    @Test func closerCrowdsPushHarder() {
        let near = Crowding.pressure(at(100), among: [at(120), at(130)])
        let far = Crowding.pressure(at(100), among: [at(220), at(230)])
        #expect(near > far)
    }

    @Test func chancesScaleWithElbowRoomAndOnlyApplyOneWay() {
        #expect(Crowding.skipChance(pressure: -0.5, elbowRoom: 0.3) == 0.15)
        #expect(Crowding.skipChance(pressure: 0.5, elbowRoom: 1) == 0)
        #expect(Crowding.earlyTurnChance(pressure: 0.5, elbowRoom: 0, dt: 1) == 0)
        #expect(Crowding.earlyTurnChance(pressure: -0.5, elbowRoom: 1, dt: 1) == 0)
        #expect(Crowding.earlyTurnChance(pressure: 0.5, elbowRoom: 0.3, dt: 1) > 0)
    }

    @Test func newcomersWeighUpMoreSpotsWithMoreElbowRoom() {
        #expect(Crowding.landingTries(elbowRoom: 0) == 1)
        #expect(Crowding.landingTries(elbowRoom: 0.3) == 2)
        #expect(Crowding.landingTries(elbowRoom: 1) == 5)
    }

    @Test func newcomersPickTheRoomiestSpot() {
        #expect(Crowding.roomiest([80, 480], width: 40, others: [100, 200]) == 480)
        #expect(Crowding.roomiest([80, 480], width: 40, others: []) == 80)
    }

    @Test func readsTheElbowRoomSetting() {
        #expect(Settings().elbowRoom == 0.3)
        #expect(Settings { ["elbowRoom": "0.8"][$0] }.elbowRoom == 0.8)
        #expect(Settings { ["elbowRoom": "2"][$0] }.elbowRoom == 0.3)
    }
}
