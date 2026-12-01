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

    @Test func activityFocusKeepsTheTitleSmallWithNoActivity() {
        #expect(lines(.pill, .activity, activity: nil) == ["Fix login redirect", "Claude · web-app"])
        let text = LabelPainter.text(.pill, agent: agent(activity: nil), detail: "d", body: .red, focus: .activity)
        let font = text.attribute(.font, at: 0, effectiveRange: nil) as? NSFont
        #expect(font?.pointSize == 9)
        let titled = LabelPainter.text(.pill, agent: agent(activity: nil), detail: "d", body: .red, focus: .title)
        #expect((titled.attribute(.font, at: 0, effectiveRange: nil) as? NSFont)?.pointSize == 11)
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

@Suite struct ActivityTrimTests {
    @Test func dropsDanglingDeterminersAtTheCut() {
        #expect(ActivityRules.trim("Encode three scenes into every format", words: 5) == "Encode three scenes")
        #expect(ActivityRules.trim("Check each of their configs", words: 4) == "Check each")
    }
}
