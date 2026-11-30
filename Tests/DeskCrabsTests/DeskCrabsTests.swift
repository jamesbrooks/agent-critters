import Foundation
import Testing
@testable import DeskCrabs

@Suite struct AgentTests {
    @Test func recognisesAgentsByProgramOrApp() {
        #expect(AgentKind.from(program: "claude", app: nil) == .claude)
        #expect(AgentKind.from(program: "/usr/local/bin/Codex", app: nil) == .codex)
        #expect(AgentKind.from(program: "node", app: "claude-code") == .claude)
        #expect(AgentKind.from(program: "aider", app: nil) == .other)
        #expect(AgentKind.from(program: "-bash", app: nil) == nil)
        #expect(AgentKind.from(program: nil, app: nil) == nil)
    }

    @Test func mapsRexStates() {
        #expect(AgentState(state: "working", kind: nil) == .working)
        #expect(AgentState(state: "done", kind: nil) == .done)
        #expect(AgentState(state: "blocked", kind: "question") == .blocked("question"))
        #expect(AgentState(state: "error", kind: nil) == .error)
        #expect(AgentState(state: "something-new", kind: nil) == .idle)
        #expect(AgentState(state: nil, kind: nil) == .idle)
    }

    @Test func parsesRexRowsAndSkipsNonAgents() throws {
        let json = """
        [
          {"id": "block:1", "program": "claude", "cwd": "/Users/me/app", "session": "tidal",
           "title": "Fix login", "state": "blocked", "kind": "permission"},
          {"id": "block:2", "program": "-bash", "cwd": "/Users/me"},
          {"id": "block:3", "program": "codex", "cwd": "/Users/me/api", "title": "  "}
        ]
        """
        let agents = try #require(RexSource.parse(Data(json.utf8)))
        #expect(agents.map(\.id) == ["block:1", "block:3"])
        #expect(agents[0].title == "Fix login")
        #expect(agents[0].detail == "Claude · app · tidal")
        #expect(agents[0].state == .blocked("permission"))
        #expect(agents[1].title == "api")
        #expect(agents[1].detail == "Codex · api")
        #expect(agents[1].state == .idle)
    }

    @Test func emptyOrBrokenOutputHasNoAgents() {
        #expect(RexSource.parse(Data("{}".utf8)) == nil)
        #expect(RexSource.parse(Data("not json".utf8)) == nil)
        #expect(RexSource.parse(Data("[]".utf8)) == [])
    }

    @Test func shortensLongTitles() throws {
        let long = String(repeating: "a", count: 50)
        let agent = try #require(Agent(row: ["id": "b", "program": "claude", "title": long]))
        #expect(agent.shortTitle.count == 36)
        #expect(agent.shortTitle.hasSuffix("…"))
    }
}

@Suite struct PersonalityTests {
    @Test func sameIdGivesSameCrab() {
        let a = Personality(id: "block:01a22b5f")
        let b = Personality(id: "block:01a22b5f")
        #expect(a.color == b.color)
        #expect(a.hat == b.hat)
        #expect(a.quirk == b.quirk)
        #expect(a.speed == b.speed)
    }

    @Test func crabsVaryAndHatsNeverMatchTheBody() {
        let crabs = (0..<50).map { Personality(id: "block:\($0)") }
        #expect(Set(crabs.map { $0.color.description }).count > 5)
        #expect(Set(crabs.map { "\($0.hat)" }).count > 3)
        #expect(crabs.allSatisfy { $0.color != $0.hatColor })
        #expect(crabs.allSatisfy { (0.7...1.4).contains($0.speed) })
    }
}

@Suite struct SpriteTests {
    @Test(arguments: CrabStyle.allCases)
    func everyPoseOfEveryStyleIsAFullGrid(style: CrabStyle) {
        let size = Sprites.size(of: style)
        for hat in Hat.allCases {
            for legs in 0...1 {
                for flags in 0..<8 {
                    let key = Sprites.Key(id: "x", legs: legs, clawsUp: flags & 1 != 0, eyesShut: flags & 2 != 0, flipped: flags & 4 != 0)
                    let rows = Sprites.rows(for: key, style: style, hat: hat)
                    #expect(rows.count == size.height)
                    #expect(rows.allSatisfy { $0.count == size.width })
                }
            }
        }
    }

    @Test(arguments: CrabStyle.allCases)
    func shutEyesHaveNoWhites(style: CrabStyle) {
        let key = Sprites.Key(id: "x", legs: 0, clawsUp: false, eyesShut: true)
        let rows = Sprites.rows(for: key, style: style, hat: .none).joined()
        #expect(!rows.contains("E"))
        #expect(!rows.contains("P"))
    }

    @Test func hatsSitOnTheHead() {
        let key = Sprites.Key(id: "x", legs: 0, clawsUp: false, eyesShut: false)
        let rows = Sprites.rows(for: key, style: .compact, hat: .crown)
        #expect(rows.prefix(4).joined().contains("Y"))
    }

    @Test func flippingMirrorsTheCrab() {
        let key = Sprites.Key(id: "x", legs: 0, clawsUp: false, eyesShut: false)
        var flipped = key
        flipped.flipped = true
        let a = Sprites.rows(for: key, style: .fiddler, hat: .none)
        let b = Sprites.rows(for: flipped, style: .fiddler, hat: .none)
        #expect(b == a.map { String($0.reversed()) })
    }

    @Test func readsTheStylesSetting() {
        #expect(CrabStyle.parse(nil) == CrabStyle.allCases)
        #expect(CrabStyle.parse("") == CrabStyle.allCases)
        #expect(CrabStyle.parse("compact") == [.compact])
        #expect(CrabStyle.parse(" Pebble, handsup ,nonsense") == [.handsUp, .pebble])
        #expect(CrabStyle.parse("nonsense") == CrabStyle.allCases)
    }

    @Test func crabsOnlyUseTheChosenStyles() {
        let styles: [CrabStyle] = [.pebble, .fiddler]
        let picked = Set((0..<40).map { Personality(id: "block:\($0)", styles: styles).style })
        #expect(picked == Set(styles))
    }
}

@Suite struct LabelLayoutTests {
    @Test func separateLabelsShareTheBottomRow() {
        #expect(LabelLayout.levels(for: [(0, 100), (200, 100), (400, 100)], count: 3) == [0, 0, 0])
    }

    @Test func overlappingLabelsStackUpwards() {
        #expect(LabelLayout.levels(for: [(0, 100), (50, 100), (90, 100)], count: 3) == [0, 1, 2])
        #expect(LabelLayout.levels(for: [(0, 100), (50, 100), (120, 100)], count: 3) == [0, 1, 0])
    }

    @Test func extraLabelsReuseTheRowThatFreesFirst() {
        #expect(LabelLayout.levels(for: [(0, 300), (10, 50), (20, 100), (30, 10)], count: 3) == [0, 1, 2, 1])
    }
}

@Suite struct MotionTests {
    @Test func dropStartsHighAndLandsWithoutItsLabel() {
        let start = Motion.drop(at: 0, height: 40)
        #expect(start.lift == 100)
        #expect(start.labelAlpha == 0)
        #expect(start.clawsUp)
        let landing = Motion.drop(at: Motion.fall + 0.001, height: 40)
        #expect(landing.lift == 0)
        #expect(landing.squashY < 1 && landing.squashX > 1)
    }

    @Test func dropEndsStillWithItsLabelShowing() {
        let end = Motion.drop(at: Motion.dropTotal, height: 40)
        #expect(end == Motion.Frame())
    }

    @Test func digHidesTheLabelThenSinksOutOfSight() {
        #expect(Motion.dig(at: 0, height: 40).sink == 0)
        #expect(Motion.dig(at: 0.25, height: 40).labelAlpha == 0)
        #expect(Motion.dig(at: Motion.dig, height: 40).sink >= 40)
    }
}
