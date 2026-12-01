import AppKit

/// Hats sit centred over the eyes, ending just above them. K black, R red, Y gold, W white, M pink, C accent.
extension Hat {
    var rows: [String] {
        switch self {
        case .none: return []
        case .topHat: return [".KKKKKK.", ".KKKKKK.", ".RRRRRR.", "KKKKKKKK"]
        case .partyHat: return ["...Y....", "...MM...", "..MYMM..", ".MMMYMM."]
        case .crown: return ["........", ".Y.YY.Y.", ".YYYYYY.", ".YRYYRY."]
        case .cap: return [".........", ".CCCCC...", "CCCCCCC..", "CCCCCCCCC"]
        case .beanie: return ["...WW...", "..CCCC..", ".CCCCCC.", ".WWWWWW."]
        case .bow: return ["........", "........", "..MM.MM.", "...MMM.."]
        }
    }
}

enum Sprites {
    static let hatHeight = 4

    struct Key: Hashable {
        let id: String
        var critter = ""
        let walk: Int
        let raised: Bool
        let eyesShut: Bool
        var flipped = false
    }

    @MainActor private static var cache: [Key: (image: CGImage, outline: CGPath)] = [:]

    @MainActor static func image(_ key: Key, personality: Personality) -> CGImage {
        entry(key, personality).image
    }

    /// The filled pixels in pixel units with y up, for a layer shadow that needs no offscreen pass.
    @MainActor static func outline(_ key: Key, personality: Personality) -> CGPath {
        entry(key, personality).outline
    }

    @MainActor private static func entry(_ key: Key, _ personality: Personality) -> (image: CGImage, outline: CGPath) {
        if let hit = cache[key] { return hit }
        let rows = rows(for: key, critter: personality.critter, hat: personality.hat)
        let colors = palette(personality)
        let hit = (render(rows, palette: colors), outline(rows, filled: Set(colors.keys)))
        cache[key] = hit
        return hit
    }

    static func outline(_ rows: [String], filled: Set<Character>) -> CGPath {
        let path = CGMutablePath()
        for (y, row) in rows.enumerated() {
            let chars = Array(row)
            var x = 0
            while x < chars.count {
                guard filled.contains(chars[x]) else { x += 1; continue }
                let start = x
                while x < chars.count, filled.contains(chars[x]) { x += 1 }
                path.addRect(CGRect(x: start, y: rows.count - 1 - y, width: x - start, height: 1))
            }
        }
        return path
    }

    /// The body in its pose over one walk frame, padded to 4 rows above the eyes, with the hat over the eyes.
    static func rows(for key: Key, critter: Critter, hat: Hat) -> [String] {
        var body = critter.rows.enumerated().map { i, row in key.raised ? critter.raised[i] ?? row : row }
        let e = critter.eyeRow
        if key.eyesShut {
            body[e] = body[e].replacingOccurrences(of: "E", with: "D").replacingOccurrences(of: "P", with: "D")
        }
        let width = critter.width
        let pad = critter.topPad
        var rows = Array(repeating: String(repeating: ".", count: width), count: pad) + body + critter.walk[key.walk % critter.walk.count]
        let eyeRow = e + pad
        let eyes = Array(critter.rows[e]).enumerated().filter { "EP".contains($0.element) }.map(\.offset)
        let centre = eyes.isEmpty ? Double(width - 1) / 2 : Double(eyes.first! + eyes.last!) / 2
        let k = critter.hatScale
        let hatRows = (critter.hats ? hat.rows : []).flatMap { row in
            Array(repeating: String(row.flatMap { Array(repeating: $0, count: k) }), count: k)
        }
        for (i, hatRow) in hatRows.enumerated() {
            let y = eyeRow - hatRows.count + i
            let x0 = Int((centre - Double(hatRow.count - 1) / 2).rounded())
            var row = Array(rows[y])
            for (j, ch) in hatRow.enumerated() where ch != "." && row.indices.contains(x0 + j) {
                row[x0 + j] = ch
            }
            rows[y] = String(row)
        }
        return key.flipped ? rows.map { String($0.reversed()) } : rows
    }

    @MainActor static func forget(_ id: String) {
        cache = cache.filter { $0.key.id != id }
    }

    static func palette(_ p: Personality) -> [Character: NSColor] {
        palette(color: p.color, hatColor: p.hatColor, critter: p.critter)
    }

    static func palette(color b: NSColor, hatColor: NSColor, critter: Critter) -> [Character: NSColor] {
        let dark = b.blended(withFraction: 0.45, of: .black) ?? b
        var colors: [Character: NSColor] = [
            "B": b,
            "H": b.blended(withFraction: 0.35, of: .white) ?? b,
            "D": dark,
            "L": dark,
            "C": hatColor,
        ]
        for (letter, hex) in fixed.merging(critter.palette, uniquingKeysWith: { $1 }) {
            colors[letter] = NSColor(hex: hex)
        }
        return colors
    }

    static let fixed: [Character: UInt32] = [
        "E": 0xFFFFFF, "P": 0x141414, "K": 0x1F1F1F, "W": 0xF2F2F2, "R": 0xC62828, "Y": 0xFFC83D,
        "M": 0xFF6FB5, "O": 0xFF8A3D, "G": 0x4CAF50, "U": 0x4FA3FF, "N": 0x8A5A2B, "S": 0x9AA3AD,
    ]

    static func render(_ rows: [String], palette: [Character: NSColor]) -> CGImage {
        let width = rows[0].count, height = rows.count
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
