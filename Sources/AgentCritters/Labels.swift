import AppKit

enum LabelStyle: String, CaseIterable {
    case hush, pill, minimal, bubble, sign, tag, attention, pixel, none

    /// Space around the text inside the label's box.
    var padding: CGSize {
        switch self {
        case .hush, .attention: return CGSize(width: 16, height: 7)
        case .pixel: return CGSize(width: 16, height: 9)
        case .pill: return CGSize(width: 12, height: 4)
        case .minimal: return CGSize(width: 4, height: 0)
        case .bubble: return CGSize(width: 14, height: 6)
        case .sign: return CGSize(width: 10, height: 4)
        case .tag: return CGSize(width: 12, height: 2)
        case .none: return .zero
        }
    }

    var showsDetail: Bool { [.hush, .pill, .bubble, .attention, .pixel].contains(self) }
    var showsActivity: Bool { self != .tag && self != .none }
    /// Idle labels fade with their critter.
    var fadesIdle: Bool { self == .hush || self == .attention || self == .pixel }
}

/// How a label shows its agent's state: a glyph such as ✓ or ?, or a small coloured dot.
enum LabelMarks: String { case glyph, dot }

enum LabelLayout {
    /// Puts each label on the lowest row where it clears the one before, or else the row that frees up first.
    static func levels(for spans: [(x: CGFloat, width: CGFloat)], count: Int, gap: CGFloat = 6) -> [Int] {
        var rowsEnd = Array(repeating: -CGFloat.infinity, count: count)
        return spans.map { span in
            let level = rowsEnd.firstIndex { $0 + gap < span.x } ?? rowsEnd.indices.min { rowsEnd[$0] < rowsEnd[$1] }!
            rowsEnd[level] = span.x + span.width
            return level
        }
    }

    /// Space between label rows: the usual row, or more when a label with an activity line wouldn't fit in it.
    static func pitch(tallest: CGFloat, row: CGFloat, gap: CGFloat = 2) -> CGFloat {
        max(row, ceil(tallest) + gap)
    }

    /// Centres a label over `centre`, kept 2pt inside the strip.
    static func boxX(centre: CGFloat, width: CGFloat, stripWidth: CGFloat) -> CGFloat {
        min(max(centre - width / 2, 2), stripWidth - width - 2)
    }

    /// Where a bubble's tail meets its bottom edge: under the critter, but clear of the rounded corners.
    static func tailX(centre: CGFloat, box: CGRect, radius: CGFloat = 8, tail: CGFloat = 6) -> CGFloat {
        let inset = min(radius + tail / 2, box.width / 2)
        return min(max(centre, box.minX + inset), box.maxX - inset)
    }

    /// Black text reads better than white on this colour.
    static func prefersDarkText(red: CGFloat, green: CGFloat, blue: CGFloat) -> Bool {
        func linear(_ c: CGFloat) -> CGFloat { c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4) }
        let l = 0.2126 * linear(red) + 0.7152 * linear(green) + 0.0722 * linear(blue)
        return (l + 0.05) / 0.05 > 1.05 / (l + 0.05)
    }
}

/// Which line leads a label: the session title, or what the agent is doing now.
enum LabelFocus: String { case title, activity }

enum LabelPainter {
    enum Tone { case done, waiting, error }

    static func tone(_ state: AgentState) -> Tone? {
        switch state {
        case .done: return .done
        case .blocked: return .waiting
        case .error: return .error
        default: return nil
        }
    }

    static func tint(_ tone: Tone, onLight: Bool) -> NSColor {
        switch tone {
        case .done: return NSColor(hex: onLight ? 0x4F8F61 : 0x9CCBA8)
        case .waiting: return NSColor(hex: onLight ? 0xA87410 : 0xE9C07A)
        case .error: return NSColor(hex: onLight ? 0xB5524A : 0xE79A91)
        }
    }

    static func badge(_ state: AgentState, onLight: Bool) -> (String, NSColor)? {
        guard let tone = tone(state) else { return nil }
        let symbol: String
        switch state {
        case .blocked("question"): symbol = "?"
        case .blocked("auth"): symbol = "🔑"
        case .blocked: symbol = "!"
        case .done: symbol = "✓"
        default: symbol = "✗"
        }
        return (symbol, tint(tone, onLight: onLight))
    }

    private struct Ink {
        var title: NSColor
        var activity: NSColor
        var detail: NSColor
        var secondary: NSColor
        var onLight = false
        var mark: NSColor?
    }

    private static func ink(_ style: LabelStyle, state: AgentState, body: NSColor) -> Ink {
        let white = { (a: CGFloat) in NSColor.white.withAlphaComponent(a) }
        switch style {
        case .bubble:
            let sub = NSColor(hex: 0x5D5867)
            return Ink(title: NSColor(hex: 0x1D1B22), activity: sub, detail: sub, secondary: sub, onLight: true)
        case .sign:
            let sub = NSColor(hex: 0x6B4A2B)
            return Ink(title: NSColor(hex: 0x4A3520), activity: sub, detail: white(0.65), secondary: sub, onLight: true)
        case .tag:
            let c = body.usingColorSpace(.sRGB) ?? body
            let title: NSColor = LabelLayout.prefersDarkText(red: c.redComponent, green: c.greenComponent, blue: c.blueComponent) ? .black : .white
            return Ink(title: title, activity: white(0.8), detail: white(0.65), secondary: white(0.8), mark: title)
        case .minimal:
            return Ink(title: .white, activity: white(0.8), detail: white(0.65), secondary: white(0.8))
        case .hush:
            return Ink(title: white(0.94), activity: white(0.6), detail: white(0.6), secondary: white(0.6))
        case .pixel:
            let c = NSColor(hex: 0xF1EEF7)
            return Ink(title: c, activity: c.withAlphaComponent(0.58), detail: c.withAlphaComponent(0.58), secondary: c.withAlphaComponent(0.58))
        case .attention:
            switch tone(state) {
            case .waiting:
                let sub = NSColor(hex: 0x7A5A22)
                return Ink(title: NSColor(hex: 0x3B2805), activity: sub, detail: sub, secondary: sub, onLight: true)
            case .error:
                let sub = NSColor(hex: 0xFFD6D0).withAlphaComponent(0.7)
                return Ink(title: NSColor(hex: 0xFFE1DC), activity: sub, detail: sub, secondary: sub)
            default:
                return Ink(title: .white, activity: white(0.78), detail: white(0.72), secondary: white(0.78))
            }
        case .pill, .none:
            return Ink(title: .white, activity: white(0.65), detail: white(0.65), secondary: white(0.8))
        }
    }

    /// The state mark that leads a label's first line, or nil when the state has none.
    static func mark(_ state: AgentState, marks: LabelMarks, style: LabelStyle, onLight: Bool, color: NSColor?, size: CGFloat) -> NSAttributedString? {
        guard let tone = tone(state), let (symbol, soft) = badge(state, onLight: onLight) else { return nil }
        let tint = color ?? soft
        if marks == .dot { return attachment(dot(tint), baseline: 1.5) }
        if style == .pixel, let rows = pixelIcons[symbol] ?? (tone == .waiting ? pixelIcons["!"] : nil) {
            return attachment(pixelIcon(rows, tint: tint), baseline: 0.5)
        }
        return NSAttributedString(string: symbol + " ", attributes: [
            .font: NSFont.systemFont(ofSize: size, weight: .semibold), .foregroundColor: tint,
        ])
    }

    private static func attachment(_ image: NSImage, baseline: CGFloat) -> NSAttributedString {
        let a = NSTextAttachment()
        a.image = image
        a.bounds = CGRect(origin: CGPoint(x: 0, y: baseline), size: image.size)
        return NSAttributedString(attachment: a)
    }

    private static func dot(_ tint: NSColor) -> NSImage {
        NSImage(size: CGSize(width: 11, height: 6), flipped: false) { _ in
            tint.setFill()
            NSBezierPath(ovalIn: CGRect(x: 0, y: 0, width: 6, height: 6)).fill()
            return true
        }
    }

    static let pixelIcons: [String: [String]] = [
        "✓": ["......#", ".....##", "#...##.", "##.##..", ".###...", "..#...."],
        "?": [".###.", "#...#", "...#.", "..#..", ".....", "..#.."],
        "!": ["#", "#", "#", "#", ".", "#"],
        "✗": ["#...#", ".#.#.", "..#..", ".#.#.", "#...#"],
    ]

    private static func pixelIcon(_ rows: [String], tint: NSColor) -> NSImage {
        let u: CGFloat = 1.5
        let w = CGFloat(rows[0].count) * u
        return NSImage(size: CGSize(width: w + 5, height: CGFloat(rows.count) * u), flipped: true) { _ in
            tint.setFill()
            for (y, row) in rows.enumerated() {
                for (x, ch) in row.enumerated() where ch == "#" {
                    CGRect(x: CGFloat(x) * u, y: CGFloat(y) * u, width: u, height: u).fill()
                }
            }
            return true
        }
    }

    static let pixelFontName = "Pixelify Sans"

    /// Registers the bundled pixel font once; the pixel style falls back to the system font without it.
    static let pixelFontReady: Bool = {
        guard let url = Bundle.module.url(forResource: "PixelifySans", withExtension: "ttf") else { return false }
        CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
        return NSFont(name: pixelFontName, size: 12) != nil
    }()

    static func pixelFont(_ size: CGFloat) -> NSFont {
        guard pixelFontReady, let font = NSFont(name: pixelFontName, size: size) else { return .systemFont(ofSize: size, weight: .medium) }
        let medium = font.fontDescriptor.addingAttributes([.traits: [NSFontDescriptor.TraitKey.weight: NSFont.Weight.medium]])
        return NSFont(descriptor: medium, size: size) ?? font
    }

    static func text(_ style: LabelStyle, agent: Agent, detail: String, body: NSColor, focus: LabelFocus = .title,
                     marks: LabelMarks = .glyph) -> NSAttributedString {
        let titleSize: CGFloat = style == .sign || style == .tag ? 10 : style == .pixel ? 12 : 11
        let titleWeight: NSFont.Weight = style == .sign ? .bold : .semibold
        let titleFont = style == .pixel ? pixelFont(titleSize) : NSFont.systemFont(ofSize: titleSize, weight: titleWeight)
        let ink = ink(style, state: agent.state, body: body)
        let out = NSMutableAttributedString()
        let lead = mark(agent.state, marks: marks, style: style, onLight: ink.onLight, color: ink.mark, size: titleSize)
        func line(_ text: String, font: NSFont, color: NSColor) {
            if let lead { out.append(lead) }
            out.append(NSAttributedString(string: text, attributes: [.font: font, .foregroundColor: color]))
        }
        let activity = agent.activity.flatMap { $0.isEmpty ? nil : $0 }
        let small = NSFont.systemFont(ofSize: 9, weight: .medium)
        if focus == .activity && style.showsActivity {
            // Same layout for every critter: a bold activity line when there is one, and the title always small.
            if let activity {
                line(activity, font: titleFont, color: ink.title)
                out.append(NSAttributedString(string: "\n" + agent.shortTitle, attributes: [.font: small, .foregroundColor: ink.secondary]))
            } else {
                line(agent.shortTitle, font: small, color: ink.secondary)
            }
        } else if focus == .activity && style == .tag, let activity {
            line(activity, font: titleFont, color: ink.title)
        } else {
            line(agent.shortTitle, font: titleFont, color: ink.title)
            if style.showsActivity, let activity {
                out.append(NSAttributedString(string: "\n" + activity, attributes: [.font: italic(9), .foregroundColor: ink.activity]))
            }
        }
        if style.showsDetail && !detail.isEmpty {
            out.append(NSAttributedString(string: "\n" + detail, attributes: [
                .font: NSFont.systemFont(ofSize: 9),
                .foregroundColor: ink.detail,
            ]))
        }
        return out
    }

    private static func italic(_ size: CGFloat) -> NSFont {
        let plain = NSFont.systemFont(ofSize: size)
        return NSFont(descriptor: plain.fontDescriptor.withSymbolicTraits(.italic), size: size) ?? plain
    }

    /// Room around a label's box in its image, for the bubble's tail and the minimal style's shadow.
    static let imagePad: CGFloat = 6

    /// One label's box and text as an image, `imagePad` bigger than the box on every side.
    static func image(_ style: LabelStyle, text: NSAttributedString, size: CGSize, tailX: CGFloat,
                      body: NSColor, scale: CGFloat, state: AgentState = .working) -> CGImage? {
        let pad = imagePad
        guard let ctx = CGContext(
            data: nil, width: Int(((size.width + 2 * pad) * scale).rounded(.up)),
            height: Int(((size.height + 2 * pad) * scale).rounded(.up)), bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return nil }
        ctx.scaleBy(x: scale, y: scale)
        let saved = NSGraphicsContext.current
        NSGraphicsContext.current = NSGraphicsContext(cgContext: ctx, flipped: false)
        drawBox(style, text: text, box: CGRect(origin: CGPoint(x: pad, y: pad), size: size), tailX: pad + tailX, body: body, state: state, in: ctx)
        NSGraphicsContext.current = saved
        return ctx.makeImage()
    }

    /// Draws one label's box and text in `box`; `tailX` is where a bubble's tail meets its bottom edge.
    static func drawBox(_ style: LabelStyle, text: NSAttributedString, box: CGRect, tailX tx: CGFloat,
                        body: NSColor, state: AgentState = .working, in ctx: CGContext) {
        ctx.saveGState()
        defer { ctx.restoreGState() }
        let pad = style.padding
        let origin = NSPoint(x: box.minX + pad.width / 2, y: box.minY + pad.height / 2)
        switch style {
        case .none:
            return
        case .hush:
            NSColor.black.withAlphaComponent(0.36).setFill()
            NSBezierPath(roundedRect: box, xRadius: 7, yRadius: 7).fill()
            let edge = NSBezierPath(roundedRect: box.insetBy(dx: 0.25, dy: 0.25), xRadius: 7, yRadius: 7)
            edge.lineWidth = 0.5
            NSColor.white.withAlphaComponent(0.16).setStroke()
            edge.stroke()
        case .attention:
            let card = NSBezierPath(roundedRect: box.insetBy(dx: 0.5, dy: 0.5), xRadius: 7, yRadius: 7)
            switch tone(state) {
            case .waiting:
                ctx.saveGState()
                ctx.setShadow(offset: CGSize(width: 0, height: -1), blur: 4, color: NSColor.black.withAlphaComponent(0.18).cgColor)
                NSColor(hex: 0xFFF2DA).setFill()
                card.fill()
                ctx.restoreGState()
                NSColor(hex: 0xD49834).withAlphaComponent(0.55).setStroke()
                card.lineWidth = 1
                card.stroke()
            case .error:
                NSColor(hex: 0x461614).withAlphaComponent(0.72).setFill()
                card.fill()
                NSColor(hex: 0xFFA096).withAlphaComponent(0.35).setStroke()
                card.lineWidth = 0.5
                card.stroke()
            default:
                ctx.setShadow(offset: CGSize(width: 0, height: -1), blur: 3, color: NSColor.black.withAlphaComponent(0.45).cgColor)
            }
        case .pixel:
            let n: CGFloat = 2
            let (l, r, b, t) = (box.minX, box.maxX, box.minY, box.maxY)
            let plate = NSBezierPath()
            plate.move(to: NSPoint(x: l, y: b + n))
            for p in [(l + n, b + n), (l + n, b), (r - n, b), (r - n, b + n), (r, b + n), (r, t - n), (r - n, t - n),
                      (r - n, t), (l + n, t), (l + n, t - n), (l, t - n)] {
                plate.line(to: NSPoint(x: p.0, y: p.1))
            }
            plate.close()
            NSColor(hex: 0x18161F).withAlphaComponent(0.8).setFill()
            plate.fill()
        case .pill:
            NSColor.black.withAlphaComponent(0.55).setFill()
            NSBezierPath(roundedRect: box, xRadius: 6, yRadius: 6).fill()
        case .minimal:
            ctx.setShadow(offset: CGSize(width: 0, height: -1), blur: 3, color: NSColor.black.withAlphaComponent(0.9).cgColor)
        case .bubble:
            let tip = CGPoint(x: tx, y: box.minY - 5)
            let path = NSBezierPath(roundedRect: box, xRadius: 8, yRadius: 8)
            path.move(to: NSPoint(x: tx - 3, y: box.minY + 0.5))
            path.line(to: tip)
            path.line(to: NSPoint(x: tx + 3, y: box.minY + 0.5))
            path.close()
            NSColor.white.withAlphaComponent(0.92).setFill()
            path.fill()
        case .sign:
            let board = NSBezierPath(roundedRect: box.insetBy(dx: 0.5, dy: 0.5), xRadius: 2, yRadius: 2)
            NSColor(hex: 0xF3E3C3).setFill()
            board.fill()
            NSColor(hex: 0x8A6A43).setStroke()
            board.lineWidth = 1
            board.stroke()
        case .tag:
            body.setFill()
            NSBezierPath(roundedRect: box, xRadius: box.height / 2, yRadius: box.height / 2).fill()
        }
        text.draw(at: origin)
    }

    struct Line: Equatable {
        var from: CGPoint
        var to: CGPoint
        var width: CGFloat
        var color: UInt32
        var alpha: CGFloat
    }

    /// The sign's stick, or the leader from a critter to a label stacked above the bottom row; `anchor` is the critter's top centre.
    static func line(_ style: LabelStyle, box: CGRect, level: Int, anchor: CGPoint) -> Line? {
        let start = CGPoint(x: anchor.x, y: anchor.y + 4)
        let under = CGPoint(x: min(max(anchor.x, box.minX + 6), box.maxX - 6), y: box.minY)
        switch style {
        case .none, .minimal: return nil
        case .sign: return Line(from: anchor, to: CGPoint(x: box.midX, y: box.minY), width: 2, color: 0x6B4A2B, alpha: 1)
        case .hush, .pill, .tag, .attention, .pixel:
            return level > 0 ? Line(from: start, to: under, width: 1, color: 0xFFFFFF, alpha: 0.25) : nil
        case .bubble:
            let tip = CGPoint(x: LabelLayout.tailX(centre: anchor.x, box: box), y: box.minY - 5)
            return level > 0 ? Line(from: start, to: tip, width: 1, color: 0xFFFFFF, alpha: 0.25) : nil
        }
    }
}
