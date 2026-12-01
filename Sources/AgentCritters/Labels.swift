import AppKit

enum LabelStyle: String, CaseIterable {
    case pill, minimal, bubble, sign, tag, none

    /// Space around the text inside the label's box.
    var padding: CGSize {
        switch self {
        case .pill: return CGSize(width: 12, height: 4)
        case .minimal: return CGSize(width: 4, height: 0)
        case .bubble: return CGSize(width: 14, height: 6)
        case .sign: return CGSize(width: 10, height: 4)
        case .tag: return CGSize(width: 12, height: 2)
        case .none: return .zero
        }
    }

    var showsDetail: Bool { self == .pill || self == .bubble }
    var showsActivity: Bool { self != .tag && self != .none }
}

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
    static func badge(_ state: AgentState, onLight: Bool) -> (String, NSColor)? {
        let warn = NSColor(hex: onLight ? 0xB87800 : 0xF5B83D)
        switch state {
        case .blocked(let kind):
            switch kind {
            case "question": return ("?", warn)
            case "auth": return ("🔑", warn)
            default: return ("!", warn)
            }
        case .done: return ("✓", NSColor(hex: onLight ? 0x2E8B47 : 0x7BD88F))
        case .error: return ("✗", NSColor(hex: onLight ? 0xC62828 : 0xFF6B6B))
        default: return nil
        }
    }

    static func text(_ style: LabelStyle, agent: Agent, detail: String, body: NSColor, focus: LabelFocus = .title) -> NSAttributedString {
        let titleSize: CGFloat = style == .sign || style == .tag ? 10 : 11
        let titleWeight: NSFont.Weight = style == .sign ? .bold : .semibold
        let titleColor: NSColor
        var detailColor = NSColor.white.withAlphaComponent(0.65)
        var badgeColor: NSColor?
        switch style {
        case .bubble:
            titleColor = NSColor(hex: 0x1D1B22)
            detailColor = NSColor(hex: 0x5D5867)
        case .sign:
            titleColor = NSColor(hex: 0x4A3520)
        case .tag:
            let c = body.usingColorSpace(.sRGB) ?? body
            titleColor = LabelLayout.prefersDarkText(red: c.redComponent, green: c.greenComponent, blue: c.blueComponent) ? .black : .white
            badgeColor = titleColor
        default:
            titleColor = .white
        }
        let out = NSMutableAttributedString()
        let mark = badge(agent.state, onLight: style == .bubble || style == .sign)
        func lead(_ text: String, size: CGFloat, weight: NSFont.Weight, color: NSColor) {
            if let (symbol, tint) = mark {
                out.append(NSAttributedString(string: symbol + " ", attributes: [
                    .font: NSFont.systemFont(ofSize: size, weight: .heavy), .foregroundColor: badgeColor ?? tint,
                ]))
            }
            out.append(NSAttributedString(string: text, attributes: [
                .font: NSFont.systemFont(ofSize: size, weight: weight), .foregroundColor: color,
            ]))
        }
        let activity = agent.activity.flatMap { $0.isEmpty ? nil : $0 }
        let secondary = style == .sign ? NSColor(hex: 0x6B4A2B) : style == .bubble ? detailColor : NSColor.white.withAlphaComponent(0.8)
        let small = NSFont.systemFont(ofSize: 9, weight: .medium)
        if focus == .activity && style.showsActivity {
            // Same layout for every critter: a bold activity line when there is one, and the title always small.
            if let activity {
                lead(activity, size: titleSize, weight: titleWeight, color: titleColor)
                out.append(NSAttributedString(string: "\n" + agent.shortTitle, attributes: [.font: small, .foregroundColor: secondary]))
            } else {
                lead(agent.shortTitle, size: 9, weight: .medium, color: secondary)
            }
        } else if focus == .activity && style == .tag, let activity {
            lead(activity, size: titleSize, weight: titleWeight, color: titleColor)
        } else {
            lead(agent.shortTitle, size: titleSize, weight: titleWeight, color: titleColor)
            if style.showsActivity, let activity {
                let color = style == .minimal ? NSColor.white.withAlphaComponent(0.8) : style == .sign ? NSColor(hex: 0x6B4A2B) : detailColor
                out.append(NSAttributedString(string: "\n" + activity, attributes: [.font: italic(9), .foregroundColor: color]))
            }
        }
        if style.showsDetail && !detail.isEmpty {
            out.append(NSAttributedString(string: "\n" + detail, attributes: [
                .font: NSFont.systemFont(ofSize: 9),
                .foregroundColor: detailColor,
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
                      body: NSColor, scale: CGFloat) -> CGImage? {
        let pad = imagePad
        guard let ctx = CGContext(
            data: nil, width: Int(((size.width + 2 * pad) * scale).rounded(.up)),
            height: Int(((size.height + 2 * pad) * scale).rounded(.up)), bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return nil }
        ctx.scaleBy(x: scale, y: scale)
        let saved = NSGraphicsContext.current
        NSGraphicsContext.current = NSGraphicsContext(cgContext: ctx, flipped: false)
        drawBox(style, text: text, box: CGRect(origin: CGPoint(x: pad, y: pad), size: size), tailX: pad + tailX, body: body, in: ctx)
        NSGraphicsContext.current = saved
        return ctx.makeImage()
    }

    /// Draws one label's box and text in `box`; `tailX` is where a bubble's tail meets its bottom edge.
    static func drawBox(_ style: LabelStyle, text: NSAttributedString, box: CGRect, tailX tx: CGFloat,
                        body: NSColor, in ctx: CGContext) {
        ctx.saveGState()
        defer { ctx.restoreGState() }
        let pad = style.padding
        let origin = NSPoint(x: box.minX + pad.width / 2, y: box.minY + pad.height / 2)
        switch style {
        case .none:
            return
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
        case .pill, .tag:
            return level > 0 ? Line(from: start, to: under, width: 1, color: 0xFFFFFF, alpha: 0.25) : nil
        case .bubble:
            let tip = CGPoint(x: LabelLayout.tailX(centre: anchor.x, box: box), y: box.minY - 5)
            return level > 0 ? Line(from: start, to: tip, width: 1, color: 0xFFFFFF, alpha: 0.25) : nil
        }
    }
}
