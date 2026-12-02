import AppKit

/// Village-mode extras on each critter: subagent ducklings and test weather, from the agent's signals.
enum Extras {
    static let maxDucklings = 5
    static let rainbowTime = 4.0
    static let sunTime = 3.0

    enum Weather: Equatable {
        case rain, sun
        case rainbow(fade: Double)
    }

    /// Rain while its tests fail, a rainbow just after a fix, and a short burst of sun after a pass.
    static func weather(_ signals: AgentSignals?, now: Date) -> Weather? {
        guard let signals else { return nil }
        if let fixed = signals.fixedAt, now.timeIntervalSince(fixed) >= 0, now.timeIntervalSince(fixed) < rainbowTime {
            let age = now.timeIntervalSince(fixed)
            return .rainbow(fade: max(0, min(1, (rainbowTime - age) / 1.5)))
        }
        if signals.testsFailing { return .rain }
        if let pass = signals.lastPassAt, now.timeIntervalSince(pass) >= 0, now.timeIntervalSince(pass) < sunTime { return .sun }
        return nil
    }

    static func ducklings(_ signals: AgentSignals?) -> Int {
        min(max(signals?.subagents ?? 0, 0), maxDucklings)
    }

    /// Two critters scuffle only when they've touched the same file in the last few minutes.
    static func shareFile(_ a: Agent, _ b: Agent) -> Bool {
        guard let x = a.signals?.recentFiles, let y = b.signals?.recentFiles else { return false }
        return !x.isDisjoint(with: y)
    }

    /// The pair interaction for two critters that meet: in village mode a scuffle means a shared file, and nothing else does.
    static func pairKind(_ kinds: [Interaction], sameFile: Bool, pick: ([Interaction]) -> Interaction?) -> Interaction? {
        if sameFile && kinds.contains(.scuffle) { return .scuffle }
        return pick(kinds.filter { $0 != .scuffle })
    }

    /// Where duckling `i` trails its parent, as an x offset from the parent's left edge, in points.
    static func ducklingX(_ i: Int, parentWidth: CGFloat, dir: CGFloat, px: CGFloat) -> CGFloat {
        let step = 7 * px
        let gap = 2 * px
        return dir > 0 ? -gap - CGFloat(i + 1) * step + px : parentWidth + gap + CGFloat(i) * step
    }

    // MARK: Art

    static let ducklingRows = ["D....D", "BPBBPB", ".BBBB."]
    static let ducklingWalk = [["L.LL.L"], [".L..L."]]

    @MainActor private static var images: [String: CGImage] = [:]

    @MainActor static func duckling(color: NSColor, frame: Int) -> CGImage {
        let key = "duck|\(color.description)|\(frame % 2)"
        if let hit = images[key] { return hit }
        let dark = color.blended(withFraction: 0.45, of: .black) ?? color
        let image = Sprites.render(ducklingRows + ducklingWalk[frame % 2],
                                   palette: ["B": color, "D": dark, "L": dark, "P": NSColor(hex: 0x141414)])
        images[key] = image
        return image
    }

    /// The rain cloud, one of four rain frames, or with no rain for frame -1.
    @MainActor static func cloud(frame: Int) -> CGImage {
        let key = "cloud|\(frame)"
        if let hit = images[key] { return hit }
        var g = Grid(width: 13, height: 17)
        let cx = 5, y = 4
        g.disc(cx - 3, y, 2, "A")
        g.disc(cx + 1, y - 1, 3, "B")
        g.disc(cx + 4, y + 1, 2, "A")
        g.rect(cx - 5, y + 1, 11, 2, "A")
        if frame >= 0 {
            for i in 0..<4 {
                let p = (Double(frame) / 4 + Double(i) * 0.27).truncatingRemainder(dividingBy: 1)
                g.rect(cx - 4 + i * 3, y + 4 + Int(p * 7), 1, 2, "R")
            }
        }
        let image = Sprites.render(g.rows, palette: ["A": NSColor(hex: 0x8D93A3), "B": NSColor(hex: 0x9EA4B3), "R": NSColor(hex: 0x7FB7FF)])
        images[key] = image
        return image
    }

    @MainActor static func sun(frame: Int) -> CGImage {
        let key = "sun|\(frame % 2)"
        if let hit = images[key] { return hit }
        var g = Grid(width: 9, height: 9)
        g.disc(4, 4, 2, "Y")
        let r = frame % 2 == 0 ? 3 : 4
        for (dx, dy) in [(r, 0), (-r, 0), (0, r), (0, -r)] { g.rect(4 + dx, 4 + dy, 1, 1, "Y") }
        let image = Sprites.render(g.rows, palette: ["Y": NSColor(hex: 0xFFD34D)])
        images[key] = image
        return image
    }

    @MainActor static func rainbow() -> CGImage {
        if let hit = images["rainbow"] { return hit }
        var g = Grid(width: 23, height: 12)
        let bands: [Character] = ["R", "Y", "G", "U"]
        for y in 0..<12 {
            for x in 0..<23 {
                let dx = Double(x - 11), dy = Double(11 - y)
                let band = 11 - Int((dx * dx + dy * dy).squareRoot().rounded())
                if (0..<4).contains(band) { g.rect(x, y, 1, 1, bands[band]) }
            }
        }
        let image = Sprites.render(g.rows, palette: ["R": NSColor(hex: 0xE5533D), "Y": NSColor(hex: 0xFFC83D),
                                                     "G": NSColor(hex: 0x4CAF50), "U": NSColor(hex: 0x4FA3FF)])
        images["rainbow"] = image
        return image
    }

    /// A small grid of palette letters for drawing the props with the prototype's primitives.
    struct Grid {
        let width: Int
        let height: Int
        private var cells: [Character]

        init(width: Int, height: Int) {
            self.width = width
            self.height = height
            cells = Array(repeating: ".", count: width * height)
        }

        mutating func rect(_ x: Int, _ y: Int, _ w: Int, _ h: Int, _ c: Character) {
            let x0 = max(x, 0), x1 = min(x + w, width), y0 = max(y, 0), y1 = min(y + h, height)
            guard x0 < x1, y0 < y1 else { return }
            for yy in y0..<y1 {
                for xx in x0..<x1 { cells[yy * width + xx] = c }
            }
        }

        mutating func disc(_ cx: Int, _ cy: Int, _ r: Int, _ c: Character) {
            for dy in -r...r {
                let w = Int(Double(r * r - dy * dy).squareRoot())
                rect(cx - w, cy + dy, 2 * w + 1, 1, c)
            }
        }

        var rows: [String] {
            (0..<height).map { String(cells[($0 * width)..<($0 * width + width)]) }
        }
    }
}
