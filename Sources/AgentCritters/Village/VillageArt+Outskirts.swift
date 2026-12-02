import Foundation

extension VillageArt {
    static let outskirtsWidth = 120

    /// Another display's strip: a dirt road the whole way across, the village's farm fields and a signpost on the side nearest home, and trees.
    static func outskirts(village v: Village, homeIsLeft: Bool, hour: Double, season: Season, width: Int = outskirtsWidth) -> PixelCanvas {
        let p = VillagePalette(time: TimeOfDay(hour: hour), season: season)
        let W = max(width, outskirtsWidth), G = stripGround
        var c = PixelCanvas(width: W, height: stripHeight)
        func x(_ at: Int, _ w: Int = 1) -> Int { homeIsLeft ? at : W - at - w }
        c.rect(0, G, W, 1, p.grass)
        c.rect(0, G + 1, W, 2, p.grassD)
        c.rect(0, G + 1, W, 1, p.dirt)
        c.rect(0, G + 2, W, 1, p.dirtD)
        c.rect(0, G + 3, W, 1, shadowColour)
        for i in 0..<min(v.farms.count, 4) {
            farm(&c, p, x(36 + i * 11, 9), G, growth: v.farms[i].growth)
        }
        let post = x(92)
        c.rect(post, G - 9, 1, 9, p.woodD)
        let board = homeIsLeft ? post - 4 : post - 1
        c.rect(board, G - 9, 6, 3, p.wood)
        c.rect(board, G - 9, 6, 1, p.woodL)
        c.rect(homeIsLeft ? board - 1 : board + 6, G - 8, 1, 1, p.wood)
        tree(&c, p, x(100), G)
        var rng = Mulberry(seed: UInt32(truncatingIfNeeded: W))
        var at = 150
        while at < W - 6 {
            tree(&c, p, x(at), G)
            at += 50 + Int(rng.next() * 70)
        }
        c.outline(outlineColour)
        return c
    }
}
