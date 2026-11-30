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
    @Test(arguments: Hat.allCases)
    func everyPoseIsAFullGrid(hat: Hat) {
        for legs in 0...1 {
            for clawsUp in [false, true] {
                for eyesShut in [false, true] {
                    let key = Sprites.Key(id: "x", legs: legs, clawsUp: clawsUp, eyesShut: eyesShut)
                    let rows = Sprites.rows(for: key, hat: hat)
                    #expect(rows.count == Sprites.height)
                    #expect(rows.allSatisfy { $0.count == Sprites.width })
                }
            }
        }
        #expect(Sprites.hatRows(hat).allSatisfy { $0.count == Sprites.width })
    }

    @Test func shutEyesHaveNoWhites() {
        let key = Sprites.Key(id: "x", legs: 0, clawsUp: false, eyesShut: true)
        let rows = Sprites.rows(for: key, hat: .none).joined()
        #expect(!rows.contains("E"))
        #expect(!rows.contains("P"))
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
