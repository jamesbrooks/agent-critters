import AppKit
import Testing
@testable import AgentCritters

@Suite struct LabelFocusTests {
    private func agent(activity: String?) -> Agent {
        var a = Agent(id: "x", kind: .claude, state: .working, title: "Fix login redirect", folder: "web-app")
        a.activity = activity
        return a
    }

    private func lines(_ style: LabelStyle, _ focus: LabelFocus, activity: String?) -> [String] {
        LabelPainter.text(style, agent: agent(activity: activity), detail: "Claude · web-app", body: .red, focus: focus)
            .string.components(separatedBy: "\n")
    }

    @Test func titleFocusKeepsTheTitleOnTop() {
        #expect(lines(.pill, .title, activity: "Running swift test") == ["Fix login redirect", "Running swift test", "Claude · web-app"])
    }

    @Test func activityFocusPutsTheActivityOnTop() {
        #expect(lines(.pill, .activity, activity: "Running swift test") == ["Running swift test", "Fix login redirect", "Claude · web-app"])
        #expect(lines(.sign, .activity, activity: "Running swift test") == ["Running swift test", "Fix login redirect"])
    }

    @Test func activityFocusFallsBackToTheTitleWithNoActivity() {
        #expect(lines(.pill, .activity, activity: nil) == ["Fix login redirect", "Claude · web-app"])
    }

    @Test func tagShowsTheActivityAloneWhenFocused() {
        #expect(lines(.tag, .activity, activity: "Running swift test") == ["Running swift test"])
        #expect(lines(.tag, .title, activity: "Running swift test") == ["Fix login redirect"])
    }

    @Test func readsTheSetting() {
        #expect(Settings { ["labelFocus": "activity"][$0] }.labelFocus == .activity)
        #expect(Settings { ["labelFocus": "nonsense"][$0] }.labelFocus == .title)
    }
}
