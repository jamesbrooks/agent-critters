import AppKit

/// The crab shapes. B body, H highlight, D shade, E eye, P pupil, L leg.
enum CrabStyle: String, CaseIterable {
    case classic, compact, handsUp, pebble, fiddler

    struct Design {
        let rows: [String]
        let clawsUp: [Int: String]
        let legs: [[String]]
        let eyeRow: Int
        var facesWalk = false
    }

    var design: Design {
        switch self {
        case .classic: return Design(
            rows: [
                ".DD............DD.",
                "D..D..........D..D",
                "DBBD..EP..PE..DBBD",
                ".BB...DD..DD...BB.",
                "..B...BBBBBB...B..",
                "..BBBHHHHHHHHBBB..",
                "..BBBBBBBBBBBBBB..",
                ".BBBBBBBBBBBBBBBB.",
                ".DBBBBBBBBBBBBBBD.",
                "..DDDDDDDDDDDDDD..",
            ],
            clawsUp: [0: "DD..............DD", 1: "D.D............D.D"],
            legs: [[".L.L.L......L.L.L.", "L.L.L........L.L.L"], ["..L.L.L....L.L.L..", ".L.L.L......L.L.L."]],
            eyeRow: 2
        )
        case .compact: return Design(
            rows: [
                ".DD........DD.",
                "D..D......D..D",
                "DBD.EP..PE.DBD",
                ".BB.DD..DD.BB.",
                "..B.BBBBBB.B..",
                "..BHHHHHHHHB..",
                "..BBBBBBBBBB..",
                ".BBBBBBBBBBBB.",
                ".DBBBBBBBBBBD.",
                "..DDDDDDDDDD..",
            ],
            clawsUp: [0: "DD..........DD", 1: "D.D........D.D"],
            legs: [[".L.L......L.L.", "L.L........L.L"], ["..L.L....L.L..", ".L.L......L.L."]],
            eyeRow: 2
        )
        case .handsUp: return Design(
            rows: [
                "D..D....D..D",
                "DBBD....DBBD",
                ".BB......BB.",
                ".B.EP..PE.B.",
                ".B.DD..DD.B.",
                ".BBBBBBBBBB.",
                ".BHHHHHHHHB.",
                "BBBBBBBBBBBB",
                "DBBBBBBBBBBD",
                ".DDDDDDDDDD.",
            ],
            clawsUp: [0: "DD.D....D.DD", 1: ".DBD....DBD."],
            legs: [["L.L......L.L", ".L.L....L.L."], [".L.L....L.L.", "L.L......L.L"]],
            eyeRow: 3
        )
        case .pebble: return Design(
            rows: [
                "...EP....PE...",
                "....D....D....",
                "...BBBBBBBB...",
                "DD.BHHHHHHB.DD",
                "DBDBBBBBBBBDBD",
                ".DBBBBBBBBBBD.",
                "..BBBBBBBBBB..",
                "...DDDDDDDD...",
            ],
            clawsUp: [2: "D..BBBBBBBB..D", 3: "DD.BHHHHHHB.DD", 4: ".DDBBBBBBBBDD."],
            legs: [["..L.L....L.L..", ".L.L......L.L."], [".L.L......L.L.", "..L.L....L.L.."]],
            eyeRow: 0
        )
        case .fiddler: return Design(
            rows: [
                "DDD...........",
                "D.DD..........",
                "DBBD.EP..PE...",
                ".BBB.DD..DD.D.",
                "..BBBBBBBBBBDB",
                "...BHHHHHHHB..",
                "..BBBBBBBBBBB.",
                "..DBBBBBBBBBD.",
                "...DDDDDDDDD..",
            ],
            clawsUp: [0: "DD.D..........", 1: "DBBD..........", 2: "DBBD.EP..PE.DD"],
            legs: [["..L.L....L.L..", ".L.L......L.L."], ["...L.L..L.L...", "..L.L....L.L.."]],
            eyeRow: 2,
            facesWalk: true
        )
        }
    }

    /// Reads a comma-separated list such as "compact,pebble"; an empty or unknown list means every style.
    static func parse(_ setting: String?) -> [CrabStyle] {
        let names = (setting ?? "").split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces).lowercased() }
        let chosen = allCases.filter { names.contains($0.rawValue.lowercased()) }
        return chosen.isEmpty ? allCases : chosen
    }
}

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
    static let maxHeight = CrabStyle.allCases.map { size(of: $0).height }.max()!

    struct Key: Hashable {
        let id: String
        let legs: Int
        let clawsUp: Bool
        let eyesShut: Bool
        var flipped = false
    }

    private static var cache: [Key: CGImage] = [:]

    static func size(of style: CrabStyle) -> (width: Int, height: Int) {
        let d = style.design
        return (d.rows[0].count, max(0, hatHeight - d.eyeRow) + d.rows.count + 2)
    }

    static func image(_ key: Key, personality: Personality) -> CGImage {
        if let hit = cache[key] { return hit }
        let image = render(rows(for: key, style: personality.style, hat: personality.hat), palette: palette(personality))
        cache[key] = image
        return image
    }

    static func rows(for key: Key, style: CrabStyle, hat: Hat) -> [String] {
        let d = style.design
        var body = d.rows.enumerated().map { i, row in key.clawsUp ? d.clawsUp[i] ?? row : row }
        if key.eyesShut {
            body[d.eyeRow] = body[d.eyeRow].replacingOccurrences(of: "E", with: "D").replacingOccurrences(of: "P", with: "D")
        }
        let width = body[0].count
        let pad = max(0, hatHeight - d.eyeRow)
        var rows = Array(repeating: String(repeating: ".", count: width), count: pad) + body + d.legs[key.legs]
        let eyeRow = d.eyeRow + pad
        let eyes = Array(rows[eyeRow]).indices.filter { "EP".contains(Array(rows[eyeRow])[$0]) }
        let centre = eyes.isEmpty ? Double(width - 1) / 2 : Double(eyes.first! + eyes.last!) / 2
        for (i, hatRow) in hat.rows.enumerated() {
            let y = eyeRow - hat.rows.count + i
            let x0 = Int((centre - Double(hatRow.count - 1) / 2).rounded())
            var row = Array(rows[y])
            for (j, ch) in hatRow.enumerated() where ch != "." && row.indices.contains(x0 + j) {
                row[x0 + j] = ch
            }
            rows[y] = String(row)
        }
        return key.flipped ? rows.map { String($0.reversed()) } : rows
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
