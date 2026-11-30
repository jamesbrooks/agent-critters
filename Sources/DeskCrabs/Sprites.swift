import AppKit

/// An 18 × 12 pixel crab. B body, H highlight, D shade, E eye, P pupil, L leg.
enum Sprites {
    static let width = 18
    static let height = 12

    private static let clawsOpen = [
        ".DD............DD.",
        "D..D..........D..D",
    ]
    private static let clawsUp = [
        "DD..............DD",
        "D.D............D.D",
    ]
    private static let body = [
        "DBBD..EP..PE..DBBD",
        ".BB...DD..DD...BB.",
        "..B...BBBBBB...B..",
        "..BBBHHHHHHHHBBB..",
        "..BBBBBBBBBBBBBB..",
        ".BBBBBBBBBBBBBBBB.",
        ".DBBBBBBBBBBBBBBD.",
        "..DDDDDDDDDDDDDD..",
    ]
    private static let legsA = [
        ".L.L.L......L.L.L.",
        "L.L.L........L.L.L",
    ]
    private static let legsB = [
        "..L.L.L....L.L.L..",
        ".L.L.L......L.L.L.",
    ]

    struct Key: Hashable {
        let kind: AgentKind
        let legs: Int
        let clawsUp: Bool
        let eyesShut: Bool
    }

    private static var cache: [Key: CGImage] = [:]

    static func image(_ key: Key) -> CGImage {
        if let hit = cache[key] { return hit }
        var rows = (key.clawsUp ? clawsUp : clawsOpen) + body + (key.legs == 0 ? legsA : legsB)
        if key.eyesShut {
            rows[2] = rows[2].replacingOccurrences(of: "E", with: "D").replacingOccurrences(of: "P", with: "D")
        }
        let image = render(rows, palette: palette(for: key.kind))
        cache[key] = image
        return image
    }

    static func base(for kind: AgentKind) -> NSColor {
        switch kind {
        case .claude: return NSColor(hex: 0xD97757)
        case .codex: return NSColor(hex: 0x6A8DEB)
        case .agy: return NSColor(hex: 0x34A853)
        case .pi: return NSColor(hex: 0xE26FB4)
        case .opencode: return NSColor(hex: 0x9AA3B5)
        case .other: return NSColor(hex: 0x2BB3A3)
        }
    }

    private static func palette(for kind: AgentKind) -> [Character: NSColor] {
        let b = base(for: kind)
        let dark = b.blended(withFraction: 0.45, of: .black) ?? b
        return [
            "B": b,
            "H": b.blended(withFraction: 0.35, of: .white) ?? b,
            "D": dark,
            "L": dark,
            "E": .white,
            "P": NSColor(white: 0.08, alpha: 1),
        ]
    }

    private static func render(_ rows: [String], palette: [Character: NSColor]) -> CGImage {
        let ctx = CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpace(name: CGColorSpace.sRGB)!,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        )!
        for (y, row) in rows.enumerated() {
            for (x, ch) in row.enumerated() {
                guard let color = palette[ch] else { continue }
                ctx.setFillColor(color.cgColor)
                ctx.fill(CGRect(x: x, y: height - 1 - y, width: 1, height: 1))
            }
        }
        return ctx.makeImage()!
    }
}

extension NSColor {
    convenience init(hex: UInt32) {
        self.init(
            srgbRed: CGFloat((hex >> 16) & 0xFF) / 255,
            green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255,
            alpha: 1
        )
    }
}
