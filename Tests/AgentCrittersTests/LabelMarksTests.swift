import AppKit
import Testing
@testable import AgentCritters

@Suite struct LabelMarksTests {
    private func text(_ style: LabelStyle, _ state: AgentState, marks: LabelMarks = .glyph) -> NSAttributedString {
        let a = Agent(id: "x", kind: .claude, state: state, title: "Fix login redirect", folder: "web-app")
        return LabelPainter.text(style, agent: a, detail: "Claude · web-app", body: .red, marks: marks)
    }

    @Test func glyphsLeadTheTitle() {
        #expect(text(.hush, .done).string.hasPrefix("✓ Fix login redirect"))
        #expect(text(.pill, .blocked("question")).string.hasPrefix("? Fix"))
        #expect(text(.bubble, .error).string.hasPrefix("✗ Fix"))
        #expect(text(.hush, .working).string.hasPrefix("Fix"))
    }

    @Test func glyphsAreSofterThanBefore() {
        let font = text(.pill, .done).attribute(.font, at: 0, effectiveRange: nil) as? NSFont
        let weight = (font?.fontDescriptor.object(forKey: .traits) as? [NSFontDescriptor.TraitKey: Any])?[.weight] as? CGFloat
        #expect(weight.map { $0 < NSFont.Weight.heavy.rawValue } == true)
    }

    @Test func dotsReplaceTheGlyph() {
        let dotted = text(.hush, .done, marks: .dot)
        #expect(dotted.attribute(.attachment, at: 0, effectiveRange: nil) is NSTextAttachment)
        #expect(!dotted.string.contains("✓"))
        #expect(text(.hush, .working, marks: .dot).attribute(.attachment, at: 0, effectiveRange: nil) == nil)
    }

    @Test func pixelDrawsItsGlyphsAsIcons() {
        let t = text(.pixel, .done)
        #expect(t.attribute(.attachment, at: 0, effectiveRange: nil) is NSTextAttachment)
        #expect(LabelPainter.pixelFontReady)
    }

    @Test func newStylesShowTheDetailLine() {
        for style in [LabelStyle.hush, .attention, .pixel] {
            #expect(text(style, .working).string.components(separatedBy: "\n") == ["Fix login redirect", "Claude · web-app"])
        }
    }

    @Test func readsTheSetting() {
        #expect(Settings { ["labelMarks": "Dot"][$0] }.labelMarks == .dot)
        #expect(Settings { ["labelMarks": "stars"][$0] }.labelMarks == .glyph)
        #expect(Settings { ["labels": "attention"][$0] }.labels == .attention)
    }
}
