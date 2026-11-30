import AppKit

/// An 18 × 14 pixel crab: two rows of headroom for a hat, then claws, eyes, body and legs.
/// B body, H highlight, D shade, E eye, P pupil, L leg; hats use K black, R red, Y gold, W white, M pink, C accent.
enum Sprites {
    static let width = 18
    static let height = 14

    private static let headroom = [
        "..................",
        "..................",
    ]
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

    static func hatRows(_ hat: Hat) -> [String] {
        switch hat {
        case .none: return []
        case .topHat: return [
            "......KKKKKK......",
            "......KKKKKK......",
            "......RRRRRR......",
            ".....KKKKKKKK.....",
        ]
        case .partyHat: return [
            "........Y.........",
            "........MM........",
            ".......MYMM.......",
            "......MMMYMM......",
        ]
        case .crown: return [
            "..................",
            "......Y.YY.Y......",
            "......YYYYYY......",
            "......YRYYRY......",
        ]
        case .cap: return [
            "..................",
            "......CCCCC.......",
            ".....CCCCCCC......",
            ".....CCCCCCCCCC...",
        ]
        case .beanie: return [
            "........WW........",
            ".......CCCC.......",
            "......CCCCCC......",
            "......WWWWWW......",
        ]
        case .bow: return [
            "..................",
            "..................",
            ".......MM.MM......",
            "........MMM.......",
        ]
        }
    }

    struct Key: Hashable {
        let id: String
        let legs: Int
        let clawsUp: Bool
        let eyesShut: Bool
    }

    private static var cache: [Key: CGImage] = [:]

    static func image(_ key: Key, personality: Personality) -> CGImage {
        if let hit = cache[key] { return hit }
        let image = render(rows(for: key, hat: personality.hat), palette: palette(personality))
        cache[key] = image
        return image
    }

    static func rows(for key: Key, hat: Hat) -> [String] {
        var rows = headroom + (key.clawsUp ? clawsUp : clawsOpen) + body + (key.legs == 0 ? legsA : legsB)
        if key.eyesShut {
            rows[4] = rows[4].replacingOccurrences(of: "E", with: "D").replacingOccurrences(of: "P", with: "D")
        }
        for (i, hatRow) in hatRows(hat).enumerated() {
            rows[i] = String(zip(rows[i], hatRow).map { $1 == "." ? $0 : $1 })
        }
        return rows
    }

    static func forget(_ id: String) {
        cache = cache.filter { $0.key.id != id }
    }

    private static func palette(_ p: Personality) -> [Character: NSColor] {
        let b = p.color
        let dark = b.blended(withFraction: 0.45, of: .black) ?? b
        return [
            "B": b,
            "H": b.blended(withFraction: 0.35, of: .white) ?? b,
            "D": dark,
            "L": dark,
            "E": .white,
            "P": NSColor(white: 0.08, alpha: 1),
            "K": NSColor(white: 0.12, alpha: 1),
            "R": NSColor(hex: 0xC62828),
            "Y": NSColor(hex: 0xFFC83D),
            "W": NSColor(white: 0.95, alpha: 1),
            "M": NSColor(hex: 0xFF6FB5),
            "C": p.hatColor,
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
